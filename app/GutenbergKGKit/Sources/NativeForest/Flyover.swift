// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The Cyberwing's flights over the forest, ported from web/src/game/flyoverScript.ts: at most one
// in each SLOT seconds, a straight crossing high enough to clear what it passes over, or one in four
// a landing on the landing field that leaves a crate of books, all a function of time alone, so the
// web forest, this one and a filmed shot fly the same ones.

import simd

/// The landing field's pad and where the crate goes (flyoverScript.ts FlyoverPad).
struct FlyoverPad {
    let x: Float, z: Float
    /// The pad's top.
    let top: Float
    /// The crate's center, at the foot of the pad's ramp, and its turn about y.
    let crate: SIMD3<Float>
    let crateYaw: Float
}

/// What the flights must clear, as the export measured the forest (export_exhibits.mjs).
struct FlyoverWorld {
    /// Meters from the hub to the farthest tree.
    let radius: Float
    /// The corpus redwood's top, at the hub.
    let redwoodTop: Float
    /// The tallest book tree's top.
    let treeTop: Float
    /// Where it may land; nil while an event has the landing field.
    var pad: FlyoverPad?
    /// Where the mooring mast stands, at the forest's edge (MooringField.tsx).
    var mast: FlyoverMast?
}

/// The mooring mast and where the airship's crate goes (flyoverScript.ts FlyoverMast).
struct FlyoverMast {
    let x: Float, z: Float
    /// Its step's top, where it stands, and its tip, where the airship's nose moors.
    let base: Float, top: Float
    let crate: SIMD3<Float>
    let crateYaw: Float
}

enum Flyover {
    static let slot: Float = 180
    static let duration: Float = 26
    static let length: Float = 25
    static let halfSpan: Float = 0.4 * length
    static let halfHeight: Float = 0.123 * length
    static let odds = 0.6
    static let landingOdds = 0.25
    /// A landing's legs, seconds: in, down, on the pad, up and turn, out.
    static let approach: Float = 18, descend: Float = 7, dwell: Float = 10, lift: Float = 6, depart: Float = 16
    static let landing = approach + descend + dwell + lift + depart
    /// The crate shows from 2 s after the touchdown to this long after it, growing and shrinking in 2 s.
    static let crateStays = dwell + lift + depart + 20

    struct Flight {
        let start: Float
        let duration: Float
        /// A pass's ends; a landing's far points in and out, at cruise height.
        let from: SIMD3<Float>
        let to: SIMD3<Float>
        /// Radians about y that turn the nose, modeled along +x, onto the way in.
        let yaw: Float
        /// A landing's: its center at rest on the pad, its hover height, its turn for the way out.
        var landing: (at: SIMD3<Float>, hover: Float, outYaw: Float)?
    }

    /// A number in [0, 1) from a slot and a salt: flyoverScript.ts unit, bit for bit.
    static func unit(_ slot: Int, _ salt: Int) -> Double {
        var h = (UInt32(truncatingIfNeeded: slot) &* 0x27d4eb2d) ^ (UInt32(truncatingIfNeeded: salt + 1) &* 0x9e3779b1)
        h = (h ^ (h >> 16)) &* 0x85ebca6b
        h = (h ^ (h >> 13)) &* 0xc2b2ae35
        h ^= h >> 16
        return Double(h) / 4294967296
    }

    private static func lands(in slot: Int, _ w: FlyoverWorld) -> Bool {
        w.pad != nil && slot >= 1 && unit(slot, 0) < odds && unit(slot, 5) < landingOdds
    }

