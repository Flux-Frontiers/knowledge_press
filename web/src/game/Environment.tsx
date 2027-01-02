import { useFrame, useThree } from "@react-three/fiber";
import { useEffect, useLayoutEffect, useMemo, useRef } from "react";
import { AdditiveBlending, BackSide, Color, DataTexture, DirectionalLight, DoubleSide, InstancedMesh, Matrix3, type Mesh, MeshStandardMaterial, Object3D, type Points, RepeatWrapping, ShaderChunk, ShaderMaterial, SRGBColorSpace, TextureLoader, Vector3 } from "three";
import type { Forest } from "./forest";
import type { SkyState } from "./sky";
import { planetPositions } from "./planets";
import { starBuffers } from "./stars";
import { flash } from "./storm";
import { CLOUD_GLSL, CLOUDS, cloudUniforms, cloudView, showClouds } from "./cloudView";
import { falling, fogMix, overcast, skyGray, weather } from "./weather";
import { shadowCenter, shadowStale, snapToTexels, type ShadowState } from "./shadowCache";
import { fadeShadowChunk } from "./shadowFade";
import { host } from "./host";
import { cinema, OWNED_SHOT } from "./cinema";
import { FALLEN_CELL, fallenCells, fallenCount, fallenLeaves, floorLitter, leafClusterGeometry, litterMap, rockGeometry, tuftGeometry } from "./forestFloor";
import { SEASONS, type SeasonName } from "./seasons";
import { sim } from "./sim";
import { selectLeafDensity, selectLeavesLying, useGame } from "./store";
import { VARIANT } from "./trial";

/**
 * A camera-centred sky: no distant sphere edge when exploring the outer groves.
 * The sun and moon stand where sky.ts puts them for the clock. The moon is drawn
 * as a sphere lit from the sun's direction, so its phase, and which way its
 * lit side faces, come from where the two actually are. Both discs are drawn
 * about eight times their true size so they read from the cart.
 */
/** The renderer's exposure (ForestCanvas); the start screen lifts it at night (Player). */
export const EXPOSURE = 1.1;

/** Fog gray, in the dark and in the day. */
export const FOG_NIGHT = new Color("#2b323a");
export const FOG_DAY = new Color("#d3d9db");

/**
 * The `?clouds` trial's additions to the sky's shaders, empty without it. The
 * picture has the library's own sun and a smaller full moon, so our sun is left
 * out and the sky behind our moon is taken from beside it.
 */
const CLOUD_DOME = CLOUDS ? `
              float open = clearAir;
              if (cloudMix > 0.0) {
                vec3 at = d;
                if (dot(d, moonDir) > cos(0.032)) {
                  vec3 off = d - moonDir * dot(d, moonDir) + vec3(1e-6, 0.0, 0.0);
                  at = normalize(moonDir + normalize(off) * 0.032);
                }
                vec4 cloud = cloudSky(at);
                col = mix(col, cloud.rgb, cloudMix);
                open = mix(clearAir, openSky(cloud), cloudMix);
              }` : "";
const CLOUD_PARS = CLOUDS ? CLOUD_GLSL : "";
const CLOUD_STARS = CLOUDS ? "if (cloudMix > 0.0) vLevel *= mix(1.0, openSky(cloudSky(d)), cloudMix);" : "";
const cloudy = () => (CLOUDS ? cloudUniforms() : {});
/** three calls these for every object, so never undefined. */
const beforeStars = function (this: Points) { if (CLOUDS) showClouds(this.material); };
const beforeDome = function (this: Mesh) { if (CLOUDS) showClouds(this.material); };

