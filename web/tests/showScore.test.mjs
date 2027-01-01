import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
globalThis.window ??= { localStorage: { getItem: () => null, setItem() {} } };
const { SCORE_RATE, showScore } = require(`${process.env.FOREST_TEST_BUILD}/showScore.js`);
const { CUE, SIGN } = require(`${process.env.FOREST_TEST_BUILD}/swarmScript.js`);

const [left, right] = showScore();

/** How strong one frequency is from a time on, by Goertzel's sum over half a second. */
function tone(hz, at, long = 0.45) {
  const from = Math.round(at * SCORE_RATE), n = Math.round(long * SCORE_RATE);
  let re = 0, im = 0;
  for (let i = 0; i < n; i++) {
    const w = 0.5 - 0.5 * Math.cos((2 * Math.PI * i) / n), a = (2 * Math.PI * hz * i) / SCORE_RATE, v = (left[from + i] + right[from + i]) * w;
    re += v * Math.cos(a);
    im += v * Math.sin(a);
  }
  return Math.hypot(re, im) / n;
}

test("the score is as long as the show, never clips, and starts and ends silent", () => {
  for (const x of [left, right]) {
    assert.equal(x.length, Math.ceil(CUE.end * SCORE_RATE));
    let peak = 0;
    for (const v of x) { assert.ok(Number.isFinite(v)); peak = Math.max(peak, Math.abs(v)); }
    assert.ok(peak <= 0.9);
    assert.ok(Math.abs(x[0]) < 0.001 && Math.abs(x.at(-1)) < 0.001);
  }
});

test("each letter of the signature strikes its own note", () => {
  const hz = (midi) => 440 * 2 ** ((midi - 69) / 12);
  for (const [letter, midi] of [[0, 67], [1, 70], [2, 75], [4, 72], [5, 68]]) {
    const at = CUE.sign + SIGN.every * letter + 0.15;
    assert.ok(tone(hz(midi), at) > 1.5 * tone(hz(midi), at - 0.47), `letter ${letter}`);
  }
});

// The native app makes the same sound (NativeForest/DroneScore.swift), and its tests must match
// these samples, one in every 997. After a change to the score, write them again:
//
//   BAKE_DRONES=1 npm test
const SAMPLES = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/forest_drone_score.json", import.meta.url);

test("the samples the native app is tested against are this score's", () => {
  const every = 997, some = (x) => Array.from(x.filter((_, i) => i % every === 0), (v) => Math.round(v * 1e5) / 1e5);
  const want = { length: left.length, every, left: some(left), right: some(right) };
  if (process.env.BAKE_DRONES) writeFileSync(SAMPLES, JSON.stringify(want) + "\n");
  const file = JSON.parse(readFileSync(SAMPLES, "utf8"));
  assert.deepEqual([file.length, file.every, file.left.length, file.right.length], [want.length, every, want.left.length, want.right.length]);
  for (const k of ["left", "right"]) want[k].forEach((v, i) => assert.ok(Math.abs(v - file[k][i]) < 1e-4, `${k} ${i}; run BAKE_DRONES=1 npm test`));
});
