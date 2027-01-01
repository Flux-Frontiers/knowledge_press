import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
globalThis.window ??= { localStorage: { getItem: () => null, setItem() {} } };
const { BOOK, CUE, FLAME, STATUE, droneShow, figure, pairUp, showCamera } = require(`${process.env.FOREST_TEST_BUILD}/swarmScript.js`);

const show = droneShow();
function frame(t) {
  const places = new Float32Array(show.count * 3), colors = new Float32Array(show.count * 3);
  show.at(t, places, colors);
  return { places, colors, lit: (i) => Math.max(...colors.subarray(i * 3, i * 3 + 3)) };
}

test("a figure is one unit tall on the ground, its points evenly spread", () => {
  const p = figure("flame").map((q) => q.at);
  assert.equal(p.length, 1000);
  const y = p.map((v) => v[1]);
  assert.ok(Math.abs(Math.min(...y)) < 0.001 && Math.abs(Math.max(...y) - 1) < 0.001);
  const nearest = p.map((a, i) => Math.min(...p.map((b, j) => (i === j ? Infinity : Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2])))));
  assert.ok(Math.min(...nearest) > 0.015, `closest pair ${Math.min(...nearest)}`);
});

test("pairing uses every point once and flies much less than a random one", () => {
  const to = figure("flame").map((q) => q.at), from = to.map((_, i) => [Math.sin(i * 12.9), (i * 0.618) % 1, Math.cos(i * 78.2)]);
  const pairs = pairUp(from, to);
  assert.equal(new Set(pairs).size, to.length);
  const flown = (pick) => from.reduce((s, a, i) => { const b = to[pick(i)]; return s + Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]); }, 0);
  assert.ok(flown((i) => pairs[i]) < 0.85 * flown((i) => i), `${flown((i) => pairs[i])} of ${flown((i) => i)}`);
});

test("the drones start dark on the pad, burn as the flame, and end dark", () => {
  const first = frame(0), last = frame(CUE.end), burning = frame((CUE.burn + CUE.fall) / 2), after = frame(CUE.unsign);
  for (let i = 0; i < show.count; i++) {
    assert.equal(first.lit(i), 0);
    assert.ok(Math.hypot(first.places[i * 3], first.places[i * 3 + 2]) < 7.5 && first.places[i * 3 + 1] < 1);
    assert.ok(last.lit(i) < 0.01, `drone ${i} still lit ${last.lit(i)}`);
    assert.ok(burning.lit(i) > 0.1);
    const y = burning.places[i * 3 + 1];
    if (show.letters[i] !== null) {
      assert.ok(y < FLAME.foot - 2 && after.lit(i) > 0.5, "the initials hang under the flame and outlast it");
      continue;
    }
    assert.ok(after.lit(i) < 0.01);
    assert.ok(y > FLAME.foot - 0.01 && y < FLAME.foot + FLAME.tall + 0.01);
  }
});

test("Gutenberg stands with the type held highest and brightest", () => {
  assert.ok(figure("gutenberg").length >= show.count);
  const f = frame(CUE.gather - 0.5), type = [], rest = [];
  for (let i = 0; i < show.count; i++) {
    const h = (f.places[i * 3 + 1] - STATUE.foot) / STATUE.tall;
    assert.ok(h > -0.01 && h < 1.01);
    (h > STATUE.type ? type : rest).push(f.lit(i));
  }
  const mean = (v) => v.reduce((a, b) => a + b, 0) / v.length;
  assert.ok(type.length > 40 && mean(type) > 1.5 * mean(rest), `${type.length} in the type`);
});

test("the book's three leaves turn from right to left, and one page of print shows a side", () => {
  // The audience's right, from the camera's place.
  const side = (f, t, i) => { const [x, , z] = showCamera(t).cam, d = Math.hypot(x, z); return (f.places[i * 3] * z - f.places[i * 3 + 2] * x) / d; };
  const print = show.marks.map((m, i) => ({ ...m, i })).filter((m) => m.part === "print");
  const seen = (t) => {
    const f = frame(t), out = { left: new Set(), right: new Set() };
    for (const m of print) if (f.lit(m.i) > 0.1) out[side(f, t, m.i) > 0 ? "right" : "left"].add(m.sheet);
    return [[...out.left], [...out.right]];
  };
  assert.deepEqual(seen(CUE.read), [[0], [1]]);
  assert.deepEqual(seen(CUE.ignite), [[3], [4]]);
  const f = frame(CUE.read);
  for (const m of print) assert.ok(Math.abs(f.places[m.i * 3 + 1] - BOOK.middle) < BOOK.tall / 2 + 2);
});