export function Sky({ sky, season }: { sky: SkyState; season: SeasonName }) {
  const dome = useRef<Object3D>(null);
  const material = useRef<ShaderMaterial>(null);
  // NASA SVS's LRO colour map (public/textures/moon/CREDITS.md): the moon's surface, lit by the shader.
  const moonMap = useMemo(() => {
    const tex = new TextureLoader().load("textures/moon/moon_color.jpg", () => {
      const u = material.current?.uniforms;
      if (u?.moonReady) u.moonReady.value = 1;
    });
    tex.colorSpace = SRGBColorSpace;
    return tex;
  }, []);
  useEffect(() => () => moonMap.dispose(), [moonMap]);
  const uniforms = useMemo(() => ({
    zenith: { value: new Color() },
    horizon: { value: new Color() },
    daylight: { value: 0 },
    warmth: { value: 0 },
    sunDir: { value: new Vector3(0, 1, 0) },
    moonDir: { value: new Vector3(0, -1, 0) },
    moonFraction: { value: 0 },
    moonMap: { value: moonMap },
    moonReady: { value: 0 },
    fogTint: { value: new Color() },
    fogMix: { value: 0 },
    clearAir: { value: 1 },
    flash: { value: 0 },
    flashDir: { value: new Vector3(1, 0, 0) },
    ...cloudy(),
  }), [moonMap]);
  // Written through the material, not `uniforms`: the material holds its own
  // copy, sharing the Color and Vector3 objects but not plain numbers, so a
  // number set on `uniforms` after the first render would never reach the shader.
  useEffect(() => {
    const u = (material.current?.uniforms ?? uniforms) as typeof uniforms;
    const t = sky.daylight;
    u.zenith.value.set("#071224").lerp(new Color(season === "winter" ? "#7496af" : "#3563b1"), t);
    u.horizon.value.set("#263c51").lerp(new Color(season === "autumn" ? "#e8c8a1" : "#7dadec"), t);
    u.daylight.value = t;
    u.warmth.value = sky.warmth;
    u.sunDir.value.set(...sky.sunDir);
    u.moonDir.value.set(...sky.moonDir);
    u.moonFraction.value = sky.moonFraction;
    // In case the map finished loading before the material existed to hear it.
    if (moonMap.image) u.moonReady.value = 1;
  }, [sky, season, uniforms, moonMap]);
  // Fog and cloud gray the sky toward the fog's color and hide the sun, moon and stars.
  useFrame(() => {
    const u = material.current?.uniforms as typeof uniforms | undefined;
    if (!u) return;
    const mix = skyGray(weather, falling);
    u.fogTint.value.copy(FOG_NIGHT).lerp(FOG_DAY, sky.daylight);
    u.fogMix.value = mix;
    u.clearAir.value = 1 - overcast(weather);
    u.flash.value = flash.level;
    u.flashDir.value.set(...flash.dir).normalize();
    // The trial sky hides them cloud by cloud, so there only fog dims them all.
    const hidden = overcast(weather) + (fogMix(weather) - overcast(weather)) * cloudView.mix;
    // Unlike the dome, stars and planets are drawn as points, so they dim on their own uniform.
    for (const m of [starMaterial, planetMaterial]) {
      const s = m.current?.uniforms as StarUniforms | undefined;
      if (s) s.opacity.value = 0.9 * (1 - sky.daylight) ** 2 * (1 - hidden) ** 2;
    }
  });
  const starBuf = useMemo(() => starBuffers(), []);
  // The planets for the moment shown: steady points among the stars, a little larger than the
  // brightest of them, through the same twilight limit. Recomputed every ten minutes of sky
  // time: planets barely move in that.
  const planetTick = Math.round(sky.time / 600000);
  const planetBuf = useMemo(() => {
    const ps = planetPositions(new Date(planetTick * 600000));
    return { dir: new Float32Array(ps.flatMap((q) => q.dir)), mag: new Float32Array(ps.map((q) => q.mag)), tint: new Float32Array(ps.flatMap((q) => q.tint)) };
  }, [planetTick]);
  const starMaterial = useRef<ShaderMaterial>(null);
  const planetMaterial = useRef<ShaderMaterial>(null);
  const starUniforms = useMemo(starUniformSet, []);
  const planetUniforms = useMemo(starUniformSet, []);
  const gl = useThree((s) => s.gl);
  // Stars come out as the sky darkens, not at a switch, and the brightest first: twilight
  // washes out the faint stars long before the bright ones, so the limiting magnitude falls
  // from 6 in full dark to about 2.4 with the sun 2 degrees down (dusk and dawn).
  const starOpacity = 0.9 * (1 - sky.daylight) ** 2;
  const starLimit = 6 - 12 * sky.daylight;
  useEffect(() => {
    for (const [m, fallback] of [[starMaterial, starUniforms], [planetMaterial, planetUniforms]] as const) {
      const u = (m.current?.uniforms ?? fallback) as StarUniforms;
      u.equToWorld.value.set(...(sky.starMatrix as [number, number, number, number, number, number, number, number, number]));
      u.pixelRatio.value = gl.getPixelRatio();
      u.limit.value = starLimit;
      u.moonDir.value.set(...sky.moonDir);
    }
  }, [sky.starMatrix, sky.moonDir, starLimit, starUniforms, planetUniforms, planetTick, gl]);
  useFrame(({ camera }) => dome.current?.position.copy(camera.position));
  return (
    <group ref={dome}>
      <mesh renderOrder={-10} onBeforeRender={beforeDome}>
        <sphereGeometry args={[280, 32, 16]} />
        <shaderMaterial ref={material} side={BackSide} depthWrite={false} uniforms={uniforms}
          vertexShader={`varying vec3 direction;
            void main() { direction = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }`}
          fragmentShader={`varying vec3 direction;
            uniform vec3 zenith; uniform vec3 horizon; uniform float daylight; uniform float warmth;
            uniform vec3 sunDir; uniform vec3 moonDir; uniform float moonFraction;
            uniform sampler2D moonMap; uniform float moonReady;
            uniform vec3 fogTint; uniform float fogMix; uniform float clearAir;
            uniform float flash; uniform vec3 flashDir;${CLOUD_PARS}
            void main() {
              vec3 d = normalize(direction);
              vec3 col = mix(horizon, zenith, pow(max(d.y, 0.0), 0.4));
              // Sunrise and sunset: the low sky warms, most toward the sun.
              vec2 dh = normalize(d.xz + vec2(1e-5));
              vec2 sh = normalize(sunDir.xz + vec2(1e-5));
              float toward = 0.35 + 0.65 * pow(max(dot(dh, sh), 0.0), 3.0);
              col = mix(col, vec3(.98, .55, .30), warmth * toward * pow(1.0 - max(d.y, 0.0), 3.0) * 0.75);
              // Fog and cloud: the whole sky goes to the fog's color, and the discs are lost in it.
              col = mix(col, fogTint, fogMix);
              // Lightning in the cloud, brightest the way it struck.
              col += vec3(.55, .63, .85) * flash * (.3 + .7 * pow(max(dot(d, flashDir), 0.0), 2.0));${CLOUD_DOME}
              float sun = max(dot(d, sunDir), 0.0);
              float sunUp = smoothstep(-0.05, 0.02, sunDir.y) * clearAir${CLOUDS ? " * (1.0 - cloudMix)" : ""};
              col += vec3(1., .55, .28) * pow(sun, 6.) * .3 * warmth * sunUp;
              col += vec3(1., .8, .5) * pow(sun, 32.) * .28 * daylight * sunUp;
              // Mixed in, not added, so a low sun stays orange instead of clipping to white.
              col = mix(col, mix(vec3(1., .97, .88), vec3(1., .42, .16), warmth) * 1.15, smoothstep(.9992, .9997, sun) * sunUp);
              // The moon: 0.0374 is the sine of the disc's radius (acos 0.9993, about 2.1 degrees).
              // Disc coordinates and the map lookup run for every pixel, outside the branch,
              // so the texture's mipmap derivatives stay defined.
              float md = dot(d, moonDir);
              float moonUp = smoothstep(-0.03, 0.03, moonDir.y) * ${CLOUDS ? "open" : "clearAir"};
              vec3 right = normalize(cross(moonDir, vec3(0.0, 1.0, 0.0)) + vec3(1e-4, 0.0, 0.0));
              vec3 up = cross(right, moonDir);
              vec2 p = vec2(dot(d, right), dot(d, up)) / 0.0374;
              float r2 = dot(p, p);
              float z = sqrt(max(1.0 - r2, 0.0));
              // The near side faces us: longitude runs toward the viewer's right (Mare Crisium
              // is at +59), latitude up. The map is equirectangular, centred on longitude 0.
              vec2 muv = vec2(0.5 + atan(p.x, max(z, 1e-4)) / 6.2831853, 0.5 + asin(clamp(p.y, -1.0, 1.0)) / 3.1415927);
              vec3 albedo = mix(vec3(.82), texture2D(moonMap, muv).rgb, moonReady);
              // The mosaic is normalised flat and a little blue: half its colour, and more contrast for the maria.
              albedo = mix(vec3(dot(albedo, vec3(.2126, .7152, .0722))), albedo, 0.5);
              albedo = pow(albedo, vec3(1.8)) * 1.45;
              if (md > 0.9993 && moonUp > 0.0 && r2 < 1.0) {
                // The visible hemisphere's normal faces back toward the viewer.
                vec3 n = p.x * right + p.y * up - z * moonDir;
                float lit = smoothstep(-0.04, 0.08, dot(n, sunDir));
                float edge = smoothstep(1.0, 0.85, r2) * moonUp;
                // Earthshine: the unlit side is faintly there at night.
                col = mix(col, albedo * .1, (1.0 - lit) * edge * (1.0 - daylight) * 0.75);
                col = mix(col, albedo * 1.05, lit * edge * mix(1.0, 0.55, daylight));
              }
              col += vec3(.45, .5, .62) * pow(max(md, 0.0), 900.0) * .35 * moonFraction * (1.0 - daylight) * moonUp;
              gl_FragColor = vec4(col, 1.);
              #include <tonemapping_fragment>
              #include <colorspace_fragment>
            }`} />
      </mesh>
      <points onBeforeRender={beforeStars} visible={starOpacity > 0.01} frustumCulled={false}>
        <bufferGeometry>
          <bufferAttribute attach="attributes-position" args={[starBuf.dir, 3]} />
          <bufferAttribute attach="attributes-mag" args={[starBuf.mag, 1]} />
          <bufferAttribute attach="attributes-tint" args={[starBuf.color, 3]} />
        </bufferGeometry>
        <shaderMaterial ref={starMaterial} transparent depthWrite={false} blending={AdditiveBlending} uniforms={starUniforms}
          vertexShader={`uniform mat3 equToWorld; uniform float pixelRatio; uniform float limit; uniform vec3 moonDir;${CLOUD_PARS}
            attribute float mag; attribute vec3 tint;
            varying vec3 vTint; varying float vLevel;
            void main() {
              // The catalog's equatorial direction, turned to where it stands now.
              vec3 d = equToWorld * position;
              // Brighter stars are bigger and stronger; ones near the horizon
              // are dimmed by the air and vanish below it.
              float bright = clamp(6.0 - mag, 0.0, 7.5);
              gl_PointSize = clamp(1.3 + 0.7 * bright, 1.3, 6.0) * pixelRatio;
              vLevel = clamp(0.45 + 0.13 * bright, 0.45, 1.0) * smoothstep(0.0, 0.12, d.y) * smoothstep(limit + 0.6, limit - 0.6, mag);
              // Behind the moon's disc (the dome's 0.0374 rad, a little wider for the sprite's glow).
              vLevel *= step(dot(d, moonDir), cos(0.0374 * 1.15));${CLOUD_STARS}
              vTint = tint;
              gl_Position = projectionMatrix * modelViewMatrix * vec4(d * 240.0, 1.0);
            }`}
          fragmentShader={`uniform float opacity;
            varying vec3 vTint; varying float vLevel;
            void main() {
              float r = length(gl_PointCoord - 0.5) * 2.0;
              float a = smoothstep(1.0, 0.0, r);
              gl_FragColor = vec4(vTint * a * a * vLevel * opacity, 1.0);
              #include <colorspace_fragment>
            }`} />
      </points>
      <points key={planetTick} onBeforeRender={beforeStars} visible={starOpacity > 0.01} frustumCulled={false}>
        <bufferGeometry>
          <bufferAttribute attach="attributes-position" args={[planetBuf.dir, 3]} />
          <bufferAttribute attach="attributes-mag" args={[planetBuf.mag, 1]} />
          <bufferAttribute attach="attributes-tint" args={[planetBuf.tint, 3]} />
        </bufferGeometry>
        <shaderMaterial ref={planetMaterial} transparent depthWrite={false} blending={AdditiveBlending} uniforms={planetUniforms}
          vertexShader={`uniform mat3 equToWorld; uniform float pixelRatio; uniform float limit; uniform vec3 moonDir;${CLOUD_PARS}
            attribute float mag; attribute vec3 tint;
            varying vec3 vTint; varying float vLevel;
            void main() {
              vec3 d = equToWorld * position;
              float bright = clamp(6.0 - mag, 0.0, 7.5);
              gl_PointSize = clamp(2.0 + 0.8 * bright, 2.0, 8.0) * pixelRatio;
              vLevel = clamp(0.6 + 0.12 * bright, 0.6, 1.15) * smoothstep(0.0, 0.12, d.y) * smoothstep(limit + 0.6, limit - 0.6, mag);
              vLevel *= step(dot(d, moonDir), cos(0.0374 * 1.15));${CLOUD_STARS}
              vTint = tint;
              gl_Position = projectionMatrix * modelViewMatrix * vec4(d * 240.0, 1.0);
            }`}
          fragmentShader={`uniform float opacity;
            varying vec3 vTint; varying float vLevel;
            void main() {
              float r = length(gl_PointCoord - 0.5) * 2.0;
              float a = smoothstep(1.0, 0.0, r);
              gl_FragColor = vec4(vTint * a * a * vLevel * opacity, 1.0);
              #include <colorspace_fragment>
            }`} />
      </points>
    </group>
  );
}

