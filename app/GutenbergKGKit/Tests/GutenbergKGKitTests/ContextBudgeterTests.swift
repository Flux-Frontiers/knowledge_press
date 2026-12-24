// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The on-device context window is the tightest constraint in the app, so the
// packer is the piece worth testing hardest: it decides what evidence the
// model is allowed to see.

import Foundation
import Testing

@testable import GutenbergKGKit

private func hit(
    id: String,
    content: String?,
    summary: String? = nil,
    score: Double = 0.8,
    genre: String? = "philosophy",
    author: String? = "Immanuel Kant",
    title: String? = "Groundwork of the Metaphysics of Morals",
    kgKind: String = "KGKind.doc",
    name: String = "chunk",
    timestamp: String? = nil
) -> Hit {
    // Fixture JSON in the worker's shape, like ModelDecodingTests — the same
    // contract, so these tests break if the schema moves.
    func field(_ key: String, _ value: String?) -> String {
        guard let value else { return "\"\(key)\": null" }
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(key)\": \"\(escaped)\""
    }
    let json = """
        {"kg_name": "gutenberg-all", \(field("kg_kind", kgKind)), \(field("node_id", id)),
         \(field("name", name)), "kind": "chunk", "score": \(score),
         \(field("summary", summary)), "source_path": null, \(field("content", content)),
         \(field("timestamp", timestamp)), \(field("genre", genre)), \(field("title", title)),
         \(field("author", author))}
        """
    return try! JSONDecoder().decode(Hit.self, from: Data(json.utf8))
}

private let lorem = String(repeating: "conformity to universal law ", count: 200)

@Suite struct ContextBudgeterTests {

    @Test func packsBestFirstAndStopsAtMaxPassages() {
        let hits = (1...12).map { hit(id: "n\($0)", content: lorem, score: 1.0 - Double($0) / 20) }
        let packed = ContextBudgeter(budget: .onDevice).pack(hits, question: "duty?")

        #expect(packed.passages.count <= ContextBudgeter.Budget.onDevice.maxPassages)
        #expect(packed.dropped == hits.count - packed.passages.count)
        // Order is retrieval order — the packer truncates, it never reranks.
        #expect(packed.passages.map(\.id) == (1...packed.passages.count).map { "n\($0)" })
    }

    @Test func staysInsideTheAllowance() {
        let hits = (1...12).map { hit(id: "n\($0)", content: lorem) }
        let budget = ContextBudgeter.Budget.onDevice
        let packed = ContextBudgeter(budget: budget).pack(hits, question: "duty?")

        #expect(packed.estimatedPromptTokens <= budget.contextWindow - budget.reservedForResponse)
    }

    @Test func thePerSourceCapDoesNotBackfillFromBelowTheWindow() {
        // Rank order as the fixed cross-pack merge produces it for
        // "categorical imperative": one book dominates the top of the list,
        // and the hits that would refill its capped slots are the diary noise
        // the merge just ranked below it.
        var hits: [Hit] = []
        for i in 1...8 { hits.append(hit(id: "kant\(i)", content: lorem, score: 0.78, title: "Groundwork")) }
        hits.append(hit(id: "nietzsche", content: lorem, score: 0.71, title: "Twilight"))
        hits.append(hit(id: "evelyn", content: lorem, score: 0.65, title: "Evelyn"))
        // Below the window. Under a backfilling cap these would be packed.
        hits.append(hit(id: "pepys1", content: lorem, score: 0.65, title: "Pepys"))
        hits.append(hit(id: "boswell1", content: lorem, score: 0.63, title: "Boswell"))
        hits.append(hit(id: "pepys2", content: lorem, score: 0.62, title: "Pepys"))

        let budget = ContextBudgeter.Budget(maxPassages: 10, maxPassagesPerSource: 2)
        let packed = ContextBudgeter(budget: budget).pack(hits, question: "duty?")

        // Two Kant, then the six capped-out Kant spent slots 3-8, then
        // Nietzsche and Evelyn took 9 and 10. Nothing from rank 11 on.
        #expect(packed.passages.map(\.id) == ["kant1", "kant2", "nietzsche", "evelyn"])
        #expect(packed.dropped == hits.count - packed.passages.count)
    }

