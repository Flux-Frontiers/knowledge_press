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

const { airshipAt, airshipCrateAt, AIRSHIP_LENGTH, CYCLE } = require(`${process.env.FOREST_TEST_BUILD}/flyoverScript.js`);
const MAST = { x: 120, z: 40, base: 0.35, top: 40, crate: [128, 0.555, 46], crateYaw: 0.7 };
const MASTED = { ...WORLD, mast: MAST };
// The nose's tip, from the hull's center: the model's nose, turned by yaw (three.js rotation.y).
// Where it moors: under the nose, 0.8 m back from the tip and 0.9 m below it.
const nose = (p) => [p.pos[0] + Math.cos(p.yaw) * (AIRSHIP_LENGTH / 2 - 0.8), p.pos[1] + 0.0100 * AIRSHIP_LENGTH - 0.9, p.pos[2] - Math.sin(p.yaw) * (AIRSHIP_LENGTH / 2 - 0.8)];

test("the airship comes only with a mast, and not before its first arrival", () => {
  assert.equal(airshipAt(500, WORLD), null);
  assert.equal(airshipAt(5, MASTED), null);
  assert.equal(airshipCrateAt(500, WORLD), null);
});

test("moored, the airship's nose is on the mast's tip and its hull over the trees, out from the hub", () => {
  const out = Math.atan2(MAST.z, MAST.x);
  for (let k = 0; k < 40; k++) {
    for (const u of [62, 80, 100, 119]) {
      const p = airshipAt(10 + k * CYCLE + u, MASTED);
      const n = nose(p);
      assert.ok(Math.hypot(n[0] - MAST.x, n[1] - MAST.top, n[2] - MAST.z) < 1e-6, `cycle ${k} at ${u}`);
      assert.ok(p.pos[1] - 0.29 * AIRSHIP_LENGTH / 2 > WORLD.treeTop);
      // The hull lies out along a bearing within a radian of straight out from the hub.
      const b = Math.atan2(p.pos[2] - MAST.z, p.pos[0] - MAST.x);
      assert.ok(Math.abs(Math.atan2(Math.sin(b - out), Math.cos(b - out))) < 1.06);
    }
  }
});

test("the airship comes and goes on a cycle, and its crate shows only while it is moored and a while after", () => {
  for (let k = 0; k < 10; k++) {
    const t0 = 10 + k * CYCLE;
    assert.ok(airshipAt(t0 + 1, MASTED) && airshipAt(t0 + 289, MASTED));
    assert.equal(airshipAt(t0 + 291, MASTED), null);
    assert.equal(airshipCrateAt(t0 + 63, MASTED), null);
    assert.equal(airshipCrateAt(t0 + 100, MASTED).grow, 1);
    assert.deepEqual(airshipCrateAt(t0 + 100, MASTED).pos, MAST.crate);
    assert.equal(airshipCrateAt(t0 + 231, MASTED), null);
  }
});

test("leaving, the airship climbs clear of the mast and crosses the forest over the hub, above the redwood", () => {
  for (let k = 0; k < 20; k++) {
    const t0 = 10 + k * CYCLE + 60 + 60 + 15;
    let nearest = Infinity;
    for (let u = 25; u < 155; u += 1) {
      const p = airshipAt(t0 + u, MASTED);
      assert.ok(p.pos[1] - 0.29 * AIRSHIP_LENGTH / 2 > WORLD.redwoodTop, `cycle ${k} at ${u}`);
      nearest = Math.min(nearest, Math.hypot(p.pos[0], p.pos[2]));
      // its nose leads: it points the way it goes
      const q = airshipAt(t0 + u + 0.5, MASTED);
      if (q) {
        const h = Math.atan2(q.pos[2] - p.pos[2], q.pos[0] - p.pos[0]);
        assert.ok(Math.abs(Math.atan2(Math.sin(h + p.yaw), Math.cos(h + p.yaw))) < 1e-6);
      }
    }
    assert.ok(nearest < 10, `cycle ${k} passes ${nearest} m from the hub`);
    // out of sight past the forest's edge when it goes
    const last = airshipAt(t0 + 154.9, MASTED);
    assert.ok(Math.hypot(last.pos[0], last.pos[2]) > WORLD.radius + 290);
  }
});

test("the airship's numbers ForestFlyoverTests.swift checks", () => {
  const p = airshipAt(100, MASTED), q = airshipAt(260, MASTED);
  [133.59006390198286, 40.54, 50.54277777153736].forEach((v, i) => assert.ok(Math.abs(p.pos[i] - v) < 1e-9));
  assert.ok(Math.abs(p.yaw - -3.801384243135731) < 1e-9);
  [-271.3991548614961, 103.4, -117.37876310125098].forEach((v, i) => assert.ok(Math.abs(q.pos[i] - v) < 1e-9));
  assert.ok(Math.abs(q.yaw - 2.7333908849042796) < 1e-9);
});

