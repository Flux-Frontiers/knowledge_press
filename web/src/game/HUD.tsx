import { Bell, BellOff, BookOpen, Leaf, Camera, Check, ChevronLeft, ChevronRight, Clapperboard, Clock, Compass, Ellipsis, Eye, EyeOff, History, House, Info, Library, LogOut, Map as MapIcon, MapPin, MessagesSquare, Moon, MoonStar, Pause, Play, Settings2, Search, Sun, SunMedium, Sunrise, Sunset, Square, X, Video } from "lucide-react";
import { useEffect, useMemo, useRef, useState } from "react";
import { DRONES, goToShot, OWNED_SHOT } from "./cinema";
import { COARSE_POINTER } from "./Environment";
import { useCorpusTree } from "./CorpusRedwood";
import { canCelebrate } from "./FireworksSky";
import { exhibitApproach, fireworksView, type Exhibit } from "./exhibits";
import { bookMatchesQuery, groveApproach, searchTrees, treeApproach, type Forest, type Grove, type TreeSite } from "./forest";
import { GenreGlyph } from "./GenreGlyph";
import { SPECIES, speciesFor } from "./species";
import { freshlyDone, QUESTS, questProgress } from "./quests";
import { AchievementsList, AwardCard, useAwards } from "./AwardCard";
import { saveScreenshot } from "./screenshot";
import { SEASON_ORDER, SEASONS } from "./seasons";
import { sim, wrapAngle, yawToward } from "./sim";
import { ReaderPanel } from "./Reader";
import { stopBook, toggleBook } from "./bookReading";
import { LiveMootPlayer, MootList, MootPlayer } from "./MootOverlay";
import { READ_RANGE, useGame, type PlaqueText } from "./store";
import { WayfarerMap } from "./WayfarerMap";
import { activeEvent } from "./events";
import { useWheelPlaque } from "./WayfarersWheel";
import { host } from "./host";
import { CAMERA_NAME, nextCamera } from "./preferences";
import type { TimeMode } from "./sky";
import { TimelineBar, useTimelinePlayback } from "./TimelineBar";
import { bookShown, timelineStops, yearLabel } from "./timeline";

const TIME_NAME = { dawn: "Dawn", day: "Day", noon: "Noon", dusk: "Dusk", twilight: "Twilight", night: "Night" } as const;

