import { test } from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const { bookShown, timelineStops, yearLabel } = require(`${process.env.FOREST_TEST_BUILD}/timeline.js`);

test("one stop per distinct year, earliest first, with running totals", () => {
  const stops = timelineStops([
    { year: 1859, genre: "science", chunks: 10 },
    { year: -750, genre: "classics", chunks: 5 },
    { year: 1859, genre: "fiction", chunks: 2 },
    { genre: "misc", chunks: 1 },
  ]);
  assert.deepEqual(stops, [
    { year: -750, added: 2, books: 2, groves: 2, chunks: 6 },
    { year: 1859, added: 2, books: 4, groves: 4, chunks: 18 },
  ]);
});

test("a tree stands once its year has come, and always with the timeline off or no year", () => {
  assert.equal(bookShown({ year: 1900 }, 1899), false);
  assert.equal(bookShown({ year: 1900 }, 1900), true);
  assert.equal(bookShown({ year: 1900 }, null), true);
  assert.equal(bookShown({}, -5000), true);
});

test("years read as BC, AD or plain", () => {
  assert.equal(yearLabel(-1000), "1000 BC");
  assert.equal(yearLabel(632), "AD 632");
  assert.equal(yearLabel(1859), "1859");
});

test("the real catalog dates every book and ends with the whole forest", () => {
  const { BOOKS } = require(`${process.env.FOREST_TEST_BUILD}/catalog.js`);
  const stops = timelineStops(BOOKS);
  assert.ok(BOOKS.every((b) => Number.isInteger(b.year)), "a book without a year");
  assert.equal(stops.at(-1).books, BOOKS.length);
  assert.ok(stops[0].year < 0, "the earliest work is BC");
});

test("an exhibit's year is a stop of its own, carrying the totals so far", () => {
  const stops = timelineStops(
    [{ year: 1850, genre: "a", chunks: 3 }, { year: 1900, genre: "b", chunks: 4 }],
    [{ year: 1900, label: "Rotor" }, { year: 1964, label: "Flame" }, { label: "Mast" }],
  );
  assert.deepEqual(stops, [
    { year: 1850, added: 1, books: 1, groves: 1, chunks: 3 },
    { year: 1900, added: 1, books: 2, groves: 2, chunks: 7, exhibits: ["Rotor"] },
    { year: 1964, added: 0, books: 2, groves: 2, chunks: 7, exhibits: ["Flame"] },
  ]);
});

test("the redwood grows from the books the timeline shows, and exhibits wait for their year", () => {
  globalThis.window ??= { localStorage: { getItem: () => null, setItem() {} } };
  const { getForest, corpusTreeAt } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const { sim, teleportSim, stepVehicle } = require(`${process.env.FOREST_TEST_BUILD}/sim.js`);
  const f = getForest();
  assert.equal(corpusTreeAt(f, null), f.corpusTree);
  const year = timelineStops(f.trees.map((t) => t.book))[5].year;
  const shown = f.trees.filter((t) => bookShown(t.book, year));
  const c = corpusTreeAt(f, year);
  assert.equal(c.limbs, shown.length);
  assert.ok(c.height < f.corpusTree.height);
  // Height follows the shown share of the corpus, so the first book is a sapling, not most of the tree.
  const share = shown.reduce((n, t) => n + t.book.chunks, 0) / f.corpusTree.totalChunks;
  assert.ok(Math.abs(c.height - f.corpusTree.height * Math.sqrt(share)) < 1e-9);
  const first = corpusTreeAt(f, timelineStops(f.trees.map((t) => t.book))[0].year);
  assert.ok(first.height < 0.2 * f.corpusTree.height, `first stop ${first.height.toFixed(1)} m`);
  const flame = f.exhibits.find((e) => e.id === "flame");
  assert.equal(flame.year, 1964);
  // Drive at the flame's plinth: in 1963 nothing is there; in 1964 it stops the cart.
  const reach = (y) => {
    teleportSim(flame.x + 6, flame.z, Math.PI / 2);
    let closest = Infinity;
    for (let i = 0; i < 90; i++) {
      stepVehicle(f, 1, 0, false, 1 / 30, { year: y });
      closest = Math.min(closest, Math.hypot(sim.x - flame.x, sim.z - flame.z));
    }
    return closest;
  };
  assert.ok(reach(1963) < flame.obstacle, "drives through before 1964");
  assert.ok(reach(1964) >= flame.obstacle + 1, "stopped by the plinth in 1964");
});

