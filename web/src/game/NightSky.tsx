import { useMemo } from "react";
import { host } from "./host";
import { canLocate, locate } from "./location";
import { timeZonePlace } from "./sky";
import { useGame } from "./store";
import { planetsTonight, type PlanetTonight, tonight } from "./tonight";

const DAY = 86400000;
const RAD = Math.PI / 180;

const date = (t: number) => new Date(t).toLocaleDateString(undefined, { weekday: "short", month: "short", day: "numeric" });
const time = (t: number) => new Date(t).toLocaleTimeString(undefined, { hour: "numeric", minute: "2-digit" });
const COMPASS = ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"];
/** A compass word for an azimuth in radians from south, positive west (sky.ts). */
const compass = (az: number) => COMPASS[Math.round(((((az / RAD + 180) % 360) + 360) % 360) / 45) % 8]!;

/** When and where to look for a planet. */
function whenUp(p: PlanetTonight, fromNow: boolean): string {
  const high = `highest in the ${compass(p.peak.az)} around ${time(p.peak.t)}`;
  return p.atStart && p.atEnd ? `up all night, ${high}`
    : p.atStart ? `in the ${compass(p.first.az)} ${fromNow ? "now" : "after dusk"}, setting around ${time(p.last.t)}`
    : p.atEnd ? `rises around ${time(p.first.t)} in the ${compass(p.first.az)}, ${high}`
    : `up from ${time(p.first.t)} to ${time(p.last.t)}, ${high}`;
}

/**
 * Tonight in the forest's sky, for the About page: the moon's phase and the next
 * full and new moon, the meteor showers active now and coming up, the planets up
 * tonight, and where to find the pole star. Always the real date, whatever the
 * clock is set to. After art_techno's plaza, which took the forest's meteors.
 */
export function NightSky() {
  const place = useGame((s) => s.place);
  const setPlace = useGame((s) => s.setPlace);
  const night = useMemo(() => tonight(Date.now()), []);
  const where = place ?? timeZonePlace(new Date(night.now));
  const planets = useMemo(() => planetsTonight(night.now, where), [night.now, where.lat, where.lon]); // eslint-disable-line react-hooks/exhaustive-deps
  const hemi = (v: number) => `${Math.abs(v).toFixed(1)}° ${v >= 0 ? "N" : "S"}`;
  const dark = night.fraction > 0.6 ? " Its light will wash out the fainter meteors." : night.fraction < 0.25 ? " A dark sky: good for meteors." : "";

  return (
    <>
      <h3>Tonight's sky</h3>
      <dl className="about-keys">
        <div>
          <dt>The moon</dt>
          <dd>
            {night.phase}, {Math.round(night.fraction * 100)}% lit.{dark} Full moon {date(night.full)}; new
            moon {date(night.fresh)}.
          </dd>
        </div>
        <div>
          <dt>Meteors</dt>
          <dd>
            {night.active.length
              ? night.active.map(({ name, rate, days }, i) => (
                <span key={name}>
                  {i ? " " : ""}<b>{name}</b>: up to {rate} an hour under a dark sky,{" "}
                  {Math.abs(days) < 0.6 ? "peaking tonight" : days > 0 ? `peaking ${date(night.now + days * DAY)}` : `past their peak (${date(night.now + days * DAY)})`}.
                </span>
              ))
              : "No major shower is active; a few sporadic meteors an hour still fall."}{" "}
            Coming up: {night.coming.map(({ name, days }) => `the ${name}, peaking ${date(night.now + days * DAY)}`).join("; ")}.
            Set the clock to Night or Live to watch; real rates are slow
            {/* The app has no address bar. */}
            {host.available ? "." : <>, so add <code>?meteors=10</code> to the
            address for ten times as many, or <code>?meteors=geminids:20</code> to see a shower at its peak.</>}
          </dd>
        </div>
        <div>
          <dt>Planets</dt>
          <dd>
            {planets.rows.length
              ? planets.rows.map((r, i) => (
                <span key={r.name}>{i ? " " : ""}<b>{r.name}</b> (magnitude {r.mag.toFixed(1)}): {whenUp(r, planets.fromNow)}.</span>
              ))
              : "No bright planet is up in tonight's dark sky."}
            {planets.hidden.length > 0 && <> {planets.hidden.join(", ").replace(/, ([^,]*)$/, " and $1")} {planets.hidden.length > 1 ? "are" : "is"} too near the sun to see.</>}
            {" "}In the forest they are steady points among the stars, a little larger than the brightest. North is
            the top of the map and the red point of the compass rose round the redwood.
          </dd>
        </div>
        <div>
          <dt>Pole star</dt>
          <dd>
            {where.lat > 0
              ? <>Polaris stands due north, {Math.round(where.lat)}° up, at the height of your latitude. Face the
                compass rose's red point and tilt the view up to find it.</>
              : <>From the southern hemisphere Polaris stays below the horizon.</>}
          </dd>
        </div>
        <div>
          <dt>Your sky</dt>
          <dd>
            {place ? <>For your location, {hemi(place.lat)}.</> : <>For your time zone, at latitude 40° N.</>}{" "}
            {!place && canLocate() && (
              <button type="button" className="text-primary underline" onClick={() => locate(setPlace)}>Use my location</button>
            )}
            {place && <span className="text-faint"> Kept only in this browser, rounded to a tenth of a degree.</span>}
          </dd>
        </div>
      </dl>
    </>
  );
}
