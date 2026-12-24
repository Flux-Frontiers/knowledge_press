// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Fits retrieval hits into a small context window.
//
// The worker feeds up to SYNTH_MAX_K=12 passages to a server-class model.
// Apple's on-device model has a ~4,096-token window shared by instructions,
// passages, question and the response, so the passages have to be both fewer
// and shorter.  This type makes that trade explicit and testable: retrieval
// still returns the full k for the hit cards, and only synthesis sees the
// packed subset.

import Foundation

/// Greedy best-first passage packer for a fixed context window.
public struct ContextBudgeter: Sendable {

    /// Tunable limits. The defaults target Apple's on-device model; a larger
    /// remote model can raise `contextWindow` and `maxPassages` to match the
    /// worker's `SYNTH_MAX_K`.
    public struct Budget: Sendable, Equatable {
        /// Total tokens the model will accept for prompt + response.
        public var contextWindow: Int
        /// Tokens held back so the answer itself has room.
        public var reservedForResponse: Int
        /// Tokens charged to the instructions block and prompt scaffolding.
        public var reservedForOverhead: Int
        /// Hard cap on passages regardless of remaining budget.
        public var maxPassages: Int
        /// Characters kept from each passage before trimming at a word break.
        public var maxCharactersPerPassage: Int
        /// A passage trimmed below this is dropped instead — a 40-character
        /// fragment costs budget without carrying an answer.
        public var minCharactersPerPassage: Int
        /// Hard cap on passages taken from the same work (by title, falling
        /// back to `sourcePath`). Several chunks of the same translation in
        /// one prompt (e.g. three passages of Cary's *Inferno* for "circles
        /// of Hell") reads to the on-device model as text to keep repeating
        /// rather than as independent evidence, and it loops.
        ///
        /// A capped-out hit still spends its slot: the cap thins the top
        /// `maxPassages` by rank, it does not reach further down the list to
        /// refill. Refilling bought source diversity with whatever ranked
        /// next, and once the cross-pack merge ranked correctly that was the
        /// noise it had just demoted -- "categorical imperative" retrieved 19
        /// *Groundwork* passages, kept 2, and refilled with five diary entries
        /// scoring 0.15 lower. Fewer passages, none of them false.
        ///
        /// Keyed by title. A diary is counted by day instead, under
        /// ``maxPassagesPerDiaryDay``: held to two per diary, a question about
        /// Pepys reached the model with two passages of 250 characters, most
        /// of the window empty, and the day that answered it cut (2026-12-23).
        /// Titles still separate the two Divine Comedy translations.
        public var maxPassagesPerSource: Int

        /// How many passages one diary day may send. A diary passage is about
        /// 250 characters and the day is what answers the question, so a day
        /// sends more than a book does.
        public static let maxPassagesPerDiaryDay = 4

        public init(
            contextWindow: Int = 4096,
            reservedForResponse: Int = 512,
            reservedForOverhead: Int = 240,
            maxPassages: Int = 5,
            maxCharactersPerPassage: Int = 500,
            minCharactersPerPassage: Int = 120,
            maxPassagesPerSource: Int = 2
        ) {
            self.contextWindow = contextWindow
            self.reservedForResponse = reservedForResponse
            self.reservedForOverhead = reservedForOverhead
            self.maxPassages = maxPassages
            self.maxCharactersPerPassage = maxCharactersPerPassage
            self.minCharactersPerPassage = minCharactersPerPassage
            self.maxPassagesPerSource = maxPassagesPerSource
        }

        /// Tokens actually available to passage text.
        public var passageAllowance: Int {
            max(0, contextWindow - reservedForResponse - reservedForOverhead)
        }

        /// The on-device default.
        ///
        /// Ten passages, where this shipped with five: the 4,096-token window
        /// leaves 3,344 tokens of allowance, and five was leaving most of it
        /// unspent while still dropping hits ranked sixth and below. Revisited
        /// now that `maxPassagesPerSource` caps how many of those ten can come
        /// from the same book, so a wider pull no longer means one repeated
        /// source dominating the prompt.
        public static let onDevice = Budget(maxPassages: 10)

