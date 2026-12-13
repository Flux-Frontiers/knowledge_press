// A shot: the path the camera flies, the forest it flies through, and the movie made of it.
// Saved as JSON; a file may leave out anything that has a default here.

import Foundation
import NativeForest
import simd

struct Shot: Codable, Equatable {
    /// A place the camera passes through, and where it looks from there.
    struct Point: Codable, Equatable, Identifiable {
        /// Along the path, at `target`, or the way `yaw` and `pitch` say.
        enum Look: String, Codable, CaseIterable { case along, target, free }

        var id = UUID()
        /// Meters, y up.
        var at = SIMD3<Float>(0, 2, 0)
        var look = Look.along
        var target = SIMD3<Float>(0, 25, 0)
        /// Radians, as FlyCamera's.
        var yaw: Float = 0, pitch: Float = 0
        /// Vertical field of view, degrees.
        var fov: Float = 55
        /// The camera's speed here against the rest of the path's.
        var speed: Float = 1
        /// The share of the movie gone by as the camera passes; nil lets the distance and the speed say. The
        /// first point is always passed at the start, and the last at the end unless the path loops.
        var when: Float?
    }

    /// The sky's clock: the moment it starts from, where it is seen from, and the moment it ends at.
    struct Sky: Codable, Equatable {
        var moment = Date(timeIntervalSince1970: 1_782_775_800)   // 2026-06-29, the export's sunset
        var lat = 40.0, lon = -75.0
        /// A time-lapse: the movie runs evenly from `moment` to here. Nil holds the sky still.
        var until: Date?
    }

    enum Codec: String, Codable, CaseIterable { case h264, hevc }

    struct Output: Codable, Equatable {
        var width = 1920, height = 1080, fps = 30
        var codec = Codec.hevc
        /// Megabits a second.
        var megabits = 40.0
        /// Pictures averaged into each frame: they smooth its edges and blur what moves.
        var samples = 16
        /// The share of a frame's time the shutter is open; 0.5 is a film camera's, 0 blurs nothing.
        var shutter: Float = 0.5
        /// Every leaf and twig, however far off; without it they thin with distance as in the window, for a quick draft.
        var everyLeaf = true
        /// Every leaf with its whole outline; without it, leaves a few pixels long show a simpler one of the same area.
        var wholeLeaves = false
    }

    var points: [Point] = []
    /// Seconds.
    var duration: Float = 12
    /// Seconds the camera takes to get going, and to stop.
    var ease: Float = 2
    /// Flies on from the last point to the first, and ends as it began.
    var loop = false
    /// How far ahead, in meters, the camera looks along the path.
    var lead: Float = 8

    var sky = Sky()
    var season = "summer"
    /// One of `weathers`.
    var weather = "clear"
    /// Density a meter: the game's are 0, 0.01, 0.02 and 0.04.
    var fog: Float = 0.01
    var wind = true
    var windStrength: Float = 0.6
    /// Nil is the renderer's own.
    var exposure: Float?
    /// As the viewer's --meteors; nil is the real rates.
    var meteors: String?
    /// The Cyberwing's clock (Flyover.swift) when the movie starts; nil, it does not fly.
    var flyover: Float?
    /// Every book's tree lit after dark, as at Christmas.
    var lights = false
    var quality = "best"
    var output = Output()

    /// Seconds of the sky's that pass in one of the movie's.
    var rate: Double { sky.until.map { $0.timeIntervalSince(sky.moment) / Double(duration) } ?? 0 }
    /// How fast the clouds drift against the wind's clock: they race in a time-lapse, not so fast that they flicker.
    var drift: Float { Float(min(20, 1 + abs(rate) / 120)) }
    func moment(at t: Float) -> Date { sky.moment.addingTimeInterval(Double(t) * rate) }

    var frames: Int { max(1, Int((duration * Float(output.fps)).rounded())) }
}

extension Shot {
    /// Puts a view into the path at a moment, and returns its place in it. The camera passes it just then,
    /// and the points either side keep the times they had, so the rest of the movie does not shift.
    mutating func put(_ view: Point, at t: Float) -> Int {
        guard let flight = Flight(self) else { points = [view]; return 0 }
        switch flight.spot(at: t) {
        case .end:
            points.append(view)
            return points.count - 1
        case .on(let i):
            var p = view
            (p.id, p.speed, p.when) = (points[i].id, points[i].speed, points[i].when)
            points[i] = p
            return i
        case .after(let i):
            let passes = flight.passes
            for j in [i, i + 1] where hasTime(j) { points[j].when = passes[j] / duration }
            var p = view
            p.when = t / duration
            points.insert(p, at: i + 1)
            return i + 1
        }
    }

