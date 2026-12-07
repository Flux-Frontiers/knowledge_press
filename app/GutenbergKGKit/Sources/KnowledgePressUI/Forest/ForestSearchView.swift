// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import GutenbergKGKit
    import NativeForest
    import SwiftUI

    /// The native forest's search (the game's HUD.tsx). The answers open upward while the field has
    /// the keys; driving, only their count stays.
    struct ForestSearch: View {
        @Bindable var host: NativeForestHost
        let drive: ForestDrive
        @FocusState private var typing: Bool
        /// Rows listed, as in the game.
        private static let most = 30

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                if host.searching {
                    if typing, !host.answers.isEmpty { list }
                    Text(count).font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search: freedom, fire, stoic", text: $host.query)
                        .textFieldStyle(.plain)
                        .focused($typing)
                        .onSubmit { if let first = host.answers.first { host.jump(to: first) } }
                        .onExitCommand { drive.takeKeys() }
                    if !host.query.isEmpty {
                        Button("Clear the search", systemImage: "xmark") {
                            host.query = ""
                            drive.takeKeys()
                        }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false)
                    } else {
                        if host.hasMoots {
                            Button("Moots: two books talking · M", systemImage: "bubble.left.and.bubble.right") { host.openMoots() }
                                .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false)
                                .help("Moots: two books talking · M")
                        }
                        if host.hasTimeline {
                            Button("Grow the forest by date · T", systemImage: "clock.arrow.circlepath") { host.openTimeline() }
                                .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false)
                                .help("Grow the forest by date · T")
                        }
                    }
                }
            }
            .forestPanel(width: 320)
            // Room for the answers.
            .onChange(of: typing) { if typing { (drive.settings.open, drive.picture.open, host.grove) = (false, false, nil) } }
        }

        private var count: String {
            let n = host.answers.count
            return "\(n) tree\(n == 1 ? "" : "s") answering" + (n == 0 ? "" : " · lanterns lead to the nearest")
        }

        private var list: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(host.answers.prefix(Self.most), id: \.book.slug) { tree in
                        TreeRow(host: host, tree: tree, under: "\(tree.book.author) · \(tree.book.genreLabel)")
                    }
                    if host.answers.count > Self.most {
                        Text("\(host.answers.count - Self.most) more; narrow the search").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(height: min(260, CGFloat(host.answers.count) * 42))
        }
    }

    /// A book in a list, how far off its tree is, and the jump there.
    struct TreeRow: View {
        let host: NativeForestHost
        let tree: ForestTree
        let under: String

        var body: some View {
            Button { host.jump(to: tree) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(tree.book.title)
                        Text(under).font(.caption).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer()
                    Text("\(host.distance(to: tree)) m").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .accessibilityHint("Jumps to its tree")
        }
    }
#endif
