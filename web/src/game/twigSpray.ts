/**
 * Twig sprays: the dense foliage. A passage leaf (growTree.ts emitLeaves) is one
 * large blade standing for one chunk of the book. A spray is a small branchlet
 * of real leaves grown in that blade's place: a main twig, side shoots, and
 * `perLeaf` leaves hung along them by the species' own leaf arrangement.
 *
 * A spray is a prototype, grown once per species and variant in the passage
 * leaf's own frame, and every passage leaf instances one. The forest's meaning
 * is untouched: there is still one anchor per chunk, at the same place, and
 * each spray leaf names the passage it belongs to.
 *
 * The frame is the passage leaf's (Trees.tsx): y runs along the blade from the
 * stalk at -1 to the tip at +1, x is across it, z is its face normal, turned to
 * the sky. A spray is placed with the passage leaf's position and quaternion and
 * one uniform scale, the leaf's half-length (its `scale` y).
 *
 * Leaves are stored in rank order: any prefix of a spray is an even, thinner
 * spray, so a renderer sets density by drawing fewer instances.
 */
import { mulberry32, seedFromKey } from "./math";
import { leafOutline, SPECIES, STALK_TOP, type SpeciesName } from "./species";

/** How a species sets leaves on a shoot. */
export type Arrangement = "alternate" | "opposite" | "ranked";

export type SprayHabit = {
  /** `alternate`: one leaf a node, side to side. `opposite`: a pair a node. `ranked`: a pair a node, close-set (conifers). */
  arrangement: Arrangement;
  /** Angle between the main twig and a side shoot, radians. */
  shootAngle: number;
  /** Angle between a shoot and a leaf on it, radians. */
  divergence: number;
  /** How far the twigs sag toward the ground over the spray's length, in spray units. */
  droop: number;
  /** 1 keeps shoots and leaves in the spray's plane (a fir's flat spray); 0 lets them stand all round the twig. */
  flat: number;
  /** Leaf area over the spray's footprint: the spray's own leaf area index. Sets the leaf's size for a given count. */
  cover: number;
  /**
   * The real blade length in meters, the middle of the species' published range (stalk not
   * counted; horse chestnut's is one leaflet). `realLeafSize` uses it. A conifer's spray leaf
   * is a needled shoot, so its blade is the shoot's length and `needles` sets the needles on it.
   */
  blade?: number;
  /**
   * A conifer's needles on one shoot (`needleOutline`), in meters: count either side, length,
   * width and angle from the shoot (radians). Real needles are 1.5 to 2 mm wide. The firs draw
   * them at three times that, so fewer shoots fill a crown; each stone pine needle stands for
   * its pair, at four times one needle's width. Thin needles cost frame rate twice over: in
   * triangles to draw and in the shadow and AO rays that graze them.
   */
  needles?: { perSide: number; length: number; width: number; angle: number };
  /**
   * Leaf area index of an open-grown crown: one-sided leaf area over the crown's ground
   * footprint. With `blade` it sets how many leaves a spray needs (export.mjs --leaf-area).
   * Oak 4.4 (Karlik), plane 2.7 (Peper 2001), birch 3.7, sugar maple 5.5 (4 to 7); horse
   * chestnut, blackthorn, willow and poplar are assumed, and so are the conifers, for which no
   * crown figure was found. Silver and Douglas fir started at an assumed 7 and 8 and were halved
   * to 3.5 and 4 for frame rate; the open stone pine parasol is an assumed 3.
   */
  lai?: number;
};

