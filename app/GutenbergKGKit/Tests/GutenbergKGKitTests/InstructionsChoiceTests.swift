// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The Instructions setting is a test control. A shipped build uses the default
// instructions whatever was saved, and keeps the other saved settings.

import Foundation
import Testing

@testable import GutenbergKGKit
@testable import KnowledgePressUI

@MainActor
@Suite("Instructions choice")
struct InstructionsChoiceTests {

    @Test func aShippedBuildIgnoresASavedWorkerParity() throws {
        let name = "InstructionsChoiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        let previous = AppModel.defaults
        AppModel.defaults = defaults
        defer {
            AppModel.defaults = previous
            UserDefaults.standard.removePersistentDomain(forName: name)
        }
        let saved = SynthesisTuning(temperature: 0.4, instructions: .workerParity)
        defaults.set(try JSONEncoder().encode(saved), forKey: AppModel.synthesisTuningKey)

        #expect(AppModel.initialSynthesisTuning(keepInstructions: true) == saved)
        let shipped = AppModel.initialSynthesisTuning(keepInstructions: false)
        #expect(shipped.instructions == .guide)
        #expect(shipped.temperature == 0.4)
    }
}
