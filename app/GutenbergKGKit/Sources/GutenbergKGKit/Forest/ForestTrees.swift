// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest's book trees, and which one's card is up.
//
// The trees come from the `manifest.json` the forest3d export writes. The card's rules are the
// game's (web/src/game/store.ts setNearby, forest.ts treeApproach). No Metal here, so Browse can
// ask which books have a tree without loading the forest, and the rules can be tested.

import Foundation

/// One book's tree.
public struct ForestTree: Decodable, Sendable, Equatable {
    public struct Book: Decodable, Sendable, Equatable {
        public let slug: String
        public let title: String
        public let book: String
        public let author: String
        public let genre: String
        public let genreLabel: String
        public let chunks: Int
        public let excerpt: String
        public let year: Int?
        public let tags: [String]

        /// The year as the game writes it (timeline.ts yearLabel): 1913, AD 180, 380 BC.
        public var yearLabel: String? {
            year.map { $0 < 0 ? "\(-$0) BC" : $0 < 1000 ? "AD \($0)" : String($0) }
        }

        /// Whether the book answers a search (forest.ts bookMatchesQuery).
        ///
        /// :param q: Trimmed, lower case and not empty.
        func answers(_ q: String) -> Bool {
            [title, author, genreLabel, genre, excerpt].contains { $0.lowercased().contains(q) } || tags.contains { $0.contains(q) }
        }
    }

    public let x: Float
    public let z: Float
    /// The trunk's radius, meters.
    public let trunk: Float
    /// How far its wood reaches from the trunk, with a tenth over, and its height, meters.
    let light: [Float]
    public let book: Book

    /// :param manifest: A forest3d export's `manifest.json`.
    public static func read(manifest: URL) throws -> [ForestTree] {
        struct Manifest: Decodable { let trees: [ForestTree] }
        return try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifest)).trees
    }

    public func distance(_ x: Float, _ z: Float) -> Float { hypotf(self.x - x, self.z - z) }

    /// The trees answering a search, nearest to a point first (forest.ts searchTrees).
    public static func search(_ trees: [ForestTree], _ query: String, x: Float, z: Float) -> [ForestTree] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        return trees.filter { $0.book.answers(q) }.sorted { $0.distance(x, z) < $1.distance(x, z) }
    }

    /// The tree a ray points at (forest.ts pickTree); from above, the one whose trunk is nearest
    /// to where the ray comes down through the crowns.
    ///
    /// :returns: The tree and the meters to it.
    public static func pick(_ trees: [ForestTree], from o: SIMD3<Float>, along d: SIMD3<Float>) -> (tree: ForestTree, away: Float)? {
        if d.y < -0.5 {
            let under = trees.compactMap { tree -> (tree: ForestTree, away: Float, off: Float)? in
                // Most of a crown is about this high.
                let t = (tree.light[1] * 0.7 - o.y) / d.y, off = tree.distance(o.x + d.x * t, o.z + d.z * t)
                return t > 0 && off < tree.light[0] ? (tree, t, off) : nil
            }
            return under.min { $0.off < $1.off }.map { ($0.tree, $0.away) }
        }
        let a = d.x * d.x + d.z * d.z
        // Past this the fog hides it.
        var best: (tree: ForestTree, away: Float)?, nearest: Float = 200
        func hit(_ tree: ForestTree, radius r: Float, _ y: ClosedRange<Float>) {
            let fx = o.x - tree.x, fz = o.z - tree.z, c = fx * fx + fz * fz - r * r, b = fx * d.x + fz * d.z
            // From inside a crown it does not count, or one overhead would take every click.
            guard c >= 0, b * b >= a * c else { return }
            let t = (-b - sqrtf(b * b - a * c)) / a
            if t >= 0, t < nearest, y.contains(o.y + d.y * t) { (best, nearest) = ((tree, t), t) }
        }
        for tree in trees where a > 1e-9 {
            let h = tree.light[1]
            hit(tree, radius: max(0.6, tree.trunk * 1.6), 0...h)
            hit(tree, radius: min(5, 1 + h * 0.2), h * 0.3...h * 1.05)
        }
        return best
    }

    /// A pose a few meters from the tree on the side facing a point, looking at the trunk.
    public func approach(fromX: Float, fromZ: Float) -> (x: Float, z: Float, yaw: Float) {
        let dx = fromX - x, dz = fromZ - z
        let d = hypotf(dx, dz)
        // Inside the read range.
        let k = d > 0 ? (trunk + 4.5) / d : 0
        return (x + dx * k, z + dz * k, atan2f(dx * k, dz * k))
    }
}

