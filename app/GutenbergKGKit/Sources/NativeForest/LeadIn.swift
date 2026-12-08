// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The way out of a grove to the road, for a tour that sets off among the trees (leadIn.ts): A*
// over a grid round the cart, then pulled taut and resampled. The single-precision stores, the
// heap and the order of the neighbors are the game's, so equal costs settle on the same path.

import Foundation
import simd

typealias Point = SIMD2<Double>

func dist(_ a: Point, _ b: Point) -> Double { hypot(a.x - b.x, a.y - b.y) }

struct LeadIn {
    struct Disc { var at: Point, r: Double }

    /// The spokes and rings, in straight pieces; a tour rides no spur.
    let roads: [(a: Point, b: Point)]
    let plazas: [Disc]
    let trunks: [Disc]
    let obstacles: [Disc]

    private static func roadDistance(_ roads: [(a: Point, b: Point)], _ p: Point) -> Double {
        var best = Double.infinity
        for r in roads {
            let d = r.b - r.a, len = d.x * d.x + d.y * d.y
            let u = max(0, min(1, ((p.x - r.a.x) * d.x + (p.y - r.a.y) * d.y) / (len == 0 ? 1 : len)))
            best = min(best, hypot(p.x - r.a.x - d.x * u, p.y - r.a.y - d.y * u))
        }
        return best
    }

    /// The way to the nearest reachable road, about 2 m a point; nil on the road or with no way out.
    func path(from p: Point) -> [Point]? {
        if plazas.contains(where: { dist(p, $0.at) < $0.r }) || Self.roadDistance(roads, p) <= 1.2 { return nil }
        // A tight grove may leave no way out with the full margin: then squeeze.
        return wayOut(p, margin: 0.45) ?? wayOut(p, margin: 0.15)
    }

