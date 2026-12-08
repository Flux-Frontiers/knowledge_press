// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest finds what a page served as the web forest is served has saved.

#if os(macOS)
    import Foundation
    import GutenbergKGKit
    import Testing
    import WebKit

    @testable import KnowledgePressUI

    @MainActor
    struct WebForestSaveTests {
        @Test func readsWhatTheWebForestSaved() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            try Data(
                """
                <script>localStorage.setItem("kpf-library-v1", '{"library":["hamlet"]}'); localStorage.setItem("other", "1")</script>
                """.utf8
            ).write(to: root.appendingPathComponent("index.html"))

            let store = WKWebsiteDataStore.nonPersistent()
            #expect(await WebForestSave.read(from: store) == [:])

            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = store
            configuration.setURLSchemeHandler(
                ForestSchemeHandler(server: ForestServer(root: root)), forURLScheme: ForestSchemeHandler.scheme)
            let page = WKWebView(frame: .zero, configuration: configuration)
            page.load(URLRequest(url: ForestSchemeHandler.rootURL))
            // Storage written by one page reaches another a moment later.
            var saved: [String: String] = [:]
            for _ in 0..<100 where saved.isEmpty {
                try await Task.sleep(for: .milliseconds(50))
                saved = await WebForestSave.read(from: store)
            }
            #expect(saved == ["kpf-library-v1": "{\"library\":[\"hamlet\"]}", "other": "1"])
        }
    }
#endif
