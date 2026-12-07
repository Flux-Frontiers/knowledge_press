// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Saved moots: two books talking, as `gutenkg export-web-moots` writes them and the native export
// copies them. The rules are the game's (web/src/game/moots.ts); Fixtures/forest_moots.json holds
// both to it.

import Foundation

public struct Moot: Codable, Sendable, Equatable {
    /// A moot as the list shows it.
    public struct Entry: Decodable, Sendable, Equatable, Identifiable {
        public let id: String
        public let title: String
        public let turns: Int
        public let date: String
    }

    public struct Tree: Codable, Sendable, Equatable {
        /// "<genre>/<book>", the worker's name for a book.
        public let key: String
        public let title: String
        /// The author's; anything unknown or malformed is nil.
        public let voice: AuthorVoice

        private enum Key: CodingKey { case key, title, voice, gender, accent }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            key = try c.decode(String.self, forKey: .key)
            title = try c.decode(String.self, forKey: .title)
            let v = try? c.nestedContainer(keyedBy: Key.self, forKey: .voice)
            let accent = try? v?.decode(String.self, forKey: .accent)
            voice = AuthorVoice(
                gender: (try? v?.decode(String.self, forKey: .gender)).flatMap(AuthorVoice.Gender.init),
                accent: accent?.isEmpty == false ? accent : nil)
        }

        public func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: Key.self)
            try c.encode(key, forKey: .key)
            try c.encode(title, forKey: .title)
            var v = c.nestedContainer(keyedBy: Key.self, forKey: .voice)
            try v.encode(voice.gender?.rawValue, forKey: .gender)
            try v.encode(voice.accent, forKey: .accent)
        }
    }

    public struct Cite: Codable, Sendable, Equatable {
        public let tag: String
        let label: String?
        let node_id: String?

        /// The passage as a reader sees it named.
        public var name: String { "\(tag) \(label?.isEmpty == false ? label! : node_id ?? "")" }
    }

    public struct Turn: Codable, Sendable, Equatable {
        public let turn: Int
        /// 0 or 1, for one of the two trees.
        public let speaker: Int
        public let text: String
        public let cites: [Cite]
    }

    public var id: String
    public let topic: String?
    public let date: String
    public let model: String
    /// Two.
    public let trees: [Tree]
    /// In speaking order.
    public var turns: [Turn]

    private enum Key: CodingKey { case version, id, topic, date, model, trees, turns }

    /// Throws for a pack of another version or shape.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        func check(_ ok: Bool, _ key: Key, _ what: String) throws {
            if !ok { throw DecodingError.dataCorruptedError(forKey: key, in: c, debugDescription: what) }
        }
        try check(try c.decode(Int.self, forKey: .version) == 1, .version, "not version 1")
        id = try c.decode(String.self, forKey: .id)
        topic = try c.decodeIfPresent(String.self, forKey: .topic)
        date = try c.decodeIfPresent(String.self, forKey: .date) ?? ""
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? ""
        trees = try c.decode([Tree].self, forKey: .trees)
        try check(trees.count == 2, .trees, "a moot needs two trees")
        turns = try c.decode([Turn].self, forKey: .turns).sorted { $0.turn < $1.turn }
        try check(turns.allSatisfy { 0...1 ~= $0.speaker }, .turns, "a turn's speaker is 0 or 1")
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(1, forKey: .version)
        try c.encode(id, forKey: .id)
        try c.encode(topic, forKey: .topic)
        try c.encode(date, forKey: .date)
        try c.encode(model, forKey: .model)
        try c.encode(trees, forKey: .trees)
        try c.encode(turns, forKey: .turns)
    }

    /// The moot a worker has just started, with no turns yet.
    init(_ start: MootStart) {
        (id, topic, date, model) = (start.id, start.topic, start.date ?? "", start.model ?? "")
        (trees, turns) = (start.trees, [])
    }

    /// The moot as the list shows it, titled as the shipped ones are.
    public var entry: Entry {
        let books = "\(trees[0].title) and \(trees[1].title)"
        return Entry(id: id, title: topic.map { "\(books) on \($0)" } ?? books, turns: turns.count, date: date)
    }

    /// A stretch of a turn's text.
    public struct Span: Sendable, Equatable {
        public enum Kind: Sendable, Equatable { case plain, name(Int), quote, tag }
        public let text: String
        public let kind: Kind
    }

    /// Citation tags such as [s1], [o3] or (s1, s2).
    private static let tags = #"[\[(][soSO][0-9]+(?:\s*,\s*[soSO][0-9]+)*[\])]"#

    /// Splits a turn's text for display: the trees' names, quoted words and citation tags, the rest
    /// plain. Where two overlap the leftmost wins, and a name before a quote at the same place.
    ///
    /// :param names: The two trees' titles.
    public static func mark(_ text: String, names: [String]) -> [Span] {
        let named = names.enumerated().filter { !$0.element.isEmpty }
            .sorted { $0.element.utf16.count > $1.element.utf16.count }
        let parts = named.map { "(\(NSRegularExpression.escapedPattern(for: $0.element)))" }
            + [#"(["\x{201C}][^"\x{201D}]+["\x{201D}])"#, "(\(tags))"]
        guard let re = try? NSRegularExpression(pattern: parts.joined(separator: "|")) else { return [Span(text: text, kind: .plain)] }
        let whole = text as NSString
        var spans: [Span] = [], at = 0
        func plain(to end: Int) {
            if end > at { spans.append(Span(text: whole.substring(with: NSRange(location: at, length: end - at)), kind: .plain)) }
        }
        for m in re.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
            plain(to: m.range.location)
            let group = (0..<parts.count).first { m.range(at: $0 + 1).location != NSNotFound }!
            spans.append(Span(
                text: whole.substring(with: m.range),
                kind: group < named.count ? .name(named[group].offset) : group == named.count ? .quote : .tag))
            at = m.range.upperBound
        }
        plain(to: whole.length)
        return spans
    }

    /// A turn's text as it is spoken: without its citation tags.
    public static func spoken(_ text: String) -> String {
        text.replacingOccurrences(of: #"\s*"# + tags, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// How many milliseconds a turn stays when it is not spoken: about 180 words a minute, never
    /// under four seconds.
    public static func readingTime(_ text: String) -> Int {
        max(4000, Int((Double(spoken(text).split(separator: " ").count) / 3 * 1000).rounded()))
    }
}

/// The folder the moots are kept in.
public struct MootFolder: Sendable {
    let url: URL

    public init(url: URL) { self.url = url }

    /// Every moot, newest first; none from an export made before the moots.
    public func list() -> [Moot.Entry] {
        (try? JSONDecoder().decode([Moot.Entry].self, from: Data(contentsOf: url.appendingPathComponent("index.json")))) ?? []
    }

    public func moot(_ id: String) throws -> Moot {
        try JSONDecoder().decode(Moot.self, from: Data(contentsOf: url.appendingPathComponent("\(id).json")))
    }
}
