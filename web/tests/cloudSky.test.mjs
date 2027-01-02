import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { illuminate } from "../src/vendor/allweather/weather/solar.js";
const require = createRequire(import.meta.url);
const c = () => require(`${process.env.FOREST_TEST_BUILD}/cloudState.js`);

test("the clouds are lit as the library lights them for the same sun and weather", () => {
  for (const hour of [0, 5, 6.5, 9, 12, 17.5, 19, 22]) for (const [cloud, rain, snow] of [[0.3, 0, 0], [1, 0.7, 0], [1, 0, 0.8]]) {
    const s = { hour, day: 200, clouds: cloud, fog: 0, rain, snow, storm: 0, sun: {}, moon: {}, tint: {}, horizon: {} };
    illuminate(s, 39, 0);
    const ours = c().cloudLight(
      { sunDir: [s.sun.x, s.sun.y, s.sun.z], moonDir: [s.moon.x, s.moon.y, s.moon.z], moonFraction: 1 },
      { cloud, fogDensity: 0, kind: "clear" }, { rain, snow });
    for (const k of ["night", "sunset", "daylight", "moonlight", "sunlight"]) assert.ok(Math.abs(ours[k] - s[k]) < 1e-9, `${k} at ${hour}`);
    ["r", "g", "b"].forEach((k, i) => assert.ok(Math.abs(ours.horizon[i] - s.horizon[k]) < 1e-9, `horizon ${k} at ${hour}`));
  }
});

test("rain and snow bring their cloud, and a new moon lights little", () => {
  const sky = { sunDir: [0, -0.9, 0], moonDir: [0, 0.9, 0], moonFraction: 0 };
  const clear = { cloud: 0, fogDensity: 0, kind: "clear" };
  assert.ok(c().cloudLight(sky, clear, { rain: 0, snow: 0 }).clouds < 0.1);
  assert.ok(c().cloudLight(sky, clear, { rain: 0.5, snow: 0 }).clouds > 0.9);
  assert.ok(c().cloudLight(sky, clear, { rain: 0, snow: 0 }).moonlight < 0.2);
});

test("only ?clouds turns the trial on", () => {
  const { cloudQuality } = c();
  assert.equal(cloudQuality("", "low"), null);
  assert.equal(cloudQuality("?weather=clouds", "low"), null);
  assert.equal(cloudQuality("?clouds", "low"), "low");
  assert.equal(cloudQuality("?clouds=high", "low"), "high");
  assert.equal(cloudQuality("?clouds=best", "medium"), "medium");
});

test("?cloudscale sets the moving picture's size, within what the library takes", () => {
  const { cloudScale, cloudSoft } = c();
  assert.equal(cloudScale("?clouds", "low"), 1);
  assert.equal(cloudScale("?clouds", "medium"), 0.5);
  assert.equal(cloudScale("?clouds&cloudscale=0.75", "low"), 0.75);
  assert.equal(cloudScale("?clouds&cloudscale=9", "low"), 1);
  assert.equal(cloudScale("?clouds&cloudscale=0.1", "low"), 0.5);
  assert.equal(cloudScale("?clouds&cloudscale=big", "low"), 1);
  assert.equal(cloudSoft("?clouds"), 0);
  assert.equal(cloudSoft("?clouds&cloudsoft=0.5"), 0.5);
  assert.equal(cloudSoft("?clouds&cloudsoft=7"), 1);
});

test("the Clouds setting is off until chosen, and a reset turns it off again", () => {
  const { readPreferences } = require(`${process.env.FOREST_TEST_BUILD}/preferences.js`);
  assert.equal(readPreferences().clouds, false);
  assert.equal(readPreferences({ clouds: "yes" }).clouds, false);
  assert.equal(readPreferences({ clouds: true }).clouds, true);
});
