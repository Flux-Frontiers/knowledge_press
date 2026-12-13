// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// What the reader has done in the native forest: books pressed and read, groves visited, rides
// round the ring.
//
// The rules and the saved JSON are the game's (web/src/game/store.ts, achievements.ts), so the
// web forest's own save reads the same way. Fixtures/forest_progress.json holds both to it: the
// game's tests and the app's replay the same file.

import Foundation

public struct ForestProgress: Codable, Equatable, Sendable {
    /// The ring: groves stopped at on the lap under way, laps done, and their seasons.
    public struct Ring: Codable, Equatable, Sendable {
        public internal(set) var stops: [String] = []
        public internal(set) var laps = 0
        public internal(set) var seasons: [String] = []
        /// The last lap was finished: its stops stay until the next ride sets off.
        public internal(set) var lapDone = false
    }

    public private(set) var version = 1
    /// The books pressed, by slug, in order.
    public private(set) var library: [String] = []
    public private(set) var grovesVisited: [String] = []
    /// Quests done, by id; never undone.
    public private(set) var quests: [String] = []
    /// Exhibits whose plaque has been read.
    public private(set) var plaques: [String] = []
    /// Moots watched, by id.
    public private(set) var moots: [String] = []
    public private(set) var ring = Ring()
    /// Books pressed or opened at night, by slug.
    public private(set) var nightBooks: [String] = []
    /// Books a caught delivery crate brought, by slug: Courier progress.
    public private(set) var deliveries: [String] = []
    /// Times each grove has been arrived at, by genre.
    public private(set) var groveVisits: [String: Int] = [:]
    /// Times each book has been opened to read, by slug.
    public private(set) var reads: [String: Int] = [:]

    public init() {}

    /// Reads a save field by field, so a damaged field loses only itself. Throws when the data is
    /// not a JSON object.
    public init(from decoder: any Decoder) throws {
        let save = try decoder.singleValueContainer().decode([String: Loose].self)
        library = save["library"].strings
        grovesVisited = save["grovesVisited"].strings
        plaques = save["plaques"].strings
        quests = save["quests"].strings
        moots = save["moots"].strings
        nightBooks = save["nightBooks"].strings
        deliveries = save["deliveries"].strings
        groveVisits = save["groveVisits"].tally
        reads = save["reads"].tally
        if case .table(let r) = save["ring"] {
            ring.stops = r["stops"].strings
            ring.seasons = r["seasons"].strings
            if case .number(let n) = r["laps"] { ring.laps = max(0, Int(exactly: n.rounded(.down)) ?? 0) }
            if case .bool(true) = r["lapDone"] { ring.lapDone = true }
        }
    }

    /// Puts a book in the press.
    ///
    /// :returns: False when it was there already.
    @discardableResult
    public mutating func press(_ slug: String, night: Bool) -> Bool {
        guard library.add(slug) else { return false }
        if night { nightBooks.add(slug) }
        return true
    }

    /// Takes every book out of the press. Quests done stay done.
    public mutating func emptyPress() { library = [] }

    /// Counts a book opened to read.
    public mutating func read(_ slug: String, night: Bool) {
        reads[slug, default: 0] += 1
        if night { nightBooks.add(slug) }
    }

    /// A delivery crate caught: the book it brought is kept, once.
    public mutating func deliver(_ slug: String) { deliveries.add(slug) }

    /// Marks an exhibit's plaque read.
    public mutating func read(plaque exhibit: String) { plaques.add(exhibit) }

    /// Counts a moot opened to watch, once.
    public mutating func watch(moot id: String) { moots.add(id) }

    /// Counts an arrival in a grove.
    public mutating func enter(grove genre: String) {
        grovesVisited.add(genre)
        groveVisits[genre, default: 0] += 1
    }

    /// Marks quests done.
    public mutating func finish(quests ids: [String]) { quests.add(ids) }

    /// The tour setting off: after a finished lap, a new one starts.
    public mutating func startRide() {
        if ring.lapDone { (ring.stops, ring.lapDone) = ([], false) }
    }

    /// The tour pulling up at a grove's sign. Every stop is a visit, even one already made this lap.
    public mutating func stop(at genre: String) {
        ring.stops.add(genre)
        groveVisits[genre, default: 0] += 1
    }

