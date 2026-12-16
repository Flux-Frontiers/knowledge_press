import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const { sim, resetSim, teleportSim, stepVehicle, forwardOf } = require(`${process.env.FOREST_TEST_BUILD}/sim.js`);
const input = require(`${process.env.FOREST_TEST_BUILD}/input.js`);
const { readPreferences, systemReadingSize } = require(`${process.env.FOREST_TEST_BUILD}/preferences.js`);
const empty = { spawn: { x: 0, z: 0, yaw: 0 }, worldRadius: 1000, trees: [], obstacles: [], grid: new Map(), cell: 16 };
function drive(seconds, throttle, steer = 0, options = {}, hz = 60) {
  for (let i = 0; i < seconds * hz; i++) stepVehicle(empty, throttle, steer, false, 1 / hz, options);
}

test("forward, reverse and turn-in-place follow the chase camera convention", () => {
  resetSim(empty);
  drive(1, 1);
  assert.ok(sim.z < -1.5);
  resetSim(empty);
  drive(1, -1);
  assert.ok(sim.z > 1);
  resetSim(empty);
  drive(1, 0, 1);
  assert.ok(forwardOf(sim.yaw).x < -0.5, "A turns left even while stopped");
  assert.equal(sim.x, 0);
  resetSim(empty);
  drive(1, 0, -1);
  assert.ok(forwardOf(sim.yaw).x > 0.5, "D turns right");
  // Reversing does not flip the steering: D still turns the nose right.
  resetSim(empty);
  drive(1, -1, -1);
  assert.ok(forwardOf(sim.yaw).x > 0.3, "D turns right while reversing");
  resetSim(empty);
  drive(1, -1, 1);
  assert.ok(forwardOf(sim.yaw).x < -0.3, "A turns left while reversing");
});

test("a mostly sideways push on the stick turns without creeping forward or back", () => {
  const { stickAxes } = input;
  assert.deepEqual(stickAxes(1, 0.2), { throttle: 0, steer: -1 });
  assert.deepEqual(stickAxes(-0.9, -0.3), { throttle: 0, steer: 0.9 });
  assert.equal(stickAxes(0.5, 0.5).throttle, -0.5);
  assert.equal(stickAxes(0, -1).throttle, 1);
  assert.deepEqual(stickAxes(0.05, 0.05), { throttle: 0, steer: 0 });
});

test("brake overrides held throttle and stops without reversing", () => {
  resetSim(empty);
  drive(3, 1, 0, { pace: "brisk" });
  assert.ok(sim.speed > 8);
  drive(0.7, 1, 0, { brake: true, pace: "brisk" });
  assert.equal(sim.speed, 0);
  drive(1, 1, 0, { brake: true, pace: "brisk" });
  assert.equal(sim.speed, 0);
});

test("release stops promptly; gentle mode is slower than brisk mode", () => {
  resetSim(empty);
  drive(3, 1);
  const gentle = sim.speed;
  assert.ok(gentle <= 4.5, `gentle tops out at ${gentle.toFixed(2)} m/s`);
  drive(1.5, 0);
  assert.equal(sim.speed, 0);
  resetSim(empty);
  drive(3, 1, 0, { pace: "brisk" });
  assert.ok(sim.speed > gentle * 1.5);
});

test("handling is stable at 30 and 120 fps", () => {
  resetSim(empty);
  drive(2, 1, 0.6, {}, 30);
  const slow = { ...sim };
  resetSim(empty);
  drive(2, 1, 0.6, {}, 120);
  assert.ok(Math.hypot(sim.x - slow.x, sim.z - slow.z) < 0.02);
  assert.ok(Math.abs(sim.yaw - slow.yaw) < 0.01);
});

test("trunk collision resolves even at its exact centre; world edge contains the cart", () => {
  resetSim(empty);
  const forest = { ...empty, trees: [{ x: 0, z: 0, trunkRadius: 1 }], grid: new Map([["0:0", [0]]]) };
  stepVehicle(forest, 0, 0, false, 1 / 60);
  assert.ok(Math.hypot(sim.x, sim.z) >= 2.049);
  teleportSim(1001, 0, 0);
  stepVehicle(empty, 0, 0, false, 1 / 60);
  assert.ok(Math.hypot(sim.x, sim.z) <= 1000);
});

test("a trunk the timeline has not reached yet does not stop the cart", () => {
  const forest = { ...empty, trees: [{ x: 0, z: 0, trunkRadius: 1, book: { year: 1900 } }], grid: new Map([["0:0", [0]]]) };
  resetSim(empty);
  stepVehicle(forest, 0, 0, false, 1 / 60, { year: 1800 });
  assert.ok(Math.hypot(sim.x, sim.z) < 0.01);
  stepVehicle(forest, 0, 0, false, 1 / 60, { year: 1900 });
  assert.ok(Math.hypot(sim.x, sim.z) >= 2.049);
});

