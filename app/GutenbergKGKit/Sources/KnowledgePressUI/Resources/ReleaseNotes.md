# Release Notes -- v2.0.0

> Released: 2026-12-08

### Added

- **The Mac app has a new forest,** drawn with Metal for Macs with Apple
  silicon: real leaf sizes, shadows and sky shading, ray-traced on M3 and
  later. It takes over your press, quests and moots from the web forest.
  Places and bookmarks in books opened in the web forest do not come over.
  Intel Macs, iPhone and iPad keep the web forest.
- **Books open over the native forest.** R, or **Open the book**, shows the
  book where you left it, with its chapters and bookmarks, and closing it
  puts you back at the tree.
- **Listen to a book while you drive the native forest.** Close a book that
  is being read aloud and the reading goes on, chapter after chapter. A strip
  at the bottom left pauses it, stops it or opens the book again.
- **The native forest has shadows on M1 and M2.** Those chips have no
  ray-tracing hardware, so they get shadow maps; M3 and later keep ray
  tracing. The Forest Viewer's `--lighting rays|maps` picks one.
- **The native forest has sky shading on M1 and M2.** A grid over the
  forest holds how much sky each place sees, so crowns and grove floors
  darken as they do with ray tracing, without rays. The Forest Viewer's
  `--sky-grid` uses it with ray-traced shadows too.
- **The native forest's picture levels in the Mac app.** Picture, in the
  three-dot menu, shows the level and opens the choices. Automatic, the
  default, steps down from the best level only if the forest runs slowly.
  The choice is kept.
- **The native forest keeps your progress.** Books pressed and read, groves
  visited and the ride round the ring are saved by the Mac app, and a tour
  broken off picks up where it left off after a relaunch.
- **The native forest takes over the web forest's progress.** The press,
  groves, quests, plaques, moots and rides saved in the Mac app's web
  forest are added to the native one's. The web save is left as it is.
- **Quests and achievements in the native forest.** The game's 13 quests
  and seven achievements, with a card when a level is reached, a hint for
  the next quest, and Achievements in the three-dot menu, which lists them all.
- **The Wayfarer's Wheel lights up in the native forest.** Studs light for
  each grove the tour has stopped at and rise with visits and readings. The
  rim shows the Wayfarer level.
- **A redwood at the center of the Wayfarer's Wheel.** In place of the plain
  pin, a small redwood turns gold after the first ride home and grows with
  every one, up to 12. In the web forest, iPhone and iPad too.
- **Season, time of day and ride settings in the native forest.** Settings,
  in the three-dot menu, has season, time, fog, pace, wind and reading the
  tour aloud. The forest opens on the date's season.
  Fog, pace, wind and reading aloud are kept.
- **Search in the native forest.** Type a title, author, genre or word at
  the bottom. The trees that answer keep their leaves and the rest go
  bare, lanterns lead to the nearest, and the list jumps to any of them.
- **The plaques open to read in the native forest.** Click one, or pull up
  and press E. Each exhibit's plaque counts toward Curator. The Wayfarer's
  Wheel opens the same way and tells how your ride stands.
- **? lists the keys in the native forest.** ? or Esc closes the list.
- **God's eye in the native forest.** C steps through the views, and the
  last is the whole forest from above with its groves named. Drag to move,
  scroll or pinch to zoom, click a tree for its card and fly down to it.
  Trees can be clicked from the cart too.
- **The native forest's start screen.** The camera circles the redwood
  behind the title until you start driving (Return) or take the guided tour
  (Q). The three-dot menu goes back to it; a book's Tree button goes straight
  to its tree.
- **The native forest's sky is live.** It opens on the sky outside right
  now and moves with it: sun, moon, stars, planets and meteors. Dawn, dusk,
  night and the rest start from today's and run on. It asks once for your
  location, for true sunrise and sunset, and goes by your time zone without it.
- **Weather in the native forest.** Turn it on in the forest's settings for
  drifting clouds, and mist and fog that build and burn off, likeliest in the
  morning. It is the web forest's weather at the same moment, with the clouds
  drawn.
- **Sounds in the native forest.** Crickets and frogs from dusk, the dawn
  chorus, birdsong by day, wind, and an owl or a woodpecker now and then: the
  web forest's recordings, by its rules. The forest's settings have the volume.
- **The native forest's cart carries your books.** Each one you press joins the
  load in its grove's color, filling from the front by the lantern, as in the
  web forest.
- **Fireworks in the native forest** for a quest done or an achievement's
  level reached. Shells climb and burst over the trees ahead.
