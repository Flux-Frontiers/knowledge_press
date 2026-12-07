// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

import Foundation

public enum ForestSeason {
    /// The season on a date by the sun's longitude, as the game opens on it (seasons.ts seasonFor,
    /// sky.ts solarLongitude).
    ///
    /// :param south: South of the equator, where the seasons run half a year on.
    public static func on(_ date: Date, south: Bool = false) -> String {
        let rad = Double.pi / 180
        // Days since J2000.
        let d = date.timeIntervalSince1970 / 86400 - 0.5 + 2_440_588 - 2_451_545
        let m = rad * (357.5291 + 0.98560028 * d)
        let c = 1.9148 * sin(m) + 0.02 * sin(2 * m) + 0.0003 * sin(3 * m)
        let lon = (m / rad + c + 102.9372 + 180 + (south ? 180 : 0)).truncatingRemainder(dividingBy: 360)
        return ["spring", "summer", "autumn", "winter"][Int((lon < 0 ? lon + 360 : lon) / 90) % 4]
    }
}
