import { ROSE_R } from "./compassRoseArt";
import type { Forest, RoadLine } from "./forest";

export type FlatMesh = { pos: number[]; uv: number[]; index: number[] };

// World metres per brick-texture repeat. UVs are planar (x, z) / tile, so the
// herringbone runs unbroken across every join, curve and plaza.
const BRICK_TILE = 2.4;

function vertex(out: FlatMesh, x: number, y: number, z: number) {
  out.pos.push(x, y, z);
  out.uv.push(x / BRICK_TILE, z / BRICK_TILE);
}

/**
 * A flat strip of `width` along a centreline at height `y`. Each point's edge
 * vertices sit on the bisector of its neighbouring segments, so consecutive
 * pieces share vertices instead of overlapping or leaving wedges.
 */
export function ribbon(line: RoadLine, width: number, y: number, out: FlatMesh) {
  const { pts, closed } = line;
  const n = pts.length;
  if (n < 2) return;
  const first = out.pos.length / 3;
  for (let i = 0; i < n; i++) {
    const prev = pts[closed ? (i - 1 + n) % n : Math.max(0, i - 1)]!;
    const next = pts[closed ? (i + 1) % n : Math.min(n - 1, i + 1)]!;
    let tx = next[0] - prev[0], tz = next[1] - prev[1];
    const tl = Math.hypot(tx, tz) || 1;
    tx /= tl;
    tz /= tl;
    const [x, z] = pts[i]!;
    const h = width / 2;
    vertex(out, x - tz * h, y, z + tx * h);
    vertex(out, x + tz * h, y, z - tx * h);
  }
  const quads = closed ? n : n - 1;
  for (let i = 0; i < quads; i++) {
    const a = first + i * 2, b = a + 1;
    const c = first + ((i + 1) % n) * 2, d = c + 1;
    out.index.push(a, c, b, b, c, d);
  }
}

/** Road widths, m: the cart is 1.2 m wide and the tour keeps near the centreline. */
export const RING_W = 3.4;
export const SPOKE_W = 2.8;
export const SPUR_W = 2.4;
/** The curb radius where a spoke meets a ring, m. */
export const FILLET_R = 2;

/**
 * Paving heights, m, lowest first so each join is covered by the next layer:
 * spokes and spurs, the ring and its fillets, plazas, and the compass rose
 * inlaid in the hub plaza.
 */
export const SPOKE_Y = 0.035;
export const RING_Y = 0.045;
export const PLAZA_Y = 0.055;
export const ROSE_Y = 0.062;

/** Distance from (x, z) to a road's centreline. */
function lineDistance(x: number, z: number, line: RoadLine): number {
  const { pts, closed } = line;
  let best = Infinity;
  const n = pts.length;
  for (let i = 0; i < (closed ? n : n - 1); i++) {
    const [ax, az] = pts[i]!, [bx, bz] = pts[(i + 1) % n]!;
    const dx = bx - ax, dz = bz - az;
    const len2 = dx * dx + dz * dz;
    const t = len2 > 0 ? Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / len2)) : 0;
    best = Math.min(best, Math.hypot(x - ax - t * dx, z - az - t * dz));
  }
  return best;
}

/**
 * The top of whatever is under (x, z): the paving's height, or 0 on the forest floor.
 * The cart rides on it, so its wheels sit on the bricks instead of in them.
 */
export function surfaceY(forest: Pick<Forest, "roadLines" | "plazas" | "junctions" | "spurEnds">, x: number, z: number): number {
  if (Math.hypot(x, z) < ROSE_R) return ROSE_Y;
  if (forest.plazas.some((p) => Math.hypot(x - p.x, z - p.z) < p.r)) return PLAZA_Y;
  if (forest.spurEnds.some((e) => onSpurEnd(x, z, e))) return PLAZA_Y;
  let y = 0;
  for (const line of forest.roadLines) {
    const w = line.kind === "ring" ? RING_W : line.kind === "spoke" ? SPOKE_W : SPUR_W;
    if (lineDistance(x, z, line) < w / 2) y = Math.max(y, line.kind === "ring" ? RING_Y : SPOKE_Y);
  }
  if (y < RING_Y && forest.junctions.some((j: Junction) => onFillet(x, z, j))) y = RING_Y;
  return y;
}

