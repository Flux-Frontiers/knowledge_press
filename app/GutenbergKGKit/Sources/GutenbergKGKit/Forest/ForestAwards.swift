// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest's quests and achievements, worked out from a `ForestProgress`.
//
// The rules and the words are the game's (web/src/game/quests.ts, achievements.ts).
// Fixtures/forest_awards.json holds both to it: the game's tests and the app's read the same file.

import Foundation

/// A quest, done once and for good.
public struct ForestQuest: Sendable, Identifiable {
    public let id: String
    public let title: String
    public let hint: String
    let done: @Sendable (_ progress: ForestProgress, _ season: String) -> Bool

    /// :param trees: The forest's book trees.
    static func all(_ trees: [ForestTree]) -> [ForestQuest] {
        let books = trees.map(\.book)
        func slugs(_ wanted: (ForestTree.Book) -> Bool) -> Set<String> { Set(books.filter(wanted).map(\.slug)) }
        let stoics = ["epictetus", "aurelius", "meditations", "enchiridion"]
        let stoic = slugs { book in
            book.tags.contains("stoic") || stoics.contains { (book.title + book.author).lowercased().contains($0) }
        }
        let russian = slugs { $0.genre == "russian-literature" }
        let lovecraft = slugs { $0.author == "H. P. Lovecraft" }
        let verne = slugs { $0.author == "Jules Verne" }
        let genres = Set(books.map(\.genre))
        @Sendable func count(_ p: ForestProgress, _ set: Set<String>) -> Int { p.library.count { set.contains($0) } }
        @Sendable func has(_ p: ForestProgress, _ slugs: String...) -> Bool { slugs.allSatisfy(p.library.contains) }
        return [
            .init(id: "three", title: "First impressions", hint: "Read three trees. Drive close and press E.") { p, _ in
                p.library.count >= 3
            },
            .init(
                id: "stoic", title: "A Stoic",
                hint: "Meditations, Epictetus, or the Enchiridion — philosophy and the classics."
            ) { p, _ in count(p, stoic) >= 1 },
            .init(
                id: "hamlet", title: "The Dane", hint: "Shakespeare’s grove is small. Hamlet is 420 leaves on 305 limbs."
            ) { p, _ in has(p, "hamlet") },
            .init(id: "winter", title: "Bare wood", hint: "Switch to winter. The pipe model is the point.") { p, season in
                season == "winter" && !p.library.isEmpty
            },
            .init(id: "wander", title: "Across the press", hint: "Visit four genre groves.") { p, _ in
                p.grovesVisited.count >= 4
            },
            .init(id: "ten", title: "A full cart", hint: "Press ten books.") { p, _ in p.library.count >= 10 },
            .init(
                id: "tragedies", title: "Three tragedies",
                hint: "Hamlet, Macbeth, and Romeo and Juliet, all in Shakespeare's grove."
            ) { p, _ in has(p, "hamlet", "macbeth", "romeo_and_juliet") },
            .init(
                id: "lovecraft", title: "Lovecraft country",
                hint: "Press three of Lovecraft's tales. The horror grove keeps them."
            ) { p, _ in count(p, lovecraft) >= 3 },
            .init(
                id: "barsoom", title: "Barsoom", hint: "A Princess of Mars, The Gods of Mars and The Warlord of Mars."
            ) { p, _ in has(p, "a_princess_of_mars", "the_gods_of_mars", "the_warlord_of_mars") },
            .init(id: "verne", title: "Extraordinary voyages", hint: "Press three of Jules Verne's novels.") { p, _ in
                count(p, verne) >= 3
            },
            .init(
                id: "russian-winter", title: "A Russian winter", hint: "Switch to winter with a Russian novel pressed."
            ) { p, season in season == "winter" && count(p, russian) >= 1 },
            .init(
                id: "founding", title: "Founding papers",
                hint: "The Federalist Papers, Common Sense and the Second Treatise of Government."
            ) { p, _ in has(p, "the_federalist_papers", "common_sense", "second_treatise_of_government") },
            .init(id: "every-grove", title: "Every grove", hint: "Visit every genre grove in the forest.") { p, _ in
                genres.isSubset(of: p.grovesVisited)
            },
        ]
    }
}

/// An achievement with three levels, and how far along it the reader is.
public struct ForestTrack: Codable, Sendable, Identifiable, Equatable {
    public enum Tier: Int, Codable, Sendable {
        case none, bronze, silver, gold

        public var name: String { ["", "Bronze", "Silver", "Gold"][rawValue] }
    }

    public let id: String
    public let title: String
    /// What each level asks, bronze to gold.
    public let steps: [String]
    public let tier: Tier
    /// Toward the next level, as "3 of 10 groves"; empty at gold.
    public let next: String

    /// What the level reached was for.
    public var earned: String {
        if id == "ring", tier == .bronze {
            return "You rode the whole ring, every grove, home to the redwood. "
                + "Every stud is lit on the Wayfarer's Wheel, and its little redwood has turned to gold."
        }
        return tier == .none ? "" : "\(steps[tier.rawValue - 1]): done."
    }

    /// The forest's totals, for the "all of them" levels.
    struct Totals: Codable {
        var books, groves, exhibits, species: Int
    }

