// The bare test of the native forest on an iPad.
//
//   left half, drag   drive the cart (up, down, left, right)
//   right half, drag  look around
//   the buttons       picture level; Tour drives itself
//
// Launched with --bench it measures every picture level at home and in the grove slowest at
// Balanced, then five minutes of the tour, and writes Documents/bench.txt and standard output.

import MetalKit
import NativeForest
import UIKit
import simd

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ app: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = SceneDelegate.self
        return c
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        UIApplication.shared.isIdleTimerDisabled = true
        window = UIWindow(windowScene: scene)
        let bare = CommandLine.arguments.contains("--bench") || CommandLine.arguments.contains("--bare")
        window!.rootViewController = bare ? ForestController() : DriveController()
        window!.makeKeyAndVisible()
    }
}

/// What the app holds in memory, MB: the figure iOS kills it by.
func footprint() -> Double {
    var info = task_vm_info_data_t()
    var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let r = withUnsafeMutablePointer(to: &info) { p in
        p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) }
    }
    return r == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
}

func heat() -> String {
    switch ProcessInfo.processInfo.thermalState {
    case .nominal: "nominal"
    case .fair: "fair"
    case .serious: "serious"
    case .critical: "critical"
    @unknown default: "?"
    }
}

final class ForestController: UIViewController, MTKViewDelegate {
    private let mtk = MTKView(), label = UILabel()
    private let levels = UISegmentedControl(), leaves = UISegmentedControl(), tourButton = UIButton(type: .system), fadeButton = UIButton(type: .system), simpleButton = UIButton(type: .system)
    private var queue: MTLCommandQueue!
    private var renderer: ForestRenderer!
    private var upscaler: Upscaler!
    private var camera = FlyCamera()
    /// The benchmark holds the camera still; otherwise it rides the cart.
    private var still = false
    private var stick = SIMD2<Float>.zero, dragged = SIMD2<Float>.zero
    private var sticks: UITouch?, looks: UITouch?, stickFrom = CGPoint.zero
    private var last = CACurrentMediaTime(), shownAt = 0.0
    /// GPU milliseconds and completion times since the last `take`. Main thread only.
    private var gpu: [Double] = [], since = CACurrentMediaTime()
    private var log: FileHandle?

