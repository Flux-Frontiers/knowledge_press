// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The Wayfarer's Wheel as the rider's progress has it (WayfarersWheel.tsx): a stud lit for each
// grove stopped at on the lap under way, taller with every visit and reading, and the rim in the
// Wayfarer level's metal. Where the game has a plain pin for the redwood, a small redwood stands:
// a dark sapling until the first lap home, then gold, and taller with every lap (EGS, 2026-12-06).
//
// The export draws it as a fresh player sees it, every stud dark and flat, in the ring's order.
// Shadows and rays keep those flat studs, and leave the redwood out; the game's cast none.

import Metal
import simd

public struct WheelLook: Equatable {
    /// Groves stopped at on the lap under way.
    var stops: [String]
    /// Visits and readings, by grove.
    var tally: [String: Int]
    /// The Wayfarer level, 0 to 3.
    var tier: Int
    /// Laps ridden home.
    var laps: Int

    public init(stops: [String], tally: [String: Int], tier: Int, laps: Int) {
        (self.stops, self.tally, self.tier, self.laps) = (stops, tally, tier, laps)
    }

    /// A stud after `n` visits and readings, against the flat one: how much wider, and how much
    /// taller (wheelMap.ts studSize).
    static func studScale(_ n: Int) -> (r: Float, h: Float) {
        let k = sqrtf(Float(min(max(n, 0), 100)))
        return (1 + 0.08 * k, 1 + 0.012 * k / 0.02)
    }

    /// Laps home to a full-grown redwood.
    static let fullGrown = 12

    /// How tall the Wheel's redwood stands after some laps, meters. The first ones show most.
    ///
    /// :param full: Its height full grown.
    static func redwoodHeight(_ laps: Int, full: Float) -> Float {
        let sapling: Float = 0.08
        return sapling + (full - sapling) * sqrtf(Float(min(max(laps, 0), fullGrown)) / Float(fullGrown))
    }

    /// The Wheel's redwood: a tapering trunk and whorls of drooping boughs, cut in flat facets to
    /// catch the light. A taller one has more whorls.
    ///
    /// :returns: Its triangles' corners, three by three, and their normals.
    static func redwood(height h: Float, at base: SIMD3<Float>) -> (pos: [SIMD3<Float>], normal: [SIMD3<Float>]) {
        var pos: [SIMD3<Float>] = [], normal: [SIMD3<Float>] = []
        func face(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) {
            let n = simd_normalize(simd_cross(b - a, c - a))
            pos += [base + a, base + b, base + c]
            normal += [n, n, n]
        }
        func at(_ r: Float, _ turn: Float, _ y: Float) -> SIMD3<Float> { SIMD3(r * sinf(turn), y, r * cosf(turn)) }
        let trunk = 0.005 + h * 0.026, sides = 8
        for i in 0..<sides {
            let a = Float(i) * 2 * .pi / Float(sides), b = Float(i + 1) * 2 * .pi / Float(sides)
            face(at(trunk, a, 0), at(trunk, b, 0), SIMD3(0, h * 0.95, 0))
        }
        // The crown: from a fifth of the way up to the tip, each whorl tucked under the next.
        let whorls = 4 + Int(h / 0.035), boughs = 7, spread = 0.02 + h * 0.15, foot = h * 0.2
        let step = (h - foot) / Float(whorls)
        for w in 0..<whorls {
            let up = Float(w) / Float(whorls), y = foot + Float(w) * step
            let reach = spread * powf(1 - up, 0.75) * (w == 0 ? 0.8 : 1), top = SIMD3(0, min(h, y + step * 1.9), 0)
            let under = SIMD3(0, y + step * 0.5, 0)
            for b in 0..<boughs {
                // Each whorl is turned by the golden angle from the one below.
                let turn = Float(b) * 2 * .pi / Float(boughs) + Float(w) * 2.39996, half = Float.pi / Float(boughs)
                let tip = at(reach, turn, y - step * 0.15)
                let left = at(reach * 0.5, turn - half, y + step * 0.45), right = at(reach * 0.5, turn + half, y + step * 0.45)
                face(top, left, tip)
                face(top, tip, right)
                face(under, tip, left)
                face(under, right, tip)
            }
        }
        return (pos, normal)
    }

    /// TIER_COLOR in achievements.ts.
    static let rim = ["#6b6b6b", "#b0773e", "#c9ccd2", "#e2b83f"]
}

extension Exhibit {
    /// The Wheel's parts, in the order WayfarersWheel.tsx mounts them.
    enum Wheel { static let rim = 3, pin = 4, studs = 6, count = 7 }

    /// True for a Wheel whose studs can be told apart.
    func hasStuds(_ groves: Int) -> Bool {
        guard id == "wayfarer", parts.count == Wheel.count, groves > 0 else { return false }
        let m = parts[Wheel.studs].mesh
        return !m.index.isEmpty && m.pos.count % (3 * groves) == 0 && m.index.count % (3 * groves) == 0
    }
}

extension ExhibitGPU {
    /// The part with other triangles, which cast no shadow.
    func with(_ mesh: (pos: [SIMD3<Float>], normal: [SIMD3<Float>]), _ device: MTLDevice) -> ExhibitGPU {
        func buffer<T>(_ a: [T]) -> MTLBuffer { device.makeBuffer(bytes: a, length: a.count * MemoryLayout<T>.stride, options: .storageModeShared)! }
        func flat(_ a: [SIMD3<Float>]) -> [Float] { a.flatMap { [$0.x, $0.y, $0.z] } }
        return ExhibitGPU(pos: buffer(flat(mesh.pos)), normal: buffer(flat(mesh.normal)), uv: nil, index: buffer(mesh.pos.indices.map(UInt32.init)),
                          indexCount: mesh.pos.count, node: node, cull: cull, additive: additive, casts: false, draw: draw, material: material)
    }

    /// The part cut into equal runs of its triangles.
    func split(_ n: Int, _ device: MTLDevice) -> [ExhibitGPU] {
        let run = indexCount / n
        return (0..<n).map { i in
            let cut = device.makeBuffer(bytes: index.contents() + i * run * 4, length: run * 4, options: .storageModeShared)!
            return ExhibitGPU(pos: pos, normal: normal, uv: uv, index: cut, indexCount: run, node: node, cull: cull,
                              additive: additive, draw: draw, material: material)
        }
    }

    /// Gives an untextured part another plain finish, by day and night.
    mutating func paint(_ color: String, glow: String = "#000000", metalness: Float, roughness: Float) {
        let c = SIMD4(ForestExport.hexColor(color), 1), e = ForestExport.hexColor(glow)
        (material.color, material.dayColor, material.emissive, material.dayEmissive) = (c, c, e, e)
        (draw.color, draw.emissive, draw.metalness, draw.roughness) = (c, SIMD4(e, 0), metalness, roughness)
    }
}