/**
 * Where a spoke crosses a ring: the crossing point, the spoke's bearing `a`
 * and the ring's radius. `through` when the spoke runs on past the ring;
 * at the outer ring it ends there, a T. A spur leaving a ring square is one
 * too: `side` says which way it goes (1 out from the hub, -1 in), `width`
 * is its own, narrower than a spoke's, and `radius` its corners' curbs.
 */
export type Junction = { x: number; z: number; a: number; ring: number; through: boolean; side?: 1 | -1; width?: number; radius?: number };

/** Half the width of the road that crosses a junction's ring. */
const legHalf = (j: Junction) => (j.width ?? SPOKE_W) / 2;

/**
 * A point given in a junction's frame: `u` out from the ring's centreline
 * along the spoke, `v` along the ring from the spoke's centreline. Placed on
 * the ring's curve, so the ring's edges (u = +-RING_W / 2) are its circles
 * and the spoke's edges (v = +-SPOKE_W / 2) are straight to the centimetre.
 */
function junctionPoint(j: Junction, u: number, v: number): [number, number] {
  const r = j.ring + u;
  const t = j.a + v / r;
  return [r * Math.cos(t), r * Math.sin(t)];
}

/** The corners a junction's curbs round: four at a crossing, the two inside ones at a T, a spur's two on its side. */
function corners(j: Junction): [number, number][] {
  if (j.side) return [[j.side, -1], [j.side, 1]];
  const out: [number, number][] = [[-1, -1], [-1, 1]];
  if (j.through) out.push([1, -1], [1, 1]);
  return out;
}

/** How far a corner's paving reaches under the roads it joins, m. */
const PAVE_LAP = 0.1;

/**
 * Pave the curbs of a junction: each corner between ring and spoke rounded
 * by a quarter circle of FILLET_R, so the tour cart's rounded turns stay on
 * the brick and the roads read as one road bending.
 */
export function fillets(j: Junction, y: number, out: FlatMesh, steps = 8) {
  const hr = RING_W / 2, hs = legHalf(j), f = j.radius ?? FILLET_R;
  for (const [su, sv] of corners(j)) {
    // Fan from the corner over the arc, centred (hr + f, hs + f) out in this quadrant. The corner
    // sits PAVE_LAP into both roads, so the fan's straight sides lie on their paving, not along its
    // edges, where a hairline of ground would show between the meshes.
    const pts: [number, number][] = [junctionPoint(j, su * (hr - PAVE_LAP), sv * (hs - PAVE_LAP))];
    for (let k = 0; k <= steps; k++) {
      const q = (Math.PI / 2) * (k / steps);
      pts.push(junctionPoint(j, su * (hr + f - f * Math.cos(q)), sv * (hs + f - f * Math.sin(q))));
    }
    const first = out.pos.length / 3;
    for (const [x, z] of pts) vertex(out, x, y, z);
    for (let k = 1; k < pts.length - 1; k++) {
      const [x0, z0] = pts[0]!, [x1, z1] = pts[k]!, [x2, z2] = pts[k + 1]!;
      // Wind each triangle face up, as disc() does.
      const up = (z1 - z0) * (x2 - x0) - (x1 - x0) * (z2 - z0) > 0;
      out.index.push(first, first + (up ? k : k + 1), first + (up ? k + 1 : k));
    }
  }
}