/** Uniforms for the star and planet points: one set per material. */
function starUniformSet() {
  return { equToWorld: { value: new Matrix3() }, opacity: { value: 0 }, pixelRatio: { value: 1 }, limit: { value: 6 }, moonDir: { value: new Vector3(0, -1, 0) }, ...cloudy() };
}
type StarUniforms = ReturnType<typeof starUniformSet>;

/** Tablets and phones: fewer pixels and a smaller shadow map keep the frame rate up. */
export const COARSE_POINTER = typeof matchMedia === "function" && matchMedia("(pointer: coarse)").matches;
/** The Mac app: a known, capable GPU. A desktop browser could be any machine. */
export const MAC_APP = !COARSE_POINTER && host.available;
/** Twice the leaves at every level (preferences.ts leafScaleFor): the Mac app only; the web keeps the touch levels everywhere. */
export const DOUBLE_LEAVES = MAC_APP;
/** Phones: a touch screen under 640px on its short side. */
export const PHONE = COARSE_POINTER && Math.min(screen.width, screen.height) < 640;

/**
 * WebKit (Safari, and every browser on iOS) renders a texture black when
 * anisotropic filtering is on: roads, plazas and bark all went black in Safari
 * while rocks, which never set it, were fine. Chrome's "Chrome/" token keeps it
 * out; iOS Chrome ("CriOS") runs WebKit and stays in.
 */
