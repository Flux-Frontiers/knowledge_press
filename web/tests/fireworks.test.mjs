import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
const require = createRequire(import.meta.url);

const { bangs, batteries, CLIMB, DROP, dropLead, greatBangs, greatGaze, greatShell, linkedShow, NEAREST, newYearShow, salute, SHELL_GAP, SHELLS, showVolleys, SPARKS, volley } = require(`${process.env.FOREST_TEST_BUILD}/fireworks.js`);

let seed = 1;
const rng = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);

const guns = batteries(236);

test("every shell leaves a mortar and bursts ahead, past them and well away, from anywhere and looking straight down", () => {
  for (const eye of [[0, 2, 0], [0, 2, 280], [-200, 2, 90]]) {
    for (const ahead of [[0, 0, -1], [0, 0, 1], [0, -1, 0]]) {
      const sparks = volley(rng, eye, ahead, guns, 6, true);
      assert.equal(sparks.length, 6 * (SPARKS + 1));
      for (const { from: [x, y, z], way } of sparks) {
        if (way[3] > 0) {
          assert.ok(guns.some((g) => Math.hypot(g.x - x, g.z - z) < 1) && y > 0.9 && y < 1.1, "out of a tube");
          continue;
        }
        assert.ok(Math.hypot(x, z) > 249.9, "past the mortars");
        assert.ok(Math.hypot(x - eye[0], z - eye[2]) > NEAREST - 0.1, "well away");
        assert.ok((z - eye[2]) * (ahead[2] || -1) > 0, "ahead");
        assert.ok(y > 60, "high");
      }
    }
  }
});

test("a quest's three shells burst one after another, and are heard after they are seen", () => {
  const sparks = volley(rng, [0, 2, 0], [1, 0, 0], guns);
  assert.equal(sparks.length, SHELLS * (SPARKS + 1));
  bangs(sparks, [0, 2, 0]).forEach((at, i) => {
    const heard = at - i * SHELL_GAP - CLIMB;
    assert.ok(heard > 0.7 && heard < 1.2, `${heard}`);
  });
});

test("the redwood's lighting ends with one shell from every battery, at once, bursting over it", () => {
  const sparks = salute(rng, [0, 2, 60], guns), shells = sparks.filter((s) => s.way[3] > 0);
  assert.equal(sparks.length, guns.length * (SPARKS + 1));
  shells.forEach(({ from: [x, , z, up], way }, i) => {
    const g = guns[i];
    assert.ok(up === 0 && Math.hypot(g.x - x, g.z - z) < 1, "its own tube");
    assert.ok(Math.hypot(x + way[0] - g.x, z + way[2] - g.z) < 20 && way[1] > 60, "over it");
  });
});

test("the full show ends with one great shell off the redwood's top, once the sky has cleared", () => {
  assert.ok(showVolleys("short").every((v) => v.shells > 0));
  // One more, right after the drop, has rained down before the next volley.
  const [first, second] = showVolleys("full");
  assert.deepEqual(first, { at: DROP.shell, shells: 0 });
  assert.ok(second.at - first.at >= 9.4);
  const [last, great] = showVolleys("full").slice(-2);
  assert.deepEqual([last.shells, great.shells], [6, 0]);
  // The last volley's longest willow.
  assert.ok(great.at - last.at > 5 * SHELL_GAP + CLIMB + 3.12);
  const [shell, ...glitter] = greatShell(rng, 50);
  assert.deepEqual(shell.from, [0, 50, 0, 0]);
  assert.ok(glitter.every((s) => s.way[3] < 0 && s.way[3] > -5 && s.from[0] === 0 && s.from[1] >= 50 && s.from[1] <= 170));
  assert.deepEqual([0, 2.4, 9, 10].map((t) => greatGaze(50, t)), [50, 170, 25, null]);
  const heard = greatBangs(50, [0, 2, 200]);
  assert.ok(heard[0] < 1 && heard[1] > shell.color[3]);
});

test("the app's link plays a short show on any day, and the full one after midnight on New Year's Day", () => {
  const shows = [[2026, 11, 8, 12], [2026, 11, 31, 23], [2027, 0, 1, 1], [2027, 0, 1, 2]].map((t) => linkedShow(new Date(...t)));
  assert.deepEqual(shows, ["short", "short", "full", "short"]);
});

