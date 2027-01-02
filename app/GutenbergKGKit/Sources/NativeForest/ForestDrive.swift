// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The forest as the app runs it: one long-lived view, always in the lantern cart, driven with the
// game's keys (input.ts, ForestApp.tsx).
//
//   W S  drive     A D  steer     Shift  boost     Space  brake     arrows, drag  look
//   C  next view, the last of them god's eye and the Wheel   H  home   Q  guided tour   Z  the tour reads aloud
//   T  timeline, in which C goes between the circle round the redwood and god's eye
//   1 2 3 4  picture level        0  automatic
//
// A game controller drives too (ForestPads); its A button is E, and Return on the start screen.
//
// Every other key goes to `onKey`. Idle, it paces itself as app/ForestViewer does: 30 frames a
// second after half a second without input, none once nothing moves, and none while it is hidden.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import MediaAccessibility
import MetalKit
import simd

@MainActor
public final class ForestDrive: NSObject, MTKViewDelegate {
    public let view: ForestMetalView
    public let guide: TourGuide
    public private(set) lazy var picture = ForestQualityModel(choices: renderer.qualities, current: renderer.quality, automatic: choice.picked == nil) { [weak self] in self?.pick($0) }
    public private(set) lazy var settings = ForestSettingsModel(
        seasons: renderer.export.looks.map(\.name), times: SkyTime.allCases.map(\.rawValue),
        now: ForestSettings(season: renderer.season, time: SkyTime.live.rawValue, defaults: .standard)) { [weak self] in self?.apply(since: $0) }
    /// Where the sky is seen from.
    public var place = SkyPlace.timeZone() { didSet { if place != oldValue { setClock() } } }
    /// The moment a time of day was picked at, and the one its sky runs on from; nil live.
    private var picked: (at: Date, from: Date)?
    private var skyTimer: Timer?
    private lazy var sounds = ForestSounds(dir: renderer.export.dir.appendingPathComponent("sounds"))
    private var soundTimer: Timer?
    /// Told when the season changes.
    public var onSeason: (() -> Void)?
    /// The cart's x, z, yaw and speed, told about every 0.08 s while the forest is drawn, as the game does.
    public var onPose: ((Float, Float, Float, Float) -> Void)?
    /// What the guided tour has come to.
    public enum Ride: Equatable { case setOff, stop(grove: String), home }
    public var onRide: ((Ride) -> Void)?
    /// A click in the forest, as a ray from the eye: where it starts and which way it goes.
    public var onClick: ((SIMD3<Float>, SIMD3<Float>) -> Void)?
    /// What a book being read aloud is doing. Until it is stopped the tour and the awards say
    /// nothing, and the forest's sounds are quieter while it speaks.
    public enum BookVoice { case none, paused, speaking }
    public var bookVoice: () -> BookVoice = { .none } {
        didSet { guide.silenced = { [weak self] in self.map { $0.bookVoice() != .none } ?? false } }
    }
    /// Told when the forest goes out of sight: another tab, or the window hidden or covered.
    public var onHidden: (() -> Void)?
    /// The cart, a tour's too, waits while the reader reads something over the forest.
    public var held = false { didSet { wake() } }
    /// The start screen: the camera circles the redwood at the idle rate, the cart waits, and keys
    /// go only to `onKey`. It ends a tour. Ending it cuts to the cart, at rest where it was.
    public var circling = false {
        didSet {
            guard circling != oldValue else { return }
            renderer.lifted = circling
            circleLight = renderer.sky.lightDir
            if circling { leave() } else { camera = ground }
            renderer.forgetHistory()
            upscaler.reset = true
            wake()
            tickSounds()
        }
    }
    /// Parks the cart for the start screen, with nothing left of the ride or the view from above.
    private func leave() {
        renderer.endTour()
        guide.quit()
        if let c = renderer.cart { renderer.placeCart(c.x, c.z, c.yaw) }
        if overhead { cartView = .behind }
        renderer.cart?.carry(&ground, cartView, dt: .infinity)
        (god, dive, atWheel, names.isHidden) = (nil, nil, false, true)
        // The near shadow maps go where the camera looks.
        (circled, renderer.rider) = (0, .zero)
        onOverhead?(false)
    }

    private var circled: Float = 0
    /// How far the reader has turned the timeline's circle, round and up.
    private var swing = SIMD2<Float>.zero
    /// The light as the circle set off, so it does not jump when the moon takes over from the sun.
    private var circleLight = SIMD3<Float>(0, 1, 0)
    /// The ? key.
    public var onHelp: (() -> Void)?
    /// A key the drive does not use itself, by key code.
    public var onKey: ((UInt16) -> Void)?

