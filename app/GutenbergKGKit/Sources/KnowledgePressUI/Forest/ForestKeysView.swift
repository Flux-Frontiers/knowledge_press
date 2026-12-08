// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import SwiftUI

    /// The native forest's keys, which ? opens and closes. The keys themselves are read in
    /// `ForestDrive` and `NativeForestHost`.
    struct ForestKeys: View {
        let close: () -> Void

        private static let groups: [(title: String, keys: [(key: String, does: String)])] = [
            (
                "Drive",
                [
                    ("W S", "Forward, back"), ("A D", "Steer"), ("Shift", "Faster"), ("Space", "Brake"),
                    ("Arrows or drag", "Look around"), ("C", "Next view: behind, seat, high, god's eye, the Wheel"), ("H", "Home to the redwood"),
                ]
            ),
            ("God's eye", [("Drag", "Move over the forest"), ("Scroll or pinch", "Zoom"), ("W A S D", "Back down to the cart")]),
            ("Timeline", [("T", "Grow the forest by date, or stop"), ("C", "Round the redwood, or god's eye")]),
            ("Moots", [("M", "Two books talking"), ("Space", "Pause or play"), ("Esc", "Close")]),
            ("Browse", [("G", "Groves and exhibits"), ("B", "Every book"), ("L", "Your press")]),
            ("Guided tour", [("Q", "Start or end it"), ("Z", "Read it aloud, or stop")]),
            (
                "Books and plaques",
                [("E", "Press the book, or read the plaque"), ("R", "Open the book"), ("Click", "A tree for its card, a plaque, or the redwood for every book"), ("Esc", "Close or dismiss")]
            ),
            ("An open book", [("Space", "Read aloud, or pause"), ("Left Right", "Previous or next chapter"), ("Up Down", "Scroll")]),
            (
                "Game controller",
                [("Sticks", "Left drives, right looks around"), ("A", "Press the book, or read the plaque"), ("Triggers", "Left brakes, right goes faster")]
            ),
            ("Picture", [("1 2 3 4", "Level, best first"), ("0", "Automatic")]),
            ("Help", [("?", "Show or hide these keys")]),
        ]

        var body: some View {
            ZStack {
                Color.black.opacity(0.4)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: close)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Keys").font(.title2).fontDesign(.serif)
                        Spacer()
                        Button("Close", systemImage: "xmark", action: close)
                            .labelStyle(.iconOnly).buttonStyle(.plain).focusable(false)
                    }
                    HStack(alignment: .top, spacing: 24) {
                        column(Self.groups.prefix(5))
                        column(Self.groups.dropFirst(5))
                    }
                }
                .forestPanel(width: 680)
                // A click on the list does not close it.
                .onTapGesture {}
                .accessibilityAddTraits(.isModal)
            }
        }

        private func column(_ groups: ArraySlice<(title: String, keys: [(key: String, does: String)])>) -> some View {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                ForEach(groups, id: \.title) { group in
                    Text(group.title).font(.caption).foregroundStyle(.secondary).padding(.top, 6)
                    ForEach(group.keys, id: \.key) { row in
                        GridRow {
                            Text(row.key).fontWeight(.semibold)
                            Text(row.does)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
#endif