const WEBKIT = typeof navigator !== "undefined" && /AppleWebKit/.test(navigator.userAgent) && !/Chrome\//.test(navigator.userAgent);

/** Anisotropy to set on a texture: `n` where it works, off (1) in WebKit. */
export function textureAnisotropy(n: number): number {
  return WEBKIT ? 1 : n;
}

/**
 * Touch screens and browsers: one shadow map round the cart (or a shot's
 * camera), 60 m each way, redrawn only when stale. Its shadows fade out over its
 * outer quarter (shadowFade.ts), so groves ease into shadow as the cart nears
 * them instead of switching on at the edge. The light sits back twice the
 * half-width. Touch screens take 2048 (texels 5.9 cm), a desktop browser 4096
 * (2.9 cm, about 64 MB): fine enough for a small normal bias, so the cart's
 * boards and spokes keep their shadows.
 */
const CART_HALF = 60;
const CART_MAP = COARSE_POINTER ? 2048 : 4096;
const CART_NORMAL_BIAS = COARSE_POINTER ? 0.08 : 0.02;
/**
 * The Mac app shadows the whole world at once: a fixed square 310 m each way
 * from the redwood (the forest's radius is about 290 m), texels 7.6 cm, so every
 * grove casts. The light sits back one half-width, which the tallest tree is
 * well inside. About 256 MB of GPU memory.
 */