        /// The on-device default sized to the window the OS reports.
        ///
        /// `SystemLanguageModel.contextSize` is 4,096 on iOS 26 and 8,192 on
        /// the newer chips under iOS 27. Passage length grows with the
        /// window and the passage count does not: ten passages at 500
        /// characters spend under half of 4,096, so a wider window is better
        /// used on longer excerpts than on more of them, and
        /// `maxPassagesPerSource` keeps the extra text from being one book
        /// repeated.
        ///
        /// :param contextWindow: The model's reported context size.
        public static func onDevice(contextWindow: Int) -> Budget {
            var budget = onDevice
            guard contextWindow > budget.contextWindow else { return budget }
            budget.maxCharactersPerPassage =
                budget.maxCharactersPerPassage * contextWindow / budget.contextWindow
            budget.contextWindow = contextWindow
            return budget
        }

        /// Parity with the worker's server-class synthesis.
        public static let worker = Budget(
            contextWindow: 32_768,
            reservedForResponse: 1_024,
            reservedForOverhead: 240,
            maxPassages: 12,
            maxCharactersPerPassage: 2_000)

        /// Apple's Private Cloud Compute model — 32,768 tokens, the same
        /// ceiling as `.worker`. Named separately rather than reused: the two
        /// happen to share a context window today, but they are different
        /// models with independently-set numbers, and reusing one for the
        /// other would silently couple them.
        ///
        /// Four passages per work, not the on-device two. The cap exists
        /// because the on-device model loops on repeated text; the server
        /// model does not, and at two the first PCC answer on real hardware
        /// (2026-09-14, "circles of Hell") reached the model with four
        /// passages and 728 tokens of a 32,768-token window, the other 21
        /// hits capped out -- two translations of one work, two each.
        public static let privateCloudCompute = Budget(
            contextWindow: 32_768,
            reservedForResponse: 1_024,
            reservedForOverhead: 240,
            maxPassages: 12,
            maxCharactersPerPassage: 2_000,
            maxPassagesPerSource: 4)
    }

    /// One passage as the model will see it.
    public struct Passage: Sendable, Equatable, Identifiable {
        /// The hit's node id — carried through so a cited passage can be
        /// traced back to its card.
        public let id: String
        /// `genre · author · title · date`, the bracketed header from
        /// `synthesize_rag`'s context block.
        public let header: String
        /// Passage text, trimmed at a word boundary.
        public let text: String

        public init(id: String, header: String, text: String) {
            self.id = id
            self.header = header
            self.text = text
        }
    }

    /// The packing result.
    public struct Packed: Sendable, Equatable {
        public let passages: [Passage]
        /// Hits that carried content but did not fit.
        public let dropped: Int
        /// Estimated prompt size, instructions and question included.
        public let estimatedPromptTokens: Int

        public var isEmpty: Bool { passages.isEmpty }
    }

    public let budget: Budget

    public init(budget: Budget = .onDevice) {
        self.budget = budget
    }

