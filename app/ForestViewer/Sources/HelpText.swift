// What Help shows: HELP.md and CHEATSHEET.md, read as the few kinds of Markdown block they use.
import Foundation

enum HelpBlock: Equatable {
    case title(String), heading(String), text(String), step(Int, String), row(String, String)
}

/// The blocks of a help page: a title, headings, paragraphs, numbered steps and the rows of two-column
/// tables, without each table's header. Bold, code and links stay in the text as Markdown.
func helpBlocks(_ markdown: String) -> [HelpBlock] {
    var blocks: [HelpBlock] = []
    var open = false, inTable = false   // open: the next line may carry on the last paragraph or step
    for raw in markdown.split(separator: "\n", omittingEmptySubsequences: false) {
        let line = raw.trimmingCharacters(in: .whitespaces)
        let wasTable = inTable, wasOpen = open
        inTable = line.hasPrefix("|")
        open = false
        if line.isEmpty { continue }
        if inTable {
            let cells = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            // The first row is the header, and the rule under it is all dashes.
            if wasTable, cells.count == 2, !cells[0].allSatisfy({ "-:".contains($0) }) { blocks.append(.row(cells[0], cells[1])) }
        } else if line.hasPrefix("## ") {
            blocks.append(.heading(String(line.dropFirst(3))))
        } else if line.hasPrefix("# ") {
            blocks.append(.title(String(line.dropFirst(2))))
        } else if let dot = line.firstIndex(of: "."), let n = Int(line[..<dot]), line[dot...].hasPrefix(". ") {
            blocks.append(.step(n, String(line[dot...].dropFirst(2))))
            open = true
        } else {
            switch wasOpen ? blocks.last : nil {
            case .text(let s): blocks[blocks.count - 1] = .text(s + " " + line)
            case .step(let n, let s): blocks[blocks.count - 1] = .step(n, s + " " + line)
            default: blocks.append(.text(line))
            }
            open = true
        }
    }
    return blocks
}
