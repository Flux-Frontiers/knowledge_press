// The interactive window: an MTKView with a fly camera.
//
//   W A S D   walk level    E / Space  up      Q / C  down     Shift  4x faster
//   arrows    look          drag       look    M  mouse-look on / off
//   Esc       stop: let go of every key and leave mouse-look
//   two-finger scroll  look (trackpad); a mouse wheel changes speed
//   - =       slower / faster
//   [ ]       halve / double leaves per spray (k)
//   , .       shrink / grow the full-density distance   0  distance tiers off
//   T         toggle keeping cover when k is small     F  fog: 0.01, 0.02, 0.04, off     V  sprays on / off
//   U         render scale: 50, 67, 75, 100% (MetalFX upscales the rest)
//   Y         upscaler: native, spatial, temporal (default temporal)
//   1 2 3 4   picture level: best, high, balanced, fast     Tab  its panel on / off
//   O         sun shadows on / off     B  ambient occlusion rays: 1, 2, 4, off
//   G         wind on / off (the clock stops while it is off)
//   N         next season: spring, summer, autumn, winter (the game's HUD season button)
//   L         next time of day: dawn, day, noon, dusk, twilight, night (the game's HUD clock)
//   J         lantern trail: to each grove in the tour's order, then off
//   I         guided tour of every grove, in the cart; steer, brake or reverse to take over
//   Z         the tour reads its words aloud: on / off
//   H         back to home  P  print the camera as --eye / --target arguments
//
// Idle: with no input for half a second the view drops to 30 frames a second while the wind
// blows or a beacon blinks, as the game's start screen does (ForestCanvas.tsx StartPace), and
// stops drawing a second later when nothing moves. A hidden window draws nothing. Any input
// brings back the full rate.

import AppKit
import MetalKit
import NativeForest
import SwiftUI
import simd

final class ForestView: MTKView {
    var keys = Set<UInt16>()
    var onKey: ((String) -> Void)?
    var onDrag: ((CGFloat, CGFloat) -> Void)?
    var onScroll: ((CGFloat) -> Void)?
    var onSwipe: ((CGFloat, CGFloat) -> Void)?
    /// Any key, mouse or scroll event, to wake the view from idle.
    var onInput: (() -> Void)?
    /// Mouse-look: the cursor is hidden and held still, and every move turns the camera.
    var mouseLook = false {
        didSet {
            guard mouseLook != oldValue else { return }
            if mouseLook { NSCursor.hide() } else { NSCursor.unhide() }
            CGAssociateMouseAndMouseCursorPosition(mouseLook ? 0 : 1)
        }
    }

    /// Lets go of every key and leaves mouse-look, as the game's input.ts does on blur. A key
    /// released while the window is not key, or while Command is down, sends no keyUp here.
    func releaseAll() {
        keys.removeAll()
        mouseLook = false
    }

    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with e: NSEvent) {
        onInput?()
        if e.keyCode == 53 { releaseAll(); return }   // Esc: let go of every key, leave mouse-look
        // Command shortcuts are the menu's, and their keys' keyUp never comes.
        if e.modifierFlags.contains(.command) { return }
        keys.insert(e.keyCode)
        if !e.isARepeat, let c = e.charactersIgnoringModifiers?.lowercased() { onKey?(c) }
    }
    override func keyUp(with e: NSEvent) { keys.remove(e.keyCode); onInput?() }
    override func flagsChanged(with e: NSEvent) {
        onInput?()
        // With Command down, keys let go send no keyUp: stop rather than run on.
        if e.modifierFlags.contains(.command) { keys.removeAll() }
        if e.modifierFlags.contains(.shift) { keys.insert(56) } else { keys.remove(56) }
    }
    override func mouseDragged(with e: NSEvent) { onInput?(); onDrag?(e.deltaX, e.deltaY) }
    override func mouseMoved(with e: NSEvent) { if mouseLook { onInput?(); onDrag?(e.deltaX, e.deltaY) } }
    override func viewDidMoveToWindow() { window?.acceptsMouseMovedEvents = true }
    /// A trackpad's two-finger scroll turns the camera, like a drag; a mouse wheel changes speed.
    override func scrollWheel(with e: NSEvent) {
        onInput?()
        if e.hasPreciseScrollingDeltas {
            if e.momentumPhase.isEmpty { onSwipe?(-e.scrollingDeltaX, -e.scrollingDeltaY) }
        } else {
            onScroll?(e.scrollingDeltaY)
        }
    }
}

