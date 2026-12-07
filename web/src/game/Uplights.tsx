import { useEffect, useLayoutEffect, useMemo, useRef } from "react";
import { AdditiveBlending, CanvasTexture, Color, type InstancedMesh, Matrix4, type MeshStandardMaterial } from "three";
import { useGame } from "./store";

/**
 * Night floodlighting for the redwood and the exhibits, faked. Each lit
 * material glows in its own colour, strongest at the ground and fading with
 * height, as lamps at the foot would light it; small fixtures and a pool of
 * light on the paving show where the lamps are. No real lights are added:
 * three.js shades every light on every fragment of the whole forest, and a ring
 * of spotlights would cost the frame everywhere, not just here.
 */

/** How far the lamps are up: off by day, fading in through dusk, full once the sky is dark. */
export function useNightLamps(): number {
  return useGame((s) => nightLamps(s.sky.daylight));
}

/** useNightLamps for a given daylight, for frame loops that read the store directly. */
export function nightLamps(daylight: number): number {
  return Math.min(1, Math.max(0, (0.6 - daylight) / 0.45));
}

/**
 * Uplight these materials: their glow is their own colour times `color`, at
 * `strength` on the ground, falling to 1/e every `falloff` metres up. With
 * `throughFog`, that fraction of the fog is lifted off them once the lamps are
 * on, so a floodlit landmark still reads from across the forest.
 */
export function useUplitMaterials(materials: MeshStandardMaterial[], color: string, strength: number, falloff: number, throughFog = 0) {
  const night = useNightLamps();
  const lamp = useMemo(() => ({ value: 0 }), []);
  // Stable like `lamp`, so a reach that follows the redwood's height through the timeline never recompiles.
  const reach = useMemo(() => ({ value: falloff }), []);
  const clear = useMemo(() => ({ value: 0 }), []);
  useEffect(() => {
    const tint = { value: new Color(color) };
    for (const m of materials) {
      m.onBeforeCompile = (shader) => {
        // Uniform objects are handed over by reference, so changing `lamp.value` later reaches the shader.
        shader.uniforms.uplight = lamp;
        shader.uniforms.uplightColor = tint;
        shader.uniforms.uplightFalloff = reach;
        shader.uniforms.uplightFog = clear;
        shader.vertexShader = "varying float vUplightY;\n" + shader.vertexShader.replace(
          "#include <begin_vertex>",
          // Instanced meshes (the redwood's sprays) place each card by instanceMatrix before modelMatrix.
          "#include <begin_vertex>\n  vec4 uplightAt = vec4(transformed, 1.0);\n#ifdef USE_INSTANCING\n  uplightAt = instanceMatrix * uplightAt;\n#endif\n  vUplightY = (modelMatrix * uplightAt).y;",
        );
        shader.fragmentShader = "uniform float uplight; uniform vec3 uplightColor; uniform float uplightFalloff; uniform float uplightFog; varying float vUplightY;\n" +
          shader.fragmentShader.replace(
            "#include <emissivemap_fragment>",
            "#include <emissivemap_fragment>\n  totalEmissiveRadiance += uplightColor * uplight * exp(-max(vUplightY, 0.0) / uplightFalloff) * diffuseColor.rgb;",
          ).replace(
            "#include <fog_fragment>",
            "vec3 uplightUnfogged = gl_FragColor.rgb;\n#include <fog_fragment>\n  gl_FragColor.rgb = mix(gl_FragColor.rgb, uplightUnfogged, uplightFog);",
          );
      };
      m.customProgramCacheKey = () => "uplight-v3";
      m.needsUpdate = true;
    }
  }, [materials, color, lamp, reach, clear]);
  lamp.value = night * strength;
  reach.value = falloff;
  clear.value = night * throughFog;
}

function usePoolTexture() {
  const tex = useMemo(() => {
    const c = document.createElement("canvas");
    c.width = c.height = 128;
    const ctx = c.getContext("2d")!;
    const g = ctx.createRadialGradient(64, 64, 0, 64, 64, 64);
    g.addColorStop(0, "#fff");
    g.addColorStop(0.55, "#bbb");
    g.addColorStop(1, "#000");
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, 128, 128);
    return new CanvasTexture(c);
  }, []);
  useEffect(() => () => tex.dispose(), [tex]);
  return tex;
}

/** `count` ground lamps in a ring of `radius`, and the pool of light they throw, `pool` metres past the ring. */
export function UplightFixtures({ radius, count, pool }: { radius: number; count: number; pool: number }) {
  const night = useNightLamps();
  const tex = usePoolTexture();
  const lens = useMemo(() => new Color("#3a2c1c").lerp(new Color("#ffdca6"), night), [night]);
  // One draw for the ring's housings and one for its lenses.
  const housings = useRef<InstancedMesh>(null);
  const lenses = useRef<InstancedMesh>(null);
  useLayoutEffect(() => {
    const m = new Matrix4();
    for (const [mesh, y, tilt] of [[housings.current, 0.09, 0], [lenses.current, 0.185, -Math.PI / 2]] as const) {
      if (!mesh) continue;
      for (let i = 0; i < count; i++) {
        const a = (i / count) * Math.PI * 2 + 0.3;
        mesh.setMatrixAt(i, m.makeRotationX(tilt).setPosition(Math.cos(a) * radius, y, Math.sin(a) * radius));
      }
      mesh.instanceMatrix.needsUpdate = true;
      mesh.computeBoundingSphere();
    }
  }, [radius, count]);
  return (
    <group>
      <instancedMesh ref={housings} args={[undefined, undefined, count]}>
        <cylinderGeometry args={[0.16, 0.2, 0.18, 10]} />
        <meshStandardMaterial color="#2b2d30" metalness={0.5} roughness={0.5} />
      </instancedMesh>
      <instancedMesh ref={lenses} args={[undefined, undefined, count]}>
        <circleGeometry args={[0.12, 12]} />
        <meshBasicMaterial color={lens} toneMapped={false} />
      </instancedMesh>
      {night > 0.01 ? (
        <mesh rotation={[-Math.PI / 2, 0, 0]} position={[0, 0.07, 0]}>
          <circleGeometry args={[radius + pool, 40]} />
          <meshBasicMaterial map={tex} color="#ffc98a" transparent opacity={0.3 * night} blending={AdditiveBlending} depthWrite={false} />
        </mesh>
      ) : null}
    </group>
  );
}
