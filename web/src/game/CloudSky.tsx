import { useFrame, useThree } from "@react-three/fiber";
import { useEffect, useRef } from "react";
import { Color, type FogExp2, type PerspectiveCamera, Scene } from "three";
import type { SkyWeather, WeatherSky } from "../vendor/allweather/sky.js";
import { cloudLight, cloudQuality, cloudScale, cloudSoft } from "./cloudState";
import { cloudView } from "./cloudView";
import { COARSE_POINTER } from "./Environment";
import { flash } from "./storm";
import { useGame } from "./store";
import { VARIANT } from "./trial";
import { falling, weather } from "./weather";
import { windHeading } from "./windRotors";

/** `?clouds`, or `?clouds=low|medium|high`, turns this on: a trial, to judge its look and speed. */
const quality = () => cloudQuality(window.location.search, COARSE_POINTER ? "low" : "medium") ?? "low";

/** Above this height, m, our own sky is drawn: the views from high up look down. */
const CEILING = 200;
/** Theirs is tuned for exposure 0.715, ours is 1.1 (as in cloudView.ts). */
const LEVEL = 0.65;
const FLASH_FOG = new Color("#cfdcff");

/**
 * Volumetric clouds (AllWeatherJS, src/vendor/allweather) under our sun, moon,
 * stars and weather. The library draws them to a small picture each frame; our
 * sky dome shows it, with our own moon, stars and planets where it is clear.
 * The fog takes the picture's horizon color, so the far groves meet the sky.
 */
export function CloudSky() {
  const gl = useThree((s) => s.gl), camera = useThree((s) => s.camera);
  const rig = useRef<{ sky: WeatherSky; state: SkyWeather; tint: (out: { r: number; g: number; b: number }, y: number) => void } | null>(null);

  useEffect(() => {
    let gone = false;
    const note = document.createElement("div");
    note.style.cssText = "position:fixed;left:50%;top:max(4px,env(safe-area-inset-top));transform:translateX(-50%);z-index:99;padding:2px 8px;border-radius:6px;background:#000a;color:#fff;font:11px system-ui;pointer-events:none";
    note.textContent = "Clouds: preparing";
    document.body.append(note);
    const start = performance.now();
    void (async () => {
      const [{ createWeatherSky }, { directTint }] = await Promise.all([
        import("../vendor/allweather/sky.js"), import("../vendor/allweather/weather/solar-air.js"),
      ]);
      if (gone) return;
      // Its own scene: our dome shows the picture, so its full-screen quad is never drawn.
      const sky = await createWeatherSky({ scene: new Scene(), renderer: gl, camera: camera as PerspectiveCamera, quality: quality() });
      if (gone) return sky.dispose();
      const scale = cloudScale(window.location.search, quality());
      const soft = cloudSoft(window.location.search);
      sky.setMotionScale(scale);
      sky.setMotionFilter(soft);
      await sky.compile();
      if (gone) return sky.dispose();
      rig.current = { sky, tint: directTint, state: freshState() };
      note.textContent = `Clouds: ${quality()}, ${scale} moving, ${soft} soft, ready in ${((performance.now() - start) / 1000).toFixed(1)} s`;
    })().catch((e: unknown) => {
      console.error("CloudSky", e);
      if (!gone) note.textContent = `Clouds cannot run here: ${e instanceof Error ? e.message : String(e)}`;
    });
    return () => {
      gone = true;
      note.remove();
      rig.current?.sky.dispose();
      rig.current = null;
      cloudView.picture = null;
      cloudView.mix = 0;
    };
  }, [gl, camera]);

  useFrame(({ scene, camera }, delta) => {
    const r = rig.current;
    if (!r || VARIANT === "norender") return;
    const s = useGame.getState();
    if (camera.position.y > CEILING || s.portrait !== null) {
      cloudView.mix = 0;
      return;
    }
    const dt = Math.min(delta, 0.1);
    const { state } = r, l = cloudLight(s.sky, weather, falling);
    const { horizon, ...levels } = l;
    Object.assign(state, levels);
    if (VARIANT === "nomoonlight") state.moonlight = 0;
    state.front = l.rain;
    state.horizon.setRGB(...horizon);
    [state.sun.x, state.sun.y, state.sun.z] = s.sky.sunDir;
    [state.moon.x, state.moon.y, state.moon.z] = s.sky.moonDir;
    r.tint(state.tint, state.sun.y);
    // The clock runs even when paused: a still clock makes every turn of the camera a costly full redraw.
    state.time += dt;
    const go = s.preferences.motion && !s.paused ? l.speed * dt : 0, heading = windHeading(state.time);
    const x = Math.cos(heading), z = Math.sin(heading);
    state.airTravel += 0.306 * go;
    state.flow.x -= 1.531 * go * x;
    state.flow.z -= 1.531 * go * z;
    state.flow.y = -0.038 * state.airTravel;
    state.windX = 0.45 * l.speed * x;
    state.windZ = 0.45 * l.speed * z;
    // Lightning lights the cloud from where it struck.
    state.charge = flash.level;
    if (flash.level > 0) {
      const k = 1500 / Math.max(0.2, Math.hypot(flash.dir[0], flash.dir[2]));
      state.flash.x = camera.position.x + flash.dir[0] * k;
      state.flash.y = 500;
      state.flash.z = camera.position.z + flash.dir[2] * k;
    }
    try {
      r.sky.update(state);
    } catch (e) {
      console.error("CloudSky", e);
      r.sky.dispose();
      rig.current = null;
      cloudView.picture = null;
      return;
    }
    if (VARIANT === "nodisplay") return;
    cloudView.picture = r.sky.reflection.skyTexture.value;
    cloudView.toSky.copy(r.sky.reflection.toSky.value);
    cloudView.mix = Math.min(1, cloudView.mix + dt);
    const fog = scene.fog as FogExp2 | null;
    if (fog) {
      far.copy(r.sky.reflection.waterHorizon.value).multiplyScalar(LEVEL);
      if (flash.level > 0) far.lerp(FLASH_FOG, 0.45 * flash.level);
      fog.color.lerp(far, cloudView.mix);
    }
  });
  return null;
}

const far = new Color();

function freshState(): SkyWeather {
  const zero = () => ({ x: 0, y: 0, z: 0 });
  return {
    clouds: 0, fog: 0, rain: 0, front: 0, snow: 0, speed: 0, time: 0, airTravel: 0, flow: zero(), windX: 0, windZ: 0,
    sun: zero(), moon: zero(), night: 0, sunset: 0, daylight: 0, moonlight: 0, sunlight: 0,
    // A spread just over 1 makes a flash ease in over the last frames instead of redrawing the sky in full.
    horizon: new Color(), tint: { r: 1, g: 1, b: 1 }, charge: 0, flash: { ...zero(), spread: 1.01 }, rainbow: 0, passage: null, strike: null,
  };
}
