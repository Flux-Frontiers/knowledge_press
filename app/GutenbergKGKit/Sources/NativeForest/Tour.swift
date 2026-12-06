// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The guided tour (tour.ts): a route along the roads from wherever the cart is, through every
// grove and back to the redwood, and the controls that hold the cart to it by pure pursuit. At
// each grove it pulls up, faces the signpost, holds, turns back to the road and carries on.

import Foundation
import simd

/// What the tour is planned from, and what it says: the manifest's `tour`.
public struct TourMap {
    struct Grove: Equatable { let genre, label, color, narration: String }

    /// The tour's loop, about 2 m a point.
    let ring: [Point]
    let spokes: [[Point]]
    /// Each ring road's radius.
    let radii: [Double]
    let stops: [(genre: String, at: Point)]
    let signs: [(genre: String, at: Point)]
    let home: Point
    let leadIn: LeadIn
    let groves: [Grove]
    /// The welcome the first time, the one after that, and the last grove's and the rider's goodbyes.
    let welcome, welcomeBack: [String]
    let lapDone, farewell: String

    /// Nil for an export from before the tour.
    init?(manifest m: [String: Any]) {
        guard let t = m["tour"] as? [String: Any], let home = m["home"] as? [String: Double] else { return nil }
        func point(_ d: [String: Any]) -> Point { Point(d["x"] as? Double ?? 0, d["z"] as? Double ?? 0) }
        func points(_ v: Any?) -> [Point] { (v as? [[Double]] ?? []).map { Point($0[0], $0[1]) } }
        func list(_ v: Any?) -> [[String: Any]] { v as? [[String: Any]] ?? [] }
        func named(_ v: Any?) -> [(genre: String, at: Point)] { list(v).map { ($0["genre"] as? String ?? "", point($0)) } }
        func discs(_ v: Any?, _ r: String) -> [LeadIn.Disc] { list(v).map { .init(at: point($0), r: $0[r] as? Double ?? 0) } }
        ring = points(t["ring"])
        spokes = (t["spokes"] as? [Any] ?? []).map(points)
        radii = t["radii"] as? [Double] ?? []
        stops = named(t["stops"])
        signs = named(t["signs"])
        self.home = Point(home["x"] ?? 0, home["z"] ?? 0)
        leadIn = LeadIn(roads: (t["roads"] as? [[Double]] ?? []).map { (Point($0[0], $0[1]), Point($0[2], $0[3])) },
                        plazas: discs(t["plazas"], "r"), trunks: discs(m["trees"], "trunk"), obstacles: discs(m["obstacles"], "r"))
        groves = list(t["groves"]).map { g in
            func s(_ k: String) -> String { g[k] as? String ?? "" }
            return Grove(genre: s("genre"), label: s("label"), color: s("color"), narration: s("narration"))
        }
        welcome = t["welcome"] as? [String] ?? []
        welcomeBack = t["welcomeBack"] as? [String] ?? []
        lapDone = t["lapDone"] as? String ?? ""
        farewell = t["farewell"] as? String ?? ""
        guard ring.count > 1, !spokes.isEmpty, !radii.isEmpty else { return nil }
    }
}

public struct Tour {
    enum Phase { case brake, face, hold, back }
    struct Controls { var steer = 0.0, throttle = 0.0, brake = true, genre = "" }

    /// Seconds the tour holds at each signpost.
    static let dwellTime = 5.0
    /// How many points ahead progress may jump in one step.
    private static let search = 6
    /// A corner onto the loop is rounded from this far before it.
    private static let turnR = 3.5

    private(set) var pts: [Point]
    /// The grove each point is heading for.
    private(set) var genre: [String]
    /// Points from here on are the loop, which repeats.
    private(set) var loopStart: Int
    /// Points before this are the way out of a grove.
    private(set) var lead: Int
    /// A cart parked at a trunk turns in place toward the way out first.
    private var aligning: Bool
    /// The route point the cart has reached.
    private(set) var i = 0
    /// The cart has reached the route; until then it is heading for it, not straying from it.
    private var joined = false
    /// Grove stops in route order: the route point and the grove's signpost.
    private(set) var stops: [(k: Int, genre: String, sign: Point)]
    private var nextStop = 0
    /// Every grove is visited and the route is the way home, which does not repeat.
    private(set) var ending = false
    private let home: Point
    /// The ring junction on home's spoke.
    private let junction: Point
    private var arrive: Phase?
    /// Home again, facing the redwood.
    private(set) var done = false
    private var dwell: (phase: Phase, left: Double)?