/** Each species' spray, after its real shoots. */
export const SPRAY_HABITS: Record<SpeciesName, SprayHabit> = {
  // Oak: leaves crowded toward the shoot tips, standing well off the twig.
  oak: { arrangement: "alternate", shootAngle: 0.95, divergence: 0.9, droop: 0.05, flat: 0.55, cover: 1.7, blade: 0.11, lai: 4.4 },
  // Horse chestnut: stout shoots, opposite pairs.
  chestnut: { arrangement: "opposite", shootAngle: 0.85, divergence: 0.95, droop: 0.1, flat: 0.5, cover: 1.8, blade: 0.2, lai: 4 },
  // Silver fir: flat sprays, needles ranked either side.
  fir: { arrangement: "ranked", shootAngle: 1.0, divergence: 0.7, droop: 0.12, flat: 0.92, cover: 1.5, blade: 0.12, lai: 3.5,
    needles: { perSide: 10, length: 0.024, width: 0.006, angle: 1.2 } },
  // London plane: big leaves on long, open shoots.
  plane: { arrangement: "alternate", shootAngle: 0.9, divergence: 0.85, droop: 0.12, flat: 0.6, cover: 1.5, blade: 0.15, lai: 2.7 },
  // Blackthorn: short spur shoots square to the twig, small leaves.
  blackthorn: { arrangement: "alternate", shootAngle: 1.3, divergence: 0.8, droop: 0, flat: 0.3, cover: 1.3, blade: 0.033, lai: 3 },
  // Stone pine: tufts standing all round the shoot.
  pine: { arrangement: "ranked", shootAngle: 0.7, divergence: 0.6, droop: 0, flat: 0.25, cover: 1.4, blade: 0.25, lai: 3,
    needles: { perSide: 5, length: 0.12, width: 0.006, angle: 0.5 } },
  // Silver birch: fine shoots that hang.
  birch: { arrangement: "alternate", shootAngle: 0.75, divergence: 0.8, droop: 0.45, flat: 0.5, cover: 1.3, blade: 0.05, lai: 3.7 },
  // Weeping willow: long whips close to the twig, hanging straight down.
  willow: { arrangement: "alternate", shootAngle: 0.4, divergence: 0.55, droop: 0.9, flat: 0.4, cover: 1.4, blade: 0.11, lai: 3 },
  // Lombardy poplar: shoots held up close to the twig.
  poplar: { arrangement: "alternate", shootAngle: 0.5, divergence: 0.9, droop: -0.1, flat: 0.4, cover: 1.5, blade: 0.075, lai: 3 },
  // Sugar maple: opposite pairs, held flat to the light.
  maple: { arrangement: "opposite", shootAngle: 0.9, divergence: 0.95, droop: 0.08, flat: 0.7, cover: 1.7, blade: 0.11, lai: 5.5 },
  // Douglas fir: needles all round the twig, shoots sagging a little.
  douglas: { arrangement: "ranked", shootAngle: 0.9, divergence: 0.75, droop: 0.2, flat: 0.45, cover: 1.5, blade: 0.14, lai: 4,
    needles: { perSide: 10, length: 0.025, width: 0.0045, angle: 1.35 } },
};

export type SprayPrototype = {
  species: SpeciesName;
  variant: number;
  /** Leaves in the spray. */
  count: number;
  /** Leaf centres, 3 a leaf, in the spray's frame. */
  pos: Float32Array;
  /** Leaf orientations (x, y, z, w), 4 a leaf. */
  quat: Float32Array;
  /** Leaf scales, 3 a leaf: the same half-width, half-length and thickness a passage leaf's `scale` holds. */
  scale: Float32Array;
  /** 0 to 255 a leaf: a renderer's own light-to-dark variation. Low is an inner, older leaf. */
  shade: Uint8Array;
  /** Twig segments, 8 a segment: start x, y, z and radius, then end x, y, z and radius. */
  twigs: Float32Array;
  twigCount: number;
  /** The farthest any leaf tip or twig reaches from the frame's origin: the spray's bounding sphere. */
  radius: number;
};

/** The most leaves one spray carries. */
export const SPRAY_MAX = 1024;
/** The spray's footprint, in square spray units: about the ellipse its shoots fill. */
const FOOTPRINT = 2.9;
/** A passage leaf's width over its length as the game draws it (growTree.ts emitLeaves: 1.12 / 1.78). */
const LEAF_ASPECT = 1.12 / 1.78;
/** The longest a spray leaf's half-length may be, so a spray of a few leaves is not one blade again. */
const LEAF_MAX = 0.5;

type V3 = [number, number, number];
const add = (a: V3, b: V3, k = 1): V3 => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k];
const cross = (a: V3, b: V3): V3 => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const dot = (a: V3, b: V3) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
function unit(a: V3, fallback: V3 = [0, 1, 0]): V3 {
  const l = Math.hypot(a[0], a[1], a[2]);
  return l < 1e-9 ? fallback : [a[0] / l, a[1] / l, a[2] / l];
}
/** A unit vector square to `d`, as near `near` as that allows. */
function squareTo(d: V3, near: V3): V3 {
  const k = dot(near, d);
  const out: V3 = [near[0] - d[0] * k, near[1] - d[1] * k, near[2] - d[2] * k];
  return unit(out, Math.abs(d[0]) < 0.9 ? unit(cross(d, [1, 0, 0])) : unit(cross(d, [0, 1, 0])));
}

