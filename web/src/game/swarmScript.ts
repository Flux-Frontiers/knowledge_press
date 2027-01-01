import { FIGURES } from "./droneFigures";
import { DIGITS } from "./newYearDrop";
import { PAD_R, PAD_TOP } from "./visitorScript";

/**
 * The drone show (`?drones`): a thousand or so lit drones wake on the landing field,
 * rise into a loose cloud, and gather into Gutenberg, holding up a piece of type. The type
 * flares, and out of it comes an open book. Its leaves turn, the last
 * pages catch fire, and out of them rises the Flame of Knowledge, which burns over
 * the field, signed with its sculptor's initials, and then falls as embers. Then it plays again.
 *
 * Pure: where every drone is and its color at a time. DroneShow.tsx draws them.
 * Local to the pad: y up from the ground, and +x toward the road. The book and
 * the flame face the camera.
 */

type Vec3 = [number, number, number];

/** Seconds into the show at which each part begins. */
export const CUE = { wake: 0.5, lift: 3.5, muster: 12, stand: 20, gather: 28, read: 36, ignite: 48.5, kindle: 50.5, burn: 58.5, sign: 62, fall: 74.5, unsign: 82.5, end: 85.5 };
/** Gutenberg's height and how high his feet are, m. The type he holds up is above `type`, a share of his height. */
export const STATUE = { tall: 45, foot: 23, type: 0.9 };
/** The flame's height and how high its foot hangs, m. */
export const FLAME = { tall: 36, foot: 33 };
/** "GBS '64" under the flame, for George B. Suchanek, 1964: its letters' height, how high they hang, m, and seconds from one letter to the next. */
export const SIGN = { tall: 5, foot: 25, every: 0.5 };
/** The cloud: how far out and how high it reaches, and radians a second it turns. */
const CLOUD = { r: 21, low: 20, high: 46, turn: 0.16 };
/** Radians the flame turns each way as it burns, about facing the camera. */
const FLAME_TURN = 0.3;
/** Meters the tip sways; the foot stays still. */
const SWAY = 1.3;
/** Radians the drones sweep round the pad between formations. */
const SWEEP = 0.9;

/** Linear colors: Art Techno's solder green waking, then a real flame's, coolest first. */
const JADE: Vec3 = [0.03, 0.6, 0.27];
const RED: Vec3 = [0.9, 0.022, 0.002];
const ORANGE: Vec3 = [1, 0.13, 0.004];
const YELLOW: Vec3 = [1, 0.46, 0.02];
const HOT: Vec3 = [1, 0.74, 0.22];
const BLUE: Vec3 = [0.03, 0.12, 1];
/** The book's print and its cover. */
const PRINT: Vec3 = [0.85, 0.4, 0.13];
/** Gutenberg, in shade and in light. */
const BRONZE: Vec3 = [0.7, 0.13, 0.015];
const GILT: Vec3 = [1, 0.5, 0.07];
const LEATHER: Vec3 = [0.75, 0.03, 0.02];
const INK: Vec3 = [1, 0.42, 0.06];
const EMBER: Vec3 = [0.8, 0.05, 0.004];

const clamp01 = (v: number) => Math.min(1, Math.max(0, v));
/** Eased from rest to rest. */
const ease = (u: number) => { const v = clamp01(u); return v * v * v * (v * (v * 6 - 15) + 10); };
/** A steady 0..1 for a drone, different for each `salt`. */
const chance = (i: number, salt: number) => { const v = Math.sin(i * 127.1 + salt * 311.7) * 43758.5453; return v - Math.floor(v); };