/** Whether (x, z) is on one of a junction's curb fillets. */
export function onFillet(x: number, z: number, j: Junction): boolean {
  const hr = RING_W / 2, hs = legHalf(j), f = j.radius ?? FILLET_R;
  const r = Math.hypot(x, z);
  const u = r - j.ring;
  const v = Math.atan2(Math.sin(Math.atan2(z, x) - j.a), Math.cos(Math.atan2(z, x) - j.a)) * r;
  if (j.side ? u * j.side < 0 : !j.through && u > 0) return false;
  const au = Math.abs(u), av = Math.abs(v);
  if (au < hr || av < hs || au > hr + f || av > hs + f) return false;
  return Math.hypot(au - (hr + f), av - (hs + f)) >= f;
}

/**
 * Where a road meets a plaza's rim: the plaza's centre and radius, the bearing
 * from the centre along the road, the road's width, and for a ring road its
 * radius about the hub (a spur or a spoke runs straight).
 */
export type SpurEnd = { x: number; z: number; r: number; a: number; width: number; ring?: number };
/** The curb radius where a spur meets a ring, or a road meets a plaza, m. */
export const SPUR_FILLET_R = 3;

type XZ = [number, number];
/** Where the circles about the hub of radius r0 and about p of radius r1 cross, the one ahead of p along d. */
function hubCross(p: XZ, r1: number, r0: number, d: XZ): XZ {
  const D = Math.hypot(p[0], p[1]), a0 = (r0 * r0 - r1 * r1 + D * D) / (2 * D), h = Math.sqrt(Math.max(r0 * r0 - a0 * a0, 0));
  const bx = (p[0] * a0) / D, bz = (p[1] * a0) / D, px = -p[1] / D, pz = p[0] / D;
  const sgn = (px * d[0] + pz * d[1]) >= 0 ? 1 : -1;
  return [bx + sgn * h * px, bz + sgn * h * pz];
}

/**
 * One corner where a road meets a plaza, on side s (-1 or 1, across the road
 * to its left), in world x, z: the curve's centre, where it leaves the road's
 * edge and where it meets the plaza's rim, the edge's own meeting with the
 * rim, and how to tell the road's edge from the forest floor beside it. A
 * ring road's edge is a circle about the hub, so its curve meets it exactly.
 */
function spurEndCorner(e: SpurEnd, s: number) {
  const hs = e.width / 2, f = SPUR_FILLET_R, P: XZ = [e.x, e.z];
  const d: XZ = [Math.cos(e.a), Math.sin(e.a)], n: XZ = [-d[1] * s, d[0] * s];
  let centre: XZ, edge: XZ, foot: XZ, outside: (x: number, z: number) => boolean;
  if (e.ring) {
    // Out from the ring (o 1) or in toward the hub (o -1) on this side.
    const o = n[0] * e.x + n[1] * e.z > 0 ? 1 : -1, re = e.ring + o * hs, rc = re + o * f;
    centre = hubCross(P, e.r + f, rc, d);
    const l = Math.hypot(centre[0], centre[1]);
    edge = [(centre[0] * re) / l, (centre[1] * re) / l];
    foot = hubCross(P, e.r, re, d);
    outside = (x, z) => o * (Math.hypot(x, z) - re) >= 0;
  } else {
    const cu = Math.sqrt((e.r + f) ** 2 - (hs + f) ** 2), fu = Math.sqrt(e.r * e.r - hs * hs);
    centre = [e.x + d[0] * cu + n[0] * (hs + f), e.z + d[1] * cu + n[1] * (hs + f)];
    edge = [e.x + d[0] * cu + n[0] * hs, e.z + d[1] * cu + n[1] * hs];
    foot = [e.x + d[0] * fu + n[0] * hs, e.z + d[1] * fu + n[1] * hs];
    outside = (x, z) => (x - e.x) * n[0] + (z - e.z) * n[1] >= hs;
  }
  const k = e.r / (e.r + f);
  const rim: XZ = [e.x + (centre[0] - e.x) * k, e.z + (centre[1] - e.z) * k];
  return { centre, edge, rim, foot, inward: [-n[0] - d[0], -n[1] - d[1]] as XZ, outside };
}

