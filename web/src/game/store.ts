import { create } from "zustand";
import { clearYourMoots } from "./yourMoots";
import { clearLandingSeen } from "./events";
import type { TimeOfDay } from "./daylight";
import { effectiveTime, moonPhaseName, nextSunEvent, skyPlace, skyState, timeZonePlace, type Place, type SkyState, type TimeMode } from "./sky";
import { LIGHTS, lightsUp } from "./newYearDrop";
import { leafDensity, leavesLying, seasonFor, type SeasonName } from "./seasons";
import type { LiveRequest } from "./liveMoots";
import { readPreferences, type Preferences } from "./preferences";
import { resetInput } from "./input";
import { sim } from "./sim";
import { clearTourHeard } from "./tourScript";
import type { Portrait } from "./portrait";
import type { GroundCamera } from "./godEye";
import { host } from "./host";
import type { Show } from "./fireworks";
import { bookBySlug } from "./catalog";
import { bookShown } from "./timeline";
import { stopBook, type BookReading } from "./bookReading";
import { interruptReading, resumeInterrupted } from "./speech";
import { finishLap, readRing, ringStop, startRide, type RingProgress, type Tier } from "./achievements";

/** How long after a moot closes a book it cut off goes on: after the moot player's own hush. */
const BOOK_RESUME_MS = 400;

const SAVE_KEY = "kpf-library-v1";
const SAVE_VERSION = 1;

type SaveBlob = {
  version: number;
  library: string[];
  grovesVisited: string[];
  /** Exhibits whose plaque has been opened to read, by exhibit id. */
  plaques: string[];
  /** Quests done, by id; kept once done, so leaving winter does not undo Bare wood. */
  quests: string[];
  /** The ring: groves stopped at on the lap under way, laps done, and their seasons. */
  ring: RingProgress;
  /** Books pressed or opened to read at night, by slug: Night Owl progress. */
  nightBooks: string[];
  /** Moots watched, by id (a live one gets a fresh id): Moot-goer progress. */
  moots: string[];
  /** Books a caught delivery crate brought, by slug: Courier progress. */
  deliveries: string[];
  /** Times each grove has been arrived at (driven into, or stopped at on the ring), by genre. */
  groveVisits: Record<string, number>;
  /** Times each book has been opened in the reader, by slug. */
  reads: Record<string, number>;
  /** The browser's location, rounded to 0.1 degree, once it has been given. */
  place: Place | null;
  preferences: Preferences;
};

const TIME_CYCLE: Record<TimeMode, TimeMode> = { live: "dawn", dawn: "day", day: "noon", noon: "dusk", dusk: "twilight", twilight: "night", night: "live" };

function loadSave(): SaveBlob {
  const defaults: SaveBlob = {
    version: SAVE_VERSION,
    library: [],
    grovesVisited: [],
    plaques: [],
    quests: [],
    ring: readRing(null),
    nightBooks: [],
    moots: [],
    deliveries: [],
    groveVisits: {},
    reads: {},
    place: null,
    preferences: readPreferences(),
  };
  if (typeof window === "undefined") return defaults;
  try {
    const raw = window.localStorage.getItem(SAVE_KEY);
    if (!raw) return defaults;
    const parsed = JSON.parse(raw) as Partial<SaveBlob>;
    return {
      ...defaults,
      ...parsed,
      version: SAVE_VERSION,
      library: strings(parsed.library).filter((slug) => bookBySlug(slug)), // a book can leave the forest
      grovesVisited: Array.isArray(parsed.grovesVisited) ? parsed.grovesVisited : [],
      plaques: Array.isArray(parsed.plaques) ? parsed.plaques.filter((p): p is string => typeof p === "string") : [],
      quests: Array.isArray(parsed.quests) ? parsed.quests.filter((q): q is string => typeof q === "string") : [],
      ring: readRing(parsed.ring),
      nightBooks: strings(parsed.nightBooks),
      moots: strings(parsed.moots),
      deliveries: strings(parsed.deliveries),
      groveVisits: readTally(parsed.groveVisits),
      reads: readTally(parsed.reads),
      place: parsed.place && Number.isFinite(parsed.place.lat) && Number.isFinite(parsed.place.lon) ? parsed.place : null,
      preferences: readPreferences(parsed.preferences),
    };
  } catch {
    return defaults;
  }
}

/** A saved list of distinct strings, dropping anything else. */
function strings(v: unknown): string[] {
  return Array.isArray(v) ? [...new Set(v.filter((x): x is string => typeof x === "string"))] : [];
}

/** A saved count per key, keeping only whole positive counts. */
function readTally(v: unknown): Record<string, number> {
  if (!v || typeof v !== "object") return {};
  return Object.fromEntries(Object.entries(v as Record<string, unknown>)
    .filter((e): e is [string, number] => typeof e[1] === "number" && Number.isInteger(e[1]) && e[1] > 0));
}

