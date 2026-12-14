import { BufferGeometry, Color, Float32BufferAttribute, IcosahedronGeometry, Object3D } from "three";
import type { Forest } from "./forest";
import { mulberry32 } from "./math";
import { leafHash } from "./leafLod";
import { SEASONS, type SeasonName } from "./seasons";
import { SPECIES } from "./species";

/**
 * The forest floor's litter, as data: where each grass tuft and rock stands, and
 * its colour. Pure, so the game (Environment.tsx ForestFloor) and the Blender
 * export (scripts/forest3d/export.mjs) place exactly the same tufts and stones.
 */

/** One kind of litter: `count` instances, a 4x4 matrix (column-major, as three's) and a linear RGB colour each. */
export type LitterSet = { count: number; matrix: Float32Array; color: Float32Array };

/** A lumpy, faceted rock: an icosahedron whose vertices are pushed in and out by a hash of their direction. */
export function rockGeometry(seed: number) {
  const g = new IcosahedronGeometry(1, 1);
  const p = g.getAttribute("position");
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), y = p.getY(i), z = p.getZ(i);
    // Same direction, same push: shared corners of adjacent faces stay welded.
    const h = Math.sin(x * 12.9898 + y * 78.233 + z * 37.719 + seed) * 43758.5453;
    const k = 0.78 + 0.36 * (h - Math.floor(h));
    p.setXYZ(i, x * k, y * k * 0.72, z * k);
  }
  g.computeVertexNormals();
  return g;
}

/**
 * A grass tuft: nine slender blades fanning out from one root, each a curved
 * three-segment strip that tapers to a point and bends outward as it rises.
 * Vertex colour runs dark at the base to light at the tip, so a tuft reads as
 * grass rather than as a solid shape.
 */
export function tuftGeometry() {
  const pos: number[] = [];
  const col: number[] = [];
  const index: number[] = [];
  const rng = mulberry32(911);
  const blades = 9;
  for (let b = 0; b < blades; b++) {
    const a = (b / blades) * Math.PI * 2 + rng() * 0.5;
    const ox = Math.cos(a), oz = Math.sin(a);
    // Perpendicular for blade width.
    const px = -oz, pz = ox;
    const h = 0.6 + rng() * 0.4;
    const bend = 0.25 + rng() * 0.35;
    const w = 0.03 + rng() * 0.015;
    const first = pos.length / 3;
    const segs = 3;
    for (let s = 0; s <= segs; s++) {
      const t = s / segs;
      const out = bend * t * t + 0.04; // curves outward more near the tip
      const cx = ox * out, cz = oz * out, cy = h * t;
      const half = w * (1 - t) + 0.002;
      pos.push(cx - px * half, cy, cz - pz * half, cx + px * half, cy, cz + pz * half);
      const shade = 0.45 + 0.65 * t;
      col.push(shade, shade, shade, shade, shade, shade);
    }
    for (let s = 0; s < segs; s++) {
      const i = first + s * 2;
      index.push(i, i + 1, i + 2, i + 1, i + 3, i + 2);
    }
  }
  const g = new BufferGeometry();
  g.setAttribute("position", new Float32BufferAttribute(pos, 3));
  g.setAttribute("color", new Float32BufferAttribute(col, 3));
  g.setIndex(index);
  g.computeVertexNormals();
  return g;
}

/**
 * Up to 24 pieces of litter round every trunk, a quarter of them stones and the
 * rest grass, kept off the roads and plazas. Seeded, so every run places the same.
 *
 * :param forest: The forest.
 * :param season: Tints the grass and the stones. Winter has the grass's places too, but none is drawn.
 * :return: The grass tufts and the rocks.
 */