/** The points along a road end corner's curve, from the road's edge to the plaza's rim, at radius `at` about its centre. */
function spurEndArc(e: SpurEnd, s: number, at: number, steps: number): XZ[] {
  const q = spurEndCorner(e, s), [cx, cz] = q.centre;
  const t0 = Math.atan2(q.edge[1] - cz, q.edge[0] - cx);
  const t1 = Math.atan2(q.rim[1] - cz, q.rim[0] - cx);
  const dt = Math.atan2(Math.sin(t1 - t0), Math.cos(t1 - t0));
  return Array.from({ length: steps + 1 }, (_, k) => {
    const t = t0 + (dt * k) / steps;
    return [cx + Math.cos(t) * at, cz + Math.sin(t) * at];
  });
}

/** Pave the corners where a spur meets its plaza, each rounded by SPUR_FILLET_R, as a junction's are. */
export function spurEndFillets(e: SpurEnd, y: number, out: FlatMesh, steps = 10) {
  for (const s of [-1, 1]) {
    // Fan from where the spur's edge meets the rim, over the curve: from PAVE_LAP into the spur and
    // the plaza, as fillets() does.
    const q = spurEndCorner(e, s), l = Math.hypot(...q.inward);
    const pts = [[q.foot[0] + (q.inward[0] / l) * PAVE_LAP * Math.SQRT2, q.foot[1] + (q.inward[1] / l) * PAVE_LAP * Math.SQRT2] as XZ, ...spurEndArc(e, s, SPUR_FILLET_R, steps)];
    const first = out.pos.length / 3;
    for (const [x, z] of pts) vertex(out, x, y, z);
    for (let k = 1; k < pts.length - 1; k++) {
      const [x0, z0] = pts[0]!, [x1, z1] = pts[k]!, [x2, z2] = pts[k + 1]!;
      const up = (z1 - z0) * (x2 - x0) - (x1 - x0) * (z2 - z0) > 0;
      out.index.push(first, first + (up ? k : k + 1), first + (up ? k + 1 : k));
    }
  }
}

/** Whether (x, z) is on one of a road end's rounded corners: off the road, the plaza and the curve's disc, between its ends. */
export function onSpurEnd(x: number, z: number, e: SpurEnd): boolean {
  if (Math.hypot(x - e.x, z - e.z) < e.r || Math.hypot(x - e.x, z - e.z) > e.r + 2 * SPUR_FILLET_R + e.width) return false;
  for (const s of [-1, 1]) {
    const q = spurEndCorner(e, s), [cx, cz] = q.centre;
    if (!q.outside(x, z) || Math.hypot(x - cx, z - cz) < SPUR_FILLET_R) continue;
    // Within the angle the curve turns through, seen from its centre.
    const t0 = Math.atan2(q.edge[1] - cz, q.edge[0] - cx), dt = Math.atan2(Math.sin(Math.atan2(q.rim[1] - cz, q.rim[0] - cx) - t0), Math.cos(Math.atan2(q.rim[1] - cz, q.rim[0] - cx) - t0));
    const tp = Math.atan2(Math.sin(Math.atan2(z - cz, x - cx) - t0), Math.cos(Math.atan2(z - cz, x - cx) - t0));
    if (dt >= 0 ? tp >= 0 && tp <= dt : tp <= 0 && tp >= dt) return true;
  }
  return false;
}

/** A paved disc: the hub, a stop, an exhibit's plaza. */
export function disc(x: number, z: number, r: number, y: number, out: FlatMesh, segments = 28) {
  const centre = out.pos.length / 3;
  vertex(out, x, y, z);
  for (let s = 0; s <= segments; s++) {
    const a = (2 * Math.PI * s) / segments;
    vertex(out, x + Math.cos(a) * r, y, z + Math.sin(a) * r);
  }
  for (let s = 0; s < segments; s++) out.index.push(centre, centre + 2 + s, centre + 1 + s);
}

