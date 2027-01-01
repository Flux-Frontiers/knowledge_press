// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The drone show over the landing field (swarmScript.ts, DroneShow.tsx): lit drones wake on the pad
// and form Gutenberg, an open book, and the Flame of Knowledge, signed with its sculptor's initials.
// Who goes where is worked out by the web's script and read from DroneCast.bin, which
// web/tests/droneCast.test.mjs writes; where each drone is at a time is worked out here.
// Local to the pad: y up from the ground, and +x toward the road.

import Foundation
import simd

struct DroneShow {
    /// Seconds into the show at which each part begins.
    enum Cue {
        static let wake: Float = 0.5, lift: Float = 3.5, muster: Float = 12, stand: Float = 20, gather: Float = 28, read: Float = 36
        static let ignite: Float = 48.5, kindle: Float = 50.5, burn: Float = 58.5, sign: Float = 62, fall: Float = 74.5, unsign: Float = 82.5, end: Float = 85.5
    }

    /// The degrees of the web's camera, which the show is framed for.
    static let fov: Float = 58

    private enum Part: Int { case cover, edge, print }

    /// One drone's places and parts in the formations.
    private struct Drone {
        let home, cloud, body: SIMD3<Float>
        /// How brightly the statue is lit here, and how far this is from the type he holds up.
        let shade, off: Float
        let part: Part, sheet: Int
        let side, out, down: Float
        let flame, sign: SIMD3<Float>
        /// Which of the initials it is in; nil for one in the flame.
        let letter: Float?
        /// A steady 0 to 1 for each salt.
        let chance: [Float]
    }

    /// Must match Shaders.metal Drone.
    struct Light {
        var at = SIMD4<Float>.zero, was = SIMD4<Float>.zero, color = SIMD4<Float>.zero
    }

    private let drones: [Drone]
    var count: Int { drones.count }

    /// swarmScript.ts CAST_WIDTH.
    private static let width = 23

    init() throws {
        guard let url = Bundle.module.url(forResource: "DroneCast", withExtension: "bin") else { throw ExportError(description: "no DroneCast.bin") }
        let v = try Data(contentsOf: url).withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        drones = stride(from: 0, to: v.count, by: Self.width).enumerated().map { i, k in
            func at(_ j: Int) -> SIMD3<Float> { SIMD3(v[k + j], v[k + j + 1], v[k + j + 2]) }
            return Drone(home: at(0), cloud: at(3), body: at(6), shade: v[k + 9], off: v[k + 10], part: Part(rawValue: Int(v[k + 11]))!,
                         sheet: Int(v[k + 12]), side: v[k + 13], out: v[k + 14], down: v[k + 15], flame: at(16), sign: at(19),
                         letter: v[k + 22] < 0 ? nil : v[k + 22], chance: (0..<16).map { Self.chance(i, $0) })
        }
    }

    /// In doubles, as the web's: a float's sine has too few digits left after the product.
    private static func chance(_ i: Int, _ salt: Int) -> Float {
        let v = sin(Double(i) * 127.1 + Double(salt) * 311.7) * 43758.5453
        return Float(v - v.rounded(.down))
    }

    private static let statue = (tall: Float(45), foot: Float(23), type: Float(0.9))
    private static let flame = (tall: Float(36), foot: Float(33))
    private static let book = (wide: Float(17), tall: Float(25), middle: Float(46), lean: Float(0.12))
    private static let leaves = 3, padR: Float = 7.5, padTop: Float = 0.35

    /// Linear colors.
    private static let jade = SIMD3<Float>(0.03, 0.6, 0.27), red = SIMD3<Float>(0.9, 0.022, 0.002), orange = SIMD3<Float>(1, 0.13, 0.004)
    private static let yellow = SIMD3<Float>(1, 0.46, 0.02), hot = SIMD3<Float>(1, 0.74, 0.22), blue = SIMD3<Float>(0.03, 0.12, 1)
    private static let print = SIMD3<Float>(0.85, 0.4, 0.13), bronze = SIMD3<Float>(0.7, 0.13, 0.015), gilt = SIMD3<Float>(1, 0.5, 0.07)
    private static let leather = SIMD3<Float>(0.75, 0.03, 0.02), ink = SIMD3<Float>(1, 0.42, 0.06), ember = SIMD3<Float>(0.8, 0.05, 0.004)