export function HUD({ forest }: { forest: Forest }) {
  const season = useGame((s) => s.season);
  const timeMode = useGame((s) => s.timeMode);
  // The sky ticks every few seconds; subscribing re-renders the clock with it.
  const skyTime = useGame((s) => s.sky.time);
  const running = useGame((s) => s.timeFrom !== null);
  const clock = (d: Date) => d.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
  // A preset runs on from its moment, so it shows the forest's clock, not the device's.
  const timeLabel = timeMode === "live" ? clock(new Date()) : running ? clock(new Date(skyTime)) : TIME_NAME[timeMode];
  const toggleTimeOfDay = useGame((s) => s.toggleTimeOfDay);
  const setSeason = useGame((s) => s.setSeason);
  const query = useGame((s) => s.query);
  const setQuery = useGame((s) => s.setQuery);
  const searchPick = useGame((s) => s.searchPick);
  const cardSlug = useGame((s) => s.cardSlug);
  const pinnedSlug = useGame((s) => s.pinnedSlug);
  const collect = useGame((s) => s.collect);
  const nearbyDismissed = useGame((s) => s.nearbyDismissed);
  const dismissNearby = useGame((s) => s.dismissNearby);
  const questHintHidden = useGame((s) => s.questHintHidden);
  const dismissQuestHint = useGame((s) => s.dismissQuestHint);
  const library = useGame((s) => s.library);
  const grovesVisited = useGame((s) => s.grovesVisited);
  const speed = useGame((s) => s.speed);
  const x = useGame((s) => s.x);
  const z = useGame((s) => s.z);
  const yaw = useGame((s) => s.yaw);
  const toast = useGame((s) => s.toast);
  const stats = useGame((s) => s.stats);
  const libraryOpen = useGame((s) => s.libraryOpen);
  const pause = useGame((s) => s.pause);
  const atlasOpen = useGame((s) => s.atlasOpen);
  const selectedGrove = useGame((s) => s.selectedGrove);
  const travelMode = useGame((s) => s.travelMode);
  const toggleCircuit = useGame((s) => s.toggleCircuit);
  const catalogOpen = useGame((s) => s.catalogOpen);
  const toggleCatalog = useGame((s) => s.toggleCatalog);
  const openCatalog = useGame((s) => s.openCatalog);
  const browsing = atlasOpen || catalogOpen || libraryOpen;
  const closeBrowse = () => useGame.setState({ atlasOpen: false, catalogOpen: false, libraryOpen: false });
  const [menuOpen, setMenuOpen] = useState(false);
  const plaque = useGame((s) => s.plaque);
  const readingSlug = useGame((s) => s.readingSlug);
  const openReader = useGame((s) => s.openReader);
  const reading = readingSlug ? forest.trees.find((t) => t.book.slug === readingSlug) : undefined;
  const bookReading = useGame((s) => s.bookReading);
  const mootsOpen = useGame((s) => s.mootsOpen);
  const mootId = useGame((s) => s.mootId);
  const liveMoot = useGame((s) => s.liveMoot);
  const clean = useGame((s) => s.cleanView);
  const toggleCleanView = useGame((s) => s.toggleCleanView);
  const silent = useGame((s) => s.preferences.silent);
  const minimap = useGame((s) => s.preferences.minimap);
  const camera = useGame((s) => s.preferences.camera);
  const stepCamera = () => setPreferences({ camera: nextCamera(camera) });
  const godEye = useGame((s) => s.preferences.camera === "god" && !s.flight);
  /** In god's eye or diving out of it: the minimap waits for the landing. */
  const overhead = useGame((s) => s.preferences.camera === "god" || Boolean(s.flight));
  // No cards during a flight, so the dive can be watched; the tree's card opens on landing.
  const flying = useGame((s) => s.flight !== null);
  const tourStop = useGame((s) => s.tourStop);
  const touring = tourStop ? forest.groves.find((g) => g.genre === tourStop) : undefined;
  const tourNote = useGame((s) => s.tourNote);
  const setPreferences = useGame((s) => s.setPreferences);
  const timelineYear = useGame((s) => s.timelineYear);
  const redwood = useCorpusTree(forest);
  useTimelinePlayback(forest);
  useAwards(forest);
  const standing = timelineYear === null ? forest.trees.length : forest.trees.filter((t) => bookShown(t.book, timelineYear)).length;

  // Silent mode keeps every card from popping up on its own; a tree the player picked still shows.
  const shownSlug = pinnedSlug ?? (silent ? null : cardSlug);
  const nearby = shownSlug ? forest.trees.find((t) => t.book.slug === shownSlug) : undefined;
  const showBook = !flying && Boolean(nearby && bookShown(nearby.book, timelineYear) && (pinnedSlug || nearby.book.slug !== nearbyDismissed));
  const bookDist = nearby ? Math.hypot(nearby.x - x, nearby.z - z) : Infinity;
  const pressed = nearby ? library.includes(nearby.book.slug) : false;
  // The redwood's card shows on the hub plaza; once closed it stays closed until the cart leaves.
  const hubDist = Math.hypot(x, z);
  const [redwoodClosed, setRedwoodClosed] = useState(false);
  const leftHub = hubDist > 20;
  useEffect(() => { if (leftHub) setRedwoodClosed(false); }, [leftHub]);
  // God's eye opens on a clear view; the redwood's card waits until the cart leaves the hub.
  useEffect(() => { if (godEye) setRedwoodClosed(true); }, [godEye]);
  const atRedwood = !flying && !silent && !pinnedSlug && hubDist < 16 && !redwoodClosed;
  // Beside the Wayfarer's Wheel, or looking down on it, its card shows in place of the redwood's;
  // closed, it stays closed until the cart moves off.
  const wheel = useWheelPlaque(forest);
  const wheelDist = Math.hypot(x - forest.wayfarer.x, z - forest.wayfarer.z);
  const [wheelClosed, setWheelClosed] = useState(false);
  const leftWheel = wheelDist > 6 && camera !== "wheel";
  useEffect(() => { if (leftWheel) setWheelClosed(false); }, [leftWheel]);
  const atWheel = !flying && !silent && !pinnedSlug && (wheelDist < 3.5 || camera === "wheel") && !wheelClosed;
  // A quest stays done once done (saved), so going back to autumn after Bare wood keeps 5 of 5.
  const quests = useGame((s) => s.quests);
  const markQuests = useGame((s) => s.markQuests);
  const setToast = useGame((s) => s.setToast);
  const progress = questProgress({ library, grovesVisited, season }, quests);
  const nextQuest = QUESTS.find((q) => !quests.includes(q.id) && !q.done({ library, grovesVisited, season }));
  // A quest just done gets a toast and fireworks. What a save already meets on arriving is marked without them.
  const questsArrived = useRef(false);
  useEffect(() => {
    const state = { library, grovesVisited, season };
    const fresh = freshlyDone(new Set(quests), state);
    const announce = questsArrived.current;
    questsArrived.current = true;
    if (!fresh.length) return;
    markQuests(fresh.map((q) => q.id));
    if (announce) {
      const { done, total } = questProgress(state, quests);
      setToast(`Quest done · ${fresh[fresh.length - 1].title} · ${done} of ${total}`);
      useGame.getState().launchFireworks();
    }
  }, [library, grovesVisited, season, quests, markQuests, setToast]);
  const selected = forest.groves.find((g) => g.genre === selectedGrove);

  // Sorted from where the cart was when the query changed; re-sorting every pose tick would reshuffle the list under the pointer.
  const results = useMemo(() => {
    const { x, z } = useGame.getState();
    // Only trees the timeline has reached answer.
    return searchTrees(forest, query, x, z).filter((t) => bookShown(t.book, timelineYear));
  }, [forest, query, timelineYear]);
  const matches = results.length;
  const picked = searchPick ? results.find((t) => t.book.slug === searchPick) : undefined;

  const bearing = selected
    ? wrapAngle(yawToward(x, z, selected.x, selected.z) - yaw)
    : 0;

  return (
    <div className="pointer-events-none absolute inset-0 z-10 text-fg">
      <header className="pointer-events-none flex items-start justify-between gap-3 p-3 sm:p-4">
        {clean ? null : (
          <div className="rounded-lg border border-border bg-surface/90 px-3 py-2">
            {/* On a phone the subtitle takes its own line, so the card stays narrow enough for the buttons. */}
            <p className="font-display text-lg leading-none">
              Knowledge Press<span className="hidden sm:inline"> - </span>
              <em className="mt-0.5 block whitespace-nowrap sm:mt-0 sm:inline">The Forest</em>
            </p>
            <p className="mt-1 text-xs text-muted">
              {standing === forest.trees.length ? forest.trees.length : `${standing} of ${forest.trees.length}`} trees · {SEASONS[season].label}
              {" · "}
              {timeLabel}
              {travelMode === "circuit" ? " · ring" : ""}
              {progress.done === progress.total ? " · quests complete"
                : progress.done ? ` · ${progress.done}/${progress.total} quests` : ""}
            </p>
            {stats ? (
              <p className="mt-1 font-mono text-[11px] text-faint tabular-nums">
                {(stats.tris / 1e6).toFixed(2)}M tris · {stats.calls} calls · {(forest.leaves.count / 1000).toFixed(0)}k leaves · {stats.fps.toFixed(0)} fps
              </p>
            ) : null}
          </div>
        )}
        <div className="ml-auto flex flex-col items-end gap-2">
          {/* Phones keep Home, Browse and the menu in the bar. From sm up the bar adds clean view, screenshot and
              the camera; the clock, silent mode, moots, settings, About and exit stay in the menu at every size. */}
          <div className="pointer-events-auto relative flex flex-wrap items-center justify-end gap-2">
            <button
              type="button"
              onClick={() => { toggleCleanView(); (document.activeElement as HTMLElement | null)?.blur(); }}
              className={"size-11 place-items-center rounded-md border border-border bg-surface " + (clean ? "grid" : "hidden sm:grid")}
              aria-label={clean ? "Show the buttons again" : "Clean view: hide the buttons and the map"}
              title={clean ? "Show the buttons" : "Clean view"}
            >
              {clean ? <Eye className="size-4" strokeWidth={1.75} /> : <EyeOff className="size-4" strokeWidth={1.75} />}
            </button>
            <button
              type="button"
              onClick={() => { saveScreenshot(COARSE_POINTER); (document.activeElement as HTMLElement | null)?.blur(); }}
              className={"size-11 place-items-center rounded-md border border-border bg-surface " + (clean ? "grid" : "hidden sm:grid")}
              aria-label="Save a screenshot of the forest" title="Screenshot"
            >
              <Camera className="size-4" strokeWidth={1.75} />
            </button>
            {clean ? null : (<>
              <button
                type="button"
                onClick={() => { stepCamera(); (document.activeElement as HTMLElement | null)?.blur(); }}
                className="hidden size-11 place-items-center rounded-md border border-border bg-surface sm:grid"
                aria-label={`Camera: ${CAMERA_NAME[camera]}. Tap for ${CAMERA_NAME[nextCamera(camera)]}`}
                title={`Camera · ${CAMERA_NAME[camera]} · C`}
              >
                <Video className="size-4" strokeWidth={1.75} />
              </button>
              <button
                type="button"
                onClick={() => { jumpHome(forest); (document.activeElement as HTMLElement | null)?.blur(); }}
                className="grid size-11 place-items-center rounded-md border border-border bg-surface"
                aria-label="Home: back to the corpus redwood" title="Home · H"
              >
                <House className="size-4" strokeWidth={1.75} />
              </button>
              <button
                type="button"
                onClick={() => (browsing ? closeBrowse() : openCatalog(null))}
                className={
                  "inline-flex min-h-11 items-center gap-2 rounded-md border px-3 text-sm " +
                  (browsing ? "border-primary bg-primary text-primary-fg" : "border-border bg-surface")
                }
                aria-label={`Browse the groves, every book and your press (${library.length} collected)`}
                title="Groves · G, Books · B, Press · L"
              >
                <Library className="size-4" strokeWidth={1.75} />
                <span className="hidden sm:inline">Browse</span>
                {library.length ? <span className="tabular-nums">{library.length}</span> : null}
              </button>
              <button
                type="button"
                onClick={() => setMenuOpen(!menuOpen)}
                className={
                  "grid size-11 place-items-center rounded-md border " +
                  (menuOpen ? "border-primary bg-primary text-primary-fg" : "border-border bg-surface")
                }
                aria-label="More: time of day, minimap, silent mode, moots, settings, shots, about, exit, and on a phone the other buttons too"
                aria-expanded={menuOpen}
              >
                <Ellipsis className="size-4" strokeWidth={1.75} />
              </button>
              {menuOpen ? (<>
                <div className="fixed inset-0 z-30" onClick={() => setMenuOpen(false)} aria-hidden />
                <ul className="absolute top-full right-0 z-40 mt-2 w-60 rounded-lg border border-border bg-surface py-1">
                  <MenuItem icon={<History className="size-4" strokeWidth={1.75} />} label={timelineYear === null ? "Timeline · grow the forest by date" : "Timeline · off"}
                    onClick={() => {
                      setMenuOpen(false);
                      useGame.getState().setTimeline(timelineYear === null ? timelineStops(forest.trees.map((t) => t.book))[0]?.year ?? null : null, timelineYear === null);
                    }} />
                  <MenuItem icon={<TimeIcon mode={timeMode} />} label={`Time of day · ${timeMode === "live" ? "live" : `from ${TIME_NAME[timeMode].toLowerCase()}`}`} onClick={toggleTimeOfDay} />
                  <MenuItem icon={<Leaf className="size-4" strokeWidth={1.75} />} label={`Season · ${SEASONS[season].label.toLowerCase()}`}
                    onClick={() => setSeason(SEASON_ORDER[(SEASON_ORDER.indexOf(season) + 1) % SEASON_ORDER.length]!)} />
                  <MenuItem icon={<MapIcon className="size-4" strokeWidth={1.75} />} label={`Minimap · ${minimap ? "on" : "off"}`}
                    onClick={() => setPreferences({ minimap: !minimap })} />
                  <MenuItem phoneOnly icon={<Video className="size-4" strokeWidth={1.75} />} label={`Camera · ${CAMERA_NAME[camera]}`} onClick={stepCamera} />
                  <MenuItem icon={silent ? <BellOff className="size-4" strokeWidth={1.75} /> : <Bell className="size-4" strokeWidth={1.75} />}
                    label={silent ? "Silent · no pop-up cards" : "Pop-up cards on"} onClick={() => setPreferences({ silent: !silent })} />
                  <MenuItem phoneOnly icon={<Camera className="size-4" strokeWidth={1.75} />} label="Screenshot"
                    onClick={() => { setMenuOpen(false); saveScreenshot(COARSE_POINTER); }} />
                  <MenuItem phoneOnly icon={<EyeOff className="size-4" strokeWidth={1.75} />} label="Clean view"
                    onClick={() => { setMenuOpen(false); toggleCleanView(); }} />
                  <MenuItem icon={<MessagesSquare className="size-4" strokeWidth={1.75} />} label="Moots"
                    onClick={() => { setMenuOpen(false); useGame.getState().openMoots(true); }} />
                  <MenuItem icon={<Settings2 className="size-4" strokeWidth={1.75} />} label="Controls and settings"
                    onClick={() => { setMenuOpen(false); pause(true); }} />
                  <MenuItem icon={<Info className="size-4" strokeWidth={1.75} />} label="About and tonight's sky"
                    onClick={() => { setMenuOpen(false); useGame.getState().toggleHelp(); }} />
                  {OWNED_SHOT ? (
                    <MenuItem icon={<Clapperboard className="size-4" strokeWidth={1.75} />} label="End the shot · back to the forest"
                      onClick={() => goToShot(null, timeMode)} />
                  ) : (<>
                    <MenuItem icon={<Clapperboard className="size-4" strokeWidth={1.75} />} label="Fly-in to the redwood"
                      onClick={() => goToShot("flyin", timeMode)} />
                    {/* Only while the visitor's event is on (events.ts), or `?event=visitor`. */}
                    {activeEvent(new Date(), window.location.search) === "visitor" ? (
                      <MenuItem icon={<Clapperboard className="size-4" strokeWidth={1.75} />} label="Ride the visitor's craft"
                        onClick={() => goToShot("ufocam", timeMode)} />
                    ) : null}
                  </>)}
                  <MenuItem icon={<LogOut className="size-4" strokeWidth={1.75} />} label="Exit to the start screen"
                    onClick={() => { setMenuOpen(false); useGame.getState().exit(); }} />
                </ul>
              </>) : null}
            </>)}
          </div>

          {/* Under the buttons, not at a fixed offset, so a wrapped button row can never cover it.
              Not in god's eye, which is already the map, nor during the dive out of it. */}
          {clean || overhead || !minimap ? null : <div className="pointer-events-auto w-28 sm:w-40">
            <Minimap forest={forest} x={x} z={z} yaw={yaw} pins={query.trim() ? results : []} picked={searchPick} />
            {selected ? (
              // On the minimap's own dark plate: bare, the blue-grey text vanished against the day sky.
              <p className="mt-1 flex items-center gap-1.5 rounded-md border border-border bg-bg/80 px-1.5 py-0.5 text-xs text-fg">
                <span
                  className="inline-block size-2 rounded-full"
                  style={{ background: selected.color }}
                />
                <span className="truncate">{selected.label}</span>
                <span
                  className="ml-auto inline-block size-0 border-x-4 border-b-[7px] border-x-transparent border-b-fg"
                  style={{ transform: `rotate(${bearing}rad)` }}
                  aria-hidden
                />
              </p>
            ) : (
              <p className="mt-1 rounded-md border border-border bg-bg/80 px-1.5 py-0.5 text-xs text-muted">Tap a grove to go there</p>
            )}
          </div>}
        </div>
      </header>

      {/* Clean view keeps the timeline's bar: it is for watching the forest grow. */}
      {clean && timelineYear === null ? null : (<>
        {/* Bottom-centre above the key hints, results opening upward; touch layouts move it (styles.css). */}
        {/* The timeline's bar: on touch, level with the stick; in god's eye on a desktop, in the corner off the ring (styles.css). */}
        <div className={(timelineYear !== null ? "timeline-open " : "") + (godEye && timelineYear !== null ? "timeline-aside " : "") + "search-dock pointer-events-auto z-20 mx-auto flex w-[min(100%-1.5rem,28rem)] flex-col gap-1 sm:absolute sm:bottom-9 sm:left-1/2 sm:mx-0 sm:w-[22rem] sm:-translate-x-1/2 sm:flex-col-reverse"}>
          {/* The timeline takes the search's place while it is open. */}
          {timelineYear !== null ? <TimelineBar forest={forest} /> : (<>
          <label className="flex items-center gap-2 rounded-md border border-border bg-surface/90 px-3 py-2">
            <Search className="size-4 shrink-0 text-muted" strokeWidth={1.75} />
            <input
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter" && results[0]) jumpToTree(results[0]);
                if (e.key === "Escape") e.currentTarget.blur();
              }}
              placeholder="Query the forest — freedom, fire, stoic…"
              className="min-h-7 w-full bg-transparent text-sm text-fg outline-none placeholder:text-faint"
            />
            {query ? (
              <button type="button" onClick={() => setQuery("")} aria-label="Clear the query and the lantern trail"
                className="-my-2 -mr-2 grid size-9 shrink-0 place-items-center rounded-md text-muted">
                <X className="size-4" strokeWidth={1.75} />
              </button>
            ) : null}
          </label>
          {query.trim() ? (
            <p className="px-1 text-xs text-muted sm:rounded-sm sm:bg-surface/80 sm:py-0.5">
              {matches} tree{matches === 1 ? "" : "s"} answering
              {picked ? ` · lantern points to ${picked.book.title}` : selected ? "" : " · lantern points to the nearest"}
            </p>
          ) : null}
          {query.trim() && matches && !picked ? (
            <ul className="max-h-[40vh] overflow-auto rounded-md border border-border bg-surface/95 sm:max-h-72">
              {results.slice(0, 30).map((t) => (
                <li key={t.book.slug}>
                  <button type="button" onClick={() => jumpToTree(t)}
                    className="flex min-h-11 w-full items-center gap-3 px-3 py-1.5 text-left hover:bg-bg">
                    <span className="size-2.5 shrink-0 rounded-full" style={{ background: t.color }} />
                    <span className="min-w-0 flex-1">
                      <span className="block truncate text-sm leading-snug">{t.book.title}</span>
                      <span className="block truncate text-xs text-muted">{t.book.author} · {t.book.genreLabel}</span>
                    </span>
                    <span className="shrink-0 text-xs text-muted tabular-nums">{Math.round(Math.hypot(t.x - x, t.z - z))} m</span>
                    <span className="shrink-0 text-xs text-primary">Jump</span>
                  </button>
                </li>
              ))}
              {matches > 30 ? <li className="px-3 py-2 text-xs text-faint">{matches - 30} more; narrow the query</li> : null}
            </ul>
          ) : null}
          </>)}
        </div>
      </>)}

      {clean ? null : (<>
        <div className="book-dock pointer-events-auto absolute bottom-24 left-3 right-3 mx-auto max-w-lg sm:bottom-9 sm:left-4 sm:right-auto sm:max-w-[min(32rem,calc(50%-12rem))]">
          {/* A book read aloud after its reader closed: what it is, pause, stop, and back to the page. */}
          {bookReading && bookReading.slug !== readingSlug ? (
            <div className="mb-2 flex items-center gap-1 rounded-lg border border-border bg-surface/94 pl-3" aria-label="Reading aloud">
              <BookOpen className="size-4 shrink-0 text-primary" strokeWidth={1.75} />
              <button type="button" onClick={() => openReader(bookReading.slug)}
                className="min-h-11 min-w-0 flex-1 truncate px-1 text-left text-sm" aria-label={`Open ${bookReading.title}`}>
                <span className="text-fg">{bookReading.title}</span>
                {bookReading.chapterTitle ? <span className="text-muted"> · {bookReading.chapterTitle}</span> : null}
              </button>
              <button type="button" onClick={toggleBook} className="grid size-11 shrink-0 place-items-center rounded-md text-primary"
                aria-label={bookReading.state === "playing" ? "Pause reading" : "Go on reading"}>
                {bookReading.state === "playing"
                  ? <Pause className="size-5" strokeWidth={1.75} />
                  : <Play className="size-5" strokeWidth={1.75} />}
              </button>
              <button type="button" onClick={stopBook} className="grid size-11 shrink-0 place-items-center rounded-md text-muted"
                aria-label="Stop reading">
                <Square className="size-4" strokeWidth={1.75} />
              </button>
            </div>
          ) : null}
          {touring && !silent ? (
            <article className="rounded-lg border border-border bg-surface/94 p-3 sm:p-4" aria-live="polite">
              <p className="flex items-center gap-2 text-xs tracking-wide text-muted uppercase">
                <span className="inline-block size-2 rounded-full" style={{ background: touring.color }} />
                On the ring
              </p>
              <h2 className="font-display mt-0.5 text-xl leading-tight sm:text-2xl">{touring.label}</h2>
              {/* The heading already names the grove; the spoken text starts with it. */}
              <p className="mt-2 text-sm leading-relaxed text-fg/90">{touring.narration.replace(`${touring.label}: `, "").replace(/^./, (c) => c.toUpperCase())}</p>
            </article>
          ) : tourNote && !silent ? (
            <article className="rounded-lg border border-border bg-surface/94 p-3 sm:p-4" aria-live="polite">
              <p className="flex items-center gap-2 text-xs tracking-wide text-muted uppercase">On the ring</p>
              <p className="mt-1 text-sm leading-relaxed text-fg/90">{tourNote}</p>
            </article>
          ) : atWheel ? (
            <article className="relative rounded-lg border border-border bg-surface/94 p-3 pr-12 sm:p-4 sm:pr-14">
              <button
                type="button"
                onClick={() => setWheelClosed(true)}
                className="absolute top-1.5 right-1.5 grid size-11 place-items-center rounded-md text-muted"
                aria-label="Dismiss"
              >
                <X className="size-5" strokeWidth={1.75} />
              </button>
              <p className="text-xs tracking-wide text-muted uppercase">On the hub plaza</p>
              <h2 className="font-display mt-0.5 text-xl leading-tight sm:text-2xl">{wheel.plaque.title}</h2>
              <p className="text-sm text-muted tabular-nums">{wheel.plaque.byline}</p>
              <p className="card-extra mt-2 hidden text-sm leading-relaxed text-fg/90 sm:block">
                The ring in bronze: each grove's stud lights as the ring stops there, and rises with every visit and every book read.
              </p>
              <button type="button" onClick={() => useGame.getState().openPlaque(wheel.plaque)}
                className="mt-3 min-h-11 rounded-md bg-primary px-4 text-sm text-primary-fg">
                Read the plaque
              </button>
            </article>
          ) : atRedwood ? (
            <article className="relative rounded-lg border border-border bg-surface/94 p-3 pr-12 sm:p-4 sm:pr-14">
              <button
                type="button"
                onClick={() => setRedwoodClosed(true)}
                className="absolute top-1.5 right-1.5 grid size-11 place-items-center rounded-md text-muted"
                aria-label="Dismiss"
              >
                <X className="size-5" strokeWidth={1.75} />
              </button>
              <p className="text-xs tracking-wide text-muted uppercase">The hub</p>
              <h2 className="font-display mt-0.5 text-xl leading-tight sm:text-2xl">The Corpus Redwood</h2>
              <p className="text-sm text-muted tabular-nums">
                {redwood.limbs} books · {redwood.totalChunks.toLocaleString("en-US")} chunks · {Math.round(redwood.height)} m
              </p>
              <p className="card-extra mt-2 hidden text-sm leading-relaxed text-fg/90 sm:block">
                One limb per book, each reaching toward its own tree. Browse them all and jump to any one.
              </p>
              <button type="button" onClick={toggleCatalog}
                className="mt-3 min-h-11 rounded-md bg-primary px-4 text-sm text-primary-fg">
                Browse every book · B
              </button>
            </article>
          ) : showBook && nearby ? (
            <article className="relative rounded-lg border border-border bg-surface/94 p-3 pr-12 sm:p-4 sm:pr-14">
              <button
                type="button"
                onClick={dismissNearby}
                className="absolute top-1.5 right-1.5 grid size-11 place-items-center rounded-md text-muted"
                aria-label="Dismiss book"
              >
                <X className="size-5" strokeWidth={1.75} />
              </button>
              <p className="text-xs tracking-wide text-muted uppercase">{nearby.book.genreLabel}</p>
              <h2 className="font-display mt-0.5 text-xl leading-tight sm:text-2xl">{nearby.book.title}</h2>
              <p className="text-sm text-muted tabular-nums">
                {nearby.book.author}
                {nearby.book.year === undefined ? "" : ` · ${yearLabel(nearby.book.year)}`}
                {` · ${nearby.book.chunks.toLocaleString("en-US")} chunks`}
              </p>
              <p className="card-extra mt-2 hidden text-sm leading-relaxed text-fg/90 sm:block">{nearby.book.excerpt}</p>
              <div className="mt-3 flex flex-wrap gap-2">
                {pressed ? (
                  <p className="inline-flex min-h-11 items-center gap-1.5 rounded-md border border-primary/60 px-4 text-sm text-fg">
                    <Check className="size-4 text-primary" strokeWidth={2} /> In your press
                  </p>
                ) : (
                  <button type="button" disabled={bookDist >= READ_RANGE}
                    onClick={() => collect(nearby.book.slug, nearby.book.title)}
                    className="min-h-11 rounded-md bg-primary px-4 text-sm text-primary-fg disabled:bg-bg disabled:text-muted">
                    {bookDist < READ_RANGE ? "Press the book · E" : `Move closer · ${Math.ceil(bookDist)} m`}
                  </button>
                )}
                <button type="button" onClick={() => openReader(nearby.book.slug)}
                  className="inline-flex min-h-11 items-center gap-1.5 rounded-md border border-border px-4 text-sm text-fg">
                  <BookOpen className="size-4" strokeWidth={1.75} /> Open the book · R
                </button>
                {host.available ? (
                  // Only inside the app (host.ts): its chat answers from the book's passages.
                  <button type="button" onClick={() => host.post({ kind: "ask", slug: nearby.book.slug })}
                    className="inline-flex min-h-11 items-center gap-1.5 rounded-md border border-border px-4 text-sm text-fg">
                    <MessagesSquare className="size-4" strokeWidth={1.75} /> Ask about this book
                  </button>
                ) : null}
                {godEye ? (
                  <button type="button" onClick={() => flyToTree(nearby)}
                    className="min-h-11 rounded-md border border-primary/60 px-4 text-sm text-fg">
                    Fly there
                  </button>
                ) : null}
              </div>
            </article>
          ) : !silent && nextQuest && nextQuest.id !== questHintHidden ? (
            <div className="relative flex items-start gap-2 rounded-md border border-border bg-surface/80 px-3 py-2 pr-12 text-sm text-muted">
              <p className="min-w-0 flex-1">
                <span className="text-fg">{nextQuest.title}.</span> {nextQuest.hint}
              </p>
              <button
                type="button"
                onClick={() => dismissQuestHint(nextQuest.id)}
                className="absolute top-0.5 right-0.5 grid size-11 place-items-center rounded-md text-muted"
                aria-label="Dismiss hint"
              >
                <X className="size-4" strokeWidth={1.75} />
              </button>
            </div>
          ) : null}
        </div>

        {/* From md up, level with the search bar (both bottom-9, both 44px tall).
            Narrower, the centred search bar would reach it, so it sits above, and
            in god's eye with the timeline open it clears the timeline panel. */}
        <div className={"season-dock pointer-events-auto absolute right-3 hidden flex-col gap-1 sm:flex " + (godEye && timelineYear !== null ? "bottom-[7.5rem]" : "bottom-24 md:bottom-9")}>
          <button
            type="button"
            onClick={() => { toggleCircuit(); (document.activeElement as HTMLElement | null)?.blur(); }}
            className={
              "min-h-11 rounded-md px-4 text-sm " +
              (travelMode === "circuit" ? "bg-primary text-primary-fg" : "border border-border bg-surface text-muted")
            }
          >
            {travelMode === "circuit" ? "On the ring" : "Ride the ring"}
          </button>
        </div>

        <p className="key-hints absolute bottom-3 left-1/2 hidden -translate-x-1/2 text-xs text-faint sm:block">
          WASD drive · Drag or arrows look · Space brake · E press · R read · B books · C camera · Esc settings · ? about
        </p>
      </>)}

      {toast ? (
        <div className="pointer-events-none absolute top-1/3 left-1/2 -translate-x-1/2 rounded-md border border-border bg-surface px-4 py-2 text-sm">
          {toast}
        </div>
      ) : null}

      <FireworksOffer forest={forest} />
      <DronesOffer forest={forest} />
      <SoundsOffer />
      <AwardCard />
      {browsing ? <BrowsePanel forest={forest} /> : null}
      {plaque ? <PlaquePanel plaque={plaque} forest={forest} /> : null}
      {reading ? <ReaderPanel key={reading.book.slug} book={reading.book} /> : null}
      {mootsOpen ? <MootList /> : null}
      {mootId && liveMoot ? <LiveMootPlayer key={mootId} request={liveMoot} forest={forest} />
        : mootId ? <MootPlayer key={mootId} id={mootId} forest={forest} /> : null}
    </div>
  );
}

