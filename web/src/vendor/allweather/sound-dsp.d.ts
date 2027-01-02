export type SoundState = {
  rain: number; wind: number; storm: number; snow: number; shelter: number;
  drips: number | null; gutter: number | null;
  /** 0 summer, 1 spring, 2 autumn, 3 winter. */
  season: number;
  windPan: number; gust: number;
};

export function weatherMixer(rate: number, seed: number, state: SoundState): {
  render(left: Float32Array, right: Float32Array, frame?: number): void;
  /** `arrival` is when it is heard, s; `distance` m; `pan` -1 left to 1 right; `strength` 0 to 1. */
  strike(flash: { arrival: number; distance: number; pan: number; strength: number }): void;
};
