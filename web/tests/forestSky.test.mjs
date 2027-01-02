// The Mac app's native forest works out the same sky and weather (ForestSky.swift, ForestWeather.swift).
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
  const { effectiveTime, lamps, skyPlace, skyState } = require(`${process.env.FOREST_TEST_BUILD}/sky.js`);
  const { planetPositions } = require(`${process.env.FOREST_TEST_BUILD}/planets.js`);
  const now = [];
  for (const place of [{ lat: 40, lon: -75 }, { lat: -33.9, lon: 151.2 }, { lat: 69.6, lon: 18.9 }]) {
    for (const day of ["2026-03-03", "2026-06-21", "2026-12-07"]) {
      // Noon UTC, which is the same date from 12 hours west to 11 east: the game goes by the device's.
      const noon = new Date(`${day}T12:00:00Z`);
      const moments = ["dawn", "day", "noon", "dusk", "twilight", "night"].map((mode) => [mode, effectiveTime(mode, noon, place)]);
      for (const [mode, at] of [["live", noon], ["live", new Date(noon - 5.2 * 3600000)], ...moments]) {
        const from = skyPlace(mode, at, place), s = skyState(at, from), { up, lit } = lamps(s);
        now.push({
          place, day, mode, at: at.valueOf() / 1000, lat: round(from.lat), sun: round(s.sunDir), moon: round(s.moonDir), fraction: round(s.moonFraction),
          daylight: round(s.daylight), warmth: round(s.warmth), morning: round(s.morning), evening: round(s.evening), lamps: round(up), lit, solarLon: round(s.solarLon), stars: round(s.starMatrix),
          light: round(s.light.dir), color: s.light.color, intensity: round(s.light.intensity),
          planets: planetPositions(at).map((p) => round([...p.dir, p.mag])),
        });
      }
    }
  }
  if (process.env.UPDATE_FIXTURE) writeFileSync(path, "[\n" + now.map((c) => JSON.stringify(c)).join(",\n") + "\n]\n");
  else assert.deepEqual(now, existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null);
});

test("the app's tonight fixture is what the game gives", () => {
  const { planetsTonight, tonight } = require(`${process.env.FOREST_TEST_BUILD}/tonight.js`);
  const path = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/forest_tonight.json", import.meta.url);
  const deep = (v) => (typeof v === "number" ? round(v) : Array.isArray(v) ? v.map(deep)
    : v && typeof v === "object" ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, deep(x)])) : v);
  const places = [{ lat: 40, lon: -75 }, { lat: -33.9, lon: 151.2 }, { lat: 69.6, lon: 18.9 }];
  // Every 11 days and 5 hours for a year, round the places.
  const now = Array.from({ length: 33 }, (_, i) => {
    const at = 1796652000000 + i * 269 * 3600000, place = places[i % 3];
    return deep({ place, ...tonight(at), planets: planetsTonight(at, place) });
  });
  // The midnight sun: no dark, so no planets.
  assert(now.some((n) => !n.planets.rows.length && !n.planets.hidden.length));
  if (process.env.UPDATE_FIXTURE) writeFileSync(path, "[\n" + now.map((c) => JSON.stringify(c)).join(",\n") + "\n]\n");
  else assert.deepEqual(now, existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null);
});

test("the app's weather fixture is what the game gives", () => {
  const { overcast, weatherAt, weatherName } = require(`${process.env.FOREST_TEST_BUILD}/weather.js`);
  const path = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/forest_weather.json", import.meta.url);
  // Every 7 minutes for a day, the sky at dawn every other time.
  const now = Array.from({ length: 206 }, (_, i) => {
    const at = 1796652000 + i * 420, morning = i % 2, w = weatherAt(at * 1000, morning);
    return { at, morning, fog: round(w.fogDensity), cloud: round(w.cloud), overcast: round(overcast(w)), name: weatherName(w) };
  });
  if (process.env.UPDATE_FIXTURE) writeFileSync(path, "[\n" + now.map((c) => JSON.stringify(c)).join(",\n") + "\n]\n");
  else assert.deepEqual(now, existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null);
});

