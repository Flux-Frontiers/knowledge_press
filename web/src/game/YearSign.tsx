import { useFrame } from "@react-three/fiber";
import { useEffect, useMemo, useRef, useState } from "react";
import { BoxGeometry, type BufferGeometry, Color, CylinderGeometry, type Group, MeshBasicMaterial, MeshStandardMaterial } from "three";
import { mergeGeometries } from "three/examples/jsm/utils/BufferGeometryUtils.js";
import type { Forest } from "./forest";
import { fireworksView } from "./exhibits";
import { RedwoodLights } from "./RedwoodLights";
import { useGame } from "./store";
import { DIGITS, digitLight, dropped, dropTime, lighting, lightingStar, lightingTime, lightsUp, shownYear, yearShow } from "./newYearDrop";

const GOLD = "#d4af5a", COPPER = "#c77c48";
/** A digit's grid step, the foot of the sign, and a digit's pitch, in meters. */
const CELL = 0.42, FOOT = 2.4, PITCH = 3.1;
const HEIGHT = 4 * PITCH + 0.5;
/** The sunburst's radius. */
const BURST = 3.4;

/** The sunburst's heights, before the drop and after it, and the middle of the year's. */
export const signHeights = (redwood: number) => ({ top: redwood + BURST * 0.6, rest: FOOT + HEIGHT + BURST + 0.3, year: FOOT + HEIGHT / 2 });

const merge = (parts: BufferGeometry[]) => mergeGeometries(parts)!;
/** A round pad facing +z. */
const pad = (x: number, y: number, r: number, d: number) => new CylinderGeometry(r, r, d, 16).rotateX(Math.PI / 2).translate(x, y, 0);
/** A bar between two points in the xy plane. */
const bar = (x0: number, y0: number, x1: number, y1: number, w: number, d: number) =>
  new BoxGeometry(Math.hypot(x1 - x0, y1 - y0), w, d).rotateZ(Math.atan2(y1 - y0, x1 - x0)).translate((x0 + x1) / 2, (y0 + y1) / 2, 0);

/** A digit centered on the origin: its strokes, a joint at every bend, and a wider pad at each free end. */
function digit(n: number): BufferGeometry {
  const w = CELL * 0.62;
  return merge(DIGITS[n]!.flatMap((line) => {
    const p = line.map(([x, y]) => [(x - 2) * CELL, (y - 3) * CELL] as const);
    const closed = line[0]!.join() === line[line.length - 1]!.join();
    return [
      ...p.slice(1).map(([x, y], i) => bar(p[i]![0], p[i]![1], x, y, w, 0.1)),
      ...p.map(([x, y], i) => pad(x, y, !closed && (i === 0 || i === p.length - 1) ? w * 0.8 : w / 2, 0.1)),
    ];
  }));
}

/** The sunburst: rays from a chip, long gold ones between short copper ones, each ending in a pad. */
function burst() {
  const rays = (from: number, long: number, r: number) => merge(Array.from({ length: 12 }, (_, i) => {
    const a = ((i + from) / 12) * 2 * Math.PI, [c, s] = [Math.cos(a), Math.sin(a)];
    return [bar(c * 0.5, s * 0.5, c * long, s * long, r * 0.7, 0.08), pad(c * long, s * long, r, 0.1)];
  }).flat());
  return { gold: rays(0, BURST, 0.2), copper: rays(0.5, BURST * 0.68, 0.14), chip: new BoxGeometry(1.5, 1.5, 0.24), die: new BoxGeometry(0.9, 0.9, 0.34), core: new BoxGeometry(0.4, 0.4, 0.42) };
}

/** `?newyear=lights` puts up the holiday lights on any day, and `?newyear=lighting` plays their lighting. */
const LIGHTS = typeof window !== "undefined" && /[?&]newyear=light(s|ing)\b/.test(window.location.search);

/** The redwood's holiday lights and sunburst, and the New Year's sign (newYearDrop.ts). One face looks at the landing field, the fireworks' view. */
export function YearSign({ forest }: { forest: Forest }) {
  /** The year on the sign, null for the lights and sunburst alone; undefined with nothing up. */
  const [up, setUp] = useState<number | null | undefined>(undefined);
  const timeline = useGame((s) => s.timelineYear !== null);
  useFrame(() => {
    const now = new Date();
    const want = shownYear(now, yearShow.t !== null && yearShow.tried) ?? (LIGHTS || lightsUp(now) ? null : undefined);
    if (want !== up) setUp(want);
  });
  return up === undefined || timeline ? null : <Sign forest={forest} year={up} />;
}

