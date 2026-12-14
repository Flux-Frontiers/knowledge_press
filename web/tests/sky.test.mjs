import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const sky = () => require(`${process.env.FOREST_TEST_BUILD}/sky.js`);
const DEG = Math.PI / 180;
const NYC = { lat: 40.71, lon: -74.01 };

test("the noon sun stands 90 - latitude +/- the tilt at the solstices", () => {
  const { sunPosition } = sky();
  // Solar noon in New York is about 16:57 UTC in June and 16:54 UTC in December.
  const june = sunPosition(new Date("2026-06-21T16:57:00Z"), NYC).altitude / DEG;
  const dec = sunPosition(new Date("2026-12-21T16:54:00Z"), NYC).altitude / DEG;
  assert.ok(Math.abs(june - (90 - 40.71 + 23.44)) < 0.5, `June noon ${june.toFixed(2)} deg`);
  assert.ok(Math.abs(dec - (90 - 40.71 - 23.44)) < 0.5, `December noon ${dec.toFixed(2)} deg`);
});

test("sunrise and sunset land on the almanac's minute", () => {
  const { nextSunEvent } = sky();
  // New York, 21 June 2026: sunrise 05:25 EDT (09:25 UTC), sunset 20:31 EDT (00:31 UTC).
  const rise = nextSunEvent(new Date("2026-06-21T04:00:00Z"), NYC);
  const set = nextSunEvent(new Date("2026-06-21T12:00:00Z"), NYC);
  assert.equal(rise.kind, "sunrise");
  assert.equal(set.kind, "sunset");
  const min = (d, iso) => Math.abs(d.valueOf() - new Date(iso).valueOf()) / 60000;
  assert.ok(min(rise.at, "2026-06-21T09:25:00Z") < 4, `sunrise ${rise.at.toISOString()}`);
  assert.ok(min(set.at, "2026-06-22T00:31:00Z") < 4, `sunset ${set.at.toISOString()}`);
});

test("moon phase: full and new on the dates they happened", () => {
  const { moonIllumination, moonPhaseName } = sky();
  const full = moonIllumination(new Date("2024-01-25T17:54:00Z"));
  const nu = moonIllumination(new Date("2024-01-11T11:57:00Z"));
  assert.ok(full.fraction > 0.99, `full ${full.fraction}`);
  assert.ok(nu.fraction < 0.01, `new ${nu.fraction}`);
  assert.equal(moonPhaseName(full.phase), "Full moon");
  assert.equal(moonPhaseName(nu.phase), "New moon");
  assert.equal(moonPhaseName(moonIllumination(new Date("2024-01-18T12:00:00Z")).phase), "First quarter");
});

test("the drawn moon's phase comes out of where the sun and moon stand", () => {
  // The sky shader lights the moon's disc from sunDir, so the angle between the
  // two directions must give the almanac's lit fraction: (1 - cos elongation) / 2.
  const { skyState } = sky();
  for (const iso of ["2024-01-14T22:00:00Z", "2024-01-18T23:00:00Z", "2024-01-22T03:00:00Z", "2024-01-25T23:00:00Z"]) {
    const s = skyState(new Date(iso), NYC);
    const cos = s.sunDir[0] * s.moonDir[0] + s.sunDir[1] * s.moonDir[1] + s.sunDir[2] * s.moonDir[2];
    assert.ok(Math.abs((1 - cos) / 2 - s.moonFraction) < 0.03, `${iso}: ${((1 - cos) / 2).toFixed(3)} vs ${s.moonFraction.toFixed(3)}`);
  }
});

test("day and night pin the sky: noon sun up high, night sun well down", () => {
  const { effectiveTime, skyState, sunPosition } = sky();
  const now = new Date("2026-09-25T15:00:00Z");
  const day = effectiveTime("day", now, NYC);
  const night = effectiveTime("night", now, NYC);
  assert.ok(sunPosition(day, NYC).altitude / DEG > 45, "noon sun");
  assert.ok(sunPosition(night, NYC).altitude / DEG < -12, "night sun");
  assert.equal(skyState(day, NYC).daylight, 1);
  assert.equal(skyState(night, NYC).daylight, 0);
  assert.equal(effectiveTime("live", now, NYC), now);
});