- **The Wayfarer's Wheel's view in the native forest.** C goes on from god's
  eye down to the Wheel, with its card, and then back to the cart.
- **The timeline in the native forest.** T, or the three-dot menu,
  grows the forest by literary date: each tree and exhibit appears in its
  year, and the redwood grows with them. Play, pause or drag the slider, and
  drag to look round.
- **Moots in the native forest.** M, or the three-dot menu, lists the saved moots. Each plays turn by turn, read aloud in
  voices that fit the two authors, with the speaking tree ringed in the
  forest, and counts toward Moot-goer.
- **Live moots in the native forest.** With a worker set in the app's
  Settings, **Hold a new moot** takes two books, a topic and a length, and
  plays each turn as the worker makes it. A finished one is kept under
  **Your moots**, where the web forest's own are taken over too.
- **The minimap in the native forest,** at the top right: the ring roads,
  the groves, the exhibits, a search's answers and you. Click a grove to
  list its books, anything else to jump there. It is put away in god's eye
  and the timeline, and the three-dot menu turns it off for good.
- **The web forest's buttons in the native forest.** A title card at the top
  left; at the top right, clean view, the next view, home and a three-dot
  menu with everything else; the search at the bottom center and the guided
  tour at the bottom right. Clean view hides all but three buttons, and
  the timeline turns it on.
- **A screenshot button in the native forest** saves the view, without the
  buttons and cards, at the window's full resolution.
- **Silent mode in the native forest,** in the three-dot menu: no cards that
  come up by themselves, no sounds and no voice. A tree you click still shows
  its card.
- **New Year's Eve fireworks over the forest,** on the Mac, iPhone, iPad and
  the web, by your device's clock. From
  6 PM a short show goes up when you start driving, and again every hour,
  once the forest's sky is dark. The full show is at midnight, or when you
  come by before 2 AM. It ends with one great shell off the redwood's top,
  which rains glitter all round the tree; if you are sitting still, the view
  turns to follow it. **Watch from the landing field**, offered as a show
  starts, takes you to the best view. The bangs follow the forest's sound volume
  and carry on an iPad's or iPhone's own speakers. A quest's fireworks bang too.
- **The rest of the web forest's settings, on the Mac.** The native forest's
  Settings gain steering response, undergrowth, **Reset settings** and **Start
  over**. The app's Settings gain a voice for each side of a moot, and the
  worker's moot token, which comes over from the web forest if it was set
  there.
- **About and tonight's sky in the native forest,** in the three-dot menu and
  on the start screen: the moon's phase and the next full and new moon, the
  meteor showers on now and coming up, which planets are up and where to look,
  and which genre grows as which tree. The web forest's page now lists no
  planets where the sky never gets dark.
- **The visitor lands in the native forest too.** When the landing field's
  event is on, a craft comes down on it, as in the web forest, and its cart
  plants the Art Techno tree: with shadows, the meteor swarm, the drone, and a
  camera that follows it while you sit still. Click the grown tree to go to a
  book you have not pressed. No event is booked yet.
- **Every firework goes up past the farthest grove,** quests' too, from real
  mortars: 24 batteries ring the forest, out past where the cart can go. They
  look as large from anywhere. The web forest's shells now climb and leave tails.
- **A fence rings the forest,** on the Mac, iPhone, iPad and the web: slim iron
  pickets with copper and gold traces running through them into a chip in
  every post. It stands just past where the cart can go, inside the mortars.
  The gold and the chips light up at dusk. The mortars now cast shadows, and
  their shaded side is lighter in the native forest.
- **Game controllers in the native forest.** As in the web forest, the left
  stick or the d-pad drives, the right stick looks around, A presses the
  book, and the triggers brake and hurry. A also starts the drive from the
  start screen and opens and closes a plaque.
- **Brighter nights in the native forest.** The ground, trees and cart now
  show on a night with no moon. Moonlit nights are still brighter.
- **Evergreens in the native forest are green, not black,** by day and by night.
- **The native forest stands on a round ground in god's eye,** with the sky
  around it. From the cart the ground still runs to the horizon.
- **The forest's lights come on at dusk,** in the web forest and the native
  one: the sign lamps, floodlights, beacons and exhibit lights, from the sun 6
  degrees up. They began only at about sunset.
- **Browse in the native forest.** A button at the top right, or G, B and L:
  the groves and exhibits, every book with a filter, and your press, each a
  jump away. A click on the redwood's trunk opens the books. The press can be
  emptied there.