/** A figure's points, one unit tall, foot at the origin and facing +x, each with how brightly it is lit, 0 to 1. */
export function figure(name: keyof typeof FIGURES): { at: Vec3; shade: number }[] {
  const bytes = Uint8Array.from(atob(FIGURES[name]), (c) => c.charCodeAt(0));
  const v = new DataView(bytes.buffer);
  return Array.from({ length: bytes.length / 8 }, (_, i) => {
    const [x, y, z, shade] = [0, 2, 4, 6].map((k) => v.getInt16(i * 8 + k, true) / 32767) as [number, number, number, number];
    // The models face +z.
    return { at: turned([x, y, z], Math.PI / 2), shade };
  });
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

/**
 * The open book: where each of its lights sits. `out` runs across a page from the
 * spine, 0 to 1, and `down` from its head to its foot. A sheet is one page's print: 0 lies
 * on the left throughout, 1 to 3 are the leaves that turn, 4 is under them on the right.
 */
type Mark = { part: "cover" | "edge" | "print"; sheet: number; side: 1 | -1; out: number; down: number };

/** A page's width and height, m; the height of the book's middle; and how far it leans back, radians. */
export const BOOK = { wide: 17, tall: 25, middle: 46, lean: 0.12 };
const LEAVES = 3;
/** Seconds a leaf takes to turn, and between one's start and the next's. */
const TURN = { takes: 4.2, every: 3.5 };
/** Seconds into the show at which each leaf starts to turn. */
export const LEAF_STARTS = Array.from({ length: LEAVES }, (_, k) => CUE.read + k * TURN.every);
/** How far the cover shows past the pages, as a share of them. */
const BOARD = 0.07;

type Line = [number, number, number, number];
type Spot = { letter: number; at: Vec3 };

/** The initials' strokes, on the year sign's grid (newYearDrop.ts), 4 wide and 6 tall from the bottom left. */
const LETTERS: [number, number][][][] = [
  [[[4, 5], [3, 6], [1, 6], [0, 5], [0, 1], [1, 0], [3, 0], [4, 1], [4, 3], [2, 3]]],
  [[[0, 0], [0, 6], [3, 6], [4, 5], [4, 4], [3, 3], [0, 3]], [[3, 3], [4, 2], [4, 1], [3, 0], [0, 0]]],
  [[[4, 5], [3, 6], [1, 6], [0, 5], [0, 4], [1, 3], [3, 3], [4, 2], [4, 1], [3, 0], [1, 0], [0, 1]]],
  [[[1, 6], [0.4, 4.6]]],
  DIGITS[6]!,
  DIGITS[4]!,
];

/** The initials' lights, upright and facing +x over the ground, middled on the pad. */
function signSpots(): Spot[] {
  const unit = SIGN.tall / 6, starts = [0, 5.6, 11.2, 17.6, 19.6, 25.2], middle = (starts[5]! + 4) / 2;
  return LETTERS.flatMap((strokes, letter) => strokes.flatMap((pts) => {
    const lines = pts.slice(1).map(([c, d], i): Line => [...pts[i]!, c, d]);
    const long = lines.reduce((sum, [a, b, c, d]) => sum + Math.hypot(c - a, d - b), 0);
    // The audience's right is -z.
    return spread(lines, Math.max(3, Math.round(long / 0.72))).map(([x, y]): Spot => ({ letter, at: [0, SIGN.foot + y * unit, (middle - starts[letter]! - x) * unit] }));
  }));
}

/** `count` places spread evenly along lines, on a grid whose cells are `wide` by `tall`. */
function spread(lines: Line[], count: number, wide = 1, tall = 1): [number, number][] {
  const long = lines.map(([a, b, c, d]) => Math.hypot((c - a) * wide, (d - b) * tall));
  const total = long.reduce((a, b) => a + b, 0);
  return Array.from({ length: count }, (_, i) => {
    let at = ((i + 0.5) / count) * total, k = 0;
    while (k < lines.length - 1 && at > long[k]!) at -= long[k++]!;
    const [a, b, c, d] = lines[k]!, u = at / long[k]!;
    return [a + (c - a) * u, b + (d - b) * u];
  });
}

/** `count` marks spread evenly along lines across a sheet. */
const along = (lines: Line[], count: number, mark: Omit<Mark, "out" | "down">): Mark[] =>
  spread(lines, count, BOOK.wide, BOOK.tall).map(([out, down]) => ({ ...mark, out, down }));

function bookMarks(count: number): Mark[] {
  const marks: Mark[] = [];
  for (let sheet = 0; sheet <= LEAVES + 1; sheet++) {
    const side = sheet === 0 ? -1 : 1;
    // Ten lines of print, a paragraph ending short here and there.
    for (let line = 0; line < 10; line++) {
      const short = chance(sheet * 10 + line, 11) < 0.25 ? 0.55 : 1;
      for (let k = 0; k < Math.round(11 * short); k++) marks.push({ part: "print", sheet, side, out: 0.17 + 0.068 * k, down: 0.11 + 0.086 * line });
    }
    if (sheet > 0 && sheet <= LEAVES) marks.push(...along([[0, 0, 1, 0], [1, 0, 1, 1], [1, 1, 0, 1]], 48, { part: "edge", sheet, side }));
  }
  const left = count - marks.length, cover = Math.round(left * 0.23), page = Math.round(left * 0.25);
  const over = 1 + BOARD, head = -BOARD / 1.5, foot = 1 - head;
  for (const side of [1, -1] as const) {
    marks.push(...along([[0, 0, 1, 0], [1, 0, 1, 1], [1, 1, 0, 1]], page, { part: "edge", sheet: -1, side }));
    marks.push(...along([[0, head, over, head], [over, head, over, foot], [over, foot, 0, foot]], cover, { part: "cover", sheet: -1, side }));
  }
  marks.push(...along([[0, 0, 0, 1]], count - marks.length, { part: "edge", sheet: -1, side: 1 }));
  return marks;
}

/** How far a leaf (1 to LEAVES) has turned, 0 to 1. */
const turnedBy = (leaf: number, t: number) => clamp01((t - LEAF_STARTS[leaf - 1]!) / TURN.takes);

/** Where one of the book's lights is, upright and facing +x, about the book's middle. */
function inBook(m: Mark, t: number): Vec3 {
  // The outer edge leads, so a leaf bends as it goes over.
  const lead = 0.13, p = m.sheet >= 1 && m.sheet <= LEAVES ? turnedBy(m.sheet, t) : 0;
  const u = clamp01(p * (1 + lead) - lead * (1 - m.out)), a = Math.PI * u * u * (3 - 2 * u);
  // An open page swells near the spine and lies flat at its edge; the cover is flat, behind.
  const swell = m.part === "cover" ? -0.9 : 2.8 * Math.sin(Math.PI * Math.min(1, m.out) ** 0.55) + (m.sheet > 0 ? 0.12 * (LEAVES - m.sheet) * Math.cos(a) : 0);
  const across = m.side * m.out * BOOK.wide * Math.cos(a), up = (0.5 - m.down) * BOOK.tall;
  const toward = swell * Math.cos(a) ** 2 + m.out * BOOK.wide * Math.sin(a);
  // Leaned back, head away; the audience's right is -z.
  const c = Math.cos(BOOK.lean), s = Math.sin(BOOK.lean);
  return [toward * c - up * s, up * c + toward * s, -across];
}

/** How bright a sheet's print is: off while another leaf lies over it. */
function shown(sheet: number, t: number): number {
  const uncovered = sheet >= 2 ? clamp01(turnedBy(sheet - 1, t) * 6 - 0.6) : 1;
  const covered = sheet < LEAVES ? clamp01(turnedBy(sheet + 1, t) * 8 - 7) : 0;
  return uncovered * (1 - covered);
}

export type DroneShow = {
  count: number;
  /** Writes each drone's place, and its linear color (black when dark), at a time into the show; `still` for the camera that holds still. */
  at: (t: number, places: Float32Array, colors: Float32Array, still?: boolean) => void;
  /** What each drone lights in the book. */
  marks: Mark[];
  /** Which of the initials' letters each drone is in, or null for one in the flame. */
  letters: (number | null)[];
  /** Each drone's places and parts in the formations, CAST_WIDTH numbers each, for the native app, which has no pairing of its own (tests/droneCast.test.mjs). */
  cast: () => Float32Array;
};

/** Numbers a drone in `cast`: its place on the pad, in the cloud and in the statue; its shade there, and how far it is from the type; its part of the book (cover, edge, print), sheet, side, out and down; its place in the flame and in the initials; and its letter, -1 for none. */
export const CAST_WIDTH = 23;

export function droneShow(): DroneShow {
  const flame = figure("flame").map((p) => p.at);
  const sign = signSpots();
  const count = flame.length + sign.length;
  const statue = figure("gutenberg").slice(0, count);
  const pad = padGrid(count);
  const loose = Array.from({ length: count }, (_, i): Vec3 => {
    // Evenly through a flattened ball.
    const a = chance(i, 1) * 2 * Math.PI, out = Math.cbrt(chance(i, 2)), up = 2 * chance(i, 3) - 1;
    const r = CLOUD.r * out * Math.sqrt(1 - up * up);
    return [r * Math.cos(a), (CLOUD.low + CLOUD.high) / 2 + ((CLOUD.high - CLOUD.low) / 2) * out * up, r * Math.sin(a)];
  });

  /** Whether the formations face the camera that holds still. Not while they are paired, so that one cast flies both. */
  let still = false;
  /** The book hangs facing the camera, rocking a little. */
  const hung = ([x, y, z]: Vec3, t: number): Vec3 => {
    const [a, b, c] = turned([x, y, z], 0.1 * Math.sin((t - CUE.read) * 0.45) - bearing(t, still));
    return [a, BOOK.middle + b + 0.5 * Math.sin(t * 0.8), c];
  };

  // Each crossing is paired as the two formations stand in the middle of it.
  const cloud = pairUp(pad, loose).map((j) => loose[j]!);
  const standing = ([x, h, z]: Vec3, t: number): Vec3 => turned([x * STATUE.tall, STATUE.foot + h * STATUE.tall, z * STATUE.tall], 0.16 * Math.sin((t - CUE.stand) * 0.5) - bearing(t, still));
  const toStatue = (CUE.muster + CUE.stand) / 2, toBook = (CUE.gather + CUE.read) / 2, toFlame = (CUE.kindle + CUE.burn) / 2;
  const allMarks = bookMarks(count);
  const body = pairUp(cloud.map((p) => turned(p, CLOUD.turn * toStatue)), statue.map((p) => standing(p.at, toStatue))).map((j) => statue[j]!);
  // The type he holds up: how far each drone is from it, as a share of his height.
  const held = statue.filter((p) => p.at[1] > STATUE.type).map((p) => p.at);
  const type = [0, 1, 2].map((k) => held.reduce((sum, p) => sum + p[k]!, 0) / held.length) as Vec3;
  const off = body.map((p) => Math.hypot(p.at[0] - type[0], p.at[1] - type[1], p.at[2] - type[2]));
  const marks = pairUp(body.map((p) => standing(p.at, toBook)), allMarks.map((m) => hung(inBook(m, toBook), toBook))).map((j) => allMarks[j]!);
  const last = [...flame.map(([x, y, z]): Vec3 => [x * FLAME.tall, FLAME.foot + y * FLAME.tall, z * FLAME.tall]), ...sign.map((s) => s.at)];
  const role = pairUp(marks.map((m) => hung(inBook(m, toFlame), toFlame)), last.map((p) => turned(p, -bearing(toFlame))));
  const signs = role.map((j) => sign[j - flame.length] ?? null);
  // A signing drone comes in with the flame's foot.
  const mine = role.map((j): Vec3 => flame[j] ?? [0, 0, 0]);

  /** Where a drone of the cloud is, wandering a little. */
  const inCloud = (i: number, t: number): Vec3 => {
    const [x, y, z] = turned(cloud[i]!, CLOUD.turn * t), a = chance(i, 4) * 6.28;
    return [x + 0.9 * Math.sin(t * 0.7 + a), y + 1.1 * Math.sin(t * 0.55 + a * 2), z + 0.9 * Math.cos(t * 0.6 + a)];
  };
  /** Where it is in the flame, which turns slowly and sways more toward the tip. */
  const inFlame = (i: number, t: number): Vec3 => {
    const s = signs[i];
    if (s) return turned(s.at, -bearing(t, still));
    const [x, h, z] = turned(mine[i]!, FLAME_TURN * Math.sin((t - CUE.burn) * 0.4) - bearing(t, still));
    const sway = SWAY * h * h;
    return [x * FLAME.tall + sway * Math.sin(t * 1.3 - h * 3.5), FLAME.foot + h * FLAME.tall, z * FLAME.tall + sway * Math.sin(t * 1.7 - h * 4 + 1)];
  };

  const at = (t: number, places: Float32Array, colors: Float32Array, held = false) => {
    still = held;
    for (let i = 0; i < count; i++) {
      const home = pad[i]!, m = marks[i]!, out = Math.hypot(home[0], home[2]) / PAD_R;
      const h = mine[i]![1];
      // The middle of the pad goes up first, the book comes out of the type first, and the flame is lit from its foot.
      const up = ease((t - CUE.lift - 2.6 * out - 0.5 * chance(i, 5)) / 6);
      const bound = ease((t - CUE.gather - 1.9 * off[i]! - 0.6 * chance(i, 12)) / 4.6);
      const stood = ease((t - CUE.muster - 1.8 * body[i]!.at[1] - 0.6 * chance(i, 15)) / 4.6);
      const over = ease((t - CUE.kindle - 3.2 * h - 0.6 * chance(i, 6)) / 4.2);
      const signing = signs[i];
      const fallen = signing ? 0 : Math.max(0, t - CUE.fall - 2.8 * (1 - h) - 0.8 * chance(i, 7));

      let p: Vec3 = home;
      if (up > 0) {
        const c = inCloud(i, t);
        // Straight up off the pad, and out as it climbs.
        p = [home[0] + (c[0] - home[0]) * up * up, home[1] + (c[1] - home[1]) * up, home[2] + (c[2] - home[2]) * up * up];
      }
      if (stood > 0) p = turned(mix(p, standing(body[i]!.at, t), stood), SWEEP * Math.sin(Math.PI * stood) * (1 - stood));
      if (bound > 0) p = turned(mix(p, hung(inBook(m, t), t), bound), SWEEP * Math.sin(Math.PI * bound) * (1 - bound));
      // They sweep round on the way in.
      if (over > 0) p = turned(mix(p, inFlame(i, t), over), SWEEP * Math.sin(Math.PI * over) * (1 - over));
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
      if (stood > 0) {
        const { shade } = body[i]!, d = off[i]!;
        // Light runs down through him from the type, and the type flares as the book comes out of it.
        const since = t - CUE.stand - 0.5, wave = since > 0 ? Math.exp(-(((since * 0.42) % 1.35 - d) ** 2) / 0.005) : 0;
        const inType = body[i]!.at[1] > STATUE.type;
        const flare = Math.exp(-(((t - CUE.gather) / 0.9) ** 2));
        color = mix(JADE, inType ? HOT : mix(BRONZE, GILT, clamp01(shade * 1.25 - 0.2 + wave)), stood);
        level += ((inType ? 0.7 + 0.8 * flare : 0.1 + 0.7 * shade + 0.4 * wave) - level) * stood;
      }
      if (bound > 0) {
        color = mix(color, m.part === "cover" ? LEATHER : m.part === "edge" ? YELLOW : PRINT, bound);
        // The print goes off under a leaf, and a leaf's own edge while it lies on the page.
        const p = m.part === "edge" && m.sheet > 0 ? turnedBy(m.sheet, t) : 0;
        const bright = m.part === "print" ? 0.8 * shown(m.sheet, t) : m.part === "edge" && m.sheet > 0 ? Math.min(1, 5 * Math.sin(Math.PI * p)) : 0.85;
        level += (bright - level) * bound;
      }
      // It catches at the spine, and the fire runs out across the pages.
      const caught = clamp01((t - CUE.ignite - 2.4 * m.out - 0.4 * chance(i, 13)) / 0.7);
      if (caught > 0) {
        const lick = 0.5 + 0.5 * Math.sin(t * 7 + m.out * 5 + m.down * 9);
        color = mix(color, lick < 0.5 ? mix(RED, ORANGE, lick * 2) : mix(ORANGE, YELLOW, lick * 2 - 1), caught);
        level += (0.6 + 0.6 * lick - level) * caught;
      }
      if (over > 0 && signing) {
        // Dark under the flame until its letter is written; the initials outlast the flame.
        const written = clamp01((t - CUE.sign - SIGN.every * signing.letter - 0.3 * chance(i, 14)) / 0.5) * (1 - ease((t - CUE.unsign) / 2.2));
        color = mix(color, INK, over);
        level += (0.95 * written - level) * over;
      } else if (over > 0) {
        // Hottest low down round its heart, red at the edges and the tip, blue at the
        // foot, with tongues of light running up it.
        const tongue = (0.5 + 0.5 * Math.sin(t * 3.1 - h * 9 + 2 * Math.sin(mine[i]![2] * 14 + t * 0.6))) ** 3;
        const heat = 3 * clamp01(0.95 - 0.85 * h - 2.1 * Math.abs(mine[i]![2]) + 0.4 * tongue);
        const burning = heat < 1 ? mix(RED, ORANGE, heat) : heat < 2 ? mix(ORANGE, YELLOW, heat - 1) : mix(YELLOW, HOT, heat - 2);
        const fire = mix(BLUE, burning, clamp01((h - 0.015) / 0.075));
        color = mix(color, fire, over);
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
  const cast = () => Float32Array.from(pad.flatMap((home, i) => {
    const m = marks[i]!, s = signs[i];
    return [...home, ...cloud[i]!, ...body[i]!.at, body[i]!.shade, off[i]!, ["cover", "edge", "print"].indexOf(m.part), m.sheet, m.side, m.out, m.down, ...mine[i]!, ...(s?.at ?? [0, 0, 0]), s?.letter ?? -1];
  }));
  return { count, at, marks, letters: signs.map((s) => s?.letter ?? null), cast };
}

function mix(a: Vec3, b: Vec3, u: number): Vec3 {
  return [a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u];
}

/** The camera's bearing about the pad, radians: round to where the redwood stands clear of the book, then slowly on. */
function bearing(t: number, still = false): number {
  if (still) return bearing(CUE.stand);
  return -0.95 * ease((t - CUE.lift) / 13) - 0.006 * Math.max(0, t - CUE.lift);
}

/** The camera: low by the pad as they wake, then back and up, closer in for the book, which hangs against the sky, and back again for the flame, sinking to its signature as it falls.
 *
 * :param still: With Reduce Motion on, it holds still instead, back where the pad and every formation are in view.
 */
export function showCamera(t: number, still = false): { cam: Vec3; look: Vec3 } {
  if (still) {
    const a = bearing(t, still);
    return { cam: [70 * Math.cos(a), 25.2, 70 * Math.sin(a)], look: [0, 32, 0] };
  }
  // It rises faster than it backs away, to clear world literature's nearest crown.
  const up = ease((t - CUE.lift - 0.5) / 7);
  const back = ease((t - CUE.lift - 0.5) / 9), near = ease((t - CUE.gather) / 8) * (1 - ease((t - CUE.kindle) / 8)), fall = ease((t - CUE.fall) / 7);
  const a = bearing(t);
  const r = 15 + 49 * back - 16 * near;
  return {
    cam: [r * Math.cos(a), 3.2 + 22 * up + 5 * near, r * Math.sin(a)],
    look: [0, 0.6 + 43 * back - 12 * fall, 0],
  };
}