/** A mesh with its own normals: the curbs, whose sides face out and in. */
export type SolidMesh = FlatMesh & { normal: number[] };

/** The curbs' pale granite, light enough to stand out from brick and forest floor in any light. */
export const CURB_COLOR = "#b9b2a6";
/** The same granite in winter, a little darker and grayer, so it does not glare against the snow. */
export const CURB_WINTER = "#9f9a90";
/** Curb stone width and the height of its top, m: above every paving layer, so it reads as an edge. */
export const CURB_W = 0.22;
export const CURB_Y = 0.08;
/** How far each sloped side reaches out from the top, m. */
const CURB_BEVEL = 0.07;
/** Longest curb piece, m: short enough that a gap at an opening ends within a few centimetres of it. */
const CURB_STEP = 0.4;

/**
 * An edge to curb: inner points on the paving's edge, outer ones CURB_W beyond, from start to end,
 * and how much higher than CURB_Y its top is, so curbs that meet at a join do not flicker.
 */
type Edge = { inner: [number, number][]; outer: [number, number][]; lift: number };

/** n points from a toward b, evenly spaced, a included and b left for the next piece. */
function steps(a: [number, number], b: [number, number], n: number): [number, number][] {
  return Array.from({ length: n }, (_, k) => [a[0] + (b[0] - a[0]) * (k / n), a[1] + (b[1] - a[1]) * (k / n)]);
}

/** Both edges of a road, offset along the same bisectors ribbon() paves with. */
function lineEdges(line: RoadLine, width: number): Edge[] {
  const { pts, closed } = line, n = pts.length;
  if (n < 2) return [];
  const at = (i: number, off: number): [number, number] => {
    const prev = pts[closed ? (i - 1 + n) % n : Math.max(0, i - 1)]!;
    const next = pts[closed ? (i + 1) % n : Math.min(n - 1, i + 1)]!;
    let tx = next[0] - prev[0], tz = next[1] - prev[1];
    const tl = Math.hypot(tx, tz) || 1;
    tx /= tl;
    tz /= tl;
    return [pts[i]![0] - tz * off, pts[i]![1] + tx * off];
  };
  const out: Edge[] = [];
  for (const side of [1, -1]) {
    const e: Edge = { inner: [], outer: [], lift: 0 };
    const last = closed ? n : n - 1;
    for (let i = 0; i < last; i++) {
      const j = (i + 1) % n;
      const [ia, ib, oa, ob] = [at(i, side * width / 2), at(j, side * width / 2), at(i, side * (width / 2 + CURB_W)), at(j, side * (width / 2 + CURB_W))];
      // As many pieces inside as out, at most CURB_STEP long on the longer side.
      const k = Math.max(1, Math.ceil(Math.max(Math.hypot(ib[0] - ia[0], ib[1] - ia[1]), Math.hypot(ob[0] - oa[0], ob[1] - oa[1])) / CURB_STEP));
      e.inner.push(...steps(ia, ib, k));
      e.outer.push(...steps(oa, ob, k));
    }
    e.inner.push(at(closed ? 0 : n - 1, side * width / 2));
    e.outer.push(at(closed ? 0 : n - 1, side * (width / 2 + CURB_W)));
    out.push(e);
  }
  return out;
}

/** The rounded edges of a junction's fillets, curbed on the forest side, toward each arc's centre. */
function filletEdges(j: Junction, steps = 16): Edge[] {
  const hr = RING_W / 2, hs = legHalf(j), f = j.radius ?? FILLET_R;
  return corners(j).map(([su, sv]) => {
    const e: Edge = { inner: [], outer: [], lift: 0.003 };
    for (let k = 0; k <= steps; k++) {
      const q = (Math.PI / 2) * (k / steps), c = Math.cos(q), s = Math.sin(q);
      e.inner.push(junctionPoint(j, su * (hr + f - f * c), sv * (hs + f - f * s)));
      e.outer.push(junctionPoint(j, su * (hr + f - (f - CURB_W) * c), sv * (hs + f - (f - CURB_W) * s)));
    }
    return e;
  });
}

