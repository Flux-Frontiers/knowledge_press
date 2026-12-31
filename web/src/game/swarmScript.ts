import { FIGURES } from "./droneFigures";
import { PAD_R, PAD_TOP } from "./visitorScript";

/**
 * The drone show (`?drones`): a thousand lit drones wake on the landing field,
 * rise into a loose cloud, and gather into the Flame of Knowledge, which burns
 * over the field and then falls as embers. Then it plays again.
 *
 * Pure: where every drone is and its color at a time. DroneShow.tsx draws them.
 * Local to the pad: y up from the ground, and +x toward the road, where the
 * audience is. The figure faces the audience.
 */

type Vec3 = [number, number, number];

/** Seconds into the show at which each part begins. */
export const CUE = { wake: 0.5, lift: 3.5, gather: 14, burn: 22, fall: 38, end: 47 };
/** The flame's height and how high its foot hangs, m. */
export const FLAME = { tall: 36, foot: 21 };
/** The cloud: how far out and how high it reaches, and radians a second it turns. */
const CLOUD = { r: 21, low: 20, high: 46, turn: 0.16 };
/** Radians the flame turns each way as it burns, about facing the camera. */
const FLAME_TURN = 0.3;
/** Meters the tip sways; the foot stays still. */
const SWAY = 1.3;

/** Linear colors: Art Techno's solder green waking, then a real flame's, coolest first. */
const JADE: Vec3 = [0.03, 0.6, 0.27];
const RED: Vec3 = [0.9, 0.022, 0.002];
const ORANGE: Vec3 = [1, 0.13, 0.004];
const YELLOW: Vec3 = [1, 0.46, 0.02];
const HOT: Vec3 = [1, 0.74, 0.22];
const BLUE: Vec3 = [0.03, 0.12, 1];
const EMBER: Vec3 = [0.8, 0.05, 0.004];

const clamp01 = (v: number) => Math.min(1, Math.max(0, v));
/** Eased from rest to rest. */
const ease = (u: number) => { const v = clamp01(u); return v * v * v * (v * (v * 6 - 15) + 10); };
/** A steady 0..1 for a drone, different for each `salt`. */
const chance = (i: number, salt: number) => { const v = Math.sin(i * 127.1 + salt * 311.7) * 43758.5453; return v - Math.floor(v); };

/** A figure's points, one unit tall, foot at the origin. */
export function figure(name: keyof typeof FIGURES): Vec3[] {
  const bytes = Uint8Array.from(atob(FIGURES[name]), (c) => c.charCodeAt(0));
  const v = new DataView(bytes.buffer);
  return Array.from({ length: bytes.length / 6 }, (_, i) => [0, 2, 4].map((k) => v.getInt16(i * 6 + k, true) / 32767) as Vec3);
}

/**
 * Pairs each point of one formation with a point of another, neighbors with
 * neighbors, so the drones cross over as a flock. Both are halved again and
 * again along whichever axis the target is longest on.
 *
 * :returns: For each point of `from`, its index in `to`.
 */
export function pairUp(from: Vec3[], to: Vec3[]): number[] {
  const out = new Array<number>(from.length);
  const split = (a: number[], b: number[]) => {
    if (a.length < 2) { if (a.length) out[a[0]!] = b[0]!; return; }
    let axis = 0, widest = -1;
    for (let k = 0; k < 3; k++) {
      const v = b.map((i) => to[i]![k]!), span = Math.max(...v) - Math.min(...v);
      if (span > widest) { widest = span; axis = k; }
    }
    a.sort((i, j) => from[i]![axis]! - from[j]![axis]!);
    b.sort((i, j) => to[i]![axis]! - to[j]![axis]!);
    const half = a.length >> 1;
    split(a.slice(0, half), b.slice(0, half));
    split(a.slice(half), b.slice(half));
  };
  split(from.map((_, i) => i), to.map((_, i) => i));
  return out;
}

