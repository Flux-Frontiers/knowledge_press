import XCTest

final class HelpTests: XCTestCase {
    func testBlocks() {
        let page = "# Title\n\nSome text\ncarried on.\n\n## Keys\n\n| Key | Action |\n|---|---|\n| `-` / `=` | Slower / faster |\n\n1. **One.** First\n   line two.\n2. Two.\n"
        XCTAssertEqual(helpBlocks(page), [.title("Title"), .text("Some text carried on."), .heading("Keys"),
                                          .row("`-` / `=`", "Slower / faster"), .step(1, "**One.** First line two."), .step(2, "Two.")])
    }

    /// The two pages the app shows: every table row of theirs is two cells, so none is dropped.
    func testThePagesTheAppShows() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for name in ["HELP.md", "CHEATSHEET.md"] {
            let page = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
            let blocks = helpBlocks(page)
            let tableLines = page.split(separator: "\n").filter { $0.hasPrefix("|") }.count
            let tables = page.components(separatedBy: "|---|---|").count - 1
            XCTAssertEqual(blocks.filter { if case .row = $0 { true } else { false } }.count, tableLines - 2 * tables, name)
            XCTAssertFalse(blocks.contains { if case .text(let s) = $0 { s.hasPrefix("|") || s.hasPrefix("#") } else { false } }, name)
        }
        XCTAssertEqual(helpBlocks(try String(contentsOf: folder.appendingPathComponent("HELP.md"), encoding: .utf8)).filter { if case .step = $0 { true } else { false } }.count, 5)
    }
}