const WORLD_HALF = 310;
const WORLD_MAP = 8192;
/** `?nolod` turns off texel snapping and the shadow cache, to compare (shadowCache.ts). */
const NOLOD = typeof window !== "undefined" && new URLSearchParams(window.location.search).has("nolod");
/** Shadow map texels snapped, so shadow edges keep still as the cart drives. */
const SHADOW_SNAP = !NOLOD;
/** Redraw the shadow map only when stale, everywhere but the Mac app, which affords it every frame. */
const SHADOW_CACHE = !MAC_APP && !NOLOD;

// Before anything compiles: every sun shadow fades out at its map's edge.
{
  const { source, patched } = fadeShadowChunk(ShaderChunk.shadowmap_pars_fragment);
  if (patched > 0) ShaderChunk.shadowmap_pars_fragment = source;
  else console.warn("shadowFade: three's shadow lookup changed; shadows will not fade at the edge");
}

/**
 * The sun's (or the moon's, or the stars') one shadow-casting light, sky.ts. A
 * Mac app: one map over the whole world, redrawn every frame. A touch screen or
 * a browser: a map round the cart, or round a shot's camera (`?flyin`, `?ufocam`),
 * redrawn only when stale (shadowCache.ts shadowStale). Centred on whole texels
 * so its edges keep still as the cart drives.
 */
