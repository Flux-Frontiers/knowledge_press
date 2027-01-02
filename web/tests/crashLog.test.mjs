import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const c = () => require(`${process.env.FOREST_TEST_BUILD}/crashLog.js`);

test("it runs only in a trial", () => {
  const { crashLogOn } = c();
  assert.equal(crashLogOn("?weather=clouds"), false);
  assert.equal(crashLogOn("?clouds=low"), true);
  assert.equal(crashLogOn("?crashlog&weather=clouds"), true);
});

test("a report names its page, its age and what may be growing", () => {
  assert.equal(c().report("ab12", 40.2, "running", { fps: 35, geometries: 90, textures: 30, programs: 25 }),
    "[trial ab12] 40 s running: 35 fps, 90 geometries, 30 textures, 25 programs");
});
