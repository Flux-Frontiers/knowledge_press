// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// A book read aloud chapter after chapter: the web forest's cases (web/tests/bookReading.test.mjs)
// and what happens between two chapters, where the app has to wait for the next.

import Foundation
import GutenbergKGKit
import Testing

@testable import KnowledgePressUI

@MainActor
@Suite("Book read aloud")
struct BookReadingTests {
    private let speaker = SilentSpeaker()
    private let reading: BookReading

    init() { reading = BookReading(voice: ReadAloud(speaker: speaker)) }

    nonisolated private static func chapter(_ id: String) throws -> ChapterContent {
        let all = [
            "1": #"{"title": "Chapter I", "text": "It began.\n\nIt went on.", "next_id": "2"}"#,
            "2": #"{"title": "Chapter II", "text": "It ended.", "prev_id": "1"}"#,
        ]
        guard let json = all[id] else { throw CocoaError(.fileNoSuchFile) }
        return try JSONDecoder().decode(ChapterContent.self, from: Data(json.utf8))
    }

    private func start(chapter: @escaping (String) async throws -> ChapterContent = { try Self.chapter($0) }) throws {
        reading.read(
            .init(key: "g/tale", title: "A Tale", goesOn: true, voice: { (nil, 1) }, chapter: chapter),
            sectionId: "1", content: try Self.chapter("1"), from: 0)
    }

    /// Says the rest of the chapter.
    private func finishChapter() {
        let count = speaker.said.count
        speaker.finish()
        if speaker.said.count > count { finishChapter() }
    }

    /// Lets a chapter's load come in.
    private func settle(until done: () -> Bool = { false }) async {
        for _ in 0..<200 where !done() { try? await Task.sleep(for: .milliseconds(1)) }
    }

    @Test("a book goes on to its next chapter by itself, telling each block, and ends with the last")
    func goesOn() async throws {
        var told: [String] = []
        reading.onBlock = { told.append("\($0.sectionId):\($1)") }
        try start()
        #expect(reading.at?.chapterTitle == "Chapter I" && reading.state == .playing && reading.goesOn)
        finishChapter()
        // The next chapter is still to load.
        #expect(reading.state == .playing)
        await settle { reading.at?.sectionId == "2" }
        #expect(reading.at?.chapterTitle == "Chapter II" && speaker.said.last?.text == "It ended.")
        finishChapter()
        #expect(reading.at == nil && reading.state == .idle && !reading.goesOn)
        #expect(told.first == "1:0" && told.contains("1:1") && told.last?.hasPrefix("2:") == true)
    }

    @Test("stopped between two chapters, the next is not read")
    func stopsBetween() async throws {
        try start()
        finishChapter()
        let count = speaker.said.count
        reading.stop()
        await settle()
        #expect(reading.at == nil && speaker.said.count == count)
    }

    @Test("paused between two chapters, the next waits to be asked for", arguments: [true, false])
    func pausesBetween(loaded: Bool) async throws {
        try start()
        finishChapter()
        let count = speaker.said.count
        reading.pause()
        #expect(reading.state == .paused)
        if loaded { await settle() }
        #expect(speaker.said.count == count)
        reading.resume()
        await settle { speaker.said.count > count }
        #expect(reading.state == .playing && reading.at?.sectionId == "2")
    }

    @Test("a chapter that will not load ends the reading")
    func failsToLoad() async throws {
        try start { _ in throw CocoaError(.fileNoSuchFile) }
        finishChapter()
        await settle { reading.at == nil }
        #expect(reading.state == .idle)
    }

    @Test("pause holds the sentence, and stop forgets the book")
    func pauseAndStop() throws {
        try start()
        reading.toggle()
        #expect(reading.state == .paused && speaker.paused == 1)
        reading.toggle()
        #expect(reading.state == .playing && speaker.resumed == 1)
        let count = speaker.said.count
        reading.stop()
        #expect(reading.at == nil && reading.block == -1 && speaker.said.count == count)
    }
}