function TimeIcon({ mode }: { mode: TimeMode }) {
  const Icon = { live: Clock, dawn: Sunrise, day: Sun, noon: SunMedium, dusk: Sunset, twilight: MoonStar, night: Moon }[mode];
  return <Icon className="size-4" strokeWidth={1.75} />;
}

/** A menu row; `phoneOnly` rows are buttons in the bar from sm up, so the menu drops them there. */
function MenuItem({ icon, label, onClick, phoneOnly }: { icon: React.ReactNode; label: string; onClick: () => void; phoneOnly?: boolean }) {
  return (
    <li className={phoneOnly ? "sm:hidden" : undefined}>
      <button type="button" onClick={onClick}
        className="flex min-h-11 w-full items-center gap-3 px-3 text-left text-sm hover:bg-bg">
        {icon}
        {label}
      </button>
    </li>
  );
}

function jumpToGrove(g: Grove) {
  const wp = groveApproach(g);
  // Arriving, not navigating: no trail to a grove the cart is about to stand at.
  useGame.getState().selectGrove(null);
  useGame.getState().requestJump({ x: wp.x, z: wp.z, yaw: wp.yaw }, `${g.label} grove`);
}

function jumpToTree(t: TreeSite) {
  const s = useGame.getState();
  s.selectGrove(null);
  s.pickSearch(t.book.slug);
  s.pinTree(t.book.slug);
  s.requestJump(treeApproach(t, s.x, s.z), t.book.title);
  (document.activeElement as HTMLElement | null)?.blur();
}

