import { clamp } from "./math";
import type { SkyState } from "./sky";
import { fogMix, type Falling, type Weather } from "./weather";

/**
 * What the `?clouds` sky (CloudSky.tsx) needs to know of the sun, moon and
 * weather, from ours. The curves are AllWeatherJS's own (weather/solar.js), so
 * its clouds are lit as it lights them, but by our sun and moon.
 */

const smooth = (a: number, b: number, x: number) => {
  const t = clamp((x - a) / (b - a), 0, 1);
  return t * t * (3 - 2 * t);
};

/** Cloud cover of a clear sky: a few wisps. */
const LEAST_CLOUD = 0.05;

export type CloudLight = {
  clouds: number; fog: number; rain: number; snow: number;
  /** Wind at the clouds, m/s. */
  speed: number;
  night: number; sunset: number; daylight: number; moonlight: number; sunlight: number;
  /** The color behind everything at the horizon, linear. */
  horizon: [number, number, number];
};

export function cloudLight(sky: Pick<SkyState, "sunDir" | "moonDir" | "moonFraction">, w: Weather, f: Falling): CloudLight {
  const sun = sky.sunDir[1], moon = sky.moonDir[1];
  const clouds = clamp(Math.max(LEAST_CLOUD, w.cloud, 0.95 * smooth(0, 0.25, f.rain + f.snow)), 0, 1);
  const fog = fogMix(w), { rain, snow } = f;
  const night = 1 - smooth(-0.19, 0.051, sun);
  const sunset = (1 - smooth(0.055, 0.52, sun)) * smooth(-0.175, 0.017, sun);
  const daylight = smooth(-0.053, 0.104, sun);
  const moonlight = smooth(-0.01, 0.22, moon) * night * (0.15 + 0.85 * sky.moonFraction);
  const gray = smooth(0.52, 0.98, clouds);
  const haze = 1 - (1 - gray * 0.63) * (1 - fog) * (1 - 0.59 * rain) * (1 - 0.42 * snow);
  const light = (1 - night) * (1 - 0.46 * rain + 0.23 * snow);
  const tone = light * (0.6 - 0.15 * gray);
  return {
    clouds, fog, rain, snow, speed: 3 + 3 * clouds + 6 * rain,
    night, sunset, daylight, moonlight,
    sunlight: daylight * (1 - 0.82 * gray) * (1 - 0.88 * rain) * (1 - 0.77 * snow) * (1 - 0.92 * fog),
    horizon: [
      0.009 + light * (0.232 + 0.331 * sunset) * (1 - haze) + tone * haze * 0.934,
      0.015 + light * (0.356 + 0.001 * sunset) * (1 - haze) + tone * haze,
      0.037 + light * (0.631 - 0.247 * sunset) * (1 - haze) + tone * haze * 1.091,
    ],
  };
}

/**
 * How large the moving picture is traced, as a share of its full size each way:
 * `?cloudscale=0.5` to `1`. The library's own half leaves a screen-door pattern
 * at low quality, whose picture is small to begin with, so that is traced in full.
 */
export function cloudScale(search: string, quality: string): number {
  const asked = Number(new URLSearchParams(search).get("cloudscale"));
  return asked > 0 ? clamp(asked, 0.5, 1) : quality === "low" ? 1 : 0.5;
}

/** Extra smoothing of the moving picture, `?cloudsoft=0` to `1`: hides what is left of the pattern, and softens the clouds. */
export function cloudSoft(search: string): number {
  const asked = Number(new URLSearchParams(search).get("cloudsoft"));
  return asked > 0 ? clamp(asked, 0, 1) : 0;
}

/** The quality `?clouds` asks for: `?clouds=low|medium|high`, or `usual` for a bare `?clouds`; null without it. */
export function cloudQuality<Q extends string>(search: string, usual: Q): Q | "low" | "medium" | "high" | null {
  const asked = new URLSearchParams(search).get("clouds");
  return asked === null ? null : asked === "low" || asked === "medium" || asked === "high" ? asked : usual;
}
