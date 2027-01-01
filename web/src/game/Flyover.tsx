import { type ThreeEvent, useFrame } from "@react-three/fiber";
import { useEffect, useMemo, useRef, useState } from "react";
import { Box3, type Group, Mesh, MeshStandardMaterial, type Object3D, Vector3 } from "three";
import { GLTFLoader } from "three/examples/jsm/loaders/GLTFLoader.js";
import { MeshoptDecoder } from "three/examples/jsm/libs/meshopt_decoder.module.js";
import { BOOKS } from "./catalog";
import { UFO_CAM } from "./cinema";
import { activeEvent } from "./events";
import type { Forest } from "./forest";
import { AIRSHIP_LENGTH, airshipAt, airshipCrateAt, airshipPassAt, crateAt, flyoverAt, flyoverCue, flyoverSound, type FlyoverWorld, LENGTH } from "./flyoverScript";
import { mooringMast } from "./MooringField";
import { LIGHTS, lightsUp } from "./newYearDrop";
import { sim } from "./sim";
import { lamps } from "./sky";
import { useGame } from "./store";
import { PAD_TOP, PAVE_Y, WEDGE } from "./visitorScript";
import { setWing, wingCue } from "./wingSound";

/**
 * The Cyberwing: an Art Techno clipper, drawn in Nano Banana and modeled in
 * Meshy ("Cyberwing Aperture"), crossing the sky now and then, and now and
 * then landing on the landing field to leave a crate of books (flyoverScript.ts).
 * The mesh is public/models/cyberwing.glb, decimated in Blender from 511k to
 * 61k triangles (custom normals cleared, then smoothed by angle at 35 degrees),
 * its maps cut to 1024 px WebP and its geometry meshopt-compressed, to stay
 * under the repo's 1000 KB file check (967 KB). Landed and seen up close it
 * looks the same as a 153k cut. Its nose is modeled along -x.
 * The raw export is kept in ~/Documents/art_techno/meshy-raw (cyberwing-v1_...).
 */

const MODEL_URL = "models/cyberwing.glb";
/**
 * The Book Courier, the airship: drawn from art_techno prompts airship-v3.txt and modeled in Meshy
 * (meshy-raw/airship-v3_...), remeshed there to 37k triangles. The mesh is kept as it is; only its
 * maps are cut to 1024 px WebP and its geometry meshopt-compressed (680 KB).
 * Its nose is modeled along -x. Its mast is MooringField.tsx.
 */
const AIRSHIP_URL = "models/airship.glb";

/** The crate: 1.4 m long, 1 m wide and high. */
const CRATE = [1.4, 1.0, 1.0] as const;
/** From the pad's center to the crate's, along the ramp: past its foot and clear of the landed craft. */
const CRATE_DIST = Math.max(WEDGE.to + 1.3, LENGTH / 2 + 1);

/**
 * What the flights clear in this forest, and the landing field's pad, which
 * the export writes out for the Mac to fly the same flights.
 *
 * :param forest: The forest.
 * :param padFree: False while an event has the landing field.
 */
export function flyoverWorld(forest: Forest, padFree = true): FlyoverWorld {
  let radius = 0, treeTop = 0;
  for (const t of forest.trees) {
    radius = Math.max(radius, Math.hypot(t.x, t.z));
    treeTop = Math.max(treeTop, t.height);
  }
  const field = forest.exhibits.find((e) => e.id === "landing");
  let pad: FlyoverWorld["pad"] = null;
  if (field) {
    // The plaza's frame, as LandingField.tsx turns it: +x toward the road, the ramp at WEDGE.bearing.
    const face = Math.atan2(-(field.roadZ - field.z), field.roadX - field.x);
    const lx = Math.cos(WEDGE.bearing) * CRATE_DIST, lz = Math.sin(WEDGE.bearing) * CRATE_DIST;
    const x = field.x + lx * Math.cos(face) + lz * Math.sin(face), z = field.z - lx * Math.sin(face) + lz * Math.cos(face);
    pad = { x: field.x, z: field.z, top: PAD_TOP, crate: [x, PAVE_Y + CRATE[1] / 2, z], crateYaw: face - WEDGE.bearing };
  }
  return { radius, redwoodTop: forest.corpusTree.height, treeTop, pad: padFree ? pad : null, mast: mooringMast(forest) };
}

