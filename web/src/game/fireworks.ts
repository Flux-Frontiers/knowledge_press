/**
 * Fireworks: a volley for a quest done, and New Year's Eve's show. The shells
 * leave the mortars round the forest (Mortars.tsx), burst past them the way
 * the camera looks, and look as large from anywhere. The Mac app's are the same (Fireworks.swift), with more sparks.
 *
 * Pure: what goes up and when. FireworksSky.tsx works out where each spark is.
 */

type Vec3 = [number, number, number];
type Vec4 = [number, number, number, number];

export type Spark = {
  /** The burst, or where a climbing shell sets off; then when, in seconds of the volley. */
  from: Vec4;
  /**
   * Meters a second, or a climbing shell's whole way; then how many times
   * larger than at 40 m it all is, negative for a spark. The great shell's
   * glitter, smaller than any other (under 5), drifts down twinkling.
   */
  way: Vec4;
  /** Linear color; then how long it lives. */
  color: Vec4;
};

/** Sparks per shell. */
export const SPARKS = 200;
/** Shells for a quest done. */
export const SHELLS = 3;
/** Seconds a shell climbs. */
export const CLIMB = 0.9;
/** Seconds a spark lives, at most; a willow's live longer. */
export const SPARK_LIFE = 2.4;
/** Seconds between shells. */
export const SHELL_GAP = 0.45;
/** The nearest a shell bursts, in meters. */
export const NEAREST = 240;

/** A battery of mortars: where its rack stands, turned so its +x faces away from the hub. */
export type Battery = { x: number; z: number; yaw: number };
/** Batteries round the forest, and how far past the cart's limit they stand. */
const BATTERIES = 24;
const STAND_OFF = 14;
/** How far each of a rack's tubes leans along it, radians. */
export const LEANS = [-0.36, -0.18, 0, 0.18, 0.36];
/** Meters between a rack's tubes at the foot, their length, and the height they stand at. */
export const TUBE = { gap: 0.26, length: 0.95, foot: 0.1 };

/** The batteries round a forest. :param worldRadius: The cart's limit, m. */
export function batteries(worldRadius: number): Battery[] {
  const r = worldRadius + STAND_OFF;
  return Array.from({ length: BATTERIES }, (_, i) => {
    const a = ((i + 0.5) / BATTERIES) * 2 * Math.PI;
    return { x: r * Math.cos(a), z: r * Math.sin(a), yaw: -a };
  });
}

/** The mouth of the tube that points nearest to a burst, in the battery nearest to it. */
function muzzle(guns: Battery[], at: Vec3): Vec3 {
  const far = (g: Battery) => Math.hypot(at[0] - g.x, at[2] - g.z);
  const g = guns.reduce((a, b) => (far(b) < far(a) ? b : a));
  // The rack runs along its own z.
  const [zx, zz] = [Math.sin(g.yaw), Math.cos(g.yaw)];
  const want = Math.atan2((at[0] - g.x) * zx + (at[2] - g.z) * zz, at[1]);
  const i = LEANS.reduce((a, l, k) => (Math.abs(l - want) < Math.abs(LEANS[a]! - want) ? k : a), 0);
  const along = (i - 2) * TUBE.gap + Math.sin(LEANS[i]!) * TUBE.length;
  return [g.x + zx * along, TUBE.foot + Math.cos(LEANS[i]!) * TUBE.length, g.z + zz * along];
}

const GOLD: Vec3 = [1, 0.45, 0.06];
const COLORS: Vec3[] = [GOLD, [1, 0.05, 0.04], [0.06, 0.3, 1], [0.1, 0.9, 0.12], [1, 0.08, 0.6]];
/** How a shell bursts: a ball; a ball in two colors; a ring; gold that hangs and falls. */
const BURSTS = ["ball", "twoColors", "ring", "willow"] as const;

/**
 * The shells of one volley, side by side across the way the camera looks.
 *
 * :param rng: Random numbers in [0, 1).
 * :param eye: The camera position.
 * :param ahead: The way the camera looks.
 * :param guns: The batteries; the shells burst outside their circle.
 * :param shells: How many.
 * :param show: Bursts of every kind.
 * :param spread: How far to each side they go, as a share of the distance.
 */
