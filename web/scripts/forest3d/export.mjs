// Export the forest as raw arrays plus manifest.json, for build_blend.py.
//
// Builds the forest from the game's own modules (src/game/*.ts, compiled as
// scripts/test.mjs does), so the geometry is the game's. What the game's
// shaders do is baked as they look at ground level with the timeline off:
// leafScale 1, the season's leaf density, no wind.
//
//   node scripts/forest3d/export.mjs OUT_DIR [--season summer] [--region X Z R]
//        [--time noon|sunrise|sunset|night|ISO] [--date YYYY-MM-DD] [--sun-alt DEG]
//        [--place LAT LON] [--flyin FPS T0 T1] [--sprays N] [--spray-variants V] [--spray-reach R]
//        [--real-leaves] [--leaf-area]
//
// --sprays N writes the twig sprays (twigSpray.ts): V prototypes a species (default 8) of N
// leaves each, in the passage leaf's frame, and which one each passage leaf wears. The leaf
// arrays are unchanged; a renderer instances a prototype on every leaf, scaled by the leaf's
// half-length (its scale y) times R (default 1), and raised by the leaf's lift so a hanging
// spray clears the ground, in place of the leaf's own blade.
//
// --real-leaves draws spray leaves at the species' real blade length (twigSpray.ts
// realLeafSize) for a spray of the species' median scale, instead of the size at which N
// leaves fill the spray. The conifers keep the filling size.
//
// --leaf-area (implies --real-leaves) also sets each species' leaves a spray from its crown
// leaf area index: species.leaves in the manifest, the first that many of the N leaves.
//
// --flyin writes the game's fly-in camera (droneScript.ts) from T0 to T1 seconds, a pose
// per frame at FPS, for build_blend.py to key.
// --time puts the game's sky (sky.ts) at that moment: sun, moon and the Yale
// Bright Star catalog turned to it. sunrise and sunset are when today's sun
// passes --sun-alt (default 10 degrees; the game's own dawn and dusk use 4,
// whose light is nearly pure orange); noon is the sun's highest; night is the
// game's own choice (the darkest hour, or when the moon is highest).
//
// --region keeps the trees whose trunks stand within R meters of (X, Z), and
// clips the roads and grove grounds to that disc: one grove as a diorama.
// Coordinates stay three.js (Y-up, meters); build_blend.py turns them Z-up.
import { cpSync, existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { homedir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const web = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const require = createRequire(join(web, "package.json"));
const ts = require("typescript");
// The compiled game modules require("three"), which three marks deprecated; the warning is noise here.
process.noDeprecation = true;
const THREE = await import("three");

// --- compile the game modules ------------------------------------------------
const build = join(web, "node_modules/.forest-export");
mkdirSync(build, { recursive: true });
writeFileSync(join(build, "package.json"), '{"type":"commonjs"}');
for (const f of readdirSync(join(web, "src/game")).filter((f) => f.endsWith(".ts"))) {
  const { outputText } = ts.transpileModule(readFileSync(join(web, "src/game", f), "utf8"), {
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS },
  });
  writeFileSync(join(build, f.replace(/\.ts$/, ".js")), outputText);
}
const game = (m) => require(join(build, `${m}.js`));
const { getForest, groveApproach, groveByGenre, HUB_PLAQUE_DIR, HUB_PLAQUE_DIST } = game("forest");
const { exhibitApproach } = game("exhibits");
const { SPECIES, leafOutline, speciesFor } = game("species");
const { glyphFor, MARK_INK, MARK_PAPER, MARK_BAND_R } = game("genreMarks");
const { SEASONS } = game("seasons");
const { leafHash } = game("leafLod");
const { growSpray, meanLeafArea, realLeafSize, sprayLeafSize, sprayOutline, needleMesh, sprayLift, sprayVariant, SPRAY_CLEARANCE, SPRAY_HABITS } = game("twigSpray");
const { ribbon, fillets, disc, spurEndFillets, curbs, CURB_COLOR, CURB_WINTER, RING_W, ROSE_Y, SPOKE_W, SPUR_W } = game("roads");
const { drawCompassRose, ROSE_R } = game("compassRoseArt");
const { DAY_OVERRIDE } = game("daylight");
const { treeExtent } = game("portrait");
const { floorLitter, rockGeometry, tuftGeometry } = game("forestFloor");
const { redwoodBarkPixels, sprayStrokes, SPRAY_SIZE } = game("redwoodTextures");
const sky = game("sky");
const { starBuffers, applyMatrix, equatorialVector } = game("stars");
const { planetPositions } = game("planets");
const { SHOWERS } = game("meteors");
const { fillScript, tourIntro, TOUR_FAREWELL, TOUR_LAP_DONE } = game("tourScript");

// --- arguments ---------------------------------------------------------------
const args = process.argv.slice(2);
const out = resolve(args[0] ?? "");
if (!args[0] || args[0].startsWith("--")) {
  console.error("usage: export.mjs OUT_DIR [--season NAME] [--region X Z R]");
  process.exit(2);
}
const opt = (name, n) => {
  const i = args.indexOf(name);
  return i < 0 ? null : args.slice(i + 1, i + 1 + n);
};
const season = opt("--season", 1)?.[0] ?? "summer";
const reg = opt("--region", 3);
const flyArg = opt("--flyin", 3);
const sprayN = Math.max(0, Math.round(+(opt("--sprays", 1)?.[0] ?? 0)));
const sprayV = Math.min(255, Math.max(1, Math.round(+(opt("--spray-variants", 1)?.[0] ?? 8))));
const sprayReach = +(opt("--spray-reach", 1)?.[0] ?? 1);
const leafArea = args.includes("--leaf-area");
const realLeaves = leafArea || args.includes("--real-leaves");
const region = reg ? { x: +reg[0], z: +reg[1], r: +reg[2] } : null;
const within = (x, z, pad = 0) => !region || Math.hypot(x - region.x, z - region.z) <= region.r + pad;

mkdirSync(out, { recursive: true });

// --- the sky at a moment (sky.ts) ------------------------------------------------
const RAD = Math.PI / 180;
const placeArg = opt("--place", 2);
const place = placeArg ? { lat: +placeArg[0], lon: +placeArg[1] } : { lat: 40, lon: -75 };
const timeArg = opt("--time", 1)?.[0] ?? "noon";
const dateArg = opt("--date", 1)?.[0];
const sunAlt = +(opt("--sun-alt", 1)?.[0] ?? 10);
// Without --date, the season's own solstice or equinox, so the light matches the leaves.
const SEASON_DATE = { spring: "03-20", summer: "06-21", autumn: "09-22", winter: "12-21" };
const day = new Date(`${dateArg ?? `${new Date().getFullYear()}-${SEASON_DATE[season]}`}T00:00:00`);
/** The moment for a preset: scans the local day in one-minute steps, as effectiveTime does in ten. */
function presetTime(name) {
  const start = new Date(day.getFullYear(), day.getMonth(), day.getDate()).valueOf();
  if (name === "night") return sky.effectiveTime("night", new Date(start), place);
  let best = start, bestAlt = -Infinity, rise = null, set = null;
  let prev = sky.sunPosition(new Date(start), place).altitude - sunAlt * RAD;
  for (let t = start + 60000; t < start + 86400000; t += 60000) {
    const a = sky.sunPosition(new Date(t), place).altitude;
    if (a > bestAlt) { bestAlt = a; best = t; }
    const cur = a - sunAlt * RAD;
    if (prev < 0 && cur >= 0 && rise === null) rise = t;
    if (prev >= 0 && cur < 0) set = t;
    prev = cur;
  }
  if (name === "sunrise" && rise !== null) return new Date(rise);
  if (name === "sunset" && set !== null) return new Date(set);
  return new Date(best);
}
const at = ["noon", "sunrise", "sunset", "night"].includes(timeArg) ? presetTime(timeArg) : new Date(timeArg);
const state = sky.skyState(at, place);
/** The date the other times of day are on: an ISO --time brings its own. */
const at0 = ["noon", "sunrise", "sunset", "night"].includes(timeArg) ? day : at;
const forest = getForest();
// Every season is baked into the export, so a viewer can switch them live as the game's HUD does;
// the files without a season suffix are the export's own season, as before.
const SEASON_NAMES = ["spring", "summer", "autumn", "winter"];
/** A grove's leaf colors in one season, linear, as Trees.tsx picks them. */
function seasonFoliage(sp, name) {
  const p = SEASONS[name];
  // Conifers keep their needles: the evergreen palette, unshifted. A species' own season colors
  // (the maple's autumn) are used as they are. Everything else: the season's, shifted.
  const own = sp.seasonFoliage?.[name];
  if (sp.evergreen) return p.evergreen.map((h) => new THREE.Color(h));
  if (own) return own.map((h) => new THREE.Color(h));
  const [dh, ds, dl] = sp.foliageShift;
  return p.foliage.map((h) => new THREE.Color(h).offsetHSL(dh, ds, dl));
}
const files = {};
function dump(name, arr) {
  writeFileSync(join(out, `${name}.bin`), Buffer.from(arr.buffer, arr.byteOffset, arr.byteLength));
  files[name] = { dtype: arr.constructor.name, length: arr.length };
}
/**
 * Draws round-capped strokes, in order, over a transparent canvas, as the game's canvas
 * does (CorpusRedwood.tsx sprayTexture), with about a pixel of anti-aliasing.
 * :return: RGBA rows, top first.
 */
function rasterize(strokes, width, height) {
  const out = new Uint8ClampedArray(width * height * 4);
  for (const s of strokes) {
    const r = s.width / 2;
    const [x0, x1] = [Math.floor(Math.min(s.x0, s.x1) - r - 1), Math.ceil(Math.max(s.x0, s.x1) + r + 1)];
    const [y0, y1] = [Math.floor(Math.min(s.y0, s.y1) - r - 1), Math.ceil(Math.max(s.y0, s.y1) + r + 1)];
    const dx = s.x1 - s.x0, dy = s.y1 - s.y0, len2 = dx * dx + dy * dy;
    for (let y = Math.max(0, y0); y < Math.min(height, y1); y++) {
      for (let x = Math.max(0, x0); x < Math.min(width, x1); x++) {
        const px = x + 0.5, py = y + 0.5;
        const t = len2 ? Math.max(0, Math.min(1, ((px - s.x0) * dx + (py - s.y0) * dy) / len2)) : 0;
        const d = Math.hypot(px - s.x0 - dx * t, py - s.y0 - dy * t);
        const a = Math.max(0, Math.min(1, r + 0.5 - d));
        if (a <= 0) continue;
        const k = (y * width + x) * 4, under = out[k + 3] / 255, alpha = a + under * (1 - a);
        for (let c = 0; c < 3; c++) out[k + c] = (s.rgb[c] * a + out[k + c] * under * (1 - a)) / alpha;
        out[k + 3] = alpha * 255;
      }
    }
  }
  return out;
}

/** Keeps the triangles of a flat mesh that lie wholly in the region. */
function clipFlat(m) {
  if (!region) return m;
  const inside = (v) => within(m.pos[v * 3], m.pos[v * 3 + 2], 1e-3);
  const index = [];
  for (let k = 0; k < m.index.length; k += 3) {
    const tri = [m.index[k], m.index[k + 1], m.index[k + 2]];
    if (tri.every(inside)) index.push(...tri);
  }
  return { ...m, index };
}
function dumpFlat(name, m) {
  m = clipFlat(m);
  if (!m.index.length) return false;
  dump(`${name}_pos`, new Float32Array(m.pos));
  dump(`${name}_uv`, new Float32Array(m.uv));
  dump(`${name}_index`, new Uint32Array(m.index));
  if (m.alpha) dump(`${name}_alpha`, new Float32Array(m.alpha));
  return true;
}

// --- book trees: bark per grove, one point per leaf ---------------------------
const chunks = [];
// --real-leaves: each species' spray leaf size, for a spray at the median scale of its passage
// leaves in the whole forest (so a region export sizes leaves as the full one does).
// --leaf-area: also how many of a spray's N leaves the species draws, so its crowns carry
// their real leaf area: crown LAI times the crown's footprint (the hull of its passage leaves
// seen from above), summed over the species' trees. N is then the most any species may draw;
// a species with no blade or LAI draws LEAF_AREA_BASE leaves.
const LEAF_AREA_BASE = 128;
const plans = new Map();
function hullArea(pts) {
  pts.sort((a, b) => a[0] - b[0] || a[1] - b[1]);
  const cross = (o, a, b) => (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]);
  const half = (list) => {
    const h = [];
    for (const p of list) {
      while (h.length >= 2 && cross(h[h.length - 2], h[h.length - 1], p) <= 0) h.pop();
      h.push(p);
    }
    return h.slice(0, -1);
  };
  const h = [...half(pts), ...half([...pts].reverse())];
  let a = 0;
  for (let i = 0; i < h.length; i++) a += h[i][0] * h[(i + 1) % h.length][1] - h[(i + 1) % h.length][0] * h[i][1];
  return Math.abs(a) / 2;
}
function plan(name) {
  if (!realLeaves) return { size: undefined, leaves: sprayN };
  if (plans.has(name)) return plans.get(name);
  const { pos, scale, treeIndex } = forest.leaves;
  const ys = [], crowns = new Map();
  for (const c of forest.chunks) {
    if (SPECIES[c.species].name !== name) continue;
    for (let i = c.leafStart; i < c.leafStart + c.leafCount; i++) {
      ys.push(scale[i * 3 + 1]);
      if (!crowns.has(treeIndex[i])) crowns.set(treeIndex[i], []);
      crowns.get(treeIndex[i]).push([pos[i * 3], pos[i * 3 + 2]]);
    }
  }
  const sorted = [...ys].sort((a, b) => a - b);
  let size = realLeafSize(name, sorted[sorted.length >> 1] * sprayReach), leaves = sprayN;
  const lai = SPRAY_HABITS[name].lai;
  if (leafArea && (size === undefined || lai === undefined)) {
    size ??= sprayLeafSize(name, LEAF_AREA_BASE);
    leaves = Math.min(sprayN, LEAF_AREA_BASE);
  }
  if (leafArea && lai !== undefined && size !== undefined) {
    // Leaf area one spray leaf adds, summed over every passage leaf: m2 per leaf drawn in each spray.
    const per = meanLeafArea(growSpray(name, 0, sprayN, size));
    const each = ys.reduce((sum, y) => sum + per * (y * sprayReach) ** 2, 0);
    let footprint = 0;
    for (const pts of crowns.values()) footprint += hullArea(pts);
    leaves = Math.min(sprayN, Math.max(4, Math.round((lai * footprint) / each)));
    console.log(`${name}: crown LAI ${lai} over ${footprint.toFixed(0)} m2 of ${crowns.size} crowns -> ${leaves} leaves a spray`
      + (leaves === sprayN ? " (capped at --sprays)" : ""));
  }
  const p = { size, leaves };
  plans.set(name, p);
  return p;
}
const leafSizeOf = (name) => plan(name).size;