    override func viewDidLoad() {
        super.viewDidLoad()
        mtk.frame = view.bounds
        mtk.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mtk.isUserInteractionEnabled = false
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .black
        view.addSubview(mtk)
        label.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        label.textColor = .white
        label.backgroundColor = UIColor(white: 0, alpha: 0.5)
        label.numberOfLines = 0
        label.text = " Loading the forest... "
        levels.backgroundColor = UIColor(white: 1, alpha: 0.4)
        tourButton.setTitle("Tour", for: .normal)
        let controls = UIStackView(arrangedSubviews: [levels, leaves, fadeButton, simpleButton, tourButton])
        controls.spacing = 12
        controls.alignment = .center
        let bar = UIStackView(arrangedSubviews: [label, controls])
        bar.axis = .vertical
        bar.spacing = 6
        bar.alignment = .center
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        NSLayoutConstraint.activate([bar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
                                     bar.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                                     bar.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -16)])
        Task { await load() }
    }

    override var prefersStatusBarHidden: Bool { true }

    private func say(_ s: String) {
        print(s)
        fflush(stdout)
        log?.write((s + "\n").data(using: .utf8)!)
    }

    private func load() async {
        let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("bench.txt")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        log = try? FileHandle(forWritingTo: file)
        guard let device = MTLCreateSystemDefaultDevice(), let dir = Bundle.main.url(forResource: "NativeForest", withExtension: nil) else {
            return say("no Metal device or no export")
        }
        say("\(device.name), apple9 \(device.supportsFamily(.apple9)), ray tracing \(device.supportsRaytracing), "
            + "\(ProcessInfo.processInfo.physicalMemory / 1_048_576) MB RAM, \(Int(os_proc_available_memory() / 1_048_576)) MB allowed")
        let start = Date()
        do {
            (renderer, upscaler) = try await Task.detached(priority: .userInitiated) {
                let export = try ForestExport(dir: dir)
                return (try ForestRenderer(device: device, export: export, k: export.perLeaf, leafShapes: true),
                        try Upscaler(device: device, presentFormat: .bgra8Unorm_srgb))
            }.value
        } catch { return say("FAILED: \(error)") }
        say(String(format: "loaded in %.1f s, %.0f MB, levels: %@", Date().timeIntervalSince(start), footprint(), renderer.qualities.map(\.rawValue).joined(separator: " ")))
        renderer.fogDensity = 0.01
        renderer.fadeLeaves = true
        renderer.simpleLeaves = true
        renderer.apply(renderer.qualities[0])
        for (i, q) in renderer.qualities.enumerated() {
            levels.insertSegment(action: UIAction(title: q.name) { [weak self] _ in self?.pick(q) }, at: i, animated: false)
        }
        levels.selectedSegmentIndex = renderer.qualities.count - 1
        pick(renderer.qualities.last!)
        // The game's Leaf complexity: High, one spray in two, is where touch devices start.
        leaves.backgroundColor = levels.backgroundColor
        for (i, (name, share)) in [("Leaves: Medium", Float(0.25)), ("High", 0.5), ("Ultra", 1)].enumerated() {
            leaves.insertSegment(action: UIAction(title: name) { [weak self] _ in self?.renderer.leafComplexity = share }, at: i, animated: false)
        }
        leaves.selectedSegmentIndex = 1
        renderer.leafComplexity = 0.5
        tourButton.addAction(UIAction { [weak self] _ in
            guard let r = self?.renderer else { return }
            if r.tour == nil { r.startTour() } else { r.endTour() }
        }, for: .touchUpInside)
        simpleButton.setTitle("Simple: on", for: .normal)
        simpleButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.renderer.simpleLeaves.toggle()
            self.simpleButton.setTitle(self.renderer.simpleLeaves ? "Simple: on" : "Simple: off", for: .normal)
        }, for: .touchUpInside)
        fadeButton.setTitle("Smooth: on", for: .normal)
        fadeButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.renderer.fadeLeaves.toggle()
            self.fadeButton.setTitle(self.renderer.fadeLeaves ? "Smooth: on" : "Smooth: off", for: .normal)
        }, for: .touchUpInside)
        goHome()
        queue = device.makeCommandQueue()
        mtk.device = device
        mtk.colorPixelFormat = .bgra8Unorm_srgb
        mtk.depthStencilPixelFormat = .invalid
        mtk.framebufferOnly = false
        mtk.preferredFramesPerSecond = 120
        mtk.delegate = self
        if CommandLine.arguments.contains("--bench") { await bench() }
    }

    private func pick(_ q: ForestQuality) {
        renderer.apply(q)
        renderer.forgetHistory()
        upscaler.reset = true
        levels.selectedSegmentIndex = renderer.qualities.firstIndex(of: q) ?? 0
    }

    private func goHome() {
        let h = renderer.export.home
        renderer.endTour()
        renderer.placeCart(h.x, h.z, h.yaw)
        renderer.cart?.carry(&camera, .behind, dt: .infinity)
    }

    // MARK: benchmark

    private func take() -> (median: Double, p95: Double, fps: Double) {
        let now = CACurrentMediaTime(), s = gpu.sorted()
        defer { gpu = []; since = now }
        guard !s.isEmpty else { return (-1, -1, 0) }
        return (s[s.count / 2], s[s.count * 95 / 100], Double(s.count) / (now - since))
    }

    private func measure(_ settle: Double, _ seconds: Double) async -> (median: Double, p95: Double, fps: Double) {
        try? await Task.sleep(for: .seconds(settle))
        _ = take()
        try? await Task.sleep(for: .seconds(seconds))
        return take()
    }

    private func line(_ name: String, _ m: (median: Double, p95: Double, fps: Double)) {
        say(String(format: "%@: GPU %.1f ms median, %.1f p95, %.0f fps, %.0f MB (%.0f MB left), heat %@", name, m.median, m.p95, m.fps,
                   footprint(), Double(os_proc_available_memory()) / 1_048_576, heat() + (ProcessInfo.processInfo.isLowPowerModeEnabled ? ", LOW POWER MODE" : "")))
    }

    private func stand(_ at: SIMD2<Float>) {
        still = true
        let out = simd_normalize(at)
        camera = FlyCamera(eye: SIMD3(at.x, 1.7, at.y), target: SIMD3(at.x + out.x * 10, 2.7, at.y + out.y * 10), fov: 55)
        renderer.rider = at
        renderer.forgetHistory()
        upscaler.reset = true
    }

    private func bench() async {
        let size = mtk.drawableSize
        say("drawable \(Int(size.width))x\(Int(size.height)), rendered at 50%")
        let places = [("home", nil)] + ["science-fiction", "american-literature", "horror"].map { g in (g, renderer.export.trails.first { $0.genre == g }?.at) }
        let settings: [(ForestQuality, Float, Bool)] = [(.balanced, 1, false), (.balanced, 0.5, false), (.balanced, 0.5, true), (.fast, 0.5, false), (.fast, 0.5, true)]
        for (name, at) in places {
            if let at { stand(at) }
            for (q, share, simple) in settings {
                pick(q)
                renderer.leafComplexity = share
                renderer.simpleLeaves = simple
                line("\(name), \(q.rawValue), leaves \(share), simple \(simple ? "on" : "off")", await measure(2, 4))
            }
        }
        still = false
        for (q, share, simple) in [(ForestQuality.balanced, Float(0.5), false), (.balanced, 0.5, true), (.fast, 0.5, true)] {
            pick(q)
            renderer.leafComplexity = share
            renderer.simpleLeaves = simple
            goHome()
            renderer.startTour()
            for i in 1...4 { line("tour, \(q.rawValue), leaves \(share), simple \(simple ? "on" : "off"), \(i * 15) s", await measure(0, 15)) }
        }
        renderer.simpleLeaves = true
        leaves.selectedSegmentIndex = 1
        goHome()
        say("DONE")
    }

    // MARK: drawing

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime(), dt = Float(min(now - last, 0.1))
        last = now
        if !still {
            let input = CartInput(throttle: stick.y, steer: stick.x, dragLook: dragged.x, dragPitch: dragged.y, dragging: looks != nil)
            dragged = .zero
            renderer.ride(.behind, input, &camera, dt: dt)
        }
        renderer.lightTree(near: renderer.rider ?? SIMD2(camera.position.x, camera.position.z), dt: dt)
        renderer.stepMeteors(dt)
        renderer.windTime += dt
        guard let drawable = view.currentDrawable, let cb = queue.makeCommandBuffer() else { return }
        let size = view.drawableSize
        upscaler.prepare(output: Int(size.width), Int(size.height), scale: 0.5, mode: .temporal)
        let jitter = upscaler.nextJitter()
        renderer.encode(cb, pass: upscaler.pass(), camera: camera, aspect: Float(size.width / max(size.height, 1)), jitter: jitter, size: upscaler.inputSize)
        upscaler.encode(cb, jitter: jitter, to: drawable.texture)
        cb.present(drawable)
        cb.addCompletedHandler { [weak self] cb in
            let ms = (cb.gpuEndTime - cb.gpuStartTime) * 1000, error = cb.error
            DispatchQueue.main.async {
                self?.gpu.append(ms)
                if let error { self?.say("GPU error: \(error)") }
            }
        }
        cb.commit()
        if now - shownAt > 0.5 {
            shownAt = now
            let bench = CommandLine.arguments.contains("--bench")
            let n = Array(gpu.suffix(30)).sorted()
            let ms = n.isEmpty ? 0 : n[n.count / 2]
            let fps = bench ? "" : String(format: " %.0f fps", take().fps)
            label.text = String(format: "%@ GPU %.1f ms  %.0f MB  %@  %@ ", fps, ms, footprint(), heat(), upscaler.mode.rawValue)
        }
    }

    // MARK: touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: view)
            if p.x < view.bounds.midX, sticks == nil { (sticks, stickFrom) = (t, p) } else if looks == nil { looks = t }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: view)
            if t === sticks {
                func axis(_ d: CGFloat) -> Float { max(-1, min(1, Float(d) / 80)) }
                stick = SIMD2(axis(stickFrom.x - p.x), axis(stickFrom.y - p.y))
            } else if t === looks {
                let q = t.previousLocation(in: view)
                dragged -= SIMD2(Float(p.x - q.x), Float(p.y - q.y)) * 0.0042
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            if t === sticks { sticks = nil; stick = .zero }
            if t === looks { looks = nil }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { touchesEnded(touches, with: event) }
}
