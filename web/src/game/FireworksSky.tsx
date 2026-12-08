import { useFrame, useThree } from "@react-three/fiber";
import { useMemo, useRef } from "react";
import { AdditiveBlending, BufferAttribute, BufferGeometry, Group, type PerspectiveCamera, Points, ShaderMaterial, Vector3 } from "three";
import { bang } from "./ambience";
import { bangs, newYearShow, SHELLS, showVolleys, volley, type Show } from "./fireworks";
import type { Forest } from "./forest";
import { useGame, type GameStore } from "./store";

/** Points drawn a spark: its tail. */
const TAIL = 8;
const ahead = new Vector3();

/** The reader has a view of the sky from the cart. */
function canCelebrate(s: GameStore): boolean {
  return s.playing && !s.paused && !s.flight && !s.portrait && s.timelineYear === null
    && s.preferences.camera !== "god" && s.preferences.camera !== "wheel"
    && !s.readingSlug && !s.plaque && !s.mootId && !s.mootsOpen && !s.catalogOpen && !s.atlasOpen && !s.libraryOpen && !s.helpOpen;
}

/**
 * Fireworks past the farthest grove: a volley each time a quest is done (store
 * `fireworks`), and New Year's Eve's shows (fireworks.ts). A quest's waits for
 * a view of the sky from the cart; a show's volleys due meanwhile are missed.
 * `?newyear=full` or `?newyear=short` plays a show at once.
 */
export function FireworksSky({ forest }: { forest: Forest }) {
  const seen = useRef(useGame.getState().fireworks);
  const show = useRef<{ last: Date | null; checked: number; start: number; left: { at: number; shells: number }[] }>({ last: null, checked: 0, start: 0, left: [] });
  const gl = useThree((s) => s.gl);
  const group = useMemo(() => new Group(), []);
  const forced = useMemo(() => {
    const pick = new URLSearchParams(window.location.search).get("newyear");
    return pick === "full" || pick === "short" ? pick : null;
  }, []);
  // A grove's farthest crowns stand past its radius.
  const past = useMemo(() => Math.max(...forest.groves.map((g) => Math.hypot(g.x, g.z) + g.radius)) + 20, [forest]);

  useFrame(({ camera, size }, delta) => {
    const game = useGame.getState();
    const can = canCelebrate(game);
    const launch = (shells: number, kinds: boolean) => {
      camera.getWorldDirection(ahead);
      const eye: [number, number, number] = [camera.position.x, camera.position.y, camera.position.z];
      // A phone held upright sees less to the sides.
      const { fov, aspect } = camera as PerspectiveCamera;
      const spread = Math.min(0.6, Math.tan((fov * Math.PI) / 360) * aspect * 0.8);
      const sparks = volley(Math.random, eye, [ahead.x, ahead.y, ahead.z], past, shells, kinds, spread);
      group.add(sparkPoints(sparks));
      if (kinds) bang(bangs(sparks, eye));
    };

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
      const due: Show | null = forced && !s.last ? forced : newYearShow(date, s.last, game.sky.daylight < 0.2);
      if (due) Object.assign(s, { last: date, start: now, left: showVolleys(due) });
    }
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
        // A shell slows to its burst; a spark slows in the air, so the burst holds its round shape, and falls.
        vec3 at = way.w > 0.0 ? position + way.xyz * (1.0 - pow(1.0 - min(t / tint.w, 1.0), 2.0))
          : position + way.xyz * (1.0 - exp(-1.6 * t)) / 1.6 + vec3(0.0, 1.715 * way.w * t * t, 0.0);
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
        float fade = 1.0 - age / tint.w;
        // White-hot as it bursts.
        vec3 color = mix(tint.rgb, vec3(1.0, 0.9, 0.75), way.w > 0.0 ? 0.0 : exp(-9.0 * age) * 0.6);
        vColor = color * (way.w > 0.0 ? 1.0 : fade * fade) * (1.0 - back) * (1.0 - back) * 1.4;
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