forest.chunks.forEach((c, ci) => {
  // Whole trees whose trunk stands in the region (Trees.tsx subjectBark cuts the same way).
  const ranges = forest.trees.filter((t) => t.chunk === ci && within(t.x, t.z)).map((t) => [t.woodStart, t.woodStart + t.woodCount]);
  if (!ranges.length) return;
  const idx = [];
  for (let k = 0; k < c.bark.index.length; k += 3) {
    const a = c.bark.index[k];
    if (ranges.some(([s, e]) => a >= s && a < e)) idx.push(a, c.bark.index[k + 1], c.bark.index[k + 2]);
  }
  dump(`bark_${ci}_pos`, c.bark.pos);
  dump(`bark_${ci}_normal`, c.bark.normal);
  dump(`bark_${ci}_uv`, c.bark.uv);
  dump(`bark_${ci}_index`, new Uint32Array(idx));
  // Every leaf, tinted as Trees.tsx does in each season. A season keeps the leaves whose keep
  // value is under its density (Trees.tsx keepLeaf); a conifer's are -1, kept all year.
  const sp = SPECIES[c.species];
  const foliage = Object.fromEntries(SEASON_NAMES.map((n) => [n, seasonFoliage(sp, n)]));
  const { pos, scale, quat, tint, treeIndex } = forest.leaves;
  const P = [], Q = [], S = [], V = [], I = [], K = [];
  const C = Object.fromEntries(SEASON_NAMES.map((n) => [n, []]));
  for (let i = c.leafStart; i < c.leafStart + c.leafCount; i++) {
    const t = forest.trees[treeIndex[i]];
    if (!within(t.x, t.z)) continue;
    V.push(sprayVariant(i, sprayV));
    I.push(i);
    P.push(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2]);
    Q.push(quat[i * 4 + 3], quat[i * 4], quat[i * 4 + 1], quat[i * 4 + 2]); // w, x, y, z for Blender
    S.push(scale[i * 3], scale[i * 3 + 1], scale[i * 3 + 2]);
    K.push(sp.evergreen ? -1 : leafHash(i));
    for (const n of SEASON_NAMES) {
      const col = foliage[n][tint[i] % foliage[n].length];
      C[n].push(col.r, col.g, col.b); // linear
    }
  }
  dump(`leaf_${ci}_pos`, new Float32Array(P));
  dump(`leaf_${ci}_quat`, new Float32Array(Q));
  dump(`leaf_${ci}_scale`, new Float32Array(S));
  dump(`leaf_${ci}_color`, new Float32Array(C[season]));
  dump(`leaf_${ci}_keep`, new Float32Array(K));
  for (const n of SEASON_NAMES) dump(`leaf_${ci}_color_${n}`, new Float32Array(C[n]));
  if (sprayN) {
    // Which prototype each leaf wears, and the leaf's index in the game's forest: the passage it stands for.
    dump(`leaf_${ci}_variant`, Uint8Array.from(V));
    dump(`leaf_${ci}_index`, Uint32Array.from(I));
    // How far each spray is raised so its lowest leaf clears the ground (twigSpray.ts sprayLift), at this reach.
    const name = SPECIES[c.species].name;
    dump(`leaf_${ci}_lift`, Float32Array.from(I, (i, k) =>
      sprayLift(growSpray(name, V[k], sprayN, leafSizeOf(name)), pos[i * 3 + 1], quat, i * 4, scale[i * 3 + 1] * sprayReach)));
  }
  chunks.push({ id: ci, genre: c.genre, species: SPECIES[c.species].name, x: c.x, z: c.z, radius: c.radius, leaves: P.length / 3 });
});

