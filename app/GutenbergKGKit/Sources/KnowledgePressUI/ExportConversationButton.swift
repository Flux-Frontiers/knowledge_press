// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// "Export as Markdown" and "Export as PDF" -- the open conversation, through
// the system share sheet. Only the PDF carries the illustrations.
//
// It shares the *open* conversation rather than offering the action on every
// row in the list, and that is a deliberate narrowing of the plan. A row
// carries only a ConversationSummary; exporting one would mean reading its
// file to build the share item, and `ShareLink` needs that item up front, so
// every context menu that merely *opened* would hit the disk on the main
// actor. The chat on screen is already in memory, which is where the share
// sheet can be offered for free.

import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// A conversation rendered for sharing, with a filename the receiving app
/// can use.
struct ExportedConversation: Transferable {
    let markdown: String
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        // Plain text rather than a Markdown UTType: every destination that
        // matters (Mail, Notes, Files, Messages) accepts it, and the `.md`
        // extension is what tells an editor how to read it.
        FileRepresentation(exportedContentType: .plainText) { exported in
            try SentTransferredFile(
                temporaryFile(Data(exported.markdown.utf8), named: exported.filename))
        }
        DataRepresentation(exportedContentType: .plainText) { exported in
            Data(exported.markdown.utf8)
        }
        .suggestedFileName { $0.filename }
    }
}

/// Write an export to a fresh temporary directory under its own name.
///
/// The Mac share menu offers only Copy for bare data; handed a file it lists
/// Mail, Messages, AirDrop and the rest, as the iOS sheet does.
private func temporaryFile(_ data: Data, named filename: String) throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent(filename)
    try data.write(to: url)
    return url
}

/// A conversation to share as a PDF, rendered only when the share sheet asks
/// for the bytes rather than every time the toolbar draws.
struct ExportedConversationPDF: Transferable {
    let conversation: Conversation
    /// This session's illustrations, as base64, for turns whose PNG may not
    /// be on disk yet.
    let inlineImages: [ChatTurn.ID: String]
    /// Where each saved turn's PNG lives.
    let imageURLs: [ChatTurn.ID: URL]
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { exported in
            try SentTransferredFile(
                temporaryFile(await exported.render(), named: exported.filename))
        }
        DataRepresentation(exportedContentType: .pdf) { exported in
            await exported.render()
        }
        .suggestedFileName { $0.filename }
    }

    @MainActor
    fileprivate func render() -> Data {
        ConversationPDF.render(conversation) { turn in
            if let b64 = inlineImages[turn.id], let data = Data(base64Encoded: b64) {
                return data
            }
            return imageURLs[turn.id].flatMap { try? Data(contentsOf: $0) }
        }
    }
}

#if os(iOS)
    /// Open the system share sheet on a finished file.
    ///
    /// `ShareLink` opens its sheet first and asks for the file after, so a long
    /// PDF render leaves the sheet half drawn. Presented from UIKit, not with
    /// SwiftUI's `.sheet`: this button lives in a toolbar and swaps its content
    /// for the indicator, and a `.sheet` there closed as soon as it opened.
    ///
    /// :param url: The file to share.
    /// :returns: False when there is no window to present from.
    @MainActor
    private func presentShareSheet(_ url: URL) -> Bool {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard var top = scene?.keyWindow?.rootViewController else { return false }
        while let presented = top.presentedViewController { top = presented }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        // On iPad it is a popover, which needs an anchor: under the toolbar's trailing end.
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(
                x: top.view.bounds.maxX - 60, y: top.view.safeAreaInsets.top, width: 1, height: 1)
            popover.permittedArrowDirections = .up
        }
        top.present(sheet, animated: true)
        return true
    }
#endif

struct ExportConversationButton: View {
    @Environment(AppModel.self) private var model
    #if os(macOS)
        @State private var markdownExport: ExportedConversation?
        @State private var pdfExport: ExportedConversationPDF?
    #else
        @State private var preparingPDF = false
        @State private var pdfFailure: String?
    #endif

