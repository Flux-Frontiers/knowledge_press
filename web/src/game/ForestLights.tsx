import { useFrame } from "@react-three/fiber";
import { useEffect, useMemo, useRef } from "react";
import { AdditiveBlending, BufferAttribute, BufferGeometry, Color, type Points, ShaderMaterial } from "three";
import { LIGHT_GOLD } from "./corpusTree";
import { DROP } from "./fireworks";
import { bookMatchesQuery, type Forest } from "./forest";
import { dropTime, LIGHTING, lighting, LIGHTS, lightingTime, lightsUp, shownYear, treeLights, yearShow } from "./newYearDrop";
import { lamps } from "./sky";
import { useGame } from "./store";
import { bookShown } from "./timeline";

/**
 * The holidays in the forest (newYearDrop.ts `lightsUp`): lights on every book's tree in winter after
 * dark, its grove's color and gold by turns. One cloud of glowing points, so the whole forest is one draw.
 * The timeline and a search light only the trees they show.
 */
export function ForestLights({ forest }: { forest: Forest }) {
  const ref = useRef<Points>(null);
  const query = useGame((s) => s.query.trim());
  const year = useGame((s) => s.timelineYear);
  const geometry = useMemo(() => {
    const pos: number[] = [], tint: number[] = [];
    const gold = new Color(LIGHT_GOLD), grove = new Color(), hsl = { h: 0, s: 0, l: 0 };
    for (const t of forest.trees) {
      if (!bookShown(t.book, year) || (query && !bookMatchesQuery(t.book, query))) continue;
      grove.set(t.color).getHSL(hsl);
      grove.setHSL(hsl.h, 1, 0.58);
      treeLights(t).forEach((leaf, i) => {
        pos.push(...forest.leaves.pos.subarray(leaf * 3, leaf * 3 + 3));
        tint.push(...(i % 2 ? gold : grove).toArray());
      });
    }
    const g = new BufferGeometry();
    g.setAttribute("position", new BufferAttribute(new Float32Array(pos), 3));
    g.setAttribute("tint", new BufferAttribute(new Float32Array(tint), 3));
    return g;
  }, [forest, query, year]);
  useEffect(() => () => geometry.dispose(), [geometry]);
  const material = useMemo(() => new ShaderMaterial({
    transparent: true, depthWrite: false, blending: AdditiveBlending,
    uniforms: { night: { value: 0 }, scale: { value: 1 }, wave: { value: 0 }, drop: { value: 0 }, radius: { value: forest.worldRadius } },
    vertexShader: `uniform float night; uniform float scale; uniform float wave; uniform float drop; uniform float radius; attribute vec3 tint; varying vec3 vColor;
      void main() {
        gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
        // The glow is 0.35 m in radius. Past the smallest point it dims instead, and the haze takes some.
        float size = scale * projectionMatrix[1][1] * 0.35 / gl_Position.w;
        gl_PointSize = clamp(size, 3.0, 64.0);
        vColor = tint * night * clamp(size / 3.0, 0.35, 1.0) * exp(-gl_Position.w * 0.004);
        // The redwood's lighting ends by lighting them, from the forest's edge in.
        float rim = min(length(position.xz) / radius, 1.0);
        vColor *= clamp((wave - 1.5 * (1.0 - rim)) / 0.3, 0.0, 1.0);
        // They dim for the New Year's drop. The great shell's gold lights them again as it lands, from the redwood out.
        vColor *= max(1.0 - 0.9 * min(drop, 1.0), clamp((drop - ${(DROP.shell + 6).toFixed(1)} - 3.0 * rim) / 0.3, 0.0, 1.0));
      }`,
    fragmentShader: `varying vec3 vColor;
      void main() {
        float r = length(gl_PointCoord - 0.5) * 2.0;
        // The bulb, then its glow.
        float a = 1.0 - smoothstep(0.3, 0.45, r) + 0.3 * pow(max(1.0 - r, 0.0), 2.0);
        gl_FragColor = vec4(vColor * a, 1.0);
        #include <colorspace_fragment>
      }`,
  }), [forest]);
  useEffect(() => () => material.dispose(), [material]);

  useFrame(({ gl }) => {
    const s = useGame.getState(), night = lamps(s.sky).up, now = new Date();
    ref.current!.visible = night > 0.01 && s.season === "winter" && !s.portrait && (LIGHTS || lightsUp(now));
    material.uniforms.night!.value = night;
    material.uniforms.wave!.value = Math.min(lightingTime(now, lighting.t) - LIGHTING.forest, 10);
    material.uniforms.drop!.value = shownYear(now, yearShow.tried) === null ? 0 : Math.min(dropTime(now, yearShow.t), 100);
    // Twice a clip unit's half height in pixels: a radius to a width.
    material.uniforms.scale!.value = gl.domElement.height;
  });

  return <points ref={ref} geometry={geometry} material={material} visible={false} />;
}
