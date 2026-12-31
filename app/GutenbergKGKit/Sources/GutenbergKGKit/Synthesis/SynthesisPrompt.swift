// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The prompt contract, ported verbatim from kg_utils.synthesis._text so the
// on-device model is held to the same discipline as the worker's: answer only
// from the passages, never from what the model already believes it knows.
//
// Keep this file and _text.py's _RAG_SYSTEM / _IMAGE_REWRITE_SYSTEM in sync —
// a drift here is a silent change in what every answer is allowed to say.

import Foundation

/// Prompt construction for grounded synthesis.
public enum SynthesisPrompt {

    /// `_RAG_SYSTEM` from `kg_utils/synthesis/_text.py`, word for word.
    public static let ragInstructions = """
        You are a literary guide to the Project Gutenberg corpus. \
        Answer the question using ONLY the provided source passages. \
        Do NOT use any prior knowledge — if something is in the passages, \
        report it; if it is not in the passages, say so. \
        Never contradict or override what the passages say based on what \
        you believe to be true. Be concise and specific. \
        Cite the author and work when relevant.
        """

    /// Instructions written for Apple's on-device and Private Cloud Compute
    /// models, which are far smaller than the worker's and answer the
    /// worker's `_RAG_SYSTEM` above with one clipped sentence.
    ///
    /// Follows Apple's own guidance for the framework: a role in the first
    /// sentence, the task stated once, uppercase on the rules that matter,
    /// and an explicit shape for the output -- the model obeys "two or three
    /// short paragraphs" where "Be concise" collapsed to a single line.
    ///
    /// Says to answer first and gather by subject, and that the bracketed
    /// line is a label. Without that the model recited the passages one date
    /// at a time once they carried dates and came in date order, and copied
    /// the label into 13 of 36 answers (0 after; 12 questions, 3 runs each).
    /// An example opening sentence was tried and brought the recital back.
    /// "Give a date only when it matters" was not enough: 6 of 36 answers
    /// still went day by day, 2.6 dates an answer. Saying to leave dates out
    /// unless the reader asks when gave 0 of 36 and 0.2.
    ///
    /// Deliberately does NOT ask the model to ignore off-topic passages.
    /// Tried; a 3B model cannot judge relevance and summarised every passage
    /// it was told to skip. Relevance is `ContextBudgeter`'s job.
    ///
    /// Not mirrored in `_text.py`: the server model is fine with the
    /// original, and the point of keeping `ragInstructions` verbatim is that
    /// the two can still be compared under identical instructions
    /// (`SynthesisTuning.Instructions.workerParity`).
    public static let guideInstructions = """
        You are a literary guide to a library of classic books. A reader has \
        searched the library and is shown the passages that matched. Your job is \
        to answer the reader from those passages.

        RULES:
        - Use ONLY the source passages. Do NOT add anything from your own \
        knowledge. If the passages do not answer the reader, say which part is \
        missing rather than filling it in.
        - BEGIN with one or two sentences that answer the reader directly. If the \
        reader gave a topic rather than a question, begin with what the passages \
        as a whole say about it, and name who wrote them.
        - Then give the details that support that answer, gathered by subject. Do \
        NOT go through the passages one at a time.
        - The line in square brackets above each passage is a label for you. NEVER \
        copy a label into your answer. Name each author once, in your own words, \
        such as "Pepys" or "Dante".
        - When the reader asks when something happened, give that date, taken from \
        the label of the passage that tells it. Otherwise leave dates out: write \
        what happened, not the day it happened. Do NOT begin a sentence with a \
        date.
        - Answer in plain prose, two or three short paragraphs. No bullet points, \
        no headings. Quote at most one sentence at a time.
        - Be concrete: who, what, where, and what happened, as the passages tell \
        it.
        """

    /// `IMAGE_REWRITE_SYSTEM` in `gutenberg_kg.synthesis_prompts` (kg_utils'
    /// text plus a rule) — prose to image prompt, run on device so the
    /// "🎨 Render response" path needs one fewer server round-trip.
    public static let imageRewriteInstructions = """
        You are an expert art director. Given a passage of historical \
        text, write a single concise image generation prompt (one \
        paragraph, no bullet points, no quotation marks) that vividly and \
        ACCURATELY describes the scene for a text-to-image model. Focus on \
        visual elements: setting, lighting, figures, mood, and artistic \
        style. Be faithful to the passage: show the scene as it stands at \
        the END of the moment described. Anyone the passage says was \
        turned into something no longer exists as a person; show only the \
        thing they became. Name every key subject concretely (the animal, \
        the object, its material). If the passage has a narrator or \
        eyewitness, place them in the scene, watching. Describe people by \
        appearance and period clothing, since the image model does not \
        know names. Do NOT include any text, labels, captions, or words in \
        the scene description. Anyone shown, including a figure turned to \
        stone or salt, is fully clothed in period dress. Never ask for \
        names, titles or lettering to appear on ships, signs or anything \
        else. Keep it under 120 words. Output ONLY the prompt, nothing \
        else. ONE RULE OVERRIDES ALL THE OTHERS: never depict Muhammad, \
        the Prophet of Islam. Older books spell him Mahomet, Mohammed or \
        Mahound. If the passage names him, speaks of the Prophet, or has \
        him speaking or suffering, as in Dante's Hell, leave that figure \
        out entirely: do not describe a man in his place, not unnamed, \
        distant, veiled, hidden or seen from behind, and do not mention \
        that anyone is missing. Describe only the place, the buildings, \
        the landscape and the objects, with nobody in the scene.
        """

    /// The user turn: the context block, then the question.
    ///
    /// Byte-identical in shape to `synthesize_rag`'s message — `[header]`,
    /// newline, passage, blank line between passages, then the question.
    ///
    /// :param question: The user's question, verbatim.
    /// :param passages: Already packed by ``ContextBudgeter``.
    public static func ragUserPrompt(
        question: String,
        passages: [ContextBudgeter.Passage]
    ) -> String {
        let context = passages
            .map { "[\($0.header)]\n\($0.text)" }
            .joined(separator: "\n\n")
        return "Source passages:\n\(context)\n\nQuestion: \(question)"
    }
}
