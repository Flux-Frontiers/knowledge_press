import { useFrame } from "@react-three/fiber";
import { useEffect, useMemo, useRef } from "react";
import { Group, Vector3 } from "three";
import { createDirectedStrikes } from "../vendor/allweather/directed-strikes.js";
import { canCelebrate } from "./FireworksSky";
import { boltEnds, flash, glow, softGlow, SOUND_SPEED, STRIKE_CHANCE, STRIKE_SLOT_MS, strikeIn, type Strike } from "./storm";
import { useGame } from "./store";
import { falling, fogMix, stormy, weather } from "./weather";
import { thunder } from "./weatherSound";

/** A strike is made ready this long before its flash, ms, so the flash itself does no work. */
const LEAD = 2500;
/** Fog past this (weather.ts fogMix) hides the bolt; the sky still lights up. */
const BOLT_FOG = 0.5;
const right = new Vector3();
const STILL = typeof matchMedia === "function" ? matchMedia("(prefers-reduced-motion: reduce)") : null;

/**
 * A storm's lightning (storm.ts): the bolt, and the flash that World.tsx
 * and the sky (Environment.tsx) light up with, then the thunder when the sound
 * gets here. With Reduce Motion on the sky only brightens gently, with no bolt;
 * with the forest's motion off nothing lights up. The thunder rolls either way.
 */
export function Lightning() {
  const group = useMemo(() => new Group(), []);
  const now = useRef<{ strike: Strike; bolt: ReturnType<typeof createDirectedStrikes> | null; heard: boolean } | null>(null);
  const done = useRef(-1);
  const end = () => {
    now.current?.bolt?.dispose();
    now.current = null;
    flash.level = 0;
  };
  useEffect(() => end, []);
  useFrame(({ camera, gl, scene }) => {
    const t = Date.now(), s = useGame.getState();
    if (!now.current) {
      const storm = stormy(falling.rain);
      if (storm <= 0 || !s.playing || s.paused) return;
      const k = Math.floor((t + LEAD) / STRIKE_SLOT_MS);
      if (k === done.current) return;
      const strike = strikeIn(k);
      if (strike.at > t + LEAD) return;
      done.current = k;
      // Missed while the tab was hidden or the game paused.
      if (strike.at < t || strike.chance >= STRIKE_CHANCE * storm) return;
      let bolt = null;
      if (!strike.sheet && fogMix(weather) < BOLT_FOG) {
        const { start, end: foot } = boltEnds(strike, camera.position.y);
        const at = ([x, y, z]: readonly number[]) => ({ x: x!, y: y!, z: z! });
        bolt = createDirectedStrikes({ scene: group, strikes: [{ time: 0, start: at(start), end: at(foot), seed: strike.seed, strength: strike.strength }] });
        // Its shaders, before they are needed.
        gl.compileAsync(group, camera, scene).catch(() => undefined);
      }
      now.current = { strike, bolt, heard: false };
    }
    const { strike, bolt, heard } = now.current;
    const age = (t - strike.at) / 1000;
    const c = Math.cos(strike.bearing), n = Math.sin(strike.bearing);
    if (!heard && age >= 0) {
      now.current.heard = true;
      right.setFromMatrixColumn(camera.matrixWorld, 0);
      if (s.playing && !s.paused) thunder(strike, strike.distance / SOUND_SPEED - age, right.x * c + right.z * n);
    }
    if (age > 1.5) { end(); return; }
    const lit = canCelebrate(s) && s.preferences.motion, soft = STILL?.matches === true;
    const seen = lit && !soft;
    group.visible = seen;
    flash.level = !lit ? 0 : soft ? softGlow(strike, age) : glow(strike, age);
    flash.dir = [c, 0.5, n];
    if (!bolt || !seen) return;
    camera.getWorldPosition(group.position);
    bolt.setTime(age);
    bolt.update(camera, { height: gl.domElement.height });
  });
  return <primitive object={group} />;
}
