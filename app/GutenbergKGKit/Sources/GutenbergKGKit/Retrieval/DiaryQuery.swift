// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// What a question says outright about which diary to look in.

import Foundation

/// The diarist a question names, and the words left to search.
///
/// Read from the question's text alone, with no model. A question that names
/// no diarist, or several, is searched exactly as written.
struct DiaryQuery: Equatable {
    /// The one diarist named, or nil when none or several are.
    var author: String?
    /// The question without the diarist's name. A diarist never writes their
    /// own name, so searching for it finds the editor's notes instead.
    var text: String

    private static let diarists = [
        (author: "Samuel Pepys", name: #"\b(Samuel\s+)?Pepys\b(['’]s?)?"#),
        (author: "John Evelyn", name: #"\b(John\s+)?Evelyn\b(['’]s)?"#),
        (author: "James Boswell", name: #"\b(James\s+)?Boswell\b(['’]s)?"#),
    ]

    /// :param question: The reader's question, verbatim.
    init(_ question: String) {
        text = question
        let named = Self.diarists.filter {
            question.range(of: $0.name, options: [.regularExpression, .caseInsensitive]) != nil
        }
        guard named.count == 1, let diarist = named.first else { return }
        let rest = question.replacingOccurrences(
            of: diarist.name, with: " ", options: [.regularExpression, .caseInsensitive])
        guard rest.contains(where: \.isLetter) else { return }
        author = diarist.author
        text = rest.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
