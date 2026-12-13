import { useFrame } from "@react-three/fiber";
import { useEffect, useMemo, useRef, useState } from "react";
import { Box3, type Group, Mesh, MeshStandardMaterial, type Object3D, Vector3 } from "three";
import { GLTFLoader } from "three/examples/jsm/loaders/GLTFLoader.js";
import { MeshoptDecoder } from "three/examples/jsm/libs/meshopt_decoder.module.js";
import { UFO_CAM } from "./cinema";
import { activeEvent } from "./events";
import type { Forest } from "./forest";
import { crateAt, flyoverAt, type FlyoverWorld, LENGTH } from "./flyoverScript";
import { useGame } from "./store";
import { PAD_TOP, PAVE_Y, WEDGE } from "./visitorScript";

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

/** The crate: 1.4 m long, 1 m wide and high. */
const CRATE = [1.4, 1.0, 1.0] as const;
/** From the pad's center to the crate's, along the ramp: just past its foot. */
const CRATE_DIST = WEDGE.to + 1.3;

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
  if (field && padFree) {
    // The plaza's frame, as LandingField.tsx turns it: +x toward the road, the ramp at WEDGE.bearing.
    const face = Math.atan2(-(field.roadZ - field.z), field.roadX - field.x);
    const lx = Math.cos(WEDGE.bearing) * CRATE_DIST, lz = Math.sin(WEDGE.bearing) * CRATE_DIST;
    const x = field.x + lx * Math.cos(face) + lz * Math.sin(face), z = field.z - lx * Math.sin(face) + lz * Math.cos(face);
    pad = { x: field.x, z: field.z, top: PAD_TOP, crate: [x, PAVE_Y + CRATE[1] / 2, z], crateYaw: face - WEDGE.bearing };
  }
  return { radius, redwoodTop: forest.corpusTree.height, treeTop, pad };
}

/** `?flyover=T` holds the flights' clock at T seconds, for stills (Flyover.swift's --flyover too). */
const PINNED = (() => {
  if (typeof window === "undefined") return null;
  const v = new URLSearchParams(window.location.search).get("flyover");
  return v === null ? null : Number(v);
})();

/** Loads the craft once; null until it arrives. */
function useCraft(): Object3D | null {
  const [model, setModel] = useState<Object3D | null>(null);
  useEffect(() => {
    let live = true;
    new GLTFLoader().setMeshoptDecoder(MeshoptDecoder).load(MODEL_URL, (gltf) => {
      if (live) setModel(gltf.scene);
    });
    return () => {
      live = false;
    };
  }, []);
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

/** The craft at rest: centered on the origin, nose along +x, LENGTH meters long. */
export function FlyoverCraft() {
  const model = useCraft();
  const fit = useMemo(() => {
    if (!model) return null;
    const box = new Box3().setFromObject(model);
    const size = box.getSize(new Vector3()), mid = box.getCenter(new Vector3());
    return { scale: LENGTH / size.x, mid };
  }, [model]);
  if (!model || !fit) return null;
  return (
    // Turned half round about y, the -x nose points along +x.
    <group rotation={[0, Math.PI, 0]} scale={fit.scale}>
      <primitive object={model} position={[-fit.mid.x, -fit.mid.y, -fit.mid.z]} />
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

/** The landing field is free unless an event has it: then the craft only passes over. */
function padFree(): boolean {
  if (typeof window === "undefined") return true;
  return !UFO_CAM && activeEvent(new Date(), window.location.search) !== "visitor";
}

/** The craft on its flights, there only while one is in the sky, and the crate a landing leaves. */
export function Flyover({ forest }: { forest: Forest }) {
  const world = useMemo(() => flyoverWorld(forest, padFree()), [forest]);
  const group = useRef<Group>(null);
  const crate = useRef<Group>(null);
  const clock = useRef(PINNED ?? 0);
  useFrame((_, dt) => {
    const g = group.current;
    if (!g) return;
    const s = useGame.getState();
    if (PINNED === null && !s.paused) clock.current += Math.min(dt, 0.1);
    const c = crate.current, box = crateAt(clock.current, world);
    if (c) {
      c.visible = !!box;
      if (box) {
        c.position.set(...box.pos);
        c.rotation.set(0, box.yaw, 0);
        c.scale.setScalar(Math.max(box.grow, 1e-3));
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
      <group ref={crate} visible={false}>
        <FlyoverCrate />
      </group>
    </>
  );
}
