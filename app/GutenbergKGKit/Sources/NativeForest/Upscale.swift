// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The frame's offscreen targets, MetalFX upscaling, and the pass that puts the result on screen.
//
// The forest always renders offscreen at a fraction of the output size: tone-mapped color in
// rgba16Float, per-pixel motion (rg16Float, current to previous frame, in uv units) and a readable
// reversed-Z depth. Then one of:
//   native   the color is the output (scale 1)
//   spatial  MetalFX spatial scaler: one frame at a time, softer
//   temporal MetalFX temporal scaler: the camera jitters by a sub-pixel offset each frame and the
//            scaler accumulates frames along the motion vectors. Sharper, anti-aliased, and it
//            averages per-pixel noise such as ambient occlusion's turning dither.
// A last pass samples the result into the drawable (or a snapshot texture), which sRGB-encodes it.

import Metal
// The iOS Simulator has no MetalFX: there every frame is native, and the app shows the web forest.
#if canImport(MetalFX)
import MetalFX
#endif

public enum UpscaleMode: String, CaseIterable {
    case native, spatial, temporal
}

public final class Upscaler {
    let device: MTLDevice
    static let colorFormat = MTLPixelFormat.rgba16Float
    static let motionFormat = MTLPixelFormat.rg16Float

    public private(set) var mode: UpscaleMode = .native
    public private(set) var inputSize = (0, 0)
    public private(set) var outputSize = (0, 0)
    #if canImport(MetalFX)
    private var spatial: MTLFXSpatialScaler?
    private var temporal: MTLFXTemporalScaler?
    #endif
    private var color: MTLTexture?
    private var motion: MTLTexture?
    private var depth: MTLTexture?
    private var output: MTLTexture?
    private let present: MTLRenderPipelineState
    private var triedFor: (Int, Int, Int, Int, UpscaleMode)?
    /// Frames since the last reset, for the jitter sequence.
    private var frame = 0
    /// The next temporal frame drops its history (a jump, or new targets).
    public var reset = true
    /// Sign of the jitter handed to MetalFX relative to the projection's offset (checked by eye).
    public var jitterSign: Float = 1

