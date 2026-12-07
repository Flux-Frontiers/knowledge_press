// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// How open the sky is all through the forest, without rays: a grid of cells over it, each holding
// the sky it sees as a share and a direction (the first two bands of spherical harmonics). The
// forest is drawn as seen from many directions of the sky, one depth map at a time, and each cell
// adds the directions it can see. It changes only with the season.

import Metal
import simd

struct SkyCellParams {
    var viewProj: simd_float4x4
    /// The direction, and its share of the sky.
    var dir: SIMD4<Float>
    /// The grid's low corner, and the width of a cell, meters.
    var grid: SIMD4<Float>
    /// Where in each cell to look from, 0 to 1; w the depth bias.
    var jitter: SIMD4<Float>
}

final class SkyGrid {
    static let directions = 64, mapSize = 2048
    static let cell: Float = 1.5, height: Float = 66
    /// Directions drawn a frame when the season changes, and the first time, while there is none to show.
    static let perFrame = 2, perFirstFrame = 8
    /// The farthest tier's few big leaves overlap less than the many small ones they stand for and
    /// hide more sky; at this size they hide what tiers 2 and 3 do (nine species compared).
    static let leafSize: Float = 0.75

    /// The finished grid, x, height and z; nil before the first.
    private(set) var volume: MTLTexture?
    /// The grid's low corner, and the width of a cell.
    let grid: SIMD4<Float>
    let size: SIMD3<Float>
    private let device: MTLDevice
    private let map: MTLTexture
    private let radius: Float
    private var next: (volume: MTLTexture, done: Int)?
    /// The season changed.
    var stale = true
    /// The forest changed while a grid was being made: another follows it.
    private var again = false

    init(device: MTLDevice, worldRadius: Float) {
        self.device = device
        // Crowns reach past the last trunk.
        radius = worldRadius + 15
        let across = ceilf(2 * radius / Self.cell)
        size = SIMD3(across, Self.height / Self.cell, across)
        grid = SIMD4(-across * Self.cell / 2, 0, -across * Self.cell / 2, Self.cell)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth16Unorm, width: Self.mapSize, height: Self.mapSize, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .private
        map = device.makeTexture(descriptor: d)!
    }

    /// One direction of the sky: what to draw, then what to add to which grid.
    struct Step {
        let pass: ShadowMaps.Pass
        let cells: SkyCellParams
        let volume: MTLTexture
        /// Replaces what the grid holds.
        let first: Bool
    }

    /// The forest changed a little, as it does each year of the timeline. Never starts a grid over,
    /// so one is finished however often this comes.
    func refresh() { if next == nil { stale = true } else { again = true } }

    /// The directions to do this frame.
    func steps() -> [Step] {
        if stale {
            stale = false
            let d = MTLTextureDescriptor()
            d.textureType = .type3D
            d.pixelFormat = .rgba16Float
            (d.width, d.height, d.depth) = (Int(size.x), Int(size.y), Int(size.z))
            d.usage = [.shaderRead, .shaderWrite]
            d.storageMode = .private
            next = (device.makeTexture(descriptor: d)!, 0)
        }
        guard let n = next else { return [] }
        let end = min(n.done + (volume == nil ? Self.perFirstFrame : Self.perFrame), Self.directions)
        let steps = (n.done..<end).map { step($0, n.volume) }
        next!.done = end
        // Whole once this frame's steps are drawn, which comes before anything reads it.
        if end == Self.directions { (volume, next, stale, again) = (n.volume, nil, again, false) }
        return steps
    }

    private func step(_ i: Int, _ volume: MTLTexture) -> Step {
        // Even over the upper half of the sky.
        let up = (Float(i) + 0.5) / Float(Self.directions), turn = Float(i) * 2.39996323, flat = sqrtf(1 - up * up)
        let dir = SIMD3(flat * cosf(turn), up, flat * sinf(turn))
        let x = simd_normalize(simd_cross(SIMD3(0, 1, 0), dir)), y = simd_cross(dir, x)
        // The forest is a low drum: seen from low in the sky it is wide and not tall.
        let middle = SIMD3<Float>(0, Self.height / 2, 0), tall = radius * up + Self.height / 2 * flat
        let deep = radius * flat + Self.height / 2 * up
        let cy = simd_dot(y, middle), cz = simd_dot(dir, middle)
        let vp = simd_float4x4(rows: [SIMD4(x / radius, 0), SIMD4(y / tall, -cy / tall), SIMD4(-dir / (2 * deep), 0.5 + cz / (2 * deep)), SIMD4(0, 0, 0, 1)])
        let planes = [SIMD4(x, radius), SIMD4(-x, radius), SIMD4(y, tall - cy), SIMD4(-y, tall + cy), SIMD4(0, 0, 0, 1)]
        let spot = simd_fract(SIMD3<Float>(0.8191725, 0.6710436, 0.5497005) * Float(i) + 0.5)
        return Step(pass: ShadowMaps.Pass(map: ShadowMaps.count - 1, target: map, viewProj: vp, whole: planes, strip: planes, part: 0, parts: 1, leafSize: Self.leafSize),
                    cells: SkyCellParams(viewProj: vp, dir: SIMD4(dir, 0.5 / Float(Self.directions)), grid: grid,
                                         jitter: SIMD4(spot, 0.3 / (2 * deep))),
                    volume: volume, first: i == 0)
    }
}
