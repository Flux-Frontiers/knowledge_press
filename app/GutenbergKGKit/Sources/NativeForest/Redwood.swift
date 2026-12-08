// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The corpus redwood as the timeline grows it: one limb for each book standing that year. A port of
// web/src/game/corpusTree.ts growCorpusTree, forest.ts corpusTreeAt and growTree.ts emitBark.

import Foundation
import simd

struct Redwood {
    /// A book as its tree stands in the forest.
    struct Book: Decodable {
        let slug: String
        let chunks: Int
        let year: Int?
        let x, z: Double
        /// The tree's height, and its trunk's radius.
        let height, trunk: Double

        func stands(in now: Int?) -> Bool { now == nil || year == nil || year! <= now! }
    }

    /// A needle spray: a flat card lying along its limb, in one of 8 shades.
    struct Spray {
        let pos: SIMD3<Double>, scale: SIMD3<Double>
        /// x, y, z, w.
        let quat: SIMD4<Double>
        let shade: Int
    }

    /// A holiday light (RedwoodLights.tsx): where it hangs, and the book whose grove's color it has; nil is gold.
    struct Light {
        let pos: SIMD3<Double>
        let book: String?
    }

    let height: Double
    private(set) var lights: [Light] = []
    /// The trunk's radius at the ground, under its root flare (corpusTree.ts trunkRadius).
    var trunk: Double { (radii.first ?? 0) / 1.15 }
    private(set) var bark = MeshArrays(pos: [], normal: [], uv: [], index: [])
    private(set) var sprays: [Spray] = []

    private var nodes: [SIMD3<Double>] = []
    private var parents: [Int] = []
    private var radii: [Double] = []
    private var dice = Dice("corpus-redwood")

    /// The redwood in a year, as tall against the full one as the square root of the share of
    /// the chunks standing.
    ///
    /// :param books: Every book.
    /// :param full: The full redwood's height.
    /// :param year: The timeline's year; nil is the full redwood.
    init(_ books: [Book], full: Double, year: Int?) {
        func total(_ b: [Book]) -> Double { Double(b.reduce(0) { $0 + $1.chunks }) }
        let shown = books.filter { $0.stands(in: year) }
        self.init(shown, height: full * (total(shown) / max(total(books), 1)).squareRoot())
    }

    private init(_ books: [Book], height: Double) {
        self.height = height
        let natural = 3.4 * log2(1 + Double(books.reduce(0) { $0 + $1.chunks }))
        let reachScale = natural > 0 ? min(1, height / natural) : 1
        // JavaScript's localeCompare puts _ before the digits.
        func name(_ b: Book) -> String { b.slug.replacingOccurrences(of: "_", with: " ") }
        let limbs = books.sorted { $0.chunks != $1.chunks ? $0.chunks > $1.chunks : name($0) < name($1) }
        let crownBase = 0.3, crownTop = 0.95, leader = 0.22, step = 0.75
        func up(_ i: Int) -> Double { limbs.count > 1 ? Double(i) / Double(limbs.count - 1) : 0.5 }

        // Trunk nodes up the axis; each limb forks from the node at or below its height.
        let top = Int((height / step).rounded(.up))
        let attach = limbs.indices.map { max(0, min(top - 1, Int((height * (crownBase + (crownTop - crownBase) * up($0)) / step).rounded(.down)))) }
        let limbR = limbs.map { 0.3 * $0.trunk }
        // The pipe model: the trunk's section is the sum of the limbs' above.
        var above = Array(repeating: 0.0, count: top + 2)
        for (i, k) in attach.enumerated() { above[k] += limbR[i] * limbR[i] }
        for k in stride(from: top, through: 0, by: -1) { above[k] += above[k + 1] }
        for k in 0...top {
            let y = min(height, Double(k) * step)
            var r = (leader * leader + above[k]).squareRoot()
            if y > height * crownTop { r *= max(0.15, (height - y) / (height * (1 - crownTop))) }
            r *= 1 + 0.15 * exp(-y / 1.5)
            push(SIMD3(0, y, 0), k - 1, r)
        }

        for (i, book) in limbs.enumerated() {
            let k = attach[i], u0 = up(i), y0 = min(height, Double(k) * step)
            let azimuth = atan2(book.z, book.x) + (dice.roll() - 0.5) * 0.3, ax = cos(azimuth), az = sin(azimuth)
            let reach = (1.8 + (13 - 1.8) * pow(1 - u0, 1.1)) * (0.55 + 0.45 * min(1, book.height / 30)) * reachScale
            let surface = radii[k], m = max(3, Int((reach / 1.2).rounded(.up)))
            // Out from the trunk, sagging mid-limb and turning up at the tip.
            func at(_ u: Double) -> SIMD3<Double> {
                let h = surface + reach * u, sag = 0.2 * u * u * u - 0.18 * u * u - 0.05 * u
                return SIMD3(ax * h, y0 + reach * sag, az * h)
            }
            var prev = k
            for j in 1...m {
                let u = Double(j) / Double(m)
                prev = push(at(u), prev, limbR[i] * (1 - 0.8 * u))
            }
            // Hung under the limb, to either side of it and past its tip, clear of the needles.
            let bulbs = max(2, Int((reach / 1.5 + 0.5).rounded(.down)))
            for b in 0..<bulbs {
                let out = b == 0 ? 0.7 : 0, side = b == 0 ? 0 : b % 4 < 2 ? 0.5 : -0.5
                lights.append(Light(pos: at(1 - 0.8 * Double(b) / Double(bulbs)) + SIMD3(ax * out - az * side, -0.45, az * out + ax * side), book: b % 2 == 0 ? book.slug : nil))
            }
            let count = max(2, Int((reach * 0.6 + 0.5).rounded(.down))), size = 0.7 + 0.5 * min(1, reach / 13)
            for c in 0..<count {
                let p = at(0.35 + 0.65 * (Double(c) + 0.5) / Double(count)), side = (dice.roll() - 0.5) * 1.4 * size
                let way = azimuth + (dice.roll() - 0.5) * 0.5, droop = 0.15 + dice.roll() * 0.2
                spray(p + SIMD3(-az * side, 0.1, ax * side), way, droop, size * (0.85 + dice.roll() * 0.3))
            }
        }
        // A narrow spire of sprays round the leader.
        for c in 0..<10 {
            let f = Double(c) / 9, a = Double(c) * 2.39996, r = 0.9 * (1 - f) + 0.15
            spray(SIMD3(cos(a) * r, height * (crownTop - 0.05 + 0.09 * f), sin(a) * r), a, -0.5 - 0.4 * f, 0.8 - 0.4 * f)
        }
        emitBark()
    }

