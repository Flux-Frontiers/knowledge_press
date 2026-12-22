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
/** Nose to tail, meters: an airliner-sized clipper, its nose and wings out over the 15 m pad's edge. */
export const LENGTH = 25;
/** Half the wingspan, meters: the model is 0.80 as wide as it is long. */
export const HALF_SPAN = 0.4 * LENGTH;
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
  /** Where the mooring mast stands (MooringField.tsx), at the forest's edge. */
  mast?: FlyoverMast | null;
};

/** The mooring mast at the forest's edge, and where the airship's crate goes. */
export type FlyoverMast = {
  x: number;
  z: number;
  /** Its step's top, where the mast stands. */
  base: number;
  /** The mast's tip, where the airship's nose moors. */
  top: number;
  crate: [number, number, number];
  crateYaw: number;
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
 * turn, its size from 0 to 1 as it appears and goes, and the flight (slot) that left it;
 * null when there is none.
 *
 * :param t: Seconds on the flights' clock.
 * :param world: What the flights must clear.
 */
export function crateAt(t: number, world: FlyoverWorld): { pos: [number, number, number]; yaw: number; grow: number; flight: number } | null {
  const pad = world.pad;
  if (!pad || !(t >= 0)) return null;
  const k = Math.floor(t / SLOT);
  for (const slot of [k, k - 1, k - 2]) {
    const f = flightIn(slot, world);
    if (!f?.landing) continue;
    const u = t - f.start - LEG.approach - LEG.descend - CRATE_AFTER;
    const left = CRATE_STAYS - CRATE_AFTER - u;
    if (u < 0 || left < 0) continue;
    return { pos: pad.crate, yaw: pad.crateYaw, grow: Math.min(1, u / GROW, left / GROW), flight: slot };
  }
  return null;
}

/** The engines' power on the pad, of full. */
const IDLE = 0.3;
/** Meters at which the engines' sound is half what it is close by. */
const HEARD_AT = 30;
/** The speed of sound, m/s. */
const SOUND_SPEED = 343;

/**
 * The engines' power at t, 0 to 1: full in the air, spooling down to idle as a landing comes down
 * on the pad, and up again as it lifts; null when no craft is in the sky.
 *
 * :param t: Seconds on the flights' clock.
 * :param world: What the flights must clear.
 */
export function engineAt(t: number, world: FlyoverWorld): number | null {
  const f = flightAt(t, world);
  if (!f) return null;
  if (!f.landing) return 1;
  let v = t - f.start - LEG.approach;
  if (v < 0) return 1;
  if (v < LEG.descend) return 1 - (1 - IDLE) * smooth(v / LEG.descend);
  v -= LEG.descend;
  if (v < LEG.dwell) return IDLE;
  v -= LEG.dwell;
  return v < LEG.lift ? IDLE + (1 - IDLE) * smooth(v / LEG.lift) : 1;
}

/**
 * The Cyberwing as heard from `ear` at t: its loudness (0 to 1, before the forest's volume), the
 * rate to play its loop at (the engines' spool times the Doppler shift), and a low-pass cutoff in
 * Hz (far off, the air takes the highs); null when no craft is in the sky.
 *
 * :param t: Seconds on the flights' clock.
 * :param world: What the flights must clear.
 * :param ear: The listener, held still across the Doppler's two samples so a jump of the camera cannot chirp.
 */
export function flyoverSound(t: number, world: FlyoverWorld, ear: [number, number, number]): { level: number; rate: number; cutoff: number } | null {
  const p = flyoverAt(t, world), power = engineAt(t, world);
  if (!p || power === null) return null;
  const away = (q: { pos: [number, number, number] } | null) => q && Math.hypot(q.pos[0] - ear[0], q.pos[1] - ear[1], q.pos[2] - ear[2]);
  const h = 0.05, d = away(p)!, a = away(flyoverAt(t - h, world)), b = away(flyoverAt(t + h, world));
  // Meters a second away from the ear, from whichever samples are in the flight.
  const receding = a !== null && b !== null ? (b - a) / (2 * h) : b !== null ? (b - d) / h : a !== null ? (d - a) / h : 0;
  const near = HEARD_AT / (HEARD_AT + d);
  return {
    level: (0.25 + 0.75 * power) * near,
    rate: (SOUND_SPEED / (SOUND_SPEED + receding)) * (0.6 + 0.4 * power),
    cutoff: (500 + 7500 * near) * (0.5 + 0.5 * power),
  };
}

/**
 * A landing's moment that sounds between two readings of the clock, and where: the touchdown on
 * the pad, or the crate set down at the ramp's foot. Only a small step crosses one, so a clock
 * started or set mid-landing stays quiet.
 *
 * :param t0: The clock's last reading.
 * :param t1: Its reading now.
 * :param world: What the flights must clear.
 */
export function flyoverCue(t0: number, t1: number, world: FlyoverWorld): { kind: "touchdown" | "crate"; at: [number, number, number] } | null {
  const pad = world.pad;
  if (!pad || !(t1 > t0) || t1 - t0 > 0.5) return null;
  const k = Math.floor(t1 / SLOT);
  for (const slot of [k, k - 1]) {
    const f = flightIn(slot, world);
    if (!f?.landing) continue;
    const down = f.start + LEG.approach + LEG.descend;
    if (t0 < down && down <= t1) return { kind: "touchdown", at: [pad.x, pad.top, pad.z] };
    if (t0 < down + CRATE_AFTER && down + CRATE_AFTER <= t1) return { kind: "crate", at: pad.crate };
  }
  return null;
}

/**
 * The Book Courier, an Art Techno airship, on the same clock. Most days it now
 * and then crosses the forest slowly, high above everything (airshipPassAt).
 * During the airship event (events.ts) it comes in from outside the forest,
 * nose first, to the mooring mast at the forest's edge, rides there while a
 * crate of books comes down beside the mast, backs off, climbs over the mast
 * and crosses the forest, over the hub and out the far side, and comes again
 * every CYCLE seconds, each time from a new bearing within 57 degrees of
 * straight out from the hub, so it comes in over open ground.
 */

/** Nose to tail, meters. */
export const AIRSHIP_LENGTH = 36;
/** The nose's tip above the hull's center: the model's 0.019 in 1.90. */
const NOSE_LIFT = 0.0100 * AIRSHIP_LENGTH;
/** Where it moors to the mast's tip: under the nose cone, this far back from the tip and below it, meters. */
const DOCK_BACK = 0.8, DOCK_DROP = 0.9;
/** Seconds from one arrival to the next, and when the first one starts. */
export const CYCLE = 300;
const FIRST = 10;
/**
 * Its legs, seconds: in, moored, backing off, climbing and turning toward the hub, across the
 * forest and away. Then the sky is clear till the next.
 */
const A = { approach: 60, moored: 60, back: 15, climb: 25, across: 130 } as const;
/** Meters it backs off the mast before it turns. */
const BACK = 20;
/** The crate shows from these seconds into the mooring to these after it ends. */
const A_CRATE_FROM = 4, A_CRATE_AFTER = 50;

/** The arrival under way at t, its seconds since it began, and its bearing out from the mast. */
function arrival(t: number, mast: FlyoverMast): { k: number; u: number; b: number } | null {
  if (!(t >= FIRST)) return null;
  const k = Math.floor((t - FIRST) / CYCLE), u = t - FIRST - k * CYCLE;
  return { k, u, b: Math.atan2(mast.z, mast.x) + (unit(k, 8) * 2 - 1) };
}

/**
 * Where the airship is at time t during its event, or null when it is away.
 *
 * :param t: Seconds on the flights' clock.
 * :param world: The forest, with the mast.
 */
export function airshipAt(t: number, world: FlyoverWorld): { pos: [number, number, number]; yaw: number } | null {
  const mast = world.mast;
  if (!mast) return null;
  const a = arrival(t, mast);
  if (!a) return null;
  const far = world.radius + 300, cruise = mast.top + 20;
  let { u } = a;
  // Moored, the underside of its nose on the mast's tip, the hull out along bearing b, swinging a little about the mast.
  const moored = (b: number, out: number, y: number) => {
    const dx = Math.cos(b), dz = Math.sin(b), r = AIRSHIP_LENGTH / 2 - DOCK_BACK + out;
    return { pos: [mast.x + dx * r, y, mast.z + dz * r] as [number, number, number], yaw: -(b + Math.PI) };
  };
  const rest = mast.top - NOSE_LIFT + DOCK_DROP;
  if (u < A.approach) {
    const s = u / A.approach, k = (1 - s) * (1 - s);
    return moored(a.b, far * k, cruise + (rest - cruise) * smooth(s));
  }
  u -= A.approach;
  if (u < A.moored) {
    const sway = 0.05 * Math.sin((2 * Math.PI * u) / 37) * Math.sin((Math.PI * u) / A.moored);
    return moored(a.b + sway, 0, rest);
  }
  u -= A.moored;
  if (u < A.back) return moored(a.b, BACK * smooth(u / A.back), rest);
  u -= A.back;
  // Backed off, its nose is toward the forest: it climbs to its crossing height, turns its nose
  // to the hub, and crosses over it and out the far side, gathering speed as it goes.
  const p = moored(a.b, BACK, rest), high = world.redwoodTop + AIRSHIP_ABOVE;
  const h = Math.atan2(-p.pos[2], -p.pos[0]), turn = Math.atan2(Math.sin(-h - p.yaw), Math.cos(-h - p.yaw));
  if (u < A.climb) {
    const s = smooth(u / A.climb);
    return { pos: [p.pos[0], rest + (high - rest) * s, p.pos[2]], yaw: p.yaw + turn * s };
  }
  u -= A.climb;
  if (u >= A.across) return null;
  const s = u / A.across, f = s * s * (2 - s), r = Math.hypot(p.pos[0], p.pos[2]), go = (r + far) * f;
  return { pos: [p.pos[0] + Math.cos(h) * go, high, p.pos[2] + Math.sin(h) * go], yaw: -h };
}

/**
 * The crate the airship brings, beside the mast, during its event, with the visit it came on;
 * null when there is none.
 *
 * :param t: Seconds on the flights' clock.
 * :param world: The forest, with the mast.
 */
export function airshipCrateAt(t: number, world: FlyoverWorld): { pos: [number, number, number]; yaw: number; grow: number; flight: number } | null {
  const mast = world.mast;
  const a = mast && arrival(t, mast);
  if (!mast || !a) return null;
  const u = a.u - A.approach - A_CRATE_FROM, left = A.moored - A_CRATE_FROM + A_CRATE_AFTER - u;
  if (u < 0 || left < 0) return null;
  return { pos: mast.crate, yaw: mast.crateYaw, grow: Math.min(1, u / GROW, left / GROW), flight: a.k };
}

/** Seconds per airship slot outside its event, the share of slots it crosses in, and a crossing's length. */
export const AIRSHIP_SLOT = 600;
const AIRSHIP_ODDS = 0.7;
export const AIRSHIP_PASS = 150;
/** Its height over the redwood's top: above the Cyberwing's highest crossing, hull and all. */
const AIRSHIP_ABOVE = 40;

/**
 * The airship's crossing in a slot, outside its event, or null when the slot is empty: a slow
 * straight line over the forest, starting at least 30 s into the slot.
 *
 * :param slot: Which slot.
 * :param world: What it must clear.
 */
export function airshipPassIn(slot: number, world: FlyoverWorld): Flight | null {
  if (slot < 0 || unit(slot, 20) >= AIRSHIP_ODDS) return null;
  const heading = unit(slot, 22) * Math.PI * 2, dx = Math.cos(heading), dz = Math.sin(heading);
  const offset = (unit(slot, 23) * 2 - 1) * world.radius * 0.6, half = world.radius + 300;
  const y = world.redwoodTop + AIRSHIP_ABOVE, mx = -dz * offset, mz = dx * offset;
  return {
    start: slot * AIRSHIP_SLOT + 30 + unit(slot, 21) * (AIRSHIP_SLOT - AIRSHIP_PASS - 30),
    duration: AIRSHIP_PASS,
    from: [mx - dx * half, y, mz - dz * half],
    to: [mx + dx * half, y, mz + dz * half],
    yaw: -heading,
  };
}

/**
 * Where the airship is on a crossing at time t, outside its event, or null when it is not in the sky.
 *
 * :param t: Seconds on the flights' clock.
 * :param world: What it must clear.
 */
export function airshipPassAt(t: number, world: FlyoverWorld): { pos: [number, number, number]; yaw: number } | null {
  if (!(t >= 0)) return null;
  const f = airshipPassIn(Math.floor(t / AIRSHIP_SLOT), world);
  if (!f || t < f.start || t > f.start + f.duration) return null;
  const s = (t - f.start) / f.duration, at = (k: number) => f.from[k]! + (f.to[k]! - f.from[k]!) * s;
  return { pos: [at(0), at(1), at(2)], yaw: f.yaw };
}