export function Sunlight({ light: l, shadows }: { light: SkyState["light"]; shadows: boolean }) {
  const light = useRef<DirectionalLight>(null);
  const target = useMemo(() => new Object3D(), []);
  const gl = useThree((t) => t.gl);
  const last = useRef<ShadowState | null>(null);
  // Never from below the ground: a sun on the horizon still lights from just above it.
  const dir = useMemo(() => new Vector3(l.dir[0], Math.max(l.dir[1], 0.05), l.dir[2]).normalize(), [l.dir]);
  const casting = shadows && l.shadow > 0.01;
  // A trial (trial.ts): the light keeps its shadow when it casts none, so no shader is rebuilt at nightfall.
  const keep = VARIANT === "keepshadows" && SHADOW_CACHE && shadows;
  const half = MAC_APP ? WORLD_HALF : CART_HALF;
  const size = MAC_APP ? WORLD_MAP : CART_MAP;
  const back = MAC_APP ? WORLD_HALF : 2 * half;
  useEffect(() => {
    if (!SHADOW_CACHE) return;
    gl.shadowMap.autoUpdate = false;
    return () => { gl.shadowMap.autoUpdate = true; };
  }, [gl]);
  // A map that has just started casting has nothing in it yet.
  useEffect(() => { last.current = null; }, [casting]);
  useFrame(() => {
    if (!light.current) return;
    const d: [number, number, number] = [dir.x, dir.y, dir.z];
    const g = useGame.getState();
    // The whole world's map stays put; the cart's follows the cart, or a shot that owns the
    // camera (Player.tsx).
    const [cx, cz] = MAC_APP ? [0, 0] : shadowCenter(sim.x, sim.z, (OWNED_SHOT || g.drones) && g.playing && cinema.weight > 0.999 ? cinema : null, half);
    const [tx, ty, tz] = SHADOW_SNAP ? snapToTexels(cx, cz, d, (2 * half) / size) : [cx, 0, cz];
    target.position.set(tx, ty, tz);
    light.current.position.set(tx + dir.x * back, ty + dir.y * back, tz + dir.z * back);
    target.updateMatrixWorld();
    if (SHADOW_CACHE && keep && !casting) {
      // Drawn once, so the map exists; its shadows have no strength.
      if (!last.current) {
        gl.shadowMap.needsUpdate = true;
        last.current = { x: cx, z: cz, dir: d, frames: 0 };
      }
    } else if (SHADOW_CACHE && casting) {
      if (shadowStale(last.current, cx, cz, d, (g.preferences.motion && !g.paused) || g.timelinePlaying)) {
        gl.shadowMap.needsUpdate = true;
        last.current = { x: cx, z: cz, dir: d, frames: 0 };
      } else if (last.current) {
        last.current.frames++;
      }
    }
    // Fog and cloud take the sun's strength and soften its shadows.
    const o = overcast(weather);
    light.current.intensity = l.intensity * (1 - 0.7 * o);
    light.current.shadow.intensity = l.shadow * (1 - o);
  });
  return <>
    <primitive object={target} />
    {/* With no shadow to cast (night, twilight, a low sun) the shadow pass is skipped entirely. */}
    <directionalLight ref={light} target={target} color={l.color}
      intensity={l.intensity} castShadow={casting || keep} shadow-intensity={l.shadow}
      shadow-mapSize={[size, size]} shadow-camera-left={-half} shadow-camera-right={half}
      shadow-camera-top={half} shadow-camera-bottom={-half} shadow-camera-near={1} shadow-camera-far={2 * back}
      // The bias is a fraction of the camera's depth range: about 3 cm of depth either way.
      shadow-bias={-0.0002 * 160 / (2 * back)} shadow-normalBias={MAC_APP ? 0.1 : CART_NORMAL_BIAS} />
  </>;
}

/** Meters of ground one repeat of the floor texture covers: the photo's real size. */
export const GROUND_TILE_M = 2;

