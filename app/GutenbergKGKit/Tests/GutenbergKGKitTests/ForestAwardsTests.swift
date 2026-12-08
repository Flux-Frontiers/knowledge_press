// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest's quests and achievements are the game's. web/tests/forestAwards.test.mjs
// works out the same fixture with the game.

import Foundation
import SwiftUI
import Testing

@testable import GutenbergKGKit
@testable import KnowledgePressUI
#if os(macOS)
    @testable import NativeForest
#endif

struct ForestAwardsTests {
    private struct Fixture: Decodable {
        struct Quest: Decodable, Equatable { let id, title, hint: String }
        struct Book: Decodable {
            let slug, title, author, genre: String
            let tags, done: [String]
        }
        struct Case: Decodable {
            let progress: ForestProgress
            let season: String
            let species: Int
            let totals: ForestTrack.Totals
            let quests: [String]
            let tracks: [ForestTrack]
        }
        let quests: [Quest]
        let books: [Book]
        let cases: [Case]
    }

    @Test func awardsAreTheGames() throws {
        let url = try #require(Bundle.module.url(forResource: "Fixtures/forest_awards", withExtension: "json"))
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        let quests = ForestQuest.all(
            fixture.books.map {
                ForestTree(
                    x: 0, z: 0, trunk: 1, light: [8, 12],
                    book: .init(
                        slug: $0.slug, title: $0.title, book: "", author: $0.author, genre: $0.genre, genreLabel: "",
                        chunks: 0, excerpt: "", year: nil, tags: $0.tags))
            })
        #expect(quests.map { Fixture.Quest(id: $0.id, title: $0.title, hint: $0.hint) } == fixture.quests)
        for book in fixture.books {
            var p = ForestProgress()
            p.press(book.slug, night: false)
            #expect(quests.filter { $0.done(p, "winter") }.map(\.id) == book.done, "\(book.slug)")
        }
        #expect(fixture.cases.count == 7)
        for c in fixture.cases {
            #expect(quests.filter { $0.done(c.progress, c.season) }.map(\.id) == c.quests)
            #expect(ForestTrack.all(c.progress, species: c.species, of: c.totals) == c.tracks)
        }
    }

    #if os(macOS)
        /// Every lap shows until it is full grown.
        @Test func theWheelsRedwoodGrowsWithEachLap() {
            let heights = (0...13).map { WheelLook.redwoodHeight($0, full: 0.386) }
            #expect(zip(heights, heights.dropFirst().dropLast()).allSatisfy { $1 - $0 > 0.01 })
            #expect(heights[12] == heights[13] && abs(heights[12] - 0.386) < 1e-5)
            let tree = WheelLook.redwood(height: 0.2, at: .zero)
            #expect(tree.pos.allSatisfy { $0.y >= 0 && $0.y <= 0.2001 } && tree.normal.allSatisfy { $0.x.isFinite })
        }

        /// wheelMap.ts studSize: 2 cm flat, 14 cm at the most.
        @Test func studsGrowAsTheGames() {
            let sizes = [0, 4, 100, 900].map(WheelLook.studScale)
            for (size, want) in zip(sizes, [(1, 0.02), (1.16, 0.044), (1.8, 0.14), (1.8, 0.14)] as [(Float, Float)]) {
                #expect(abs(size.r - want.0) < 1e-5 && abs(size.h * 0.02 - want.1) < 1e-5)
            }
        }

        @MainActor
        @Test func earningShowsOnceAndAnImportShowsNothing() async throws {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }
            let trees = ["a", "b", "c", "hamlet", "e"].map {
                """
                {"x": 0, "z": 0, "trunk": 1, "light": [8, 12], "book": {"slug": "\($0)", "title": "", "book": "", "author": "", "genre": "g",
                 "genreLabel": "", "chunks": 1, "excerpt": "", "tags": []}}
                """
            }
            try Data(
                """
                {"exhibits": [{"id": "dna", "x": 0, "z": 0}, {"id": "cart", "x": 0, "z": 0}], "plaques": [], "trees": [\(trees.joined(separator: ","))],
                 "chunks": [{"genre": "g", "species": "oak", "x": 0, "z": 0, "radius": 26}]}
                """.utf8
            ).write(to: dir.appendingPathComponent("manifest.json"))
            func host(web: String) throws -> NativeForestHost {
                try #require(
                    NativeForestHost(
                        root: dir, file: ForestProgressFile(url: dir.appendingPathComponent("\(UUID().uuidString)/p.json")),
                        readWeb: { [WebForestSave.progressKey: web] }))
            }

            let played = try host(web: #"{"library": ["a", "b", "c", "hamlet"]}"#)
            await played.importWeb()
            #expect(played.progress.quests == ["three", "hamlet"])
            #expect(played.award == nil && played.questDone == nil)
            #expect(played.hint?.id == "stoic")
            // Asked for a tree, the forest opens there and not on its start screen.
            #expect(played.starting)
            // What lies over the forest leaves its size alone.
            #expect(NSHostingController(rootView: NativeForestView(host: played)).sizeThatFits(in: .zero) == .zero)
            played.show(tree: "a")
            #expect(!played.starting)

            // Two visits and a reading; a book with no tree here counts for no grove.
            let read = try host(web: #"{"groveVisits": {"g": 2}, "reads": {"a": 1, "gone": 5}}"#)
            await read.importWeb()
            #expect(read.awards.tally(read.progress) == ["g": 3])

            // One kind of tree here, so the first book is Botanist's gold.
            let new = try host(web: "")
            new.press("a")
            #expect(new.award?.title == "Botanist" && new.award?.tier == .gold && new.questDone == nil)
            new.closeAward()
            new.press("b")
            #expect(new.award == nil)
            new.press("c")
            #expect(new.award?.title == "Reader" && new.questDone == "Quest done · First impressions · 1 of 13")
            #expect(new.progress.quests == ["three"])

            // Starting over erases it, and the web forest's save does not bring it back.
            played.startOver()
            await played.importWeb()
            #expect(played.progress == ForestProgress())

            // A moot token set in the web forest comes along.
            let guarded = try host(web: #"{"library": [], "preferences": {"mootToken": "t"}}"#)
            var token = ""
            guarded.onWebToken = { token = $0 }
            await guarded.importWeb()
            #expect(token == "t")
        }
    #endif
}
