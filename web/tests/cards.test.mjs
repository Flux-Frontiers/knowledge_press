import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);

test("a book card pops up only when the cart slows within reading range", () => {
  globalThis.window ??= { localStorage: { getItem: () => null, setItem: () => {} } };
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  // Driving past a roadside tree at speed: no card.
  st().setNearby("hamlet", 3, 4.5);
  assert.equal(st().cardSlug, null);
  // Slowing beside it: card.
  st().setNearby("hamlet", 3, 0.5);
  assert.equal(st().cardSlug, "hamlet");
  // Pulling away keeps it while in range, drops it once out of range.
  st().setNearby("hamlet", 5, 4);
  assert.equal(st().cardSlug, "hamlet");
  st().setNearby("hamlet", 7, 4);
  assert.equal(st().cardSlug, null);
  // A new nearest tree reached at speed replaces nothing.
  st().setNearby("hamlet", 3, 0);
  st().setNearby("macbeth", 3, 4);
  assert.equal(st().cardSlug, null);
});

test("a picked tree stays pinned until dismissed", () => {
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().setNearby("hamlet", 3, 0);
  st().pinTree("lear");
  st().dismissNearby();
  assert.equal(st().pinnedSlug, null);
  assert.equal(st().nearbyDismissed, null, "the first dismiss only clears the pin");
  st().dismissNearby();
  assert.equal(st().nearbyDismissed, "hamlet");
});

test("pulling up at another tree, away from the pinned one, unpins it", () => {
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().setNearby(null, 16, 0);
  // Parked at Hamlet, click Lear across the grove: Lear stays pinned.
  st().setNearby("hamlet", 3, 0, 40);
  st().pinTree("lear");
  st().setNearby("hamlet", 3, 0, 40);
  assert.equal(st().pinnedSlug, "lear");
  // Driving off past trees at speed keeps the pin.
  st().setNearby("macbeth", 3, 4, 30);
  assert.equal(st().pinnedSlug, "lear");
  // Slowing at Macbeth, still far from Lear: Macbeth's card takes over.
  st().setNearby("macbeth", 3, 0.5, 30);
  assert.equal(st().cardSlug, "macbeth");
  assert.equal(st().pinnedSlug, null);
});

test("a jump that lands nearer a neighbor keeps the pinned tree", () => {
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().setNearby(null, 16, 0);
  st().pinTree("lear");
  st().setNearby("othello", 4, 0, 5.5);
  assert.equal(st().pinnedSlug, "lear");
  // Arriving at the pinned tree itself keeps it too.
  st().setNearby("lear", 4, 0, 4);
  assert.equal(st().pinnedSlug, "lear");
});

test("pickTree returns the first tree along the ray", () => {
  const { pickTree } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const tree = (slug, x, z) => ({ book: { slug }, x, z, height: 10, trunkRadius: 0.3 });
  const forest = { trees: [tree("far", 0, -30), tree("near", 0, -15), tree("aside", 12, -15)] };
  const eye = { x: 0, y: 1.6, z: 0 };
  assert.equal(pickTree(forest, eye, { x: 0, y: 0, z: -1 }, 200).book.slug, "near");
  assert.equal(pickTree(forest, eye, { x: 0, y: 0, z: -1 }, 10), null, "past maxDist");
  assert.equal(pickTree(forest, eye, { x: 0, y: 1, z: 0 }, 200), null, "straight up");
  assert.equal(pickTree(forest, eye, { x: 12, y: 0, z: -15 }, 200).book.slug, "aside");
  // Standing under a crown doesn't make every click hit it.
  const under = { x: 1.5, y: 1.6, z: -15 };
  assert.equal(pickTree(forest, under, { x: -1.5, y: 0, z: -15 }, 200).book.slug, "far");
});

test("the minimap is on until turned off, and stays off in the save", () => {
  const { readPreferences } = require(`${process.env.FOREST_TEST_BUILD}/preferences.js`);
  assert.equal(readPreferences().minimap, true);
  assert.equal(readPreferences({ silent: true }).minimap, true, "a save from before the setting");
  assert.equal(readPreferences({ minimap: false }).minimap, false);
});

test("fog level reads back from saved preferences", () => {
  const { readPreferences, FOG_SCALE } = require(`${process.env.FOREST_TEST_BUILD}/preferences.js`);
  assert.equal(readPreferences({}).fog, "normal");
  assert.equal(readPreferences({ fog: "heavy" }).fog, "heavy");
  assert.equal(readPreferences({ fog: "soup" }).fog, "normal");
  assert.ok(FOG_SCALE.clear < FOG_SCALE.normal && FOG_SCALE.normal < FOG_SCALE.heavy);
});