    /// The grove the cart is pulled up at, facing or about to face its sign; nil while driving.
    var stop: String? {
        guard let dwell, dwell.phase != .brake else { return nil }
        return stops[nextStop].genre
    }

    /// :param visited: Groves already stopped at on the lap under way, which are passed.
    init(_ map: TourMap, x: Double, z: Double, yaw: Double, visited: [String] = []) {
        var at = Point(x, z), heading = Point(-sin(yaw), -cos(yaw))
        var way: [Point] = []
        if let out = map.leadIn.path(from: at), out.count > 1 {
            at = out[out.count - 1]
            let d = at - out[out.count - 2]
            heading = d / hypot(d.x, d.y)
            // Its last point is where the rest begins.
            way = Array(out.dropLast())
        }
        let ring = map.ring, n = ring.count
        func nearestRing(_ p: Point) -> (k: Int, d: Double) {
            var k = 0, best = Double.infinity
            for (i, q) in ring.enumerated() where dist(q, p) < best { best = dist(q, p); k = i }
            return (k, best)
        }
        var spoke: [Point] = [], ks = 0, ds = Double.infinity
        for line in map.spokes {
            for (k, p) in line.enumerated() where dist(p, at) < ds { ds = dist(p, at); ks = k; spoke = line }
        }
        var pts: [Point] = []
        // Ride a spoke out to the first ring it meets if it is clearly nearer than the loop.
        if ds + 2 < nearestRing(at).d {
            var k = ks
            while k < spoke.count {
                pts.append(spoke[k])
                if k > ks && nearestRing(spoke[k]).d < 2 { break }
                k += 1
            }
            heading = pts[pts.count - 1] - spoke[max(0, min(k, spoke.count - 1) - 1)]
        }
        // Where the loop passes a point twice, join it at the earlier pass: it starts with the inner ring.
        let j = pts.last ?? at
        let reach = nearestRing(j).d + 1.5
        func gap(_ i: Int) -> Double { dist(ring[i], j) }
        var join = ring.indices.first { gap($0) < reach }!
        var ahead = join + 1
        while ahead < n && gap(ahead) < reach {
            if gap(ahead) < gap(join) { join = ahead }
            ahead += 1
        }
        // Off a spoke, sweep onto the ring as the loop's own turns do.
        let r0 = hypot(j.x, j.y)
        if !pts.isEmpty, let ringR = map.radii.filter({ abs($0 - r0) < 2.5 }).min() {
            let u = j / (r0 == 0 ? 1 : r0), c = u * ringR
            if dist(pts[0], c) > Self.turnR + 1 {
                while dist(pts[pts.count - 1], c) < Self.turnR { pts.removeLast() }
                var k = 0
                while k < n && dist(ring[join], c) <= Self.turnR + 0.01 { join = (join + 1) % n; k += 1 }
                for step in 0..<6 { pts.append(Self.curve(c - u * Self.turnR, c, ring[join], Double(step) / 6)) }
            }
        }
        // Follow the loop, unless the cart is already on it heading clearly the other way.
        let f = ring[(join + 1) % n] - ring[join], len = hypot(f.x, f.y) * hypot(heading.x, heading.y)
        let dir = pts.isEmpty && (f.x * heading.x + f.y * heading.y) / (len == 0 ? 1 : len) < -0.5 ? -1 : 1
        let loopStart = pts.count
        // Round the loop, finishing the ring the cart is on before it leaves for the other; then
        // one more turn for the way home to follow.
        let tier = ring.map { p in map.radii.firstIndex { abs(hypot(p.x, p.y) - $0) < 0.15 } ?? -1 }
        /// Ring point -> its ring, for each grove still to see.
        var left: [Int: Int] = [:]
        for s in map.stops where !visited.contains(s.genre) {
            let k = nearestRing(s.at).k
            left[k] = tier[k]
        }
        func step(_ i: Int) -> Int { (i + dir + n) % n }
        func back(_ i: Int) -> Int { (i - dir + n) % n }
        var i = join, laps = 0
        while !left.isEmpty && laps < 3 * n {
            laps += 1
            pts.append(ring[i])
            left[i] = nil
            let t = tier[i]
            if t >= 0 && tier[step(i)] != t && left.values.contains(t) {
                // Back to the start of this ring's lap, just across the junction.
                while tier[back(i)] == t { i = back(i) }
            } else {
                i = step(i)
            }
        }
        for _ in 0..<n { pts.append(ring[i]); i = step(i) }
        // Each point heads for the next grove stop the route reaches.
        var stopAt: [Int: String] = [:]
        for s in map.stops {
            var k = loopStart, best = Double.infinity
            for i in loopStart..<pts.count where dist(pts[i], s.at) < best { best = dist(pts[i], s.at); k = i }
            stopAt[k] = s.genre
        }
        var genre = [String](repeating: "", count: pts.count), upcoming = ""
        for _ in 0..<2 {
            for i in (loopStart..<pts.count).reversed() {
                upcoming = stopAt[i] ?? upcoming
                genre[i] = upcoming
            }
        }
        for i in 0..<loopStart { genre[i] = genre[loopStart] }
        stops = stopAt.sorted { $0.key < $1.key }.filter { !visited.contains($0.value) }.map { k, g in
            (k + way.count, g, map.signs.first { $0.genre == g }?.at ?? pts[k])
        }
        home = map.home
        junction = home / hypot(home.x, home.y) * map.radii.min()!
        self.pts = way + pts
        self.genre = way.map { _ in genre[0] } + genre
        self.loopStart = loopStart + way.count
        lead = way.count
        aligning = !way.isEmpty
        if stops.isEmpty { headHome() }
    }

