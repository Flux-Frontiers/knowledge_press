// The voice each of the library's authors is read in, over the voices real devices have.
// AuthorVoiceTests.swift checks the app's rule over the same authors, from the fixture here.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const { BOOKS } = require(`${process.env.FOREST_TEST_BUILD}/catalog.js`);
const { readingVoice, voicePair } = require(`${process.env.FOREST_TEST_BUILD}/speech.js`);

const voice = (name, lang, localService = true) => ({ name, lang, default: name.startsWith("Samantha"), localService });
/** Safari's whole English list, on a Mac, an iPhone and an iPad. */
const SAFARI = [voice("Daniel", "en-GB"), voice("Karen", "en-AU"), voice("Moira", "en-IE"), voice("Rishi", "en-IN"),
  voice("Samantha", "en-US"), voice("Tessa", "en-ZA")];
/** Chrome on a Mac: Safari's, its own network voices, and downloads it lists installed or not. */
const CHROME = [...SAFARI, voice("Google US English", "en-US", false), voice("Google UK English Female", "en-GB", false),
  voice("Google UK English Male", "en-GB", false), voice("Tom", "en-US"), voice("Evan", "en-US"), voice("Kate", "en-GB")];

const authors = [...new Map(BOOKS.map((b) => [b.author, { author: b.author, gender: b.voice?.gender ?? null, accent: b.voice?.accent ?? null }])).values()]
  .sort((a, b) => (a.author < b.author ? -1 : 1));
const of = (author) => {
  const found = authors.find((a) => a.author === author);
  assert.ok(found, `${author} is not in the catalog`);
  return found;
};

test("well-known authors have the right gender and accent on file", () => {
  for (const [gender, accent, names] of [
    ["male", "en-US", ["Mark Twain", "Herman Melville", "Edgar Allan Poe", "Walt Whitman", "Henry David Thoreau"]],
    ["female", "en-US", ["Willa Cather", "Edith Wharton", "Kate Chopin"]],
    ["male", "en-GB", ["Charles Dickens", "William Shakespeare", "Samuel Pepys", "Charles Darwin"]],
    ["female", "en-GB", ["Jane Austen", "George Eliot", "Mary Wollstonecraft Shelley"]],
    ["male", null, ["Homer", "Plato", "Marcus Aurelius", "Dante Alighieri", "Leo Tolstoy"]],
  ]) for (const name of names) assert.deepEqual(of(name), { author: name, gender, accent });
});

test("a browser reads well-known authors in these voices", () => {
  for (const [author, name] of [["Mark Twain", "Samantha"], ["Willa Cather", "Samantha"], ["Charles Dickens", "Daniel"],
    ["Jane Austen", "Moira"], ["Homer", "Daniel"], ["Leo Tolstoy", "Daniel"]]) {
    assert.equal(readingVoice(SAFARI, "", of(author)).name, name, `Safari, ${author}`);
    assert.equal(readingVoice(CHROME, "", of(author)).name, name, `Chrome, ${author}`);
  }
});

test("no American is read by a British voice, and no Briton or translated author by an American one", () => {
  for (const voices of [SAFARI, CHROME]) for (const a of authors.filter((a) => a.gender)) {
    const { lang, name } = readingVoice(voices, "", a);
    assert.equal(lang === "en-US", a.accent === "en-US", `${a.author} is read by ${name}, ${lang}`);
    assert.notEqual(name, "Rishi");
  }
});

test("translated authors are British in a moot too", () => {
  assert.deepEqual(voicePair(SAFARI, ["", ""], [of("Homer"), of("Plato")]).map((v) => v.lang), ["en-GB", "en-GB"]);
});

test("the app's fixture holds the catalog's authors", () => {
  const url = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/author_voices.json", import.meta.url);
  if (process.env.UPDATE_FIXTURE) writeFileSync(url, JSON.stringify(authors) + "\n");
  assert.deepEqual(JSON.parse(readFileSync(url, "utf8")), authors);
});
