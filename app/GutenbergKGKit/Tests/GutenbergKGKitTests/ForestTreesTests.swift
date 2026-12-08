// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest's trees: read from an export's manifest, and the game's
// rules for which one's card is up (store.ts setNearby).

import Foundation
import Testing

@testable import GutenbergKGKit

struct ForestTreesTests {
    @Test func readsTheManifest() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(
            """
            {"home": {"x": 0}, "trees": [{"x": 3, "z": 4.5, "trunk": 0.5, "light": [8, 12], "book":
              {"slug": "republic", "title": "The Republic", "book": "Republic", "author": "Plato", "genre": "philosophy",
               "genreLabel": "Philosophy", "chunks": 1200, "excerpt": "I went down", "year": -380, "tags": []}}]}
            """.utf8
        ).write(to: url)
        let tree = try #require(try ForestTree.read(manifest: url).first)
        #expect(tree.book.slug == "republic" && tree.z == 4.5)
        #expect(tree.book.yearLabel == "380 BC")

        // 5 m from the trunk's center, toward the point, facing the trunk.
        let pose = tree.approach(fromX: 3, fromZ: 100)
        #expect(pose.x == 3 && abs(pose.z - 9.5) < 1e-4 && abs(pose.yaw) < 1e-4)
        #expect(tree.distance(pose.x, pose.z) < ForestNearby.readRange)
    }

    /// As web/tests/search.test.mjs holds the game to.
    @Test func searchIsNearestFirst() {
        func tree(_ slug: String, _ title: String, _ x: Float) -> ForestTree {
            ForestTree(
                x: x, z: 0, trunk: 0.6, light: [8, 12],
                book: .init(
                    slug: slug, title: title, book: title, author: "Plato", genre: "g", genreLabel: "G", chunks: 1,
                    excerpt: "", year: nil, tags: ["stoic"]))
        }
        let trees = [tree("far", "Fire Far", 100), tree("none", "Ice", 1), tree("near", "Fire Near", 10)]
        func found(_ q: String) -> [String] { ForestTree.search(trees, q, x: 0, z: 0).map(\.book.slug) }
        #expect(found(" FIRE ") == ["near", "far"])
        #expect(found("plato") == ["none", "near", "far"] && found("stoic").count == 3)
        #expect(found("  ").isEmpty && found("water").isEmpty)
    }

    @Test func plaquesAreClickedFromTheFront() throws {
        let json = #"{"x": 0, "z": 0, "yaw": 0, "title": "T", "byline": "B", "body": "", "exhibit": "flame"}"#
        let board = try JSONDecoder().decode(ForestPlaque.self, from: Data(json.utf8))
        #expect(board.hit(from: SIMD3(1, 1.5, 5), along: SIMD3(0, 0, -1)) == 5)
        #expect(board.hit(from: SIMD3(2, 1.5, 5), along: SIMD3(0, 0, -1)) == nil)
        #expect(board.hit(from: SIMD3(1, 1.5, 5), along: SIMD3(0, 0, 1)) == nil)
        // From behind.
        #expect(board.hit(from: SIMD3(1, 1.5, -5), along: SIMD3(0, 0, 1)) == nil)
    }

    @Test func picksTreesFromTheGroundAndFromAbove() throws {
        func tree(_ x: Float, _ z: Float) -> ForestTree {
            ForestTree(
                x: x, z: z, trunk: 0.5, light: [8, 12],
                book: .init(
                    slug: "\(Int(x)),\(Int(z))", title: "", book: "", author: "", genre: "", genreLabel: "", chunks: 1, excerpt: "",
                    year: nil, tags: []))
        }
        let trees = [tree(0, 0), tree(0, -20), tree(10, 0)]
        func pick(_ o: SIMD3<Float>, _ d: SIMD3<Float>) -> String? { ForestTree.pick(trees, from: o, along: d)?.tree.book.slug }
        // Along the ground: the nearer trunk, and nothing beside it or farther than the fog lets one see.
        #expect(pick(SIMD3(0, 2, 30), SIMD3(0, 0, -1)) == "0,0")
        #expect(pick(SIMD3(0, 2, -10), SIMD3(0, 0, -1)) == "0,-20")
        #expect(pick(SIMD3(3, 2, 30), SIMD3(0, 0, -1)) == nil)
        #expect(pick(SIMD3(0, 2, 300), SIMD3(0, 0, -1)) == nil)
        // From above, crowns 8 m wide that overlap: the nearer trunk's.
        #expect(pick(SIMD3(4, 500, 0), SIMD3(0, -1, 0)) == "0,0")
        #expect(pick(SIMD3(6, 500, 0), SIMD3(0, -1, 0)) == "10,0")
        #expect(pick(SIMD3(50, 500, 0), SIMD3(0, -1, 0)) == nil)
    }

    @Test func cardWaitsForTheCartToSlow() {
        var near = ForestNearby()
        near.update(nearest: "a", distance: 3, speed: 4, pinnedDistance: .infinity)
        #expect(near.shown == nil)
        near.update(nearest: "a", distance: 3, speed: 1, pinnedDistance: .infinity)
        #expect(near.shown == "a")
        // It stays while the cart pulls away, until out of range.
        near.update(nearest: "a", distance: 5, speed: 4, pinnedDistance: .infinity)
        #expect(near.shown == "a")
        near.update(nearest: "a", distance: 7, speed: 4, pinnedDistance: .infinity)
        #expect(near.shown == nil)
    }

    @Test func dismissedUntilAnotherTreeIsNearest() {
        var near = ForestNearby()
        near.update(nearest: "a", distance: 3, speed: 0, pinnedDistance: .infinity)
        near.dismiss()
        near.update(nearest: "a", distance: 3, speed: 0, pinnedDistance: .infinity)
        #expect(near.shown == nil)
        // E and R still work at it.
        #expect(near.inRange == "a" && near.readable == "a")
        near.update(nearest: "b", distance: 3, speed: 0, pinnedDistance: .infinity)
        near.update(nearest: "a", distance: 3, speed: 0, pinnedDistance: .infinity)
        #expect(near.shown == "a")
    }

    @Test func pinYieldsOnlyAwayFromItsTree() {
        var near = ForestNearby()
        near.pin("a")
        // Landed nearer a neighbor: the pinned tree keeps its card.
        near.update(nearest: "b", distance: 4, speed: 0, pinnedDistance: 5)
        #expect(near.shown == "a")
        near.update(nearest: nil, distance: .infinity, speed: 4, pinnedDistance: 30)
        #expect(near.shown == "a")
        near.update(nearest: "c", distance: 3, speed: 0, pinnedDistance: 30)
        #expect(near.shown == "c")
    }
}
