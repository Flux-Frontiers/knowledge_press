// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

import Foundation
import GutenbergKGKit
import Observation

/// Where a turn's answer comes from.
///
/// The raw `String` is what reaches a stored conversation, so these case
/// names are on-disk format: renaming one silently orphans every turn that
/// recorded it. A raw-value enum does not conform to `Codable` on its own --
/// the declaration below is what makes the synthesis happen.
public enum AnswerEngine: String, CaseIterable, Sendable, Codable {
    /// Apple Foundation Models, on this device. Nothing leaves the phone.
    case onDevice
    /// Apple Foundation Models, on Private Cloud Compute. Leaves the device —
    /// needs a network connection and draws on the user's iCloud quota — in
    /// exchange for a context window eight times the on-device model's.
    case privateCloud
    /// The worker's oMLX/Ollama/vLLM backend.
    case worker
    /// Passages only — chat.py's "Synthesize" toggle, off.
    case off

    var label: String {
        switch self {
        case .onDevice: return "On-device"
        case .privateCloud: return "Private Cloud"
        case .worker: return "Worker"
        case .off: return "Passages only"
        }
    }

    var detail: String {
        switch self {
        case .onDevice: return "Apple Foundation Models · nothing leaves this device"
        case .privateCloud: return "Apple Foundation Models · Private Cloud Compute · needs internet"
        case .worker: return "oMLX / Ollama / vLLM on the worker"
        case .off: return "Retrieve passages without writing an answer"
        }
    }
}

/// How large a rendered illustration should be.
///
/// The three presets and their pixel dimensions are chat.py's
/// `_RESOLUTION_LABELS`/`_RESOLUTION_SIZES` verbatim, including the 3:2 aspect
/// ratio, so the two interfaces cannot drift into meaning different things by
/// "Standard".
public enum ImageResolution: String, CaseIterable, Sendable {
    case preview
    case standard
    case full

    /// What the worker is asked for, in its `WIDTHxHEIGHT` form.
    var size: String {
        switch self {
        case .preview: return "768x512"
        case .standard: return "1152x768"
        case .full: return "1536x1024"
        }
    }

    var label: String {
        switch self {
        case .preview: return "Preview (768 × 512)"
        case .standard: return "Standard (1152 × 768)"
        case .full: return "Full (1536 × 1024)"
        }
    }
}

/// One chat exchange: the question, the passages, and the answer as it arrives.
public struct ChatTurn: Identifiable, Sendable, Codable {
    /// Assigned in `init` rather than defaulted inline: a property with a
    /// default value and no initializer assignment cannot be decoded, which
    /// is the one thing that would otherwise stop `Codable` synthesising.
    public let id: UUID
    let question: String
    let corpus: String
    let engine: AnswerEngine

    /// Passages, once retrieval returns.
    var retrieval: RetrievalResult?
    /// The answer so far — replaced wholesale on each streamed update.
    var answer: String = ""
    /// Set when the answer completed.
    var metrics: SynthesisMetrics?
    /// Set when retrieval succeeded but no answer could be written.
    var synthesisFailure: SynthesisFailure?
    /// Set when retrieval itself failed; nothing else in the turn is valid.
    var errorMessage: String?

    /// This session's illustration, held in memory as base64.
    ///
    /// Never encoded: one measured `imagine` result was 4.2 MB of base64, and
    /// inlining that would make a conversation file unreadable in an editor
    /// and slow to list. The bytes go beside the JSON instead, named by
    /// `imageFile`.
    var generatedImage: GeneratedImage?
    /// The illustration on disk, as a path relative to the conversation
    /// directory. Set once the store has written the PNG.
    var imageFile: String?
    /// How long the illustration took, from the tap: the prompt rewrite and
    /// the render. Nil on a turn saved before this was kept.
    var imageRenderMs: Int?
    /// Set when rendering was attempted and failed — always network-only,
    /// so a failure here is ordinary (no worker configured, no reachable
    /// worker) rather than exceptional.
    var imageError: String?
    var isRenderingImage = false

    init(question: String, corpus: String, engine: AnswerEngine) {
        self.id = UUID()
        self.question = question
        self.corpus = corpus
        self.engine = engine
    }

    /// Everything except the two transient fields: an in-flight render is not
    /// a fact about the conversation, and the image bytes live beside it.
    enum CodingKeys: String, CodingKey {
        case id, question, corpus, engine, retrieval, answer, metrics
        case synthesisFailure, errorMessage, imageFile, imageRenderMs, imageError
    }

    var isStreaming: Bool {
        retrieval != nil && metrics == nil && synthesisFailure == nil && errorMessage == nil
            && engine != .off
    }
}

/// App-wide state: connection, search settings, chat history, and the live
/// corpus metadata fetched from the worker.
///
/// Shares the same corpus scopes as the Streamlit sidebar in `serve/chat.py`,
/// with the on-device answer engine added as a first-class provider. The
/// search defaults below are this app's own (k=25, min score 0.5, semantic
/// floor 0.20) and are not kept in lockstep with chat.py's sliders, which
/// have since drifted to their own values (k=15, min score 0.6, semantic
/// floor 0.3) — the two were never wired together, so "mirrors" was already
/// false before either changed again.
@MainActor
@Observable
public final class AppModel {

    // Connection (env-compatible with the Python client)

    /// Where the worker lives.
    ///
    /// Persisted, and it has to be: an address the reader types in Settings
    /// that reverts on the next launch is worse than no field at all, because
    /// it looks like it worked. Written through a computed property rather
    /// than a `didSet`, whose interaction with the `@Observable` macro's
    /// synthesised accessors is not something to leave to chance.
    ///
    /// `KGRAG_ENDPOINT` still wins when set, so a launch from the shell can
    /// override a stored value without clearing it.
    public var workerURLString: String {
        get { storedWorkerURL }
        set {
            storedWorkerURL = newValue
            // What was learned about the old address says nothing about this one.
            renderProbe = .checking
            AppModel.defaults.set(newValue, forKey: AppModel.workerURLKey)
        }
    }

    private var storedWorkerURL: String = AppModel.initialWorkerURL()

    static let workerURLKey = "workerURL"
    static var defaults: UserDefaults = .standard

    /// The worker address to start from.
    ///
    /// Empty on every platform. The worker is optional and most readers have
    /// none, so a starting address only produces "Cannot reach the worker"
    /// under every answer -- on iOS `localhost` even names the phone itself.
    /// The placeholder says what is wanted instead.
    ///
    /// A stored empty string is a choice, not a missing value: a reader who
    /// clears the field keeps it cleared across launches. Only a key that was
    /// never written falls through to the empty default.
    static func initialWorkerURL() -> String {
        if let fromEnv = ProcessInfo.processInfo.environment["KGRAG_ENDPOINT"], !fromEnv.isEmpty {
            return fromEnv
        }
        return defaults.string(forKey: workerURLKey) ?? ""
    }