- **The Mac app's window opens at 1440 x 900** the first time, and then at
  the size you left it.

### Changed

- **Read aloud starts where you left the chapter,** not at its top, and your
  place moves on with the voice. iPhone, iPad and Mac.
- **No grass tufts in winter,** in the web forest or the native one. The rocks
  still show on the snow.
- **Fewer draws for the web forest's floodlights.** Each ring of ground lamps
  is two draws, not two a lamp: 60 meshes become 18. The grass and rocks take
  only the GPU memory they use, about 0.5 MB less. Nothing looks different.
- **The web forest is lighter in a desktop browser.** A browser can be on
  any machine, so it now works as an iPad does: shadows reach 60 m round the
  cart and fade in as a grove nears, the shadow map is redrawn only when
  stale, and groves past 60 m draw fewer leaves, shadows on or off. At the
  hub at High leaves, a frame that redraws shadows goes from 11.6M triangles
  to 6.2M, the others from 3.9M to 2.6M, and the map takes about 64 MB, not
  256. The map is finer, so the cart's boards and spokes cast clear shadows.
  The Mac app keeps whole-forest shadows and every leaf.
- **Less work when the web forest's sky moves.** The sky is worked out again
  every 5 seconds, and each time React went over the roads, signs, redwood
  and exhibits too. It now skips them unless their lamps are changing. That
  takes about 0.7 ms by day, from 2. Nothing looks different, and no frame
  was being dropped.
- **Less work each frame in the web forest.** A weather pinned in the
  address (`?weather=`) is read once, not parsed again every frame. At
  night the tree light finds its tree by the tree's own number, not by
  searching the whole list. Nothing looks different.
- **The native forest draws faster.** It no longer traces rays whose answer
  is never seen: about a quarter off each frame on an M4 Pro, with the same
  picture.

### Fixed

- **Bookmarking a chapter just opened at your place** could mark its top
  instead. iPhone, iPad and Mac.
- **A sky with a few clouds is called "Partly cloudy".** The weather line in
  the forest's settings said "Clear" until about a third of the sky was
  covered. Both forests.
- **The web forest's timeline no longer drops a frame at every year in
  WebKit** (Safari, and every browser on iPhone and iPad). Each year the
  timeline played, the redwood's plaque was redrawn with the new count of
  books and its two textures sent to the GPU again: about 16 ms in WebKit
  on a Mac, where it was measured. The plaque now waits until the year has
  rested for about half a second, so while the timeline plays it shows the
  count from before. In a full play, frames over 25 ms fell from 167 to 8,
  all 8 on years an exhibit arrives. On an iPad mini (A20 Pro) the frame
  rate while the timeline played went from 56 to 60. Chrome was not
  affected.
- **The native forest's ground no longer shows its photo repeating** in rows
  toward the horizon.
- **Native forest: winter's leaves cast ray-traced shadows.** Most of the
  leaves winter keeps had lost theirs.

### For developers

- **`web/scripts/contextLoss.mjs`** checks that the web forest comes back
  after its WebGL context is lost and restored. It forces a loss and a
  restore in headless Chromium and WebKit (start screen, day, night, and a
  touch screen) and compares the frame after with the frame before: draw
  calls, triangles and colors. three's renderer already recovers the
  context; all seven cases pass with no change to the forest. A forced loss
  is not a real one, so it cannot show what a phone does.
- **A test for the forest's shader patches.** The web forest replaces lines
  of three's own shaders by exact text. `make web-test` now checks that each
  of those lines, and each name the patches use, is still in three, so an
  upgrade that moves one fails the tests and not the picture.
- **Forest Viewer: picture levels.** Best, High, Balanced and Fast each set
  the shadows, sky shading and leaves together. Switch live with keys 1 to
  4 or in the panel on screen, which also shows the speed; Tab hides it.
- **Forest Viewer: a cheatsheet of its keys,** `CHEATSHEET.md`.
- **Forest Viewer: the guided tour.** I sets off in the cart round every
  grove and back to the redwood, as the game's ring tour does, with its
  cards, its stops at each sign and lanterns along the road ahead. Z reads
  it aloud. Steer, brake or reverse to take over. `--tour` starts on it.
  Make exports again to get it.
- **Forest Viewer: grove rings.** A ring in the grove's color marks each
  grove's center, wider while the lantern trail leads there, as in the
  game. Make exports again to get them.
- **Forest Viewer: the cart.** R gets into the lantern cart and out again,
  and X changes the view: behind, seat or high. It drives, collides and
  lights the road as in the game. `--ride` starts in it. Make exports again
  to get it.