/** From god's eye: put the cart at the tree and dive the camera down to it, its card shut until landing. */
function flyToTree(t: TreeSite) {
  const s = useGame.getState();
  s.selectGrove(null);
  // No toast: the card that opens on landing names the book.
  s.flyTo(treeApproach(t, s.x, s.z), undefined, t.book.slug);
}

function jumpHome(forest: Forest) {
  useGame.getState().selectGrove(null);
  useGame.getState().requestJump(forest.home, "Home · the corpus redwood");
}

/** A New Year's show has started: for 12 seconds, the way to the fireworks' view for a rider elsewhere. */
function FireworksOffer({ forest }: { forest: Forest }) {
  const offered = useGame((s) => s.fireworksOffer);
  const clean = useGame((s) => s.cleanView);
  useEffect(() => {
    if (!offered) return;
    const t = window.setTimeout(() => useGame.setState({ fireworksOffer: false }), 12000);
    return () => window.clearTimeout(t);
  }, [offered]);
  const view = useMemo(() => fireworksView(forest.exhibits), [forest]);
  if (!offered || clean || !view || Math.hypot(view.x - sim.x, view.z - sim.z) < 8) return null;
  return (
    <button
      type="button"
      onClick={() => {
        useGame.setState({ fireworksOffer: false });
        useGame.getState().selectGrove(null);
        useGame.getState().requestJump(view);
        (document.activeElement as HTMLElement | null)?.blur();
      }}
      className="pointer-events-auto absolute top-20 left-1/2 min-h-11 -translate-x-1/2 whitespace-nowrap rounded-md border border-border bg-surface px-4 text-sm"
    >
      Watch from the landing field
    </button>
  );
}