const leafShapes = SPECIES.map((s) => {
  // With --real-leaves the shape is the spray's own (a conifer's needled shoot); the viewer draws only sprays.
  const mesh = realLeaves ? needleMesh(s.name) : undefined;
  if (mesh) {
    dump(`shape_${s.name}_pos`, Float32Array.from({ length: mesh.xy.length / 2 * 3 }, (_, i) => (i % 3 === 2 ? 0 : mesh.xy[(i / 3 | 0) * 2 + (i % 3)])));
    dump(`shape_${s.name}_index`, Uint32Array.from(mesh.index));
    return s.name;
  }
  const outline = realLeaves ? sprayOutline(s.name) : leafOutline(s.leaf);
  const g = new THREE.ShapeGeometry(new THREE.Shape(outline.map(([x, y]) => new THREE.Vector2(x, y))));
  dump(`shape_${s.name}_pos`, g.getAttribute("position").array);
  dump(`shape_${s.name}_index`, new Uint32Array(g.getIndex().array));
  return s.name;
});

// --- twig sprays (twigSpray.ts): the prototypes of every species in the export -----------
let sprays = null;
if (sprayN) {
  const species = {};
  for (const name of new Set(chunks.map((c) => c.species))) {
    const twigs = [];
    let radius = 0;
    for (let v = 0; v < sprayV; v++) {
      const p = growSpray(name, v, sprayN, leafSizeOf(name));
      const Q = new Float32Array(p.count * 4);
      for (let i = 0; i < p.count; i++) Q.set([p.quat[i * 4 + 3], p.quat[i * 4], p.quat[i * 4 + 1], p.quat[i * 4 + 2]], i * 4); // w, x, y, z
      dump(`spray_${name}_${v}_pos`, p.pos);
      dump(`spray_${name}_${v}_quat`, Q);
      dump(`spray_${name}_${v}_scale`, p.scale);
      dump(`spray_${name}_${v}_shade`, p.shade);
      dump(`spray_${name}_${v}_twigs`, p.twigs);
      twigs.push(p.twigCount);
      radius = Math.max(radius, p.radius);
    }
    species[name] = { leafSize: leafSizeOf(name) ?? sprayLeafSize(name, sprayN), leaves: plan(name).leaves, radius, twigs };
  }
  sprays = { perLeaf: sprayN, variants: sprayV, reach: sprayReach, realLeaves, clearance: SPRAY_CLEARANCE, species, leaves: chunks.reduce((n, c) => n + c.leaves * plan(c.species).leaves, 0) };
}

