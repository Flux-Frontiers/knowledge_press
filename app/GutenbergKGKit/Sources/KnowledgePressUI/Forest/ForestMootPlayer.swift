// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Plays a moot (web/src/game/MootOverlay.tsx): each turn is spoken in its tree's voice, or stays up
// for its reading time, and then the next appears.

#if os(macOS)
    import Foundation
    import GutenbergKGKit

    @MainActor
    @Observable
    final class MootPlayer {
        let moot: Moot
        /// The turns shown, the last of them current.
        private(set) var shown = 1
        private(set) var playing = false
        /// The last turn has been played to its end.
        private(set) var over = false
        /// Read aloud, kept for the next moot.
        private(set) var aloud: Bool

        var current: Moot.Turn? { moot.turns.indices.contains(shown - 1) ? moot.turns[shown - 1] : nil }

        /// Told the tree speaking, 0 or 1, at each turn.
        @ObservationIgnored var onSpeaker: (Int) -> Void = { _ in }

        @ObservationIgnored private let speaker: Speaker
        @ObservationIgnored private let defaults: UserDefaults
        @ObservationIgnored private let voices: [MootVoice]
        /// The turn being spoken; ends of any other are stale.
        @ObservationIgnored private var token = 0
        @ObservationIgnored private var timer: Task<Void, Never>?
        private static let key = "forestMootsAloud"
        /// Slower than the tour: it is argument, read aloud.
        private static let rate = 0.85

        init(_ moot: Moot, speaker: Speaker? = nil, defaults: UserDefaults = .standard) {
            self.moot = moot
            self.speaker = speaker ?? SystemSpeaker()
            self.defaults = defaults
            voices = mootVoices(moot.trees.map(\.voice))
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
            guard shown < moot.turns.count else { return }
            shown += 1
            say()
        }

        func toggleAloud() {
            aloud.toggle()
            defaults.set(aloud, forKey: Self.key)
            say()
        }

        private func advance() {
            if shown < moot.turns.count { return next() }
            (over, playing) = (true, false)
        }

        private func hush() {
            // First, so the end of what is cut off is stale.
            token += 1
            timer?.cancel()
            speaker.stop()
        }

        private func say() {
            hush()
            guard let current else { return playing = false }
            onSpeaker(current.speaker)
            guard playing else { return }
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
