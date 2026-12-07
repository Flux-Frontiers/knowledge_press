import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const DEG = Math.PI / 180;
const NYC = { lat: 40.71, lon: -74.01 };

test("a preset starts at its moment and runs on at real speed; a pinned one holds", () => {
  globalThis.window = { localStorage: { getItem: () => null, setItem: () => {} } };
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const g = () => useGame.getState();
  g().setPlace(NYC);
  g().setTimeMode("dusk");
  const from = g().timeFrom;
  assert.ok(from, "dusk runs");
  assert.ok(Math.abs(g().sky.time - from.at) < 1000);
  // Half an hour on, as if picked thirty minutes ago.
  useGame.setState({ timeFrom: { at: from.at, since: from.since - 30 * 60000 } });
  g().tickSky();
  assert.ok(Math.abs(g().sky.time - (from.at + 30 * 60000)) < 1000, "the clock ran on");
  g().setTimeMode("night", true);
  assert.equal(g().timeFrom, null);
  const pinned = g().sky.time;
  g().tickSky();
  assert.equal(g().sky.time, pinned, "a pinned preset holds");
  g().setTimeMode("live");
  assert.equal(g().timeFrom, null);
  // The menu's cycle runs too.
  g().toggleTimeOfDay();
  assert.equal(g().timeMode, "dawn");
  assert.ok(g().timeFrom);
});

test("the evening sky is the sun going down, not coming up", () => {
  const { effectiveTime, skyState } = require(`${process.env.FOREST_TEST_BUILD}/sky.js`);
  const now = new Date("2026-09-25T15:00:00Z");
  const dusk = skyState(effectiveTime("dusk", now, NYC), NYC);
  const dawn = skyState(effectiveTime("dawn", now, NYC), NYC);
  const noon = skyState(effectiveTime("day", now, NYC), NYC);
  assert.ok(dusk.evening > 0.9, `dusk evening ${dusk.evening}`);
  assert.equal(dusk.morning, 0);
  assert.equal(dawn.evening, 0);
  assert.equal(noon.evening, 0);
});

test("dawn, day and dusk are the place's, whatever the device's time zone", () => {
  const { effectiveTime, skyState } = require(`${process.env.FOREST_TEST_BUILD}/sky.js`);
  const zone = process.env.TZ;
  try {
    // New York's July sunset is after midnight UTC, and its sunrise before midnight in Auckland.
    for (const tz of ["UTC", "America/New_York", "Asia/Tokyo", "Pacific/Auckland", "Pacific/Honolulu"]) {
      process.env.TZ = tz;
      const now = new Date(2026, 6, 15, 12);
      const dawn = skyState(effectiveTime("dawn", now, NYC), NYC);
      const noon = skyState(effectiveTime("day", now, NYC), NYC);
      const dusk = skyState(effectiveTime("dusk", now, NYC), NYC);
      assert.ok(dawn.morning > 0.9 && dawn.evening === 0, `${tz}: dawn morning ${dawn.morning}`);
      assert.ok(dusk.evening > 0.9 && dusk.morning === 0, `${tz}: dusk evening ${dusk.evening}`);
      assert.ok(noon.daylight === 1 && noon.time > dawn.time && noon.time < dusk.time, `${tz}: noon between them`);
      assert.ok(dusk.time - dawn.time < 24 * 3600000, `${tz}: one day`);
    }
  } finally {
    if (zone === undefined) delete process.env.TZ; else process.env.TZ = zone;
  }
});

test("the lamps are on at dusk and off at dawn", () => {
  const { effectiveTime, lamps, skyState } = require(`${process.env.FOREST_TEST_BUILD}/sky.js`);
  const now = new Date("2026-12-07T15:00:00Z");
  const at = (mode) => lamps(skyState(effectiveTime(mode, now, NYC), NYC));
  assert.deepEqual(at("dusk"), { up: 1, lit: true });
  for (const mode of ["dawn", "day"]) assert.deepEqual(at(mode), { up: 0, lit: false }, mode);
  assert.ok(at("twilight").up > 0.9 && at("night").up === 1);
});