    /// The point `u` along the curve from `a` to `b` round the corner `c`.
    private static func curve(_ a: Point, _ c: Point, _ b: Point, _ u: Double) -> Point {
        let v = 1 - u
        return a * (v * v) + c * (2 * u * v) + b * (u * u)
    }

    /// Replaces the route with the way home: on round the loop to the junction on home's spoke,
    /// then in along the spoke.
    private mutating func headHome() {
        let R = hypot(junction.x, junction.y), u = junction / R
        var route = [pts[i]]
        var j = next(i)
        for _ in 0..<pts.count {
            if dist(pts[j], junction) < Self.turnR { break }
            route.append(pts[j])
            j = next(j)
        }
        // Coming in along the spoke already, carry straight on; off the ring, sweep onto the spoke.
        let l = route[route.count - 1], lr = l.x * u.x + l.y * u.y
        let onSpoke = abs(l.x * u.y - l.y * u.x) < 0.5 && lr > R
        if !onSpoke {
            for step in 1...6 { route.append(Self.curve(l, junction, u * (R - Self.turnR), Double(step) / 6)) }
        }
        var r = onSpoke ? lr - 2 : R - Self.turnR - 2
        while r > hypot(home.x, home.y) + 1 { route.append(u * r); r -= 2 }
        route.append(home)
        pts = route
        genre = route.map { _ in "" }
        i = 0
        lead = 0
        ending = true
    }

    private func next(_ i: Int) -> Int {
        if ending { return min(i + 1, pts.count - 1) }
        return i + 1 < pts.count ? i + 1 : loopStart
    }

    /// The point `d` meters along the route past point `i`.
    private func along(_ i: Int, _ d: Double) -> Int {
        var j = i, acc = 0.0
        for _ in 0..<pts.count where acc < d {
            let n = next(j)
            if n == j { break }
            acc += dist(pts[n], pts[j])
            j = n
        }
        return j
    }

    /// The largest change of heading along the route in the next `d` meters, in radians.
    private func turnAhead(_ i: Int, _ d: Double) -> Double {
        func heading(_ j: Int) -> Double { let v = pts[next(j)] - pts[j]; return atan2(v.y, v.x) }
        let h0 = heading(i)
        var worst = 0.0, j = i, acc = 0.0
        for _ in 0..<pts.count where acc < d {
            let n = next(j)
            if next(n) == n { break }
            acc += dist(pts[n], pts[j])
            j = n
            worst = max(worst, abs(Self.wrap(heading(j) - h0)))
        }
        return worst
    }

    private static func wrap(_ a: Double) -> Double { remainder(a, 2 * .pi) }
    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { max(lo, min(hi, v)) }

    /// How far the cart must turn to face `to`.
    private static func off(_ at: Point, _ yaw: Double, _ to: Point) -> Double { wrap(atan2(at.x - to.x, at.y - to.y) - yaw) }

    /// The steering that turns the cart in place by `err`.
    private static func turn(_ err: Double) -> Double { clamp(err * 2.5, -1, 1) }

