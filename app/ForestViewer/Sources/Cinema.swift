// The movie maker (--cinema): draw a path on the map, set the light and the weather, watch it fly,
// and film it.
//
// The view is the window's forest at its live speed. It shows the path's camera while the path plays
// or the playhead is moved, and flies free again as soon as a key or a drag moves it. Movie.swift
// films the same path, slowly, with every leaf.

import AppKit
import MetalKit
import NativeForest
import SwiftUI
import UniformTypeIdentifiers
import simd

/// The moment of the shot the view shows. On its own, so that playing redraws only what follows it.
final class Playhead: ObservableObject {
    @Published var time: Float = 0
}

@MainActor
final class Cinema: NSObject, ObservableObject, MTKViewDelegate {
    struct Filming { var done = 0; let frames: Int; let start = Date(); var cancelled = false }

    @Published var shot: Shot { didSet { if shot != oldValue { changed(from: oldValue) } } }
    /// The point being worked on, by its place in the path.
    @Published var picked: Int?
    @Published private(set) var playing = false
    /// The view is the path's camera rather than one flying free.
    @Published private(set) var onPath = false
    @Published private(set) var filming: Filming?
    @Published private(set) var lastFilm: URL?
    @Published private(set) var file: URL?
    let playhead = Playhead()
    private(set) var flight: Flight?
    private(set) var camera: FlyCamera
    let places: Places
    let renderer: ForestRenderer
    let view: ForestMetalView
    weak var window: NSWindow?
    /// The map and the timeline, told to draw again when the camera moves.
    var onMove: [() -> Void] = []

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let upscaler: Upscaler
    private var speed: Float = 12
    private var last = CACurrentMediaTime(), lastInput = CACurrentMediaTime()
    private var saved: Shot
    private var undos: [Shot] = [], redos: [Shot] = []
    private var changedAt = 0.0, undoing = false

    init(_ device: MTLDevice, _ export: ForestExport, _ shot: Shot?, _ file: URL?) throws {
        self.device = device
        renderer = try ForestRenderer(device: device, export: export, k: export.perLeaf, leafShapes: true)
        places = try Places(export)
        view = ForestMetalView(frame: NSRect(x: 0, y: 0, width: 960, height: 540), device: device)
        upscaler = try Upscaler(device: device, presentFormat: view.colorPixelFormat)
        guard let queue = device.makeCommandQueue() else { throw ExportError(description: "no Metal queue") }
        self.queue = queue
        let first = shot ?? Self.fresh(renderer)
        self.shot = first
        self.file = file
        saved = first
        flight = Flight(first)
        camera = options.camera(export)
        super.init()
        // Leaves thin smoothly in the view, as in a draft.
        (renderer.fadeLeaves, renderer.simpleLeaves) = (true, true)
        try self.shot.apply(renderer)
        self.shot.light(renderer, at: 0)
        view.delegate = self
        view.onInput = { [weak self] in self?.wake() }
        view.onShown = { [weak self] in if $0 { self?.wake() } }
        view.onDrag = { [weak self] in self?.look($0, $1) }
        view.onSwipe = { [weak self] in self?.look($0, $1) }
        view.onScroll = { [weak self] dy in self.map { $0.speed = max(0.5, min(400, $0.speed * powf(1.1, Float(dy) / 4))) } }
        view.onKey = { [weak self] c, code in
            switch c {
            case "p": self?.togglePlay()
            case "-": self.map { $0.speed = max(0.5, $0.speed / 1.5) }
            case "=": self.map { $0.speed = min(400, $0.speed * 1.5) }
            case _ where code == 36: self?.addView()
            default: break
            }
        }
        if flight != nil { seek(0) }
    }

    /// A shot with no path, tonight's dusk here and the levels this Mac has.
    private static func fresh(_ r: ForestRenderer) -> Shot {
        var s = Shot()
        s.season = r.season
        s.quality = (r.qualities.first ?? .fast).rawValue
        s.set(.dusk, on: Date())
        return s
    }

