// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import Foundation
    import Testing
    import simd

    @testable import GutenbergKGKit
    @testable import NativeForest

    /// The visitor's landing against the game's (web/tests/events.test.mjs).
    struct ForestVisitorTests {
        private struct Fixture: Decodable {
            struct Day: Decodable { let day: [Int]; let on: Bool }
            struct Walker: Decodable { let x, y, z, yaw: Float; let stride: Float?; let shown: Bool }
            struct Shot: Decodable { let cam, look: SIMD3<Float> }
            struct Pose: Decodable {
                let t: Float, saucer: SIMD3<Float>
                let bank, legs, beam, dust, iris, lift, shaft, visor, sweep, plant, grow: Float
                let robot, cart: Walker
                let shot: Shot
            }
            struct Power: Decodable { let since, along, level, still: Float }
            struct Grown: Decodable { let grow, along, length, share: Float }
            struct Lit: Decodable { let pressed, books, dies: Int }
            struct Source: Decodable { let radiant: SIMD3<Float>; let perHour, v: Float }
            let booked, sample: [ForestStaging]
            let days: [Day]
            let end, grownAt: Float
            let poses: [Pose]
            let power: [Power]
            let grown: [Grown]
            let lit: [Lit]
            let swarm: [Source]
        }

        private func fixture() throws -> Fixture {
            let url = try #require(Bundle.module.url(forResource: "forest_visitor", withExtension: "json", subdirectory: "Fixtures"))
            return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        }

        @Test func theEventIsOnWhenTheGamesIs() throws {
            let f = try fixture()
            #expect(ForestStaging.booked == f.booked)
            for d in f.days {
                let date = try #require(Calendar.current.date(from: DateComponents(year: d.day[0], month: d.day[1], day: d.day[2], hour: 23)))
                #expect((ForestStaging.on(date, f.sample) == "visitor") == d.on, "\(d.day)")
            }
        }

        @Test func theLandingIsTheGames() throws {
            let f = try fixture()
            #expect(abs(VisitorScript.end - f.end) < 1e-3 && abs(VisitorScript.grownAt - f.grownAt) < 1e-3)
            for want in f.poses {
                let p = VisitorScript.pose(want.t), shot = VisitorScript.shot(want.t)
                let here: [Float] = [p.bank, p.legs, p.beam, p.dust, p.iris, p.lift, p.shaft, p.visor, p.sweep, p.plant, p.grow]
                let there = [want.bank, want.legs, want.beam, want.dust, want.iris, want.lift, want.shaft, want.visor, want.sweep, want.plant, want.grow]
                for (i, (a, b)) in zip(here, there).enumerated() { #expect(abs(a - b) < 2e-3, "\(i) at \(want.t)") }
                #expect(simd_distance(p.saucer, want.saucer) < 5e-3, "\(want.t)")
                for (a, b) in [(p.robot, want.robot), (p.cart, want.cart)] {
                    #expect(simd_distance(a.at, SIMD3(b.x, b.y, b.z)) < 3e-3 && abs(remainderf(a.yaw - b.yaw, 2 * .pi)) < 2e-3 && a.shown == b.shown, "\(want.t)")
                    #expect((a.stride == nil) == (b.stride == nil) && abs((a.stride ?? 0) - (b.stride ?? 0)) < 2e-2, "\(want.t)")
                }
                #expect(simd_distance(shot.cam, want.shot.cam) < 5e-3 && simd_distance(shot.look, want.shot.look) < 5e-3, "\(want.t)")
            }
        }

        @Test func theTreeAndTheSwarmAreTheGames() throws {
            let f = try fixture()
            for p in f.power {
                #expect(abs(ArtTree.power(p.since, along: p.along, total: 15, breathe: true) - p.level) < 1e-3, "\(p)")
                #expect(abs(ArtTree.power(p.since, along: p.along, total: 15, breathe: false) - p.still) < 1e-3, "\(p)")
            }
            for g in f.grown { #expect(abs(ArtTree.grown(g.grow, along: g.along, length: g.length, total: 15) - g.share) < 1e-3) }
            for l in f.lit { #expect(ArtTree.lit(dies: 144, pressed: l.pressed, books: l.books) == l.dies) }
            #expect(MeteorSky.swarm.count == f.swarm.count)
            for (i, (a, b)) in zip(MeteorSky.swarm, f.swarm).enumerated() {
                #expect(simd_distance(a, b.radiant) < 1e-3 && b.perHour == 4000 && b.v == 50 + 6 * Float(i))
            }
        }

        @Test func theDroneLoopsWithoutAClick() {
            let x = ForestSounds.hum
            #expect(x.count == 441_000 && x.allSatisfy { abs($0) < 0.5 })
            #expect(abs(x[0] - x[x.count - 1]) < 0.02)
            #expect(ForestSounds.sigh.allSatisfy { $0.isFinite && abs($0) < 0.5 })
        }
    }
#endif