/** Quaternion (x, y, z, w) of the rotation whose columns are the unit basis x, y, z. */
function quatFromBasis(x: V3, y: V3, z: V3): [number, number, number, number] {
  const [m00, m10, m20] = x, [m01, m11, m21] = y, [m02, m12, m22] = z;
  const tr = m00 + m11 + m22;
  if (tr > 0) {
    const s = 0.5 / Math.sqrt(tr + 1);
    return [(m21 - m12) * s, (m02 - m20) * s, (m10 - m01) * s, 0.25 / s];
  }
  if (m00 > m11 && m00 > m22) {
    const s = 2 * Math.sqrt(1 + m00 - m11 - m22);
    return [0.25 * s, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s];
  }
  if (m11 > m22) {
    const s = 2 * Math.sqrt(1 + m11 - m00 - m22);
    return [(m01 + m10) / s, 0.25 * s, (m12 + m21) / s, (m02 - m20) / s];
  }
  const s = 2 * Math.sqrt(1 + m22 - m00 - m11);
  return [(m02 + m20) / s, (m12 + m21) / s, 0.25 * s, (m10 - m01) / s];
}

/** The area of a species' leaf outline, in its own unit coordinates (shoelace). */
export function leafArea(species: SpeciesName): number {
  const pts = leafOutline(SPECIES.find((s) => s.name === species)!.leaf);
  let a = 0;
  for (let i = 0; i < pts.length; i++) {
    const [x0, y0] = pts[i]!, [x1, y1] = pts[(i + 1) % pts.length]!;
    a += x0 * y1 - x1 * y0;
  }
  return Math.abs(a) / 2;
}

/**
 * The outline a spray draws for one of its leaves: the species' leaf, or for a conifer with
 * `needles` a needled shoot at real proportions. In leafOutline's frame: the shoot runs from
 * the stalk at y = -1 to the tip at 1, its needled part above STALK_TOP, and x is pre-stretched
 * by the spray's own aspect, so a spray leaf of half-length h is h * LEAF_ASPECT wide a unit of x.
 *
 * :param species: The species.
 */
export function sprayOutline(species: SpeciesName): [number, number][] {
  const habit = SPRAY_HABITS[species];
  const n = habit.needles;
  if (!n || habit.blade === undefined) return leafOutline(SPECIES.find((s) => s.name === species)!.leaf);
  // Outline units a meter, along the shoot and across it.
  const along = (1 - STALK_TOP) / habit.blade, across = along / LEAF_ASPECT;
  const stem = 0.001 * across;
  const dx = n.length * Math.sin(n.angle) * across, dy = n.length * Math.cos(n.angle) * along;
  const half = ((n.width / 2) / Math.sin(n.angle)) * along;
  const right: [number, number][] = [[stem, 1]];
  for (let k = 0; k < n.perSide; k++) {
    const y = 0.95 - ((0.95 - STALK_TOP - 0.05) * k) / Math.max(1, n.perSide - 1);
    right.push([stem, y + half], [stem + dx, y + dy], [stem, y - half]);
  }
  right.push([stem, -1]);
  return [[0, 1], ...right.slice(1), ...right.slice(1).reverse().map(([x, y]) => [-x, y] as [number, number])];
}

/**
 * A conifer's needled shoot as bare triangles, in `sprayOutline`'s frame: the stem as one
 * quad and each needle as one triangle on it. Triangulating the outline instead spends about
 * three times the triangles on the stem's many edge points. Undefined for a species without
 * `needles`.
 *
 * :param species: The species.
 */
export function needleMesh(species: SpeciesName): { xy: number[]; index: number[] } | undefined {
  if (!SPRAY_HABITS[species].needles) return undefined;
  const pts = sprayOutline(species);
  // sprayOutline: tip, then the right side (needles as base, tip, base; then the stem foot), then the mirror.
  const side = (pts.length - 1) / 2;
  const stem = pts[side]![0];
  const xy = [-stem, -1, stem, -1, stem, 1, -stem, 1];
  const index = [0, 1, 2, 0, 2, 3];
  for (let k = 1; k + 2 < side; k += 3) {
    for (const s of [1, -1]) {
      const base = xy.length / 2;
      for (let j = 0; j < 3; j++) xy.push(s * pts[k + j]![0], pts[k + j]![1]);
      index.push(base, base + 1, base + 2);
    }
  }
  return { xy, index };
}

/** The area of `sprayOutline`, in its own unit coordinates. */
export function sprayOutlineArea(species: SpeciesName): number {
  const pts = sprayOutline(species);
  let a = 0;
  for (let i = 0; i < pts.length; i++) {
    const [x0, y0] = pts[i]!, [x1, y1] = pts[(i + 1) % pts.length]!;
    a += x0 * y1 - x1 * y0;
  }
  return Math.abs(a) / 2;
}