    public init(device: MTLDevice, presentFormat: MTLPixelFormat) throws {
        self.device = device
        let lib = try device.makeDefaultLibrary(bundle: .module)
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "presentVertex")
        d.fragmentFunction = lib.makeFunction(name: "presentFragment")
        d.colorAttachments[0].pixelFormat = presentFormat
        present = try device.makeRenderPipelineState(descriptor: d)
    }

    /// Makes the targets and scaler for this output size, scale and mode, if they changed.
    /// Falls back to spatial, then native, when MetalFX refuses; `mode` says what is in use.
    public func prepare(output w: Int, _ h: Int, scale: Float, mode wanted: UpscaleMode) {
        let s = wanted == .native ? 1 : min(scale, 1)
        let iw = max(1, Int(Float(w) * s)), ih = max(1, Int(Float(h) * s))
        let want = s >= 1 ? UpscaleMode.native : wanted
        if let t = triedFor, t == (iw, ih, w, h, want) { return }
        triedFor = (iw, ih, w, h, want)
        inputSize = (iw, ih)
        outputSize = (w, h)
        reset = true
        frame = 0

        func tex(_ f: MTLPixelFormat, _ w: Int, _ h: Int, _ usage: MTLTextureUsage) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false)
            d.usage = usage
            d.storageMode = .private
            return device.makeTexture(descriptor: d)!
        }
        func inputs(_ w: Int, _ h: Int) {
            color = tex(Self.colorFormat, w, h, [.renderTarget, .shaderRead])
            motion = tex(Self.motionFormat, w, h, [.renderTarget, .shaderRead])
            depth = tex(.depth32Float, w, h, [.renderTarget, .shaderRead])
        }
        inputs(iw, ih)
        output = nil
        mode = .native

        #if canImport(MetalFX)
        spatial = nil
        temporal = nil
        if want == .temporal {
            let d = MTLFXTemporalScalerDescriptor()
            d.inputWidth = iw; d.inputHeight = ih
            d.outputWidth = w; d.outputHeight = h
            d.colorTextureFormat = Self.colorFormat
            d.depthTextureFormat = .depth32Float
            d.motionTextureFormat = Self.motionFormat
            d.outputTextureFormat = Self.colorFormat
            if let t = d.makeTemporalScaler(device: device) {
                t.isDepthReversed = true
                t.motionVectorScaleX = Float(iw)
                t.motionVectorScaleY = Float(ih)
                temporal = t
                output = tex(Self.colorFormat, w, h, t.outputTextureUsage)
                mode = .temporal
                return
            }
        }
        if want != .native {
            let d = MTLFXSpatialScalerDescriptor()
            d.inputWidth = iw; d.inputHeight = ih
            d.outputWidth = w; d.outputHeight = h
            d.colorTextureFormat = Self.colorFormat
            d.outputTextureFormat = Self.colorFormat
            d.colorProcessingMode = .perceptual   // tone-mapped values in 0...1
            if let s = d.makeSpatialScaler(device: device) {
                spatial = s
                output = tex(Self.colorFormat, w, h, s.outputTextureUsage)
                mode = .spatial
                return
            }
        }
        #endif
        // Native: render at the output size.
        inputSize = (w, h)
        inputs(w, h)
    }

    /// This frame's sub-pixel camera offset, in input pixels (x right, y down), each in -0.5...0.5:
    /// the Halton (2, 3) sequence, 16 long. Zero unless temporal.
    public func nextJitter() -> SIMD2<Float> {
        guard mode == .temporal else { return .zero }
        func halton(_ i: Int, _ b: Int) -> Float {
            var f: Float = 1, r: Float = 0, i = i
            while i > 0 { f /= Float(b); r += f * Float(i % b); i /= b }
            return r
        }
        let i = frame % 16 + 1
        frame += 1
        return SIMD2(halton(i, 2) - 0.5, halton(i, 3) - 0.5)
    }

    /// The render pass into the offscreen color, motion and depth.
    public func pass() -> MTLRenderPassDescriptor {
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = color
        p.colorAttachments[0].loadAction = .clear
        p.colorAttachments[0].storeAction = .store
        p.colorAttachments[1].texture = motion
        p.colorAttachments[1].loadAction = .clear
        p.colorAttachments[1].storeAction = mode == .temporal ? .store : .dontCare
        p.depthAttachment.texture = depth
        p.depthAttachment.loadAction = .clear
        p.depthAttachment.clearDepth = 0
        p.depthAttachment.storeAction = mode == .temporal ? .store : .dontCare
        return p
    }

    /// Upscales (if scaling) and draws the result into `target`, which is the output size.
    public func encode(_ cb: MTLCommandBuffer, jitter: SIMD2<Float>, to target: MTLTexture) {
        guard let color else { return }
        var result = color
        #if canImport(MetalFX)
        if let t = temporal, let output {
            t.colorTexture = color
            t.depthTexture = depth
            t.motionTexture = motion
            t.outputTexture = output
            t.jitterOffsetX = jitter.x * jitterSign
            t.jitterOffsetY = jitter.y * jitterSign
            t.reset = reset
            reset = false
            t.encode(commandBuffer: cb)
            result = output
        } else if let s = spatial, let output {
            s.colorTexture = color
            s.outputTexture = output
            s.encode(commandBuffer: cb)
            result = output
        }
        #endif
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = target
        p.colorAttachments[0].loadAction = .dontCare
        p.colorAttachments[0].storeAction = .store
        let e = cb.makeRenderCommandEncoder(descriptor: p)!
        e.setRenderPipelineState(present)
        e.setFragmentTexture(result, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
    }
}
