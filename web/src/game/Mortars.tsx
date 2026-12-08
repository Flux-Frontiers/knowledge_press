import { useEffect, useMemo } from "react";
import { BoxGeometry, type BufferGeometry, CircleGeometry, CylinderGeometry, InstancedMesh, Matrix4, MeshStandardMaterial } from "three";
import { mergeGeometries } from "three/examples/jsm/utils/BufferGeometryUtils.js";
import { batteries, LEANS, TUBE } from "./fireworks";
import type { Forest } from "./forest";

/**
 * The fireworks' mortars, in batteries all round the forest, out past where
 * the cart can go: a timber rack of five fanned tubes, and behind it three big
 * steel guns in a box of sand. The Mac app's are the same (Renderer.swift
 * buildMortars).
 */
export function Mortars({ forest }: { forest: Forest }) {
  const meshes = useMemo(() => {
    const at = batteries(forest.worldRadius).map((b) => new Matrix4().makeRotationY(b.yaw).setPosition(b.x, 0, b.z));
    return batteryParts().map(({ geometry, color, metalness }) => {
      const m = new InstancedMesh(geometry, new MeshStandardMaterial({ color, metalness, roughness: 0.7 }), at.length);
      at.forEach((t, i) => m.setMatrixAt(i, t));
      m.frustumCulled = false;
      m.castShadow = m.receiveShadow = true;
      return m;
    });
  }, [forest]);
  useEffect(() => () => meshes.forEach((m) => { m.geometry.dispose(); (m.material as MeshStandardMaterial).dispose(); m.dispose(); }), [meshes]);
  return <>{meshes.map((m, i) => <primitive key={i} object={m} />)}</>;
}

function batteryParts(): { geometry: BufferGeometry; color: string; metalness: number }[] {
  const box = (w: number, h: number, d: number, x: number, y: number, z: number) => new BoxGeometry(w, h, d).translate(x, y, z);
  // A tube and its dark mouth, leaning along the rack.
  const tube = (r: number, length: number, lean: number, x: number, y: number, z: number) => {
    const put = (g: BufferGeometry) => g.rotateX(lean).translate(x, y, z);
    return [
      put(new CylinderGeometry(r, r, length, 12, 1, true).translate(0, length / 2, 0)),
      put(new CircleGeometry(r * 0.86, 12).rotateX(-Math.PI / 2).translate(0, length + 0.004, 0)),
      put(new CylinderGeometry(r * 1.1, r * 1.1, 0.05, 12).translate(0, length - 0.025, 0)),
    ];
  };
  const rack = LEANS.map((lean, i) => tube(0.085, TUBE.length, lean, 0, TUBE.foot, (i - 2) * TUBE.gap));
  const guns = [-0.62, 0, 0.62].map((z) => tube(0.17, 1.4, 0, 0.95, 0.05, z));
  const all = (parts: BufferGeometry[]) => mergeGeometries(parts)!;
  return [
    { geometry: all(rack.flatMap((t) => [t[0]!, t[2]!])), color: "#8a4a2c", metalness: 0 },
    { geometry: all(guns.flatMap((t) => [t[0]!, t[2]!])), color: "#59605f", metalness: 0.4 },
    { geometry: all([...rack, ...guns].map((t) => t[1]!)), color: "#070707", metalness: 0 },
    { geometry: all([
      // The rack's rails and feet.
      box(0.04, 0.14, 1.7, -0.11, 0.17, 0), box(0.04, 0.14, 1.7, 0.11, 0.17, 0), box(0.04, 0.1, 2.0, -0.11, 0.62, 0), box(0.04, 0.1, 2.0, 0.11, 0.62, 0),
      box(0.9, 0.08, 0.1, 0, 0.04, -0.84), box(0.9, 0.08, 0.1, 0, 0.04, 0.84), box(0.26, 0.68, 0.05, 0, 0.36, -0.9), box(0.26, 0.68, 0.05, 0, 0.36, 0.9),
      // The sandbox.
      box(0.05, 0.5, 2.1, 0.6, 0.25, 0), box(0.05, 0.5, 2.1, 1.3, 0.25, 0), box(0.7, 0.5, 0.05, 0.95, 0.25, -1.05), box(0.7, 0.5, 0.05, 0.95, 0.25, 1.05),
    ]), color: "#7a6243", metalness: 0 },
    { geometry: all([box(0.68, 0.04, 2.08, 0.95, 0.42, 0)]), color: "#b59f72", metalness: 0 },
  ];
}
