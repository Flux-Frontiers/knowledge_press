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
            let at, lat, fraction, daylight, warmth, solarLon, intensity: Double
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
                #expect(near([place.lat, s.moonFraction, s.daylight, s.warmth, s.solarLon, s.lightIntensity],
                             [c.lat, c.fraction, c.daylight, c.warmth, c.solarLon, c.intensity]), what)
                #expect(near(list(s.sunDir) + list(s.moonDir) + list(s.lightDir), c.sun + c.moon + c.light), what)
                #expect(s.lightColor == c.color, what)
                let rows = s.stars.transpose
                #expect(near(list(rows.columns.0) + list(rows.columns.1) + list(rows.columns.2), c.stars), what)
                #expect(near(SkyMoment.planets(at).flatMap { list($0.dir) + [$0.mag] }, c.planets.flatMap { $0 }), what)
            }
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
