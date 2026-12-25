// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Reading the diarist from a question, and reading a long day in order.

import Foundation
import Testing

@testable import GutenbergKGKit

@Suite struct DiaryQueryTests {

    @Test func aNamedDiaristIsAFilterAndLeavesTheText() {
        let asked = DiaryQuery("How did Evelyn's son Richard die?")
        #expect(asked.author == "John Evelyn")
        #expect(asked.text == "How did son Richard die?")
        #expect(DiaryQuery("What did Samuel Pepys’ wife say?").text == "What did wife say?")
    }

    @Test(arguments: [
        "descriptions of the Great Fire of London", "What did Pepys think of Evelyn?", "Pepys", "",
    ])
    func otherQuestionsAreSearchedAsWritten(question: String) {
        let asked = DiaryQuery(question)
        #expect(asked.author == nil)
        #expect(asked.text == question)
    }

    @Test func anAuthorNarrowsAScope() {
        var scope = PassageScope(genre: "diaries", book: "The Diary")
        scope.author = "John Evelyn"
        #expect(scope.condition(table: "p").hasSuffix("AND p.author = ?"))
        #expect(scope.bindings == ["diaries", "The Diary", "The Diary", "John Evelyn"])
        #expect(PassageScope(genre: "diaries").bindings == ["diaries"])
    }
}

private let packsPath = ProcessInfo.processInfo.environment["GUTENBERG_PACKS"]

@Suite(.enabled(if: packsPath != nil, "set GUTENBERG_PACKS to a built corpus"))
struct DiaryPackTests {
    private func packs() throws -> CorpusPacks {
        try CorpusPacks(directory: URL(fileURLWithPath: try #require(packsPath), isDirectory: true))
    }

    /// The coronation has fifteen parts, and part 10 was read after part 1.
    @Test func aLongDayIsReadInOrder() throws {
        let diaries = try packs().packs.first { $0.isDiaries }
        let entry = try diaries?.diaryEntry(kgName: "pepys-complete", timestamp: "1661-04-23T00:00")
        let text = try #require(entry?.text)
        let crown = try #require(text.range(of: "with his crown on, and his sceptre"))
        let broil = try #require(text.range(of: "got hold of the canopy"))
        let evening = try #require(text.range(of: "Here we staid upon the leads"))
        #expect(crown.lowerBound < broil.lowerBound)
        #expect(broil.lowerBound < evening.lowerBound)
    }

    /// Asked with his name, the answer comes from his diary and not Pepys's.
    @Test func aNamedDiaristIsSearchedAlone() async throws {
        let found = try await LocalRetrieval(packs: try packs()).retrieve(
            RetrievalRequest(query: "What did Evelyn see of the Great Fire of London?", k: 10))
        let diary = found.hits.filter { $0.timestamp != nil }
        #expect(!diary.isEmpty)
        #expect(diary.allSatisfy { $0.author == "John Evelyn" })
    }

    /// In the whole library, a question about Pepys is answered from his diary.
    @Test func aNamedDiaristLeavesTheBooksOut() async throws {
        let retrieval = LocalRetrieval(packs: try packs())
        let question = "When did the Great Fire of London begin, and what did Pepys see of it?"
        let found = try await retrieval.retrieve(RetrievalRequest(query: question, k: 10))
        #expect(!found.hits.isEmpty)
        #expect(found.hits.allSatisfy { $0.author == "Samuel Pepys" })

        // The reader's own choice of the books stands.
        let books = try await retrieval.retrieve(
            RetrievalRequest(query: question, corpus: "gutenberg", k: 10))
        #expect(!books.hits.isEmpty)
        #expect(books.hits.allSatisfy { $0.timestamp == nil })
    }

    /// Boswell also wrote a book in the library, so the books stay in.
    @Test func aDiaristWithABookKeepsTheBooks() async throws {
        let found = try await LocalRetrieval(packs: try packs()).retrieve(
            RetrievalRequest(query: "What did Boswell say of Johnson's fear of death?", k: 10))
        #expect(found.hits.contains { $0.timestamp == nil })
    }
}