    /// Placeholder for the Settings field — a real example, not a format
    /// description, since the mistake it exists to prevent is typing
    /// `localhost`.
    public static var workerURLPlaceholder: String {
        #if os(macOS)
            return "http://localhost:8000"
        #else
            return "http://your-mac.local:8000"
        #endif
    }

    /// The worker's MOOT_TOKEN, for a worker that sets one. The native forest's live moots send it.
    var mootToken: String {
        get { storedMootToken }
        set {
            storedMootToken = newValue
            AppModel.defaults.set(newValue, forKey: AppModel.mootTokenKey)
        }
    }

    private var storedMootToken: String = AppModel.defaults.string(forKey: AppModel.mootTokenKey) ?? ""
    static let mootTokenKey = "mootToken"

    /// The native forest's two moot voices by identifier, first tree first; empty for automatic.
    var mootVoices: [String] {
        get { storedMootVoices }
        set {
            storedMootVoices = newValue
            AppModel.defaults.set(newValue, forKey: AppModel.mootVoicesKey)
        }
    }

    private var storedMootVoices: [String] = AppModel.keptMootVoices(defaults)
    static let mootVoicesKey = "mootVoices"
    static func keptMootVoices(_ defaults: UserDefaults) -> [String] {
        let kept = defaults.stringArray(forKey: mootVoicesKey) ?? []
        return kept.count == 2 ? kept : ["", ""]
    }

    var secret: String = ProcessInfo.processInfo.environment["HANDLER_SECRET"] ?? ""

    // Search settings (defaults mirror chat.py's sidebar)

    /// Genre scope for the next query.
    ///
    /// Persisted, unlike the rest of these, because it is a lens rather than
    /// a preference: an unscoped search spends the on-device context budget
    /// across every book plus the diaries, so resetting it to "all" on each
    /// launch silently undoes the reader's narrowing.
    var corpus: String {
        get { storedCorpus }
        set {
            storedCorpus = newValue
            AppModel.defaults.set(newValue, forKey: AppModel.corpusKey)
        }
    }

    private var storedCorpus: String = AppModel.initialCorpus()

    /// Search this conversation in `scope`, without changing the saved lens:
    /// follow-up questions stay in it, and the next conversation does not.
    ///
    /// :param scope: A genre, or a one-book `<genre>/<book>` key.
    private func scopeConversation(to scope: String) {
        storedCorpus = scope
    }

    /// Back to the reader's saved lens, when a conversation's own scope ends.
    private func restoreSavedScope() {
        storedCorpus = AppModel.initialCorpus()
    }

    static let corpusKey = "corpus"

    static func initialCorpus() -> String {
        guard let stored = defaults.string(forKey: corpusKey), !stored.isEmpty else {
            return "all"
        }
        return stored
    }
    /// The shipped values for the three sliders, named rather than written
    /// inline so "Reset to defaults" restores them without restating numbers
    /// that would then drift apart.
    enum SearchDefaults {
        static let resultCount: Double = 25
        static let minScore: Double = 0.5
        static let semanticFloor: Double = 0.20
    }

    var resultCount: Double = SearchDefaults.resultCount
    var minScore: Double = SearchDefaults.minScore
    var semanticFloor: Double = SearchDefaults.semanticFloor

    /// Whether the sliders are already where they shipped.
    ///
    /// Lets the reset button disable itself, so it answers "have I changed
    /// anything?" without the reader having to remember three numbers.
    var searchSettingsAreDefault: Bool {
        resultCount == SearchDefaults.resultCount
            && minScore == SearchDefaults.minScore
            && semanticFloor == SearchDefaults.semanticFloor
    }

    /// Put the three search sliders back to their shipped values.
    ///
    /// Scope is deliberately not touched: it is persisted precisely because
    /// it is a lens rather than a preference, and a reader narrowing to one
    /// genre has not asked for that to be undone by a button about sliders.
    func resetSearchSettings() {
        resultCount = SearchDefaults.resultCount
        minScore = SearchDefaults.minScore
        semanticFloor = SearchDefaults.semanticFloor
    }

    /// How large a rendered illustration should be.
    ///
    /// Persisted, like the scope and the worker address, because it is a
    /// choice about this device: the reader who picks Preview on a phone
    /// means it for every render, not just the next one.
    ///
    /// Defaults to Preview, which is also chat.py's default. Until this
    /// existed the app sent no size at all and the worker fell back to its own
    /// `1536x1024` -- the *largest* of the three, on the device least able to
    /// wait for it, which is what made a render time out on the phone.
    var imageResolution: ImageResolution {
        get { storedImageResolution }
        set {
            storedImageResolution = newValue
            AppModel.defaults.set(newValue.rawValue, forKey: AppModel.imageResolutionKey)
        }
    }

    private var storedImageResolution: ImageResolution = AppModel.initialImageResolution()

    static let imageResolutionKey = "imageResolution"

    // MARK: Reading aloud

    /// The book being read aloud, from Browse or the native forest: one, so
    /// two never speak at once. Starting it quiets the forest's own voices.
    /// The place in the book moves on with the voice.
    @ObservationIgnored private(set) lazy var bookReading: BookReading = {
        let voice = ReadAloud()
        voice.onStart = { [weak self] in self?.quietForest() }
        let reading = BookReading(voice: voice)
        reading.onBlock = { [weak self] at, block in
            self?.readingMarks.leave(
                at.key, at: ReadingMark(sectionId: at.sectionId, block: block, chapterTitle: at.chapterTitle))
        }
        return reading
    }()

    /// The voice the reader reads in, by identifier; empty for the system's
    /// English voice. Persisted, like the other reading choices.
    var readVoiceID: String {
        get { storedReadVoiceID }
        set {
            storedReadVoiceID = newValue
            AppModel.defaults.set(newValue, forKey: AppModel.readVoiceKey)
        }
    }

    /// How fast the reader reads, as a multiple of the system's normal rate:
    /// 0.10 to 1.30, the forest's range.
    var readRate: Double {
        get { storedReadRate }
        set {
            storedReadRate = newValue
            AppModel.defaults.set(newValue, forKey: AppModel.readRateKey)
        }
    }

    private var storedReadVoiceID: String = AppModel.defaults.string(forKey: AppModel.readVoiceKey) ?? ""
    private var storedReadRate: Double =
        AppModel.defaults.object(forKey: AppModel.readRateKey) as? Double ?? AppModel.defaultReadRate

    static let readVoiceKey = "readVoice"
    static let readRateKey = "readRate"
    static let defaultReadRate = 0.8

    static func initialImageResolution() -> ImageResolution {
        guard let stored = defaults.string(forKey: imageResolutionKey),
            let resolution = ImageResolution(rawValue: stored)
        else { return .preview }
        return resolution
    }