    /// Whether a point can be passed at a time of its own: not the first, nor the last of a path that ends there.
    func hasTime(_ i: Int) -> Bool { i > 0 && (i < points.count - 1 || loop && i == points.count - 1 && i > 1) }

    /// The same path flown the other way.
    mutating func reverse() {
        guard let passes = Flight(self)?.passes, let last = passes.last else { return }
        for i in points.indices where points[i].when != nil { points[i].when = (last - passes[i]) / duration }
        points.reverse()
    }

    private static func coder() -> (JSONEncoder, JSONDecoder) {
        let (e, d) = (JSONEncoder(), JSONDecoder())
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        (e.dateEncodingStrategy, d.dateDecodingStrategy) = (.iso8601, .iso8601)
        return (e, d)
    }

    /// Reads a file, with the defaults for what it leaves out.
    init(json: Data) throws {
        let (e, d) = Self.coder()
        func object<T: Encodable>(_ v: T) throws -> [String: Any] { try JSONSerialization.jsonObject(with: e.encode(v)) as! [String: Any] }
        func over(_ base: [String: Any], _ top: [String: Any]) -> [String: Any] {
            base.merging(top) { a, b in
                if let a = a as? [String: Any], let b = b as? [String: Any] { return over(a, b) }
                return b
            }
        }
        guard let given = try JSONSerialization.jsonObject(with: json) as? [String: Any] else { throw ExportError(description: "not a shot") }
        var all = over(try object(Shot()), given)
        all["points"] = try (given["points"] as? [[String: Any]] ?? []).map { over(try object(Point()), $0) }
        self = try d.decode(Shot.self, from: JSONSerialization.data(withJSONObject: all))
        // The encoders take even sizes only.
        output.width = max(16, output.width / 2 * 2)
        output.height = max(16, output.height / 2 * 2)
        output.fps = min(240, max(1, output.fps))
        output.samples = min(256, max(1, output.samples))
        output.shutter = min(1, max(0, output.shutter))
        output.megabits = max(1, output.megabits)
        duration = max(0.1, duration)
        for i in points.indices { points[i].speed = max(0.05, points[i].speed) }
    }

    func json() throws -> Data { try Self.coder().0.encode(self) }
}

/// A shot's path, worked out: where the camera is at any moment. The preview and the movie both ask it.
struct Flight {
    private static let samples = 100

    let shot: Shot
    /// Meters.
    let length: Float
    /// The points, with the first again at the end of a loop.
    private let points: [Shot.Point]
    /// The distance flown at each sample of the curve, `samples` a leg.
    private let arc: [Float]
    /// At each point: the share of the flight's time gone by, then what is eased between points.
    private var times: [Float] = [0]
    private var dist = Track(), yaw = Track(), pitch = Track(), fov = Track()

