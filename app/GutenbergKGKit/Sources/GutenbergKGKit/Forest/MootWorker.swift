// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Live moots: the worker holds the moot and makes each turn when asked (gutenberg_kg
// serve/moot_ops.py), as the web forest asks it (web/src/game/liveMoots.ts).

import Foundation

/// What the worker says of a moot it has started.
public struct MootStart: Decodable, Sendable {
    /// The worker's name for it.
    let moot_id: String
    /// How many turns it will have.
    public let turns: Int
    let id: String
    let topic, date, model: String?
    let trees: [Moot.Tree]

    public var held: String { moot_id }
    public var moot: Moot { Moot(self) }
}

public struct MootReply: Decodable, Sendable {
    public let turn: Moot.Turn
    /// It was the last.
    public let done: Bool
}

/// What holds a live moot: the worker in the app, a fake in tests.
public protocol MootWorker: Sendable {
    /// :param books: Two catalog keys, "<genre>/<book>".
    func startMoot(books: [String], topic: String, turns: Int) async throws -> MootStart
    /// :param held: The worker's name for the moot.
    func nextTurn(of held: String) async throws -> MootReply
    func stopMoot(_ held: String) async
}

extension WorkerClient: MootWorker {
    /// A turn can take a slow model minutes.
    private static let patience = 300.0

    private func ask<T: Decodable>(_ input: [String: Any], timeout: TimeInterval = 60) async throws -> T {
        try await post(mootToken.isEmpty ? input : input.merging(["token": mootToken]) { $1 }, timeout: timeout)
    }

    public func startMoot(books: [String], topic: String, turns: Int) async throws -> MootStart {
        let start: MootStart = try await ask(
            ["op": "moot_start", "books": books, "topic": topic, "turns": turns], timeout: Self.patience)
        guard start.trees.count == 2 else { throw WorkerError.unexpectedPayload("a moot needs two trees") }
        return start
    }

    public func nextTurn(of held: String) async throws -> MootReply {
        let reply: MootReply = try await ask(["op": "moot_turn", "moot_id": held], timeout: Self.patience)
        guard 0...1 ~= reply.turn.speaker else { throw WorkerError.unexpectedPayload("a turn's speaker is 0 or 1") }
        return reply
    }

    /// Nothing to report if it is already gone.
    public func stopMoot(_ held: String) async {
        struct Stopped: Decodable {}
        let _: Stopped? = try? await ask(["op": "moot_stop", "moot_id": held])
    }
}
