import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);

const { bulbLight, christmas, DIGITS, digitLight, dropGaze, dropped, dropTime, LIGHTING, lightingBulb, lightingGaze, lightingStar, lightingTime, lightsUp, shownYear, signYear, treeLights } = require(`${process.env.FOREST_TEST_BUILD}/newYearDrop.js`);

test("every digit's strokes run at 0, 45 and 90 degrees, on the grid", () => {
  assert.equal(DIGITS.length, 10);
  for (const line of DIGITS.flat()) {
    line.forEach(([x, y], i) => {
      assert.ok(x >= 0 && x <= 4 && y >= 0 && y <= 6);
      if (!i) return;
      const dx = Math.abs(x - line[i - 1][0]), dy = Math.abs(y - line[i - 1][1]);
      assert.ok(dx + dy > 0 && (dx === 0 || dy === 0 || dx === dy));
    });
  }
});

test("the sign is up from 6 PM on New Year's Eve through New Year's Day, with the new year on it", () => {
  const years = [[2026, 11, 31, 17], [2026, 11, 31, 18], [2027, 0, 1, 0], [2027, 0, 1, 23], [2027, 0, 2, 0]].map((t) => signYear(new Date(...t)));
  assert.deepEqual(years, [null, 2027, 2027, 2027, null]);
  // A full show tried on another day puts up the next year; midnight's own leaves nothing up on January 2.
  assert.deepEqual([shownYear(new Date(2026, 5, 1), true), shownYear(new Date(2027, 0, 1, 12), false), shownYear(new Date(2027, 0, 2), false)], [2027, 2027, null]);
});

test("the sunburst comes down a notch a second and the year lights at midnight", () => {
  assert.deepEqual([0, 1, 5, 10, 60].map(dropped), [0, 0.1, 0.5, 1, 1]);
  assert.equal(dropped(4.8), 0.5);
  assert.deepEqual([digitLight(10, 0), digitLight(10.2, 0), digitLight(10.2, 3), digitLight(11, 3)], [0, 1, 0, 1]);
  // With no show played it waits for one until 2 AM, then is simply lit.
  assert.deepEqual([[2026, 11, 31, 20], [2027, 0, 1, 1], [2027, 0, 1, 2]].map((t) => dropTime(new Date(...t), null)), [0, 0, Infinity]);
  assert.equal(dropTime(new Date(2027, 0, 1, 0), 4), 4);
});

test("the view follows the sunburst down, then goes up to the top for the great shell", () => {
  assert.deepEqual([0, 10, 11, 13, 16].map((t) => dropGaze(50, 10, t)), [50, 10, 10, 50, null]);
});

test("the redwood's lights are up December 25 through January 2, some for every book, and come back from the lowest after the drop", () => {
  const days = [[2026, 11, 24, 23], [2026, 11, 25, 0], [2026, 11, 31, 12], [2027, 0, 2, 23], [2027, 0, 3, 0]].map((t) => lightsUp(new Date(...t)));
  assert.deepEqual(days, [false, true, true, true, false]);
  const { getForest } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const { corpusTree, trees } = getForest();
  assert.ok(corpusTree.lights.length >= 2 * trees.length && corpusTree.lights.length < 4000, `${corpusTree.lights.length}`);
  assert.ok(corpusTree.lights.every((l) => l.y > 0 && l.y < corpusTree.height));
  assert.deepEqual([bulbLight(0, 0), bulbLight(0, 1), bulbLight(60, 1)], [1, 1, 1]);
  assert.ok(bulbLight(5, 0) < 0.2 && bulbLight(12, 0) === 1 && bulbLight(12, 1) < 0.2 && bulbLight(13.01, 1) === 1);
});

test("on December 25 the redwood is dark until it is lit, from the lowest light to the sunburst", () => {
  assert.deepEqual([[2026, 11, 25, 20], [2026, 11, 26, 0], [2027, 0, 1, 0]].map((t) => lightingTime(new Date(...t), null)), [0, Infinity, Infinity]);
  assert.equal(lightingTime(new Date(2026, 11, 25, 20), 4), 4);
  assert.deepEqual([lightingBulb(0, 0), lightingBulb(3, 0), lightingBulb(3, 1), lightingBulb(LIGHTING.to + 0.01, 1), lightingBulb(Infinity, 1)], [0, 1, 0, 1, 1]);
  assert.deepEqual([0, LIGHTING.to, 11, Infinity].map(lightingStar), [0, 0, 1, 1]);
  assert.deepEqual([0, LIGHTING.to, 13, 15].map((t) => lightingGaze(20, 60, t)), [20, 60, 60, null]);
});

test("at Christmas, December 25 through 30, every book's tree is lit", () => {
  assert.deepEqual([[2026, 11, 24, 23], [2026, 11, 25, 0], [2026, 11, 30, 23], [2026, 11, 31, 0], [2027, 0, 1, 0]].map((t) => christmas(new Date(...t))), [false, true, true, false, false]);
  const { getForest } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const { trees } = getForest();
  const lights = trees.map((t) => treeLights(t));
  assert.ok(lights.every((l, i) => l.length > 0 && new Set(l).size === l.length && l.every((k) => k >= trees[i].leafStart && k < trees[i].leafStart + trees[i].leafCount)));
  const all = lights.flat().length;
  assert.ok(all > 5000 && all < 30000, `${all}`);
});