/** `?flyover=T` starts the flights' clock at T seconds and lets it run, like Flyover.swift's --flyover. */
const START = (() => {
  if (typeof window === "undefined") return null;
  const v = new URLSearchParams(window.location.search).get("flyover");
  return v === null ? null : Number(v);
})();

/** Loads a model once; null until it arrives. */
function useModel(url = MODEL_URL): Object3D | null {
  const [model, setModel] = useState<Object3D | null>(null);
  useEffect(() => {
    let live = true;
    new GLTFLoader().setMeshoptDecoder(MeshoptDecoder).load(url, (gltf) => {
      if (live) setModel(gltf.scene);
    });
    return () => {
      live = false;
    };
  }, [url]);
  useEffect(() => () => {
    model?.traverse((o) => {
      if (!(o instanceof Mesh)) return;
      o.geometry.dispose();
      const m = o.material as MeshStandardMaterial;
      for (const t of [m.map, m.normalMap, m.metalnessMap, m.roughnessMap]) t?.dispose();
      m.dispose();
    });
  }, [model]);
  return model;
}

/**
 * The craft at rest: centered on the origin, nose along +x, `length` meters long.
 *
 * :param url: Which model: the Cyberwing, or the airship.
 * :param length: Its length, nose to tail.
 */
export function FlyoverCraft({ url = MODEL_URL, length = LENGTH }: { url?: string; length?: number }) {
  const model = useModel(url);
  const fit = useMemo(() => {
    if (!model) return null;
    const box = new Box3().setFromObject(model);
    const size = box.getSize(new Vector3()), mid = box.getCenter(new Vector3());
    return { scale: length / size.x, mid };
  }, [model, length]);
  if (!model || !fit) return null;
  return (
    // Turned half round about y, the -x nose points along +x.
    <group rotation={[0, Math.PI, 0]} scale={fit.scale}>
      <primitive object={model} position={[-fit.mid.x, -fit.mid.y, -fit.mid.z]} />
    </group>
  );
}

/**
 * Its lights, as an airship's under the UK Rules of the Air (2007, rule 54), in FlyoverCraft's
 * frame (nose along +x, starboard +z), meters, measured off the model. At dusk and night, steady:
 * white on the nose, red to port and green to starboard (on the tail fins' tips), white on the
 * stern. Day and night, its anti-collision light: red, flashing, on top of the upper tail fin.
 * By day the steady ones are unlit lenses. (The colors are not the beacon's #ff0606, which the
 * export makes blink only at night; the flasher is STROBE, which blinks by day too.)
 */
const NAV_LIGHTS: { at: [number, number, number]; color: string; lens: string }[] = [
  { at: [18.05, 0.36, 0], color: "#fff6e0", lens: "#8a877c" },
  { at: [-14.9, 0.4, -4.1], color: "#ff3322", lens: "#5c1a14" },
  { at: [-14.9, 0.4, 4.1], color: "#1aff5a", lens: "#145c26" },
  { at: [-18.15, 0.33, 0], color: "#fffaf0", lens: "#8a877c" },
];
const ANTI_COLLISION: [number, number, number] = [-13.06, 5.65, 0];
export const STROBE = "#ff0a0a";
const LIGHT_R = 0.225;

const SEEN = new Vector3();

