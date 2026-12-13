/**
 * The Cyberwing's flights over the forest: every so often the Art Techno
 * clipper crosses the sky in a straight line, high enough to clear what it
 * passes over, as the craft cross The Gilded Circuit's plaza. One flight in
 * four instead comes down on the landing field's pad, leaves a crate of books
 * at the foot of its ramp, and lifts off on a new heading. Pure math: the
 * flights are a function of time alone, one at most in each SLOT seconds (a
 * landing takes two), so the web forest, the Mac's (Flyover.swift) and a
 * filmed shot all see the same ones at the same moment. Flyover.tsx draws it.
 */

/** Seconds per slot; a pass starts somewhere in a slot and is gone before the next. */
export const SLOT = 180;
/** Seconds from one horizon to the other. */
export const DURATION = 26;
/** Nose to tail, meters: short enough to stand on the 15 m pad. */
export const LENGTH = 14;
/** Half the wingspan, meters: the model is 0.80 as wide as it is long. */
export const HALF_SPAN = 5.6;
/** Half its height, meters: the model is 0.246 as tall as it is long, and flat underneath. */
export const HALF_HEIGHT = 0.123 * LENGTH;
/** The share of slots with a flight in them. */
const ODDS = 0.6;
/** The share of flights that land, when the pad is free. */
const LANDING_ODDS = 0.25;
/** A landing's legs, seconds: in, down, on the pad, up and turn, out. */
const LEG = { approach: 18, descend: 7, dwell: 10, lift: 6, depart: 16 } as const;
export const LANDING = LEG.approach + LEG.descend + LEG.dwell + LEG.lift + LEG.depart;
/** The crate shows this long after it is set down, from the touchdown, and grows or shrinks in GROW seconds. */
const CRATE_STAYS = LEG.dwell + LEG.lift + LEG.depart + 20;
const CRATE_AFTER = 2;
const GROW = 2;

/** The landing field's pad and where the crate goes, or null while an event has the field. */
export type FlyoverPad = {
  x: number;
  z: number;
  /** The pad's top. */
  top: number;
  /** The crate's center, at the foot of the pad's ramp. */
  crate: [number, number, number];
  /** Radians about y that square the crate with the ramp. */
  crateYaw: number;
};

/** What the flights must clear, and where they may land. */
export type FlyoverWorld = {
  /** Meters from the hub to the farthest tree. */
  radius: number;
  /** The corpus redwood's top, at the hub. */
  redwoodTop: number;
  /** The tallest book tree's top. */
  treeTop: number;
  pad?: FlyoverPad | null;
};

export type Flight = {
  /** Seconds, on the flights' clock. */
  start: number;
  duration: number;
  /** A pass's ends; a landing's far points in and out, at cruise height. */
  from: [number, number, number];
  to: [number, number, number];
  /** Radians about y that turn the nose, modeled along +x, onto the way in. */
  yaw: number;
  /** A landing's: the craft's center at rest on the pad, the hover height above it, and the turn for the way out. */
  landing?: { at: [number, number, number]; hover: number; outYaw: number };
};

/**
 * A number in [0, 1) from a slot and a salt (the hash cartLoad.ts uses), the same in Swift.
 *
 * :param slot: Which slot.
 * :param salt: Which quantity, so each is independent.
 */
export function unit(slot: number, salt: number): number {
  let h = (Math.imul(slot, 0x27d4eb2d) ^ Math.imul(salt + 1, 0x9e3779b1)) >>> 0;
  h = Math.imul(h ^ (h >>> 16), 0x85ebca6b);
  h = Math.imul(h ^ (h >>> 13), 0xc2b2ae35);
  h ^= h >>> 16;
  return (h >>> 0) / 4294967296;
}

/** Whether a slot's dice ask for a landing, before the slot ahead has its say. */
function landsIn(slot: number, world: FlyoverWorld): boolean {
  return !!world.pad && slot >= 1 && unit(slot, 0) < ODDS && unit(slot, 5) < LANDING_ODDS;
}

/**
 * The flight in a slot, or null when the slot is empty. The first slot is always
 * empty, so a snapshot or a fresh start shows a clear sky; so is a slot after a landing.
 *
 * :param slot: Which slot: the flight starts in [slot, slot + 1) * SLOT seconds, or a landing in [slot, slot + 2).
 * :param world: What it must clear.
 */
