/**
 * For trials: reports to the console every few seconds, which the dev server
 * logs, since a phone's browser says nothing when it kills a page. The last line
 * is when it died. On with `?clouds`, `?crashlog` or `?bisect`.
 */
export type Counts = { fps: number; geometries: number; textures: number; programs: number };

/** Between reports, ms. */
const EVERY = 10000;

export function crashLogOn(search: string): boolean {
  const q = new URLSearchParams(search);
  return q.has("clouds") || q.has("crashlog") || q.has("bisect");
}

/** One report: which page (a random tag for each load), its age, and counts that grow if something leaks. */
export function report(tag: string, seconds: number, what: string, c: Counts): string {
  return `[trial ${tag}] ${Math.round(seconds)} s ${what}: ${c.fps} fps, ${c.geometries} geometries, ${c.textures} textures, ${c.programs} programs`;
}

/** Starts reporting. Call `frame` once a frame; `stop` when the forest goes away. */
export function startCrashLog(canvas: HTMLCanvasElement, counts: () => Omit<Counts, "fps">): { frame(): void; stop(): void } {
  const tag = Math.random().toString(36).slice(2, 6), start = performance.now();
  let frames = 0, since = start;
  const say = (what: string) => {
    const now = performance.now(), fps = Math.round((frames * 1000) / Math.max(1, now - since));
    frames = 0;
    since = now;
    console.warn(report(tag, (now - start) / 1000, what, { fps, ...counts() }));
  };
  const { width, height } = window.screen;
  say(`opened ${window.location.search} on a ${width}x${height} ${navigator.maxTouchPoints > 1 ? "touch " : ""}screen`);
  const tick = window.setInterval(() => { if (!document.hidden) say("running"); }, EVERY);
  const shown = () => say(document.hidden ? "hidden" : "shown");
  const closed = () => say("closed");
  const lost = () => say("LOST ITS GRAPHICS");
  const failed = (e: ErrorEvent) => say(`error "${e.message}" at ${e.filename || "?"}:${e.lineno}`);
  document.addEventListener("visibilitychange", shown);
  window.addEventListener("pagehide", closed);
  window.addEventListener("error", failed);
  canvas.addEventListener("webglcontextlost", lost);
  return {
    frame() { frames++; },
    stop() {
      say("stopped");
      window.clearInterval(tick);
      document.removeEventListener("visibilitychange", shown);
      window.removeEventListener("pagehide", closed);
      window.removeEventListener("error", failed);
      canvas.removeEventListener("webglcontextlost", lost);
    },
  };
}
