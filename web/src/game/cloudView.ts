import { Matrix3, Texture } from "three";
import { cloudQuality } from "./cloudState";

/** `?clouds` in the address: the cloud sky is on whatever the Clouds setting says, and says how it is doing. */
export const CLOUDS_ASKED = typeof window !== "undefined" && cloudQuality(window.location.search, "low") !== null;

let can: boolean | null = null;

/**
 * Whether the cloud sky can run here: it draws to a half-float picture, which
 * needs WebGL 2 and `EXT_color_buffer_float`. Asked once, of a canvas of its own.
 */
export function cloudsCanRun(): boolean {
  if (can !== null) return can;
  if (typeof document === "undefined") return false;
  try {
    const gl = document.createElement("canvas").getContext("webgl2");
    can = !!gl && gl.getExtension("EXT_color_buffer_float") !== null;
    gl?.getExtension("WEBGL_lose_context")?.loseContext();
  } catch {
    can = false;
  }
  return can;
}

/**
 * The cloud sky's picture, as CloudSky.tsx last drew it, for the dome, stars
 * and planets (Environment.tsx) to show. `mix` eases from our plain sky, 0, to
 * theirs, 1; at 0 the picture is not read.
 */
export const cloudView = {
  mix: 0,
  /** Linear light, and in alpha how far you can see that way, m. */
  picture: null as Texture | null,
  /** From a direction in view space to a place in the picture. */
  toSky: new Matrix3(),
};

const blank = new Texture();

export function cloudUniforms() {
  return { cloudMix: { value: 0 }, cloudPicture: { value: blank as Texture }, toSky: { value: new Matrix3() } };
}

/** An `onBeforeRender` for a mesh with `cloudUniforms`: by then this frame's picture is drawn. */
export function showClouds(material: unknown): void {
  const u = (material as { uniforms: ReturnType<typeof cloudUniforms> }).uniforms;
  u.cloudMix.value = cloudView.picture ? cloudView.mix : 0;
  u.cloudPicture.value = cloudView.picture ?? blank;
  u.toSky.value.copy(cloudView.toSky);
}

/**
 * GLSL. `cloudSky(d)` is the picture in world direction `d`, scaled from the
 * exposure AllWeatherJS is tuned for (0.715) to ours (1.1); `openSky` is how
 * clear of cloud it is that way, 0 to 1, by the library's own measure for stars.
 */
export const CLOUD_GLSL = `
  uniform float cloudMix; uniform sampler2D cloudPicture; uniform mat3 toSky;
  vec4 cloudSky(vec3 d) {
    vec3 q = toSky * (mat3(viewMatrix) * d);
    vec4 c = texture2D(cloudPicture, clamp(q.xy / max(q.z, 1e-4), 0.0, 1.0));
    return vec4(c.rgb * 0.65, c.a);
  }
  float openSky(vec4 c) { return clamp((c.a - 2350.0) / 9650.0, 0.0, 1.0); }
`;