/** At the landing field after dark, unless an event has it: the drone show (DroneShow.tsx). */
function DronesOffer({ forest }: { forest: Forest }) {
  const field = useMemo(() => forest.exhibits.find((e) => e.id === "landing"), [forest]);
  const taken = useMemo(() => OWNED_SHOT || activeEvent(new Date(), window.location.search) === "visitor", []);
  const offered = useGame((s) => !!field && !taken && !s.drones && !s.cleanView && !s.fireworksOffer && s.travelMode === "free"
    && s.sky.daylight < 0.2 && Math.hypot(field.x - s.x, field.z - s.z) < 30 && canCelebrate(s));
  if (!offered) return null;
  return (
    <button
      type="button"
      onClick={() => {
        useGame.getState().startDrones();
        (document.activeElement as HTMLElement | null)?.blur();
      }}
      className="pointer-events-auto absolute top-20 left-1/2 min-h-11 -translate-x-1/2 whitespace-nowrap rounded-md border border-border bg-surface px-4 text-sm"
    >
      Watch the drone show
    </button>
  );
}

/** A show started with the sounds off: until it is over (FireworksSky.tsx, DroneShow.tsx), the sounds for it, quietly. */
function SoundsOffer() {
  const offered = useGame((s) => s.soundsOffer);
  const clean = useGame((s) => s.cleanView);
  const playing = useGame((s) => s.playing);
  const silent = useGame((s) => s.preferences.silent);
  const drones = useGame((s) => s.drones) || DRONES;
  if (!offered || (clean && !drones) || !playing) return null;
  const what = drones ? "Hear the show" : "Hear the fireworks";
  return (
    <button
      type="button"
      onClick={() => {
        useGame.setState({ soundsOffer: false, soundsForShow: true });
        (document.activeElement as HTMLElement | null)?.blur();
      }}
      className="pointer-events-auto absolute top-34 left-1/2 min-h-11 -translate-x-1/2 whitespace-nowrap rounded-md border border-border bg-surface px-4 text-sm"
    >
      {silent ? "Silent mode is on. " : "Sounds are off. "}{what}
    </button>
  );
}

