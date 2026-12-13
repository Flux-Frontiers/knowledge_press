// About and Help, in the menus of the viewer's window and the movie maker's.
import AppKit
import SwiftUI

final class AppInfo: NSObject {
    static let shared = AppInfo()
    private var helpWindow: NSWindow?

    /// Puts About at the top of the bar's first menu and a Help menu at its end.
    func add(to bar: NSMenu) {
        let about = NSMenuItem(title: "About Forest Viewer", action: #selector(showAbout(_:)), keyEquivalent: "")
        about.target = self
        bar.items.first?.submenu?.insertItem(.separator(), at: 0)
        bar.items.first?.submenu?.insertItem(about, at: 0)
        let menu = NSMenu(title: "Help"), top = NSMenuItem()
        menu.addItem(withTitle: "Forest Viewer Help", action: #selector(showHelp(_:)), keyEquivalent: "?").target = self
        top.submenu = menu
        bar.addItem(top)
        NSApp.helpMenu = menu
    }

    @MainActor @objc func showAbout(_ sender: Any?) {
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        let plain: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor,
                                                    .paragraphStyle: centered]
        let credits = NSMutableAttributedString(string: """
            The Metal viewer and movie maker for the Knowledge Press forest.

            Ground and bark photos from Poly Haven (CC0). Sign fonts Cormorant Garamond and Source Sans 3 (SIL Open Font License).


            """, attributes: plain)
        credits.append(NSAttributedString(string: "github.com/Flux-Frontiers/knowledge_press",
                                          attributes: plain.merging([.link: AppInfo.repository]) { $1 }))
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "Forest Viewer", .credits: credits])
    }

    @MainActor @objc func showHelp(_ sender: Any?) {
        if helpWindow == nil {
            let pages = ["HELP", "CHEATSHEET"].compactMap { Bundle.main.url(forResource: $0, withExtension: "md") }
                .compactMap { try? String(contentsOf: $0, encoding: .utf8) }
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 660, height: 760), styleMask: [.titled, .closable, .resizable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.title = "Forest Viewer Help"
            w.contentView = NSHostingView(rootView: HelpView(blocks: pages.flatMap(helpBlocks)))
            w.minSize = NSSize(width: 480, height: 320)
            w.isReleasedWhenClosed = false
            w.center()
            helpWindow = w
        }
        helpWindow?.makeKeyAndOrderFront(nil)
    }

    static let repository = URL(string: "https://github.com/Flux-Frontiers/knowledge_press")!
}

private struct HelpView: View {
    let blocks: [HelpBlock]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    switch block {
                    case .title(let s): Text(inline(s)).font(.largeTitle.bold()).padding(.top, 10)
                    case .heading(let s): Text(inline(s)).font(.title2.bold()).padding(.top, 12)
                    case .text(let s): Text(inline(s))
                    case .step(let n, let s):
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(n).").monospacedDigit().frame(width: 18, alignment: .trailing)
                            Text(inline(s))
                        }
                    case .row(let key, let action):
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            Text(inline(key)).fontWeight(.semibold).frame(width: 240, alignment: .leading)
                            Text(inline(action))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
            .textSelection(.enabled)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    /// Bold, code and links. A link to a file beside the page opens that file on GitHub.
    private func inline(_ s: String) -> AttributedString {
        let folder = AppInfo.repository.appendingPathComponent("blob/main/app/ForestViewer/")
        return (try? AttributedString(markdown: s, baseURL: folder)) ?? AttributedString(s)
    }
}