    /// Which image backend renders an illustration: `AppModel.imageAuto`, or a
    /// backend key the worker reported as available.
    ///
    /// Persisted like the resolution. Auto is chat.py's `_IMAGE_AUTO` and
    /// follows the provider: OpenAI images for OpenAI, the local image server
    /// for oMLX or Ollama when the worker has one, otherwise the worker's
    /// default.
    var imageBackendChoice: String {
        get { storedImageBackendChoice }
        set {
            storedImageBackendChoice = newValue
            AppModel.defaults.set(newValue, forKey: AppModel.imageBackendChoiceKey)
        }
    }

    private var storedImageBackendChoice: String =
        AppModel.defaults.string(forKey: AppModel.imageBackendChoiceKey) ?? AppModel.imageAuto

    static let imageBackendChoiceKey = "imageBackendChoice"
    static let imageAuto = "auto"

    /// Image backends the worker can use now; empty until fetched, or when the
    /// worker is offline or too old to report them.
    var imageBackends: [ImageBackendOption] = []

    static let imageLocal = "mflux-serve"

    /// The `image_backend` to send with `imagine` (chat.py's
    /// `_resolve_image_backend`). `""` lets the worker use its default, which
    /// Auto avoids for a local provider: a worker set to OpenAI would
    /// otherwise give oMLX answers cloud images.
    static func resolveImageBackend(
        choice: String, textBackend: String, localAvailable: Bool
    ) -> String {
        if !choice.isEmpty, choice != imageAuto { return choice }
        if textBackend == "openai" { return "openai" }
        if !textBackend.isEmpty, localAvailable { return imageLocal }
        return ""
    }

    /// Whether Render can work right now.
    ///
    /// Rendering always goes through the worker, and the app has no default
    /// worker, so most readers cannot render at all. The button is hidden
    /// for them, and disabled with a reason for a worker that is set but
    /// down or has no image backend.
    public enum RenderAvailability: Equatable, Sendable {
        /// No worker address is set.
        case unconfigured
        case checking
        case available
        case unavailable(String)
    }

    /// The last probe result. Read through ``renderAvailability``, which
    /// folds in whether an address is set at all.
    private var renderProbe: RenderAvailability = .checking

    public var renderAvailability: RenderAvailability {
        hasWorkerURL ? renderProbe : .unconfigured
    }

    /// How long the availability check waits before calling the worker down.
    static let availabilityTimeout: TimeInterval = 5

    /// Ask the worker which image backends it can use, and record whether
    /// Render can work.
    ///
    /// A worker too old to know the op answers with an application error.
    /// It is up, and its default backend may well work, so that leaves Render
    /// enabled rather than taking the feature away from it.
    ///
    /// A stored backend choice the worker no longer offers falls back to
    /// Auto, so a render never asks for a backend that will fail. That
    /// happens only when the worker answered: an unreachable one says
    /// nothing about the choice, and this runs on every foreground.
    func refreshImageBackends() async {
        guard hasWorkerURL else { return }
        if renderProbe != .available { renderProbe = .checking }
        do {
            let list = try await client.listImageBackends(timeout: Self.availabilityTimeout)
            imageBackends = list.backends.filter(\.available)
            if imageBackendChoice != Self.imageAuto,
                !imageBackends.contains(where: { $0.key == imageBackendChoice })
            {
                imageBackendChoice = Self.imageAuto
            }
            renderProbe =
                imageBackends.isEmpty
                ? .unavailable("The worker has no image backend running.") : .available
        } catch WorkerError.application {
            imageBackends = []
            renderProbe = .available
        } catch is CancellationError {
            return
        } catch let error as URLError where error.code == .cancelled {
            return
        } catch {
            imageBackends = []
            renderProbe = .unavailable("Cannot reach the worker.")
        }
    }

    /// The Foundation Models knobs: temperature, greedy decoding, the
    /// per-work passage cap, which instructions, permissive guardrails.
    ///
    /// Persisted as JSON, for the same reason the worker address is: a
    /// reader comparing answers at two temperatures should not find the
    /// slider back at its default after a relaunch. Applied per question --
    /// `synthesisBackend` rebuilds the backend when this changes, so a change
    /// here is in force for the very next answer.
    var synthesisTuning: SynthesisTuning {
        get { storedSynthesisTuning }
        set {
            storedSynthesisTuning = newValue
            if let data = try? JSONEncoder().encode(newValue) {
                AppModel.defaults.set(data, forKey: AppModel.synthesisTuningKey)
            }
        }
    }

    private var storedSynthesisTuning: SynthesisTuning = AppModel.initialSynthesisTuning()

    static let synthesisTuningKey = "synthesisTuning"

    /// Whether the reader may choose the instructions. Only a development
    /// build offers the choice: "Worker parity" is for comparing the on-device
    /// model with the worker, and gives a reader worse answers.
    static let offersInstructionsChoice: Bool = {
        #if DEBUG
            return true
        #else
            return false
        #endif
    }()

    /// The saved synthesis settings.
    ///
    /// :param keepInstructions: False to use the default instructions whatever
    ///     was saved, as a shipped build does.
    static func initialSynthesisTuning(keepInstructions: Bool = offersInstructionsChoice) -> SynthesisTuning {
        guard let data = defaults.data(forKey: synthesisTuningKey),
            var tuning = try? JSONDecoder().decode(SynthesisTuning.self, from: data)
        else { return .default }
        if !keepInstructions { tuning.instructions = SynthesisTuning.default.instructions }
        return tuning
    }

    func resetSynthesisTuning() { synthesisTuning = .default }

    /// Where each book was left and the reader's bookmarks in it. Data, not
    /// a setting: ``resetAllSettings()`` leaves it alone.
    var readingMarks: ReadingMarks {
        get { storedReadingMarks }
        set {
            storedReadingMarks = newValue
            if let data = try? JSONEncoder().encode(newValue) {
                AppModel.defaults.set(data, forKey: AppModel.readingMarksKey)
            }
        }
    }

    private var storedReadingMarks: ReadingMarks = AppModel.initialReadingMarks()

    static let readingMarksKey = "readingMarks"

    static func initialReadingMarks() -> ReadingMarks {
        guard let data = defaults.data(forKey: readingMarksKey),
            let marks = try? JSONDecoder().decode(ReadingMarks.self, from: data)
        else { return ReadingMarks() }
        return marks
    }

    /// Whether everything ``resetAllSettings()`` touches is already where it
    /// shipped, so its button can disable itself.
    var settingsAreDefault: Bool {
        searchSettingsAreDefault && synthesisTuning == .default
            && imageResolution == .preview && imageBackendChoice == AppModel.imageAuto
            && workerURLString.isEmpty && mootToken.isEmpty
            && mootVoices == ["", ""]
            && readVoiceID.isEmpty && readRate == AppModel.defaultReadRate
    }

    /// Put every setting back to its shipped value and clear the worker
    /// address.
    ///
    /// The corpus scope and the answer engine are left alone: both sit in the
    /// sidebar as choices about a chat, not preferences, and the engine's
    /// default depends on what this device can run. Conversations are data,
    /// not settings. The forest keeps its own reset, in its own panel.
    func resetAllSettings() {
        resetSearchSettings()
        resetSynthesisTuning()
        imageResolution = .preview
        imageBackendChoice = AppModel.imageAuto
        (workerURLString, mootToken) = ("", "")
        mootVoices = ["", ""]
        readVoiceID = ""
        readRate = AppModel.defaultReadRate
    }

