// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// When and where lightning strikes, from the wall clock alone like the rest of the weather: the
// game's own (storm.ts), so both forests flash at the same moment. Each slot holds one strike at
// most, in its first part, so two flashes are never less than 5 s apart, and each is a single
// pulse: well inside the three flashes a second that can harm people with photosensitive epilepsy.
// web/tests/forestSky.test.mjs works out the tests' fixture with the game.

import Foundation
import simd

struct Strike: Equatable {
    /// Length of a slot, s, and the least time between two flashes.
    static let slot = 14.0, gap = 5.0
    /// Chance a slot has a strike with the storm at its height.
    static let chance = 0.6
    /// Speed of sound, m/s.
    static let soundSpeed = 343.0
    /// Height of the cloud a bolt comes from, m; and how far off its far end is drawn.
    static let cloudBase = 900.0, drawnAt = 500.0

    /// The flash, seconds since the epoch.
    let at: Double
    /// It strikes if this is under `chance` times the storm's strength.
    let roll: Double
    let seed: Int
    /// Ground bearing, atan2(z, x); and how far off, m.
    let bearing, distance: Double
    /// 0 to 1.
    let strength: Double
    /// Inside the cloud: the sky lights up and no bolt shows.
    let sheet: Bool
    /// How far the bolt's top leans to the side, as a share of its height.
    let lean: Double

    /// The strike slot `k` may hold.
    init(slot k: Int) {
        var roll = ForestWeather.Rolls(k, 0x7b01)
        self.roll = roll.next()
        at = Double(k) * Self.slot + roll.next() * (Self.slot - Self.gap)
        seed = 1 + Int(roll.next() * 1e6)
        bearing = roll.next() * 2 * .pi
        distance = 700 + 2800 * pow(roll.next(), 1.3)
        strength = 0.7 + 0.3 * roll.next()
        sheet = roll.next() < 0.4
        lean = 0.5 * (roll.next() - 0.5)
    }

    /// How much it lights the forest `age` seconds after it, 0 to 1: up at once, then one smooth fade.
    func glow(_ age: Double) -> Double {
        guard age >= 0, age <= 1.5 else { return 0 }
        let near = 1 / (1 + pow(distance / 2200, 2))
        return min(1, max(0, strength * (sheet ? 0.6 : 1) * near * min(1, age / 0.03) * exp(-age / (sheet ? 0.3 : 0.17))))
    }

    /// The same strike for people who have asked for no flashing: the sky brightens gently over a
    /// third of a second to under a third of the flash, and fades over a second.
    func softGlow(_ age: Double) -> Double {
        guard age >= 0, age <= 1.5 else { return 0 }
        let near = 1 / (1 + pow(distance / 2200, 2))
        return 0.3 * strength * (sheet ? 0.6 : 1) * near * ForestWeather.smooth(0, 0.3, age) * (1 - ForestWeather.smooth(0.4, 1.4, age))
    }

    /// The bolt's ends from the eye: scaled down about it until it is inside the far plane, so it
    /// looks just as it would at its true distance.
    func ends(eyeY: Double) -> (start: SIMD3<Double>, end: SIMD3<Double>) {
        let k = Self.drawnAt / hypot(distance, Self.cloudBase)
        let c = cos(bearing), n = sin(bearing), side = lean * Self.cloudBase
        return (SIMD3((c * distance - n * side) * k, (Self.cloudBase - eyeY) * k, (n * distance + c * side) * k),
                SIMD3(c * distance * k, -eyeY * k, n * distance * k))
    }

    /// The way to the flash, for the sky and the light it throws.
    var toward: SIMD3<Float> { simd_normalize(SIMD3(Float(cos(bearing)), 0.5, Float(sin(bearing)))) }
}

/// One straight piece of a bolt, from the eye. Must match Shaders.metal.
struct BoltPiece {
    /// One end, and the piece's half width, m.
    var a: SIMD4<Float>
    /// The other, and its level.
    var b: SIMD4<Float>
}

