// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

import Foundation
import Testing

@testable import GutenbergKGKit
#if os(macOS)
    @testable import NativeForest
#endif

struct ForestSettingsTests {
    /// The dates web/tests/sky.test.mjs holds the game to.
    @Test(arguments: [
        ("2026-10-14", false, "autumn"), ("2026-10-14", true, "spring"), ("2026-01-15", false, "winter"),
        ("2026-07-04", false, "summer"), ("2026-04-01", false, "spring"), ("2026-06-22", false, "summer"),
        ("2026-06-20", false, "spring"),
        // The holidays are winter everywhere.
        ("2026-12-27", true, "winter"), ("2027-01-05", true, "summer"),
    ])
    func seasonIsTheGames(day: String, south: Bool, season: String) throws {
        let date = try #require(ISO8601DateFormatter().date(from: "\(day)T12:00:00Z"))
        #expect(ForestSeason.on(date, south: south) == season)
    }

    #if os(macOS)
        @Test func keepsAllButSeasonAndTime() throws {
            let name = "ForestSettingsTests"
            let defaults = try #require(UserDefaults(suiteName: name))
            defaults.removePersistentDomain(forName: name)
            defer { defaults.removePersistentDomain(forName: name) }
            var s = ForestSettings(season: "summer", time: "sunset", defaults: defaults)
            #expect(s.fog == .light && s.wind && !s.weather && s.sounds == 0.25 && !s.brisk && !s.narrate && s.minimap && !s.silent && s.steering == 1 && s.undergrowth)
            #expect(ForestSettings(season: "summer", time: "sunset") == s)
            (s.season, s.time, s.fog, s.wind, s.weather, s.sounds, s.brisk, s.narrate, s.minimap, s.silent) = ("winter", "night", .off, false, true, 0.65, true, true, false, true)
            (s.steering, s.undergrowth) = (1.5, false)
            s.save(defaults)
            var want = s
            (want.season, want.time) = ("spring", "day")
            #expect(ForestSettings(season: "spring", time: "day", defaults: defaults) == want)
        }

        /// Sounds saved as a step, before the slider, load at that step's level.
        @Test func readsTheOldSoundSteps() throws {
            let name = "ForestSettingsTests.steps"
            let defaults = try #require(UserDefaults(suiteName: name))
            defer { defaults.removePersistentDomain(forName: name) }
            for (step, level) in [("off", 0.0), ("quiet", 0.25), ("medium", 0.5), ("loud", 1.0), ("unknown", 0.25)] {
                defaults.set(["sounds": step], forKey: "forestSettings")
                #expect(ForestSettings(season: "summer", time: "day", defaults: defaults).sounds == level, "\(step)")
            }
            defaults.set(["sounds": 1.7], forKey: "forestSettings")
            #expect(ForestSettings(season: "summer", time: "day", defaults: defaults).sounds == 1)
        }
    #endif
}