    /// Which engine writes the answer. Defaults to on-device when the
    /// hardware allows, which is the point of the app.
    var engine: AnswerEngine = .off
    var backend: String = "omlx"
    var model: String = ""

    // Live worker metadata
    var stats: CorpusStats?
    var genres: [GenreCount] = []
    var models: [String] = []

    // Chat state
    var turns: [ChatTurn] = []
    var isQuerying = false
    var connectionError: String?
    private var activeQuery: Task<Void, Never>?

    // Saved conversations

    /// Every saved conversation, newest first — the sidebar's list.
    private(set) var conversations: [ConversationSummary] = []

    /// The conversation `turns` belongs to, or nil for a chat that has not
    /// completed a turn yet.
    ///
    /// A conversation is created on the first *completed* turn rather than on
    /// "New chat", which is what keeps the list free of untitled empty rows.
    private(set) var activeConversation: Conversation?

    /// Where conversations are stored, or nil when there is no Application
    /// Support directory to put them in. Persistence degrades to a no-op
    /// rather than failing a query.
    let store: ConversationStore?

    /// The store write in flight, if any.
    ///
    /// Exists so a test can await a write that the app itself never waits on
    /// -- the UI updates from `conversations` whenever the write lands, and
    /// blocking a query on a disk write would be the wrong trade for it.
    private(set) var pendingPersist: Task<Void, Never>?

    /// The on-device backend, or nil on hardware/OS that cannot run it.
    let onDevice: (any SynthesisBackend)? = makeOnDeviceSynthesis()

    /// The Private Cloud Compute backend, or nil below iOS 27 / macOS 27.
    let privateCloud: (any SynthesisBackend)? = makePrivateCloudSynthesis()

    /// The installed corpus, once it has been opened. Nil means the app has
    /// not found packs — the ordinary state before a download, not a fault.
    private(set) var packs: CorpusPacks?
    /// Why an installed corpus would not open, when one is present but broken.
    private(set) var packsError: String?
    private(set) var isLoadingPacks = false
    /// The open in flight, shared by every caller of `loadCorpusPacks()`.
    @ObservationIgnored private var packsLoad: Task<Void, Never>?

    /// True when a question can be answered with the network off: passages
    /// from the packs, answer from the built-in model.
    var isFullyLocal: Bool { packs != nil && engine == .onDevice }

    /// Kept so the observer registered below could be removed if `AppModel`
    /// were ever torn down mid-run — it never is, in practice, since one
    /// instance lives for the whole app launch, but `NotificationCenter`
    /// gives no way to express "this token is fine to leak" explicitly.
    private var askObserver: NSObjectProtocol?

    /// The Forest tab's web view and what it serves. Held here, not by the
    /// view, so the forest survives switching tabs and the iPad changing
    /// layout; lazy, so nothing touches WebKit until the tab is opened.
    @ObservationIgnored private(set) lazy var forest: ForestHost = {
        let host = ForestHost(root: ForestHost.bundledRoot(), browser: ModelBrowser(model: self))
        host.onEvent = { [weak self] event in self?.forestDid(event) }
        host.speech.onStart = { [weak self] in self?.bookReading.pause() }
        return host
    }()

    #if canImport(NativeForest)
        /// The forest drawn with Metal, when this build carries its data. It
        /// takes the web forest's place unless it fails to build.
        @ObservationIgnored private(set) lazy var nativeForest: NativeForestHost? = {
            let host = NativeForestHost()
            host?.onEvent = { [weak self] event in self?.forestDid(event) }
            host?.listening = bookReading
            host?.page = { [weak self] book in
                self.map { BookPage($0, genre: book.genre, book: book.book, title: book.title, goesOn: true) }
            }
            host?.worker = { [weak self] in
                guard let self, hasWorkerURL else { return nil }
                return (workerURLString, client)
            }
            host?.onWebToken = { [weak self] token in if self?.mootToken.isEmpty == true { self?.mootToken = token } }
            host?.place = ForestPlaceFinder.saved
            host?.findPlace = { ForestPlaceFinder.shared.find($0) }
            host?.onFailure = { [weak self, weak host] slug in
                if let slug { self?.forest.show(tree: slug) }
                if let show = host?.askedShow { self?.forest.send(show) }
            }
            return host
        }()
    #endif

    /// The trees of the forest the tab shows.
    private var forestCatalog: ForestCatalog? {
        #if canImport(NativeForest)
            if let nativeForest, !nativeForest.failed { return nativeForest.catalog }
        #endif
        return forest.server?.catalog
    }

    /// The tree for a book, when the forest has one.
    ///
    /// :param genre: The book's genre key.
    /// :param book: The corpus folder name (a diary's title).
    /// :returns: The catalog slug, or nil when there is nothing to open.
    func treeSlug(genre: String, book: String) -> String? {
        forestCatalog?.slug(genre: genre, book: book)
    }

    /// Stop the forest's own voice.
    private func quietForest() {
        #if canImport(NativeForest)
            if let nativeForest, !nativeForest.failed { return nativeForest.quiet() }
        #endif
        forest.quiet()
    }

    /// A part of the app something asked to bring forward: the Forest tab for
    /// a book's tree. Each shell owns its own tab or sidebar selection and
    /// follows this; a fresh `id` per request means asking twice for the same
    /// place still moves there.
    struct SectionRequest: Equatable {
        enum Section: Equatable {
            case chat
            case forest
        }
        let id = UUID()
        let section: Section
    }

    /// The latest request to change what the window is showing.
    private(set) var sectionRequest: SectionRequest?

    /// Text for the chat's input field, put there by something other than the
    /// reader typing (the forest's Ask about this book). The chat takes it and
    /// clears it.
    var chatDraft: String?

    /// Show the forest, beside one book's tree with its card open.
    ///
    /// :param slug: The tree's catalog slug, from `treeSlug(genre:book:)`.
    func showForest(tree slug: String) {
        sectionRequest = SectionRequest(section: .forest)
        #if canImport(NativeForest)
            if let nativeForest, !nativeForest.failed { return nativeForest.show(tree: slug) }
        #endif
        forest.show(tree: slug)
    }

    /// A link to a show was opened this launch, so the splash and What's New keep out of their way.
    public private(set) var openedByLink = false

    /// Open a link to the app: `knowledgepress://newyears`, the App Store's New Year's event,
    /// plays a fireworks show in the forest, and `knowledgepress://drones` the drone show. Any other link only opens the app.
    ///
    /// :param url: The link.
    public func open(_ url: URL) {
        guard url.scheme == "knowledgepress", let show: ForestCommand = ["newyears": .newyears, "drones": .drones][url.host()] else { return }
        openedByLink = true
        sectionRequest = SectionRequest(section: .forest)
        #if canImport(NativeForest)
            if let nativeForest, !nativeForest.failed { return nativeForest.play(show) }
        #endif
        forest.send(show)
    }