/**
 * A spray leaf's half-length, in spray units, for a spray of `perLeaf` leaves:
 * the size at which they cover the footprint `cover` times over. More leaves
 * are smaller leaves, so the count is a dial from a few broad blades to a fine
 * canopy at the same fullness.
 *
 * :param species: The species.
 * :param perLeaf: Leaves in the spray.
 */
export function sprayLeafSize(species: SpeciesName, perLeaf: number): number {
  const area = Math.max(leafArea(species), 0.05);
  return Math.min(LEAF_MAX, Math.sqrt((SPRAY_HABITS[species].cover * FOOTPRINT) / (Math.max(1, perLeaf) * area * LEAF_ASPECT)));
}

/**
 * A spray leaf's half-length, in spray units, that gives the species' real blade length
 * (`SprayHabit.blade`) when the spray is drawn at `sprayScale` meters a spray unit; undefined
 * for a species with no blade length. The count no longer sets the size, so it sets the fullness.
 *
 * :param species: The species.
 * :param sprayScale: The spray's scale in meters: a passage leaf's half-length times any reach.
 */
export function realLeafSize(species: SpeciesName, sprayScale: number): number | undefined {
  const blade = SPRAY_HABITS[species].blade;
  // The outline spans 2 units from stalk to tip; the blade is the part above STALK_TOP.
  return blade === undefined ? undefined : blade / ((1 - STALK_TOP) * sprayScale);
}

/**
 * The mean one-sided area of a prototype's leaves, in square spray units.
 *
 * :param proto: The spray prototype.
 */
export function meanLeafArea(proto: SprayPrototype): number {
  let a = 0;
  for (let i = 0; i < proto.count; i++) a += proto.scale[i * 3]! * proto.scale[i * 3 + 1]!;
  return (sprayOutlineArea(proto.species) * a) / Math.max(1, proto.count);
}

/** A polyline with its running length, sampled by distance along it. */
type Path = { pts: V3[]; len: number[]; total: number; r0: number; r1: number };
function path(pts: V3[], r0: number, r1: number): Path {
  const len = [0];
  for (let i = 1; i < pts.length; i++) len.push(len[i - 1]! + Math.hypot(pts[i]![0] - pts[i - 1]![0], pts[i]![1] - pts[i - 1]![1], pts[i]![2] - pts[i - 1]![2]));
  return { pts, len, total: len[len.length - 1]!, r0, r1 };
}
/** The point and unit tangent a fraction `s` of the way along a path. */
function along(p: Path, s: number): { at: V3; tangent: V3 } {
  const d = Math.min(1, Math.max(0, s)) * p.total;
  let k = 1;
  while (k < p.pts.length - 1 && p.len[k]! < d) k++;
  const a = p.pts[k - 1]!, b = p.pts[k]!;
  const span = p.len[k]! - p.len[k - 1]!;
  const t = span > 1e-9 ? (d - p.len[k - 1]!) / span : 0;
  return { at: add(a, [b[0] - a[0], b[1] - a[1], b[2] - a[2]], t), tangent: unit([b[0] - a[0], b[1] - a[1], b[2] - a[2]]) };
}

/** Reverses the low 16 bits: sorting indices by it spreads any prefix evenly over the whole. */
function bitReverse16(i: number): number {
  let r = 0;
  for (let b = 0; b < 16; b++) r |= ((i >> b) & 1) << (15 - b);
  return r;
}

const cache = new Map<string, SprayPrototype>();

/**
 * Grows one spray prototype. The same species, variant and count always grow
 * the same spray; prototypes are cached.
 *
 * :param species: The species, which sets the leaf arrangement and the spray's habit.
 * :param variant: Which of the species' sprays; each is a different branchlet.
 * :param perLeaf: Leaves in the spray, 1 to SPRAY_MAX.
 * :param leafSize: The leaves' half-length in spray units (`realLeafSize`); by default
 *   `sprayLeafSize`, the size at which the count fills the spray.
 */
