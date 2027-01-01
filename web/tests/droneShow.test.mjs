import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);

const saved = {};
globalThis.window = { localStorage: { getItem: (k) => saved[k] ?? null, setItem: (k, v) => { saved[k] = v; } }, location: { search: "" } };
const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);

/** Playing, at noon, with fog and weather on. */
function atNoon() {
  const g = useGame.getState();
  g.play();
  g.setPreferences({ fog: "normal", weather: true, sounds: 0.5, silent: false });
  g.setTimeMode("noon");
  useGame.setState({ cleanView: false });
}
const look = () => { const s = useGame.getState(); return [s.drones, s.timeMode, s.preferences.fog, s.preferences.weather, s.cleanView]; };

test("the drone show plays at night in clear air, and puts the sky and the view back", () => {
  atNoon();
  const from = useGame.getState().timeFrom;
  useGame.getState().startDrones();
  assert.deepEqual(look(), [true, "night", "clear", false, true]);
  assert.ok(useGame.getState().sky.daylight < 0.2);
  useGame.getState().endDrones();
  assert.deepEqual(look(), [false, "noon", "normal", true, false]);
  assert.deepEqual(useGame.getState().timeFrom, from);
  assert.ok(useGame.getState().sky.daylight > 0.5);
});

test("what the rider changes during the show stays", () => {
  atNoon();
  useGame.getState().startDrones();
  useGame.getState().setTimeMode("dusk");
  useGame.getState().setPreferences({ fog: "heavy" });
  useGame.getState().endDrones();
  assert.deepEqual(look(), [false, "dusk", "heavy", true, false]);
});

test("a jump or the start screen ends the show", () => {
  for (const leave of [(g) => g.requestJump({ x: 0, z: 0, yaw: 0 }), (g) => g.exit()]) {
    atNoon();
    useGame.getState().startDrones();
    leave(useGame.getState());
    assert.deepEqual(look(), [false, "noon", "normal", true, false]);
  }
});

test("the show offers its sounds only when they are off", () => {
  atNoon();
  useGame.getState().startDrones();
  assert.equal(useGame.getState().soundsOffer, false);
  useGame.getState().endDrones();
  useGame.getState().setPreferences({ sounds: 0 });
  useGame.getState().startDrones();
  assert.equal(useGame.getState().soundsOffer, true);
  useGame.getState().endDrones();
  assert.equal(useGame.getState().soundsOffer, false);
});
