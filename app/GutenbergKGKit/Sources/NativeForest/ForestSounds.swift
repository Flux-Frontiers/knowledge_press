// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The forest's outdoor sounds: the game's recordings (web/public/sounds), mixed by the sky and the
// season by its rules (ambience.ts). web/tests/forestSky.test.mjs works out the tests' fixture with
// the game.

import AVFoundation

final class ForestSounds {
    enum Bed: String, CaseIterable {
        /// The rain has no recording: `ForestSounds.rain` makes it.
        case crickets, frogs, dawn, birds, wind, rain

        /// Its level at full weight.
        var level: Float {
            switch self {
            case .crickets, .dawn: 0.25
            case .frogs, .birds: 0.125
            case .wind: 0.1
            case .rain: 0.35
            }
        }
    }

    /// A call now and then: how many recordings, the mean seconds between calls, and the level.
    enum Call: String, CaseIterable {
        case owl, woodpecker

        var spec: (files: Int, every: Double, level: Float) { self == .owl ? (4, 45, 0.2) : (3, 70, 0.075) }
    }

    /// What the sounds go by.
    struct Scene {
        /// 0, which stops them, to 1.
        var volume: Float = 0
        /// A voice is speaking, which stops them too.
        var voice = false
        /// The sky's, 0 to 1 (SkyMoment).
        var daylight = 0.0, morning = 0.0, evening = 0.0
        var season = "summer"
        var wind = true
        /// Solar time, 0 to 24; birds go quiet around midday.
        var hour = 9.0
        /// How hard it rains, 0 to 1.
        var rain = 0.0

        /// Each bed's weight, 0 to 1.
        var mix: [Bed: Double] {
            func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
                let t = min(1, max(0, (x - a) / (b - a)))
                return t * t * (3 - 2 * t)
            }
            // Dusk: the insects and frogs start while the sun is still up, and the birds settle.
            let night = max(1 - smooth(0.15, 0.55, daylight), 0.6 * evening), day = smooth(0.3, 0.8, daylight)
            let warm: Double = ["summer": 1, "spring": 0.8, "autumn": 0.7][season] ?? 0
            let birdy: Double = ["spring": 1, "summer": 0.85, "autumn": 0.5][season] ?? 0.2
            let chorus = morning * smooth(0.05, 0.4, daylight)
            let lull = smooth(10, 12, hour) * (1 - smooth(14, 16, hour))
            let singing: Double = (1 - 0.6 * chorus) * (1 - 0.6 * lull) * (1 - 0.7 * evening)
            // In rain the birds and insects go quiet, and the frogs sing on (ambience.ts inRain).
            let wet = Self.inRain(rain)
            return [
                .crickets: wet.dry * night * warm,
                .frogs: season == "spring" || season == "summer" ? night : 0,
                .dawn: wet.dry * chorus * birdy,
                .birds: wet.dry * day * birdy * singing,
                .wind: !wind ? 0 : season == "winter" ? 0.3 : 0.15,
                .rain: wet.bed,
            ]
        }

