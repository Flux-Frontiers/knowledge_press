#!/usr/bin/env node
// Writes the Forest's exhibits into a forest3d export, as the game builds them: each exhibit's
// React component (World.tsx EXHIBIT_VIEWS) is mounted with @react-three/test-renderer, which
// builds the three.js scene with no window or WebGL. Meshes are grouped by material, the still
// ones in world space and the ones that turn in their group's frame, with the rule each group
// turns by. Each exhibit's plaque joins the manifest's plaques. The Forest Viewer reads them
// (app/GutenbergKGKit/Sources/NativeForest/Exhibits.swift).
//
//   node scripts/forest3d/export_exhibits.mjs EXPORT_DIR [--only ID[,ID...]]
//
// Run it after export.mjs on the same EXPORT_DIR. Each exhibit is written as it is at night, with
// what the day changes in each material's `day` (floodlights, lamp lenses, brass glow); its point
// lights are night-only. So any time of day can be shown. --only rewrites just those exhibits.
// Vite compiles the game's TSX in Node.
import { writeFileSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const web = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const args = process.argv.slice(2);
const outDir = resolve(args[0] ?? "");
if (!args[0] || args[0].startsWith("--")) {
  console.error("usage: export_exhibits.mjs EXPORT_DIR [--only ID[,ID...]]");
  process.exit(2);
}
const onlyArg = args.indexOf("--only");
const only = onlyArg >= 0 ? new Set(args[onlyArg + 1].split(",")) : null;

// --- a browser's worth of globals, for the store and the canvas textures ---------------------
const store = new Map();
globalThis.window ??= globalThis;
globalThis.self ??= globalThis;
globalThis.localStorage ??= { getItem: (k) => store.get(k) ?? null, setItem: (k, v) => store.set(k, String(v)), removeItem: (k) => store.delete(k) };
globalThis.matchMedia ??= () => ({ matches: false, addEventListener() {}, removeEventListener() {} });
globalThis.requestAnimationFrame ??= (f) => setTimeout(() => f(performance.now()), 16);
globalThis.cancelAnimationFrame ??= (id) => clearTimeout(id);
// An event id the game does not know forces no event (events.ts activeEvent), so the landing
// field is exported as it is on most days, whatever today's date.
globalThis.location ??= { search: "?event=none", hash: "", href: "http://localhost/?event=none" };
/**
 * A canvas that records what the game draws on it, for the viewer to replay (Canvas.swift):
 * each call and property set as [name, ...args], gradients by index. It also keeps the first
 * solid color filled on it, the texture's background.
 */
function stubCanvas() {
  let style;
  const ops = [], gradients = [];
  const filled = () => { if (c.fill === undefined && typeof style === "string") c.fill = style; };
  const gradient = (kind) => (...args) => {
    const g = { kind, args, stops: [] };
    gradients.push(g);
    return { addColorStop: (at, color) => g.stops.push([at, color]), index: gradients.length - 1 };
  };
  const value = (v) => (v && typeof v === "object" && "index" in v ? { gradient: v.index } : v);
  const ctx = new Proxy({}, {
    get: (_, k) => {
      if (k === "createLinearGradient") return gradient("linear");
      if (k === "createRadialGradient") return gradient("radial");
      if (k === "measureText") return () => ({ width: 0 });
      return (...args) => { ops.push([k, ...args]); if (k === "fillRect" || k === "fill") filled(); };
    },
    set: (_, k, v) => { if (k === "fillStyle") style = v; ops.push([k, value(v)]); return true; },
  });
  const c = { width: 1, height: 1, style: {}, clientWidth: 1280, clientHeight: 800, toDataURL: () => "", ops, gradients,
    addEventListener() {}, removeEventListener() {},
    // test-renderer installs its WebGL mock as a global before three asks for a context.
    getContext: (id) => (id.startsWith("webgl") ? new globalThis.WebGL2RenderingContext(c) : ctx) };
  return c;
}
globalThis.document ??= {
  createElement: (t) => (t === "canvas" ? stubCanvas() : { style: {}, setAttribute() {}, appendChild() {} }),
  createElementNS: (_, t) => (t === "canvas" ? stubCanvas() : t === "img" ? new StubImage() : { style: {} }),
  body: { style: {}, appendChild() {}, removeChild() {} },
  addEventListener() {}, removeEventListener() {},
  hidden: false,
};
globalThis.screen ??= { width: 1920, height: 1080 };
Object.defineProperty(globalThis, "navigator", { value: { userAgent: "node", maxTouchPoints: 0 }, configurable: true });
globalThis.addEventListener ??= () => {};
globalThis.removeEventListener ??= () => {};
globalThis.IS_REACT_ACT_ENVIRONMENT = true;
globalThis.ProgressEvent ??= class extends Event { constructor(t, o = {}) { super(t); Object.assign(this, o); } };
// An <img> that "loads" at once at 1 x 1: GLTFLoader keeps the texture, and the export takes the
// image's bytes from the blob its src names (blobs below), not from the element.
class StubImage {
  constructor() { this.width = 1; this.height = 1; this.ls = {}; this.style = {}; }
  addEventListener(k, f) { (this.ls[k] ??= []).push(f); }
  removeEventListener() {}
  set src(u) { this._src = u; setTimeout(() => { this.onload?.(); (this.ls.load ?? []).forEach((f) => f.call(this, { target: this })); }, 0); }
  get src() { return this._src; }
}
globalThis.Image = StubImage;
/** Every blob URL made while loading, kept past revokeObjectURL so the export can read it. */
const blobs = new Map();
const makeURL = URL.createObjectURL.bind(URL);
URL.createObjectURL = (b) => { const u = makeURL(b); blobs.set(u, b); return u; };
// The game fetches its models from models/... (relative to the page); serve them from public/.
const local = (u) => typeof u === "string" && !/^[a-z]+:/.test(u);
const realFetch = globalThis.fetch;
globalThis.fetch = async (req, opts) => {
  const url = typeof req === "string" ? req : req.url;
  if (url.startsWith("http://local/")) return new Response(readFileSync(join(web, "public", url.slice(13))));
  return realFetch(req, opts);
};
const origRequest = globalThis.Request;
globalThis.Request = class extends origRequest { constructor(u, o) { super(local(u) ? `http://local/${u.replace(/^\//, "")}` : u, o); } };

const { createServer } = await import("vite");
const server = await createServer({ root: web, configFile: false, logLevel: "error", appType: "custom",
  server: { middlewareMode: true, hmr: false }, esbuild: { jsx: "automatic" } });
const load = (p) => server.ssrLoadModule(p);
const React = await import("react");
const { useFrame } = await import("@react-three/fiber");
const { default: TestRenderer } = await import("@react-three/test-renderer");

const { getForest } = await load("/src/game/forest.ts");
const forest = getForest();
console.log(`forest: ${forest.exhibits.length} exhibits`);
const wind = await load("/src/game/WindSculptures.tsx");
const { UplightFixtures: Uplights } = await load("/src/game/Uplights.tsx");
const { Cart, WHEEL_R, FRONT_WHEEL_R } = await load("/src/game/Cart.tsx");
/**
 * The cart as the game parks it in the book gallery, with that cart's books. Its three moving
 * groups turn here only so they export as nodes: the body, which the viewer drives, and the
 * axles, a meter of road a second, so their rates are radians a meter.
 */
function CartView() {
  const body = React.useRef(null), rear = React.useRef(null), front = React.useRef(null);
  useFrame((_, dt) => {
    body.current.rotation.y += dt;
    rear.current.rotation.x += dt / WHEEL_R;
    front.current.rotation.x += dt / FRONT_WHEEL_R;
  });
  return React.createElement("group", { ref: body }, React.createElement(Cart, { light: false, rearAxle: rear, frontAxle: front }));
}
const flyover = await load("/src/game/Flyover.tsx");
/**
 * The Cyberwing at rest and the crate it leaves on a landing, each turning only so it exports as
 * a node: node 0 the craft, node 1 the crate, which Flyover.swift places. Then the airship's:
 * node 2 the airship, node 3 the crate it brings to the mooring mast in its event.
 */
function FlyoverView() {
  const refs = [React.useRef(null), React.useRef(null), React.useRef(null), React.useRef(null)];
  useFrame((_, dt) => { for (const r of refs) r.current.rotation.y += dt; });
  return React.createElement(React.Fragment, null,
    ...[flyover.FlyoverCraft, flyover.FlyoverCrate, flyover.AirshipCraft, flyover.FlyoverCrate].map((Part, i) =>
      React.createElement("group", { key: i, ref: refs[i] }, React.createElement(Part))));
}
const VIEW = {
  cart: CartView,
  flyover: FlyoverView,
  mysterium: (await load("/src/game/Mysterium.tsx")).Mysterium,
  flame: (await load("/src/game/FlameOfKnowledge.tsx")).FlameOfKnowledge,
  helix: wind.HelixSculpture, darrieus: wind.DarrieusSculpture, savonius: wind.SavoniusSculpture,
  dna: wind.DnaSculpture, mast: wind.WeatherMast,
  sundial: (await load("/src/game/Sundial.tsx")).Sundial,
  gutenberg: (await load("/src/game/SpiritOfGutenberg.tsx")).SpiritOfGutenberg,
  landing: (await load("/src/game/LandingField.tsx")).LandingField,
  mooring: (await load("/src/game/MooringField.tsx")).MooringField,
  // Not in forest.exhibits: World.tsx mounts the Wheel on its own, beside the redwood.
  wayfarer: (await load("/src/game/WayfarersWheel.tsx")).WayfarersWheel,
  // The redwood's ring of floodlights, as CorpusRedwood.tsx mounts it; the tree itself is export.mjs's.
  redwood: () => React.createElement(Uplights, { radius: forest.corpusTree.baseRadius + 0.5, count: 6, pool: 3.5 }),
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const THREE = await load("three");
// Models in flight: an exhibit that loads one is not mounted until every load has called back.
let loading = 0, loaded = 0;
{
  // Vite leaves three to Node, so the game's components share Node's copy of the loader.
  const { GLTFLoader } = await import("three/examples/jsm/loaders/GLTFLoader.js");
  const original = GLTFLoader.prototype.load;
  GLTFLoader.prototype.load = function (url, onLoad, onProgress, onError) {
    loading++;
    return original.call(this, url, (gltf) => { loading--; loaded++; onLoad(gltf); }, onProgress,
      (err) => { loading--; (onError ?? console.error)(err); });
  };
}
const { useGame } = await load("/src/game/store.ts");
const { gust, MAST } = await load("/src/game/windRotors.ts");

const manifest = JSON.parse(readFileSync(join(outDir, "manifest.json"), "utf8"));
const region = manifest.region ?? null;
/** The game's store at full day or full night. */
function setDaylight(daylight) {
  const s = useGame.getState();
  useGame.setState({ sky: { ...s.sky, daylight, sunDir: manifest.sky.sunDir }, timeOfDay: daylight < 0.3 ? "night" : "day",
    paused: false, preferences: { ...s.preferences, motion: true } });
}

/** Spinners whose rate the gust scales (WindSculptures.tsx useSpinners); the others turn steadily. */
const GUSTED = new Set(["helix", "darrieus", "savonius", "dna", "mast"]);
/** The weather mast's moving groups in scene order (WindSculptures.tsx WeatherMast): the viewer ports their rules. */
const MAST_PARTS = ["spin", "vane", "swivel", "hinge"];
/** The Beacon's red light (WindSculptures.tsx): it blinks at night, from the frame clock. */
const BEACON = "ff2a1a";
/** The airship's tail light (Flyover.tsx STROBE): it blinks as a beacon does, by day too. */
const STROBE = "ff1e14";
const DT = 0.05;

const files = { ...manifest.files };
const redone = (id) => !only || only.has(id);
for (const k of Object.keys(files)) if (k.startsWith("exhibit_") && redone(k.split("_")[1])) delete files[k];
function dump(name, arr) {
  writeFileSync(join(outDir, `${name}.bin`), Buffer.from(arr.buffer, arr.byteOffset, arr.byteLength));
  files[name] = { dtype: arr.constructor.name, length: arr.length };
}
/** Texture images written into the export, by the blob URL the game loaded them from. */
const imageFiles = new Map();
const MAPS = ["map", "normalMap", "metalnessMap", "roughnessMap"];
async function writeImages(id, materials) {
  for (const mat of materials) {
    for (const k of MAPS) {
      const src = mat[k]?.image?.src, blob = src ? blobs.get(src) : null;
      if (!blob || imageFiles.has(src)) continue;
      const file = `exhibit_${id}_tex${imageFiles.size}.${blob.type.split("/")[1] || "bin"}`;
      writeFileSync(join(outDir, file), Buffer.from(await blob.arrayBuffer()));
      imageFiles.set(src, file);
    }
  }
}
/**
 * A floodlit material's glow (Uplights.tsx useUplitMaterials), read from the uniforms its shader
 * patch hands over: color, strength at the store's daylight, 1/e falloff in meters.
 */
function uplightOf(mat) {
  const shader = { uniforms: {}, vertexShader: "", fragmentShader: "" };
  mat.onBeforeCompile(shader, null);
  const u = shader.uniforms;
  if (!u.uplight) return null;
  return { color: `#${u.uplightColor.value.getHexString()}`, strength: u.uplight.value, falloff: u.uplightFalloff.value };
}
/** What the time of day changes in a material. */
function lampsOf(mat) {
  return { color: `#${mat.color.getHexString()}`, opacity: mat.opacity,
    emissive: mat.emissive ? `#${mat.emissive.getHexString()}` : "#000000", emissiveIntensity: mat.emissiveIntensity ?? 0 };
}
/** A texture: its image file in the export, or canvas: true for one the game paints at runtime. */
function textureOut(t) {
  if (!t) return null;
  const file = imageFiles.get(t.image?.src);
  const img = t.image;
  const fill = typeof img?.fill === "string" ? `#${new THREE.Color(img.fill).getHexString()}` : undefined;
  const canvas = img?.ops ? { width: img.width, height: img.height, ops: img.ops, gradients: img.gradients } : undefined;
  return { ...(file ? { image: file } : { canvas: true, fill, drawing: canvas }), repeat: t.wrapS === THREE.RepeatWrapping };
}
/**
 * The uv transform a material's textures share: their matrix (KHR_texture_transform), then
 * three's flipY, so the exported uvs sample a Metal texture (top row first) as they are.
 */
function uvTransform(mat) {
  const ts = MAPS.map((k) => mat[k]).filter(Boolean);
  if (!ts.length) return null;
  ts.forEach((t) => t.updateMatrix());
  const m = ts[0].matrix.clone();
  if (ts.some((t) => !t.matrix.equals(m) || t.flipY !== ts[0].flipY)) throw new Error("a material's textures differ in uv transform");
  if (ts[0].flipY) m.premultiply(new THREE.Matrix3().set(1, 0, 0, 0, -1, 1, 0, 0, 1));
  return m;
}

/** Adds a shape to a part, placed by `m`. Uvs only where a texture uses them. */
function append(part, g, m, id) {
  const nm = new THREE.Matrix3().getNormalMatrix(m);
  const P = g.attributes.position, N = g.attributes.normal, U = part.hasUV ? g.attributes.uv : null;
  if (part.hasUV && !U) throw new Error(`${id}: a textured mesh with no uvs`);
  const base = part.pos.length / 3;
  const v = new THREE.Vector3(), n = new THREE.Vector3(), u = new THREE.Vector2();
  for (let i = 0; i < P.count; i++) {
    v.fromBufferAttribute(P, i).applyMatrix4(m);
    part.pos.push(v.x, v.y, v.z);
    if (N) n.fromBufferAttribute(N, i).applyMatrix3(nm).normalize(); else n.set(0, 1, 0);
    part.normal.push(n.x, n.y, n.z);
    if (U) { u.fromBufferAttribute(U, i).applyMatrix3(part.uvm); part.uv.push(u.x, u.y); }
  }
  const flip = m.determinant() < 0;
  const idx = g.index ? Array.from({ length: g.index.count }, (_, i) => g.index.getX(i)) : Array.from({ length: P.count }, (_, i) => i);
  const start = g.drawRange.start, count = Math.min(g.drawRange.count, idx.length - start);
  for (let i = start; i + 2 < start + count; i += 3) {
    const [a, b, c] = [idx[i], idx[i + 1], idx[i + 2]];
    if (flip) part.index.push(base + a, base + c, base + b); else part.index.push(base + a, base + b, base + c);
  }
}

const exhibits = [];
const exhibitPlaques = [];
// The Wayfarer's Wheel joins the exhibits here. It is drawn as a fresh player sees it: no ride
// yet, so its studs and pin unlit and its rim plain bronze.
// The app leaves the ones added here out of its exhibit count, by id (ForestTrees.swift ForestGroves).
for (const e of [...forest.exhibits, { id: "wayfarer", x: forest.wayfarer.x, z: forest.wayfarer.z }, { id: "redwood", x: 0, z: 0 }, { id: "cart", x: 0, z: 0 },
  { id: "flyover", x: 0, z: 0 }]) {
  if (only && !only.has(e.id)) continue;
  if (region && e.id !== "cart" && e.id !== "flyover" && Math.hypot(e.x - region.x, e.z - region.z) > region.r + 10) continue;
  const View = VIEW[e.id];
  if (!View) throw new Error(`no view for exhibit ${e.id}`);
  const loadedBefore = loaded;
  setDaylight(1);
  const r = await TestRenderer.create(React.createElement(View, { exhibit: e, forest }));
  const root = r.scene.instance;
  // Models load asynchronously: wait until none is in flight and the mesh count settles.
  let meshes = -1, settled = false;
  for (let tries = 0; tries < 100 && !settled; tries++) {
    await sleep(100);
    let n = 0;
    root.traverse((o) => { if (o.isMesh) n++; });
    settled = loading === 0 && n === meshes && tries > 3;
    meshes = n;
  }
  if (!settled) throw new Error(`${e.id}: still loading after 10 s`);
  if (meshes <= 0) throw new Error(`${e.id} mounted with no meshes`);
  if (loaded > loadedBefore) console.log(`  ${e.id}: ${loaded - loadedBefore} model loaded`);

  // The day's values, then night: the same materials, plus the floodlights' pools.
  const byDay = new Map();
  root.traverse((o) => {
    if (o.isLight) throw new Error(`${e.id}: a ${o.type} by day; the viewer's point lights are night-only`);
    if (o.isMesh && !Array.isArray(o.material)) byDay.set(o.material, { ...lampsOf(o.material), uplight: uplightOf(o.material)?.strength ?? 0 });
  });
  await TestRenderer.act(async () => setDaylight(0));

  // The plaque: its click handler opens its text in the store; its group goes through the plaque path.
  const skip = new Set();
  // The Wheel has no lectern: a tap on the table itself opens its text, so the table is kept.
  for (const inst of e.id === "wayfarer" ? [] : r.scene.findAll((n) => typeof n.props.onClick === "function")) {
    useGame.setState({ plaque: null });
    inst.props.onClick({ stopPropagation() {} });
    const text = useGame.getState().plaque;
    if (!text) throw new Error(`${e.id}: a click target that opens no plaque`);
    const g = inst.instance;
    g.updateWorldMatrix(true, false);
    const p = new THREE.Vector3().setFromMatrixPosition(g.matrixWorld);
    exhibitPlaques.push({ x: p.x, z: p.z, yaw: g.rotation.y, title: text.title, byline: text.byline, body: text.body, exhibit: e.id });
    skip.add(g);
  }

  // Moving groups: tick one frame and see which local rotations change.
  const all = [];
  root.traverse((o) => all.push(o));
  const rest = new Map(all.map((o) => [o, { p: o.position.clone(), r: o.rotation.clone(), s: o.scale.clone(), v: o.visible }]));
  const mats = new Set();
  root.traverse((o) => { if (o.material && !Array.isArray(o.material)) mats.add(o.material); });
  await writeImages(e.id, mats);
  await r.advanceFrames(1, DT);
  const moving = [];
  for (const o of all) {
    const a = rest.get(o);
    const d = [o.rotation.x - a.r.x, o.rotation.y - a.r.y, o.rotation.z - a.r.z];
    if (!o.position.equals(a.p) || !o.scale.equals(a.s)) {
      // The sundial's painted shadow (Sundial.tsx stripe), hidden at rest: here the sun casts the real one.
      if (o.isMesh && !a.v) continue;
      throw new Error(`${e.id}: ${o.type} moves or scales; only turning groups are ported`);
    }
    if (d.every((v) => Math.abs(v) < 1e-9)) continue;
    moving.push({ o, d });
  }
  for (const o of all) { const a = rest.get(o); o.position.copy(a.p); o.rotation.copy(a.r); o.scale.copy(a.s); o.visible = a.v; }
  root.updateMatrixWorld(true);

  const nodes = moving.map(({ o, d }, i) => {
    let parent = -1, up = o.parent;
    while (up && up !== root) { const k = moving.findIndex((m) => m.o === up); if (k >= 0) { parent = k; break; } up = up.parent; }
    // The parent frame: the world, or the moving ancestor's frame.
    const pm = o.parent.matrixWorld.clone();
    if (parent >= 0) pm.premultiply(moving[parent].o.matrixWorld.clone().invert());
    const node = { parent, frame: pm.elements.slice(), position: o.position.toArray(), euler: [o.rotation.x, o.rotation.y, o.rotation.z],
      scale: o.scale.toArray() };
    node.kind = e.id === "mast" ? MAST_PARTS[i] : e.id === "cart" && i === 0 ? "cart" : e.id === "flyover" ? "flyover" : "spin";
    if (node.kind === "spin") node.rate = d.map((v) => v / ((GUSTED.has(e.id) ? gust(DT, e.x) : 1) * DT));
    if (GUSTED.has(e.id)) node.gustX = e.x;
    // The sock's droop, radians, from slack to full wind.
    if (node.kind === "hinge") node.sock = [MAST.sockSlack, MAST.sockFull];
    return node;
  });
  if (e.id === "mast" && nodes.length !== 4) throw new Error(`mast: ${nodes.length} moving groups, expected 4`);

  // Meshes, grouped by (node, material), in the node's frame or the world's.
  const materials = [];
  /** Material index by material, and by its exported record: the fixtures' copies share one. */
  const matIndex = new Map(), byRecord = new Map();
  const parts = new Map();
  const visible = (o) => { for (let a = o; a; a = a.parent) { if (!a.visible || skip.has(a)) return false; } return true; };
  const lights = [];
  root.traverse((o) => {
    if (o.isLight && visible(o)) {
      const p = new THREE.Vector3().setFromMatrixPosition(o.matrixWorld);
      lights.push({ type: o.type, pos: p.toArray(), color: `#${o.color.getHexString()}`, intensity: o.intensity, distance: o.distance ?? 0 });
    }
    if (!o.isMesh || !visible(o)) return;
    if (Array.isArray(o.material) || !o.geometry.attributes.position) throw new Error(`${e.id}: unsupported ${o.type}`);
    if (o.isInstancedMesh && o.instanceColor) throw new Error(`${e.id}: instance colors are not exported`);
    let node = -1;
    for (let a = o; a && a !== root; a = a.parent) { const k = moving.findIndex((m) => m.o === a); if (k >= 0) { node = k; break; } }
    const mat = o.material;
    if (!matIndex.has(mat)) {
      const lamps = lampsOf(mat), additive = mat.blending === THREE.AdditiveBlending;
      let day = byDay.get(mat);
      if (!day) {
        if (!additive) throw new Error(`${e.id}: a ${mat.type} that is only there at night`);
        day = { ...lamps, opacity: 0, uplight: 0 };
      }
      if (day.uplight > 0) throw new Error(`${e.id}: floodlit by day`);
      const rec = {
        type: mat.type, ...lamps, day,
        metalness: mat.metalness ?? 0, roughness: mat.roughness ?? 1, side: mat.side,
        transparent: mat.transparent, additive, vertexColors: mat.vertexColors,
        envMap: !!mat.envMap, uplight: uplightOf(mat), normalScale: mat.normalMap ? mat.normalScale.toArray() : null,
        beacon: [BEACON, STROBE].includes(mat.emissive?.getHexString()),
        strobe: mat.emissive?.getHexString() === STROBE,
      };
      for (const k of MAPS) rec[k] = textureOut(mat[k]);
      const key = JSON.stringify(rec);
      if (!byRecord.has(key)) { byRecord.set(key, materials.length); materials.push(rec); }
      matIndex.set(mat, byRecord.get(key));
    }
    const key = `${node}:${matIndex.get(mat)}`;
    if (!parts.has(key)) parts.set(key, { node, material: matIndex.get(mat), pos: [], normal: [], uv: [], index: [], hasUV: MAPS.some((k) => mat[k]), uvm: uvTransform(mat) });
    const part = parts.get(key);
    const frame = o.matrixWorld.clone();
    if (node >= 0) frame.premultiply(moving[node].o.matrixWorld.clone().invert());
    // An instanced mesh is written out as its copies.
    const copies = o.isInstancedMesh ? Array.from({ length: o.count }, (_, i) => {
      const im = new THREE.Matrix4(); o.getMatrixAt(i, im); return frame.clone().multiply(im);
    }) : [frame];
    for (const m of copies) append(part, o.geometry, m, e.id);
  });

  const ex = { id: e.id, label: e.label, year: e.year, x: e.x, z: e.z, nodes, materials, lights, parts: [] };
  // What its flights clear and where it lands (flyoverScript.ts), so the viewer flies the same ones.
  if (e.id === "flyover") {
    // A part export that leaves the landing field out leaves the pad out with it.
    const field = forest.exhibits.find((x) => x.id === "landing");
    const fieldIn = !!field && (!only || only.has("landing")) && (!region || Math.hypot(field.x - region.x, field.z - region.z) <= region.r + 10);
    ex.flyover = flyover.flyoverWorld(forest, fieldIn);
    // And one that leaves the mooring mast out, the airship's mooring.
    const mooring = forest.exhibits.find((x) => x.id === "mooring");
    if (!mooring || (only && !only.has("mooring")) || (region && Math.hypot(mooring.x - region.x, mooring.z - region.z) > region.r + 10)) ex.flyover.mast = null;
  }
  let k = 0, tris = 0;
  for (const part of parts.values()) {
    const name = `exhibit_${e.id}_${k++}`;
    dump(`${name}_pos`, new Float32Array(part.pos));
    dump(`${name}_normal`, new Float32Array(part.normal));
    if (part.hasUV) dump(`${name}_uv`, new Float32Array(part.uv));
    dump(`${name}_index`, new Uint32Array(part.index));
    ex.parts.push({ name, node: part.node, material: part.material, uv: part.hasUV });
    tris += part.index.length / 3;
  }
  exhibits.push(ex);
  console.log(`${e.id}: ${ex.parts.length} parts, ${materials.length} materials, ${nodes.length} moving, ${Math.round(tris)} triangles` +
    (lights.length ? `, ${lights.length} lights` : ""));
  await r.unmount();
}

/**
 * The visitor (LandingField.tsx), there only while its event is on: its meshes in the frames of its
 * named groups, which Visitor.swift moves as visitorScript.ts does. Lights that share a color all the
 * time are a part each, by tag; the tree is three shapes and its plain numbers.
 */
async function exportVisitor() {
  const e = forest.exhibits.find((x) => x.id === "landing");
  if (!e || (region && Math.hypot(e.x - region.x, e.z - region.z) > region.r + 10)) return null;
  const { search } = location;
  location.search = "?event=visitor";
  setDaylight(1);
  const r = await TestRenderer.create(React.createElement(VIEW.landing, { exhibit: e, forest }));
  location.search = search;
  const root = r.scene.instance;
  const byDay = new Map();
  root.traverse((o) => { if (o.isMesh) byDay.set(o.material, lampsOf(o.material)); });
  await TestRenderer.act(async () => setDaylight(0));
  root.updateMatrixWorld(true);

  // How many colors an instanced mesh's copies take turns in.
  const turns = { rim: 6, under: 3 }, tree = ["seg", "via", "die"];
  const moving = [];
  root.traverse((o) => { if (o.name && !turns[o.name] && !tree.includes(o.name)) moving.push(o); });
  const nodeOf = (o) => { for (let a = o; a; a = a.parent) { const k = moving.indexOf(a); if (k >= 0) return k; } return -1; };
  const count = {};
  const nodes = moving.map((o) => {
    const parent = nodeOf(o.parent), frame = o.parent.matrixWorld.clone();
    if (parent >= 0) frame.premultiply(moving[parent].matrixWorld.clone().invert());
    const nth = (count[o.name] = (count[o.name] ?? -1) + 1);
    return { kind: "visitor", name: o.name, nth, parent, frame: frame.elements.slice(), position: o.position.toArray(),
      euler: [o.rotation.x, o.rotation.y, o.rotation.z], scale: o.scale.toArray() };
  });

  const materials = [], matIndex = new Map(), parts = new Map();
  root.traverse((o) => {
    const node = nodeOf(o), isTree = tree.includes(o.name);
    if (!o.isMesh || (node < 0 && !isTree)) return;
    const mat = o.material;
    if (!matIndex.has(mat)) {
      matIndex.set(mat, materials.length);
      materials.push({ type: mat.type, ...lampsOf(mat), day: byDay.get(mat), metalness: mat.metalness ?? 0, roughness: mat.roughness ?? 1,
        // The dust too is drawn as added light there.
        side: mat.side, additive: mat.blending === THREE.AdditiveBlending || o.name === "dust" });
    }
    let g = o.geometry;
    if (mat.flatShading) {
      g = g.index ? g.toNonIndexed() : g.clone();
      g.computeVertexNormals();
    }
    const add = (tag, m) => {
      const key = `${node}:${matIndex.get(mat)}:${tag}`;
      if (!parts.has(key)) parts.set(key, { node, material: matIndex.get(mat), tag, pos: [], normal: [], index: [] });
      append(parts.get(key), g, m, "visitor");
    };
    if (isTree) return add(o.name, new THREE.Matrix4());
    const frame = o.matrixWorld.clone().premultiply(moving[node].matrixWorld.clone().invert());
    if (!o.isInstancedMesh) return add("", frame);
    for (let i = 0; i < o.count; i++) {
      const im = new THREE.Matrix4();
      o.getMatrixAt(i, im);
      add(turns[o.name] ? `${o.name}${i % turns[o.name]}` : "", frame.clone().multiply(im));
    }
  });

  const lamp = r.scene.findAll((n) => n.instance.isPointLight)[0].instance;
  const out = { id: "visitor", x: e.x, z: e.z, nodes, materials, parts: [],
    // The plaza's frame, +x toward the road.
    frame: moving.find((o) => o.name === "craft").parent.matrixWorld.elements.slice(),
    lights: [{ type: lamp.type, pos: new THREE.Vector3().setFromMatrixPosition(lamp.matrixWorld).toArray(), color: `#${lamp.color.getHexString()}`, intensity: 1, distance: lamp.distance }] };
  [...parts.values()].forEach((part, k) => {
    const name = `exhibit_visitor_${k}`;
    dump(`${name}_pos`, new Float32Array(part.pos));
    dump(`${name}_normal`, new Float32Array(part.normal));
    dump(`${name}_index`, new Uint32Array(part.index));
    out.parts.push({ name, node: part.node, material: part.material, uv: false, tag: part.tag });
  });
  const { artTree, dieOrder } = await load("/src/game/artTree.ts");
  const grown = artTree();
  out.tree = { ...grown, order: dieOrder(grown) };
  await r.unmount();
  console.log(`visitor: ${out.parts.length} parts, ${materials.length} materials, ${nodes.length} moving`);
  return out;
}
if (redone("visitor")) manifest.visitor = await exportVisitor();

manifest.files = files;
manifest.exhibits = [...(manifest.exhibits ?? []).filter((e) => !redone(e.id)), ...exhibits];
manifest.plaques = [...(manifest.plaques ?? []).filter((p) => !p.exhibit || !redone(p.exhibit)), ...exhibitPlaques];
writeFileSync(join(outDir, "manifest.json"), JSON.stringify(manifest));
console.log(`exhibits ${exhibits.length}, plaques ${exhibitPlaques.length} -> ${outDir}`);
await server.close();