    /// Advances progress and returns the controls that hold the cart to the route.
    ///
    /// :param dt: Seconds since the last call, for the hold at each grove.
    /// :param busy: The grove is still being read aloud; the hold lasts until it is not.
    mutating func drive(x: Double, z: Double, yaw: Double, speed: Double, dt: Double, busy: Bool) -> Controls {
        let p = Point(x, z)
        if done { return Controls() }
        if let arrive {
            if arrive == .brake {
                if abs(speed) < 0.05 { self.arrive = .face }
                return Controls()
            }
            let err = Self.off(p, yaw, .zero)
            if abs(err) < 0.04 { done = true }
            return Controls(steer: Self.turn(err))
        }
        if aligning {
            let err = Self.off(p, yaw, pts[min(1, pts.count - 1)])
            if abs(err) >= 0.25 { return Controls(steer: Self.turn(err), genre: genre[0]) }
            aligning = false
        }
        if let d = dwell {
            let s = stops[nextStop]
            switch d.phase {
            case .brake:
                if abs(speed) < 0.05 { dwell!.phase = .face }
                return Controls(genre: s.genre)
            case .face:
                let err = Self.off(p, yaw, s.sign)
                if abs(err) < 0.04 { dwell!.phase = .hold }
                return Controls(steer: Self.turn(err), genre: s.genre)
            case .hold:
                dwell!.left -= dt
                if dwell!.left <= 0 && !busy { dwell!.phase = .back }
                return Controls(genre: s.genre)
            case .back:
                let err = Self.off(p, yaw, pts[along(i, 5)])
                if abs(err) >= 0.08 { return Controls(steer: Self.turn(err), genre: s.genre) }
                dwell = nil
                nextStop = (nextStop + 1) % stops.count
                if nextStop == 0 { headHome() }
            }
        }
        var best = i, j = i
        for _ in 0..<Self.search {
            j = next(j)
            if dist(pts[j], p) < dist(pts[best], p) { best = j }
        }
        i = best
        // Home is the end of the way back: pull up there.
        let toEnd = dist(pts[pts.count - 1], p)
        if ending && i >= pts.count - 2 && toEnd < 1 {
            arrive = .brake
            return Controls()
        }
        // Distance off the route: to the segments either side of the point reached.
        func seg(_ a: Point, _ b: Point) -> Double {
            let d = b - a, len = d.x * d.x + d.y * d.y
            let u = Self.clamp(((p.x - a.x) * d.x + (p.y - a.y) * d.y) / (len == 0 ? 1 : len), 0, 1)
            return dist(p, a + d * u)
        }
        let off = min(seg(pts[i], pts[next(i)]), i > 0 ? seg(pts[i - 1], pts[i]) : .infinity)
        // A stop the cart crossed the grove past on its way to the road is the grove it set out from: skip it.
        if !joined && off < 1 {
            joined = true
            while nextStop < stops.count - 1 && i >= loopStart && stops[nextStop].k + Self.search < i { nextStop += 1 }
        }
        // Pull up at the next grove stop once progress reaches it, on the road.
        let at = ending ? nil : stops[nextStop]
        if let at, joined, i >= loopStart, (i >= at.k ? i - at.k : i - loopStart + pts.count - at.k) <= Self.search {
            dwell = (.brake, Self.dwellTime)
            return Controls(genre: at.genre)
        }
        // Look further ahead the faster the cart goes; among the trees, keep close to the way out.
        let err = Self.off(p, yaw, pts[along(i, i < lead ? 2 : Self.clamp(2.5 + 0.8 * abs(speed), 3, 6))])
        // Slow for the bends ahead, and off the centerline until it is regained.
        let bend = max(turnAhead(i, 10), abs(err))
        let hold = joined ? max(0.45, 1 - max(0, off - 0.5) / 2) : 1
        var limit = (1.2 + 3 * max(0, 1 - bend / 1.9)) * hold
        // Ease off approaching a stop, at a steady pace among the trees, and coming home.
        if let at, i >= loopStart { limit = min(limit, 0.8 + 0.35 * dist(pts[at.k], p)) }
        if i < lead { limit = min(limit, 3.2) }
        if ending && i >= pts.count - 12 { limit = min(limit, 0.8 + 0.35 * toEnd) }
        return Controls(steer: Self.clamp(err * 1.8, -1, 1), throttle: speed > limit ? 0 : 0.42, brake: false, genre: genre[i])
    }

    /// `n` points along the route ahead of the cart, `spacing` meters apart, for the lanterns.
    func ahead(_ n: Int, spacing: Double) -> [Point] {
        var j = i
        return (0..<n).map { _ in
            j = along(j, spacing)
            return pts[j]
        }
    }
}
