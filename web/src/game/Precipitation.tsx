import { useFrame } from "@react-three/fiber";
import { useEffect, useMemo, useRef } from "react";
import { Group, type Mesh, type MeshBasicMaterial } from "three";
import { createPrecipitation, type Precipitation as Drops, type PrecipitationQuality } from "../vendor/allweather/precipitation.js";
import { crownShelter } from "./crownShelter";
import { COARSE_POINTER, PHONE } from "./Environment";
import type { Forest } from "./forest";
import { surfaceY } from "./roads";
import { sim } from "./sim";
import { useGame } from "./store";
import { falling } from "./weather";
import { gust, windHeading } from "./windRotors";

const QUALITIES: PrecipitationQuality[] = ["low", "medium", "high"];
/** `?drops=low|medium|high` sets how many fall, to compare frame rates. */
const ASKED = typeof window !== "undefined" ? new URLSearchParams(window.location.search).get("drops") : null;
const QUALITY = QUALITIES.find((q) => q === ASKED) ?? (PHONE ? "low" : COARSE_POINTER ? "medium" : "high");

/** Splashes land here, m: just over the paving, whose layers stand up to 6 cm off the floor (roads.ts). */
const GROUND = 0.065;
const groundAt = () => GROUND;
/** Wind speed at full gust, m/s. */
const WIND = 3.5;
/** Nothing is drawn, or built, below this much rain or snow. */
const LEAST = 0.004;
/** The drops' brightness in the dark and in full day. They are unlit, so the sky's daylight sets it. */
const NIGHT = 0.07, DAY = 0.7;

/**
 * Ripples spread on the paving only; on the forest floor a drop just splashes.
 * Asked for every ripple every frame, and surfaceY is slow (about 20 us), so
 * each ripple, which stays where it landed, is looked up once.
 */
function onPaving(forest: Forest) {
  const seen = new Map<number, boolean>();
  return (x: number, z: number, radius: number) => {
    // The points round the rim: the centre has answered for them.
    if (radius === 0) return true;
    const key = x * 4096 + z;
    let paved = seen.get(key);
    if (paved === undefined) {
      if (seen.size > 2000) seen.clear();
      seen.set(key, paved = surfaceY(forest, x, z) > 0);
    }
    return paved;
  };
}

/**
 * Rain and snow round the camera (AllWeatherJS, src/vendor/allweather), as much
 * as weather.ts says is falling. The wind that moves the leaves slants it and
 * the crowns keep it off the ground beneath them. Built when the first drop
 * falls. The views from high above have none: it falls only near the camera.
 */
export function Precipitation({ forest }: { forest: Forest }) {
  const season = useGame((s) => s.season);
  // Trees the timeline hides shelter nothing; while it runs, none do.
  const whole = useGame((s) => s.timelineYear === null);
  const group = useMemo(() => new Group(), []);
  const drops = useRef<Drops | null>(null);
  const time = useRef(0);
  const bare = season === "winter";
  useEffect(() => () => { drops.current?.dispose(); drops.current = null; }, [forest, bare, whole]);
  useFrame(({ camera }, delta) => {
    const s = useGame.getState();
    const view = s.preferences.camera;
    const some = falling.rain > LEAST || falling.snow > LEAST;
    group.visible = some && s.portrait === null && view !== "god" && view !== "wheel";
    if (!group.visible) return;
    drops.current ??= createPrecipitation({
      scene: group, quality: QUALITY, groundAt,
      roofAt: whole ? crownShelter(forest, bare) : undefined,
      ringAt: onPaving(forest),
    });
    const dt = s.paused ? 0 : Math.min(delta, 0.1);
    time.current += dt;
    const blow = s.preferences.motion ? WIND * gust(time.current, sim.x) : 0, heading = windHeading(time.current);
    drops.current.update(camera, {
      time: time.current, rain: falling.rain, snow: falling.snow, season,
      windX: blow * Math.cos(heading), windZ: blow * Math.sin(heading), wind: s.preferences.motion ? 0.6 : 0,
    }, dt);
    const light = NIGHT + (DAY - NIGHT) * s.sky.daylight;
    for (const m of drops.current.group.children) ((m as Mesh).material as MeshBasicMaterial).color.setScalar(light);
  });
  return <primitive object={group} />;
}
