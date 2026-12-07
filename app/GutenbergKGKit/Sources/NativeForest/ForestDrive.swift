// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The forest as the app runs it: one long-lived view, always in the lantern cart, driven with the
// game's keys (input.ts, ForestApp.tsx).
//
//   W S  drive     A D  steer     Shift  boost     Space  brake     arrows, drag  look
//   C  next view   H  home        Q  guided tour   Z  the tour reads aloud
//
// Every other key goes to `onKey`. Idle, it paces itself as app/ForestViewer does: 30 frames a
// second after half a second without input, none once nothing moves, and none while it is hidden.

import AppKit
import MetalKit
import simd

@MainActor
public final class ForestDrive: NSObject, MTKViewDelegate {
    public let view: ForestMetalView
    public let guide: TourGuide
    /// The cart's x, z and speed, told about every 0.08 s while the forest is drawn, as the game does.
    public var onPose: ((Float, Float, Float) -> Void)?
    /// A key the drive does not use itself, by key code.
    public var onKey: ((UInt16) -> Void)?

    private let renderer: ForestRenderer
    private let upscaler: Upscaler
    private let queue: MTLCommandQueue
    private var camera = FlyCamera()
    private var cartView = Cart.View.behind
    private var dragged = SIMD2<Float>.zero
    /// The groves already visited when the tour under way set off.
    private var tourSeen = 0
    private var last = CACurrentMediaTime()
    private var lastInput = CACurrentMediaTime()
    private var poseAt = 0.0
    #if DEBUG
        private var gpuMs = 0.0, frames = 0, reportAt = CACurrentMediaTime()
    #endif

