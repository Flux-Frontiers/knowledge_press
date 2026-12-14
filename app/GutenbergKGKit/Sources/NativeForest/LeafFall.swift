// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The broadleaves' fall (seasons.ts leafFallProgress, fallDensity): from the full canopy at the
// September equinox to winter's bare wood at the December solstice, so winter comes without a jump.
// What falls lies on the ground as the groves' litter.

enum LeafFall {
    /// Winter's density (seasons.ts): where the fall ends.
    static let bare: Float = 0.05

    /// How far through its fall the forest is, 0 at the autumn equinox to nearly 1 the day before the
    /// solstice, in whole degrees of the sun's longitude, so about a step a day; nil out of autumn.
    ///
    /// :param lon: The sun's longitude, degrees.
    /// :param south: South of the equator, where the seasons run half a year on.
    static func progress(lon: Double, south: Bool) -> Float? {
        var l = (lon + (south ? 180 : 0)).truncatingRemainder(dividingBy: 360)
        if l < 0 { l += 360 }
        guard l >= 180, l < 270 else { return nil }
        return Float((l - 180).rounded(.down) / 90)
    }

    /// The broadleaf share an autumn shows: the fall's on the day, bare a day or two past the
    /// solstice (a long visit, a pinned time), else the season's own (an autumn picked out of autumn).
    static func autumnDensity(lon: Double, south: Bool, baked: Float) -> Float {
        if let p = progress(lon: lon, south: south) { return density(p) }
        var l = (lon + (south ? 180 : 0)).truncatingRemainder(dividingBy: 360)
        if l < 0 { l += 360 }
        return l >= 270 && l < 272 ? bare : baked
    }

    /// The share of the broadleaf leaves still up: slow at first, fastest in early November.
    static func density(_ p: Float) -> Float { 1 - (1 - bare) * p * p * (3 - 2 * p) }

    /// The share of the fallen leaves still on the ground: all of them until the last three weeks of
    /// autumn, then fewer each day, none at the solstice.
    static func lying(_ p: Float) -> Float { min(max((1 - p) / 0.25, 0), 1) }

    /// The share of the fall that lies on the ground at this density, 0 to 1.
    static func fallen(_ density: Float) -> Float { min(max((1 - density) / (1 - bare), 0), 1) }
}
