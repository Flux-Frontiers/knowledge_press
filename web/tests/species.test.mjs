import { test } from "node:test";
import assert from "node:assert/strict";
import { existsSync } from "node:fs";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);

test("every catalog genre maps to a species on purpose, and every species has its bark", () => {
  const { SPECIES, speciesFor } = require(`${process.env.FOREST_TEST_BUILD}/species.js`);
  const { GENRE_ORDER } = require(`${process.env.FOREST_TEST_BUILD}/catalog.js`);
  const src = require("node:fs").readFileSync("src/game/species.ts", "utf8");
  // A new genre silently falls back to chestnut; make adding it to the table a conscious step.
  for (const genre of GENRE_ORDER) assert.ok(src.includes(`"${genre}"`) || src.includes(`\n  ${genre}:`), `unmapped genre ${genre}`);
  for (const genre of GENRE_ORDER) assert.ok(speciesFor(genre) >= 0);
  for (const s of SPECIES) {
    for (const map of ["color", "normal"]) assert.ok(existsSync(`public/textures/bark/${s.name}_${map}.jpg`), `${s.name}_${map}.jpg`);
  }
});

test("each grove is one render chunk: one species, its trees' bark, a contiguous leaf range", () => {
  globalThis.window ??= { localStorage: { getItem: () => null, setItem() {} } };
  const { getForest } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const { speciesFor } = require(`${process.env.FOREST_TEST_BUILD}/species.js`);
  const forest = getForest();
  assert.equal(forest.chunks.length, forest.groves.length);
  const used = forest.chunks.map(() => 0);
  for (const t of forest.trees) {
    const chunk = forest.chunks[t.chunk];
    assert.equal(t.species, speciesFor(t.book.genre));
    assert.equal(chunk.species, t.species, `${t.book.slug}: grove species differs`);
    assert.equal(chunk.genre, t.book.genre);
    assert.ok(t.woodStart + t.woodCount <= chunk.bark.count);
    assert.ok(t.leafStart >= chunk.leafStart && t.leafStart + t.leafCount <= chunk.leafStart + chunk.leafCount);
    // The chunk's radius must hold the trunk, or distance culling could drop a visible tree.
    assert.ok(Math.hypot(t.x - chunk.x, t.z - chunk.z) < chunk.radius);
    used[t.chunk] += t.woodCount;
  }
  assert.deepEqual(used, forest.chunks.map((c) => c.bark.count));
  assert.equal(forest.chunks.reduce((a, c) => a + c.leafCount, 0), forest.leaves.count);
  for (let i = 0; i < forest.leaves.count; i++) {
    assert.equal(forest.leaves.species[i], forest.trees[forest.leaves.treeIndex[i]].species);
  }
});


test("leaf outlines are closed, mirror-symmetric and have real area", () => {
  const { SPECIES, leafOutline } = require(`${process.env.FOREST_TEST_BUILD}/species.js`);
  const area = (pts) => Math.abs(pts.reduce((a, [x, y], i) => { const [u, v] = pts[(i + 1) % pts.length]; return a + x * v - u * y; }, 0)) / 2;
  const areas = {};
  for (const s of SPECIES) {
    const pts = leafOutline(s.leaf);
    assert.ok(pts.length >= 8, `${s.name}: ${pts.length} points`);
    assert.ok(pts.every(([x, y]) => Math.abs(x) <= 2 && Math.abs(y) <= 1.05), `${s.name}: outline out of bounds`);
    const maxX = Math.max(...pts.map((p) => p[0])), minX = Math.min(...pts.map((p) => p[0]));
    assert.ok(Math.abs(maxX + minX) < 1e-6, `${s.name}: not symmetric`);
    areas[s.name] = area(pts);
  }
  // A lone needle is ~0.2 of a chestnut leaf; the larch's rosette should hold its own.
  assert.ok(areas.larch > 0.5 * areas.chestnut, `larch ${areas.larch} vs chestnut ${areas.chestnut}`);
});

test("species habits mirror kg_utils.viz3d.SPECIES (tests/fixtures/species_table.json)", () => {
  // The fixture is kg_utils' scripts/species_table.py output; regenerate it when the Python changes.
  const { SPECIES } = require(`${process.env.FOREST_TEST_BUILD}/species.js`);
  const py = JSON.parse(require("node:fs").readFileSync("tests/fixtures/species_table.json", "utf8"));
  const pyName = { clearBole: "clear_bole", pipeExp: "pipe_exponent" };
  // kg_utils keeps species this forest no longer grows; every species here must be there.
  for (const s of SPECIES) assert.ok(py[s.name], `${s.name} is not in kg_utils`);
  for (const s of SPECIES) {
    const p = py[s.name];
    // The web trunk always rises plumb; a Python species without it would grow differently here.
    assert.equal(p.plumb_trunk, true, `${s.name}: plumb_trunk`);
    const webFields = Object.keys(s.habit).map((k) => pyName[k] ?? k).sort();
    assert.deepEqual(webFields, Object.keys(p).filter((k) => k !== "plumb_trunk").sort(), `${s.name}: habit fields`);
    for (const [k, v] of Object.entries(s.habit)) assert.equal(v, p[pyName[k] ?? k], `${s.name}.${k}: web ${v}, kg_utils ${p[pyName[k] ?? k]}`);
  }
});

test("genre map and leaf outlines mirror gutenberg_kg (tests/fixtures/forest_table.json)", () => {
  // The fixture is gutenberg_kg's scripts/forest_table.py output; regenerate it when the Python changes.
  const { SPECIES, GENRE_SPECIES, speciesFor } = require(`${process.env.FOREST_TEST_BUILD}/species.js`);
  const py = JSON.parse(require("node:fs").readFileSync("tests/fixtures/forest_table.json", "utf8"));
  assert.deepEqual(GENRE_SPECIES, py.genre_species, "genre map differs from gutenberg_kg");
  assert.equal(SPECIES[speciesFor("no-such-genre")].name, py.default_species, "default species");
  // gutenberg_kg keeps the leaves of species this forest no longer grows.
  for (const s of SPECIES) assert.ok(py.leaves[s.name], `${s.name} has no leaf in gutenberg_kg`);
  for (const s of SPECIES) {
    const p = py.leaves[s.name];
    assert.equal(s.leaf.shape, p.shape, `${s.name}: leaf shape`);
    if (p.shape === "ovate") { assert.equal(s.leaf.width, p.width, `${s.name}: leaf width`); continue; }
    assert.equal(s.leaf.smooth, p.smooth, `${s.name}: smooth`);
    assert.equal(s.leaf.half.length, p.half.length, `${s.name}: outline points`);
    // Math.sin and NumPy's sin may differ in the last bit; anything larger is a real difference.
    s.leaf.half.forEach(([x, y], i) => {
      assert.ok(Math.abs(x - p.half[i][0]) < 1e-12 && Math.abs(y - p.half[i][1]) < 1e-12, `${s.name}: point ${i} web [${x}, ${y}], gutenberg_kg [${p.half[i]}]`);
    });
  }
});
