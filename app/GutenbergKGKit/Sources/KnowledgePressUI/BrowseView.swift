// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Browse tab — the pages/1_Browse.py flow: genres → books → chapters →
// chapter text, backed by the worker's list_genres/list_books/get_chapters/
// get_chapter ops.
//
// A NavigationStack rather than the split view it started as: the same drill
// reads correctly on a phone and on a Mac window, and it is one code path.
//
// A book row carries a Tree button when the app has a forest with that
// book's tree in it: the Forest tab, beside the tree, its card open.
//
// The genre list carries a title and author search. Author results are
// grouped by author, title results follow, and both open into the same
// chapter list the drill reaches, so search is a shortcut into the drill
// rather than a second way to read a book.

import GutenbergKGKit
import SwiftUI

struct BrowseView: View {
    @Environment(AppModel.self) private var model
    @State private var path: [BrowseStep] = []
    @State private var loadError: String?
    @State private var query = ""
    /// Every book in the corpus, for search. Reloaded whenever the
    /// genre list changes, which is also when a corpus is installed.
    @State private var shelf: [ShelvedBook] = []

    private var searching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The packs when they are installed, the worker when they are not —
    /// Browse does not need to know which, and neither does the reader.
    private var browser: any CorpusBrowser { model.browser }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if searching {
                    searchResults
                } else {
                    genreList
                }
            }
            .navigationTitle("Corpus")
            .searchable(text: $query, prompt: "Search titles and authors")
            .navigationDestination(for: BrowseStep.self) { step in
                destination(for: step)
            }
        }
        .task(id: model.genres) { await loadShelf() }
        .overlay(alignment: .bottom) {
            if let loadError {
                Label(loadError, systemImage: "exclamationmark.triangle")
                    .kpFont(.caption)
                    .padding(8)
                    .background(.orange.opacity(0.15), in: Capsule())
                    .padding()
            }
        }
    }

    private var genreList: some View {
        List(model.genres) { genre in
            NavigationLink(value: BrowseStep.books(genre.genre)) {
                HStack {
                    Text(genre.genre)
                    Spacer()
                    Text("\(genre.bookCount)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .overlay {
            if model.genres.isEmpty {
                ContentUnavailableView(
                    "No genres yet",
                    systemImage: "books.vertical",
                    description: Text(model.connectionError ?? "Connecting to the worker…"))
            }
        }
    }

    /// One section per matching author, each listing their books with the
    /// genre they are shelved under, since an author's books can sit in
    /// several. Then a Titles section with the books whose title matches,
    /// less those an author section already lists.
    private var searchResults: some View {
        let matches = AuthorSearch.search(query, in: shelf)
        let listed = Set(matches.flatMap { $0.books.map(\.id) })
        let titles = AuthorSearch.searchTitles(query, in: shelf).filter { !listed.contains($0.id) }
        return List {
            ForEach(matches) { match in
                Section {
                    ForEach(match.books) { shelved in
                        resultRow(shelved, detail: shelved.genre)
                    }
                } header: {
                    // Names as the catalog spells them, not shouted in caps.
                    Text(match.author).textCase(nil)
                }
            }
            if !titles.isEmpty {
                Section("Titles") {
                    ForEach(titles) { shelved in
                        resultRow(
                            shelved,
                            detail: [shelved.book.author, shelved.genre].compactMap { $0 }
                                .joined(separator: " · "))
                    }
                }
            }
        }
        .overlay {
            if matches.isEmpty && titles.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
    }

    private func resultRow(_ shelved: ShelvedBook, detail: String) -> some View {
        NavigationLink(
            value: BrowseStep.chapters(
                genre: shelved.genre, book: shelved.book.book,
                title: shelved.book.title ?? shelved.book.book)
        ) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(shelved.book.title ?? shelved.book.book)
                    Text(detail)
                        .kpFont(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                ForestTreeButton(genre: shelved.genre, book: shelved.book.book)
            }
        }
    }

    private func loadShelf() async {
        guard !model.genres.isEmpty else {
            shelf = []
            return
        }
        do {
            shelf = try await browser.shelf(genres: model.genres)
        } catch {
            loadError = error.localizedDescription
        }
    }

    @ViewBuilder
    private func destination(for step: BrowseStep) -> some View {
        switch step {
        case .books(let genre):
            BookListView(genre: genre, browser: browser, loadError: $loadError)
        case .chapters(let genre, let book, let title):
            ChapterListView(
                genre: genre, book: book, title: title, browser: browser, loadError: $loadError)
        case .reader(let genre, let book, let sectionId, let block):
            ChapterReaderView(
                page: BookPage(model, genre: genre, book: book, title: "", sectionId: sectionId, block: block),
                loadError: $loadError)
        }
    }
}

/// One level of the browse drill.
enum BrowseStep: Hashable {
    case books(String)
    case chapters(genre: String, book: String, title: String)
    /// `block` opens the chapter at that block, as a bookmark or Continue does.
    case reader(genre: String, book: String, sectionId: String, block: Int? = nil)
}

private struct BookListView: View {
    let genre: String
    let browser: any CorpusBrowser
    @Binding var loadError: String?
    @State private var books: [Book] = []

    var body: some View {
        List(books) { book in
            NavigationLink(
                value: BrowseStep.chapters(
                    genre: genre, book: book.book, title: book.title ?? book.book)
            ) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.title ?? book.book)
                        if let author = book.author {
                            Text(author).kpFont(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    ForestTreeButton(genre: genre, book: book.book)
                }
            }
        }
        .navigationTitle(genre)
        .task {
            do {
                books = try await browser.listBooks(genre: genre)
                loadError = nil
            } catch { loadError = error.localizedDescription }
        }
    }
}

private struct ChapterListView: View {
    @Environment(AppModel.self) private var model
    let genre: String
    let book: String
    let title: String
    let browser: any CorpusBrowser
    @Binding var loadError: String?
    @State private var chapters: [Chapter] = []

    /// Diary entries are dated (`Chapter.id` is a `"YYYY-MM-DD…"` timestamp),
    /// and one diary can hold thousands of them — Pepys alone has 2,754. A
    /// flat list at that length has no landmarks to jump by, so a diary's
    /// entries are shown by year; every other book's chapters, too few to need
    /// it, stay a single flat list exactly as before.
    private var byYear: [(year: String, entries: [Chapter])]? {
        guard genre == "diaries" else { return nil }
        let grouped = Dictionary(grouping: chapters) { String($0.id.prefix(4)) }
        return grouped.keys.sorted().map { ($0, grouped[$0] ?? []) }
    }

    private var key: String { ReadingMarks.key(genre: genre, book: book) }

    /// Continue and the bookmarks, above the chapters; nothing until the
    /// chapters load, so a place in a chapter the book lost is never offered.
    @ViewBuilder
    private var places: some View {
        let ids = chapters.map(\.id)
        if let last = model.readingMarks.lastPlace(key, in: ids) {
            Section {
                NavigationLink(
                    value: BrowseStep.reader(
                        genre: genre, book: book, sectionId: last.sectionId, block: last.block)
                ) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Continue reading")
                            Text(last.chapterTitle).kpFont(.caption).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "book")
                    }
                }
            }
        }
        let marks = model.readingMarks.bookmarks(key, in: ids)
        if !marks.isEmpty {
            Section("Bookmarks") {
                ForEach(marks) { mark in
                    NavigationLink(
                        value: BrowseStep.reader(
                            genre: genre, book: book, sectionId: mark.sectionId, block: mark.block)
                    ) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mark.chapterTitle)
                                if !mark.excerpt.isEmpty {
                                    Text(mark.excerpt)
                                        .kpFont(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                        } icon: {
                            Image(systemName: "bookmark.fill")
                        }
                    }
                    .contextMenu {
                        Button("Remove Bookmark", systemImage: "trash", role: .destructive) {
                            model.readingMarks.remove(key, id: mark.id)
                        }
                    }
                }
                .onDelete { offsets in
                    for i in offsets { model.readingMarks.remove(key, id: marks[i].id) }
                }
            }
        }
    }

    var body: some View {
        Group {
            if let byYear {
                List {
                    places
                    ForEach(byYear, id: \.year) { group in
                        Section(group.year) {
                            ForEach(group.entries) { chapter in
                                NavigationLink(
                                    value: BrowseStep.reader(
                                        genre: genre, book: book, sectionId: chapter.id)
                                ) {
                                    Text(chapter.title ?? chapter.id)
                                }
                            }
                        }
                    }
                }
            } else {
                List {
                    places
                    Section {
                        ForEach(chapters) { chapter in
                            NavigationLink(
                                value: BrowseStep.reader(genre: genre, book: book, sectionId: chapter.id)
                            ) {
                                Text(chapter.title ?? chapter.id)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(title)
        .task {
            do {
                chapters = try await browser.chapters(genre: genre, book: book)
                loadError = nil
            } catch { loadError = error.localizedDescription }
        }
    }
}

private struct ChapterReaderView: View {
    @State private var page: BookPage
    @Binding var loadError: String?

    init(page: BookPage, loadError: Binding<String?>) {
        _page = State(initialValue: page)
        _loadError = loadError
    }

    var body: some View {
        ChapterPage(page: page)
            .navigationTitle(page.content?.title ?? "Chapter")
            // The chapter heading is already the first thing in the body; a
            // large title above it printed "CHAPTER I." twice on the iPhone.
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                if page.content != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: page.toggleBookmark) {
                            Label(
                                page.marked ? "Remove Bookmark" : "Bookmark",
                                systemImage: page.marked ? "bookmark.fill" : "bookmark")
                        }
                    }
                }
                if page.voiced {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: page.toggleReading) {
                            Label(
                                page.reading == .playing ? "Pause reading" : "Read aloud",
                                systemImage: page.reading == .playing ? "pause.fill" : "play.fill")
                        }
                    }
                }
            }
            .onChange(of: page.problem) { _, problem in loadError = problem }
            // Leaving the chapter for the list, another tab or another book stops the voice.
            .onDisappear { page.closed() }
    }
}