    /// Pack `hits` best-first until the budget is spent.
    ///
    /// Hits are taken in the order retrieval returned them (already sorted by
    /// fused score), so the packer never reorders evidence — it only truncates.
    ///
    /// :param hits: Retrieval hits, best-first.
    /// :param question: The question, charged against the same budget.
    /// :returns: The passages to send, and how many were left behind.
    public func pack(_ hits: [Hit], question: String) -> Packed {
        let allowance = budget.passageAllowance - Self.estimateTokens(question)
        var spent = 0
        var packed: [Passage] = []
        var dropped = 0
        var perSource: [String: Int] = [:]
        // Slots the per-source cap consumed without filling. Counted against
        // `maxPassages` so the cap cannot backfill from below the window.
        var cappedOut = 0
        // For each packed passage from a diary, where it stands in the diary.
        var places: [(day: String, pathLength: Int, path: String, id: String)?] = []

        for hit in hits {
            guard let content = hit.synthesisText, !content.isEmpty else { continue }

            guard packed.count + cappedOut < budget.maxPassages else {
                dropped += 1
                continue
            }

            // A diary's unit is the day: two days are two sources, not one.
            let source = (hit.title ?? hit.sourcePath ?? hit.name) + (hit.timestamp ?? "")
            let most = hit.timestamp == nil ? budget.maxPassagesPerSource : Budget.maxPassagesPerDiaryDay
            guard (perSource[source] ?? 0) < most else {
                dropped += 1
                cappedOut += 1
                continue
            }

            let header = Self.header(for: hit)
            let clean = content.trimmingCharacters(in: .whitespacesAndNewlines)
            let text = Self.trim(clean, to: budget.maxCharactersPerPassage)
            // Keep a short passage only when it is short because that is all
            // there was — never because trimming ground it down to a fragment.
            guard text.count >= budget.minCharactersPerPassage || text.count == clean.count
            else {
                dropped += 1
                continue
            }

            // "[header]\ntext\n\n" — the same shape synthesize_rag builds.
            let cost = Self.estimateTokens(header) + Self.estimateTokens(text) + 4
            guard spent + cost <= allowance else {
                dropped += 1
                continue
            }

            spent += cost
            perSource[source, default: 0] += 1
            packed.append(Passage(id: hit.nodeId, header: header, text: text))
            // Parts are named chunk_9, chunk_10: shorter names first.
            let path = hit.sourcePath ?? ""
            places.append(hit.timestamp.map { ($0, path.count, path, hit.nodeId) })
        }

        // Diary passages go to the model in the order they were written, in
        // the places search gave a diary; books stay where they were. In
        // search order the model answered from the first day it read: asked
        // for the coronation with 23 April 1661 third, it began "On 29 May
        // 1663". The first date named was the right day in 12 of 24 answers
        // in search order and 20 of 24 in date order (2026-12-24).
        let slots = packed.indices.filter { places[$0] != nil }
        let written = slots.sorted { places[$0]! < places[$1]! }
        let found = packed
        for (slot, from) in zip(slots, written) { packed[slot] = found[from] }

        return Packed(
            passages: packed,
            dropped: dropped,
            estimatedPromptTokens: spent
                + Self.estimateTokens(question)
                + budget.reservedForOverhead)
    }

    // MARK: - Helpers

    /// Conservative token estimate: ~4 characters per token for English prose.
    ///
    /// The Foundation Models framework exposes no public tokenizer, so the
    /// budget deliberately over-counts rather than risk an
    /// `exceededContextWindowSize` failure mid-answer. Verified against the
    /// golden-query set at export time.
    public static func estimateTokens(_ text: String) -> Int {
        (text.count + 3) / 4
    }

    /// `genre · author · title · date`, skipping the parts a hit does not
    /// carry. Only diary passages have a date.
    ///
    /// Mirrors `synthesize_rag`: genre falls back to `kg_kind`, title falls
    /// back to `name`.
    public static func header(for hit: Hit) -> String {
        let genre = hit.genre ?? hit.kgKind
        let title = hit.title ?? hit.name
        return [genre, hit.author, title, hit.timestamp.map(passageDate)]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// `23 April 1661` for `1661-04-23T00:00`, as `_passage_date` in
    /// kg_utils writes it. In English whatever the reader's locale, since the
    /// prompt is English, which is why this is not `formatDiaryDate`.
    ///
    /// :param timestamp: The hit's timestamp.
    /// :returns: The date, or the value unchanged if it is not ISO.
    private static func passageDate(_ timestamp: String) -> String {
        let months = [
            "January", "February", "March", "April", "May", "June", "July",
            "August", "September", "October", "November", "December",
        ]
        let parts = timestamp.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, months.indices.contains(parts[1] - 1) else { return timestamp }
        return "\(parts[2]) \(months[parts[1] - 1]) \(parts[0])"
    }

    /// Truncate at the last word boundary inside `limit`, like chat.py's
    /// `_preview`. Returns the input unchanged when it already fits.
    public static func trim(_ text: String, to limit: Int) -> String {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count > limit else { return clean }
        let cut = clean.prefix(limit)
        guard let lastSpace = cut.lastIndex(where: { $0.isWhitespace }) else {
            return String(cut) + "…"
        }
        return cut[..<lastSpace].trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }
}

extension Hit {
    /// The text synthesis should quote from: full content, else the summary.
    ///
    /// `synthesize_rag` requires `content`; the summary fallback exists because
    /// section-kind hits sometimes carry only a summary, and an answer from a
    /// summary beats no answer at all.
    var synthesisText: String? {
        if let content, !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return content
        }
        if let summary, !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return summary
        }
        return nil
    }
}