    /// The flight in a slot, or nil when it is empty. The first slot always is, and so is one after a landing.
    static func flight(in slot: Int, _ w: FlyoverWorld) -> Flight? {
        guard slot >= 1, unit(slot, 0) < odds, !lands(in: slot - 1, w) else { return nil }
        let half = w.radius + 300
        if lands(in: slot, w), let pad = w.pad {
            // In and out within 57 degrees of straight out from the hub, clear of the redwood.
            let out = atan2(Double(pad.z), Double(pad.x))
            let bIn = out + unit(slot, 6) * 2 - 1, bOut = out + unit(slot, 7) * 2 - 1
            let y = max(w.treeTop + 20, 50 + Float(unit(slot, 3)) * 30)
            let p = SIMD3(pad.x, y, pad.z)
            return Flight(start: Float(slot) * Self.slot + Float(unit(slot, 4)) * (2 * Self.slot - landing), duration: landing,
                          from: p + SIMD3(Float(cos(bIn)), 0, Float(sin(bIn))) * half,
                          to: p + SIMD3(Float(cos(bOut)), 0, Float(sin(bOut))) * half,
                          yaw: Float(-(bIn + .pi)),
                          landing: (SIMD3(pad.x, pad.top + halfHeight, pad.z), w.treeTop + 8, Float(-bOut)))
        }
        let heading = unit(slot, 1) * .pi * 2
        let dx = Float(cos(heading)), dz = Float(sin(heading))
        let offset = Float(unit(slot, 2) * 2 - 1) * w.radius * 0.7
        let need = (abs(offset) < halfSpan + 40 ? w.redwoodTop : w.treeTop) + 20
        let y = max(need, 50 + Float(unit(slot, 3)) * 30)
        let mx = -dz * offset, mz = dx * offset
        return Flight(start: Float(slot) * Self.slot + Float(unit(slot, 4)) * (Self.slot - duration), duration: duration,
                      from: SIMD3(mx - dx * half, y, mz - dz * half), to: SIMD3(mx + dx * half, y, mz + dz * half),
                      yaw: Float(-heading))
    }

    /// The flight under way at t: one that started in its slot or, a landing, the slot before.
    static func flight(at t: Float, _ w: FlyoverWorld) -> Flight? {
        guard t >= 0 else { return nil }
        let k = Int((t / slot).rounded(.down))
        for s in [k, k - 1] {
            if let f = flight(in: s, w), t >= f.start, t <= f.start + f.duration { return f }
        }
        return nil
    }

    private static func smooth(_ s: Float) -> Float { s * s * (3 - 2 * s) }

    /// The craft's place and turn at time t, or nil when none is in the sky.
    static func pose(_ t: Float, _ w: FlyoverWorld) -> (pos: SIMD3<Float>, yaw: Float)? {
        guard let f = flight(at: t, w) else { return nil }
        let u = t - f.start
        guard let l = f.landing else { return (f.from + (f.to - f.from) * (u / f.duration), f.yaw) }
        let cruise = f.from.y
        func at(_ y: Float) -> SIMD3<Float> { SIMD3(l.at.x, y, l.at.z) }
        if u < approach {
            let s = u / approach, k = (1 - s) * (1 - s)
            var p = l.at + (f.from - l.at) * k
            p.y = cruise + (l.hover - cruise) * smooth(s)
            return (p, f.yaw)
        }
        var v = u - approach
        if v < descend { return (at(l.hover + (l.at.y - l.hover) * smooth(v / descend)), f.yaw) }
        v -= descend
        if v < dwell { return (l.at, f.yaw) }
        v -= dwell
        if v < lift {
            let s = smooth(v / lift), turn = atan2(sin(l.outYaw - f.yaw), cos(l.outYaw - f.yaw))
            return (at(l.at.y + (l.hover - l.at.y) * s), f.yaw + turn * s)
        }
        let s = min(1, (v - lift) / depart)
        var p = l.at + (f.to - l.at) * (s * s)
        p.y = l.hover + (cruise - l.hover) * smooth(s)
        return (p, l.outYaw)
    }

    /// The crate a landing leaves at the ramp's foot at time t, its size from 0 to 1, and the flight
    /// (slot) that left it; nil when there is none.
    static func crate(_ t: Float, _ w: FlyoverWorld) -> (pos: SIMD3<Float>, yaw: Float, grow: Float, flight: Int)? {
        guard let pad = w.pad, t >= 0 else { return nil }
        let k = Int((t / slot).rounded(.down))
        for s in [k, k - 1, k - 2] {
            guard let f = flight(in: s, w), f.landing != nil else { continue }
            let u = t - f.start - approach - descend - 2, left = crateStays - 2 - u
            if u >= 0, left >= 0 { return (pad.crate, pad.crateYaw, min(1, u / 2, left / 2), s) }
        }
        return nil
    }

    /// The engines' power on the pad, of full; meters at which their sound is half what it is close
    /// by; and the speed of sound, m/s.
    static let idle: Float = 0.3, heardAt: Float = 30, soundSpeed: Float = 343

    /// The engines' power at t, 0 to 1: full in the air, spooling down to idle as a landing comes
    /// down on the pad and up again as it lifts; nil when no craft is in the sky (flyoverScript.ts engineAt).
    static func engine(_ t: Float, _ w: FlyoverWorld) -> Float? {
        guard let f = flight(at: t, w) else { return nil }
        guard f.landing != nil else { return 1 }
        var v = t - f.start - approach
        if v < 0 { return 1 }
        if v < descend { return 1 - (1 - idle) * smooth(v / descend) }
        v -= descend
        if v < dwell { return idle }
        v -= dwell
        return v < lift ? idle + (1 - idle) * smooth(v / lift) : 1
    }

