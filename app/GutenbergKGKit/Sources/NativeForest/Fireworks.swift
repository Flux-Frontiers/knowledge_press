// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Fireworks for something earned (fireworks.ts, with the climb and the sparks' tails added), and
// New Year's Eve's show. The shells leave the mortars round the forest and burst past them, the
// way the camera looks.
// Shaders.metal sparkVertex works out where each spark is.

import Foundation
import Metal
import simd

/// Must match Shaders.metal.
struct Spark {
    /// The burst, or where a climbing shell sets off; w is when, in seconds of the volley.
    var from: SIMD4<Float>
    /// Meters a second, or a climbing shell's whole way; w is how many times larger than at 40 m it
    /// all is, negative for a spark. The great shell's glitter, smaller than any other (under 5), drifts
    /// down twinkling.
    var way: SIMD4<Float>
    /// w is how long it lives.
    var color: SIMD4<Float>
}

/// A battery of mortars (fireworks.ts): where its rack stands, turned so its +x faces away from the hub.
struct Battery {
    /// How far each of a rack's tubes leans along it, radians.
    static let leans: [Float] = [-0.36, -0.18, 0, 0.18, 0.36]
    /// Meters between a rack's tubes at the foot, their length, and the height they stand at.
    static let gap: Float = 0.26, length: Float = 0.95, foot: Float = 0.1

    let at: SIMD2<Float>, yaw: Float

    /// The batteries round a forest, past the cart's limit.
    static func all(world: Float) -> [Battery] {
        (0..<24).map { i in
            let a = (Float(i) + 0.5) / 24 * 2 * .pi
            return Battery(at: SIMD2(cosf(a), sinf(a)) * (world + 14), yaw: -a)
        }
    }

    /// The mouth of the tube that points nearest to a burst, in the battery nearest to it.
    static func muzzle(_ guns: [Battery], to burst: SIMD3<Float>) -> SIMD3<Float> {
        let over = SIMD2(burst.x, burst.z)
        let g = guns.min { simd_distance($0.at, over) < simd_distance($1.at, over) }!
        // The rack runs along its own z.
        let run = SIMD2(sinf(g.yaw), cosf(g.yaw)), want = atan2f(simd_dot(over - g.at, run), burst.y)
        let i = leans.indices.min { abs(leans[$0] - want) < abs(leans[$1] - want) }!
        let p = g.at + run * (Float(i - 2) * gap + sinf(leans[i]) * length)
        return SIMD3(p.x, foot + cosf(leans[i]) * length, p.y)
    }
}

struct Fireworks {
    static let sparks = 320, climb: Float = 0.9, life: Float = 2.4, gap: Float = 0.45
    /// Points drawn a spark: its tail.
    static let tail = 10

    private static let gold = SIMD3<Float>(1, 0.45, 0.06)
    private static let colors: [SIMD3<Float>] = [
        gold, SIMD3(1, 0.05, 0.04), SIMD3(0.06, 0.3, 1), SIMD3(0.1, 0.9, 0.12), SIMD3(1, 0.08, 0.6),
    ]
    /// How a shell bursts: a ball; a ball in two colors; a ring; gold that hangs and falls.
    private enum Burst: CaseIterable { case ball, twoColors, ring, willow }

    let buffer: MTLBuffer
    let count: Int
    /// How long it all takes.
    let seconds: Float
    /// When each shell's bang is heard, in seconds of the volley.
    let bangs: [Float]
    /// Seconds into the volley, now and last frame.
    private(set) var time: Float = 0, before: Float = 0

    /// :param camera: Who sees it.
    /// :param guns: The batteries; the shells burst outside their circle.
    /// :param show: Bursts of every kind.
    init(_ device: MTLDevice, shells: Int, from camera: FlyCamera, guns: [Battery], show: Bool) {
        self.init(device, Self.volley(shells, from: camera, guns: guns, show: show)) { Self.heard($0, at: camera.position) }
    }

    /// When each shell's bang is heard.
    private static func heard(_ all: [Spark], at eye: SIMD3<Float>) -> [Float] {
        all.filter { $0.way.w > 0 }.map {
            $0.from.w + climb + simd_distance(SIMD3($0.from.x, $0.from.y, $0.from.z) + SIMD3($0.way.x, $0.way.y, $0.way.z), eye) / 343
        }
    }

    /// One shell from every battery at once, and every fourth one's bang.
    init(_ device: MTLDevice, saluteSeenBy camera: FlyCamera, guns: [Battery]) {
        self.init(device, Self.salute(from: camera.position, guns: guns)) {
            // All 24 so close together would distort.
            Self.heard($0, at: camera.position).enumerated().filter { $0.offset % 4 == 0 }.map(\.element)
        }
    }

    /// The great shell, with its launch and then its burst, a roll of bangs.
    ///
    /// :param top: The redwood's height; it stands at the hub.
    init(_ device: MTLDevice, greatFrom top: Float, seenBy camera: FlyCamera) {
        self.init(device, Self.greatShell(top: top)) { _ in
            func away(_ y: Float) -> Float { simd_distance(SIMD3(0, y, 0), camera.position) / 343 }
            let burst = Self.greatClimb + away(top + Self.greatOver)
            return [away(top), burst, burst + 0.03, burst + 0.07, burst + 0.16]
        }
    }

