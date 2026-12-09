// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The New Year's sign on the corpus redwood (newYearDrop.ts, YearSign.tsx): the year down the bare
// trunk, and a sunburst that comes down from the top, a notch a second, and lights it at midnight.
// Up from 6 PM on New Year's Eve through New Year's Day. Art Techno (~/repos/art_techno,
// docs/STYLE.md): the sun is a processor, lines run at 0, 45 and 90 degrees, and every one ends in
// a pad.

import Foundation
import Metal
import simd

enum YearSign {
    /// Each digit's strokes, on a grid 4 wide and 6 tall, from the bottom left.
    static let digits: [[[SIMD2<Float>]]] = strokes.map { $0.map { line in stride(from: 0, to: line.count, by: 2).map { SIMD2(Float(line[$0]), Float(line[$0 + 1])) } } }
    /// x then y, point after point.
    private static let strokes: [[[Int]]] = [
        [[1, 0, 3, 0, 4, 1, 4, 5, 3, 6, 1, 6, 0, 5, 0, 1, 1, 0]],
        [[1, 5, 2, 6, 2, 0], [1, 0, 3, 0]],
        [[0, 5, 1, 6, 3, 6, 4, 5, 4, 4, 0, 0, 4, 0]],
        [[0, 6, 4, 6, 2, 4, 3, 4, 4, 3, 4, 1, 3, 0, 1, 0, 0, 1]],
        [[3, 0, 3, 6, 0, 3, 0, 2, 4, 2]],
        [[4, 6, 0, 6, 0, 4, 3, 4, 4, 3, 4, 1, 3, 0, 1, 0, 0, 1]],
        [[4, 6, 3, 6, 0, 3, 0, 1, 1, 0, 3, 0, 4, 1, 4, 2, 3, 3, 0, 3]],
        [[0, 6, 4, 6, 4, 5, 2, 3, 2, 0]],
        [[1, 3, 0, 4, 0, 5, 1, 6, 3, 6, 4, 5, 4, 4, 3, 3, 1, 3, 0, 2, 0, 1, 1, 0, 3, 0, 4, 1, 4, 2, 3, 3]],
        [[0, 0, 1, 0, 4, 3, 4, 5, 3, 6, 1, 6, 0, 5, 0, 4, 1, 3, 4, 3]],
    ]

    /// The year on the sign, or nil when it is down: the coming one on New Year's Eve from 6 PM, then
    /// the new one for its first day.
    static func year(_ now: Date, calendar: Calendar = .current) -> Int? {
        let c = calendar.dateComponents([.year, .month, .day, .hour], from: now)
        if c.month == 12, c.day == 31, c.hour! >= 18 { return c.year! + 1 }
        return c.month == 1 && c.day == 1 ? c.year : nil
    }

    /// The redwood's holiday lights, and the sunburst at its top, are up: December 25 through January 2.
    static func lightsUp(_ now: Date, calendar: Calendar = .current) -> Bool {
        let c = calendar.dateComponents([.month, .day], from: now)
        return c.month == 12 && c.day! >= 25 || c.month == 1 && c.day! <= 2
    }

    /// How bright a holiday light is, 0 to 1: they dim for the drop, then come back from the lowest up,
    /// with the view, and the top one sets off the great shell.
    ///
    /// :param up: The light's height among them, 0 to 1.
    static func bulb(_ t: Float, up: Float) -> Float {
        let from = Float(NewYear.lit) + 1.2
        return max(1 - 0.9 * min(1, t), simd_clamp((t - from - up * (Float(NewYear.shell) - from - 0.2)) / 0.2, 0, 1))
    }

    /// The lighting of the redwood, on December 25, when it stays dark until a reader has seen it lit: the
    /// lights run up the tree, then the sunburst comes on.
    enum Lighting {
        static let from: Float = 2.5, to: Float = 10, star: Float = 10.5, end: Float = 14
        /// Every battery fires, once the view is back down.
        static let salute: Double = 15
        /// The shells burst, and light the book trees, from the forest's edge in.
        static let forest: Float = 15.9

