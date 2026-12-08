import { useEffect, useMemo } from "react";
import { useFrame } from "@react-three/fiber";
import { BufferGeometry, Color, DoubleSide, Float32BufferAttribute, Group, InstancedMesh, Matrix4, MeshStandardMaterial, Vector3 } from "three";
import { fenceParts, type FencePart, fenceRing, PANEL, trace } from "./fenceParts";
import type { Forest } from "./forest";
import { useNightLamps } from "./Uplights";

const COLORS = { iron: "#151b18", copper: "#c77c48", gold: "#d4af5a", die: "#2f8f74" };
/** Panels drawn in full each way from the one nearest the camera, about 60 m. */
const NEAR = 20;

/**
 * The fence round the forest (fenceParts.ts). The panels near the camera are solid.
 * The rest are flat and see-through, a picket being thinner than a pixel there.
 * All of them hang on a group that turns by whole panels to follow the camera.
 */
export function Fence({ forest }: { forest: Forest }) {
  const night = useNightLamps();
  const fence = useMemo(() => {
    const ring = fenceRing(forest.worldRadius);
    const near = 2 * NEAR + 1;
    const solid = fenceParts();
    const metal = new MeshStandardMaterial({ vertexColors: true, metalness: 0.2, roughness: 0.6 });
    const gold = new MeshStandardMaterial({ color: COLORS.gold, emissive: COLORS.gold, metalness: 0.2, roughness: 0.5 });
    const die = new MeshStandardMaterial({ color: COLORS.die, emissive: COLORS.die, roughness: 0.4 });
    const flat = { vertexColors: true, transparent: true, depthWrite: false, side: DoubleSide, roughness: 0.8 };
    const farMetal = new MeshStandardMaterial(flat);
    const farGold = new MeshStandardMaterial({ ...flat, emissive: COLORS.gold });
    const far = farParts();
    const group = new Group();
    const fit = new Vector3(ring.width / PANEL, 1, 1);
    // The far panels come first, then the ones the solid panels stand in for.
    const put = (geometry: BufferGeometry, material: MeshStandardMaterial, from: number, count: number) => {
      const m = new InstancedMesh(geometry, material, count);
      const t = new Matrix4();
      for (let i = 0; i < count; i++) {
        const a = ((from + i) / ring.panels) * 2 * Math.PI;
        t.makeRotationY(-a - Math.PI / 2).scale(fit);
        m.setMatrixAt(i, t.setPosition(Math.cos(a) * ring.middle, 0, Math.sin(a) * ring.middle));
      }
      m.frustumCulled = false;
      group.add(m);
      return m;
    };
    const full = [
      put(prisms(solid.filter((p) => p.color === "iron" || p.color === "copper"), true), metal, -NEAR, near),
      put(prisms(solid.filter((p) => p.color === "gold")), gold, -NEAR, near),
      put(prisms(solid.filter((p) => p.color === "die")), die, -NEAR, near),
    ];
    for (const m of full) m.castShadow = m.receiveShadow = true;
    const rest = [put(far.metal, farMetal, NEAR + 1, ring.panels), put(far.gold, farGold, NEAR + 1, ring.panels)];
    return { ring, near, group, full, rest, lit: [gold, die, farGold] };
  }, [forest]);
  useEffect(() => () => [...fence.full, ...fence.rest].forEach((m) => { m.geometry.dispose(); (m.material as MeshStandardMaterial).dispose(); m.dispose(); }), [fence]);
  useEffect(() => { for (const m of fence.lit) m.emissiveIntensity = 0.6 * night; }, [fence, night]);
  useFrame(({ camera: { position: p } }) => {
    const { ring, near, group, full, rest } = fence;
    const step = (2 * Math.PI) / ring.panels;
    const close = Math.hypot(Math.hypot(p.x, p.z) - ring.middle, p.y) < NEAR * PANEL;
    if (close) group.rotation.y = -Math.round(Math.atan2(p.z, p.x) / step) * step;
    for (const m of full) m.visible = close;
    for (const m of rest) m.count = ring.panels - (close ? near : 0);
  });
  return <primitive object={fence.group} />;
}

/** The parts as solids, flat-shaded; with `colored`, each in its own color. */
function prisms(parts: FencePart[], colored = false): BufferGeometry {
  const pos: number[] = [], normal: number[] = [], color: number[] = [];
  const c = new Color();
  for (const { shape, depth, color: name } of parts) {
    c.set(COLORS[name]);
    const z = depth / 2;
    const face = (q: number[][], n: number[]) => {
      for (let i = 2; i < q.length; i++) {
        for (const v of [q[0]!, q[i - 1]!, q[i]!]) { pos.push(...v); normal.push(...n); color.push(c.r, c.g, c.b); }
      }
    };
    face(shape.map(([x, y]) => [x, y, z]), [0, 0, 1]);
    face(shape.map(([x, y]) => [x, y, -z]).reverse(), [0, 0, -1]);
    shape.forEach(([x0, y0], i) => {
      const [x1, y1] = shape[(i + 1) % shape.length]!;
      const l = Math.hypot(x1 - x0, y1 - y0);
      face([[x0, y0, -z], [x1, y1, -z], [x1, y1, z], [x0, y0, z]], [(y1 - y0) / l, (x0 - x1) / l, 0]);
    });
  }
  return geometry(pos, normal, colored ? color : null, 3);
}

/** A panel from afar: each run of pickets, tips or traces is one strip, as see-through as the run is open. */
function farParts(): { metal: BufferGeometry; gold: BufferGeometry } {
  const strips = (list: [string, number, [number, number][]][]) => {
    const pos: number[] = [], normal: number[] = [], color: number[] = [];
    const c = new Color();
    for (const [hex, alpha, [a, b, d, e]] of list) {
      c.set(hex);
      for (const [x, y] of [a!, b!, d!, a!, d!, e!]) { pos.push(x, y, 0); normal.push(0, 0, 1); color.push(c.r, c.g, c.b, alpha); }
    }
    return geometry(pos, normal, color, 4);
  };
  const across = (x: number, y: number, w: number, h: number): [number, number][] => [[x - w / 2, y], [x + w / 2, y], [x + w / 2, y + h], [x - w / 2, y + h]];
  // The bus as one band about its middle trace.
  const run = (half: number) => trace(0).slice(1).map(([x1, y1], i): [number, number][] => {
    const [x0, y0] = trace(0)[i]!;
    return [[x0, y0 - half], [x1, y1 - half], [x1, y1 + half], [x0, y0 + half]];
  });
  return {
    metal: strips([
      [COLORS.iron, 0.3, across(0, 0.04, PANEL - 0.2, 1.11)],
      ...run(0.1).map((q): [string, number, [number, number][]] => [COLORS.copper, 0.4, q]),
      [COLORS.iron, 1, across(-PANEL / 2, 0, 0.2, 1.4)],
    ]),
    gold: strips([
      [COLORS.gold, 0.35, across(0, 1.155, PANEL - 0.2, 0.06)],
      ...run(0.02).map((q): [string, number, [number, number][]] => [COLORS.gold, 0.5, q]),
      [COLORS.gold, 1, across(-PANEL / 2, 1.4, 0.1, 0.1)],
    ]),
  };
}

function geometry(pos: number[], normal: number[], color: number[] | null, size: number): BufferGeometry {
  const g = new BufferGeometry();
  g.setAttribute("position", new Float32BufferAttribute(pos, 3));
  g.setAttribute("normal", new Float32BufferAttribute(normal, 3));
  if (color) g.setAttribute("color", new Float32BufferAttribute(color, size));
  return g;
}
