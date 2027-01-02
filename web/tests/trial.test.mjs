import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const t = () => require(`${process.env.FOREST_TEST_BUILD}/trial.js`);

test("a bisect starts at the control and a finished variant hands on to the next", () => {
  const { resume, VARIANTS } = t();
  assert.deepEqual(resume(null), { i: 0, started: true, at: "loading", results: {} });
  assert.equal(VARIANTS[0], "control");
  const next = resume({ i: 1, started: false, at: "night 2", results: { control: "ok" } });
  assert.deepEqual(next, { i: 1, started: true, at: "loading", results: { control: "ok" } });
});

test("a variant left running was killed where it stood, and the hunt moves on", () => {
  const { resume } = t();
  const next = resume({ i: 1, started: true, at: "switching to night 1", results: { control: "ok" } });
  assert.equal(next.i, 2);
  assert.equal(next.results.all, "CRASHED at switching to night 1");
  assert.equal(next.started, true);
});

test("the last variant ends the hunt, crash or not, and the load after starts over", () => {
  const { resume, VARIANTS, summary } = t();
  const n = VARIANTS.length;
  const done = resume({ i: n - 1, started: true, at: "night 1", results: {} });
  assert.equal(done.i, n);
  assert.equal(done.started, false);
  assert.match(summary(done).at(-1), /norender .*CRASHED at night 1/);
  assert.equal(resume({ i: n, started: false, at: "done", results: {} }).shown, true);
  assert.equal(resume(done).i, 0);
});