// --- the corpus redwood at the hub (CorpusRedwood.tsx) ------------------------
// Its sprays' color per season, as CorpusRedwood.tsx FOLIAGE has it.
const REDWOOD_FOLIAGE = { spring: "#3d6236", summer: "#2f5130", autumn: "#35502e", winter: "#4a5d52" };
let redwood = null;
if (within(0, 0, forest.corpusTree.baseRadius)) {
  const ct = forest.corpusTree;
  dump("redwood_bark_pos", ct.bark.pos);
  dump("redwood_bark_normal", ct.bark.normal);
  dump("redwood_bark_uv", ct.bark.uv);
  dump("redwood_bark_index", ct.bark.index);
  const { pos, scale, quat, shade, count } = ct.foliage;
  const Q = new Float32Array(count * 4), C = new Float32Array(count * 3);
  const col = new THREE.Color();
  const tinted = (name) => {
    const base = new THREE.Color(REDWOOD_FOLIAGE[name]), out = new Float32Array(count * 3);
    for (let i = 0; i < count; i++) {
      col.copy(base).offsetHSL(0, 0, (shade[i] - 3.5) * 0.012);
      out.set([col.r, col.g, col.b], i * 3);
    }
    return out;
  };
  for (let i = 0; i < count; i++) Q.set([quat[i * 4 + 3], quat[i * 4], quat[i * 4 + 1], quat[i * 4 + 2]], i * 4);
  C.set(tinted(season));
  for (const n of SEASON_NAMES) dump(`redwood_spray_color_${n}`, tinted(n));
  dump("redwood_spray_pos", pos.slice(0, count * 3));
  dump("redwood_spray_quat", Q);
  dump("redwood_spray_scale", scale.slice(0, count * 3));
  dump("redwood_spray_color", C);
  // The spray card: a unit plane in the ground plane, x along the spray (CorpusRedwood.tsx).
  const card = new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2);
  dump("spray_card_pos", card.getAttribute("position").array);
  dump("spray_card_uv", card.getAttribute("uv").array);
  dump("spray_card_index", new Uint32Array(card.getIndex().array));
  // The game's own redwood textures (redwoodTextures.ts): bark color and normal, RGBA rows top first.
  const bark = redwoodBarkPixels();
  dump("redwood_bark_color", bark.color);
  dump("redwood_bark_normalmap", bark.normal);
  dump("redwood_spray_rgba", rasterize(sprayStrokes(), SPRAY_SIZE.width, SPRAY_SIZE.height));
  redwood = {
    height: ct.height, baseRadius: ct.baseRadius, sprays: count,
    barkSize: [bark.width, bark.height], spraySize: [SPRAY_SIZE.width, SPRAY_SIZE.height],
  };
}

