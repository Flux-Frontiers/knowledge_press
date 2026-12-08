// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The books pressed, riding in the cart (cartLoad.ts, which has the measures): standing in rows
// from the front board, by the lantern, back to the tailboard, then lying in stacks on those, then
// heaped. A book's place goes by when it was pressed, so one more moves none of the others.
// web/tests/cartLoad.test.mjs works out the tests' fixture with the game.

import Foundation
import simd

/// A book as a box in the cart's frame, forward +z.
struct CartBook {
    var at: SIMD3<Double>
    /// Thickness, height and depth.
    let size: SIMD3<Double>
    /// Turned by the lean about z, then by the yaw about y.
    let yaw, lean: Double

    static let standing = 11 * 7, stacked = 3 * 8 * 3, capacity = standing + stacked + 4 * 8 * 4

    /// The book pressed after `k` others.
    init(_ k: Int, slug: String) {
        var hash: UInt32 = 0x811c_9dc5
        for c in slug.utf16 { hash = (hash ^ UInt32(c)) &* 0x0100_0193 }
        /// A number from a to b, the same for this book every time.
        func pick(_ salt: UInt32, _ a: Double, _ b: Double) -> Double {
            var h = hash ^ (salt + 1) &* 0x9e37_79b1
            h = (h ^ h >> 16) &* 0x85eb_ca6b
            h = (h ^ h >> 13) &* 0xc2b2_ae35
            h ^= h >> 16
            return a + (b - a) * Double(h) / 4_294_967_296
        }
        let base: Double
        if k < Self.standing {
            base = 0.53
            size = SIMD3(pick(0, 0.05, 0.09), pick(1, 0.22, 0.32), pick(2, 0.17, 0.21))
            (yaw, lean) = (pick(3, -0.03, 0.03), pick(4, -0.05, 0.05))
            at = SIMD3(Double(k % 11 - 5) * 0.094 + pick(5, -0.003, 0.003), 0, -0.695 + Double(6 - k / 11) * 0.215 + pick(6, -0.004, 0.004))
        } else {
            let heaped = k >= Self.standing + Self.stacked, i = k - Self.standing - (heaped ? Self.stacked : 0)
            let cols = heaped ? 4 : 3, layer = i / (cols * 8) + (heaped ? 3 : 0), row = 7 - i % (cols * 8) / cols
            let turn = heaped ? 0.12 : 0.06, roll = heaped ? 0.03 : 0
            base = 0.86 + Double(layer) * 0.045
            size = SIMD3(pick(0, 0.04, 0.045), pick(1, 0.22, 0.27), pick(2, 0.15, 0.165))
            (yaw, lean) = (pick(3, -turn, turn), .pi / 2 + pick(4, -roll, roll))
            at = SIMD3((Double(i % cols) - Double(cols - 1) / 2) * (heaped ? 0.315 : 0.345) + pick(5, -0.006, 0.006), 0,
                       -0.8 + (Double(row) + 0.5) * 0.1875 + pick(6, -0.004, 0.004))
        }
        // Its lowest corner rests on what is below.
        at.y = base + abs(sin(lean)) * size.x / 2 + abs(cos(lean)) * size.y / 2
    }

    /// Its triangles' corners, three by three, and their normals.
    var mesh: (pos: [SIMD3<Float>], normal: [SIMD3<Float>]) {
        let turn = simd_quatd(angle: yaw, axis: SIMD3(0, 1, 0)) * simd_quatd(angle: lean, axis: SIMD3(0, 0, 1))
        var pos: [SIMD3<Float>] = [], normal: [SIMD3<Float>] = []
        for axis in 0..<3 {
            for side in [-1.0, 1] {
                var n = SIMD3<Double>.zero, u = n, v = n
                n[axis] = side
                u[(axis + 1) % 3] = side
                v[(axis + 2) % 3] = 1
                for (a, b) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, -1), (1, 1), (-1, 1)] {
                    pos.append(SIMD3<Float>(at + turn.act((n + u * a + v * b) * size / 2)))
                    normal.append(SIMD3<Float>(turn.act(n)))
                }
            }
        }
        return (pos, normal)
    }
}

extension Exhibit {
    /// The books the game's parked cart shows, which the export's has; the rider's own go there instead.
    static func isParkedLoad(node: Int, _ m: ExhibitMaterial) -> Bool { node == 0 && m.roughness == 0.7 }
}
