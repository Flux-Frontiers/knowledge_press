// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// About screen. Reached differently per platform, on purpose — iOS/iPadOS
// present it as a sheet from a Settings row, the ordinary place a phone app
// keeps version/legal info; macOS replaces the system-supplied "About"
// command in the app menu, the ordinary place a Mac app keeps it. See
// RootViews.swift's `AdaptiveRootView` doc comment for the same reasoning
// applied to layout.

import SwiftUI

public struct AboutView: View {
    @Environment(AppModel.self) private var model

    public init() {}

    public var body: some View {
        VStack(spacing: 20) {
            if let appIconImage {
                appIconImage
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
                    .shadow(radius: 4)
            }

            VStack(spacing: 4) {
                Text("The Knowledge Press")
                    .kpFont(.title2, weight: .bold)
                Text("The Forest")
                    .kpFont(.title3, italic: true)
                    .foregroundStyle(.tint)
                Text(AppVersion.displayWithBuild)
                    .kpFont(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text("A local, source-grounded way to ask better questions of great books.")
                .kpFont(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 320)

            Divider()

            VStack(spacing: 6) {
                Text(model.aboutCaption)
                    .kpFont(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                // The app's own guide first: it is what a reader wants. The
                // engine's docs are a developer manual, so they are the
                // credit, not the destination.
                Link(
                    "The Knowledge Press guide",
                    destination: URL(string: "https://flux-frontiers.github.io/knowledge_press/docs/")!
                )
                .kpFont(.caption)
                Link(
                    "Corpus built with GutenbergKG",
                    destination: URL(string: "https://flux-frontiers.github.io/gutenberg_kg/")!
                )
                .kpFont(.caption2)
            }

            Spacer(minLength: 0)

            // The app is not Elastic-2.0 and has not been since the licence
            // split of 2026-09-14: app/ is proprietary, the engine around it
            // is Elastic-2.0, and the texts are public domain. Three things,
            // and the line said one of them.
            Text("© 2026 Eric G. Suchanek, PhD — Flux-Frontiers\nAll rights reserved · texts are public domain")
                .kpFont(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if os(macOS)
            .frame(width: 360, height: 420)
        #endif
    }
}
