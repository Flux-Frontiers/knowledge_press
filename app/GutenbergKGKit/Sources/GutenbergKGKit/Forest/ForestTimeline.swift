// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The forest by literary date (web/src/game/timeline.ts): each tree appears in its work's year.

import Foundation

public struct ForestTimeline: Sendable {
    /// One step of the slider: a year some work or exhibit appeared, and the forest's totals once it has.
    public struct Stop: Codable, Sendable, Equatable {
        public let year: Int
        /// Works first appearing this year.
        public var added: Int
        public var books: Int
        public var groves: Int
        public var chunks: Int
        /// Exhibits first standing this year, by label; nil when none.
        public var exhibits: [String]?

        public var label: String { ForestTimeline.label(year) }
    }

    /// Something with a year; without one it stands from the start.
    struct Exhibit: Decodable, Sendable {
        let label: String?
        let year: Int?
    }

    public let stops: [Stop]

    /// :param books: Each one's year, genre and chunks.
    init(books: [(year: Int?, genre: String, chunks: Int)], exhibits: [Exhibit]) {
        let years = Set(books.compactMap(\.year) + exhibits.compactMap(\.year)).sorted()
        var stops: [Stop] = [], groves: Set<String> = [], count = 0, chunks = 0
        for year in years {
            // Undated books count from the first stop.
            let new = books.filter { $0.year == year || $0.year == nil && stops.isEmpty }
            groves.formUnion(new.map(\.genre))
            count += new.count
            chunks += new.reduce(0) { $0 + $1.chunks }
            let arriving = exhibits.filter { $0.year == year }.compactMap(\.label)
            stops.append(Stop(year: year, added: new.count, books: count, groves: groves.count, chunks: chunks, exhibits: arriving.isEmpty ? nil : arriving))
        }
        self.stops = stops
    }

    /// :param manifest: A forest3d export's `manifest.json`. One from before the timeline gives no stops.
    public init(manifest: URL) throws {
        struct Manifest: Decodable {
            struct Tree: Decodable {
                let book: ForestTree.Book
                let wood: [Int]?
            }
            let trees: [Tree]
            let exhibits: [Exhibit]
        }
        let m = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifest))
        let books = m.trees.map { (year: $0.book.year, genre: $0.book.genre, chunks: $0.book.chunks) }
        self.init(books: m.trees.allSatisfy { $0.wood != nil } ? books : [], exhibits: m.trees.allSatisfy { $0.wood != nil } ? m.exhibits : [])
    }

    /// A year as a reader would write it: 1000 BC, AD 632, 1859.
    static func label(_ year: Int) -> String { year < 0 ? "\(-year) BC" : year < 1000 ? "AD \(year)" : String(year) }
}

extension ForestTree.Book {
    /// Whether the book's tree stands at the timeline's year; nil is the timeline off.
    public func stands(in now: Int?) -> Bool { now == nil || year == nil || year! <= now! }
}