final class ViewerController: NSObject, MTKViewDelegate {
    let renderer: ForestRenderer
    let queue: MTLCommandQueue
    let home: FlyCamera
    var camera: FlyCamera
    var speed: Float = 8
    /// The view from the cart; nil while flying.
    private var ride: Cart.View?
    private var rideView = Cart.View.behind
    let guide: TourGuide
    private(set) lazy var picture = ForestQualityModel(choices: renderer.qualities, current: renderer.quality) { [weak self] in self?.pick($0) }
    /// The quality panel; Tab hides and shows it.
    weak var panel: NSView?
    /// The groves already visited when the tour under way set off.
    private var tourSeen = 0
    /// Radians dragged since the last frame, for the cart's view.
    private var dragged = SIMD2<Float>.zero
    /// Render resolution over the window's; below 1, MetalFX upscales.
    var renderScale: Float = 0.5
    var upscaler: Upscaler?
    var upscaleMode = UpscaleMode.temporal
    /// The scale the last frame actually rendered at (1 when MetalFX could not scale).
    private var shownScale: Float = 1
    weak var view: ForestView?
    weak var window: NSWindow?
    private var last = CACurrentMediaTime()
    private var gpuMs: Double = 0
    private var frameMs: Double = 0
    private var titleAt: Double = 0
    private var stats = FrameStats()
    /// When the last input came; the view idles once it is old enough.
    private var lastInput = CACurrentMediaTime()
    static let fullRate = 120, idleRate = 30

    init(renderer: ForestRenderer, camera: FlyCamera, device: MTLDevice) {
        self.renderer = renderer
        self.camera = camera
        self.home = camera
        guide = TourGuide(map: renderer.export.tour)
        queue = device.makeCommandQueue()!
    }

    func key(_ c: String) {
        switch c {
        case "[": renderer.k = max(1, renderer.k / 2)
        case "]": renderer.k = min(renderer.export.perLeaf, renderer.k * 2)
        case "t": renderer.keepCover.toggle()
        case ",": renderer.lodDistance = max(0, renderer.lodDistance / 1.5)
        case ".": renderer.lodDistance = renderer.lodDistance == 0 ? 5 : renderer.lodDistance * 1.5
        case "0": renderer.lodDistance = 0
        case "1", "2", "3", "4":
            let i = Int(c)! - 1
            if i < renderer.qualities.count { pick(renderer.qualities[i]) }
        case "\t": panel?.isHidden.toggle()
        case "v": renderer.drawSprays.toggle()
        case "o": renderer.shadows.toggle()
        case "g": renderer.wind.toggle()
        case "n":
            let names = renderer.export.looks.map(\.name)
            if let i = names.firstIndex(of: renderer.season) { renderer.applySeason(names[(i + 1) % names.count]) }
            upscaler?.reset = true
        case "l":
            let names = renderer.export.skies.map(\.name)
            if let i = names.firstIndex(of: renderer.time) { renderer.applyTime(names[(i + 1) % names.count]) }
            upscaler?.reset = true
        case "j":
            let genres = renderer.export.trails.map(\.genre)
            let next = (genres.firstIndex { $0 == renderer.trailGrove } ?? -1) + 1
            renderer.trailGrove = next < genres.count ? genres[next] : nil
        case "k":
            // Tonight's real rates, ten times them, then each shower that is up at 20 times its peak.
            let pins = [MeteorPin(), MeteorPin(boost: 10)] + renderer.showersUp.map { MeteorPin(shower: $0, boost: 20) }
            renderer.meteorPin = pins[((pins.firstIndex(of: renderer.meteorPin) ?? -1) + 1) % pins.count]
        case "r": toggleRide()
        case "i": toggleTour()
        case "z": guide.narrate.toggle()
        case "x":
            guard ride != nil else { break }
            let all = Cart.View.allCases
            rideView = all[(all.firstIndex(of: rideView)! + 1) % all.count]
            ride = rideView
        case "b":
            let steps = [1, 2, 4, 0]
            renderer.aoRays = steps[((steps.firstIndex(of: renderer.aoRays) ?? -1) + 1) % steps.count]
        case "m": view?.mouseLook.toggle()
        case "-" where ride != nil: renderer.cart?.brisk = false
        case "=" where ride != nil: renderer.cart?.brisk = true
        case "-": speed = max(0.5, speed / 1.5)
        case "=": speed = min(400, speed * 1.5)
        case "u":
            let steps: [Float] = [0.5, 0.67, 0.75, 1]
            renderScale = steps[((steps.firstIndex(of: renderScale) ?? -1) + 1) % steps.count]
        case "f":
            let steps: [Float] = [0.01, 0.02, 0.04, 0]
            renderer.fogDensity = steps[((steps.firstIndex(of: renderer.fogDensity) ?? 0) + 1) % steps.count]
        case "h":
            camera = home
            if let ride {
                let h = renderer.export.home
                renderer.endTour()
                renderer.placeCart(h.x, h.z, h.yaw)
                renderer.cart?.carry(&camera, ride, dt: .infinity)
            }
            renderer.forgetHistory()
            upscaler?.reset = true
        case "y":
            let all = UpscaleMode.allCases
            upscaleMode = all[(all.firstIndex(of: upscaleMode)! + 1) % all.count]
        case "p":
            let p = camera.position, t = camera.position + camera.forward * 10
            print(String(format: "--eye %.2f %.2f %.2f --target %.2f %.2f %.2f --fov %.0f", p.x, p.y, p.z, t.x, t.y, t.z, camera.fov))
        default: break
        }
    }

