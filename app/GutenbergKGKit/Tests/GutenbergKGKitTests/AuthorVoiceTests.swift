// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Matching a book's reading voice to its author: the rule over installed
// voices, and `core.pack`'s gender and accent columns, old packs included.

import Foundation
import SQLite3
import Testing

@testable import GutenbergKGKit

struct VoiceChoiceTests {

    /// A Mac's English voices as AVSpeechSynthesisVoice reports them (2026-11-14), trimmed.
    let mac: [InstalledVoice] = [
        .init(id: "daniel", name: "Daniel", language: "en-GB", gender: .male),
        .init(id: "daniel+", name: "Daniel", language: "en-GB", gender: .male, quality: .enhanced),
        .init(id: "arthur", name: "Arthur", language: "en-GB", gender: .male),
        .init(id: "samantha", name: "Samantha", language: "en-US", gender: .female),
        .init(id: "moira", name: "Moira", language: "en-IE", gender: .female),
        .init(id: "fiona+", name: "Fiona", language: "en-GB-u-sd-gbsct", gender: .female, quality: .enhanced),
        .init(id: "fred", name: "Fred", language: "en-US", gender: .male),
        .init(id: "aaron+", name: "Aaron", language: "en-US", gender: .male, quality: .enhanced),
        .init(id: "bells", name: "Bells", language: "en-US", gender: nil, novelty: true),
        .init(id: "eddy", name: "Eddy", language: "en-US", gender: nil),
    ]

    @Test func aBritishManGetsTheBestBritishMaleVoice() {
        let id = VoiceChoice.pick(.init(gender: .male, accent: "en-GB"), from: mac)
        #expect(id == "daniel+")  // Enhanced before standard, same accent
    }

    @Test func danielComesFirstOnlyInABetterCopy() {
        let jamie = InstalledVoice(id: "jamie++", name: "Jamie", language: "en-GB", gender: .male, quality: .premium)
        let want = AuthorVoice(gender: .male, accent: "en-GB")
        #expect(VoiceChoice.pick(want, from: mac + [jamie]) == "daniel+")
        #expect(VoiceChoice.pick(want, from: mac.filter { $0.id != "daniel+" } + [jamie]) == "jamie++")
    }

    @Test func aBritishWomanGetsTheExactAccentBeforeTheFamily() {
        let id = VoiceChoice.pick(.init(gender: .female, accent: "en-GB"), from: mac)
        #expect(id == "fiona+")  // en-GB (Scottish variant) before Irish Moira
        let kate = InstalledVoice(id: "kate", name: "Kate", language: "en-GB", gender: .female)
        // An English woman before a Scottish one, even an Enhanced one.
        #expect(VoiceChoice.pick(.init(gender: .female, accent: "en-GB"), from: mac + [kate]) == "kate")
    }

    @Test func anAmericanManNeverGetsTheRoboticVoice() {
        let id = VoiceChoice.pick(.init(gender: .male, accent: "en-US"), from: mac)
        #expect(id == "aaron+")
        let withoutAaron = mac.filter { $0.id != "aaron+" }
        // No American man left but Fred: a British man reads instead.
        #expect(VoiceChoice.pick(.init(gender: .male, accent: "en-US"), from: withoutAaron) == "daniel+")
    }

    @Test func aBookKeepsItsAuthorsAccentBeforeTheirGender() {
        func book(_ gender: AuthorVoice.Gender?, _ accent: String?, from voices: [InstalledVoice]) -> String? {
            VoiceChoice.book(.init(gender: gender, accent: accent), from: voices)
        }
        let stock = mac.filter { $0.id != "aaron+" }
        #expect(book(.male, "en-US", from: mac) == "aaron+")  // Twain, with an American man installed
        #expect(book(.male, "en-US", from: stock) == "samantha")  // and without: not Daniel, not Fred
        #expect(book(.female, "en-GB", from: stock.filter { $0.id != "fiona+" }) == "moira")  // a near accent will do
        #expect(book(.male, nil, from: stock) == "daniel+")  // Tolstoy, translated: still a man
        #expect(book(.male, "en-US", from: stock.filter { $0.id != "samantha" }) == "daniel+")  // no American at all
        #expect(book(nil, "en-US", from: mac) == nil)
    }

