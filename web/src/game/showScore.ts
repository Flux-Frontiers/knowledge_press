import { CUE, LEAF_STARTS, SIGN } from "./swarmScript";

/**
 * The drone show's sound, made from nothing, no files: the drones' hum as they fly,
 * a chime as they wake, Gutenberg's gong and the ring of his type, a rustle for each
 * leaf, the fire, and a slow chord under it all.
 *
 * It is in E flat major for its signature. In German note names B is B flat and S (Es)
 * is E flat, so G, B, S, the sculptor's initials, are that key's own chord; each letter
 * sounds its note as it is written, and '64 its sixth and its fourth, which lead home.
 *
 * Pure: the samples. showSound.ts plays them.
 */

export const SCORE_RATE = 32000;

/** A note's frequency, Hz, from its MIDI number; 63 is the E flat over middle C. */
const hz = (midi: number) => 440 * 2 ** ((midi - 69) / 12);
const smooth = (u: number) => { const v = Math.min(1, Math.max(0, u)); return v * v * (3 - 2 * v); };

/** The chord under each part, from when: MIDI notes, and how loud. */
const CHORDS: [number, number[], number][] = [
  // Bare as they rise, then minor as he gathers.
  [CUE.lift, [39, 46, 53, 58], 0.55],
  [CUE.muster, [36, 48, 55, 63], 0.7],
  // Gutenberg: E flat, in full.
  [CUE.stand - 1, [39, 46, 55, 58, 63, 67], 1],
  [CUE.gather, [44, 51, 60, 63], 0.9],
  // A chord a leaf.
  [LEAF_STARTS[0]!, [36, 48, 55, 58, 63], 0.6],
  [LEAF_STARTS[1]!, [44, 51, 60, 67], 0.6],
  [LEAF_STARTS[2]!, [41, 53, 60, 63, 68], 0.65],
  // It catches on the dominant, and the flame is home.
  [CUE.ignite - 1, [46, 53, 58, 63, 65], 0.95],
  [CUE.burn - 1.5, [39, 46, 55, 58, 63, 67, 70], 1.1],
  // The four of '64 is A flat; then home again.
  [CUE.sign + 5 * SIGN.every, [44, 51, 56, 60, 63], 0.95],
  [CUE.sign + 5 * SIGN.every + 3.6, [39, 46, 55, 58, 63, 67], 1],
  [CUE.fall + 2, [39, 46, 58, 63], 0.6],
  [CUE.unsign + 0.6, [], 0],
];

/** The signature: G, B flat, E flat, a tick for the apostrophe, C and A flat. */
const SIGNATURE = [67, 70, 75, null, 72, 68];

/** When the drones cross between formations, and how hard they work. */
const FLIGHTS: [number, number, number][] = [
  [CUE.lift, CUE.muster, 1],
  [CUE.muster, CUE.stand, 0.8],
  [CUE.gather, CUE.read, 0.85],
  [CUE.kindle, CUE.burn, 0.75],
];

