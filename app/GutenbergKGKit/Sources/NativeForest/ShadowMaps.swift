// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Sun and moon shadows for a GPU without ray-tracing hardware (M1 and M2).
//
// Four square maps look down the light, each centered on the rider and wider than the last; the
// widest holds the whole forest. They hold what the ray scene holds, the sprays at rest, and are
// kept from frame to frame: one is redrawn, a part of it a frame, when the rider nears its edge,
// and all of them when the light jumps or the season changes. The cart and the rotors are drawn afresh
// each frame into small maps of their own. A light that moves on, as the live sky's does, has the
// maps redrawn the same way, one at a time, so each keeps the light it was drawn for.

import Metal
import simd

final class ShadowMaps {
    static let count = 4, size = 4096, moverSize = 2048
    /// Half the width of each map, meters, but for the last, which is the forest's.
    static let reach: [Float] = [14, 45, 130]
    /// The leaf tier each map draws: leaves a few texels wide, keeping their cover.
    static let tier = [1, 2, 4, 6]
    /// Frames a moved map's redraw is spread over: a strip of the sprays and an equal share of
    /// the triangles of everything else in each.
    static let strips = 24

    private(set) var maps: [MTLTexture]
    let movers: MTLTexture
    private(set) var viewProj: [simd_float4x4]
    private(set) var texel = SIMD4<Float>.zero
    private var centers: [SIMD2<Float>]
    private let reaches: [Float]
    /// The map being redrawn goes here, and trades places with the old one when it is whole.
    private var spare: MTLTexture
    private var redraw: (map: Int, center: SIMD2<Float>, light: SIMD3<Float>, strip: Int)?
    /// Every map is out of date: the light jumped or the season changed.
    var stale = true
    /// Maps due a redraw whatever the light, the longest waiting first.
    private var due: [Int] = []
    /// The light each map was drawn for.
    private var lights: [SIMD3<Float>]
    /// How far the light turns, radians, before a map is redrawn, about a minute of the sun; and
    /// before all of them are at once.
    static let turn: Float = 0.25 * .pi / 180, jump: Float = 2 * .pi / 180

