// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The links to a show, knowledgepress://newyears (the App Store event's) and knowledgepress://drones
// (AppModel.open): only they act, each
// opens the Forest tab, and with no Metal forest in the build it asks the web forest for the show.
//
// The test runner's bundle carries no forest export, so `nativeForest` is nil here and on CI. The
// Metal forest's half, NativeForestHost.play, needs the export and a GPU; it was checked by
// hand on an iPad (app/ios/README.md, "Checking touch on an iPad", row 15).

import Foundation
import Testing

@testable import GutenbergKGKit
@testable import KnowledgePressUI

@MainActor
struct NewYearsLinkTests {
    @Test("a show's link opens the forest and asks the web forest for the show", arguments: [
        ("knowledgepress://newyears", ForestCommand.newyears), ("knowledgepress://drones", .drones),
    ])
    func theLinkAsksForTheShow(_ link: String, _ show: ForestCommand) throws {
        let model = AppModel(store: nil)
        #if canImport(NativeForest)
            #expect(model.nativeForest == nil)   // else the Metal forest would take the link
        #endif
        model.open(try #require(URL(string: link)))
        #expect(model.openedByLink)
        #expect(model.sectionRequest?.section == .forest)
        // The page is not loaded, so the command waits for its `ready`.
        #expect(model.forest.pendingCommand == show)
    }

    @Test("any other link only opens the app", arguments: [
        "knowledgepress://", "knowledgepress://fireworks", "knowledgepress:newyears", "https://newyears",
        "otherapp://newyears",
    ])
    func otherLinksDoNothing(_ link: String) throws {
        let model = AppModel(store: nil)
        model.open(try #require(URL(string: link)))
        #expect(!model.openedByLink)
        #expect(model.sectionRequest == nil)
        #expect(model.forest.pendingCommand == nil)
    }
}
