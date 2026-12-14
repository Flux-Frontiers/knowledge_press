// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if canImport(NativeForest)
    import GutenbergKGKit
    import SwiftUI

    /// A book open over the forest (Reader.tsx). Its place and bookmarks are Browse's.
    struct ForestReader: View {
        let host: NativeForestHost
        let book: ForestTree.Book
        let page: BookPage
        @AppStorage(TextScale.key) private var scale = 1.0

        var body: some View {
            ForestDialog(width: 760, close: host.closeBook) {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.genreLabel.uppercased()).font(.caption).foregroundStyle(.secondary)
                        Text(book.title).font(.title).fontDesign(.serif).lineLimit(2)
                        Text(book.author).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Group {
                        if page.voiced {
                            let playing = page.reading == .playing
                            button(playing ? "Pause reading" : "Read aloud", playing ? "pause.fill" : "play.fill", page.toggleReading)
                                .keyboardShortcut(.space, modifiers: [])
                        }
                        if page.reads { button("Stop reading", "stop.fill", page.model.bookReading.stop) }
                        if page.content != nil {
                            button(page.marked ? "Remove bookmark" : "Bookmark this page", page.marked ? "bookmark.fill" : "bookmark", page.toggleBookmark)
                        }
                        button("Smaller text", "textformat.size.smaller") { resize(-1) }.disabled(size == 0)
                        button("Larger text", "textformat.size.larger") { resize(1) }.disabled(size == TextScale.choices.count - 1)
                        // Esc, when the text or a menu has the keys; the forest's own come through its view.
                        button("Close the book", "xmark", host.closeBook).keyboardShortcut(.cancelAction)
                    }
                    .font(.title3)
                }
                if page.chapters.count > 1 || !page.bookmarks.isEmpty {
                    HStack {
                        if page.chapters.count > 1 { chapters }
                        if !page.bookmarks.isEmpty { bookmarks }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                if let problem = page.problem {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("The book could not be opened: \(problem)")
                        Button("Try again") { Task { await page.open() } }.focusable(false)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    ChapterPage(page: page)
                        .background(PageScroller(page: page))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background { arrows }
            .task { await page.open() }
        }

        /// The arrow keys when the text has the keys, as after a click in it.
        private var arrows: some View {
            Group {
                Button("Previous chapter") { page.turn(to: page.content?.prevId) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("Next chapter") { page.turn(to: page.content?.nextId) }.keyboardShortcut(.rightArrow, modifiers: [])
                Button("Scroll up") { page.scroll?(-0.4) }.keyboardShortcut(.upArrow, modifiers: [])
                Button("Scroll down") { page.scroll?(0.4) }.keyboardShortcut(.downArrow, modifiers: [])
            }
            .focusable(false)
            .opacity(0)
            .accessibilityHidden(true)
        }

        private func button(_ name: String, _ image: String, _ act: @escaping () -> Void) -> some View {
            Button(name, systemImage: image, action: act)
                .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false).help(name)
        }

        // MARK: Text size, the app's own

        private var size: Int { TextScale.choices.lastIndex { $0.value <= scale } ?? 0 }
        private func resize(_ by: Int) { scale = TextScale.choices[size + by].value }

        // MARK: Chapters and bookmarks

        private var chapters: some View {
            Menu(page.content?.title ?? "Chapter") {
                if page.genre == "diaries" {
                    // A diary can have thousands of entries, by date.
                    let years = Dictionary(grouping: page.chapters) { String($0.id.prefix(4)) }
                    ForEach(years.keys.sorted(), id: \.self) { year in Menu(year) { entries(years[year] ?? []) } }
                } else {
                    entries(page.chapters)
                }
            }
            .focusable(false)
        }

        private func entries(_ chapters: [Chapter]) -> some View {
            ForEach(chapters) { chapter in
                Button(chapter.title ?? chapter.id) { page.turn(to: chapter.id) }
            }
        }

        private var bookmarks: some View {
            Menu("Bookmarks (\(page.bookmarks.count))") {
                ForEach(page.bookmarks) { mark in
                    Button([mark.chapterTitle, mark.excerpt].filter { !$0.isEmpty }.joined(separator: " · ")) { page.go(to: mark) }
                }
            }
            .focusable(false)
            .frame(width: 160)
        }
    }

    #if os(macOS)
    /// Lets the forest's Up and Down scroll the page, whose own scroll view has no such call.
    private struct PageScroller: NSViewRepresentable {
        let page: BookPage

        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            page.scroll = { [weak view] share in
                guard let view, let pane = Self.scrollView(over: view) else { return }
                let clip = pane.contentView
                var to = clip.bounds
                to.origin.y += to.height * share * (clip.isFlipped ? 1 : -1)
                // Told as a scroll by hand: only after one does SwiftUI look for the block at the top.
                let center = NotificationCenter.default
                center.post(name: NSScrollView.willStartLiveScrollNotification, object: pane)
                NSAnimationContext.runAnimationGroup { _ in
                    clip.animator().setBoundsOrigin(clip.constrainBoundsRect(to).origin)
                } completionHandler: {
                    MainActor.assumeIsolated {
                        pane.reflectScrolledClipView(clip)
                        center.post(name: NSScrollView.didLiveScrollNotification, object: pane)
                        center.post(name: NSScrollView.didEndLiveScrollNotification, object: pane)
                    }
                }
            }
            return view
        }

        func updateNSView(_ view: NSView, context: Context) {}

        /// The front scroll view over this view's middle; a list behind the book may have one too.
        private static func scrollView(over view: NSView) -> NSScrollView? {
            func all(_ view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(all) }
            let frame = view.convert(view.bounds, to: nil), middle = NSPoint(x: frame.midX, y: frame.midY)
            return view.window?.contentView.map(all)?.last { $0.convert($0.bounds, to: nil).contains(middle) }
        }
    }
    #else
    /// Lets the forest's Up and Down scroll the page, whose own scroll view has no such call.
    private struct PageScroller: UIViewRepresentable {
        let page: BookPage

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            page.scroll = { [weak view] share in
                guard let view, let pane = Self.scrollView(over: view) else { return }
                let top = -pane.adjustedContentInset.top
                let bottom = max(top, pane.contentSize.height + pane.adjustedContentInset.bottom - pane.bounds.height)
                let y = min(bottom, max(top, pane.contentOffset.y + pane.bounds.height * share))
                pane.setContentOffset(CGPoint(x: pane.contentOffset.x, y: y), animated: true)
            }
            return view
        }

        func updateUIView(_ view: UIView, context: Context) {}

        /// The front scroll view over this view's middle; a list behind the book may have one too.
        private static func scrollView(over view: UIView) -> UIScrollView? {
            func all(_ view: UIView) -> [UIScrollView] { (view as? UIScrollView).map { [$0] } ?? view.subviews.flatMap(all) }
            let frame = view.convert(view.bounds, to: nil), middle = CGPoint(x: frame.midX, y: frame.midY)
            return view.window.map(all)?.last { $0.convert($0.bounds, to: nil).contains(middle) }
        }
    }
    #endif

    /// A book read aloud after its page closed: what it is, pause, stop, and back to the page.
    struct ListeningStrip: View {
        let host: NativeForestHost
        let reading: BookReading

        var body: some View {
            if let at = reading.at, reading.goesOn {
                HStack(spacing: 12) {
                    Button { host.openListening() } label: {
                        Label {
                            // Some books' parts carry its title: "Pride and Prejudice (Part 4 of 8)".
                            if at.chapterTitle.isEmpty || at.chapterTitle.hasPrefix(at.title) {
                                Text(at.chapterTitle.isEmpty ? at.title : at.chapterTitle)
                            } else {
                                Text("\(at.title)\(Text(" · \(at.chapterTitle)").foregroundStyle(.secondary))")
                            }
                        } icon: {
                            Image(systemName: "book")
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .help("Open the book")
                    let playing = reading.state == .playing
                    Button(playing ? "Pause reading" : "Go on reading", systemImage: playing ? "pause.fill" : "play.fill", action: reading.toggle)
                        .labelStyle(.iconOnly)
                    Button("Stop reading", systemImage: "stop.fill", action: reading.stop).labelStyle(.iconOnly)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .forestPanel(width: 500)
            }
        }
    }
#endif