        static func isDay(_ now: Date, calendar: Calendar = .current) -> Bool {
            let c = calendar.dateComponents([.month, .day], from: now)
            return c.month == 12 && c.day == 25
        }

        /// How far into it the redwood is, in seconds: not begun on its day until one is played, and over on any other.
        static func time(_ now: Date, played: Double?, calendar: Calendar = .current) -> Float {
            played.map { Float($0) } ?? (isDay(now, calendar: calendar) ? 0 : .infinity)
        }

        /// How bright a light is, 0 to 1, from the lowest (`up` 0) to the highest (1).
        static func bulb(_ t: Float, up: Float) -> Float { simd_clamp((t - from - up * (to - from - 0.3)) / 0.3, 0, 1) }

        /// How bright the sunburst is, 0 to 1.
        static func sunburst(_ t: Float) -> Float { simd_clamp((t - star) / 0.4, 0, 1) }

        /// The height to watch: up the tree with the lights, then the sunburst; nil once over.
        static func gaze(foot: Float, top: Float, _ t: Float) -> Float? {
            t > end ? nil : foot + (top - foot) * simd_clamp((t - from) / (to - from), 0, 1)
        }
    }

    /// The year to put up: the sign's own, or the next one for a full show tried on another day.
    static func shown(_ now: Date, tried: Bool, calendar: Calendar = .current) -> Int? {
        year(now, calendar: calendar) ?? (tried ? calendar.component(.year, from: now) + 1 : nil)
    }

    /// How far into the drop the sign is, in seconds: the show's own time once one has played; with
    /// none, not begun until 2 AM, when the last can start, and over after.
    static func time(_ now: Date, show: Double?, calendar: Calendar = .current) -> Float {
        if let show { return Float(show) }
        let c = calendar.dateComponents([.month, .hour], from: now)
        return c.month == 1 && c.hour! >= 2 ? .infinity : 0
    }

    /// How far down the sunburst is, 0 to 1: ten notches, each a quick slide on the second.
    static func dropped(_ t: Float) -> Float {
        let lit = Float(NewYear.lit)
        if t >= lit { return 1 }
        let notch = floorf(t)
        return (notch + simd_smoothstep(0, 1, (t - notch) / 0.6)) / lit
    }

    /// How brightly digit `i` from the top is lit, 0 to 1: one after another, from midnight.
    static func light(_ t: Float, digit i: Int) -> Float {
        simd_clamp((t - Float(NewYear.lit) - Float(i) * 0.12) / 0.1, 0, 1)
    }

    /// The height to watch during the drop: the sunburst on its way down, the year as it lights, then
    /// up to the top for the great shell; nil once that has gone up.
    ///
    /// :param top: The sunburst's height before the drop.
    /// :param sign: The middle of the year's.
    static func gaze(top: Float, sign: Float, _ t: Float) -> Float? {
        let lit = Float(NewYear.lit), shell = Float(NewYear.shell)
        if t > shell + 2 { return nil }
        let up = simd_clamp((t - lit - 1.2) / (shell - lit - 1.2), 0, 1)
        if up > 0 { return sign + (top - sign) * simd_smoothstep(0, 1, up) }
        return top + (sign - top) * min(1, t / lit)
    }
}

/// The sign on the GPU (YearSign.tsx), drawn as the exhibits are (Shaders.metal ExhibitDraw): an
/// obsidian box round the bare trunk with a double gold frame and the year's digits down all four
/// faces, and the sunburst, which rides outside the trunk and turns to the camera.
struct YearSignRig {
    /// A digit's grid step, the foot of the sign, and a digit's pitch, in meters.
    static let cell: Float = 0.42, foot: Float = 2.4, pitch: Float = 3.1
    static let height = 4 * pitch + 0.5
    /// The sunburst's radius.
    static let burst: Float = 3.4
    /// The sunburst's heights, before the drop and after it, and the middle of the year's.
    static func heights(redwood: Float) -> (top: Float, rest: Float, year: Float) {
        (redwood + burst * 0.6, foot + height + burst + 0.3, foot + height / 2)
    }

