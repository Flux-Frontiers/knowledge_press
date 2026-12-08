import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
const require = createRequire(import.meta.url);

const { fenceParts, fenceRing } = require(`${process.env.FOREST_TEST_BUILD}/fenceParts.js`);

test("the fence closes round the forest, past the cart and short of the mortars", () => {
  for (const world of [236, 286]) {
    const { panels, width, middle } = fenceRing(world);
    assert.ok(Math.abs(width - 3) < 0.01, `${width}`);
    assert.ok(middle > world + 3.9 && middle < world + 4.1);
    assert.ok(Math.abs(2 * Math.atan(width / 2 / middle) * panels - 2 * Math.PI) < 1e-9, "no gap");
  }
});

test("every part of the fence is convex and counterclockwise, so it can be drawn as a fan", () => {
  for (const { shape } of fenceParts()) {
    shape.forEach(([x, y], i) => {
      const [[x1, y1], [x2, y2]] = [shape[(i + 1) % shape.length], shape[(i + 2) % shape.length]];
      assert.ok((x1 - x) * (y2 - y1) - (y1 - y) * (x2 - x1) > 0);
    });
  }
});

// The Mac app's native forest has the same fence (Fence.swift).
// After a change here: UPDATE_FIXTURE=1 npm test, then change the Swift to match.
test("the app's fence fixture is what the game gives", () => {
  const path = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/forest_fence.json", import.meta.url);
  const cut = (v) => +v.toFixed(4) + 0;
  const { panels, width, middle } = fenceRing(286);
  const now = { panels, width: cut(width), middle: cut(middle), parts: fenceParts().map((p) => ({ ...p, depth: cut(p.depth), shape: p.shape.map((v) => v.map(cut)) })) };
  if (process.env.UPDATE_FIXTURE) writeFileSync(path, JSON.stringify(now) + "\n");
  else assert.deepEqual(now, existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null);
});
