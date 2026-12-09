// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

import Foundation

public enum ForestSeason {
    /// The holidays in the forest: December 25 through January 2, winter everywhere, with every book's
    /// tree lit (newYearDrop.ts `lightsUp`). A debug build has it any day with `-ForestNewYear lights` or `lighting`.
    public static func holidays(_ now: Date, calendar: Calendar = .current) -> Bool {
        #if DEBUG
            if UserDefaults.standard.string(forKey: "ForestNewYear")?.hasPrefix("light") == true { return true }
        #endif
        let c = calendar.dateComponents([.month, .day], from: now)
        return c.month == 12 && c.day! >= 25 || c.month == 1 && c.day! <= 2
    }

    /// The season on a date by the sun's longitude, as the game opens on it (seasons.ts seasonFor,
    /// sky.ts solarLongitude), or the holidays' winter.
    ///
    /// :param south: South of the equator, where the seasons run half a year on.
    public static func on(_ date: Date, south: Bool = false) -> String {
        if holidays(date) { return "winter" }
        let rad = Double.pi / 180
        // Days since J2000.
        let d = date.timeIntervalSince1970 / 86400 - 0.5 + 2_440_588 - 2_451_545
        let m = rad * (357.5291 + 0.98560028 * d)
        let c = 1.9148 * sin(m) + 0.02 * sin(2 * m) + 0.0003 * sin(3 * m)
        let lon = (m / rad + c + 102.9372 + 180 + (south ? 180 : 0)).truncatingRemainder(dividingBy: 360)
        return ["spring", "summer", "autumn", "winter"][Int((lon < 0 ? lon + 360 : lon) / 90) % 4]
    }
}
