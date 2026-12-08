// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// What the minimap and Browse show: the manifest's `map`.

import Foundation
import simd

public struct ForestMap: Decodable, Sendable {
    /// Where a jump puts the cart.
    public struct Stand: Decodable, Sendable {
        public let x, z, yaw: Float
        public init(x: Float, z: Float, yaw: Float) { (self.x, self.z, self.yaw) = (x, z, yaw) }
    }

    public struct Grove: Decodable, Sendable {
        /// The kind of tree that grows there.
        public struct Kind: Decodable, Sendable { public let common, latin: String }

        public let genre, label, color: String
        /// Nil in an export from before Browse.
        public let tree: Kind?
        public let x, z, radius: Float
        public let stand: Stand
    }

    public struct Exhibit: Decodable, Sendable {
        public let id, label: String
        public let x, z: Float
        public let stand: Stand
    }

    /// The ring roads' radii.
    public let rings: [Float]
    public let groves: [Grove]
    public let exhibits: [Exhibit]
    /// Meters from the redwood to the map's edge, round the farthest grove. The game's map goes on to
    /// the edge of the world.
    public let reach: Float

    /// Where to watch fireworks from (exhibits.ts fireworksView): the landing field, open all round, facing the redwood.
    public var fireworksView: Stand? {
        exhibits.first { $0.id == "landing" }.map { Stand(x: $0.stand.x, z: $0.stand.z, yaw: atan2f($0.stand.x, $0.stand.z)) }
    }

    private struct Redwood: Decodable { let height, baseRadius: Float }
    private let redwood: Redwood?

    private enum Key: CodingKey { case map, rings, groves, exhibits, redwood }

    /// Reads a manifest; throws for an export from before the minimap.
    public init(from decoder: any Decoder) throws {
        let manifest = try decoder.container(keyedBy: Key.self)
        let map = try manifest.nestedContainer(keyedBy: Key.self, forKey: .map)
        rings = try map.decode([Float].self, forKey: .rings)
        groves = try map.decode([Grove].self, forKey: .groves)
        exhibits = try map.decode([Exhibit].self, forKey: .exhibits)
        redwood = try manifest.decodeIfPresent(Redwood.self, forKey: .redwood)
        reach = groves.map { max(abs($0.x), abs($0.z)) + $0.radius }.max() ?? 1
    }

    /// :param manifest: A forest3d export's `manifest.json`.
    public init(manifest: URL) throws { self = try JSONDecoder().decode(Self.self, from: Data(contentsOf: manifest)) }

    /// Meters along a ray to the redwood's trunk, up to its crown (CorpusRedwood.tsx); nil when it misses.
    public func redwoodHit(from o: SIMD3<Float>, along d: SIMD3<Float>) -> Float? {
        let flat = d.x * d.x + d.z * d.z
        guard let redwood, flat > 0 else { return nil }
        // Where the ray passes nearest the trunk's middle.
        let t = -(o.x * d.x + o.z * d.z) / flat, p = o + d * t, up = p.y / (redwood.height * 0.6)
        return t > 0 && (0...1).contains(up) && hypotf(p.x, p.z) < redwood.baseRadius * (1 - 0.65 * up) ? t : nil
    }

    /// A place on a map of this size, north (-z) up; one past the edge is at the edge.
    public func point(_ x: Float, _ z: Float, size: CGFloat) -> CGPoint {
        func along(_ v: Float) -> CGFloat { CGFloat(min(max(v / reach, -1), 1) + 1) / 2 * size }
        return CGPoint(x: along(x), y: along(z))
    }
}