    var body: some View {
        if let conversation = exportable {
            #if os(macOS)
                saveMenu(conversation)
            #else
                Group {
                    if preparingPDF {
                        HStack(spacing: 6) {
                            ProgressView()
                            Text("Preparing PDF...").kpFont(.caption)
                        }
                        .accessibilityElement(children: .combine)
                    } else {
                        shareMenu(conversation)
                    }
                }
                .alert(
                    "The PDF could not be made",
                    isPresented: Binding(
                        get: { pdfFailure != nil },
                        set: { if !$0 { pdfFailure = nil } })
                ) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(pdfFailure ?? "")
                }
            #endif
        }
    }

    #if os(iOS)
        /// Render the PDF, showing that it is under way, then open the share sheet.
        private func sharePDF(_ export: ExportedConversationPDF) {
            preparingPDF = true
            Task {
                // Let the menu finish closing, since a sheet presented on top of it goes
                // with it, and let the indicator draw, since the render holds the main actor.
                try? await Task.sleep(for: .milliseconds(400))
                do {
                    let url = try temporaryFile(export.render(), named: export.filename)
                    if !presentShareSheet(url) { pdfFailure = "No window to share from." }
                } catch {
                    pdfFailure = error.localizedDescription
                }
                preparingPDF = false
            }
        }
    #endif

    #if os(macOS)
        /// The Mac share menu offers only Copy for these files, so the Mac
        /// saves through the Save panel instead.
        private func saveMenu(_ conversation: Conversation) -> some View {
            Menu {
                Button("Save as Markdown...", systemImage: "doc.plaintext") {
                    markdownExport = ExportedConversation(
                        markdown: ConversationMarkdown.render(conversation),
                        filename: ConversationMarkdown.filename(for: conversation))
                }
                Button("Save as PDF (with images)...", systemImage: "doc.richtext") {
                    pdfExport = ExportedConversationPDF(
                        conversation: conversation,
                        inlineImages: inlineImages,
                        imageURLs: imageURLs(conversation),
                        filename: ConversationPDF.filename(for: conversation))
                }
                Divider()
                shareLinks(conversation)
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .fileExporter(
                isPresented: presenting($markdownExport), item: markdownExport,
                contentTypes: [.plainText], defaultFilename: markdownExport?.filename
            ) { _ in }
            .fileExporter(
                isPresented: presenting($pdfExport), item: pdfExport,
                contentTypes: [.pdf], defaultFilename: pdfExport?.filename
            ) { _ in }
        }

        private func presenting<T>(_ item: Binding<T?>) -> Binding<Bool> {
            Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        }
    #endif

    private func shareMenu(_ conversation: Conversation) -> some View {
        Menu {
            shareLinks(conversation)
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
    }

    @ViewBuilder
    private func shareLinks(_ conversation: Conversation) -> some View {
        ShareLink(
            item: ExportedConversation(
                markdown: ConversationMarkdown.render(conversation),
                filename: ConversationMarkdown.filename(for: conversation)),
            preview: SharePreview(conversation.title)
        ) {
            Label("Share as Markdown", systemImage: "doc.plaintext")
        }
        let pdf = ExportedConversationPDF(
            conversation: conversation,
            inlineImages: inlineImages,
            imageURLs: imageURLs(conversation),
            filename: ConversationPDF.filename(for: conversation))
        #if os(iOS)
            Button("Share as PDF (with images)", systemImage: "doc.richtext") { sharePDF(pdf) }
        #else
            ShareLink(item: pdf, preview: SharePreview(conversation.title)) {
                Label("Share as PDF (with images)", systemImage: "doc.richtext")
            }
        #endif
    }

    private var inlineImages: [ChatTurn.ID: String] {
        Dictionary(
            model.turns.compactMap { turn in turn.generatedImage.map { (turn.id, $0.imageB64) } },
            uniquingKeysWith: { first, _ in first })
    }

    /// Paths only; nothing is read until the PDF is rendered.
    private func imageURLs(_ conversation: Conversation) -> [ChatTurn.ID: URL] {
        guard let store = model.store, model.activeConversation?.id == conversation.id
        else { return [:] }
        var urls: [ChatTurn.ID: URL] = [:]
        for turn in conversation.turns {
            if let file = turn.imageFile {
                urls[turn.id] = store.imageURL(conversation: conversation.id, file: file)
            }
        }
        return urls
    }

    /// The conversation to share: the saved one when there is one, otherwise
    /// whatever is on screen, so a chat can be exported before its first turn
    /// has finished being written to disk.
    private var exportable: Conversation? {
        if let active = model.activeConversation { return active }
        guard !model.turns.isEmpty else { return nil }
        return Conversation(
            title: ConversationTitle.title(for: model.turns[0].question),
            turns: model.turns)
    }
}