test("the timeline opens in clean view and closing it puts the view back", () => {
  globalThis.window ??= { localStorage: { getItem: () => null, setItem() {} } };
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const g = () => useGame.getState();
  for (const before of [false, true]) {
    useGame.setState({ cleanView: before, timelineYear: null });
    g().setTimeline(1600);
    assert.equal(g().cleanView, true);
    g().setTimeline(1700);
    assert.equal(g().cleanView, true);
    g().setTimeline(null);
    assert.equal(g().cleanView, before);
  }
});

test("the app's timeline fixture is what the game gives", () => {
  globalThis.window ??= { localStorage: { getItem: () => null, setItem() {} } };
  const { corpusTreeAt } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const { LIGHT_GOLD } = require(`${process.env.FOREST_TEST_BUILD}/corpusTree.js`);
  const path = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/forest_timeline.json", import.meta.url);
  const round = (v) => Math.round(v * 1e5) / 1e5 + 0;
  // Made-up books, so the corpus can change without it: two of a size, whose names decide, and one undated.
  const books = Array.from({ length: 24 }, (_, i) => ({
    slug: i === 5 ? "poems_2" : i === 6 ? "poems2" : `book_${i}`, genre: `grove-${i % 5}`, chunks: i === 6 ? 385 : 60 + i * 65,
    ...(i === 9 ? {} : { year: [-750, 180, 1600, 1813, 1813, 1859][i % 6] + Math.floor(i / 12) * 40 }),
    x: round(Math.cos(i * 2.4) * (60 + i * 9)), z: round(Math.sin(i * 2.4) * (60 + i * 9)), height: 8 + i, trunk: round(0.2 + i * 0.04),
  }));
  const exhibits = [{ label: "Rotor", year: 1931 }, { label: "Globe", year: 1600 }, { label: "Bench" }];
  const full = 63.4;
  const forest = {
    trees: books.map((b) => ({ book: b, x: b.x, z: b.z, height: b.height, trunkRadius: b.trunk, color: b.genre })),
    corpusTree: { height: full, totalChunks: books.reduce((n, b) => n + b.chunks, 0) },
  };
  const stops = timelineStops(books, exhibits);
  const pick = (n, every, of) => Array.from({ length: Math.ceil(n / every) }, (_, k) => of(k * every).map(round));
  const part = (a, i, n) => [...a.subarray(i * n, i * n + n)];
  const redwoods = [stops[0], stops[2], stops[4], stops.at(-1)].map(({ year }) => {
    const { height, bark: b, foliage: f, lights: l } = corpusTreeAt(forest, year);
    return {
      year, height: round(height), vertices: b.count, triangles: b.index.length / 3, sprays: f.count,
      bark: pick(b.count, 37, (i) => [...part(b.pos, i, 3), ...part(b.normal, i, 3), ...part(b.uv, i, 2)]),
      cards: pick(f.count, 11, (i) => [...part(f.pos, i, 3), ...part(f.scale, i, 3), ...part(f.quat, i, 4), f.shade[i]]),
      // Where each holiday light hangs, and 1 for a gold one.
      lights: l.map((b) => [b.x, b.y, b.z, b.color === LIGHT_GOLD ? 1 : 0].map(round)),
    };
  });
  const now = { full, books, exhibits, stops, redwoods };
  if (process.env.UPDATE_FIXTURE) writeFileSync(path, JSON.stringify(now) + "\n");
  else assert.deepEqual(now, existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null);
});