// The Mac app's native forest has the same shows (Fireworks.swift NewYear).
// After a change here: UPDATE_FIXTURE=1 npm test, then change the Swift to match.
test("the app's New Year's fixture is what the game gives", () => {
  const path = new URL("../../app/GutenbergKGKit/Tests/GutenbergKGKitTests/Fixtures/forest_new_year.json", import.meta.url);
  const at = (t) => t && new Date(t[0], t[1] - 1, t[2], t[3], t[4], t[5] ?? 0);
  const cases = [
    [[2026, 12, 30, 23, 0], null, true], [[2026, 12, 31, 17, 59], null, true], [[2027, 1, 1, 2, 0], null, true], [[2027, 1, 2, 0, 0], null, true],
    [[2026, 12, 31, 18, 0], null, true], [[2026, 12, 31, 20, 10], null, true], [[2026, 12, 31, 20, 10], null, false],
    // Every hour, not twice in one.
    [[2026, 12, 31, 20, 50], [2026, 12, 31, 20, 10], true], [[2026, 12, 31, 21, 0], [2026, 12, 31, 20, 10], true],
    // Midnight's is for everyone, once, and starts ten seconds before it.
    [[2026, 12, 31, 23, 59, 49], [2026, 12, 31, 23, 0], true], [[2026, 12, 31, 23, 59, 50], [2026, 12, 31, 23, 59, 30], false], [[2027, 1, 1, 0, 0], [2026, 12, 31, 23, 59, 50], true],
    [[2027, 1, 1, 0, 0], [2026, 12, 31, 23, 59], false], [[2027, 1, 1, 1, 30], null, true], [[2027, 1, 1, 1, 0], [2027, 1, 1, 0, 0], true],
  ].map(([now, last, dark]) => ({ now, last, dark, show: newYearShow(at(now), at(last), dark) }));
  assert.deepEqual(cases.map((c) => c.show), [null, null, null, null, "short", "short", null, null, "short", null, "full", null, "full", "full", null]);
  assert.deepEqual([[2026, 12, 31, 23, 59, 49], [2026, 12, 31, 23, 59, 54], [2027, 1, 1, 0, 0], [2027, 1, 1, 1, 0]].map((t) => dropLead(at(t))), [0, 4, 0, 0]);
  const { bulbLight, christmas, DIGITS, digitLight, dropGaze, dropped, dropTime, lightingBulb, lightingGaze, lightingStar, lightingTime, lightsUp, signYear, treeLights } = require(`${process.env.FOREST_TEST_BUILD}/newYearDrop.js`);
  const round = (v) => (v === null || !Number.isFinite(v) ? null : +v.toFixed(4) + 0);
  const times = [0, 0.3, 1, 4.8, 9.59, 10, 10.05, 10.2, 10.41, 11.2, 12, 13, 15, 15.5, 60];
  // The drop (newYearDrop.ts): each time's fall, the light of the first and last digits, and the height watched between 50 and 10 m.
  const drop = {
    ...DROP,
    digits: DIGITS,
    times: times.map((t) => [t, dropped(t), digitLight(t, 0), digitLight(t, 3), dropGaze(50, 10, t)].map(round)),
    leads: [[2026, 12, 31, 23, 59, 49], [2026, 12, 31, 23, 59, 54], [2027, 1, 1, 0, 0], [2027, 1, 1, 1, 0]].map((t) => ({ now: t, lead: dropLead(at(t)) })),
    // The sign's year, and how far into the drop it stands with no show played; null is over.
    signs: [[2026, 12, 31, 17, 59], [2026, 12, 31, 18, 0], [2027, 1, 1, 0, 30], [2027, 1, 1, 2, 0], [2027, 1, 1, 23, 59], [2027, 1, 2, 0, 0]].map((t) => ({ now: t, year: signYear(at(t)), time: round(dropTime(at(t), null)) })),
    // Each time's holiday lights, lowest, middle and highest; the same in the redwood's lighting, its sunburst, and the height watched between 20 and 60 m.
    bulbs: [...times, 2.6, 6, 10.6, 14.5].map((t) => [t, ...[0, 0.5, 1].map((u) => bulbLight(t, u)), ...[0, 0.5, 1].map((u) => lightingBulb(t, u)), lightingStar(t), lightingGaze(20, 60, t)].map(round)),
    // Whether the lights are up, whether it is Christmas, and how far into the lighting the redwood is with none played; null is over.
    lights: [[2026, 12, 24, 23, 59], [2026, 12, 25, 0, 0], [2026, 12, 26, 0, 0], [2026, 12, 30, 23, 59], [2026, 12, 31, 0, 0], [2027, 1, 2, 23, 59], [2027, 1, 3, 0, 0]].map((t) => ({ now: t, up: lightsUp(at(t)), christmas: christmas(at(t)), time: round(lightingTime(at(t), null)) })),
    // A book tree's lights at Christmas, by their leaves: 7 m tall, with 10 leaves and with 1,000.
    trees: [treeLights({ height: 7, leafStart: 100, leafCount: 10 }), treeLights({ height: 7, leafStart: 5, leafCount: 1000 })],
  };
  const now = { cases, short: showVolleys("short"), full: showVolleys("full"), batteries: batteries(280).map((b) => [b.x, b.z, b.yaw].map((v) => +v.toFixed(4) + 0)), drop };
  if (process.env.UPDATE_FIXTURE) writeFileSync(path, JSON.stringify(now) + "\n");
  else assert.deepEqual(now, existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null);
});

test("the fireworks' view is open: the redwood straight ahead, every other crown low", () => {
  const { getForest } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const { fireworksView } = require(`${process.env.FOREST_TEST_BUILD}/exhibits.js`);
  const { exhibits, leaves } = getForest();
  const { x, z, yaw } = fireworksView(exhibits);
  const ahead = [-Math.sin(yaw), -Math.cos(yaw)], away = Math.hypot(x, z);
  assert.ok(Math.hypot(x + ahead[0] * away, z + ahead[1] * away) < 1e-6 && away > 40, `${away}`);
  let top = 0;
  for (let i = 0; i < leaves.count; i++) {
    const dx = leaves.pos[i * 3] - x, dz = leaves.pos[i * 3 + 2] - z, d = Math.hypot(dx, dz);
    if (dx * ahead[0] + dz * ahead[1] > d * 0.77) top = Math.max(top, (Math.atan2(leaves.pos[i * 3 + 1] - 2.5, d) * 180) / Math.PI);
  }
  // The lowest shells burst 15 degrees up.
  assert.ok(top < 15, `a crown ${top.toFixed(1)} degrees up`);
});
