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
    }
#endif