    /// The craft as heard from `ear` at t: loudness 0 to 1 before the forest's volume, the rate to
    /// play its loop at (the spool times the Doppler shift), and a low-pass cutoff in Hz; nil when
    /// none is in the sky (flyoverScript.ts flyoverSound). The ear is held still across the
    /// Doppler's two samples, so a jump of the camera cannot chirp.
    static func sound(_ t: Float, _ w: FlyoverWorld, ear: SIMD3<Float>) -> (level: Float, rate: Float, cutoff: Float)? {
        guard let p = pose(t, w), let power = engine(t, w) else { return nil }
        let h: Float = 0.05, d = simd_distance(p.pos, ear)
        let a = pose(t - h, w).map { simd_distance($0.pos, ear) }, b = pose(t + h, w).map { simd_distance($0.pos, ear) }
        let receding: Float = if let a, let b { (b - a) / (2 * h) } else if let b { (b - d) / h } else if let a { (d - a) / h } else { 0 }
        let near = heardAt / (heardAt + d)
        return ((0.25 + 0.75 * power) * near, soundSpeed / (soundSpeed + receding) * (0.6 + 0.4 * power),
                (500 + 7500 * near) * (0.5 + 0.5 * power))
    }

    enum Cue { case touchdown, crate }

    /// A landing's moment that sounds between two readings of the clock, and where: the touchdown on
    /// the pad, or the crate set down. Only a small step crosses one, so a clock started or set
    /// mid-landing stays quiet (flyoverScript.ts flyoverCue).
    static func cue(from t0: Float, to t1: Float, _ w: FlyoverWorld) -> (kind: Cue, at: SIMD3<Float>)? {
        guard let pad = w.pad, t1 > t0, t1 - t0 <= 0.5 else { return nil }
        let k = Int((t1 / slot).rounded(.down))
        for s in [k, k - 1] {
            guard let f = flight(in: s, w), f.landing != nil else { continue }
            let down = f.start + approach + descend
            if t0 < down, down <= t1 { return (.touchdown, SIMD3(pad.x, pad.top, pad.z)) }
            if t0 < down + 2, down + 2 <= t1 { return (.crate, pad.crate) }
        }
        return nil
    }

    /// A frame placed at pos, turned about y (three.js rotation.y), and scaled.
    static func frame(_ pos: SIMD3<Float>, _ yaw: Float, _ scale: Float = 1) -> simd_float4x4 {
        var m = simd_float4x4(simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0)))
        m.columns.0 *= scale; m.columns.1 *= scale; m.columns.2 *= scale
        m.columns.3 = SIMD4(pos, 1)
        return m
    }

    /// The craft's frame at time t, or nil when none is in the sky.
    static func matrix(_ t: Float, _ w: FlyoverWorld) -> simd_float4x4? {
        pose(t, w).map { frame($0.pos, $0.yaw) }
    }
}

/// The Book Courier, ported from flyoverScript.ts: on the Cyberwing's clock it now and then crosses
/// the forest high up (`passPose`); in its event it comes in nose first to the mooring mast at the
/// forest's edge, rides there while a crate comes down, backs off, climbs and crosses the forest
/// over the hub, and comes again every `cycle` seconds from a new bearing (`pose`).
enum Airship {
    static let length: Float = 36
    static let noseLift: Float = 0.0100 * length
    /// Where it moors to the mast's tip: under the nose cone, this far back from the tip and below it.
    static let dockBack: Float = 0.8, dockDrop: Float = 0.9
    static let cycle: Float = 300
    static let first: Float = 10
    /// Its legs, seconds: in, moored, backing off, climbing and turning toward the hub, across and away.
    static let approach: Float = 60, moored: Float = 60, back: Float = 15, climb: Float = 25, across: Float = 130
    static let backOff: Float = 20
    static let crateFrom: Float = 4, crateAfter: Float = 50

    private static func smooth(_ s: Float) -> Float { s * s * (3 - 2 * s) }

    private static func arrival(_ t: Float, _ mast: FlyoverMast) -> (k: Int, u: Float, b: Double)? {
        guard t >= first else { return nil }
        let k = Int(((t - first) / cycle).rounded(.down)), u = t - first - Float(k) * cycle
        return (k, u, atan2(Double(mast.z), Double(mast.x)) + (Flyover.unit(k, 8) * 2 - 1))
    }