    /// Reads a forest export and builds its renderer, off the main thread.
    ///
    /// :param dir: The export's folder, holding `manifest.json`.
    public static func load(dir: URL) async throws -> ForestDrive {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw ExportError(description: "no Metal device")
        }
        srand48(Int(Date().timeIntervalSince1970))   // other meteors every run
        let (renderer, upscaler) = try await Task.detached(priority: .userInitiated) {
            let export = try ForestExport(dir: dir)
            let renderer = try ForestRenderer(device: device, export: export, k: export.perLeaf)
            guard renderer.hasCart else { throw ExportError(description: "this export has no cart") }
            return (renderer, try Upscaler(device: device, presentFormat: .bgra8Unorm_srgb))
        }.value
        return ForestDrive(renderer, upscaler, queue, device)
    }

    private init(_ renderer: ForestRenderer, _ upscaler: Upscaler, _ queue: MTLCommandQueue, _ device: MTLDevice) {
        (self.renderer, self.upscaler, self.queue) = (renderer, upscaler, queue)
        guide = TourGuide(map: renderer.export.tour)
        view = ForestMetalView(frame: .zero, device: device)
        super.init()
        renderer.aoRays = 1
        renderer.fogDensity = 0.01
        goHome()
        view.isPaused = true
        view.delegate = self
        view.onKey = { [weak self] _, code in self?.key(code) }
        view.onDrag = { [weak self] in self?.drag($0, $1) }
        view.onSwipe = { [weak self] in self?.drag($0, $1) }
        view.onInput = { [weak self] in self?.wake() }
        view.onShown = { [weak self] shown in
            guard let self else { return }
            if shown { self.wake() } else if self.view.window == nil { self.guide.hush() }
        }
    }

    /// Puts the cart down somewhere, at rest, with the camera behind it. Ends a tour.
    public func jump(x: Float, z: Float, yaw: Float) {
        renderer.endTour()
        renderer.placeCart(x, z, yaw)
        renderer.cart?.carry(&camera, cartView, dt: .infinity)
        renderer.forgetHistory()
        upscaler.reset = true
        wake()
    }

    public var home: (x: Float, z: Float, yaw: Float) { renderer.export.home }
    public var touring: Bool { renderer.tour != nil }

    private func goHome() {
        renderer.trailGrove = nil
        jump(x: home.x, z: home.z, yaw: home.yaw)
    }

    private func key(_ code: UInt16) {
        switch code {
        case 8:   // C
            let all = Cart.View.allCases
            cartView = all[(all.firstIndex(of: cartView)! + 1) % all.count]
        case 4: goHome()   // H
        case 12:   // Q
            if touring { return renderer.endTour() }
            tourSeen = renderer.visited.count
            renderer.startTour()
        case 6: guide.narrate.toggle()   // Z
        default: onKey?(code)
        }
    }

    private func drag(_ dx: CGFloat, _ dy: CGFloat) { dragged -= SIMD2(Float(dx), Float(dy)) * 0.0042 }

    /// Back to the full rate, drawing again if the view had stopped.
    private func wake() {
        lastInput = CACurrentMediaTime()
        guard view.isShown else { return }
        view.preferredFramesPerSecond = ForestMetalView.fullRate
        view.isPaused = false
    }

    private func pace(_ now: Double) {
        let quiet = now - lastInput
        guard view.keys.isEmpty, quiet > 0.5 else { return }
        if !renderer.wind && !renderer.blinking && !renderer.meteorsFall && quiet > 1.5 {
            view.isPaused = true
        } else if view.preferredFramesPerSecond != ForestMetalView.idleRate {
            view.preferredFramesPerSecond = ForestMetalView.idleRate
        }
    }

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { wake() }

    public func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(now - last, 0.1))
        last = now
        let before = camera.position, yaw = camera.yaw
        renderer.ride(cartView, self.view.cartInput(dragged: dragged), &camera, dt: dt, busy: guide.speaking)
        dragged = .zero
        // On the tour, coasting, or the view still gliding: not idle yet.
        if touring || simd_distance(before, camera.position) > 2e-3 || abs(camera.yaw - yaw) > 2e-4 { lastInput = now }
        guide.follow(renderer.tour, seen: tourSeen)
        if let c = renderer.cart {
            renderer.lightTree(near: SIMD2(c.x, c.z), dt: dt)
            if now - poseAt > 0.08 {
                poseAt = now
                onPose?(c.x, c.z, c.speed)
            }
        }
        renderer.stepMeteors(dt)
        if renderer.wind { renderer.windTime += dt }
        pace(now)

        let size = view.drawableSize
        guard size.width > 0, size.height > 0, let drawable = view.currentDrawable, let cb = queue.makeCommandBuffer() else { return }
        // Render at the display's point resolution: half on a Retina screen, full on a 1x one.
        upscaler.prepare(output: Int(size.width), Int(size.height), scale: Float(1 / (view.window?.backingScaleFactor ?? 2)), mode: .temporal)
        let jitter = upscaler.nextJitter()
        renderer.encode(cb, pass: upscaler.pass(), camera: camera, aspect: Float(size.width / size.height), jitter: jitter,
                        size: upscaler.inputSize, onStats: { _ in })
        upscaler.encode(cb, jitter: jitter, to: drawable.texture)
        cb.present(drawable)
        #if DEBUG
            cb.addCompletedHandler { [weak self] cb in
                let ms = (cb.gpuEndTime - cb.gpuStartTime) * 1000
                DispatchQueue.main.async { self?.timed(ms, size) }
            }
        #endif
        cb.commit()
    }

    #if DEBUG
        /// With `-ForestTiming YES`, prints the frame rate and mean GPU time every five seconds.
        private func timed(_ ms: Double, _ size: CGSize) {
            gpuMs += ms
            frames += 1
            let now = CACurrentMediaTime()
            guard now - reportAt > 5 else { return }
            if UserDefaults.standard.bool(forKey: "ForestTiming") {
                print(String(format: "[forest] %.0f fps, GPU %.2f ms, %.0fx%.0f from %dx%d", Double(frames) / (now - reportAt), gpuMs / Double(frames),
                             size.width, size.height, upscaler.inputSize.0, upscaler.inputSize.1))
            }
            (gpuMs, frames, reportAt) = (0, 0, now)
        }
    #endif
}
