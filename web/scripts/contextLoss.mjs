// Whether the forest comes back after its WebGL context is lost and restored.
// three's renderer handles both events itself; this checks that everything the
// forest adds (shader patches, instanced leaves, the cached shadow map) comes
// back with it. Each case settles, draws a frame, loses the context
// (gl.forceContextLoss), restores it (gl.forceContextRestore), and draws again:
// the two frames must have the same draw calls and triangles and nearly the
// same colors, with no GL or console error. The start screen's camera circles,
// so there only a redraw without errors is asked for.
//
// A forced loss is not a real one: this cannot show whether a phone or tablet
// always restores a context it took.
//
//   make web-preview                              # in another terminal: builds, then serves
//   npm i --no-save playwright && npx playwright install chromium webkit
//   node scripts/contextLoss.mjs [case...]
//
// Env: FOREST_URL (default http://127.0.0.1:5173); OUT for results.json and
// three screenshots per case (default ../screenshots/context-loss, which git
// ignores). Chromium runs with software WebGL (SwiftShader). Exits 1 if any
// case fails.
import { mkdirSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join, resolve } from "node:path";
const pw = createRequire(import.meta.url)("playwright");

const base = process.env.FOREST_URL ?? "http://127.0.0.1:5173";
const out = resolve(process.env.OUT ?? "../screenshots/context-loss");
mkdirSync(out, { recursive: true });
const only = process.argv.slice(2);

const CASES = [
  { name: "chromium-start", engine: "chromium", start: false, time: "day" },
  { name: "chromium-day", engine: "chromium", start: true, time: "day" },
  { name: "chromium-night", engine: "chromium", start: true, time: "night" },
  { name: "chromium-touch-day", engine: "chromium", start: true, time: "day", touch: true },
  { name: "webkit-day", engine: "webkit", start: true, time: "day" },
  { name: "webkit-night", engine: "webkit", start: true, time: "night" },
  { name: "webkit-touch-day", engine: "webkit", start: true, time: "day", touch: true },
].filter((c) => only.length === 0 || only.includes(c.name));

/** The most a cell's mean color may move between the two frames, of 255. */
const COLOR_TOLERANCE = 3;

/** In the page: draw one frame and return its counts and an 8 x 8 grid of mean colors. */
const fingerprint = () => {
  const { gl, scene, camera } = window.__forestProfile;
  const ctx = gl.getContext();
  if (ctx.isContextLost()) return { lost: true };
  gl.render(scene, camera);
  const w = ctx.drawingBufferWidth, h = ctx.drawingBufferHeight;
  const px = new Uint8Array(w * h * 4);
  ctx.readPixels(0, 0, w, h, ctx.RGBA, ctx.UNSIGNED_BYTE, px);
  const grid = [];
  for (let gy = 0; gy < 8; gy++) for (let gx = 0; gx < 8; gx++) {
    let r = 0, g = 0, b = 0, n = 0;
    const x0 = Math.floor((gx * w) / 8), x1 = Math.floor(((gx + 1) * w) / 8);
    const y0 = Math.floor((gy * h) / 8), y1 = Math.floor(((gy + 1) * h) / 8);
    for (let y = y0; y < y1; y += 4) for (let x = x0; x < x1; x += 4) {
      const i = (y * w + x) * 4;
      r += px[i]; g += px[i + 1]; b += px[i + 2]; n++;
    }
    grid.push([r / n, g / n, b / n]);
  }
  return {
    lost: false, calls: gl.info.render.calls, tris: gl.info.render.triangles,
    shadowCached: !gl.shadowMap.autoUpdate, coarse: matchMedia("(pointer: coarse)").matches, glError: ctx.getError(), grid,
  };
};

