import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
globalThis.window ??= { localStorage: { getItem: () => null, setItem() {} } };
const { CAST_WIDTH, CUE, droneShow, showCamera } = require(`${process.env.FOREST_TEST_BUILD}/swarmScript.js`);

// The native app flies the same show (NativeForest/DroneShow.swift) from two files made here:
// who goes where, and frames of the show its own tests must match. After a change to the
// show, write them again:
//
//   BAKE_DRONES=1 npm test
const KIT = new URL("../../app/GutenbergKGKit/", import.meta.url);
const CAST = new URL("Sources/NativeForest/DroneCast.bin", KIT), FRAMES = new URL("Tests/GutenbergKGKitTests/Fixtures/forest_drones.json", KIT);

const show = droneShow(), cast = show.cast();

/** A few drones, over the whole show: every part's start and middle, and the leaves as they turn; then a few for the camera that holds still. */
function frames() {
  const cues = Object.values(CUE), every = 23;
  const times = [0, ...cues.flatMap((t, i) => [t, (t + (cues[i + 1] ?? CUE.end)) / 2]), 38.2, 41.7, 45.3, 47, 53, 56, 64.3, 76.5, 79].sort((a, b) => a - b);
  const round = (v) => Math.round(v * 1e5) / 1e5;
  const held = [0, 8, 24, 42, 60, 70, 80];
  return { count: show.count, end: CUE.end, every, frames: [...times.map((t) => [t, false]), ...held.map((t) => [t, true])].map(([t, still]) => {
    const places = new Float32Array(show.count * 3), colors = new Float32Array(show.count * 3);
    show.at(t, places, colors, still);
    const some = (x) => Array.from(x).filter((_, i) => Math.floor(i / 3) % every === 0).map(round);
    const { cam, look } = showCamera(t, still);
    return { t, still, cam: cam.map(round), look: look.map(round), places: some(places), colors: some(colors) };
  }) };
}

if (process.env.BAKE_DRONES) {
  writeFileSync(CAST, Buffer.from(cast.buffer));
  writeFileSync(FRAMES, JSON.stringify(frames()) + "\n");
}

const close = (a, b, what) => {
  assert.equal(a.length, b.length, what);
  for (let i = 0; i < a.length; i++) assert.ok(Math.abs(a[i] - b[i]) < 1e-4, `${what} ${i}: ${a[i]}, ${b[i]}; run BAKE_DRONES=1 npm test`);
};

test("the native app's drones are cast as these are", () => {
  assert.equal(cast.length, show.count * CAST_WIDTH);
  const file = readFileSync(CAST);
  close(cast, new Float32Array(file.buffer.slice(file.byteOffset, file.byteOffset + file.length)), "cast");
});

test("the frames the native app is tested against are this show's", () => {
  const want = frames(), file = JSON.parse(readFileSync(FRAMES, "utf8"));
  assert.deepEqual([file.count, file.end, file.every, file.frames.map((f) => f.t)], [want.count, want.end, want.every, want.frames.map((f) => f.t)]);
  want.frames.forEach((f, i) => { for (const k of ["cam", "look", "places", "colors"]) close(f[k], file.frames[i][k], `${k} at ${f.t}`); });
});
