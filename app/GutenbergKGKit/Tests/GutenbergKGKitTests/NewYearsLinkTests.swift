// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The App Store event's link, knowledgepress://newyears (AppModel.open): only that link acts, it
// opens the Forest tab, and with no Metal forest in the build it asks the web forest for the show.
//
// The test runner's bundle carries no forest export, so `nativeForest` is nil here and on CI. The
// Metal forest's half, NativeForestHost.newYears, needs the export and a GPU; it was checked by
// hand on an iPad (app/ios/README.md, "Checking touch on an iPad", row 15).

import Foundation
import Testing

@testable import GutenbergKGKit
@testable import KnowledgePressUI

@MainActor
struct NewYearsLinkTests {
    @Test("the New Year's link opens the forest and asks the web forest for the show")
    func theLinkAsksForTheShow() throws {
        let model = AppModel(store: nil)
        #if canImport(NativeForest)
            #expect(model.nativeForest == nil)   // else the Metal forest would take the link
        #endif
        model.open(try #require(URL(string: "knowledgepress://newyears")))
        #expect(model.openedByLink)
        #expect(model.sectionRequest?.section == .forest)
        // The page is not loaded, so the command waits for its `ready`.
        #expect(model.forest.pendingCommand == .newyears)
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
