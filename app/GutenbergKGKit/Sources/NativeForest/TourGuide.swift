// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// What the tour says: the HUD's "On the ring" card over the window, and the same words aloud
// when narration is on (Player.tsx, HUD.tsx, speech.ts). It watches the tour the renderer drives.

import AVFoundation
import SwiftUI

public final class TourGuide: ObservableObject {
    struct Card: Equatable {
        var grove: TourMap.Grove?
        var text: String
    }

    @Published private(set) var card: Card?
    /// Whether the tour's card is up.
    public var showing: Bool { card != nil }
    /// Off until asked for, as in the game.
    public var narrate = false { didSet { if !narrate { hush() } } }
    /// Something else has the voice; the cards still show.
    var silenced: () -> Bool = { false }
    /// Told every line, for a run with no window.
    public var log: ((String) -> Void)?

    private let map: TourMap?
    private let voice = AVSpeechSynthesizer()
    private var pending: [DispatchWorkItem] = []
    private var touring = false, finished = false, lapSaid = false
    private var stop: String?

    public init(map: TourMap?) { self.map = map }

    /// The tour waits at a sign until this is false.
    public var speaking: Bool { narrate && voice.isSpeaking }

    /// Call each frame with the tour under way, if any.
    ///
    /// :param seen: How many groves the lap had already visited when the tour set off.
    public func follow(_ tour: Tour?, seen: Int) {
        guard let map else { return }
        guard let tour else {
            if touring { end(map) }
            return
        }
        if !touring {
            (touring, lapSaid, stop) = (true, false, nil)
            // The whole welcome the first time on this Mac, a line after that.
            let heard = UserDefaults.standard.bool(forKey: "tourHeard")
            if log == nil { UserDefaults.standard.set(true, forKey: "tourHeard") }
            let lines = heard ? map.welcomeBack : map.welcome
            let toGo = map.stops.count - seen
            let note = seen == 0 ? [] : [toGo > 0 ? "Picking up the ring, \(toGo) groves to go" : "Every grove seen, home to the redwood"]
            show(note + lines, atLeast: 3)
            for (i, line) in lines.enumerated() { say(line, queue: i > 0) }
        }
        if tour.stop != stop {
            stop = tour.stop
            let grove = map.groves.first { $0.genre == stop }
            clear()
            if let grove {
                // The heading already names the grove; the spoken text starts with it.
                let text = grove.narration.replacingOccurrences(of: "\(grove.label): ", with: "")
                card = Card(grove: grove, text: text.prefix(1).uppercased() + text.dropFirst())
                log?("\(grove.label) | \(card!.text)")
                // Queued, so a stop reached during the welcome waits for it.
                say(grove.narration, queue: true)
            }
        }
        if tour.ending && !lapSaid {
            lapSaid = true
            // Setting off with every grove seen, the note above says so.
            if seen < map.stops.count {
                show([map.lapDone], atLeast: 8)
                say(map.lapDone, queue: true)
            }
        }
        finished = tour.done
    }

    private func end(_ map: TourMap) {
        touring = false
        show([finished ? "Tour over, back at the redwood" : "Free drive"], atLeast: 3)
        say(map.farewell, queue: false)
    }

    private func clear() {
        pending.forEach { $0.cancel() }
        pending = []
        card = nil
    }

    /// Shows lines in turn, each for about as long as it takes to say.
    private func show(_ lines: [String], atLeast least: Double) {
        clear()
        var at = 0.0
        func then(_ card: Card?) {
            let work = DispatchWorkItem { [weak self] in self?.card = card }
            pending.append(work)
            DispatchQueue.main.asyncAfter(deadline: .now() + at, execute: work)
        }
        for line in lines {
            log?(line)
            then(Card(text: line))
            at += max(least, Double(line.split(separator: " ").count) * 0.4)
        }
        then(nil)
    }

    /// Drops the tour with no goodbye: the reader has left the forest.
    func quit() {
        touring = false
        clear()
        hush()
    }

    /// Reads something out after what is being said, when the tour reads aloud.
    public func announce(_ text: String) { say(text, queue: true) }

    private func say(_ text: String, queue: Bool) {
        guard narrate, !silenced() else { return }
        if !queue { hush() }
        let u = AVSpeechUtterance(string: text)
        // The system's own voice if it speaks English.
        if !AVSpeechSynthesisVoice.currentLanguageCode().hasPrefix("en") { u.voice = AVSpeechSynthesisVoice(language: "en-US") }
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        voice.speak(u)
    }

    /// Stops the voice; narration stays on for the next stop.
    public func hush() { voice.stopSpeaking(at: .immediate) }
}

/// The HUD's card, in the game's colors (styles.css).
struct TourCard: View {
    let card: TourGuide.Card

    private static func color(_ hex: String) -> Color {
        let v = Int(hex.dropFirst(), radix: 16) ?? 0x888888
        return Color(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if let grove = card.grove { Circle().fill(Self.color(grove.color)).frame(width: 8, height: 8) }
                Text("ON THE RING").font(.system(size: 12)).kerning(0.3).foregroundStyle(Self.color("#9aa4b8"))
            }
            if let grove = card.grove { Text(grove.label).font(.system(size: 24, design: .serif)) }
            Text(card.text).font(.system(size: 14)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Self.color("#e6e9ef"))
        .padding(16)
        .frame(width: 420, alignment: .leading)
        .background(Self.color("#1a2030").opacity(0.94), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Self.color("#3a4358")))
    }
}

public struct TourOverlay: View {
    @ObservedObject var guide: TourGuide

    public init(guide: TourGuide) { self.guide = guide }

    public var body: some View {
        Group { if let card = guide.card { TourCard(card: card) } }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}

#if os(macOS)
/// Lets every click and drag through to the forest.
public final class TourOverlayView: NSHostingView<TourOverlay> {
    public override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
#endif
