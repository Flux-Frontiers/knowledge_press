import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const { flightIn, flyoverAt, crateAt, unit, SLOT, DURATION, HALF_SPAN, LANDING } = require(`${process.env.FOREST_TEST_BUILD}/flyoverScript.js`);

const WORLD = { radius: 268, redwoodTop: 63.4, treeTop: 30 };
// The pinned numbers, which ForestFlyoverTests.swift checks too.
const FIRST = 2, Y1 = 83.4, LANDS_IN = 4, L_START = 1010.3952228936832, L_YAW = -3.1993550744665473, L_OUT = -0.16667143968014214;
const flights = Array.from({ length: 400 }, (_, k) => flightIn(k, WORLD));

test("the first slot is empty, and more than half the others hold a flight", () => {
  assert.equal(flightIn(0, WORLD), null);
  assert.equal(flyoverAt(10, WORLD), null);
  const n = flights.filter(Boolean).length;
  assert.ok(n > 200 && n < 260, `${n} flights in 400 slots`);
});

test("a flight starts and ends inside its own slot", () => {
  flights.forEach((f, k) => {
    if (!f) return;
    assert.ok(f.start >= k * SLOT && f.start + DURATION <= (k + 1) * SLOT, `slot ${k}`);
  });
});

test("every flight clears what it passes over, and stays level", () => {
  for (const f of flights.filter(Boolean)) {
    assert.equal(f.from[1], f.to[1]);
    // The line's closest approach to the hub.
    const [ax, , az] = f.from, [bx, , bz] = f.to;
    const dx = bx - ax, dz = bz - az;
    const near = Math.abs(ax * dz - az * dx) / Math.hypot(dx, dz);
    const top = near < HALF_SPAN + 40 ? WORLD.redwoodTop : WORLD.treeTop;
    assert.ok(f.from[1] >= top + 20, `${f.from[1]} m over ${top} m`);
    assert.ok(f.from[1] <= 80 || f.from[1] === WORLD.redwoodTop + 20);
  }
});

test("it starts and ends beyond the forest's edge", () => {
  for (const f of flights.filter(Boolean)) {
    assert.ok(Math.hypot(f.from[0], f.from[2]) > WORLD.radius + 150);
    assert.ok(Math.hypot(f.to[0], f.to[2]) > WORLD.radius + 150);
  }
});

test("the pose runs from one end to the other, and the nose points along the line", () => {
  const f = flights.find(Boolean);
  const start = flyoverAt(f.start, WORLD), end = flyoverAt(f.start + DURATION, WORLD);
  start.pos.forEach((v, i) => assert.ok(Math.abs(v - f.from[i]) < 1e-6));
  end.pos.forEach((v, i) => assert.ok(Math.abs(v - f.to[i]) < 1e-6));
  // three.js turns +x by yaw about y to (cos yaw, 0, -sin yaw).
  const len = Math.hypot(f.to[0] - f.from[0], f.to[2] - f.from[2]);
  assert.ok(Math.abs(Math.cos(f.yaw) - (f.to[0] - f.from[0]) / len) < 1e-9);
  assert.ok(Math.abs(-Math.sin(f.yaw) - (f.to[2] - f.from[2]) / len) < 1e-9);
  assert.equal(flyoverAt(f.start - 0.01, WORLD), null);
});

test("the hash and the first flight are the numbers ForestFlyoverTests.swift checks", () => {
  assert.equal(unit(1, 0), 0.6674687939230353);
  assert.equal(unit(7, 3), 0.8313332649413496);
  assert.equal(unit(123456, 4), 0.4406082942150533);
  const f = flightIn(FIRST, WORLD);
  assert.ok(Math.abs(f.start - 512.1971094552428) < 1e-9);
  assert.ok(Math.abs(f.from[1] - Y1) < 1e-9);
  const l = flightIn(LANDS_IN, PADDED);
  assert.ok(Math.abs(l.start - L_START) < 1e-9);
  assert.ok(Math.abs(l.yaw - L_YAW) < 1e-9 && Math.abs(l.landing.outYaw - L_OUT) < 1e-9);
});