    // MARK: The shot

    private func changed(from old: Shot) {
        let now = CACurrentMediaTime()
        if !undoing {
            // A drag or a slider is one step.
            if now - changedAt > 0.5 || undos.isEmpty { undos.append(old) }
            redos = []
        }
        changedAt = now
        flight = Flight(shot)
        if let p = picked, p >= shot.points.count { picked = shot.points.isEmpty ? nil : shot.points.count - 1 }
        do { try shot.apply(renderer) } catch { say("That cannot be shown", error) }
        if shot.sky != old.sky || shot.rate != old.rate { shot.light(renderer, at: playhead.time) }
        // A change of the light or the season is a cut; a slider is not.
        if shot.season != old.season || shot.sky != old.sky || shot.quality != old.quality { upscaler.reset = true }
        playhead.time = min(playhead.time, shot.duration)
        if flight == nil { (playing, onPath) = (false, false) }
        window?.isDocumentEdited = shot != saved
        wake()
        moved()
    }

    func undo() { step(from: &undos, to: &redos) }
    func redo() { step(from: &redos, to: &undos) }
    private func step(from: inout [Shot], to: inout [Shot]) {
        guard filming == nil, let s = from.popLast() else { return NSSound.beep() }
        to.append(shot)
        undoing = true
        shot = s
        undoing = false
        changedAt = 0
    }

    /// Adds a point after the one picked, or at the end, and picks it.
    func add(_ p: Shot.Point, after: Int? = nil) {
        guard filming == nil else { return }
        let i = min((after ?? shot.points.count - 1) + 1, shot.points.count)
        shot.points.insert(p, at: i)
        picked = i
    }

    /// A point on the ground plan, like the one before it otherwise.
    func point(at p: SIMD2<Float>, after: Int? = nil) -> Shot.Point {
        var new = Shot.Point(at: [0, 8, 0])
        if let before = after ?? shot.points.indices.last { new = shot.points[before]; new.id = UUID(); new.speed = 1 }
        (new.at.x, new.at.z) = (p.x, p.y)
        return new
    }

    /// Puts where the view is now, and all of the way it looks, into the path at the playhead.
    func addView() {
        guard filming == nil else { return }
        let i = shot.put(viewPoint(), at: playhead.time)
        picked = i
        // The playhead stays on the new point: at the end the next one goes on from there.
        if let flight { seek(flight.passes[i]) }
    }

    /// What adding the view would do, for its button.
    func addTitle(at t: Float) -> String {
        switch flight?.spot(at: t) {
        case .on(let i): "Set Point \(i + 1) to View"
        case .after: String(format: "Add View at %.1f s", t)
        case .end, nil: "Add View at the End"
        }
    }

    func viewPoint() -> Shot.Point {
        Shot.Point(at: camera.position, look: .free, target: camera.position + camera.forward * 20, yaw: camera.yaw, pitch: camera.pitch, fov: camera.fov)
    }

    /// One point, where the view is: the camera stands still there.
    func stay() {
        let p = viewPoint()
        (shot.points, shot.loop, picked) = ([p], false, nil)
        seek(0)
    }

    func removePicked() {
        guard filming == nil, let p = picked, shot.points.indices.contains(p) else { return }
        shot.points.remove(at: p)
    }

    // MARK: Time

    func togglePlay() {
        guard flight != nil, filming == nil else { return NSSound.beep() }
        if !playing, !shot.loop, playhead.time >= shot.duration - 0.01 { playhead.time = 0 }
        if !onPath { cut() }
        playing.toggle()
        onPath = true
        wake()
    }

    func seek(_ t: Float) {
        guard let flight, filming == nil else { return }
        playing = false
        onPath = true
        playhead.time = min(shot.duration, max(0, t))
        let to = flight.pose(playhead.time)
        if simd_distance(to.position, camera.position) > 5 { cut() }
        camera = to
        if shot.rate != 0 { shot.light(renderer, at: playhead.time) }
        wake()
        moved()
    }