    @Test func thePerSourceCapCountsADiaryAsOneWork() {
        // A diary is one file per entry, so keyed by path every passage was
        // its own source and the cap never bound. Undated, it counts by title.
        let json = { (id: String, path: String) -> Hit in
            try! JSONDecoder().decode(
                Hit.self,
                from: Data(
                    """
                    {"kg_name": "pepys", "kg_kind": "KGKind.DIARY", "node_id": "\(id)",
                     "name": "chunk", "kind": "chunk", "score": 0.77, "summary": null,
                     "source_path": "\(path)", "content": "\(lorem)", "timestamp": null,
                     "genre": "diaries", "title": "The Diary of Samuel Pepys",
                     "author": "Samuel Pepys"}
                    """.utf8))
        }
        let hits = [
            json("p1", "entry_0828_chunk_0.md"),
            json("p2", "entry_2756_chunk_0.md"),
            json("p3", "entry_2371_chunk_5.md"),
        ]
        let budget = ContextBudgeter.Budget(maxPassages: 10, maxPassagesPerSource: 2)
        let packed = ContextBudgeter(budget: budget).pack(hits, question: "fire?")
        #expect(packed.passages.map(\.id) == ["p1", "p2"])
    }

    @Test func thePerSourceCapCountsEachDiaryDayAsASource() {
        let day = { (id: String, date: String) in
            hit(
                id: id, content: lorem, author: "Samuel Pepys",
                title: "The Diary of Samuel Pepys", timestamp: "\(date)T00:00")
        }
        let hits = [
            day("a1", "1666-09-02"), day("a2", "1666-09-02"), day("a3", "1666-09-02"),
            day("a4", "1666-09-02"), day("a5", "1666-09-02"),
            day("b1", "1666-09-04"), day("c1", "1667-06-14"),
        ]
        let budget = ContextBudgeter.Budget(maxPassages: 10, maxPassagesPerSource: 2)
        let packed = ContextBudgeter(budget: budget).pack(hits, question: "fire?")
        #expect(packed.passages.map(\.id) == ["a1", "a2", "a3", "a4", "b1", "c1"])
    }

    @Test func diaryPassagesAreSentInTheOrderTheyWereWritten() {
        let day = { (id: String, date: String) in
            hit(
                id: id, content: lorem, author: "Samuel Pepys",
                title: "The Diary of Samuel Pepys", timestamp: "\(date)T00:00")
        }
        let hits = [
            day("anniversary", "1663-05-29"), hit(id: "kant", content: lorem),
            day("coronation-2", "1661-04-23"), day("coronation-1", "1661-04-23"),
            day("eve", "1661-04-22"),
        ]
        let packed = ContextBudgeter(budget: .init(maxPassages: 10)).pack(hits, question: "coronation?")
        // The book keeps the second place; the diary's days run in order.
        #expect(packed.passages.map(\.id) == ["eve", "kant", "coronation-1", "coronation-2", "anniversary"])
    }

    @Test func thePerSourceCapKeepsTranslationsApart() {
        // Titles carry the translator, so this is not the case above.
        let hits = [
            hit(id: "l1", content: lorem, title: "The Divine Comedy (Longfellow)"),
            hit(id: "l2", content: lorem, title: "The Divine Comedy (Longfellow)"),
            hit(id: "c1", content: lorem, title: "The Divine Comedy (Cary)"),
            hit(id: "c2", content: lorem, title: "The Divine Comedy (Cary)"),
        ]
        let budget = ContextBudgeter.Budget(maxPassages: 10, maxPassagesPerSource: 2)
        let packed = ContextBudgeter(budget: budget).pack(hits, question: "hell?")
        #expect(packed.passages.count == 4)
    }

    @Test func thePerSourceCapStillLimitsWithinTheWindow() {
        // The cap's original job, unchanged: no source floods the prompt.
        let hits = (1...6).map { hit(id: "cary\($0)", content: lorem, title: "Inferno (Cary)") }
        let budget = ContextBudgeter.Budget(maxPassages: 10, maxPassagesPerSource: 2)
        let packed = ContextBudgeter(budget: budget).pack(hits, question: "hell?")
        #expect(packed.passages.count == 2)
    }

    @Test func skipsHitsWithNoText() {
        let hits = [
            hit(id: "empty", content: nil),
            hit(id: "blank", content: "   \n  "),
            hit(id: "real", content: lorem),
        ]
        let packed = ContextBudgeter().pack(hits, question: "duty?")

        #expect(packed.passages.map(\.id) == ["real"])
        // A hit with nothing to quote was never a candidate, so it is not
        // reported as dropped for want of budget.
        #expect(packed.dropped == 0)
    }