const PAD = { x: 120, z: 40, top: 0.35, crate: [128, 0.555, 46], crateYaw: 0.7 };
const PADDED = { ...WORLD, pad: PAD };
const padded = Array.from({ length: 400 }, (_, k) => flightIn(k, PADDED));
const landings = padded.filter((f) => f?.landing);

test("about one flight in four lands, none without a pad, and the slot after a landing is empty", () => {
  assert.equal(flights.filter((f) => f?.landing).length, 0);
  const n = padded.filter(Boolean).length;
  assert.ok(landings.length > n * 0.15 && landings.length < n * 0.35, `${landings.length} of ${n}`);
  padded.forEach((f, k) => {
    if (!f) return;
    const slots = f.landing ? 2 : 1;
    assert.ok(f.start >= k * SLOT && f.start + f.duration <= (k + slots) * SLOT, `slot ${k}`);
    if (f.landing) assert.equal(flightIn(k + 1, PADDED), null, `after ${k}`);
  });
});

test("a landing comes in high, stops on the pad, and leaves high", () => {
  for (const f of landings) {
    const at = (u) => flyoverAt(f.start + u, PADDED);
    at(0).pos.forEach((v, i) => assert.ok(Math.abs(v - f.from[i]) < 1e-6));
    at(f.duration).pos.forEach((v, i) => assert.ok(Math.abs(v - f.to[i]) < 1e-6));
    // On the pad, its belly on the pad's top, for the dwell.
    const down = at(30).pos;
    assert.deepEqual(down, f.landing.at);
    assert.ok(Math.abs(down[1] - f.landing.at[1]) < 1e-9 && f.landing.at[1] > PAD.top);
    for (let u = 0; u <= f.duration; u += 0.25) {
      const p = at(u).pos, off = Math.hypot(p[0] - PAD.x, p[2] - PAD.z);
      // Off the pad's glade it stays over the book trees.
      if (off > 16) assert.ok(p[1] >= WORLD.treeTop + 8 - 1e-9, `${p[1]} m at ${off} m out`);
    }
    // In, the nose points from the far point toward the pad; out, from the pad to the far point.
    const nose = (yaw) => [Math.cos(yaw), -Math.sin(yaw)];
    const [ix, iz] = nose(at(1).yaw), [ox, oz] = nose(at(f.duration - 1).yaw);
    const dIn = Math.hypot(PAD.x - f.from[0], PAD.z - f.from[2]), dOut = Math.hypot(f.to[0] - PAD.x, f.to[2] - PAD.z);
    assert.ok(Math.abs(ix - (PAD.x - f.from[0]) / dIn) < 1e-9 && Math.abs(iz - (PAD.z - f.from[2]) / dIn) < 1e-9);
    assert.ok(Math.abs(ox - (f.to[0] - PAD.x) / dOut) < 1e-9 && Math.abs(oz - (f.to[2] - PAD.z) / dOut) < 1e-9);
  }
});

test("the crate shows after the touchdown and goes a while after the craft does", () => {
  assert.equal(crateAt(1000, WORLD), null);
  const f = landings[0];
  assert.equal(crateAt(f.start + 26, PADDED), null);
  const c = crateAt(f.start + 30, PADDED);
  assert.deepEqual(c.pos, PAD.crate);
  assert.equal(c.yaw, PAD.crateYaw);
  assert.equal(c.grow, 1);
  assert.equal(crateAt(f.start + f.duration + 10, PADDED).grow, 1);
  assert.equal(crateAt(f.start + f.duration + 25, PADDED), null);
  for (let t = 0; t < 400 * SLOT; t += 0.5) {
    const b = crateAt(t, PADDED);
    if (b) assert.ok(b.grow >= 0 && b.grow <= 1);
  }
});