    private func wayOut(_ s: Point, margin: Double) -> [Point]? {
        let reach = min(160, Self.roadDistance(roads, s) + 25)
        let cell = reach > 60 ? 1 : 0.5
        let full = (trunks.filter { abs($0.at.x - s.x) < reach + 4 && abs($0.at.y - s.y) < reach + 4 } + obstacles)
            .map { Disc(at: $0.at, r: $0.r + 1.05 + margin) }
        // Parked closer to a trunk than the margin: first back off to clear air.
        var p = s
        for _ in 0..<8 {
            var push = Point.zero
            for d in full {
                let at = dist(p, d.at)
                if at >= d.r { continue }
                push += (at > 1e-3 ? (p - d.at) / at : Point(1, 0)) * (d.r - at + 0.5)
            }
            if push == .zero { break }
            p += push
        }
        // A trunk still that close blocks only as near as the cart already is.
        let discs = full.map { d in
            let at = dist(p, d.at)
            return at < d.r ? Disc(at: d.at, r: max(0, at - 0.1)) : d
        }
        let n = Int(ceil(2 * reach / cell)) + 1
        let x0 = p.x - reach, z0 = p.y - reach
        func point(_ i: Int, _ j: Int) -> Point { Point(x0 + Double(i) * cell, z0 + Double(j) * cell) }
        var blocked = [Bool](repeating: false, count: n * n)
        for d in discs {
            let i0 = max(0, Int(floor((d.at.x - d.r - x0) / cell))), i1 = min(n - 1, Int(ceil((d.at.x + d.r - x0) / cell)))
            let j0 = max(0, Int(floor((d.at.y - d.r - z0) / cell))), j1 = min(n - 1, Int(ceil((d.at.y + d.r - z0) / cell)))
            for i in stride(from: i0, through: i1, by: 1) {
                for j in stride(from: j0, through: j1, by: 1) where dist(point(i, j), d.at) < d.r { blocked[j * n + i] = true }
            }
        }
        let si = Int(floor((p.x - x0) / cell + 0.5)), sj = Int(floor((p.y - z0) / cell + 0.5))
        // The grid snaps the start up to a quarter cell off: free the cells round it.
        for di in -1...1 {
            for dj in -1...1 {
                let a = si + di, b = sj + dj
                if a >= 0, b >= 0, a < n, b < n, !discs.contains(where: { dist(point(a, b), $0.at) < $0.r - 0.35 }) { blocked[b * n + a] = false }
            }
        }
        blocked[sj * n + si] = false
        let local = roads.filter {
            max($0.a.x, $0.b.x) > x0 - reach && min($0.a.x, $0.b.x) < x0 + 3 * reach
                && max($0.a.y, $0.b.y) > z0 - reach && min($0.a.y, $0.b.y) < z0 + 3 * reach
        }
        var roadMemo = [Float](repeating: -1, count: n * n)
        func roadD(_ i: Int, _ j: Int) -> Double {
            let k = j * n + i
            if roadMemo[k] < 0 { roadMemo[k] = Float(Self.roadDistance(local, point(i, j))) }
            return Double(roadMemo[k])
        }

        var g = [Float](repeating: .infinity, count: n * n)
        var from = [Int](repeating: -1, count: n * n)
        var open: [(k: Int, f: Double)] = []
        func push(_ k: Int, _ f: Double) {
            open.append((k, f))
            var c = open.count - 1
            while c > 0 {
                let up = (c - 1) >> 1
                if open[up].f <= open[c].f { break }
                open.swapAt(up, c)
                c = up
            }
        }
        func pop() -> (k: Int, f: Double) {
            let top = open[0], last = open.removeLast()
            guard !open.isEmpty else { return top }
            open[0] = last
            var c = 0
            while true {
                let l = 2 * c + 1, r = l + 1
                var m = c
                if l < open.count, open[l].f < open[m].f { m = l }
                if r < open.count, open[r].f < open[m].f { m = r }
                if m == c { return top }
                open.swapAt(m, c)
                c = m
            }
        }
        // Weighted toward the road: near-shortest is plenty, as the path is pulled taut after.
        func h(_ i: Int, _ j: Int) -> Double { 1.6 * roadD(i, j) }
        let start = sj * n + si
        g[start] = 0
        push(start, h(si, sj))
        var end = -1
        var guardCount = 0
        while !open.isEmpty, guardCount < n * n {
            guardCount += 1
            let (k, f) = pop()
            let i = k % n, j = k / n
            if f > Double(g[k]) + h(i, j) + 1e-3 { continue }   // stale entry
            if roadD(i, j) < 0.6 { end = k; break }
            for (di, dj) in [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)] {
                let a = i + di, b = j + dj
                if a < 0 || b < 0 || a >= n || b >= n { continue }
                let q = b * n + a, diagonal = di != 0 && dj != 0
                if blocked[q] { continue }
                // No squeezing diagonally between two blocked cells.
                if diagonal && (blocked[j * n + a] || blocked[b * n + i]) { continue }
                let cost = Double(g[k]) + (diagonal ? 2.0.squareRoot() : 1) * cell
                if cost < Double(g[q]) {
                    g[q] = Float(cost)
                    from[q] = k
                    push(q, cost + h(a, b))
                }
            }
        }
        if end < 0 { return nil }
        var cells: [Point] = []
        var k = end
        while k >= 0 {
            cells.append(point(k % n, k / n))
            if k == start { break }
            k = from[k]
        }
        cells.reverse()
        cells[0] = p
        if dist(p, s) > 0.05 { cells.insert(s, at: 0) }

        // Pull taut: from each kept point, the farthest later point in clear sight.
        func clear(_ a: Point, _ b: Point) -> Bool {
            let steps = max(1, Int(ceil(dist(a, b) / 0.25)))
            return (1...steps).allSatisfy { s in
                let q = a + (b - a) * (Double(s) / Double(steps))
                return !discs.contains { dist(q, $0.at) < $0.r - 0.05 }
            }
        }
        var taut = [cells[0]]
        var a = 0
        while a < cells.count - 1 {
            var b = cells.count - 1
            while b > a + 1 && !clear(cells[a], cells[b]) { b -= 1 }
            taut.append(cells[b])
            a = b
        }
        var out = [taut[0]]
        for (a, b) in zip(taut, taut.dropFirst()) {
            let m = max(1, Int(floor(dist(a, b) / 2 + 0.5)))
            for s in 1...m { out.append(a + (b - a) * Double(s) / Double(m)) }
        }
        return out
    }
}
