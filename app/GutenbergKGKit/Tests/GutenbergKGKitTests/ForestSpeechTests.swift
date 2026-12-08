// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The web forest's voice in the app, with a speaker that says nothing, and
// the ways its messages can cross with Browse's reader or a page reload.

import Foundation
import Testing

@testable import GutenbergKGKit
@testable import KnowledgePressUI

@MainActor
@Suite("Forest speech")
struct ForestSpeechTests {
    final class Sent { var commands: [ForestCommand] = [] }
    let speaker = SilentSpeaker()
    let speech: ForestSpeech
    let sent = Sent()

    init() {
        speech = ForestSpeech(speaker: speaker)
        speech.send = { [sent] in sent.commands.append($0) }
    }

    /// A posted utterance, as WebKit hands it over.
    private func say(_ id: Int, epoch: Int = 0) throws {
        let body: NSDictionary = [
            "kind": "speak", "id": id, "epoch": epoch, "text": "Line \(id).", "rate": 0.95,
            "wants": [["gender": "male", "accent": NSNull()] as [String: Any]], "chosen": [""], "speaker": 0,
        ]
        guard case .speech(let request) = try #require(ForestEvent(messageBody: body)) else {
            Issue.record("not speech")
            return
        }
        speech.receive(request)
    }

    @Test("an utterance is said and its end goes back under the page's id")
    func saysAndReports() throws {
        try say(41)
        #expect(speaker.said.map(\.text) == ["Line 41."])
        speaker.finish()
        #expect(sent.commands == [.said(id: 41, finished: true)])
    }

    @Test("a line that crossed with Browse starting is refused and does not pause Browse")
    func refusesAStaleLine() throws {
        var paused = 0
        speech.onStart = { paused += 1 }
        speech.takeOver()
        try say(1, epoch: 0)
        #expect(speaker.said.isEmpty)
        #expect(paused == 0)
        #expect(sent.commands == [.said(id: 1, finished: false)])
        try say(2, epoch: 1)
        #expect(speaker.said.count == 1)
        #expect(paused == 1)
    }

    @Test("after a reload, the old page's end is not taken for the new page's utterance")
    func reloadDropsOldEnds() throws {
        try say(1)
        let old = try #require(speaker.said.last?.token)
        speech.stop()
        try say(1)
        speaker.onEnd(old, false)
        #expect(sent.commands.isEmpty)
        speaker.finish()
        #expect(sent.commands == [.said(id: 1, finished: true)])
    }

    @Test("Browse going on after a pause takes over again, as starting does")
    func resumeTakesOver() {
        let reading = ReadAloud(speaker: SilentSpeaker())
        var started = 0
        reading.onStart = { started += 1 }
        reading.read(["One."], from: 0, voiceID: nil, rate: 1) {}
        reading.pause()
        reading.resume()
        #expect(started == 2)
    }

    @Test("a malformed utterance is dropped")
    func malformed() {
        let good: [String: Any] = [
            "kind": "speak", "id": 1, "epoch": 0, "text": "x", "rate": 1.0, "wants": [[String: Any]](),
            "chosen": [String](), "speaker": 0,
        ]
        #expect(ForestEvent(messageBody: good) != nil)
        #expect(ForestEvent(messageBody: good.merging(["speaker": 1]) { $1 }) == nil)
        #expect(ForestEvent(messageBody: good.merging(["chosen": ["Aaron"]]) { $1 }) == nil)
    }
}
