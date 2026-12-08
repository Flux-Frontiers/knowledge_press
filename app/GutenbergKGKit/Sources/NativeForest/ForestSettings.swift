// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// How the forest looks and drives, as the reader sets it. The season and time start afresh every
// run, as in the game (store.ts); the rest is kept.

import Foundation

public struct ForestSettings: Equatable {
    public enum Fog: String, CaseIterable {
        case off, light, medium, heavy

        /// Density a meter at the ground.
        var density: Float {
            switch self {
            case .off: 0
            case .light: 0.01
            case .medium: 0.02
            case .heavy: 0.04
            }
        }
    }

    public enum Sounds: String, CaseIterable {
        case off, quiet, medium, loud

        /// The game's volume, 0 to 1.
        var volume: Float {
            switch self {
            case .off: 0
            case .quiet: 0.25
            case .medium: 0.5
            case .loud: 1
            }
        }
    }

    /// One of the export's seasons, and a `SkyTime`.
    public var season: String
    public var time: String
    public var fog = Fog.light
    public var wind = true
    /// Random weather, off to begin with, as in the game.
    public var weather = false
    /// Crickets, birdsong and wind.
    public var sounds = Sounds.medium
    /// The cart's brisk pace rather than the gentle one.
    public var brisk = false
    /// How fast the cart turns, against the game's 1.
    public var steering = 1.0
    public static let steerings = [0.5, 0.75, 1, 1.5]
    /// Grass and rocks on the forest floor.
    public var undergrowth = true
    /// The tour reads aloud.
    public var narrate = false
    public var minimap = true
    /// No cards come up by themselves, and no sounds or voice.
    public var silent = false

    private static let key = "forestSettings"

    init(season: String, time: String, defaults: UserDefaults) {
        (self.season, self.time) = (season, time)
        let kept = defaults.dictionary(forKey: Self.key) ?? [:]
        fog = (kept["fog"] as? String).flatMap(Fog.init) ?? fog
        wind = kept["wind"] as? Bool ?? wind
        weather = kept["weather"] as? Bool ?? weather
        sounds = (kept["sounds"] as? String).flatMap(Sounds.init) ?? sounds
        brisk = kept["brisk"] as? Bool ?? brisk
        steering = (kept["steering"] as? Double).flatMap { Self.steerings.contains($0) ? $0 : nil } ?? steering
        undergrowth = kept["undergrowth"] as? Bool ?? undergrowth
        narrate = kept["narrate"] as? Bool ?? narrate
        minimap = kept["minimap"] as? Bool ?? minimap
        silent = kept["silent"] as? Bool ?? silent
    }

    /// As on a first run, in this season at this time.
    init(season: String, time: String) { (self.season, self.time) = (season, time) }

    func save(_ defaults: UserDefaults) {
        defaults.set(["fog": fog.rawValue, "wind": wind, "weather": weather, "sounds": sounds.rawValue, "brisk": brisk, "steering": steering, "undergrowth": undergrowth, "narrate": narrate, "minimap": minimap, "silent": silent] as [String: Any], forKey: Self.key)
    }
}

/// What the settings panel shows and changes.
public final class ForestSettingsModel: ObservableObject {
    /// The seasons the export has, and the times of day, in the game's order.
    public let seasons: [String], times: [String]
    @Published public var now: ForestSettings { didSet { if now != oldValue { changed(oldValue) } } }
    @Published public internal(set) var touring = false
    /// The moment the sky shows.
    @Published public internal(set) var clock = Date()
    /// A word for the weather now.
    @Published public internal(set) var weatherName = ForestWeather.clear.name
    /// Told of a change, with the settings before it.
    private let changed: (ForestSettings) -> Void

    init(seasons: [String], times: [String], now: ForestSettings, changed: @escaping (ForestSettings) -> Void) {
        (self.seasons, self.times, self.now, self.changed) = (seasons, times, now, changed)
    }
}