    init(device: MTLDevice, worldRadius: Float) {
        func texture(_ size: Int, layers: Int = 1) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth16Unorm, width: size, height: size, mipmapped: false)
            if layers > 1 { d.textureType = .type2DArray; d.arrayLength = layers }
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            return device.makeTexture(descriptor: d)!
        }
        maps = (0..<Self.count).map { _ in texture(Self.size) }
        spare = texture(Self.size)
        movers = texture(Self.moverSize, layers: Self.count - 1)
        // Crowns reach past the last trunk, and the redwood's top stands far out along a low sun.
        reaches = Self.reach + [worldRadius + 45]
        centers = Array(repeating: .zero, count: Self.count)
        lights = Array(repeating: SIMD3(0, 1, 0), count: Self.count)
        viewProj = Array(repeating: matrix_identity_float4x4, count: Self.count)
        for (i, r) in reaches.enumerated() { texel[i] = 2 * r / Float(Self.size) }
    }

    /// The forest changed a little, as it does each year of the timeline: the maps are redrawn one at
    /// a time, a part a frame.
    func refresh() { due += reaches.indices.filter { !due.contains($0) } }

    private func axes(_ light: SIMD3<Float>) -> (x: SIMD3<Float>, y: SIMD3<Float>) {
        let x = simd_normalize(simd_cross(abs(light.y) < 0.99 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0), light))
        return (x, simd_cross(light, x))
    }

    private func matrix(_ center: SIMD2<Float>, _ reach: Float, _ light: SIMD3<Float>) -> simd_float4x4 {
        let (x, y) = axes(light), far = reaches.last!
        // Depth 0 at the light's end of the forest, 1 at the other.
        let rows = [SIMD4(x / reach, -center.x / reach), SIMD4(y / reach, -center.y / reach), SIMD4(-light / (2 * far), 0.5), SIMD4(0, 0, 0, 1)]
        return simd_float4x4(rows: rows)
    }

    /// One pass of drawing into a map, or into a part of it. Planes have inward normals.
    struct Pass {
        let map: Int
        let target: MTLTexture
        let viewProj: simd_float4x4
        /// Round the whole map, and round the strip of it whose sprays to draw.
        let whole: [SIMD4<Float>], strip: [SIMD4<Float>]
        /// The part this is, of how many.
        let part: Int, parts: Int
        /// Leaf size, over the size that keeps a thinned spray's leaf area.
        var leafSize: Float = 1

        /// This part's share of `count` things, in lots of `lot`.
        func share(_ count: Int, lot: Int = 1) -> Range<Int> {
            let n = count / lot
            return n * part / parts * lot..<n * (part + 1) / parts * lot
        }
    }

    /// What to draw this frame to keep the maps good round `at`.
    ///
    /// :param light: The direction toward the sun or moon.
    func passes(at: SIMD3<Float>, light: SIMD3<Float>) -> [Pass] {
        if lights.contains(where: { simd_distance($0, light) > Self.jump }) { stale = true }
        /// The middle of a map under a light: the rider, or for the last the forest's own middle,
        /// halfway up the trees.
        func center(_ map: Int, _ light: SIMD3<Float>) -> SIMD2<Float> {
            let (x, y) = axes(light), p = map == Self.count - 1 ? SIMD3(0, 15, 0) : at
            return SIMD2(simd_dot(x, p), simd_dot(y, p))
        }
        func pass(_ map: Int, _ center: SIMD2<Float>, _ light: SIMD3<Float>, _ target: MTLTexture, part: Int = 0, of parts: Int = 1) -> Pass {
            let r = reaches[map], w = 2 * r / Float(parts), (x, y) = axes(light)
            func planes(_ left: Float, _ width: Float) -> [SIMD4<Float>] {
                [SIMD4(x, -left), SIMD4(-x, left + width), SIMD4(y, r - center.y), SIMD4(-y, r + center.y), SIMD4(0, 0, 0, 1)]
            }
            return Pass(map: map, target: target, viewProj: matrix(center, r, light), whole: planes(center.x - r, 2 * r),
                        strip: planes(center.x - r + w * Float(part), w), part: part, parts: parts)
        }
        if stale {
            // The first redraw in parts costs some 20 ms more than the rest (measured, cause not
            // known), so one follows at once, while the forest is still opening.
            (stale, redraw, due) = (false, (0, center(0, light), light, 0), [])
            lights = reaches.map { _ in light }
            centers = reaches.indices.map { center($0, light) }
            viewProj = reaches.indices.map { matrix(centers[$0], reaches[$0], light) }
            return reaches.indices.map { pass($0, centers[$0], light, maps[$0]) }
        }
        if redraw == nil, !due.isEmpty {
            let map = due.removeFirst()
            redraw = (map, center(map, light), light, 0)
        }
        if redraw == nil {
            // The map the rider has gone farthest across, so the nearest one never holds up the
            // rest, or the one whose light has turned furthest. Over 1 is due.
            func age(_ map: Int) -> Float {
                max(simd_distance(center(map, lights[map]), centers[map]) / reaches[map] / 0.25, simd_distance(lights[map], light) / Self.turn)
            }
            let map = reaches.indices.max { age($0) < age($1) }!
            if age(map) > 1 { redraw = (map, center(map, light), light, 0) }
        }
        guard let r = redraw else { return [] }
        let p = pass(r.map, r.center, r.light, spare, part: r.strip, of: Self.strips)
        if r.strip + 1 < Self.strips {
            redraw!.strip += 1
        } else {
            // Whole once this frame's pass is drawn, which comes before anything reads it.
            swap(&maps[r.map], &spare)
            (centers[r.map], lights[r.map]) = (r.center, r.light)
            viewProj[r.map] = p.viewProj
            redraw = nil
        }
        return [p]
    }
}