test("reading a book twice says it is already in the press", () => {
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().collect("othello", "Othello");
  assert.equal(st().toast, "Pressed · Othello");
  assert.ok(st().library.includes("othello"));
  st().collect("othello", "Othello");
  assert.equal(st().toast, "Already in your press · Othello");
  assert.equal(st().library.filter((s) => s === "othello").length, 1);
});

test("opening a book closes the side panels; closing it leaves them shut", () => {
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().toggleLibrary();
  assert.equal(st().libraryOpen, true);
  st().openReader("hamlet");
  assert.equal(st().readingSlug, "hamlet");
  assert.equal(st().libraryOpen, false);
  st().openReader(null);
  assert.equal(st().readingSlug, null);
  assert.equal(st().libraryOpen, false);
});

test("god's eye opens with the book card closed, and a later tap still opens one", () => {
  globalThis.window ??= { localStorage: { getItem: () => null, setItem: () => {} } };
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().setPreferences({ camera: "follow" });
  st().setNearby("hamlet", 3, 0);
  st().pinTree("macbeth");
  assert.equal(st().cardSlug, "hamlet");
  st().setPreferences({ camera: "god" });
  assert.equal(st().pinnedSlug, null);
  assert.equal(st().cardSlug, null);
  assert.equal(st().nearbyDismissed, "hamlet");
  // A tree tapped from above is pinned as before.
  st().pinTree("lear");
  assert.equal(st().pinnedSlug, "lear");
  // Staying in god's eye does not clear it again.
  st().setPreferences({ camera: "god" });
  assert.equal(st().pinnedSlug, "lear");
  st().setPreferences({ camera: "follow" });
});

test("fly there closes the card for the flight and opens it on landing", () => {
  globalThis.window ??= { localStorage: { getItem: () => null, setItem: () => {} } };
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().setPreferences({ camera: "god" });
  st().pinTree("lear");
  st().flyTo({ x: 10, z: 10, yaw: 0 }, "King Lear", "lear");
  assert.equal(st().pinnedSlug, null);
  assert.equal(st().flight?.reopen, "lear");
  st().endFlight();
  assert.equal(st().flight, null);
  assert.equal(st().pinnedSlug, "lear");
  assert.notEqual(st().preferences.camera, "god");
  st().pinTree(null);
});

test("fly there lands behind the cart, whatever ground view was last used", () => {
  globalThis.window ??= { localStorage: { getItem: () => null, setItem: () => {} } };
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().setPreferences({ camera: "cart" });
  st().setPreferences({ camera: "god" });
  st().flyTo({ x: 10, z: 10, yaw: 0 }, "King Lear", "lear");
  assert.equal(st().flight?.to, "follow");
  st().endFlight();
  assert.equal(st().preferences.camera, "follow");
  st().pinTree(null);
});

test("R opens the card's tree, else the nearest in reach, never mid-dive", () => {
  globalThis.window ??= { localStorage: { getItem: () => null, setItem: () => {} } };
  const { readerTarget } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const base = { flight: null, pinnedSlug: null, cardSlug: null, nearbyDismissed: null, nearbySlug: null, nearbyDist: Infinity, preferences: { silent: false } };
  assert.equal(readerTarget(base), null);
  assert.equal(readerTarget({ ...base, nearbySlug: "lear", nearbyDist: 3 }), "lear");
  assert.equal(readerTarget({ ...base, nearbySlug: "lear", nearbyDist: 20 }), null);
  assert.equal(readerTarget({ ...base, cardSlug: "hamlet", nearbySlug: "lear", nearbyDist: 3 }), "hamlet");
  // A pinned card wins, silent mode or not.
  assert.equal(readerTarget({ ...base, pinnedSlug: "moby_dick", cardSlug: "hamlet", preferences: { silent: true } }), "moby_dick");
  // A dismissed or silenced card falls back to the nearest tree.
  assert.equal(readerTarget({ ...base, cardSlug: "hamlet", nearbyDismissed: "hamlet", nearbySlug: "lear", nearbyDist: 3 }), "lear");
  assert.equal(readerTarget({ ...base, cardSlug: "hamlet", preferences: { silent: true } }), null);
  assert.equal(readerTarget({ ...base, flight: { to: "follow", reopen: null }, pinnedSlug: "moby_dick" }), null);
});
