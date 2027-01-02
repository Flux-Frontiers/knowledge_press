import type { Forest } from "./forest";
import { treeExtent } from "./portrait";
import { SPECIES } from "./species";

/** Width of a cell of the shelter map, m. */
const CELL = 1;
/** The share of a crown's reach that keeps the rain off: its outer twigs let it through. */
const DENSE = 0.8;
/** Height of a crown's sheltering edge, as a share of its top. */
const EDGE = 0.35;

/**
 * What the crowns keep the rain off (Precipitation.tsx): the height of the
 * crown over each square meter, a dome on each tree, highest where they meet.
 * Looked up thousands of times a frame, so it is worked out once.
 *
 * :param bare: Winter: only the evergreens shelter anything.
 * :return: The crown's height over (x, z), or null under open sky.
 */
export function crownShelter(forest: Pick<Forest, "trees" | "chunks" | "worldRadius">, bare: boolean): (x: number, z: number) => number | null {
  const half = Math.ceil(forest.worldRadius), side = Math.ceil((2 * half) / CELL);
  const top = new Float32Array(side * side);
  for (const t of forest.trees) {
    if (bare && !SPECIES[t.species]!.evergreen) continue;
    const e = treeExtent(forest.chunks[t.chunk]!.bark.pos, t.woodStart, t.woodCount, t.x, t.z);
    const r = e.radius * DENSE;
    if (!(r > 0)) continue;
    const from = (c: number) => Math.max(0, Math.floor((c - r + half) / CELL));
    const to = (c: number) => Math.min(side - 1, Math.floor((c + r + half) / CELL));
    for (let j = from(t.z); j <= to(t.z); j++) {
      for (let i = from(t.x); i <= to(t.x); i++) {
        const d = Math.hypot((i + 0.5) * CELL - half - t.x, (j + 0.5) * CELL - half - t.z) / r;
        if (d >= 1) continue;
        const y = e.maxY * (EDGE + (1 - EDGE) * Math.sqrt(1 - d * d));
        if (y > top[j * side + i]!) top[j * side + i] = y;
      }
    }
  }
  return (x, z) => {
    const i = Math.floor((x + half) / CELL), j = Math.floor((z + half) / CELL);
    if (i < 0 || j < 0 || i >= side || j >= side) return null;
    return top[j * side + i]! || null;
  };
}
