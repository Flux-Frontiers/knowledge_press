// The Mac app's native forest has the same quests and achievements (ForestAwards.swift).
// This works the app's fixture out with the game; the app's tests do it in Swift.
// After a change here: UPDATE_FIXTURE=1 npm test, then change the Swift to match.
import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { readFileSync, writeFileSync } from "node:fs";
const require = createRequire(import.meta.url);

const path = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/forest_awards.json", import.meta.url);

test("the app's awards fixture is what the game gives", () => {
  globalThis.window = { localStorage: { getItem: () => null, setItem: () => {} } };
  const { QUESTS, freshlyDone } = require(`${process.env.FOREST_TEST_BUILD}/quests.js`);
  const { tracks } = require(`${process.env.FOREST_TEST_BUILD}/achievements.js`);
  const { BOOKS } = require(`${process.env.FOREST_TEST_BUILD}/catalog.js`);
  const fixture = JSON.parse(readFileSync(path, "utf8"));
  const done = (library, season, grovesVisited = []) => freshlyDone(new Set(), { library, season, grovesVisited }).map((q) => q.id);

  // A book of every genre, and every book a quest asks for by name, author or subject.
  const genres = new Set();
  const named = new Set(["macbeth", "romeo_and_juliet", "a_princess_of_mars", "the_gods_of_mars", "the_warlord_of_mars",
    "the_federalist_papers", "common_sense", "second_treatise_of_government"]);
  const picked = BOOKS.filter((b) => {
    const first = !genres.has(b.genre);
    genres.add(b.genre);
    return first || named.has(b.slug) || done([b.slug], "summer").length || /Lovecraft|Verne/.test(b.author);
  });
  const now = {
    quests: QUESTS.map(({ id, title, hint }) => ({ id, title, hint })),
    books: picked.map(({ slug, title, author, genre, tags }) => ({ slug, title, author, genre, tags, done: done([slug], "winter") })),
    cases: fixture.cases.map(({ progress, season, species, totals }) => ({
      progress, season, species, totals,
      quests: done(progress.library, season, progress.grovesVisited),
      tracks: tracks({ ...progress, speciesPressed: species }, totals),
    })),
  };
  if (process.env.UPDATE_FIXTURE) writeFileSync(path, JSON.stringify(now, null, 1) + "\n");
  else assert.deepEqual(now, fixture);
});