- **Forest Viewer: planets and meteors.** The five naked-eye planets stand
  among the stars, and meteors fall at the real rates, sporadic and from
  each shower in season, as in the game. The viewer's K key and `--meteors`
  raise the rate or pin a shower to its peak. Make exports again to get
  both.
- **Forest Viewer: the redwood's floodlights and the night tree light.**
  At night the redwood is lit from its ring of lamps and shows through the
  fog, and the book tree nearest the camera glows, as in the game. Make
  exports again to get the lamps and the tree light.
- **Forest Viewer: the compass rose and the lantern trail.** The rose is
  inlaid round the redwood from the game's own drawing. The viewer's J key
  leads the lantern trail to each grove in turn, then puts it out, and
  `--grove` starts with one. Make exports again to get both.
- **Forest Viewer: the time of day, switched live.** `export.mjs` bakes the
  sky at every time the game's HUD clock steps through, and
  `export_exhibits.mjs` writes each exhibit's day and night looks. The
  viewer's L key cycles dawn, day, noon, dusk, twilight and night, and
  `--time` starts at one. Lamps, floodlights, beacons, stars and exposure
  follow. Older exports must be made again.
- **Forest Viewer: a snowy winter floor.** Winter's ground and grove
  patches are the game's pale gray. The floor photo gives them light and
  dark but no color; before, it turned the snow dark green.
- **Forest Viewer: the Wayfarer's Wheel.** `export_exhibits.mjs` exports
  the bronze map table beside the redwood (`WayfarersWheel.tsx`) as a
  fresh player sees it, and the viewer draws it with its lamp lighting the
  map at night. The viewer now takes up to four point lights.
- **Forest Viewer: the four seasons, switched live.** `export.mjs` bakes
  every season into one export: every leaf with its keep value, each
  season's leaf, grass, rock and redwood colors, and the ground, bark and
  grove tints. The viewer's N key cycles spring, summer, autumn and winter
  as the game's HUD button does, and `--season` starts in one. Bare winter
  crowns cast only branch shadows.
- **Twig sprays: dense foliage for renderers that can afford it.**
  `web/src/game/twigSpray.ts` grows a branchlet of real leaves in each
  passage leaf's place: a main twig, side shoots, and up to 1,024 leaves
  hung by the species' own arrangement. A spray is a prototype that every
  passage leaf instances, so the forest still has one anchor per passage
  and each leaf names its passage. Leaves are in rank order, so drawing
  fewer instances thins every spray evenly. Nothing in the game draws
  them yet. `scripts/forest3d/export.mjs --sprays N` writes the
  prototypes, and the species preview page takes `?sprays=N&reach=R`.
- **Real leaf sizes for twig sprays.** `export.mjs --real-leaves` draws
  each broadleaf species' spray leaves at its real blade length, from
  published ranges: oak 11 cm, horse chestnut leaflet 20, plane 15,
  blackthorn 3.3, birch 5, willow 11, poplar 7.5, sugar maple 11. The
  leaf count then sets how full a spray is. The conifers keep their size
  until they are drawn as twig cards. `--leaf-area` also sets each
  species' leaves a spray so its crowns carry their real leaf area: crown
  leaf area index times each tree's footprint. `--sprays N` is then the
  most any species draws, and the Forest Viewer draws each species' own
  count, in its views and its shadows.
- **Conifer sprays as needled shoots.** With `--real-leaves`, silver fir,
  Douglas fir and stone pine draw each spray leaf as a shoot of real
  needles: 2.4 cm on a 12 cm fir shoot, 2.5 cm on a 14 cm Douglas shoot,
  12 cm tufts on stone pine, drawn at twice real width. `--leaf-area`
  gives them a crown leaf area index too (assumed; the firs thinned to 3.5 and 4 for frame rate, pine 3).
- **Forest Viewer: a Metal viewer for the export with twig sprays.**
  `app/ForestViewer` is a standalone Mac developer tool, not part of the
  app. It draws bark, roads and every spray as two-level instances, with
  a compute pass that culls sprays to the view and thins far ones by
  distance, and a fly camera. It also draws the redwood's needle cards,
  traces sun shadows (needle cards cut out by their texture), and has
  ray-traced ambient occlusion, and renders at a fraction of the window's
  size with MetalFX's temporal upscaler, which anti-aliases the foliage
  and averages 1 occlusion ray a pixel over frames. Height fog in a froxel
  volume, each cell shadow-tested against the sun, gives sun shafts through
  the canopy. `--snapshot` renders offscreen with GPU
  timings; `--check` compares its spray math with `flattenSprays`
  (`web/scripts/forest3d/spray_ref.mjs` writes the reference).