export function floorLitter(forest: Pick<Forest, "trees" | "plazas" | "roads">, season: SeasonName): { grass: LitterSet; rocks: LitterSet } {
  const max = forest.trees.length * 24;
  const grass: LitterSet = { count: 0, matrix: new Float32Array(max * 16), color: new Float32Array(max * 3) };
  const rocks: LitterSet = { count: 0, matrix: new Float32Array(max * 16), color: new Float32Array(max * 3) };
  const random = mulberry32(247);
  const dummy = new Object3D();
  const color = new Color();
  const put = (set: LitterSet) => {
    dummy.updateMatrix();
    dummy.matrix.toArray(set.matrix, set.count * 16);
    color.toArray(set.color, set.count * 3);
    set.count++;
  };
  const placeRock = (x: number, z: number, size: number) => {
    dummy.position.set(x, size * 0.18, z); // half-sunk
    dummy.rotation.set(random() * 0.6, random() * Math.PI * 2, random() * 0.6);
    dummy.scale.set(size * (0.8 + random() * 0.5), size * (0.6 + random() * 0.5), size * (0.8 + random() * 0.5));
    color.set(season === "winter" ? "#eef2f2" : "#d9d8cf").offsetHSL(0, 0, (random() - 0.5) * 0.14);
    put(rocks);
  };
  for (const tree of forest.trees) {
    for (let i = 0; i < 24; i++) {
      const angle = random() * Math.PI * 2;
      const radius = tree.trunkRadius + 1.3 + random() * 6;
      const x = tree.x + Math.cos(angle) * radius;
      const z = tree.z + Math.sin(angle) * radius;
      // Leave the carriage paths and plazas clear.
      if (forest.plazas.some((p) => Math.hypot(x - p.x, z - p.z) < p.r)) continue;
      if (forest.roads.some((r) => {
        const dx = r.bx - r.ax, dz = r.bz - r.az;
        const t = Math.max(0, Math.min(1, ((x - r.ax) * dx + (z - r.az) * dz) / (dx * dx + dz * dz)));
        return Math.hypot(x - r.ax - dx * t, z - r.az - dz * t) < 2;
      })) continue;
      // A quarter of the floor litter is stone, the rest grass.
      if (random() < 0.25) {
        placeRock(x, z, 0.18 + random() * 0.32);
        continue;
      }
      const height = 0.3 + random() * 0.4;
      dummy.position.set(x, 0, z);
      dummy.rotation.set(0, random() * Math.PI * 2, 0);
      const spread = 0.7 + random() * 0.5;
      dummy.scale.set(spread, height, spread);
      color.set(season === "autumn" ? "#9a793e" : "#637747");
      color.offsetHSL(0, 0, (random() - 0.5) * 0.16);
      put(grass);
    }
  }
  return { grass, rocks };
}

/** The most fallen-leaf clusters on the floor, all groves together. */
export const FALLEN_MAX = 80000;
/** Leaves in one fallen cluster. */
const CLUSTER_LEAVES = 8;
/** What fallen leaves brown toward on the ground (Renderer.swift fallenLeaves). */
const LEAF_BROWN = new Color("#5a3d22");

/** A hash in [0, 1) independent of leafHash, so which leaves lie on the floor has nothing to do with when they fall. */
function pickHash(i: number, salt: number): number {
  let h = Math.imul(i ^ salt, 0x85ebca6b);
  h = Math.imul(h ^ (h >>> 13), 0xc2b2ae35);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}

/**
 * A cluster of fallen leaves, flat on the ground: eight pointed ovals spread over
 * about 0.8 m at a leaf half-length of 0.25 m, in units of one half-length. Each
 * leaf is four triangles, split along its midrib, which is shaded a little darker.
 */
export function leafClusterGeometry() {
  const pos: number[] = [];
  const col: number[] = [];
  const index: number[] = [];
  const rng = mulberry32(613);
  for (let k = 0; k < CLUSTER_LEAVES; k++) {
    const a = (k / CLUSTER_LEAVES) * Math.PI * 2 + rng() * 0.8;
    const r = 0.3 + rng() * 0.9;
    const cx = Math.cos(a) * r, cz = Math.sin(a) * r;
    const yaw = rng() * Math.PI * 2;
    const c = Math.cos(yaw), sn = Math.sin(yaw);
    const len = 0.5 + rng() * 0.15, w = len * (0.32 + rng() * 0.1);
    // Tip, base, then the right edge's upper and lower points and the left's: a pointed oval.
    const outline: [number, number, number][] = [
      [0, len, 0.72], [0, -len, 0.72],
      [w, len * 0.3, 1], [w * 0.8, -len * 0.45, 1],
      [-w, len * 0.3, 1], [-w * 0.8, -len * 0.45, 1],
    ];
    const first = pos.length / 3;
    for (const [x, y, shade] of outline) {
      pos.push(cx + x * c - y * sn, 0, cz + x * sn + y * c);
      col.push(shade, shade, shade);
    }
    // Tip, base, right upper, right lower, left upper, left lower: wound to face up.
    index.push(first, first + 2, first + 1, first + 2, first + 3, first + 1);
    index.push(first, first + 1, first + 4, first + 4, first + 1, first + 5);
  }
  const g = new BufferGeometry();
  g.setAttribute("position", new Float32BufferAttribute(pos, 3));
  g.setAttribute("normal", new Float32BufferAttribute(pos.map((_, i) => (i % 3 === 1 ? 1 : 0)), 3));
  g.setAttribute("color", new Float32BufferAttribute(col, 3));
  g.setIndex(index);
  return g;
}

/**
 * The broadleaf leaves that fall, as clusters on the floor: a seeded subset of
 * at most FALLEN_MAX, each flat under its leaf in that leaf's autumn colour.
 * Instances run in falling order (leafHash, highest first: the trees keep the
 * leaves under their density), so the fallen ones at a density are a prefix;
 * fallenCount gives its length. `share` is each one's seeded place in the
 * thinning at autumn's end (seasons.ts leavesLying). Only autumn has any.
 *
 * :param forest: The forest.
 * :param season: The season shown.
 * :return: The clusters, each one's leafHash, falling, and its share.
 */
