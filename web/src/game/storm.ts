import { clamp, mulberry32 } from "./math";
import type { Vec3 } from "./sky";

/**
 * When and where lightning strikes, as a pure function of the wall clock like
 * the rest of the weather (weather.ts). Lightning.tsx draws it.
 *
 * Each slot holds one strike at most, in its first part, so two flashes are
 * never less than MIN_GAP_MS apart, and each is a single pulse: well inside
 * the three flashes a second that can harm people with photosensitive epilepsy.
 * With Reduce Motion on there is no flash or bolt, only a slow glow (softGlow).
 */
export const STRIKE_SLOT_MS = 14000;
export const MIN_GAP_MS = 5000;
/** Chance a slot has a strike with the storm at its height. */
export const STRIKE_CHANCE = 0.6;
/** Speed of sound, m/s. */
export const SOUND_SPEED = 343;
/** Height of the cloud a bolt comes from, m. */
const CLOUD_BASE = 900;
/** How far off a bolt's far end is drawn, m: inside the camera's far plane (560). */
const DRAWN_AT = 500;

export type Strike = {
  /** The flash, ms since the epoch. */
  at: number;
  /** It strikes if this is under STRIKE_CHANCE times the storm's strength. */
  chance: number;
  seed: number;
  /** Ground bearing, atan2(z, x). */
  bearing: number;
  /** How far off, m. */
  distance: number;
  /** 0 to 1. */
  strength: number;
  /** Inside the cloud: the sky lights up and no bolt shows. */
  sheet: boolean;
  /** How far the bolt's top leans to the side, as a share of its height. */
  lean: number;
};

/** The strike slot `k` may hold. */
export function strikeIn(k: number): Strike {
  const roll = mulberry32(Math.imul(k | 0, 2654435761) ^ 0x7b01);
  const chance = roll();
  return {
    at: k * STRIKE_SLOT_MS + roll() * (STRIKE_SLOT_MS - MIN_GAP_MS),
    chance,
    seed: 1 + Math.floor(roll() * 1e6),
    bearing: roll() * 2 * Math.PI,
    distance: 700 + 2800 * roll() ** 1.3,
    strength: 0.7 + 0.3 * roll(),
    sheet: roll() < 0.4,
    lean: 0.5 * (roll() - 0.5),
  };
}

/**
 * A bolt's ends from the eye: scaled down about it until it is inside the far
 * plane, so it looks just as it would at its true distance.
 */
export function boltEnds(s: Strike, eyeY: number): { start: Vec3; end: Vec3 } {
  const k = DRAWN_AT / Math.hypot(s.distance, CLOUD_BASE);
  const c = Math.cos(s.bearing), n = Math.sin(s.bearing), side = s.lean * CLOUD_BASE;
  return {
    start: [(c * s.distance - n * side) * k, (CLOUD_BASE - eyeY) * k, (n * s.distance + c * side) * k],
    end: [c * s.distance * k, -eyeY * k, n * s.distance * k],
  };
}

/** How much a strike lights the forest `age` seconds after it, 0 to 1: up at once, then one smooth fade. */
export function glow(s: Strike, age: number): number {
  if (age < 0 || age > 1.5) return 0;
  const fade = s.sheet ? 0.3 : 0.17;
  const near = 1 / (1 + (s.distance / 2200) ** 2);
  return clamp(s.strength * (s.sheet ? 0.6 : 1) * near * Math.min(1, age / 0.03) * Math.exp(-age / fade), 0, 1);
}

/**
 * The same strike for people who have asked for no flashing: the sky brightens
 * gently over a third of a second to under a third of the flash, and fades over a second.
 */
export function softGlow(s: Strike, age: number): number {
  if (age < 0 || age > 1.5) return 0;
  const rise = clamp(age / 0.3, 0, 1), fall = clamp((age - 0.4) / 1, 0, 1);
  const near = 1 / (1 + (s.distance / 2200) ** 2);
  return 0.3 * s.strength * (s.sheet ? 0.6 : 1) * near * rise * rise * (3 - 2 * rise) * (1 - fall * fall * (3 - 2 * fall));
}

/** The flash the scene draws now: its strength, 0 to 1, and the way to it. */
export const flash: { level: number; dir: Vec3 } = { level: 0, dir: [1, 0.5, 0] };