        /// What rain does to the mix: the share of the birds and insects left, and the rain's own weight.
        static func inRain(_ rain: Double) -> (dry: Double, bed: Double) {
            func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
                let t = min(1, max(0, (x - a) / (b - a)))
                return t * t * (3 - 2 * t)
            }
            return (1 - 0.85 * smooth(0.05, 0.5, rain), smooth(0, 1, rain).squareRoot())
        }

        /// The call that can sound: owls at night, woodpeckers on warm days; none in the rain.
        var call: Call? { rain >= 0.1 ? nil : daylight < 0.25 ? .owl : daylight > 0.6 && season != "winter" ? .woodpecker : nil }
    }

    /// Solar time at a longitude, 0 to 24 hours.
    static func solarHour(_ at: Date, lon: Double) -> Double {
        let h = (at.timeIntervalSince1970 / 3600 + lon / 15).truncatingRemainder(dividingBy: 24)
        return h < 0 ? h + 24 : h
    }

    /// A recording made to loop: its end fades into its start, so the seam never clicks.
    ///
    /// :param fade: Samples the two overlap.
    /// :param from: Where in the loop to begin.
    static func loop(_ x: [Float], fade: Int, from: Int) -> [Float] {
        let n = x.count - fade
        return (0..<n).map {
            let i = ($0 + from) % n
            guard i < fade else { return x[i] }
            // By power: the two are unalike, and would dip in the middle by amplitude.
            let t = Float(i) / Float(fade)
            return x[i] * t.squareRoot() + x[n + i] * (1 - t).squareRoot()
        }
    }

    private let dir: URL
    /// Everything that plays happens here: starting the Mac's sound can take a second.
    private let queue = DispatchQueue(label: "forest sounds", qos: .userInitiated)
    private var scene = Scene()
    private var humming: Float = 0
    private var winging: (level: Float, rate: Float, cutoff: Float)?
    /// The drone show's sound, once made; whether it is being made; and where the show was when last heard from.
    private var score: AVAudioPCMBuffer?
    private var scoring = false
    private var showing: (t: Double, at: Double)?
    private var player: Player?
    private var timer: DispatchSourceTimer?

    /// :param dir: The folder of recordings; one that is missing is silent.
    init(dir: URL) { self.dir = dir }

    deinit { timer?.cancel() }

    /// Brings the sounds toward those for now. Call about once a second.
    func show(_ scene: Scene) {
        queue.async { [self] in
            self.scene = scene
            // Another output, such as headphones, stops the engine: start over on it.
            if player?.running == false { stop() }
            guard player == nil, scene.volume > 0, let new = try? Player(dir: dir) else { return }
            player = new
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now(), repeating: 0.05, leeway: .milliseconds(10))
            t.setEventHandler { [weak self] in
                guard let self, let player = self.player else { return }
                player.step(self.scene, dt: 0.05)
                player.hum(self.humming, dt: 0.05)
                player.wing(self.winging, dt: 0.05)
                if let score = self.score { player.drones(score, at: self.showTime, dt: 0.05) }
                if self.scene.volume == 0, player.silent { self.stop() }
            }
            t.resume()
            timer = t
        }
    }

    /// Follows the drone show; call each frame it moves. It falls silent when the calls stop. The sound is
    /// made at the first call, which takes some seconds, and joins the show when it is ready.
    ///
    /// :param t: Seconds into the show.
    func drones(_ t: Float) {
        let at = CACurrentMediaTime()
        queue.async { [self] in
            showing = (Double(t), at)
            guard score == nil, !scoring else { return }
            scoring = true
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let made = Player.buffer(DroneScore())
                self?.queue.async { self?.score = made }
            }
        }
    }

    /// Seconds into the drone show now; nil while it is stopped.
    private var showTime: Double? {
        guard let showing else { return nil }
        let since = CACurrentMediaTime() - showing.at
        return since < 0.3 ? showing.t + since : nil
    }

    /// Fireworks heard from far off, as loud as the other sounds allow.
    ///
    /// :param delays: Seconds from now to each bang.
    func bang(after delays: [Float]) {
        for d in delays { queue.asyncAfter(deadline: .now() + Double(d)) { [weak self] in self?.player?.bang() } }
    }

    /// A far shell's bang: a low thud and its rumble, and a crack that small speakers can play.
    static let bang: [Float] = {
        var low: Float = 0, lower: Float = 0, mid: Float = 0, under: Float = 0
        return (0..<Int(1.6 * 44100)).map { i in
            let t = Float(i) / 44100
            let noise = Float.random(in: -1...1)
            low += (noise - low) * 0.035
            lower += (low - lower) * 0.06
            mid += (noise - mid) * 0.16
            under += (mid - under) * 0.05
            let crack = (mid - under) * (5 * expf(-16 * t) + expf(-3.5 * t))
            let thud = sinf(2 * .pi * (48 * t + 1.5 * (1 - expf(-18 * t)))) * expf(-9 * t) * 0.5
            return (thud + crack + lower * 5 * expf(-3.2 * t)) * min(1, t * 400) * min(1, (1.6 - t) * 10)
        }
    }()

    /// A strike's thunder, when its sound gets here (weatherSound.ts).
    ///
    /// :param pan: -1 from the left to 1 from the right.
    func thunder(_ t: StormSky.Thunder, pan: Float) {
        queue.async { [weak self] in
            // Made while the sound is still on its way.
            let made = Date(), sound = Self.thunder(distance: t.distance, strength: t.strength, seed: t.seed)
            self?.queue.asyncAfter(deadline: .now() + max(0, t.wait - Date().timeIntervalSince(made))) {
                self?.player?.play(sound, volume: 0.6, pan: min(1, max(-1, pan)))
            }
        }
    }

    /// Eight seconds of thunder: a crack when it is near, then the rumble rolling in from along the
    /// bolt, duller and softer the farther off it is.
    static func thunder(distance: Double, strength: Double, seed: Int) -> [Float] {
        var roll = ForestWeather.Rolls(seed, 0x7d3)
        func rand() -> Float { Float(roll.next()) }
        let rate: Float = 44100, far = Float(min(1, max(0, (distance - 700) / 2800)))
        // The air takes the highs: a far strike is all rumble.
        let dull = 0.05 - 0.038 * far, near = powf(1 - far, 2), level = Float(strength) * (1 - 0.6 * far)
        // The rumble's swells: the bolt's parts are at different distances.
        let swells = (0..<6).map { i in (at: 0.15 + Float(i) * (0.5 + 0.5 * rand()) * (0.7 + far), size: (0.5 + 0.5 * rand()) / (1 + 0.45 * Float(i))) }
        var low: Float = 0, lower: Float = 0, mid: Float = 0, under: Float = 0
        return (0..<Int(8 * rate)).map { i in
            let t = Float(i) / rate, noise = 2 * rand() - 1
            low += (noise - low) * dull
            lower += (low - lower) * dull * 1.6
            mid += (noise - mid) * 0.2
            under += (mid - under) * 0.04
            var swell: Float = 0
            for s in swells where t > s.at { swell += s.size * min(1, (t - s.at) * 12) * expf(-(t - s.at) * (1.1 - 0.4 * far)) }
            let crack = (mid - under) * near * (4 * expf(-14 * t) + 1.2 * expf(-3 * t))
            return (crack + lower * swell * (7 + 5 * far)) * level * min(1, t * 300) * min(1, (8 - t) * 2)
        }
    }

    /// Twelve seconds of steady rain, which loops: the hiss of the drops on the leaves over their
    /// patter on the ground.
    static let rain: [Float] = {
        var hiss: Float = 0, under: Float = 0, patter: Float = 0, slow: Float = 0, drop: Float = 0
        return (0..<12 * 44100).map { i in
            let noise = Float.random(in: -1...1)
            hiss += (noise - hiss) * 0.55
            under += (hiss - under) * 0.12
            patter += (noise - patter) * 0.06
            slow += (patter - slow) * 0.01
            // Now and then a big drop lands close by.
            if Float.random(in: 0..<1) < 0.0009 { drop = .random(in: 0.3...1) }
            drop *= 0.996
            return (hiss - under) * 0.55 + (patter - slow) * (1.1 + 1.6 * drop)
        }
    }()

    /// Sets the visiting craft's drone, 0 to 1 (hum.ts).
    func hum(_ level: Float) { queue.async { [weak self] in self?.humming = level } }

    /// A soft rush of air, as the craft's iris opens.
    func sigh() { queue.async { [weak self] in self?.player?.play(Self.sigh, volume: 1) } }

    /// Ten seconds of the drone, which loops: two saws a little apart, a sine an octave up, all
    /// under a 380 Hz low-pass, with a tremolo.
    static let hum: [Float] = {
        let rate = 44100, n = 10 * rate
        // A table of a sine whole in ten seconds: every partial is a whole number of turns in them.
        let sine = (0..<n).map { sinf(2 * .pi * Float($0) / Float(n)) }
        var partials: [(turns: Int, gain: Float)] = [(1106, 0.5)]
        for f in [550, 554] { for k in 1...24 { partials.append((f * k, 0.35 * 2 / (.pi * Float(k)))) } }
        partials = partials.map { ($0.turns, $0.gain / (1 + powf(Float($0.turns) / 3800, 4)).squareRoot()) }
        var out = [Float](repeating: 0, count: n)
        for p in partials {
            var at = 0
            for i in 0..<n {
                out[i] += sine[at] * p.gain
                at += p.turns
                if at >= n { at -= n }
            }
        }
        return out.enumerated().map { 0.18 * Float(2).squareRoot() * $1 * (0.75 + 0.25 * sine[$0 * 55 % n]) }
    }()

    /// Sets the Cyberwing's engines as heard now (Flyover.sound), or nil to let them go (wingSound.ts).
    func wing(_ sound: (level: Float, rate: Float, cutoff: Float)?) { queue.async { [weak self] in self?.winging = sound } }

    /// A landing's cue, as loud as its distance allows.
    ///
    /// :param away: Meters from the listener to where it happens.
    func cue(_ kind: Flyover.Cue, away: Float) {
        let near = Flyover.heardAt / (Flyover.heardAt + away)
        queue.async { [weak self] in
            // Twice the game's gains: its sounds' master plays at twice the setting (ambience.ts).
            switch kind {
            case .touchdown: self?.player?.play(Self.thump, volume: 1.0 * near)
            case .crate: self?.player?.play(Self.chime, volume: 0.7 * near)
            }
        }
    }

    /// Ten seconds of the Cyberwing's engines, which loop (wingSound.ts): a turbine's whine at
    /// 740 Hz and a twin 0.4 Hz off it, two harmonics, a 92 Hz thrum, and a rush of low-passed noise.
    static let wing: [Float] = {
        let rate = 44100, n = 10 * rate
        let sine = (0..<n).map { sinf(2 * .pi * Float($0) / Float(n)) }
        // Turns in the ten seconds, and gains.
        let partials: [(turns: Int, gain: Float)] = [(7400, 0.25), (7404, 0.25), (14800, 0.15), (22200, 0.08), (920, 0.3), (1840, 0.15)]
        var out = [Float](repeating: 0, count: n)
        for p in partials {
            var at = 0
            for i in 0..<n {
                out[i] += sine[at] * p.gain
                at += p.turns
                if at >= n { at -= n }
            }
        }
        // Round the loop twice, so the filters' state meets itself at the seam.
        let noise = (0..<n).map { _ in Float.random(in: -1...1) }
        var a: Float = 0, b: Float = 0
        for pass in 0..<2 {
            for i in 0..<n {
                a += (noise[i] - a) * 0.12
                b += (a - b) * 0.12
                if pass == 1 { out[i] += 1.8 * b }
            }
        }
        let peak = out.reduce(0) { max($0, abs($1)) }
        return out.map { $0 / peak * Float(2).squareRoot() }
    }()

    /// The touchdown: a low thump sliding down, and a puff of air.
    static let thump: [Float] = {
        var low: Float = 0
        return (0..<44100).map { i in
            let t = Float(i) / 44100
            low += (.random(in: -1...1) - low) * 0.05
            return (sinf(2 * .pi * (40 * t + 0.6 * (1 - expf(-6 * t)))) * 0.7 + low * 2) * expf(-7 * t) * min(1, t * 200) * Float(2).squareRoot()
        }
    }()

    /// The crate set down: a clunk, then two notes a fifth apart, C6 and G6.
    static let chime: [Float] = {
        var low: Float = 0
        return (0..<Int(1.8 * 44100)).map { i in
            let t = Float(i) / 44100
            low += (.random(in: -1...1) - low) * 0.2
            var v = (sinf(2 * .pi * 120 * t) * 0.6 + low) * expf(-25 * t)
            for (at, f) in [(Float(0.25), Float(1046.5)), (0.4, 1568)] where t > at {
                let u = t - at
                v += (sinf(2 * .pi * f * u) + 0.3 * sinf(4 * .pi * f * u)) * 0.25 * expf(-3 * u) * min(1, u * 400)
            }
            return v * min(1, (1.8 - t) * 10) * Float(2).squareRoot()
        }
    }()

    static let sigh: [Float] = {
        let n = Int(1.4 * 44100)
        var low: Float = 0, band: Float = 0
        return (0..<n).map { i in
            let t = Float(i) / Float(n), f = 2 * sinf(.pi * 1800 * powf(300 / 1800, t) / 44100)
            low += f * band
            band += f * (.random(in: -1...1) * sinf(.pi * t) - low - band / 1.2)
            return band / 1.2 * 0.12 * Float(2).squareRoot()
        }
    }()

    private func stop() {
        timer?.cancel()
        (timer, player) = (nil, nil)
    }

    /// The sounds under way.
    final class Player {
        let engine = AVAudioEngine()
        private let dir: URL
        private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        private let master = AVAudioMixerNode()
        private let caller = AVAudioPlayerNode()
        private var callEnds = Date.distantPast
        /// The fireworks' bangs, taken in turn so they overlap.
        private var guns: [AVAudioPlayerNode] = []
        private var fired = 0
        private var beds: [Bed: AVAudioPlayerNode] = [:]
        /// The beds' gains now, and the whole's.
        private var gains: [Bed: Float] = [:]
        private var volume: Float = 0
        private var drone: (node: AVAudioPlayerNode, level: Float)?
        /// The Cyberwing's engines: the loop, a varispeed for the spool and the Doppler (a player
        /// node's own rate does nothing into a plain mixer), and a low-pass.
        private var engines: (node: AVAudioPlayerNode, speed: AVAudioUnitVarispeed, low: AVAudioUnitEQ, level: Float)?

        /// The drone show's sound, and where in it the node began.
        private var show: (node: AVAudioPlayerNode, from: Double, level: Float)?

        /// :param offline: Renders by hand in this format, for tests, not to the Mac's output.
        init(dir: URL, offline: AVAudioFormat? = nil) throws {
            self.dir = dir
            if let offline {
                try engine.enableManualRenderingMode(.offline, format: offline, maximumFrameCount: 4096)
            } else if engine.outputNode.outputFormat(forBus: 0).sampleRate == 0 {
                throw ExportError(description: "no sound output")
            }
            master.outputVolume = 0
            engine.attach(master)
            engine.connect(master, to: engine.mainMixerNode, format: nil)
            engine.attach(caller)
            engine.connect(caller, to: master, format: format)
            try engine.start()
        }

        deinit { engine.stop() }

        var running: Bool { engine.isRunning }
        var silent: Bool { volume < 0.001 }

        func step(_ scene: Scene, dt: Double) {
            func ease(_ a: Float, _ b: Float, over s: Double) -> Float { b + (a - b) * Float(exp(-dt / s)) }
            volume = ease(volume, scene.voice ? 0 : scene.volume, over: 0.6)
            master.outputVolume = volume
            guard scene.volume > 0, engine.isRunning else { return }
            let mix = scene.mix
            for bed in Bed.allCases {
                let want = Float(mix[bed]!)
                if want > 0.001, beds[bed] == nil { beds[bed] = start(bed) }
                guard let node = beds[bed] else { continue }
                // Dusk and dawn are slow; a season or time picked crossfades over a few seconds.
                let gain = ease(gains[bed] ?? 0, want, over: 2)
                gains[bed] = gain
                node.volume = gain
                // Out of season or hours: a minute is 10 MB, so let it go.
                if want <= 0.001, gain < 0.001 {
                    engine.detach(node)
                    (beds[bed], gains[bed]) = (nil, nil)
                }
            }
            if let call = scene.call, Double.random(in: 0..<1) < dt / call.spec.every { sound(call) }
        }

        private func start(_ bed: Bed) -> AVAudioPlayerNode {
            let node = AVAudioPlayerNode()
            node.volume = 0
            engine.attach(node)
            engine.connect(node, to: master, format: format)
            // The mixer turns a centered mono sound down 3 dB. The game does so only to the calls.
            let level = bed.level * Float(2).squareRoot()
            if let x = bed == .rain ? ForestSounds.rain.map({ $0 * level }) : samples(bed.rawValue, level: level) {
                // Starts anywhere in the loop, so every visit does not open on the same bird.
                let fade = 4 * 44100, loop = ForestSounds.loop(x, fade: fade, from: .random(in: 0..<(x.count - fade)))
                node.scheduleBuffer(buffer(loop), at: nil, options: .loops)
                node.play()
            }
            return node
        }

        /// Near or far, left or right: one owl, somewhere out in the trees.
        func sound(_ call: Call) {
            guard callEnds < Date(), let x = samples("\(call.rawValue)-\(Int.random(in: 1...call.spec.files))", level: call.spec.level) else { return }
            callEnds = Date() + Double(x.count) / 44100 + 1
            caller.volume = .random(in: 0.35...1)
            caller.pan = .random(in: -0.8...0.8)
            caller.scheduleBuffer(buffer(x))
            caller.play()
        }

        /// Low enough for a finale's to overlap.
        func bang() { play(ForestSounds.bang, volume: .random(in: 0.3...0.6), pan: .random(in: -0.4...0.4)) }

        /// Brings the craft's drone toward a level, and lets it go at 0.
        func hum(_ want: Float, dt: Double) {
            guard want > 0.001 || drone != nil, engine.isRunning else { return }
            if drone == nil {
                let node = AVAudioPlayerNode()
                engine.attach(node)
                engine.connect(node, to: master, format: format)
                node.volume = 0
                node.scheduleBuffer(buffer(ForestSounds.hum), at: nil, options: .loops)
                node.play()
                drone = (node, 0)
            }
            drone!.level += (want - drone!.level) * Float(1 - exp(-dt / 0.25))
            drone!.node.volume = drone!.level
            if want <= 0.001, drone!.level < 0.001 {
                engine.detach(drone!.node)
                drone = nil
            }
        }

        /// Brings the Cyberwing's engines toward the craft as heard now, and lets them go at nil.
        func wing(_ want: (level: Float, rate: Float, cutoff: Float)?, dt: Double) {
            guard want != nil || engines != nil, engine.isRunning else { return }
            if engines == nil {
                let node = AVAudioPlayerNode(), speed = AVAudioUnitVarispeed(), low = AVAudioUnitEQ(numberOfBands: 1)
                low.bands[0].filterType = .lowPass
                low.bands[0].bypass = false
                for n in [node, speed, low] as [AVAudioNode] { engine.attach(n) }
                engine.connect(node, to: speed, format: format)
                engine.connect(speed, to: low, format: format)
                engine.connect(low, to: master, format: format)
                node.volume = 0
                let x = ForestSounds.wing, from = Int.random(in: 0..<x.count)
                node.scheduleBuffer(buffer(Array(x[from...] + x[..<from])), at: nil, options: .loops)
                node.play()
                engines = (node, speed, low, 0)
            }
            let k = Float(1 - exp(-dt / 0.25))
            // Twice the game's 0.3: its sounds' master plays at twice the setting (ambience.ts).
            engines!.level += (0.6 * min(1, want?.level ?? 0) - engines!.level) * k
            engines!.node.volume = engines!.level
            if let want {
                engines!.speed.rate += (min(4, max(0.25, want.rate)) - engines!.speed.rate) * Float(1 - exp(-dt / 0.1))
                engines!.low.bands[0].frequency += (want.cutoff - engines!.low.bands[0].frequency) * k
            }
            if want == nil, engines!.level < 0.001 {
                for n in [engines!.node, engines!.speed, engines!.low] as [AVAudioNode] { engine.detach(n) }
                engines = nil
            }
        }

        /// Keeps the drone show's sound in step with the show, and lets it go at nil (showSound.ts).
        ///
        /// :param t: Seconds into the show.
        func drones(_ score: AVAudioPCMBuffer, at t: Double?, dt: Double) {
            guard engine.isRunning else { return }
            let rate = score.format.sampleRate, end = Double(score.frameLength) / rate
            if show == nil, let t, t < end - 0.3 {
                let node = AVAudioPlayerNode()
                engine.attach(node)
                // Past the sounds' master, at its level: a node cannot play louder than 1, and a show is well over the birds.
                engine.connect(node, to: engine.mainMixerNode, format: score.format)
                node.volume = 0
                node.scheduleBuffer(Self.tail(score, from: Int(t * rate)))
                node.play()
                show = (node, t, 0)
            }
            guard let now = show else { return }
            var inStep = t != nil
            // Before the node's first sound its time is not valid, and asking by it raises an exception.
            if let t, let last = now.node.lastRenderTime, last.isSampleTimeValid, let heard = now.node.playerTime(forNodeTime: last) {
                inStep = abs(now.from + Double(heard.sampleTime) / heard.sampleRate - t) < 0.12
            }
            // The game's 2.5 into a master at twice the setting, and less with the volume well up, so it never clips.
            let want = inStep ? min(1, 5 * volume) : 0
            let level = want + (now.level - want) * Float(exp(-dt / 0.03))
            now.node.volume = level
            show!.level = level
            // Out of step: let it fade, then start again from where the show is.
            if !inStep, level < 0.01 {
                engine.detach(now.node)
                show = nil
            }
        }

        static func buffer(_ score: DroneScore) -> AVAudioPCMBuffer {
            let n = score.left.count, b = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(standardFormatWithSampleRate: DroneScore.rate, channels: 2)!, frameCapacity: AVAudioFrameCount(n))!
            b.frameLength = b.frameCapacity
            for (side, x) in [score.left, score.right].enumerated() { b.floatChannelData![side].update(from: x, count: n) }
            return b
        }

        private static func tail(_ x: AVAudioPCMBuffer, from: Int) -> AVAudioPCMBuffer {
            let n = Int(x.frameLength) - from, b = AVAudioPCMBuffer(pcmFormat: x.format, frameCapacity: AVAudioFrameCount(n))!
            b.frameLength = b.frameCapacity
            for side in 0..<Int(x.format.channelCount) { b.floatChannelData![side].update(from: x.floatChannelData![side] + from, count: n) }
            return b
        }

        /// A sound over whatever else plays.
        func play(_ sound: [Float], volume: Float, pan: Float = 0) {
            guard engine.isRunning else { return }
            if guns.isEmpty {
                guns = (0..<8).map { _ in AVAudioPlayerNode() }
                for g in guns {
                    engine.attach(g)
                    engine.connect(g, to: master, format: format)
                }
            }
            let gun = guns[fired % guns.count]
            fired += 1
            gun.volume = volume
            gun.pan = pan
            gun.scheduleBuffer(buffer(sound), at: nil, options: .interrupts)
            gun.play()
        }

        /// A recording in mono. The loops are mastered at -23 LUFS: at half volume a level of 1 plays
        /// them at that, at full 6 dB up.
        private func samples(_ name: String, level: Float) -> [Float]? {
            guard let file = try? AVAudioFile(forReading: dir.appendingPathComponent("\(name).m4a")), file.processingFormat.sampleRate == 44100,
                  let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: b)) != nil, let x = b.floatChannelData else { return nil }
            let channels = Int(b.format.channelCount), gain = 2 * level / Float(channels)
            return (0..<Int(b.frameLength)).map { i in (0..<channels).reduce(0) { $0 + x[$1][i] } * gain }
        }

        private func buffer(_ x: [Float]) -> AVAudioPCMBuffer {
            let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(x.count))!
            b.frameLength = b.frameCapacity
            b.floatChannelData![0].update(from: x, count: x.count)
            return b
        }
    }
}
