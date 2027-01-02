// Films a shot into a movie file, offscreen, with no regard for real time.
//
// Every frame is the average of `samples` full-size pictures, each with the camera nudged by a part
// of a pixel and a little later while the shutter is open: that smooths edges, blurs what moves and
// averages out the noise of the traced rays, where the window's temporal upscaler would smear.
// The scene's clocks all run on the movie's time, so a shot films the same however long it takes.

import AVFoundation
import CoreVideo
import Metal
import NativeForest
import simd

extension Shot {
    static let weathers: [String: ForestWeather] = {
        var some = ForestWeather.clear
        some.cloud = 0.45
        return ForestWeather.pins.merging(["scattered": some]) { a, _ in a }
    }()

    /// Shows this shot's forest. The sky is the clock's (`light`).
    func apply(_ r: ForestRenderer) throws {
        if r.season != season, !r.applySeason(season) { throw ExportError(description: "this export has no season \(season)") }
        guard let w = Self.weathers[weather] else { throw ExportError(description: "no weather \(weather)") }
        guard let q = ForestQuality(rawValue: quality), r.qualities.contains(q) else { throw ExportError(description: "no picture level \(quality) on this Mac") }
        if let meteors {
            guard let pin = MeteorPin(meteors, showers: r.export.showers) else { throw ExportError(description: "no meteors \(meteors)") }
            r.meteorPin = pin
        } else {
            r.meteorPin = MeteorPin()
        }
        r.weather = w
        (r.fogDensity, r.wind, r.windStrength, r.exposure, r.forestLit) = (fog, wind, windStrength, exposure, lights)
        if r.quality != q { r.apply(q) }
    }

    /// Shows the sky as it stands some seconds into the shot.
    func light(_ r: ForestRenderer, at t: Float) {
        r.show(r.export.sky(at: moment(at: t), from: SkyPlace(lat: sky.lat, lon: sky.lon)))
    }
}

final class Movie {
    /// Seconds of pictures before the first frame, for the fog, shadows and sky grid to fill.
    private static let runUp = 60

    private let device: MTLDevice
    private let renderer: ForestRenderer
    private let shot: Shot
    private let flight: Flight
    private let queue: MTLCommandQueue
    private let upscaler: Upscaler
    private let add, finish: MTLComputePipelineState
    private let picture, sum: MTLTexture
    /// The scene's time now.
    private var clock: Float = 0

