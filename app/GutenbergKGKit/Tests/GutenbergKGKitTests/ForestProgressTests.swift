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
        #expect(play.count == 20)
        for (i, move) in play.enumerated() {
            let step = try #require(move["step"] as? [String: Any])
            let slug = step["slug"] as? String ?? "", grove = step["grove"] as? String ?? ""
            let night = step["night"] as? Bool ?? false
            switch step["do"] as? String {
            case "press": p.press(slug, night: night)
            case "read": p.read(slug, night: night)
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

    @Test func aGroveCountsAgainOnlyAfterLeaving() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        // Edges 20 m out.
        try Data(
            """
            {"chunks": [{"genre": "a", "x": 0, "z": 0, "radius": 26}, {"genre": "b", "x": 100, "z": 0, "radius": 26}]}
            """.utf8
        ).write(to: url)
        var groves = try ForestGroves(manifest: url)
        let seen = [30, 19, 5, 22, 19, 26, 19, 90, 10].map { groves.arrival($0, 0) }
        #expect(seen == [nil, "a", nil, nil, nil, nil, "a", "b", "a"])
    }
}