    private init(_ device: MTLDevice, _ all: [Spark], bangs: ([Spark]) -> [Float]) {
        buffer = device.makeBuffer(bytes: all, length: all.count * MemoryLayout<Spark>.stride, options: .storageModeShared)!
        count = all.count
        seconds = all.map { $0.from.w + $0.color.w }.max() ?? 0
        self.bangs = bangs(all)
    }

    /// :returns: False once it is over.
    mutating func step(_ dt: Float) -> Bool {
        (before, time) = (time, time + dt)
        return time < seconds
    }

    /// Seconds the great shell climbs, and how far over the redwood's top it bursts, in meters.
    static let greatClimb: Float = 2.4, greatOver: Float = 120

    /// The height over the hub to watch: the shell, its burst, then the glitter coming down; nil once
    /// it is over.
    ///
    /// :param t: Seconds since it went up.
    static func greatGaze(top: Float, _ t: Float) -> Float? {
        if t > greatClimb + 7 { return nil }
        if t < greatClimb { return top + greatOver * (1 - powf(1 - t / greatClimb, 2)) }
        return top + greatOver - (greatOver + top / 2) * simd_smoothstep(greatClimb + 1, greatClimb + 6, t)
    }

    /// The full show's last shell: one great one off the redwood's top, trailing glitter. Its burst
    /// rains glitter down all round the tree.
    static func greatShell(top: Float) -> [Spark] {
        func rand(_ a: Float, _ b: Float) -> Float { .random(in: a..<b) }
        // Even over the sphere.
        func any(_ v: Float) -> SIMD3<Float> {
            let y = rand(-1, 1), a = rand(0, 2 * .pi), q = sqrtf(1 - y * y)
            return SIMD3(q * cosf(a), y, q * sinf(a)) * v
        }
        func tint() -> SIMD3<Float> { rand(0, 1) < 0.3 ? SIMD3(1, 0.85, 0.65) : gold }
        let shell = Spark(from: SIMD4(0, top, 0, 0), way: SIMD4(0, greatOver, 0, 12), color: SIMD4(1, 0.85, 0.6, greatClimb))
        let trail = (0..<900).map { _ in
            let t = rand(0, 1)
            return Spark(from: SIMD4(0, top + greatOver * (1 - (1 - t) * (1 - t)), 0, t * greatClimb), way: SIMD4(any(rand(1, 7)), -2.5), color: SIMD4(tint(), rand(1, 2.5)))
        }
        let shower = (0..<5000).map { _ in
            Spark(from: SIMD4(0, top + greatOver, 0, greatClimb), way: SIMD4(any(170 * cbrtf(rand(0.05, 1))), -4), color: SIMD4(tint(), rand(6, 10)))
        }
        return [shell] + trail + shower
    }

    /// The shells go up one after another, side by side across the way the camera looks, and look as
    /// large from anywhere.
    static func volley(_ shells: Int, from camera: FlyCamera, guns: [Battery], show: Bool = false) -> [Spark] {
        func rand(_ a: Float, _ b: Float) -> Float { .random(in: a..<b) }
        let ahead = SIMD2(-sinf(camera.yaw), -cosf(camera.yaw)), right = SIMD2(-ahead.y, ahead.x)
        let eye = SIMD2(camera.position.x, camera.position.z), past = simd_length(guns[0].at)
        // No two in a row alike.
        let first = Int.random(in: 0..<colors.count)
        return (0..<shells).flatMap { s -> [Spark] in
            let side = (Float(s) - Float(shells - 1) / 2) * 1.2 / Float(shells) + rand(-0.08, 0.08)
            let way = simd_normalize(ahead + right * side), along = simd_dot(eye, way)
            // To the circle, or from outside it, or by its edge, far enough to look right.
            let edge = -along + sqrtf(max(0, along * along - simd_length_squared(eye) + past * past))
            let away = max(edge, 240) * rand(1, 1.15)
            let spot = eye + way * away
            let at = SIMD3(spot.x, camera.position.y + away * rand(0.28, 0.4), spot.y)
            return shell(from: Battery.muzzle(guns, to: at), to: at, size: away / 40, up: Float(s) * gap, tint: first + s * 2, show: show)
        }
    }

    /// The end of the redwood's lighting (YearSign.Lighting): one shell from every battery at once, in a
    /// ring round the whole forest.
    static func salute(from eye: SIMD3<Float>, guns: [Battery]) -> [Spark] {
        guns.enumerated().flatMap { i, g -> [Spark] in
            let away = max(simd_distance(g.at, SIMD2(eye.x, eye.z)), 240)
            let at = SIMD3(g.at.x * 1.05, eye.y + away * .random(in: 0.28..<0.4), g.at.y * 1.05)
            return shell(from: Battery.muzzle(guns, to: at), to: at, size: away / 40, up: 0, tint: i, show: true)
        }
    }