- **Forest Viewer: the Forest's wind.** Sprays sway with their crowns and
  each leaf flaps about its stalk, with the formulas, gusts and direction
  of the game's leaf shader. The ray scene's spray instances move with the
  sway each frame, so shadows, occlusion and sun shafts follow it. On by
  default; `--wind 0` or the G key turns it off. It costs about 2 ms a
  frame on an M5 Max.
- **Forest Viewer: spray twigs.** Each spray within 20 m draws its main
  twig and side shoots as thin bark tubes that sway with it, as the
  species preview page draws them.
- **Forest Viewer: the ten exhibits.** `scripts/forest3d/export_exhibits.mjs`
  mounts each exhibit's own React component headlessly
  (`@react-three/test-renderer`, a new dev dependency) and writes its
  meshes, materials, textures and plaque into a forest export. The viewer
  draws them with metal and roughness, sun shadows and AO, floodlights and
  beacons at night, and turns the rotors, Kepler's shells and the weather
  mast's cups, vane and sock by the game's rules.
- **Forest Viewer: idles when nothing moves, and make targets.** The window
  drops to 30 frames a second without input while the wind blows or a
  beacon blinks, stops drawing when the scene is still, and draws nothing
  while hidden. `make forest-export`, `viewer-fonts`, `viewer-build` and
  `viewer-run` export and build it from the repository root.
- **Forest Viewer: canvas textures, Mysterium's light, a smaller moon.** The
  exhibit export records what the game draws on its runtime canvases, and
  the viewer replays it: the sundial's horizon and hour ring and the
  floodlights' pools. Mysterium's point light lights it at night, the
  weather vane lags the wind as the game's does, the moon is half the
  game's size, and the helical rotor's floodlight is dimmed to 0.6.
- **Forest Viewer: sign lamps at night and the game's fonts.** The signs and
  the redwood's plaque light up at night as in the game, and
  `fetch_fonts.sh` fetches Cormorant Garamond and Source Sans 3 for their
  faces.
- **Forest Viewer: signposts, genre marks and the redwood's plaque.** Each
  grove's signpost with its board and species plate, the genre mark on each
  stop plaza, and the lectern plaque at the redwood, painted as the game
  paints them. The forest export writes their places and text.
- **Forest Viewer: textured forest floor and brick.** The ground is a
  photographed forest floor at its true size with its normal map (Poly
  Haven, from the local cache, or the game's own copy), and the roads,
  rings and plazas are the game's brick.
- **Forest Viewer: sky, moon and stars.** The game's sky dome, sun disc
  and moon (its map, phase and earthshine) and the Yale Bright Star
  catalog's stars, for the export's time. At night the moon lights the
  forest and casts ray-traced shadows, and the exposure rises a little.
- **Forest Viewer: grass tufts and rocks.** The game's floor litter, in the
  same places and colors. The grass sways in the wind; the rocks cast
  ray-traced shadows.
- **The native forest is part of the app's package.** The Forest Viewer's
  renderer, cart and tour are now the `NativeForest` target of
  `GutenbergKGKit`. The viewer is a shell over it.
  `make mac-archive` and `make mac-dev` stage the forest's data in the Mac
  app. `make viewer-fonts` is gone; the sign fonts are in the package.
- **Forest export: conifer and maple colors.** The export gave every
  species the season's broadleaf palette and dropped conifer needles with
  the season's density. It now picks colors as `Trees.tsx` does: evergreen
  needles all year, a species' own season colors, the shifted palette for
  the rest.
- **Forest Viewer: keys no longer stick.** A key let go while the window
  was not in front, or while Command was down, kept the camera moving.
  The viewer now lets go of every key when the window loses focus or
  Command is pressed, as the game does on blur, and Esc stops everything.
- **Forest Viewer: gentler wind.** The leaf wind blows at 0.6 of the game's
  strength by default; `--wind S` sets it, 1 for the game's.
- **Forest Viewer: controls.** W A S D walk level, so looking up or down no
  longer slows you across the ground. A trackpad's two-finger scroll turns
  the camera instead of quietly changing speed; `-` and `=` or a mouse wheel
  change speed, and the title shows it.

---

_Full changelog: [CHANGELOG.md](CHANGELOG.md)_
