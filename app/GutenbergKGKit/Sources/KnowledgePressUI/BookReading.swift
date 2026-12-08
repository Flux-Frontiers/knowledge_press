// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// A book read aloud chapter after chapter, whether or not its page is open (the web forest's
// bookReading.ts), and the page itself: the chapter on it, the place in it, and what its buttons
// do. Browse and the native forest each put their own buttons round the same page.

import GutenbergKGKit
import Observation

/// The book being read aloud. One per app, over its one voice.
@MainActor
@Observable
final class BookReading {
    /// The chapter being read.
    struct Place: Equatable {
        let key: String
        let title: String
        let sectionId: String
        let chapterTitle: String
    }

    /// What a reading needs to go on by itself.
    struct Book {
        let key: String
        let title: String
        /// Goes on after the book's page closes.
        var goesOn = false
        /// The voice and speed, asked for at each chapter.
        let voice: @MainActor () -> (id: String?, rate: Double)
        let chapter: (String) async throws -> ChapterContent
    }

    /// The chapter being read, or held at; nil when no book is.
    private(set) var at: Place?
    private(set) var goesOn = false
    /// Paused between two chapters, with no voice to hold.
    private var held = false

    /// Told each block as it is said.
    @ObservationIgnored var onBlock: (Place, Int) -> Void = { _, _ in }

    private let voice: ReadAloud
    /// The reading under way; a chapter that loads for any other is dropped.
    @ObservationIgnored private var session = 0
    /// The next chapter, loaded while held.
    @ObservationIgnored private var next: (() -> Void)?

    init(voice: ReadAloud) {
        self.voice = voice
        voice.onBlock = { [weak self] block in
            if let self, let at { onBlock(at, block) }
        }
    }

    /// Between two chapters it counts as playing.
    var state: ReadAloud.State { at == nil ? .idle : held || voice.state == .paused ? .paused : .playing }
    /// The block being said, or -1.
    var block: Int { voice.block }

    /// Read a book from a place, replacing any reading.
    ///
    /// :param content: The chapter `sectionId` names.
    /// :param from: The block to start at.
    func read(_ book: Book, sectionId: String, content: ChapterContent, from: Int) {
        session += 1
        (held, next, goesOn) = (false, nil, book.goesOn)
        say(book, sectionId, content, from: from)
    }

    private func say(_ book: Book, _ sectionId: String, _ content: ChapterContent, from: Int) {
        at = Place(key: book.key, title: book.title, sectionId: sectionId, chapterTitle: content.title ?? "")
        let (id, rate) = book.voice()
        let spoken = ChapterBlocks.blocks(content.text, title: content.title ?? "").map(\.spoken)
        voice.read(spoken, from: from, voiceID: id, rate: rate) { [weak self] in
            self?.turn(book, to: content.nextId)
        }
    }

    private func turn(_ book: Book, to sectionId: String?) {
        guard let sectionId else { return stop() }
        let mine = session
        Task {
            let content = try? await book.chapter(sectionId)
            guard mine == session else { return }
            guard let content else { return stop() }
            if held {
                next = { [weak self] in self?.say(book, sectionId, content, from: 0) }
            } else {
                say(book, sectionId, content, from: 0)
            }
        }
    }

    func pause() {
        guard at != nil else { return }
        if voice.state == .idle { held = true } else { voice.pause() }
    }

    func resume() {
        guard held else { return voice.resume() }
        held = false
        next?()
        next = nil
    }

    func toggle() { if state == .playing { pause() } else { resume() } }

    /// Stop and forget the book.
    func stop() {
        session += 1
        (at, held, next, goesOn) = (nil, false, nil, false)
        voice.stop()
    }
}

/// One book open at a chapter.
@MainActor
@Observable
final class BookPage {
    let genre: String
    let book: String
    let title: String
    let model: AppModel
    /// Reading aloud goes on after the page closes.
    let goesOn: Bool

    /// The chapter to show; nil until the book's chapters are known.
    private(set) var sectionId: String? {
        didSet { if sectionId != oldValue { (tracking, topBlock) = (false, nil) } }
    }
    private(set) var content: ChapterContent?
    /// The chapter cut into blocks once, when it loads, not on every highlight.
    private(set) var blocks: [ChapterBlocks.Block] = []
    /// Why the book or the chapter would not load.
    private(set) var problem: String?
    /// The book's chapters, when the page was opened by the book.
    private(set) var chapters: [Chapter] = []

    /// The block at the top of the page; -1 is the chapter heading.
    var topBlock: Int? { didSet { if topBlock != oldValue { moved() } } }
    /// Scrolls by a share of the page's height, for keys the page does not get itself.
    @ObservationIgnored var scroll: ((Double) -> Void)?
    /// A block to scroll to once the chapter is laid out.
    private(set) var restoreTo: Int?

    /// The chapter `content` holds, which trails `sectionId` while the next one loads.
    @ObservationIgnored private var loadedId: String?
    /// Whether the page's position is the reader's to save: not until a
    /// restore has landed, or the top of the page would overwrite the place.
    @ObservationIgnored private var tracking = false
    /// The block to open the next chapter loaded at.
    @ObservationIgnored private var start: Int?
    /// The first chapter has loaded; only it opens where the book was left.
    @ObservationIgnored private var started = false
    /// The book's author voice from `core.pack`, for the automatic voice.
    @ObservationIgnored private var authorVoice: AuthorVoice?

