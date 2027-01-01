/**
 * A shot a set piece asks the ground camera to take while the rider sits
 * still (LandingField.tsx sets it; Player.tsx blends it in). `weight` 0 leaves
 * the camera to the rider, 1 hands it over entirely. Any steering, throttle or
 * look resets `idle`, and the set piece lets go until the rider is still again.
 */
export const cinema = {
  weight: 0,
  cam: [0, 0, 0] as [number, number, number],
  look: [0, 0, 0] as [number, number, number],
  /** Seconds since the rider last touched a control. */
  idle: 0,
};

/**
 * Turns the rider's view toward a height over the hub, where they sit, as the
 * great shell goes up there (FireworksSky.tsx). `weight` 0 leaves the view alone.
 */
export const gaze = { weight: 0, y: 0 };

/**
 * `?ufocam` rides the visitor's craft (LandingField.tsx): the landing starts at once
 * wherever the rider is, loops, and the camera hangs under the craft's belly looking
 * ahead and down along its path, then turns to the art tree once it is down.
 */
export const UFO_CAM = typeof window !== "undefined" && new URLSearchParams(window.location.search).has("ufocam");

/** `?flyin` flies the drone's fly-in to the corpus redwood (FlyIn.tsx, droneScript.ts). */
export const FLY_IN = typeof window !== "undefined" && new URLSearchParams(window.location.search).has("flyin");

/** `?drones` plays the drone show over the landing field round and round (DroneShow.tsx, swarmScript.ts); the store's `drones`, once. */
export const DRONES = typeof window !== "undefined" && new URLSearchParams(window.location.search).has("drones");

/** A shot that owns the camera outright, over any camera mode or flight (Player.tsx). */
export const OWNED_SHOT = UFO_CAM || FLY_IN || DRONES;

/**
 * Reload into a shot, or out of one with null. The app's web view has no address bar, so
 * the menu does this. A shot keeps a set time of day as `&time=` and drops `?tree=`.
 *
 * :param shot: `flyin`, `ufocam`, or null for the ordinary forest.
 * :param time: The time of day now set; `live` and `day` add nothing.
 */
export function goToShot(shot: "flyin" | "ufocam" | null, time: string) {
  const p = new URLSearchParams(window.location.search);
  for (const k of ["flyin", "ufocam", "drones", "time", "tree"]) p.delete(k);
  if (shot) {
    p.set(shot, "");
    if (time !== "live" && time !== "day") p.set("time", time);
  }
  const q = p.toString().replace(/=(&|$)/g, "$1");
  window.location.search = q ? `?${q}` : "";
}
