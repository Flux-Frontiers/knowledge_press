// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The fence round the forest, as the game's (fenceParts.ts): slim iron pickets with a bus of copper
// and gold traces running through them into a chip in every post. One panel, drawn all round.

import Foundation
import simd

enum Fence {
    enum Color: String, Decodable, CaseIterable { case iron, copper, gold, die }

    struct Part: Decodable {
        let color: Color
        /// A convex outline in meters, counterclockwise: along the fence from the panel's middle, and up.
        let shape: [SIMD2<Float>]
        /// Meters through, centered on the fence's line.
        let depth: Float
    }

    /// A panel's length before it is fitted to the ring, meters.
    static let panel: Float = 3

    /// Panel i's middle stands at angle 2 pi i / panels, `middle` meters from the hub.
    static func ring(world: Float) -> (panels: Int, width: Float, middle: Float) {
        let radius = world + 4, panels = (2 * .pi * radius / panel).rounded()
        return (Int(panels), 2 * radius * sinf(.pi / panels), radius * cosf(.pi / panels))
    }

    /// One panel, with the post at its start.
    static let parts: [Part] = {
        var parts: [Part] = []
        func add(_ color: Color, _ depth: Float, _ shape: [SIMD2<Float>]) { parts.append(Part(color: color, shape: shape, depth: depth)) }
        func box(_ x: Float, _ y: Float, _ w: Float, _ h: Float) -> [SIMD2<Float>] {
            [SIMD2(x - w / 2, y), SIMD2(x + w / 2, y), SIMD2(x + w / 2, y + h), SIMD2(x - w / 2, y + h)]
        }
        func disc(_ x: Float, _ y: Float, _ r: Float, _ sides: Int) -> [SIMD2<Float>] {
            (0..<sides).map { let a = 2 * .pi * Float($0) / Float(sides); return SIMD2(x + r * cosf(a), y + r * sinf(a)) }
        }
        for i in 1..<18 {
            let x = -panel / 2 + panel * Float(i) / 18
            add(.iron, 0.03, [SIMD2(x - 0.025, 0.04), SIMD2(x + 0.025, 0.04), SIMD2(x + 0.025, 1.135), SIMD2(x, 1.16), SIMD2(x - 0.025, 1.135)])
            add(.gold, 0.03, disc(x, 1.185, 0.032, 6))
        }
        add(.iron, 0.045, box(0, 0.1, 2.84, 0.04))
        // The traces, from the lowest.
        for k: Float in [-1, 0, 1] {
            let y = 0.39 + 0.08 * k, s = -0.08 * k * tanf(.pi / 8)
            let at: [SIMD2<Float>] = [SIMD2(-1.39, y), SIMD2(-0.88 + s, y), SIMD2(-0.48 + s, y + 0.4), SIMD2(0.48 - s, y + 0.4), SIMD2(0.88 - s, y), SIMD2(1.39, y)]
            for (a, b) in zip(at, at.dropFirst()) {
                let u = simd_normalize(b - a) * (k == 0 ? 0.01 : 0.02), e = u * 0.42, n = SIMD2(u.y, -u.x)
                add(k == 0 ? .gold : .copper, 0.07, [a - e + n, b + e + n, b + e - n, a - e - n])
            }
        }
        let post = -panel / 2
        add(.iron, 0.26, box(post, 0, 0.26, 0.08))
        for k: Float in [-2, -1, 0, 1, 2] { add(.iron, 0.16 - 0.03 * abs(k), box(post + 0.046 * k, 0.08, 0.03, 1.18 - 0.06 * abs(k))) }
        add(.iron, 0.24, box(post, 0.24, 0.22, 0.3))
        add(.die, 0.26, box(post, 0.33, 0.1, 0.12))
        add(.gold, 0.27, box(post, 0.372, 0.036, 0.036))
        add(.gold, 0.2, box(post, 1.204, 0.2, 0.016))
        for (i, w) in [Float(0.18), 0.12, 0.06].enumerated() { add(.iron, w, box(post, 1.22 + 0.06 * Float(i), w, 0.06)) }
        add(.gold, 0.04, disc(post, 1.45, 0.05, 8))
        add(.iron, 0.046, disc(post, 1.45, 0.02, 8))
        return parts
    }()

    /// Panel 0 in the world, solid: the parts of one color, or all of them.
    static func mesh(world: Float, _ color: Color? = nil) -> MeshArrays {
        let r = ring(world: world), fit = r.width / panel
        var pos: [Float] = [], normal: [Float] = [], index: [UInt32] = []
        // It stands on +x: along the fence is +z, and the panel's front faces the hub.
        func face(_ q: [SIMD3<Float>], _ n: SIMD3<Float>) {
            let base = UInt32(pos.count / 3)
            for v in q {
                pos += [r.middle - v.z, v.y, v.x * fit]
                normal += [-n.z, n.y, n.x]
            }
            for i in 2..<UInt32(q.count) { index += [base, base + i - 1, base + i] }
        }
        for p in parts where color == nil || p.color == color {
            let front = p.shape.map { SIMD3($0, p.depth / 2) }, back = p.shape.map { SIMD3($0, -p.depth / 2) }
            face(front, SIMD3(0, 0, 1))
            face(back.reversed(), SIMD3(0, 0, -1))
            for i in front.indices {
                let j = (i + 1) % front.count, d = simd_normalize(front[j] - front[i])
                face([back[i], back[j], front[j], front[i]], SIMD3(d.y, -d.x, 0))
            }
        }
        return MeshArrays(pos: pos, normal: normal, uv: Array(repeating: 0, count: pos.count / 3 * 2), index: index)
    }
}
