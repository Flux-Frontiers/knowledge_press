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
    /// all is, negative for a spark.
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
        let all = Self.volley(shells, from: camera, guns: guns, show: show)
        buffer = device.makeBuffer(bytes: all, length: all.count * MemoryLayout<Spark>.stride, options: .storageModeShared)!
        count = all.count
        seconds = all.map { $0.from.w + $0.color.w }.max() ?? 0
        bangs = all.filter { $0.way.w > 0 }.map {
            $0.from.w + Self.climb + simd_distance(SIMD3($0.from.x, $0.from.y, $0.from.z) + SIMD3($0.way.x, $0.way.y, $0.way.z), camera.position) / 343
        }
    }

    /// :returns: False once it is over.
    mutating func step(_ dt: Float) -> Bool {
        (before, time) = (time, time + dt)
        return time < seconds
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
            let away = max(edge, 240) * rand(1, 1.15), size = away / 40
            let spot = eye + way * away
            let at = SIMD3(spot.x, camera.position.y + away * rand(0.28, 0.4), spot.y)
            let start = Battery.muzzle(guns, to: at)
            let burst = show ? Burst.allCases.randomElement()! : .ball, up = Float(s) * gap
            let color = burst == .willow ? gold : colors[(first + s * 2) % colors.count], other = colors[(first + s * 2 + 1) % colors.count]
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
}

/// New Year's Eve's fireworks, by the Mac's clock: from 6 in the evening a short show for a reader
/// who has seen none, and again every hour; the full one at midnight, or for whoever comes by 2.
enum NewYear {
    enum Show {
        case short, full

        /// The volleys: seconds into the show, and how many shells.
        var volleys: [(at: Double, shells: Int)] {
            let calm = stride(from: 0.0, to: self == .short ? 30 : 90, by: 3).map { (at: $0, shells: Int($0) % 2 == 0 ? 3 : 4) }
            let end = calm.last!.at + 4
            return calm + (0..<(self == .short ? 4 : 14)).map { (at: end + Double($0) * 0.9, shells: 6) }
        }
    }

    /// The show to start now, if any.
    ///
    /// :param last: When the last one started; nil with none yet.
    /// :param dark: The forest's sky is dark enough for the evening's shows.
    static func due(_ now: Date, last: Date?, dark: Bool, calendar: Calendar = .current) -> Show? {
        let c = calendar.dateComponents([.month, .day, .hour], from: now)
        if c.month == 1, c.day == 1, c.hour! < 2 {
            return last.map { $0 >= calendar.startOfDay(for: now) } == true ? nil : .full
        }
        guard c.month == 12, c.day == 31, c.hour! >= 18, dark else { return nil }
        return last.map { calendar.isDate($0, equalTo: now, toGranularity: .hour) } == true ? nil : .short
    }
}
