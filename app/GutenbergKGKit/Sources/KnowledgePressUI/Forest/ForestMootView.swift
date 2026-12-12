// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if canImport(NativeForest)
    import GutenbergKGKit
    import NativeForest
    import SwiftUI

    /// The two trees' colors: their bubbles, their names and their ring in the forest (moots.ts).
    enum MootColor {
        static let hex = ["#9fd38a", "#e39ad9"]
        static let all = [Color(red: 0.624, green: 0.827, blue: 0.541), Color(red: 0.890, green: 0.604, blue: 0.851)]
    }

    /// A new moot to hold, the reader's own, then the shipped ones; picking one plays it.
    struct MootList: View {
        let host: NativeForestHost
        let drive: ForestDrive
        @State private var height: CGFloat = 400
        @State private var deleting: Moot.Entry?

        var body: some View {
            ForestDialog(close: host.closeMoots) {
                MootHeader(over: "Books that talk to each other", title: Text("Moots"), close: host.closeMoots)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if let worker = host.worker() { MootForm(host: host, drive: drive, address: worker.address) }
                        if !host.yours.moots.isEmpty {
                            heading("Your moots")
                            ForEach(host.yours.moots.map(\.entry)) { moot in
                                HStack {
                                    row(moot)
                                    Button("Delete \(moot.title)", systemImage: "trash") { deleting = moot }
                                        .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false).help("Delete")
                                }
                            }
                            if !host.moots.isEmpty { heading("From the press") }
                        }
                        ForEach(host.moots) { row($0) }
                        if let problem = host.mootProblem { Text(problem).foregroundStyle(.secondary) }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                }
                .frame(maxHeight: height)
            }
            .confirmationDialog(
                "Delete this moot from \(thisDevice)?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                presenting: deleting
            ) { moot in
                Button("Delete", role: .destructive) { host.delete(moot: moot.id) }
            } message: { Text($0.title) }
        }

        private func heading(_ text: String) -> some View {
            Text(text.uppercased()).font(.caption).foregroundStyle(.secondary).padding(.top, 6)
        }

        private func row(_ moot: Moot.Entry) -> some View {
            Button { host.play(moot) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(moot.title).font(.title3).fontDesign(.serif).multilineTextAlignment(.leading)
                    Text("\(moot.date) · \(moot.turns) turns").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                .mootRow()
            }
            .buttonStyle(.plain).focusable(false)
        }
    }

    /// Two books, a topic and a length for a new moot.
    private struct MootForm: View {
        let host: NativeForestHost
        let drive: ForestDrive
        let address: String
        @State private var open = false
        @State private var books: [ForestTree.Book?] = [nil, nil]
        @State private var topic = ""
        @State private var turns = 8

        private var keys: [String] { books.compactMap { $0 }.map { "\($0.genre)/\($0.book)" } }
        private var ready: Bool { Set(keys).count == 2 }

        var body: some View {
            if open {
                VStack(alignment: .leading, spacing: 10) {
                    MootBookField(label: "First book", color: MootColor.all[0], all: host.mootBooks, drive: drive, book: $books[0])
                    MootBookField(label: "Second book", color: MootColor.all[1], all: host.mootBooks, drive: drive, book: $books[1])
                    if keys.count == 2, !ready { Text("Pick two different books.").font(.caption).foregroundStyle(.secondary) }
                    TextField("Topic: virtue, jealousy, the sea", text: $topic)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(start)
                        .onEscape { drive.takeKeys() }
                    HStack {
                        Text("Turns")
                        ForEach(MootRequest.lengths, id: \.self) { n in
                            Button { turns = n } label: {
                                Text("\(n)").monospacedDigit().frame(width: 34).padding(.vertical, 4)
                                    .background(.white.opacity(n == turns ? 0.22 : 0.06), in: RoundedRectangle(cornerRadius: 6))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).focusable(false)
                            .accessibilityLabel("\(n) turns")
                            .accessibilityAddTraits(n == turns ? .isSelected : [])
                        }
                        Spacer()
                        Button("Cancel") {
                            open = false
                            drive.takeKeys()
                        }
                        .focusable(false)
                        Button("Start the moot", action: start).buttonStyle(.borderedProminent).focusable(false).disabled(!ready)
                    }
                    Text("Worker: \(address). Change it in the app's Settings, under Worker.").font(.caption).foregroundStyle(.secondary)
                }
                .mootRow()
            } else {
                Button { open = true } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Hold a new moot").font(.title3).fontDesign(.serif)
                        Text("Pick two books and a topic; your GutenbergKG worker makes each turn as you watch.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .mootRow()
                }
                .buttonStyle(.plain).focusable(false)
            }
        }

        private func start() {
            guard ready else { return }
            host.hold(moot: MootRequest(books: keys, topic: topic.trimmingCharacters(in: .whitespaces), turns: turns))
        }
    }

    /// Types toward a book and picks it from those that match; Return picks the first.
    private struct MootBookField: View {
        let label: String
        let color: Color
        let all: [ForestTree.Book]
        let drive: ForestDrive
        @Binding var book: ForestTree.Book?
        @State private var text = ""
        @FocusState private var typing: Bool

        private var matches: [ForestTree.Book] {
            let q = text.trimmingCharacters(in: .whitespaces)
            return q.isEmpty ? [] : Array(all.filter { $0.title.localizedStandardContains(q) || $0.author.localizedStandardContains(q) }.prefix(5))
        }

        var body: some View {
            if let book {
                HStack {
                    Text(book.title).italic().foregroundStyle(color)
                    Text(book.author).foregroundStyle(.secondary)
                    Spacer()
                    Button("Pick another", systemImage: "xmark") { self.book = nil }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false)
                }
                .lineLimit(1)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    TextField("\(label): type a title or author", text: $text)
                        .textFieldStyle(.roundedBorder)
                        .focused($typing)
                        .onSubmit { if let first = matches.first { pick(first) } }
                        .onEscape { drive.takeKeys() }
                    ForEach(matches, id: \.slug) { match in
                        Button { pick(match) } label: {
                            Text("\(match.title) · \(match.author)").lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 2).padding(.horizontal, 8)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).focusable(false)
                    }
                }
            }
        }

        private func pick(_ match: ForestTree.Book) { (book, text) = (match, "") }
    }

    /// While the worker starts a moot, or why it would not.
    struct MootWait: View {
        let host: NativeForestHost
        let live: LiveMoot

        var body: some View {
            ForestDialog(close: host.closeMoots) {
                MootHeader(over: "Live", title: Text("A new moot"), close: host.closeMoots)
                if let problem = live.problem {
                    Text("The moot could not start: \(problem)")
                    Text("It needs a GutenbergKG worker at \(live.address), with a language model behind it.").foregroundStyle(.secondary)
                    Button("Try again") { Task { await live.run() } }.focusable(false)
                } else {
                    Text("Asking the worker to seat the two books...").foregroundStyle(.secondary)
                }
            }
        }
    }

    /// A moot playing: a bubble a turn, the first tree's on the left and the second's on the right.
    struct MootView: View {
        let host: NativeForestHost
        let player: MootPlayer
        /// Set while the worker makes it.
        var live: LiveMoot?

        private var moot: Moot { player.moot }
        private var names: [String] { moot.trees.map(\.title) }
        private var about: String {
            let saved = live?.saved.map { $0 ? "saved to Your moots" : "could not be saved" }
            return [moot.date, moot.model, live == nil ? "" : "live", saved ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        }

        var body: some View {
            ForestDialog(close: host.closeMoots) {
                MootHeader(
                    over: "A moot\(moot.topic.map { " on \($0)" } ?? "")", title: Text("\(name(0)) and \(name(1))"), under: about,
                    close: host.closeMoots)
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(spacing: 14) {
                            ForEach(moot.turns.prefix(player.shown), id: \.turn) { turn in
                                Bubble(turn: turn, names: names, speaking: player.playing && turn == player.current).id(turn.turn)
                            }
                            if let problem = live?.problem {
                                HStack {
                                    Text("The next turn did not come: \(problem)")
                                    Button("Try again") { Task { await live?.run() } }.focusable(false)
                                }
                                .id(Self.end)
                            } else if let side = player.waiting {
                                Text("\(names[side]) is thinking...").italic().foregroundStyle(MootColor.all[side])
                                    .frame(maxWidth: .infinity, alignment: side == 0 ? .leading : .trailing)
                                    .id(Self.end)
                            }
                        }
                        .padding(6)
                    }
                    .onChange(of: [player.shown, player.current?.turn ?? Self.end, live?.problem == nil ? 0 : 1]) {
                        withAnimation { scroll.scrollTo(live?.problem == nil ? player.current?.turn ?? Self.end : Self.end, anchor: .bottom) }
                    }
                }
                HStack(spacing: 16) {
                    Button(
                        player.playing ? "Pause" : player.over ? "Play again" : "Play",
                        systemImage: player.playing ? "pause.fill" : "play.fill", action: player.toggle)
                    Button(
                        player.aloud ? "Stop reading moots aloud" : "Read moots aloud",
                        systemImage: player.aloud ? "speaker.wave.2" : "speaker.slash", action: player.toggleAloud
                    )
                    .labelStyle(.iconOnly)
                    .help(player.aloud ? "Stop reading moots aloud" : "Read moots aloud")
                    Spacer()
                    Text("Turn \(min(player.shown, player.total)) of \(player.total)").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    Spacer()
                    Button("Next", systemImage: "chevron.right", action: player.next)
                        .disabled(!player.hasNext)
                }
                .buttonStyle(.borderless).focusable(false)
            }
        }

        /// The line after the last turn, to scroll to.
        private static let end = -1

        private func name(_ side: Int) -> Text { Text(names[side]).italic().foregroundStyle(MootColor.all[side]) }
    }

    private struct Bubble: View {
        let turn: Moot.Turn
        let names: [String]
        let speaking: Bool

        private var color: Color { MootColor.all[turn.speaker] }
        private var side: HorizontalAlignment { turn.speaker == 0 ? .leading : .trailing }

        private var text: AttributedString {
            Moot.mark(turn.text, names: names).reduce(into: AttributedString()) { all, span in
                var s = AttributedString(span.text)
                switch span.kind {
                case .plain: break
                case .name(let side):
                    s.foregroundColor = MootColor.all[side]
                    s.inlinePresentationIntent = [.stronglyEmphasized, .emphasized]
                case .quote: s.inlinePresentationIntent = .stronglyEmphasized
                case .tag:
                    s.foregroundColor = .secondary
                    s.font = .caption
                }
                all += s
            }
        }

        var body: some View {
            VStack(alignment: side, spacing: 4) {
                VStack(alignment: side, spacing: 4) {
                    Text("[\(turn.turn)] \(names[turn.speaker])").font(.title3.weight(.semibold)).italic().foregroundStyle(color)
                    Text(text).font(.title3).lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .fontDesign(.serif)
                .padding(12)
                .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(color, lineWidth: 2))
                .shadow(color: color.opacity(speaking ? 0.45 : 0), radius: 8)
                if !turn.cites.isEmpty {
                    Text("cites \(turn.cites.map(\.name).joined(separator: ", "))")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(turn.speaker == 0 ? .leading : .trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(turn.speaker == 0 ? .trailing : .leading, 80)
        }
    }

    private struct MootHeader: View {
        let over: String
        let title: Text
        var under = ""
        let close: () -> Void

        var body: some View {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(over.uppercased()).font(.caption).foregroundStyle(.secondary)
                    title.font(.title).fontDesign(.serif)
                    if !under.isEmpty { Text(under).font(.callout).foregroundStyle(.secondary) }
                }
                Spacer()
                Button("Close", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly).buttonStyle(.plain).focusable(false).font(.title3)
            }
        }
    }

    extension View {
        fileprivate func mootRow() -> some View {
            frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
    }

    /// A card over the dimmed forest; a click outside closes it.
    struct ForestDialog<Content: View>: View {
        var width: CGFloat = 720
        let close: () -> Void
        @ViewBuilder let content: Content

        var body: some View {
            ZStack {
                Color.black.opacity(0.45)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: close)
                VStack(alignment: .leading, spacing: 12) { content }
                    .padding(8)
                    .forestPanel(width: width)
                    .onTapGesture {}
                    .accessibilityAddTraits(.isModal)
                    .padding(24)
            }
        }
    }
#endif
