import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { Group, PerspectiveCamera } from "three";
import { createDirectedStrikes } from "../src/vendor/allweather/directed-strikes.js";
import { weatherMixer } from "../src/vendor/allweather/sound-dsp.js";
const require = createRequire(import.meta.url);
const of = (name) => require(`${process.env.FOREST_TEST_BUILD}/${name}.js`);
const K = 128_000_000;
const many = (n = 5000) => Array.from({ length: n }, (_, i) => of("storm").strikeIn(K + i));

test("flashes are never close together, and each is one pulse that fades", () => {
  const { glow, MIN_GAP_MS } = of("storm");
  const s = many();
  for (let i = 1; i < s.length; i++) assert.ok(s[i].at - s[i - 1].at >= MIN_GAP_MS - 1e-6);
  for (const x of s.slice(0, 300)) {
    let prev = glow(x, 0.03);
    assert.equal(glow(x, -0.01), 0);
    for (let a = 0.04; a < 1.6; a += 0.01) { const g = glow(x, a); assert.ok(g <= prev && g >= 0 && g <= 1); prev = g; }
    assert.equal(prev, 0);
  }
});

test("a strike is the same for everyone, and its bolt is inside the far plane", () => {
  const { boltEnds, strikeIn } = of("storm");
  assert.deepEqual(strikeIn(K), strikeIn(K));
  for (const s of many(1000)) {
    assert.ok(s.distance >= 700 && s.distance <= 3500);
    const { start, end } = boltEnds(s, 2);
    for (const p of [start, end]) assert.ok(Math.hypot(...p) < 540, `${Math.hypot(...p)}`);
    assert.ok(start[1] > 100 && end[1] < 0);
  }
});

test("only the heaviest rain is a thunderstorm", () => {
  const { DRY, fallingOverride, stormy, weatherName, WEATHER_OVERRIDES: o } = of("weather");
  assert.equal(stormy(0), 0);
  assert.equal(stormy(fallingOverride("?weather=rain").rain), 0);
  assert.equal(stormy(fallingOverride("?weather=storm").rain), 1);
  assert.equal(fallingOverride("?weather=snow").rain, DRY.rain);
  assert.equal(weatherName(o.storm, { rain: 1, snow: 0 }), "Thunderstorm");
});

test("every bolt can be built, shows at its flash and goes dark", () => {
  const { boltEnds } = of("storm");
  const camera = new PerspectiveCamera(58, 1.6, 0.12, 560);
  const at = ([x, y, z]) => ({ x, y, z });
  for (const s of many(200)) {
    const scene = new Group(), { start, end } = boltEnds(s, 2);
    const bolt = createDirectedStrikes({ scene, strikes: [{ time: 0, start: at(start), end: at(end), seed: s.seed, strength: s.strength }] });
    const shown = (t) => { bolt.setTime(t); bolt.update(camera, { height: 800 }); let n = 0; scene.traverse((m) => { if (m.isMesh && m.visible) n++; }); return n; };
    assert.equal(shown(-1), 0);
    assert.ok(shown(0) > 0);
    assert.equal(shown(1.5), 0);
    bolt.dispose();
    assert.equal(scene.children.length, 0);
  }
});

test("rain hushes the birds and crickets, and dry weather sounds as before", () => {
  const { ambienceMix, inRain } = of("ambience");
  const day = ambienceMix(1, 0, "summer"), night = ambienceMix(0, 0, "summer");
  assert.deepEqual(inRain(day, 0), { ...day, rain: 0 });
  assert.ok(inRain(day, 0.8).rain > 0.8 && inRain(day, 0.8).birds < 0.2 * day.birds);
  assert.ok(inRain(night, 0.8).crickets < 0.2 && inRain(night, 0.8).frogs === night.frogs);
});

test("thunder is heard at once, louder near than far, and is over by its end", () => {
  const rate = 48000, quiet = { rain: 0, wind: 0, storm: 0, snow: 0, shelter: 0, drips: 0, gutter: 0, season: 0, windPan: 0, gust: 0 };
  const rms = (x) => Math.sqrt(x.reduce((a, v) => a + v * v, 0) / x.length);
  const clap = (distance) => {
    const l = new Float32Array(8 * rate), r = new Float32Array(8 * rate), m = weatherMixer(rate, 5, quiet);
    m.strike({ arrival: 0, distance, pan: 0, strength: 0.9 });
    m.render(l, r, 0);
    assert.ok(l.every((v) => Math.abs(v) < 1));
    assert.ok(rms(l.subarray(7.5 * rate)) < 0.001);
    return rms(l.subarray(0, rate));
  };
  const near = clap(700), far = clap(3500);
  assert.ok(near > 1.5 * far && far > 0.01, `${near} ${far}`);
});
