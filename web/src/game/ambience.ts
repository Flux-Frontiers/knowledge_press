/**
 * The forest's outdoor sounds: recorded loops (public/sounds, CC0; see
 * CREDITS.md there) mixed by the sky and the season. Crickets and frogs come
 * up at dusk, a dawn chorus with the sunrise, birdsong by day, wind under it
 * all; winter nights are wind and owls. An owl or a woodpecker now and then.
 *
 * Each loop plays as overlapping passes that crossfade, so the seam never
 * clicks whatever padding the codec adds. Files load the first time their bed
 * is wanted.
 */

import { audioContext } from "./audio";
import type { SeasonName } from "./seasons";

export type Bed = "crickets" | "frogs" | "dawn" | "birds" | "wind" | "rain";

/** Each bed's file and its level at full weight. The rain has no file: weatherSound.ts makes it. */
const BEDS: Record<Bed, { file: string | null; level: number }> = {
  crickets: { file: "crickets.m4a", level: 0.25 },
  frogs: { file: "frogs.m4a", level: 0.125 },
  dawn: { file: "dawn.m4a", level: 0.25 },
  birds: { file: "birds.m4a", level: 0.125 },
  wind: { file: "wind.m4a", level: 0.1 },
  rain: { file: null, level: 0.35 },
};

/** Calls now and then: mean seconds between them, and when (night or day). */
const CALLS = {
  owl: { files: ["owl-1.m4a", "owl-2.m4a", "owl-3.m4a", "owl-4.m4a"], every: 45, level: 0.2 },
  woodpecker: { files: ["woodpecker-1.m4a", "woodpecker-2.m4a", "woodpecker-3.m4a"], every: 70, level: 0.075 },
};

/** Seconds two passes of a loop overlap. */
const CROSSFADE = 4;

