import { DROP } from "./fireworks";

/**
 * The New Year's sign on the corpus redwood: the year down the bare trunk, and
 * a sunburst that comes down from the top, a notch a second, and lights it at
 * midnight. Up from 6 PM on New Year's Eve through New Year's Day.
 *
 * Pure: the shapes and the timing. YearSign.tsx draws them. Art Techno
 * (~/repos/art_techno, docs/STYLE.md): the sun is a processor, lines run at 0,
 * 45 and 90 degrees, and every one ends in a pad.
 */

/** The full show: seconds into it, or null with none played, and whether it was played on another day, to try it. FireworksSky.tsx keeps it. */
export const yearShow = { t: null as number | null, tried: false };

/** Each digit's strokes, on a grid 4 wide and 6 tall, from the bottom left. */
export const DIGITS: [number, number][][][] = [
  [[[1, 0], [3, 0], [4, 1], [4, 5], [3, 6], [1, 6], [0, 5], [0, 1], [1, 0]]],
  [[[1, 5], [2, 6], [2, 0]], [[1, 0], [3, 0]]],
  [[[0, 5], [1, 6], [3, 6], [4, 5], [4, 4], [0, 0], [4, 0]]],
  [[[0, 6], [4, 6], [2, 4], [3, 4], [4, 3], [4, 1], [3, 0], [1, 0], [0, 1]]],
  [[[3, 0], [3, 6], [0, 3], [0, 2], [4, 2]]],
  [[[4, 6], [0, 6], [0, 4], [3, 4], [4, 3], [4, 1], [3, 0], [1, 0], [0, 1]]],
  [[[4, 6], [3, 6], [0, 3], [0, 1], [1, 0], [3, 0], [4, 1], [4, 2], [3, 3], [0, 3]]],
  [[[0, 6], [4, 6], [4, 5], [2, 3], [2, 0]]],
  [[[1, 3], [0, 4], [0, 5], [1, 6], [3, 6], [4, 5], [4, 4], [3, 3], [1, 3], [0, 2], [0, 1], [1, 0], [3, 0], [4, 1], [4, 2], [3, 3]]],
  [[[0, 0], [1, 0], [4, 3], [4, 5], [3, 6], [1, 6], [0, 5], [0, 4], [1, 3], [4, 3]]],
];

/** The year on the sign, or null when it is down: the coming one on New Year's Eve from 6 PM, then the new one for its first day. */
export function signYear(now: Date): number | null {
  if (now.getMonth() === 11 && now.getDate() === 31 && now.getHours() >= 18) return now.getFullYear() + 1;
  return now.getMonth() === 0 && now.getDate() === 1 ? now.getFullYear() : null;
}

/** The redwood's holiday lights, and the sunburst at its top, are up: December 25 through January 2. */
export const lightsUp = (now: Date): boolean => (now.getMonth() === 11 && now.getDate() >= 25) || (now.getMonth() === 0 && now.getDate() <= 2);

/** Christmas in the forest: December 25 through 30, winter everywhere, with every book's tree lit (ForestLights.tsx). */
export const christmas = (now: Date): boolean => now.getMonth() === 11 && now.getDate() >= 25 && now.getDate() <= 30;

/** `?newyear=lights` puts up the holiday lights and Christmas on any day, and `?newyear=lighting` plays the redwood's lighting. */
export const LIGHTS = typeof window !== "undefined" && /[?&]newyear=light(s|ing)\b/.test(window.location?.search);

/** Lights on a book's tree for each meter of its height. */
const PER_METER = 5;

/**
 * Where a tree's lights hang: on its leaves' twigs, evenly through them, so along every limb.
 *
 * :returns: Places in forest.leaves.
 */
export function treeLights({ height, leafStart, leafCount }: { height: number; leafStart: number; leafCount: number }): number[] {
  const n = Math.min(leafCount, Math.round(height * PER_METER));
  return Array.from({ length: n }, (_, i) => leafStart + Math.floor(((i + 0.5) * leafCount) / n));
}