/// A chapter's text, which follows the voice and keeps the reader's place.
struct ChapterPage: View {
    let page: BookPage

    var body: some View {
        @Bindable var page = page
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if let content = page.content {
                        Text(content.title ?? "")
                            .kpFont(.title2, weight: .bold)
                            .id(-1)
                        ForEach(Array(page.blocks.enumerated()), id: \.offset) { index, block in
                            BlockText(block: block)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    index == page.readingBlock ? Color.accentColor.opacity(0.12) : .clear,
                                    in: RoundedRectangle(cornerRadius: 6)
                                )
                                .padding(.horizontal, -6)
                                .contentShape(Rectangle())
                                // While a reading is going, tap a paragraph to read from it.
                                .onTapGesture {
                                    if page.reading != .idle, !block.spoken.isEmpty { page.read(from: index) }
                                }
                                .id(index)
                        }
                        pager(content)
                    } else {
                        ProgressView().padding(.top, 40)
                    }
                }
                .scrollTargetLayout()
                .textSelection(.enabled)
                .padding()
                .frame(maxWidth: 700, alignment: .leading)
            }
            .onChange(of: page.readingBlock) { _, block in
                guard block >= 0, page.reading == .playing else { return }
                withAnimation { proxy.scrollTo(block, anchor: .center) }
            }
            .scrollPosition(id: $page.topBlock, anchor: .top)
            .onChange(of: page.sectionId) { _, _ in proxy.scrollTo(-1, anchor: .top) }
            .task(id: page.restoreTo) {
                guard let block = page.restoreTo else { return }
                // Let the loaded chapter lay out before scrolling into it.
                try? await Task.sleep(for: .milliseconds(80))
                proxy.scrollTo(block, anchor: .top)
                page.landed(at: block)
            }
        }
        .onChange(of: page.model.bookReading.at) { _, _ in page.follow() }
        .task(id: page.sectionId) { await page.load() }
        .task { await page.loadVoice() }
    }

    private func pager(_ content: ChapterContent) -> some View {
        HStack {
            Button("◀︎ Previous") { page.turn(to: content.prevId) }
                .disabled(content.prevId == nil)
            Spacer()
            if let index = content.index, let total = content.total {
                Text("\(index + 1) / \(total)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Next ▶︎") { page.turn(to: content.nextId) }
                .disabled(content.nextId == nil)
        }
        .kpFont(.callout)
        .padding(.top, 8)
    }
}