test("dawn and dusk pin the sky low in the east and west, glowing", () => {
  const { effectiveTime, skyState, sunPosition } = sky();
  const now = new Date("2026-09-25T15:00:00Z");
  const noon = effectiveTime("day", now, NYC);
  for (const [mode, before] of [["dawn", true], ["dusk", false]]) {
    const at = effectiveTime(mode, now, NYC);
    const sun = sunPosition(at, NYC);
    assert.ok(Math.abs(sun.altitude / DEG - 4) < 0.5, `${mode} altitude ${sun.altitude / DEG}`);
    assert.equal(at < noon, before, `${mode} is on the right side of noon`);
    // SunCalc azimuth is from south, positive west: dawn in the east, dusk in the west.
    assert.equal(sun.azimuth > 0, !before, `${mode} azimuth ${sun.azimuth / DEG}`);
    const s = skyState(at, NYC);
    assert.ok(s.warmth > 0.8, `${mode} warmth ${s.warmth}`);
    assert.ok(s.daylight > 0.7 && s.daylight < 1, `${mode} daylight ${s.daylight}`);
  }
});

test("light hands over from sun to moon through twilight without a jump", () => {
  const { skyState } = sky();
  let prev = null;
  // Sunset in New York on 25 January 2024, the night of a full moon, minute by minute.
  for (let t = Date.parse("2024-01-25T21:30:00Z"); t < Date.parse("2024-01-26T00:30:00Z"); t += 60000) {
    const i = skyState(new Date(t), NYC).light.intensity;
    if (prev !== null) assert.ok(Math.abs(i - prev) < 0.12, `light jumps ${prev.toFixed(3)} -> ${i.toFixed(3)} at ${new Date(t).toISOString()}`);
    prev = i;
  }
  assert.ok(prev > 0.3, "the full moon lights the night");
});

test("only a sun well above the horizon casts shadows", () => {
  const { skyState } = sky();
  const at = (iso) => skyState(new Date(iso), NYC).light;
  assert.equal(at("2026-06-21T16:57:00Z").shadow, 1, "noon");
  // New York, 21 June 2026: sunset 00:31 UTC, so the sun is about 1 deg up at 00:20.
  assert.equal(at("2026-06-22T00:20:00Z").shadow, 0, "sun on the horizon");
  assert.equal(at("2024-01-26T04:00:00Z").shadow, 0, "under a full moon");
  assert.ok(at("2026-06-21T23:45:00Z").shadow > 0, "evening sun still casts");
});

test("dawn and dusk cast clear shadows", () => {
  const { skyState, effectiveTime } = sky();
  const now = new Date("2026-11-10T15:00:00Z");
  for (const mode of ["dawn", "dusk"]) {
    const shadow = skyState(effectiveTime(mode, now, NYC), NYC).light.shadow;
    assert.ok(shadow > 0.6, `${mode} shadow ${shadow.toFixed(2)}`);
  }
});

test("the season follows the sun, half a year on south of the equator", () => {
  const { seasonFor } = require(`${process.env.FOREST_TEST_BUILD}/seasons.js`);
  const SYDNEY = { lat: -33.9, lon: 151.2 };
  assert.equal(seasonFor(new Date("2026-10-14T12:00:00Z"), NYC), "autumn");
  assert.equal(seasonFor(new Date("2026-10-14T12:00:00Z"), SYDNEY), "spring");
  assert.equal(seasonFor(new Date("2026-01-15T12:00:00Z"), NYC), "winter");
  assert.equal(seasonFor(new Date("2026-07-04T12:00:00Z"), NYC), "summer");
  assert.equal(seasonFor(new Date("2026-04-01T12:00:00Z"), NYC), "spring");
  // The day after the June solstice (21 June 08:24 UTC) is summer, the day before still spring.
  assert.equal(seasonFor(new Date("2026-06-22T12:00:00Z"), NYC), "summer");
  assert.equal(seasonFor(new Date("2026-06-20T12:00:00Z"), NYC), "spring");
});