// --- the floor litter (forestFloor.ts): the game's own grass tufts and rocks ----------
const litter = floorLitter(forest, season);
const litterOut = {};
// The litter's places are the same every season; only its colors change.
const litterBySeason = Object.fromEntries(SEASON_NAMES.map((n) => [n, floorLitter(forest, n)]));
for (const n of SEASON_NAMES) {
  for (const k of ["grass", "rocks"]) {
    const a = litterBySeason[n][k].matrix, b = litter[k].matrix;
    if (a.length !== b.length || a.some((v, i) => v !== b[i])) throw new Error(`floorLitter ${k} moves in ${n}`);
  }
}
{
  const m = new THREE.Matrix4(), p = new THREE.Vector3(), q = new THREE.Quaternion(), sc = new THREE.Vector3();
  for (const [name, set] of [["grass", litter.grass], ["rocks", litter.rocks]]) {
    const P = [], Q = [], S = [], C = [];
    const CS = Object.fromEntries(SEASON_NAMES.map((n) => [n, []]));
    for (let i = 0; i < set.count; i++) {
      m.fromArray(set.matrix, i * 16).decompose(p, q, sc);
      if (!within(p.x, p.z)) continue;
      P.push(p.x, p.y, p.z);
      Q.push(q.w, q.x, q.y, q.z);
      S.push(sc.x, sc.y, sc.z);
      C.push(set.color[i * 3], set.color[i * 3 + 1], set.color[i * 3 + 2]);
      for (const n of SEASON_NAMES) {
        const c = litterBySeason[n][name].color;
        CS[n].push(c[i * 3], c[i * 3 + 1], c[i * 3 + 2]);
      }
    }
    for (const n of SEASON_NAMES) dump(`${name}_color_${n}`, new Float32Array(CS[n]));
    dump(`${name}_pos`, new Float32Array(P));
    dump(`${name}_quat`, new Float32Array(Q));
    dump(`${name}_scale`, new Float32Array(S));
    dump(`${name}_color`, new Float32Array(C));
    litterOut[name] = P.length / 3;
  }
  const tuft = tuftGeometry();
  dump("tuft_pos", tuft.getAttribute("position").array);
  dump("tuft_color", tuft.getAttribute("color").array);
  dump("tuft_index", new Uint32Array(tuft.getIndex().array));
  // The rock is unindexed (three's icosahedron): index it 0..n-1 for the Blender mesh.
  const rock = rockGeometry(3.7);
  dump("rock_pos", rock.getAttribute("position").array);
  dump("rock_uv", rock.getAttribute("uv").array);
  dump("rock_index", Uint32Array.from({ length: rock.getAttribute("position").count }, (_, i) => i));
}