    /// :param species: Kinds of tree among the books pressed.
    static func all(_ p: ForestProgress, species: Int, of t: Totals) -> [ForestTrack] {
        func track(_ id: String, _ title: String, _ have: Int, _ needs: [Int], _ unit: String, _ steps: [String]) -> ForestTrack {
            let tier = needs.count { have >= $0 }
            return ForestTrack(
                id: id, title: title, steps: steps, tier: Tier(rawValue: tier)!,
                next: tier == 3 ? "" : "\(min(have, needs[tier])) of \(needs[tier]) \(unit)")
        }
        let seasons = p.ring.seasons.count
        let (ringTier, ringNext): (Tier, String) =
            p.ring.laps < 1 ? (.none, "\(p.ring.stops.count) of \(t.groves) groves this ride")
            : p.ring.laps < 3 ? (.bronze, "\(p.ring.laps) of 3 rides")
            : seasons < 4 ? (.silver, "\(seasons) of 4 seasons") : (.gold, "")
        let groves = [min(4, t.groves), min(10, t.groves), t.groves]
        let books = [min(3, t.books), min(25, t.books), t.books]
        let plaques = [min(3, t.exhibits), min(6, t.exhibits), t.exhibits]
        let kinds = [min(3, t.species), min(6, t.species), t.species]
        // Courier: catch a crate, then press the book it brought, then five of them.
        let delivered = p.deliveries.count { p.library.contains($0) }
        let (courierTier, courierNext): (Tier, String) =
            p.deliveries.isEmpty ? (.none, "No crate caught yet")
            : delivered < 1 ? (.bronze, "0 of 1 delivered books pressed")
            : delivered < 5 ? (.silver, "\(delivered) of 5 delivered books pressed") : (.gold, "")
        return [
            ForestTrack(
                id: "ring", title: "Wayfarer",
                steps: ["Ride the whole ring home to the redwood", "Ride it three times", "Ride it in every season"],
                tier: ringTier, next: ringNext),
            track(
                "explorer", "Explorer", p.grovesVisited.count, groves, "groves",
                ["Visit \(groves[0]) groves", "Visit \(groves[1]) groves", "Visit all \(groves[2]) groves"]),
            track(
                "reader", "Reader", p.library.count, books, "books",
                ["Press \(books[0]) books", "Press \(books[1]) books", "Press all \(books[2]) books"]),
            track(
                "curator", "Curator", p.plaques.count, plaques, "plaques",
                ["Read \(plaques[0]) exhibit plaques", "Read \(plaques[1]) plaques", "Read all \(plaques[2]) plaques"]),
            track(
                "night", "Night Owl", p.nightBooks.count, [1, 5, 15], "books",
                ["Press or read a book at night", "Press or read 5 books at night", "Press or read 15 books at night"]),
            track(
                "botanist", "Botanist", species, kinds, "kinds",
                [
                    "Press books from \(kinds[0]) kinds of tree", "Press books from \(kinds[1]) kinds of tree",
                    "Press books from all \(kinds[2]) kinds of tree",
                ]),
            track("moots", "Moot-goer", p.moots.count, [1, 2, 5], "moots", ["Watch a moot", "Watch 2 moots", "Watch 5 moots"]),
            ForestTrack(
                id: "courier", title: "Courier",
                steps: [
                    "Catch a delivery crate when it lands", "Press a book a crate brought you",
                    "Press 5 books crates brought you",
                ],
                tier: courierTier, next: courierNext),
        ]
    }
}

/// What one forest has to earn.
public struct ForestAwards: Sendable {
    public let quests: [ForestQuest]
    /// The kind of tree each book is.
    private let species: [String: String]
    /// Each book's genre.
    private let genre: [String: String]
    private let totals: ForestTrack.Totals

    public init(trees: [ForestTree], groves: ForestGroves) {
        quests = ForestQuest.all(trees)
        let kinds = Dictionary(groves.groves.map { ($0.genre, $0.species) }) { a, _ in a }
        species = Dictionary(trees.map { ($0.book.slug, kinds[$0.book.genre] ?? "") }) { a, _ in a }
        genre = Dictionary(trees.map { ($0.book.slug, $0.book.genre) }) { a, _ in a }
        totals = .init(
            books: trees.count, groves: groves.groves.count, exhibits: groves.exhibits, species: Set(species.values).count)
    }

    public func tracks(_ p: ForestProgress) -> [ForestTrack] {
        ForestTrack.all(p, species: Set(p.library.compactMap { species[$0] }).count, of: totals)
    }

    /// Each grove's visits and the readings of its books, which raise its stud on the Wayfarer's
    /// Wheel (wheelMap.ts groveTally).
    public func tally(_ p: ForestProgress) -> [String: Int] {
        p.reads.reduce(into: p.groveVisits) { t, read in if let g = genre[read.key] { t[g, default: 0] += read.value } }
    }

    /// The quests met now and not yet marked done.
    public func fresh(_ p: ForestProgress, season: String) -> [ForestQuest] {
        quests.filter { !p.quests.contains($0.id) && $0.done(p, season) }
    }

    /// The level reached between two states of progress; the ring's first, as it is what a ride was for.
    public func gained(_ before: ForestProgress, _ after: ForestProgress) -> ForestTrack? {
        zip(tracks(before), tracks(after)).first { $1.tier.rawValue > $0.tier.rawValue }?.1
    }
}
