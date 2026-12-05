import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const { flattenSprays, SPRAY_CLEARANCE, sprayLift, growSpray, leafArea, SPRAY_HABITS, SPRAY_MAX, sprayLeafSize, sprayTwigMesh, sprayVariant } = require(`${process.env.FOREST_TEST_BUILD}/twigSpray.js`);
const { SPECIES } = require(`${process.env.FOREST_TEST_BUILD}/species.js`);

const names = SPECIES.map((s) => s.name);
/** The stalk end of leaf `i`: its centre, back along its blade by its half-length. */
function stalk(p, i) {
  const [x, y, z, w] = p.quat.subarray(i * 4, i * 4 + 4);
  // The quaternion's y axis.
  const d = [2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x)];
  const s = p.scale[i * 3 + 1];
  return [p.pos[i * 3] - d[0] * s, p.pos[i * 3 + 1] - d[1] * s, p.pos[i * 3 + 2] - d[2] * s];
}
/** Distance from a point to the nearest twig segment. */
function toTwig(p, pt) {
  let best = Infinity;
  for (let k = 0; k < p.twigCount; k++) {
    const a = p.twigs.subarray(k * 8, k * 8 + 3), b = p.twigs.subarray(k * 8 + 4, k * 8 + 7);
    const ab = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], ap = [pt[0] - a[0], pt[1] - a[1], pt[2] - a[2]];
    const t = Math.max(0, Math.min(1, (ap[0] * ab[0] + ap[1] * ab[1] + ap[2] * ab[2]) / (ab[0] ** 2 + ab[1] ** 2 + ab[2] ** 2)));
    best = Math.min(best, Math.hypot(ap[0] - ab[0] * t, ap[1] - ab[1] * t, ap[2] - ab[2] * t));
  }
  return best;
}

test("every species has a spray habit, and grows exactly the leaves asked for", () => {
  assert.deepEqual(Object.keys(SPRAY_HABITS).sort(), [...names].sort());
  for (const name of names) {
    for (const n of [1, 2, 3, 7, 64, 129, 500]) {
      const p = growSpray(name, 0, n);
      assert.equal(p.count, n, `${name} at ${n}`);
      assert.equal(p.pos.length, n * 3);
      assert.equal(p.quat.length, n * 4);
      assert.equal(p.scale.length, n * 3);
      assert.equal(p.shade.length, n);
      assert.equal(p.twigs.length, p.twigCount * 8);
      for (const a of [p.pos, p.quat, p.scale, p.twigs]) assert.ok(a.every(Number.isFinite), `${name} at ${n} has a NaN`);
    }
  }
  assert.equal(growSpray("oak", 0, 1e6).count, SPRAY_MAX);
});

test("a spray is the same every time, and its variants differ", () => {
  const a = growSpray("maple", 2, 96), b = growSpray("maple", 2, 96);
  assert.deepEqual(a.pos, b.pos);
  assert.notDeepEqual(growSpray("maple", 3, 96).pos, a.pos);
});

test("every leaf is a unit rotation hung by its stalk on a twig, inside the spray's radius", () => {
  for (const name of names) {
    const p = growSpray(name, 1, 200);
    for (let i = 0; i < p.count; i++) {
      const q = p.quat.subarray(i * 4, i * 4 + 4);
      assert.ok(Math.abs(Math.hypot(...q) - 1) < 1e-4, `${name} leaf ${i} quaternion`);
      assert.ok(toTwig(p, stalk(p, i)) < 1e-3, `${name} leaf ${i} hangs off the wood`);
      assert.ok(Math.hypot(p.pos[i * 3], p.pos[i * 3 + 1], p.pos[i * 3 + 2]) <= p.radius);
    }
    // The main twig starts at the passage leaf's own stalk.
    assert.deepEqual([...p.twigs.subarray(0, 3)], [0, -1, 0]);
  }
});

test("more leaves are smaller leaves at the same cover", () => {
  for (const name of names) {
    assert.ok(sprayLeafSize(name, 512) < sprayLeafSize(name, 128));
    // Past the size cap, the leaf area a spray carries does not depend on the count.
    const cover = (n) => n * leafArea(name) * sprayLeafSize(name, n) ** 2;
    assert.ok(Math.abs(cover(256) / cover(1024) - 1) < 1e-9, name);
  }
});

test("any prefix of a spray is spread along it, not bunched at one end", () => {
  const p = growSpray("oak", 0, 256);
  const mean = (n) => { let y = 0; for (let i = 0; i < n; i++) y += p.pos[i * 3 + 1]; return y / n; };
  const whole = mean(256);
  for (const n of [16, 32, 64, 128]) assert.ok(Math.abs(mean(n) - whole) < 0.2, `first ${n} leaves sit at ${mean(n)}, the spray at ${whole}`);
});

