import { useFrame } from "@react-three/fiber";
import { useEffect, useLayoutEffect, useMemo, useRef } from "react";
import { Color, IcosahedronGeometry, type InstancedMesh, Matrix4, MeshBasicMaterial } from "three";
import { DROP } from "./fireworks";
import type { Forest } from "./forest";
import { bulbLight, LIGHTING, lighting, lightingBulb, lightingTime } from "./newYearDrop";
import { lamps } from "./sky";
import { useGame } from "./store";

/** A light's radius, in meters. */
const BULB = 0.14;

/**
 * The redwood's holiday lights: a string along each book's limb, its grove's color and gold by turns, on after dark.
 *
 * :param time: Seconds into the New Year's drop, which dims them.
 */
export function RedwoodLights({ forest, time }: { forest: Forest; time: () => number }) {
  const { lights } = forest.corpusTree;
  const ref = useRef<InstancedMesh>(null);
  const geometry = useMemo(() => new IcosahedronGeometry(BULB, 0), []);
  const material = useMemo(() => new MeshBasicMaterial({ toneMapped: false, fog: false }), []);
  useEffect(() => () => { geometry.dispose(); material.dispose(); }, [geometry, material]);
  const bulbs = useMemo(() => {
    const ys = lights.map((l) => l.y), low = Math.min(...ys), high = Math.max(...ys);
    const hsl = { h: 0, s: 0, l: 0 };
    return lights.map((l) => {
      // The groves' colors are for signs by day: as light, brighter and purer.
      const color = new Color(l.color);
      color.getHSL(hsl);
      return { color: color.setHSL(hsl.h, 1, 0.58), up: (l.y - low) / (high - low || 1) };
    });
  }, [lights]);
  const shown = useRef("");
  const color = useMemo(() => new Color(), []);

  useLayoutEffect(() => {
    const m = new Matrix4();
    lights.forEach((l, i) => ref.current!.setMatrixAt(i, m.makeTranslation(l.x, l.y, l.z)));
    ref.current!.instanceMatrix.needsUpdate = true;
    ref.current!.computeBoundingSphere();
    shown.current = "";
  }, [lights]);

  useFrame(() => {
    const mesh = ref.current!;
    const night = lamps(useGame.getState().sky).up, t = Math.min(time(), DROP.shell + 1);
    const begun = Math.min(lightingTime(new Date(), lighting.t), LIGHTING.end);
    mesh.visible = night > 0.01;
    const now = `${night} ${t} ${begun}`;
    if (!mesh.visible || now === shown.current) return;
    shown.current = now;
    bulbs.forEach((b, i) => mesh.setColorAt(i, color.copy(b.color).multiplyScalar(night * bulbLight(t, b.up) * lightingBulb(begun, b.up))));
    mesh.instanceColor!.needsUpdate = true;
  });

  return <instancedMesh key={lights.length} ref={ref} args={[geometry, material, lights.length]} />;
}