/** The night books with `slug` added if it is night in the forest now. */
function atNight(s: { timeOfDay: TimeOfDay; nightBooks: string[] }, slug: string): string[] {
  return s.timeOfDay === "night" && !s.nightBooks.includes(slug) ? [...s.nightBooks, slug] : s.nightBooks;
}

/** A moot watched, added to the saved list once. */
function watched(moots: string[], id: string): string[] {
  return moots.includes(id) ? moots : [...moots, id];
}

/** The tally with one more for `key`. */
function bump(t: Record<string, number>, key: string): Record<string, number> {
  return { ...t, [key]: (t[key] ?? 0) + 1 };
}

function persist(s: {
  library: string[];
  grovesVisited: string[];
  plaques: string[];
  quests: string[];
  ring: RingProgress;
  nightBooks: string[];
  moots: string[];
  deliveries: string[];
  groveVisits: Record<string, number>;
  reads: Record<string, number>;
  place: Place | null;
  preferences: Preferences;
}) {
  try {
    const blob: SaveBlob = {
      version: SAVE_VERSION,
      library: s.library,
      grovesVisited: s.grovesVisited,
      plaques: s.plaques,
      quests: s.quests,
      ring: s.ring,
      nightBooks: s.nightBooks,
      moots: s.moots,
      deliveries: s.deliveries,
      groveVisits: s.groveVisits,
      reads: s.reads,
      place: s.place,
      preferences: s.preferences,
    };
    window.localStorage.setItem(SAVE_KEY, JSON.stringify(blob));
  } catch {
    /* private mode / quota */
  }
}

export type TravelMode = "free" | "circuit";

export type JumpPose = {
  x: number;
  z: number;
  yaw: number;
};

/** `figure` adds a drawing under the text: "wayfarer" is the Wayfarer's Wheel's map (WayfarerMap.tsx). */
export type PlaqueText = { title: string; byline: string; body: string; figure?: "wayfarer" };