// --- roads and plazas (World.tsx Roads): spokes and spurs lowest, ring and plazas above ---
const spokes = { pos: [], uv: [], index: [] }, ring = { pos: [], uv: [], index: [] };
for (const line of forest.roadLines) {
  if (line.kind === "spoke") ribbon(line, SPOKE_W, 0.035, spokes);
  else if (line.kind === "spur") ribbon(line, SPUR_W, 0.035, spokes);
  else ribbon(line, RING_W, 0.045, ring);
}
for (const j of forest.junctions) fillets(j, 0.045, ring);
for (const p of forest.plazas) disc(p.x, p.z, p.r, 0.055, ring);
for (const e of forest.spurEnds) spurEndFillets(e, 0.055, ring);
const roads = ["road_spokes", "road_ring"].filter((n, i) => dumpFlat(n, [spokes, ring][i]));
// Pale stone curbs along the paving's edges (World.tsx Roads), with their own normals: their sides face out.
const curbMesh = curbs(forest);
const curbColor = new THREE.Color(CURB_COLOR);
const curbWinter = new THREE.Color(CURB_WINTER);
const curbOut = dumpFlat("curbs", curbMesh)
  ? { name: "curbs", color: [curbColor.r, curbColor.g, curbColor.b], winter: [curbWinter.r, curbWinter.g, curbWinter.b] } : null;
if (curbOut) dump("curbs_normal", new Float32Array(curbMesh.normal));

// --- the ground and each grove's tinted patch (World.tsx GroveGrounds) --------------
/** The ground's color in a season, as World.tsx lights it by day. */
function groundOf(name) {
  if (name === "winter") return new THREE.Color("#c8d1ce");
  const night = new THREE.Color(SEASONS[name].ground);
  return night.clone().lerp(night.clone().offsetHSL(0, -0.08, DAY_OVERRIDE.groundLightness), 1);
}
const ground = groundOf(season);
/** A grove's patch color in a season (World.tsx GroveGrounds). */
const groveTint = (name, g) => groundOf(name).lerp(new THREE.Color(g.color), name === "winter" ? 0.25 : 0.4);
const groves = [];
for (const g of forest.groves) {
  const m = { pos: [], uv: [], index: [] };
  const r = g.radius + 3;
  // In a region the patch is cut to the plinth: a disc over the plinth, faded about the grove's own center.
  if (region) {
    if (Math.hypot(g.x - region.x, g.z - region.z) > r + region.r) continue;
    disc(region.x, region.z, region.r, 0.015, m, 96);
  } else disc(g.x, g.z, r, 0.015, m, 48);
  // The game's radial alpha: opaque to 72% of the radius, fading to the rim, times opacity 0.6.
  m.alpha = [];
  for (let k = 0; k < m.pos.length; k += 3) {
    const d = Math.hypot(m.pos[k] - g.x, m.pos[k + 2] - g.z) / r;
    m.alpha.push(0.6 * Math.min(1, Math.max(0, (1 - d) / 0.28)));
  }
  const name = `grove_ground_${groves.length}`;
  if (!dumpFlat(name, m)) continue;
  const tint = groveTint(season, g);
  groves.push({
    name, genre: g.genre, color: [tint.r, tint.g, tint.b],
    seasons: Object.fromEntries(SEASON_NAMES.map((n) => { const t = groveTint(n, g); return [n, [t.r, t.g, t.b]]; })),
  });
}

// The fixed stars, turned to a moment: world directions (three.js axes), magnitude, color.
const stars = starBuffers();
function starsAt(st) {
  const d = new Float32Array(stars.dir.length);
  for (let i = 0; i < stars.mag.length; i++) {
    d.set(applyMatrix(st.starMatrix, [stars.dir[i * 3], stars.dir[i * 3 + 1], stars.dir[i * 3 + 2]]), i * 3);
  }
  return d;
}
dump("star_dir", starsAt(state));
dump("star_mag", stars.mag);
dump("star_color", stars.color);
function skyRecord(time, when, from, st) {
  const sun = sky.sunPosition(when, from);
  return {
    time,
    at: when.toISOString(),
    timeZone: Intl.DateTimeFormat().resolvedOptions().timeZone,
    place: from,
    sunAltitude: sun.altitude / RAD,
    sunAzimuth: sun.azimuth / RAD,
    sunDir: st.sunDir,
    moonDir: st.moonDir,
    moonFraction: st.moonFraction,
    daylight: st.daylight,
    warmth: st.warmth,
    light: st.light,
    // World directions, as the stars': the naked-eye planets, and every shower's radiant in the
    // manifest's `showers` order, up or not, so a viewer can pin any shower to its peak.
    solarLon: st.solarLon,
    planets: planetPositions(new Date(st.time)).map((p) => ({ name: p.name, dir: applyMatrix(st.starMatrix, p.dir), mag: p.mag, tint: p.tint })),
    radiants: SHOWERS.map((s) => applyMatrix(st.starMatrix, equatorialVector(s.ra, s.dec))),
  };
}
const skyOut = skyRecord(timeArg, at, place, state);
// Every time of day the game's HUD steps through, on the export's date, so a viewer can switch
// them live. The export's own moment is one of them: --time noon is the game's "day" (its "noon"
// puts the sun overhead), --time night its "night"; sunrise, sunset and an ISO time are extra.
const ownTime = { noon: "day", night: "night", sunrise: "sunrise", sunset: "sunset" }[timeArg] ?? "export";
const times = ["dawn", "day", "noon", "dusk", "twilight", "night"];
if (!times.includes(ownTime)) times.splice({ sunrise: 1, sunset: 3 }[ownTime] ?? 0, 0, ownTime);
const skies = times.map((name) => {
  let rec = skyOut, st = state;
  if (name !== ownTime) {
    const when = sky.effectiveTime(name, at0, place), from = sky.skyPlace(name, when, place);
    st = sky.skyState(when, from);
    rec = skyRecord(name, when, from, st);
  }
  dump(`star_dir_${name}`, starsAt(st));
  return { name, ...rec };
});