const results = [];
for (const c of CASES) {
  const args = c.engine === "chromium" ? ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"] : [];
  const browser = await pw[c.engine].launch({ args });
  const log = [];
  const r = { name: c.name, problems: [] };
  try {
    const context = await browser.newContext({
      viewport: { width: 1024, height: 768 }, deviceScaleFactor: 1,
      ...(c.touch ? { hasTouch: true, isMobile: true } : {}),
    });
    const page = await context.newPage();
    page.on("pageerror", (e) => log.push(`pageerror: ${e.message}`));
    page.on("console", (m) => { if (m.type() === "error") log.push(`error: ${m.text().slice(0, 300)}`); });
    await page.addInitScript(() => {
      // Motion off, so nothing but the loss changes between the two frames.
      localStorage.setItem("kpf-library-v1", JSON.stringify({ version: 1, library: [], grovesVisited: [], place: null,
        preferences: { camera: "follow", leaves: "low", shadows: true, motion: false, stats: true, silent: true, weather: false, fog: "normal" } }));
    });
    await page.goto(`${base}/?profile`, { waitUntil: "domcontentloaded" });
    await page.waitForFunction(() => window.__gameReady === true, null, { timeout: 300000, polling: 500 });
    if (c.start) await page.getByRole("button", { name: "Start driving" }).click();
    await page.waitForFunction(() => !!window.__forestProfile, null, { timeout: 60000 });
    await page.evaluate((time) => { const g = window.__forestProfile.game.getState(); g.setSeason("summer"); g.setTimeMode(time); }, c.time);
    await page.waitForTimeout(8000);

    const shot = (step) => page.screenshot({ path: join(out, `${c.name}-${step}.png`), timeout: 120000 }).catch((e) => console.error(`no screenshot: ${e.message.split("\n")[0]}`));
    const before = await page.evaluate(fingerprint);
    await shot("1-before");
    log.length = 0;

    await page.evaluate(() => window.__forestProfile.gl.forceContextLoss());
    await page.waitForTimeout(1500);
    if (!(await page.evaluate(() => window.__forestProfile.gl.getContext().isContextLost()))) r.problems.push("the context was not lost");
    await shot("2-lost");

    await page.evaluate(() => window.__forestProfile.gl.forceContextRestore());
    await page.waitForTimeout(6000);
    // The frames the forest draws by itself once restored.
    const frames = await page.evaluate(async () => {
      const { gl } = window.__forestProfile;
      const f0 = gl.info.render.frame;
      await new Promise((done) => setTimeout(done, 3000));
      return gl.info.render.frame - f0;
    });
    const after = await page.evaluate(fingerprint);
    await shot("3-restored");

    if (after.lost) r.problems.push("the context was not restored");
    if (c.touch && !(before.coarse && before.shadowCached)) r.problems.push("not on the touch path: no coarse pointer, or the shadow map is not cached");
    if (frames === 0) r.problems.push("no frame drawn after the restore");
    if (before.glError || after.glError) r.problems.push(`GL error ${before.glError || after.glError}`);
    if (log.length) r.problems.push(...log);
    if (c.start && !after.lost) {
      if (after.calls !== before.calls || after.tris !== before.tris) r.problems.push(`drew ${after.calls} calls and ${after.tris} triangles, ${before.calls} and ${before.tris} before`);
      r.colorDiff = Math.max(...before.grid.flatMap((p, i) => p.map((v, k) => Math.abs(v - after.grid[i][k]))));
      if (r.colorDiff > COLOR_TOLERANCE) r.problems.push(`colors moved by ${r.colorDiff.toFixed(1)} of 255`);
    }
    Object.assign(r, { calls: after.calls, tris: after.tris, frames, shadowCached: before.shadowCached, coarse: before.coarse });
  } catch (e) {
    r.problems.push(e.message.split("\n")[0]);
  } finally {
    await browser.close();
  }
  results.push(r);
  console.log(`${r.problems.length ? "FAIL" : "ok  "} ${r.name}${r.colorDiff === undefined ? "" : `  colors within ${r.colorDiff.toFixed(2)}`}${r.problems.map((p) => `\n     ${p}`).join("")}`);
}
writeFileSync(join(out, "results.json"), JSON.stringify(results, null, 2));
process.exitCode = results.some((r) => r.problems.length) ? 1 : 0;
