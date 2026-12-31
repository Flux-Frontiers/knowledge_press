// Samples a model's surface to the points a drone show flies (src/game/swarmScript.ts),
// so only the points ship and no model is loaded for the show.
//
//   node scripts/sample-figure.mjs flame=public/models/flame_of_knowledge.glb \
//     gutenberg=public/models/spirit_of_gutenberg.glb,front,1200,0.08
//
// Rewrites src/game/droneFigures.ts with every figure named, so name them all.
// A plain figure is spread evenly over the whole surface. `,front,<points>,<from>` is for
// one with detail: only what shows from the front (+z), closest together along its
// outline and creases and toward its top, shaded, and leaving out the share of its height
// under `from` (a plinth). Reads GLB triangles, meshopt-compressed or not; node transforms
// are ignored, so they must be a move and an even scale.

import { readFileSync, writeFileSync } from "node:fs";
import { MeshoptDecoder } from "three/examples/jsm/libs/meshopt_decoder.module.js";

await MeshoptDecoder.ready;

const COUNT = 1000;
/** Random points on the surface that the even ones are picked from. */
const CANDIDATES = 24000;

/** A small seeded generator, so the same model always gives the same file. */
function random(seed) {
  return () => {
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Every triangle's corners, nine numbers each. */
function triangles(path) {
  const file = readFileSync(path);
  const size = file.readUInt32LE(12);
  const gltf = JSON.parse(file.subarray(20, 20 + size).toString());
  const bin = 20 + size + 8;
  const read = (index, width) => {
    const a = gltf.accessors[index], view = gltf.bufferViews[a.bufferView];
    const packed = view.extensions?.EXT_meshopt_compression;
    let data = file.subarray(bin + (view.byteOffset ?? 0));
    if (packed) {
      data = Buffer.alloc(packed.count * packed.byteStride);
      const at = bin + (packed.byteOffset ?? 0);
      MeshoptDecoder.decodeGltfBuffer(data, packed.count, packed.byteStride, file.subarray(at, at + packed.byteLength), packed.mode, packed.filter);
    }
    const [bytes, get] = { 5126: [4, "readFloatLE"], 5125: [4, "readUInt32LE"], 5123: [2, "readUInt16LE"] }[a.componentType];
    const stride = packed?.byteStride ?? view.byteStride ?? bytes * width;
    const at = a.byteOffset ?? 0;
    return Array.from({ length: a.count * width }, (_, i) => data[get](at + Math.floor(i / width) * stride + (i % width) * bytes));
  };
  const out = [];
  for (const mesh of gltf.meshes) for (const p of mesh.primitives) {
    const at = read(p.attributes.POSITION, 3);
    for (const i of read(p.indices, 1)) out.push(at[i * 3], at[i * 3 + 1], at[i * 3 + 2]);
  }
  return out;
}

/** COUNT points spread evenly over the surface, each the farthest from those before it. */
function sample(tri) {
  const rand = random(1964), n = tri.length / 9;
  const upTo = new Float64Array(n);
  let area = 0;
  for (let i = 0; i < n; i++) {
    const [ax, ay, az, bx, by, bz, cx, cy, cz] = tri.slice(i * 9, i * 9 + 9);
    const ux = bx - ax, uy = by - ay, uz = bz - az, vx = cx - ax, vy = cy - ay, vz = cz - az;
    upTo[i] = area += Math.hypot(uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx) / 2;
  }
  const from = Array.from({ length: CANDIDATES }, () => {
    const want = rand() * area;
    let lo = 0, hi = n - 1;
    while (lo < hi) { const mid = (lo + hi) >> 1; if (upTo[mid] < want) lo = mid + 1; else hi = mid; }
    const r = Math.sqrt(rand()), s = rand(), t = tri.slice(lo * 9, lo * 9 + 9);
    return [0, 1, 2].map((k) => t[k] * (1 - r) + t[k + 3] * r * (1 - s) + t[k + 6] * r * s);
  });
  const gap = new Float64Array(CANDIDATES).fill(Infinity), points = [];
  for (let next = 0; points.length < COUNT;) {
    const p = from[next];
    points.push(p);
    let far = -1;
    from.forEach((q, i) => {
      gap[i] = Math.min(gap[i], (p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 + (p[2] - q[2]) ** 2);
      if (gap[i] > far) { far = gap[i]; next = i; }
    });
  }
  return points;
}

/** The points that show from the front, closest along outlines and creases, each with its shade. */
function sampleFront(tri, count, from) {
  const H = 960, rand = random(1455);
  const lo = [Infinity, Infinity], hi = [-Infinity, -Infinity];
  for (let i = 0; i < tri.length; i += 3) for (const k of [0, 1]) { lo[k] = Math.min(lo[k], tri[i + k]); hi[k] = Math.max(hi[k], tri[i + k]); }
  const unit = (hi[1] - lo[1]) / H, W = Math.ceil((hi[0] - lo[0]) / unit) + 1;
  // A picture of it from the front: the nearest surface's depth and normal at each pixel.
  const depth = new Float64Array(W * H).fill(-Infinity), normal = new Float32Array(W * H * 3);
  for (let t = 0; t < tri.length; t += 9) {
    const [ax, ay, az, bx, by, bz, cx, cy, cz] = tri.slice(t, t + 9).map((v, i) => (i % 3 === 2 ? v / unit : (v - lo[i % 3]) / unit));
    const ux = bx - ax, uy = by - ay, uz = bz - az, vx = cx - ax, vy = cy - ay, vz = cz - az;
    const nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx, long = Math.hypot(nx, ny, nz);
    if (nz <= 0) continue;
    for (let y = Math.max(0, Math.floor(Math.min(ay, by, cy))); y <= Math.min(H - 1, Math.max(ay, by, cy)); y++) {
      for (let x = Math.max(0, Math.floor(Math.min(ax, bx, cx))); x <= Math.min(W - 1, Math.max(ax, bx, cx)); x++) {
        const v = ((x - ax) * vy - (y - ay) * vx) / nz, w = (ux * (y - ay) - uy * (x - ax)) / nz;
        if (v < -0.01 || w < -0.01 || v + w > 1.01) continue;
        const z = az + v * uz + w * vz, o = y * W + x;
        if (z > depth[o]) { depth[o] = z; normal.set([nx / long, ny / long, nz / long], o * 3); }
      }
    }
  }
  const spots = [];
  for (let y = Math.ceil(from * H); y < H; y++) for (let x = 0; x < W; x++) {
    const o = y * W + x;
    if (depth[o] === -Infinity) continue;
    const n = normal.subarray(o * 3, o * 3 + 3);
    let line = false;
    for (const [i, j] of [[2, 0], [-2, 0], [0, 2], [0, -2]]) {
      const inside = x + i >= 0 && x + i < W && y + j >= 0 && y + j < H, e = inside ? (y + j) * W + x + i : -1;
      if (e < 0 || depth[o] - depth[e] > 28) line = true;
      else if (depth[e] > -Infinity && n[0] * normal[e * 3] + n[1] * normal[e * 3 + 1] + n[2] * normal[e * 3 + 2] < 0.65) line = true;
    }
    // Lit from above and the figure's right.
    const shade = Math.min(1, (0.3 + 0.85 * Math.max(0, -0.45 * n[0] + 0.55 * n[1] + 0.7 * n[2])) * (line ? 1 : 0.65));
    // Closer together toward the top, where the face and hands are.
    spots.push({ x, y, line, gap: (line ? 1 : 2) * (1.35 - 0.7 * (y / H)), shade, order: rand() + (line ? 0 : 1) });
  }
  spots.sort((a, b) => a.order - b.order);
  const place = (scale) => {
    const cell = 2.7 * scale, grid = new Map(), out = [];
    for (const s of spots) {
      const i = Math.floor(s.x / cell), j = Math.floor(s.y / cell), near = (s.gap * scale) ** 2;
      let clear = true;
      for (let a = -1; a <= 1 && clear; a++) for (let b = -1; b <= 1 && clear; b++) {
        clear = !(grid.get((i + a) * 4096 + j + b) ?? []).some((q) => (q.x - s.x) ** 2 + (q.y - s.y) ** 2 < near);
      }
      if (!clear) continue;
      out.push(s);
      const key = i * 4096 + j;
      grid.set(key, [...(grid.get(key) ?? []), s]);
    }
    return out;
  };
  let close = 2, wide = 40, best = null;
  for (let i = 0; i < 12; i++) {
    const mid = (close + wide) / 2, out = place(mid);
    if (out.length >= count) { best = out; close = mid; } else wide = mid;
  }
  // Shuffled, so leaving some out thins it evenly.
  return best.map((s) => [rand(), s]).sort((a, b) => a[0] - b[0]).slice(0, count)
    .map(([, s]) => [s.x, s.y, depth[s.y * W + s.x], s.shade]);
}

/** One unit tall, standing on y = 0 over the origin, then its shade, as 16-bit numbers from -1 to 1. */
function pack(points) {
  const lo = [0, 1, 2].map((k) => Math.min(...points.map((p) => p[k])));
  const hi = [0, 1, 2].map((k) => Math.max(...points.map((p) => p[k])));
  const tall = hi[1] - lo[1], mid = [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2];
  const out = Buffer.alloc(points.length * 8);
  points.forEach((p, i) => [0, 1, 2, 3].forEach((k) => {
    const x = k === 3 ? p[3] ?? 1 : (p[k] - mid[k]) / tall;
    if (Math.abs(x) > 1) throw new Error("wider than twice its height");
    out.writeInt16LE(Math.round(x * 32767), i * 8 + k * 2);
  }));
  return out.toString("base64");
}

const figures = process.argv.slice(2).map((arg) => arg.split(/[=,]/));
if (!figures.length) throw new Error("name=model.glb[,front,points,from] ...");
const lines = figures.map(([name, path, front, count, from]) => `  /** ${path} */\n  ${name}: "${pack(front ? sampleFront(triangles(path), Number(count), Number(from)) : sample(triangles(path)))}", // pragma: allowlist secret (points, not a key)`);
writeFileSync("src/game/droneFigures.ts", `// Written by scripts/sample-figure.mjs; do not edit.

/** Each figure's points: x, y, z and shade (0 to 1) as little-endian int16 over 32767, one unit tall on y = 0, in base64. */
export const FIGURES = {
${lines.join("\n")}
};
`);
