// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Sun and moon shadows for a GPU without ray-tracing hardware (M1 and M2).
//
// Four square maps look down the light, each centered on the rider and wider than the last; the
// widest holds the whole forest. They hold what the ray scene holds, the sprays at rest, and are
// kept from frame to frame: one is redrawn, a part of it a frame, when the rider nears its edge,
// and all of them when the light or the season changes. The cart and the rotors are drawn afresh
// each frame into small maps of their own.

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
    private var redraw: (map: Int, center: SIMD2<Float>, strip: Int)?
    /// Every map is out of date: the light or the season changed.
    var stale = true
    private var light = SIMD3<Float>(0, 1, 0)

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
        viewProj = Array(repeating: matrix_identity_float4x4, count: Self.count)
        for (i, r) in reaches.enumerated() { texel[i] = 2 * r / Float(Self.size) }
    }

    private var axes: (x: SIMD3<Float>, y: SIMD3<Float>) {
        let x = simd_normalize(simd_cross(abs(light.y) < 0.99 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0), light))
        return (x, simd_cross(light, x))
    }

    private func matrix(_ center: SIMD2<Float>, _ reach: Float) -> simd_float4x4 {
        let (x, y) = axes, far = reaches.last!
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
        if light != self.light { (self.light, stale) = (light, true) }
        let (x, y) = axes, here = SIMD2(simd_dot(x, at), simd_dot(y, at))
        // The forest's own middle, halfway up the trees.
        let middle = SIMD2(simd_dot(x, SIMD3(0, 15, 0)), simd_dot(y, SIMD3(0, 15, 0)))
        func pass(_ map: Int, _ center: SIMD2<Float>, _ target: MTLTexture, part: Int = 0, of parts: Int = 1) -> Pass {
            let r = reaches[map], w = 2 * r / Float(parts)
            func planes(_ left: Float, _ width: Float) -> [SIMD4<Float>] {
                [SIMD4(x, -left), SIMD4(-x, left + width), SIMD4(y, r - center.y), SIMD4(-y, r + center.y), SIMD4(0, 0, 0, 1)]
            }
            return Pass(map: map, target: target, viewProj: matrix(center, r), whole: planes(center.x - r, 2 * r),
                        strip: planes(center.x - r + w * Float(part), w), part: part, parts: parts)
        }
        if stale {
            // The first redraw in parts costs some 20 ms more than the rest (measured, cause not
            // known), so one follows at once, while the forest is still opening.
            (stale, redraw) = (false, (0, here, 0))
            centers = reaches.indices.map { $0 == Self.count - 1 ? middle : here }
            viewProj = reaches.indices.map { matrix(centers[$0], reaches[$0]) }
            return reaches.indices.map { pass($0, centers[$0], maps[$0]) }
        }
        if redraw == nil {
            // The map the rider has gone farthest across, so the nearest one never holds up the rest.
            func across(_ map: Int) -> Float { simd_distance(here, centers[map]) / reaches[map] }
            let map = (0..<Self.count - 1).max { across($0) < across($1) }!
            if across(map) > 0.25 { redraw = (map, here, 0) }
        }
        guard let r = redraw else { return [] }
        let p = pass(r.map, r.center, spare, part: r.strip, of: Self.strips)
        if r.strip + 1 < Self.strips {
            redraw!.strip += 1
        } else {
            // Whole once this frame's pass is drawn, which comes before anything reads it.
            swap(&maps[r.map], &spare)
            centers[r.map] = r.center
            viewProj[r.map] = p.viewProj
            redraw = nil
        }
        return [p]
    }
}