    private func cut() {
        renderer.forgetHistory()
        upscaler.reset = true
    }

    private func look(_ dx: CGFloat, _ dy: CGFloat) {
        guard filming == nil else { return }
        (playing, onPath) = (false, false)
        camera.yaw -= Float(dx) * 0.004
        camera.pitch = max(-1.5, min(1.5, camera.pitch - Float(dy) * 0.004))
    }

    private func moved() { onMove.forEach { $0() } }

    // MARK: Drawing

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { wake() }

    func wake() {
        lastInput = CACurrentMediaTime()
        guard filming == nil, view.window?.occlusionState.contains(.visible) ?? true else { return }
        view.preferredFramesPerSecond = ForestMetalView.fullRate
        view.isPaused = false
    }

    func draw(in view: MTKView) {
        // The film has the renderer to itself.
        guard filming == nil else { return }
        let now = CACurrentMediaTime(), dt = Float(min(now - last, 0.1))
        last = now
        if playing {
            lastInput = now
            playhead.time += dt
            if playhead.time >= shot.duration {
                if shot.loop { playhead.time -= shot.duration } else { (playhead.time, playing) = (shot.duration, false) }
            }
            if shot.rate != 0 { shot.light(renderer, at: playhead.time) }
        }
        let was = camera
        // The keys that fly; Command and the letters that do something else are not among them.
        let keys = self.view.keys.intersection([0, 1, 2, 8, 12, 13, 14, 49, 56, 123, 124, 125, 126])
        if !keys.subtracting([56]).isEmpty {
            (playing, onPath) = (false, false)
            camera.fly(keys, speed: speed, dt: dt)
        } else if onPath, let flight {
            camera = flight.pose(playhead.time)
        }
        if camera.position != was.position || camera.yaw != was.yaw || camera.pitch != was.pitch || playing { moved() }
        renderer.lightTree(near: SIMD2(camera.position.x, camera.position.z), dt: dt)
        renderer.stepMeteors(dt)
        renderer.stepFalling(dt)
        renderer.windTime += dt
        // The preview shows the Cyberwing where the film will, at the playhead.
        renderer.flyoverClock = shot.flyover.map { $0 + playhead.time }
        renderer.cloudTime += dt * (playing ? shot.drift : 1)
        if now - lastInput > 0.5, keys.isEmpty { view.preferredFramesPerSecond = ForestMetalView.idleRate }

        guard let drawable = view.currentDrawable, let cb = queue.makeCommandBuffer() else { return }
        let (w, h) = (Int(view.drawableSize.width), Int(view.drawableSize.height))
        guard w > 0, h > 0 else { return }
        upscaler.prepare(output: w, h, scale: Float(1 / (window?.backingScaleFactor ?? 2)), mode: .temporal)
        let jitter = upscaler.nextJitter()
        renderer.encode(cb, pass: upscaler.pass(), camera: camera, aspect: Float(w) / Float(h), jitter: jitter, size: upscaler.inputSize)
        upscaler.encode(cb, jitter: jitter, to: drawable.texture)
        cb.present(drawable)
        cb.commit()
    }

    // MARK: Filming

    func film() {
        guard filming == nil else { return }
        guard flight != nil else { return say("There is no path yet", "Click on the map, or pick a ready-made path.") }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.nameFieldStringValue = (file?.deletingPathExtension().lastPathComponent ?? "Forest") + ".mp4"
        if panel.runModal() == .OK, let out = panel.url { film(to: out) }
    }

