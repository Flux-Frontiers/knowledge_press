// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Assistant turn — chat.py's `_render_assistant_turn` + `_render_hit_card`:
// the answer (streaming, or one of the honest not-answered states), the stats
// caption, and collapsible hit cards with KG badges and score bars.

import CoreTransferable
import GutenbergKGKit
import SwiftUI
import UniformTypeIdentifiers

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

/// An illustration's PNG, for the Mac's Save panel.
struct ExportedPNG: Transferable {
    let data: Data
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.data }
            .suggestedFileName { $0.filename }
    }
}

struct AssistantTurnView: View {
    @Environment(AppModel.self) private var model
    let turn: ChatTurn
    @State private var passagesExpanded: Bool?
    #if os(macOS)
        @State private var imageExport: ExportedPNG?
    #endif

    private var hits: [Hit] { turn.retrieval?.hits ?? [] }
    /// Which of them reached the model. Empty means nobody said -- the
    /// worker path, or a chat saved before this was recorded -- and then no
    /// card is marked either way rather than every card reading as left out.
    private var packedIds: Set<String> { Set(turn.metrics?.packedIds ?? []) }

    /// Same rule as chat.py — sources open when there is no answer to read —
    /// but a manual toggle wins once the reader has expressed a preference.
    private var showPassages: Bool {
        passagesExpanded ?? (turn.answer.isEmpty && turn.engine != .off)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let error = turn.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            } else if turn.retrieval == nil {
                searchingRow
            } else if hits.isEmpty {
                Label(
                    "No passages matched — try different wording or lower the min score.",
                    systemImage: "magnifyingglass")
                .foregroundStyle(.orange)
            } else {
                answerBlock
                statsCaption
                renderSection
                DisclosureGroup(
                    isExpanded: Binding(
                        get: { showPassages },
                        set: { passagesExpanded = $0 })
                ) {
                    VStack(spacing: 8) {
                        ForEach(hits) { hit in
                            HitCardView(
                                hit: hit,
                                inContext: packedIds.isEmpty ? nil : packedIds.contains(hit.nodeId))
                        }
                    }
                    .padding(.top, 6)
                } label: {
                    Text("📄 Source passages (\(hits.count))")
                        .kpFont(.callout, weight: .medium)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var searchingRow: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Searching the corpus…").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var answerBlock: some View {
        if !turn.answer.isEmpty {
            // The on-device model streams snapshots of the whole answer, so
            // this text is replaced rather than appended — no flicker, and
            // Markdown stays parseable at every intermediate state.
            Text(markdown(turn.answer))
                .textSelection(.enabled)
            if turn.isStreaming {
                StreamingCaret()
            }
            // Text and a failure together means the answer was cut off, not
            // refused: say so, or the reader takes a truncated answer for a
            // finished one.
            if let failure = turn.synthesisFailure {
                Label(failure.displayMessage, systemImage: "info.circle")
                    .kpFont(.caption)
                    .foregroundStyle(.orange)
            }
            if let metrics = turn.metrics {
                HStack(spacing: 6) {
                    if turn.engine == .onDevice {
                        Text("on-device")
                            .kpFont(.caption2, design: .monospaced)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.tint.opacity(0.15), in: Capsule())
                    }
                    Text("🤖 \(metrics.model)")
                }
                .kpFont(.caption)
                .foregroundStyle(.secondary)
            }
        } else if let failure = turn.synthesisFailure {
            VStack(alignment: .leading, spacing: 6) {
                Label(failure.displayMessage, systemImage: "info.circle")
                    .foregroundStyle(failure == .noPassages ? Color.secondary : Color.orange)
                if failure.isRecoverableRemotely {
                    Text("Switch the answer engine to the worker in Settings to retry this one.")
                        .kpFont(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } else if turn.engine == .off {
            Label("Answer generation off — see source passages below.", systemImage: "info.circle")
                .foregroundStyle(.secondary)
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Writing an answer from \(hits.count) passages…")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statsCaption: some View {
        var parts = ["📊 \(hits.count) passages"]
        if let retrieval = turn.retrieval {
            parts.append("\(retrieval.kgsQueried) KGs queried")
            if let ms = retrieval.searchMs { parts.append("search \(ms.formatted()) ms") }
        }
        if let metrics = turn.metrics {
            parts.append("synthesis \(metrics.elapsedMs.formatted()) ms")
            if metrics.passagesDropped > 0 {
                // Say so rather than quietly answering from half the evidence:
                // the on-device context window is small enough that this is
                // ordinary, not exceptional.
                parts.append("\(metrics.passagesUsed) of \(hits.count) in context")
            }
        }
        return Text(parts.joined(separator: " · "))
            .kpFont(.caption)
            .foregroundStyle(.secondary)
    }

    /// "🎨 Render" — chat.py's illustration button, one tap instead of two:
    /// rewrite-then-imagine both happen inside `AppModel.renderImage(for:)`.
    /// Always network-only, so the button follows
    /// `AppModel.renderAvailability`: hidden with no worker set, disabled
    /// with the reason when the worker is down. A failure that still gets
    /// through (a timeout mid-render) is shown inline.
    @ViewBuilder
    private var renderSection: some View {
        if turn.isRenderingImage {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Generating an illustration…").foregroundStyle(.secondary)
            }
            .kpFont(.caption)
        } else if let rendered = illustration {
            VStack(alignment: .leading, spacing: 4) {
                rendered
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                HStack(spacing: 8) {
                    if let model = turn.generatedImage?.imageModel {
                        Text("🎨 \(model)")
                            .kpFont(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    #if os(macOS)
                        // The Mac share menu has no save-to-disk item.
                        Button("Save Image...", systemImage: "square.and.arrow.down") {
                            imageExport = illustrationData.map {
                                ExportedPNG(data: $0, filename: pngFilename)
                            }
                        }
                        .kpFont(.caption)
                        .fileExporter(
                            isPresented: Binding(
                                get: { imageExport != nil }, set: { if !$0 { imageExport = nil } }),
                            item: imageExport, contentTypes: [.png],
                            defaultFilename: imageExport?.filename
                        ) { _ in }
                        // Kept beside Save: Add to Photos, Messages, AirDrop.
                        ShareLink(
                            item: rendered,
                            preview: SharePreview(turn.question, image: rendered)
                        ) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        .kpFont(.caption)
                    #else
                        // The share sheet carries Save Image (Photos) and Save
                        // to Files.
                        ShareLink(
                            item: rendered,
                            preview: SharePreview(turn.question, image: rendered)
                        ) {
                            Label("Save Image", systemImage: "square.and.arrow.up")
                        }
                        .kpFont(.caption)
                    #endif
                    // Replaces this turn's picture, file on disk included.
                    if model.renderAvailability == .available {
                        Button("Re-render", systemImage: "arrow.clockwise") {
                            model.renderImage(for: turn.id)
                        }
                        .kpFont(.caption)
                    }
                }
                if let ms = turn.imageRenderMs {
                    Text("🎨 render \(ms.formatted()) ms")
                        .kpFont(.caption)
                        .foregroundStyle(.secondary)
                }
                if let error = turn.imageError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .kpFont(.caption2)
                        .foregroundStyle(.orange)
                }
            }
        } else if model.renderAvailability != .unconfigured {
            HStack(spacing: 8) {
                Button("🎨 Render", systemImage: "photo") {
                    model.renderImage(for: turn.id)
                }
                .kpFont(.caption)
                .disabled(model.renderAvailability != .available)
                renderStatus
                if let error = turn.imageError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .kpFont(.caption2)
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    /// Why Render is disabled, with a way to check again.
    @ViewBuilder
    private var renderStatus: some View {
        switch model.renderAvailability {
        case .checking:
            ProgressView().controlSize(.small)
        case .unavailable(let why):
            Label(why, systemImage: "exclamationmark.triangle")
                .kpFont(.caption2)
                .foregroundStyle(.secondary)
            Button("Retry") { Task { await model.refreshImageBackends() } }
                .kpFont(.caption2)
        case .available, .unconfigured:
            EmptyView()
        }
    }

    /// This turn's illustration: the one rendered in this session if there is
    /// one, else the one on disk from a previous session.
    ///
    /// A recorded `imageFile` whose PNG has gone missing falls through to nil,
    /// which puts the Render button back -- an offer to try again reads better
    /// than an error about a file the reader never knew existed.
    private var illustration: Image? {
        if let image = turn.generatedImage, let rendered = decodedImage(image.imageB64) {
            return rendered
        }
        guard let file = turn.imageFile,
            let conversation = model.activeConversation?.id,
            let store = model.store
        else { return nil }
        return loadImage(at: store.imageURL(conversation: conversation, file: file))
    }

    /// The illustration's PNG bytes, from the same two places as
    /// `illustration`.
    private var illustrationData: Data? {
        if let image = turn.generatedImage, let data = Data(base64Encoded: image.imageB64) {
            return data
        }
        guard let file = turn.imageFile,
            let conversation = model.activeConversation?.id,
            let store = model.store
        else { return nil }
        return try? Data(contentsOf: store.imageURL(conversation: conversation, file: file))
    }

    private var pngFilename: String {
        let stem = ConversationMarkdown.filename(
            for: Conversation(title: turn.question, turns: [])
        ).dropLast(".md".count)
        return stem + ".png"
    }

    private func loadImage(at url: URL) -> Image? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        #if canImport(UIKit)
            guard let image = UIImage(data: data) else { return nil }
            return Image(uiImage: image)
        #elseif canImport(AppKit)
            guard let image = NSImage(data: data) else { return nil }
            return Image(nsImage: image)
        #else
            return nil
        #endif
    }

    private func decodedImage(_ base64: String) -> Image? {
        guard let data = Data(base64Encoded: base64) else { return nil }
        #if canImport(UIKit)
            guard let image = UIImage(data: data) else { return nil }
            return Image(uiImage: image)
        #elseif canImport(AppKit)
            guard let image = NSImage(data: data) else { return nil }
            return Image(nsImage: image)
        #else
            return nil
        #endif
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

/// A blinking block caret, so a slow first token reads as "working" rather
/// than "stuck".
struct StreamingCaret: View {
    @State private var on = true

    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .frame(width: 7, height: 14)
            .opacity(on ? 1 : 0.15)
            .foregroundStyle(.tint)
            .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: on)
            .onAppear { on.toggle() }
            .accessibilityHidden(true)
    }
}

/// One search hit as a card: badges, title/author line, score bar, and an
/// expandable full passage.
struct HitCardView: View {
    let hit: Hit
    /// Whether this passage reached the model: `true` marks it, `false` is
    /// silent, `nil` means the turn did not record which.
    var inContext: Bool? = nil
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                badge(kgLabel, color: kgColor)
                badge(hit.kind, color: .gray)
                if inContext == true {
                    badge("in context", color: .green)
                }
                if let timestamp = hit.timestamp {
                    Text(timestamp.prefix(10))
                        .kpFont(.caption2, design: .monospaced)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                scoreBar
            }
            HStack(alignment: .firstTextBaseline) {
                Text(headline)
                    .kpFont(.callout, weight: .semibold)
                Spacer(minLength: 8)
                if let genre = treeGenre, let book = hit.book ?? hit.title {
                    ForestTreeButton(genre: genre, book: book)
                }
            }
            if let preview {
                Text(expanded ? preview.full : preview.short)
                    .kpFont(.callout)
                    .textSelection(.enabled)
                    .foregroundStyle(.primary.opacity(0.9))
                if preview.truncated {
                    Button(expanded ? "Show less" : "Show full passage") {
                        expanded.toggle()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
                    .kpFont(.caption)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
    }

    private var headline: String {
        let title = hit.title ?? hit.name
        return [title, hit.author].compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// The genre the forest catalog files this passage's book under. A diary
    /// hit from the worker may carry no genre; the catalog calls them all
    /// `diaries`.
    private var treeGenre: String? {
        hit.genre ?? (hit.kgKind.lowercased().contains("diary") ? "diaries" : nil)
    }

    private var kgLabel: String {
        hit.kgKind.lowercased().contains("diary") ? "diary" : (hit.genre ?? "gutenberg")
    }

    private var kgColor: Color {
        hit.kgKind.lowercased().contains("diary") ? .purple : .blue
    }

    private var preview: (short: String, full: String, truncated: Bool)? {
        guard let text = (hit.content?.isEmpty == false ? hit.content : hit.summary),
            !text.isEmpty
        else { return nil }
        let full = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if full.count <= 360 { return (full, full, false) }
        // Truncate at a word boundary, like chat.py's `_preview`.
        let cut = full.prefix(360)
        let short = cut[..<(cut.lastIndex(of: " ") ?? cut.endIndex)] + " …"
        return (String(short), full, true)
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .kpFont(.caption2, weight: .medium)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }

    /// Score bar tinted by magnitude — chat.py's `_score_bar`.
    private var scoreBar: some View {
        HStack(spacing: 4) {
            ProgressView(value: min(max(hit.score, 0), 1))
                .frame(width: 60)
                .tint(hit.score >= 0.7 ? .green : hit.score >= 0.5 ? .orange : .red)
            Text(String(format: "%.3f", hit.score))
                .kpFont(.caption2, design: .monospaced)
                .foregroundStyle(.secondary)
        }
    }
}