    @Test func fallsBackToSummaryWhenContentIsAbsent() {
        let packed = ContextBudgeter().pack(
            [hit(id: "s", content: nil, summary: lorem)], question: "duty?")

        #expect(packed.passages.count == 1)
        #expect(packed.passages[0].text.hasPrefix("conformity to universal law"))
    }

    @Test func keepsAShortPassageThatWasNeverTruncated() {
        // Below minCharactersPerPassage, but that is all the passage has —
        // dropping it would silently discard a real hit.
        let short = "But his wife looked back from behind him, and she became a pillar of salt."
        let packed = ContextBudgeter().pack([hit(id: "gen", content: short)], question: "salt?")

        #expect(packed.passages.count == 1)
        #expect(packed.passages[0].text == short)
    }

    @Test func trimsAtAWordBoundaryAndMarksTheCut() {
        let trimmed = ContextBudgeter.trim("the quick brown fox jumps", to: 12)

        #expect(trimmed == "the quick…")
        #expect(!trimmed.contains("brow"))
    }

    @Test func trimReturnsShortTextUnchanged() {
        #expect(ContextBudgeter.trim("  short  ", to: 100) == "short")
    }

    @Test func headerMatchesTheWorkerContextBlock() {
        let h = hit(id: "n", content: lorem)

        #expect(ContextBudgeter.header(for: h)
            == "philosophy · Immanuel Kant · Groundwork of the Metaphysics of Morals")
    }

    @Test func headerFallsBackToKgKindAndName() {
        // synthesize_rag: genre → kg_kind, title → name.
        let h = hit(
            id: "n", content: lorem, genre: nil, author: nil, title: nil,
            kgKind: "KGKind.diary", name: "September 2nd 1666")

        #expect(ContextBudgeter.header(for: h) == "KGKind.diary · September 2nd 1666")
    }

    @Test func headerEndsWithTheDateOfADatedPassage() {
        // The worker's `_passage_date`: "23 April 1661", whatever the locale.
        let pepys = hit(
            id: "n", content: lorem, genre: "diaries", author: "Samuel Pepys",
            title: "The Diary", timestamp: "1661-04-23T00:00")
        #expect(ContextBudgeter.header(for: pepys)
            == "diaries · Samuel Pepys · The Diary · 23 April 1661")

        // Not an ISO date: shown unchanged.
        for odd in ["circa 1661", "1661-13-01"] {
            let h = hit(
                id: "n", content: lorem, genre: "diaries", author: nil,
                title: "The Diary", timestamp: odd)
            #expect(ContextBudgeter.header(for: h) == "diaries · The Diary · \(odd)")
        }
    }

    @Test func packedPassagesCarryTheirDateIntoThePrompt() {
        let evelyn = hit(
            id: "n", content: "Was the coronation of his Majesty Charles II.",
            genre: "diaries", author: "John Evelyn", title: "The Diary",
            timestamp: "1661-04-23T00:00")
        let packed = ContextBudgeter(budget: .onDevice).pack(
            [evelyn], question: "When was the coronation?")
        let prompt = SynthesisPrompt.ragUserPrompt(
            question: "When was the coronation?", passages: packed.passages)
        #expect(prompt.contains("[diaries · John Evelyn · The Diary · 23 April 1661]"))
    }

    @Test func workerBudgetMatchesSynthMaxK() {
        // SYNTH_MAX_K = 12 in serve/handler.py.
        #expect(ContextBudgeter.Budget.worker.maxPassages == 12)
    }

    @Test func privateCloudBudgetMatchesItsOwnContextWindow() {
        // PrivateCloudComputeLanguageModel().contextSize is 32,768 — not the
        // worker's number by coincidence, but its own, so this is asserted
        // independently rather than as "== .worker".
        #expect(ContextBudgeter.Budget.privateCloudCompute.contextWindow == 32_768)
        #expect(ContextBudgeter.Budget.privateCloudCompute.maxPassages == 12)
        // Wider than on-device: the server model does not loop on repeated
        // sources, and two per work left 31K of the window empty.
        #expect(ContextBudgeter.Budget.privateCloudCompute.maxPassagesPerSource == 4)
        #expect(ContextBudgeter.Budget.onDevice.maxPassagesPerSource == 2)
    }
}

@Suite struct SynthesisPromptTests {

