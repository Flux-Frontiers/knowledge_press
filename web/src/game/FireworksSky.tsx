import { useFrame, useThree } from "@react-three/fiber";
import { useEffect, useMemo, useRef } from "react";
import { AdditiveBlending, BufferAttribute, BufferGeometry, Group, type PerspectiveCamera, Points, ShaderMaterial, Vector3 } from "three";
import { bang } from "./ambience";
import { cinema, DRONES, gaze } from "./cinema";
import { bangs, batteries, dropLead, greatBangs, greatGaze, greatShell, greatStill, newYearShow, salute, SHELLS, showVolleys, volley, type Show } from "./fireworks";
import { fireworksView } from "./exhibits";
import type { Forest } from "./forest";
import { sim } from "./sim";
import { useGame, type GameStore } from "./store";
import { DRY, falling, weather, WEATHER_OVERRIDES } from "./weather";
import { signHeights } from "./YearSign";
import { dropGaze, LIGHTING, lighting, lightingDay, lightingGaze, signYear, yearShow } from "./newYearDrop";

/** Points drawn a spark: its tail. */
const TAIL = 8;
const ahead = new Vector3();

/** The reader has a view of the sky from the cart. */
export function canCelebrate(s: GameStore): boolean {
  return s.playing && !s.paused && !s.flight && !s.portrait && s.timelineYear === null
    && s.preferences.camera !== "god" && s.preferences.camera !== "wheel"
    && !s.readingSlug && !s.plaque && !s.mootId && !s.mootsOpen && !s.catalogOpen && !s.atlasOpen && !s.libraryOpen && !s.helpOpen;
}

/** The full show and the redwood's lighting want clear air. Saved, as any setting is. Their bangs are offered (offerSounds). */
function clearTheAir() {
  useGame.getState().setPreferences({ fog: "clear", weather: false });
  Object.assign(weather, WEATHER_OVERRIDES.clear);
  Object.assign(falling, DRY);
}

/** A show has started: with the sounds off or silent mode on, the HUD offers them for it. */
function offerSounds() {
  const { preferences } = useGame.getState();
  if (preferences.sounds === 0 || preferences.silent) useGame.setState({ soundsOffer: true });
}

/**
 * Fireworks from the mortars round the forest: a volley each time a quest is done (store
 * `fireworks`), and New Year's Eve's shows (fireworks.ts). A quest's waits for
 * a view of the sky from the cart; a show's volleys due meanwhile are missed.
 * The view of a rider sitting still follows the full show's drop (newYearDrop.ts) and great shells, until they touch a control.
 * The app's New Year's link (store `askedShow`),
 * `?newyear=full` or `?newyear=short` plays a show at once.
 * On December 25 the redwood is lit (newYearDrop.ts) for a rider's first ride after dark, and then every battery fires one shell; `?newyear=lighting` plays that.
 */
