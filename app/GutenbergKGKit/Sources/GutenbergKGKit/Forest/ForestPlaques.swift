// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest's plaques: one by each exhibit and one by the redwood, and the Wayfarer's
// Wheel, which is read the same way.

import Foundation
import simd

public struct ForestPlaque: Decodable, Sendable, Equatable {
    public let x: Float
    public let z: Float
    /// The way the board faces; nil for the Wheel, a table read from all round.
    let yaw: Float?
    public let title: String
    public let byline: String
    public let body: String
    /// The exhibit it tells of, which counts toward Curator; nil at the redwood and the Wheel.
    public let exhibit: String?

    /// :param manifest: A forest3d export's `manifest.json`.
    /// :returns: The plaques, then the Wheel's, its byline left for the rider's progress.
    public static func read(manifest: URL) throws -> [ForestPlaque] {
        struct Manifest: Decodable {
            struct Exhibit: Decodable { let id: String; let x, z: Float }
            let plaques: [ForestPlaque]
            let exhibits: [Exhibit]
        }
        let m = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifest))
        return m.plaques + m.exhibits.filter { $0.id == "wayfarer" }.map {
            ForestPlaque(x: $0.x, z: $0.z, yaw: nil, title: "The Wayfarer's Wheel", byline: "", body: wheelBody, exhibit: nil)
        }
    }

    public var isWheel: Bool { yaw == nil }

    /// Meters from the cart, for `ForestNearby`; the Wheel's card comes up closer in, at 3.5 m.
    public func distance(_ x: Float, _ z: Float) -> Float {
        hypotf(self.x - x, self.z - z) + (isWheel ? ForestNearby.readRange - 3.5 : 0)
    }

    /// Meters along a ray to the front of the board or to the Wheel's table; nil when it misses.
    public func hit(from o: SIMD3<Float>, along d: SIMD3<Float>) -> Float? {
        guard let yaw else {
            let c = SIMD3(x, 0.95, z) - o
            let along = simd_dot(c, d)
            return along > 0 && simd_length(c - d * along) < 0.9 ? along : nil
        }
        // The board, 3 m by 1.5 and leaning back a little, as an upright rectangle down to its posts' middle.
        let front = SIMD3(sinf(yaw), 0, cosf(yaw)), side = SIMD3(cosf(yaw), 0, -sinf(yaw))
        let facing = simd_dot(d, front), base = SIMD3(x, 0, z)
        guard facing < 0 else { return nil }
        let t = simd_dot(base - o, front) / facing
        let p = o + d * t
        return t > 0 && abs(simd_dot(p - base, side)) < 1.5 && (0.6...2.5).contains(p.y) ? t : nil
    }

    /// BODY in WayfarersWheel.tsx; keep the two in step.
    static let wheelBody =
        "The forest from above, in bronze: the redwood at the hub, its spoke roads, the two ring roads, "
        + "and a stud for every grove. Ride the ring (the Guided tour) and each stud lights as the tour stops "
        + "at its grove. Ride it all the way home and the little redwood turns to gold: that is the Wayfarer's "
        + "bronze. It grows with every ride. Three rides make silver; a ride in every season, gold. "
        + "A ride broken off picks up where it left off. "
        + "Each stud also rises a little every time you visit its grove or open one of its books."
}
