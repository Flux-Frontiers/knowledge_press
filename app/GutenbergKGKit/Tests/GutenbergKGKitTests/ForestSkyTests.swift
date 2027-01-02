// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest's sky is the game's. web/tests/forestSky.test.mjs works out the same fixture
// with the game.

#if os(macOS)
    import Foundation
    import Metal
    import Testing
    import simd

    @testable import NativeForest

    struct ForestSkyTests {
        private struct Case: Decodable {
            struct Place: Decodable { let lat, lon: Double }
            let place: Place
            let day, mode, color: String
            let at, lat, fraction, daylight, warmth, morning, evening, lamps, solarLon, intensity: Double
            let lit: Bool
            let sun, moon, stars, light: [Double]
            let planets: [[Double]]
        }

        @Test func skyIsTheGames() throws {
            let url = try #require(Bundle.module.url(forResource: "forest_sky", withExtension: "json", subdirectory: "Fixtures"))
            let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: url))
            let utc = try #require(TimeZone(identifier: "UTC"))
            #expect(cases.count == 72)
            func near(_ a: [Double], _ b: [Double]) -> Bool { a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) < 2e-6 } }
            func list(_ v: SIMD3<Double>) -> [Double] { [v.x, v.y, v.z] }
            for c in cases {
                let what = Comment(rawValue: "\(c.place) \(c.day) \(c.mode)")
                let mode = try #require(SkyTime(rawValue: c.mode)), home = SkyPlace(lat: c.place.lat, lon: c.place.lon)
                if mode != .live {
                    let noon = try #require(ISO8601DateFormatter().date(from: "\(c.day)T12:00:00Z"))
                    #expect(abs(mode.start(noon, home, zone: utc).timeIntervalSince1970 - c.at) < 0.01, what)
                }
                let at = Date(timeIntervalSince1970: c.at), place = mode.place(at, home), s = SkyMoment(at, place)
                #expect(near([place.lat, s.moonFraction, s.daylight, s.warmth, s.morning, s.evening, s.solarLon, s.lightIntensity],
                             [c.lat, c.fraction, c.daylight, c.warmth, c.morning, c.evening, c.solarLon, c.intensity]), what)
                #expect(near(list(s.sunDir) + list(s.moonDir) + list(s.lightDir), c.sun + c.moon + c.light), what)
                #expect(s.lightColor == c.color, what)
                let lamps = SkyLook.lamps(daylight: s.daylight, evening: s.evening)
                // They rise ten times as fast as the daylight falls, so its rounding shows tenfold.
                #expect(abs(lamps.up - c.lamps) < 2e-5 && lamps.lit == c.lit, what)
                let rows = s.stars.transpose
                #expect(near(list(rows.columns.0) + list(rows.columns.1) + list(rows.columns.2), c.stars), what)
                #expect(near(SkyMoment.planets(at).flatMap { list($0.dir) + [$0.mag] }, c.planets.flatMap { $0 }), what)
            }
        }

        private struct Night: Decodable {
            struct Place: Decodable { let lat, lon: Double }
            struct Shower: Decodable { let name: String; let rate: Int; let days: Double }
            struct Sighting: Decodable { let t, az: Double }
            struct Planet: Decodable { let name: String; let mag: Double; let first, last, peak: Sighting; let atStart, atEnd: Bool }
            struct Planets: Decodable { let fromNow: Bool; let rows: [Planet]; let hidden: [String] }
            let place: Place
            let phase: String
            let now, fraction, full, fresh: Double
            let active, coming: [Shower]
            let planets: Planets
        }

        @Test func tonightIsTheGames() throws {
            let url = try #require(Bundle.module.url(forResource: "forest_tonight", withExtension: "json", subdirectory: "Fixtures"))
            let cases = try JSONDecoder().decode([Night].self, from: Data(contentsOf: url))
            // meteors.ts SHOWERS: name, peak, rate there and steepness.
            let showers = [
                ("Quadrantids", 283.15, 110, 1.8), ("Lyrids", 32.32, 18, 0.22), ("Eta Aquariids", 45.5, 50, 0.08), ("Southern Delta Aquariids", 127, 25, 0.09),
                ("Perseids", 140.0, 100, 0.2), ("Draconids", 195.4, 10, 2), ("Orionids", 208, 20, 0.12),
                ("Leonids", 235.27, 15, 0.39), ("Geminids", 262.2, 150, 0.39), ("Ursids", 270.7, 10, 0.6),
            ].map { Shower(key: "", name: $0.0, peak: Float($0.1), zhr: Float($0.2), b: Float($0.3), v: 0, ra: 0, dec: 0) }
            #expect(cases.count == 33)
            for c in cases {
                let what = Comment(rawValue: "\(c.now)"), n = Tonight(Date(timeIntervalSince1970: c.now / 1000), SkyPlace(lat: c.place.lat, lon: c.place.lon), showers: showers)
                #expect(n.phase == c.phase && abs(n.fraction - c.fraction) < 1e-6, what)
                #expect(abs(n.fullMoon.timeIntervalSince1970 - c.full / 1000) < 1 && abs(n.newMoon.timeIntervalSince1970 - c.fresh / 1000) < 1, what)
                for (a, b) in [(n.active, c.active), (n.coming, c.coming)] {
                    // A shower's peak is a Float here.
                    #expect(a.map(\.name) == b.map(\.name) && a.map(\.rate) == b.map(\.rate) && zip(a, b).allSatisfy { abs($0.days - $1.days) < 1e-4 }, what)
                }
                #expect(n.fromNow == c.planets.fromNow && n.hidden == c.planets.hidden && n.planets.map(\.name) == c.planets.rows.map(\.name), what)
                func same(_ a: Tonight.Sighting, _ b: Night.Sighting) -> Bool { abs(a.at.timeIntervalSince1970 - b.t / 1000) < 0.01 && abs(a.azimuth - b.az) < 1e-5 }
                for (a, b) in zip(n.planets, c.planets.rows) {
                    #expect(abs(a.mag - b.mag) < 1e-5 && same(a.first, b.first) && same(a.last, b.last) && same(a.peak, b.peak) && a.atStart == b.atStart && a.atEnd == b.atEnd, what)
                }
            }
        }

        private struct Weather: Decodable {
            let at, morning, fog, cloud, overcast: Double
            let name: String
        }

        @Test func weatherIsTheGames() throws {
            let url = try #require(Bundle.module.url(forResource: "forest_weather", withExtension: "json", subdirectory: "Fixtures"))
            let cases = try JSONDecoder().decode([Weather].self, from: Data(contentsOf: url))
            #expect(Set(cases.map(\.name)).isSuperset(of: ["Clear", "Partly cloudy", "Cloudy", "Overcast", "Mist", "Fog", "Dense fog"]))
            for c in cases {
                // This fixture is the fog and cloud alone; forest_storm.json has what falls.
                var w = ForestWeather.at(Date(timeIntervalSince1970: c.at), morning: c.morning)
                (w.rain, w.snow) = (0, 0)
                #expect(abs(w.fog - c.fog) < 1e-6 && abs(w.cloud - c.cloud) < 1e-6 && abs(w.overcast - c.overcast) < 1e-6 && w.name == c.name, "\(c.at)")
            }
            var w = ForestWeather.pins["soup"]!
            for _ in 0..<60 { w.step(to: .clear, dt: 1) }
            #expect(w == .clear)
        }