    func film(to out: URL) {
        let movie: Movie
        do { movie = try Movie(device, renderer, shot) } catch { return say("The movie could not start", error) }
        playing = false
        view.isPaused = true
        filming = Filming(frames: shot.frames)
        let awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Filming the forest")
        // The view draws nothing until it is done, so the renderer is this queue's alone.
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result {
                try movie.film(to: out) { n in
                    DispatchQueue.main.sync {
                        MainActor.assumeIsolated {
                            self.filming?.done = n
                            return self.filming?.cancelled != true
                        }
                    }
                }
            }
            DispatchQueue.main.async {
                ProcessInfo.processInfo.endActivity(awake)
                self.filming = nil
                self.shot.light(self.renderer, at: self.playhead.time)
                self.cut()
                self.last = CACurrentMediaTime()
                self.wake()
                switch result {
                case .success(true): self.lastFilm = out
                case .success(false): break
                case .failure(let e): self.say("The movie stopped", e)
                }
            }
        }
    }

    func stopFilming() { filming?.cancelled = true }

    // MARK: Files

    func new() {
        guard filming == nil, mayLeave() else { return }
        load(Self.fresh(renderer), nil)
    }

    func open() {
        guard filming == nil, mayLeave() else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let s = try Shot(json: Data(contentsOf: url))
            // Something this export or this Mac lacks: keep the shot that is open.
            do { try s.apply(renderer) } catch { try? shot.apply(renderer); throw error }
            load(s, url)
        } catch { say("\(url.lastPathComponent) cannot be opened", error) }
    }

    private func load(_ s: Shot, _ url: URL?) {
        (picked, playing, onPath, saved, file) = (nil, false, false, s, url)
        shot = s
        (undos, redos) = ([], [])
        window?.isDocumentEdited = false
        title()
        seek(0)
    }

    @discardableResult
    func save(as new: Bool = false) -> Bool {
        var to = new ? nil : file
        if to == nil {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = file?.lastPathComponent ?? "Shot.json"
            guard panel.runModal() == .OK else { return false }
            to = panel.url
        }
        guard let to else { return false }
        do { try shot.json().write(to: to, options: .atomic) } catch {
            say("The shot could not be saved", error)
            return false
        }
        (file, saved) = (to, shot)
        window?.isDocumentEdited = false
        title()
        return true
    }

    func title() { window?.title = file?.deletingPathExtension().lastPathComponent ?? "Untitled shot" }

    /// Asks about changes not saved. False to stay.
    func mayLeave() -> Bool {
        guard filming == nil else { say("A movie is being made", "Stop it first."); return false }
        guard shot != saved else { return true }
        let a = NSAlert()
        a.messageText = "Save the changes to this shot?"
        a.informativeText = "They are lost if you don't."
        a.addButton(withTitle: "Save")
        a.addButton(withTitle: "Cancel")
        a.addButton(withTitle: "Don't Save")
        switch a.runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    private func say(_ what: String, _ why: Any) {
        let a = NSAlert()
        a.messageText = what
        a.informativeText = (why as? ExportError)?.description ?? (why as? Error)?.localizedDescription ?? "\(why)"
        a.runModal()
    }
}

extension Shot {
    /// A time-lapse from one of the day's moments to the next time another comes round.
    mutating func lapse(from a: SkyTime, to b: SkyTime) {
        sky.until = nil
        set(a, on: sky.moment)
        let here = SkyPlace.timeZone(now: sky.moment)
        var end = b.start(sky.moment, here)
        if end <= sky.moment { end = b.start(sky.moment.addingTimeInterval(86400), here) }
        sky.until = end
    }

    /// The sky at one of the day's moments, from here.
    mutating func set(_ time: SkyTime, on day: Date) {
        let was = sky.moment, here = SkyPlace.timeZone(now: day), at = time.start(day, here), from = time.place(at, here)
        (sky.moment, sky.lat, sky.lon) = (at, from.lat, from.lon)
        // A time-lapse is as long as it was, rather than ending before it starts.
        if let u = sky.until { sky.until = at.addingTimeInterval(u.timeIntervalSince(was)) }
    }
}