    /// What the app does when the forest says something.
    ///
    /// `ask` is the only event with somewhere to go yet. A card opening and a
    /// book read into the press are logged until the press moves out of the
    /// page's localStorage and into the app.
    ///
    /// :param event: A message the forest posted.
    func forestDid(_ event: ForestEvent) {
        switch event {
        case .ask(let slug):
            askAbout(tree: slug)
        case .tree(let slug):
            ForestHost.log("card: \(slug)")
        case .pressed(let slug):
            ForestHost.log("pressed: \(slug)")
        case .ready:
            ForestHost.log("ready")
        case .resetSettings:
            (workerURLString, mootToken) = ("", "")
            mootVoices = ["", ""]
            (readVoiceID, readRate) = ("", AppModel.defaultReadRate)
        case .speech:
            break  // ForestHost's own
        }
    }

    /// Start a chat about one book: a new conversation, scoped to the book
    /// (`<genre>/<book>`, the worker's book key), with the input field opened
    /// on the book's name for the reader to finish the question.
    ///
    /// The question is the reader's to write -- sending a stock one would
    /// spend an answer on something nobody asked.
    ///
    /// :param slug: The tree's catalog slug. One the catalog does not know
    ///     does nothing.
    func askAbout(tree slug: String) {
        guard let location = forestCatalog?.location(of: slug) else { return }
        newConversation()
        scopeConversation(to: "\(location.genre)/\(location.book)")
        chatDraft = "In \(location.book), "
        sectionRequest = SectionRequest(section: .chat)
    }

    /// The app's own initializer: conversations go to Application Support.
    public convenience init() {
        self.init(store: ConversationStore.defaultDirectory().map(ConversationStore.init))
    }

    /// :param store: Where conversations are saved. Internal because
    ///     `ConversationStore` is; this is the seam tests use to point at a
    ///     scratch directory, the same way `AppModel.defaults` works for
    ///     `UserDefaults`.
    init(store: ConversationStore?) {
        self.store = store
        if onDeviceAvailability.isAvailable { engine = .onDevice }

        // See AskIntent.swift: Siri/Shortcuts have no other way to reach this
        // instance, so `AskKnowledgePressIntent.perform()` posts here instead.
        askObserver = NotificationCenter.default.addObserver(
            forName: .askKnowledgePress, object: nil, queue: .main
        ) { [weak self] notification in
            guard let question = notification.userInfo?["question"] as? String,
                  !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { return }
            Task { @MainActor in
                guard let self else { return }
                // On a cold launch Siri's question lands before the launch
                // has opened the packs, and without them retrieval falls
                // back to the worker: "Could not connect to the server".
                if self.packs == nil { await self.loadCorpusPacks() }
                // A spoken question is its own chat, not a follow-up to
                // whatever happened to be on screen.
                self.newConversation()
                self.send(question)
            }
        }

        loadConversations()
    }

    // MARK: - Conversations

    /// Read the saved conversation list. The list only -- a launch starts empty.
    ///
    /// Off the main actor: this runs during `init`, and the first frame must
    /// not wait on a directory scan.
    ///
    /// This used to reopen the newest conversation too, back when the sidebar
    /// did not exist and a saved chat was otherwise unreachable -- files
    /// nothing can reopen are not persistence. The sidebar reaches them now,
    /// so the restore only put the last session's question in front of a
    /// reader who came back to ask a different one. Nothing is lost by
    /// starting fresh; `select(_:)` is one tap away.
    func loadConversations() {
        guard let store else { return }
        pendingPersist = Task { [weak self] in
            let summaries = await Task.detached(priority: .userInitiated) {
                (try? store.summaries()) ?? []
            }.value
            self?.conversations = summaries
        }
    }

    /// Whether "New chat" would do anything.
    ///
    /// Public alongside `newConversation()` so the macOS menu command can
    /// disable itself, without exposing the whole turn buffer to the app
    /// module to answer one question.
    public var canStartNewChat: Bool { !turns.isEmpty }

    /// Start a new chat, saving whatever is on screen first.
    ///
    /// A no-op on an empty buffer, so tapping it twice cannot produce two
    /// empty conversations -- or any at all.
    public func newConversation() {
        restoreSavedScope()
        guard !turns.isEmpty else { return }
        cancel()
        persistActiveConversation()
        turns.removeAll()
        activeConversation = nil
    }

    /// Open a saved conversation, saving the current one first.
    ///
    /// Cancels any query in flight: an answer finishing into a buffer the
    /// reader is no longer looking at would write itself into the wrong
    /// conversation.
    func select(_ id: UUID) {
        guard let store, activeConversation?.id != id else { return }
        cancel()
        persistActiveConversation()
        pendingPersist = Task { [weak self] in
            let loaded = await Task.detached(priority: .userInitiated) {
                try? store.load(id)
            }.value
            guard let self, let loaded else { return }
            self.activeConversation = loaded
            self.turns = loaded.turns
            // A follow-up continues in the scope the conversation left off in.
            if let scope = loaded.turns.last?.corpus {
                self.scopeConversation(to: scope)
            } else {
                self.restoreSavedScope()
            }
        }
    }

    /// Delete a saved conversation, clearing the buffer if it was the open one.
    func delete(_ id: UUID) {
        guard let store else { return }
        if activeConversation?.id == id {
            cancel()
            turns.removeAll()
            activeConversation = nil
            restoreSavedScope()
        }
        conversations.removeAll { $0.id == id }
        pendingPersist = Task { [weak self] in
            let summaries = await Task.detached(priority: .utility) { () -> [ConversationSummary] in
                try? store.delete(id)
                return (try? store.summaries()) ?? []
            }.value
            self?.conversations = summaries
        }
    }

    /// Delete the chat on screen, saved or not.
    ///
    /// What the old "Clear chat" buttons became. An unsaved buffer -- a query
    /// still in flight, or a passages-only turn nobody kept -- has no
    /// conversation to remove, so it is simply dropped.
    func deleteActiveConversation() {
        if let id = activeConversation?.id {
            delete(id)
        } else {
            cancel()
            turns.removeAll()
            restoreSavedScope()
        }
    }

    /// Delete every saved conversation and whatever is on screen.
    ///
    /// The Settings row. Clears the buffer and the list at once rather than
    /// waiting on the disk, the same way `delete(_:)` does; the store write
    /// then confirms an empty index.
    func deleteAllConversations() {
        cancel()
        turns.removeAll()
        activeConversation = nil
        conversations.removeAll()
        guard let store else { return }
        pendingPersist = Task { [weak self] in
            let summaries = await Task.detached(priority: .utility) { () -> [ConversationSummary] in
                try? store.deleteAll()
                return (try? store.summaries()) ?? []
            }.value
            self?.conversations = summaries
        }
    }