    struct Part {
        let pos, normal, index: MTLBuffer
        let count: Int
        var draw: ExhibitDraw
        /// Which digit from the top it is, if one.
        var digit: Int?
        /// It rides with the sunburst.
        var sun = false
    }

    /// Nil for the lights and the sunburst alone.
    let year: Int?, yaw: Float
    private var parts: [Part] = []
    private let half: Float
    /// Where the sunburst was last frame, for its motion vectors.
    private var sunWas: simd_float4x4?

    private static let off = ForestExport.hexColor("#4a3f24"), on = ForestExport.hexColor("#ffd777")

    /// :param trunk: The redwood's trunk radius.
    /// :param yaw: The way one face looks: to the landing field, the fireworks' view.
    init(_ device: MTLDevice, year: Int?, trunk: Float, yaw: Float) {
        (self.year, self.yaw) = (year, yaw)
        // Square round the trunk, clear of its root flare.
        let side = 2 * trunk + 0.5, half = side / 2, mid = Self.foot + Self.height / 2
        self.half = half
        func add(_ b: Builder, _ draw: ExhibitDraw, digit: Int? = nil, sun: Bool = false) {
            func buffer(_ a: [Float]) -> MTLBuffer { device.makeBuffer(bytes: a, length: a.count * 4, options: .storageModeShared)! }
            let index = device.makeBuffer(bytes: b.index, length: b.index.count * 4, options: .storageModeShared)!
            parts.append(Part(pos: buffer(b.pos), normal: buffer(b.normal), index: index, count: b.index.count, draw: draw, digit: digit, sun: sun))
        }
        // Emitted: shown as its own color, as the game's are (Shaders.metal ExhibitDraw flags).
        func lit(_ hex: String) -> ExhibitDraw { ExhibitDraw(color: SIMD4(ForestExport.hexColor(hex), 1), metalness: 0, roughness: 1, flags: 8 | 32) }
        let gold = ForestExport.hexColor("#d4af5a")
        let frame = ExhibitDraw(color: SIMD4(gold, 1), emissive: SIMD4(gold * 0.35, 0), metalness: 0.3, roughness: 0.4, flags: 0)
        func group(_ k: Int = 0) -> Builder {
            var b = Builder()
            (b.origin, b.yaw) = (SIMD3(0, mid, 0), yaw + Float(k) * .pi / 2)
            return b
        }

        var box = group()
        box.box(.zero, SIMD3(side, Self.height, side))
        if year != nil { add(box, ExhibitDraw(color: SIMD4(ForestExport.hexColor("#0b100e"), 1), metalness: 0.3, roughness: 0.35, flags: 0)) }

        var frames = Builder()
        var digits = Array(repeating: Builder(), count: 4)
        let numbers = (year.map { String($0) } ?? "").compactMap(\.wholeNumberValue)
        for k in 0..<4 {
            frames = group(k).taking(frames)
            let face = Builder.translate(SIMD3(0, 0, half))
            for (inset, w) in [(Float(0.06), Float(0.12)), (0.24, 0.04)] {
                let x = half - inset, y = Self.height / 2 - inset
                for (p, q) in [(SIMD2(-x, -y), SIMD2(x, -y)), (SIMD2(-x, y), SIMD2(x, y)), (SIMD2(-x, -y), SIMD2(-x, y)), (SIMD2(x, -y), SIMD2(x, y))] {
                    frames.bar(face, p, q, w, 0.08)
                }
            }
            for (i, n) in numbers.prefix(4).enumerated() {
                digits[i] = group(k).taking(digits[i])
                digits[i].digit(n, Builder.translate(SIMD3(0, (1.5 - Float(i)) * Self.pitch, half + 0.03)))
            }
        }
        if year != nil { add(frames, frame) }
        for (i, d) in digits.enumerated() where !d.index.isEmpty { add(d, lit("#4a3f24"), digit: i) }

        // The sunburst: rays from a chip, long gold ones between short copper ones, each ending in a pad.
        func rays(_ from: Float, _ long: Float, _ r: Float) -> Builder {
            var b = Builder()
            for i in 0..<12 {
                let a = (Float(i) + from) / 12 * 2 * .pi, way = SIMD2(cosf(a), sinf(a))
                b.bar(matrix_identity_float4x4, way * 0.5, way * long, r * 0.7, 0.08)
                b.pad(matrix_identity_float4x4, way * long, r, 0.1)
            }
            return b
        }
        func block(_ side: Float, _ deep: Float) -> Builder {
            var b = Builder()
            b.box(.zero, SIMD3(side, side, deep))
            return b
        }
        add(rays(0, Self.burst, 0.2), lit("#ffd777"), sun: true)
        add(rays(0.5, Self.burst * 0.68, 0.14), lit("#c77c48"), sun: true)
        add(block(1.5, 0.24), frame, sun: true)
        add(block(0.9, 0.34), lit("#2f8f74"), sun: true)
        add(block(0.4, 0.42), lit("#ede6d3"), sun: true)
    }

