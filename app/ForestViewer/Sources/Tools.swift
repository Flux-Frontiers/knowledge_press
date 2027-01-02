// Command-line modes: --check (composition against flattenSprays) and --snapshot (offscreen PNG plus GPU time).

import CoreGraphics
import Foundation
import ImageIO
import Metal
import NativeForest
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
    let renderer = try ForestRenderer(device: device, export: export, k: o.k, lighting: o.lighting, leafShapes: o.leafBuckets)
    o.apply(renderer)
    renderer.keepCover = o.keepCover
    renderer.lodDistance = o.lod
    renderer.shadows = o.shadows
    renderer.aoRays = o.aoRays
    renderer.skyFromGrid = o.skyGrid
    renderer.aoRange = o.aoRange
    if let q = o.quality {
        guard renderer.qualities.contains(q) else { fail("--quality \(q.rawValue): this GPU has no ray-tracing hardware") }
        renderer.apply(q)
    }
    var camera = o.camera(export)
    if let t = o.drones {
        renderer.droneStill = o.still
        guard let shot = renderer.droneCamera(t) else { fail("--drones: no landing field in this export; make it again") }
        renderer.droneTime = t
        if o.eye == nil { camera = shot }
    }
    if let ride = o.ride {
        guard renderer.hasCart else { fail("--ride: no cart in this export; make it again") }
        renderer.placeCart(camera.position.x, camera.position.z, camera.yaw)
        renderer.cart?.carry(&camera, ride, dt: .infinity)
        if o.tour {
            guard export.tour != nil else { fail("--tour: no tour in this export; make it again") }
            renderer.startTour()
        }
        let guide = TourGuide(map: export.tour)
        var frame = 0
        guide.log = { print(String(format: "%6.1f s  ", Double(frame) / 60) + $0) }
        while frame < Int(o.after * 60) {
            renderer.ride(ride, o.drive, &camera, dt: 1.0 / 60)
            guide.follow(renderer.tour, seen: 0)
            frame += 1
        }
    }

    let cd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: w, height: h, mipmapped: false)
    cd.usage = [.renderTarget, .shaderRead]
    cd.storageMode = .shared
    let color = device.makeTexture(descriptor: cd)!

    // Offscreen, the scale applies only when asked for, so old measurements stay comparable.
    // A scaled snapshot is temporal unless --upscale says otherwise; its frames jitter and accumulate.
    let up = try Upscaler(device: device, presentFormat: .rgba8Unorm_srgb)
    if o.flipJitter { up.jitterSign = -1 }
    up.prepare(output: w, h, scale: o.scaleSet ? o.scale : 1, mode: o.upscale ?? .temporal)

    let queue = device.makeCommandQueue()!
    var times: [Double] = []
    var stats = FrameStats()
    renderer.forestLit = o.christmas
    if let t = o.newYear {
        // One face looks at the camera.
        renderer.yearSign = (Calendar.current.component(.year, from: Date()) + 1, t, atan2f(camera.position.x, camera.position.z), .infinity)
    }
    if let t = o.fireworks {
        renderer.launchFireworks(shells: 5, from: camera)
        renderer.stepFireworks(t)
        renderer.stepFireworks(0)
    }
    if let age = o.strike { renderer.storm.pin(age: Double(age), toward: Double(atan2f(camera.forward.z, camera.forward.x)), eyeY: Double(camera.position.y)) }
    for _ in 0..<max(1, o.frames) {
        renderer.stepFalling(1.0 / 60)
        camera.position += camera.forward * o.dolly
        camera.yaw += o.pan * .pi / 180
        // Rides at 60 frames a second, as the wind's clock below.
        if let ride = o.ride { renderer.ride(ride, o.drive, &camera, dt: 1.0 / 60) }
        renderer.lightTree(near: renderer.rider ?? SIMD2(camera.position.x, camera.position.z), dt: .infinity)
        renderer.stepMeteors(1.0 / 60)
        // The wind's clock runs at 60 frames a second, so stills and timings repeat.
        if renderer.wind { renderer.windTime += 1.0 / 60 }
        let cb = queue.makeCommandBuffer()!
        var frameStats = FrameStats()
        let jitter = up.nextJitter()
        let slot = renderer.encode(cb, pass: up.pass(), camera: camera, aspect: Float(w) / Float(h), jitter: jitter, size: up.inputSize) { frameStats = $0 }
        up.encode(cb, jitter: jitter, to: color)
        cb.commit()
        cb.waitUntilCompleted()
        if let e = cb.error { throw e }
        if o.noLeafDraw { FileHandle.standardError.write((renderer.bucketCounts(slot: slot).joined(separator: "\n") + "\n").data(using: .utf8)!) }
        stats = frameStats
        times.append((cb.gpuEndTime - cb.gpuStartTime) * 1000)
    }
    let steady = times.count > 3 ? Array(times.dropFirst(2)).sorted() : times.sorted()
    let median = steady[steady.count / 2]
    print(String(format: "%@ %dx%d%@ k=%d lod=%gm fog=%g shadows=%@ ao=%d wind=%@: %d sprays, %.1fM leaves, %.0fM triangles; GPU %.2f ms median of %d frames, worst %.2f, first %.2f",
                 device.name, w, h, up.mode == .native ? "" : String(format: " from %dx%d %@", up.inputSize.0, up.inputSize.1, up.mode.rawValue), renderer.k, renderer.lodDistance, renderer.fogDensity, renderer.shadows ? "on" : "off", renderer.aoRays, renderer.wind ? "on" : "off", stats.sprays,
                 Double(stats.leaves) / 1e6, Double(stats.triangles) / 1e6, median, steady.count, steady.last!, times[0]))

    if let c = renderer.cart { print(String(format: "cart %.4f %.4f yaw %.4f speed %.4f lift %.4f", c.x, c.z, c.yaw, c.speed, c.lift)) }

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
