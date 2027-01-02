/// <reference lib="webworker" />
// Makes the rain's loop and each thunder off the main thread (weatherSound.ts).
import { weatherMixer, type SoundState } from "../vendor/allweather/sound-dsp.js";
import { SOUND_RATE, type SoundAsk } from "./weatherSound";

const QUIET: SoundState = { rain: 0, wind: 0, storm: 0, snow: 0, shelter: 0, drips: 0, gutter: 0, season: 0, windPan: 0, gust: 0 };
const scope = self as unknown as DedicatedWorkerGlobalScope;

scope.onmessage = ({ data: ask }: MessageEvent<SoundAsk>) => {
  const length = Math.round(ask.seconds * SOUND_RATE);
  const sound = [new Float32Array(length), new Float32Array(length)] as const;
  const mixer = weatherMixer(SOUND_RATE, ask.seed, { ...QUIET, rain: ask.rain ?? 0 });
  if (ask.thunder) mixer.strike({ arrival: 0, ...ask.thunder });
  mixer.render(sound[0], sound[1], 0);
  scope.postMessage(sound, sound.map((x) => x.buffer));
};