    private func pick(_ q: ForestQuality) {
        renderer.apply(q)
        upscaler?.reset = true
        picture.current = q
        wake()
    }

    /// Opens in the cart (`--ride`).
    func start(_ view: Cart.View) {
        rideView = view
        toggleRide()
    }

    /// Into the cart or out of it. It stands where it was left; over 15 m away, it comes to the
    /// camera. Out of it, the camera flies on from where it is.
    private func toggleRide() {
        if ride != nil {
            ride = nil
            renderer.rider = nil
            renderer.endTour()
            camera.fov = home.fov
            return
        }
        guard renderer.hasCart else { return print("no cart in this export; make it again") }
        let p = camera.position
        if renderer.cart.map({ hypotf($0.x - p.x, $0.z - p.z) > 15 }) ?? true { renderer.placeCart(p.x, p.z, camera.yaw) }
        ride = rideView
        dragged = .zero
        renderer.cart?.look = 0
        renderer.cart?.pitch = 0
        renderer.cart?.carry(&camera, rideView, dt: .infinity)
        renderer.forgetHistory()
        upscaler?.reset = true
    }

    /// Sets off on the guided tour, getting into the cart first, or takes the cart back.
    func toggleTour() {
        if renderer.tour != nil { return renderer.endTour() }
        guard renderer.export.tour != nil, renderer.hasCart else { return print("no tour in this export; make it again") }
        if ride == nil { toggleRide() }
        tourSeen = renderer.visited.count
        renderer.startTour()
    }

    /// The held keys as the game reads them (input.ts): W/S drive, A/D steer, Shift boosts, Space
    /// brakes, the arrows look around.
    private func cartInput() -> CartInput {
        let keys = view?.keys ?? []
        func axis(_ plus: UInt16, _ minus: UInt16) -> Float { (keys.contains(plus) ? 1 : 0) - (keys.contains(minus) ? 1 : 0) }
        defer { dragged = .zero }
        return CartInput(throttle: axis(13, 1), steer: axis(0, 2), boost: keys.contains(56), brake: keys.contains(49),
                         look: axis(123, 124), pitch: axis(126, 125), dragLook: dragged.x, dragPitch: dragged.y,
                         dragging: view?.mouseLook == true || NSEvent.pressedMouseButtons & 1 != 0)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { wake() }

    /// Back to the full rate, drawing again if the view had stopped.
    func wake() {
        lastInput = CACurrentMediaTime()
        guard let view, view.window?.occlusionState.contains(.visible) ?? true else { return }
        view.preferredFramesPerSecond = Self.fullRate
        view.isPaused = false
    }

    /// Drops to the idle rate after half a second without input, and stops after a second when
    /// nothing in the scene moves. The temporal upscaler has settled by then.
    private func pace(_ view: MTKView, _ now: Double) {
        let quiet = now - lastInput
        guard self.view?.keys.isEmpty ?? true, quiet > 0.5 else { return }
        if !renderer.wind && !renderer.blinking && !renderer.meteorsFall && quiet > 1.5 {
            view.isPaused = true
            window?.title += "  (paused until input)"
        } else if view.preferredFramesPerSecond != Self.idleRate {
            view.preferredFramesPerSecond = Self.idleRate
        }
    }

    /// A hidden window, minimized or covered, draws nothing.
    func occlusionChanged() {
        guard let view, let window else { return }
        if window.occlusionState.contains(.visible) { wake() } else { view.isPaused = true }
    }

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(now - last, 0.1))
        frameMs = frameMs * 0.9 + (now - last) * 1000 * 0.1
        last = now
        if let ride {
            let before = camera.position, yaw = camera.yaw
            renderer.ride(ride, cartInput(), &camera, dt: dt, busy: guide.speaking)
            // On the tour, coasting, or the view still gliding: not idle yet.
            if renderer.tour != nil || simd_distance(before, camera.position) > 2e-3 || abs(camera.yaw - yaw) > 2e-4 { lastInput = now }
        } else {
            move(dt)
        }
        guide.follow(renderer.tour, seen: tourSeen)
        renderer.lightTree(near: renderer.rider ?? SIMD2(camera.position.x, camera.position.z), dt: dt)
        renderer.stepMeteors(dt)
        if renderer.wind { renderer.windTime += dt }
        pace(view, now)