/** :returns: The whole show's left and right channels at SCORE_RATE. */
export function showScore(): [Float32Array<ArrayBuffer>, Float32Array<ArrayBuffer>] {
  const n = Math.ceil(CUE.end * SCORE_RATE);
  const left = new Float32Array(n), right = new Float32Array(n);
  let seed = 1964;
  const rand = () => {
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const noise = () => rand() * 2 - 1;

  /** Adds a sound: `wave` gives its value at seconds since it began. `pan` is -1 left to 1 right. */
  const add = (at: number, long: number, pan: number, wave: (t: number) => number) => {
    const from = Math.max(0, Math.round(at * SCORE_RATE)), to = Math.min(n, Math.round((at + long) * SCORE_RATE));
    const l = Math.cos(((pan + 1) * Math.PI) / 4), r = Math.sin(((pan + 1) * Math.PI) / 4);
    for (let i = from; i < to; i++) {
      const v = wave((i - from) / SCORE_RATE);
      left[i]! += v * l;
      right[i]! += v * r;
    }
  };
  /** A struck bell: partials a bell has, the higher the sooner gone. */
  const bell = (at: number, midi: number, gain: number, long: number, pan: number) => {
    const w = 2 * Math.PI * hz(midi);
    add(at, long, pan, (t) => gain * Math.min(1, t * 300) * smooth((long - t) * 4)
      * (Math.sin(w * t) * Math.exp((-4.5 * t) / long) + 0.4 * Math.sin(2.003 * w * t) * Math.exp((-8 * t) / long) + 0.16 * Math.sin(3.01 * w * t) * Math.exp((-14 * t) / long) + 0.07 * Math.sin(5.4 * w * t) * Math.exp((-28 * t) / long)));
  };

  // The chords: each note two voices a hair apart, one to a side, swelling in and out over the next.
  CHORDS.forEach(([at, notes, loud], k) => {
    const next = CHORDS[k + 1]?.[0] ?? CUE.end, rise = 1.8, long = next - at + 2.4;
    notes.forEach((midi, j) => {
      const gain = (0.05 * loud) / (1 + 0.035 * Math.max(0, midi - 50));
      for (const side of [-1, 1]) {
        const w = 2 * Math.PI * hz(midi) * (1 + side * 0.0013), slow = 0.21 + 0.05 * j;
        add(at, long, side * 0.7, (t) => gain * smooth(t / rise) * smooth((long - t) / 2.4) * (0.85 + 0.15 * Math.sin(2 * Math.PI * slow * t + j))
          * (Math.sin(w * t) + 0.35 * Math.sin(2 * w * t) + 0.14 * Math.sin(3 * w * t) + 0.05 * Math.sin(4 * w * t)));
      }
    });
  });

  // They wake in a ring that runs outward, up the key's five-note scale.
  [63, 65, 67, 70, 72, 75, 77, 79, 82, 84, 87].forEach((midi, i) => bell(CUE.wake + 0.18 * i, midi + 12, 0.028, 1.6, i % 2 ? 0.6 : -0.6));

  // The swarm: many small rotors, each a little off the rest, that work harder as they fly.
  for (let v = 0; v < 12; v++) {
    const off = 1 + (rand() - 0.5) * 0.05, wander = 0.4 + rand() * 0.9, phase = rand() * 6.28;
    FLIGHTS.forEach(([from, to, loud]) => {
      const long = to - from + 1;
      let turn = phase;
      add(from, long, (v / 11) * 1.6 - 0.8, (t) => {
        const work = Math.sin(Math.PI * Math.min(1, t / long)) ** 1.5;
        turn += (2 * Math.PI * 155.6 * off * (0.8 + 0.42 * work + 0.012 * Math.sin(wander * 6.28 * t + phase))) / SCORE_RATE;
        return 0.015 * loud * work * (Math.sin(turn) + 0.5 * Math.sin(2 * turn) + 0.3 * Math.sin(3 * turn + phase));
      });
    });
  }

  // Gutenberg: a gong each time the light runs down him.
  for (let t = CUE.stand + 0.5; t < CUE.gather - 1; t += 1.35 / 0.42) {
    bell(t, 39, 0.15, 5, 0);
    bell(t, 46, 0.05, 4, 0.2);
  }
  // Metal type rings as it flares: a hard, bright strike, and the air rushing out of it.
  for (const [ratio, gain] of [[1, 0.06], [2.76, 0.045], [5.4, 0.03], [8.9, 0.015]] as const) {
    add(CUE.gather, 3, -0.2, (t) => gain * Math.min(1, t * 1500) * Math.exp(-t * (1.6 + 0.5 * ratio)) * Math.sin(2 * Math.PI * hz(75) * ratio * t));
  }
  const rush = (at: number, long: number, gain: number, low: number, high: number, peak: number) => {
    // Noise through a band that opens to its loudest and closes again.
    let a = 0, b = 0;
    add(at, long, 0, (t) => {
      const u = t / long, up = u < peak ? smooth(u / peak) : smooth((1 - u) / (1 - peak));
      const k = low + (high - low) * up;
      a += (noise() - a) * k;
      b += (a - b) * k * 0.3;
      return gain * up * (a - b);
    });
  };
  rush(CUE.gather - 0.4, 4, 0.12, 0.03, 0.25, 0.25);

  // Each leaf: paper lifting, sliding over in the air, and lying down; and a broken chord with it.
  LEAF_STARTS.forEach((at, leaf) => {
    let low = 0, crinkle = 0;
    const over = 3.6;
    add(at + 0.2, over + 0.5, 0, (t) => {
      if (rand() < 0.004) crinkle = 0.5 + rand();
      crinkle *= 0.996;
      const v = noise();
      low += (v - low) * 0.35;
      return (v - low) * 0.085 * Math.sin(Math.PI * Math.min(1, t / over)) ** 2 * (0.45 + crinkle);
    });
    let soft = 0;
    add(at + over, 0.5, -0.5, (t) => { soft += (noise() - soft) * 0.12; return 0.35 * soft * Math.min(1, t * 90) * Math.exp(-14 * t); });
    [[60, 63, 67, 70, 75], [56, 63, 67, 72, 75], [60, 65, 68, 72, 77]][leaf]!.forEach((midi, i) => bell(at + 0.5 + 0.34 * i, midi, 0.05, 2.6, 0.7 - 0.35 * i));
  });

  // It catches, roars up as the flame, and burns on low until the embers fall.
  rush(CUE.ignite, 4.5, 0.2, 0.01, 0.12, 0.55);
  rush(CUE.kindle, 8, 0.24, 0.01, 0.09, 0.5);
  const fire = (t: number) => smooth((t - CUE.ignite) / 3) * (1 - smooth((t - CUE.fall) / 6));
  for (const side of [-0.6, 0.6]) {
    let a = 0, b = 0, snap = 0;
    add(CUE.ignite, CUE.fall + 6 - CUE.ignite, side, (t) => {
      a += (noise() - a) * 0.02;
      b += (a - b) * 0.05;
      if (rand() < 7 / SCORE_RATE) snap = 0.4 + rand();
      snap *= 0.985;
      return fire(CUE.ignite + t) * (1.1 * b * (0.8 + 0.2 * Math.sin(3.1 * t + side)) + 0.035 * snap * noise());
    });
  }

  // The signature, a letter at a time.
  SIGNATURE.forEach((midi, letter) => {
    const at = CUE.sign + SIGN.every * letter + 0.15;
    if (midi === null) { bell(at, 99, 0.018, 0.5, 0.1); return; }
    bell(at, midi, 0.2, 4, -0.3 + 0.12 * letter);
    bell(at, midi + 12, 0.04, 3, -0.3 + 0.12 * letter);
  });
  // Embers: fewer and lower as they fall.
  const scale = [87, 84, 82, 79, 77, 75, 72, 70, 67, 65, 63];
  for (let i = 0; i < 22; i++) {
    const u = i / 22;
    bell(CUE.fall + 0.6 + 6.2 * u ** 1.2, scale[Math.min(10, Math.floor(u * 9 + rand() * 2.5))]!, 0.03 * (1 - 0.6 * u), 1.6, rand() * 1.6 - 0.8);
  }
  // Once more, slowly, with only the initials left alight.
  [67, 70, 75].forEach((midi, i) => bell(CUE.unsign - 2.4 + 0.8 * i, midi, 0.1, 4.5, 0));

  return finish(left, right);
}

/** The room it sounds in, and an even loudness that never clips. */
function finish(left: Float32Array<ArrayBuffer>, right: Float32Array<ArrayBuffer>): [Float32Array<ArrayBuffer>, Float32Array<ArrayBuffer>] {
  const n = left.length;
  let peak = 0;
  [left, right].forEach((x, side) => {
    const wet = new Float32Array(n);
    // Schroeder's reverb: combs side by side, dulled as they repeat, then two all-passes.
    for (const ms of [41.1, 47.3, 53.9, 61.7]) {
      const d = Math.round(((ms + side * 1.3) * SCORE_RATE) / 1000), line = new Float32Array(d);
      let dull = 0;
      for (let i = 0, k = 0; i < n; i++, k = k + 1 === d ? 0 : k + 1) {
        const out = line[k]!;
        dull += (out - dull) * 0.55;
        line[k] = x[i]! + dull * 0.84;
        wet[i]! += out * 0.25;
      }
    }
    for (const ms of [5.3, 1.9]) {
      const d = Math.round((ms * SCORE_RATE) / 1000), line = new Float32Array(d);
      for (let i = 0, k = 0; i < n; i++, k = k + 1 === d ? 0 : k + 1) {
        const out = line[k]!, v = wet[i]! + out * 0.6;
        line[k] = v;
        wet[i] = out - 0.6 * v;
      }
    }
    for (let i = 0; i < n; i++) {
      x[i] = (x[i]! + 0.32 * wet[i]!) * smooth((n - i) / SCORE_RATE);
      peak = Math.max(peak, Math.abs(x[i]!));
    }
  });
  for (const x of [left, right]) for (let i = 0; i < n; i++) x[i]! *= 0.89 / peak;
  return [left, right];
}