    /// Ask a turn's question again, in the scope it was first asked in.
    ///
    /// A new turn at the end of the chat, answered with the engine and search
    /// settings as they are now -- which is the point: a reader who changed a
    /// slider, or hit the Private Cloud filter, wants the same question run
    /// again, not the old answer back.
    func askAgain(_ id: ChatTurn.ID) {
        guard let turn = turns.first(where: { $0.id == id }) else { return }
        send(turn.question, corpusOverride: turn.corpus)
    }

    /// Retitle a conversation. An empty or whitespace-only title is refused
    /// and the row keeps the name it had.
    func rename(_ id: UUID, to title: String) {
        guard let store else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if activeConversation?.id == id { activeConversation?.title = trimmed }
        if let index = conversations.firstIndex(where: { $0.id == id }) {
            conversations[index].title = trimmed
        }
        pendingPersist = Task { [weak self] in
            let summaries = await Task.detached(priority: .utility) { () -> [ConversationSummary] in
                if var conversation = try? store.load(id) {
                    conversation.title = trimmed
                    try? store.save(conversation)
                }
                return (try? store.summaries()) ?? []
            }.value
            self?.conversations = summaries
        }
    }

    /// Write the current chat to disk, creating its conversation if this is
    /// the first completed turn.
    ///
    /// Called once per completed step -- not per streamed partial, which is
    /// visual only.
    func persistActiveConversation() {
        guard let store, !turns.isEmpty else { return }

        let now = Date()
        if var conversation = activeConversation {
            conversation.turns = turns
            conversation.updatedAt = now
            activeConversation = conversation
        } else {
            activeConversation = Conversation(
                title: ConversationTitle.title(for: turns[0].question),
                createdAt: now,
                updatedAt: now,
                turns: turns)
        }
        guard let conversation = activeConversation else { return }

        pendingPersist = Task { [weak self] in
            let summaries = await Task.detached(priority: .utility) { () -> [ConversationSummary] in
                try? store.save(conversation)
                return (try? store.summaries()) ?? []
            }.value
            self?.conversations = summaries
        }
    }

    /// Whether the built-in model can answer right now, and why not if it
    /// cannot — shown verbatim under the provider picker.
    var onDeviceAvailability: SynthesisAvailability {
        onDevice?.availability
            ?? .unavailable(reason: "this build targets a system older than iOS 26 / macOS 26")
    }

    /// Whether Private Cloud Compute can answer right now, and why not if it
    /// cannot — shown verbatim under the provider picker.
    var privateCloudAvailability: SynthesisAvailability {
        privateCloud?.availability
            ?? .unavailable(reason: "this build targets a system older than iOS 27 / macOS 27")
    }