        guard let drawable = view.currentDrawable, let cb = queue.makeCommandBuffer() else { return }
        let size = view.drawableSize
        let aspect = Float(size.width / max(size.height, 1))
        let report: (FrameStats) -> Void = { [weak self] st in DispatchQueue.main.async { self?.stats = st } }
        guard let up = upscaler else { return }
        up.prepare(output: Int(size.width), Int(size.height), scale: renderScale, mode: upscaleMode)
        shownScale = Float(up.inputSize.0) / Float(max(up.outputSize.0, 1))
        let jitter = up.nextJitter()
        renderer.encode(cb, pass: up.pass(), camera: camera, aspect: aspect, jitter: jitter, size: up.inputSize, onStats: report)
        up.encode(cb, jitter: jitter, to: drawable.texture)
        cb.present(drawable)
        cb.addCompletedHandler { [weak self] cb in
            let ms = (cb.gpuEndTime - cb.gpuStartTime) * 1000
            DispatchQueue.main.async { self?.gpuMs = (self?.gpuMs ?? 0) * 0.9 + ms * 0.1 }
        }
        cb.commit()

        if now - titleAt > 0.25 {
            titleAt = now
            picture.current = renderer.quality
            picture.speed = String(format: "%.0f frames a second, GPU %.1f ms", 1000 / max(frameMs, 0.01), gpuMs)
                + (view.preferredFramesPerSecond == Self.idleRate ? " (idling)" : "")
            window?.title = String(format: "Forest  %@  %@%@%@  %@  %.0f fps  GPU %.1f ms  %.1f m/s  k=%d%@  lod %gm  shadows %@  AO %d  wind %@  %.1fM leaves  %.0fM tris  fog %g  %.0fx%.0f at %.0f%% %@",
                                   renderer.season, renderer.time, renderer.trailGrove.map { "  to \($0)" } ?? "", renderer.meteorPin == MeteorPin() ? "" : "  meteors \(renderer.meteorPin.label)", (renderer.tour == nil ? "" : "  tour") + (guide.narrate ? "  voice on" : ""), 1000 / max(frameMs, 0.01), gpuMs, ride == nil ? speed : abs(renderer.cart?.speed ?? 0), renderer.k, renderer.keepCover ? "" : " thin", renderer.lodDistance, renderer.shadows ? "on" : "off", renderer.aoRays, renderer.wind ? "on" : "off",
                                   Double(stats.leaves) / 1e6, Double(stats.triangles) / 1e6, renderer.fogDensity,
                                   size.width, size.height, shownScale * 100, upscaler?.mode.rawValue ?? "")
        }
    }

    private func move(_ dt: Float) {
        guard let keys = view?.keys, !keys.isEmpty else { return }
        // Arrow keys turn the camera, 1.5 radians a second.
        let turn: Float = 1.5 * dt
        if keys.contains(123) { camera.yaw += turn }
        if keys.contains(124) { camera.yaw -= turn }
        if keys.contains(126) { camera.pitch = min(1.5, camera.pitch + turn) }
        if keys.contains(125) { camera.pitch = max(-1.5, camera.pitch - turn) }
        var d = SIMD3<Float>(0, 0, 0)
        // Walk level: looking up or down does not slow you across the ground.
        let f = SIMD3<Float>(-sinf(camera.yaw), 0, -cosf(camera.yaw)), r = camera.right
        if keys.contains(13) { d += f }          // W
        if keys.contains(1) { d -= f }           // S
        if keys.contains(2) { d += r }           // D
        if keys.contains(0) { d -= r }           // A
        if keys.contains(14) || keys.contains(49) { d.y += 1 }   // E, Space
        if keys.contains(12) || keys.contains(8) { d.y -= 1 }    // Q, C
        guard simd_length(d) > 0 else { return }
        let boost: Float = keys.contains(56) ? 4 : 1
        camera.position += simd_normalize(d) * speed * boost * dt
        // The ground is flat at y = 0: fly anywhere above it, never through it.
        camera.position.y = max(camera.position.y, FlyCamera.minHeight)
    }

    func drag(_ dx: CGFloat, _ dy: CGFloat) {
        if ride != nil {
            dragged -= SIMD2(Float(dx), Float(dy)) * 0.0042
            return
        }
        camera.yaw -= Float(dx) * 0.004
        camera.pitch = max(-1.5, min(1.5, camera.pitch - Float(dy) * 0.004))
    }

    func scroll(_ dy: CGFloat) {
        speed = max(0.5, min(400, speed * powf(1.1, Float(dy) / 4)))
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var controller: ViewerController!
    let device: MTLDevice
    let export: ForestExport
    let options: Options

    init(device: MTLDevice, export: ForestExport, options: Options) {
        self.device = device
        self.export = export
        self.options = options
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        let view = ForestView(frame: NSRect(x: 0, y: 0, width: 1600, height: 900), device: device)
        view.colorPixelFormat = .bgra8Unorm_srgb
        view.depthStencilPixelFormat = .invalid   // the forest renders offscreen with its own depth
        view.clearDepth = 0
        view.preferredFramesPerSecond = ViewerController.fullRate
        view.framebufferOnly = false   // the upscaler copies into the drawable
        let renderer: ForestRenderer
        do {
            renderer = try ForestRenderer(device: device, export: export, k: options.k, lighting: options.lighting)
        } catch { fail("renderer: \(error)") }
        options.apply(renderer)
        renderer.keepCover = options.keepCover
        renderer.lodDistance = options.lod
        renderer.shadows = options.shadows
        renderer.aoRays = options.aoRays
        renderer.skyFromGrid = options.skyGrid
        renderer.aoRange = options.aoRange
        if let q = options.quality {
            guard renderer.qualities.contains(q) else { fail("--quality \(q.rawValue): this GPU has no ray-tracing hardware") }
            renderer.apply(q)
        }
        controller = ViewerController(renderer: renderer, camera: options.camera(export), device: device)
        controller.view = view
        // By default render at the display's point resolution: half on a Retina screen, full on a 1x one.
        controller.renderScale = options.scaleSet ? options.scale : Float(1 / (NSScreen.main?.backingScaleFactor ?? 2))
        do {
            controller.upscaler = try Upscaler(device: device, presentFormat: view.colorPixelFormat)
        } catch { fail("upscaler: \(error)") }
        if let m = options.upscale { controller.upscaleMode = m }
        if let ride = options.ride { controller.start(ride) }
        if options.tour { controller.toggleTour() }
        let overlay = TourOverlayView(rootView: TourOverlay(guide: controller.guide))
        overlay.sizingOptions = []   // the card never sizes the window
        overlay.frame = view.bounds
        overlay.autoresizingMask = [.width, .height]
        view.addSubview(overlay)
        let panel = NSHostingView(rootView: ForestQualityPanel(model: controller.picture))
        panel.frame = NSRect(origin: .zero, size: panel.fittingSize)
        panel.setFrameOrigin(NSPoint(x: view.bounds.maxX - panel.frame.width - 16, y: view.bounds.maxY - panel.frame.height - 16))
        panel.autoresizingMask = [.minXMargin, .minYMargin]
        view.addSubview(panel)
        controller.panel = panel
        view.delegate = controller
        view.onKey = { [weak self] in self?.controller.key($0) }
        view.onDrag = { [weak self] in self?.controller.drag($0, $1) }
        view.onScroll = { [weak self] in self?.controller.scroll($0) }
        view.onSwipe = { [weak self] in self?.controller.drag($0, $1) }
        view.onInput = { [weak self] in self?.controller.wake() }

        window = NSWindow(contentRect: view.frame, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        window.contentView = view
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        controller.window = window
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window,
                                               queue: .main) { [weak self] _ in self?.controller.occlusionChanged() }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window,
                                               queue: .main) { _ in view.releaseAll() }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
}

func runWindow(_ device: MTLDevice, _ export: ForestExport, _ options: Options) {
    srand48(Int(Date().timeIntervalSince1970))   // other meteors every run
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    // A main menu with Quit, so Cmd-Q works.
    let menu = NSMenu(), appItem = NSMenuItem()
    menu.addItem(appItem)
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: "Quit Forest Viewer", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    appItem.submenu = appMenu
    app.mainMenu = menu
    let delegate = AppDelegate(device: device, export: export, options: options)
    app.delegate = delegate
    app.run()
}