/** The nearest `count` places to the pad's middle on a square grid that fills it. */
function padGrid(count: number): Vec3[] {
  const r = PAD_R - 0.7, step = r * Math.sqrt(Math.PI / count);
  const n = Math.ceil(r / step) + 2, out: Vec3[] = [];
  for (let i = -n; i <= n; i++) for (let k = -n; k <= n; k++) out.push([(i + 0.5) * step, PAD_TOP + 0.12, (k + 0.5) * step]);
  return out.sort((a, b) => Math.hypot(a[0], a[2]) - Math.hypot(b[0], b[2])).slice(0, count);
}

const turned = ([x, y, z]: Vec3, a: number): Vec3 => [x * Math.cos(a) + z * Math.sin(a), y, z * Math.cos(a) - x * Math.sin(a)];

export type DroneShow = {
  count: number;
  /** Writes each drone's place, and its linear color (black when dark), at a time into the show. */
  at: (t: number, places: Float32Array, colors: Float32Array) => void;
};

/** :param count: Drones to fly, at most the points a figure has. */
export function droneShow(count = 1000): DroneShow {
  const pad = padGrid(count);
  // The model faces +z; the audience is at +x.
  const flame = figure("flame").slice(0, count).map((p) => turned(p, Math.PI / 2));
  const loose = Array.from({ length: count }, (_, i): Vec3 => {
    // Evenly through a flattened ball.
    const a = chance(i, 1) * 2 * Math.PI, out = Math.cbrt(chance(i, 2)), up = 2 * chance(i, 3) - 1;
    const r = CLOUD.r * out * Math.sqrt(1 - up * up);
    return [r * Math.cos(a), (CLOUD.low + CLOUD.high) / 2 + ((CLOUD.high - CLOUD.low) / 2) * out * up, r * Math.sin(a)];
  });

  const toCloud = pairUp(pad, loose);
  const cloud = toCloud.map((j) => loose[j]!);
  // Paired as the cloud has turned by the middle of the crossing.
  const crossing = (CUE.gather + CUE.burn) / 2;
  const toFlame = pairUp(cloud.map((p) => turned(p, CLOUD.turn * crossing)), flame.map((p) => turned(p, -bearing(crossing))).map(([x, y, z]) => [x * FLAME.tall, FLAME.foot + y * FLAME.tall, z * FLAME.tall]));
  const mine = toFlame.map((j) => flame[j]!);

  /** Where a drone of the cloud is, wandering a little. */
  const inCloud = (i: number, t: number): Vec3 => {
    const [x, y, z] = turned(cloud[i]!, CLOUD.turn * t), a = chance(i, 4) * 6.28;
    return [x + 0.9 * Math.sin(t * 0.7 + a), y + 1.1 * Math.sin(t * 0.55 + a * 2), z + 0.9 * Math.cos(t * 0.6 + a)];
  };
  /** Where it is in the flame, which turns slowly and sways more toward the tip. */
  const inFlame = (i: number, t: number): Vec3 => {
    const [x, h, z] = turned(mine[i]!, FLAME_TURN * Math.sin((t - CUE.burn) * 0.4) - bearing(t));
    const sway = SWAY * h * h;
    return [x * FLAME.tall + sway * Math.sin(t * 1.3 - h * 3.5), FLAME.foot + h * FLAME.tall, z * FLAME.tall + sway * Math.sin(t * 1.7 - h * 4 + 1)];
  };

  const at = (t: number, places: Float32Array, colors: Float32Array) => {
    for (let i = 0; i < count; i++) {
      const home = pad[i]!, out = Math.hypot(home[0], home[2]) / PAD_R;
      const h = mine[i]![1];
      // The middle of the pad goes up first, and the flame is lit from its foot.
      const up = ease((t - CUE.lift - 2.6 * out - 0.5 * chance(i, 5)) / 6);
      const over = ease((t - CUE.gather - 3.2 * h - 0.6 * chance(i, 6)) / 4.2);
      const fallen = Math.max(0, t - CUE.fall - 2.8 * (1 - h) - 0.8 * chance(i, 7));

      let p: Vec3 = home;
      if (up > 0) {
        const c = inCloud(i, t);
        // Straight up off the pad, and out as it climbs.
        p = [home[0] + (c[0] - home[0]) * up * up, home[1] + (c[1] - home[1]) * up, home[2] + (c[2] - home[2]) * up * up];
      }
      if (over > 0) {
        const f = inFlame(i, Math.min(t, CUE.fall + 20));
        p = [p[0] + (f[0] - p[0]) * over, p[1] + (f[1] - p[1]) * over, p[2] + (f[2] - p[2]) * over];
        // They sweep round the flame on the way in.
        p = turned(p, 0.9 * Math.sin(Math.PI * over) * (1 - over));
      }
      if (fallen > 0) {
        const a = chance(i, 8) * 6.28;
        const drop = 5 * (fallen - 1 + Math.exp(-fallen)), drift = 1.2 * fallen * fallen / (1 + fallen);
        p = [p[0] + drift * Math.cos(a), Math.max(PAD_TOP, p[1] - drop), p[2] + drift * Math.sin(a)];
      }

      // Lit in a ring that runs out from the middle, with a flash as each comes on.
      const lit = t - CUE.wake - 1.8 * out;
      const flash = lit > 0 ? Math.exp(-4 * lit) : 0;
      let level = lit > 0 ? 0.45 + 0.4 * up + 0.1 * Math.sin(t * 2 + chance(i, 9) * 6.28) + flash : 0;
      let color: Vec3 = JADE;
      if (over > 0) {
        // Hottest low down round its heart, red at the edges and the tip, blue at the
        // foot, with tongues of light running up it.
        const tongue = (0.5 + 0.5 * Math.sin(t * 3.1 - h * 9 + 2 * Math.sin(mine[i]![2] * 14 + t * 0.6))) ** 3;
        const heat = 3 * clamp01(0.95 - 0.85 * h - 2.1 * Math.abs(mine[i]![2]) + 0.4 * tongue);
        const burning = heat < 1 ? mix(RED, ORANGE, heat) : heat < 2 ? mix(ORANGE, YELLOW, heat - 1) : mix(YELLOW, HOT, heat - 2);
        const fire = mix(BLUE, burning, clamp01((h - 0.015) / 0.075));
        color = mix(JADE, fire, over);
        level += (0.55 + 0.75 * tongue - level) * over;
      }
      if (fallen > 0) {
        color = mix(color, EMBER, clamp01(fallen / 2));
        level *= clamp01(1 - fallen / 4.5) * (0.7 + 0.3 * Math.sin(t * 13 + chance(i, 10) * 6.28));
      }
      places.set(p, i * 3);
      colors[i * 3] = color[0] * level; colors[i * 3 + 1] = color[1] * level; colors[i * 3 + 2] = color[2] * level;
    }
  };
  return { count, at };
}

function mix(a: Vec3, b: Vec3, u: number): Vec3 {
  return [a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u];
}

/** The camera's bearing about the pad, radians: slowly round, off the redwood behind. */
function bearing(t: number): number {
  return -0.55 * ease((t - CUE.lift) / 24) - 0.012 * Math.max(0, t - CUE.lift);
}

/** The camera: low by the pad as they wake, then back and up with them, and slowly round the flame. */
export function showCamera(t: number): { cam: Vec3; look: Vec3 } {
  const back = ease((t - CUE.lift - 0.5) / 9), fall = ease((t - CUE.fall) / 7);
  const a = bearing(t);
  const r = 15 + 49 * back;
  return {
    cam: [r * Math.cos(a), 3.2 + 22 * back, r * Math.sin(a)],
    look: [0, 0.6 + 36 * back - 12 * fall, 0],
  };
}