/** Down onto the Wayfarer's Wheel's table, as an exhibit; driving off goes back to the cart. */
function visitWheel() {
  const g = useGame.getState();
  g.selectGrove(null);
  useGame.setState({ atlasOpen: false });
  g.setPreferences({ camera: "wheel" });
}

function jumpToExhibit(e: Exhibit) {
  useGame.getState().selectGrove(null);
  useGame.getState().requestJump(exhibitApproach(e), e.label);
}

function Minimap({ forest, x, z, yaw, pins, picked }: {
  forest: Forest; x: number; z: number; yaw: number; pins: TreeSite[]; picked: string | null;
}) {
  const selectedGrove = useGame((s) => s.selectedGrove);
  const timelineYear = useGame((s) => s.timelineYear);
  const travelMode = useGame((s) => s.travelMode);
  const r = forest.worldRadius;
  const to = (wx: number, wz: number) => {
    const px = ((wx + r) / (2 * r)) * 100;
    const pz = ((wz + r) / (2 * r)) * 100;
    return { left: `${px}%`, top: `${pz}%` };
  };
  const p = to(x, z);
  return (
    <div className="relative h-28 w-28 overflow-hidden rounded-lg border border-border bg-bg/80 sm:h-40 sm:w-40">
      {/* The ring roads, under every marker: the tour's way round, and how far out the cart is. */}
      <svg className="pointer-events-none absolute inset-0 size-full" viewBox="-1 -1 2 2" aria-hidden>
        {forest.roadLines.filter((l) => l.kind === "ring").map((l) => (
          <circle key={l.pts.length + ":" + l.pts[0]![0]} cx={0} cy={0} r={Math.hypot(...l.pts[0]!) / r}
            fill="none" stroke="var(--color-fg)" strokeOpacity={travelMode === "circuit" ? 0.55 : 0.3}
            strokeWidth={2} vectorEffect="non-scaling-stroke" />
        ))}
      </svg>
      <Compass className="absolute top-1.5 left-1.5 size-3 text-muted" strokeWidth={1.75} />
      <button
        type="button"
        className="absolute size-2 rounded-full bg-fg/70"
        style={{ left: "50%", top: "50%", transform: "translate(-50%, -50%)" }}
        aria-label="Home: back to the corpus redwood"
        onClick={() => jumpHome(forest)}
      />
      {forest.exhibits.filter((e) => bookShown(e, timelineYear)).map((e) => {
        const c = to(e.x, e.z);
        return (
          <button key={e.id} type="button" onClick={() => jumpToExhibit(e)}
            className="absolute size-1.5 border border-bg bg-[#c9a24a] sm:size-2"
            style={{ left: c.left, top: c.top, transform: "translate(-50%, -50%) rotate(45deg)", zIndex: 1 }}
            title={`Jump to ${e.label}`} aria-label={`Jump to ${e.label}`} />
        );
      })}
      {forest.groves.map((g) => {
        const c = to(g.x, g.z);
        const size = Math.max(10, (g.radius / r) * 80);
        const on = selectedGrove === g.genre;
        return (
          <button
            key={g.genre}
            type="button"
            className="absolute rounded-full"
            style={{
              left: c.left,
              top: c.top,
              width: size,
              height: size,
              background: g.color,
              opacity: on ? 1 : 0.72,
              transform: "translate(-50%, -50%)",
              boxShadow: on ? `0 0 0 2px var(--color-fg)` : "none",
            }}
            title={`Jump to the ${g.label} grove`}
            aria-label={`Jump to the ${g.label} grove`}
            onClick={() => jumpToGrove(g)}
          />
        );
      })}
      {pins.slice(0, 200).map((t) => {
        const c = to(t.x, t.z);
        const on = t.book.slug === picked;
        return (
          <button key={t.book.slug} type="button" onClick={() => jumpToTree(t)}
            className="absolute rounded-full border border-bg bg-primary"
            style={{ left: c.left, top: c.top, width: on ? 10 : 6, height: on ? 10 : 6, transform: "translate(-50%, -50%)", zIndex: on ? 2 : 1 }}
            title={`Jump to ${t.book.title}`} aria-label={`Jump to ${t.book.title}`} />
        );
      })}
      {picked && pins.some((t) => t.book.slug === picked) ? (() => {
        const t = pins.find((p) => p.book.slug === picked)!;
        const c = to(t.x, t.z);
        return <MapPin className="pointer-events-none absolute size-4 text-primary" strokeWidth={2}
          style={{ left: c.left, top: c.top, transform: "translate(-50%, -100%)", zIndex: 3 }} aria-hidden />;
      })() : null}
      {/* Over every marker: the ring passes about 3 px from each exhibit on a phone's map, and an
          arrow under the diamonds blinked in and out as the cart rode by. */}
      <span
        className="pointer-events-none absolute h-0 w-0 border-x-4 border-b-8 border-x-transparent border-b-fg"
        style={{
          left: p.left,
          top: p.top,
          transform: `translate(-50%, -70%) rotate(${-yaw}rad)`,
          zIndex: 4,
        }}
      />
    </div>
  );
}