test("the initials are written left to right, once the flame burns", () => {
  const [x, , z] = showCamera(CUE.fall).cam, d = Math.hypot(x, z), f = frame(CUE.fall);
  const middle = [0, 1, 2, 3, 4, 5].map((letter) => {
    const own = show.letters.flatMap((l, i) => (l === letter ? [(f.places[i * 3] * z - f.places[i * 3 + 2] * x) / d] : []));
    return own.reduce((a, b) => a + b, 0) / own.length;
  });
  assert.deepEqual(middle, [...middle].sort((a, b) => a - b));
  const before = frame(CUE.sign);
  show.letters.forEach((l, i) => { if (l !== null) assert.ok(before.lit(i) < 0.01); });
});

test("no drone jumps, and none goes underground", () => {
  let before = frame(0), fastest = 0;
  for (let t = 0.05; t <= CUE.end; t += 0.05) {
    const now = frame(t);
    for (let i = 0; i < show.count; i++) {
      const [x, y, z] = now.places.subarray(i * 3, i * 3 + 3);
      assert.ok(y > 0.3);
      fastest = Math.max(fastest, Math.hypot(x - before.places[i * 3], y - before.places[i * 3 + 1], z - before.places[i * 3 + 2]) / 0.05);
    }
    before = now;
  }
  assert.ok(fastest < 40, `fastest ${fastest.toFixed(1)} m/s`);
});

test("the show's camera stays clear of the leaves and the ground", () => {
  const { getForest } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const f = getForest(), field = f.exhibits.find((e) => e.id === "landing");
  const face = Math.atan2(-(field.roadZ - field.z), field.roadX - field.x), c = Math.cos(face), s = Math.sin(face);
  const cams = [];
  for (let t = 0; t <= CUE.end; t += 0.5) {
    const [x, y, z] = showCamera(t).cam;
    cams.push([field.x + x * c + z * s, y, field.z + z * c - x * s]);
    assert.ok(y > 2);
  }
  let nearest = Infinity;
  for (const { pos, count } of [f.leaves, f.corpusTree.foliage]) for (let i = 0; i < count; i++) {
    for (const [x, y, z] of cams) nearest = Math.min(nearest, (pos[i * 3] - x) ** 2 + (pos[i * 3 + 1] - y) ** 2 + (pos[i * 3 + 2] - z) ** 2);
  }
  assert.ok(Math.sqrt(nearest) > 1.5, `nearest leaf ${Math.sqrt(nearest).toFixed(1)} m`);
});

test("the camera that holds still has every lit drone in view, and the formations face it", () => {
  const { cam, look } = showCamera(0, true), ahead = look.map((v, k) => v - cam[k]), far = Math.hypot(...ahead);
  const f = ahead.map((v) => v / far), flat = Math.hypot(f[0], f[2]), right = [-f[2] / flat, 0, f[0] / flat];
  const up = [right[1] * f[2] - right[2] * f[1], right[2] * f[0] - right[0] * f[2], right[0] * f[1] - right[1] * f[0]];
  const places = new Float32Array(show.count * 3), colors = new Float32Array(show.count * 3), half = Math.tan((29 * Math.PI) / 180);
  for (let t = 0; t <= CUE.end; t += 0.5) {
    assert.deepEqual(showCamera(t, true), { cam, look });
    show.at(t, places, colors, true);
    for (let i = 0; i < show.count; i++) {
      if (Math.max(...colors.subarray(i * 3, i * 3 + 3)) < 0.05) continue;
      const d = [0, 1, 2].map((k) => places[i * 3 + k] - cam[k]), dot = (v) => d[0] * v[0] + d[1] * v[1] + d[2] * v[2];
      assert.ok(Math.abs(dot(up)) < half * dot(f), `drone ${i} out of view at ${t}`);
    }
  }
  // The open book is as wide as it can look: its covers reach both ways across the view.
  show.at(CUE.read + 1, places, colors, true);
  const across = Array.from({ length: show.count }, (_, i) => places[i * 3] * right[0] + places[i * 3 + 2] * right[2]);
  assert.ok(Math.max(...across) - Math.min(...across) > 1.9 * BOOK.wide);
});