extension Strike {
    /// The bolt's shape: a jagged channel from the cloud to the ground, and a few forks off it that
    /// stop in the air. The same strike is always the same shape.
    func pieces(eyeY: Double) -> [BoltPiece] {
        var roll = ForestWeather.Rolls(seed, 0xb017)
        func rand() -> Float { Float(roll.next()) }
        let e = ends(eyeY: eyeY), from = SIMD3<Float>(e.start), to = SIMD3<Float>(e.end)
        let along = to - from, length = simd_length(along)
        let across = simd_normalize(simd_cross(along, simd_normalize(from + to)))
        let depth = simd_normalize(simd_cross(along, across))
        var pieces: [BoltPiece] = []
        /// A channel of `n` pieces that wanders a share `rough` of its length off the straight line.
        func channel(_ from: SIMD3<Float>, _ to: SIMD3<Float>, _ n: Int, rough: Float, width: Float, level: Float, pinned: Bool) -> [SIMD3<Float>] {
            var points = [from], off = SIMD2<Float>(0, 0)
            let reach = simd_length(to - from)
            for i in 1...n {
                let t = Float(i) / Float(n)
                off += SIMD2(rand() - 0.5, rand() - 0.5) * rough * reach / sqrtf(Float(n)) * 2
                // The foot, and a fork's root, stay where they belong.
                let hold = pinned ? sinf(.pi * t) : 1
                points.append(from + (to - from) * t + (across * off.x + depth * off.y) * (i == n && pinned ? 0 : max(hold, 0.25)))
            }
            for (p, q) in zip(points, points.dropFirst()) { pieces.append(BoltPiece(a: SIMD4(p, width), b: SIMD4(q, level))) }
            return points
        }
        let main = channel(from, to, 28, rough: 0.09, width: 0.8, level: 1, pinned: true)
        for _ in 0..<(2 + Int(rand() * 3)) {
            let root = main[3 + Int(rand() * 18)]
            let way = simd_normalize(simd_normalize(along) + across * (rand() - 0.5) * 1.6 + depth * (rand() - 0.5) * 0.8)
            _ = channel(root, root + way * length * (0.12 + 0.2 * rand()), 9, rough: 0.12, width: 0.4, level: 0.45, pinned: false)
        }
        return pieces
    }
}

/// The storm as the forest sees it: the strike in the sky now, its bolt, and when its thunder is due.
public struct StormSky {
    /// A strike is made ready this long before its flash, s.
    static let lead = 2.5
    /// Fog past this (ForestWeather.gray) hides the bolt; the sky still lights up.
    static let boltFog = 0.5

    private(set) var strike: Strike?
    /// Seconds since the flash.
    private(set) var age = 0.0
    private(set) var bolt: [BoltPiece] = []
    private var done = -1, heard = false

    public init() {}

    /// A thunder to play: how long until it is heard, s, which way it is (atan2(z, x)), how far and how strong.
    public struct Thunder {
        public let wait, bearing, distance, strength: Double
        public let seed: Int
    }

    /// Moves the storm on, as Lightning.tsx's frame loop does.
    ///
    /// :param now: Seconds since the epoch.
    /// :param weather: The weather drawn.
    /// :param playing: False while the forest is out of sight: nothing strikes.
    /// :returns: The thunder of a strike that has just flashed.
    public mutating func step(now: Double, weather: ForestWeather, playing: Bool, eyeY: Double) -> Thunder? {
        if strike == nil {
            guard weather.stormy > 0, playing else { return nil }
            let k = Int(floor((now + Self.lead) / Strike.slot))
            guard k != done else { return nil }
            let s = Strike(slot: k)
            guard s.at <= now + Self.lead else { return nil }
            done = k
            // Missed while the forest was out of sight.
            guard s.at >= now, s.roll < Strike.chance * weather.stormy else { return nil }
            show(s, fog: weather.gray, eyeY: eyeY)
        }
        guard let s = strike else { return nil }
        age = now - s.at
        if age > 1.5 {
            strike = nil
            bolt = []
            return nil
        }
        guard !heard, age >= 0 else { return nil }
        heard = true
        return Thunder(wait: s.distance / Strike.soundSpeed - age, bearing: s.bearing, distance: s.distance, strength: s.strength, seed: s.seed)
    }

    /// Holds a bolt in the sky at an age, for a still picture: the first near one that strikes
    /// within 20 degrees of a bearing.
    public mutating func pin(age: Double, toward bearing: Double, eyeY: Double) {
        func off(_ s: Strike) -> Double { abs(atan2(sin(s.bearing - bearing), cos(s.bearing - bearing))) }
        guard let s = (0..<4000).lazy.map({ Strike(slot: $0) }).first(where: { !$0.sheet && $0.distance < 1500 && off($0) < 0.35 }) else { return }
        show(s, fog: 0, eyeY: eyeY)
        self.age = age
        heard = true
    }

    private mutating func show(_ s: Strike, fog: Double, eyeY: Double) {
        strike = s
        heard = false
        age = -Self.lead
        bolt = !s.sheet && fog < Self.boltFog ? s.pieces(eyeY: eyeY) : []
    }

    /// The flash drawn now: the way to it, and its strength, 0 to 1.
    ///
    /// :param soft: The slow glow, in place of the flash.
    func flash(soft: Bool) -> SIMD4<Float> { strike.map { SIMD4($0.toward, Float(soft ? $0.softGlow(age) : $0.glow(age))) } ?? SIMD4(1, 0, 0, 0) }
}
