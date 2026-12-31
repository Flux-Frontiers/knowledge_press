// Samples a model's surface to the points a drone show flies (src/game/swarmScript.ts),
// so only the points ship and no model is loaded for the show.
//
//   node scripts/sample-figure.mjs flame=public/models/flame_of_knowledge.glb [name=other.glb ...]
//
// Rewrites src/game/droneFigures.ts with every figure named, so name them all.
// Reads plain GLB triangles: no compression, node transforms ignored. The points are
// evenly spread, and in an order whose every prefix is too, so a device can fly fewer.

import { readFileSync, writeFileSync } from "node:fs";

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
  if (gltf.extensionsRequired?.length) throw new Error(`${path}: needs ${gltf.extensionsRequired}`);
  const bin = 20 + size + 8;
  const read = (index, width) => {
    const a = gltf.accessors[index], view = gltf.bufferViews[a.bufferView];
    const [bytes, get] = { 5126: [4, "readFloatLE"], 5125: [4, "readUInt32LE"], 5123: [2, "readUInt16LE"] }[a.componentType];
    const stride = view.byteStride ?? bytes * width;
    const at = bin + (view.byteOffset ?? 0) + (a.byteOffset ?? 0);
    return Array.from({ length: a.count * width }, (_, i) => file[get](at + Math.floor(i / width) * stride + (i % width) * bytes));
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

/** One unit tall, standing on y = 0 over the origin, as 16-bit numbers from -1 to 1. */
function pack(points) {
  const lo = [0, 1, 2].map((k) => Math.min(...points.map((p) => p[k])));
  const hi = [0, 1, 2].map((k) => Math.max(...points.map((p) => p[k])));
  const tall = hi[1] - lo[1], mid = [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2];
  const out = Buffer.alloc(points.length * 6);
  points.forEach((p, i) => p.forEach((v, k) => {
    const x = (v - mid[k]) / tall;
    if (Math.abs(x) > 1) throw new Error("wider than twice its height");
    out.writeInt16LE(Math.round(x * 32767), i * 6 + k * 2);
  }));
  return out.toString("base64");
}

const figures = process.argv.slice(2).map((arg) => arg.split("="));
if (!figures.length) throw new Error("name=model.glb ...");
const lines = figures.map(([name, path]) => `  /** ${path} */\n  ${name}: "${pack(sample(triangles(path)))}", // pragma: allowlist secret (points, not a key)`);
writeFileSync("src/game/droneFigures.ts", `// Written by scripts/sample-figure.mjs; do not edit.

/** Each figure's points: x, y, z as little-endian int16 over 32767, one unit tall on y = 0, in base64. */
export const FIGURES = {
${lines.join("\n")}
};
`);
