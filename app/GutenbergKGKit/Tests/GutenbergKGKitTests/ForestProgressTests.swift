// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest's progress keeps the game's rules. web/tests/forestProgress.test.mjs replays
// the same fixture through the game.

import Foundation
import Testing

@testable import GutenbergKGKit

struct ForestProgressTests {
    private func fixture() throws -> [String: [[String: Any]]] {
        let url = try #require(Bundle.module.url(forResource: "Fixtures/forest_progress", withExtension: "json"))
        return try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: [[String: Any]]])
    }

    /// What the app would write, as plain JSON.
    private func json(_ p: ForestProgress) throws -> NSDictionary {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as? NSDictionary)
    }

    @Test func readsSavesAsTheGameDoes() throws {
        let loads = try #require(try fixture()["loads"])
        #expect(loads.count == 5)
        for load in loads {
            let data = try JSONSerialization.data(withJSONObject: #require(load["save"]))
            let got = try json(JSONDecoder().decode(ForestProgress.self, from: data))
            #expect(got == load["want"] as? NSDictionary)
        }
    }

    @Test func playsAsTheGameDoes() throws {
        var p = ForestProgress()
        let play = try #require(try fixture()["play"])
        #expect(play.count == 30)
        for (i, move) in play.enumerated() {
            let step = try #require(move["step"] as? [String: Any])
            let slug = step["slug"] as? String ?? "", grove = step["grove"] as? String ?? ""
            let night = step["night"] as? Bool ?? false
            switch step["do"] as? String {
            case "empty": p.emptyPress()
            case "press": p.press(slug, night: night)
            case "read": p.read(slug, night: night)
            case "deliver": p.deliver(slug)
            case "plaque": p.read(plaque: step["exhibit"] as? String ?? "")
            case "moot": p.watch(moot: step["id"] as? String ?? "")
            case "enter": p.enter(grove: grove)
            case "setOff": p.startRide()
            case "stop": p.stop(at: grove)
            case "home":
                p.finishLap(groves: step["groves"] as? [String] ?? [], season: step["season"] as? String ?? "")
            default: Issue.record("unknown step \(step)")
            }
            #expect(try json(p) == move["want"] as? NSDictionary, "step \(i)")
        }
    }

    @Test func fileKeepsProgressAndSetsADamagedSaveAside() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = ForestProgressFile(url: dir.appendingPathComponent("Forest/progress.json"))
        #expect(file.load() == ForestProgress())
        var p = ForestProgress()
        p.press("hamlet", night: true)
        p.stop(at: "drama")
        try file.save(p)
        #expect(file.load() == p)

        try Data("{\"library\": [\"ham".utf8).write(to: file.url)
        #expect(file.load() == ForestProgress())
        let left = try FileManager.default.contentsOfDirectory(atPath: file.url.deletingLastPathComponent().path)
        #expect(left.count == 1 && left[0].contains("damaged"))
    }

    @Test func mergingLosesNothing() throws {
        func progress(_ json: String) throws -> ForestProgress {
            try JSONDecoder().decode(ForestProgress.self, from: Data(json.utf8))
        }
        var p = try progress(
            """
            {"library": ["emma"], "groveVisits": {"drama": 3, "horror": 1}, "quests": ["three"], "deliveries": ["emma"],
             "ring": {"stops": ["drama"], "laps": 1, "seasons": ["summer"]}}
            """)
        let web = try progress(
            """
            {"library": ["hamlet", "emma"], "plaques": ["dna"], "moots": ["m"], "nightBooks": ["emma"],
             "grovesVisited": ["drama"], "groveVisits": {"drama": 2, "letters": 4}, "reads": {"emma": 2},
             "quests": ["hamlet"], "deliveries": ["hamlet"], "ring": {"stops": ["letters"], "laps": 4, "seasons": ["winter"]}}
            """)
        p.merge(web)
        let want = try progress(
            """
            {"library": ["emma", "hamlet"], "plaques": ["dna"], "moots": ["m"], "nightBooks": ["emma"],
             "grovesVisited": ["drama"], "groveVisits": {"drama": 3, "horror": 1, "letters": 4}, "reads": {"emma": 2},
             "quests": ["three", "hamlet"], "deliveries": ["emma", "hamlet"], "ring": {"stops": ["drama", "letters"], "laps": 4, "seasons": ["summer", "winter"]}}
            """)
        #expect(p == want)
        p.merge(web)
        #expect(p == want)

        // Into nothing, the web save comes over whole.
        var fresh = ForestProgress()
        fresh.merge(web)
        #expect(fresh == web)

        // A lap under way beats a finished one, either way round; a finished one beats none.
        let done = try progress(#"{"ring": {"stops": ["drama", "letters"], "laps": 1, "lapDone": true}}"#)
        let underway = try progress(#"{"ring": {"stops": ["horror"]}}"#)
        for (a, b, stops) in [(done, underway, 1), (underway, done, 1), (done, ForestProgress(), 2), (ForestProgress(), done, 2)] {
            var merged = a
            merged.merge(b)
            #expect(merged.ring.stops.count == stops && merged.ring.lapDone == (stops == 2) && merged.ring.laps == 1)
        }
    }

    @Test func webProgressIsNewsOnlyWhenItChanged() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = ForestProgressFile(url: dir.appendingPathComponent("progress.json"))
        var web = ["k": #"{"library": ["hamlet"], "preferences": {"readingAt": {"hamlet": [3, 12]}}}"#, "moots": "[]"]
        #expect(file.news(in: [:], key: "k") == nil)
        #expect(file.news(in: web, key: "k")?.library == ["hamlet"])
        try file.keep(web: web)
        #expect(file.news(in: web, key: "k") == nil)
        web["k"] = #"{"library": ["hamlet", "emma"]}"#
        #expect(file.news(in: web, key: "k")?.library == ["hamlet", "emma"])
        web["k"] = "not a save"
        #expect(file.news(in: web, key: "k") == nil)
    }

    @Test func aGroveCountsAgainOnlyAfterLeaving() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        // Edges 20 m out.
        try Data(
            """
            {"exhibits": [], "chunks": [{"genre": "a", "species": "oak", "x": 0, "z": 0, "radius": 26},
                        {"genre": "b", "species": "fir", "x": 100, "z": 0, "radius": 26}]}
            """.utf8
        ).write(to: url)
        var groves = try ForestGroves(manifest: url)
        let seen = [30, 19, 5, 22, 19, 26, 19, 90, 10].map { groves.arrival($0, 0) }
        #expect(seen == [nil, "a", nil, nil, nil, nil, "a", "b", "a"])
    }
}