export function growSpray(species: SpeciesName, variant: number, perLeaf: number, leafSize?: number): SprayPrototype {
  const n = Math.min(SPRAY_MAX, Math.max(1, Math.round(perLeaf)));
  const key = `${species}|${variant}|${n}|${leafSize ?? ""}`;
  const hit = cache.get(key);
  if (hit) return hit;
  const habit = SPRAY_HABITS[species];
  const rng = mulberry32(seedFromKey(`spray:${species}:${variant}`));
  const sym = () => rng() * 2 - 1;
  const UP: V3 = [0, 0, 1];

  // The main twig: from the stalk past the passage leaf's tip, wandering a little and sagging.
  const STEPS = 6, REACH = 2.15;
  const axisPts: V3[] = [[0, -1, 0]];
  let dir: V3 = [0, 1, 0];
  for (let k = 1; k <= STEPS; k++) {
    dir = unit([dir[0] + sym() * 0.1, dir[1], dir[2] + sym() * 0.06 * (1 - habit.flat) - (habit.droop * 2) / STEPS]);
    axisPts.push(add(axisPts[k - 1]!, dir, REACH / STEPS));
  }
  const axis = path(axisPts, 0.022, 0.006);

  // Side shoots, alternating (or paired) along the twig, longest about the middle so the spray is a leaf-shaped fan.
  const paired = habit.arrangement !== "alternate";
  const wanted = Math.min(14, Math.max(2, Math.round(Math.sqrt(n) * 0.75)));
  const shoots: Path[] = [];
  const stations = n < 4 ? 0 : paired ? Math.ceil(wanted / 2) : wanted;
  for (let j = 0; j < stations; j++) {
    const t = 0.1 + (0.8 * (j + 0.5 + sym() * 0.25)) / stations;
    const { at, tangent } = along(axis, t);
    const across = squareTo(tangent, [1, 0, 0]);
    const lift = unit(cross(across, tangent));
    for (const side of paired ? [1, -1] : [j % 2 ? 1 : -1]) {
      const angle = habit.shootAngle * (0.85 + rng() * 0.3);
      const out = (1 - habit.flat) * sym() * 0.9;
      let d = unit(add(add([tangent[0] * Math.cos(angle), tangent[1] * Math.cos(angle), tangent[2] * Math.cos(angle)], across, side * Math.sin(angle)), lift, out));
      const length = 0.95 * Math.sin(Math.PI * (0.12 + 0.8 * t)) ** 0.7 * (0.75 + rng() * 0.4);
      const pts: V3[] = [at];
      const SEG = 3;
      for (let k = 1; k <= SEG; k++) {
        // A shoot curves forward along the twig as it grows, and sags with it.
        d = unit([d[0] + tangent[0] * 0.12, d[1] + tangent[1] * 0.12, d[2] + tangent[2] * 0.12 - habit.droop / SEG]);
        pts.push(add(pts[k - 1]!, d, length / SEG));
      }
      shoots.push(path(pts, 0.011, 0.004));
    }
  }
  const paths = [axis, ...shoots];

  // Leaves: a terminal leaf on every tip the count allows, the rest at nodes shared out by length.
  const size = leafSize ?? sprayLeafSize(species, n);
  type Leaf = { stalk: V3; dir: V3; normal: V3; size: number; shade: number };
  const leaves: Leaf[] = [];
  const blade = (stalk: V3, tangent: V3, side: number, terminal: boolean, inward: number) => {
    const across = squareTo(tangent, [1, 0, 0]);
    const lift = unit(cross(across, tangent));
    // Round the twig: a flat species keeps its leaves either side, the others turn them about it.
    const turn = (1 - habit.flat) * sym() * 1.4;
    const sideways = unit(add([across[0] * Math.cos(turn), across[1] * Math.cos(turn), across[2] * Math.cos(turn)], lift, Math.sin(turn)));
    const div = terminal ? sym() * 0.25 : habit.divergence * (0.8 + rng() * 0.4);
    const d = unit(add(
      add([tangent[0] * Math.cos(div), tangent[1] * Math.cos(div), tangent[2] * Math.cos(div)], sideways, side * Math.sin(div)),
      UP, sym() * 0.2 - habit.droop * 0.35));
    // The face turns to the sky as far as the blade allows, then rolls a little, so the canopy catches light unevenly.
    const up = squareTo(d, UP);
    const roll = sym() * (0.35 + 0.5 * (1 - habit.flat));
    const x0 = unit(cross(d, up));
    const normal = unit(add([up[0] * Math.cos(roll), up[1] * Math.cos(roll), up[2] * Math.cos(roll)], x0, Math.sin(roll)));
    leaves.push({ stalk, dir: d, normal, size: size * (terminal ? 1.08 : 0.8 + rng() * 0.38), shade: Math.round(255 * Math.min(1, Math.max(0, 0.35 + 0.65 * inward + sym() * 0.12))) });
  };
  const tips = Math.min(n, paths.length);
  for (let p = 0; p < tips; p++) {
    const { at, tangent } = along(paths[p]!, 1);
    blade(at, tangent, 1, true, 1);
  }
  const perNode = paired ? 2 : 1;
  const rest = n - tips;
  const total = paths.reduce((s, p) => s + p.total, 0);
  let placed = 0, walked = 0;
  paths.forEach((p, pi) => {
    walked += p.total;
    // Whole nodes by running length, so the counts sum to exactly `rest`.
    const upTo = pi === paths.length - 1 ? rest : Math.round((rest * walked) / total);
    const mine = upTo - placed;
    placed = upTo;
    const nodes = Math.ceil(mine / perNode);
    // The main twig is bare for its first tenth: the stalk the spray hangs by.
    const from = pi === 0 ? 0.1 : 0.06;
    for (let k = 0, hung = 0; k < nodes; k++) {
      const s = from + ((1 - from - 0.04) * (k + 0.5 + sym() * 0.2)) / nodes;
      const { at, tangent } = along(p, s);
      for (let h = 0; h < perNode && hung < mine; h++, hung++) blade(at, tangent, perNode === 2 ? (h ? -1 : 1) : (k % 2 ? 1 : -1), false, s);
    }
  });

  // Rank order: the main twig's terminal leaf first, then the rest spread evenly, so any prefix is a thinner whole.
  const order = leaves.map((_, i) => i).sort((a, b) => bitReverse16(a) - bitReverse16(b));
  const pos = new Float32Array(n * 3), quat = new Float32Array(n * 4), scale = new Float32Array(n * 3), shade = new Uint8Array(n);
  let radius = 0;
  order.forEach((li, r) => {
    const l = leaves[li]!;
    const c = add(l.stalk, l.dir, l.size);
    pos.set(c, r * 3);
    quat.set(quatFromBasis(unit(cross(l.dir, l.normal)), l.dir, l.normal), r * 4);
    scale.set([l.size * LEAF_ASPECT, l.size, l.size * 0.12], r * 3);
    shade[r] = l.shade;
    radius = Math.max(radius, Math.hypot(c[0], c[1], c[2]) + l.size);
  });

  const segs: number[] = [];
  for (const p of paths) {
    for (let k = 1; k < p.pts.length; k++) {
      const ra = p.r0 + ((p.r1 - p.r0) * p.len[k - 1]!) / p.total, rb = p.r0 + ((p.r1 - p.r0) * p.len[k]!) / p.total;
      segs.push(...p.pts[k - 1]!, ra, ...p.pts[k]!, rb);
      radius = Math.max(radius, Math.hypot(...p.pts[k]!));
    }
  }
  const proto: SprayPrototype = { species, variant, count: n, pos, quat, scale, shade, twigs: new Float32Array(segs), twigCount: segs.length / 8, radius };
  cache.set(key, proto);
  return proto;
}