export type GameStore = {
  playing: boolean;
  preferences: Preferences;
  setPreferences: (patch: Partial<Preferences>) => void;
  /**
   * Put every setting back as on a first visit: the Pause preferences, the
   * season and the clock (back to the date's season and Live), and the tour's
   * full welcome. The press and the groves visited stay: they are progress.
   */
  resetSettings: () => void;
  paused: boolean;
  season: SeasonName;
  /** Night or day as the sky now looks, derived from `sky`: what Night Owl goes by. The lamps have their own rule (sky.ts lamps). */
  timeOfDay: TimeOfDay;
  timeMode: TimeMode;
  /**
   * A preset's clock: the sky shows `at` when the preset was picked (`since`, real
   * time) and runs on from there at real speed. Null in live mode and for a pinned
   * preset (the shots, which want the same sky every frame).
   */
  timeFrom: { at: number; since: number } | null;
  place: Place | null;
  sky: SkyState;
  /** In live mode, the next sunrise or sunset. */
  sunEvent: { kind: "sunrise" | "sunset"; at: Date } | null;
  moonName: string;
  query: string;
  searchPick: string | null;
  /**
   * The literary timeline (timeline.ts): the year the forest is shown at, or null when
   * it is off and every tree stands. Separate from the sky's clock (timeMode).
   */
  timelineYear: number | null;
  /** The timeline is stepping forward through its years on its own. */
  timelinePlaying: boolean;
  /** Opening the timeline turns on clean view; closing it puts back what was there before. */
  cleanBeforeTimeline: boolean;
  setTimeline: (year: number | null, playing?: boolean) => void;
  library: string[];
  grovesVisited: string[];
  plaques: string[];
  /** Quests done, by id (quests.ts); never undone. */
  quests: string[];
  markQuests: (ids: string[]) => void;
  /** An evening's short New Year's show just started: the HUD offers the way to the fireworks' view. */
  fireworksOffer: boolean;
  /** A show is on and started with the sounds off or silent mode on: the HUD offers them for it until it is over (FireworksSky.tsx). */
  soundsOffer: boolean;
  /** The reader took that offer: the sounds play until the show is over, quietly if they are off; the settings stay. */
  soundsForShow: boolean;
  /** A New Year's show asked for by the app's link; FireworksSky.tsx plays it and clears this. */
  askedShow: Show | null;
  /** The drone show is on (DroneShow.tsx): at night in clear air, in clean view. Driving off ends it too (Player.tsx). */
  drones: boolean;
  startDrones: () => void;
  /** Ends it, and puts back the sky and the view it changed. */
  endDrones: () => void;
  /** Counts volleys of fireworks asked for (a quest done); FireworksSky.tsx launches one per change. */
  fireworks: number;
  launchFireworks: () => void;
  ring: RingProgress;
  /** Books pressed or opened to read at night, by slug: Night Owl progress. */
  nightBooks: string[];
  /** Moots watched, by id (a live one gets a fresh id): Moot-goer progress. */
  moots: string[];
  /** Books a caught delivery crate brought, by slug: Courier progress. */
  deliveries: string[];
  /** A delivery crate caught: record its book and pin its tree; Flyover.tsx opens it a moment later. */
  catchDelivery: (slug: string) => void;
  /** Times each grove has been arrived at, by genre; grows its stud on the Wayfarer's Wheel. */
  groveVisits: Record<string, number>;
  /** Times each book has been opened in the reader, by slug; grows its grove's stud. */
  reads: Record<string, number>;
  /** A level just reached, for the award card (HUD AwardCard); null once dismissed. */
  award: { title: string; tier: Tier; line: string } | null;
  setAward: (award: { title: string; tier: Tier; line: string } | null) => void;
  /** An exhibit's plaque opened to read: Curator progress. */
  markPlaque: (id: string) => void;
  /** A ring ride setting off: a finished lap's studs go dark for the new one. */
  startRide: () => void;
  /** Pulled up at a grove's sign on the ring: the lap under way has been there. */
  markRingStop: (genre: string) => void;
  /** Home at the redwood off the ring: counts the lap if every grove was stopped at. */
  finishRing: (groves: string[]) => boolean;
  nearbySlug: string | null;
  nearbyDist: number;
  nearbyDismissed: string | null;
  /** The tree whose card popped up on its own: the cart slowed within reading range of it. */
  cardSlug: string | null;
  /** A tree the player picked (clicked, searched, catalog): its card shows even in silent mode. */
  pinnedSlug: string | null;
  questHintHidden: string | null;
  speed: number;
  x: number;
  z: number;
  yaw: number;
  toast: string | null;
  /** Last sampled render stats, when preferences.stats is on. */
  stats: { tris: number; calls: number; fps: number } | null;
  setStats: (stats: { tris: number; calls: number; fps: number } | null) => void;
  libraryOpen: boolean;
  helpOpen: boolean;
  /** Where About opens: at the top, or at its key list (the ? key). */
  helpAt: "top" | "keys";
  lastReadSlug: string | null;
  selectedGrove: string | null;
  atlasOpen: boolean;
  /** Which list the open atlas shows: the groves, or the exhibits. */
  atlasTab: "groves" | "exhibits";
  /** The corpus catalog: every book, to jump to its tree. */
  catalogOpen: boolean;
  /** The genre the book list is narrowed to, when opened from a grove's marker. */
  catalogGenre: string | null;
  /** An exhibit plaque shown full size to read, after clicking it in the forest. */
  plaque: PlaqueText | null;
  /** The book open in the reader (Reader.tsx), by slug. */
  readingSlug: string | null;
  /** The book being read aloud (bookReading.ts), open or not; the tour says nothing while there is one. */
  bookReading: BookReading | null;
  /** The list of saved moots (MootOverlay.tsx) is open. */
  mootsOpen: boolean;
  /** The moot playing in the moot overlay, by id; a live moot's is "live-<n>". */
  mootId: string | null;
  /** The live moot a worker is holding (liveMoots.ts), while mootId is its "live-<n>". */
  liveMoot: LiveRequest | null;
  /** The tree speaking in the moot, by slug, and its moot color: Trees.tsx rings it. */
  mootSpeaker: { slug: string; color: string } | null;
  /** Hide the HUD's buttons, map, cards and search, and Guided tour and Read, leaving the drive stick. */
  cleanView: boolean;
  /** The app's worker address, when the app hosts the forest; "" for none (ForestHost). */
  hostWorker: string;
  setHostWorker: (url: string) => void;
  /** `?shot=`: a fixed camera on one tree, with no game on screen (portrait.ts). */
  portrait: Portrait | null;
  setPortrait: (portrait: Portrait | null) => void;
  /**
   * Go to a mode's moment, without stepping through the others. Time runs on from
   * it unless `pinned`.
   */
  setTimeMode: (mode: TimeMode, pinned?: boolean) => void;
  toggleCleanView: () => void;
  travelMode: TravelMode;
  /** The grove the tour is pulled up at (its caption shows), or null. */
  tourStop: string | null;
  /** What the tour is saying outside a grove stop (welcome, end of the ring): its caption, or null. */
  tourNote: string | null;
  jump: JumpPose | null;
  play: () => void;
  /** Back to the start screen: every panel closed, any tour ended, the camera circling the redwood. */
  exit: () => void;
  pause: (v?: boolean) => void;
  setSeason: (s: SeasonName) => void;
  /** Cycle the clock: live, then fixed day, then fixed night. */
  toggleTimeOfDay: () => void;
  /** Recompute the sky for the current moment; called every few seconds. */
  tickSky: () => void;
  setPlace: (place: Place) => void;
  setQuery: (q: string) => void;
  pickSearch: (slug: string | null) => void;
  collect: (slug: string, title: string) => void;
  /** Take every book out of the press. */
  emptyPress: () => void;
  /** Erase progress on this device: press, groves, quests, achievements, places in books, saved moots. */
  startOver: () => void;
  markGrove: (genre: string) => void;
  /** :param pinnedDist: distance from the pinned tree, m; Infinity when none is pinned. */
  setNearby: (slug: string | null, dist: number, speed: number, pinnedDist?: number) => void;
  pinTree: (slug: string | null) => void;
  /** Close the book card, pinned or nearby; god's eye and a fly-to start from a clear view. */
  clearCards: () => void;
  dismissNearby: () => void;
  dismissQuestHint: (id: string) => void;
  setPose: (x: number, z: number, yaw: number, speed: number) => void;
  setToast: (msg: string | null) => void;
  toggleLibrary: () => void;
  /** :param at: where About opens; ignored when closing. */
  toggleHelp: (at?: "top" | "keys") => void;
  setLastRead: (slug: string | null) => void;
  selectGrove: (genre: string | null) => void;
  toggleAtlas: () => void;
  /** Opens the atlas at the exhibits, or closes it when they are up. */
  toggleExhibits: () => void;
  setAtlasOpen: (v: boolean) => void;
  toggleCatalog: () => void;
  setCatalogOpen: (v: boolean) => void;
  openCatalog: (genre: string | null) => void;
  openPlaque: (plaque: PlaqueText | null) => void;
  openReader: (slug: string | null) => void;
  /** Mirror the book being read aloud, and remember where it is. */
  setBookReading: (reading: BookReading | null) => void;
  openMoots: (open: boolean) => void;
  playMoot: (id: string | null) => void;
  /** Open the moot player on a new live moot. */
  holdMoot: (request: LiveRequest) => void;
  setMootSpeaker: (speaker: { slug: string; color: string } | null) => void;
  setTravelMode: (m: TravelMode) => void;
  setTourStop: (genre: string | null) => void;
  setTourNote: (note: string | null) => void;
  toggleCircuit: () => void;
  requestJump: (pose: JumpPose, toast?: string) => void;
  clearJump: () => void;
  /** The ground camera last in use: where a dive from god's eye lands. */
  groundCamera: GroundCamera;
  /** A dive from god's eye down to the cart, under way (Player.tsx animates it). */
  flight: { to: GroundCamera; reopen: string | null } | null;
  /** Jump the cart to a pose and dive the god's-eye camera down to it. */
  /** :param reopen: The tree whose card closes for the flight and opens again on landing. */
  flyTo: (pose: JumpPose, toast?: string, reopen?: string) => void;
  endFlight: () => void;
};

