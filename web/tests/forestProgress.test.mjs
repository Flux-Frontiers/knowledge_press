// The Mac app's native forest keeps the same progress by the same rules (ForestProgress.swift).
// This replays the app's fixture through the game; the app's tests replay it in Swift.
// After a rule changes here: UPDATE_FIXTURE=1 npm test, then change the Swift to match.
import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { readFileSync, writeFileSync } from "node:fs";
const require = createRequire(import.meta.url);

const path = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/forest_progress.json", import.meta.url);
const KEPT = ["version", "library", "grovesVisited", "plaques", "quests", "moots", "ring", "nightBooks", "deliveries", "groveVisits", "reads"];

/** A fresh store over a save, and the progress in what it last wrote. */
function open(text) {
  let save = text;
  globalThis.window = { localStorage: { getItem: () => save, setItem: (_, v) => { save = v; }, removeItem: () => {} } };
  const build = `${process.env.FOREST_TEST_BUILD}/store.js`;
  delete require.cache[require.resolve(build)];
  const { useGame } = require(build);
  return { useGame, saved: () => { const s = JSON.parse(save); return Object.fromEntries(KEPT.map((k) => [k, s[k]])); } };
}

const steps = {
  empty: (st) => st().emptyPress(),
  press: (st, s, set) => { set({ timeOfDay: s.night ? "night" : "day" }); st().collect(s.slug, s.slug); },
  read: (st, s, set) => { set({ timeOfDay: s.night ? "night" : "day" }); st().openReader(s.slug); st().openReader(null); },
  deliver: (st, s) => st().catchDelivery(s.slug),
  plaque: (st, s) => st().markPlaque(s.exhibit),
  moot: (st, s) => st().playMoot(s.id),
  enter: (st, s) => st().markGrove(s.grove),
  setOff: (st) => st().startRide(),
  stop: (st, s) => st().markRingStop(s.grove),
  home: (st, s, set) => { set({ season: s.season }); st().finishRing(s.groves); },
};

test("the app's progress fixture is what the game does", () => {
  const fixture = JSON.parse(readFileSync(path, "utf8"));
  const loads = fixture.loads.map(({ save }) => {
    const { useGame, saved } = open(JSON.stringify(save));
    useGame.getState().setPreferences({}); // writes the cleaned save
    return { save, want: saved() };
  });
  const { useGame, saved } = open(null);
  const play = fixture.play.map(({ step }) => {
    steps[step.do](useGame.getState, step, useGame.setState);
    return { step, want: saved() };
  });
  if (process.env.UPDATE_FIXTURE) writeFileSync(path, JSON.stringify({ loads, play }, null, 1) + "\n");
  else assert.deepEqual({ loads, play }, fixture);
});

test("a grove's edge is 6 m inside its chunk's, as ForestTrees.swift takes it", () => {
  const { buildForest } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const forest = buildForest(1);
  forest.groves.forEach((g, i) => {
    assert.equal(forest.chunks[i].genre, g.genre);
    assert.ok(Math.abs(forest.chunks[i].radius - g.radius - 6) < 1e-9);
  });
});