    private let renderer: ForestRenderer
    private let upscaler: Upscaler
    private let queue: MTLCommandQueue
    /// The camera shown, and the cart's own, which are the same but in god's eye, at the Wheel, and diving.
    private var camera = FlyCamera()
    private var ground = FlyCamera()
    private var god: GodsEye?
    private var dive: GodsEye.Dive?
    /// The camera looks down on the Wayfarer's Wheel, or is on its way there.
    public private(set) var atWheel = false
    /// Takes the next frame drawn.
    private var onScreenshot: ((CGImage) -> Void)?
    /// Shells waiting to go up.
    private var shells = 0
    /// New Year's Eve's show: when the last one started, and what is left of it.
    private var newYearAt: Date?
    private var newYear: (start: Double, volleys: [(at: Double, shells: Int)])?
    /// The show the app's New Year's link asked for, until it starts.
    private var askedShow: NewYear.Show?
    /// The full show's drop (YearSign.swift): when it began, and whether on another day, to try it.
    private var drop: (start: Double, tried: Bool)?
    /// The way one face of the New Year's sign looks: to the fireworks' view.
    public var signYaw: Float = 0
    /// When the redwood's lighting began, if it has.
    private var lighting: Double?
    /// The sounds were off, or silent mode on, and the reader asked for them for this show: until it is
    /// over, at their level, or quiet when they are off.
    public var soundsForShow = false {
        didSet { tickSounds() }
    }
    /// A show is on: the New Year's fireworks, the drones, or the redwood's lighting until its salute has been heard.
    public var showOn: Bool {
        newYear != nil || renderer.celebrating || renderer.droneTime != nil
            || lighting.map { CACurrentMediaTime() - $0 < YearSign.Lighting.salute + 5 } == true
    }
    /// The shells that end it have had their moment.
    private var saluted = false
    /// What the view of a reader sitting still follows, until they touch a control, and seconds into it;
    /// how far the view has turned to it, and the height it watches.
    private enum Sight { case drop, shell, lighting }
    private var watching: (t: Float, sight: Sight)?
    private var gaze: (weight: Float, y: Float) = (0, 0)
    private lazy var names: GroveNames = {
        // Short names; those that crowd their neighbors stand past their grove's north edge (GroveLabels.tsx).
        let lifted: Set = ["sacred-texts", "american-literature", "russian-literature", "ancient-classical"]
        return GroveNames((renderer.export.tour?.groves ?? []).compactMap { g in
            guard let ring = renderer.export.rings.first(where: { $0.genre == g.genre }) else { return nil }
            let north = lifted.contains(g.genre) ? (renderer.export.groveRadii[g.genre] ?? 0) + 2 : 0
            return (g.label.replacingOccurrences(of: "Literature", with: "Lit."), g.color, SIMD3(ring.x, 30, ring.z - north))
        })
    }()
    /// The visitor event's landing: on, or not; how long the reader has sat still, and how far the view
    /// has gone over to the landing's own camera.
    private var staged = false
    private var stillFor: Float = 0, shotWeight: Float = 0, shown = false, sighed = false
    /// The settings as they were before the drone show under way.
    private var beforeDrones: ForestSettings?
    /// Told when the reader comes to where the drone show could play, and when they leave.
    public var onDronesOffer: ((Bool) -> Void)?
    private var dronesOffered = false
    /// Told when the landing's camera, or the drone show's, takes the view, and when it gives it back.
    public var onShot: ((Bool) -> Void)?
    /// Told when the landing has played to its end.
    public var onLanded: (() -> Void)?
    /// The view is not the cart's: the forest from above, the Wheel, or the camera on its way between.
    public var overhead: Bool { god != nil || atWheel || dive != nil || inTimeline }
    /// The forest is shown as it stood in some year: the camera circles the redwood or stays in god's
    /// eye, and the cart waits. Driving off ends it.
    private var inTimeline: Bool { renderer.year != nil }
    public var hasTimeline: Bool { renderer.hasTimeline }
    /// Told when driving, the tour or a jump ends the timeline.
    public var onTimelineOver: (() -> Void)?
    /// Told when a New Year's show or the redwood's lighting starts, and whether it opens at the
    /// fireworks' view: the full show and the lighting do.
    public var onFireworks: ((Bool) -> Void)?
    /// Told when `overhead` or `atWheel` changes.
    public var onOverhead: ((Bool) -> Void)?
    private var cartView = Cart.View.behind
    private var dragged = SIMD2<Float>.zero
    private let pads = ForestPads()
    /// The groves already visited when the tour under way set off.
    private var tourSeen = 0
    /// The grove the tour is pulled up at.
    private var tourStop: String?
    /// The tour came home last frame.
    private var cameHome = false
    private var last = CACurrentMediaTime()
    private var lastInput = CACurrentMediaTime()
    private var poseAt = 0.0
    private let choice: PictureChoice
    private var pace = ForestPace()
    private var gpuMs = 0.0, frames = 0, reportAt = CACurrentMediaTime()