    @Test func userPromptShapeMatchesSynthesizeRag() {
        let passages = [
            ContextBudgeter.Passage(id: "a", header: "sacred-texts · Genesis", text: "…salt."),
            ContextBudgeter.Passage(id: "b", header: "diary · Pepys", text: "…fire."),
        ]
        let prompt = SynthesisPrompt.ragUserPrompt(question: "what burned?", passages: passages)

        #expect(prompt == """
            Source passages:
            [sacred-texts · Genesis]
            …salt.

            [diary · Pepys]
            …fire.

            Question: what burned?
            """)
    }

    @Test func instructionsForbidPriorKnowledge() {
        // The one line that makes an answer citable rather than plausible.
        #expect(SynthesisPrompt.ragInstructions.contains("ONLY the provided source passages"))
        #expect(SynthesisPrompt.ragInstructions.contains("Do NOT use any prior knowledge"))
        // The guide set keeps the same rule in its own words.
        #expect(SynthesisPrompt.guideInstructions.contains("Use ONLY the source passages"))
        #expect(SynthesisPrompt.guideInstructions.contains("Do NOT add anything from your own"))
        // And does not ask the model to be brief, which is what collapsed
        // answers to one sentence on the small models.
        #expect(!SynthesisPrompt.guideInstructions.lowercased().contains("concise"))
    }

    @Test func guideInstructionsAreOneParagraphFlowingText() {
        // The `\` continuations must join lines with exactly one space;
        // a missing one welds two words together and the model reads a typo.
        #expect(SynthesisPrompt.guideInstructions.contains("A reader has searched the library"))
        #expect(!SynthesisPrompt.guideInstructions.contains("  "))
    }

    @Test func guideInstructionsAskForAnAnswerNotARecital() {
        let text = SynthesisPrompt.guideInstructions
        #expect(text.contains("BEGIN with one or two sentences that answer the reader directly"))
        #expect(text.contains("Do NOT go through the passages one at a time"))
        #expect(text.contains("NEVER copy a label into your answer"))
        #expect(text.contains("Otherwise leave dates out"))
        #expect(text.contains("Do NOT begin a sentence with a date"))
    }
}

@Suite struct SynthesisFailureTests {

    @Test func guardrailRefusalsCanBeRetriedRemotely() {
        #expect(SynthesisFailure.guardrail.isRecoverableRemotely)
        #expect(SynthesisFailure.guardrailCutShort.isRecoverableRemotely)
        #expect(SynthesisFailure.contextOverflow.isRecoverableRemotely)
        // Nothing to answer from is not the backend's fault.
        #expect(!SynthesisFailure.noPassages.isRecoverableRemotely)
    }
}

@Suite struct OnDeviceBudgetTests {

    @Test func wideWindowLengthensPassagesNotCount() {
        let wide = ContextBudgeter.Budget.onDevice(contextWindow: 8192)
        #expect(wide.contextWindow == 8192)
        #expect(wide.maxCharactersPerPassage == 1000)
        #expect(wide.maxPassages == ContextBudgeter.Budget.onDevice.maxPassages)
        #expect(wide.maxPassagesPerSource == ContextBudgeter.Budget.onDevice.maxPassagesPerSource)
    }

    @Test func reportedWindowNeverShrinksTheDefault() {
        #expect(ContextBudgeter.Budget.onDevice(contextWindow: 4096) == .onDevice)
        #expect(ContextBudgeter.Budget.onDevice(contextWindow: 2048) == .onDevice)
    }
}

#if canImport(FoundationModels)
    /// Runs the real on-device model where it exists (a Mac with Apple
    /// Intelligence on); skips silently elsewhere, CI included.
    @Suite struct OnDeviceSynthesisLiveTests {

        @available(macOS 26.0, iOS 26.0, *)
        @Test func warmedSessionAnswersAndNamesItsWindow() async throws {
            let backend = OnDeviceSynthesis()
            guard case .available = backend.availability else { return }
            backend.prewarm()
            let passage = hit(
                id: "kant-1",
                content: "Act only according to that maxim whereby you can at the same time will that it should become a universal law.")
            var text = ""
            var model = ""
            for try await event in backend.synthesize(question: "What is the categorical imperative?", passages: [passage]) {
                if case .completed(let answer, let metrics) = event {
                    text = answer
                    model = metrics.model
                }
            }
            #expect(!text.isEmpty)
            #expect(model.contains("-token window"))
            #expect(model.contains("\(OnDeviceSynthesis.reportedContextWindow)"))
        }
    }
#endif
