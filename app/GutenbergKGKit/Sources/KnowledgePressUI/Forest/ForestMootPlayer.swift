// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Plays a moot (web/src/game/MootOverlay.tsx): each turn is spoken in its tree's voice, or stays up
// for its reading time, and then the next appears.

#if canImport(NativeForest)
    import Foundation
    import GutenbergKGKit

    @MainActor
    @Observable
    final class MootPlayer {
        private(set) var moot: Moot
        /// How many turns it will have, and whether all have come: a live moot's arrive one by one.
        let total: Int
        private(set) var complete: Bool
        /// The turns shown, the last of them current.
        private(set) var shown = 1
        private(set) var playing = false
        /// The last turn has been played to its end.
        private(set) var over = false
        /// Read aloud, kept for the next moot.
        private(set) var aloud: Bool

        var current: Moot.Turn? { moot.turns.indices.contains(shown - 1) ? moot.turns[shown - 1] : nil }
        /// The tree whose turn is still being made, when the moot has caught up with its worker.
        var waiting: Int? { current == nil && !complete ? (shown - 1) % 2 : nil }
        var hasNext: Bool { shown < moot.turns.count }

        /// Told the tree speaking, 0 or 1, at each turn.
        @ObservationIgnored var onSpeaker: (Int) -> Void = { _ in }

        @ObservationIgnored private let speaker: Speaker
        @ObservationIgnored private let defaults: UserDefaults
        @ObservationIgnored private let voices: [MootVoice]
        /// The turn being spoken; ends of any other are stale.
        @ObservationIgnored private var token = 0
        @ObservationIgnored private var timer: Task<Void, Never>?
        static let key = "forestMootsAloud"
        /// Slower than the tour: it is argument, read aloud.
        private static let rate = 0.85

        /// :param total: A live moot's length, its turns still to come; nil for a saved moot.
        init(_ moot: Moot, total: Int? = nil, speaker: Speaker? = nil, defaults: UserDefaults = .standard) {
            self.moot = moot
            self.total = total ?? moot.turns.count
            complete = total == nil
            self.speaker = speaker ?? SystemSpeaker()
            self.defaults = defaults
            voices = mootVoices(moot.trees.map(\.voice), chosen: AppModel.keptMootVoices(defaults))
            aloud = defaults.object(forKey: Self.key) as? Bool ?? true
            self.speaker.onEnd = { [weak self] token, finished in
                guard let self, token == self.token, playing else { return }
                // Cut off by something else: wait at this turn.
                if finished { advance() } else { pause() }
            }
        }

        /// Plays from the start of the current turn; once over, from the first.
        func play() {
            if over { (shown, over) = (1, false) }
            playing = true
            say()
        }

        func pause() {
            hush()
            playing = false
        }

        func toggle() { if playing { pause() } else { play() } }

        func next() {
            guard hasNext else { return }
            shown += 1
            say()
        }

        /// A live moot's next turn. What is being said goes on; a player waiting for it says it.
        func receive(_ reply: MootReply) {
            let waited = waiting != nil
            moot.turns.append(reply.turn)
            complete = reply.done
            if waited { say() }
        }

        func toggleAloud() {
            aloud.toggle()
            defaults.set(aloud, forKey: Self.key)
            say()
        }

        private func advance() {
            if hasNext || !complete {
                shown += 1
                say()
            } else {
                (over, playing) = (true, false)
            }
        }

        private func hush() {
            // First, so the end of what is cut off is stale.
            token += 1
            timer?.cancel()
            speaker.stop()
        }

        private func say() {
            hush()
            if let side = current?.speaker ?? waiting { onSpeaker(side) }
            guard let current, playing else { return }
            if aloud {
                let voice = voices[current.speaker]
                speaker.speak(Moot.spoken(current.text), voiceID: voice.id, rate: Self.rate, pitch: voice.pitch, token: token)
            } else {
                timer = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(Moot.readingTime(current.text)))
                    if !Task.isCancelled { self?.advance() }
                }
            }
        }
    }
#endif
