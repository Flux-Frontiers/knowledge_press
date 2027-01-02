/**
 * The sound of rain and thunder, synthesized by AllWeatherJS's mixer in a
 * worker and played as plain buffers through the forest's sounds (ambience.ts),
 * so the volume setting, silent mode and a voice govern it. Its own player
 * needs an AudioWorklet, which browsers allow only on HTTPS and localhost.
 */
import { soundsOut } from "./ambience";
import type { Strike } from "./storm";
import { clamp } from "./math";

export const SOUND_RATE = 48000;
export type SoundAsk = { seconds: number; seed: number; rain?: number; thunder?: { distance: number; pan: number; strength: number } };

/** Thunder's level into the sounds' master: about 15 dB over steady rain. */
const THUNDER_LEVEL = 0.6;
/** Length of one thunder, s: the mixer's own. */
const THUNDER_SECONDS = 8;
const RAIN_SECONDS = 24;

/** One sound from its own worker, or null if it cannot be made. */
function make(ctx: BaseAudioContext, ask: SoundAsk): Promise<AudioBuffer | null> {
  return new Promise((resolve) => {
    let worker: Worker;
    try {
      worker = new Worker(new URL("./weatherSoundWorker.ts", import.meta.url), { type: "module" });
    } catch {
      resolve(null);
      return;
    }
    worker.onerror = () => { worker.terminate(); resolve(null); };
    worker.onmessage = ({ data }: MessageEvent<[Float32Array<ArrayBuffer>, Float32Array<ArrayBuffer>]>) => {
      worker.terminate();
      const buffer = ctx.createBuffer(2, data[0].length, SOUND_RATE);
      data.forEach((x, side) => buffer.copyToChannel(x, side));
      resolve(buffer);
    };
    worker.postMessage(ask);
  });
}

/** Steady rain, for ambience.ts to loop. */
export function rainBuffer(ctx: BaseAudioContext): Promise<AudioBuffer | null> {
  return make(ctx, { seconds: RAIN_SECONDS, seed: 1, rain: 0.7 });
}

/**
 * The thunder of a strike, duller and softer the farther off it is.
 *
 * :param wait: Seconds from now until it is heard.
 * :param pan: -1 from the left to 1 from the right.
 */
export function thunder(strike: Strike, wait: number, pan: number) {
  const out = soundsOut();
  if (!out) return;
  const { ctx, master } = out;
  const due = ctx.currentTime + Math.max(0, wait);
  void make(ctx, { seconds: THUNDER_SECONDS, seed: strike.seed, thunder: { distance: strike.distance, pan: clamp(pan, -1, 1), strength: strike.strength } }).then((buffer) => {
    if (!buffer) return;
    const src = ctx.createBufferSource(), gain = ctx.createGain();
    src.buffer = buffer;
    gain.gain.value = THUNDER_LEVEL;
    src.connect(gain).connect(master);
    src.start(Math.max(due, ctx.currentTime));
  });
}