const initial = loadSave();
/** Numbers each live moot, so the player starts fresh for every one. */
let liveMoots = 0;

/**
 * Each visit opens on the real season for the date and place, or the holidays' winter, with the clock
 * on Live; settings or the bar can change either until the page is reloaded.
 */
const autoSeason = (place: Place | null) => (LIGHTS || lightsUp(new Date()) ? "winter" : seasonFor(new Date(), place ?? timeZonePlace(new Date())));
/** A season was picked this visit, so the place arriving later does not change it. */
let seasonPicked = false;

/** What the sky shows: the moment the mode picks, the sun and moon there, and what the HUD says of them. */
/** What the drone show changed, to put back after it; `time` is null when it was already dark. */
let beforeDrones: { time: Pick<GameStore, "timeMode" | "timeFrom"> | null; cleanView: boolean } & Pick<Preferences, "fog" | "weather"> | null = null;

function readSky(mode: TimeMode, place: Place | null, from: GameStore["timeFrom"] = null, now = new Date()) {
  const where = place ?? timeZonePlace(now);
  const at = mode === "live" ? now : from ? new Date(from.at + now.valueOf() - from.since) : effectiveTime(mode, now, where);
  const sky = skyState(at, skyPlace(mode, at, where));
  return {
    sky,
    timeOfDay: (sky.daylight < 0.3 ? "night" : "day") as TimeOfDay,
    sunEvent: mode === "live" ? nextSunEvent(now, where) : null,
    moonName: moonPhaseName(sky.moonPhase),
  };
}

/**
 * The broadleaf density the forest shows (seasons.ts leafDensity) for the sky's moment and the
 * place. A number, so a component that selects it redraws only when it changes, about once a day.
 */
export const selectLeafDensity = (s: Pick<GameStore, "season" | "sky" | "place">) =>
  leafDensity(s.season, new Date(s.sky.time), s.place ?? timeZonePlace(new Date(s.sky.time)));

/** The share of the fallen leaves still on the ground (seasons.ts leavesLying), for the same day and place. */
export const selectLeavesLying = (s: Pick<GameStore, "season" | "sky" | "place">) =>
  leavesLying(s.season, new Date(s.sky.time), s.place ?? timeZonePlace(new Date(s.sky.time)));

