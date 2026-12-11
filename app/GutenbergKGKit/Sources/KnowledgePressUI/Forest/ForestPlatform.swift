// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// What the native forest's views ask of a Mac in one way and of an iPad in another.

#if canImport(NativeForest)
    import SwiftUI

    /// A label that ends in its key, "Next view · C": a Mac's as written, an iPad's without the key.
    func keyHint(_ label: String) -> String {
        #if os(macOS)
            label
        #else
            label.components(separatedBy: " · ").dropLast().joined(separator: " · ")
        #endif
    }

    extension View {
        /// Esc in a text field.
        @ViewBuilder func onEscape(_ act: @escaping () -> Void) -> some View {
            #if os(macOS)
                onExitCommand(perform: act)
            #else
                onKeyPress(.escape) {
                    act()
                    return .handled
                }
            #endif
        }
    }
#endif
