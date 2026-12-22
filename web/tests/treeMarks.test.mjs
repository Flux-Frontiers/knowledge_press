import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const game = (name) => require(`${process.env.FOREST_TEST_BUILD}/${name}.js`);

const marks = game("treeMarks");
const { keptLeaves, leafHash, leafOrder } = game("leafLod");
const { SEASONS } = game("seasons");
const { SPECIES } = game("species");

test("a search marks what it finds and dims the rest; a portrait hides the rest", () => {
  const read = (match, portrait) => {
    const out = new Uint8Array(4);
    marks.writeMarks(out, match, portrait);
    // As the shader reads a normalized byte.
    return [...out].map((v) => Math.floor((v / 255) * 3 + 0.5));
  };
  const { MARK_NONE: none, MARK_FOUND: found, MARK_DIM: dim, MARK_HIDDEN: hidden } = marks;
  assert.deepEqual(read(null, false), [none, none, none, none]);
  assert.deepEqual(read(new Set([1, 3]), false), [dim, found, dim, found]);
  assert.deepEqual(read(new Set(), false), [dim, dim, dim, dim]);
  assert.deepEqual(read(new Set([2]), true), [hidden, hidden, found, hidden]);
});

test("the slots below the cutoff are exactly the leaves the season keeps", () => {
  const start = 1000, order = leafOrder(start, 700);
  for (const density of [0, 0.05, 0.5, 0.7, 0.998, 0.999, 1]) {
    const cut = keptLeaves(order, start, density);
    order.forEach((leaf, slot) => assert.equal(slot < cut, density >= 0.999 || leafHash(start + leaf) < density, `slot ${slot} at ${density}`));
  }
  assert.equal(keptLeaves(leafOrder(0, 0), 0, 0.5), 0);
});

test("a found leaf's color is three's offsetHSL, for every leaf color there is", async () => {
  const { Color } = await import("three");
  // TREE_MARK_GLSL's foundLeaf itself, run a channel at a time.
  const source = marks.TREE_MARK_GLSL.slice(marks.TREE_MARK_GLSL.indexOf("vec3 foundLeaf"));
  const body = source.slice(source.indexOf("{") + 1, source.lastIndexOf("}"))
    .replace(/\bfloat /g, "const ").replace(/\b(max|min|abs)\(/g, "Math.$1(");
  const channel = new Function("c", "k", body.replace("Math.min(c + ", "Math.min(c[k] + ").replace("(c - light)", "(c[k] - light)"));
  const leaves = [];
  for (const s of Object.values(SEASONS)) {
    leaves.push(...s.evergreen.map((h) => new Color(h)));
    for (const sp of SPECIES) leaves.push(...s.foliage.map((h) => new Color(h).offsetHSL(...sp.foliageShift)), ...(sp.seasonFoliage?.[s.name] ?? []).map((h) => new Color(h)));
  }
  for (const c of leaves) {
    const want = c.clone().offsetHSL(0, marks.FOUND_SATURATION, marks.FOUND_LIGHTNESS);
    for (const k of ["r", "g", "b"]) assert.ok(Math.abs(channel(c, k) - want[k]) < 1e-6, `${c.getHexString()} ${k}`);
  }
});