    private static func clamp(_ v: Float) -> Float { min(1, max(0, v)) }
    /// Eased from rest to rest.
    private static func ease(_ u: Float) -> Float { let v = clamp(u); return v * v * v * (v * (v * 6 - 15) + 10) }
    private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ u: Float) -> SIMD3<Float> { a + (b - a) * u }
    private static func turned(_ p: SIMD3<Float>, _ a: Float) -> SIMD3<Float> {
        SIMD3(p.x * cosf(a) + p.z * sinf(a), p.y, p.z * cosf(a) - p.x * sinf(a))
    }

    /// How far a leaf (1 to `leaves`) has turned, 0 to 1.
    private static func turnedBy(_ leaf: Int, _ t: Float) -> Float { clamp((t - Cue.read - Float(leaf - 1) * 3.5) / 4.2) }

    /// How bright a sheet's print is: off while another leaf lies over it.
    private static func shown(_ sheet: Int, _ t: Float) -> Float {
        let uncovered = sheet >= 2 ? clamp(turnedBy(sheet - 1, t) * 6 - 0.6) : 1
        let covered = sheet < leaves ? clamp(turnedBy(sheet + 1, t) * 8 - 7) : 0
        return uncovered * (1 - covered)
    }

    /// The camera's bearing about the pad, radians.
    private static func bearing(_ t: Float, _ still: Bool = false) -> Float {
        still ? bearing(Cue.stand) : -0.95 * ease((t - Cue.lift) / 13) - 0.006 * max(0, t - Cue.lift)
    }

    /// Where the camera watches from, and what it looks at.
    ///
    /// :param still: With Reduce Motion on, it holds still, back where the pad and every formation are in view.
    static func shot(_ t: Float, still: Bool = false) -> (cam: SIMD3<Float>, look: SIMD3<Float>) {
        if still {
            let a = bearing(t, true)
            return (SIMD3(70 * cosf(a), 25.2, 70 * sinf(a)), SIMD3(0, 32, 0))
        }
        // It rises faster than it backs away, to clear world literature's nearest crown.
        let up = ease((t - Cue.lift - 0.5) / 7)
        let back = ease((t - Cue.lift - 0.5) / 9), near = ease((t - Cue.gather) / 8) * (1 - ease((t - Cue.kindle) / 8))
        let a = bearing(t), r = 15 + 49 * back - 16 * near
        return (SIMD3(r * cosf(a), 3.2 + 22 * up + 5 * near, r * sinf(a)), SIMD3(0, 0.6 + 43 * back - 12 * ease((t - Cue.fall) / 7), 0))
    }

    private static func inCloud(_ d: Drone, _ t: Float) -> SIMD3<Float> {
        let a = d.chance[4] * 6.28
        return turned(d.cloud, 0.16 * t) + SIMD3(0.9 * sinf(t * 0.7 + a), 1.1 * sinf(t * 0.55 + a * 2), 0.9 * cosf(t * 0.6 + a))
    }

    private static func inStatue(_ d: Drone, _ t: Float, _ still: Bool) -> SIMD3<Float> {
        turned(d.body * statue.tall + SIMD3(0, statue.foot, 0), 0.16 * sinf((t - Cue.stand) * 0.5) - bearing(t, still))
    }

    /// The book hangs facing the camera, rocking a little.
    private static func inBook(_ d: Drone, _ t: Float, _ still: Bool) -> SIMD3<Float> {
        // The outer edge leads, so a leaf bends as it goes over.
        let lead: Float = 0.13, p = (1...leaves).contains(d.sheet) ? turnedBy(d.sheet, t) : 0
        let u = clamp(p * (1 + lead) - lead * (1 - d.out)), a = .pi * u * u * (3 - 2 * u)
        // An open page swells near the spine and lies flat at its edge; the cover is flat, behind.
        let swell = d.part == .cover ? -0.9
            : 2.8 * sinf(.pi * powf(min(1, d.out), 0.55)) + (d.sheet > 0 ? 0.12 * Float(leaves - d.sheet) * cosf(a) : 0)
        let across = d.side * d.out * book.wide * cosf(a), up = (0.5 - d.down) * book.tall
        let toward = swell * cosf(a) * cosf(a) + d.out * book.wide * sinf(a), c = cosf(book.lean), s = sinf(book.lean)
        let hung = turned(SIMD3(toward * c - up * s, up * c + toward * s, -across), 0.1 * sinf((t - Cue.read) * 0.45) - bearing(t, still))
        return hung + SIMD3(0, book.middle + 0.5 * sinf(t * 0.8), 0)
    }

    /// In the flame, which turns slowly and sways more toward the tip, or in the initials.
    private static func inFlame(_ d: Drone, _ t: Float, _ still: Bool) -> SIMD3<Float> {
        if d.letter != nil { return turned(d.sign, -bearing(t, still)) }
        let p = turned(d.flame, 0.3 * sinf((t - Cue.burn) * 0.4) - bearing(t, still)), h = p.y, sway = 1.3 * h * h
        return p * flame.tall + SIMD3(sway * sinf(t * 1.3 - h * 3.5), flame.foot, sway * sinf(t * 1.7 - h * 4 + 1))
    }

    /// Where a drone is, and its linear color, black when dark, at a time into the show.
    ///
    /// :param still: The formations face the camera that holds still.
    func light(_ i: Int, at t: Float, still: Bool = false) -> (at: SIMD3<Float>, color: SIMD3<Float>) {
        typealias S = DroneShow
        let d = drones[i], r = d.chance, out = hypotf(d.home.x, d.home.z) / S.padR, h = d.flame.y
        // The middle of the pad goes up first, the book comes out of the type first, and the flame is lit from its foot.
        let up = S.ease((t - Cue.lift - 2.6 * out - 0.5 * r[5]) / 6)
        let stood = S.ease((t - Cue.muster - 1.8 * d.body.y - 0.6 * r[15]) / 4.6)
        let bound = S.ease((t - Cue.gather - 1.9 * d.off - 0.6 * r[12]) / 4.6)
        let over = S.ease((t - Cue.kindle - 3.2 * h - 0.6 * r[6]) / 4.2)
        let fallen = d.letter != nil ? 0 : max(0, t - Cue.fall - 2.8 * (1 - h) - 0.8 * r[7])

        var p = d.home
        // Straight up off the pad, and out as it climbs.
        if up > 0 { p += (S.inCloud(d, t) - p) * SIMD3(up * up, up, up * up) }
        // They sweep round on the way in.
        func cross(to: SIMD3<Float>, _ u: Float) { p = S.turned(S.mix(p, to, u), 0.9 * sinf(.pi * u) * (1 - u)) }
        if stood > 0 { cross(to: S.inStatue(d, t, still), stood) }
        if bound > 0 { cross(to: S.inBook(d, t, still), bound) }
        if over > 0 { cross(to: S.inFlame(d, t, still), over) }
        if fallen > 0 {
            let a = r[8] * 6.28, drop = 5 * (fallen - 1 + expf(-fallen)), drift = 1.2 * fallen * fallen / (1 + fallen)
            p = SIMD3(p.x + drift * cosf(a), max(S.padTop, p.y - drop), p.z + drift * sinf(a))
        }

        // Lit in a ring that runs out from the middle, with a flash as each comes on.
        let lit = t - Cue.wake - 1.8 * out
        var level = lit > 0 ? 0.45 + 0.4 * up + 0.1 * sinf(t * 2 + r[9] * 6.28) + expf(-4 * lit) : 0
        var color = S.jade
        if stood > 0 {
            // Light runs down through him from the type, and the type flares as the book comes out of it.
            let since = t - Cue.stand - 0.5, wave = since > 0 ? expf(-powf(fmodf(since * 0.42, 1.35) - d.off, 2) / 0.005) : 0
            let inType = d.body.y > S.statue.type, flare = expf(-powf((t - Cue.gather) / 0.9, 2))
            color = S.mix(S.jade, inType ? S.hot : S.mix(S.bronze, S.gilt, S.clamp(d.shade * 1.25 - 0.2 + wave)), stood)
            level += ((inType ? 0.7 + 0.8 * flare : 0.1 + 0.7 * d.shade + 0.4 * wave) - level) * stood
        }
        if bound > 0 {
            // The print goes off under a leaf, and a leaf's own edge while it lies on the page.
            let own = d.part == .edge && d.sheet > 0
            color = S.mix(color, d.part == .cover ? S.leather : d.part == .edge ? S.yellow : S.print, bound)
            let bright = d.part == .print ? 0.8 * S.shown(d.sheet, t) : own ? min(1, 5 * sinf(.pi * S.turnedBy(d.sheet, t))) : 0.85
            level += (bright - level) * bound
        }
        // It catches at the spine, and the fire runs out across the pages.
        let caught = S.clamp((t - Cue.ignite - 2.4 * d.out - 0.4 * r[13]) / 0.7)
        if caught > 0 {
            let lick = 0.5 + 0.5 * sinf(t * 7 + d.out * 5 + d.down * 9)
            color = S.mix(color, lick < 0.5 ? S.mix(S.red, S.orange, lick * 2) : S.mix(S.orange, S.yellow, lick * 2 - 1), caught)
            level += (0.6 + 0.6 * lick - level) * caught
        }
        if over > 0, let letter = d.letter {
            // Dark under the flame until its letter is written; the initials outlast the flame.
            let written = S.clamp((t - Cue.sign - 0.5 * letter - 0.3 * r[14]) / 0.5) * (1 - S.ease((t - Cue.unsign) / 2.2))
            color = S.mix(color, S.ink, over)
            level += (0.95 * written - level) * over
        } else if over > 0 {
            // Hottest low down round its heart, red at the edges and the tip, blue at the
            // foot, with tongues of light running up it.
            let tongue = powf(0.5 + 0.5 * sinf(t * 3.1 - h * 9 + 2 * sinf(d.flame.z * 14 + t * 0.6)), 3)
            let heat = 3 * S.clamp(0.95 - 0.85 * h - 2.1 * abs(d.flame.z) + 0.4 * tongue)
            let burning = heat < 1 ? S.mix(S.red, S.orange, heat) : heat < 2 ? S.mix(S.orange, S.yellow, heat - 1) : S.mix(S.yellow, S.hot, heat - 2)
            color = S.mix(color, S.mix(S.blue, burning, S.clamp((h - 0.015) / 0.075)), over)
            level += (0.55 + 0.75 * tongue - level) * over
        }
        if fallen > 0 {
            color = S.mix(color, S.ember, S.clamp(fallen / 2))
            level *= S.clamp(1 - fallen / 4.5) * (0.7 + 0.3 * sinf(t * 13 + r[10] * 6.28))
        }
        return (p, color * level)
    }
}
