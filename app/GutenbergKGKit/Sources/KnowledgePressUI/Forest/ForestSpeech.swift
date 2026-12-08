// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The web forest's voice. WebKit offers a page only the built-in voices, so
// the page (web/src/game/hostSpeech.ts) sends what it wants said and the app
// says it, in the voices Browse uses.
//
// The page and the app run in different processes, so their messages cross.
// Each utterance gets a token here that is never used again, and `epoch`
// counts the times Browse's reader took over: a line the page sent before it
// heard of the last one is refused, not spoken over Browse.

import AVFoundation
import GutenbergKGKit

@MainActor
final class ForestSpeech {
    /// Sends a command to the page.
    var send: (ForestCommand) -> Void = { _ in }
    /// Called before the forest speaks, so Browse's reader can pause.
    var onStart: () -> Void = {}
    /// How many times Browse's reader has taken over.
    private(set) var epoch = 0

    private let speaker: Speaker
    /// The page's id for each utterance not yet ended, by token.
    private var inFlight: [Int: Int] = [:]
    private var token = 0
    /// The voices last picked, and for whom, so the device's voices are not listed for every block.
    private var cast: (wants: [AuthorVoice], chosen: [String], voices: [MootVoice])?
    private var lastWord = ContinuousClock.now

    init(speaker: Speaker? = nil) {
        self.speaker = speaker ?? SystemSpeaker(ownAudio: true)
        self.speaker.onEnd = { [weak self] token, finished in
            guard let self, let id = inFlight.removeValue(forKey: token) else { return }
            send(.said(id: id, finished: finished))
        }
        self.speaker.onWord = { [weak self] token in
            guard let self, let id = inFlight[token], lastWord.duration(to: .now) > .milliseconds(500) else { return }
            lastWord = .now
            send(.saying(id: id))
        }
    }

    func receive(_ request: ForestSpeechRequest) {
        switch request {
        case .speak(let utterance): speak(utterance)
        case .cancel: stop()
        case .pause: speaker.pause()
        case .resume: speaker.resume()
        }
    }

    /// Stop, and forget what was being said: the page has, or is gone.
    func stop() {
        guard !inFlight.isEmpty else { return }
        inFlight = [:]
        speaker.stop()
    }

    /// Browse's reader is about to speak.
    func takeOver() {
        epoch += 1
        stop()
    }

    /// The device's voices changed: pick again.
    func voicesChanged() { cast = nil }

    private func speak(_ utterance: ForestUtterance) {
        guard utterance.epoch == epoch else { return send(.said(id: utterance.id, finished: false)) }
        onStart()
        let voice = voices(utterance)[utterance.speaker]
        token += 1
        inFlight[token] = utterance.id
        speaker.speak(utterance.text, voiceID: voice.id, rate: utterance.rate, pitch: voice.pitch, token: token)
    }

    private func voices(_ utterance: ForestUtterance) -> [MootVoice] {
        let (wants, names) = (utterance.wants, utterance.chosen)
        if let cast, cast.wants == wants, cast.chosen == names { return cast.voices }
        let installed = names.contains { !$0.isEmpty } ? englishVoices() : []
        let chosen = names.map { name in installed.first { $0.name == name }?.identifier ?? "" }
        let voices =
            wants.count == 2
            ? mootVoices(wants, chosen: chosen)
            : [MootVoice(id: wants.first.flatMap { readingVoiceID(chosen: chosen[0], want: $0) }, pitch: 1)]
        cast = (wants, names, voices)
        return voices
    }
}
