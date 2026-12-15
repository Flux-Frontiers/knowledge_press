// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The autumn leaf fall (LeafFall, seasons.ts leafFallProgress and fallDensity).

#if os(macOS)
    import Testing

    @testable import NativeForest

    struct ForestLeafFallTests {
        @Test func fallRunsFromFullCanopyToWinter() throws {
            #expect(LeafFall.progress(lon: 180, south: false) == 0)
            #expect(LeafFall.density(0) == 1)
            let last = try #require(LeafFall.progress(lon: 269.9, south: false))
            #expect(abs(LeafFall.density(last) - LeafFall.bare) < 0.001)
            #expect(abs(LeafFall.density(1) - LeafFall.bare) < 1e-6)
        }

        @Test func leavesOnlyEverFall() throws {
            var before: Float = 1
            for lon in stride(from: 180.0, to: 270, by: 0.25) {
                let d = LeafFall.density(try #require(LeafFall.progress(lon: lon, south: false)))
                #expect(d <= before)
                before = d
            }
        }

        @Test func noFallOutOfAutumn() {
            for lon in [0.0, 90, 179.9, 270, 359.9, -10] { #expect(LeafFall.progress(lon: lon, south: false) == nil) }
        }

        @Test func southFallsHalfAYearOn() {
            // March to June down south.
            #expect(LeafFall.progress(lon: 0, south: true) == 0)
            #expect(LeafFall.progress(lon: 45.5, south: true) == LeafFall.progress(lon: 225.5, south: false))
            #expect(LeafFall.progress(lon: 200, south: true) == nil)
        }

        @Test func stepsADay() {
            #expect(LeafFall.progress(lon: 200.2, south: false) == LeafFall.progress(lon: 200.9, south: false))
            #expect(LeafFall.progress(lon: 201, south: false)! > LeafFall.progress(lon: 200.9, south: false)!)
        }

        @Test func autumnPastTheSolsticeStaysBare() {
            #expect(LeafFall.autumnDensity(lon: 270.5, south: false, baked: 0.7) == LeafFall.bare)
            #expect(LeafFall.autumnDensity(lon: 100, south: false, baked: 0.7) == 0.7)
            #expect(LeafFall.autumnDensity(lon: 180, south: false, baked: 0.7) == 1)
        }

        @Test func litterGoneBySolstice() {
            #expect(LeafFall.lying(0.5) == 1)
            #expect(LeafFall.lying(0.75) == 1)
            #expect(LeafFall.lying(89.0 / 90) == 1)
            #expect(LeafFall.lying(1) == 0)
        }

        @Test func fallenShare() {
            #expect(LeafFall.fallen(1) == 0)
            #expect(LeafFall.fallen(LeafFall.bare) == 1)
            #expect(abs(LeafFall.fallen(0.7) - 0.3 / 0.95) < 1e-5)
        }
    }
#endif