    @discardableResult
    private mutating func push(_ p: SIMD3<Double>, _ parent: Int, _ r: Double) -> Int {
        nodes.append(p)
        parents.append(parent)
        radii.append(r)
        return nodes.count - 1
    }

    /// Three cards fanned out from a point, drooping.
    private mutating func spray(_ p: SIMD3<Double>, _ azimuth: Double, _ droop: Double, _ s: Double) {
        for fan in [-0.55, 0, 0.55] {
            let hy = -(azimuth + fan + (dice.roll() - 0.5) * 0.3) / 2, hz = -(droop + abs(fan) * 0.3) / 2
            let len = 2.2 * s * (fan == 0 ? 1 : 0.8), out = len * 0.4
            sprays.append(Spray(
                pos: p + SIMD3(cos(azimuth + fan) * out, -sin(droop) * out, sin(azimuth + fan) * out), scale: SIMD3(len, 1, 0.9 * s),
                quat: SIMD4(sin(hy) * sin(hz), sin(hy) * cos(hz), cos(hy) * sin(hz), cos(hy) * cos(hz)), shade: Int(dice.roll() * 8)))
        }
    }

    /// Skins the skeleton: a tube along the trunk and along each limb.
    private mutating func emitBark() {
        var children = Array(repeating: [Int](), count: nodes.count)
        for i in nodes.indices.dropFirst() { children[parents[i]].append(i) }
        func follow(_ from: [Int]) -> [Int] {
            var chain = from
            while var best = children[chain.last!].first {
                for c in children[chain.last!] where radii[c] > radii[best] { best = c }
                chain.append(best)
            }
            return chain
        }
        var chains = [follow([0])], at = 0
        while at < chains.count {
            let chain = chains[at]
            for k in (at == 0 ? 0 : 1)..<chain.count {
                for c in children[chain[k]] where k + 1 == chain.count || c != chain[k + 1] { chains.append(follow([chain[k], c])) }
            }
            at += 1
        }
        for (ci, chain) in chains.enumerated() where chain.count > 1 { tube(chain, trunk: ci == 0) }
    }

    private mutating func tube(_ chain: [Int], trunk: Bool) {
        // A limb starts inside the trunk at its own radius; the trunk flares at the root.
        func radius(_ k: Int) -> Double { k > 0 ? radii[chain[k]] : trunk ? radii[chain[0]] * 1.3 : radii[chain[1]] }
        let r0 = radius(trunk ? 1 : 0), sides = r0 >= 0.2 ? 12 : r0 >= 0.07 ? 7 : 5
        let girth = 2 * Double.pi * r0, around = max(1, (girth / 2.4 + 0.5).rounded(.down)), vScale = around / (2 * girth)
        let first = UInt32(bark.pos.count / 3)
        var n = SIMD3<Double>.zero, v = 0.0
        for k in chain.indices {
            let p = nodes[chain[k]]
            let t = simd_normalize(nodes[chain[min(chain.count - 1, k + 1)]] - nodes[chain[max(0, k - 1)]])
            if k == 0 {
                n = abs(t.y) < 0.9 ? SIMD3(t.z, 0, -t.x) : SIMD3(0, -t.z, t.y)
            } else {
                v += simd_distance(p, nodes[chain[k - 1]]) * vScale
            }
            n = simd_normalize(n - simd_dot(n, t) * t)
            let b = simd_cross(t, n), r = max(radius(k), Self.thinnest)
            for j in 0...sides {
                let a = 2 * Double.pi * Double(j) / Double(sides), d = cos(a) * n + sin(a) * b
                let w = SIMD3(p.x, trunk && k == 0 ? -0.15 : p.y, p.z) + d * r
                bark.pos += [Float(w.x), Float(w.y), Float(w.z)]
                bark.normal! += [Float(d.x), Float(d.y), Float(d.z)]
                bark.uv! += [Float(Double(j) / Double(sides) * around), Float(v)]
            }
        }
        let ring = UInt32(sides + 1)
        for k in 0..<UInt32(chain.count - 1) {
            for j in 0..<UInt32(sides) {
                let a = first + k * ring + j, c = a + ring
                bark.index += [a, a + 1, c, a + 1, c + 1, c]
            }
        }
    }

    /// growTree.ts TWIG_MIN_R.
    private static let thinnest = 0.035

    /// The game's dice (math.ts mulberry32, seeded by seedFromKey).
    private struct Dice {
        private var state: UInt32

        init(_ key: String) { state = key.utf8.reduce(2_166_136_261) { ($0 ^ UInt32($1)) &* 16_777_619 } }

        mutating func roll() -> Double {
            state &+= 0x6d2b_79f5
            var t = (state ^ state >> 15) &* (1 | state)
            t = (t &+ (t ^ t >> 7) &* (61 | t)) ^ t
            return Double(t ^ t >> 14) / 4_294_967_296
        }
    }
}
