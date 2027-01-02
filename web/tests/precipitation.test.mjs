import { test } from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { Group, PerspectiveCamera } from "three";
import { createPrecipitation } from "../src/vendor/allweather/precipitation.js";
const require = createRequire(import.meta.url);
const w = () => require(`${process.env.FOREST_TEST_BUILD}/weather.js`);
const START = 1_800_000_000_000;
const minutes = Array.from({ length: 20000 }, (_, i) => START + i * 60000);

test("showers fall only under heavy cloud, as snow in winter, and not most of the time", () => {
  const { fallingAt, weatherAt } = w();
  let wet = 0;
  for (const t of minutes) {
    const rain = fallingAt(t, false), snow = fallingAt(t, true);
    assert.equal(rain.snow, 0);
    assert.equal(snow.rain, 0);
    assert.equal(rain.rain, snow.snow);
    assert.ok(rain.rain >= 0 && rain.rain <= 1);
    if (rain.rain > 0) assert.ok(weatherAt(t, 0).cloud > 0.6);
    if (rain.rain > 0.05) wet++;
  }
  assert.ok(wet / minutes.length > 0.03 && wet / minutes.length < 0.25, `${wet / minutes.length}`);
});

test("a shower never starts or stops with a jump", () => {
  const { fallingAt } = w();
  for (const t of minutes) assert.ok(Math.abs(fallingAt(t, false).rain - fallingAt(t + 1000, false).rain) < 0.03);
});

test("?weather=rain and snow pin what falls, and the other pins are dry", () => {
  const { fallingOverride, weatherOverride } = w();
  assert.ok(fallingOverride("?weather=rain").rain > 0.5);
  assert.ok(fallingOverride("?weather=snow").snow > 0.5);
  assert.deepEqual(fallingOverride("?weather=fog"), { rain: 0, snow: 0 });
  assert.equal(fallingOverride(""), null);
  assert.equal(fallingOverride("?weather=hail"), null);
  assert.equal(weatherOverride("?weather=rain").cloud, 1);
});

test("rain grays the sky and is named; dry weather reads as before", () => {
  const { DRY, fogMix, skyGray, weatherName, WEATHER_OVERRIDES: o } = w();
  for (const k of ["clear", "clouds", "mist", "fog", "soup"]) assert.equal(skyGray(o[k], DRY), fogMix(o[k]));
  assert.ok(skyGray(o.rain, { rain: 0.85, snow: 0 }) > 0.8);
  assert.equal(weatherName(o.rain, { rain: 0.75, snow: 0 }), "Rain");
  assert.equal(weatherName(o.snow, { rain: 0, snow: 0.2 }), "Light snow");
  assert.equal(weatherName(o.clouds, DRY), "Overcast");
});

test("crowns shelter the ground beneath them, and in winter only evergreens do", () => {
  const { crownShelter } = require(`${process.env.FOREST_TEST_BUILD}/crownShelter.js`);
  const { getForest } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const { SPECIES } = require(`${process.env.FOREST_TEST_BUILD}/species.js`);
  const forest = getForest(0.1);
  const summer = crownShelter(forest, false), winter = crownShelter(forest, true);
  for (const t of forest.trees) {
    assert.ok(summer(t.x, t.z) > 1, t.book.slug);
    if (SPECIES[t.species].evergreen) assert.ok(winter(t.x, t.z) > 1, t.book.slug);
  }
  assert.ok(forest.trees.some((t) => winter(t.x, t.z) === null));
  assert.equal(summer(0, 9999), null);
  // It rains on the roads the cart drives.
  const open = forest.ringPath.filter((p) => summer(p.x, p.z) === null).length / forest.ringPath.length;
  assert.ok(open > 0.5, `${open} of the ring is open`);
});

test("drops draw in the open, none under a roof, and dispose leaves nothing", () => {
  const camera = new PerspectiveCamera(58, 1.6, 0.12, 560);
  camera.position.set(0, 2, 0);
  const run = (roofAt) => {
    const scene = new Group();
    const drops = createPrecipitation({ scene, quality: "low", groundAt: () => 0.065, roofAt, ringAt: () => true });
    let stats;
    for (let i = 1; i < 120; i++) stats = drops.update(camera, { time: i / 60, rain: 0.85, snow: 0, windX: 2, windZ: 1, wind: 0.6, season: "summer" }, 1 / 60);
    const { rain, draws } = stats;
    drops.dispose();
    assert.equal(scene.children.length, 0);
    return { rain, draws };
  };
  const open = run();
  assert.ok(open.rain > 20 && open.draws <= 4, JSON.stringify(open));
  assert.equal(run(() => 50).rain, 0);
});

test("the licence ships with the build", () => {
  const path = new URL("../public/licenses/allweatherjs.txt", import.meta.url);
  assert.ok(existsSync(path) && readFileSync(path, "utf8").includes("Copyright (c) 2026 Max Liebscher"));
});