export function fallenLeaves(forest: Pick<Forest, "leaves">, season: SeasonName): LitterSet & { hash: Float64Array; share: Float64Array } {
  const { count, pos, scale, tint, species } = forest.leaves;
  const empty = { count: 0, matrix: new Float32Array(0), color: new Float32Array(0), hash: new Float64Array(0), share: new Float64Array(0) };
  if (season !== "autumn") return empty;
  let broadleaf = 0;
  for (let i = 0; i < count; i++) if (!SPECIES[species[i]!]!.evergreen) broadleaf++;
  // A little under the cap, so the seeded pick stays inside it.
  const rate = Math.min(1, (FALLEN_MAX * 0.97) / Math.max(1, broadleaf));
  const picked: number[] = [];
  for (let i = 0; i < count && picked.length < FALLEN_MAX; i++) {
    if (SPECIES[species[i]!]!.evergreen || pickHash(i, 0x2f6b) >= rate) continue;
    picked.push(i);
  }
  picked.sort((a, b) => leafHash(b) - leafHash(a));
  const set = { count: picked.length, matrix: new Float32Array(picked.length * 16), color: new Float32Array(picked.length * 3), hash: new Float64Array(picked.length), share: new Float64Array(picked.length) };
  // Each species' autumn colours, as the trees draw them (Trees.tsx).
  const autumn = SPECIES.map((sp) => sp.seasonFoliage?.autumn?.map((hex) => new Color(hex))
    ?? SEASONS.autumn.foliage.map((hex) => new Color(hex).offsetHSL(...sp.foliageShift)));
  const dummy = new Object3D();
  const color = new Color();
  picked.forEach((i, n) => {
    // Seeded by the leaf, so a cluster lies in the same place every day.
    const random = mulberry32(Math.imul(i + 1, 0x9e3779b1) ^ 389);
    const size = scale[i * 3 + 1]!;
    // Just above the grove patches (0.015 m), under the roads (from 0.035 m), which hide the leaves on them.
    // Drifting as it falls: up to a third of its height off, most nearer, so the floor does not trace the crown.
    const drift = (0.3 + Math.max(pos[i * 3 + 1]!, 0) / 3) * Math.sqrt(random()), way = random() * Math.PI * 2;
    dummy.position.set(pos[i * 3]! + Math.cos(way) * drift, 0.025, pos[i * 3 + 2]! + Math.sin(way) * drift);
    // A slight tilt, its edges (about 1.9 half-lengths out) within 6 mm of level, so none dips
    // through a grove patch or rises through a road.
    const tilt = 0.003 / (1.9 * size);
    dummy.rotation.set((random() - 0.5) * 2 * tilt, random() * Math.PI * 2, (random() - 0.5) * 2 * tilt);
    dummy.scale.setScalar(size);
    dummy.updateMatrix();
    dummy.matrix.toArray(set.matrix, n * 16);
    const own = autumn[species[i]!]!;
    // A little darker and browner than on the tree, as the native forest lays them.
    color.copy(own[tint[i]! % own.length]!).multiplyScalar(0.8).lerp(LEAF_BROWN, 0.15).multiplyScalar(0.8 + 0.3 * random());
    color.toArray(set.color, n * 3);
    set.hash[n] = leafHash(i);
    set.share[n] = pickHash(i, 0x51ed);
  });
  return set;
}

/**
 * How many of fallenLeaves' clusters lie on the floor at a density: those whose
 * leaf the trees no longer keep (leafHash at or over the density).
 *
 * :param hash: fallenLeaves' `hash`, falling.
 * :param density: The broadleaf density shown (seasons.ts leafDensity).
 */
export function fallenCount(hash: Float64Array, density: number): number {
  if (density >= 0.999) return 0;
  let lo = 0, hi = hash.length;
  while (lo < hi) {
    const mid = (lo + hi) >> 1;
    if (hash[mid]! >= density) lo = mid + 1;
    else hi = mid;
  }
  return lo;
}

/** The side of a square of the floor whose fallen leaves draw as one batch, m. */
export const FALLEN_CELL = 40;

/**
 * fallenLeaves' clusters by the FALLEN_CELL square they lie in, each square's
 * in falling order, so the ones down at a density are those under fallenCount.
 *
 * :param fallen: fallenLeaves' clusters.
 * :return: Each square's center and its clusters' indices into `fallen`.
 */
export function fallenCells(fallen: LitterSet): { x: number; z: number; index: number[] }[] {
  const cells = new Map<string, { x: number; z: number; index: number[] }>();
  for (let i = 0; i < fallen.count; i++) {
    // The matrix's translation: its last column.
    const cx = Math.floor(fallen.matrix[i * 16 + 12]! / FALLEN_CELL), cz = Math.floor(fallen.matrix[i * 16 + 14]! / FALLEN_CELL);
    const key = `${cx},${cz}`;
    let cell = cells.get(key);
    if (!cell) cells.set(key, cell = { x: (cx + 0.5) * FALLEN_CELL, z: (cz + 0.5) * FALLEN_CELL, index: [] });
    cell.index.push(i);
  }
  return [...cells.values()];
}
