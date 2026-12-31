/**
 * Plays the drone show's sound (showScore.ts) in step with the show, through the
 * forest's sounds (ambience.ts), so the volume setting, silent mode and a voice
 * govern it as they do the birds.
 */

import { soundsOut } from "./ambience";
import { CUE } from "./swarmScript";
import { SCORE_RATE } from "./showScore";

/** Its most into the sounds' master: well over the birds, as a show is. Then seconds it may drift from the show before it is set right. */
const GAIN = 2.5;
const DRIFT = 0.12;

/** The sound of one showing. `at` follows the show each frame, null while it is stopped; `end` lets it go. */
export function showSound(): { at: (t: number | null) => void; end: () => void } {
  let score: [Float32Array<ArrayBuffer>, Float32Array<ArrayBuffer>] | null = null;
  let buffer: AudioBuffer | null = null;
  /** What is playing, and the context's time at which the show began. */
  let now: { src: AudioBufferSourceNode; out: GainNode; began: number } | null = null;
  let worker: Worker | null = null;
  try {
    worker = new Worker(new URL("./showScoreWorker.ts", import.meta.url), { type: "module" });
    worker.onmessage = (e: MessageEvent<typeof score>) => { score = e.data; worker?.terminate(); worker = null; };
  } catch { /* no worker: the show plays silent */ }

  const stop = (ctx: BaseAudioContext) => {
    if (!now) return;
    now.out.gain.setTargetAtTime(0, ctx.currentTime, 0.03);
    now.src.stop(ctx.currentTime + 0.2);
    now = null;
  };
  const at = (t: number | null) => {
    const out = soundsOut();
    if (!out || !score || out.ctx.state !== "running") return;
    const { ctx, master } = out;
    if (t === null) { stop(ctx); return; }
    // Less with the volume well up, so it never clips.
    const loud = Math.min(GAIN, 1 / Math.max(0.01, master.gain.value));
    now?.out.gain.setTargetAtTime(loud, ctx.currentTime, 0.1);
    if (now && Math.abs(ctx.currentTime - now.began - t) < DRIFT) return;
    stop(ctx);
    if (!buffer) {
      buffer = ctx.createBuffer(2, score[0].length, SCORE_RATE);
      score.forEach((x, side) => buffer!.copyToChannel(x, side));
    }
    if (t > CUE.end - 0.3) return;
    const src = ctx.createBufferSource(), gain = ctx.createGain();
    src.buffer = buffer;
    gain.gain.value = 0;
    gain.gain.setTargetAtTime(loud, ctx.currentTime, 0.03);
    src.connect(gain).connect(master);
    src.start(0, t);
    now = { src, out: gain, began: ctx.currentTime - t };
  };
  return {
    at,
    end: () => {
      worker?.terminate();
      const out = soundsOut();
      if (out) stop(out.ctx);
    },
  };
}