/**
 * The forest floor: Poly Haven's forrest_ground_01 (CC0), a photographed 2 m square of
 * grass, twigs and leaf litter, repeated at its true size across a ground disc of
 * `diameter` meters (see public/textures/ground/CREDITS.md). It multiplies the
 * season's ground color, so its mean was set to the old canvas speckle's and the
 * seasons land as before.
 */
export function useGroundTexture(diameter: number) {
  const texture = useMemo(() => {
    const result = new TextureLoader().load("textures/ground/forest_floor.jpg");
    result.wrapS = result.wrapT = RepeatWrapping;
    result.repeat.set(diameter / GROUND_TILE_M, diameter / GROUND_TILE_M);
    result.anisotropy = textureAnisotropy(8);
    result.colorSpace = SRGBColorSpace;
    return result;
  }, [diameter]);
  useEffect(() => () => texture.dispose(), [texture]);
  return texture;
}

/** CC0 ambientCG Rock028 (see public/textures/rock/CREDITS.md), tinted per rock by instance colour. */
function rockMaterial() {
  const loader = new TextureLoader();
  const load = (map: string, srgb = false) => {
    const tex = loader.load(`textures/rock/rock_${map}.jpg`);
    tex.wrapS = tex.wrapT = RepeatWrapping;
    if (srgb) tex.colorSpace = SRGBColorSpace;
    return tex;
  };
  return new MeshStandardMaterial({ map: load("color", true), normalMap: load("normal"), roughness: 0.95 });
}

const litterColor = new Color();

/**
 * The fallen leaves' colours over the whole floor (forestFloor.ts litterMap): a
 * faint layer over the grove patches and under the roads, as strong as the fall
 * has brought down and as much as still lies. Autumn only. The native floor
 * takes the same hue in its shader (Renderer.swift litterMap).
 */
export function LitterTint({ forest, season, ground }: { forest: Forest; season: SeasonName; ground: Color }) {
  const map = useMemo(() => {
    const m = litterMap(forest);
    const texture = new DataTexture(m.data, m.side, m.side);
    // Rows run from -z, and the laid-down plane's v from +z.
    texture.repeat.set(1, -1);
    texture.offset.set(0, 1);
    texture.needsUpdate = true;
    return { texture, half: m.half };
  }, [forest]);
  useEffect(() => () => map.texture.dispose(), [map]);
  const density = useGame(selectLeafDensity);
  const lying = useGame(selectLeavesLying);
  const strength = season === "autumn" ? Math.min(1, Math.max(0, (1 - density) / (1 - SEASONS.winter.density))) * lying : 0;
  // The hue at about the floor's own light: the ground colour times the photo's mean.
  const shade = useMemo(() => new Color().setScalar(0.55 * (0.2126 * ground.r + 0.7152 * ground.g + 0.0722 * ground.b)), [ground]);
  if (strength <= 0) return null;
  return (
    <mesh rotation={[-Math.PI / 2, 0, 0]} position={[0, 0.02, 0]} receiveShadow>
      <planeGeometry args={[2 * map.half, 2 * map.half]} />
      <meshStandardMaterial map={map.texture} color={shade} transparent opacity={0.5 * strength} depthWrite={false} roughness={1} />
    </mesh>
  );
}