    init(_ device: MTLDevice, _ renderer: ForestRenderer, _ shot: Shot) throws {
        guard let flight = Flight(shot) else { throw ExportError(description: "the shot has no points") }
        guard let queue = device.makeCommandQueue() else { throw ExportError(description: "no Metal queue") }
        (self.device, self.renderer, self.shot, self.flight, self.queue) = (device, renderer, shot, flight, queue)
        upscaler = try Upscaler(device: device, presentFormat: .rgba16Float)
        upscaler.prepare(output: shot.output.width, shot.output.height, scale: 1, mode: .native)
        let lib = try device.makeLibrary(source: Self.kernels, options: nil)
        add = try device.makeComputePipelineState(function: lib.makeFunction(name: "addSample")!)
        finish = try device.makeComputePipelineState(function: lib.makeFunction(name: "finishFrame")!)
        func texture(_ f: MTLPixelFormat) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: shot.output.width, height: shot.output.height, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead, .shaderWrite]
            d.storageMode = .private
            guard let t = device.makeTexture(descriptor: d) else { throw ExportError(description: "no memory for a \(d.width) x \(d.height) picture") }
            return t
        }
        (picture, sum) = (try texture(.rgba16Float), try texture(.rgba32Float))
    }

    /// Films the shot. It takes over the renderer's clocks; the renderer must not draw anything else meanwhile.
    ///
    /// :param out: The file, replaced if it exists, once the new one is whole.
    /// :param progress: Told the frames done after each; false stops, and leaves no file.
    /// :returns: False when stopped.
    func film(to out: URL, progress: (Int) -> Bool) throws -> Bool {
        let o = shot.output, part = out.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).mp4")
        try shot.apply(renderer)
        srand48(1)
        let before = (renderer.windTime, renderer.cloudTime, renderer.rider, renderer.flyoverClock)
        let detail = (renderer.lodDistance, renderer.twigDistance, renderer.fadeLeaves), outlines = (renderer.simpleLeaves, renderer.outlineReach)
        renderer.simpleLeaves = !o.wholeLeaves
        // No cart draws the shadow maps to it.
        renderer.rider = nil
        // A movie can be slow: nothing in the picture is thinned. A draft's leaves thin smoothly, so none pop as the camera nears.
        if o.everyLeaf { (renderer.lodDistance, renderer.twigDistance) = (0, .greatestFiniteMagnitude) } else { renderer.fadeLeaves = true }
        defer {
            (renderer.windTime, renderer.cloudTime, renderer.rider, renderer.flyoverClock) = before
            (renderer.lodDistance, renderer.twigDistance, renderer.fadeLeaves) = detail
            (renderer.simpleLeaves, renderer.outlineReach) = outlines
            renderer.beaconTime = nil
            renderer.forgetHistory()
            try? FileManager.default.removeItem(at: part)
        }

        let writer = try AVAssetWriter(outputURL: part, fileType: .mp4)
        var compression: [String: Any] = [
            AVVideoAverageBitRateKey: Int(o.megabits * 1e6), AVVideoExpectedSourceFrameRateKey: o.fps, AVVideoMaxKeyFrameIntervalKey: o.fps * 2,
        ]
        if o.codec == .h264 { compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel }
        // The pictures' own curve, so a player shows them as the window does.
        let color = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_IEC_sRGB,
                     AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]
        let settings: [String: Any] = [
            AVVideoCodecKey: o.codec == .h264 ? AVVideoCodecType.h264 : AVVideoCodecType.hevc, AVVideoWidthKey: o.width, AVVideoHeightKey: o.height,
            AVVideoColorPropertiesKey: color, AVVideoCompressionPropertiesKey: compression,
        ]
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else {
            throw ExportError(description: "\(o.codec.rawValue) cannot make a \(o.width) x \(o.height) movie")
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: o.width,
            kCVPixelBufferHeightKey as String: o.height, kCVPixelBufferMetalCompatibilityKey as String: true,
        ])
        writer.add(input)
        guard writer.startWriting(), let pool = adaptor.pixelBufferPool else { throw writer.error ?? ExportError(description: "cannot write \(part.path)") }
        writer.startSession(atSourceTime: .zero)
        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(nil, nil, device, [kCVMetalTextureUsage: MTLTextureUsage.shaderWrite.rawValue] as CFDictionary, &cache)

        // The run-up stands at the start while the wind blows up to it.
        renderer.forgetHistory()
        let step = 1 / Float(o.fps)
        clock = -Float(Self.runUp) * step
        shot.light(renderer, at: 0)
        renderer.lightTree(near: SIMD2(flight.pose(0).position.x, flight.pose(0).position.z), dt: .infinity)
        for i in 0..<Self.runUp { try autoreleasepool { try draw(at: Float(i - Self.runUp) * step, sample: i, last: i == Self.runUp - 1) } }

        for frame in 0..<shot.frames {
            let more = try autoreleasepool { () -> Bool in
                let t = Float(Double(frame) / Double(o.fps))
                if shot.rate != 0 { shot.light(renderer, at: t) }
                var made: CVPixelBuffer?, wrapped: CVMetalTexture?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
                guard let cache, let pixels = made,
                      CVMetalTextureCacheCreateTextureFromImage(nil, cache, pixels, nil, .bgra8Unorm, o.width, o.height, 0, &wrapped) == kCVReturnSuccess,
                      let target = wrapped.flatMap(CVMetalTextureGetTexture) else { throw ExportError(description: "no memory for a frame") }
                for i in 0..<o.samples {
                    try draw(at: t + Float(i) / Float(o.samples) * o.shutter * step, sample: i, last: i == o.samples - 1, into: target, seed: UInt32(frame))
                }
                CVBufferSetAttachment(pixels, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
                CVBufferSetAttachment(pixels, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_sRGB, .shouldPropagate)
                CVBufferSetAttachment(pixels, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
                while !input.isReadyForMoreMediaData {
                    guard writer.status == .writing else { throw writer.error ?? ExportError(description: "the encoder stopped") }
                    usleep(1000)
                }
                guard adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(o.fps))) else {
                    throw writer.error ?? ExportError(description: "the encoder refused frame \(frame)")
                }
                return progress(frame + 1)
            }
            guard more else { writer.cancelWriting(); return false }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(shot.frames), timescale: CMTimeScale(o.fps)))
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        guard writer.status == .completed else { throw writer.error ?? ExportError(description: "the movie did not finish") }
        _ = try FileManager.default.replaceItemAt(out, withItemAt: part)
        return true
    }

    /// Draws the scene at a moment and adds it to the frame; the last sample finishes it, and waits for the GPU.
    ///
    /// :param target: Nil throws the picture away.
    private func draw(at t: Float, sample: Int, last: Bool, into target: MTLTexture? = nil, seed: UInt32 = 0) throws {
        let dt = max(0, t - clock), n = shot.output.samples
        clock = t
        // Negative on the run-up, where the wind must not be told of a time before its own.
        renderer.windTime = 100 + t
        renderer.cloudTime = 100 + t * shot.drift
        renderer.beaconTime = Double(100 + t)
        renderer.flyoverClock = shot.flyover.map { $0 + t }
        renderer.stepMeteors(dt)
        renderer.stepFalling(dt)
        let camera = flight.pose(t)
        // The outlines' distances are for a picture 834 pixels high at 55 degrees.
        renderer.outlineReach = Float(shot.output.height) / 834 * tanf(55 * .pi / 360) / tanf(camera.fov * .pi / 360)
        renderer.lightTree(near: SIMD2(camera.position.x, camera.position.z), dt: dt)
        guard let cb = queue.makeCommandBuffer() else { throw ExportError(description: "no command buffer") }
        // The R2 sequence spreads any number of samples evenly over the pixel.
        let k = Float(sample) + 0.5
        let jitter = target == nil || n == 1 ? SIMD2<Float>.zero : SIMD2(fmodf(k * 0.7548777, 1) - 0.5, fmodf(k * 0.5698403, 1) - 0.5)
        let size = upscaler.inputSize
        renderer.encode(cb, pass: upscaler.pass(), camera: camera, aspect: Float(size.0) / Float(size.1), jitter: jitter, size: size)
        upscaler.encode(cb, jitter: jitter, to: picture)
        if let target, let e = cb.makeComputeCommandEncoder() {
            let grid = MTLSize(width: size.0, height: size.1, depth: 1), group = MTLSize(width: 16, height: 16, depth: 1)
            var first: UInt32 = sample == 0 ? 1 : 0
            e.setComputePipelineState(add)
            e.setTexture(picture, index: 0)
            e.setTexture(sum, index: 1)
            e.setBytes(&first, length: 4, index: 0)
            e.dispatchThreads(grid, threadsPerThreadgroup: group)
            if last {
                var how = SIMD2<UInt32>(UInt32(n), seed)
                e.setComputePipelineState(finish)
                e.setTexture(sum, index: 0)
                e.setTexture(target, index: 1)
                e.setBytes(&how, length: 8, index: 0)
                e.dispatchThreads(grid, threadsPerThreadgroup: group)
            }
            e.endEncoding()
        }
        cb.commit()
        if last {
            cb.waitUntilCompleted()
            if let e = cb.error { throw e }
        }
    }

    /// The sum of the samples, and its average as sRGB, with a little noise so the sky shows no bands.
    private static let kernels = """
    #include <metal_stdlib>
    using namespace metal;
    kernel void addSample(texture2d<float> one [[texture(0)]], texture2d<float, access::read_write> sum [[texture(1)]],
                          constant uint& first [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
        float4 c = float4(saturate(one.read(at).rgb), 1.0);
        sum.write(first ? c : sum.read(at) + c, at);
    }
    static float noise(uint3 p) {
        p = p * uint3(1597334673u, 3812015801u, 2798796415u);
        uint n = (p.x ^ p.y ^ p.z) * 1597334673u;
        return float(n ^ (n >> 16)) / 4294967296.0;
    }
    kernel void finishFrame(texture2d<float> sum [[texture(0)]], texture2d<float, access::write> out [[texture(1)]],
                            constant uint2& how [[buffer(0)]], uint2 at [[thread_position_in_grid]]) {
        float3 c = sum.read(at).rgb / float(how.x);
        c = select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
        out.write(float4(saturate(c + (noise(uint3(at, how.y)) - 0.5) / 255.0), 1.0), at);
    }
    """
}

/// Films a shot from the command line.
func runMovie(_ device: MTLDevice, _ renderer: ForestRenderer, _ shot: Shot, _ out: URL) throws {
    let start = Date(), o = shot.output
    setvbuf(stdout, nil, _IOLBF, 0)   // each line as it comes, into a file too
    print("\(shot.frames) frames, \(o.width)x\(o.height) at \(o.fps) a second, \(o.samples) samples, \(o.codec.rawValue), to \(out.path)")
    let movie = try Movie(device, renderer, shot)
    var said = start
    _ = try movie.film(to: out) { n in
        if Date().timeIntervalSince(said) > 5 {
            said = Date()
            print("  \(n) of \(shot.frames)")
        }
        return true
    }
    let took = Date().timeIntervalSince(start)
    print(String(format: "wrote %@ in %.1f s, %.0f ms a frame", out.path, took, took * 1000 / Double(shot.frames)))
}
