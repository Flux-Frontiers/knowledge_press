// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if canImport(NativeForest)
    import GutenbergKGKit
    import NativeForest
    import SwiftUI

    /// The groves, the exhibits, every book and the press as tabs of one panel (HUD.tsx BrowsePanel).
    struct ForestBrowse: View {
        let host: NativeForestHost
        let drive: ForestDrive
        let map: ForestMap
        let tab: NativeForestHost.Browse

        var body: some View {
            ForestDialog(width: 560, close: host.closeBrowse) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 4) {
                        title("Groves", .groves, key: "G")
                        title("Exhibits", .exhibits, key: "X")
                        title("Books", .books, key: "B")
                        title("Press · \(host.progress.library.count)", .press, key: "L")
                        Spacer()
                        Button("Close", systemImage: "xmark", action: host.closeBrowse)
                            .labelStyle(.iconOnly).buttonStyle(.plain).focusable(false).font(.title3)
                    }
                    switch tab {
                    case .groves: GrovesTab(host: host, map: map)
                    case .exhibits: ExhibitsTab(host: host, map: map)
                    case .books: BooksTab(host: host, map: map)
                    case .press: PressTab(host: host)
                    }
                }
                .frame(maxHeight: 640, alignment: .top)
            }
        }

        private func title(_ name: String, _ to: NativeForestHost.Browse, key: String) -> some View {
            Button { host.open(to) } label: {
                Text(name).monospacedDigit()
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(tab == to ? Color.accentColor : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help(keyHint("\(name) · \(key)"))
            .accessibilityAddTraits(tab == to ? .isSelected : [])
        }
    }

    /// A jump to each grove.
    private struct GrovesTab: View {
        let host: NativeForestHost
        let map: ForestMap

        var body: some View {
            Text("Jump to a grove.").font(.callout).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(map.groves, id: \.genre) { g in
                        StandRow(host: host, label: g.label, under: "\(host.trees(in: g).count) trees" + (host.progress.grovesVisited.contains(g.genre) ? " · visited" : ""), stand: g.stand) {
                            Circle().fill(Color(hex: g.color)).frame(width: 12, height: 12)
                        }
                    }
                }
            }
        }
    }

    /// A jump to each exhibit.
    private struct ExhibitsTab: View {
        let host: NativeForestHost
        let map: ForestMap

        var body: some View {
            Text("Jump to an exhibit.").font(.callout).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // The Wheel is seen from above, not driven to: its row flies down onto the table.
                    Button { host.visitWheel() } label: {
                        HStack(spacing: 12) {
                            Rectangle().fill(Color(hex: "#c9a24a")).frame(width: 9, height: 9).rotationEffect(.degrees(45)).frame(width: 16)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("The Wayfarer\u{2019}s Wheel")
                                Text("Exhibit \u{b7} the view down on its table").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .accessibilityHint("Shows the Wheel from above")
                    ForEach(map.exhibits, id: \.id) { e in
                        StandRow(host: host, label: e.label, under: "Exhibit", stand: e.stand) {
                            Rectangle().fill(Color(hex: "#c9a24a")).frame(width: 9, height: 9).rotationEffect(.degrees(45))
                        }
                    }
                }
            }
        }
    }

    /// A row that jumps to a grove or an exhibit.
    private struct StandRow<Mark: View>: View {
        let host: NativeForestHost
        let label: String
        let under: String
        let stand: ForestMap.Stand
        @ViewBuilder let mark: () -> Mark

        var body: some View {
            Button { host.jump(to: stand) } label: {
                HStack(spacing: 12) {
                    mark().frame(width: 16)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(label)
                        Text(under).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .accessibilityHint("Jumps there")
        }
    }

    /// Every book by grove, with a filter; Return jumps to the first.
    private struct BooksTab: View {
        let host: NativeForestHost
        let map: ForestMap
        @State private var filter = ""
        @FocusState private var typing: Bool

        var body: some View {
            let sections = map.groves.map { (grove: $0, trees: host.trees(in: $0, answering: filter)) }.filter { !$0.trees.isEmpty }
            let shown = sections.reduce(0) { $0 + $1.trees.count }
            Text("\(shown == host.books ? "" : "\(shown) of ")\(host.books) books. Pick one to jump to its tree.")
                .font(.callout).monospacedDigit().foregroundStyle(.secondary)
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Filter by title, author, genre", text: $filter)
                    .textFieldStyle(.plain)
                    .focused($typing)
                    .onSubmit { if let first = sections.first?.trees.first { host.jump(to: first) } }
                    .onEscape { host.closeBrowse() }
            }
            .padding(8)
            .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 6))
            .task { typing = true }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                    ForEach(sections, id: \.grove.genre) { grove, trees in
                        Section {
                            ForEach(trees, id: \.book.slug) { tree in
                                TreeRow(
                                    host: host, tree: tree,
                                    under: "\(tree.book.author) · \(tree.book.chunks.formatted()) chunks"
                                        + (host.progress.library.contains(tree.book.slug) ? " · in the press" : ""))
                            }
                        } header: {
                            heading(grove, trees.count)
                        }
                    }
                }
            }
        }

        private func heading(_ grove: ForestMap.Grove, _ count: Int) -> some View {
            HStack(spacing: 8) {
                Circle().fill(Color(hex: grove.color)).frame(width: 10, height: 10)
                Text("\(grove.label) · \(count)").fontWeight(.semibold)
                if let tree = grove.tree { (Text(tree.common + " · ") + Text(tree.latin).italic()).foregroundStyle(.secondary) }
                Spacer()
            }
            .font(.caption).lineLimit(1)
            .padding(.vertical, 6)
            .background(Color(red: 0.10, green: 0.125, blue: 0.19))
        }
    }

    /// The books pressed, after the ones a caught crate brought that wait to be pressed: open one,
    /// or go to its tree.
    private struct PressTab: View {
        let host: NativeForestHost
        @State private var emptying = false

        var body: some View {
            let pressed = host.pressed, delivered = host.progress.deliveries
            let rows = host.waiting + pressed
            Text("\(pressed.count) collected of \(host.books)").font(.callout).monospacedDigit().foregroundStyle(.secondary)
            if rows.isEmpty {
                Text(ForestKeys.pressing).foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(rows, id: \.book.slug) { tree in
                            let mark =
                                !delivered.contains(tree.book.slug) ? ""
                                : host.progress.library.contains(tree.book.slug) ? " · Delivered" : " · Delivered, press it at its tree"
                            HStack {
                                TreeRow(host: host, tree: tree, under: "\(tree.book.author) · \(tree.book.genreLabel)\(mark)")
                                Button("Open \(tree.book.title)", systemImage: "book") {
                                    host.closeBrowse()
                                    host.read(tree.book)
                                }
                                .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false).help("Open the book")
                            }
                        }
                    }
                }
                Button("Empty the press") { emptying = true }
                    .focusable(false).disabled(pressed.isEmpty)
                    .confirmationDialog("Empty the press?", isPresented: $emptying) {
                        Button("Empty the press", role: .destructive) { host.emptyPress() }
                    } message: {
                        Text("Every book comes out, and the achievements that count them start over. Quests done stay done.")
                    }
            }
        }
    }
#endif