    /// Nil with no points.
    init?(_ shot: Shot) {
        guard let first = shot.points.first else { return nil }
        self.shot = shot
        let loops = shot.loop && shot.points.count > 2
        points = shot.points + (loops ? [first] : [])
        let legs = points.count - 1
        var arc: [Float] = [0], last = first.at
        for i in 0..<legs {
            for j in 1...Self.samples {
                let p = Self.curve(points, loops, i, Float(j) / Float(Self.samples))
                arc.append(arc.last! + simd_distance(p, last))
                last = p
            }
        }
        self.arc = arc
        length = arc.last!
        looping = loops

        let at = (0...legs).map { arc[$0 * Self.samples] }
        let aims = points.indices.map { aim(points[$0], at: at[$0], free: (points[$0].yaw, points[$0].pitch)) }
        // Turned the short way from each point to the next.
        var yaws = [aims[0].yaw]
        for a in aims.dropFirst() { yaws.append(yaws.last! + remainderf(a.yaw - yaws.last!, 2 * .pi)) }
        // A leg takes its length over its speed, or as long as its turn needs: a pan on the spot takes time too.
        var t: [Float] = [0]
        for i in 0..<legs {
            let turn = abs(yaws[i + 1] - yaws[i]) + abs(aims[i + 1].pitch - aims[i].pitch)
            t.append(t.last! + max((at[i + 1] - at[i]) * 2 / (points[i].speed + points[i + 1].speed), turn * 6, 0.01))
        }
        // Points with a time of their own divide the flight; between them the legs share the time out.
        var held: [(i: Int, at: Float)] = [(0, 0)]
        for i in 1..<max(1, legs) {
            if let w = points[i].when, w > held.last!.at + 1e-3, w < 1 - 1e-3 { held.append((i, w)) }
        }
        times = Array(repeating: 0, count: legs + 1)
        if legs > 0 {
            held.append((legs, 1))
            for (a, b) in zip(held, held.dropFirst()) {
                let from = loops ? a.at : eased(a.at), to = loops ? b.at : eased(b.at)
                for i in a.i...b.i { times[i] = from + (to - from) * (t[i] - t[a.i]) / (t[b.i] - t[a.i]) }
            }
        }
        dist = Track(at, times, loops)
        yaw = Track(yaws, times, loops)
        pitch = Track(aims.map(\.pitch), times, loops)
        fov = Track(points.map(\.fov), times, loops)
    }

    private let looping: Bool

    /// The camera at a moment, in seconds from the start.
    func pose(_ seconds: Float) -> FlyCamera {
        var c = FlyCamera()
        let x = min(1, max(0, seconds / shot.duration)), t = looping ? x : eased(x)
        let i = leg(times, t), h = points.count == 1 ? 0 : (t - times[i]) / (times[i + 1] - times[i])
        let s = dist.at(i, h), free = (yaw: yaw.at(i, h), pitch: pitch.at(i, h))
        c.position = place(s)
        c.position.y = max(c.position.y, FlyCamera.minHeight)
        c.fov = fov.at(i, h)
        let a = aim(points[i], at: s, free: free), b = aim(points[min(i + 1, points.count - 1)], at: s, free: free)
        let k = h * h * (3 - 2 * h)
        c.yaw = a.yaw + remainderf(b.yaw - a.yaw, 2 * .pi) * k
        c.pitch = min(1.5, max(-1.5, a.pitch + (b.pitch - a.pitch) * k))
        return c
    }

    /// When the camera passes each of the shot's points, in seconds.
    var passes: [Float] {
        shot.points.indices.map { i in
            if i == 0 { return 0 }
            if i == points.count - 1 { return shot.duration }
            // Undoes the ease by halving.
            var lo: Float = 0, hi: Float = 1
            for _ in 0..<24 { let m = (lo + hi) / 2; if (looping ? m : eased(m)) < times[i] { lo = m } else { hi = m } }
            return hi * shot.duration
        }
    }

    /// What a point added at a moment does to the path.
    enum Spot: Equatable { case on(Int), after(Int), end }

    /// At a point already there, between two, or past the last.
    func spot(at t: Float) -> Spot {
        let p = passes, near = max(1 / Float(shot.output.fps), shot.duration * 0.004)
        guard p.count > 1 else { return .end }
        // At the end a path grows; a loop's last leg runs back to the first point.
        if !looping, t >= shot.duration - near { return .end }
        if let i = p.indices.first(where: { abs(p[$0] - t) < near }) { return .on(i) }
        return .after(p.lastIndex { $0 <= t } ?? 0)
    }

    /// The curve as places to draw, and the point each comes after.
    var drawn: [(at: SIMD3<Float>, after: Int)] {
        stride(from: 0, to: arc.count, by: 4).map { (place(arc[$0]), min($0 / Self.samples, max(0, points.count - 2))) }
    }

    /// Gathers speed over `ease` seconds and loses it the same way.
    private func eased(_ x: Float) -> Float {
        let r = min(0.5, max(0, shot.ease / shot.duration))
        guard r > 0 else { return x }
        let top = 1 / (1 - r)
        if x < r { return top * x * x / (2 * r) }
        if x > 1 - r { return 1 - top * (1 - x) * (1 - x) / (2 * r) }
        return top * (x - r / 2)
    }