/**
 * Which of a species' `variants` sprays a passage leaf wears: fixed by the
 * leaf's index, so a forest grown twice wears the same sprays.
 *
 * :param leaf: The passage leaf's index in `forest.leaves`.
 * :param variants: How many variants the species has.
 */
export function sprayVariant(leaf: number, variants: number): number {
  let h = Math.imul(leaf ^ 0x9e3779b9, 0x85ebca6b);
  h ^= h >>> 13;
  h = Math.imul(h, 0xc2b2ae35);
  h ^= h >>> 16;
  return (h >>> 0) % Math.max(1, variants);
}

/** The least height a spray's lowest leaf keeps above the ground, metres: a willow's whips stop short of the grass. */
export const SPRAY_CLEARANCE = 0.5;

/**
 * How far to raise a spray so its lowest leaf and twig clear the ground. Most
 * sprays need none; a hanging spray on a low limb is lifted whole, by no more
 * than it needs, so it keeps its shape.
 *
 * :param proto: The spray's prototype.
 * :param y: The passage leaf's height (its `pos` y).
 * :param quat: The passage leaf's quaternion, as an array and the offset of its x.
 * :param at: Offset of the quaternion's x in `quat`.
 * :param scale: The spray's uniform scale: the leaf's half-length times any reach.
 * :param clearance: The height to keep, metres.
 */
export function sprayLift(proto: SprayPrototype, y: number, quat: ArrayLike<number>, at: number, scale: number, clearance = SPRAY_CLEARANCE): number {
  const qx = quat[at]!, qy = quat[at + 1]!, qz = quat[at + 2]!, qw = quat[at + 3]!;
  // The rotation's y row: a point's height after the turn.
  const rx = 2 * (qx * qy + qw * qz), ry = 1 - 2 * (qx * qx + qz * qz), rz = 2 * (qy * qz - qw * qx);
  // Nothing in the spray is lower than its bounding sphere.
  if (y - proto.radius * scale >= clearance) return 0;
  let low = Infinity;
  for (let i = 0; i < proto.count; i++) {
    low = Math.min(low, rx * proto.pos[i * 3]! + ry * proto.pos[i * 3 + 1]! + rz * proto.pos[i * 3 + 2]! - proto.scale[i * 3 + 1]!);
  }
  for (let k = 0; k < proto.twigCount * 2; k++) {
    low = Math.min(low, rx * proto.twigs[k * 4]! + ry * proto.twigs[k * 4 + 1]! + rz * proto.twigs[k * 4 + 2]!);
  }
  return Math.max(0, clearance - (y + low * scale));
}

