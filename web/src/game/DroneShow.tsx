import { useEffect, useMemo, useRef } from "react";
import { useFrame, useThree } from "@react-three/fiber";
import { AdditiveBlending, BufferAttribute, BufferGeometry, DynamicDrawUsage, Points, ShaderMaterial } from "three";
import { cinema, DRONES } from "./cinema";
import { CUE, droneShow, showCamera } from "./swarmScript";
import type { Forest } from "./forest";
import { showSound } from "./showSound";
import { useGame } from "./store";

/**
 * The drone show over the landing field (swarmScript.ts), with its own sound (showScore.ts):
 * once, while the store's `drones` is set, or with `?drones` round and round from when the
 * rider presses Start. `?drones` is at night unless `&time=dawn|dusk|twilight`, in clear
 * air. `&at=<seconds>` holds the show still there, for a picture. With motion off the camera holds still.
 */
export function DroneShow({ forest }: { forest: Forest }) {
  const gl = useThree((s) => s.gl);
  const field = useMemo(() => forest.exhibits.find((e) => e.id === "landing"), [forest]);
  const show = useMemo(() => droneShow(), []);
  const points = useMemo(() => dronePoints(show.count), [show]);
  const held = useMemo(() => {
    const at = new URLSearchParams(window.location.search).get("at");
    return at === null || !Number.isFinite(Number(at)) ? null : Number(at);
  }, []);
  const clock = useRef(0);
  const cleaned = useRef(false);
  const sound = useRef<ReturnType<typeof showSound> | null>(null);
  useEffect(() => {
    if (held !== null) return;
    sound.current = showSound();
    return () => { sound.current?.end(); useGame.setState({ soundsForShow: false, soundsOffer: false }); };
  }, [held]);
  useEffect(() => () => { points.geometry.dispose(); points.material.dispose(); cinema.weight = 0; }, [points]);
  useEffect(() => {
    if (!DRONES) return;
    const time = new URLSearchParams(window.location.search).get("time");
    const g = useGame.getState();
    g.setTimeMode(time === "dawn" || time === "dusk" || time === "twilight" ? time : "night", true);
    // Saved, as any setting is.
    g.setPreferences({ fog: "clear", weather: false });
  }, []);
  // Local +x runs from the pad toward the road, as in LandingField.tsx.
  const face = field ? Math.atan2(-(field.roadZ - field.z), field.roadX - field.x) : 0;
  useFrame(({ size }, delta) => {
    if (!field) return;
    const s = useGame.getState();
    if (!s.playing) { clock.current = 0; cleaned.current = false; }
    else if (!s.paused) clock.current += Math.min(delta, 0.1);
    if (clock.current >= CUE.end) {
      if (!DRONES) { s.endDrones(); return; }
      clock.current %= CUE.end;
    }
    // Clean view once as the show starts; the eye button brings the buttons back.
    if (DRONES && s.playing && !cleaned.current) {
      cleaned.current = true;
      // With the sounds off or silent mode on, the HUD offers them for the show.
      useGame.setState({ cleanView: true, soundsOffer: held === null && (s.preferences.sounds === 0 || s.preferences.silent) });
    }
    sound.current?.at(s.playing && !s.paused ? clock.current : null);
    const t = held ?? clock.current;
    const { position, color } = points.geometry.attributes as { position: BufferAttribute; color: BufferAttribute };
    show.at(t, position.array as Float32Array, color.array as Float32Array, !s.preferences.motion);
    position.needsUpdate = true;
    color.needsUpdate = true;
    points.material.uniforms.scale!.value = gl.getPixelRatio() * Math.max(0.5, size.height / 900);
    const { cam, look } = showCamera(t, !s.preferences.motion), c = Math.cos(face), n = Math.sin(face);
    const world = ([x, y, z]: [number, number, number]): [number, number, number] => [field.x + x * c + z * n, y, field.z + z * c - x * n];
    cinema.cam = world(cam);
    cinema.look = world(look);
    cinema.weight = 1;
  });
  if (!field) return null;
  return <primitive object={points} position={[field.x, 0, field.z]} rotation={[0, face, 0]} />;
}

/** The drones as one point cloud: a small bright core in a faint glow. */
function dronePoints(count: number): Points<BufferGeometry, ShaderMaterial> {
  const geometry = new BufferGeometry();
  geometry.setAttribute("position", new BufferAttribute(new Float32Array(count * 3), 3).setUsage(DynamicDrawUsage));
  geometry.setAttribute("color", new BufferAttribute(new Float32Array(count * 3), 3).setUsage(DynamicDrawUsage));
  const material = new ShaderMaterial({
    transparent: true, depthWrite: false, blending: AdditiveBlending,
    uniforms: { scale: { value: 1 } },
    vertexShader: `uniform float scale; attribute vec3 color; varying vec3 vColor;
      void main() {
        vColor = color;
        gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
        gl_PointSize = clamp(730.0 / gl_Position.w, 7.0, 19.0) * scale;
      }`,
    fragmentShader: `varying vec3 vColor;
      void main() {
        float d = length(gl_PointCoord - 0.5) * 2.0;
        float core = smoothstep(0.42, 0.16, d), glow = pow(max(0.0, 1.0 - d), 3.0);
        gl_FragColor = vec4(vColor * (core * 1.1 + glow * 0.26) + vec3(core * 0.03) * max(vColor.r, vColor.g), 1.0);
        #include <colorspace_fragment>
      }`,
  });
  const points = new Points(geometry, material);
  points.frustumCulled = false;
  return points;
}
