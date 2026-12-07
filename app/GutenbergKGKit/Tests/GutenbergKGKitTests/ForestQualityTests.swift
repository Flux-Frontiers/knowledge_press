// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import Foundation
    import Testing

    @testable import NativeForest

    @Suite struct ForestQualityTests {
        private func frames(_ pace: inout ForestPace, _ count: Int, _ ms: (Int) -> Double) -> Int {
            (0..<count).filter { pace.tooSlow(ms($0)) }.count
        }

        @Test func slowFramesWhileSettlingDoNotCount() {
            var pace = ForestPace()
            #expect(frames(&pace, ForestPace.settle) { _ in 200 } == 0)
            #expect(frames(&pace, ForestPace.window) { _ in 10 } == 0)
        }

        @Test func aFewSlowFramesAreForgivenAndSteadyOnesAreNot() {
            var pace = ForestPace()
            _ = frames(&pace, ForestPace.settle) { _ in 10 }
            #expect(frames(&pace, ForestPace.window) { $0 % 3 == 0 ? 60 : 20 } == 0)
            #expect(frames(&pace, ForestPace.window) { _ in 34 } == 1)
        }

        @Test func theChoiceIsKeptAndAutomaticIsPerGPU() throws {
            let name = "ForestQualityTests-\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: name))
            defer { defaults.removePersistentDomain(forName: name) }
            let choice = PictureChoice(gpu: "A", defaults: defaults)
            #expect(choice.picked == nil && choice.settled == nil)
            choice.settled = .balanced
            choice.picked = .high
            #expect(PictureChoice(gpu: "A", defaults: defaults).picked == .high)
            #expect(PictureChoice(gpu: "A", defaults: defaults).settled == .balanced)
            #expect(PictureChoice(gpu: "B", defaults: defaults).settled == nil)
            choice.picked = nil
            #expect(choice.picked == nil)
        }
    }
#endif
