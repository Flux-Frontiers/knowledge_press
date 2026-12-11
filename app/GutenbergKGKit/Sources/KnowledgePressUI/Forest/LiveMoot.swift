// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if canImport(NativeForest)
    import Foundation
    import GutenbergKGKit

    /// What the reader asked for.
    struct MootRequest: Equatable {
        /// Two catalog keys, "<genre>/<book>".
        let books: [String]
        let topic: String
        let turns: Int
        /// The lengths offered; the worker takes 2 to 40.
        static let lengths = [4, 6, 8, 10, 12]
    }

    /// A moot the worker is holding. Each turn is asked for as soon as the last arrives, so the
    /// worker makes the next while this one is spoken.
    @MainActor
    @Observable
    final class LiveMoot {
        let address: String
        private(set) var player: MootPlayer?
        /// Why the worker has stopped answering.
        private(set) var problem: String?
        /// Whether the finished moot was saved; nil until it is finished.
        private(set) var saved: Bool?

        @ObservationIgnored private let request: MootRequest
        @ObservationIgnored private let worker: any MootWorker
        /// The worker's name for the moot, while it holds one.
        @ObservationIgnored private var held: String?
        @ObservationIgnored private var closed = false
        /// Makes the player once the worker has started.
        @ObservationIgnored private let seat: (MootStart) -> MootPlayer
        /// Saves the finished moot; says whether it could.
        @ObservationIgnored private let save: (Moot) -> Bool

        init(
            _ request: MootRequest, worker: any MootWorker, address: String,
            seat: @escaping (MootStart) -> MootPlayer, save: @escaping (Moot) -> Bool
        ) {
            (self.request, self.worker, self.address, self.seat, self.save) = (request, worker, address, seat, save)
        }

        /// Starts the moot, or after a problem asks again for the turn that did not come.
        func run() async {
            problem = nil
            do {
                if held == nil {
                    let start = try await worker.startMoot(books: request.books, topic: request.topic, turns: request.turns)
                    // Closed while it was starting: nobody else can end it.
                    if closed { return await worker.stopMoot(start.held) }
                    held = start.held
                    player = seat(start)
                }
                while let held, let player {
                    let reply = try await worker.nextTurn(of: held)
                    if closed { return }
                    player.receive(reply)
                    if reply.done {
                        self.held = nil
                        saved = save(player.moot)
                    }
                }
            } catch {
                if !closed { problem = error.localizedDescription }
            }
        }

        /// Ends the moot on the worker if it is still being made.
        func close() {
            closed = true
            if let held { Task { [worker] in await worker.stopMoot(held) } }
            held = nil
        }
    }
#endif
