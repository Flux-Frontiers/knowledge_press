import type { Color, Matrix3, Mesh, PerspectiveCamera, Scene, Texture, WebGLRenderer } from "three";

export type SkyQuality = "low" | "medium" | "high";
type Dir = { x: number; y: number; z: number };
type RGB = { r: number; g: number; b: number };

/** The parts of the library's weather state its sky reads. */
export type SkyWeather = {
  clouds: number; fog: number; rain: number; front: number; snow: number; speed: number;
  time: number; airTravel: number; flow: Dir; windX: number; windZ: number;
  sun: Dir; moon: Dir; night: number; sunset: number; daylight: number; moonlight: number; sunlight: number;
  horizon: Color; tint: RGB;
  charge: number; flash: Dir & { spread: number };
  rainbow: number; passage: null; strike: null;
};

export type WeatherSky = {
  sky: Mesh;
  reflection: { skyTexture: { value: Texture }; toSky: { value: Matrix3 }; waterHorizon: { value: Color } };
  compile(): Promise<void>;
  update(state: SkyWeather, quality?: SkyQuality): void;
  invalidateHistory(): void;
  /** The share of its full size, each way, the picture is traced at while the view moves: 0.25 to 1; null for its own choice, about half. */
  setMotionScale(value: number | null): void;
  /** Extra smoothing while the view moves, 0 none to 1. */
  setMotionFilter(value: number): void;
  stats(): { cloudTarget: [number, number]; primarySteps: number };
  dispose(): void;
};

export function createWeatherSky(options: {
  scene: Scene; renderer: WebGLRenderer; camera: PerspectiveCamera; quality?: SkyQuality;
}): Promise<WeatherSky>;
