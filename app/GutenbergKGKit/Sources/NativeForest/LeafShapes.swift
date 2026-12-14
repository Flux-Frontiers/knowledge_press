// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Simpler outlines for leaves too small on screen to show their own, of the same area.

import simd

enum LeafShapes {
    typealias Shape = (xy: [Float], index: [UInt32])

    /// Outlines for a leaf at middle distance and far off.
    static func simpler(_ shape: Shape) -> (mid: Shape, far: Shape) {
        // A broadleaf is one polygon, its points in order; a conifer's shoot is loose needles.
        if shape.index.count / 3 == shape.xy.count / 2 - 2 { return (outline(shape, points: 10), outline(shape, points: 4)) }
        return (needles(shape, share: 2), needles(shape, share: 4))
    }

    static func area(_ s: Shape) -> Float {
        stride(from: 0, to: s.index.count, by: 3).reduce(0) { sum, i in
            let (a, b, c) = (point(s, i), point(s, i + 1), point(s, i + 2))
            return sum + abs((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)) / 2
        }
    }

    private static func point(_ s: Shape, _ i: Int) -> SIMD2<Float> {
        let v = Int(s.index[i]) * 2
        return SIMD2(s.xy[v], s.xy[v + 1])
    }

    private static func cross(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Float {
        (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
    }

    /// The polygon less the points that matter least to it (Visvalingam), then scaled to its own area.
    private static func outline(_ shape: Shape, points: Int) -> Shape {
        var p = stride(from: 0, to: shape.xy.count, by: 2).map { SIMD2(shape.xy[$0], shape.xy[$0 + 1]) }
        while p.count > points {
            let n = p.count
            let least = p.indices.min { abs(cross(p[($0 + n - 1) % n], p[$0], p[($0 + 1) % n])) < abs(cross(p[($1 + n - 1) % n], p[$1], p[($1 + 1) % n])) }!
            p.remove(at: least)
        }
        // Ears off one at a time.
        let turn: Float = p.indices.reduce(0) { $0 + p[$1].x * p[($1 + 1) % p.count].y - p[($1 + 1) % p.count].x * p[$1].y } < 0 ? -1 : 1
        var left = Array(p.indices), index: [UInt32] = []
        while left.count > 3 {
            let n = left.count
            let ear = (0..<n).first { i in
                let (a, b, c) = (p[left[(i + n - 1) % n]], p[left[i]], p[left[(i + 1) % n]])
                guard cross(a, b, c) * turn > 0 else { return false }
                return !left.contains { j in
                    let q = p[j]
                    return q != a && q != b && q != c && cross(a, b, q) * turn >= 0 && cross(b, c, q) * turn >= 0 && cross(c, a, q) * turn >= 0
                }
            } ?? 0
            index += [left[(ear + n - 1) % n], left[ear], left[(ear + 1) % n]].map(UInt32.init)
            left.remove(at: ear)
        }
        index += left.map(UInt32.init)
        let middle = p.reduce(.zero, +) / Float(p.count)
        let grow = sqrtf(area(shape) / max(area((p.flatMap { [$0.x, $0.y] }, index)), 1e-6))
        return (p.flatMap { q in let r = middle + (q - middle) * grow; return [r.x, r.y] }, index)
    }

    /// One needle in `share`, each that much wider; what is not a lone triangle, the stem, stays.
    private static func needles(_ shape: Shape, share: Int) -> Shape {
        var uses: [UInt32: Int] = [:]
        shape.index.forEach { uses[$0, default: 0] += 1 }
        var xy: [Float] = [], index: [UInt32] = [], needle = 0
        for i in stride(from: 0, to: shape.index.count, by: 3) {
            var t = [point(shape, i), point(shape, i + 1), point(shape, i + 2)]
            if (i..<i + 3).allSatisfy({ uses[shape.index[$0]] == 1 }) {
                needle += 1
                guard (needle - 1) % share == 0 else { continue }
                // Its shortest side is its foot.
                let a = (0..<3).min { simd_distance(t[$0], t[($0 + 1) % 3]) < simd_distance(t[$1], t[($1 + 1) % 3]) }!, b = (a + 1) % 3
                let foot = (t[a] + t[b]) / 2
                t[a] = foot + (t[a] - foot) * Float(share)
                t[b] = foot + (t[b] - foot) * Float(share)
            }
            for q in t { index.append(UInt32(xy.count / 2)); xy += [q.x, q.y] }
        }
        return (xy, index)
    }
}