export function FireworksSky({ forest }: { forest: Forest }) {
  const seen = useRef(useGame.getState().fireworks);
  const show = useRef<{ last: Date | null; checked: number; start: number; left: { at: number; shells: number }[]; full: boolean }>({ last: null, checked: 0, start: 0, left: [], full: false });
  const gl = useThree((s) => s.gl);
  const group = useMemo(() => new Group(), []);
  const forced = useMemo(() => {
    const pick = new URLSearchParams(window.location.search).get("newyear");
    return pick === "full" || pick === "short" ? pick : null;
  }, []);
  /** What the view follows: a height for each second of it, null once over, and one to hold still at. */
  const watching = useRef<{ t: number; gaze: (t: number) => number | null; still: number } | null>(null);
  useEffect(() => () => { gaze.weight = 0; }, []);
  const guns = useMemo(() => batteries(forest.worldRadius), [forest]);

  const lightingStart = useRef<number | null>(null);
  const saluted = useRef(false);
  const tryLighting = useMemo(() => new URLSearchParams(window.location.search).get("newyear") === "lighting", []);
  useEffect(() => { if (tryLighting) lighting.t = 0; }, [tryLighting]);

  useFrame(({ camera, size }, delta) => {
    const game = useGame.getState();
    const can = canCelebrate(game);
    const launch = (shells: number, kinds: boolean) => {
      camera.getWorldDirection(ahead);
      const eye: [number, number, number] = [camera.position.x, camera.position.y, camera.position.z];
      if (!shells) {
        group.add(sparkPoints(greatShell(Math.random, forest.corpusTree.height)));
        bang(greatBangs(forest.corpusTree.height, eye));
        watching.current = { t: 0, gaze: (t) => greatGaze(forest.corpusTree.height, t), still: greatStill(forest.corpusTree.height) };
        return;
      }
      // A phone held upright sees less to the sides.
      const { fov, aspect } = camera as PerspectiveCamera;
      const spread = Math.min(0.6, Math.tan((fov * Math.PI) / 360) * aspect * 0.8);
      const sparks = volley(Math.random, eye, [ahead.x, ahead.y, ahead.z], guns, shells, kinds, spread);
      group.add(sparkPoints(sparks));
      bang(bangs(sparks, eye));
    };

    const w = watching.current;
    if (w) {
      w.t += Math.min(delta, 0.1);
      const y = w.gaze(w.t);
      if (y === null || !can || cinema.idle === 0 || Math.abs(sim.speed) > 0.3) watching.current = null;
      else gaze.y = game.preferences.motion ? y : w.still;
    }
    // With motion off, a cut there and a cut back.
    gaze.weight += ((watching.current === null ? 0 : 1) - gaze.weight) * (game.preferences.motion ? 1 - Math.exp(-3 * Math.min(delta, 0.1)) : 1);
    for (const p of [...group.children] as SparkPoints[]) {
      p.material.uniforms.time.value += Math.min(delta, 0.1);
      p.material.uniforms.scale.value = gl.getPixelRatio() * Math.max(0.5, size.height / 900);
      if (p.material.uniforms.time.value < p.userData.seconds) continue;
      group.remove(p);
      p.geometry.dispose();
      p.material.dispose();
    }
    if (can && game.fireworks !== seen.current && !group.children.length) {
      seen.current = game.fireworks;
      launch(SHELLS, false);
    }

    const now = performance.now() / 1000, s = show.current;
    if (can && now - s.checked > 1) {
      s.checked = now;
      const date = new Date();
      const due: Show | null = game.askedShow ?? (forced && !s.last ? forced : newYearShow(date, s.last, game.sky.daylight < 0.2));
      if (due) {
        const lead = due === "full" ? dropLead(date) : 0;
        Object.assign(s, { last: date, start: now - lead, left: showVolleys(due), full: due === "full" });
        if (due === "full") {
          clearTheAir();
          const { top, year } = signHeights(forest.corpusTree.height);
          // It opens at the landing field, wherever the rider was.
          const view = fireworksView(forest.exhibits);
          if (view) game.requestJump(view);
          watching.current = { t: lead, gaze: (t) => dropGaze(top, year, t), still: year };
          yearShow.tried = signYear(date) === null;
        }
        useGame.setState({ fireworksOffer: due === "short", askedShow: null });
        offerSounds();
      } else if (lightingStart.current === null && !s.left.length && game.sky.daylight < 0.2 && (tryLighting || lightingDay(date))) {
        lightingStart.current = now;
        clearTheAir();
        const { top } = signHeights(forest.corpusTree.height), foot = forest.corpusTree.height * 0.5;
        const view = fireworksView(forest.exhibits);
        if (view) game.requestJump(view);
        watching.current = { t: 0, gaze: (t) => lightingGaze(foot, top, t), still: (foot + top) / 2 };
        offerSounds();
      }
    }
    if (lightingStart.current !== null) lighting.t = now - lightingStart.current;
    if (lightingStart.current !== null && !saluted.current && lighting.t! >= LIGHTING.salute) {
      saluted.current = true;
      if (can && lighting.t! < LIGHTING.salute + 1) {
        const eye: [number, number, number] = [camera.position.x, camera.position.y, camera.position.z];
        const sparks = salute(Math.random, eye, guns);
        group.add(sparkPoints(sparks));
        // All 24 so close together would distort.
        bang(bangs(sparks, eye).filter((_, i) => i % 4 === 0));
      }
    }
    yearShow.t = s.full ? now - s.start : null;
    // The show is over (the drones' own ends with them): the sounds lent for it go back off, and the offer of them goes.
    const lit = lightingStart.current !== null && lighting.t! < LIGHTING.salute + 5;
    if (!DRONES && !game.drones && (game.soundsForShow || game.soundsOffer) && !s.left.length && !group.children.length && !lit) useGame.setState({ soundsForShow: false, soundsOffer: false });
    const next = s.left[0];
    if (!next || now - s.start < next.at) return;
    s.left.shift();
    if (can && now - s.start < next.at + 1) launch(next.shells, true);
  });

  return <primitive object={group} />;
}