export function volley(rng: () => number, eye: Vec3, ahead: Vec3, guns: Battery[], shells = SHELLS, show = false, spread = 0.6): Spark[] {
  const rand = (a: number, b: number) => a + (b - a) * rng();
  const past = Math.hypot(guns[0]!.x, guns[0]!.z);
  const h = Math.hypot(ahead[0], ahead[2]);
  const [hx, hz] = h < 1e-3 ? [0, -1] : [ahead[0] / h, ahead[2] / h];
  // No two in a row alike.
  const first = Math.floor(rng() * COLORS.length);
  return Array.from({ length: shells }, (_, s) => {
    const side = spread * (((2 * s - (shells - 1)) / shells) + rand(-0.13, 0.13));
    const n = Math.hypot(1, side);
    const wx = (hx - hz * side) / n, wz = (hz + hx * side) / n;
    // To the circle, or from outside it, or by its edge, far enough to look right.
    const along = eye[0] * wx + eye[2] * wz;
    const edge = -along + Math.sqrt(Math.max(0, along * along - eye[0] ** 2 - eye[2] ** 2 + past * past));
    const away = Math.max(edge, NEAREST) * rand(1, 1.15);
    const at: Vec3 = [eye[0] + wx * away, eye[1] + away * rand(0.28, 0.4), eye[2] + wz * away];
    return shell(rng, muzzle(guns, at), at, away / 40, s * SHELL_GAP, first + s * 2, show);
  }).flat();
}

/**
 * The end of the redwood's lighting (newYearDrop.ts): one shell from every battery at once, in a ring
 * round the whole forest.
 *
 * :param eye: The camera position.
 */
export function salute(rng: () => number, eye: Vec3, guns: Battery[]): Spark[] {
  return guns.flatMap((g, i) => {
    const away = Math.max(Math.hypot(g.x - eye[0], g.z - eye[2]), NEAREST);
    const at: Vec3 = [g.x * 1.05, eye[1] + away * (0.28 + 0.12 * rng()), g.z * 1.05];
    return shell(rng, muzzle(guns, at), at, away / 40, 0, i, true);
  });
}

/**
 * One shell: its climb, then its burst.
 *
 * :param start: The mouth of its tube.
 * :param at: Where it bursts.
 * :param size: How many times larger than at 40 m it is.
 * :param up: When it sets off, in seconds of the volley.
 * :param tint: Its place in COLORS, going round.
 * :param show: Any kind of burst, not only a ball.
 */
function shell(rng: () => number, start: Vec3, at: Vec3, size: number, up: number, tint: number, show: boolean): Spark[] {
  const rand = (a: number, b: number) => a + (b - a) * rng();
  const burst = show ? BURSTS[Math.floor(rng() * BURSTS.length)]! : "ball";
  const color = burst === "willow" ? GOLD : COLORS[tint % COLORS.length]!;
  const other = COLORS[(tint + 1) % COLORS.length]!;
  const speed = rand(11, 15) * size * (burst === "willow" ? 0.8 : 1);
  const life = SPARK_LIFE * (burst === "willow" ? 1.3 : 1);
  const sparks: Spark[] = [{ from: [...start, up], way: [at[0] - start[0], at[1] - start[1], at[2] - start[2], size], color: [1, 0.75, 0.4, CLIMB] }];
  // The ring's plane.
  const tx = rand(-0.6, 0.6), tz = rand(-0.6, 0.6);
  for (let i = 0; i < SPARKS; i++) {
    // Even over the sphere.
    let y = burst === "ring" ? rand(-0.04, 0.04) : rand(-1, 1);
    const a = rand(0, 2 * Math.PI), q = Math.sqrt(1 - y * y);
    let x = q * Math.cos(a), z = q * Math.sin(a);
    if (burst === "ring") {
      [x, y] = [x * Math.cos(tz) - y * Math.sin(tz), x * Math.sin(tz) + y * Math.cos(tz)];
      [y, z] = [y * Math.cos(tx) - z * Math.sin(tx), y * Math.sin(tx) + z * Math.cos(tx)];
    }
    const inner = burst === "twoColors" && i % 3 === 0;
    const v = speed * rand(0.85, 1) * (inner ? 0.5 : 1);
    sparks.push({ from: [...at, up + CLIMB], way: [x * v, y * v, z * v, -size], color: [...(inner ? other : color), life * rand(0.8, 1)] });
  }
  return sparks;
}

/** Seconds the great shell climbs, and how far over the redwood's top it bursts, in meters. */
const GREAT = { climb: 2.4, over: 120 };

/**
 * The full show's last shell: one great one off the redwood's top, trailing
 * glitter. Its burst rains glitter down all round the tree.
 *
 * :param rng: Random numbers in [0, 1).
 * :param top: The redwood's height; it stands at the hub.
 */
export function greatShell(rng: () => number, top: number): Spark[] {
  const rand = (a: number, b: number) => a + (b - a) * rng();
  // Even over the sphere.
  const any = (v: number): Vec3 => {
    const y = rand(-1, 1), a = rand(0, 2 * Math.PI), q = Math.sqrt(1 - y * y);
    return [q * Math.cos(a) * v, y * v, q * Math.sin(a) * v];
  };
  const tint = (): Vec3 => (rng() < 0.3 ? [1, 0.85, 0.65] : GOLD);
  const { climb, over } = GREAT;
  const sparks: Spark[] = [{ from: [0, top, 0, 0], way: [0, over, 0, 12], color: [1, 0.85, 0.6, climb] }];
  for (let i = 0; i < 500; i++) {
    const t = rng();
    sparks.push({ from: [0, top + over * (1 - (1 - t) ** 2), 0, t * climb], way: [...any(rand(1, 7)), -2.5], color: [...tint(), rand(1, 2.5)] });
  }
  for (let i = 0; i < 2000; i++) {
    sparks.push({ from: [0, top + over, 0, climb], way: [...any(170 * Math.cbrt(rand(0.05, 1))), -4], color: [...tint(), rand(6, 10)] });
  }
  return sparks;
}

