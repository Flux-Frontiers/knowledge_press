/**
 * The Cyberwing's sound, made with WebAudio, no files: an electric turbine's
 * whine over a low thrum and a rush of air, as one loop whose rate carries the
 * engines' spool and the Doppler shift (flyoverScript.ts flyoverSound), and
 * two cues on a landing: a soft thump at the touchdown, and a clunk and a
 * two-note chime when the crate is set down. It plays through the forest's
 * sounds (ambience.ts), so the volume setting, silent mode and a voice govern
 * it as they do the birds. ForestSounds.swift makes the same sounds.
 */

import { soundsOut } from "./ambience";

const RATE = 44100;
/** The loop's length, seconds: every partial turns a whole number of times in it. */
const LOOP = 10;
/** The engines' loudness close by, into the sounds' master. */
const GAIN = 0.3;

/** The partials, Hz and gain: the turbine's whine and its beating twin, its harmonics, and the thrum. */
const PARTIALS: [number, number][] = [[740, 0.25], [740.4, 0.25], [1480, 0.15], [2220, 0.08], [92, 0.3], [184, 0.15]];

/** Ten seconds of the engines, which loop. */
function loop(ctx: BaseAudioContext): AudioBuffer {
  const n = LOOP * RATE, buf = ctx.createBuffer(1, n, RATE), x = buf.getChannelData(0);
  // One sine table, stepped through by whole turns: no sin per sample.
  const sine = new Float32Array(n);
  for (let i = 0; i < n; i++) sine[i] = Math.sin((2 * Math.PI * i) / n);
  for (const [f, g] of PARTIALS) {
    const turns = Math.round(f * LOOP);
    for (let i = 0, at = 0; i < n; i++, at = (at + turns) % n) x[i]! += g * sine[at]!;
  }
  // The rush: noise under two one-pole low-passes, run round the loop twice so its seam is smooth.
  const noise = new Float32Array(n);
  for (let i = 0; i < n; i++) noise[i] = Math.random() * 2 - 1;
  let a = 0, b = 0;
  for (let pass = 0; pass < 2; pass++) {
    for (let i = 0; i < n; i++) {
      a += (noise[i]! - a) * 0.12;
      b += (a - b) * 0.12;
      if (pass) x[i]! += 1.8 * b;
    }
  }
  let peak = 0;
  for (let i = 0; i < n; i++) peak = Math.max(peak, Math.abs(x[i]!));
  for (let i = 0; i < n; i++) x[i]! /= peak;
  return buf;
}

/** The touchdown: a low thump sliding down, and a puff of air. */
function thump(ctx: BaseAudioContext): AudioBuffer {
  const n = RATE, buf = ctx.createBuffer(1, n, RATE), x = buf.getChannelData(0);
  let low = 0;
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    low += (Math.random() * 2 - 1 - low) * 0.05;
    x[i] = (Math.sin(2 * Math.PI * (40 * t + 0.6 * (1 - Math.exp(-6 * t)))) * 0.7 + low * 2) * Math.exp(-7 * t) * Math.min(1, t * 200);
  }
  return buf;
}

/** The crate set down: a clunk, then two notes a fifth apart, C6 and G6. */
function chime(ctx: BaseAudioContext): AudioBuffer {
  const n = Math.floor(1.8 * RATE), buf = ctx.createBuffer(1, n, RATE), x = buf.getChannelData(0);
  let low = 0;
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    low += (Math.random() * 2 - 1 - low) * 0.2;
    let v = (Math.sin(2 * Math.PI * 120 * t) * 0.6 + low) * Math.exp(-25 * t);
    for (const [at, f] of [[0.25, 1046.5], [0.4, 1568]] as const) {
      const u = t - at;
      if (u > 0) v += (Math.sin(2 * Math.PI * f * u) + 0.3 * Math.sin(4 * Math.PI * f * u)) * 0.25 * Math.exp(-3 * u) * Math.min(1, u * 400);
    }
    x[i] = v * Math.min(1, (1.8 - t) * 10);
  }
  return buf;
}

type Wing = { src: AudioBufferSourceNode; low: BiquadFilterNode; out: GainNode };
let wing: Wing | null = null;
let buffers: { loop: AudioBuffer; touchdown: AudioBuffer; crate: AudioBuffer } | null = null;
let warming = false;

function made(ctx: AudioContext) {
  buffers ??= { loop: loop(ctx), touchdown: thump(ctx), crate: chime(ctx) };
  return buffers;
}

/**
 * Bring the engines' sound toward the craft as heard now, eased; null lets it go.
 *
 * :param sound: flyoverSound's loudness, rate and cutoff, or null when no craft is in the sky or the forest is paused.
 */
export function setWing(sound: { level: number; rate: number; cutoff: number } | null) {
  const out = soundsOut();
  if (!out) return;
  const { ctx, master } = out;
  const now = ctx.currentTime;
  if (!sound) {
    // The loop takes a frame or so to make: make it in a quiet moment, before a craft comes.
    if (!buffers && !warming) {
      warming = true;
      (window.requestIdleCallback ?? ((f: () => void) => window.setTimeout(f, 1000)))(() => made(ctx));
    }
    if (!wing) return;
    wing.out.gain.setTargetAtTime(0, now, 0.25);
    wing.src.stop(now + 1.5);
    wing = null;
    return;
  }
  if (!wing) {
    const src = ctx.createBufferSource();
    src.buffer = made(ctx).loop;
    src.loop = true;
    const low = ctx.createBiquadFilter();
    low.type = "lowpass";
    const g = ctx.createGain();
    g.gain.value = 0;
    src.connect(low).connect(g).connect(master);
    src.start(now, Math.random() * LOOP);
    wing = { src, low, out: g };
  }
  wing.out.gain.setTargetAtTime(GAIN * Math.min(1, sound.level), now, 0.25);
  wing.src.playbackRate.setTargetAtTime(sound.rate, now, 0.1);
  wing.low.frequency.setTargetAtTime(sound.cutoff, now, 0.25);
}

/**
 * A landing's cue, as loud as its distance allows.
 *
 * :param kind: The touchdown, or the crate set down.
 * :param away: Meters from the listener to where it happens.
 */
export function wingCue(kind: "touchdown" | "crate", away: number) {
  const out = soundsOut();
  if (!out) return;
  const { ctx, master } = out;
  const src = ctx.createBufferSource();
  src.buffer = made(ctx)[kind];
  const g = ctx.createGain();
  g.gain.value = (kind === "touchdown" ? 0.5 : 0.35) * (30 / (30 + away));
  src.connect(g).connect(master);
  src.start();
}