/// One block as the page sets it: prose and verse in a serif face, verse
/// line by line, headings centered, notes and captions small and gray.
private struct BlockText: View {
    let block: ChapterBlocks.Block

    var body: some View {
        switch block.kind {
        case .verse:
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(ChapterBlocks.lines(block.runs).enumerated()), id: \.offset) { _, line in
                    Text(Self.styled(line))
                }
            }
            .kpFont(.body, design: .serif)
            .lineSpacing(3)
        case .heading:
            Text(Self.styled(block.runs))
                .kpFont(.callout, design: .serif, weight: .semibold)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
        case .note:
            Text(Self.styled(block.runs))
                .kpFont(.footnote)
                .foregroundStyle(.secondary)
        case .caption:
            Text(Self.styled(block.runs))
                .kpFont(.callout, design: .serif, italic: true)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        case .prose:
            Text(Self.styled(block.runs))
                .kpFont(.body, design: .serif)
                .lineSpacing(4)
        }
    }

    /// The runs as one attributed string: italics, bold, footnote marks
    /// raised and small, asides small in brackets.
    static func styled(_ runs: [ChapterBlocks.Run]) -> AttributedString {
        var out = AttributedString()
        for run in runs {
            switch run.style {
            case .italic:
                var piece = AttributedString(run.text)
                piece.inlinePresentationIntent = .emphasized
                out += piece
            case .bold:
                var piece = AttributedString(run.text)
                piece.inlinePresentationIntent = .stronglyEmphasized
                out += piece
            case .mark:
                var piece = AttributedString(run.text)
                piece.font = .caption2
                piece.baselineOffset = 6
                piece.foregroundColor = .secondary
                out += piece
            case .aside:
                var piece = AttributedString("[\(run.text)]")
                piece.font = .footnote
                piece.foregroundColor = .secondary
                out += piece
            case nil:
                out += AttributedString(run.text)
            }
        }
        return out
    }
}