    /// The parts as they stand, the sunburst turned to the camera, riding outside the trunk or over its top.
    ///
    /// :param time: Seconds into the drop.
    /// :param lit: Seconds into the redwood's lighting.
    /// :param redwood: The redwood's height.
    mutating func draws(time: Float, lit: Float, eye: SIMD3<Float>, redwood: Float) -> [Part] {
        let h = Self.heights(redwood: redwood), down = YearSign.dropped(time)
        let a = atan2f(eye.x, eye.z), out = min(1, down * 10) * (half + 0.3)
        var sun = simd_float4x4(simd_quatf(angle: a, axis: SIMD3(0, 1, 0)))
        sun.columns.3 = SIMD4(sinf(a) * out, h.top + (h.rest - h.top) * down, cosf(a) * out, 1)
        defer { sunWas = sun }
        // Dark glass until the redwood is lit.
        let star = 0.12 + 0.88 * YearSign.Lighting.sunburst(lit)
        return parts.map { p in
            var p = p
            if let i = p.digit { p.draw.color = SIMD4(simd_mix(Self.off, Self.on, SIMD3(repeating: YearSign.light(time, digit: i))), 1) }
            if p.sun, p.draw.flags != 0 { p.draw.color *= SIMD4(star, star, star, 1) }
            if p.sun { (p.draw.model, p.draw.prevModel) = (sun, sunWas ?? sun) }
            return p
        }
    }
}

/// The holidays in the forest (ForestLights.tsx): the lights on the book trees.
enum ForestLights {
    /// Where a tree's lights hang: on its leaves' twigs, evenly through them, so along every limb
    /// (newYearDrop.ts treeLights).
    ///
    /// :param leaves: The tree's range of the forest's leaves.
    static func on(_ leaves: Range<Int>, height: Double) -> [Int] {
        let n = min(leaves.count, Int((height * 5).rounded()))
        return (0..<n).map { leaves.lowerBound + Int((Double($0) + 0.5) * Double(leaves.count) / Double(n)) }
    }
}

/// The redwood's holiday lights on the GPU (RedwoodLights.tsx): one mesh, each light taking its color
/// from its own texel.
struct RedwoodLightsRig {
    let pos, normal, uv, index: MTLBuffer
    let count: Int
    private(set) var colors: MTLTexture?
    private let device: MTLDevice
    /// Each light's color, linear, and its height among them, 0 to 1.
    private let bulbs: [(color: SIMD3<Float>, up: Float)]
    private var shown: SIMD3<Float>?

