// What the movie maker's map shows of an export, the things a camera can look at, and ready-made paths.

import AppKit
import Foundation
import NativeForest
import simd

struct Places {
    struct Grove { let label: String; let color: NSColor; let at: SIMD2<Float>; let radius: CGFloat }
    /// Something to look at: its name and the middle of it.
    struct Sight: Hashable { let name: String; let at: SIMD3<Float> }

    let world: Float
    let redwood: Float
    let home: (x: Float, z: Float, yaw: Float)
    private(set) var groves: [Grove] = []
    private(set) var trees: [SIMD2<Float>] = []
    private(set) var roads: [(SIMD2<Float>, SIMD2<Float>)] = []
    private(set) var ring: [SIMD2<Float>] = []
    private(set) var exhibits: [Sight] = []
    var sights: [Sight] { [Sight(name: "Redwood", at: [0, redwood * 0.4, 0]), Sight(name: "Redwood's top", at: [0, redwood, 0])] + exhibits }

    init(_ export: ForestExport) throws {
        let data = try Data(contentsOf: export.dir.appendingPathComponent("manifest.json"))
        let m = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        func list(_ v: Any?) -> [[String: Any]] { v as? [[String: Any]] ?? [] }
        func f(_ d: [String: Any], _ k: String) -> Float { Float(d[k] as? Double ?? 0) }
        func xz(_ d: [String: Any]) -> SIMD2<Float> { SIMD2(f(d, "x"), f(d, "z")) }
        world = f(m, "worldRadius")
        redwood = f(m["redwood"] as? [String: Any] ?? [:], "height")
        home = export.home
        let tour = m["tour"] as? [String: Any] ?? [:], map = m["map"] as? [String: Any] ?? [:]
        let names = Dictionary(list(tour["groves"]).map { ($0["genre"] as? String ?? "", $0) }) { a, _ in a }
        groves = list(m["chunks"]).map { c in
            let g = names[c["genre"] as? String ?? ""] ?? [:]
            return Grove(label: g["label"] as? String ?? "", color: NSColor(hex: g["color"] as? String ?? "#448844"), at: xz(c), radius: CGFloat(f(c, "radius")))
        }
        trees = list(m["trees"]).map(xz)
        roads = (tour["roads"] as? [[Double]] ?? []).map { (SIMD2(Float($0[0]), Float($0[1])), SIMD2(Float($0[2]), Float($0[3]))) }
        ring = (tour["ring"] as? [[Double]] ?? []).map { SIMD2(Float($0[0]), Float($0[1])) }
        exhibits = list(map["exhibits"]).map { Sight(name: $0["label"] as? String ?? "", at: [f($0, "x"), 3, f($0, "z")]) }
    }

    /// Paths to start from: each changes a shot's points, duration and loop and leaves the rest.
    var paths: [(name: String, make: (inout Shot) -> Void)] {
        let crown = SIMD3<Float>(0, redwood * 0.4, 0), top = redwood, world = world, ring = ring, home = home
        /// Places on a circle round the redwood.
        func circle(_ turns: Float, _ n: Int, _ radius: (Float) -> Float, _ height: (Float) -> Float, look: (Float) -> SIMD3<Float>) -> [Shot.Point] {
            (0..<n).map { i in
                let u = Float(i) / Float(n), a = u * turns * 2 * .pi
                return Shot.Point(at: [sinf(a) * radius(u), height(u), cosf(a) * radius(u)], look: .target, target: look(u))
            }
        }
        return [
            ("Round the redwood", { s in
                s.points = circle(1, 8, { _ in 50 }, { 12 + 8 * sinf($0 * 2 * .pi) }, look: { _ in crown })
                (s.duration, s.loop) = (24, true)
            }),
            ("Up the redwood", { s in
                s.points = circle(1.6, 12, { 34 - 12 * $0 }, { 2 + (top + 12) * $0 }, look: { [0, 8 + (top - 14) * $0, 0] })
                (s.duration, s.loop) = (24, false)
            }),
            ("In over the trees", { s in
                s.points = [
                    Shot.Point(at: [-world * 0.75, 75, world * 0.75]), Shot.Point(at: [-world * 0.4, 48, world * 0.5]),
                    Shot.Point(at: [-40, 30, 75], look: .target, target: crown), Shot.Point(at: [-12, 5, 32], look: .target, target: crown),
                ]
                (s.duration, s.loop) = (20, false)
            }),
            ("Along the ring road", { s in
                s.points = stride(from: 0, to: ring.count - 8, by: 16).map { Shot.Point(at: [ring[$0].x, 3.5, ring[$0].y]) }
                (s.duration, s.loop) = (75, true)
            }),
            ("Crane up from home", { s in
                let back = SIMD3<Float>(sinf(home.yaw), 0, cosf(home.yaw)), from = SIMD3<Float>(home.x, 1.7, home.z) + back * 8
                s.points = [Shot.Point(at: from, look: .target, target: [0, 6, 0]), Shot.Point(at: from + [0, 22, 0] + back * 12, look: .target, target: crown),
                            Shot.Point(at: from + [0, 85, 0] + back * 70, look: .target, target: crown)]
                (s.duration, s.loop) = (14, false)
            }),
        ]
    }
}

extension NSColor {
    convenience init(hex: String) {
        let n = UInt32(hex.dropFirst(), radix: 16) ?? 0x888888
        self.init(srgbRed: CGFloat(n >> 16 & 255) / 255, green: CGFloat(n >> 8 & 255) / 255, blue: CGFloat(n & 255) / 255, alpha: 1)
    }
}
