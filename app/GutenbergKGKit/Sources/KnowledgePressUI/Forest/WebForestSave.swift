// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// What the web forest saved in its page's localStorage, for the native forest to take over.
//
// Only a page at the web forest's address can read it, so a blank one is loaded there, in a web
// view that is never shown. It needs no web forest in the build, and changes nothing.

#if canImport(NativeForest)
    import WebKit

    @MainActor
    final class WebForestSave: NSObject, WKNavigationDelegate, WKURLSchemeHandler {
        /// The entry holding the press and the rest of the progress (store.ts SAVE_KEY).
        static let progressKey = "kpf-library-v1"

        /// The worker's moot token in the web forest's settings, if one is set.
        static func mootToken(in entries: [String: String]) -> String? {
            struct Save: Decodable {
                struct Preferences: Decodable { let mootToken: String? }
                let preferences: Preferences?
            }
            let save = entries[progressKey].flatMap { try? JSONDecoder().decode(Save.self, from: Data($0.utf8)) }
            return save?.preferences?.mootToken.flatMap { $0.isEmpty ? nil : $0 }
        }

        private var loaded: CheckedContinuation<Bool, Never>?

        /// :param store: Where the web forest's page keeps its data.
        /// :returns: The web forest's entries by key; none when it saved nothing or the page would not load.
        static func read(from store: WKWebsiteDataStore = .default()) async -> [String: String] {
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = store
            let reader = WebForestSave()
            configuration.setURLSchemeHandler(reader, forURLScheme: ForestSchemeHandler.scheme)
            let view = WKWebView(frame: .zero, configuration: configuration)
            view.navigationDelegate = reader
            Task {
                try? await Task.sleep(for: .seconds(10))
                reader.finish(false)
            }
            let ready = await withCheckedContinuation {
                reader.loaded = $0
                view.load(URLRequest(url: ForestSchemeHandler.rootURL))
            }
            guard ready else {
                ForestHost.log("the web forest's save could not be read")
                return [:]
            }
            return (try? await view.evaluateJavaScript("({ ...localStorage })")) as? [String: String] ?? [:]
        }

        /// Answers every request with an empty page.
        func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
            task.didReceive(
                URLResponse(
                    url: ForestSchemeHandler.rootURL, mimeType: "text/html", expectedContentLength: 0,
                    textEncodingName: "utf-8"))
            task.didFinish()
        }

        func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}

        private func finish(_ ready: Bool) {
            loaded?.resume(returning: ready)
            loaded = nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(true) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { finish(false) }
        func webView(
            _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error
        ) { finish(false) }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { finish(false) }
    }
#endif
