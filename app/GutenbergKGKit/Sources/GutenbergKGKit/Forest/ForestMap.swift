// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// What the minimap shows: the manifest's `map`.

import Foundation

public struct ForestMap: Decodable, Sendable {
    /// Where a jump puts the cart.
    public struct Stand: Decodable, Sendable {
        public let x, z, yaw: Float
        public init(x: Float, z: Float, yaw: Float) { (self.x, self.z, self.yaw) = (x, z, yaw) }
    }

    public struct Grove: Decodable, Sendable {
        public let genre, label, color: String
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

    private enum Key: CodingKey { case map, rings, groves, exhibits }

    /// Reads a manifest; throws for an export from before the minimap.
    public init(from decoder: any Decoder) throws {
        let manifest = try decoder.container(keyedBy: Key.self)
        let map = try manifest.nestedContainer(keyedBy: Key.self, forKey: .map)
        rings = try map.decode([Float].self, forKey: .rings)
        groves = try map.decode([Grove].self, forKey: .groves)
        exhibits = try map.decode([Exhibit].self, forKey: .exhibits)
        reach = groves.map { max(abs($0.x), abs($0.z)) + $0.radius }.max() ?? 1
    }

    /// :param manifest: A forest3d export's `manifest.json`.
    public init(manifest: URL) throws { self = try JSONDecoder().decode(Self.self, from: Data(contentsOf: manifest)) }

    /// A place on a map of this size, north (-z) up; one past the edge is at the edge.
    public func point(_ x: Float, _ z: Float, size: CGFloat) -> CGPoint {
        func along(_ v: Float) -> CGFloat { CGFloat(min(max(v / reach, -1), 1) + 1) / 2 * size }
        return CGPoint(x: along(x), y: along(z))
    }
}