    @Test func aTranslatedAuthorTakesABritishAccent() {
        // Homer, with an American man installed too.
        #expect(VoiceChoice.pick(.init(gender: .male, accent: nil), from: mac) == "daniel+")
        #expect(VoiceChoice.pick(.init(gender: .female, accent: nil), from: mac) == "fiona+")
    }

    @Test func aMootsTwoMenGetTwoVoicesOfNearAccents() {
        let man = AuthorVoice(gender: .male, accent: "en-US"), british = AuthorVoice(gender: .male, accent: "en-GB")
        #expect(VoiceChoice.pair([man, man], from: mac) == ["aaron+", "aaron+"])
        #expect(VoiceChoice.pair([british, british], from: mac) == ["daniel+", "arthur"])
        // No American man: two British ones, and never an Indian one for the second.
        let stock = mac.filter { !["aaron+", "arthur"].contains($0.id) }
            + [.init(id: "rishi", name: "Rishi", language: "en-IN", gender: .male)]
        #expect(VoiceChoice.pair([man, man], from: mac.filter { $0.id != "aaron+" }) == ["daniel+", "arthur"])
        #expect(VoiceChoice.pair([man, man], from: stock) == ["daniel+", "daniel+"])
        #expect(VoiceChoice.pair([man, .init(gender: nil, accent: nil)], from: mac) == ["aaron+", nil])
    }

    @Test func noGenderMeansTheSystemVoice() {
        #expect(VoiceChoice.pick(nil, from: mac) == nil)
        #expect(VoiceChoice.pick(.init(gender: nil, accent: "en-GB"), from: mac) == nil)
    }

    @Test func noVoiceOfTheGenderMeansTheSystemVoice() {
        let men = mac.filter { $0.gender == .male }
        #expect(VoiceChoice.pick(.init(gender: .female, accent: "en-GB"), from: men) == nil)
    }
}

/// The voice each of the library's authors is read in, over the voices real devices have. The
/// authors come from the web's catalog; authorVoices.test.mjs writes the fixture and checks the
/// web's rule over the same ones.
struct LibraryVoiceTests {
    struct Author: Decodable {
        let author: String
        let gender: String?
        let accent: String?
        var want: AuthorVoice { .init(gender: gender.flatMap(AuthorVoice.Gender.init), accent: accent) }
    }

    static func authors() throws -> [Author] {
        let url = try #require(Bundle.module.url(forResource: "author_voices", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode([Author].self, from: Data(contentsOf: url))
    }

    private static func voice(
        _ name: String, _ language: String, _ gender: AuthorVoice.Gender?, _ quality: InstalledVoice.Quality = .standard
    ) -> InstalledVoice {
        .init(id: quality == .standard ? name : "\(name)+", name: name, language: language, gender: gender, quality: quality)
    }

    /// What every Mac, iPhone and iPad has, with the Mac's robotic Fred.
    static let stock = [
        voice("Daniel", "en-GB", .male), voice("Karen", "en-AU", .female), voice("Moira", "en-IE", .female),
        voice("Rishi", "en-IN", .male), voice("Samantha", "en-US", .female), voice("Tessa", "en-ZA", .female),
        voice("Fred", "en-US", .male),
    ]
    /// A Mac with every voice Settings recommends, and Scottish Fiona (2026-12-08).
    static let recommended = stock + [
        voice("Aaron", "en-US", .male, .enhanced), voice("Evan", "en-US", .male, .enhanced),
        voice("Allison", "en-US", .female, .enhanced), voice("Ava", "en-US", .female, .enhanced),
        voice("Daniel", "en-GB", .male, .enhanced), voice("Jamie", "en-GB", .male, .premium),
        voice("Kate", "en-GB", .female, .enhanced), voice("Serena", "en-GB", .female, .enhanced),
        voice("Fiona", "en-GB-u-sd-gbsct", .female, .enhanced),
    ]