/**
 * How bright a holiday light is, 0 to 1: they dim for the drop, then come back
 * from the lowest up, with the view, and the top one sets off the great shell.
 *
 * :param up: The light's height among them, 0 to 1.
 */
export function bulbLight(t: number, up: number): number {
  const from = DROP.lit + 1.2;
  const back = Math.min(1, Math.max(0, (t - from - up * (DROP.shell - from - 0.2)) / 0.2));
  return Math.max(1 - 0.9 * Math.min(1, t), back);
}

/** The lighting of the redwood, on December 25: seconds into it, or null with none played. FireworksSky.tsx keeps it. */
export const lighting = { t: null as number | null };

/** The lighting, in seconds: the lights run up the tree between `from` and `to`, then the sunburst comes on at `star`. The view comes back down from `end`, every battery fires at `salute`, and its burst, at `forest`, lights the book trees, from the forest's edge in. */
export const LIGHTING = { from: 2.5, to: 10, star: 10.5, end: 14, salute: 15, forest: 15.9 };

/** December 25, when the redwood stays dark until a rider has seen it lit. */
export const lightingDay = (now: Date): boolean => now.getMonth() === 11 && now.getDate() === 25;

/** How far into the lighting the redwood is, in seconds: not begun on its day until one is played, and over on any other. */
export const lightingTime = (now: Date, played: number | null): number => played ?? (lightingDay(now) ? 0 : Infinity);

/** How bright the lighting has a light, 0 to 1, from the lowest (`up` 0) to the highest (1). */
export const lightingBulb = (t: number, up: number): number => Math.min(1, Math.max(0, (t - LIGHTING.from - up * (LIGHTING.to - LIGHTING.from - 0.3)) / 0.3));

/** How bright the lighting has the sunburst, 0 to 1. */
export const lightingStar = (t: number): number => Math.min(1, Math.max(0, (t - LIGHTING.star) / 0.4));

/** The height to watch during the lighting: up the tree with the lights, then the sunburst; null once over. */
export function lightingGaze(foot: number, top: number, t: number): number | null {
  if (t > LIGHTING.end) return null;
  return foot + (top - foot) * Math.min(1, Math.max(0, (t - LIGHTING.from) / (LIGHTING.to - LIGHTING.from)));
}

/** The year to put up: the sign's own, or the next one for a full show tried on another day. */
export const shownYear = (now: Date, tried: boolean): number | null => signYear(now) ?? (tried ? now.getFullYear() + 1 : null);

/**
 * How far into the drop the sign is, in seconds: the show's own time once one
 * has played; with none, not begun until 2 AM, when the last can start, and over after.
 */
export function dropTime(now: Date, show: number | null): number {
  if (show !== null) return show;
  return now.getMonth() === 0 && now.getHours() >= 2 ? Infinity : 0;
}

/** How far down the sunburst is, 0 to 1: ten notches, each a quick slide on the second. */
export function dropped(t: number): number {
  if (t >= DROP.lit) return 1;
  const notch = Math.floor(t), f = Math.min(1, (t - notch) / 0.6);
  return (notch + f * f * (3 - 2 * f)) / DROP.lit;
}

/** How brightly digit `i` from the top is lit, 0 to 1: one after another, from midnight. */
export function digitLight(t: number, i: number): number {
  return Math.min(1, Math.max(0, (t - DROP.lit - i * 0.12) / 0.1));
}

/**
 * The height to watch during the drop: the sunburst on its way down, the year
 * as it lights, then up to the top for the great shell; null once that has gone up.
 *
 * :param top: The sunburst's height before the drop.
 * :param sign: The middle of the year's.
 */
export function dropGaze(top: number, sign: number, t: number): number | null {
  if (t > DROP.shell + 2) return null;
  const up = Math.min(1, Math.max(0, (t - DROP.lit - 1.2) / (DROP.shell - DROP.lit - 1.2)));
  if (up > 0) return sign + (top - sign) * up * up * (3 - 2 * up);
  return top + (sign - top) * Math.min(1, t / DROP.lit);
}
