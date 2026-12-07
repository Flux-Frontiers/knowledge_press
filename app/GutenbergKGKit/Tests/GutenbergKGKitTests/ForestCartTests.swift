// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import Foundation
    import Testing
    import simd

    @testable import NativeForest

    struct ForestCartTests {
        /// The books ride where the game has them. web/tests/cartLoad.test.mjs works out the fixture.
        @Test func loadIsTheGames() throws {
            let url = try #require(Bundle.module.url(forResource: "forest_cart", withExtension: "json", subdirectory: "Fixtures"))
            let cases = try JSONDecoder().decode([[Double]].self, from: Data(contentsOf: url))
            #expect(cases.count == CartBook.capacity)
            for (k, c) in cases.enumerated() {
                let b = CartBook(k, slug: "book-\(k)")
                let got = [b.at.x, b.at.y, b.at.z, b.size.x, b.size.y, b.size.z, b.yaw, b.lean]
                #expect(zip(got, c).allSatisfy { abs($0 - $1) < 2e-6 }, "book \(k)")
            }
            // From the front, by the lantern.
            #expect(CartBook(0, slug: "a").at.z > 0.5 && CartBook(76, slug: "a").at.z < -0.6)
        }

        /// Every face looks out of its box, the way its corners turn.
        @Test func booksFaceOut() {
            let book = CartBook(200, slug: "emma"), m = book.mesh
            #expect(m.pos.count == 36)
            for i in stride(from: 0, to: 36, by: 3) {
                let n = simd_normalize(simd_cross(m.pos[i + 1] - m.pos[i], m.pos[i + 2] - m.pos[i]))
                #expect(simd_distance(n, m.normal[i]) < 1e-3 && simd_dot(n, m.pos[i] - SIMD3<Float>(book.at)) > 0)
            }
        }

        @Test func fireworksBurstAheadAndAbove() {
            var camera = FlyCamera()
            camera.yaw = 1
            let level = SIMD3(-sinf(1), 0, -cosf(1))
            for pitch: Float in [0, -1.4] {
                camera.pitch = pitch
                let all = Fireworks.volley(5, from: camera), bursts = all.filter { $0.way.w == 0 }
                #expect(all.count == 5 * (Fireworks.sparks + 1) && bursts.count == 5 * Fireworks.sparks)
                for s in bursts {
                    let d = SIMD3(s.from.x, s.from.y, s.from.z) - camera.position
                    #expect(simd_dot(d, level) > 30 && d.y > 8)
                }
            }
        }
    }
#endif