test("dusk sounds like dusk: insects starting, birds settling", () => {
  const { effectiveTime, skyState } = require(`${process.env.FOREST_TEST_BUILD}/sky.js`);
  delete globalThis.window; // The store test's stand-in has no events for the audio unlock.
  const { ambienceMix } = require(`${process.env.FOREST_TEST_BUILD}/ambience.js`);
  const now = new Date("2026-07-15T15:00:00Z");
  const dusk = skyState(effectiveTime("dusk", now, NYC), NYC);
  const atDusk = ambienceMix(dusk.daylight, dusk.morning, "summer", true, 19, dusk.evening);
  const afternoon = ambienceMix(1, 0, "summer", true, 17, 0);
  assert.ok(atDusk.crickets >= 0.5, `crickets ${atDusk.crickets}`);
  assert.ok(atDusk.frogs >= 0.5, `frogs ${atDusk.frogs}`);
  assert.ok(atDusk.birds < 0.4 * afternoon.birds, `birds ${atDusk.birds} vs ${afternoon.birds}`);
});

test("noon stands the sun overhead, wherever and whenever; the other presets keep the place's own sky", () => {
  const { effectiveTime, skyPlace, skyState, sunPosition } = require(`${process.env.FOREST_TEST_BUILD}/sky.js`);
  const zone = process.env.TZ;
  try {
    for (const tz of ["UTC", "America/New_York", "Pacific/Auckland"]) {
      process.env.TZ = tz;
      // New York, Sydney, and Longyearbyen, where the December sun never rises.
      for (const place of [NYC, { lat: -33.87, lon: 151.21 }, { lat: 78.22, lon: 15.63 }]) {
        // An equinox and both solstices.
        for (const month of [2, 5, 11]) {
          const now = new Date(2026, month, 21, 12);
          const at = effectiveTime("noon", now, place);
          const where = `${tz}, lat ${place.lat}, month ${month + 1}`;
          assert.equal(at.valueOf(), effectiveTime("day", now, place).valueOf(), `${where}: noon is day's moment`);
          const alt = sunPosition(at, skyPlace("noon", at, place)).altitude / DEG;
          assert.ok(alt > 88.5, `${where}: sun ${alt} degrees up`);
          const sky = skyState(at, skyPlace("noon", at, place));
          assert.ok(sky.light.dir[1] > 0.999 && sky.light.shadow === 1 && sky.daylight === 1, `${where}: full overhead light`);
          // The clock runs on, so an hour later the sun has moved about 15 degrees off.
          const later = new Date(at.valueOf() + 3600000);
          const lower = sunPosition(later, skyPlace("noon", later, place)).altitude / DEG;
          assert.ok(lower > 72 && lower < 78, `${where}: an hour on, ${lower} degrees up`);
          for (const mode of ["live", "dawn", "day", "dusk", "twilight", "night"]) assert.deepEqual(skyPlace(mode, at, place), place);
        }
      }
    }
  } finally {
    if (zone === undefined) delete process.env.TZ; else process.env.TZ = zone;
  }
});

test("the clock steps day, noon, dusk; noon runs on from overhead, and holds when pinned", () => {
  globalThis.window = { localStorage: { getItem: () => null, setItem: () => {} } };
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const g = () => useGame.getState();
  g().setPlace(NYC);
  g().setTimeMode("day");
  const day = g().sky;
  g().toggleTimeOfDay();
  assert.equal(g().timeMode, "noon");
  assert.equal(g().sky.time, day.time, "the same moment as day");
  assert.ok(g().sky.light.dir[1] > 0.999, `overhead: ${g().sky.light.dir[1]}`);
  const from = g().timeFrom;
  assert.ok(from, "noon runs");
  useGame.setState({ timeFrom: { at: from.at, since: from.since - 3600000 } });
  g().tickSky();
  const up = g().sky.light.dir[1];
  assert.ok(up > 0.95 && up < 0.98, `an hour on the sun has moved off: ${up}`);
  g().toggleTimeOfDay();
  assert.equal(g().timeMode, "dusk");
  g().setTimeMode("noon", true);
  assert.equal(g().timeFrom, null);
  g().tickSky();
  assert.ok(g().sky.light.dir[1] > 0.999, "a pinned noon holds overhead");
});

test("the sundial takes an overhead sun", () => {
  const sundial = require(`${process.env.FOREST_TEST_BUILD}/sundialGeometry.js`);
  for (const sun of [[0, 1, 0], [1e-9, 1, -1e-9], [0.01, 0.9999, 0.01]]) {
    const s = sundial.ringShadow(sun);
    if (s) for (const v of Object.values(s)) assert.ok(Number.isFinite(v), `ringShadow(${sun}) gave ${JSON.stringify(s)}`);
  }
});