/** The passage leaves a spray hangs from: `forest.leaves`, or any arrays laid out the same way. */
export type PassageLeaves = { pos: ArrayLike<number>; quat: ArrayLike<number>; scale: ArrayLike<number>; tint: ArrayLike<number> };

export type FlatSprays = {
  /** Leaves written: the passage leaves kept, times the spray's count. */
  count: number;
  /** Leaves a spray: the count of every prototype given. */
  perLeaf: number;
  /** Passage leaves kept. A prefix of `sprays * k` leaves gives every spray its first k. */
  sprays: number;
  pos: Float32Array;
  quat: Float32Array;
  scale: Float32Array;
  /** The passage leaf's own tint, so a spray takes its place in the season's palette. */
  tint: Uint8Array;
  shade: Uint8Array;
  /** Each leaf's passage leaf: its index in the arrays given. */
  parent: Uint32Array;
  /** World twig segments, 8 a segment, as SprayPrototype.twigs. */
  twigs: Float32Array;
  twigCount: number;
};

/**
 * Writes sprays out as plain world-space leaves, in the passage leaves' own
 * layout, for a renderer that cannot instance an instance. One grove at a time:
 * the result is `perLeaf` times the size of its input.
 *
 * Leaves are rank-major: every spray's first leaf, then every spray's second,
 * so the first `sprays * k` leaves are the grove at k leaves a spray.
 *
 * :param leaves: The passage leaves.
 * :param start: The first passage leaf to dress.
 * :param count: How many, from `start`.
 * :param prototypes: The species' variants, all grown with one count; a leaf wears `sprayVariant` of them.
 * :param keep: Leaves it rejects grow no spray (a season's leaf fall, a region).
 * :param reach: Scales every spray about its passage leaf's centre. At 1 a spray fills the
 *   blade's own place; above it the sprays of neighbouring passages close over the gaps between them.
 * :param clearance: The height every spray keeps above the ground (sprayLift); null lets them fall where they hang.
 */