const smooth = (a: number, b: number, x: number) => {
  const t = Math.min(1, Math.max(0, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
};

/**
 * Each bed's weight, 0 to 1, for the sky and season.
 *
 * :param daylight: The sky's daylight, 0 at night, 1 in full day.
 * :param morning: How much this is a morning sky, 0 to 1.
 * :param season: The forest's season.
 * :param wind: Whether the wind blows (the Wind & gentle cart motion setting).
 * :param hour: Local solar time, 0 to 24; birds go quiet around midday.
 * :param evening: How much this is an evening sky, 0 to 1.
 */
export function ambienceMix(daylight: number, morning: number, season: SeasonName, wind = true, hour = 9, evening = 0): Record<Exclude<Bed, "rain">, number> {
  // Dusk: the insects and frogs start while the sun is still up, and the birds settle.
  const night = Math.max(1 - smooth(0.15, 0.55, daylight), 0.6 * evening);
  const day = smooth(0.3, 0.8, daylight);
  const winter = season === "winter";
  const warm = season === "summer" ? 1 : season === "spring" ? 0.8 : season === "autumn" ? 0.7 : 0;
  const birdy = season === "spring" ? 1 : season === "summer" ? 0.85 : season === "autumn" ? 0.5 : 0.2;
  const chorus = morning * smooth(0.05, 0.4, daylight);
  // The midday lull: quieter from about 11 to 3, back for the afternoon and evening.
  const lull = smooth(10, 12, hour) * (1 - smooth(14, 16, hour));
  return {
    crickets: night * warm,
    frogs: night * (season === "spring" || season === "summer" ? 1 : 0),
    dawn: chorus * birdy,
    birds: day * birdy * (1 - 0.6 * chorus) * (1 - 0.6 * lull) * (1 - 0.7 * evening),
    wind: !wind ? 0 : winter ? 0.3 : 0.15,
  };
}

/**
 * That mix with rain falling: the birds and insects go quiet, and the frogs sing on.
 *
 * :param mix: What ambienceMix gives, which the native forest shares (ForestSounds.swift).
 * :param rain: How hard it rains, 0 to 1.
 */
export function inRain(mix: ReturnType<typeof ambienceMix>, rain: number): Record<Bed, number> {
  const dry = 1 - 0.85 * smooth(0.05, 0.5, rain);
  return { ...mix, crickets: dry * mix.crickets, dawn: dry * mix.dawn, birds: dry * mix.birds, rain: smooth(0, 1, rain) ** 0.5 };
}

/**
 * Local solar time in hours: the sun's clock at the forest's place, or the
 * device's clock when the place is not known.
 *
 * :param time: The sky's time, ms since the epoch.
 * :param lon: The place's longitude in degrees east, or null.
 */
export function solarHour(time: number, lon: number | null): number {
  const d = new Date(time);
  if (lon === null) return d.getHours() + d.getMinutes() / 60;
  const h = d.getUTCHours() + d.getUTCMinutes() / 60 + lon / 15;
  return ((h % 24) + 24) % 24;
}

/** Which calls can sound now: owls at night, woodpeckers on warm days. */
export function callsNow(daylight: number, season: SeasonName): Record<keyof typeof CALLS, boolean> {
  return {
    owl: daylight < 0.25,
    woodpecker: daylight > 0.6 && season !== "winter",
  };
}

type Live = {
  ctx: AudioContext;
  master: GainNode;
  beds: Record<Bed, { gain: GainNode; buffer: AudioBuffer | null; loading: boolean; next: number }>;
  calls: Map<string, AudioBuffer | null>;
};
let live: Live | null = null;

async function load(ctx: AudioContext, file: string): Promise<AudioBuffer | null> {
  try {
    const res = await fetch(`sounds/${file}`);
    if (!res.ok) return null;
    return await ctx.decodeAudioData(await res.arrayBuffer());
  } catch {
    return null;
  }
}

function start(): Live | null {
  if (live) return live;
  const ctx = audioContext();
  if (!ctx) return null;
  const master = ctx.createGain();
  master.gain.value = 0;
  master.connect(ctx.destination);
  const beds = {} as Live["beds"];
  for (const name of Object.keys(BEDS) as Bed[]) {
    const gain = ctx.createGain();
    gain.gain.value = 0;
    gain.connect(master);
    beds[name] = { gain, buffer: null, loading: false, next: 0 };
  }
  live = { ctx, master, beds, calls: new Map() };
  return live;
}

/** Queue the bed's next pass if the last one ends soon. */
function keepPlaying(l: Live, name: Bed) {
  const bed = l.beds[name];
  const buf = bed.buffer;
  if (!buf) return;
  const now = l.ctx.currentTime;
  if (bed.next > now + 3) return;
  const first = bed.next < now;
  const at = first ? now + 0.05 : bed.next;
  // A fresh start picks up somewhere in the loop, so every visit does not open on the same bird.
  const offset = first ? Math.random() * Math.max(0, buf.duration - 3 * CROSSFADE) : 0;
  const length = buf.duration - offset;
  const src = l.ctx.createBufferSource();
  src.buffer = buf;
  const env = l.ctx.createGain();
  env.gain.setValueAtTime(0, at);
  env.gain.linearRampToValueAtTime(1, at + CROSSFADE);
  env.gain.setValueAtTime(1, at + length - CROSSFADE);
  env.gain.linearRampToValueAtTime(0, at + length);
  src.connect(env).connect(bed.gain);
  src.start(at, offset);
  src.stop(at + length);
  bed.next = at + length - CROSSFADE;
}

function call(l: Live, kind: keyof typeof CALLS) {
  const spec = CALLS[kind];
  const file = spec.files[Math.floor(Math.random() * spec.files.length)];
  const buf = l.calls.get(file);
  if (buf === undefined) {
    l.calls.set(file, null);
    void load(l.ctx, file).then((b) => { if (b) l.calls.set(file, b); else l.calls.delete(file); });
    return;
  }
  if (!buf) return;
  const src = l.ctx.createBufferSource();
  src.buffer = buf;
  const g = l.ctx.createGain();
  // Near or far, left or right: one owl, somewhere out in the trees.
  g.gain.value = spec.level * (0.35 + 0.65 * Math.random());
  const pan = l.ctx.createStereoPanner();
  pan.pan.value = Math.random() * 1.6 - 0.8;
  src.connect(g).connect(pan).connect(l.master);
  src.start();
}

/** The sounds' context and master, under the volume setting and a voice, once they have started; else null. */
export function soundsOut(): { ctx: AudioContext; master: GainNode } | null {
  return live && { ctx: live.ctx, master: live.master };
}

let boom: AudioBuffer | null = null;

/** A far shell's bang: a low thud and its rumble, and a crack that small speakers can play (ForestSounds.swift). */
function boomBuffer(ctx: AudioContext): AudioBuffer {
  const rate = 44100, buf = ctx.createBuffer(1, Math.floor(1.6 * rate), rate), data = buf.getChannelData(0);
  let low = 0, lower = 0, mid = 0, under = 0;
  for (let i = 0; i < data.length; i++) {
    const t = i / rate;
    const noise = Math.random() * 2 - 1;
    low += (noise - low) * 0.035;
    lower += (low - lower) * 0.06;
    mid += (noise - mid) * 0.16;
    under += (mid - under) * 0.05;
    const crack = (mid - under) * (5 * Math.exp(-16 * t) + Math.exp(-3.5 * t));
    const thud = Math.sin(2 * Math.PI * (48 * t + 1.5 * (1 - Math.exp(-18 * t)))) * Math.exp(-9 * t) * 0.5;
    data[i] = (thud + crack + lower * 5 * Math.exp(-3.2 * t)) * Math.min(1, t * 400) * Math.min(1, (1.6 - t) * 10);
  }
  return buf;
}

/**
 * Fireworks heard from far off, as loud as the other sounds allow.
 *
 * :param delays: Seconds from now to each bang.
 */
export function bang(delays: number[]) {
  if (!live) return;
  const { ctx, master } = live;
  boom ??= boomBuffer(ctx);
  for (const d of delays) {
    const src = ctx.createBufferSource();
    src.buffer = boom;
    const g = ctx.createGain();
    // Low enough for a finale's to overlap.
    g.gain.value = 0.15 + 0.15 * Math.random();
    const pan = ctx.createStereoPanner();
    pan.pan.value = Math.random() * 0.8 - 0.4;
    src.connect(g).connect(pan).connect(master);
    src.start(ctx.currentTime + d);
  }
}

/**
 * Bring the sounds toward the mix for now; call about once a second, and when a voice starts or stops.
 *
 * :param volume: The player's setting, 0 (off) to 1.
 * :param daylight: The sky's daylight.
 * :param morning: How much this is a morning sky.
 * :param season: The forest's season.
 * :param voice: A voice is speaking: fade everything out, fast.
 * :param dt: Seconds since the last call, for the calls' odds.
 * :param wind: Whether the wind blows; still trees are silent ones.
 * :param hour: Local solar time, 0 to 24.
 * :param evening: How much this is an evening sky.
 * :param rain: How hard it rains, 0 to 1.
 */
export function stepAmbience(volume: number, daylight: number, morning: number, season: SeasonName, voice: boolean, dt: number, wind = true, hour = 9, evening = 0, rain = 0) {
  const l = volume > 0.001 ? start() : live;
  if (!l) return;
  const t = l.ctx.currentTime;
  // The loops are mastered at -23 LUFS; the slider's middle plays a level of 1 at about that, its top 6 dB up.
  l.master.gain.setTargetAtTime(voice ? 0 : 2 * volume, t, voice ? 0.1 : 0.6);
  if (volume <= 0.001) return;
  const mix = inRain(ambienceMix(daylight, morning, season, wind, hour, evening), rain);
  for (const name of Object.keys(BEDS) as Bed[]) {
    const bed = l.beds[name];
    const want = mix[name] * BEDS[name].level;
    // Dusk and dawn are slow; a season or clock changed in settings crossfades over a few seconds.
    bed.gain.gain.setTargetAtTime(want, t, 2);
    if (want > 0.001) {
      if (!bed.buffer && !bed.loading) {
        bed.loading = true;
        const { file } = BEDS[name];
        void (file ? load(l.ctx, file) : import("./weatherSound").then((m) => m.rainBuffer(l.ctx))).then((b) => { bed.buffer = b; });
      }
      keepPlaying(l, name);
    } else if (bed.next + CROSSFADE < t) {
      // Out of season or out of hours and its last pass is over: a decoded minute is
      // about 10 MB, so let it go; it loads again, or retries a failed load, when wanted.
      bed.buffer = null;
      bed.loading = false;
    }
  }
  const can = callsNow(daylight, season);
  for (const kind of Object.keys(CALLS) as (keyof typeof CALLS)[]) {
    if (can[kind] && rain < 0.1 && Math.random() < dt / CALLS[kind].every) call(l, kind);
  }
}
