// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest's quests and achievements are the game's. web/tests/forestAwards.test.mjs
// works out the same fixture with the game.

import Foundation
import Testing

@testable import GutenbergKGKit
@testable import KnowledgePressUI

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
                    x: 0, z: 0, trunk: 1,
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
        @MainActor
        @Test func earningShowsOnceAndAnImportShowsNothing() async throws {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }
            let trees = ["a", "b", "c", "hamlet", "e"].map {
                """
                {"x": 0, "z": 0, "trunk": 1, "book": {"slug": "\($0)", "title": "", "book": "", "author": "", "genre": "g",
                 "genreLabel": "", "chunks": 1, "excerpt": "", "tags": []}}
                """
            }
            try Data(
                """
                {"exhibits": [{"id": "dna"}, {"id": "cart"}], "trees": [\(trees.joined(separator: ","))],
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
        }
    #endif
}