type SparkPoints = Points<BufferGeometry, ShaderMaterial>;

/** A volley as one point cloud, moved by the shader (Shaders.metal sparkVertex). */
function sparkPoints(sparks: ReturnType<typeof volley>): SparkPoints {
  const n = sparks.length * TAIL;
  const from = new Float32Array(n * 3), start = new Float32Array(n), way = new Float32Array(n * 4), tint = new Float32Array(n * 4), back = new Float32Array(n);
  let seconds = 0;
  sparks.forEach((s, i) => {
    seconds = Math.max(seconds, s.from[3] + s.color[3]);
    for (let k = 0; k < TAIL; k++) {
      const j = i * TAIL + k;
      from.set(s.from.slice(0, 3), j * 3);
      start[j] = s.from[3];
      way.set(s.way, j * 4);
      tint.set(s.color, j * 4);
      back[j] = k / TAIL;
    }
  });
  const geometry = new BufferGeometry();
  geometry.setAttribute("position", new BufferAttribute(from, 3));
  geometry.setAttribute("start", new BufferAttribute(start, 1));
  geometry.setAttribute("way", new BufferAttribute(way, 4));
  geometry.setAttribute("tint", new BufferAttribute(tint, 4));
  geometry.setAttribute("back", new BufferAttribute(back, 1));
  const material = new ShaderMaterial({
    transparent: true, depthWrite: false, blending: AdditiveBlending,
    uniforms: { time: { value: 0 }, scale: { value: 1 } },
    vertexShader: `uniform float time; uniform float scale;
      attribute float start; attribute vec4 way; attribute vec4 tint; attribute float back;
      varying vec3 vColor;
      void main() {
        float age = time - start, a = age - back * (way.w > 0.0 ? 0.12 : 0.2);
        float t = max(a, 0.0);
        bool glitter = way.w < 0.0 && way.w > -5.0;
        // A shell slows to its burst; a spark slows in the air, so the burst holds its round shape, and falls,
        // glitter at 20 m a second in the end.
        vec3 at = way.w > 0.0 ? position + way.xyz * (1.0 - pow(1.0 - min(t / tint.w, 1.0), 2.0))
          : position + way.xyz * (1.0 - exp(-1.6 * t)) / 1.6 + vec3(0.0, glitter ? -20.0 * (t - 1.0 + exp(-t)) : 1.715 * way.w * t * t, 0.0);
        // Not yet, over, or fallen to the ground.
        if (age < 0.0 || age > tint.w || a < 0.0 || at.y < 0.0) {
          gl_Position = vec4(0.0, 0.0, 2.0, 1.0);
          gl_PointSize = 0.0;
          vColor = vec3(0.0);
          return;
        }
        gl_Position = projectionMatrix * viewMatrix * vec4(at, 1.0);
        // They burst past the camera's far plane, behind everything.
        gl_Position.z = min(gl_Position.z, gl_Position.w * 0.99999);
        gl_PointSize = clamp(260.0 * abs(way.w) / gl_Position.w, 1.5, 8.0) * (1.0 - 0.6 * back) * scale;
        float fade = 1.0 - age / tint.w, level = way.w > 0.0 ? 1.0 : fade * fade;
        if (glitter) level = min(1.0, 3.0 * fade) * (0.2 + 1.3 * pow(0.5 + 0.5 * sin(age * (14.0 + mod(abs(way.x) * 7.0, 10.0)) + way.z * 5.0), 4.0));
        // White-hot as it bursts.
        vec3 color = mix(tint.rgb, vec3(1.0, 0.9, 0.75), way.w > 0.0 ? 0.0 : exp(-9.0 * age) * 0.6);
        vColor = color * level * (1.0 - back) * (1.0 - back) * 1.4;
      }`,
    fragmentShader: `varying vec3 vColor;
      void main() {
        float a = smoothstep(1.0, 0.0, length(gl_PointCoord - 0.5) * 2.0);
        gl_FragColor = vec4(vColor * a * a, 1.0);
        #include <colorspace_fragment>
      }`,
  });
  const points = new Points(geometry, material);
  points.frustumCulled = false;
  points.userData.seconds = seconds;
  return points;
}
