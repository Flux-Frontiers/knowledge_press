// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Random weather: fog, cloud cover, rain and snow from the wall clock alone, the game's own (weather.ts), so
// both forests have the same at the same moment. web/tests/forestSky.test.mjs works out the
// tests' fixture with the game.

import Foundation

public struct ForestWeather: Equatable {
    public enum Kind: String { case clear, mist, fog, soup }

    /// The game's extra fog density, and cloud cover, 0 clear to 1 overcast.
    public var fog = 0.0, cloud = 0.0
    public var kind = Kind.clear
    /// What is falling, each 0 none to 1 heavy; the heaviest rain is a thunderstorm (ForestStorm.swift).
    public var rain = 0.0, snow = 0.0

    public static let clear = ForestWeather()
    /// Weather to pin, for testing.
    public static let pins: [String: ForestWeather] = [
        "clear": clear, "clouds": ForestWeather(cloud: 0.85), "mist": ForestWeather(fog: 0.012, cloud: 0.4, kind: .mist),
        "fog": ForestWeather(fog: 0.03, cloud: 0.6, kind: .fog), "soup": ForestWeather(fog: 0.085, cloud: 0.6, kind: .soup),
        "rain": ForestWeather(cloud: 1, rain: 0.75), "storm": ForestWeather(cloud: 1, rain: 1), "snow": ForestWeather(cloud: 1, snow: 0.85),
    ]

    /// The weather at a moment.
    ///
    /// :param morning: How much the sky is at dawn, 0 to 1; the higher, the likelier a fog.
    /// :param winter: What falls is snow.
    static func at(_ now: Date, morning: Double, winter: Bool = false) -> ForestWeather {
        // A fog builds, holds and burns off within its 12 minutes.
        let slot = now.timeIntervalSince1970 / 720, k = floor(slot), p = slot - k
        var roll = Rolls(Int(k), 0xf06), w = ForestWeather()
        let forms = roll.next() < 0.04 + 0.5 * min(1, max(0, morning)), kind = roll.next(), strength = 0.8 + 0.2 * roll.next()
        var amount = 0.0
        if forms {
            amount = smooth(0, 0.2, p) * (1 - smooth(0.55, 1, p))
            w.kind = kind < 0.16 ? .soup : kind < 0.55 ? .fog : .mist
            w.fog = pins[w.kind.rawValue]!.fog * strength * amount
            if amount < 0.02 { w.kind = .clear }
        }
        // Cloud eases from one value to the next over 40 minutes.
        let step = now.timeIntervalSince1970 / 2400, i = Int(floor(step))
        func cover(_ i: Int) -> Double {
            var roll = Rolls(i, 0x51ed)
            return min(1, max(0, (roll.next() - 0.35) / 0.55))
        }
        let drifting = cover(i) + (cover(i + 1) - cover(i)) * smooth(0, 1, step - floor(step))
        w.cloud = max(drifting, 0.6 * amount)
        // A shower comes only under heavy cloud, and builds and passes within its 10 minutes.
        let shower = now.timeIntervalSince1970 / 600, s = floor(shower), q = shower - s
        var fall = Rolls(Int(s), 0x4a19)
        if fall.next() < 0.5 {
            let falls = (0.3 + 0.7 * fall.next()) * smooth(0, 0.2, q) * (1 - smooth(0.7, 1, q)) * smooth(0.6, 0.85, drifting)
            if winter { w.snow = falls } else { w.rain = falls }
        }
        return w
    }

    /// Eases toward the weather due, so nothing jumps.
    mutating func step(to target: ForestWeather, dt: Double) {
        let k = 1 - exp(-dt / 3)
        func ease(_ a: Double, _ b: Double) -> Double { abs(b - a) < 1e-5 ? b : a + (b - a) * k }
        self = ForestWeather(fog: ease(fog, target.fog), cloud: ease(cloud, target.cloud), kind: target.kind,
                             rain: ease(rain, target.rain), snow: ease(snow, target.snow))
    }

    /// How far the sky and the fog go to fog gray, 0 to 1.
    var gray: Double { Self.smooth(0.004, 0.05, fog) }
    /// How far the sun and stars are lost, 0 to 1.
    var overcast: Double { max(gray, 0.75 * cloud) }
    /// How far the sky and fog go to gray with what is falling too: no rain from a blue sky.
    var skyGray: Double { max(gray, 0.85 * Self.smooth(0, 0.25, rain + snow)) }
    /// How much of a thunderstorm the rain is: only the heaviest, 0 none to 1.
    var stormy: Double { Self.smooth(0.78, 0.95, rain) }

    public var name: String {
        if stormy > 0.3 { return "Thunderstorm" }
        let most = max(rain, snow)
        if most > 0.05 { return most < 0.35 ? (snow > rain ? "Light snow" : "Light rain") : snow > rain ? "Snow" : "Rain" }
        switch kind {
        case .mist: return "Mist"
        case .fog: return "Fog"
        case .soup: return "Dense fog"
        case .clear: return cloud > 0.7 ? "Overcast" : cloud > 0.35 ? "Cloudy" : cloud > 0.05 ? "Partly cloudy" : "Clear"
        }
    }

    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    /// The game's dice for a slot (math.ts mulberry32): the same slot always rolls the same.
    struct Rolls {
        private var state: UInt32

        init(_ slot: Int, _ salt: UInt32) { state = UInt32(truncatingIfNeeded: slot) &* 2_654_435_761 ^ salt }

        mutating func next() -> Double {
            state &+= 0x6d2b_79f5
            var t = (state ^ state >> 15) &* (1 | state)
            t = (t &+ (t ^ t >> 7) &* (61 | t)) ^ t
            return Double(t ^ t >> 14) / 4_294_967_296
        }
    }
}
