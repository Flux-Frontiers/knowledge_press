// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import Foundation
    import Testing

    @testable import GutenbergKGKit
    @testable import KnowledgePressUI

    /// Moots read as the game reads them (web/tests/moots.test.mjs works out the fixture), and play
    /// turn by turn.
    @MainActor
    struct ForestMootsTests {
        private func fixture() throws -> [String: Any] {
            let url = try #require(Bundle.module.url(forResource: "forest_moots", withExtension: "json", subdirectory: "Fixtures"))
            return try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        }

        private func moot(_ pack: Any?) throws -> Moot {
            try JSONDecoder().decode(Moot.self, from: JSONSerialization.data(withJSONObject: try #require(pack)))
        }

        @Test func mootsReadAsInTheGame() throws {
            let f = try fixture(), m = try moot(f["pack"])
            for bad in try #require(f["bad"] as? [Any]) { #expect(throws: DecodingError.self) { try moot(bad) } }
            #expect(m.trees.map(\.voice) == [AuthorVoice(gender: .female, accent: "en-GB"), AuthorVoice(gender: nil, accent: nil)])
            #expect(m.turns[0].cites.map(\.name) == ["s1 chunk:1"])
            let turns = try #require(f["turns"] as? [[String: Any]])
            #expect(m.turns.map(\.turn) == turns.compactMap { $0["turn"] as? Int })
            for (turn, want) in zip(m.turns, turns) {
                let spans = try #require(want["spans"] as? [[String: Any]]).map { s in
                    let kind = s["kind"] as? String
                    return Moot.Span(
                        text: s["text"] as? String ?? "",
                        kind: kind == "name" ? .name(s["side"] as? Int ?? -1) : kind == "quote" ? .quote : kind == "tag" ? .tag : .plain)
                }
                #expect(Moot.mark(turn.text, names: m.trees.map(\.title)) == spans)
                #expect(Moot.spoken(turn.text) == want["spoken"] as? String)
                #expect(Moot.readingTime(turn.text) == want["ms"] as? Int)
            }
        }

        @Test func aMootCutsOffABookOnlyWhileItPlays() throws {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }
            try Data(
                #"""
                {"exhibits": [], "plaques": [], "chunks": [], "trees": [{"x": 0, "z": 0, "trunk": 1, "light": [8, 12], "book": {"slug": "a",
                 "title": "", "book": "", "author": "", "genre": "g", "genreLabel": "", "chunks": 1, "excerpt": "", "tags": []}}]}
                """#.utf8
            ).write(to: dir.appendingPathComponent("manifest.json"))
            let host = try #require(NativeForestHost(root: dir, file: nil, readWeb: { [:] }))
            let book = BookReading(voice: ReadAloud(speaker: SilentSpeaker()))
            host.listening = book
            let chapter = try JSONDecoder().decode(ChapterContent.self, from: Data(#"{"title": "I", "text": "It began."}"#.utf8))
            book.read(.init(key: "g/", title: "", goesOn: true, voice: { (nil, 1) }, chapter: { _ in chapter }), sectionId: "1", content: chapter, from: 0)
            func play() throws { host.play(MootPlayer(try moot(try fixture()["pack"]), speaker: SilentSpeaker()), as: "m") }
            try play()
            #expect(book.state == .paused)
            host.closeMoots()
            #expect(book.state == .playing)
            // One the listener paused stays so.
            book.pause()
            try play()
            host.closeMoots()
            #expect(book.state == .paused)
            host.exit()
            #expect(book.at == nil)
        }

        @Test func aMootPlaysTurnByTurn() throws {
            let name = "moots-\(UUID().uuidString)", defaults = try #require(UserDefaults(suiteName: name))
            defer { defaults.removePersistentDomain(forName: name) }
            let voice = SilentSpeaker(), p = MootPlayer(try moot(try fixture()["pack"]), speaker: voice, defaults: defaults)
            var sides: [Int] = []
            p.onSpeaker = { sides.append($0) }
            p.play()
            #expect(voice.said.count == 1 && p.playing)
            voice.finish()
            #expect(p.shown == 2 && sides == [0, 1])
            // Paused, the turn is said again from its start.
            p.pause()
            #expect(!p.playing && p.shown == 2)
            p.play()
            #expect(voice.said.count == 3 && voice.said[1].text == voice.said[2].text)
            // Something else takes the voice.
            voice.interrupt()
            #expect(!p.playing && p.shown == 2)
            p.play()
            p.next()
            voice.finish()
            #expect(p.over && !p.playing && p.shown == 3)
            p.toggle()
            #expect(p.shown == 1 && p.playing && !p.over)
            // Silent, nothing more is said; the choice is kept.
            let said = voice.said.count
            p.toggleAloud()
            p.next()
            #expect(voice.said.count == said && p.playing)
            p.pause()
            #expect(!MootPlayer(p.moot, speaker: voice, defaults: defaults).aloud)
        }

        /// Answers when the test says so.
        private actor SlowWorker: MootWorker {
            private(set) var stopped: [String] = []
            private var asked: CheckedContinuation<[String: Any], any Error>?
            private var waiting: CheckedContinuation<Void, Never>?

            private func ask<T: Decodable>() async throws -> T {
                let answer: [String: Any] = try await withCheckedThrowingContinuation {
                    asked = $0
                    waiting?.resume()
                    waiting = nil
                }
                return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: answer))
            }
            func startMoot(books: [String], topic: String, turns: Int) async throws -> MootStart { try await ask() }
            func nextTurn(of held: String) async throws -> MootReply { try await ask() }
            func stopMoot(_ held: String) { stopped.append(held) }

            /// Answers the next request, once it is made.
            func answer(_ json: String?) async throws {
                if asked == nil { await withCheckedContinuation { waiting = $0 } }
                let next = asked
                asked = nil
                guard let json else { next?.resume(throwing: WorkerError.application("no model")); return }
                next?.resume(returning: try JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any])
            }
        }

        private static let start = #"{"moot_id": "w1", "id": "a-b", "topic": null, "turns": 2, "trees": [{"key": "g/a", "title": "A"}, {"key": "g/b", "title": "B"}]}"#
        private static func turn(_ n: Int, done: Bool) -> String {
            #"{"turn": {"turn": \#(n), "speaker": \#((n - 1) % 2), "text": "Turn \#(n).", "cites": []}, "done": \#(done)}"#
        }

        private func until(_ true: () -> Bool) async { for _ in 0..<2000 where !`true`() { try? await Task.sleep(for: .milliseconds(1)) } }

        @Test func aLiveMootPlaysAsItIsMade() async throws {
            let worker = SlowWorker(), voice = SilentSpeaker()
            var kept: [Moot] = []
            let live = LiveMoot(MootRequest(books: ["g/a", "g/b"], topic: "", turns: 2), worker: worker, address: "") {
                let p = MootPlayer($0.moot, total: $0.turns, speaker: voice, defaults: UserDefaults(suiteName: "moots-live")!)
                p.play()
                return p
            } save: {
                kept.append($0)
                return true
            }
            let run = Task { await live.run() }
            try await worker.answer(Self.start)
            await until { live.player != nil }
            let p = try #require(live.player)
            #expect(p.waiting == 0 && p.playing && voice.said.isEmpty)
            try await worker.answer(Self.turn(1, done: false))
            await until { !voice.said.isEmpty }
            // It catches up with the worker, which then fails and is asked again.
            voice.finish()
            #expect(p.waiting == 1 && p.playing)
            try await worker.answer(nil)
            await run.value
            #expect(live.problem == "no model" && kept.isEmpty)
            let again = Task { await live.run() }
            try await worker.answer(Self.turn(2, done: true))
            await again.value
            #expect(live.problem == nil && live.saved == true && kept.first?.turns.count == 2)
            #expect(voice.said.map(\.text) == ["Turn 1.", "Turn 2."])
            voice.finish()
            #expect(p.over && !p.playing)
            live.close()
            let stopped = await worker.stopped
            #expect(stopped.isEmpty)
        }

        @Test func closingALiveMootEndsItOnTheWorker() async throws {
            let worker = SlowWorker()
            func live() -> LiveMoot {
                LiveMoot(MootRequest(books: [], topic: "", turns: 2), worker: worker, address: "") {
                    MootPlayer($0.moot, total: $0.turns, speaker: SilentSpeaker())
                } save: { _ in true }
            }
            // While it is starting.
            let early = live(), run = Task { await early.run() }
            await Task.yield()
            early.close()
            try await worker.answer(Self.start)
            await run.value
            #expect(early.player == nil)
            // While a turn is made; the turn is dropped.
            let late = live(), other = Task { await late.run() }
            try await worker.answer(Self.start)
            await until { late.player != nil }
            late.close()
            try await worker.answer(Self.turn(1, done: false))
            await other.value
            #expect(late.player?.moot.turns.isEmpty == true)
            for _ in 0..<2000 where await worker.stopped.count < 2 { try await Task.sleep(for: .milliseconds(1)) }
            let stopped = await worker.stopped
            #expect(stopped == ["w1", "w1"])
        }

        @Test func yourMootsAreKeptAndTheWebsTakenOnce() throws {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: dir) }
            let url = dir.appendingPathComponent("moots.json"), pack = try #require(try fixture()["pack"] as? [String: Any]), m = try moot(pack)
            var mine = YourMoots(url: url)
            try mine.add(m)
            try mine.add(m)
            #expect(Set(mine.moots.map(\.id)).count == 2)
            var back = YourMoots(url: url)
            #expect(back.moots == mine.moots && back.moots[0].trees == m.trees && back.moots[0].turns == m.turns)
            #expect(back.moots[0].entry.title == "\(m.trees[0].title) and \(m.trees[1].title)")
            let web = String(decoding: try JSONSerialization.data(withJSONObject: [pack, ["version": 9]] as [Any]), as: UTF8.self)
            try back.take(web: web)
            #expect(back.moots.count == 3)
            try back.delete(m.id)
            back = YourMoots(url: url)
            try back.take(web: web)
            #expect(back.moots == mine.moots)
            // A file that cannot be read is set aside.
            try Data("no".utf8).write(to: url)
            #expect(YourMoots(url: url).moots.isEmpty)
            #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).contains { $0.contains("damaged") })
        }
    }
#endif