    /// Home at the redwood: the lap counts once every grove has been stopped at since the last one.
    ///
    /// :param groves: Every grove on the ring.
    public mutating func finishLap(groves: [String], season: String) {
        guard !ring.lapDone, groves.allSatisfy(ring.stops.contains) else { return }
        ring.laps += 1
        ring.seasons.add(season)
        ring.lapDone = true
    }

    /// Adds what another save holds. Nothing here is lost, and adding the same save twice changes
    /// nothing.
    public mutating func merge(_ other: ForestProgress) {
        library.add(other.library)
        grovesVisited.add(other.grovesVisited)
        plaques.add(other.plaques)
        quests.add(other.quests)
        moots.add(other.moots)
        nightBooks.add(other.nightBooks)
        deliveries.add(other.deliveries)
        groveVisits.merge(other.groveVisits, uniquingKeysWith: max)
        reads.merge(other.reads, uniquingKeysWith: max)
        ring.laps = max(ring.laps, other.ring.laps)
        ring.seasons.add(other.ring.seasons)
        if ring.lapDone == other.ring.lapDone {
            ring.stops.add(other.ring.stops)
        } else if ring.lapDone ? !other.ring.stops.isEmpty : ring.stops.isEmpty {
            // A lap under way goes before a finished one, unless it has no stops yet.
            (ring.stops, ring.lapDone) = (other.ring.stops, other.ring.lapDone)
        }
    }
}

/// Where a `ForestProgress` is kept.
public struct ForestProgressFile: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    /// `Application Support/Forest/progress.json`. Backed up, as the conversations are.
    public static func standard() -> ForestProgressFile? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            .map { ForestProgressFile(url: $0.appendingPathComponent("Forest/progress.json")) }
    }

    /// The saved progress, or none. A file that cannot be read is set aside, not written over.
    public func load() -> ForestProgress {
        guard FileManager.default.fileExists(atPath: url.path) else { return ForestProgress() }
        do {
            return try JSONDecoder().decode(ForestProgress.self, from: Data(contentsOf: url))
        } catch {
            try? FileManager.default.moveItem(
                at: url, to: url.deletingPathExtension().appendingPathExtension("damaged-\(UUID().uuidString).json"))
            return ForestProgress()
        }
    }

    /// Where the web forest's entries last taken over are kept, whole: they hold more than the
    /// progress (places in books, bookmarks, the reader's own moots).
    private var webCopy: URL { url.deletingLastPathComponent().appendingPathComponent("web-forest.json") }

    /// The progress in the web forest's save, when it has changed since it was last kept.
    ///
    /// :param entries: The web forest's entries by key.
    /// :param key: The one holding its progress.
    public func news(in entries: [String: String], key: String) -> ForestProgress? {
        guard let text = entries[key] else { return nil }
        let kept = try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: webCopy))
        return kept?[key] == text ? nil : try? JSONDecoder().decode(ForestProgress.self, from: Data(text.utf8))
    }

    /// Keeps the web forest's entries, once their progress is saved.
    public func keep(web entries: [String: String]) throws {
        try write(entries, to: webCopy)
    }

    public func save(_ progress: ForestProgress) throws { try write(progress, to: url) }

    private func write(_ value: some Encodable, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: url, options: .atomic)
    }
}

/// Any JSON value.
private enum Loose: Decodable {
    case bool(Bool), number(Double), string(String), list([Loose]), table([String: Loose]), null

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(Bool.self) { self = .bool(v)
        } else if let v = try? c.decode(Double.self) { self = .number(v)
        } else if let v = try? c.decode(String.self) { self = .string(v)
        } else if let v = try? c.decode([Loose].self) { self = .list(v)
        } else if let v = try? c.decode([String: Loose].self) { self = .table(v)
        } else { self = .null }
    }
}

extension Loose? {
    /// The distinct strings of a list, dropping anything else.
    fileprivate var strings: [String] {
        guard case .list(let items) = self else { return [] }
        var out: [String] = []
        for case .string(let s) in items { out.add(s) }
        return out
    }

    /// A count per key, keeping only whole positive ones.
    fileprivate var tally: [String: Int] {
        guard case .table(let t) = self else { return [:] }
        return t.compactMapValues { v in
            guard case .number(let n) = v, let count = Int(exactly: n), count > 0 else { return nil }
            return count
        }
    }
}

extension [String] {
    /// Appends a string that is not there yet.
    @discardableResult
    fileprivate mutating func add(_ s: String) -> Bool {
        if contains(s) { return false }
        append(s)
        return true
    }

    fileprivate mutating func add(_ more: [String]) { for s in more { add(s) } }
}