    private func aim(_ p: Shot.Point, at s: Float, free: (yaw: Float, pitch: Float)) -> (yaw: Float, pitch: Float) {
        var d = SIMD3<Float>.zero
        switch p.look {
        case .free: return free
        case .target: d = p.target - place(s)
        case .along:
            let lead = max(0.5, shot.lead)
            if looping {
                d = place((s + lead).truncatingRemainder(dividingBy: max(length, 0.01))) - place(s)
            } else {
                // Past its end the path runs straight on.
                let to = min(s + lead, length), end = simd_normalize(place(length) - place(max(0, length - 0.5)))
                d = place(to) - place(s) + (end.x.isNaN ? .zero : end * (s + lead - to))
            }
        }
        let l = simd_length(d)
        guard l > 1e-3 else { return free }
        return (atan2f(-d.x, -d.z), asinf(min(1, max(-1, d.y / l))))
    }

    /// The place on the curve a distance along it.
    private func place(_ s: Float) -> SIMD3<Float> {
        guard points.count > 1 else { return points[0].at }
        let j = leg(arc, s), gap = arc[j + 1] - arc[j]
        let u = (Float(j) + (gap > 0 ? min(1, max(0, (s - arc[j]) / gap)) : 0)) / Float(Self.samples)
        let i = min(Int(u), points.count - 2)
        return Self.curve(points, looping, i, u - Float(i))
    }

    /// The last entry at or under a value, short of the end.
    private func leg(_ a: [Float], _ v: Float) -> Int {
        var lo = 0, hi = max(1, a.count - 1)
        while hi - lo > 1 { let m = (lo + hi) / 2; if a[m] <= v { lo = m } else { hi = m } }
        return lo
    }

    /// A centripetal Catmull-Rom curve, which passes through every point without loops or cusps.
    private static func curve(_ p: [Shot.Point], _ loops: Bool, _ i: Int, _ u: Float) -> SIMD3<Float> {
        let n = p.count, b = p[i].at, c = p[i + 1].at
        let a = i > 0 ? p[i - 1].at : loops ? p[n - 2].at : 2 * b - c
        let d = i + 2 < n ? p[i + 2].at : loops ? p[1].at : 2 * c - b
        func gap(_ x: SIMD3<Float>, _ y: SIMD3<Float>) -> Float { max(1e-3, sqrtf(simd_distance(x, y))) }
        let t0 = gap(a, b), t1 = gap(b, c), t2 = gap(c, d)
        let m1 = ((b - a) / t0 - (c - a) / (t0 + t1) + (c - b) / t1) * t1
        let m2 = ((c - b) / t1 - (d - b) / (t1 + t2) + (d - c) / t2) * t1
        let u2 = u * u, u3 = u2 * u
        return b * (2 * u3 - 3 * u2 + 1) + m1 * (u3 - 2 * u2 + u) + c * (3 * u2 - 2 * u3) + m2 * (u3 - u2)
    }
}

/// A value eased smoothly through its points, never past them (Fritsch and Carlson's slopes).
private struct Track {
    private var v: [Float] = [0], t: [Float] = [0], slope: [Float] = [0]

    init() {}

    init(_ v: [Float], _ t: [Float], _ loops: Bool) {
        (self.v, self.t) = (v, t)
        guard v.count > 1 else { return }
        // In short steps with their types named: Xcode 26's compiler gives up on these as one expression each.
        let d: [Float] = (0..<v.count - 1).map { i in
            let rise: Float = v[i + 1] - v[i], run: Float = t[i + 1] - t[i]
            return rise / run
        }
        func mean(_ a: Float, _ b: Float) -> Float { a * b <= 0 ? 0 : 2 * a * b / (a + b) }
        let end = loops ? mean(d.last!, d[0]) : nil
        let first: Float = end ?? d[0], last: Float = end ?? d.last!
        let inner: [Float] = (1..<d.count).map { mean(d[$0 - 1], d[$0]) }
        slope = [first] + inner + [last]
    }

    func at(_ i: Int, _ h: Float) -> Float {
        guard v.count > 1 else { return v[0] }
        let w = t[i + 1] - t[i], h2 = h * h, h3 = h2 * h
        return v[i] * (2 * h3 - 3 * h2 + 1) + slope[i] * w * (h3 - 2 * h2 + h) + v[i + 1] * (3 * h2 - 2 * h3) + slope[i + 1] * w * (h3 - h2)
    }
}