const { airshipPassIn, airshipPassAt, AIRSHIP_SLOT, AIRSHIP_PASS } = require(`${process.env.FOREST_TEST_BUILD}/flyoverScript.js`);

test("outside its event the airship crosses high over everything, in most slots, one at a time", () => {
  const passes = Array.from({ length: 300 }, (_, k) => airshipPassIn(k, WORLD));
  const n = passes.filter(Boolean).length;
  assert.ok(n > 180 && n < 240, `${n} crossings in 300 slots`);
  passes.forEach((f, k) => {
    if (!f) return;
    assert.ok(f.start >= k * AIRSHIP_SLOT + 30 && f.start + AIRSHIP_PASS <= (k + 1) * AIRSHIP_SLOT);
    assert.ok(f.from[1] - 0.29 * AIRSHIP_LENGTH / 2 > WORLD.redwoodTop + 20 + HALF_SPAN);
  });
  const f = passes.find(Boolean);
  assert.equal(airshipPassAt(f.start - 0.01, WORLD), null);
  airshipPassAt(f.start + AIRSHIP_PASS / 2, WORLD).pos.forEach((v, i) => assert.ok(Math.abs(v - (f.from[i] + f.to[i]) / 2) < 1e-6));
});

test("the airship's first crossing is the one ForestFlyoverTests.swift checks", () => {
  const k = Array.from({ length: 10 }, (_, i) => airshipPassIn(i, WORLD)).findIndex(Boolean);
  const f = airshipPassIn(k, WORLD);
  assert.equal(k, 1);
  assert.ok(Math.abs(f.start - 718.6111603304744) < 1e-9 && Math.abs(f.yaw - -2.8504362123381974) < 1e-9);
  [542.1477943654841, 103.4, -169.5457164673143].forEach((v, i) => assert.ok(Math.abs(f.from[i] - v) < 1e-6));
  [-546.0408600268829, 103.4, 156.55465527692283].forEach((v, i) => assert.ok(Math.abs(f.to[i] - v) < 1e-6));
});

const { engineAt, flyoverSound, flyoverCue } = require(`${process.env.FOREST_TEST_BUILD}/flyoverScript.js`);

test("the engines spool down on the pad and up again to lift, as ForestFlyoverTests.swift checks", () => {
  const l = flightIn(LANDS_IN, PADDED);
  const want = [[0, 1], [20, 0.8612244897959184], [25, 0.3], [30, 0.3], [37, 0.48148148148148145], [41, 1]];
  for (const [u, e] of want) assert.ok(Math.abs(engineAt(l.start + u, PADDED) - e) < 1e-9, `${u}: ${engineAt(l.start + u, PADDED)}`);
  assert.equal(engineAt(l.start - 1, PADDED), null);
  assert.equal(engineAt(flightIn(FIRST, WORLD).start + 13, WORLD), 1);
});

test("a pass rises in pitch coming and falls going, loudest overhead", () => {
  const f = flightIn(FIRST, WORLD), ear = [0, 1.6, 0];
  const [a, b, c] = [5, 13, 20].map((u) => flyoverSound(f.start + u, WORLD, ear));
  assert.ok(a.rate > 1.1 && Math.abs(b.rate - 1) < 1e-6 && c.rate < 0.9, `${a.rate} ${b.rate} ${c.rate}`);
  assert.ok(b.level > a.level && b.level > c.level && b.cutoff > a.cutoff);
  assert.ok(Math.abs(a.level - 0.07662104098533615) < 1e-9 && Math.abs(a.rate - 1.1404524495284736) < 1e-9 && Math.abs(a.cutoff - 1074.6578073900212) < 1e-6);
  assert.equal(flyoverSound(f.start - 1, WORLD, ear), null);
  // On the pad, idling: no Doppler, the spool's low rate.
  const l = flightIn(LANDS_IN, PADDED), idle = flyoverSound(l.start + 30, PADDED, [130, 1.6, 40]);
  assert.ok(Math.abs(idle.rate - 0.72) < 1e-9 && Math.abs(idle.level - 0.3547850284090992) < 1e-9);
});

test("a landing's touchdown and crate sound once each, and only on a small step of the clock", () => {
  const down = flightIn(LANDS_IN, PADDED).start + 25;
  assert.deepEqual(flyoverCue(down - 0.01, down + 0.01, PADDED), { kind: "touchdown", at: [120, 0.35, 40] });
  assert.deepEqual(flyoverCue(down + 1.99, down + 2.01, PADDED), { kind: "crate", at: [128, 0.555, 46] });
  assert.equal(flyoverCue(down + 0.01, down + 0.02, PADDED), null);
  assert.equal(flyoverCue(down - 0.01, down + 1, PADDED), null);
  assert.equal(flyoverCue(down - 0.01, down + 0.01, WORLD), null);
});
