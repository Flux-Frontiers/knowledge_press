/**
 * A self-driving hunt for a crash that only a phone shows: `?bisect` runs the
 * forest through Dusk and Night with one part of the `?clouds` sky turned off at
 * a time. Each page load runs one variant; when the browser kills the page and
 * reloads it, the next load records the crash and moves on, so the phone can be
 * left alone. Results go on screen and to the console, which the dev server logs.
 */
export const VARIANTS = ["control", "all", "keepshadows", "nomoonlight", "nodisplay", "norender"] as const;
export type Variant = (typeof VARIANTS)[number];

/** What each variant changes, for the report. */
export const ABOUT: Record<Variant, string> = {
  control: "no clouds at all",
  all: "clouds as they are",
  keepshadows: "clouds, and the forest's shaders are not rebuilt when shadows end at night",
  nomoonlight: "clouds, lit by no moon",
  nodisplay: "clouds drawn to their picture, which the sky does not show",
  norender: "clouds prepared but never drawn",
};

export type Bisect = { i: number; started: boolean; at: string; results: Partial<Record<Variant, string>>; shown?: boolean };

const KEY = "forest.trial.bisect";

/** The record for a new page load: a variant left started was killed where it stood. */
export function resume(b: Bisect | null): Bisect {
  if (!b || (b.i >= VARIANTS.length && b.shown)) return { i: 0, started: true, at: "loading", results: {} };
  const results = { ...b.results };
  let i = b.i;
  if (b.started && i < VARIANTS.length) results[VARIANTS[i++]!] = `CRASHED at ${b.at}`;
  return i >= VARIANTS.length ? { i, started: false, at: "done", results, shown: true } : { i, started: true, at: "loading", results };
}

export function summary(b: Bisect): string[] {
  return VARIANTS.map((v) => `${v} (${ABOUT[v]}): ${b.results[v] ?? "not run"}`);
}

const ON = typeof window !== "undefined" && new URLSearchParams(window.location.search).has("bisect");
let record: Bisect | null = null;
let note: HTMLElement | null = null;
const save = () => { try { localStorage.setItem(KEY, JSON.stringify(record)); } catch { /* private browsing */ } };
const show = (lines: string[]) => {
  if (!note) {
    note = document.createElement("div");
    note.style.cssText = "position:fixed;left:8px;right:8px;bottom:max(8px,env(safe-area-inset-bottom));z-index:99;padding:6px 8px;border-radius:6px;background:#000c;color:#fff;font:11px/1.35 system-ui;pointer-events:none;white-space:pre-wrap";
    document.body.append(note);
  }
  note.textContent = lines.join("\n");
};
if (ON) {
  let stored: Bisect | null = null;
  try { stored = JSON.parse(localStorage.getItem(KEY) ?? "null") as Bisect | null; } catch { /* nothing kept */ }
  record = resume(stored);
  save();
  for (const line of summary(record)) if (!line.endsWith("not run")) console.warn(`[bisect] ${line}`);
}

/** The variant this page load runs; null outside a bisect or once it is done. */
export const VARIANT: Variant | null = record && record.i < VARIANTS.length ? VARIANTS[record.i]! : null;
export const BISECT = ON;

let frames = 0;
export function bisectFrame(): void { frames++; }

const STEPS = ["dusk", "night", "dusk", "night"] as const;

/** Drives the variant: waits for play, lets it settle, then switches the time, noting where it is before each step. */
export function driveBisect(api: { playing(): boolean; setTime(mode: "dusk" | "night"): void }): () => void {
  if (!record) return () => {};
  if (!VARIANT) {
    show(["Bisect done:", ...summary(record)]);
    console.warn(`[bisect] done: ${JSON.stringify(record.results)}`);
    return () => {};
  }
  const r = record, head = `Bisect ${r.i + 1}/${VARIANTS.length} ${VARIANT}`;
  let k = -1, since = 0, ready = 0;
  const at = (text: string) => { r.at = text; save(); show([`${head}: ${text}`]); };
  at("loading");
  const id = window.setInterval(() => {
    const now = performance.now();
    if (!api.playing()) return;
    if (k < 0) {
      if (!ready) { ready = now; at("settling"); }
      if (now - ready < 10000) return;
    } else {
      const step = STEPS[k]!;
      at(`${step} ${(k >> 1) + 1}, ${frames} frames in ${Math.round((now - since) / 1000)} s`);
      if (now - since < (step === "night" ? 10000 : 6000)) return;
    }
    if (++k >= STEPS.length) {
      window.clearInterval(id);
      r.results[VARIANT] = "ok";
      r.i++;
      r.started = false;
      save();
      console.warn(`[bisect] ${VARIANT}: ok`);
      window.location.reload();
      return;
    }
    frames = 0;
    since = now;
    at(`switching to ${STEPS[k]} ${(k >> 1) + 1}`);
    console.warn(`[bisect] ${VARIANT}: switching to ${STEPS[k]} ${(k >> 1) + 1}`);
    api.setTime(STEPS[k]!);
  }, 250);
  return () => window.clearInterval(id);
}