    /// :param colors: The books' grove colors, linear.
    init?(_ device: MTLDevice, _ lights: [Redwood.Light], colors: [String: SIMD3<Float>]) {
        guard let low = lights.map(\.pos.y).min(), let high = lights.map(\.pos.y).max() else { return nil }
        let gold = Self.gold
        var b = Builder(), uv: [Float] = []
        for (i, l) in lights.enumerated() {
            let from = b.pos.count
            b.octahedron(SIMD3<Float>(l.pos), 0.15)
            for _ in 0..<(b.pos.count - from) / 3 { uv += [(Float(i) + 0.5) / Float(lights.count), 0.5] }
        }
        func buffer(_ a: [Float]) -> MTLBuffer { device.makeBuffer(bytes: a, length: a.count * 4, options: .storageModeShared)! }
        (pos, normal, self.uv) = (buffer(b.pos), buffer(b.normal), buffer(uv))
        index = device.makeBuffer(bytes: b.index, length: b.index.count * 4, options: .storageModeShared)!
        count = b.index.count
        self.device = device
        bulbs = lights.map { (Self.vivid($0.book.flatMap { colors[$0] } ?? gold), Float(($0.pos.y - low) / max(high - low, 1e-6))) }
    }

    static let gold = ForestExport.hexColor("#ffc65a")

    /// A color as light: its hue, pure, at a lightness of 0.58 (three.js setHSL).
    static func vivid(_ c: SIMD3<Float>) -> SIMD3<Float> {
        let span = c.max() - c.min()
        return span > 0 ? 0.16 + 0.84 * (c - c.min()) / span : SIMD3(repeating: 0.58)
    }

    /// Colors the lights, in a new texture: frames in flight still read the old one.
    ///
    /// :param night: How far the lamps are up, 0 to 1.
    /// :param time: Seconds into the New Year's drop.
    /// :param lit: Seconds into the redwood's lighting.
    mutating func light(night: Float, time: Float, lit: Float) {
        let now = SIMD3(night, min(time, Float(NewYear.shell) + 1), min(lit, YearSign.Lighting.end))
        guard now != shown else { return }
        shown = now
        let px = bulbs.map { SIMD4($0.color * night * YearSign.bulb(now.y, up: $0.up) * YearSign.Lighting.bulb(now.z, up: $0.up), 1) }.map { SIMD4<UInt8>($0 * 255, rounding: .toNearestOrEven) }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: px.count, height: 1, mipmapped: false)
        d.usage = .shaderRead
        d.storageMode = .shared
        colors = device.makeTexture(descriptor: d)
        colors?.replace(region: MTLRegionMake2D(0, 0, px.count, 1), mipmapLevel: 0, withBytes: px, bytesPerRow: px.count * 4)
    }
}

private extension Builder {
    /// This builder's group, with what `other` already holds.
    func taking(_ other: Builder) -> Builder {
        var b = other
        (b.origin, b.yaw) = (origin, yaw)
        return b
    }

    /// A bar between two points in the x-y plane of `m`, `w` wide and `d` deep.
    mutating func bar(_ m: simd_float4x4, _ p: SIMD2<Float>, _ q: SIMD2<Float>, _ w: Float, _ d: Float) {
        let turn = simd_float4x4(simd_quatf(angle: atan2f(q.y - p.y, q.x - p.x), axis: SIMD3(0, 0, 1)))
        local = m * Builder.translate(SIMD3((p + q) / 2, 0)) * turn
        box(.zero, SIMD3(simd_distance(p, q), w, d))
    }

    /// A round pad facing +z of `m`.
    mutating func pad(_ m: simd_float4x4, _ p: SIMD2<Float>, _ r: Float, _ d: Float) {
        local = m * Builder.translate(SIMD3(p, 0)) * Builder.rotateX(.pi / 2)
        cylinder(.zero, top: r, bottom: r, height: d, segments: 16)
    }

    /// A digit centered on `m`: its strokes, a joint at every bend, and a wider pad at each free end.
    mutating func digit(_ n: Int, _ m: simd_float4x4) {
        let w = YearSignRig.cell * 0.62
        for line in YearSign.digits[n] {
            let p = line.map { ($0 - SIMD2(2, 3)) * YearSignRig.cell }, closed = line.first == line.last
            for i in 1..<p.count { bar(m, p[i - 1], p[i], w, 0.1) }
            for (i, at) in p.enumerated() { pad(m, at, !closed && (i == 0 || i == p.count - 1) ? w * 0.8 : w / 2, 0.1) }
        }
    }
}