/** The groves, every book and the press as tabs of one panel; G, B and L open their tabs. */
function BrowsePanel({ forest }: { forest: Forest }) {
  const atlasOpen = useGame((s) => s.atlasOpen);
  const atlasTab = useGame((s) => s.atlasTab);
  const libraryOpen = useGame((s) => s.libraryOpen);
  const library = useGame((s) => s.library);
  const tab = atlasOpen ? atlasTab : libraryOpen ? "press" : "books";
  const close = () => useGame.setState({ atlasOpen: false, catalogOpen: false, libraryOpen: false });
  const tabs = [
    { id: "groves", label: "Groves", open: () => useGame.getState().toggleAtlas() },
    { id: "exhibits", label: "Exhibits", open: () => useGame.getState().toggleExhibits() },
    { id: "books", label: "Books", open: () => useGame.getState().openCatalog(null) },
    { id: "press", label: `Press · ${library.length}`, open: () => useGame.getState().toggleLibrary() },
  ] as const;

  return (
    <div
      className="pointer-events-auto absolute inset-0 z-30 flex items-start justify-center bg-bg/45 p-3 sm:p-6"
      onClick={close}
    >
      <div
        className="flex max-h-[84vh] w-full max-w-xl flex-col rounded-xl border border-border bg-surface p-4"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between gap-3">
          <div role="tablist" className="flex gap-1 rounded-md bg-bg p-1">
            {tabs.map((t) => (
              <button
                key={t.id}
                type="button"
                role="tab"
                aria-selected={tab === t.id}
                onClick={tab === t.id ? undefined : t.open}
                className={
                  "min-h-10 rounded-sm px-3 text-sm tabular-nums " +
                  (tab === t.id ? "bg-primary text-primary-fg" : "text-muted")
                }
              >
                {t.label}
              </button>
            ))}
          </div>
          <button
            type="button"
            onClick={close}
            className="grid size-11 place-items-center rounded-md text-muted"
            aria-label="Close"
          >
            <X className="size-5" strokeWidth={1.75} />
          </button>
        </div>
        {tab === "groves" ? <GrovesTab forest={forest} /> : tab === "exhibits" ? <ExhibitsTab forest={forest} /> : tab === "press" ? <PressTab forest={forest} /> : <BooksTab forest={forest} />}
      </div>
    </div>
  );
}

function ExhibitsTab({ forest }: { forest: Forest }) {
  const timelineYear = useGame((s) => s.timelineYear);

  return (<>
    <p className="mt-2 text-sm text-muted">Jump to an exhibit. The cart stays yours; steer to hop off.</p>
    <ul className="mt-3 min-h-0 flex-1 space-y-1 overflow-auto">
      <li>
        <button type="button" onClick={visitWheel}
          className="flex min-h-11 w-full items-center gap-3 rounded-md px-3 text-left hover:bg-bg">
          <span className="size-2.5 shrink-0 rotate-45 bg-[#c9a24a]" />
          <span className="min-w-0 flex-1">
            <span className="block truncate font-medium leading-snug">The Wayfarer&rsquo;s Wheel</span>
            <span className="block text-xs text-muted">Exhibit · the view down on its table</span>
          </span>
          <span className="text-xs text-primary">View</span>
        </button>
      </li>
      {forest.exhibits.filter((e) => bookShown(e, timelineYear)).map((e) => (
        <li key={e.id}>
          <button type="button" onClick={() => jumpToExhibit(e)}
            className="flex min-h-11 w-full items-center gap-3 rounded-md px-3 text-left hover:bg-bg">
            <span className="size-2.5 shrink-0 rotate-45 bg-[#c9a24a]" />
            <span className="min-w-0 flex-1">
              <span className="block truncate font-medium leading-snug">{e.label}</span>
              <span className="block text-xs text-muted">Exhibit</span>
            </span>
            <span className="text-xs text-primary">Jump</span>
          </button>
        </li>
      ))}
    </ul>
  </>);
}

function GrovesTab({ forest }: { forest: Forest }) {
  const grovesVisited = useGame((s) => s.grovesVisited);
  const selectedGrove = useGame((s) => s.selectedGrove);

  return (<>
    <p className="mt-2 text-sm text-muted">Jump to a grove. The cart stays yours; steer to hop off.</p>
    <ul className="mt-3 min-h-0 flex-1 space-y-1 overflow-auto">
      {forest.groves.map((g) => {
        const visited = grovesVisited.includes(g.genre);
        const on = selectedGrove === g.genre;
        return (
          <li key={g.genre}>
            <button
              type="button"
              onClick={() => jumpToGrove(g)}
              className={
                "flex min-h-11 w-full items-center gap-3 rounded-md px-3 text-left " +
                (on ? "bg-primary/15" : "hover:bg-bg")
              }
            >
              <GenreGlyph genre={g.genre} className="size-6 shrink-0" style={{ color: g.color }} />
              <span className="min-w-0 flex-1">
                <span className="block truncate font-medium leading-snug">{g.label}</span>
                <span className="block text-xs text-muted">
                  {g.bookCount} trees{visited ? " · visited" : ""}
                </span>
              </span>
              <span className="text-xs text-primary">Jump</span>
            </button>
          </li>
        );
      })}
    </ul>
  </>);
}