    @Test(arguments: [
        ("Mark Twain", "Samantha", "Aaron+"), ("Willa Cather", "Samantha", "Allison+"),
        ("Charles Dickens", "Daniel", "Daniel+"), ("Jane Austen", "Moira", "Kate+"),
        ("Homer", "Daniel", "Daniel+"), ("Leo Tolstoy", "Daniel", "Daniel+"),
    ])
    func wellKnownAuthorsAreReadInTheseVoices(author: String, onStock: String, withRecommended: String) throws {
        let want = try #require(Self.authors().first { $0.author == author }).want
        #expect(VoiceChoice.book(want, from: Self.stock) == onStock)
        #expect(VoiceChoice.book(want, from: Self.recommended) == withRecommended)
    }

    /// Americans are read by American voices, and nobody else is.
    @Test(arguments: [stock, recommended]) func everyAuthorKeepsTheirSideOfTheAtlantic(voices: [InstalledVoice]) throws {
        let gendered = try Self.authors().filter { $0.gender != nil }
        #expect(gendered.count > 100)
        for author in gendered {
            let id = VoiceChoice.book(author.want, from: voices)
            let voice = try #require(voices.first { $0.id == id }, "\(author.author) has no voice")
            #expect((voice.language == "en-US") == (author.accent == "en-US"), "\(author.author) is read by \(voice.name), \(voice.language)")
            #expect(!["Fred", "Rishi"].contains(voice.name), "\(author.author) is read by \(voice.name)")
        }
    }

    /// With the recommended voices installed, every author also gets their own gender.
    @Test func theRecommendedVoicesFitEveryAuthor() throws {
        for author in try Self.authors() where author.gender != nil {
            let id = VoiceChoice.book(author.want, from: Self.recommended)
            #expect(Self.recommended.first { $0.id == id }?.gender == author.want.gender, "\(author.author)")
        }
    }

    @Test func translatedAuthorsAreBritishInAMootToo() {
        let man = AuthorVoice(gender: .male, accent: nil)
        #expect(VoiceChoice.pair([man, man], from: Self.recommended) == ["Daniel+", "Jamie+"])
    }
}

struct CatalogPackVoiceTests {

    private func pack(_ schema: String, _ rows: [String]) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("core-\(UUID().uuidString).pack")
        var db: OpaquePointer?
        #expect(sqlite3_open(url.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        for sql in [schema] + rows { #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK, "\(sql)") }
        return url
    }

    @Test func readsTheVoiceColumns() throws {
        let url = try pack(
            "CREATE TABLE books (key TEXT, genre TEXT, book TEXT, title TEXT, author TEXT, ebook_id INTEGER, file_path TEXT, gender TEXT, accent TEXT)",
            [
                "INSERT INTO books VALUES ('fiction/Emma','fiction','Emma','Emma','Jane Austen',158,'x','female','en-GB')",
                "INSERT INTO books VALUES ('fiction/Anon','fiction','Anon','Anon',NULL,1,'y',NULL,NULL)",
                "INSERT INTO books VALUES ('fiction/Iliad','fiction','Iliad','Iliad','Homer',2,'z','male',NULL)",
            ])
        defer { try? FileManager.default.removeItem(at: url) }
        let catalog = try CatalogPack(contentsOf: url)
        #expect(catalog.voice(genre: "fiction", book: "Emma") == AuthorVoice(gender: .female, accent: "en-GB"))
        #expect(catalog.voice(genre: "fiction", book: "Iliad") == AuthorVoice(gender: .male, accent: nil))
        #expect(catalog.voice(genre: "fiction", book: "Anon") == nil)
        #expect(catalog.voice(genre: "fiction", book: "Missing") == nil)
    }

    @Test func anOlderPackWithoutTheColumnsReadsNil() throws {
        let url = try pack(
            "CREATE TABLE books (key TEXT, genre TEXT, book TEXT, title TEXT, author TEXT, ebook_id INTEGER, file_path TEXT)",
            ["INSERT INTO books VALUES ('fiction/Emma','fiction','Emma','Emma','Jane Austen',158,'x')"])
        defer { try? FileManager.default.removeItem(at: url) }
        let catalog = try CatalogPack(contentsOf: url)
        #expect(catalog.voice(genre: "fiction", book: "Emma") == nil)
        #expect(catalog.books(genre: "fiction").map(\.book) == ["Emma"])
    }
}