    /// The airship's center and turn at time t, or nil when it is away.
    static func pose(_ t: Float, _ w: FlyoverWorld) -> (pos: SIMD3<Float>, yaw: Float)? {
        guard let mast = w.mast, let a = arrival(t, mast) else { return nil }
        let far = w.radius + 300, cruise = mast.top + 20, rest = mast.top - noseLift + dockDrop
        func at(_ b: Double, _ out: Float, _ y: Float) -> (pos: SIMD3<Float>, yaw: Float) {
            let r = length / 2 - dockBack + out
            return (SIMD3(mast.x + Float(cos(b)) * r, y, mast.z + Float(sin(b)) * r), Float(-(b + .pi)))
        }
        var u = a.u
        if u < approach {
            let s = u / approach, k = (1 - s) * (1 - s)
            return at(a.b, far * k, cruise + (rest - cruise) * smooth(s))
        }
        u -= approach
        if u < Self.moored {
            let sway = 0.05 * sin(2 * Double.pi * Double(u) / 37) * sin(Double.pi * Double(u) / Double(Self.moored))
            return at(a.b + sway, 0, rest)
        }
        u -= Self.moored
        if u < back { return at(a.b, backOff * smooth(u / back), rest) }
        u -= back
        // Backed off, nose toward the forest: it climbs, turns its nose to the hub, and crosses.
        let p = at(a.b, backOff, rest), high = w.redwoodTop + passAbove
        let h = atan2(-p.pos.z, -p.pos.x), turn = atan2(sin(-h - p.yaw), cos(-h - p.yaw))
        if u < climb {
            let s = smooth(u / climb)
            return (SIMD3(p.pos.x, rest + (high - rest) * s, p.pos.z), p.yaw + turn * s)
        }
        u -= climb
        guard u < across else { return nil }
        let s = u / across, f = s * s * (2 - s), go = (simd_length(SIMD2(p.pos.x, p.pos.z)) + far) * f
        return (SIMD3(p.pos.x + cos(h) * go, high, p.pos.z + sin(h) * go), -h)
    }

    /// The crate it brings, beside the mast, its size from 0 to 1, and the visit it came on; nil when
    /// there is none.
    static func crate(_ t: Float, _ w: FlyoverWorld) -> (pos: SIMD3<Float>, yaw: Float, grow: Float, flight: Int)? {
        guard let mast = w.mast, let a = arrival(t, mast) else { return nil }
        let u = a.u - approach - crateFrom, left = moored - crateFrom + crateAfter - u
        guard u >= 0, left >= 0 else { return nil }
        return (mast.crate, mast.crateYaw, min(1, u / 2, left / 2), a.k)
    }

    /// The airship's frame at time t, or nil when it is away.
    static func matrix(_ t: Float, _ w: FlyoverWorld) -> simd_float4x4? {
        pose(t, w).map { Flyover.frame($0.pos, $0.yaw) }
    }

    static let passSlot: Float = 600, passOdds = 0.7, passTime: Float = 150, passAbove: Float = 40

    /// Its crossing in a slot outside its event, or nil when the slot is empty (flyoverScript.ts airshipPassIn).
    static func pass(in slot: Int, _ w: FlyoverWorld) -> Flyover.Flight? {
        guard slot >= 0, Flyover.unit(slot, 20) < passOdds else { return nil }
        let heading = Flyover.unit(slot, 22) * .pi * 2, dx = Float(cos(heading)), dz = Float(sin(heading))
        let offset = Float(Flyover.unit(slot, 23) * 2 - 1) * w.radius * 0.6, half = w.radius + 300
        let y = w.redwoodTop + passAbove, mx = -dz * offset, mz = dx * offset
        return Flyover.Flight(start: Float(slot) * passSlot + 30 + Float(Flyover.unit(slot, 21)) * (passSlot - passTime - 30), duration: passTime,
                              from: SIMD3(mx - dx * half, y, mz - dz * half), to: SIMD3(mx + dx * half, y, mz + dz * half), yaw: Float(-heading))
    }

    /// Where it is on a crossing at time t, outside its event, or nil when it is not in the sky.
    static func passPose(_ t: Float, _ w: FlyoverWorld) -> (pos: SIMD3<Float>, yaw: Float)? {
        guard t >= 0, let f = pass(in: Int((t / passSlot).rounded(.down)), w), t >= f.start, t <= f.start + f.duration else { return nil }
        return (f.from + (f.to - f.from) * ((t - f.start) / f.duration), f.yaw)
    }
}