test("input reset clears held keyboard, touch axes, look and interaction edges", () => {
  input.setInjectedKeys(["KeyW", "Space", "KeyE"]);
  let actions = input.sampleActions();
  assert.equal(actions.throttle, 1);
  assert.equal(actions.brake, true);
  assert.equal(actions.interact, true);
  assert.equal(input.sampleActions().interact, false);
  input.setTouchAxes(1, 1);
  input.setDragging(true);
  input.addDragLook(12, -4);
  input.addDragLook(3, 1);
  const dragged = input.sampleActions();
  assert.deepEqual([dragged.dragX, dragged.dragY, dragged.dragging], [15, -3, true], "a drag adds up between frames");
  assert.deepEqual([input.sampleActions().dragX, input.sampleActions().dragY], [0, 0], "and is used once");
  input.addDragLook(5, 5);
  input.resetInput();
  assert.deepEqual(input.sampleActions(), { throttle: 0, steer: 0, boost: false, brake: false, interact: false, interactDown: false, pitch: 0, look: 0, dragX: 0, dragY: 0, dragging: false });
  // Up/Down look; only W/S drive.
  input.setInjectedKeys(["ArrowUp"]);
  let look = input.sampleActions();
  assert.equal(look.pitch, 1);
  assert.equal(look.throttle, 0);
  input.setInjectedKeys(["ArrowDown", "KeyW"]);
  look = input.sampleActions();
  assert.equal(look.pitch, -1);
  assert.equal(look.throttle, 1);
  // Left/Right look; only A/D steer.
  input.setInjectedKeys(["ArrowLeft"]);
  look = input.sampleActions();
  assert.equal(look.look, 1);
  assert.equal(look.steer, 0);
  input.setInjectedKeys(["ArrowRight", "KeyA"]);
  look = input.sampleActions();
  assert.equal(look.look, -1);
  assert.equal(look.steer, 1);
  input.resetInput();
  input.setInjectedKeys(["Space"]);
  assert.equal(input.sampleActions().interact, false, "Space never collects a book");
  input.resetInput();
});

test("the camera steps through four views and comes back, leaving the Wheel's view to the Exhibits list", () => {
  const { nextCamera, CAMERA_NAME } = require(`${process.env.FOREST_TEST_BUILD}/preferences.js`);
  const seen = ["cart"];
  for (let i = 0; i < 4; i++) seen.push(nextCamera(seen.at(-1)));
  assert.deepEqual(seen, ["cart", "follow", "high", "god", "cart"]);
  for (const view of seen) assert.ok(CAMERA_NAME[view]);
  // From the Wheel's view, C goes on behind the cart.
  assert.equal(nextCamera("wheel"), "follow");
});

test("shadows start off, undergrowth and wind start on, and a saved choice is kept", () => {
  assert.equal(readPreferences().shadows, false);
  assert.equal(readPreferences().undergrowth, true);
  assert.equal(readPreferences().motion, true);
  assert.equal(readPreferences({ detail: true }).shadows, false, "the old setting no longer turns shadows on");
  assert.equal(readPreferences({ shadows: true }).shadows, true);
  assert.equal(readPreferences({ undergrowth: false }).undergrowth, false);
  assert.equal(readPreferences({ motion: false }).motion, false);
});

test("old or malformed preferences have usable defaults and bounded sensitivity", () => {
  assert.equal(readPreferences().pace, "gentle");
  assert.equal(readPreferences({ sensitivity: NaN }).sensitivity, 1);
  assert.equal(readPreferences({ sensitivity: 100 }).sensitivity, 1.5);
  assert.equal(readPreferences({ pace: "unknown", camera: "unknown" }).camera, "follow");
  // A saved god's-eye view survives a reload.
  assert.equal(readPreferences({ camera: "god" }).camera, "god");
  assert.equal(readPreferences({ camera: "cart" }).camera, "cart");
  assert.equal(readPreferences({}).leaves, "medium");
  assert.equal(readPreferences({ leaves: "bogus" }).leaves, "medium");
  assert.equal(readPreferences({ leaves: "ultra" }).leaves, "ultra");
  assert.equal(readPreferences({}).stats, false);
  assert.equal(readPreferences({}).silent, false);
  assert.equal(readPreferences({ silent: true }).silent, true);
  assert.equal(readPreferences({ motion: false }).motion, false);
});

test("blur and visibility clear controls; binding can be cleaned up and mounted again", () => {
  const previous = { window: globalThis.window, document: globalThis.document, HTMLElement: globalThis.HTMLElement };
  class Element extends EventTarget { closest() { return null; } }
  class Surface extends Element {
    count = 0;
    addEventListener(...args) { this.count++; super.addEventListener(...args); }
    removeEventListener(...args) { this.count--; super.removeEventListener(...args); }
  }
  globalThis.HTMLElement = Element;
  globalThis.window = new Surface();
  globalThis.document = new Surface();
  const press = () => {
    const event = new Event("keydown");
    Object.assign(event, { code: "KeyW" });
    window.dispatchEvent(event);
  };
  try {
    for (let mount = 0; mount < 2; mount++) {
      const cleanup = input.bindInput();
      press();
      assert.equal(input.sampleActions().throttle, 1);
      window.dispatchEvent(new Event("blur"));
      assert.equal(input.sampleActions().throttle, 0);
      press();
      document.hidden = true;
      document.dispatchEvent(new Event("visibilitychange"));
      assert.equal(input.sampleActions().throttle, 0);
      cleanup();
      assert.equal(document.count + window.count, 0, "no leaked listeners");
    }
  } finally {
    Object.assign(globalThis, previous);
  }
});

test("the reader starts at the system's text size on touch, medium elsewhere", () => {
  // iOS Dynamic Type body sizes: 14-15 small, 16-17 (the default) medium, 19-21 large, 23 and up larger.
  assert.deepEqual([14, 15, 16, 17, 19, 21, 23, 28, 53].map((px) => systemReadingSize(px)),
    ["small", "small", "medium", "medium", "large", "large", "larger", "larger", "larger"]);
  assert.equal(readPreferences().readingSize, "medium", "no document (and no touch): medium");
  assert.equal(readPreferences({ readingSize: "small" }).readingSize, "small", "a chosen size is kept");
});