    /// :param sectionId: The chapter to open; nil for where the book was left, or its first.
    /// :param block: The block to open it at; nil for where the book was left, if in that chapter.
    init(
        _ model: AppModel, genre: String, book: String, title: String, sectionId: String? = nil, block: Int? = nil,
        goesOn: Bool = false
    ) {
        (self.model, self.genre, self.book, self.title, self.goesOn) = (model, genre, book, title, goesOn)
        self.sectionId = sectionId
        start = block
    }

    var key: String { ReadingMarks.key(genre: genre, book: book) }
    private var here: Int { max(0, topBlock ?? 0) }
    private func lastBlock(in sectionId: String) -> Int? {
        model.readingMarks.last[key].flatMap { $0.sectionId == sectionId ? $0.block : nil }
    }

    // MARK: Loading

    /// Finds the book's chapters and opens it where it was left.
    func open() async {
        problem = nil
        do {
            chapters = try await model.browser.chapters(genre: genre, book: book)
            guard sectionId == nil else { return await load() }
            sectionId = model.readingMarks.lastPlace(key, in: chapters.map(\.id))?.sectionId ?? chapters.first?.id
            if sectionId == nil { problem = "This book has no chapters." }
        } catch { problem = error.localizedDescription }
    }

    /// Loads the chapter to show.
    func load() async {
        guard let id = sectionId else { return }
        do {
            let loaded = try await model.browser.chapter(genre: genre, book: book, sectionId: id)
            guard id == sectionId else { return }
            blocks = ChapterBlocks.blocks(loaded.text, title: loaded.title ?? "")
            (content, loadedId, problem) = (loaded, id, nil)
            if !started { start = start ?? lastBlock(in: id) }
            started = true
            if let start, start > 0, !blocks.isEmpty {
                restoreTo = min(start, blocks.count - 1)
            } else {
                leave(at: 0)
                tracking = true
            }
            start = nil
        } catch { if id == sectionId { problem = error.localizedDescription } }
    }

    func loadVoice() async { authorVoice = await model.browser.authorVoice(genre: genre, book: book) }

    // MARK: The place

    /// The page has scrolled to `restoreTo`.
    func landed(at block: Int) {
        restoreTo = nil
        // The scroll view tells only of the reader's own scrolling.
        topBlock = block
        leave(at: block)
        tracking = true
    }

    private func moved() { if tracking, loadedId == sectionId { leave(at: here) } }

    /// Remember the place: this chapter, this block. A reading keeps its own, the block being
    /// said, which the page trails.
    private func leave(at block: Int) {
        guard let sectionId, !(reads && model.bookReading.state == .playing) else { return }
        model.readingMarks.leave(key, at: ReadingMark(
            sectionId: sectionId, block: block, chapterTitle: content?.title ?? sectionId))
    }

    /// Turn the chapter by hand: a reading of this book stops.
    func turn(to id: String?) {
        guard let id, id != sectionId else { return }
        if reads { model.bookReading.stop() }
        sectionId = id
    }

    // MARK: Bookmarks

    var marked: Bool { sectionId.map { model.readingMarks.isMarked(key, sectionId: $0, block: here) } ?? false }
    var bookmarks: [ReadingMark] { model.readingMarks.bookmarks(key, in: chapters.map(\.id)) }

    /// Bookmark the block at the top of the page, or take its bookmark away.
    func toggleBookmark() {
        guard let sectionId else { return }
        let block = here
        if let mark = model.readingMarks.saved[key]?.first(where: { $0.sectionId == sectionId && $0.block == block }) {
            model.readingMarks.remove(key, id: mark.id)
            return
        }
        let text = blocks.indices.contains(block) ? blocks[block].runs.map(\.text).joined() : ""
        model.readingMarks.add(key, ReadingMark(
            sectionId: sectionId, block: block, chapterTitle: content?.title ?? sectionId,
            excerpt: ReadingMarks.excerpt(text)))
    }

    func go(to mark: ReadingMark) {
        if mark.sectionId == sectionId {
            restoreTo = mark.block
        } else {
            turn(to: mark.sectionId)
            start = mark.block
        }
    }

    // MARK: Reading aloud

    /// This book is the one being read aloud, at any chapter.
    var reads: Bool { model.bookReading.at?.key == key }
    /// What the voice is doing in the chapter shown.
    var reading: ReadAloud.State {
        reads && model.bookReading.at?.sectionId == sectionId ? model.bookReading.state : .idle
    }
    /// The block being read aloud, or -1.
    var readingBlock: Int { reading == .idle ? -1 : model.bookReading.block }
    var voiced: Bool { blocks.contains { !$0.spoken.isEmpty } }

    /// Pauses or goes on; with nothing being read here, reads from where the book was left.
    func toggleReading() {
        if reading != .idle { return model.bookReading.toggle() }
        let from = sectionId.flatMap { lastBlock(in: $0) } ?? 0
        read(from: from < blocks.count ? from : 0)
    }

    func read(from block: Int) {
        guard let content, let sectionId, loadedId == sectionId else { return }
        let (genre, book, browser) = (genre, book, model.browser)
        model.bookReading.read(
            BookReading.Book(
                key: key, title: title, goesOn: goesOn,
                voice: { [model, authorVoice] in
                    (readingVoiceID(chosen: model.readVoiceID, want: authorVoice), model.readRate)
                },
                chapter: { try await browser.chapter(genre: genre, book: book, sectionId: $0) }),
            sectionId: sectionId, content: content, from: block)
    }

    /// The reading went on to another chapter: show it.
    func follow() { if reads, let at = model.bookReading.at { sectionId = at.sectionId } }

    /// The page has closed. A forest's reading waits for the forest; any other is over.
    func closed() {
        guard reads, !goesOn else { return }
        if model.bookReading.goesOn { model.bookReading.pause() } else { model.bookReading.stop() }
    }
}