test("the app's storm fixture is what the game gives", () => {
  const { fallingAt, skyGray, stormy, weatherAt, weatherName } = require(`${process.env.FOREST_TEST_BUILD}/weather.js`);
  const { boltEnds, glow, softGlow, strikeIn } = require(`${process.env.FOREST_TEST_BUILD}/storm.js`);
  const path = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/forest_storm.json", import.meta.url);
  // What falls every 100 s for two days, keeping the showers and a few dry moments.
  const falls = Array.from({ length: 1728 }, (_, i) => {
    const at = 1796652000 + i * 100, winter = i % 3 === 0, f = fallingAt(at * 1000, winter), w = weatherAt(at * 1000, 0);
    return { at, winter, rain: round(f.rain), snow: round(f.snow), gray: round(skyGray(w, f)), stormy: round(stormy(f.rain)), name: weatherName(w, f) };
  }).filter((c, i) => c.rain + c.snow > 0 || i % 97 === 0);
  const strikes = Array.from({ length: 40 }, (_, i) => {
    const slot = 128332285 + i * 7, s = strikeIn(slot), e = boltEnds(s, 1.6);
    return {
      slot, at: round(s.at / 1000), chance: round(s.chance), seed: s.seed, bearing: round(s.bearing), distance: round(s.distance),
      strength: round(s.strength), sheet: s.sheet, lean: round(s.lean), glow: [0.01, 0.05, 0.3, 1.2].map((age) => round(glow(s, age))), soft: [0.01, 0.05, 0.3, 1.2].map((age) => round(softGlow(s, age))),
      start: e.start.map(round), end: e.end.map(round),
    };
  });
  const { ambienceMix, inRain } = require(`${process.env.FOREST_TEST_BUILD}/ambience.js`);
  // What rain does to the sounds, on a summer morning.
  const sounds = [0, 0.04, 0.1, 0.3, 0.6, 1].map((rain) => ({ rain, mix: Object.fromEntries(Object.entries(inRain(ambienceMix(0.6, 0.5, "summer", true, 8, 0), rain)).map(([bed, w]) => [bed, round(w)])) }));
  const now = { falls, strikes, sounds };
  if (process.env.UPDATE_FIXTURE) writeFileSync(path, JSON.stringify(now).replace(/\},\{/g, "},\n{") + "\n");
  else assert.deepEqual(now, existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null);
});

test("the app's sounds fixture is what the game gives", () => {
  const { ambienceMix, callsNow, solarHour } = require(`${process.env.FOREST_TEST_BUILD}/ambience.js`);
  const path = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/forest_sounds.json", import.meta.url);
  // Every season and tenth of daylight, with the other things going round.
  const now = ["spring", "summer", "autumn", "winter"].flatMap((season, k) => Array.from({ length: 33 }, (_, i) => {
    const daylight = (i % 11) / 10, morning = [0, 0.5, 1][(i + k) % 3], evening = morning ? 0 : (i % 4) / 3, wind = i % 5 > 0;
    const at = 1796652000 + i * 3600 + k * 1260, lon = [-84.4, 0, 151.2][i % 3], hour = solarHour(at * 1000, lon);
    const can = callsNow(daylight, season);
    return {
      season, daylight, morning, evening: round(evening), wind, at, lon, hour: round(hour),
      mix: Object.fromEntries(Object.entries(ambienceMix(daylight, morning, season, wind, round(hour), round(evening))).map(([bed, w]) => [bed, round(w)])),
      call: can.owl ? "owl" : can.woodpecker ? "woodpecker" : null,
    };
  }));
  if (process.env.UPDATE_FIXTURE) writeFileSync(path, "[\n" + now.map((c) => JSON.stringify(c)).join(",\n") + "\n]\n");
  else assert.deepEqual(now, existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null);
});