/** The airship at rest, as FlyoverCraft, with its lights. */
export function AirshipCraft() {
  const lit = useGame((s) => lamps(s.sky).lit);
  const mats = useMemo(
    () => NAV_LIGHTS.map((l) => new MeshStandardMaterial({ color: l.lens, emissive: l.color, emissiveIntensity: 0, roughness: 0.3 })),
    [],
  );
  NAV_LIGHTS.forEach((l, i) => {
    mats[i].color.set(lit ? l.color : l.lens);
    mats[i].emissiveIntensity = lit ? 3 : 0;
  });
  const strobe = useMemo(() => new MeshStandardMaterial({ color: "#5c0808", emissive: STROBE, emissiveIntensity: 0, roughness: 0.4 }), []);
  useEffect(() => () => {
    mats.forEach((m) => m.dispose());
    strobe.dispose();
  }, [mats, strobe]);
  const here = useRef<Group>(null);
  // The flasher: a quarter second in every second and a half, as the beacons (WindSculptures.tsx
  // Beacon). Far off, the lights come down toward plain white as the fog thins the hull, so they
  // go into the fog with it rather than hang in the sky after it has gone; the fog dims them too.
  useFrame(({ clock, camera, scene }) => {
    const density = scene.fog && "density" in scene.fog ? (scene.fog.density as number) : 0;
    const d = here.current ? camera.position.distanceTo(here.current.getWorldPosition(SEEN)) : 0;
    const k = 1 + 2 * Math.exp(-((density * d) ** 2));
    mats.forEach((m) => (m.emissiveIntensity = lit ? k : 0));
    strobe.emissiveIntensity = clock.elapsedTime % 1.5 < 0.25 ? k : 0;
  });
  return (
    <group ref={here}>
      <FlyoverCraft url={AIRSHIP_URL} length={AIRSHIP_LENGTH} />
      {NAV_LIGHTS.map((l, i) => (
        <mesh key={i} position={l.at} material={mats[i]}>
          <sphereGeometry args={[LIGHT_R, 12, 8]} />
        </mesh>
      ))}
      <mesh position={ANTI_COLLISION} material={strobe}>
        <sphereGeometry args={[LIGHT_R, 12, 8]} />
      </mesh>
    </group>
  );
}

/** The crate of books, centered on the origin, long along x: obsidian ruled in copper, gold at the corners, a green die on top. */
export function FlyoverCrate() {
  const m = useMemo(() => ({
    obsidian: new MeshStandardMaterial({ color: "#161d1a", metalness: 0.55, roughness: 0.3, flatShading: true }),
    copper: new MeshStandardMaterial({ color: "#c77c48", metalness: 0.8, roughness: 0.32, flatShading: true }),
    gold: new MeshStandardMaterial({ color: "#d4af5a", metalness: 0.85, roughness: 0.26, flatShading: true }),
    die: new MeshStandardMaterial({ color: "#2f8f74", emissive: "#2f8f74", emissiveIntensity: 1.2, roughness: 0.3 }),
  }), []);
  useEffect(() => () => Object.values(m).forEach((x) => x.dispose()), [m]);
  const [w, h, d] = CRATE;
  const corners = [-1, 1].flatMap((sx) => [-1, 1].flatMap((sy) => [-1, 1].map((sz) => [sx * (w / 2 - 0.06), sy * (h / 2 - 0.06), sz * (d / 2 - 0.06)] as const)));
  return (
    <group>
      <mesh material={m.obsidian} castShadow><boxGeometry args={[w, h, d]} /></mesh>
      {[-0.4, 0, 0.4].map((x) => (
        <mesh key={x} position={[x, 0, 0]} material={m.copper}><boxGeometry args={[0.06, h + 0.02, d + 0.02]} /></mesh>
      ))}
      {corners.map((p, i) => (
        <mesh key={i} position={p} material={m.gold}><boxGeometry args={[0.16, 0.16, 0.16]} /></mesh>
      ))}
      <mesh position={[0, h / 2 + 0.03, 0]} material={m.die}><boxGeometry args={[0.3, 0.06, 0.3]} /></mesh>
    </group>
  );
}

/** How near the cart must be to catch a crate, m. */
const CATCH_RANGE = 30;
/** From a catch to its book opening, ms: long enough to see the award it earned. */
const OPEN_AFTER = 3000;

/** A book for a caught crate: one not pressed or delivered yet if there is one, else one not pressed, else any. */
export function deliveryPick(library: string[], deliveries: string[], r: number): string {
  const have = new Set(library), had = new Set(deliveries);
  const fresh = BOOKS.filter((b) => !have.has(b.slug) && !had.has(b.slug));
  const pool = fresh.length ? fresh : BOOKS.filter((b) => !have.has(b.slug));
  const from = pool.length ? pool : BOOKS;
  return from[Math.min(from.length - 1, Math.floor(r * from.length))]!.slug;
}

/** The event on now, if any; the visitor's ride counts as its event. */
function eventNow() {
  if (typeof window === "undefined") return null;
  return UFO_CAM ? "visitor" : activeEvent(new Date(), window.location.search);
}

