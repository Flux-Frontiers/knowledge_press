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
            #expect(simd_distance(up.pos, SIMD3(120, 35.33866666666667, 40)) < 1e-3)
            #expect(abs(up.yaw - -0.39131467188654234) < 1e-4)
            #expect(Flyover.pose(f.start + 30, padded)?.pos == l.at)
            #expect(Flyover.crate(f.start + 26, padded) == nil)
            #expect(Flyover.crate(f.start + 30, padded)?.grow == 1)
            #expect(Flyover.crate(f.start + f.duration + 25, padded) == nil)
            #expect(Flyover.flight(in: 4, world)?.landing == nil)
        }

        @Test func theNosePointsAlongTheLine() throws {
            let f = try #require(Flyover.flight(in: 2, world))
            let m = try #require(Flyover.matrix(f.start + 13, world))
            let nose = simd_normalize(SIMD3(m.columns.0.x, m.columns.0.y, m.columns.0.z))
            #expect(simd_distance(nose, simd_normalize(f.to - f.from)) < 1e-4)
            #expect(Flyover.pose(f.start - 0.01, world) == nil)
            #expect(Flyover.pose(10, world) == nil)
        }
    }
#endif