export function flattenSprays(
  leaves: PassageLeaves, start: number, count: number, prototypes: SprayPrototype[],
  keep?: (leaf: number) => boolean, reach = 1, clearance: number | null = SPRAY_CLEARANCE,
): FlatSprays {
  const perLeaf = prototypes[0]?.count ?? 0;
  if (prototypes.some((p) => p.count !== perLeaf)) throw new Error("flattenSprays: every prototype must carry the same count");
  const kept: number[] = [];
  for (let i = start; i < start + count; i++) if (!keep || keep(i)) kept.push(i);
  const m = kept.length, total = m * perLeaf;
  const pos = new Float32Array(total * 3), quat = new Float32Array(total * 4), scale = new Float32Array(total * 3);
  const tint = new Uint8Array(total), shade = new Uint8Array(total), parent = new Uint32Array(total);
  const twigTotal = kept.reduce((s, i) => s + prototypes[sprayVariant(i, prototypes.length)]!.twigCount, 0);
  const twigs = new Float32Array(twigTotal * 8);
  let tw = 0;
  kept.forEach((i, slot) => {
    const proto = prototypes[sprayVariant(i, prototypes.length)]!;
    const qx = leaves.quat[i * 4]!, qy = leaves.quat[i * 4 + 1]!, qz = leaves.quat[i * 4 + 2]!, qw = leaves.quat[i * 4 + 3]!;
    const s = leaves.scale[i * 3 + 1]! * reach;
    const px = leaves.pos[i * 3]!, pz = leaves.pos[i * 3 + 2]!;
    const py = leaves.pos[i * 3 + 1]! + (clearance === null ? 0 : sprayLift(proto, leaves.pos[i * 3 + 1]!, leaves.quat, i * 4, s, clearance));
    // v' = v + 2 q x (q x v + w v): the passage leaf's rotation.
    const turn = (x: number, y: number, z: number): V3 => {
      const cx = qy * z - qz * y + qw * x, cy = qz * x - qx * z + qw * y, cz = qx * y - qy * x + qw * z;
      return [x + 2 * (qy * cz - qz * cy), y + 2 * (qz * cx - qx * cz), z + 2 * (qx * cy - qy * cx)];
    };
    for (let r = 0; r < perLeaf; r++) {
      const o = r * m + slot;
      const [x, y, z] = turn(proto.pos[r * 3]! * s, proto.pos[r * 3 + 1]! * s, proto.pos[r * 3 + 2]! * s);
      pos[o * 3] = px + x; pos[o * 3 + 1] = py + y; pos[o * 3 + 2] = pz + z;
      const ax = proto.quat[r * 4]!, ay = proto.quat[r * 4 + 1]!, az = proto.quat[r * 4 + 2]!, aw = proto.quat[r * 4 + 3]!;
      quat[o * 4] = qw * ax + qx * aw + qy * az - qz * ay;
      quat[o * 4 + 1] = qw * ay - qx * az + qy * aw + qz * ax;
      quat[o * 4 + 2] = qw * az + qx * ay - qy * ax + qz * aw;
      quat[o * 4 + 3] = qw * aw - qx * ax - qy * ay - qz * az;
      scale[o * 3] = proto.scale[r * 3]! * s; scale[o * 3 + 1] = proto.scale[r * 3 + 1]! * s; scale[o * 3 + 2] = proto.scale[r * 3 + 2]! * s;
      tint[o] = leaves.tint[i]!;
      shade[o] = proto.shade[r]!;
      parent[o] = i;
    }
    for (let k = 0; k < proto.twigCount; k++, tw++) {
      for (const end of [0, 4]) {
        const [x, y, z] = turn(proto.twigs[k * 8 + end]! * s, proto.twigs[k * 8 + end + 1]! * s, proto.twigs[k * 8 + end + 2]! * s);
        twigs[tw * 8 + end] = px + x; twigs[tw * 8 + end + 1] = py + y; twigs[tw * 8 + end + 2] = pz + z;
        twigs[tw * 8 + end + 3] = proto.twigs[k * 8 + end + 3]! * s;
      }
    }
  });
  return { count: total, perLeaf, sprays: m, pos, quat, scale, tint, shade, parent, twigs, twigCount: twigTotal };
}

/**
 * Sweeps twig segments into thin tapered tubes: one open prism a segment, with
 * a seam vertex so bark can wrap it. Three sides is enough at a twig's width.
 *
 * :param twigs: Segments, 8 a segment (SprayPrototype.twigs or FlatSprays.twigs).
 * :param sides: Faces round each tube.
 * :param tile: Metres of twig one repeat of the bark runs along.
 */
export function sprayTwigMesh(twigs: ArrayLike<number>, sides = 3, tile = 0.5): { pos: Float32Array; normal: Float32Array; uv: Float32Array; index: Uint32Array } {
  const n = Math.floor(twigs.length / 8), ring = sides + 1;
  const pos = new Float32Array(n * ring * 2 * 3), normal = new Float32Array(n * ring * 2 * 3), uv = new Float32Array(n * ring * 2 * 2);
  const index = new Uint32Array(n * sides * 6);
  for (let k = 0; k < n; k++) {
    const a: V3 = [twigs[k * 8]!, twigs[k * 8 + 1]!, twigs[k * 8 + 2]!], b: V3 = [twigs[k * 8 + 4]!, twigs[k * 8 + 5]!, twigs[k * 8 + 6]!];
    const length = Math.hypot(b[0] - a[0], b[1] - a[1], b[2] - a[2]);
    const t = unit([b[0] - a[0], b[1] - a[1], b[2] - a[2]]);
    const u = squareTo(t, [0, 0, 1]), w = cross(t, u);
    [a, b].forEach((p, e) => {
      const r = twigs[k * 8 + e * 4 + 3]!;
      for (let j = 0; j < ring; j++) {
        const ang = (2 * Math.PI * j) / sides, c = Math.cos(ang), s = Math.sin(ang);
        const d: V3 = [u[0] * c + w[0] * s, u[1] * c + w[1] * s, u[2] * c + w[2] * s];
        const v = (k * 2 + e) * ring + j;
        pos.set(add(p, d, r), v * 3);
        normal.set(d, v * 3);
        uv.set([j / sides, (e * length) / tile], v * 2);
      }
    });
    for (let j = 0; j < sides; j++) {
      const p = k * 2 * ring + j, q = p + ring;
      index.set([p, p + 1, q, p + 1, q + 1, q], (k * sides + j) * 6);
    }
  }
  return { pos, normal, uv, index };
}
