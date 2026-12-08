import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);

const { DIGITS, digitLight, dropGaze, dropped, dropTime, shownYear, signYear } = require(`${process.env.FOREST_TEST_BUILD}/newYearDrop.js`);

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