    /// Reads a forest export and builds its renderer, off the main thread.
    ///
    /// :param dir: The export's folder, holding `manifest.json`.
    public static func load(dir: URL) async throws -> ForestDrive {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw ExportError(description: "no Metal device")
        }
        // An Intel Mac has never drawn it; the app shows the web forest there.
        guard device.supportsFamily(.apple7) else { throw ExportError(description: "\(device.name) is not an M1 or later") }
        srand48(Int(Date().timeIntervalSince1970))   // other meteors every run
        let (renderer, upscaler) = try await Task.detached(priority: .userInitiated) {
            let export = try ForestExport(dir: dir)
            #if os(macOS)
            let renderer = try ForestRenderer(device: device, export: export, k: export.perLeaf)
            #else
            // An iPad draws half the sprays, thins them smoothly, and gives small leaves simpler outlines.
            let renderer = try ForestRenderer(device: device, export: export, k: export.perLeaf, leafShapes: true)
            (renderer.leafComplexity, renderer.fadeLeaves, renderer.simpleLeaves) = (0.5, true, true)
            #endif
            guard renderer.hasCart else { throw ExportError(description: "this export has no cart") }
            return (renderer, try Upscaler(device: device, presentFormat: .bgra8Unorm_srgb))
        }.value
        return ForestDrive(renderer, upscaler, queue, device)
    }

    private init(_ renderer: ForestRenderer, _ upscaler: Upscaler, _ queue: MTLCommandQueue, _ device: MTLDevice) {
        (self.renderer, self.upscaler, self.queue) = (renderer, upscaler, queue)
        guide = TourGuide(map: renderer.export.tour)
        view = ForestMetalView(frame: .zero, device: device)
        choice = PictureChoice(gpu: device.name, defaults: .standard)
        super.init()
        #if os(macOS)
        let first = renderer.qualities[0]
        #else
        // Ray tracing is too slow on an iPad to start from; a reader can still pick it.
        let first = renderer.qualities.first { $0.lighting == .maps } ?? renderer.qualities[0]
        #endif
        renderer.apply([choice.picked ?? choice.settled].compactMap { $0 }.first(where: renderer.qualities.contains) ?? first)
        goHome()
        apply(since: nil)
        setClock()
        // As often as the game's (ForestApp.tsx).
        skyTimer = .scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.view.isShown else { return }
                self.tickSky()
                if self.view.isPaused { self.view.draw() }
            }
        }
        soundTimer = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tickSounds()
                self?.tickNewYear()
                self?.tickDronesOffer()
            }
        }
        view.isPaused = true
        view.delegate = self
        view.onKey = { [weak self] c, code in
            // By character: ? is on another key in other layouts.
            if c == "?" { self?.onHelp?() } else if self?.held == true || self?.circling == true { self?.onKey?(code) } else { self?.key(code) }
        }
        pads.onInput = { [weak self] in self?.wake() }
        pads.onA = { [weak self] in
            guard let self, self.view.window?.isKeyWindow == true else { return }
            self.wake()
            self.onKey?(self.circling ? 36 : 14)
        }
        view.onClick = { [weak self] in self?.click($0) }
        view.onDrag = { [weak self] in self?.drag($0, $1) }
        view.onSwipe = { [weak self] dx, dy in
            if self?.god != nil { self?.zoom(exp(dy * 0.0015)) } else { self?.drag(dx, dy) }
        }
        view.onScroll = { [weak self] in self?.zoom(exp(-$0 * 0.1)) }
        view.onPinch = { [weak self] in self?.zoom(1 / max($0, 0.1)) }
        names.frame = view.bounds
        view.addSubview(names)
        view.onInput = { [weak self] in self?.wake() }
        view.onShown = { [weak self] shown in
            guard let self else { return }
            self.tickSounds()
            if shown {
                self.tickSky()
                self.wake()
            } else {
                if self.view.window == nil { self.guide.hush() }
                self.onHidden?()
            }
        }
    }

    deinit {
        skyTimer?.invalidate()
        soundTimer?.invalidate()
    }

    /// Starts the sky's clock from the time of day picked.
    private func setClock() {
        let now = Date(), time = SkyTime(rawValue: settings.now.time) ?? .live
        picked = time == .live ? nil : (now, time.start(now, place))
        tickSky()
        renderer.forgetHistory()
        upscaler.reset = true
        pace = ForestPace()
        wake()
    }

    /// Moves the sky on to its clock's moment.
    private func tickSky() {
        let now = Date(), at = picked.map { $0.from + now.timeIntervalSince($0.at) } ?? now
        renderer.south = place.lat < 0
        renderer.show(renderer.export.sky(at: at, from: (SkyTime(rawValue: settings.now.time) ?? .live).place(at, place)))
        settings.clock = at
    }

    /// The sounds for now: none out of sight or on the start screen, nor under the tour's voice, a moot's or a book's.
    private func tickSounds() {
        let sky = renderer.sky
        if soundsForShow, !showOn { soundsForShow = false }
        let setting = Float(soundsForShow && settings.now.sounds == 0 ? ForestSettings.quietSounds : settings.now.sounds)
        // Squared, so the slider follows the ear: 25% is 24 dB down, not 12 (ForestApp.tsx).
        let level = setting * setting
        sounds.show(ForestSounds.Scene(
            volume: view.isShown && !circling && (soundsForShow || !settings.now.silent) ? level : 0, voice: guide.speaking || bookVoice() == .speaking,
            daylight: Double(sky.daylight), morning: sky.morning, evening: sky.evening, season: renderer.season, wind: renderer.wind,
            hour: ForestSounds.solarHour(settings.clock, lon: place.lon), rain: renderer.weather.rain))
    }

    /// Puts the cart down somewhere, at rest, with the camera behind it. Ends a tour. From god's
    /// eye the camera dives down to it.
    public func jump(x: Float, z: Float, yaw: Float) {
        endDrones()
        endTimeline()
        renderer.endTour()
        renderer.placeCart(x, z, yaw)
        renderer.cart?.carry(&ground, cartView, dt: .infinity)
        land()
        if !overhead { camera = ground }
        renderer.forgetHistory()
        upscaler.reset = true
        wake()
    }

    public var home: (x: Float, z: Float, yaw: Float) { renderer.export.home }
    public var touring: Bool { renderer.tour != nil }
    public var isNight: Bool { renderer.isNight }
    public var season: String { renderer.season }
    /// Shows the rider's progress on the Wayfarer's Wheel.
    public func show(wheel look: WheelLook) {
        renderer.show(wheel: look)
        wake()
    }

    /// Fills the cart with the books pressed, in that order.
    public func show(load books: [(slug: String, genre: String)]) {
        renderer.show(load: books)
        wake()
    }

    /// Shows a search: only the trees answering it keep their leaves.
    ///
    /// :param slugs: Their books; nil with no search.
    public func show(answers slugs: Set<String>?) {
        guard renderer.answer(slugs) else { return }
        upscaler.reset = true
        pace = ForestPace()
        wake()
    }

    /// Rings the tree speaking in a moot, in its color, "#rrggbb"; with nil, none.
    public func ring(speaker slug: String?, color: String = "") {
        renderer.ring(speaker: slug, color: color)
        wake()
    }

    /// Leads the lantern trail to a place, or with nil puts it away. A tour's own trail comes first.
    public func trail(to: SIMD2<Float>?) {
        guard renderer.trailTo != to else { return }
        renderer.trailTo = to
        wake()
    }

    /// Shows the forest as it stood in a year.
    ///
    /// :param year: The timeline's year; nil ends it, back at the cart or still in god's eye.
    public func show(year: Int?) {
        let was = inTimeline
        if !was, year != nil {
            renderer.endTour()
            (atWheel, dive, swing, circleLight) = (false, nil, .zero, renderer.sky.lightDir)
            // The near shadow maps go where the camera looks.
            renderer.rider = .zero
        }
        renderer.show(year: year)
        wake()
        guard was != inTimeline else { return }
        if god == nil { cut() }
        // Another forest to draw: its frames say nothing of the speed at the cart.
        pace = ForestPace()
        upscaler.reset = true
        onOverhead?(overhead)
    }

    private func endTimeline() {
        guard inTimeline else { return }
        show(year: nil)
        onTimelineOver?()
    }

    /// The next frame is seen from elsewhere, with no flight between.
    private func cut() {
        renderer.forgetHistory()
        upscaler.reset = true
    }

    /// Sends up fireworks, once the reader can see them.
    public func celebrate(shells: Int) {
        self.shells = max(self.shells, shells)
        wake()
    }

    /// Starts New Year's Eve's show when it is time. Debug builds play one at once with
    /// `-ForestNewYear full` or `short`, or the redwood's lighting with `lighting`; `lights` only puts them up.
    private func tickNewYear() {
        guard view.isShown, canCelebrate else { return }
        var due = askedShow ?? NewYear.due(Date(), last: newYearAt, dark: renderer.sky.daylight < 0.2)
        #if DEBUG
            if newYearAt == nil, let pick = Self.tried { due = pick == "full" ? .full : pick == "short" ? .short : nil }
        #endif
        if let due {
            askedShow = nil
            return play(due)
        }
        // December 25: the reader's first ride after dark sees the redwood lit, and then every battery fires one shell.
        if lighting == nil, newYear == nil, renderer.sky.daylight < 0.2, YearSign.Lighting.isDay(Date()) || Self.tried == "lighting" {
            lighting = CACurrentMediaTime()
            clearTheAir()
            wake()
            onFireworks?(true)
            watching = (0, .lighting)
        }
    }

    /// Plays a New Year's show, on any day, once the reader can see it. By day the sky goes to night for it.
    public func askNewYear() {
        askedShow = NewYear.linked(Date())
        if renderer.sky.daylight >= 0.2 { settings.now.time = SkyTime.night.rawValue }
        wake()
    }

    /// The drone show is on.
    public var dronesOn: Bool { renderer.droneTime != nil }

    /// Plays the drone show over the landing field, once, at night in clear air, from its own camera,
    /// which holds still with Reduce Motion on.
    ///
    /// :returns: Whether it plays: not while an event has the field.
    public func startDrones() -> Bool {
        if !dronesOn { renderer.droneStill = reduceMotion }
        guard !dronesOn, !renderer.landingFieldTaken, let shot = renderer.droneCamera(0) else { return false }
        beforeDrones = settings.now
        if renderer.sky.daylight >= 0.2 { settings.now.time = SkyTime.night.rawValue }
        clearTheAir()
        renderer.droneTime = 0
        camera = shot
        cut()
        onShot?(true)
        wake()
        return true
    }

    /// Ends it, and puts back the sky and the view it changed. What the reader changed during it stays.
    public func endDrones() {
        guard dronesOn, let was = beforeDrones else { return }
        renderer.droneTime = nil
        beforeDrones = nil
        var now = settings.now
        if now.time == SkyTime.night.rawValue { now.time = was.time }
        if now.fog == .off { now.fog = was.fog }
        now.weather = now.weather || was.weather
        settings.now = now
        camera = ground
        cut()
        onShot?(false)
        wake()
    }

    /// Moves the show on while the reader can see it, and takes the view for it. Driving off ends it.
    private func stepDrones(_ input: CartInput, _ now: Double, dt: Float) {
        guard let t = renderer.droneTime, !held else { return }
        let to = t + dt
        guard to < DroneShow.Cue.end, canCelebrate, input.throttle == 0, input.steer == 0, !input.brake else { return endDrones() }
        renderer.droneTime = to
        sounds.drones(to)
        if let shot = renderer.droneCamera(to) { camera = shot }
        lastInput = now
    }

    /// Offers the show to a reader at the landing field after dark.
    private func tickDronesOffer() {
        guard let cart = renderer.cart, let field = renderer.visitorRig?.world(.zero) else { return }
        let offer = canCelebrate && !touring && !dronesOn && !renderer.landingFieldTaken && renderer.sky.daylight < 0.2
            && hypotf(cart.x - field.x, cart.z - field.z) < 30
        guard offer != dronesOffered else { return }
        dronesOffered = offer
        onDronesOffer?(offer)
    }

    /// What a debug build was asked to try.
    private static var tried: String? {
        #if DEBUG
            UserDefaults.standard.string(forKey: "ForestNewYear")
        #else
            nil
        #endif
    }

    /// The full show starts as far into its drop as midnight asks, and is watched from the fireworks'
    /// view, where `onFireworks` takes the reader.
    func play(_ show: NewYear.Show) {
        let date = Date(), lead = show == .full ? NewYear.dropLead(date) : 0, start = CACurrentMediaTime() - lead
        newYearAt = date
        newYear = (start, show.volleys)
        drop = show == .full ? (start, YearSign.year(date) == nil) : nil
        wake()
        if show == .full {
            clearTheAir()
            watching = (Float(lead), .drop)
        }
        onFireworks?(show == .full)
    }

    /// The full show and the redwood's lighting want clear air. Saved, as any setting is. Their bangs
    /// are offered, not forced on a reader who turned the sounds off (NativeForestHost.offerSounds).
    private func clearTheAir() {
        var clear = settings.now
        (clear.fog, clear.weather) = (.off, false)
        settings.now = clear
        renderer.weather = .clear
    }

    /// The reader has a view of the sky from the cart.
    private var canCelebrate: Bool { !held && !circling && !overhead }

    /// Sends up the show's next volley. Those due while the reader looks elsewhere are missed.
    private func stepNewYear(_ now: Double) {
        guard let show = newYear else { return }
        lastInput = now
        guard let next = show.volleys.first else { return newYear = nil }
        guard now - show.start >= next.at else { return }
        newYear!.volleys.removeFirst()
        if canCelebrate, now - show.start < next.at + 1 {
            sounds.bang(after: renderer.launchFireworks(shells: next.shells, from: camera, show: true))
            if next.shells == 0 { watching = (0, .shell) }
        }
    }

    /// Puts the visitor event on: its craft lands when the cart comes near the landing field.
    ///
    /// :param seen: The landing was watched before, so the craft is already down.
    public func stageVisitor(seen: Bool) {
        staged = renderer.visitorRig != nil
        // The Cyberwing passes over while the field is kept for the visitor; it lands again after.
        renderer.landingFieldTaken = staged
        if staged, seen { renderer.visitorTime = VisitorScript.end + 60 }
        wake()
    }

    /// Puts the airship event on: the Book Courier moors at the mooring mast at the forest's edge,
    /// again and again, instead of crossing the forest now and then (Flyover.swift Airship).
    public func stageAirship() {
        renderer.airshipEvent = renderer.hasAirship
        wake()
    }

    /// How far along a ray the visitor's grown tree is, or nil.
    public func visitorTreeHit(from eye: SIMD3<Float>, along way: SIMD3<Float>) -> Float? {
        renderer.visitor?.grown == true ? renderer.visitorRig?.treeHit(from: eye, along: way) : nil
    }

    /// The delivery crate a ray passes within a meter of the center of, by flight, with its center and
    /// how far along the ray it is; nil when it misses them all.
    public func crateHit(from eye: SIMD3<Float>, along way: SIMD3<Float>) -> (key: String, pos: SIMD3<Float>, away: Float)? {
        let d2 = simd_length_squared(way)
        guard d2 > 0 else { return nil }
        return renderer.cratesNow.compactMap { c -> (key: String, pos: SIMD3<Float>, away: Float)? in
            let t = simd_dot(c.pos - eye, way) / d2
            return t > 0 && simd_distance(eye + way * t, c.pos) < 1 ? (c.key, c.pos, t) : nil
        }.min { $0.away < $1.away }
    }

    /// Takes a caught crate off the ground.
    public func catchCrate(_ key: String) {
        renderer.caughtCrates.insert(key)
        wake()
    }

    /// Moves the landing on, as LandingField.tsx does. It waits while the reader is elsewhere.
    private func stepVisitor(_ input: CartInput, _ now: Double, dt: Float) {
        guard staged, let rig = renderer.visitorRig, let cart = renderer.cart else { return }
        let field = rig.world(.zero), away = hypotf(cart.x - field.x, cart.z - field.z)
        let still = reduceMotion
        if renderer.visitor == nil, canCelebrate, away < 30 { renderer.visitorTime = 0 }
        stillFor = input.isActive || input.dragging ? 0 : stillFor + dt
        guard let before = renderer.visitor else { return }
        if canCelebrate {
            renderer.visitor!.breathes = !still
            renderer.visitor!.step(dt, skip: still)
        }
        let v = renderer.visitor!
        if v.over, !before.over { onLanded?() }
        if v.pose.iris > 0.05, !sighed {
            sighed = true
            if !v.over { sounds.sigh() }
        }
        sounds.hum(canCelebrate && !settings.now.silent ? v.hum(at: hypotf(camera.position.x - field.x, camera.position.z - field.z)) : 0)
        // The view of a reader sitting still follows it, and lets go a little after. The great shell comes first.
        let watched = watching == nil && canCelebrate && !touring && !still && away < 40 && v.time < VisitorScript.end + 3 && stillFor > 1.2 && abs(cart.speed) < 0.3
        shotWeight += ((watched ? 1 : 0) - shotWeight) * (1 - expf(-1.6 * dt))
        if shown != (shotWeight > 0.5) {
            shown.toggle()
            onShot?(shown)
        }
        if v.time < VisitorScript.end + 35 { lastInput = now }
    }

    /// Takes a picture of the forest, with nothing over it, at the window's full resolution.
    public func screenshot(_ done: @escaping (CGImage) -> Void) {
        onScreenshot = done
        wake()
    }

    /// Copies a frame off the GPU for `screenshot`.
    private func copy(_ frame: MTLTexture, _ cb: MTLCommandBuffer, to done: @escaping (CGImage) -> Void) {
        let (w, h) = (frame.width, frame.height), row = w * 4
        guard let buffer = frame.device.makeBuffer(length: row * h, options: .storageModeShared), let blit = cb.makeBlitCommandEncoder() else { return }
        blit.copy(from: frame, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: w, height: h, depth: 1),
                  to: buffer, destinationOffset: 0, destinationBytesPerRow: row, destinationBytesPerImage: row * h)
        blit.endEncoding()
        cb.addCompletedHandler { _ in
            // BGRA, opaque.
            let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            guard let provider = CGDataProvider(data: Data(bytes: buffer.contents(), count: row * h) as CFData),
                  let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: provider, decode: nil,
                                      shouldInterpolate: false, intent: .defaultIntent) else { return }
            DispatchQueue.main.async { done(image) }
        }
    }

    /// Takes the keys back from a text field.
    public func takeKeys() {
        #if os(macOS)
        view.window?.makeFirstResponder(view)
        #else
        view.becomeFirstResponder()
        #endif
    }

    /// The system's Reduce Motion.
    private var reduceMotion: Bool {
        #if os(macOS)
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #else
        UIAccessibility.isReduceMotionEnabled
        #endif
    }

    /// The display's pixels to a point.
    private var pixelsPerPoint: CGFloat {
        #if os(macOS)
        view.window?.backingScaleFactor ?? 2
        #else
        view.contentScaleFactor
        #endif
    }

    /// Every grove on the ring.
    public var circuit: [String] { renderer.export.tour?.stops.map(\.genre) ?? [] }

    /// Picks up a lap from an earlier run.
    ///
    /// :param stops: The groves already stopped at on it.
    public func resumeLap(_ stops: [String]) { renderer.visited = stops.filter(circuit.contains) }

    public func goHome() {
        renderer.trailGrove = nil
        jump(x: home.x, z: home.z, yaw: home.yaw)
    }

    /// The next view: behind, seat, high, god's eye, and back behind; in the timeline, round the redwood or god's eye.
    public func nextView() {
        let all = Cart.View.allCases, i = all.firstIndex(of: cartView)!
        if inTimeline {
            if god == nil { rise() } else { (god, names.isHidden) = (nil, true); cut() }
        } else if god != nil || atWheel {
            land()
        } else if i + 1 < all.count {
            cartView = all[i + 1]
        } else {
            rise()
        }
        wake()
    }

    private func key(_ code: UInt16) {
        switch code {
        case 8: nextView()   // C
        case 4: goHome()   // H
        case 12: toggleTour()   // Q
        case 6: settings.now.narrate.toggle()   // Z
        case 29: pick(nil)   // 0
        case 18, 19, 20, 21:   // 1 2 3 4
            let i = Int(code) - 18
            if i < renderer.qualities.count { pick(renderer.qualities[i]) }
        default: onKey?(code)
        }
    }

    /// Sets off on the guided tour, or ends it.
    public func toggleTour() {
        if touring { return renderer.endTour() }
        endTimeline()
        land()
        tourSeen = renderer.visited.count
        renderer.startTour()
        wake()
        if touring { onRide?(.setOff) }
    }

    /// Puts the settings in force.
    ///
    /// :param old: The settings before; nil for the first time.
    private func apply(since old: ForestSettings?) {
        let now = settings.now
        renderer.fogDensity = now.fog.density
        renderer.wind = now.wind
        renderer.cart?.brisk = now.brisk
        renderer.cart?.response = Float(now.steering)
        renderer.undergrowth = now.undergrowth
        let aloud = now.narrate && !now.silent
        if guide.narrate != aloud { guide.narrate = aloud }
        guard let old else { return }
        var kept = now
        // The drone show's clear air is not the reader's: an app closed in the middle of it opens next time as it was.
        if let was = beforeDrones { (kept.fog, kept.weather) = (was.fog, was.weather) }
        kept.save(.standard)
        if now.season != old.season { renderer.applySeason(now.season) }
        if now.time != old.time { setClock() }
        if now.season != old.season || now.fog != old.fog || now.undergrowth != old.undergrowth {
            renderer.forgetHistory()
            upscaler.reset = true
            pace = ForestPace()
        }
        wake()
        tickSounds()
        if now.season != old.season { onSeason?() }
    }

    /// Tonight's real sky over the reader.
    public func tonight() -> Tonight { Tonight(Date(), place, showers: renderer.export.showers) }

    /// Every setting as on a first run, the picture and the tour's welcome too.
    ///
    /// :param season: The date's.
    public func resetSettings(season: String) {
        settings.now = ForestSettings(season: season, time: SkyTime.live.rawValue)
        pick(nil)
        UserDefaults.standard.removeObject(forKey: "tourHeard")
    }

    /// Takes a picture level, or with nil starts over from the best and lets the speed decide.
    private func pick(_ q: ForestQuality?) {
        choice.picked = q
        if q == nil { choice.settled = nil }
        picture.automatic = q == nil
        show(q ?? renderer.qualities[0])
    }

    private func show(_ q: ForestQuality) {
        renderer.apply(q)
        upscaler.reset = true
        picture.current = q
        pace = ForestPace()
        wake()
    }

    private func click(_ p: CGPoint) {
        if dive == nil, !circling { onClick?(camera.position, camera.ray(through: spot(p))) }
    }

    /// A point in the view, as `FlyCamera.ray(through:)` takes it.
    private func spot(_ p: CGPoint) -> SIMD2<Float> {
        let size = view.bounds.size
        return SIMD2(Float((2 * p.x - size.width) / size.height), Float(2 * p.y / size.height - 1))
    }

    /// A drag turns the view; in god's eye it takes the ground along, as on a map.
    private func drag(_ dx: CGFloat, _ dy: CGFloat) {
        guard god != nil else { return dragged -= SIMD2(Float(dx), Float(dy)) * 0.0042 }
        let p = view.pointer
        god!.pan(from: spot(CGPoint(x: p.x - dx, y: p.y + dy)), to: spot(p))
    }

    /// Zooms god's eye about the pointer.
    ///
    /// :param factor: New height over old.
    private func zoom(_ factor: CGFloat) { god?.zoom(Float(factor), at: spot(view.pointer)) }

    /// Up to god's eye.
    private func rise() {
        let radii = renderer.export.groveRadii.values.sorted()
        god = GodsEye(world: renderer.export.worldRadius, grove: radii.isEmpty ? 1 : radii[radii.count / 2], from: camera)
        dive = nil
        names.isHidden = false
        onOverhead?(true)
    }

    /// Down onto the Wayfarer's Wheel's table, from god's eye or the cart, as the Exhibits list
    /// asks; driving off goes back to the cart. Not in the C key's round.
    public func visitWheel() {
        guard let table = renderer.wheelTable, !atWheel else { return }
        endTimeline()
        let from = god.map { GodsEye.Dive(from: $0, camera) }
            ?? GodsEye.Dive(from: camera, look: table, arc: 0.3)
        (god, dive, atWheel) = (nil, from, true)
        names.isHidden = true
        onOverhead?(true)
        wake()
    }

    /// Down from god's eye, or away from the Wheel, to behind the cart.
    private func land() {
        if atWheel, let table = renderer.wheelTable {
            cartView = .behind
            renderer.cart?.carry(&ground, cartView, dt: .infinity)
            (atWheel, dive) = (false, GodsEye.Dive(from: camera, look: camera.position + camera.forward * simd_distance(camera.position, table), arc: 0.3))
            onOverhead?(true)
            return wake()
        }
        guard let eye = god else { return }
        cartView = .behind
        renderer.cart?.carry(&ground, cartView, dt: .infinity)
        (god, dive) = (nil, GodsEye.Dive(from: eye, camera))
        names.isHidden = true
        wake()
    }

    /// The keys, the drag and, in the window in use, the game controllers.
    private func input() -> CartInput {
        let keys = view.cartInput(dragged: dragged)
        return view.window?.isKeyWindow == true ? pads.adding(to: keys) : keys
    }

    /// Moves the camera shown: the cart's, god's eye, the Wheel's, or a dive between them.
    private func look(_ input: CartInput, dt: Float) {
        let driving = !held && (input.throttle != 0 || input.steer != 0)
        if driving { endTimeline() }
        if circling {
            circled += dt
            camera = .circling(circled, light: circleLight, redwood: renderer.export.redwoodHeight)
        } else if god != nil {
            // Driving off brings the camera down to the cart.
            if driving { return land() }
            god!.carry(&camera, dt: dt)
            names.follow(camera)
        } else if inTimeline {
            circled += dt
            swing.x += input.look * 0.8 * dt + input.dragLook
            swing.y = min(0.75, max(-0.45, swing.y + input.pitch * 1.1 * dt + input.dragPitch))
            camera = .circling(circled, light: circleLight, redwood: renderer.export.redwoodHeight, swing: swing)
        } else if atWheel, let table = renderer.wheelTable {
            if driving { return land() }
            let size = view.bounds.size, to = FlyCamera.wheel(table, aspect: Float(size.width / max(size.height, 1)))
            if dive?.carry(&camera, to: to, dt: dt) != true { (dive, camera) = (nil, to) }
        } else if dive != nil {
            if !dive!.carry(&camera, to: ground, dt: dt) {
                dive = nil
                // The overhead frames say nothing of the speed at the cart.
                pace = ForestPace()
                onOverhead?(false)
            }
        } else {
            camera = gaze.weight > 0.001 ? ground.turned(to: SIMD3(0, gaze.y, 0), gaze.weight) : ground
            if shotWeight > 0.001, let shot = renderer.visitor?.shot {
                let ahead = ground.position + ground.forward * 10
                camera = FlyCamera(eye: ground.position + (shot.cam - ground.position) * shotWeight, target: ahead + (shot.look - ahead) * shotWeight, fov: ground.fov)
            }
        }
    }

    /// With Reduce Motion on, the view cuts to the year, then the sky over the redwood, and back, and holds still between.
    private func watchGreatShell(_ input: CartInput, dt: Float) {
        let still = reduceMotion
        if let w = watching {
            let t = w.t + dt, top = renderer.export.redwoodHeight, sign = YearSignRig.heights(redwood: top)
            watching = (t, w.sight)
            let (y, held) = switch w.sight {
            case .drop: (YearSign.gaze(top: sign.top, sign: sign.year, t), sign.year)
            case .shell: (Fireworks.greatGaze(top: top, t), top + Fireworks.greatOver * 0.55)
            case .lighting: (YearSign.Lighting.gaze(foot: top * 0.5, top: sign.top, t), (top * 0.5 + sign.top) / 2)
            }
            if let y, canCelebrate, !input.isActive, !input.dragging, abs(renderer.cart?.speed ?? 0) < 0.3 {
                let to = still ? held : y
                // From the year to the sky over it, held still, is a cut too.
                if still, gaze.weight == 1, gaze.y != to { cut() }
                gaze.y = to
            } else {
                watching = nil
            }
        }
        let to: Float = watching == nil ? 0 : 1
        if still, gaze.weight != to {
            gaze.weight = to
            cut()
        }
        gaze.weight += (to - gaze.weight) * (1 - expf(-3 * dt))
    }

    /// Back to the full rate, drawing again if the view had stopped.
    private func wake() {
        lastInput = CACurrentMediaTime()
        guard view.isShown else { return }
        view.preferredFramesPerSecond = circling ? ForestMetalView.idleRate : ForestMetalView.fullRate
        view.isPaused = false
    }

    private func slowDown(_ now: Double) {
        let quiet = now - lastInput
        guard !circling, view.keys.isEmpty, quiet > 0.5 else { return }
        if !renderer.wind && renderer.weather == .clear && !settings.now.weather && !renderer.blinking && !renderer.meteorsFall && renderer.visitor == nil && !renderer.flyoverAirborne && quiet > 1.5 {
            view.isPaused = true
        } else if view.preferredFramesPerSecond != ForestMetalView.idleRate {
            view.preferredFramesPerSecond = ForestMetalView.idleRate
        }
    }

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { wake() }

    public func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(now - last, 0.1))
        // Up to 5 s at once, so it catches up after the forest was out of sight.
        let wall = Date()
        renderer.weather.step(to: settings.now.weather ? .at(wall, morning: renderer.sky.morning, winter: renderer.season == "winter") : .clear, dt: min(now - last, 5))
        if settings.weatherName != renderer.weather.name { settings.weatherName = renderer.weather.name }
        renderer.cloudTime += dt
        renderer.stepFalling(dt)
        // With the system's Dim Flashing Lights on the sky only brightens gently; with the forest's
        // motion off nothing lights up. The thunder rolls either way.
        (renderer.flashes, renderer.softFlashes) = (canCelebrate && renderer.wind, MADimFlashingLightsEnabled())
        if let t = renderer.storm.step(now: wall.timeIntervalSince1970, weather: renderer.weather, playing: self.view.isShown && !circling, eyeY: Double(camera.position.y)) {
            // From the left or the right of the way the camera looks.
            let right = SIMD2(cosf(camera.yaw), -sinf(camera.yaw))
            sounds.thunder(t, pan: right.x * Float(cos(t.bearing)) + right.y * Float(sin(t.bearing)))
        }
        last = now
        let before = camera.position, yaw = camera.yaw
        #if os(iOS)
        self.view.panning = god != nil
        #endif
        let input = input()
        if !held, !circling, !inTimeline { renderer.ride(cartView, input, &ground, dt: dt, busy: guide.speaking) }
        watchGreatShell(input, dt: dt)
        stepVisitor(input, now, dt: dt)
        look(input, dt: dt)
        stepDrones(input, now, dt: dt)
        dragged = .zero
        // On the tour, steered, coasting, or the view still gliding: not idle yet.
        if touring || input.isActive || simd_distance(before, camera.position) > 2e-3 || abs(camera.yaw - yaw) > 2e-4 { lastInput = now }
        guide.follow(renderer.tour, seen: tourSeen)
        if settings.touring != touring { settings.touring = touring }
        if renderer.tour?.stop != tourStop {
            tourStop = renderer.tour?.stop
            if let tourStop { onRide?(.stop(grove: tourStop)) }
        }
        // Told the frame after, once the guide has said goodbye: its goodbye hushes whatever came before.
        if cameHome { onRide?(.home) }
        cameHome = renderer.tour?.done == true
        if let c = renderer.cart {
            renderer.lightTree(near: SIMD2(c.x, c.z), speed: c.speed, dt: dt)
            if !circling, now - poseAt > 0.08 {
                poseAt = now
                onPose?(c.x, c.z, c.yaw, c.speed)
            }
        }
        renderer.stepMeteors(dt)
        renderer.stepFireworks(dt)
        stepNewYear(now)
        let date = Date()
        if let lighting, !saluted {
            lastInput = now
            let since = now - lighting - YearSign.Lighting.salute
            if since >= 0 {
                saluted = true
                if canCelebrate, since < 1 { sounds.bang(after: renderer.launchSalute(from: camera)) }
            }
        }
        let year = YearSign.shown(date, tried: drop?.tried == true), tryLights = Self.tried?.hasPrefix("light") == true
        renderer.forestLit = tryLights || YearSign.lightsUp(date)
        // With no year up the sunburst waits at the top.
        renderer.yearSign = year == nil && !tryLights && !YearSign.lightsUp(date) ? nil
            : (year, year == nil ? 0 : YearSign.time(date, show: drop.map { now - $0.start }), signYaw,
               YearSign.Lighting.time(date, played: lighting.map { now - $0 } ?? (Self.tried == "lighting" ? 0 : nil)))
        // They wait for a view of the sky from the cart.
        if shells > 0, canCelebrate, !renderer.celebrating {
            sounds.bang(after: renderer.launchFireworks(shells: shells, from: camera))
            shells = 0
        }
        if renderer.celebrating { lastInput = now }
        if renderer.wind { renderer.windTime += dt }
        let flown = renderer.flyoverClock ?? 0
        renderer.flyoverClock = flown + dt
        // The Cyberwing's engines and a landing's cues (wingSound.ts), heard from the camera.
        if let w = renderer.flyoverWorld, let t = renderer.flyoverClock {
            sounds.wing(Flyover.sound(t, w, ear: camera.position))
            if let c = Flyover.cue(from: flown, to: t, w) { sounds.cue(c.kind, away: simd_distance(c.at, camera.position)) }
        }
        slowDown(now)

        let size = view.drawableSize
        guard size.width > 0, size.height > 0, let drawable = view.currentDrawable, let cb = queue.makeCommandBuffer() else { return }
        // Render at the display's point resolution: half on a Retina screen, full on a 1x one.
        upscaler.prepare(output: Int(size.width), Int(size.height), scale: Float(1 / pixelsPerPoint), mode: .temporal)
        let jitter = upscaler.nextJitter()
        renderer.encode(cb, pass: upscaler.pass(), camera: camera, aspect: Float(size.width / size.height), jitter: jitter,
                        size: upscaler.inputSize, onStats: { _ in })
        upscaler.encode(cb, jitter: jitter, to: drawable.texture)
        if let onScreenshot {
            copy(drawable.texture, cb, to: onScreenshot)
            self.onScreenshot = nil
        }
        cb.present(drawable)
        // Idling, the GPU slows its clock, so those frames say nothing about its speed.
        let idle = view.preferredFramesPerSecond == ForestMetalView.idleRate, level = picture.current
        cb.addCompletedHandler { [weak self] cb in
            let ms = (cb.gpuEndTime - cb.gpuStartTime) * 1000
            DispatchQueue.main.async { self?.timed(ms, size, idle: idle, level: level) }
        }
        cb.commit()
    }

    /// Keeps the panel's speed, and with the picture on automatic, steps down a level when the
    /// forest runs too slowly. Debug builds print the speed every second with `-ForestTiming YES`.
    private func timed(_ ms: Double, _ size: CGSize, idle: Bool, level: ForestQuality?) {
        if choice.picked == nil, !idle, !overhead, level == picture.current, pace.tooSlow(ms),
           let i = level.flatMap(renderer.qualities.firstIndex(of:)), i + 1 < renderer.qualities.count {
            choice.settled = renderer.qualities[i + 1]
            show(renderer.qualities[i + 1])
        }
        gpuMs += ms
        frames += 1
        let now = CACurrentMediaTime()
        guard now - reportAt > 1 else { return }
        let fps = Double(frames) / (now - reportAt), mean = gpuMs / Double(frames)
        if picture.open { picture.speed = String(format: "%.0f frames a second, GPU %.1f ms", fps, mean) + (idle ? " (idling)" : "") }
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "ForestTiming") {
                print(String(format: "[forest] %@, %.0f fps, GPU %.2f ms, %.0fx%.0f from %dx%d", picture.current?.name ?? "", fps, mean,
                             size.width, size.height, upscaler.inputSize.0, upscaler.inputSize.1))
            }
        #endif
        (gpuMs, frames, reportAt) = (0, 0, now)
    }
}
