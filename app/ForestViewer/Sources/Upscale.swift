// Renders the forest at a fraction of the output resolution and upscales it with MetalFX's
// spatial scaler. Every per-pixel cost (shading, the shadow ray, ambient occlusion) falls with
// the square of the scale.

import Metal
import MetalFX

final class Upscaler {
    let device: MTLDevice
    let format: MTLPixelFormat
    private(set) var inputSize = (0, 0)
    private(set) var outputSize = (0, 0)
    private var scaler: MTLFXSpatialScaler?
    private(set) var color: MTLTexture?
    private var depth: MTLTexture?
    private(set) var output: MTLTexture?
    /// Sizes MetalFX refused, so a failure is not retried every frame.
    private var failed: (Int, Int, Int, Int)?

    init(device: MTLDevice, format: MTLPixelFormat) {
        self.device = device
        self.format = format
    }

    /// Makes the textures and scaler for this output size and scale, if they changed.
    /// :return: false when MetalFX cannot scale between these sizes.
    @discardableResult
    func prepare(output w: Int, _ h: Int, scale: Float) -> Bool {
        let iw = max(1, Int(Float(w) * scale)), ih = max(1, Int(Float(h) * scale))
        if inputSize == (iw, ih) && outputSize == (w, h) && scaler != nil { return true }
        if let f = failed, f == (iw, ih, w, h) { return false }
        inputSize = (iw, ih)
        outputSize = (w, h)

        let cd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: iw, height: ih, mipmapped: false)
        cd.usage = [.renderTarget, .shaderRead]
        cd.storageMode = .private
        color = device.makeTexture(descriptor: cd)
        let dd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: iw, height: ih, mipmapped: false)
        dd.usage = .renderTarget
        dd.storageMode = .memoryless
        depth = device.makeTexture(descriptor: dd)

        let sd = MTLFXSpatialScalerDescriptor()
        sd.inputWidth = iw; sd.inputHeight = ih
        sd.outputWidth = w; sd.outputHeight = h
        sd.colorTextureFormat = format
        sd.outputTextureFormat = format
        // Perceptual: the input is tone-mapped 8-bit sRGB. (MetalFX refuses .linear for this
        // format, and the frame would silently render at full size.)
        sd.colorProcessingMode = .perceptual
        scaler = sd.makeSpatialScaler(device: device)
        guard let scaler else {
            failed = (iw, ih, w, h)
            return false
        }
        let od = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
        od.usage = scaler.outputTextureUsage
        od.storageMode = .private
        output = device.makeTexture(descriptor: od)
        return true
    }

    /// A render pass into the low-resolution color and depth.
    func pass() -> MTLRenderPassDescriptor {
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = color
        p.colorAttachments[0].loadAction = .clear
        p.colorAttachments[0].storeAction = .store
        p.depthAttachment.texture = depth
        p.depthAttachment.loadAction = .clear
        p.depthAttachment.clearDepth = 0
        p.depthAttachment.storeAction = .dontCare
        return p
    }

    /// Upscales into `output`, then copies it to `target` (same size and format) if given.
    func encode(_ cb: MTLCommandBuffer, to target: MTLTexture?) {
        guard let scaler, let color, let output else { return }
        scaler.colorTexture = color
        scaler.outputTexture = output
        scaler.encode(commandBuffer: cb)
        if let target {
            let b = cb.makeBlitCommandEncoder()!
            b.copy(from: output, to: target)
            b.endEncoding()
        }
    }
}
