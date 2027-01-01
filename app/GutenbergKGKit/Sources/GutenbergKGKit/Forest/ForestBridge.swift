// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The two message shapes the forest and the app trade, both ways.
//
// web/src/game/host.ts is the page's half: it posts events to a WebKit
// message handler named `forest` and takes commands through
// `window.__forestHost.dispatch(json)`. This is the app's half, kept free of
// WebKit so the decoding and the script it writes can be tested. A change to
// either side's vocabulary has to change both files.

import Foundation

/// Something the forest tells the app.
public enum ForestEvent: Equatable, Sendable {
    /// The forest has grown and listens for commands.
    case ready
    /// A tree's card came up.
    case tree(slug: String)
    /// A book was read into the press (E at a tree).
    case pressed(slug: String)
    /// The card's Ask about this book.
    case ask(slug: String)
    /// Reset all settings: clear what the app keeps for the forest.
    case resetSettings
    /// Something about the forest's voice, which the app speaks (web/src/game/hostSpeech.ts).
    case speech(ForestSpeechRequest)

    /// The WebKit message handler's name, on both sides.
    public static let handlerName = "forest"

    /// Decode a posted message.
    ///
    /// WebKit hands a posted object over as a dictionary of Foundation values.
    /// Anything else, an unknown `kind`, or a tree event without a slug is
    /// dropped rather than guessed at: a newer forest in an older app should
    /// be ignored, not misread.
    ///
    /// :param body: `WKScriptMessage.body`.
    /// :returns: The event, or nil when the body is not one.
    public init?(messageBody body: Any) {
        guard let fields = body as? [String: Any], let kind = fields["kind"] as? String else {
            return nil
        }
        if kind == "ready" {
            self = .ready
            return
        }
        if kind == "resetSettings" {
            self = .resetSettings
            return
        }
        if let request = ForestSpeechRequest(kind: kind, fields: fields) {
            self = .speech(request)
            return
        }
        guard let slug = fields["slug"] as? String, !slug.isEmpty else { return nil }
        switch kind {
        case "tree": self = .tree(slug: slug)
        case "pressed": self = .pressed(slug: slug)
        case "ask": self = .ask(slug: slug)
        default: return nil
        }
    }
}

/// What the forest asks of the app's voice.
public enum ForestSpeechRequest: Equatable, Sendable {
    /// Say this after what is being said.
    case speak(ForestUtterance)
    /// Stop, and forget what is waiting.
    case cancel
    case pause
    case resume

    init?(kind: String, fields: [String: Any]) {
        switch kind {
        case "speak":
            guard let utterance = ForestUtterance(fields: fields) else { return nil }
            self = .speak(utterance)
        case "speechCancel": self = .cancel
        case "speechPause": self = .pause
        case "speechResume": self = .resume
        default: return nil
        }
    }
}

/// One thing for the forest to say.
public struct ForestUtterance: Equatable, Sendable {
    /// The page's number for it, sent back when it ends.
    public let id: Int
    /// The `epoch` of the last `ForestCommand.quiet` the page had heard.
    public let epoch: Int
    public let text: String
    public let rate: Double
    /// One author for a book, two for a moot, none for narration.
    public let wants: [AuthorVoice]
    /// The voice names chosen in the forest's settings, one per author; "" for automatic.
    public let chosen: [String]
    /// Which of `wants` is speaking.
    public let speaker: Int

    init?(fields: [String: Any]) {
        guard let id = fields["id"] as? Int, let epoch = fields["epoch"] as? Int,
            let text = fields["text"] as? String, let rate = fields["rate"] as? Double,
            let wants = fields["wants"] as? [[String: Any]], let chosen = fields["chosen"] as? [String],
            let speaker = fields["speaker"] as? Int,
            wants.count <= 2, chosen.count == wants.count, (0..<max(1, wants.count)).contains(speaker)
        else { return nil }
        (self.id, self.epoch, self.text, self.rate) = (id, epoch, text, rate)
        (self.chosen, self.speaker) = (chosen, speaker)
        self.wants = wants.map {
            AuthorVoice(
                gender: ($0["gender"] as? String).flatMap(AuthorVoice.Gender.init), accent: $0["accent"] as? String)
        }
    }
}

/// Something the app asks of the forest.
public enum ForestCommand: Equatable, Sendable {
    /// Go beside this tree and open its card, without reloading the page.
    case goto(slug: String)
    /// Back to the corpus redwood.
    case home
    /// A New Year's show now, from the landing field.
    case newyears
    /// The drone show now, from the landing field.
    case drones
    /// The app's worker address, empty for none. Live moots use it.
    case worker(url: String)
    /// Stop reading a book aloud and any narration: the app's reader is about to speak.
    /// `epoch` counts these; an utterance the page sent before hearing it is refused.
    case quiet(epoch: Int)
    /// The app's English voices, by name, for the forest's settings.
    case voices(names: [String], epoch: Int)
    /// An utterance is being said.
    case saying(id: Int)
    /// An utterance ended, or was cut off or refused.
    case said(id: Int, finished: Bool)

    /// The command as the JSON `host.ts` parses.
    public var json: String {
        let fields: [String: Any]
        switch self {
        case .goto(let slug): fields = ["kind": "goto", "slug": slug]
        case .home: fields = ["kind": "home"]
        case .newyears: fields = ["kind": "newyears"]
        case .drones: fields = ["kind": "drones"]
        case .worker(let url): fields = ["kind": "worker", "url": url]
        case .quiet(let epoch): fields = ["kind": "quiet", "epoch": epoch]
        case .voices(let names, let epoch): fields = ["kind": "voices", "names": names, "epoch": epoch]
        case .saying(let id): fields = ["kind": "saying", "id": id]
        case .said(let id, let finished): fields = ["kind": "said", "id": id, "finished": finished]
        }
        let data = (try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    /// The script that delivers this command to the page.
    ///
    /// The JSON goes in as a JavaScript string literal -- itself JSON-encoded,
    /// so a slug cannot close the string or the call -- and the call is
    /// skipped when the page has no bridge (an older staged forest).
    public var script: String {
        let literal =
            (try? JSONSerialization.data(withJSONObject: [json], options: []))
            .map { String(decoding: $0, as: UTF8.self).dropFirst().dropLast() }
            .map(String.init) ?? "\"\""
        return "window.__forestHost && window.__forestHost.dispatch(\(literal)); void 0"
    }
}