    /// One shell: its climb, then its burst.
    ///
    /// :param start: The mouth of its tube.
    /// :param at: Where it bursts.
    /// :param size: How many times larger than at 40 m it is.
    /// :param up: When it sets off, in seconds of the volley.
    /// :param tint: Its place in `colors`, going round.
    /// :param show: Any kind of burst, not only a ball.
    private static func shell(from start: SIMD3<Float>, to at: SIMD3<Float>, size: Float, up: Float, tint: Int, show: Bool) -> [Spark] {
        func rand(_ a: Float, _ b: Float) -> Float { .random(in: a..<b) }
        let burst = show ? Burst.allCases.randomElement()! : .ball
        let color = burst == .willow ? gold : colors[tint % colors.count], other = colors[(tint + 1) % colors.count]
        let speed = rand(11, 15) * size * (burst == .willow ? 0.8 : 1), lives = life * (burst == .willow ? 1.3 : 1)
        // The ring's plane.
        let tilt = simd_quatf(angle: rand(-0.6, 0.6), axis: SIMD3(1, 0, 0)) * simd_quatf(angle: rand(-0.6, 0.6), axis: SIMD3(0, 0, 1))
        return [Spark(from: SIMD4(start, up), way: SIMD4(at - start, size), color: SIMD4(1, 0.75, 0.4, climb))]
            + (0..<sparks).map { i in
                // Even over the sphere.
                let y = burst == .ring ? rand(-0.04, 0.04) : rand(-1, 1), a = rand(0, 2 * .pi), q = sqrtf(1 - y * y)
                let inner = burst == .twoColors && i % 3 == 0
                let v = speed * rand(0.85, 1) * (inner ? 0.5 : 1)
                var d = SIMD3(q * cosf(a), y, q * sinf(a))
                if burst == .ring { d = tilt.act(d) }
                return Spark(from: SIMD4(at, up + climb), way: SIMD4(d * v, -size), color: SIMD4(inner ? other : color, lives * rand(0.8, 1)))
            }
    }
}

/// New Year's Eve's fireworks, by the Mac's clock (fireworks.ts): from 6 in the evening a short show
/// for a reader who has seen none, and again every hour; the full one for midnight, its drop
/// (YearSign.swift) starting before it, or for whoever comes by 2.
enum NewYear {
    /// The full show's drop, in seconds of the show: the year lights at `lit`, midnight; the great
    /// shell goes up at `shell`.
    static let lit: Double = 10, shell: Double = 13

    enum Show {
        case short, full

        /// The volleys: seconds into the show, and how many shells; 0 is a great shell, after the drop and
        /// again to end the full show.
        var volleys: [(at: Double, shells: Int)] {
            // The full one opens with the drop, its great shell, and the glitter coming down.
            let open = self == .full ? NewYear.shell + 10 : 0
            let calm = (0..<(self == .short ? 4 : 8)).map { (at: open + Double($0) * 3, shells: $0 % 2 == 0 ? 3 : 4) }
            let end = calm.last!.at + 4
            let finale = (0..<(self == .short ? 3 : 14)).map { (at: end + Double($0) * 0.9, shells: 6) }
            // Once the sky has cleared.
            return self == .short ? calm + finale : [(at: NewYear.shell, shells: 0)] + calm + finale + [(at: end + 18, shells: 0)]
        }
    }

    /// The midnight of the New Year's Eve or Day that `now` is in.
    private static func midnight(_ now: Date, _ calendar: Calendar) -> Date {
        let c = calendar.dateComponents([.year, .month], from: now)
        return calendar.date(from: DateComponents(year: c.year! + (c.month == 12 ? 1 : 0), month: 1, day: 1))!
    }

    /// Seconds into the drop that a full show starts, so the year lights on the stroke of midnight; 0
    /// for one after it.
    static func dropLead(_ now: Date, calendar: Calendar = .current) -> Double {
        let s = now.timeIntervalSince(midnight(now, calendar)) + lit
        return s > 0 && s < lit ? s : 0
    }

    /// The show a link asks for: the full one while it is due, after midnight on New Year's Day, else a short one.
    static func linked(_ now: Date, calendar: Calendar = .current) -> Show { due(now, last: nil, dark: false, calendar: calendar) ?? .short }

    /// The show to start now, if any.
    ///
    /// :param last: When the last one started; nil with none yet.
    /// :param dark: The forest's sky is dark enough for the evening's shows.
    static func due(_ now: Date, last: Date?, dark: Bool, calendar: Calendar = .current) -> Show? {
        let midnight = midnight(now, calendar), drop = midnight.addingTimeInterval(-lit)
        if now >= drop, now < midnight.addingTimeInterval(2 * 3600) { return last.map { $0 >= drop } == true ? nil : .full }
        let c = calendar.dateComponents([.month, .day, .hour], from: now)
        guard c.month == 12, c.day == 31, c.hour! >= 18, dark else { return nil }
        return last.map { calendar.isDate($0, equalTo: now, toGranularity: .hour) } == true ? nil : .short
    }
}