test("leaf fall: autumn thins from every leaf at the equinox to winter's at the solstice", () => {
  const { leafFallProgress, fallDensity, leafDensity, SEASONS } = require(`${process.env.FOREST_TEST_BUILD}/seasons.js`);
  const SYDNEY = { lat: -33.9, lon: 151.2 };
  // solarLongitude crosses 180 late morning UTC on 23 September 2026 and 270 late on 21 December.
  assert.equal(leafFallProgress(new Date("2026-09-23T18:00:00Z"), NYC), 0);
  assert.equal(leafDensity("autumn", new Date("2026-09-23T18:00:00Z"), NYC), 1);
  const last = leafDensity("autumn", new Date("2026-12-21T12:00:00Z"), NYC);
  assert.ok(Math.abs(last - SEASONS.winter.density) < 0.005, `the day before the solstice: ${last}`);
  assert.equal(fallDensity(0), 1);
  assert.ok(Math.abs(fallDensity(1) - SEASONS.winter.density) < 1e-12);
  // Outside autumn there is no progress, and a hand-picked autumn keeps its baked density.
  assert.equal(leafFallProgress(new Date("2026-09-22T00:00:00Z"), NYC), null);
  assert.equal(leafFallProgress(new Date("2026-12-22T12:00:00Z"), NYC), null);
  assert.equal(leafFallProgress(new Date("2026-07-04T12:00:00Z"), NYC), null);
  assert.equal(leafDensity("autumn", new Date("2026-07-04T12:00:00Z"), NYC), SEASONS.autumn.density);
  // Other seasons keep theirs, whatever the date.
  assert.equal(leafDensity("winter", new Date("2026-11-06T12:00:00Z"), NYC), SEASONS.winter.density);
  assert.equal(leafDensity("summer", new Date("2026-11-06T12:00:00Z"), NYC), 1);
  // Day by day the density never rises, in whole-degree steps.
  let prev = Infinity;
  for (let t = Date.parse("2026-09-23T18:00:00Z"); t < Date.parse("2026-12-21T18:00:00Z"); t += 6 * 3600000) {
    const p = leafFallProgress(new Date(t), NYC);
    assert.ok(p !== null && Math.abs(p * 90 - Math.round(p * 90)) < 1e-9);
    const d = leafDensity("autumn", new Date(t), NYC);
    assert.ok(d <= prev, `density rose at ${new Date(t).toISOString()}`);
    prev = d;
  }
  // South of the equator autumn is half a year on: the March equinox to the June solstice.
  assert.equal(leafFallProgress(new Date("2026-10-14T12:00:00Z"), SYDNEY), null);
  assert.equal(leafFallProgress(new Date("2026-03-21T12:00:00Z"), SYDNEY), 0);
  assert.ok(leafFallProgress(new Date("2026-06-20T12:00:00Z"), SYDNEY) > 0.95);
});

test("twilight: the sun just below the horizon, stars out, the sky still lit", () => {
  const { effectiveTime, skyState, sunPosition, moonPosition } = sky();
  for (const day of ["2026-03-20T12:00:00", "2026-06-21T12:00:00", "2026-11-14T12:00:00", "2026-12-21T12:00:00"]) {
    const now = new Date(day);
    const at = effectiveTime("twilight", now, NYC);
    const alt = (sunPosition(at, NYC).altitude * 180) / Math.PI;
    assert.ok(Math.abs(alt + 4) < 0.3, `${day}: sun at ${alt.toFixed(2)} degrees`);
    const s = skyState(at, NYC);
    // The sky's star limit is 6 - 12 * daylight: magnitude 4 and brighter stand out.
    assert.ok(s.daylight > 0.05 && s.daylight < 0.25, `${day}: daylight ${s.daylight.toFixed(3)}`);
    // Of this evening's and tomorrow morning's twilight, the one with the moon higher: a sun
    // just as low a day earlier or later on the other side of night has the moon no higher.
    const moon = moonPosition(at, NYC).altitude;
    for (let h = -18; h <= 18; h += 0.25) {
      const t = new Date(at.valueOf() + h * 3600000);
      const a = (sunPosition(t, NYC).altitude * 180) / Math.PI;
      if (Math.abs(h) > 2 && Math.abs(a + 4) < 0.2 && Math.abs(t - now) < 86400000 && t > now) {
        assert.ok(moon >= moonPosition(t, NYC).altitude - 0.02, `${day}: the other twilight had the moon higher`);
      }
    }
  }
});

test("leaf fall: the fallen leaves thin over autumn's last three weeks, none by the solstice", () => {
  const { leavesLying } = require(`${process.env.FOREST_TEST_BUILD}/seasons.js`);
  assert.equal(leavesLying("autumn", new Date("2026-11-01T12:00:00Z"), NYC), 1);
  const mid = leavesLying("autumn", new Date("2026-12-10T12:00:00Z"), NYC);
  assert.ok(mid > 0 && mid < 1, `Dec 10: ${mid}`);
  // The last day before the solstice: one step of 90 left, a twenty-second of them.
  assert.ok(leavesLying("autumn", new Date("2026-12-21T12:00:00Z"), NYC) < 0.05);
  assert.equal(leavesLying("autumn", new Date("2026-12-22T12:00:00Z"), NYC), 0);
  assert.equal(leavesLying("winter", new Date("2026-11-01T12:00:00Z"), NYC), 0);
  assert.equal(leavesLying("autumn", new Date("2026-07-04T12:00:00Z"), NYC), 1);
});
