// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The reader's own moots: each live moot played to its last turn, kept on this Mac so it plays again
// with no worker (web/src/game/yourMoots.ts).

import Foundation

public struct YourMoots: Sendable {
    /// Where the web forest keeps its own.
    public static let webKey = "kpf-your-moots-v1"

    private struct Kept: Codable {
        /// Newest first.
        var moots: [Moot] = []
        /// Those taken over from the web forest, by id, so one deleted here stays deleted.
        var taken: [String] = []
    }

    private let url: URL?
    private var kept = Kept()
    public var moots: [Moot] { kept.moots }

    /// :param url: The file they are kept in; nil keeps none. One that cannot be read is set aside.
    public init(url: URL?) {
        self.url = url
        guard let url, let data = try? Data(contentsOf: url) else { return }
        do { kept = try JSONDecoder().decode(Kept.self, from: data) } catch {
            try? FileManager.default.moveItem(
                at: url, to: url.deletingPathExtension().appendingPathExtension("damaged-\(UUID().uuidString).json"))
        }
    }

    /// Keeps a finished moot, under a new id: the same books on the same topic get the same one from
    /// the worker. Throws when it could not be saved.
    public mutating func add(_ moot: Moot) throws {
        var mine = moot
        mine.id = "yours-\(UUID().uuidString)"
        try change { $0.moots.insert(mine, at: 0) }
    }

    public mutating func delete(_ id: String) throws { try change { $0.moots.removeAll { $0.id == id } } }

    /// Deletes them all. The web forest's, taken over once, stay deleted.
    public mutating func clear() throws { try change { $0.moots = [] } }

    /// Takes over the web forest's, each once. One that does not decode is left out.
    ///
    /// :param text: What the web forest keeps under `webKey`.
    public mutating func take(web text: String) throws {
        struct Loose: Decodable {
            let moot: Moot?
            init(from decoder: any Decoder) { moot = try? Moot(from: decoder) }
        }
        let web = try JSONDecoder().decode([Loose].self, from: Data(text.utf8)).compactMap(\.moot)
        let new = web.filter { !kept.taken.contains($0.id) }
        guard !new.isEmpty else { return }
        try change {
            $0.moots += new
            $0.taken += new.map(\.id)
        }
    }

    private mutating func change(_ edit: (inout Kept) -> Void) throws {
        var next = kept
        edit(&next)
        if let url {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(next).write(to: url, options: .atomic)
        }
        kept = next
    }
}
