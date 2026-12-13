import { useEffect, useMemo, useState } from "react";
import { Box3, Mesh, MeshStandardMaterial, type Object3D, Vector3 } from "three";
import { GLTFLoader } from "three/examples/jsm/loaders/GLTFLoader.js";
import { MeshoptDecoder } from "three/examples/jsm/libs/meshopt_decoder.module.js";
import type { Exhibit } from "./exhibits";
import { reflectionMap } from "./FlameOfKnowledge";
import type { FlyoverMast } from "./flyoverScript";
import type { Forest } from "./forest";
import { ExhibitPlaque } from "./Signposts";
import { useGame } from "./store";
import { UplightFixtures, useUplitMaterials } from "./Uplights";
import { Beacon } from "./WindSculptures";

/**
 * The Mooring Mast: the Gilded Spire of Lumina (art_techno prompts pole-finial-v1.txt, modeled in
 * Meshy), standing all year at the forest's edge, where the Book Courier moors in the airship event
 * (flyoverScript.ts airshipAt). The mesh is public/models/mooring_mast.glb, cut in Blender from 193k
 * to 68k triangles and made 0.41 as wide and deep, its maps 1024 px WebP and its geometry
 * meshopt-compressed (639 KB). It stands on one low stone step, as tall as the moored airship's
 * hull needs to clear what is under it, and no less than MIN_HEIGHT.
 */

const MODEL_URL = "models/mooring_mast.glb";
const STEP_TOP = 0.5;
/** The mast's least height, meters, step to tip. */
const MIN_HEIGHT = 20;
/** How far the moored airship reaches from the mast, and what it clears under it. */
const REACH = 46;
const CLEAR = 8;
/** The crate's center from the mast's, toward the road. */
const CRATE_DIST = 4.2;

const MOORING_BODY =
  "Airships of the 1920s and 1930s rode at mooring masts: tall towers that held the ship by its " +
  "nose and let it swing with the wind. Here the mast is the Gilded Spire, an Art Techno pointer " +
  "with a processor at its heart. Now and then the Book Courier crosses the forest overhead, and " +
  "on its event days it comes in to this mast, rides here while it sets down a crate of books, " +
  "and leaves across the forest.";

/**
 * Where the mooring mast stands, its tip, and where the airship's crate goes; null when the forest
 * has no mooring field. Its tip is high enough that a moored hull clears any tree near it.
 *
 * :param forest: The forest.
 */
export function mooringMast(forest: Forest): FlyoverMast | null {
  const e = forest.exhibits.find((x) => x.id === "mooring");
  if (!e) return null;
  let tallest = 0;
  for (const t of forest.trees) if (Math.hypot(t.x - e.x, t.z - e.z) < REACH) tallest = Math.max(tallest, t.height);
  const top = STEP_TOP + Math.max(MIN_HEIGHT, tallest + CLEAR);
  const toward = Math.atan2(e.roadZ - e.z, e.roadX - e.x);
  return {
    x: e.x, z: e.z, base: STEP_TOP, top,
    crate: [e.x + Math.cos(toward) * CRATE_DIST, STEP_TOP + 0.5, e.z + Math.sin(toward) * CRATE_DIST],
    crateYaw: -toward,
  };
}

/** Loads the spire once, in its own materials; null until it arrives. */
function useMastModel(): { scene: Object3D; materials: MeshStandardMaterial[] } | null {
  const [model, setModel] = useState<{ scene: Object3D; materials: MeshStandardMaterial[] } | null>(null);
  useEffect(() => {
    let live = true;
    new GLTFLoader().setMeshoptDecoder(MeshoptDecoder).load(MODEL_URL, (gltf) => {
      const materials: MeshStandardMaterial[] = [];
      gltf.scene.traverse((o) => {
        if (!(o instanceof Mesh)) return;
        o.castShadow = true;
        o.receiveShadow = true;
        if (o.material instanceof MeshStandardMaterial) materials.push(o.material);
      });
      if (live) setModel({ scene: gltf.scene, materials });
    });
    return () => {
      live = false;
    };
  }, []);
  useEffect(() => () => {
    model?.scene.traverse((o) => {
      if (!(o instanceof Mesh)) return;
      o.geometry.dispose();
      const m = o.material as MeshStandardMaterial;
      for (const t of [m.map, m.normalMap, m.metalnessMap, m.roughnessMap]) t?.dispose();
      m.dispose();
    });
  }, [model]);
  return model;
}

export function MooringField({ exhibit, forest }: { exhibit: Exhibit; forest: Forest }) {
  const m = useMemo(() => ({ env: reflectionMap(), stone: new MeshStandardMaterial({ color: "#7d776c", roughness: 0.88 }) }), []);
  useEffect(() => () => Object.values(m).forEach((x) => x.dispose()), [m]);
  const model = useMastModel();
  const materials = useMemo(() => model?.materials ?? [], [model]);
  const daylight = useGame((s) => s.sky.daylight);
  for (const mat of materials) {
    mat.envMap = m.env;
    mat.envMapIntensity = 0.03 + 0.97 * daylight;
  }
  useUplitMaterials(materials, "#fff0dc", 0.6, 26);
  const fit = useMemo(() => {
    if (!model) return null;
    const box = new Box3().setFromObject(model.scene);
    const size = box.getSize(new Vector3()), mid = box.getCenter(new Vector3());
    return { size, mid, min: box.min.y };
  }, [model]);
  const mast = useMemo(() => mooringMast(forest), [forest]);
  const r = exhibit.obstacle;
  const height = mast ? mast.top - mast.base : MIN_HEIGHT;
  return (
    <group position={[exhibit.x, 0, exhibit.z]}>
      <ExhibitPlaque exhibit={exhibit} title="The Mooring Mast" byline="Art Techno · 2026" body={MOORING_BODY} aside={0.9} />
      <UplightFixtures radius={r + 0.35} count={3} pool={2.2} />
      {/* The cart collides with the step (exhibit.obstacle). */}
      <mesh position={[0, STEP_TOP / 2, 0]} material={m.stone} castShadow receiveShadow>
        <cylinderGeometry args={[r - 0.2, r, STEP_TOP, 8]} />
      </mesh>
      {model && fit ? (
        <group position={[0, STEP_TOP, 0]} scale={height / fit.size.y}>
          <primitive object={model.scene} position={[-fit.mid.x, -fit.min, -fit.mid.z]} />
        </group>
      ) : null}
      {/* Its red obstruction light, just under the tip where the airship's nose moors, blinking at night. */}
      <Beacon y={STEP_TOP + height - 0.3} r={0.2} />
    </group>
  );
}