/** A plaza's rim. */
function circleEdge(x: number, z: number, r: number): Edge {
  const n = Math.max(24, Math.ceil((2 * Math.PI * r) / CURB_STEP));
  const e: Edge = { inner: [], outer: [], lift: 0.006 };
  for (let k = 0; k <= n; k++) {
    const a = (2 * Math.PI * k) / n;
    e.inner.push([x + Math.cos(a) * r, z + Math.sin(a) * r]);
    e.outer.push([x + Math.cos(a) * (r + CURB_W), z + Math.sin(a) * (r + CURB_W)]);
  }
  return e;
}

/**
 * Whether (x, z) is paved, as surfaceY(...) > 0, with the road segments sorted into a grid
 * first: the curbs ask it tens of thousands of times.
 */
function pavedTest(forest: Pick<Forest, "roadLines" | "plazas" | "junctions" | "spurEnds">): (x: number, z: number) => boolean {
  const CELL = 4;
  const grid = new Map<string, { ax: number; az: number; bx: number; bz: number; h: number }[]>();
  for (const line of forest.roadLines) {
    const h = (line.kind === "ring" ? RING_W : line.kind === "spoke" ? SPOKE_W : SPUR_W) / 2;
    const n = line.pts.length;
    for (let i = 0; i < (line.closed ? n : n - 1); i++) {
      const [ax, az] = line.pts[i]!, [bx, bz] = line.pts[(i + 1) % n]!;
      const seg = { ax, az, bx, bz, h };
      for (let cx = Math.floor((Math.min(ax, bx) - h) / CELL); cx <= Math.floor((Math.max(ax, bx) + h) / CELL); cx++) {
        for (let cz = Math.floor((Math.min(az, bz) - h) / CELL); cz <= Math.floor((Math.max(az, bz) + h) / CELL); cz++) {
          const key = `${cx},${cz}`;
          (grid.get(key) ?? grid.set(key, []).get(key)!).push(seg);
        }
      }
    }
  }
  return (x, z) => {
    if (Math.hypot(x, z) < ROSE_R || forest.plazas.some((p) => Math.hypot(x - p.x, z - p.z) < p.r)) return true;
    for (const s of grid.get(`${Math.floor(x / CELL)},${Math.floor(z / CELL)}`) ?? []) {
      const dx = s.bx - s.ax, dz = s.bz - s.az, len2 = dx * dx + dz * dz;
      const t = len2 > 0 ? Math.max(0, Math.min(1, ((x - s.ax) * dx + (z - s.az) * dz) / len2)) : 0;
      if (Math.hypot(x - s.ax - t * dx, z - s.az - t * dz) < s.h) return true;
    }
    return forest.junctions.some((j) => onFillet(x, z, j)) || forest.spurEnds.some((e) => onSpurEnd(x, z, e));
  };
}

/**
 * Pale stone curbs along every edge of the paving that meets the forest floor, so the roads read
 * in any light: on both sides of each road, round each junction's fillets and each plaza's rim.
 * A piece is left out where paving lies just beyond it, so the curbs open where roads join.
 * Each piece has a flat top at CURB_Y and a face down to the ground on either side.
 */