// MARK: The window

@MainActor
final class CinemaDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private let cinema: Cinema
    private var window: NSWindow!

    init(_ cinema: Cinema) { self.cinema = cinema }

    func applicationDidFinishLaunching(_ n: Notification) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1560, height: 940), styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: CinemaView(cinema: cinema))
        window.minSize = NSSize(width: 1100, height: 700)
        window.appearance = NSAppearance(named: .darkAqua)
        window.delegate = self
        window.isReleasedWhenClosed = false
        cinema.window = window
        cinema.title()
        NSApp.mainMenu = menu()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
    private var asked = false
    func windowShouldClose(_ w: NSWindow) -> Bool { asked = cinema.mayLeave(); return asked }
    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply { asked || cinema.mayLeave() ? .terminateNow : .terminateCancel }

    private func menu() -> NSMenu {
        let bar = NSMenu()
        func add(_ title: String, _ items: [(String, Selector?, String, NSEvent.ModifierFlags)]) {
            let m = NSMenu(title: title), top = NSMenuItem()
            for (name, action, key, flags) in items {
                let i = name == "-" ? .separator() : NSMenuItem(title: name, action: action, keyEquivalent: key)
                i.keyEquivalentModifierMask = flags
                // Cut, copy, paste and quit are the responder chain's.
                if let action, responds(to: action) { i.target = self }
                m.addItem(i)
            }
            top.submenu = m
            bar.addItem(top)
        }
        add("Forest Viewer", [("Quit Forest Viewer", #selector(NSApplication.terminate(_:)), "q", .command)])
        add("File", [("New Shot", #selector(newShot), "n", .command), ("Open…", #selector(openShot), "o", .command), ("-", nil, "", []),
                     ("Save", #selector(saveShot), "s", .command), ("Save As…", #selector(saveShotAs), "s", [.command, .shift]), ("-", nil, "", []),
                     ("Film…", #selector(film), "r", .command), ("Close", #selector(NSWindow.performClose(_:)), "w", .command)])
        add("Edit", [("Undo", #selector(undoShot), "z", .command), ("Redo", #selector(redoShot), "z", [.command, .shift]), ("-", nil, "", []),
                     ("Cut", #selector(NSText.cut(_:)), "x", .command), ("Copy", #selector(NSText.copy(_:)), "c", .command),
                     ("Paste", #selector(NSText.paste(_:)), "v", .command), ("Select All", #selector(NSText.selectAll(_:)), "a", .command)])
        add("Path", [("Play or Stop", #selector(play), "p", .command), ("Put the View in at the Playhead", #selector(addView), "k", .command),
                     ("Remove the Point", #selector(removePoint), "\u{8}", .command)])
        AppInfo.shared.add(to: bar)
        return bar
    }

    /// A film under way leaves nothing to do but stop it.
    func validateMenuItem(_ i: NSMenuItem) -> Bool { cinema.filming == nil }

    @objc private func newShot() { cinema.new() }
    @objc private func openShot() { cinema.open() }
    @objc private func saveShot() { cinema.save() }
    @objc private func saveShotAs() { cinema.save(as: true) }
    @objc private func film() { cinema.film() }
    @objc private func undoShot() { cinema.undo() }
    @objc private func redoShot() { cinema.redo() }
    @objc private func play() { cinema.togglePlay() }
    @objc private func addView() { cinema.addView() }
    @objc private func removePoint() { cinema.removePicked() }
}

@MainActor
func runCinema(_ device: MTLDevice, _ export: ForestExport, _ shot: Shot?, _ file: URL?) {
    srand48(Int(Date().timeIntervalSince1970))
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let cinema: Cinema
    do { cinema = try Cinema(device, export, shot, file) } catch { fail("the movie maker: \(error)") }
    let delegate = CinemaDelegate(cinema)
    app.delegate = delegate
    app.run()
}
