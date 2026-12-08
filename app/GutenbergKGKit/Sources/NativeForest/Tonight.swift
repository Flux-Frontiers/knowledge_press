// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Tonight in the sky, for the forest's About (web/src/game/tonight.ts): always the real date,
// whatever time the forest shows.

import Foundation

public struct Tonight {
    public struct Shower {
        public let name: String
        /// Meteors an hour under a dark sky, its radiant overhead.
        public let rate: Int
        /// Days to its peak; negative once past.
        public let days: Double
    }

    /// A moment, and a planet's azimuth then, radians from south, positive west.
    public struct Sighting { public let at: Date, azimuth: Double }

    public struct Planet {
        public let name: String
        public let mag: Double
        public let first, last, peak: Sighting
        /// Already up when the dark begins, still up when it ends.
        public let atStart, atEnd: Bool
    }

    public let now: Date
    public let phase: String
    /// How much of the moon is lit.
    public let fraction: Double
    public let fullMoon, newMoon: Date
    /// The showers on now, the busiest first; and the next two.
    public let active, coming: [Shower]
    /// Those up in the dark, brightest first: from now, or from nightfall, to dawn.
    public let planets: [Planet]
    /// The dark has begun.
    public let fromNow: Bool
    /// The planets too near the sun to see.
    public let hidden: [String]

    private static let step = 600.0, day = 86400.0, month = 29.530589 * 86400

    /// :param showers: The export's.
    init(_ now: Date, _ place: SkyPlace, showers: [NativeForest.Shower]) {
        self.now = now
        let moon = SkyMoment.moonlight(now)
        (phase, fraction) = (Self.name(phase: moon.phase), moon.fraction)
        fullMoon = Self.next(phase: 0.5, after: now)
        newMoon = Self.next(phase: 0, after: now)

        let lon = SkyMoment.solarLongitude(now)
        let all = showers.map { s in
            Shower(
                name: s.name, rate: Int(s.rate(Float(lon)).rounded()),
                days: ((Double(s.peak) - lon).truncatingRemainder(dividingBy: 360) + 540).truncatingRemainder(dividingBy: 360) / 0.98561 - 180 / 0.98561)
        }
        active = all.filter { $0.rate >= 2 }.sorted { $0.rate > $1.rate }
        coming = Array(
            all.filter { $0.rate < 2 }.map { Shower(name: $0.name, rate: $0.rate, days: $0.days < 0 ? $0.days + 365.25 : $0.days) }
                .sorted { $0.days < $1.days }.prefix(2))

        func dark(_ t: Date) -> Bool { SkyMoment.sun(t, place).altitude < -6 * .pi / 180 }
        var start = now
        while !dark(start), start < now + Self.day { start += Self.step }
        fromNow = start == now
        var up: [Planet] = [], hidden: [String] = []
        // Under the midnight sun there is no dark, and no planet to see.
        if dark(start) {
            var end = start
            while dark(end + Self.step), end < start + Self.day { end += Self.step }
            let samples = stride(from: 0, through: end.timeIntervalSince(start) + 1, by: Self.step).map { (at: start + $0, planets: SkyMoment.planets(start + $0)) }
            for (k, name) in ["Mercury", "Venus", "Mars", "Jupiter", "Saturn"].enumerated() {
                let seen = samples.map { s in (at: s.at, pos: SkyMoment.horizontal(s.at, place, s.planets[k].dir), mag: s.planets[k].mag) }
                    .filter { $0.pos.altitude > 5 * .pi / 180 }
                guard let first = seen.first, let last = seen.last, let peak = seen.max(by: { $0.pos.altitude < $1.pos.altitude }) else {
                    hidden.append(name)
                    continue
                }
                up.append(Planet(
                    name: name, mag: peak.mag, first: Sighting(at: first.at, azimuth: first.pos.azimuth), last: Sighting(at: last.at, azimuth: last.pos.azimuth),
                    peak: Sighting(at: peak.at, azimuth: peak.pos.azimuth), atStart: first.at == start, atEnd: last.at >= end - Self.step - 1))
            }
        }
        planets = up.sorted { $0.mag < $1.mag }
        self.hidden = hidden
    }

    /// The next time the moon reaches a phase, 0 new and 0.5 full, refined from the mean month.
    private static func next(phase target: Double, after now: Date) -> Date {
        func off(_ t: Date, _ turn: Double) -> Double { (target - SkyMoment.moonlight(t).phase + turn).truncatingRemainder(dividingBy: 1) }
        var t = now + off(now, 1) * month
        for _ in 0..<4 { t += (off(t, 1.5) - 0.5) * month }
        return t
    }

    private static func name(phase p: Double) -> String {
        switch p {
        case ..<0.03: "New moon"
        case ..<0.22: "Waxing crescent"
        case ..<0.28: "First quarter"
        case ..<0.47: "Waxing gibbous"
        case ..<0.53: "Full moon"
        case ..<0.72: "Waning gibbous"
        case ..<0.78: "Last quarter"
        case ...0.97: "Waning crescent"
        default: "New moon"
        }
    }
}
