// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import Foundation
    import Testing

    @testable import GutenbergKGKit
    @testable import NativeForest

    /// The timeline's stops and its redwood are the game's. web/tests/timeline.test.mjs works out the fixture.
    struct ForestTimelineTests {
        private struct Fixture: Decodable {
            struct Genre: Decodable { let genre: String }
            struct Grown: Decodable {
                let year: Int?
                let height: Double
                let vertices, triangles, sprays: Int
                /// Every 37th vertex: position, normal, uv. Every 11th spray: position, scale, quaternion, shade.
                let bark, cards: [[Double]]
                /// Each holiday light: position, and 1 for a gold one.
                let lights: [[Double]]
            }
            let full: Double
            let books: [Redwood.Book]
            let exhibits: [ForestTimeline.Exhibit]
            let stops: [ForestTimeline.Stop]
            let redwoods: [Grown]
        }

        private func fixture() throws -> (Fixture, [String]) {
            struct Genres: Decodable { let books: [Fixture.Genre] }
            let data = try Data(contentsOf: try #require(Bundle.module.url(forResource: "forest_timeline", withExtension: "json", subdirectory: "Fixtures")))
            return (try JSONDecoder().decode(Fixture.self, from: data), try JSONDecoder().decode(Genres.self, from: data).books.map(\.genre))
        }

        @Test func stopsAreTheGames() throws {
            let (f, genres) = try fixture()
            let t = ForestTimeline(books: zip(f.books, genres).map { ($0.year, $1, $0.chunks) }, exhibits: f.exhibits)
            #expect(t.stops == f.stops)
            let labels: [String] = [-1000, 632, 1859].map { ForestTimeline.label($0) }
            #expect(labels == ["1000 BC", "AD 632", "1859"])
        }

        @Test func redwoodIsTheGames() throws {
            let (f, _) = try fixture()
            #expect(f.redwoods.count > 3)
            for g in f.redwoods {
                let r = Redwood(f.books, full: f.full, year: g.year)
                #expect(abs(r.height - g.height) < 1e-5)
                #expect(r.bark.pos.count / 3 == g.vertices && r.bark.index.count / 3 == g.triangles && r.sprays.count == g.sprays)
                let bark = stride(from: 0, to: r.bark.pos.count / 3, by: 37).map { i in
                    (r.bark.pos[i * 3..<i * 3 + 3] + r.bark.normal![i * 3..<i * 3 + 3] + r.bark.uv![i * 2..<i * 2 + 2]).map(Double.init)
                }
                let cards = stride(from: 0, to: r.sprays.count, by: 11).map { i in
                    let s = r.sprays[i]
                    return [s.pos.x, s.pos.y, s.pos.z, s.scale.x, s.scale.y, s.scale.z, s.quat.x, s.quat.y, s.quat.z, s.quat.w, Double(s.shade)]
                }
                let lights = r.lights.map { [$0.pos.x, $0.pos.y, $0.pos.z, $0.book == nil ? 1 : 0] }
                #expect(lights.count == g.lights.count && zip(lights, g.lights).allSatisfy { zip($0, $1).allSatisfy { abs($0 - $1) < 2e-5 } })
                #expect(zip(bark + cards, g.bark + g.cards).allSatisfy { zip($0, $1).allSatisfy { abs($0 - $1) < 2e-5 } }, "year \(g.year ?? 0)")
            }
        }
    }
#endif