/**
 * The height over the hub to watch: the shell, its burst, then the glitter
 * coming down; null once it is over.
 *
 * :param t: Seconds since it went up.
 */
export function greatGaze(top: number, t: number): number | null {
  const { climb, over } = GREAT;
  if (t > climb + 7) return null;
  if (t < climb) return top + over * (1 - (1 - t / climb) ** 2);
  const f = Math.min(1, Math.max(0, (t - climb - 1) / 5));
  return top + over - (over + top / 2) * f * f * (3 - 2 * f);
}

/** The height to watch when the view must hold still. */
export const greatStill = (top: number) => top + GREAT.over * 0.55;

/** When the great shell's launch, and then its burst, a roll of bangs, are heard at `eye`, in seconds. */
export function greatBangs(top: number, eye: Vec3): number[] {
  const away = (y: number) => Math.hypot(eye[0], eye[1] - y, eye[2]) / 343;
  const burst = GREAT.climb + away(top + GREAT.over);
  return [away(top), burst, burst + 0.03, burst + 0.07, burst + 0.16];
}

/** When each shell's bang is heard at `eye`, in seconds of the volley. */
export function bangs(sparks: Spark[], eye: Vec3): number[] {
  return sparks.filter((s) => s.way[3] > 0).map(({ from, way }) =>
    from[3] + CLIMB + Math.hypot(from[0] + way[0] - eye[0], from[1] + way[1] - eye[1], from[2] + way[2] - eye[2]) / 343);
}

export type Show = "short" | "full";

/** The full show's drop (newYearDrop.ts), in seconds of the show: the year lights at `lit`, midnight; the great shell goes up at `shell`. */
export const DROP = { lit: 10, shell: 13 };

/** The midnight of the New Year's Eve or Day that `now` is in. */
const midnight = (now: Date) => new Date(now.getFullYear() + (now.getMonth() === 11 ? 1 : 0), 0, 1).getTime();

/** Seconds into the drop that a full show starts, so the year lights on the stroke of midnight; 0 for one after it. */
export function dropLead(now: Date): number {
  const s = (now.getTime() - midnight(now)) / 1000 + DROP.lit;
  return s > 0 && s < DROP.lit ? s : 0;
}

/** A New Year's show's volleys: seconds into it, and how many shells; 0 is a great shell, after the drop and again to end the full show. */
export function showVolleys(show: Show): { at: number; shells: number }[] {
  // The full one opens with the drop, its great shell, and the glitter coming down.
  const open = show === "full" ? DROP.shell + 10 : 0;
  const calm = Array.from({ length: show === "short" ? 10 : 8 }, (_, i) => ({ at: open + i * 3, shells: i % 2 === 0 ? 3 : 4 }));
  const end = calm[calm.length - 1]!.at + 4;
  const finale = Array.from({ length: show === "short" ? 4 : 14 }, (_, i) => ({ at: end + i * 0.9, shells: 6 }));
  // Once the sky has cleared.
  return show === "short" ? [...calm, ...finale] : [{ at: DROP.shell, shells: 0 }, ...calm, ...finale, { at: end + 18, shells: 0 }];
}

/** The show a link asks for: the full one while it is due, after midnight on New Year's Day, else a short one. */
export const linkedShow = (now: Date): Show => newYearShow(now, null, false) ?? "short";

/**
 * The New Year's show to start now, by the device's clock, or null: from 6 in
 * the evening a short one for a reader who has seen none, and again every
 * hour; the full one for midnight, its drop starting before it, or for whoever comes by 2.
 *
 * :param last: When the last one started; null with none yet.
 * :param dark: The forest's sky is dark enough for the evening's shows.
 */
export function newYearShow(now: Date, last: Date | null, dark: boolean): Show | null {
  const [month, day, hour] = [now.getMonth() + 1, now.getDate(), now.getHours()];
  const drop = midnight(now) - DROP.lit * 1000;
  if (now.getTime() >= drop && now.getTime() < midnight(now) + 2 * 3600000) return last && last.getTime() >= drop ? null : "full";
  if (month !== 12 || day !== 31 || hour < 18 || !dark) return null;
  return last && last >= new Date(now.getFullYear(), 11, 31, hour) ? null : "short";
}
