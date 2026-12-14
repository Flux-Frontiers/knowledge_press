import { solarLongitude, type Place } from "./sky";

export type SeasonName = "spring" | "summer" | "autumn" | "winter";

export type Season = {
  name: SeasonName;
  label: string;
  foliage: string[];
  /** Needle colours for evergreen species: dark green all year, fresher in spring, frosted in winter. */
  evergreen: string[];
  /** Share of the leaf setting's leaves the season shows: half in spring, all in summer, 0.7 in autumn. */
  density: number;
  wood: string;
  sky: string;
  fog: string;
  ground: string;
  ambient: string;
  sun: string;
  blurb: string;
};

export const SEASONS: Record<SeasonName, Season> = {
  spring: {
    name: "spring",
    label: "Spring",
    foliage: ["#A8E063", "#7FD14B", "#C6F08A", "#F4D4E0", "#E8E3B0"],
    evergreen: ["#3F6A3A", "#4D7A42", "#37603A", "#5A8A4A"],
    density: 0.5,
    wood: "#6B4A2E",
    sky: "#1a2a40",
    fog: "#1c2c42",
    ground: "#35502a",
    ambient: "#9bb8c9",
    sun: "#f0e4c4",
    blurb: "New leaves. The graph is just coming into leaf.",
  },
  summer: {
    name: "summer",
    label: "Summer",
    foliage: ["#90EE90", "#5FBF5F", "#77DD77", "#3E9B4F"],
    evergreen: ["#2F5A34", "#3A6A3C", "#2A5030", "#46753F"],
    density: 1,
    wood: "#6B4A2E",
    sky: "#16213e",
    fog: "#1a1a2e",
    ground: "#2d4a1e",
    ambient: "#8aa4b8",
    sun: "#dfe7f2",
    blurb: "Full canopy. Every chunk is a leaf.",
  },
  autumn: {
    name: "autumn",
    label: "Autumn",
    foliage: ["#E8A33D", "#D95F30", "#B3341F", "#F0C75E", "#8C6A3F", "#6B8F3A"],
    evergreen: ["#33532F", "#3D5C34", "#2E4A2C", "#48653A"],
    density: 0.7,
    wood: "#5C3D24",
    sky: "#2a1a2e",
    fog: "#2a1a28",
    ground: "#3a2a18",
    ambient: "#c4a07a",
    sun: "#e8c090",
    blurb: "The press in harvest. Colour by genre still holds.",
  },
  winter: {
    name: "winter",
    label: "Winter",
    foliage: ["#8C7A5E", "#A89880", "#D7E3EA"],
    evergreen: ["#3E5648", "#4A5D52", "#5B6E64", "#C9D6DC"],
    density: 0.05,
    wood: "#7A6A58",
    sky: "#101725",
    fog: "#121820",
    ground: "#2a3038",
    ambient: "#b8c4d0",
    sun: "#c5d0dc",
    blurb: "Bare wood. This is where the pipe model shows.",
  },
};

export const SEASON_ORDER: SeasonName[] = ["spring", "summer", "autumn", "winter"];

/**
 * The season for a date and place, astronomical: spring from the March
 * equinox, summer from the June solstice, and so on, by the sun's longitude.
 * South of the equator the seasons run half a year on.
 */
export function seasonFor(date: Date, place: Place): SeasonName {
  const lon = (solarLongitude(date) + (place.lat < 0 ? 180 : 0)) % 360;
  return SEASON_ORDER[Math.floor(lon / 90)]!;
}

/**
 * How far autumn has gone for a date and place, from 0 at the September equinox
 * toward 1 at the December solstice, in whole degrees of the sun's longitude
 * (about one step a day); null outside autumn. Mirrored by the native forest.
 */
export function leafFallProgress(date: Date, place: Place): number | null {
  const lon = (solarLongitude(date) + (place.lat < 0 ? 180 : 0)) % 360;
  if (lon < 180 || lon >= 270) return null;
  return Math.floor(lon - 180) / 90;
}

/** Broadleaf density as autumn goes: all leaves at the equinox, easing down to winter's at the solstice. */
export function fallDensity(p: number): number {
  return 1 - (1 - SEASONS.winter.density) * p * p * (3 - 2 * p);
}

/**
 * The share of broadleaf leaves shown: autumn's follows the date (a hand-picked
 * autumn too), the baked 0.7 for an autumn picked outside autumn; the other
 * seasons keep their own. Evergreens keep every needle and do not use it.
 */
export function leafDensity(season: SeasonName, date: Date, place: Place): number {
  if (season !== "autumn") return SEASONS[season].density;
  const p = leafFallProgress(date, place);
  if (p !== null) return fallDensity(p);
  // Autumn still showing a day or two past the solstice (a long visit, a pinned time) stays bare.
  const lon = (solarLongitude(date) + (place.lat < 0 ? 180 : 0)) % 360;
  return lon >= 270 && lon < 272 ? fallDensity(1) : SEASONS.autumn.density;
}

/**
 * The share of the fallen leaves still on the ground: all of them until the
 * last three weeks of autumn, then fewer each day, none from the solstice on
 * (LeafFall.swift lying). Only autumn has any; an autumn picked outside autumn keeps them all.
 */
export function leavesLying(season: SeasonName, date: Date, place: Place): number {
  if (season !== "autumn") return 0;
  const p = leafFallProgress(date, place);
  if (p !== null) return Math.min(1, Math.max(0, (1 - p) / 0.25));
  const lon = (solarLongitude(date) + (place.lat < 0 ? 180 : 0)) % 360;
  return lon >= 270 && lon < 272 ? 0 : 1;
}