export function ForestFloor({ forest, season }: { forest: Forest; season: SeasonName }) {
  const grass = useRef<InstancedMesh>(null);
  const rocks = useRef<InstancedMesh>(null);
  const rockGeo = useMemo(() => rockGeometry(3.7), []);
  const tuftGeo = useMemo(() => tuftGeometry(), []);
  const rockMat = useMemo(() => rockMaterial(), []);
  const leafGeo = useMemo(() => leafClusterGeometry(), []);
  const leafMat = useMemo(() => {
    const m = new MeshStandardMaterial({ roughness: 0.95, vertexColors: true });
    // A fallen leaf shrinks away from 50 to 70 m, where a cluster is a few pixels: no edge to pop.
    m.onBeforeCompile = (shader) => {
      shader.vertexShader = shader.vertexShader.replace("#include <begin_vertex>", `
        #include <begin_vertex>
        vec2 at = (modelMatrix * instanceMatrix * vec4(0.0, 0.0, 0.0, 1.0)).xz;
        transformed *= 1.0 - smoothstep(50.0, 70.0, distance(at, cameraPosition.xz));
      `);
    };
    m.customProgramCacheKey = () => "forest-fallen-fade-v1";
    return m;
  }, []);
  const sway = useMemo(() => ({ value: 0 }), []);
  const grassMat = useMemo(() => {
    const m = new MeshStandardMaterial({ side: DoubleSide, roughness: 1, vertexColors: true });
    m.onBeforeCompile = (shader) => {
      shader.uniforms.swayTime = sway;
      shader.vertexShader = "uniform float swayTime;\n" + shader.vertexShader.replace("#include <begin_vertex>", `
        #include <begin_vertex>
        float ph = instanceMatrix[3].x * .21 + instanceMatrix[3].z * .17;
        transformed.x += sin(swayTime * 2.1 + ph) * .12 * position.y * position.y;
        transformed.z += cos(swayTime * 1.7 + ph) * .07 * position.y * position.y;
      `);
    };
    m.customProgramCacheKey = () => "forest-grass-sway-v2";
    return m;
  }, [sway]);
  useEffect(() => () => {
    rockGeo.dispose(); tuftGeo.dispose(); grassMat.dispose();
    rockMat.map?.dispose(); rockMat.normalMap?.dispose(); rockMat.dispose();
    leafGeo.dispose(); leafMat.dispose();
  }, [rockGeo, tuftGeo, grassMat, rockMat, leafGeo, leafMat]);
  useFrame((_, delta) => {
    const s = useGame.getState();
    if (s.preferences.motion && !s.paused) sway.value += Math.min(delta, 0.1);
  });
  const litter = useMemo(() => floorLitter(forest, season), [forest, season]);
  useLayoutEffect(() => {
    if (!grass.current || !rocks.current) return;
    for (const [mesh, set] of [[grass.current, litter.grass], [rocks.current, litter.rocks]] as const) {
      mesh.instanceMatrix.array.set(set.matrix.subarray(0, set.count * 16));
      for (let i = 0; i < set.count; i++) mesh.setColorAt(i, litterColor.fromArray(set.color, i * 3));
      mesh.count = set.count;
      mesh.instanceMatrix.needsUpdate = true;
      if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
      mesh.computeBoundingSphere();
    }
  }, [litter]);
  // The broadleaf leaves fallen so far (forestFloor.ts fallenLeaves), as many as still lie, in
  // FALLEN_CELL squares drawn out to 70 m: laid again when the season, the day's density
  // or the share still lying changes, at most daily. A phone draws half of them.
  const fallen = useMemo(() => fallenLeaves(forest, season), [forest, season]);
  const cells = useMemo(() => fallenCells(fallen), [fallen]);
  const meshes = useRef<(InstancedMesh | null)[]>([]);
  const down = fallenCount(fallen.hash, useGame(selectLeafDensity));
  const lying = useGame(selectLeavesLying) * (COARSE_POINTER ? 0.5 : 1);
  useLayoutEffect(() => {
    cells.forEach((cell, c) => {
      const mesh = meshes.current[c];
      if (!mesh) return;
      let n = 0;
      for (const i of cell.index) {
        if (i >= down || fallen.share[i]! >= lying) continue;
        mesh.instanceMatrix.array.set(fallen.matrix.subarray(i * 16, i * 16 + 16), n * 16);
        mesh.setColorAt(n, litterColor.fromArray(fallen.color, i * 3));
        n++;
      }
      mesh.instanceMatrix.needsUpdate = true;
      if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
      mesh.count = n;
      mesh.computeBoundingSphere();
    });
  }, [fallen, cells, down, lying]);
  // Past 70 m from its square's edge a cluster has shrunk away; the frustum culls the rest.
  useFrame(({ camera }) => {
    const reach = FALLEN_CELL * 0.71 + 70;
    cells.forEach((cell, c) => {
      const mesh = meshes.current[c];
      if (mesh) mesh.visible = mesh.count > 0 && Math.hypot(camera.position.x - cell.x, camera.position.z - cell.z) < reach;
    });
  });
  return <>
    {/* No grass stands above the snow. */}
    <instancedMesh ref={grass} visible={season !== "winter"} args={[tuftGeo, grassMat, litter.grass.count]} receiveShadow />
    <instancedMesh ref={rocks} args={[rockGeo, rockMat, litter.rocks.count]} receiveShadow castShadow />
    {cells.map((cell, c) => (
      <instancedMesh key={`${cell.x},${cell.z}`} ref={(m) => { meshes.current[c] = m; }} args={[leafGeo, leafMat, cell.index.length]} receiveShadow />
    ))}
  </>;
}
