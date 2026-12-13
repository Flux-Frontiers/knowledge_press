import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
globalThis.window ??= { localStorage: { getItem: () => null, setItem() {} } };

test("floor litter: seeded, a quarter stone, and clear of every road and plaza", () => {
  const { getForest } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const { floorLitter } = require(`${process.env.FOREST_TEST_BUILD}/forestFloor.js`);
  const f = getForest();
  const a = floorLitter(f, "summer");
  const b = floorLitter(f, "summer");
  // The same forest gives the same litter, so the game and the Blender export agree.
  assert.deepEqual(a.grass.matrix, b.grass.matrix);
  assert.deepEqual(a.rocks.matrix, b.rocks.matrix);
  const total = a.grass.count + a.rocks.count;
  assert.ok(a.grass.count > 0 && a.rocks.count > 0);
  assert.ok(total <= f.trees.length * 24);
  const stoneShare = a.rocks.count / total;
  assert.ok(stoneShare > 0.2 && stoneShare < 0.3, `stone share ${stoneShare}`);
  for (const set of [a.grass, a.rocks]) {
    for (let i = 0; i < set.count; i++) {
      const x = set.matrix[i * 16 + 12], z = set.matrix[i * 16 + 14];
      for (const p of f.plazas) assert.ok(Math.hypot(x - p.x, z - p.z) >= p.r, "litter on a plaza");
      for (const r of f.roads) {
        const dx = r.bx - r.ax, dz = r.bz - r.az;
        const t = Math.max(0, Math.min(1, ((x - r.ax) * dx + (z - r.az) * dz) / (dx * dx + dz * dz)));
        assert.ok(Math.hypot(x - r.ax - dx * t, z - r.az - dz * t) >= 2, "litter on a road");
      }
    }
  }
  // Only the colours change with the season.
  const w = floorLitter(f, "winter");
  assert.deepEqual(w.grass.matrix, a.grass.matrix);
  assert.notDeepEqual(w.rocks.color, a.rocks.color);
});

test("fallen leaves: at most FALLEN_MAX, in falling order, flat between patches and roads, none in spring or summer", () => {
  const { getForest } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const { fallenLeaves, fallenCount, leafClusterGeometry, FALLEN_MAX } = require(`${process.env.FOREST_TEST_BUILD}/forestFloor.js`);
  const f = getForest();
  assert.equal(fallenLeaves(f, "summer").count, 0);
  assert.equal(fallenLeaves(f, "spring").count, 0);
  const a = fallenLeaves(f, "autumn");
  assert.ok(a.count > 0 && a.count <= FALLEN_MAX, `count ${a.count}`);
  assert.deepEqual(a.matrix, fallenLeaves(f, "autumn").matrix);
  for (let n = 1; n < a.count; n++) assert.ok(a.hash[n] <= a.hash[n - 1], "not in falling order");
  // Every vertex of every cluster lies above the grove patches (0.015 m) and under the roads (0.035 m).
  const p = leafClusterGeometry().getAttribute("position");
  for (let n = 0; n < a.count; n++) {
    const m = a.matrix.subarray(n * 16, n * 16 + 16);
    for (let v = 0; v < p.count; v++) {
      const y = m[1] * p.getX(v) + m[5] * p.getY(v) + m[9] * p.getZ(v) + m[13];
      assert.ok(y > 0.015 && y < 0.035, `cluster ${n} reaches y ${y}`);
    }
  }
  // The clusters lying are exactly those whose leaf the trees no longer keep (leafHash >= density).
  assert.equal(fallenCount(a.hash, 1), 0);
  assert.equal(fallenCount(a.hash, 0), a.count);
  for (const d of [0.9, 0.58, 0.1]) {
    const k = fallenCount(a.hash, d);
    assert.equal(k, a.hash.filter((h) => h >= d).length);
  }
  // Winter keeps about half of them, paler.
  const w = fallenLeaves(f, "winter");
  assert.ok(w.count > a.count * 0.4 && w.count < a.count * 0.6, `winter ${w.count} of ${a.count}`);
});