private struct Storm: Decodable {
            struct Fall: Decodable {
                let at: Double, winter: Bool, rain, snow, gray, stormy: Double, name: String
            }
            struct Bolt: Decodable {
                let slot: Int, at, chance: Double, seed: Int, bearing, distance, strength: Double, sheet: Bool, lean: Double
                let glow, soft, start, end: [Double]
            }
            struct Sound: Decodable { let rain: Double, mix: [String: Double] }
            let falls: [Fall], strikes: [Bolt], sounds: [Sound]
        }

        @Test func rainSnowAndLightningAreTheGames() throws {
            let url = try #require(Bundle.module.url(forResource: "forest_storm", withExtension: "json", subdirectory: "Fixtures"))
            let storm = try JSONDecoder().decode(Storm.self, from: Data(contentsOf: url))
            #expect(Set(storm.falls.map(\.name)).isSuperset(of: ["Rain", "Light rain", "Snow", "Light snow", "Thunderstorm"]))
            for c in storm.falls {
                let w = ForestWeather.at(Date(timeIntervalSince1970: c.at), morning: 0, winter: c.winter)
                #expect(abs(w.rain - c.rain) < 1e-6 && abs(w.snow - c.snow) < 1e-6 && abs(w.skyGray - c.gray) < 1e-6
                    && abs(w.stormy - c.stormy) < 1e-6 && w.name == c.name, "\(c.at)")
            }
            for c in storm.strikes {
                let s = Strike(slot: c.slot), e = s.ends(eyeY: 1.6)
                #expect(abs(s.at - c.at) < 1e-4 && abs(s.roll - c.chance) < 1e-6 && s.seed == c.seed && abs(s.bearing - c.bearing) < 1e-6
                    && abs(s.distance - c.distance) < 1e-3 && abs(s.strength - c.strength) < 1e-6 && s.sheet == c.sheet && abs(s.lean - c.lean) < 1e-6, "\(c.slot)")
                for (age, glow) in zip([0.01, 0.05, 0.3, 1.2], c.glow) { #expect(abs(s.glow(age) - glow) < 1e-6, "\(c.slot) \(age)") }
                for (age, soft) in zip([0.01, 0.05, 0.3, 1.2], c.soft) { #expect(abs(s.softGlow(age) - soft) < 1e-6 && soft <= 0.3, "\(c.slot) \(age)") }
                for i in 0..<3 { #expect(abs(e.start[i] - c.start[i]) < 1e-3 && abs(e.end[i] - c.end[i]) < 1e-3, "\(c.slot)") }
            }
            for c in storm.sounds {
                let mix = ForestSounds.Scene(daylight: 0.6, morning: 0.5, season: "summer", hour: 8, rain: c.rain).mix
                for bed in ForestSounds.Bed.allCases { #expect(abs(mix[bed]! - c.mix[bed.rawValue]!) < 1e-5, "\(bed) in rain \(c.rain)") }
            }
            // Two flashes are never less than 5 s apart.
            let times = (128_332_285..<128_332_485).map { Strike(slot: $0).at }
            #expect(zip(times, times.dropFirst()).allSatisfy { $1 - $0 >= Strike.gap })
        }

                @Test func timeZoneStandsInForThePlace() throws {
            let zone = try #require(TimeZone(identifier: "America/New_York"))
            for day in ["2026-07-01", "2026-12-07"] {
                let now = try #require(ISO8601DateFormatter().date(from: "\(day)T12:00:00Z"))
                #expect(SkyPlace.timeZone(zone, now: now) == SkyPlace(lat: 40, lon: -75))
            }
        }

        /// A light that moves on has the shadow maps redrawn one part a frame; one that jumps, all at once.
        @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) func shadowMapsFollowTheSun() throws {
            let maps = ShadowMaps(device: try #require(MTLCreateSystemDefaultDevice()), worldRadius: 280)
            func sun(_ degrees: Float) -> SIMD3<Float> { SIMD3(cosf(degrees * .pi / 180), sinf(degrees * .pi / 180), 0) }
            func draw(_ degrees: Float) -> Int { maps.passes(at: .zero, light: sun(degrees)).count }
            #expect(draw(20) == ShadowMaps.count)
            while draw(20) > 0 {}
            #expect(draw(20.2) == 0)
            var drawn = 0
            while draw(20.3) == 1 { drawn += 1 }
            #expect(drawn == ShadowMaps.count * ShadowMaps.strips)
            #expect(draw(30) == ShadowMaps.count)
        }
    }
#endif