/// Which tree's card is up as the cart drives.
public struct ForestNearby: Equatable, Sendable {
    /// Meters from a trunk within which its book can be pressed.
    public static let readRange: Float = 6.8
    /// A card comes up only below this speed, m/s: roads pass within 3 m of trunks.
    static let cardSpeed: Float = 1.5

    /// The tree the app went to, whose card stays up until the cart pulls up at another.
    public private(set) var pinned: String?
    private var nearest: String?
    /// The nearest tree, when its book can be pressed from here: what E presses, card or no card.
    public private(set) var inRange: String?
    private var card: String?
    private var dismissed: String?

    public init() {}

    /// The tree whose card is up.
    public var shown: String? { pinned ?? (card == dismissed ? nil : card) }

    /// The tree whose book R opens: the one whose card is up, else the nearest in range.
    public var readable: String? { shown ?? inRange }

    public mutating func pin(_ slug: String?) { pinned = slug }

    /// Puts the card away until another tree is nearest.
    public mutating func dismiss() {
        if pinned != nil { pinned = nil } else { dismissed = nearest }
    }

    /// :param slug: The nearest tree, or nil with none near.
    /// :param distance: Meters to it.
    /// :param speed: The cart's, m/s.
    /// :param pinnedDistance: Meters to the pinned tree; infinity when none is pinned.
    public mutating func update(nearest slug: String?, distance: Float, speed: Float, pinnedDistance: Float) {
        let changed = slug != nearest
        inRange = distance < Self.readRange ? slug : nil
        let next: String? =
            inRange == nil ? nil
            : !changed && card != nil ? card
            : abs(speed) < Self.cardSpeed ? slug : nil
        // A pin yields when the cart pulls up at a different tree, away from the pinned one.
        if next != nil, next != card, next != pinned, pinnedDistance >= Self.readRange { pinned = nil }
        if changed { dismissed = nil }
        nearest = slug
        card = next
    }
}

/// The groves, and which one the cart is in (Player.tsx).
public struct ForestGroves: Sendable {
    struct Grove: Decodable, Sendable {
        let genre: String
        /// The kind of tree its books are.
        let species: String
        let x: Float
        let z: Float
        /// Meters to the edge of its farthest crowns, 6 m past the grove's own edge (forest.ts).
        let radius: Float

        /// Meters from the grove's edge; negative inside it.
        func outside(_ x: Float, _ z: Float, edge: Float = 1) -> Float {
            hypotf(self.x - x, self.z - z) - (radius - 6) * edge
        }
    }

    let groves: [Grove]
    /// How many exhibits there are to read about.
    let exhibits: Int
    /// The grove last arrived in; nil once the cart is well clear of them all.
    private var last: String?

    /// :param manifest: A forest3d export's `manifest.json`.
    public init(manifest: URL) throws {
        struct Manifest: Decodable {
            struct Exhibit: Decodable { let id: String }
            let chunks: [Grove]
            let exhibits: [Exhibit]
        }
        let m = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifest))
        groves = m.chunks
        // The export lists these with the exhibits; the game does not count them.
        exhibits = m.exhibits.count { !["wayfarer", "redwood", "cart", "flyover"].contains($0.id) }
    }

    /// :returns: The grove the cart has just arrived in. The same one counts again only after the
    ///     cart has been well clear of every grove, or in another.
    public mutating func arrival(_ x: Float, _ z: Float) -> String? {
        if groves.allSatisfy({ $0.outside(x, z, edge: 1.25) > 0 }) { last = nil }
        guard let genre = groves.first(where: { $0.outside(x, z) < 0 })?.genre, genre != last else { return nil }
        last = genre
        return genre
    }
}