// --- signposts, genre marks and the redwood's plaque (Signposts.tsx, GroveMarks.tsx, CorpusRedwood.tsx) ---
// Finished strings and places only; the viewer lays out and paints the faces.
const signs = forest.signs.filter((sg) => within(sg.x, sg.z)).flatMap((sg) => {
  const g = groveByGenre(forest, sg.genre);
  if (!g) return [];
  const sp = SPECIES[speciesFor(g.genre)];
  return [{ x: sg.x, z: sg.z, yaw: sg.yaw, genre: g.genre, label: g.label, meta: `${g.bookCount} trees`, color: g.color,
    common: sp.common, latin: sp.latin }];
});
/** drawGenreMark (genreMarks.ts) as an SVG on its 1024 grid: band, paper rule, ink disc, glyph. */
function markSvg(band, genre) {
  const gl = glyphFor(genre);
  const paths = gl.strokes.map((st) =>
    `<path d="${st.d}" fill="${st.fill ? (st.fill === "ink" ? MARK_INK : MARK_PAPER) : "none"}"/>`).join("");
  return `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">`
    + `<circle cx="512" cy="512" r="${MARK_BAND_R}" fill="${band}"/>`
    + `<circle cx="512" cy="512" r="313" fill="none" stroke="${MARK_PAPER}" stroke-width="17"/>`
    + `<circle cx="512" cy="512" r="273" fill="${MARK_INK}"/>`
    + `<g transform="translate(312 312) scale(4)" stroke="${MARK_PAPER}" stroke-width="${gl.width}" stroke-linecap="round" stroke-linejoin="round">${paths}</g></svg>`;
}
// GroveMarks.tsx: the band at 2.5 m, the canvas's top turned toward the grove.
const MARK_R = 2.5, MARK_PX = 512;
const marks = forest.circuit.filter((wp) => within(wp.x, wp.z)).map((wp) => {
  const g = groveByGenre(forest, wp.genre);
  const toward = g ? Math.atan2(g.z - wp.z, g.x - wp.x) : 0;
  return { x: wp.x, z: wp.z, y: 0.07, turn: Math.atan2(-Math.cos(toward), -Math.sin(toward)),
    radius: MARK_R * (MARK_PX / 2) / (MARK_BAND_R * MARK_PX / 1024), genre: wp.genre, svg: markSvg(g?.color ?? "#888888", wp.genre) };
});
// Where the lantern trail leads for each grove (World.tsx LanternTrail), in the tour's order.
const trails = forest.circuit.flatMap((wp) => {
  const g = groveByGenre(forest, wp.genre);
  if (!g) return [];
  const a = groveApproach(g);
  return [{ genre: g.genre, x: a.x, z: a.z }];
});
// What the guided tour is planned from (tour.ts, leadIn.ts) and what it says. It rides no spur.
const tourFacts = { books: forest.trees.length, groves: forest.groves.length };
const tour = {
  ring: forest.ringPath.map((p) => [p.x, p.z]),
  spokes: forest.roadLines.filter((l) => l.kind === "spoke").map((l) => l.pts),
  radii: forest.roadLines.filter((l) => l.kind === "ring").map((l) => Math.hypot(...l.pts[0])),
  stops: forest.circuit.map(({ genre, x, z }) => ({ genre, x, z })),
  signs: forest.signs.map(({ genre, x, z }) => ({ genre, x, z })),
  roads: forest.roads.filter((r) => r.kind !== "spur").map((r) => [r.ax, r.az, r.bx, r.bz]),
  plazas: forest.plazas.map(({ x, z, r }) => ({ x, z, r })),
  groves: forest.groves.map(({ genre, label, color, narration }) => ({ genre, label, color, narration })),
  welcome: tourIntro(tourFacts, false), welcomeBack: tourIntro(tourFacts, true),
  lapDone: fillScript(TOUR_LAP_DONE, tourFacts), farewell: fillScript(TOUR_FAREWELL, tourFacts),
};
/** The hub's compass rose (CompassRose.tsx), its drawing recorded for the viewer to replay (Canvas.swift). */
function compassRose() {
  const size = 2048, ops = [];
  const ctx = new Proxy({}, {
    get: (_, k) => (...a) => { ops.push([k, ...a]); },
    set: (_, k, v) => { ops.push([k, v]); return true; },
  });
  // CompassRose.tsx FLARE_MARGIN: 0.4 m of clear paving round the root flare.
  drawCompassRose(ctx, size, (forest.corpusTree.baseRadius + 0.4) / ROSE_R);
  return { y: ROSE_Y, radius: ROSE_R, drawing: { width: size, height: size, ops, gradients: [] } };
}
const rose = within(0, 0) ? compassRose() : null;
// CorpusRedwood.tsx RedwoodPlaque. Its body is REDWOOD_BODY there; keep the two in step.
const REDWOOD_BODY =
  "One tree for the whole library. It grows by the same rule as every book tree, doubled: " +
  "3.4 m of height for each doubling of the corpus's chunks. It carries one limb per book, " +
  "the biggest books lowest, and each limb reaches toward that book's own tree in the forest. " +
  "The trunk is as thick as its limbs together: at any height its cross-section is the sum of " +
  "theirs above it. Click the tree or press B to browse every book and jump to its tree.";