/** Distance from a trunk, m, within which a book can be read into the press. */
export const READ_RANGE = 6.8;
/** A nearby book's card pops up only below this cart speed, m/s. */
const CARD_SPEED = 1.5;

export const useGame = create<GameStore>((set, get) => ({
  playing: false,
  preferences: initial.preferences,
  setPreferences: (patch) => {
    const preferences = readPreferences({ ...get().preferences, ...patch });
    const intoGodEye = preferences.camera === "god" && get().preferences.camera !== "god";
    // God's eye and the Wheel's view are not the cart's: the cart's last view is kept to come back to.
    set(preferences.camera === "god" || preferences.camera === "wheel" ? { preferences } : { preferences, groundCamera: preferences.camera });
    if (intoGodEye) get().clearCards();
    persist(get());
  },
  resetSettings: () => {
    clearTourHeard();
    seasonPicked = false;
    // Progress (press, groves, quests, achievements, where each book was left, bookmarks) is Start over's, not this.
    const { readingAt, bookmarks } = get().preferences;
    const preferences = readPreferences({ readingAt, bookmarks });
    set({
      preferences, groundCamera: "follow", season: autoSeason(get().place), timeMode: "live", timeFrom: null,
      // A dismissed quest hint shows again; clean view and the timeline go off.
      questHintHidden: null, cleanView: false, cleanBeforeTimeline: false, timelineYear: null, timelinePlaying: false,
    });
    set(readSky("live", get().place));
    persist(get());
    // The app keeps the worker address; a reset clears that too.
    host.post({ kind: "resetSettings" });
  },
  paused: false,
  season: autoSeason(initial.place),
  timeMode: "live",
  timeFrom: null,
  place: initial.place,
  ...readSky("live", initial.place),
  query: "",
  searchPick: null,
  library: initial.library,
  grovesVisited: initial.grovesVisited,
  plaques: initial.plaques,
  quests: initial.quests,
  fireworksOffer: false,
  soundsOffer: false,
  soundsForShow: false,
  askedShow: null,
  drones: false,
  startDrones: () => {
    const s = get();
    if (s.drones) return;
    const { timeMode, timeFrom, cleanView, preferences: { fog, weather } } = s;
    const night = s.sky.daylight >= 0.2;
    beforeDrones = { time: night ? { timeMode, timeFrom } : null, fog, weather, cleanView };
    // Not saved: a page closed in the middle of it opens next time as it was.
    set({
      drones: true, cleanView: true, soundsOffer: s.preferences.sounds === 0 || s.preferences.silent,
      preferences: { ...s.preferences, fog: "clear", weather: false },
    });
    if (night) s.setTimeMode("night");
    s.setToast("Drive to leave the show");
  },
  endDrones: () => {
    const s = get(), was = beforeDrones;
    if (!s.drones || !was) return;
    beforeDrones = null;
    // What the rider changed during it stays.
    const { fog, weather } = s.preferences;
    set({
      drones: false, cleanView: was.cleanView, soundsOffer: false, soundsForShow: false,
      preferences: { ...s.preferences, fog: fog === "clear" ? was.fog : fog, weather: weather || was.weather },
    });
    if (was.time && s.timeMode === "night") set({ ...was.time, ...readSky(was.time.timeMode, s.place, was.time.timeFrom) });
  },
  fireworks: 0,
  launchFireworks: () => set({ fireworks: get().fireworks + 1 }),
  markQuests: (ids) => {
    const fresh = ids.filter((id) => !get().quests.includes(id));
    if (!fresh.length) return;
    set({ quests: [...get().quests, ...fresh] });
    persist(get());
  },
  ring: initial.ring,
  nightBooks: initial.nightBooks,
  moots: initial.moots,
  deliveries: initial.deliveries,
  catchDelivery: (slug) => {
    const book = bookBySlug(slug);
    if (!book) return;
    const deliveries = get().deliveries.includes(slug) ? get().deliveries : [...get().deliveries, slug];
    set({ deliveries, toast: `Delivered · ${book.title}. Press it at its tree.` });
    get().pinTree(slug);
    persist(get());
  },
  groveVisits: initial.groveVisits,
  reads: initial.reads,
  nearbySlug: null,
  nearbyDist: 99,
  nearbyDismissed: null,
  cardSlug: null,
  pinnedSlug: null,
  questHintHidden: null,
  speed: 0,
  x: 0,
  z: 0,
  yaw: 0,
  toast: null,
  stats: null,
  setStats: (stats) => set({ stats }),
  libraryOpen: false,
  helpOpen: false,
  helpAt: "top",
  lastReadSlug: null,
  selectedGrove: null,
  atlasOpen: false,
  atlasTab: "groves",
  catalogOpen: false,
  catalogGenre: null,
  plaque: null,
  readingSlug: null,
  bookReading: null,
  mootsOpen: false,
  mootId: null,
  liveMoot: null,
  mootSpeaker: null,
  cleanView: false,
  timelineYear: null,
  timelinePlaying: false,
  cleanBeforeTimeline: false,
  setTimeline: (timelineYear, timelinePlaying = false) => set((s) => ({
    timelineYear,
    timelinePlaying,
    ...(s.timelineYear === null && timelineYear !== null ? { cleanBeforeTimeline: s.cleanView, cleanView: true } : {}),
    ...(s.timelineYear !== null && timelineYear === null ? { cleanView: s.cleanBeforeTimeline } : {}),
  })),
  hostWorker: "",
  setHostWorker: (url) => set({ hostWorker: url }),
  portrait: null,
  setPortrait: (portrait) => set({ portrait }),
  setTimeMode: (timeMode, pinned = false) => {
    const now = new Date();
    const where = get().place ?? timeZonePlace(now);
    const timeFrom = timeMode === "live" || pinned ? null : { at: effectiveTime(timeMode, now, where).valueOf(), since: now.valueOf() };
    set({ timeMode, timeFrom, ...readSky(timeMode, get().place, timeFrom, now) });
  },
  toggleCleanView: () => set({ cleanView: !get().cleanView }),
  travelMode: "free",
  tourStop: null,
  tourNote: null,
  jump: null,
  play: () => set({ playing: true, paused: false }),
  exit: () => {
    get().endDrones();
    resetInput();
    stopBook();
    set({
      playing: false, paused: false, travelMode: "free", tourStop: null, tourNote: null,
      libraryOpen: false, atlasOpen: false, catalogOpen: false, helpOpen: false, plaque: null, readingSlug: null,
      mootsOpen: false, mootId: null, liveMoot: null, mootSpeaker: null,
      jump: null, flight: null, query: "", searchPick: null, pinnedSlug: null, cardSlug: null, nearbySlug: null,
      selectedGrove: null, toast: null, cleanView: false, timelineYear: null, timelinePlaying: false,
    });
  },
  pause: (v) => {
    resetInput();
    set({ paused: v ?? !get().paused });
  },
  setSeason: (season) => {
    seasonPicked = true;
    set({ season });
  },
  toggleTimeOfDay: () => get().setTimeMode(TIME_CYCLE[get().timeMode]),
  tickSky: () => set(readSky(get().timeMode, get().place, get().timeFrom)),
  setPlace: (place) => {
    // A place in the other hemisphere turns the season half a year, unless one was picked.
    set({ place, ...(seasonPicked ? {} : { season: autoSeason(place) }), ...readSky(get().timeMode, place, get().timeFrom) });
    persist(get());
  },
  setQuery: (query) => set({ query, searchPick: null }),
  pickSearch: (searchPick) => set({ searchPick }),
  collect: (slug, title) => {
    const lib = get().library;
    if (lib.includes(slug)) {
      set({ lastReadSlug: slug, toast: `Already in your press · ${title}` });
      return;
    }
    const library = [...lib, slug];
    set({ library, nightBooks: atNight(get(), slug), lastReadSlug: slug, toast: `Pressed · ${title}` });
    persist(get());
    host.post({ kind: "pressed", slug });
  },
  emptyPress: () => {
    set({ library: [], lastReadSlug: null });
    persist(get());
  },
  startOver: () => {
    // Everything earned on this device; the settings are Reset settings' and stay as they are.
    set({
      library: [], lastReadSlug: null, grovesVisited: [], plaques: [], quests: [], ring: readRing(null),
      nightBooks: [], moots: [], deliveries: [], groveVisits: {}, reads: {}, preferences: { ...get().preferences, readingAt: {}, bookmarks: {} },
      questHintHidden: null, award: null, travelMode: "free", selectedGrove: null,
    });
    persist(get());
    clearYourMoots();
    clearLandingSeen();
  },
  markPlaque: (id) => {
    if (get().plaques.includes(id)) return;
    const plaques = [...get().plaques, id];
    set({ plaques });
    persist({ ...get(), plaques });
  },
  startRide: () => {
    const ring = startRide(get().ring);
    if (ring === get().ring) return;
    set({ ring });
    persist({ ...get(), ring });
  },
  markRingStop: (genre) => {
    // Every stop is a visit to the grove, even one already seen this lap.
    const ring = ringStop(get().ring, genre);
    set({ ring, groveVisits: bump(get().groveVisits, genre) });
    persist(get());
  },
  finishRing: (groves) => {
    const { ring, counted } = finishLap(get().ring, groves, get().season);
    if (!counted) return false;
    set({ ring });
    persist({ ...get(), ring });
    return true;
  },
  award: null,
  setAward: (award) => set({ award }),
  markGrove: (genre) => {
    const grovesVisited = get().grovesVisited;
    const next = grovesVisited.includes(genre) ? grovesVisited : [...grovesVisited, genre];
    set({ grovesVisited: next, groveVisits: bump(get().groveVisits, genre) });
    persist(get());
  },
  setNearby: (nearbySlug, nearbyDist, speed, pinnedDist = Infinity) => {
    // Roads pass within 3 m of trunks, so distance alone would pop a card at
    // every tree on the way. Pop one only when the cart slows within reading range,
    // and drop it as soon as the cart leaves that range or another tree is nearer.
    const inRange = nearbySlug !== null && nearbyDist < READ_RANGE;
    const s = get();
    const changed = nearbySlug !== s.nearbySlug;
    const cardSlug = !inRange ? null
      : !changed && s.cardSlug ? s.cardSlug
      : Math.abs(speed) < CARD_SPEED ? nearbySlug : null;
    // A pin yields when the cart pulls up at a different tree, away from the
    // pinned one. Only on that arrival: a tree clicked while parked at another
    // stays pinned, and a jump that lands nearer a neighbor keeps its tree.
    const unpin = s.pinnedSlug !== null && cardSlug !== null && cardSlug !== s.cardSlug
      && cardSlug !== s.pinnedSlug && pinnedDist >= READ_RANGE;
    const pin = unpin ? { pinnedSlug: null } : {};
    if (changed) set({ nearbySlug, nearbyDist, nearbyDismissed: null, cardSlug, ...pin });
    else set(cardSlug === s.cardSlug ? { nearbyDist } : { nearbyDist, cardSlug, ...pin });
  },
  pinTree: (pinnedSlug) => {
    // Going to a tree the timeline has not reached yet ends the timeline, so the tree is there.
    const book = pinnedSlug ? bookBySlug(pinnedSlug) : undefined;
    set({ pinnedSlug, ...(book && !bookShown(book, get().timelineYear) ? { timelineYear: null, timelinePlaying: false, cleanView: get().cleanBeforeTimeline } : {}) });
  },
  clearCards: () => set({ pinnedSlug: null, cardSlug: null, nearbyDismissed: get().nearbySlug }),
  dismissNearby: () => {
    const { nearbySlug, pinnedSlug } = get();
    if (pinnedSlug) set({ pinnedSlug: null });
    else if (nearbySlug) set({ nearbyDismissed: nearbySlug });
  },
  dismissQuestHint: (id) => set({ questHintHidden: id }),
  setPose: (x, z, yaw, speed) => set({ x, z, yaw, speed }),
  setToast: (toast) => set({ toast }),
  toggleLibrary: () => set({ libraryOpen: !get().libraryOpen, atlasOpen: false, catalogOpen: false }),
  toggleHelp: (at = "top") => set(get().helpOpen ? { helpOpen: false } : { helpOpen: true, helpAt: at }),
  setLastRead: (lastReadSlug) => set({ lastReadSlug }),
  selectGrove: (selectedGrove) => set({ selectedGrove }),
  toggleAtlas: () => set({ atlasOpen: !(get().atlasOpen && get().atlasTab === "groves"), atlasTab: "groves", libraryOpen: false, catalogOpen: false }),
  toggleExhibits: () => set({ atlasOpen: !(get().atlasOpen && get().atlasTab === "exhibits"), atlasTab: "exhibits", libraryOpen: false, catalogOpen: false }),
  setAtlasOpen: (atlasOpen) => set({ atlasOpen }),
  toggleCatalog: () => set({ catalogOpen: !get().catalogOpen, catalogGenre: null, atlasOpen: false, libraryOpen: false }),
  openCatalog: (catalogGenre) => set({ catalogOpen: true, catalogGenre, atlasOpen: false, libraryOpen: false }),
  setCatalogOpen: (catalogOpen) => set({ catalogOpen }),
  openPlaque: (plaque) => set(plaque ? { plaque, catalogOpen: false, atlasOpen: false, libraryOpen: false } : { plaque: null }),
  openReader: (readingSlug) => {
    if (!readingSlug) {
      set({ readingSlug: null });
      return;
    }
    const reads = readingSlug === get().readingSlug ? get().reads : bump(get().reads, readingSlug);
    set({ readingSlug, reads, nightBooks: atNight(get(), readingSlug), catalogOpen: false, atlasOpen: false, libraryOpen: false });
    persist(get());
  },
  setBookReading: (bookReading) => {
    set({ bookReading });
    if (bookReading?.state === "playing") {
      const at = get().preferences.readingAt;
      get().setPreferences({ readingAt: { ...at, [bookReading.slug]: [bookReading.chapter, bookReading.block] } });
    }
  },
  openMoots: (mootsOpen) => set(mootsOpen ? { mootsOpen, catalogOpen: false, atlasOpen: false, libraryOpen: false } : { mootsOpen }),
  // A moot cuts off a book being read aloud; the book goes on once the moot closes.
  playMoot: (mootId) => {
    if (mootId) interruptReading();
    else if (get().mootId) window.setTimeout(resumeInterrupted, BOOK_RESUME_MS);
    set(mootId ? { mootId, liveMoot: null, mootsOpen: false, moots: watched(get().moots, mootId) } : { mootId: null, liveMoot: null, mootSpeaker: null });
    if (mootId) persist(get());
  },
  holdMoot: (liveMoot) => {
    interruptReading();
    // A live moot is new each time, so it counts once under its own id; `live-<n>` restarts every visit.
    set({ liveMoot, mootId: `live-${++liveMoots}`, mootsOpen: false, moots: watched(get().moots, `live:${Date.now()}`) });
    persist(get());
  },
  setMootSpeaker: (mootSpeaker) => set({ mootSpeaker }),
  // Leaving the ring drops the grove it was pointing at, so the lantern trail goes with it.
  setTravelMode: (travelMode) =>
    set(travelMode === "free" && get().travelMode === "circuit" ? { travelMode, selectedGrove: null } : { travelMode }),
  setTourStop: (tourStop) => { if (get().tourStop !== tourStop) set({ tourStop }); },
  setTourNote: (tourNote) => { if (get().tourNote !== tourNote) set({ tourNote }); },
  toggleCircuit: () => {
    const next = get().travelMode === "circuit" ? "free" : "circuit";
    const toast = next === "circuit" ? "Riding the ring · steer to hop off" : "Free drive";
    if (next === "circuit" && get().preferences.camera === "god") {
      // Setting off from god's eye: dive to the cart where it stands, then ride.
      get().clearCards();
      get().requestJump({ x: sim.x, z: sim.z, yaw: sim.yaw }, toast);
      set({ travelMode: "circuit", flight: { to: get().groundCamera, reopen: null } });
      return;
    }
    set({
      travelMode: next,
      ...(next === "free" ? { selectedGrove: null } : {}),
      toast,
    });
    // Setting off from the Wheel's view: ride in the cart's own view, not watching the table.
    if (next === "circuit" && get().preferences.camera === "wheel") get().setPreferences({ camera: get().groundCamera });
  },
  requestJump: (jump, toast) => {
    resetInput();
    get().endDrones();
    set({
      jump,
      travelMode: "free",
      atlasOpen: false,
      libraryOpen: false,
      catalogOpen: false,
      toast: toast ?? null,
    });
    // The Wheel's view and god's eye watch the table and the map, not the cart: a jump away (Home, a tree)
    // takes the cart's view back. From god's eye the camera dives down to it, as a flight to a tree does.
    const camera = get().preferences.camera;
    if (camera === "wheel") get().setPreferences({ camera: get().groundCamera });
    else if (camera === "god" && !get().flight) set({ flight: { to: get().groundCamera, reopen: null } });
  },
  clearJump: () => set({ jump: null }),
  groundCamera: initial.preferences.camera === "god" || initial.preferences.camera === "wheel" ? "follow" : initial.preferences.camera,
  flight: null,
  flyTo: (pose, toast, reopen) => {
    // The cards close so the flight can be watched; `reopen`'s card comes back on landing.
    // It lands behind the cart, where the pressed books show over the tailboard.
    get().clearCards();
    get().requestJump(pose, toast);
    set({ flight: { to: "follow", reopen: reopen ?? null } });
  },
  endFlight: () => {
    const flight = get().flight;
    if (!flight) return;
    set({ flight: null });
    get().setPreferences({ camera: flight.to });
    if (flight.reopen) get().pinTree(flight.reopen);
  },
}));

/**
 * The book R opens in the reader: the tree whose card is showing, else the
 * nearest tree within reading range; none during a dive from god's eye.
 */
export function readerTarget(s: Pick<GameStore, "flight" | "pinnedSlug" | "cardSlug" | "nearbyDismissed" | "nearbySlug" | "nearbyDist" | "preferences">): string | null {
  if (s.flight) return null;
  if (s.pinnedSlug) return s.pinnedSlug;
  if (!s.preferences.silent && s.cardSlug && s.cardSlug !== s.nearbyDismissed) return s.cardSlug;
  return s.nearbySlug && s.nearbyDist < READ_RANGE ? s.nearbySlug : null;
}

/** The tree whose card is up, as HUD.tsx decides it: a pinned tree, or the one the cart slowed beside. */
function shownCard(s: GameStore): string | null {
  return s.pinnedSlug ?? (s.preferences.silent ? null : s.cardSlug);
}

// Tell an app host (host.ts) each time a tree's card comes up. Nothing on the web.
useGame.subscribe((now, before) => {
  const slug = shownCard(now);
  if (slug && slug !== shownCard(before)) host.post({ kind: "tree", slug });
});