export function curbs(forest: Pick<Forest, "roadLines" | "plazas" | "junctions" | "spurEnds">): SolidMesh {
  const out: SolidMesh = { pos: [], uv: [], index: [], normal: [] };
  const edges: Edge[] = [];
  for (const line of forest.roadLines) {
    edges.push(...lineEdges(line, line.kind === "ring" ? RING_W : line.kind === "spoke" ? SPOKE_W : SPUR_W));
  }
  for (const j of forest.junctions) edges.push(...filletEdges(j));
  // A spur end's curves, curbed on the forest side, toward each curve's centre; they meet road and rim curbs at both ends.
  for (const e of forest.spurEnds) {
    for (const s of [-1, 1]) edges.push({ inner: spurEndArc(e, s, SPUR_FILLET_R, 16), outer: spurEndArc(e, s, SPUR_FILLET_R - CURB_W, 16), lift: 0.003 });
  }
  for (const p of forest.plazas) edges.push(circleEdge(p.x, p.z, p.r));
  const on = pavedTest(forest);
  const paved = (p: [number, number], q: [number, number]) => {
    // A little past the stone's outer edge, away from the paving it curbs.
    const dx = q[0] - p[0], dz = q[1] - p[1], l = Math.hypot(dx, dz) || 1;
    return on(q[0] + (dx / l) * 0.05, q[1] + (dz / l) * 0.05);
  };
  const add = (x: number, y: number, z: number, n: [number, number, number]) => {
    out.pos.push(x, y, z);
    out.uv.push(x, z);
    out.normal.push(...n);
    return out.pos.length / 3 - 1;
  };
  /** Two triangles over a, b, c, d (a-b one side, c-d the other), turned to face n. */
  const quad = (a: number, b: number, c: number, d: number, n: [number, number, number]) => {
    const P = (i: number) => [out.pos[i * 3]!, out.pos[i * 3 + 1]!, out.pos[i * 3 + 2]!];
    const [p0, p1, p2] = [P(a), P(c), P(b)];
    const u = [p1[0]! - p0[0]!, p1[1]! - p0[1]!, p1[2]! - p0[2]!], v = [p2[0]! - p0[0]!, p2[1]! - p0[1]!, p2[2]! - p0[2]!];
    const face = [u[1]! * v[2]! - u[2]! * v[1]!, u[2]! * v[0]! - u[0]! * v[2]!, u[0]! * v[1]! - u[1]! * v[0]!];
    if (face[0]! * n[0] + face[1]! * n[1] + face[2]! * n[2] >= 0) out.index.push(a, c, b, b, c, d);
    else out.index.push(a, b, c, b, d, c);
  };
  const sy = CURB_BEVEL / Math.hypot(CURB_BEVEL, CURB_Y), sx = CURB_Y / Math.hypot(CURB_BEVEL, CURB_Y);
  const g = -0.01, bv = CURB_BEVEL, up: [number, number, number] = [0, 1, 0];
  for (const e of edges) {
    const n = e.inner.length - 1;
    // The four corners, and whether each end meets a corner's curb, which carries on from it.
    type Piece = [[number, number], [number, number], [number, number], [number, number], boolean, boolean];
    const pieces = Array.from({ length: n }, (_, k): Piece | null => {
      let [i0, i1, o0, o1] = [e.inner[k]!, e.inner[k + 1]!, e.outer[k]!, e.outer[k + 1]!];
      // A corner's own curb meets road curbs at both its ends.
      let [join0, join1] = e.lift === 0.003 ? [k === 0, k === n - 1] : [false, false];
      {
        // A curb ends exactly where other paving meets its edge: a corner's curve, a plaza, a road.
        const dx = o0[0] + o1[0] - i0[0] - i1[0], dz = o0[1] + o1[1] - i0[1] - i1[1], dl = Math.hypot(dx, dz) || 1;
        const corner = (p: [number, number]) => on(p[0] + (dx / dl) * 0.01, p[1] + (dz / dl) * 0.01);
        const a = corner(i0), b = corner(i1);
        if (a && b) return null;
        if (a !== b) {
          let lo = 0, hi = 1;
          const at = (t: number): [number, number] => [i0[0] + (i1[0] - i0[0]) * t, i0[1] + (i1[1] - i0[1]) * t];
          for (let it = 0; it < 24; it++) {
            const m = (lo + hi) / 2;
            if (corner(at(m)) === a) lo = m; else hi = m;
          }
          const t = (lo + hi) / 2, lerp = (p: [number, number], q: [number, number]): [number, number] => [p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t];
          if (a) [i0, o0, join0] = [lerp(i0, i1), lerp(o0, o1), true];
          else [i1, o1, join1] = [lerp(i0, i1), lerp(o0, o1), true];
        }
      }
      // Paving just beyond it, or its middle on paving (where a corner's curve leaves a road's edge).
      const om: [number, number] = [(o0[0] + o1[0]) / 2, (o0[1] + o1[1]) / 2], im: [number, number] = [(i0[0] + i1[0]) / 2, (i0[1] + i1[1]) / 2];
      if (paved(i0, o0) || paved(i1, o1) || paved(im, om) || on((im[0] + om[0]) / 2, (im[1] + om[1]) / 2)) return null;
      return [i0, i1, o0, o1, join0, join1];
    });
    // A closed edge (a ring's, a plaza's rim) runs on from its last piece into its first.
    const closed = Math.hypot(e.inner[0]![0] - e.inner[n]![0], e.inner[0]![1] - e.inner[n]![1]) < 1e-6;
    const kept = (k: number) => !!(closed ? pieces[(k + n) % n] : k >= 0 && k < n && pieces[k]);
    for (let k = 0; k < n; k++) {
      const piece = pieces[k];
      if (!piece) continue;
      const [i0, i1, o0, o1, join0, join1] = piece;
      const dx = o0[0] + o1[0] - i0[0] - i1[0], dz = o0[1] + o1[1] - i0[1] - i1[1], dl = Math.hypot(dx, dz) || 1;
      const ox = dx / dl, oz = dz / dl, y = CURB_Y + e.lift;
      // The sides slope down CURB_BEVEL out from the top, so they face the sky and read pale in shade too.
      const outN: [number, number, number] = [ox * sx, sy, oz * sx], inN: [number, number, number] = [-ox * sx, sy, -oz * sx];
      quad(add(i0[0], y, i0[1], up), add(o0[0], y, o0[1], up), add(i1[0], y, i1[1], up), add(o1[0], y, o1[1], up), up);
      // Each foot sits out along the edge's own direction at that end, not the piece's, so on a
      // curve the next stone's slope starts where this one's stops, with no wedge of ground between.
      const across = (i: [number, number], o: [number, number]): [number, number] => {
        const l = Math.hypot(o[0] - i[0], o[1] - i[1]) || 1;
        return [((o[0] - i[0]) / l) * bv, ((o[1] - i[1]) / l) * bv];
      };
      const [a0x, a0z] = across(i0, o0), [a1x, a1z] = across(i1, o1);
      quad(add(o0[0], y, o0[1], outN), add(o0[0] + a0x, g, o0[1] + a0z, outN),
        add(o1[0], y, o1[1], outN), add(o1[0] + a1x, g, o1[1] + a1z, outN), outN);
      quad(add(i0[0], y, i0[1], inN), add(i0[0] - a0x, g, i0[1] - a0z, inN),
        add(i1[0], y, i1[1], inN), add(i1[0] - a1x, g, i1[1] - a1z, inN), inN);
      // An end, where the run stops: its face spans the top and both slopes.
      const cap = (i: [number, number], o: [number, number], toward: [number, number]) => {
        // Tilted up as the sides are, so an end in shade is not black.
        const cx = i[0] - toward[0], cz = i[1] - toward[1], cl = Math.hypot(cx, cz) || 1, c: [number, number, number] = [(cx / cl) * sx, sy, (cz / cl) * sx];
        const [ax, az] = across(i, o);
        const a = add(i[0] - ax, g, i[1] - az, c), b = add(i[0], y, i[1], c), d = add(o[0], y, o[1], c), f = add(o[0] + ax, g, o[1] + az, c);
        quad(a, b, f, d, c);
      };
      if (!kept(k - 1) && !join0) cap(i0, o0, i1);
      if (!kept(k + 1) && !join1) cap(i1, o1, i0);
    }
  }
  return out;
}
