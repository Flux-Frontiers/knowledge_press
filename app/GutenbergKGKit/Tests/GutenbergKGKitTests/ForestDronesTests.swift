// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import Foundation
    import Testing
    import simd

    @testable import NativeForest

    /// The drone show against the web's (web/tests/droneCast.test.mjs writes the fixture).
    struct ForestDronesTests {
        private struct Fixture: Decodable {
            struct Frame: Decodable { let t: Float, cam, look: SIMD3<Float>, places, colors: [Float] }
            let count: Int, end: Float, every: Int, frames: [Frame]
        }

        @Test func theShowIsTheWebs() throws {
            let url = try #require(Bundle.module.url(forResource: "forest_drones", withExtension: "json", subdirectory: "Fixtures"))
            let f = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url)), show = try DroneShow()
            #expect(show.count == f.count && DroneShow.Cue.end == f.end)
            for want in f.frames {
                let shot = DroneShow.shot(want.t)
                #expect(simd_distance(shot.cam, want.cam) < 1e-3 && simd_distance(shot.look, want.look) < 1e-3, "\(want.t)")
                for (n, i) in stride(from: 0, to: show.count, by: f.every).enumerated() {
                    func three(_ x: [Float]) -> SIMD3<Float> { SIMD3(x[n * 3], x[n * 3 + 1], x[n * 3 + 2]) }
                    let l = show.light(i, at: want.t)
                    #expect(simd_distance(l.at, three(want.places)) < 2e-3, "drone \(i) at \(want.t)")
                    #expect(simd_distance(l.color, three(want.colors)) < 2e-3, "drone \(i)'s color at \(want.t)")
                }
            }
        }
    }
#endif
