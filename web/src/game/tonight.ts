import { SHOWERS, showerZhr } from "./meteors";
import { planetPositions } from "./planets";
import { bodyAltAz, moonIllumination, moonPhaseName, type Place, solarLongitude, sunPosition } from "./sky";

/**
 * Tonight in the sky, for the About page (NightSky.tsx). Plain numbers only: the Mac app's native
 * forest works out the same (Tonight.swift), and forestSky.test.mjs holds both to one fixture.
 */

const DAY = 86400000;
const STEP = 10 * 60000;
const SYNODIC = 29.530589; // days from new moon to new moon
const SUN_PER_DAY = 0.98561; // degrees of solar longitude a day
const RAD = Math.PI / 180;

/** The next time the moon reaches a phase (0 new, 0.5 full), refined from the mean month. */
function nextPhase(now: number, target: number): number {
  const ahead = (p: number) => (((target - p) % 1) + 1) % 1;
  let t = now + ahead(moonIllumination(new Date(now)).phase) * SYNODIC * DAY;
  for (let i = 0; i < 4; i++) {
    const off = ((target - moonIllumination(new Date(t)).phase + 1.5) % 1) - 0.5;
    t += off * SYNODIC * DAY;
  }
  return t;
}

/** Days from now to a solar longitude, signed: negative if it passed within the last half year. */
function daysTo(lonNow: number, lon: number): number {
  return ((((lon - lonNow) % 360) + 540) % 360 - 180) / SUN_PER_DAY;
}

/** The moon's phase and the next full and new moon, the showers active now, and the next two. */
export function tonight(now: number) {
  const at = new Date(now);
  const moon = moonIllumination(at);
  const lon = solarLongitude(at);
  const showers = SHOWERS.map((s) => ({ name: s.name, rate: Math.round(showerZhr(s, lon)), days: daysTo(lon, s.peak) }));
  const active = showers.filter((x) => x.rate >= 2).sort((a, b) => b.rate - a.rate);
  const coming = showers
    .filter((x) => x.rate < 2)
    .map((x) => ({ ...x, days: x.days < 0 ? x.days + 365.25 : x.days }))
    .sort((a, b) => a.days - b.days)
    .slice(0, 2);
  return { now, phase: moonPhaseName(moon.phase), fraction: moon.fraction, full: nextPhase(now, 0.5), fresh: nextPhase(now, 0), active, coming };
}

/** A moment, and a planet's azimuth then, radians from south, positive west (sky.ts). */
type Sighting = { t: number; az: number };
/** `atStart` and `atEnd`: already up when the dark begins, still up when it ends. */
export type PlanetTonight = { name: string; mag: number; first: Sighting; last: Sighting; peak: Sighting; atStart: boolean; atEnd: boolean };

/**
 * The planets in tonight's dark sky at a place, brightest first: from now, or
 * from nightfall if it is still day, to dawn (the sun 6 degrees down), each with
 * when it is up (5 degrees or more) and where it stands highest. With no dark
 * in the next day there are none.
 */
export function planetsTonight(now: number, place: Place): { fromNow: boolean; rows: PlanetTonight[]; hidden: string[] } {
  const dark = (t: number) => sunPosition(new Date(t), place).altitude < -6 * RAD;
  const rows: PlanetTonight[] = [];
  const hidden: string[] = [];
  let start = now;
  while (!dark(start) && start < now + DAY) start += STEP;
  const fromNow = start === now;
  if (!dark(start)) return { fromNow, rows, hidden };
  let end = start;
  while (dark(end + STEP) && end < start + DAY) end += STEP;
  const samples: { t: number; ps: ReturnType<typeof planetPositions> }[] = [];
  for (let t = start; t <= end; t += STEP) samples.push({ t, ps: planetPositions(new Date(t)) });
  samples[0]!.ps.forEach((p, k) => {
    const up = samples
      .map(({ t, ps }) => ({ t, pos: bodyAltAz(new Date(t), place, ps[k]!.raDeg * RAD, ps[k]!.decDeg * RAD), mag: ps[k]!.mag }))
      .filter((x) => x.pos.altitude > 5 * RAD);
    if (!up.length) { hidden.push(p.name); return; }
    const first = up[0]!, last = up[up.length - 1]!;
    const peak = up.reduce((a, b) => (b.pos.altitude > a.pos.altitude ? b : a));
    const seen = (x: typeof first): Sighting => ({ t: x.t, az: x.pos.azimuth });
    rows.push({ name: p.name, mag: peak.mag, first: seen(first), last: seen(last), peak: seen(peak), atStart: first.t === start, atEnd: last.t >= end - STEP });
  });
  rows.sort((a, b) => a.mag - b.mag);
  return { fromNow, rows, hidden };
}