test("flattening places each spray in its passage leaf's frame, rank-major", () => {
  // Two passage leaves: one at the origin unturned, one moved, scaled and turned a quarter about z.
  const h = Math.SQRT1_2;
  const leaves = { pos: [0, 0, 0, 10, 5, -3], quat: [0, 0, 0, 1, 0, 0, h, h], scale: [0.3, 0.5, 0.05, 0.6, 2, 0.1], tint: [3, 6] };
  const protos = [0, 1, 2].map((v) => growSpray("birch", v, 40));
  const flat = flattenSprays(leaves, 0, 2, protos, undefined, 1, null);
  assert.equal(flat.count, 80);
  assert.equal(flat.sprays, 2);
  assert.deepEqual([...flat.parent.subarray(0, 4)], [0, 1, 0, 1]);
  assert.deepEqual([...flat.tint.subarray(0, 2)], [3, 6]);
  const near = (a, b, msg) => assert.ok(Math.abs(a - b) < 1e-4, `${msg}: ${a} vs ${b}`);
  for (let r = 0; r < 40; r++) {
    const p0 = protos[sprayVariant(0, 3)], p1 = protos[sprayVariant(1, 3)];
    // Unturned: the prototype, scaled by the leaf's half-length.
    for (let a = 0; a < 3; a++) near(flat.pos[(r * 2) * 3 + a], p0.pos[r * 3 + a] * 0.5, "leaf 0 position");
    near(flat.scale[(r * 2) * 3 + 1], p0.scale[r * 3 + 1] * 0.5, "leaf 0 scale");
    // A quarter turn about z sends (x, y, z) to (-y, x, z).
    const o = (r * 2 + 1) * 3;
    near(flat.pos[o], 10 - p1.pos[r * 3 + 1] * 2, "leaf 1 x");
    near(flat.pos[o + 1], 5 + p1.pos[r * 3] * 2, "leaf 1 y");
    near(flat.pos[o + 2], -3 + p1.pos[r * 3 + 2] * 2, "leaf 1 z");
    near(Math.hypot(...flat.quat.subarray((r * 2 + 1) * 4, (r * 2 + 1) * 4 + 4)), 1, "leaf 1 quaternion");
  }
  assert.equal(flat.twigCount, protos[sprayVariant(0, 3)].twigCount + protos[sprayVariant(1, 3)].twigCount);
  // `keep` drops a passage and its spray; `reach` scales the rest about the leaf's centre.
  const one = flattenSprays(leaves, 0, 2, protos, (i) => i === 1, 2, null);
  assert.equal(one.count, 40);
  assert.ok(one.parent.every((p) => p === 1));
  near(one.pos[0] - 10, (flat.pos[3] - 10) * 2, "reach");
  assert.throws(() => flattenSprays(leaves, 0, 2, [protos[0], growSpray("birch", 1, 41)]));
});

test("variants are fixed by the leaf and use the whole range", () => {
  const seen = new Set();
  for (let i = 0; i < 500; i++) {
    assert.equal(sprayVariant(i, 8), sprayVariant(i, 8));
    seen.add(sprayVariant(i, 8));
  }
  assert.equal(seen.size, 8);
  assert.equal(sprayVariant(123, 0), 0);
});

test("the twig mesh is one closed-seam prism a segment", () => {
  const p = growSpray("willow", 0, 64);
  const m = sprayTwigMesh(p.twigs, 3);
  assert.equal(m.pos.length, p.twigCount * 8 * 3);
  assert.equal(m.index.length, p.twigCount * 18);
  assert.ok(Math.max(...m.index) < m.pos.length / 3);
  assert.ok(m.pos.every(Number.isFinite) && m.normal.every(Number.isFinite));
});

test("a hanging spray on a low limb is raised just clear of the ground, and a high one is left alone", () => {
  const protos = [growSpray("willow", 0, 96)];
  const leaves = { pos: [0, 0.4, 0, 0, 9, 0], quat: [0, 0, 0, 1, 0, 0, 0, 1], scale: [0.3, 0.5, 0.05, 0.3, 0.5, 0.05], tint: [0, 0] };
  const lowest = (f, parent) => {
    let y = Infinity;
    for (let i = 0; i < f.count; i++) if (f.parent[i] === parent) y = Math.min(y, f.pos[i * 3 + 1] - f.scale[i * 3 + 1]);
    for (let k = 0; k < f.twigCount * 2; k++) if ((k < protos[0].twigCount * 2) === (parent === 0)) y = Math.min(y, f.twigs[k * 4 + 1]);
    return y;
  };
  const free = flattenSprays(leaves, 0, 2, protos, undefined, 1.5, null);
  assert.ok(lowest(free, 0) < 0, "the fixture's low spray should dip under the ground when left to hang");
  const held = flattenSprays(leaves, 0, 2, protos, undefined, 1.5);
  assert.ok(Math.abs(lowest(held, 0) - SPRAY_CLEARANCE) < 1e-4, `lowest point ${lowest(held, 0)}`);
  assert.equal(lowest(held, 1), lowest(free, 1));
  assert.equal(sprayLift(protos[0], 9, leaves.quat, 4, 0.75), 0);
});