const plaques = [];
{
  const c = forest.corpusTree;
  const x = Math.cos(HUB_PLAQUE_DIR) * HUB_PLAQUE_DIST, z = Math.sin(HUB_PLAQUE_DIR) * HUB_PLAQUE_DIST;
  if (within(x, z)) plaques.push({ x, z, yaw: Math.atan2(x, z), title: "The Corpus Redwood",
    byline: `${c.limbs} books · ${c.totalChunks.toLocaleString("en-US")} chunks · ${Math.round(c.height)} m`, body: REDWOOD_BODY });
}

// --- the drone's fly-in (droneScript.ts), as the game flies it: one camera pose per frame ---
let flyin = null;
if (flyArg) {
  const { droneFlight, droneSite } = game("droneScript");
  const [fps, t0, t1] = flyArg.map(Number);
  const flight = droneFlight(droneSite(forest));
  const frames = [];
  for (let f = Math.round(t0 * fps); f <= Math.round(t1 * fps); f++) frames.push(flight.pose(f / fps));
  flyin = { fps, t0, t1, duration: flight.duration, frames };
}

/** The season's wood color over the photo bark (Trees.tsx), linear. */
function barkTintOf(name) {
  const w = new THREE.Color(SEASONS[name].wood).lerp(new THREE.Color("#ffffff"), 0.55);
  return [w.r, w.g, w.b];
}

const manifest = {
  season, region, files, chunks, leafShapes, sprays, redwood, roads, curbs: curbOut, groves,
  ground: [ground.r, ground.g, ground.b],
  barkTint: barkTintOf(season),
  // Each season's look, for a viewer that switches them: the files with that suffix, and these.
  seasons: Object.fromEntries(SEASON_NAMES.map((n) => {
    const gr = groundOf(n);
    return [n, { density: SEASONS[n].density, ground: [gr.r, gr.g, gr.b], barkTint: barkTintOf(n) }];
  })),
  textures: "textures",
  worldRadius: forest.worldRadius,
  home: forest.home,
  sky: skyOut,
  // Every time of day, in the order the game steps through them, and which one `sky` is.
  skies, time: ownTime, showers: SHOWERS,
  litter: litterOut,
  signs, marks, plaques, trails, tour, rose,
  // The colored ring at each grove's center (World.tsx).
  // The minimap (HUD.tsx), and where a jump from it lands.
  map: {
    rings: forest.roadLines.filter((l) => l.kind === "ring").map((l) => Math.hypot(...l.pts[0])),
    groves: forest.groves.map((g) => {
      const { common, latin } = SPECIES[speciesFor(g.genre)];
      return { genre: g.genre, label: g.label, color: g.color, tree: { common, latin }, x: g.x, z: g.z, radius: g.radius, stand: groveApproach(g) };
    }),
    exhibits: forest.exhibits.map((e) => ({ id: e.id, label: e.label, x: e.x, z: e.z, stand: exhibitApproach(e) })),
  },
  rings: forest.groves.filter((g) => within(g.x, g.z)).map((g) => ({ genre: g.genre, x: g.x, z: g.z, color: g.color })),
  flyin,
  // What the cart drives round besides the trees: the redwood and the plinths.
  obstacles: forest.obstacles.map(({ x, z, r }) => ({ x, z, r })),
  // Each tree's `light` is the reach and height of its night light (Trees.tsx treeLight), and `wood`
  // its first vertex in its grove's bark and how many it has.
  trees: forest.trees.map((t) => {
    const e = treeExtent(forest.chunks[t.chunk].bark.pos, t.woodStart, t.woodCount, t.x, t.z);
    // The book without its limbs, for its card.
    const { periods, ...book } = t.book;
    return { x: t.x, z: t.z, slug: t.book.slug, book, chunk: t.chunk, trunk: t.trunkRadius, height: t.height, wood: [t.woodStart, t.woodCount], light: [Math.max(e.radius * 1.1, t.trunkRadius * 4), Math.max(e.maxY, 1)] };
  }),
};
writeFileSync(join(out, "manifest.json"), JSON.stringify(manifest));
// The game's textures and sounds, and the native forest's floors where fetch_polyhaven.py has fetched them,
// so the export needs nothing else on this machine.
cpSync(join(web, "public/textures"), join(out, "textures"), { recursive: true });
cpSync(join(web, "public/sounds"), join(out, "sounds"), { recursive: true });
cpSync(join(web, "public/moots"), join(out, "moots"), { recursive: true });
for (const floor of ["forrest_ground_01", "leaves_forest_ground"]) {
  for (const map of ["diff_2k.jpg", "nor_gl_2k.jpg"]) {
    const from = join(homedir(), "Library/Caches/knowledge_press/polyhaven", floor, map);
    if (existsSync(from)) cpSync(from, join(out, "textures/ground", floor, map));
    else console.log(`no ${floor}/${map}: run scripts/forest3d/fetch_polyhaven.py for the photo floor`);
  }
}
console.log(`sky: ${timeArg} at ${at.toISOString()} (${skyOut.timeZone}), sun ${skyOut.sunAltitude.toFixed(1)} deg up, `
  + `moon ${(state.moonFraction * 100).toFixed(0)}% lit`);
console.log(`${chunks.length} groves, ${chunks.reduce((n, c) => n + c.leaves, 0)} leaves, redwood ${redwood ? "yes" : "no"}, `
  + (sprays ? `sprays ${sprays.variants} x ${sprays.perLeaf} a species (${sprays.leaves} leaves drawn), ` : "")
  + `roads ${roads.length}, grove grounds ${groves.length}, signs ${signs.length}, marks ${marks.length}, plaques ${plaques.length}, grass ${litterOut.grass}, rocks ${litterOut.rocks} -> ${out}`);