/** The achievements, and behind the count, the books collected: on a phone there is no room for both. */
function PressTab({ forest }: { forest: Forest }) {
  const library = useGame((s) => s.library);
  const deliveries = useGame((s) => s.deliveries);
  const [books, setBooks] = useState(false);
  const collected = forest.trees.filter((t) => library.includes(t.book.slug));
  // Books a caught crate brought, not pressed yet, first: their trees are where Courier's silver is.
  const waiting = forest.trees.filter((t) => deliveries.includes(t.book.slug) && !library.includes(t.book.slug));
  const count = `${collected.length} collected of ${forest.trees.length}`;

  if (!books) return (<>
    <button type="button" onClick={() => setBooks(true)}
      className="mt-3 flex min-h-11 w-full shrink-0 items-center justify-between rounded-md border border-border px-3 text-left text-primary tabular-nums hover:bg-bg">
      {count}
      <span className="flex items-center gap-1 text-sm">See the books <ChevronRight className="size-4" strokeWidth={1.75} /></span>
    </button>
    <div className="min-h-0 flex-1 overflow-auto"><AchievementsList forest={forest} /></div>
  </>);
  return (<>
    <div className="mt-3 flex shrink-0 items-center justify-between gap-3 text-sm">
      <button type="button" onClick={() => setBooks(false)} className="flex min-h-11 items-center gap-1 text-primary">
        <ChevronLeft className="size-4" strokeWidth={1.75} /> Achievements
      </button>
      <span className="text-muted tabular-nums">{count}</span>
    </div>
    <ul className="mt-1 min-h-0 flex-1 overflow-auto">
      {collected.length + waiting.length === 0 ? (
        <li className="text-sm text-faint">Drive to a tree and press E.</li>
      ) : (
        [...waiting, ...collected].map((t) => (
          <li key={t.book.slug} className="flex items-center justify-between gap-3 border-b border-border py-1">
            <div className="min-w-0">
              <p className="font-medium leading-snug">{t.book.title}</p>
              <p className="text-xs text-muted">
                {t.book.author} · {t.book.genreLabel}
                {deliveries.includes(t.book.slug) ? (
                  <span className="text-primary">{library.includes(t.book.slug) ? " · Delivered" : " · Delivered, press it at its tree"}</span>
                ) : null}
              </p>
            </div>
            <div className="flex shrink-0">
              <button type="button" className="min-h-11 px-2 text-sm text-primary" onClick={() => useGame.getState().openReader(t.book.slug)}>
                Open
              </button>
              <button type="button" className="min-h-11 px-2 text-sm text-primary" onClick={() => jumpToTree(t)}>
                Jump
              </button>
            </div>
          </li>
        ))
      )}
    </ul>
    {collected.length > 0 && (
      <button type="button" className="mt-3 min-h-11 w-full shrink-0 rounded-md border border-border text-sm text-muted"
        onClick={() => { if (window.confirm("Empty the press? Every book comes out, and the quests that count them start over.")) useGame.getState().emptyPress(); }}>
        Empty the press
      </button>
    )}
  </>);
}

/** Every book in the corpus, grouped by grove: filter, then jump to its tree. */
function BooksTab({ forest }: { forest: Forest }) {
  const library = useGame((s) => s.library);
  const genre = useGame((s) => s.catalogGenre);
  const only = genre ? forest.groves.find((g) => g.genre === genre) : undefined;
  const [filter, setFilter] = useState("");
  const q = filter.trim();
  const sections = forest.groves
    .filter((g) => !only || g === only)
    .map((g) => ({
      grove: g,
      trees: forest.trees
        .filter((t) => t.book.genre === g.genre && (!q || bookMatchesQuery(t.book, q)))
        .sort((a, b) => a.book.title.localeCompare(b.book.title)),
    }))
    .filter((s) => s.trees.length);
  const shown = sections.reduce((n, s) => n + s.trees.length, 0);

  return (<>
    {only ? (<>
      <h2 className="mt-2 font-display text-2xl">{only.label}</h2>
      <div className="mt-2 flex flex-wrap items-center gap-2">
        <button type="button" onClick={() => jumpToGrove(only)}
          className="min-h-11 rounded-md bg-primary px-4 text-sm text-primary-fg">
          Go to the grove
        </button>
        <button type="button" onClick={() => useGame.getState().openCatalog(null)}
          className="min-h-11 rounded-md border border-border bg-bg px-4 text-sm">
          All {forest.trees.length} books
        </button>
      </div>
    </>) : (
      <p className="mt-2 text-sm text-muted tabular-nums">
        {q ? `${shown} of ${forest.trees.length}` : `${forest.trees.length} books`} · {forest.corpusTree.totalChunks.toLocaleString("en-US")} chunks. Pick one to jump to its tree.
      </p>
    )}
    <label className="mt-3 flex items-center gap-2 rounded-md border border-border bg-bg px-3 py-2">
      <Search className="size-4 shrink-0 text-muted" strokeWidth={1.75} />
      <input
        autoFocus={!COARSE_POINTER}
        value={filter}
        onChange={(e) => setFilter(e.target.value)}
        onKeyDown={(e) => {
          const first = sections[0]?.trees[0];
          if (e.key === "Enter" && first) jumpToTree(first);
        }}
        placeholder="Filter by title, author, genre"
        className="min-h-7 w-full bg-transparent text-sm text-fg outline-none placeholder:text-faint"
      />
    </label>
    <div className="mt-3 min-h-0 flex-1 overflow-auto">
      {sections.length === 0 ? <p className="px-1 text-sm text-faint">No book matches.</p> : null}
      {sections.map(({ grove, trees }) => (
        <section key={grove.genre} className="mb-3">
          <h3 className="sticky top-0 bg-surface px-1 py-1 text-xs tracking-wide text-muted uppercase">
            <span className="flex items-center gap-2">
              <GenreGlyph genre={grove.genre} className="size-4 shrink-0" style={{ color: grove.color }} />
              {grove.label} · {trees.length}
            </span>
            {/* The grove's species, so the list says what the trees are. */}
            <span className="block pl-6 text-[11px] tracking-normal normal-case text-faint">
              {SPECIES[speciesFor(grove.genre)]!.common} · <i>{SPECIES[speciesFor(grove.genre)]!.latin}</i>
            </span>
          </h3>
          <ul>
            {trees.map((t) => (
              <li key={t.book.slug}>
                <button type="button" onClick={() => jumpToTree(t)}
                  className="flex min-h-11 w-full items-center gap-3 rounded-md px-3 py-1.5 text-left hover:bg-bg">
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-sm leading-snug">{t.book.title}</span>
                    <span className="block truncate text-xs text-muted">
                      {t.book.author} · {t.book.chunks.toLocaleString("en-US")} chunks{library.includes(t.book.slug) ? " · in the press" : ""}
                    </span>
                  </span>
                  <span className="shrink-0 text-xs text-primary">Jump</span>
                </button>
              </li>
            ))}
          </ul>
        </section>
      ))}
    </div>
  </>);
}

/** An exhibit's plaque at reading size, in the plaque's own cream, ink and brass (makePlaqueTexture). */
function PlaquePanel({ plaque, forest }: { plaque: PlaqueText; forest: Forest }) {
  const close = () => useGame.getState().openPlaque(null);
  return (
    <div className="pointer-events-auto absolute inset-0 z-30 flex items-center justify-center bg-bg/55 p-3 sm:p-6" onClick={close}>
      <article
        role="dialog"
        aria-modal="true"
        aria-labelledby="plaque-title"
        className="relative max-h-[86vh] w-full max-w-2xl overflow-auto rounded-md border-[6px] border-[#3a322c] bg-[#efe8dc] p-2 shadow-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="border-2 border-[#c9a24a] px-6 py-6 sm:px-9 sm:py-8">
          <button
            type="button"
            autoFocus
            onClick={close}
            className="absolute top-5 right-5 grid size-11 place-items-center rounded-md text-[#5a4a3a]"
            aria-label="Close the plaque"
          >
            <X className="size-5" strokeWidth={1.75} />
          </button>
          <h2 id="plaque-title" className="pr-10 font-display text-3xl font-semibold text-[#1a2030] italic sm:text-4xl">{plaque.title}</h2>
          <p className="mt-1 text-sm font-semibold tracking-wide text-[#8a6a22]">{plaque.byline}</p>
          <p className="mt-5 text-base leading-relaxed text-[#2a2a2a] sm:text-lg">{plaque.body}</p>
          {plaque.figure === "wayfarer" ? <WayfarerMap forest={forest} /> : null}
        </div>
      </article>
    </div>
  );
}