function Sign({ forest, year }: { forest: Forest; year: number | null }) {
  const { height, trunkRadius } = forest.corpusTree;
  const parts = useMemo(() => {
    // Square round the trunk, clear of its root flare.
    const side = 2 * trunkRadius + 0.5, half = side / 2;
    const frame = (inset: number, w: number) => {
      const x = half - inset, y = HEIGHT / 2 - inset;
      return [bar(-x, -y, x, -y, w, 0.08), bar(-x, y, x, y, w, 0.08), bar(-x, -y, -x, y, w, 0.08), bar(x, -y, x, y, w, 0.08)];
    };
    return {
      half,
      box: new BoxGeometry(side, HEIGHT, side),
      frame: merge([...frame(0.06, 0.12), ...frame(0.24, 0.04)]),
      digits: String(year ?? "").split("").map((d) => digit(Number(d))),
      burst: burst(),
    };
  }, [trunkRadius, year]);
  const m = useMemo(() => ({
    obsidian: new MeshStandardMaterial({ color: "#0b100e", roughness: 0.35, metalness: 0.3 }),
    frame: new MeshStandardMaterial({ color: GOLD, emissive: GOLD, emissiveIntensity: 0.35, roughness: 0.4, metalness: 0.3 }),
    digits: parts.digits.map(() => new MeshBasicMaterial({ toneMapped: false, fog: false })),
    gold: new MeshBasicMaterial({ color: "#ffd777", toneMapped: false, fog: false }),
    copper: new MeshBasicMaterial({ color: COPPER, toneMapped: false, fog: false }),
    die: new MeshBasicMaterial({ color: "#2f8f74", toneMapped: false, fog: false }),
    core: new MeshBasicMaterial({ color: "#ede6d3", toneMapped: false, fog: false }),
  }), [parts]);
  useEffect(() => () => {
    const { box, frame, digits, burst: b } = parts;
    for (const g of [box, frame, ...digits, ...Object.values(b)]) g.dispose();
    for (const x of Object.values(m).flat()) x.dispose();
  }, [parts, m]);
  const sun = useRef<Group>(null);
  const yaw = useMemo(() => {
    const v = fireworksView(forest.exhibits);
    return v ? Math.atan2(v.x, v.z) : 0;
  }, [forest]);
  const colors = useMemo(() => ({ off: new Color("#4a3f24"), on: new Color("#ffd777") }), []);

  // With no year up the sunburst waits at the top.
  const time = () => (year === null ? 0 : dropTime(new Date(), yearShow.t));
  useFrame(({ camera: { position: p } }) => {
    const t = time();
    m.digits.forEach((d, i) => d.color.lerpColors(colors.off, colors.on, digitLight(t, i)));
    // Dark glass until the redwood is lit.
    const star = 0.12 + 0.88 * lightingStar(lightingTime(new Date(), lighting.t));
    m.gold.color.set("#ffd777").multiplyScalar(star);
    m.copper.color.set(COPPER).multiplyScalar(star);
    m.die.color.set("#2f8f74").multiplyScalar(star);
    m.core.color.set("#ede6d3").multiplyScalar(star);
    const s = sun.current;
    if (!s) return;
    // It turns to the camera, riding outside the trunk, or over its top.
    const { top, rest } = signHeights(height);
    const down = dropped(t), a = Math.atan2(p.x, p.z), out = Math.min(1, down * 10) * (parts.half + 0.3);
    s.position.set(Math.sin(a) * out, top + (rest - top) * down, Math.cos(a) * out);
    s.rotation.y = a;
  });

  return (
    <>
      <RedwoodLights forest={forest} time={time} />
      {year !== null && <group position={[0, FOOT + HEIGHT / 2, 0]} rotation={[0, yaw, 0]}>
        <mesh geometry={parts.box} material={m.obsidian} />
        {[0, 1, 2, 3].map((k) => (
          <group key={k} rotation={[0, (k * Math.PI) / 2, 0]}>
            <mesh geometry={parts.frame} material={m.frame} position={[0, 0, parts.half]} />
            {parts.digits.map((g, i) => <mesh key={i} geometry={g} material={m.digits[i]!} position={[0, (1.5 - i) * PITCH, parts.half + 0.03]} />)}
          </group>
        ))}
      </group>}
      <group ref={sun}>
        <mesh geometry={parts.burst.gold} material={m.gold} />
        <mesh geometry={parts.burst.copper} material={m.copper} />
        <mesh geometry={parts.burst.chip} material={m.frame} />
        <mesh geometry={parts.burst.die} material={m.die} />
        <mesh geometry={parts.burst.core} material={m.core} />
      </group>
    </>
  );
}