/**
 * The Cyberwing on its flights, there only while one is in the sky, and the crate a landing leaves;
 * while the visitor has the landing field, or over the holidays, when the New Year's fireworks
 * start there, or the drone show is on, it only passes over. And the airship: now and then it
 * crosses the forest high up, and in its event it moors at the mooring mast instead and brings a
 * crate of its own. A crate clicked from within CATCH_RANGE is caught: it goes, and opens a book
 * (Courier, achievements.ts).
 */
export function Flyover({ forest }: { forest: Forest }) {
  const event = useMemo(eventNow, []);
  const holidays = useMemo(() => LIGHTS || lightsUp(new Date()), []);
  const drones = useGame((s) => s.drones);
  const world = useMemo(() => flyoverWorld(forest, event !== "visitor" && !holidays && !drones), [forest, event, holidays, drones]);
  const moors = event === "airship" && !!world.mast;
  const group = useRef<Group>(null);
  const crate = useRef<Group>(null);
  const ship = useRef<Group>(null);
  const shipCrate = useRef<Group>(null);
  const clock = useRef(START ?? 0);
  /** Crates caught this visit, by flight: a caught one is gone. */
  const caught = useRef(new Set<string>());
  const boxes = () => [
    ["wing", crate.current, crateAt(clock.current, world)],
    ["ship", shipCrate.current, moors ? airshipCrateAt(clock.current, world) : null],
  ] as const;
  const catchCrate = (which: "wing" | "ship") => (e: ThreeEvent<MouseEvent>) => {
    const box = boxes().find(([w]) => w === which)?.[2];
    if (!box || caught.current.has(`${which}:${box.flight}`)) return;
    e.stopPropagation();
    const st = useGame.getState();
    const d = Math.hypot(box.pos[0] - sim.x, box.pos[2] - sim.z);
    if (d > CATCH_RANGE) {
      st.setToast(`A delivery crate · move closer to catch it · ${Math.ceil(d - CATCH_RANGE)} m`);
      return;
    }
    caught.current.add(`${which}:${box.flight}`);
    const slug = deliveryPick(st.library, st.deliveries, Math.random());
    st.catchDelivery(slug);
    window.setTimeout(() => { if (!useGame.getState().readingSlug) useGame.getState().openReader(slug); }, OPEN_AFTER);
  };
  // The engines go quiet when the forest goes.
  useEffect(() => () => setWing(null), []);
  useFrame((state, dt) => {
    const g = group.current;
    if (!g) return;
    const s = useGame.getState();
    const was = clock.current;
    if (!s.paused) clock.current += Math.min(dt, 0.1);
    const ear = state.camera.position;
    setWing(s.paused ? null : flyoverSound(clock.current, world, [ear.x, ear.y, ear.z]));
    const cue = flyoverCue(was, clock.current, world);
    if (cue) wingCue(cue.kind, Math.hypot(cue.at[0] - ear.x, cue.at[1] - ear.y, cue.at[2] - ear.z));
    for (const [which, c, b] of boxes()) {
      if (!c) continue;
      const box = b && !caught.current.has(`${which}:${b.flight}`) ? b : null;
      c.visible = !!box;
      if (box) {
        c.position.set(...box.pos);
        c.rotation.set(0, box.yaw, 0);
        c.scale.setScalar(Math.max(box.grow, 1e-3));
      }
    }
    const sh = ship.current, moor = moors ? airshipAt(clock.current, world) : airshipPassAt(clock.current, world);
    if (sh) {
      sh.visible = !!moor;
      if (moor) {
        sh.position.set(...moor.pos);
        sh.rotation.set(0, moor.yaw, 0);
      }
    }
    const at = flyoverAt(clock.current, world);
    g.visible = !!at;
    if (!at) return;
    g.position.set(...at.pos);
    g.rotation.set(0, at.yaw, 0);
  });
  return (
    <>
      <group ref={group} visible={false}>
        <FlyoverCraft />
      </group>
      <group ref={crate} visible={false} onClick={catchCrate("wing")}>
        <FlyoverCrate />
      </group>
      <group ref={ship} visible={false}>
        <AirshipCraft />
      </group>
      <group ref={shipCrate} visible={false} onClick={catchCrate("ship")}>
        <FlyoverCrate />
      </group>
    </>
  );
}
