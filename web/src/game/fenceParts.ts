/**
 * The fence round the forest, in the Art Techno style: slim iron pickets with a
 * bus of copper and gold traces running through them into a chip in every post.
 * It stands just past where the cart can go, inside the mortars, so it has no
 * gate. The Mac app's is the same (Fence.swift).
 */
export interface FencePart {
  color: "iron" | "copper" | "gold" | "die";
  /** A convex outline in meters, counterclockwise: along the fence from the panel's middle, and up. */
  shape: [number, number][];
  /** Meters through, centered on the fence's line. */
  depth: number;
}

/** A panel's length before it is fitted to the ring, meters. */
export const PANEL = 3;

/** The ring for a forest: panel i's middle stands at angle 2 pi i / panels, `middle` meters from the hub. */
export function fenceRing(worldRadius: number): { panels: number; width: number; middle: number } {
  const radius = worldRadius + 4;
  const panels = Math.round((2 * Math.PI * radius) / PANEL);
  return { panels, width: 2 * radius * Math.sin(Math.PI / panels), middle: radius * Math.cos(Math.PI / panels) };
}

const box = (x: number, y: number, w: number, h: number): [number, number][] => [[x - w / 2, y], [x + w / 2, y], [x + w / 2, y + h], [x - w / 2, y + h]];
const disc = (x: number, y: number, r: number, sides: number) =>
  Array.from({ length: sides }, (_, i): [number, number] => [x + r * Math.cos((2 * Math.PI * i) / sides), y + r * Math.sin((2 * Math.PI * i) / sides)]);

/** A trace's corners: low at both posts, up at 45 degrees and level through the middle. `k` is -1, 0 or 1, from the lowest. */
export function trace(k: number): [number, number][] {
  const y = 0.39 + 0.08 * k;
  // Keeps the three evenly apart up the slopes.
  const s = -0.08 * k * Math.tan(Math.PI / 8);
  return [[-1.39, y], [-0.88 + s, y], [-0.48 + s, y + 0.4], [0.48 - s, y + 0.4], [0.88 - s, y], [1.39, y]];
}

/** One panel, with the post at its start. */
export function fenceParts(): FencePart[] {
  const parts: FencePart[] = [];
  const add = (color: FencePart["color"], depth: number, shape: [number, number][]) => parts.push({ color, depth, shape });
  for (let i = 1; i < 18; i++) {
    const x = -PANEL / 2 + (PANEL * i) / 18;
    add("iron", 0.03, [[x - 0.025, 0.04], [x + 0.025, 0.04], [x + 0.025, 1.135], [x, 1.16], [x - 0.025, 1.135]]);
    add("gold", 0.03, disc(x, 1.185, 0.032, 6));
  }
  add("iron", 0.045, box(0, 0.1, 2.84, 0.04));
  for (const k of [-1, 0, 1]) {
    const half = k ? 0.02 : 0.01;
    const at = trace(k);
    for (let i = 1; i < at.length; i++) {
      const [[x0, y0], [x1, y1]] = [at[i - 1]!, at[i]!];
      const n = half / Math.hypot(x1 - x0, y1 - y0);
      const [ux, uy] = [(x1 - x0) * n, (y1 - y0) * n];
      // A little past each corner, so the joints close.
      const [ex, ey] = [ux * 0.42, uy * 0.42];
      add(k ? "copper" : "gold", 0.07, [[x0 - ex + uy, y0 - ey - ux], [x1 + ex + uy, y1 + ey - ux], [x1 + ex - uy, y1 + ey + ux], [x0 - ex - uy, y0 - ey + ux]]);
    }
  }
  const post = -PANEL / 2;
  add("iron", 0.26, box(post, 0, 0.26, 0.08));
  for (const k of [-2, -1, 0, 1, 2]) add("iron", 0.16 - 0.03 * Math.abs(k), box(post + 0.046 * k, 0.08, 0.03, 1.18 - 0.06 * Math.abs(k)));
  add("iron", 0.24, box(post, 0.24, 0.22, 0.3));
  add("die", 0.26, box(post, 0.33, 0.1, 0.12));
  add("gold", 0.27, box(post, 0.372, 0.036, 0.036));
  add("gold", 0.2, box(post, 1.204, 0.2, 0.016));
  [0.18, 0.12, 0.06].forEach((w, i) => add("iron", w, box(post, 1.22 + 0.06 * i, w, 0.06)));
  add("gold", 0.04, disc(post, 1.45, 0.05, 8));
  add("iron", 0.046, disc(post, 1.45, 0.02, 8));
  return parts;
}