    /// The day's usage caption for Private Cloud Compute, or nil when there
    /// is nothing worth telling the user.
    ///
    /// The `compiler(>=6.4)` half of the guard matches `PrivateCloudSynthesis`
    /// itself — see that file's header — so this still compiles against an
    /// Xcode 26 toolchain that lacks the type entirely; it just always
    /// returns nil there, same as `privateCloud` being nil in the first place.
    var privateCloudQuotaCaption: String? {
        #if canImport(FoundationModels) && compiler(>=6.4)
            if #available(iOS 27.0, macOS 27.0, *), let backend = privateCloud as? PrivateCloudSynthesis {
                return backend.quotaCaption
            }
        #endif
        return nil
    }

    /// Present Apple's own "raise my limit" sheet, when one is offered.
    func presentPrivateCloudLimitIncrease() {
        #if canImport(FoundationModels) && compiler(>=6.4)
            if #available(iOS 27.0, macOS 27.0, *), let backend = privateCloud as? PrivateCloudSynthesis {
                backend.presentLimitIncrease()
            }
        #endif
    }

    /// Remote synthesis providers, label → backend key (chat.py's
    /// `_SYNTH_PROVIDERS`).
    static let providers: [(label: String, key: String)] = [
        ("oMLX (local MLX)", "omlx"),
        ("Ollama (local)", "ollama"),
        ("OpenAI (cloud)", "openai"),
        ("Anthropic (cloud)", "anthropic"),
    ]

    /// Genre-tagged starter queries shown when the chat is empty.
    ///
    /// The diary ones are questions that name the diarist: a bare topic there
    /// gets a date-by-date list from the on-device model.
    static let suggestedQueries: [(corpus: String, query: String)] = [
        ("sacred-texts", "pillar of salt"),
        ("world-literature", "circles of Hell"),
        ("diary", "What did Pepys say about the fire?"),
        ("diary", "How did Evelyn's son Richard die?"),
        ("diary", "What did Boswell say of Flora Macdonald?"),
        ("diary", "What did Pepys think of the theatre?"),
        ("philosophy", "the categorical imperative and moral duty"),
        ("horror", "a monster assembled from dead body parts"),
    ]

    /// The scope picker's choices. A one-book scope (from the forest's Ask
    /// about this book) is listed while it is the current one, so the picker
    /// shows it instead of an empty selection.
    var corpusOptions: [String] {
        let options = ["all", "gutenberg", "diary"] + genres.map(\.genre)
        return options.contains(corpus) ? options : options + [corpus]
    }

    /// Sidebar header line, built from live stats (no hardcoded counts).
    var statsCaption: String {
        guard let model = stats?.embedModel else { return aboutCaption }
        return aboutCaption + " · " + (model.components(separatedBy: "/").last ?? model)
    }

    /// The same line without the embedder, for About: the embedding model is
    /// a detail for Settings, not for a credits screen.
    var aboutCaption: String {
        guard let stats else { return "\(AppVersion.display) · connecting…" }
        return [
            AppVersion.display,
            "\(stats.books) books", "\(stats.genres) genres", "\(stats.diaries) diaries",
            "\(stats.nodes.formatted()) nodes",
        ].joined(separator: " · ")
    }

    private var client: WorkerClient {
        let url = URL(string: workerURLString) ?? URL(string: "http://localhost:8000")!
        return WorkerClient(baseURL: url, secret: secret, mootToken: mootToken)
    }

    /// Whether a worker address has been entered at all.
    ///
    /// "Not configured" and "configured but unreachable" are different
    /// problems with different fixes, and collapsing them into one connection
    /// error is what made an unset iPhone report that it could not reach a
    /// server the reader never named.
    public var hasWorkerURL: Bool {
        !workerURLString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Result of the last Settings ▸ Worker ▸ Test.
    public enum WorkerProbe: Equatable, Sendable {
        case idle
        case probing
        case reachable(String)
        case unreachable(String)
    }

    public private(set) var workerProbe: WorkerProbe = .idle

    /// Ask the worker for its stats and report what came back.
    ///
    /// Exists so the reader finds out whether an address works *when they
    /// type it*, rather than at the first query — the point in the flow where
    /// a failure is least diagnosable and most annoying.
    public func probeWorker() async {
        guard hasWorkerURL else {
            workerProbe = .unreachable("No address set.")
            return
        }
        workerProbe = .probing
        do {
            let found = try await client.stats()
            stats = found
            genres = (try? await client.listGenres()) ?? []
            connectionError = nil
            workerProbe = .reachable("\(found.books) books · \(found.genres) genres")
            // A different worker can offer different image backends.
            await refreshImageBackends()
        } catch {
            workerProbe = .unreachable(error.localizedDescription)
        }
    }

    /// Retrieval engine for the next query — the packs when they are
    /// installed, the worker when they are not.
    private var retrievalEngine: any RetrievalEngine {
        if let packs { return LocalRetrieval(packs: packs) }
        return WorkerRetrieval(client: client)
    }

    /// Where the Browse tab reads books from, by the same rule.
    var browser: any CorpusBrowser {
        if let packs { return LocalBrowser(packs: packs) }
        return client
    }

    /// The on-device backend built for the current `synthesisTuning`, kept
    /// until the tuning changes: the session `prewarmOnDevice()` readies
    /// lives on this instance, so the question has to reach the same one.
    private var tunedOnDevice: (backend: any SynthesisBackend, tuning: SynthesisTuning)?

    private var onDeviceBackend: (any SynthesisBackend)? {
        if let cached = tunedOnDevice, cached.tuning == synthesisTuning { return cached.backend }
        guard let backend = makeOnDeviceSynthesis(tuning: synthesisTuning) else { return nil }
        tunedOnDevice = (backend, synthesisTuning)
        return backend
    }

    /// Resolved per question, so `synthesisTuning` applies to the next
    /// answer. `onDevice` and `privateCloud` stay as the long-lived handles
    /// for availability and quota.
    private var synthesisBackend: (any SynthesisBackend)? {
        switch engine {
        case .onDevice: return onDeviceBackend
        case .privateCloud: return makePrivateCloudSynthesis(tuning: synthesisTuning)
        case .worker, .off: return nil
        }
    }

    /// One question, answered and returned, for `KnowledgePress --ask`.
    ///
    /// The same `send` the chat uses, awaited to completion. Exists so a
    /// signed Mac build can be driven from a terminal: Private Cloud Compute
    /// needs a provisioning profile, which `swift run` and `swift test` can
    /// never carry, so this is the only way to reproduce a PCC answer
    /// without tapping through the app.
    ///
    /// :param tuning: Settings for this one answer, or nil for whatever the
    ///     app has stored. Not persisted either way; a terminal experiment
    ///     must not move the reader's slider.
    public func answerHeadless(
        _ question: String, corpus: String, engine: AnswerEngine, tuning: SynthesisTuning? = nil
    ) async -> HeadlessAnswer {
        self.engine = engine
        if let tuning { storedSynthesisTuning = tuning }
        send(question, corpusOverride: corpus)
        await activeQuery?.value
        guard let turn = turns.last else {
            return HeadlessAnswer(answer: "", metrics: nil, failure: "no turn was recorded")
        }
        return HeadlessAnswer(
            answer: turn.answer,
            metrics: turn.metrics,
            failure: turn.errorMessage ?? turn.synthesisFailure?.displayMessage)
    }

    /// Open the installed corpus, if there is one.
    ///
    /// Off the main actor: opening compiles the Core ML embedder, which takes
    /// seconds the first time and must not hold up the first frame.
    ///
    /// A call made while an open is in flight waits for that one instead of
    /// starting a second: on a cold launch from Siri, the question and the
    /// launch's own `.task` both ask for the packs at once.
    public func loadCorpusPacks() async {
        if let packsLoad { return await packsLoad.value }
        let load = Task { await openCorpusPacks() }
        packsLoad = load
        await load.value
        packsLoad = nil
    }

    private func openCorpusPacks() async {
        isLoadingPacks = true
        defer { isLoadingPacks = false }
        let opened = await Task.detached(priority: .userInitiated) { () -> (CorpusPacks?, String?) in
            var failure: String?
            let packs = CorpusPacks.installed { failure = $0 }
            return (packs, failure)
        }.value
        packs = opened.0
        packsError = opened.1
    }

    /// Fetch stats + genres for the sidebar; clears/sets `connectionError`.
    ///
    /// Prefers the installed corpus, so the header is populated in airplane
    /// mode and the worker is only consulted when there are no packs.
    public func refreshSidebar() async {
        if let packs, let catalog = packs.catalog {
            stats = catalog.stats(embedModel: packs.manifest.embedder.model)
            genres = catalog.genres()
            connectionError = nil
            return
        }
        guard hasWorkerURL else {
            connectionError = "No worker address set — Settings ▸ Worker."
            return
        }
        do {
            stats = try await client.stats()
            genres = try await client.listGenres()
            connectionError = nil
        } catch {
            connectionError = "Cannot reach worker at \(workerURLString) — is it running? (`make up`)"
        }
    }

    /// Fetch the synthesis model list for the selected backend.
    func refreshModels() async {
        let list = try? await client.listModels(backend: backend)
        models = list?.models ?? []
        if model.isEmpty || !models.contains(model) {
            model = list?.defaultModel ?? models.first ?? ""
        }
    }

    /// Ready the built-in model so the next answer starts promptly.
    ///
    /// Warms the tuned backend that will answer, not the long-lived
    /// `onDevice` handle: the warmed session is kept on the instance.
    public func prewarmOnDevice() {
        #if canImport(FoundationModels)
            if #available(iOS 26.0, macOS 26.0, *),
                let backend = onDeviceBackend as? OnDeviceSynthesis
            {
                backend.prewarm()
            }
        #endif
    }

    /// Run a query and stream the exchange into the chat.
    func send(_ question: String, corpusOverride: String? = nil) {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isQuerying else { return }

        let scope = corpusOverride ?? corpus
        // A suggested question starts its conversation in its own scope.
        if turns.isEmpty, corpusOverride != nil { scopeConversation(to: scope) }
        let turn = ChatTurn(question: text, corpus: scope, engine: engine)
        turns.append(turn)
        isQuerying = true

        // The worker still writes the answer in `.worker` mode, so that path
        // keeps its single round-trip; on-device and passages-only both go
        // through the orchestrator.
        activeQuery = Task { [self, engine] in
            defer { self.isQuerying = false }
            if engine == .worker {
                await self.sendViaWorker(turn.id, question: text, corpus: scope)
            } else {
                await self.stream(turn.id, question: text, corpus: scope)
            }
        }
    }

    /// Stop an answer mid-stream. The passages already shown stay.
    ///
    /// The abandoned turn is marked `.cancelled` rather than left blank:
    /// `isStreaming` is derived from the absence of metrics and failure, so an
    /// unmarked turn would still claim to be streaming when the conversation
    /// is reopened next week.
    func cancel() {
        activeQuery?.cancel()
        activeQuery = nil
        isQuerying = false
        if let index = turns.lastIndex(where: { $0.isStreaming }) {
            turns[index].synthesisFailure = .cancelled
            persistActiveConversation()
        }
    }

    /// Illustrate a turn: rewrite its answer (or top passages) into an
    /// image prompt via the worker's LLM, then generate the image.
    ///
    /// Always goes through the worker — there is no on-device image model —
    /// mirroring `chat.py`'s "🎨 Render response": a rewrite call followed by
    /// an imagine call, both already implemented in `WorkerClient` and only
    /// missing a caller until now.
    func renderImage(for id: ChatTurn.ID) {
        guard let index = turns.firstIndex(where: { $0.id == id }),
            !turns[index].isRenderingImage
        else { return }

        let turn = turns[index]
        let rawPrompt = Self.imagePrompt(from: turn)
        guard !rawPrompt.isEmpty else { return }

        turns[index].isRenderingImage = true
        turns[index].imageError = nil

        Task { [self] in
            defer {
                if let i = turns.firstIndex(where: { $0.id == id }) {
                    turns[i].isRenderingImage = false
                }
            }
            do {
                let started = ContinuousClock.now
                // The model that writes worker answers also rewrites for pictures,
                // so one picker choice covers both; empty means the worker's default.
                let prompt = try await client.rewrite(rawPrompt, backend: backend, model: model)
                let imageBackend = Self.resolveImageBackend(
                    choice: imageBackendChoice, textBackend: backend,
                    localAvailable: imageBackends.contains { $0.key == Self.imageLocal })
                let image = try await client.imagine(
                    prompt: prompt, imageBackend: imageBackend, size: imageResolution.size)
                guard let i = turns.firstIndex(where: { $0.id == id }) else { return }
                turns[i].generatedImage = image
                turns[i].imageRenderMs = Int(started.duration(to: .now) / .milliseconds(1))
                // Creates the conversation if this render beat it to it, so
                // there is a directory to put the PNG in.
                persistActiveConversation()
                await persistImage(image, for: id)
            } catch {
                guard let i = turns.firstIndex(where: { $0.id == id }) else { return }
                turns[i].imageError =
                    (error as? WorkerError)?.errorDescription ?? error.localizedDescription
                persistActiveConversation()
                // A transport failure may mean the worker went away since the
                // last check; a worker that answered with an error has not.
                // Detached, so the spinner is not held for the check's timeout.
                if !(error is WorkerError) { Task { await refreshImageBackends() } }
            }
        }
    }

    /// Write a rendered illustration beside its conversation and record the
    /// path on the turn, so it survives a relaunch without ever going into
    /// the JSON.
    private func persistImage(_ image: GeneratedImage, for id: ChatTurn.ID) async {
        guard let store,
            let conversationID = activeConversation?.id,
            let data = Data(base64Encoded: image.imageB64)
        else { return }

        let file = await Task.detached(priority: .utility) { () -> String? in
            try? store.writeImage(data, conversation: conversationID, turn: id)
        }.value

        guard let file, let index = turns.firstIndex(where: { $0.id == id }) else { return }
        turns[index].imageFile = file
        persistActiveConversation()
    }

    /// Distil a turn into a concise image-generation prompt (≤800 chars) —
    /// the answer if there is one, else the top three passages, matching
    /// chat.py's `_build_image_prompt`.
    static func imagePrompt(from turn: ChatTurn) -> String {
        if !turn.answer.isEmpty {
            return String(turn.answer.prefix(800))
        }
        let parts = (turn.retrieval?.hits ?? []).prefix(3).map { hit in
            (hit.content?.isEmpty == false ? hit.content! : hit.summary ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return String(parts.filter { !$0.isEmpty }.joined(separator: " ").prefix(800))
    }

    // MARK: - Query paths

    private func stream(_ id: ChatTurn.ID, question: String, corpus: String) async {
        let orchestrator = QueryOrchestrator(
            retrieval: retrievalEngine, synthesis: synthesisBackend)
        let request = RetrievalRequest(
            query: question,
            corpus: corpus,
            k: Int(resultCount),
            minScore: minScore,
            semanticFloor: semanticFloor)

        do {
            for try await event in orchestrator.run(request) {
                guard let index = turns.firstIndex(where: { $0.id == id }) else { return }
                switch event {
                case .retrieved(let result):
                    turns[index].retrieval = result
                case .answer(let text):
                    turns[index].answer = text
                case .finished(let metrics):
                    turns[index].metrics = metrics
                case .synthesisUnavailable(let failure):
                    turns[index].synthesisFailure = failure
                }
            }
        } catch {
            guard let index = turns.firstIndex(where: { $0.id == id }) else { return }
            turns[index].errorMessage = (error as? WorkerError)?.errorDescription
                ?? error.localizedDescription
        }
        // Once, when the stream ends, however it ended. Persisting inside the
        // switch instead would miss passages-only turns entirely: with no
        // synthesis backend the orchestrator yields `.retrieved` and finishes,
        // never emitting `.finished`.
        persistActiveConversation()
    }

    /// The Phase 1 path: one worker call that retrieves and synthesizes.
    private func sendViaWorker(_ id: ChatTurn.ID, question: String, corpus: String) async {
        // The list was read when the engine was picked. Since then the worker
        // may have restarted or its server renamed a model, and a name the
        // server no longer has fails the whole answer.
        await refreshModels()
        do {
            let result = try await client.query(
                question,
                corpus: corpus,
                k: Int(resultCount),
                minScore: minScore,
                semanticFloor: semanticFloor,
                synthesize: true,
                model: model,
                backend: backend)
            guard let index = turns.firstIndex(where: { $0.id == id }) else { return }
            turns[index].retrieval = RetrievalResult(
                hits: result.hits, kgsQueried: result.kgsQueried, searchMs: result.searchMs)
            turns[index].answer = result.synthesis ?? ""
            if let synthesis = result.synthesis, !synthesis.isEmpty {
                turns[index].metrics = SynthesisMetrics(
                    elapsedMs: result.synthesisMs ?? 0,
                    passagesUsed: result.hits.count,
                    passagesDropped: 0,
                    estimatedPromptTokens: 0,
                    model: result.model ?? backend)
            } else {
                turns[index].synthesisFailure = .backend(
                    result.synthesisError ?? "the worker returned no answer")
            }
        } catch {
            guard let index = turns.firstIndex(where: { $0.id == id }) else { return }
            turns[index].errorMessage = (error as? WorkerError)?.errorDescription
                ?? error.localizedDescription
        }
        persistActiveConversation()
    }
}

/// What `AppModel.answerHeadless` hands back to `KnowledgePress --ask`.
public struct HeadlessAnswer: Sendable {
    public let answer: String
    public let metrics: SynthesisMetrics?
    public let failure: String?

    /// The answer, then a one-line footer in the shape of the chat's stats
    /// caption, so terminal output reads like the app.
    public func render() -> String {
        var out = answer
        if let m = metrics {
            out += "\n\n[\(m.model) · \(m.elapsedMs) ms · \(m.passagesUsed) passages, "
            out += "\(m.passagesDropped) dropped · ~\(m.estimatedPromptTokens) prompt tokens]"
        }
        if let failure { out += "\n\n[failed: \(failure)]" }
        return out
    }
}
