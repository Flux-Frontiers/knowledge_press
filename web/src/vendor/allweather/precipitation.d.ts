import type { Camera, Group, Object3D } from "three";

export type PrecipitationQuality = "low" | "medium" | "high";

export type PrecipitationWeather = {
  /** Simulation time, s. */
  time: number;
  rain: number;
  snow: number;
  /** Wind, m/s, toward positive world x and z. */
  windX: number;
  windZ: number;
  /** Gust strength, 0 to 2. */
  wind: number;
  season: "spring" | "summer" | "autumn" | "winter";
};

export type Precipitation = {
  /** Holds one instanced mesh per kind of particle. */
  group: Group;
  update(camera: Camera, weather: PrecipitationWeather, dt: number): { rain: number; snow: number; draws: number; intercepted: number };
  dispose(): void;
};

export function createPrecipitation(options: {
  scene: Object3D;
  quality?: PrecipitationQuality;
  seed?: number;
  groundAt?: (x: number, z: number) => number;
  /** The top of what shelters (x, z), or null for open sky. */
  roofAt?: (x: number, z: number) => number | null;
  /** Whether a ripple may spread at (x, z). `radius` is above 0 only for the ripple's centre. */
  ringAt?: (x: number, z: number, radius: number) => boolean;
}): Precipitation;