export function flightIn(slot: number, world: FlyoverWorld): Flight | null {
  if (slot < 1 || unit(slot, 0) >= ODDS || landsIn(slot - 1, world)) return null;
  const half = world.radius + 300;
  if (landsIn(slot, world)) {
    const pad = world.pad!;
    // In from outside the pad and out again, within 57 degrees of straight out from the hub, so
    // neither leg passes near the redwood.
    const out = Math.atan2(pad.z, pad.x);
    const bIn = out + (unit(slot, 6) * 2 - 1), bOut = out + (unit(slot, 7) * 2 - 1);
    const y = Math.max(world.treeTop + 20, 50 + unit(slot, 3) * 30);
    // Heading h flies along (cos h, sin h), and yaw -h turns the nose onto it.
    return {
      start: slot * SLOT + unit(slot, 4) * (2 * SLOT - LANDING),
      duration: LANDING,
      from: [pad.x + Math.cos(bIn) * half, y, pad.z + Math.sin(bIn) * half],
      to: [pad.x + Math.cos(bOut) * half, y, pad.z + Math.sin(bOut) * half],
      yaw: -(bIn + Math.PI),
      landing: { at: [pad.x, pad.top + HALF_HEIGHT, pad.z], hover: world.treeTop + 8, outYaw: -bOut },
    };
  }
  const heading = unit(slot, 1) * Math.PI * 2;
  const dx = Math.cos(heading), dz = Math.sin(heading);
  // Across the forest, anywhere from over the hub to over its far groves.
  const offset = (unit(slot, 2) * 2 - 1) * world.radius * 0.7;
  // Over the redwood it must clear the redwood; elsewhere, the book trees.
  const overHub = Math.abs(offset) < HALF_SPAN + 40;
  const need = (overHub ? world.redwoodTop : world.treeTop) + 20;
  const y = Math.max(need, 50 + unit(slot, 3) * 30);
  const mx = -dz * offset, mz = dx * offset;
  return {
    start: slot * SLOT + unit(slot, 4) * (SLOT - DURATION),
    duration: DURATION,
    from: [mx - dx * half, y, mz - dz * half],
    to: [mx + dx * half, y, mz + dz * half],
    yaw: -heading,
  };
}

/** The flight under way at t, if any: one that started in this slot or, a landing, the one before. */
function flightAt(t: number, world: FlyoverWorld): Flight | null {
  if (!(t >= 0)) return null;
  const k = Math.floor(t / SLOT);
  for (const slot of [k, k - 1]) {
    const f = flightIn(slot, world);
    if (f && t >= f.start && t <= f.start + f.duration) return f;
  }
  return null;
}

const smooth = (s: number) => s * s * (3 - 2 * s);
/** The angle a, taken into (-pi, pi]. */
const wrap = (a: number) => Math.atan2(Math.sin(a), Math.cos(a));

/**
 * Where the craft is at time t, or null when none is in the sky.
 *
 * :param t: Seconds on the flights' clock.
 * :param world: What the flights must clear.
 */
export function flyoverAt(t: number, world: FlyoverWorld): { pos: [number, number, number]; yaw: number } | null {
  const f = flightAt(t, world);
  if (!f) return null;
  const u = t - f.start;
  const L = f.landing;
  if (!L) {
    const s = u / f.duration;
    const lerp = (k: number) => f.from[k]! + (f.to[k]! - f.from[k]!) * s;
    return { pos: [lerp(0), lerp(1), lerp(2)], yaw: f.yaw };
  }
  const [px, rest, pz] = L.at, cruise = f.from[1];
  // In: slowing all the way to a stop over the pad, sinking to the hover.
  if (u < LEG.approach) {
    const s = u / LEG.approach, k = (1 - s) * (1 - s);
    return { pos: [px + (f.from[0] - px) * k, cruise + (L.hover - cruise) * smooth(s), pz + (f.from[2] - pz) * k], yaw: f.yaw };
  }
  let v = u - LEG.approach;
  if (v < LEG.descend) return { pos: [px, L.hover + (rest - L.hover) * smooth(v / LEG.descend), pz], yaw: f.yaw };
  v -= LEG.descend;
  if (v < LEG.dwell) return { pos: [px, rest, pz], yaw: f.yaw };
  v -= LEG.dwell;
  // Up, turning onto the way out.
  if (v < LEG.lift) {
    const s = smooth(v / LEG.lift);
    return { pos: [px, rest + (L.hover - rest) * s, pz], yaw: f.yaw + wrap(L.outYaw - f.yaw) * s };
  }
  // Out: gathering speed and climbing back to cruise.
  const s = Math.min(1, (v - LEG.lift) / LEG.depart), k = s * s;
  return { pos: [px + (f.to[0] - px) * k, L.hover + (cruise - L.hover) * smooth(s), pz + (f.to[2] - pz) * k], yaw: L.outYaw };
}

/**
 * The crate a landing leaves at the foot of the pad's ramp, at time t: where, its
 * turn, and its size from 0 to 1 as it appears and goes; null when there is none.
 *
 * :param t: Seconds on the flights' clock.
 * :param world: What the flights must clear.
 */
export function crateAt(t: number, world: FlyoverWorld): { pos: [number, number, number]; yaw: number; grow: number } | null {
  const pad = world.pad;
  if (!pad || !(t >= 0)) return null;
  const k = Math.floor(t / SLOT);
  for (const slot of [k, k - 1, k - 2]) {
    const f = flightIn(slot, world);
    if (!f?.landing) continue;
    const u = t - f.start - LEG.approach - LEG.descend - CRATE_AFTER;
    const left = CRATE_STAYS - CRATE_AFTER - u;
    if (u < 0 || left < 0) continue;
    return { pos: pad.crate, yaw: pad.crateYaw, grow: Math.min(1, u / GROW, left / GROW) };
  }
  return null;
}
