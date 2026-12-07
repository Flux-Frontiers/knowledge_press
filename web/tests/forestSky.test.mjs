// The Mac app's native forest works out the same sky (ForestSky.swift).
// This works the app's fixture out with the game; the app's tests do it in Swift.
// After a change here: UPDATE_FIXTURE=1 npm test, then change the Swift to match.
import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
const require = createRequire(import.meta.url);

const path = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/forest_sky.json", import.meta.url);
const round = (v) => (Array.isArray(v) ? v.map(round) : +v.toFixed(7) + 0);

test("the app's sky fixture is what the game gives", () => {
  const { effectiveTime, skyPlace, skyState } = require(`${process.env.FOREST_TEST_BUILD}/sky.js`);
  const { planetPositions } = require(`${process.env.FOREST_TEST_BUILD}/planets.js`);
  const now = [];
  for (const place of [{ lat: 40, lon: -75 }, { lat: -33.9, lon: 151.2 }, { lat: 69.6, lon: 18.9 }]) {
    for (const day of ["2026-03-03", "2026-06-21", "2026-12-07"]) {
      // Noon UTC, which is the same date from 12 hours west to 11 east: the game goes by the device's.
      const noon = new Date(`${day}T12:00:00Z`);
      const moments = ["dawn", "day", "noon", "dusk", "twilight", "night"].map((mode) => [mode, effectiveTime(mode, noon, place)]);
      for (const [mode, at] of [["live", noon], ["live", new Date(noon - 5.2 * 3600000)], ...moments]) {
        const from = skyPlace(mode, at, place), s = skyState(at, from);
        now.push({
          place, day, mode, at: at.valueOf() / 1000, lat: round(from.lat), sun: round(s.sunDir), moon: round(s.moonDir), fraction: round(s.moonFraction),
          daylight: round(s.daylight), warmth: round(s.warmth), solarLon: round(s.solarLon), stars: round(s.starMatrix),
          light: round(s.light.dir), color: s.light.color, intensity: round(s.light.intensity),
          planets: planetPositions(at).map((p) => round([...p.dir, p.mag])),
        });
      }
    }
  }
  if (process.env.UPDATE_FIXTURE) writeFileSync(path, "[\n" + now.map((c) => JSON.stringify(c)).join(",\n") + "\n]\n");
  else assert.deepEqual(now, existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null);
});
