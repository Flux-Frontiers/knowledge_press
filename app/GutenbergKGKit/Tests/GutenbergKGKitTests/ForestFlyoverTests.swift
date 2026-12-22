// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import Testing
    import simd

    @testable import NativeForest

    /// The Cyberwing's flights against the game's (web/tests/flyoverScript.test.mjs prints these numbers).
    struct ForestFlyoverTests {
        private let world = FlyoverWorld(radius: 268, redwoodTop: 63.4, treeTop: 30)

        @Test func theHashIsTheGames() {
            #expect(abs(Flyover.unit(1, 0) - 0.6674687939230353) < 1e-15)
            #expect(abs(Flyover.unit(7, 3) - 0.8313332649413496) < 1e-15)
            #expect(abs(Flyover.unit(123_456, 4) - 0.4406082942150533) < 1e-15)
        }

        @Test func theFirstFlightIsTheGames() throws {
            #expect(Flyover.flight(in: 0, world) == nil && Flyover.flight(in: 1, world) == nil)
            let f = try #require(Flyover.flight(in: 2, world))
            #expect(abs(f.start - 512.1971094552428) < 1e-3)
            #expect(simd_distance(f.from, SIMD3(319.4721874570217, 83.4, 471.5955968886208)) < 1e-2)
            #expect(simd_distance(f.to, SIMD3(-245.0045879764901, 83.4, -514.235002147636)) < 1e-2)
            #expect(abs(f.yaw - -4.192367740715598) < 1e-5)
        }

        private var padded: FlyoverWorld {
            var w = world
            w.pad = FlyoverPad(x: 120, z: 40, top: 0.35, crate: SIMD3(128, 0.555, 46), crateYaw: 0.7)
            return w
        }

        @Test func theFirstLandingIsTheGames() throws {
            #expect((1 ..< 4).allSatisfy { Flyover.flight(in: $0, padded)?.landing == nil })
            let f = try #require(Flyover.flight(in: 4, padded))
            let l = try #require(f.landing)
            #expect(abs(f.start - 1010.3952228936832) < 1e-3)
            #expect(abs(f.yaw - -3.1993550744665473) < 1e-5 && abs(l.outYaw - -0.16667143968014214) < 1e-5)
            #expect(simd_distance(f.from, SIMD3(687.0526982096842, 52.84970982465893, 72.79081354765215)) < 1e-2)
            #expect(simd_distance(f.to, SIMD3(680.1289057650582, 52.84970982465893, 134.2316768737483)) < 1e-2)
            #expect(Flyover.flight(in: 5, padded) == nil)
            let up = try #require(Flyover.pose(f.start + 40, padded))
            #expect(simd_distance(up.pos, SIMD3(120, 35.43888888888889, 40)) < 1e-3)
            #expect(abs(up.yaw - -0.39131467188654234) < 1e-4)
            #expect(Flyover.pose(f.start + 30, padded)?.pos == l.at)
            #expect(Flyover.crate(f.start + 26, padded) == nil)
            #expect(Flyover.crate(f.start + 30, padded)?.grow == 1)
            #expect(Flyover.crate(f.start + f.duration + 25, padded) == nil)
            #expect(Flyover.flight(in: 4, world)?.landing == nil)
        }

        /// The engines' spool, the sound and the cues against the game's (web/tests/flyoverScript.test.mjs).
        @Test func theEnginesSoundAsTheGames() throws {
            let l = try #require(Flyover.flight(in: 4, padded))
            for (u, e) in [(Float(0), Float(1)), (20, 0.8612244897959184), (25, 0.3), (30, 0.3), (37, 0.48148148148148145), (41, 1)] {
                #expect(abs(try #require(Flyover.engine(l.start + u, padded)) - e) < 1e-4)
            }
            #expect(Flyover.engine(l.start - 1, padded) == nil)
            let f = try #require(Flyover.flight(in: 2, world))
            let a = try #require(Flyover.sound(f.start + 5, world, ear: SIMD3(0, 1.6, 0)))
            #expect(abs(a.level - 0.07662104098533615) < 1e-4 && abs(a.rate - 1.1404524495284736) < 1e-3 && abs(a.cutoff - 1074.6578073900212) < 0.5)
            let idle = try #require(Flyover.sound(l.start + 30, padded, ear: SIMD3(130, 1.6, 40)))
            #expect(abs(idle.rate - 0.72) < 1e-4 && abs(idle.level - 0.3547850284090992) < 1e-4)
            let down = l.start + 25
            #expect(Flyover.cue(from: down - 0.01, to: down + 0.01, padded).map { $0.kind == .touchdown && $0.at == SIMD3(120, 0.35, 40) } == true)
            #expect(Flyover.cue(from: down + 1.99, to: down + 2.01, padded).map { $0.kind == .crate && $0.at == SIMD3(128, 0.555, 46) } == true)
            #expect(Flyover.cue(from: down + 0.01, to: down + 0.02, padded) == nil)
            #expect(Flyover.cue(from: down - 0.01, to: down + 1, padded) == nil)
        }

        @Test func theNosePointsAlongTheLine() throws {
            let f = try #require(Flyover.flight(in: 2, world))
            let m = try #require(Flyover.matrix(f.start + 13, world))
            let nose = simd_normalize(SIMD3(m.columns.0.x, m.columns.0.y, m.columns.0.z))
            #expect(simd_distance(nose, simd_normalize(f.to - f.from)) < 1e-4)
            #expect(Flyover.pose(f.start - 0.01, world) == nil)
            #expect(Flyover.pose(10, world) == nil)
        }

        @Test func theAirshipIsTheGames() throws {
            var w = world
            #expect(Airship.pose(100, w) == nil)
            w.mast = FlyoverMast(x: 120, z: 40, base: 0.35, top: 40, crate: SIMD3(128, 0.555, 46), crateYaw: 0.7)
            #expect(Airship.pose(5, w) == nil)
            let p = try #require(Airship.pose(100, w)), q = try #require(Airship.pose(260, w))
            #expect(simd_distance(p.pos, SIMD3(133.59006390198286, 40.54, 50.54277777153736)) < 1e-3)
            #expect(abs(p.yaw - -3.801384243135731) < 1e-5)
            #expect(simd_distance(q.pos, SIMD3(-271.3991548614961, 103.4, -117.37876310125098)) < 1e-2)
            #expect(abs(q.yaw - 2.7333908849042796) < 1e-4)
            // Moored, the underside of the nose (model +x, turned by yaw) is on the mast's tip.
            let nose = p.pos + SIMD3(cos(p.yaw), 0, -sin(p.yaw)) * (Airship.length / 2 - Airship.dockBack) + SIMD3(0, Airship.noseLift - Airship.dockDrop, 0)
            #expect(simd_distance(nose, SIMD3(120, 40, 40)) < 1e-3)
            #expect(Airship.crate(100, w)?.grow == 1)
            #expect(Airship.crate(10 + 231, w) == nil)
            #expect(Airship.pose(10 + 289, w) != nil && Airship.pose(10 + 291, w) == nil)
        }

        @Test func theAirshipsFirstCrossingIsTheGames() throws {
            #expect(Airship.pass(in: 0, world) == nil)
            let f = try #require(Airship.pass(in: 1, world))
            #expect(abs(f.start - 718.6111603304744) < 1e-2)
            #expect(abs(f.yaw - -2.8504362123381974) < 1e-5)
            #expect(simd_distance(f.from, SIMD3(542.1477943654841, 103.4, -169.5457164673143)) < 1e-2)
            #expect(simd_distance(f.to, SIMD3(-546.0408600268829, 103.4, 156.55465527692283)) < 1e-2)
            #expect(Airship.passPose(f.start - 0.01, world) == nil)
            #expect(simd_distance(try #require(Airship.passPose(f.start + 75, world)).pos, (f.from + f.to) / 2) < 1e-2)
        }
    }
#endif
