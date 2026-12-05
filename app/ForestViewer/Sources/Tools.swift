// Command-line modes: --check (composition against flattenSprays) and --snapshot (offscreen PNG plus GPU time).

import CoreGraphics
import Foundation
import ImageIO
import Metal
import simd
import UniformTypeIdentifiers

/// Compares the viewer's spray composition with a dump of twigSpray.ts flattenSprays.
/// The dump holds leaves of one grove by slot (the grove's kept passage leaves, in order) and rank.
func runCheck(_ export: ForestExport, _ url: URL) -> Bool {
    guard let data = try? Data(contentsOf: url),
          let ref = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let groveID = ref["grove"] as? Int, let picks = ref["pick"] as? [[String: Any]],
          let grove = export.groves.first(where: { $0.id == groveID }) else {
        print("cannot read \(url.path)")
        return false
    }
    if let m = ref["m"] as? Int, m != grove.sprayCount {
        print("grove \(groveID): reference has \(m) sprays, export has \(grove.sprayCount)")
        return false
    }
    var worstPos: Float = 0, worstQuat: Float = 0, worstScale: Float = 0
    for p in picks {
        let slot = p["slot"] as! Int, r = p["r"] as! Int
        let want = (p["pos"] as! [Double]).map(Float.init)
        let wq = (p["quat"] as! [Double]).map(Float.init)   // x, y, z, w
        let ws = (p["scale"] as! [Double]).map(Float.init)
        let got = export.worldLeaf(spray: grove.sprayStart + slot, rank: r)
        worstPos = max(worstPos, simd_length(got.pos - SIMD3(want[0], want[1], want[2])))
        let gq = got.quat.vector
        let dq = min(simd_length(gq - SIMD4(wq[0], wq[1], wq[2], wq[3])), simd_length(gq + SIMD4(wq[0], wq[1], wq[2], wq[3])))
        worstQuat = max(worstQuat, dq)
        worstScale = max(worstScale, simd_length(got.scale - SIMD3(ws[0], ws[1], ws[2])))
    }
    let ok = worstPos < 1e-3 && worstQuat < 1e-4 && worstScale < 1e-4
    print(String(format: "check grove %d (%@), %d leaves: worst position %.2e m, quaternion %.2e, scale %.2e -> %@",
                 groveID, grove.species, picks.count, worstPos, worstQuat, worstScale, ok ? "PASS" : "FAIL"))
    return ok
}

/// Renders offscreen `frames` times and writes the last frame as a PNG.
func runSnapshot(_ device: MTLDevice, _ export: ForestExport, _ o: Options, _ out: URL) throws {
    let (w, h) = o.size
    let renderer = try ForestRenderer(device: device, export: export, colorFormat: .rgba8Unorm_srgb, k: o.k)
    renderer.fogDensity = o.fog
    renderer.keepCover = o.keepCover
    renderer.lodDistance = o.lod
    renderer.shadows = o.shadows
    renderer.aoRays = o.aoRays
    renderer.aoRange = o.aoRange
    let camera = o.camera(export)

    let cd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: w, height: h, mipmapped: false)
    cd.usage = [.renderTarget, .shaderRead]
    cd.storageMode = .shared
    let color = device.makeTexture(descriptor: cd)!
    let dd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: renderer.depthFormat, width: w, height: h, mipmapped: false)
    dd.usage = .renderTarget
    dd.storageMode = .private
    let depth = device.makeTexture(descriptor: dd)!

    // Offscreen, the scale applies only when asked for, so old measurements stay comparable.
    let up = Upscaler(device: device, format: .rgba8Unorm_srgb)
    let scaled = o.scaleSet && o.scale < 1 && up.prepare(output: w, h, scale: o.scale)
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = color
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    pass.depthAttachment.texture = depth
    pass.depthAttachment.loadAction = .clear
    pass.depthAttachment.clearDepth = 0
    pass.depthAttachment.storeAction = .dontCare

    let queue = device.makeCommandQueue()!
    var times: [Double] = []
    var stats = FrameStats()
    for _ in 0..<max(1, o.frames) {
        let cb = queue.makeCommandBuffer()!
        var frameStats = FrameStats()
        renderer.encode(cb, pass: scaled ? up.pass() : pass, camera: camera, aspect: Float(w) / Float(h)) { frameStats = $0 }
        if scaled { up.encode(cb, to: color) }
        cb.commit()
        cb.waitUntilCompleted()
        if let e = cb.error { throw e }
        stats = frameStats
        times.append((cb.gpuEndTime - cb.gpuStartTime) * 1000)
    }
    let steady = times.count > 3 ? Array(times.dropFirst(2)).sorted() : times.sorted()
    let median = steady[steady.count / 2]
    print(String(format: "%@ %dx%d%@ k=%d lod=%gm fog=%g shadows=%@ ao=%d: %d sprays, %.1fM leaves, %.0fM triangles; GPU %.2f ms median of %d frames",
                 device.name, w, h, scaled ? String(format: " from %dx%d", up.inputSize.0, up.inputSize.1) : "", renderer.k, renderer.lodDistance, renderer.fogDensity, renderer.shadows ? "on" : "off", renderer.aoRays, stats.sprays,
                 Double(stats.leaves) / 1e6, Double(stats.triangles) / 1e6, median, steady.count))

    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    color.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
    let provider = CGDataProvider(data: Data(bytes) as CFData)!
    let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    guard let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw ExportError(description: "cannot write \(out.path)")
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw ExportError(description: "cannot write \(out.path)") }
    print("wrote \(out.path)")
}
