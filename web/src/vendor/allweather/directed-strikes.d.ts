import type { Camera, Object3D } from "three";

type Point = { x: number; y: number; z: number };

export function createDirectedStrikes(options: {
  scene: Object3D;
  strikes: { time: number; start: Point; end: Point; seed?: number; strength?: number; forks?: number; sway?: number }[];
  /** Brightness of the channel, linear; 26 by default. */
  radiance?: number;
  glow?: number;
}): {
  /** Seconds on the strikes' own clock; full brightness is at each one's `time`. */
  setTime(seconds: number): void;
  /** Turn the channels to the camera: before every render. `height` is the output's, px. */
  update(camera: Camera, options?: { height?: number }): void;
  dispose(): void;
};
