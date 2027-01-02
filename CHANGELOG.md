# Changelog

All notable changes to The Knowledge Press are documented here. Entries
before 1.23.0 are in the
[gutenberg_kg changelog](https://github.com/Flux-Frontiers/gutenberg_kg/blob/main/CHANGELOG.md),
where this code lived until September 2026.

Format follows [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

---

## [Unreleased]

### Added

- **Rain, snow and thunderstorms.** With Weather on, showers now come under
  heavy cloud and fall as snow in winter. The sky goes gray, the crowns keep
  the rain off the ground beneath them, and the heaviest rain brings
  lightning and thunder: one flash at most every 5 seconds. The Metal
  forest's storm sky is dark, drifting cloud that the lightning lights up,
  and its heavy rain and snow are much denser than the web's. With Dim
  Flashing Lights on in the app, or Reduce Motion on in a browser, there is
  no flash or bolt and the sky only brightens gently; with the forest's
  motion off nothing lights up. The thunder rolls either way. Both forests have the same weather at the same moment. The web
  forest also shows splashes and ripples on the paving, which Metal does not
  yet. The web rain, snow, bolts and sounds use
  [AllWeatherJS](https://github.com/maxliebscher/AllWeatherJS) (MIT).
- **Clouds, in the web forest.** A new **Clouds** setting, off to begin with,
  swaps the plain sky for drifting, lit clouds (AllWeatherJS). They cost
  frame rate, most on a phone. The setting is hidden where the browser
  cannot draw them.
- **The drone show.** After dark at the landing field, **Watch the drone
  show** sends up 1,127 lit drones that form Gutenberg, an open book whose
  leaves turn, and the Flame of Knowledge, signed GBS '64, with a score made
  in the app. It plays once, in the web forest and in Metal, and puts the sky
  back afterward. With Reduce Motion on, the camera holds still.
  `knowledgepress://drones` opens it on an iPhone or iPad, and
  `?drones` loops it in a browser.
- **The Myths of the North American Indians**, by Lewis Spence, in world
  literature, with a note that it is a 1914 retelling. The forest has 266
  trees. Its grove keeps its size, so nothing else moves, and the drone show's
  camera climbs a little sooner to clear the trees.

## [2.3.0] - 2026-12-29

### Added

- **The Apocrypha (King James Version).** The 15 books between the Testaments
  in the 1611 Bible, in the same verse format. The forest has 265 trees.

### Removed

- **The Quran (Rodwell translation).** The edition mixes the translator's
  preface and notes with the verses, and search and answers gave them as the
  book's own text. Its grove keeps its size, so the other groves, the exhibits
  and the drone's path stay where they were.

### Changed

- The forest catalog follows the corpus: Evelyn's, Pepys's and Boswell's trees
  no longer count the editors' notes.

## [2.2.1] - 2026-12-25

### Changed

- **Four diary questions on the empty chat.** They replace "descriptions of
  the Great Fire of London": the on-device model answers a question that
  names the diarist, and lists dates for a bare topic.

### Fixed

- **A saved "Worker parity" choice no longer spoils on-device answers.** The
  Instructions setting is a test control, and a phone that had it on kept
  getting day lists with copied labels after the instructions were rewritten.
  Only a development build now offers the choice; the App Store app always
  uses Guide, whatever was saved.
- **On-device answers know a diary passage's date.** The model was given each
  passage's genre, author and title but not its date, so it could say that no
  date was given for the coronation of Charles II with the entry for 23 April
  1661 in front of it. The date is now in the passage's label, as it already
  is in answers from a worker. This covers Private Cloud Compute too.
- **On-device answers read more of a diary.** At most two passages from one
  diary reached the model, so a question about Pepys was answered from about
  500 characters. A diary day may now send four passages; a book still
  sends two.
- **A question that names a diarist searches that diary without the name.**
  A diarist never writes their own name, so "Pepys" matched the editor's
  notes. With one diarist named, only that diary is searched.
- **A question that names a diarist is answered from the diary.** In the
  whole library, books took three to six of the ten passages sent for a
  question about Pepys or Evelyn. Now only the diary is searched, unless it
  has nothing. Boswell also wrote a book in the library, so a question
  about him still searches the books.
- **On-device answers answer the question.** With dated passages in date
  order the model recited them one date at a time, and often copied a
  passage's label into the answer. Its instructions now ask for a direct
  answer first, details gathered by subject, and no labels, and for dates
  only when the reader asks when.
- **A worker answer no longer fails on a model the server has dropped.** The
  model list was read only when the engine or provider was picked, so after a
  worker restart or a renamed model the app could send a name that no longer
  exists. The list is now read again before each worker answer.
- **A long diary day reads in order.** Part 10 of a day came before part 2.
- **On-device answers read diary passages in date order.** In search order
  the model answered from the first day it read: asked for the coronation of
  Charles II, it began with an anniversary in 1663. Books keep their places.

## [2.2.0] - 2026-12-22

### Added

- **The Cyberwing has a sound.** Its engines whine over a low thrum and a
  rush of air, louder and brighter as it comes near. The pitch rises as it
  approaches and falls as it goes. On a landing the engines spool down to an
  idle on the pad, a soft thump marks the touchdown, and a clunk and a
  two-note chime mark the crate being set down. The engines spool up again
  for lift-off. It is synthesized, with no recordings, and follows the forest's
  sound settings, silent mode and a speaking voice, as the birds do. In the web
  and native forests.

### Changed

- **The library has its missing text back.** Short lines such as "So to
  supper, prayers, and bed", most of them in the plays and the diaries, had
  been left out of the passages, and so had the diaries' footnotes and the
  openings of Evelyn's and Boswell's. 60 diary entries that had been merged into
  another day or dropped are back on their own dates. The four diaries go from
  27,442 passages to 34,747, so their trees carry more leaves. In the apps
  and the web forest.
- **Searching the web forest no longer stutters.** Each letter typed in the
  search box rewrote every leaf and every bark color in the forest. The
  shaders now read one small mark per tree instead, so a letter holds the page
  for about 4 ms, down from 26 ms at Medium leaves and 76 ms at
  Ultra on an M4 Pro. The forest looks the same. Web forest only.
- **Leaves facing the sun are green, not nearly white.** Around midday the
  leaves take less of the direct sun, in the web and native forests, and
  summer's two palest greens are deeper. Moonlight, lamps and a low sun light
  them as before.
- **Pictures are rewritten by the answer model.** With Worker answers, the
  model chosen in the Model picker now also turns the answer into the picture
  prompt. Before, the rewrite always used the worker's default model.
- **A bigger Cyberwing.** The clipper is now 25 m long with a 20 m wingspan,
  up from 14 m, so it reads as a craft next to the grove signposts. On the
  landing pad its nose and wings reach past the pad's edge, and its crate is
  set down 13.5 m from the pad's center, clear of the wing. The airship
  crosses 40 m over the redwood instead of 35 m, to stay above it. In the web
  and native forests.
- **Leaf litter lasts all autumn.** The fallen leaves no longer thin away
  over autumn's last three weeks. Every fallen leaf lies on the ground until
  the December solstice, and winter clears them all at once, as before. In
  the web and native forests.
- **The Wayfarer's Wheel is an exhibit.** It is first in the Exhibits list in
  Browse, and picking it flies down onto its table. The C key and the camera
  button no longer stop there: they step through four views, from god's eye
  back to the cart. In the web and native forests.
- **Trees light when you stop by them.** At night the nearest book tree lights
  only once the cart has almost stopped, from 20 m and fully within 10 m.
  Before, tree after tree lit from 32 m as the cart drove the ring. In the web
  and native forests.

### Fixed

- **Clean curbs.** On the native forest, curbs seen at a low angle no longer
  show dark triangles: a stone's far side was painting over its top. Where an
  exhibit's spur meets its ring road and its plaza, the square corners are now
  rounded on a 3 m curve, curbed all the way round. In the web and native
  forests.
- **Rounded corners at every plaza.** Where the ring road runs through a
  grove stop and where each spoke reaches the hub, the square corners are now
  rounded on 3 m curves, as a spur's are. On the ring the curves follow its
  bend, so they meet its curb smoothly. The rounded paving now reaches a little
  under the roads it joins, so no hairline of snow shows between them in
  winter. In the web and native forests.
- **No more speckled snow.** In the Metal forest, single dark pixels no longer
  sparkle over the snow at dawn and dusk. At the Best level, the sky shading
  of snow now looks 5 m around instead of 100 m, and at every level snow lies
  smoother over the litter beneath it.
- **White snow in the web forest.** The web forest's winter ground was
  green-gray, because its floor photo kept its own colors under the snow's
  gray. It now takes only the photo's light and dark, with a quarter of its
  bumps, as the Metal forest does. iPhone and the browser.

### Security

- **vite 8.3.7** (was 8.3.4) for a critical advisory against 8.3.0-8.3.6:
  anyone on the network could run code on a Mac with the dev server open to
  it, as `npm run dev` did until now. The floor in `web/package.json` is now
  `^8.3.7`. Its bundler moves with it (rolldown 1.2.19, postcss 8.5.35).
  Run `npm ci` in `web/` in every checkout. The built forest is not affected.
- **The web dev server answers this computer only.** `npm run dev` and
  `make web-dev` no longer listen on the network. To try the forest on a phone
  or iPad, use `npm run dev:lan` or `make web-dev-lan`.

## [2.1.0] - 2026-12-14

### Added

- **Hear the fireworks with the sounds off.** When a New Year's show or the
  redwood's lighting starts with the forest's sounds off or silent mode on, a
  button offers the sounds for the show. They play until it is over, at the
  quiet level if they were off, and the settings stay as they were. In the web
  forest and the Metal forest.

- **Leaf fall.** Through autumn the broadleaf trees lose their leaves day by
  day, from a full canopy at the September equinox to winter's bare wood at
  the December solstice, so winter no longer arrives in one step. South of the
  equator the fall comes half a year later. Fallen leaves lie under their trees
  in their autumn colors, drifting farther the higher they fell from, and thin
  away over autumn's last three weeks, gone by the solstice. The floor
  takes their colors under each grove, red under the maples and gold under the
  ginkgos, past where the leaves themselves are drawn. Fallen leaves are drawn out to
  70 m and shrink away over the last 20 m, so no patch of them pops in. In
  the native forest the leaf-litter floor fades in as they come down. Evergreens keep
  their needles. Forest
  Viewer takes `--leaf-fall P` (0 to 1) for a fixed stage of the fall.

- **The Cyberwing.** An Art Techno clipper, about every five minutes, crosses the sky
  over the forest, high enough to clear the trees and the redwood. One flight in
  four lands on the Landing Field, leaves a crate of books at the foot of the
  ramp, turns and flies off. The crate stays for about a minute. When the
  visitor event has the Landing Field, and over the holidays (December 25
  through January 2), when the New Year's fireworks start there, it only
  passes over. The flights follow
  the clock, so the web forest, the Mac and a filmed shot show the same ones.
  `?flyover=T` starts the web forest's flights at T seconds; the first flight is at 512 s and the first landing at 1010 s.
- **The Book Courier and the Mooring Mast.** A new exhibit, the Mooring
  Mast, stands all year at the forest's edge, where a spoke road is carried
  on past the outermost ring: the Gilded Spire, about 21 m tall, with a red
  light at its top that blinks at night, and its
  own plaque.
  An Art Techno airship, the Book Courier, crosses the forest high over the
  redwood in about seven slots of ten (one every 10 to 15 minutes). Its
  lights follow an airship's in the UK Rules of the Air: at night a steady
  white nose light, red to port, green to starboard and white at the stern,
  and day and night a flashing red anti-collision light on its upper tail
  fin. In the
  new airship event it instead comes in from outside the forest, moors
  nose first at the mast, rides there a minute while a crate of books
  comes down beside it, backs off, climbs over the mast and crosses the
  forest over the redwood, every five minutes. No
  dates are booked: `?event=airship` stages it on the web,
  `-ForestAirship YES` in a debug app, and `--airship` in the Forest
  Viewer. The Curator quest now counts 11 plaques. It adds 1.3 MB of
  models.
- **Courier, an eighth achievement.** Click or tap a delivery crate, the
  Cyberwing's at the Landing Field or the airship's at the Mooring Mast,
  from within 30 m to catch it: the crate goes and a book you have not
  pressed opens in the reader, with its tree's card up. Catching one is
  bronze, pressing a book a crate brought is silver, and five such books
  are gold. The press list marks delivered books and lists the ones not
  pressed yet first. On the web and in the native forest; saves keep a new
  `deliveries` list.
- **Curbs on every road.** Pale stone curbs, 22 cm wide with sloped sides,
  line both edges of every road, round each junction's corners and ring
  each plaza, and open where roads join, so the paving reads at dusk and
  under cloud as well as at noon. They are scenery: the cart drives over
  them. On the web and in the native forest.
- **Forest Viewer: a movie maker.** `make cinema` opens a map to draw a camera
  path on, a timeline to shape and preview it, and settings for the light,
  season, weather and movie. It films the path to an MP4 with every leaf drawn
  and real motion blur, or a time-lapse from one spot. It is a developer tool and does not ship in the app.
- **`make cinema` and `make viewer-run` export the forest themselves** when the
  export is missing or older than its sources, into `app/ForestViewer/build/forest`.
- **`make viewer-install`** puts Forest Viewer in `~/Applications`, with the forest
  inside it, and a shortcut on the Desktop. A double-click opens the movie maker.
- **Forest Viewer: About and Help.** About Forest Viewer, in the app menu, shows
  the version, the copyright and the credits for the photos and fonts. Help >
  Forest Viewer Help (Cmd-?) opens a window with the five steps of making a movie
  and every key. Both are in the viewer's window and the movie maker's.
- **`make viewer-dmg`** writes that app into a disk image,
  `app/ForestViewer/build/ForestViewer.dmg`, for another Mac. A new workflow,
  Forest Viewer (`viewer.yml`), builds the image on GitHub and keeps it as the
  run's artifact. It runs on a pull request that changes the viewer and, once
  it is on `main`, by hand. The image is signed ad hoc and is not notarized.
- **`make viewer-sign`** writes the same image with the app and the image
  signed with your Developer ID, on a Mac that has the certificate. Nothing
  is uploaded to Apple; the image is not notarized.
- **Make targets that build the forest fetch what they need:** web's packages when
  they are missing or out of date, and the floor photos when they are missing.
- **The Mac's forest on iPad.** An iPad with 8 GB of memory or more now draws
  the forest with Metal, as the Mac does, in place of the web one. Your left
  thumb drives and another finger looks around. Tap to pick a book tree, and
  pinch to zoom the view from above. An attached keyboard works as on the Mac,
  and the Controls panel lists the touches. iPhones and other iPads keep the web
  forest.
- **The New Year's link plays its show in the iPad's new forest** too:
  `knowledgepress://newyears` opens it at the landing field, with the sky turned
  to night.
- **The web forest's minimap can be turned off,** on iPhone and in a browser:
  **Minimap** in the three-dot menu, as on the iPad and Mac. The choice is kept
  between visits.

### Changed

- **Forest sounds is a slider in the Metal forest,** 0 to 100% in steps of
  5, as in the web forest, in place of Off, Quiet, Medium and Loud. A level
  saved before keeps its place: Quiet is 25%, Medium 50%, Loud 100%.
- **The forest's sounds follow the ear on their slider,** in both forests:
  the level is squared, so 25% is about 12 dB quieter than before and the
  low end of the slider is truly quiet. 100% is as loud as it was.

- **Browse has an Exhibits tab.** The exhibits used to head the Groves
  list; now Groves lists only the groves, and Exhibits, or X, lists the
  exhibits. In the web forest and the Metal forest.

- **The New Year's show and the redwood's lighting no longer turn silent
  mode off.** They offer their sounds instead.

- **Winter keeps 5% of the broadleaf leaves**, down from 10%.
- **The road curbs are a shade darker all year, and grayer in winter**, so they no longer
  glare against the snow.
- **A grove's dot on the minimap jumps to the grove's marker** instead of
  listing its books, in the web forest and the apps.
- **Seven groves grow new trees, and every grove now changes with the
  seasons.** Science fiction is a ginkgo (was silver fir), natural history a
  European larch (was Douglas fir), ancient-classical a common fig and sacred
  texts a London plane (both were stone pine), horror a copper beech and
  German literature a European beech (both were blackthorn). Spanish
  literature, one tree, is a fig too (was London plane). The ginkgo turns
  clear yellow, the larch amber and the beech copper in autumn; the copper
  beech is red in spring and wine purple in summer. All five shed for winter,
  in the web forest and the Metal one. Groves stand where they stood, within
  0.4 m, and exhibits have not moved.
- **Botanist gold needs twelve kinds of tree, up from eleven.** Horror and
  German literature shared the blackthorn and now grow a tree each, so gold
  needs a pressed book from both. Books already pressed count for their
  grove's new tree.
- **Bark is easier to see in the Metal forest** on the Mac and iPad. By day,
  the shaded side of a book tree's trunk, limbs and twigs gets more light, in
  every season and under cloud; before, it was close to black. Leaves, the
  ground, its shadows and the night are unchanged.
- **The iPad app opens at full width,** with the sidebar hidden until you tap
  its button. Chat, Browse and Forest are in the bar at the bottom and New chat
  is in the toolbar, so the sidebar no longer repeats them. The forest always
  opens at full width.
- **The About screens show the build number** after the version. The native
  forest's own About page now shows both, at the top.
- **The forest's start screen on the Mac** shades only the text, not its two
  buttons.

### Fixed

- **A key held in the Mac's forest or the Forest Viewer can no longer keep moving
  the camera after it is let go.** If the key's release never arrives, the forest
  asks macOS whether the key is still down and lets go of it.
- **Clouds hide the stars in the Metal forest** on the Mac and iPad. Stars,
  planets and meteors used to shine through the clouds on a cloudy night.

## [2.0.2] - 2026-12-08

### Added

- **Holiday lights on the redwood,** after dark from December 25 through
  January 2: a string along every book's limb, its grove's color and gold by
  turns, with the sunburst at the top. They dim for the New Year's drop and come
  back from the bottom up.
- **The lighting on December 25.** Your first ride after dark opens at the
  landing field with the forest dark. Lights run up the redwood and its sunburst
  comes on. Then a shell goes up from every battery round the forest at once, and
  the book trees light from the forest's edge in.
- **The holidays in the forest,** December 25 through January 2: it opens in
  winter everywhere, and after dark all 265 book trees are lit, in their grove's
  color and gold. They dim for the New Year's drop, and the great shell's gold
  lights them again as it lands. Pick another season and the lights go off.
- **The new year lights up on the redwood at midnight.** An Art Techno sunburst
  comes down the tree through New Year's Eve's last ten seconds and lights the
  year on its trunk. The view goes up to the top, and a great shell bursts over it.
- **A link to the New Year's fireworks,** on iPhone and iPad:
  `knowledgepress://newyears` opens the forest at the landing field and plays a
  show at once, on any day. By day the forest's sky goes to night for it. It is
  the link for the App Store's New Year's event.

### Changed

- **The forest on iPhone and iPad reads in your downloaded voices.** Books,
  moots and the tour are now spoken by the app, with the voices Browse uses, so
  Aaron reads Twain there too. The web forest in a browser is unchanged.
- **One voice at a time in the app.** Reading that starts in the forest pauses
  Browse's, and going on in Browse stops the forest's and pauses a moot.
- **Daniel reads British men** in the app, and translated ones, once his
  Enhanced or Premium copy is downloaded. Jamie's Premium copy used to win.
- **Books are read a little more slowly by default,** at 0.80×, not 0.95×. A
  speed already saved is kept until you reset settings.
- **The forest's Reset settings, in the app, also resets the reading voice and
  speed** that Browse and the Mac's forest use.
- **The forest's sounds stop while a voice speaks,** and come back after. They
  used to play on quietly, and on an iPhone they made the voice clip.
- **A book's title has room on a phone.** In the forest's reader the buttons
  now sit above it, not beside it, where they squeezed it to a word a line.
- **The forest's sounds start quieter,** at 25%, not 50%; on the Mac that is
  Quiet. A level already saved is kept until you reset settings.
- **New Year's Eve's hourly fireworks are shorter:** about 20 seconds, not 40.
- **The midnight fireworks start at the landing field,** wherever you were, and
  last about a minute after the great shell.
- **The forest's sounds are much quieter:** the crickets, frogs, birds, dawn
  chorus, wind, owl and woodpecker each play at a quarter of their old level. The
  volume setting works as before.
- **The lighting and the midnight show clear the air.** They set fog to its
  thinnest (off on the Mac) and turn off random weather and Silent mode, and the
  settings stay that way.

### Fixed

- **The books in your press can be seen on a phone again.** The achievements
  filled the Press tab and left the list no room. "N collected of 265" now
  opens the books on a page of their own, to open or jump to.

## [2.0.1] - 2026-12-08

### Added

- **How to download better voices,** under Reading aloud in the app's Settings:
  where to find them and which to get. On the Mac a button opens the system's
  Read & Speak settings.

### Changed

- **A book read aloud keeps its author's accent.** With no American man's voice
  installed, Twain was read by a British man. An American woman's voice reads
  him now, and a man's does once one is downloaded. Both forests and Browse.
- **British authors get an English voice before a Scottish one** in the app.
  With both installed, Fiona read Austen ahead of Kate and Serena.
- **Translated authors are read in a British voice,** not in your device's
  accent: Homer, Plato, Dante, Tolstoy. In books and in moots, in both forests
  and Browse.
- **Reading aloud can go slower.** The speed now starts at 0.10×, not 0.80×, in
  the app and the web forest.

## [2.0.0] - 2026-12-08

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

## [1.61.0] - 2026-12-01

### Added

- **Noon: the sun straight overhead.** A seventh step on the forest's
  clock, after Day. Day shows your place's own noon sun, which in winter
  stands low (about 28 degrees up in December at 40 N). Noon looks up from
  the latitude the sun is over that day, so the sun is overhead and shadows
  fall under the crowns whatever the season. It starts at the same moment
  as Day and runs on at real speed. `?time=noon` works for shots.
- **A tenth species: the sugar maple** (*Acer saccharum*), New England's
  tree, for the American literature grove, which grew horse chestnut with
  English literature and Biography.
  - **Habit:** a broad oval crown on a straight trunk.
  - **Leaf:** the classic five-lobed maple leaf.
  - **Bark:** grey, flaking plates (ambientCG Bark 011, CC0).
  - **Colour:** the first species with its own season colours
    (`Species.seasonFoliage`): scarlet, orange and gold in autumn.
  - **Layout:** the grove keeps the chestnut grove's size, so no exhibit
    moves.
  - **Botanist:** a Botanist gold earned with nine kinds of tree shows as
    silver until books from the new groves are pressed. Books already
    pressed from American literature now count as maple, not chestnut.
- **An eleventh species: the Douglas fir** (*Pseudotsuga menziesii*), for
  the natural history grove, which grew silver fir with science fiction. It
  is named for David Douglas, the Scottish naturalist.
  - **Habit:** a tall, dark, clean trunk under a narrow, open cone on one
    leader, its limbs dipping at the ends.
  - **Leaf:** short, blunt needles set all round the twig.
  - **Bark:** thick and deeply furrowed (Poly Haven `pine_bark`, CC0).
  - **Layout:** the grove keeps its size, so no exhibit moves.
  - **Botanist:** the forest now has eleven kinds of tree. Natural-history
    books already pressed now count as Douglas fir, not silver fir.
- **Leaf test checks the faces.** `tests/trees.test.mjs` asked that 70% of
  leaf tips point above the horizontal on eight books, all of one species.
  It now checks the faces as drawn on every book: none may face the ground,
  and at least 60% must lie within 45 degrees of the sky (the lowest book
  today has 61%). A blade can hang tip-down and still face the sky.
- **Species parity test.** `tests/species.test.mjs` checks every species'
  habit against kg_utils' `viz3d.SPECIES` (fixture
  `tests/fixtures/species_table.json`, written by kg_utils'
  `scripts/species_table.py`).
- **Genre and leaf parity test.** A second test checks the genre map and
  every leaf outline against gutenberg_kg (fixture
  `tests/fixtures/forest_table.json`, written by gutenberg_kg's
  `scripts/forest_table.py`). `GENRE_SPECIES` is now exported, and gains
  `poetry: "willow"` to match gutenberg_kg; no genre in the corpus uses it
  yet.
- **Text size on the Mac.** Settings has a Text size choice (Default,
  Large, Larger, Largest) that scales the text in chat, Browse and
  Settings. macOS ignores SwiftUI's Dynamic Type, so every text style now
  goes through one helper (`TextScale.swift`) that sizes it from AppKit's
  point size; on iPhone and iPad the same helper keeps Dynamic Type.
- **The forest reader starts at the system text size.** On a touch device
  with no saved size, the reader picks small to larger from iOS's Text Size
  setting. A size chosen with A- or A+ is kept as before.

### Changed

- **The forest's worker keeps no second copy.** The worker that grows the
  forest now hands its arrays to the page. Before, the page got a copy and
  the worker kept its own for the whole session. The arrays are 56 MB at
  High leaves on a touch device, 64 MB at Ultra there, and 81 MB at Ultra
  in the Mac app. Nothing looks different.

### Fixed

- **Quest banner level with the query field.** On a desktop and the Mac
  app, the bottom-left banner (quest hint or book card) now sits on the
  same line as the query field, 2.25rem up, instead of 0.75rem lower.
  Touch layouts are unchanged.
- **Grove name under the minimap readable by day.** The selected grove's
  name was muted blue-grey text straight on the sky; it now sits on a
  backing in the full text color, and the "Tap a grove" hint gets the same
  backing.

## [1.60.0] - 2026-11-25

1.60 marks forest sounds and bookmarks; there are no 1.52-1.59 releases.

### Added

- **The Spirit of Gutenberg**, a new exhibit: an Art Techno statue of the
  printer lifting one piece of type like a rising sun, its face a grid of
  pixels, 8.5 m tall like the Flame of Knowledge, floodlit to the top at
  night. It joins the timeline at 1455, the year of his Bible. The mesh is
  `web/public/models/spirit_of_gutenberg.glb` (40k triangles, WebP
  textures, meshopt-compressed geometry, 864 KB). It takes a glade of its
  own, so no other exhibit moves. Its plaque counts toward Curator, so a
  forest that had every plaque read drops from gold to silver until this
  one is read.

- **Eight more quests.** A full cart, Three tragedies, Lovecraft country,
  Barsoom, Extraordinary voyages, A Russian winter, Founding papers and
  Every grove join the first five, for thirteen. A forest that showed
  "quests complete" now shows 5/13; the five already done stay done.

- **Fifty-eight more lines for the launch splash**, for 78 in all: opening
  lines from Treasure Island to the Tao Te Ching, plus a few famous lines
  from further in, such as Yorick. Each is word for word from the corpus
  edition.

- **Time presets run on.** Dawn, Day, Dusk, Twilight and Night now start
  the sky at that hour and let it run at real speed, so picking Dusk brings
  the dark on over the next hour. The clock shows the forest's time. The
  fly-in, the UFO cam and the tree portraits still hold their hour.

- **Dusk sounds like dusk.** As the sun goes down the day birds settle and
  the crickets and frogs start while it is still light, instead of the
  full daytime mix until dark.

- **Forest sounds.** Recorded nature loops follow the sky and the season:
  crickets and frogs come up at dusk, a dawn chorus with the sunrise,
  birdsong by day with a lull around midday, and wind under it all. Winter nights are wind and owls,
  and an owl or a woodpecker calls now and then from somewhere in the
  trees. Everything quiets while a voice reads aloud and stops while the
  forest is hidden or in silent mode, and the wind is silent while Wind &
  gentle cart motion is off. A Forest sounds slider in Settings, under
  Environment, sets the volume or turns them off. The recordings are CC0, from Freesound;
  `web/public/sounds/CREDITS.md` lists each one.

- **Bookmarks and Continue reading.** A book's chapter list opens with
  Continue reading, which goes back to the chapter and paragraph you left,
  and a Bookmarks section. The bookmark button in the reader marks the
  paragraph at the top of the page, or unmarks it; swipe or right-click a
  bookmark to remove it. Reopening the chapter you left also opens at your
  place. The forest's reader remembers the paragraph you scrolled to, not
  only the one a voice was reading, and has its own bookmark button and a
  Bookmarks menu under the chapter menu. Kept on this device only.

- **A Flux-Frontiers fleet mark.** The Forest logo's book tree inside its
  two ring roads, redrawn in the fleet's Art Techno style, with the tagline
  GENRES . BOOKS . PASSAGES. It names the project wherever the fleet's
  other marks appear; the app icon, the press seal and the README's lockup
  are unchanged. `scripts/build_logo.py` draws the mark, a 64 px icon and a
  banner as SVG under `assets/` and writes the PNGs.

- **Three new achievement tracks.** Night Owl (press or read 1, 5 and 15
  books at night), Botanist (press books from 3, 6 and every kind of tree
  in the forest) and Moot-goer (watch 1, 2 and 5 moots) join Wayfarer,
  Explorer, Reader and Curator on the Press tab, each in bronze, silver
  and gold. Night Owl and Moot-goer start counting with this version;
  Botanist counts the books already in your press. Start over clears them.

- **Night lighting in the forest.** After dusk the Corpus Redwood is
  floodlit to its top, trunk and crown, brightest at the root flare, and
  its light cuts through part of the night fog so it reads from across the
  forest. The book tree nearest the cart, within about 32 m, fades on in
  warm light as you ride up to it (fully lit within 16 m) and fades off as
  you leave; another tree takes over only when it is clearly nearer. Both
  are glows in the existing shaders, not added lights, so the frame costs
  about the same. Tree portraits (`?shot=`) also take `time=night`.

### Changed

- **The quest count reads plainly.** The top bar says "3/13 quests" while
  quests remain and "quests complete" once every quest is done, instead of
  a bare count such as "5/5", which read like the fifth quest of five.

- **Ride the ring sits level with the search bar.** On a Mac or a desktop
  browser at least 768 px wide, the button now lines up with the search bar
  along the bottom edge, at the same 44 px height as the other HUD buttons,
  instead of floating small above the bottom row. Narrower windows, and
  god's eye with the timeline open, keep it higher so it clears the search
  bar and the timeline panel.
- **The web forest loads its libraries as separate files.** three.js and
  the other libraries (React, react-three-fiber, zustand, lucide) now build
  into their own chunks, beside the forest's own code, so a release that
  changes only the forest leaves them cached for a returning visitor. The
  forest's own code is 630 kB (221 kB gzipped); it was one 1.78 MB file. The
  build no longer warns about chunk size: the limit is 1000 kB, since
  three.js alone is about 790 kB.
- **Catalog refreshed for four books whose chapters were fixed.**
  gutenberg_kg #278 turned plain-text chapter lines into headings in *At the
  Earth's Core*, *The Great God Pan*, *The Food of the Gods* and *Second
  Treatise of Government*, and the corpus was rebuilt. Their chunk counts
  move by one to four (*At the Earth's Core* 646 to 650) and two excerpts
  change. The web books (`web/public/books`, not tracked) were re-exported
  the same day.

### Fixed

- **Dawn, Day and Dusk no longer depend on the device's time zone.** The
  presets looked for sunrise and sunset in the device's calendar day. Where
  the device's zone and the forest's place were several hours apart, that
  day could hold no sunset, and Dusk showed noon. They now search the
  place's own solar day, as do Twilight and Night. With the zone and the
  place in agreement the presets move by a few minutes at most.

- **No more groves popping in through the fog.** The forest no longer hides
  the groves the fog has swallowed. They still showed as shapes against the
  sky, so they popped in as the fog thinned or the cart came near; now
  every grove is always drawn, on the Mac, iPad and iPhone alike.

- **Firs and pines keep their needles.** The season set every tree's leaf
  colours and how many leaves show, so in autumn the conifers turned orange
  and gold and lost 30 percent of their needles, and in winter all but 10
  percent, which left the Science Fiction, Natural History, Ancient Classical
  and Sacred Texts groves looking dead. Species now carry an `evergreen` flag
  (fir and pine); evergreens draw every needle in a dark green that is fresher
  in spring and frosted in winter, as the Corpus Redwood already did.
- **The fir's lowest limbs no longer lie on the ground.** Its clear bole was
  10 percent of the tree and its leaves sat below their section tips, so the
  lowest, widest tier grew a long limb that sagged to the grass and, carrying
  the tips around it, grew nearly as thick as the trunk. The fir now clears 16
  percent of its height and lifts its sprays slightly. The exhibits, which keep
  clear of crowns, stay exactly where they were.

## [1.51.1] - 2026-11-17

### Changed

- **The on-device image rewrite prompt matches the worker's new one.**
  `SynthesisPrompt.imageRewriteInstructions` mirrors kgmodule-utils'
  `_IMAGE_REWRITE_SYSTEM`, which now asks for an accurate scene: the end of
  the moment, a person turned into something shown only as what they became,
  the narrator in the scene, everyone clothed, and no lettering.

## [1.51.0] - 2026-11-17

### Added

- **What's new, after an update.** The first launch of a newer version on
  iPhone, iPad or Mac shows that release's notes in a sheet once the splash
  clears. A fresh install shows nothing; nor does the first update to this
  version, which has no earlier launch to compare against.
- **The web forest says when it is out of date.** A page left open in a tab
  checks the published `version.json` when the tab comes back into view, at
  most every ten minutes, and offers a reload when a newer version is out.
  The app's own forest never shows it.

### Changed

- **The canopy follows the season.** Spring shows half the leaves the leaf
  setting allows, summer all of them, autumn 70%, and winter is bare wood as
  before. Spring and autumn draw fewer leaves, so they run faster too.
- **Twice the leaves in the Mac app.** Every leaf level doubles there: Ultra
  hangs two leaves per chunk, the second beside the first on the same twig.
  Phones, iPads and the web forest in any browser keep their levels.
- **Two resets: Reset settings and Start over.** Reset all settings is now
  Reset settings and keeps everything earned, your place in each book among
  it (that was saved with the settings and lost on a reset). It also brings
  back a dismissed quest hint and turns clean view and the timeline off.
  Start over, below it, erases progress on the device: the press, visited
  groves, quests, achievements and the Wheel's studs, places in books and
  saved moots, and lets the visitor's landing play again. Settings are kept.
- **The season is back in the ... menu**, stepping Spring, Summer, Autumn,
  Winter, and is gone from the settings window, where the dialog hid what
  changed.

### Fixed

- **A chat saved as the app opens stays in the sidebar.** Listing the saved
  chats rewrites their index, and a listing that ran beside a save could write
  the older list last, so the chat stayed on disk but dropped off the sidebar
  until the next save. The store now takes one lock across reads and writes.
  This was also the occasional App CI failure in the relaunch test.
- **No white flash before the forest.** The page painted white until its
  stylesheet loaded, a Mac's web view painted white until the page's first
  frame, and the forest faded in before it had drawn, which Safari on an
  iPad can show as a white sheet. The page is dark from its first paint and
  the forest fades in only once it has drawn.
- **The cart's wheels sit on the paving.** The cart rode at the forest
  floor's height, so its wheels sank 3.5 to 6 cm into the roads, plazas and
  compass rose laid over it. It now rides on whatever is under it, easing up
  a curb over a few frames.
- **The cart's front wheels turn, on axles.** Only the rear wheels spun; the
  small front pair stood still as the cart rolled. Each pair now turns on an
  iron axle, the front faster for its smaller wheels.
- **Home leaves the Wayfarer's Wheel's view and god's eye.** Home, or a jump
  to an exhibit, from either view moved the cart but kept the camera where it
  was. It now goes back to the cart's view it was in before; from god's eye
  the camera dives down to it.
- **A quest says when it is done, with fireworks.** Finishing one
  (switching to winter for Bare wood, say) used to only drop its hint. Three
  shells now burst in the sky ahead, and a toast names it and the count,
  "Quest done · Bare wood · 5 of 5".
- **A quest stays done.** Bare wood counted only while it was winter, so
  going back to autumn took 5 of 5 back to 4 of 5. Done quests are now saved
  and kept; Start over clears them.

## [1.50.0] - 2026-11-16

1.50 marks reading aloud and achievements; there are no 1.42-1.49 releases.

### Added

- **A view of the Wayfarer's Wheel.** The camera button (and C) gains a
  fifth view, after God's eye: down on the Wheel at a slant,
  north up, the table filling the screen. Driving off returns to the cart's
  view. The views now step In the cart, Behind the cart, High view, God's
  eye, the Wheel, and round again.
- **The Wayfarer's Wheel has a card.** Beside the table, or looking down on
  it, a card shows its level and this ride's progress, with a button that
  opens the full plaque and map. It takes the redwood's card's place there.
- **The Wheel's studs grow.** Each grove's stud rises and widens a little
  with every visit to the grove (driving in, or a stop on the ring) and every
  opening of one of its books, up to a pin about a hand high. The studs are
  shaded enamel pegs now, not flat glowing discs, and the plaque's key shows
  each grove's count. The save keeps the counts.
- **Achievements.** Four tracks, each bronze, silver and gold: Wayfarer
  (ride the whole ring home to the redwood; three rides; a ride in every
  season), Explorer (groves visited), Reader (books pressed) and Curator
  (exhibit plaques read). The Press tab lists them with what the next level
  asks; a card, and with narration on a spoken line, marks each level.
- **The Wayfarer's Wheel.** A bronze table on the hub plaza, in the widest
  gap between spokes: the forest's roads in relief, true to north, with a
  stud per grove that lights as the ring stops there, a gold pin for a whole
  ride, and a rim in the Wayfarer level's metal. Built for phones: no
  textures, one merged bronze mesh and two instanced stud meshes. Tap it for
  its plaque.
- **The ring remembers where you got to.** The groves stopped at on the lap
  under way are saved, so a ride broken off, or cut short by a reload, picks
  up where it left off and stops only at the rest.
- **The ring roads on the minimap.** Both rings are drawn under the groves
  and exhibits, brighter while riding the ring.
- **Twilight.** A new time of day between dusk and night: the sun 4° below
  the horizon, the stars out, the sky still lit. It picks this evening's or
  tomorrow morning's twilight, whichever has the moon higher, and sits in the
  time-of-day cycle after dusk.
- **A drone's fly-in: `?flyin`.** From beyond the forest's edge, low over the
  crowns and down the spoke road toward the redwood's plaque, round the
  redwood, and out onto the start screen's own slow circle, so it ends on the
  view the app opens with. Every leaf, shadows and the undergrowth on;
  `&time=dawn|dusk|twilight|night`.
- **Ride the visitor's craft: `?ufocam`.** The landing starts as soon as you
  press Start, wherever you are, and the camera rides under the craft's belly:
  looking ahead and down along its path over the crowns, down onto the pad,
  then round to the art tree as it grows. It loops, runs in daylight (or
  `&time=dawn|dusk|night`), and works in every camera mode. The More menu
  offers it only while the visitor's in-app event is on (or with
  `?event=visitor`).
- **The forest in Blender** (`web/scripts/forest3d/`, tooling only). An
  exporter builds the forest from the game's own modules and writes its
  trees, leaves, corpus redwood, roads, plazas and grove grounds. A Blender
  script rebuilds them as a Cycles scene with leaves as geometry-node
  instances. The result renders as stills, or as Looking Glass quilts through
  quiltwright. One grove can be exported alone as a diorama for holograms.
  It can also light the forest with Blender's online Essentials HDRIs
  (sunrise, sunset, forest, night), and pave the roads with Essentials bricks.
  Time presets (noon, sunrise, sunset, night) come from the game's own sky
  model, and night renders the game's star catalog as the sky. A textured
  forest floor and scattered grass tufts cover the ground near the camera.
  The game's own grass tufts and rocks stand where the game puts them; their
  placement moved from Environment.tsx into forestFloor.ts so both share it.
- **The app's Browse reader reads chapters aloud.** A play button in the
  toolbar reads the chapter a paragraph at a time with the system's speech,
  tints the paragraph being read and keeps it in view, and goes on to the
  next chapter; tap a paragraph to read from there. Settings has a Reading
  aloud section with a voice and a speed. Starting it stops a book the
  forest is reading. The automatic voice matches the book's author, from the
  `gender` and `accent` gutenberg_kg 1.36.0 writes into `core.pack`; an
  older pack reads in the system voice. The reader now sets chapters as the
  forest does (paragraphs, verse lines, italics, small notes and captions):
  `ChapterBlocks` is the Swift twin of the forest's block model, held to the
  same fixtures, and the two agree on all 54,444 chapters.
- **A night-sky splash with a book's first line.** The launch splash is a
  starry night (twinkling unless Reduce Motion is on) with the logo, the
  name, and the opening line of one of twenty corpus books, word for word
  as the corpus holds it, a different one each launch. It stays long
  enough to read the line, 6 to 10 seconds; a tap skips it.
- **The forest reader reads books aloud.** A play button (or Space) reads
  the chapter a paragraph at a time in the device's own voices, tints the
  paragraph being read and keeps it in view, and goes on to the next chapter.
  Tap a paragraph to read from there. The voice matches the author (Austen
  British and female, Twain American and male), from a `voice` the catalog
  now carries for 252 of 265 books. Settings adds a Reading voice and a
  Reading speed. The book remembers the paragraph for next time. On iPhone
  and iPad a reading stops when the screen locks and picks up that paragraph
  again on return.
- **Keep listening after the book closes.** The reading goes on while you
  drive, with a strip above the book cards to pause it, stop it or open the
  book again. While a book is read, the ring tour shows its cards but does
  not read them aloud; once the book stops, the tour speaks again if
  **Read each grove aloud on the ring** is on. A moot pauses the book, and
  the book goes on from the same paragraph when the moot closes.
- **Shots from the menu.** The app has no address bar, so the More menu
  starts the drone's fly-in to the redwood. **Ride the visitor's craft** is
  offered there only while the visitor's in-app event is on. In a shot the
  menu offers **End the shot** instead.

### Changed

- **The forest floor is photographed ground.** The flat canvas speckle is
  replaced by Poly Haven's forrest_ground_01 (CC0), a 2 m square of grass,
  twigs and leaf litter, repeated at its true size. Its average color is the
  old one's, so every season keeps its color.
- **The forest reader sets books as books.** Prose fills the page as
  paragraphs instead of keeping the printed edition's short lines; verse and
  plays keep their lines, with a hanging indent where one wraps. `_word_`
  shows as italics, footnote marks as small raised numbers, footnotes and
  sidenotes small and gray, and illustration tags as captions. The rule that
  unwraps prose is the app reader's, ported to TypeScript and held to it by
  fixtures both test suites read; the two agree on all 54,444 chapters of the
  corpus.
- **The forest reader has a text size control**: four steps, saved.
- **A tree's card shows its year and chunk count on every screen**, beside
  the author: "Herman Melville · 1851 · 2,922 chunks". The count was a faint
  line hidden on phones, next to the trunk radius, which is gone.
- **Shadows across the whole forest on a Mac.** A Mac or desktop that takes
  an 8192 map now shadows every grove from one fixed map 310 m each way,
  instead of 120 m round the cart.
- **Shadows fade in on iPhone and iPad.** The shadow map follows the cart,
  60 m each way on 2048, and every shadow fades out over the outer quarter
  of the map, so groves ease into shadow as the cart nears them instead of
  switching on at the edge. A shot (`?flyin`, `?ufocam`) takes the shadow
  map with its camera.
- **Photo bark on the corpus redwood.** Poly Haven's metasequoia_bark (CC0),
  repeated at its true 1.94 m size, replaces the drawn bark.

### Fixed

- **A ride finishes the ring it is on.** A ride set off, or picked up,
  partway round a ring used to leave for the other ring and come back later
  for the groves behind it. It now carries on round its own ring until every
  grove there is seen, then takes the spoke to the other ring, then goes home.
- **The Wayfarer's Wheel stands on the compass rose's paper**, 7.1 m out
  between two wind points, instead of on a dark point where it was hard to see.
  Its roads are gilt, bright against the bronze, and a lamp on a post at its
  north edge lights the map after dark. Tapped, its plaque now carries a flat
  map of the ring: a numbered stud per grove, in its color once this ride has
  stopped there, with a key to the numbers in the ride's order.
- **A phone reload puts you back in the forest.** When iOS kills the page for
  memory, the app reloads it, and the reload used to land on the start screen,
  as if the forest had quit mid-ride. The rider's place, and whether they were
  riding the ring, is now kept for the session, so the reload resumes there.
  Exit clears it, and a fresh launch still opens on the start screen.
- **The minimap's arrow stays on top.** On a phone's smaller map the ring
  passes about 3 px from each exhibit's diamond, and the cart's arrow slid
  under each one as it rode by, so the markers seemed to flash. The arrow now
  draws over every marker, and the diamonds are a little smaller on a phone.
- **Riding the ring from a grove no longer drives into trees.** The tour
  used to steer straight for the nearest road and ground against any trunk
  in the way, sometimes for good. It now backs off the tree it is parked
  at, turns in place to face the way out, and follows a path round the
  trunks to the road (leadIn.ts), at a steady pace while among the trees.
- **No white flash at launch.** The iOS launch screen is now the splash's
  night color, and the splash is opaque from its first frame.
- **The app icon shows on the splash and in About again.** It was looked
  up outside the folder the package bundles it in.

## [1.41.0] - 2026-11-11

### Added

- **The timeline grows the corpus redwood.** At each year the redwood
  regrows from the books standing then, so its limbs and plaque match the
  forest shown. Its height is the full redwood's times the square root of
  the shown share of the corpus, so it starts as a sapling (about 8 m with
  the Bible alone) and ends at full size.
- **The timeline watches from the opening shot.** While it is open, the
  camera circles the redwood as the start screen does, pulled back so the
  full-grown crown stays in frame. It cuts to the circle and back to the
  cart rather than gliding, which could pass through the trunk. In god's
  eye the timeline keeps the overhead view, with its bar moved to the
  bottom-right corner so the whole ring shows.
- **The timeline opens in clean view**: no minimap or buttons, only its bar.
  Closing it puts the view back as it was.
- **Look around in the timeline's circle**: drag or the arrow keys swing the
  camera round the redwood and tilt it, and it stays where you leave it. On
  touch the bar sits level with the stick, beside it.
- **No drive stick in god's eye** on touch: the cart is not driven from there.
- **God's-eye grove names are tidier**: "Literature" is shortened to "Lit.",
  and American Lit., Russian Lit. and Ancient & Classical sit just past
  their groves' north edge instead of over the middle.
- **Dawn and dusk cast clear shadows**: low-sun shadows fade between 5 and 2
  degrees instead of 8 and 3, about three quarters strength at dawn.
- **Exhibits arrive on the timeline in their own year**: the armillary
  sundial about 255 BC, Kepler 1596, the weather mast 1846, Savonius 1922,
  Darrieus 1931, Double Helix 1953, the Flame of Knowledge 1964, the helical
  rotor 1995. Each year is a slider stop of its own. The landing field
  stands throughout.
- **The Landing Field**, a new exhibit: a raised pad in an open glade, kept
  for in-app events. It is placed after the other exhibits, so they keep
  their glades.
- **The visitor event** (`web/src/game/events.ts`), staged on the landing
  field during a booked window, or now with `?event=visitor`. An Art Techno
  craft, 17 m across, flies in above the redwood and comes down over the pad
  on three legs. It opens an iris and lowers a lift. A faceless sentinel
  steps off, then a cart rolls out and plants a seed, and an Art Techno tree
  grows, routed like a circuit board at 0 and 45 degrees, while the cart
  comes round to stand beside the sentinel. While the rider sits still, the
  camera follows the landing in clean view. The craft hums (WebAudio, no
  files), glowing traces light its underside, one light under it shows the
  pad, and a meteor swarm falls from five radiants. Everything is built in
  code, with no models or textures, and it adds about 19 KB to the forest's
  script. No dates are booked yet.
- **Timeline: grow the forest by date.** "Timeline" in the HUD menu opens a
  bar in the search's place with a slider over every year a work appeared
  (1000 BC to 1931), play and pause, and running totals of works,
  groves and chunks. Trees whose year has not come are hidden on the GPU
  (a per-vertex year and one uniform), with their shadows; the layout never
  moves. Hidden trees do not block the cart, pop up cards, answer taps or
  searches. The slider steps by year, not by time, so the empty centuries
  before 1500 take little of its travel.
- **Every book in the forest catalog has a literary year.** `Book.year` is
  the year the work was first published, performed or, for ancient and sacred
  texts, composed; negative years are BC. It comes from gutenberg_kg's
  `corpus/pub_dates.tsv` through `gutenkg export-web-catalog`, and is the data
  for the timeline.
- **`web/scripts/profile.mjs`** measures where the forest's frame goes:
  triangles, draw calls and render time per camera view and leaf level, with
  and without the leaves, and the shadow pass on its own. It runs in headless
  Chromium with software WebGL, so its times compare cases rather than predict
  a device; its counts are exact. `?profile` hands it the renderer.
- **R opens the book** in the reader: the tree whose card is showing, or
  else the nearest tree within reach. The card's button reads **Open the book
  · R**, and the key lists in About, the start screen and the guide include it.
- **Pan in god's eye.** Drag with the mouse or one finger to move the map,
  the ground following the pointer; two fingers pan as they pinch. How far
  the view can pan grows as it zooms in, so all the way out it stays over the
  hub. A drag that ends over a tree does not open its card.
- **Reset all settings**, at the bottom of Settings, puts search, synthesis
  and illustrations back to their defaults and clears the worker address. The
  corpus scope, the answer engine and your conversations are kept.

### Changed

- **Book trees differ more in height.** A power law, `6 * (chunks / 52) **
  0.274` capped at 30 m, replaces `1.7 * log2(1 + chunks)` capped at 22 m:
  the smallest book stands 6 m, the median 13.6 m, the largest 30 m, and
  the middle half of the books now spans 4.8 m instead of 3.2 m.
- **The iPad's forest fills the screen.** The bar of sidebar, Delete and New
  chat buttons along the top is hidden while the Forest is showing; the
  Chat, Browse and Forest bar at the bottom stays.
- **Fly there lands behind the cart**, where the pressed books show over the
  tailboard, rather than in whichever ground view was used last. Riding the
  ring from god's eye still lands in that view.
- **God's eye draws fewer, larger leaves.** Far groves there now thin too, but
  each leaf kept is enlarged so the crown covers as much, which the ground's
  thinning by count alone cannot do from above: past 45 m a grove draws a share
  falling as 1 / distance², each leaf scaled by 1 / sqrt(share), down to a ninth
  of them at three times their size. It eases in from the ground's thinning
  between 25 and 90 m above the crowns, so a dive to the cart and the climb
  back land without a change. At Ultra god's eye drew 13.0M triangles, 11.3M
  of them leaves; it now draws about 3M. The technique is Solstice's, after
  Unreal's Nanite foliage
  ([SamG-Coder/solstice](https://github.com/SamG-Coder/solstice), MIT).
- **On touch screens the shadow map is redrawn only when it is stale.** It was
  drawn every frame; now every other frame while the cart moves, every fourth
  at rest in the wind, at once when the sun moves, and otherwise about twice a
  second. Macs and desktops still draw it every frame, so there shadows are
  simply on or off, and they reach 120 m from the cart on a 4096 map instead
  of 40 m on 2048, so a grove's shadows no longer appear as the cart nears it.
  On every screen its camera sits on whole shadow texels, so
  shadow edges keep still as the cart drives. Also after Solstice, which
  redraws a shadow cascade only when its view changes.
- **`?nolod`** turns both off, to compare.
- **No minimap in god's eye**, which is already the map. It comes back once
  a dive from god's eye has landed.
- **Fly there no longer flashes the book's title** as the dive starts. The
  book's card still opens on landing.
- **The card's Read into the press button is called Press the book.**
- **The touch Read button is called Press**, after what it does: it reads the
  nearest tree into the press. Beside a tree already in the press it says
  **Read** and opens the book in the reader.
- **On an upright phone the search bar sits right of the stick**, just above
  the Guided tour button, instead of across the middle of the view. The book
  card drops to just above the stick.
- **Settings sections fold.** Search, Worker, Synthesis, Illustrations and
  Corpus information open and close from their headings. Search starts open,
  the others closed, and the app remembers which you left open.
- **About links to the Knowledge Press guide**, with a credit line to
  GutenbergKG's docs, in place of the GutenbergKG repository.
- **The list of chats is called Conversations**, and **Delete all
  conversations** moved from Settings to the bottom of that list.
- **Far groves draw fewer leaves on touch screens.** Past 60 m from a grove's
  edge its leaves thin as 1 / distance, down to 15 percent, and the shadow
  pass thins with them. An iPad mini (A20 Pro) at Clear fog, Ultra and
  shadows on goes from 23 to 60 fps. Macs and desktops draw every leaf near
  the ground; god's eye thins on every screen, as above.
- **Touch screens start at High leaf complexity**, not Low.
- **The start screen draws at 30 fps.** Its slow circle round the redwood
  drew every display frame; it now draws on demand at 30 fps, which halves
  the GPU's load there on an iPad mini (52 to 26 percent). Play, the
  timeline and god's eye still draw every frame.
- **The app icon's press seal is larger**: scaled 1.25 times about the
  center, its rim's radius goes from 347 to 434 px on the 1024 grid. The
  1024 master, the splash copy and the apple-touch-icon match, and so do the
  sibling `KP-*.icon` files.
- **Start driving and Guided tour wait for the forest's first frame**, which
  uploads the geometry and compiles the shaders, instead of enabling on the
  forest's data and stalling on the press.

### Fixed

- **On-device answers use the window the model reports when you ask.** The
  budget was sized once, when the engine was created; before the model had
  loaded the OS could report 4,096 tokens on a device whose window is 8,192,
  and the smaller budget then held for the whole session, with shorter
  passages and a 4096 caption. It is now read at each question.
- **The start screen shows the redwood's whole crown.** Its circle now uses
  the timeline's 62 m radius and aim instead of 46 m, which cut off the top,
  and the day and night stills shown while the forest loads are re-captured
  at the new framing.
- **An exact phrase answers from the passage that holds it.** When a question
  is a phrase the corpus contains and the search by meaning missed it, the
  answer is written from the matching passages alone; the hit cards still
  show every result. "pillar of salt" answered from Genesis and then reported
  that passages from Kings and the Quran "do not mention a pillar of salt".
- **Ride the ring from god's eye** dives to the cart where it stands and then
  sets off, instead of riding the ring from above.
- **The cart's lantern no longer blinds at night.** Its glass glows a warm
  flame colour instead of clipping to white, and its light is a spot hung
  below the glass and aimed down the road, so the lamp's own cap and hook,
  which fill the view from the cart, stay dark.
- **The iPad's Chat, Browse and Forest bar is one capsule.** iPadOS 26 drew
  its own glass behind the segmented control, a little larger, so a second
  rounded edge showed around it.
- **`make ios-build` and `make ios-sim-build` stage the forest first**, so
  `ios-deploy-all`, `ios-push-all` and Simulator runs no longer bundle
  whatever web build was staged last.

## [1.40.0] - 2026-11-08

The Forest gets faster and tidier, saves the moots you hold, and the app gains
a new icon, an iPad bottom bar, and fixes for diaries, PDF sharing and follow-up
questions.

### Added

- **A new app icon.** `app/icon/AppIcon.icon`, an Icon Composer document,
  replaces the flat icon sets on iPhone, iPad and Mac. The seal's rim, ring,
  face and KP are separate layers, so the system draws them in its light, dark,
  clear and tinted styles. `make icons` now renders only the splash and web PNGs.
- **Chat, Browse and Forest from the bottom on iPad**, as the phone's tabs do,
  without opening the sidebar. Chat returns to the open conversation.
- **Live moots are kept.** A moot that finishes is saved on the device under
  **Your moots**, plays back with no worker, and can be deleted. One closed
  early is not saved.
- **Illustrations show their render time** under the picture, as answers show
  their synthesis time.
- **Anthropic as a worker provider.** Settings lists **Anthropic (cloud)** beside
  oMLX, Ollama and OpenAI, for a worker running gutenberg_kg 1.34.0 or later
  with an `ANTHROPIC_API_KEY`. The model list comes from the worker.

### Changed

- **The forest draws faster.** Fir, pine and oak leaves use far fewer triangles.
- **Shadows have their own setting, off by default.** It used to share a switch
  with the undergrowth; turning shadows off about doubled the frame rate on an
  iPad mini. When on, every shadow is drawn, on touch screens too. Undergrowth
  and wind stay on by default. Devices that had the old switch on start with
  shadows off.
- **A shorter top bar in the forest:** clean view, screenshot, the camera, home
  and Browse. The clock, silent mode, Moots, settings, About and Exit move to the
  three-dot menu, which now shows at every screen size. The camera button steps
  through the four views, in place of the row in Settings; the C key still works.
- **The forest's title card reads "Knowledge Press - *The Forest*".**
- **Touch screens:** Guided tour and Read sit side by side, centered on the
  search bar. On tablets the book and tour cards sit beside the drive stick,
  above the search bar. Clean view also hides the map, Guided tour and Read,
  leaving the drive stick.
- **God's eye starts from a clear view.** Switching to it closes the open cards.
  **Fly there** hides them during the flight and opens the tree's card on
  landing.
- **No worker is set by default.** The web forest no longer assumes
  `http://localhost:8000`, and **Hold a new moot** appears only once a worker is
  set. In the app, the forest uses the app's worker address, and **Reset all
  settings** clears it.
- **On-device answers use the window the device has.** Devices that report an
  8,192-token window (newer chips under iOS 27 and macOS 27) get passages twice
  as long. The model is also kept warm between questions.
- **Settings:** Worker sits under Answers, beside the engine that uses it, and
  Delete all conversations is last.

### Fixed

- **Pepys opens from the forest.** The reader built a diary entry by entry,
  three queries for each of Pepys's 3,358 days, and never finished. A diary now
  loads in one query: about 3 seconds for Pepys on a Mac.
- **A follow-up question stays in the conversation's scope**, after a suggested
  question, Ask about this book, or reopening the conversation. A new
  conversation returns to the scope chosen in the picker.
- **Share as PDF opens on a finished file.** On iPhone and iPad the share sheet
  half-drew while the PDF rendered; now a "Preparing PDF..." indicator shows,
  then the sheet opens.
- **The context window shows its real size.** The Answers section always said
  4,096 tokens; it now shows what the model reports.
- **In the forest on touch screens,** the drive stick and buttons no longer
  cover the reader or a plaque.
- **In the app's forest,** the user guide links open in the browser, and About
  no longer offers `?meteors=` links, since the app has no address bar.

## [1.34.1] - 2026-11-05

### Fixed

- **"Ask The Knowledge Press" works with Siri.** The Siri phrases were
  declared in the shared package, and Xcode registers App Shortcuts only
  from the app's own module, so no build since the shortcut was added
  offered it to Siri or listed it under App Shortcuts; only the bare action
  appeared in the Shortcuts editor. The phrases now live in the app target,
  on iPhone, iPad and Mac. The intent also started with its question set to
  an empty string, which counted as answered, so Siri never asked "What do
  you want to ask?" and the app dropped the empty question. It now starts
  unset, and Siri asks. When Siri launched the app from closed, the
  question also arrived before the app had opened its on-device corpus and
  failed with "Could not connect to the server"; it now waits for the
  corpus to open.

## [1.34.0] - 2026-11-05

### Added

- **Search Browse by title.** The Corpus list's search field, which found
  authors, now finds titles too: "raven" finds *The Raven and Other Poems*
  and "divine" both Divine Comedies. Matching authors come first; a
  **Titles** section follows with the other books whose title matches, by
  the same rule (each word typed begins a word of the title, ignoring case
  and accents).
- **Captioned App Store screenshots.** `make store-shots` sets each raw
  capture under its caption on the press's navy ground, at the exact store
  size for iPhone, iPad and Mac, opaque, with a contact sheet per device,
  and fails on a wrong size, an alpha channel or a missing caption.
  `docs/APP_STORE_LISTING.md` gains the nine-shot list for the Forest
  release, the promotional text and description section that go live with
  it, and the featuring nomination.

### Changed

- **Branded The Knowledge Press: The Forest.** With the Family and the
  Disulfides beside it, this edition names itself: the web forest's page
  title and start screen, the docs site, the README, and in the app the
  chat header, splash, About, sidebar and Mac window title. The Settings
  header, which still said GutenbergKG from the app's first build, says the
  same. The app's name
  on the home screen and in the stores stays The Knowledge Press.

- **Ask about this book asks that book.** The forest card's button used to
  scope the new chat to the book's genre, so the scope picker showed the
  genre and the answer could cite other books in it. It now scopes the chat
  to the book itself (`<genre>/<book>`, the key the worker already takes),
  the picker shows the book, and on-device retrieval searches only that
  book's passages, or a diary's.

- **The start screen's eyebrow says Flux Frontiers.** It read
  "GutenbergKG · Flux Frontiers", the last place the forest's own branding
  still named the indexer. About and the moot settings keep GutenbergKG
  where they mean the software.

### Fixed

- **The forest no longer stays zoomed and cropped on iPhone.** Tapping the
  forest's query field made iOS zoom the page in, since the field's text is
  under 16 px, and the app's web view cannot scroll, so the forest stayed
  cut off on both sides until it was reopened. The page's viewport now sets
  `maximum-scale=1`, which stops that zoom; Safari still lets a reader
  pinch-zoom the web forest.

## [1.33.0] - 2026-11-04

### Added

- **The forest is inside the app.** A **Forest** tab on iPhone, and **The
  forest** in the iPad and Mac sidebar, runs the same forest as the web
  site, offline. The build ships inside the app and is served from the
  bundle through a private `kp-forest://` scheme, and a tree's reader gets
  its chapters from the app's corpus packs, so every installed book can be
  read with the network off.
- **Tree buttons.** Each Browse row and each citation card in an answer has
  a **Tree** button that opens the forest beside that book's tree with its
  card open. When the forest is already open it moves there without
  reloading.
- **Ask about this book.** In the app, a tree's card has a button that
  starts a new chat scoped to the book's genre, with `In <book>, ` already
  typed for you to finish.

### Changed

- **The corpus grows to 265 works: 261 books and four diaries.** The forest catalog is regenerated
  from gutenberg_kg's ten-book batch: Gogol's *The Mantle, and Other
  Stories*, the letters of Lady Mary Wortley Montagu and of Charles Lamb,
  Chekhov's *Plays, Second Series*, Synge's *The Playboy of the Western
  World*, Poe's Raven Edition volumes 2-5, and Cicero's *De Officiis*.
  The app's Swift packs are re-exported from the same bundle.
- **Docs state the current count.** The forest guide, the web README and
  FEATURES, and the runbook's export sample said 253 or 241 books; they
  now say 261 books and four diaries.
- **Archives stage the forest.** `make ios-archive`, `make mac-archive` and
  `make mac-dev` build the web forest from the same checkout and copy it
  into the app, as they already did for the corpus. They need Node 22 and
  `make web-install`. `ios-check` and `mac-check` still build without it,
  and the tab then says how to stage it.
- **The iPhone and iPad app is on the App Store.** The README, the docs
  home, the app guide and the App Store listing link it beside the Mac App
  Store page, and the listing keeps the 1.32.0 What's New text.

### Removed

- **No more synthesis traces.** Each on-device answer used to write a JSON
  file of the exact prompt and completion to `Application Support/Diagnostics`,
  kept for a Foundation Models bug report to Apple. Apple never answered, so
  the app stops writing them, and the Settings caption that pointed at them
  is gone.

### Fixed

- **Plays and prose read as printed in Browse and the forest.** A play's
  speaker names keep their own lines ("DUNCAN." no longer runs on from the
  speech before it), now that gutenberg_kg builds the packs with doc-kg
  0.30.0, which keeps each chunk's source line breaks. And the reader joins
  two chunks with the whitespace the source has between them, read from the
  pack's new `gap_after` column. It used to put a blank line at every seam,
  so a paragraph or a verse line broke in the middle ("And choke their art."
  / "The merciless Macdonwald" is one line of *Macbeth*). A pack without the
  column reads as before.

## [1.32.0] - 2026-11-01

### Added

- **App: save an illustration.** A **Save Image** button under each
  rendered picture opens the share sheet: Save Image (Photos) and Save to
  Files on iPhone and iPad. The shared picture is titled with its question.
  On the Mac, **Save Image...** opens the Save panel, with **Share** beside
  it; the Mac app gains the user-selected-files sandbox entitlement.
- **App: re-render an illustration.** A **Re-render** button beside it,
  shown while the worker can draw, replaces the picture and its saved PNG.
- **App: export a chat as PDF.** The export button is now a menu with
  Markdown and PDF, shared as files so every share target is offered. On
  the Mac it also has Save as Markdown and Save as PDF through the Save
  panel. The PDF carries the same record as the Markdown file
  (question, provenance, answer, quoted passages) plus each turn's
  illustration, on US Letter in the US and A4 elsewhere. It is set in the
  house style: the brand lockup and app version at the head of page one,
  serif text with green accents, a running header, and numbered footers. The Markdown
  file notes each turn that has a picture and points to the PDF.
- **App: the unfolded iPhone Duo gets the sidebar layout.** The iOS app
  picks its layout by window width instead of device type: an unfolded Duo
  gets the iPad layout with the chat sidebar, its folded screen the phone
  layout, and an iPad in narrow Split View the phone layout too.
- **Forest: jump to a tree from the press.** Each entry in the Press tab
  has a **Tree** button in place of **Grove**: it puts the cart beside that
  book's tree with its card open, as the Books tab does. The Forest guide
  already described it this way.

### Changed

- **App: the rebuilt corpus, 255 books.** The apps ship packs exported on
  2026-11-01 from the rebuilt gutenberg_kg corpus, up from 253 books.
  Tolstoy's trilogy is now three books: Childhood, Boyhood and Youth. The
  embedder is unchanged, and the golden queries reproduce on device.
- **three.js r187.** `three` and `@types/three` move from 0.186 to 0.187.
  The forest stays on `WebGLRenderer`, so r187's new WebGPU drawing
  pipelines are not used.

- **App runbook: the Mac store build passes a clean install.** Installed
  from the Mac App Store on 2026-10-30, the shipped build found its bundled
  corpus. That closes the Mac item in the first-submission checklist, and
  the iPhone item now accepts a clean App Store install as well as
  TestFlight.
- **Forest: tap the redwood's sign to read it.** The sign at the corpus
  redwood opens at reading size, as an exhibit's plaque does. Tapping the
  tree, or B, still lists every book.
- **Forest: ? opens About at the key list.** The info button and the start
  screen still open About at the top.

### Fixed

- **Forest: the tour leaves a grove at a drive.** Started from a tree, the
  guided tour crawled toward the ring, held to the slow pace meant for
  drifting off the road, and then braked in the middle of the grove to
  face the grove's sign from ten meters off. It now drives to the ring at
  full tour speed, skips the stop for the grove it set out from, and pulls
  up at the next grove on the road. From 25 m out it reaches the ring in
  11 s, down from 23.

- **Forest: the cart fills from the front.** Pressed books stood first by the
  tailboard, where the tailboard hid them from the behind camera. Rows, flat
  stacks and the heap now start at the front board and fill back, so the
  first books are in view. A full cart looks the same as before.

- **Forest: a picked tree's card no longer hides the next tree's.** A card
  opened by clicking, searching or jumping stayed up until closed, so
  pulling up at another tree showed nothing new. Now, slowing at a
  different tree, away from the picked one, brings up that tree's card.
  A tree clicked while parked at another, or a jump that lands nearer a
  neighbor, keeps its card.

- **App Store link.** The README, the user guide's home and app Getting
  started pages, and the listing doc link to The Knowledge Press on the Mac
  App Store (Apple ID 6812116080). The iPhone and iPad app is in App Review.

### Removed

- **The notarized Developer ID Mac build.** `make mac-build`, `mac-verify`,
  `mac-notarize`, `mac-dmg`, `mac-notarize-dmg` and `mac-release` are gone.
  The Mac App Store is the only way the app reaches anyone else: the
  Developer ID build could not carry Private Cloud Compute, so it was a
  weaker app than the store build, and it was never published. The app
  runbook's section 7 now covers the signed dev build only.

## [1.31.0] - 2026-10-29

### Changed

- **The Mac app is approved for the Mac App Store.** App Review approved
  The Knowledge Press for macOS on 2026-10-28; the iPhone app is submitted
  and awaiting review. The app runbook's first-submission checklist records
  both, and checks off the store metadata and privacy URL that a submission
  requires.

- **Forest: rounded curbs at the crossings.** Where a spoke meets a ring,
  each corner is rounded by a 2 m curb in place of the 3 m paved disc that
  covered every crossing, so the roads read as one road bending; at the
  outer ring the spoke ends in a T and only its two inside corners are
  rounded. The tour's turns stay on the brick, tested wheel by wheel, and
  signposts keep 5 m from a crossing. Ported from The Family.

- **Forest: Empty the press.** A button at the bottom of the Press tab takes
  every book out of the press, after asking. **Reset all settings** no longer
  touches the press; the press and visited groves are progress, not settings.

- **App runbook: the worker is local-only by default.** gutenberg_kg's
  worker now answers only its own Mac; "iPhone cannot reach the worker"
  says to set `WORKER_BIND=0.0.0.0` for the phone, and why a
  `HANDLER_SECRET` would lock out a phone installed normally. The app
  guide's Settings page says the same under Worker.

### Added

- **A logo for the Forest.** `logo.svg`, at the top of `web/README.md`:
  a book grown as a tree inside the forest's ring roads, its leaves turning
  from spring to autumn, and an open book under the title. In the same style
  as The Disulfides' logo.

- **Hold a live moot in the Forest.** Moots gains "Hold a new moot": pick two
  books and a topic, and a local GutenbergKG worker (its new `moot_start`,
  `moot_turn` and `moot_stop` ops) makes each turn while you watch. The
  player shows the next book "thinking" and rings its tree, plays each turn
  as it lands, and asks for the next as soon as one arrives, so the worker
  makes it while the current one is read. Closing the moot ends it on the
  worker; a failed turn can be tried again. Settings gains a "Live moots"
  section for the worker's address (`http://localhost:8000` by default) and
  an optional token. Works from the dev server in Chrome and Safari, and
  from the published forest in Chrome once local network access is allowed.
- **A Moots page in the Forest guide.** `docs/forest/moots.md` covers opening
  and playing a moot, its controls, reading aloud and the author voices, what
  each browser offers, and where moots come from. Settings lists "Read moots
  aloud" and the two voice choices, and `web/README.md` mentions moots and
  lists `moots.ts` and `MootOverlay.tsx`.
- **A second moot: *Meditations* and *The Prince* on virtue.** Marcus
  Aurelius and Machiavelli, eight turns, each book in its author's voice,
  argued with fresh passages each turn and a shaped ending (gutenberg_kg's
  turn intents): it opens, asks, gives examples, concedes, and closes with
  what each takes from the other.
- **Moots: books that talk to each other.** In the Forest, a new Moots button
  (and a Moots item in the phone menu) lists saved moots: two books holding a
  conversation on a topic, each speaking only from its own text, written by
  gutenberg_kg's `gutenkg converse` and exported with
  `gutenkg export-web-moots` into `web/public/moots/`. Playing one opens an
  overlay styled like the Reader. Each turn is a speech bubble, the first
  book on the left in green and the second on the right in pink, with each
  book's name in its color, quotes in bold, citation tags dimmed and the
  cited passages underneath. The speaking tree is ringed in its color in the
  world. Lines are read aloud more slowly than grove narration, and the next
  turn follows when a line ends. Each book speaks in a voice matching its
  author, from the pack's `voice` (gender and accent, which gutenberg_kg
  looks up on Wikidata): a woman's book in a woman's voice, and the nearest
  accent the browser has (Twain gets an American man on Edge; Safari and
  Chrome have none built in, so a British one). Gender is a rule and accent
  a preference; voices that always speak come before optional downloads a
  browser may list without having; a translated author takes the system's
  accent. When both books need the same voice, the second speaks deeper.
  Nothing needs setting up: Settings gains "Read moots aloud" (on by
  default; the player's speaker button flips it, and off, turns advance at
  reading pace) and two optional voice choices, each "Automatic" until a
  listener picks one of the browser's English voices. A line that arrives
  before the browser has listed its voices waits for them instead of using
  the default voice.
- **The cart carries the press.** In the Forest, each book you press now rides
  in the lantern cart's bed, in its grove's color: an empty cart for a new
  player, standing rows, then flat stacks, then a heap over the side rails at
  a full press of 253. The load is one instanced mesh, so it adds one draw
  call at any count, and it stays under 1.2 m so the seat and behind cameras
  keep their view. The gallery's parked cart keeps its fixed cargo.

### Fixed

- **Forest: settings open at the top.** On a phone the settings card
  opened scrolled to its end, because it focused its "Back to the forest"
  button at the bottom. It now focuses the card itself and resets its
  scroll, again a frame later for iOS Safari. Ported from The Disulfides.

- **Back to the chat from Browse on Mac and iPad.** New chat was disabled
  while the current chat was empty, so on a fresh install, with no saved
  chats in the sidebar, Browse had no way back. It now stays enabled in
  Browse and returns to the chat without starting an empty one.
- **The Mac app starts with no worker address, and a cleared one stays
  cleared.** The Mac defaulted to `http://localhost:8000`, so on a Mac with
  no worker every answer showed "Cannot reach the worker", and clearing the
  field lasted only until the next launch because an empty stored value was
  read as never set. Every platform now starts empty, and an empty value is
  kept. `KGRAG_ENDPOINT` still sets the address for a launch from the shell.

### Security

- **Dependabot alerts cleared.** `source-map-js` 1.2.1 -> 1.2.2 in
  `web/package-lock.json` (a dev dependency of Vite and Tailwind; denial of
  service through crafted source-map offsets), and `mkdocs-material` 9.6.14
  -> 9.7.7 in `docs/requirements.txt` (DOM XSS in search suggestions).
- **vite 8.3.4** (was 8.3.0) for three advisories against 8.3.0-8.3.2,
  published after the entry above; the floor in `web/package.json` is now
  `^8.3.4`. Its bundler moves with it (rolldown 1.2.14, postcss 8.5.31).

## [1.30.0] - 2026-10-14

### Added

- **The planets.** Mercury, Venus, Mars, Jupiter and Saturn stand among the
  stars where they are tonight, steady points a little larger than the
  brightest stars, in their own tints. Positions from JPL's approximate
  Keplerian elements (Standish), magnitudes from Mallama and Hilton (2018);
  a test checks them against JPL Horizons. Ported from the Art Techno plaza.
- **About, with tonight's sky.** The ? key, the info button in the bar (on a
  phone, the three-dot menu), or About on the start screen opens a page on
  what the forest is, which species grows each genre, the sky, every
  control, and how it was made. Its Tonight's sky section gives the moon's
  phase and the next full and new moon, the meteor showers active and
  coming up, the planets up tonight with their rising, setting and highest
  points, where to find Polaris, and a **Use my location** button.
- **`?meteors=10`.** A number alone multiplies tonight's whole meteor sky,
  sporadics and every shower in season; `?meteors=perseids:20` still pins
  one shower to its peak.

### Changed

- **A new start screen over the live forest.** While the forest grows, a
  still of it shows, by day or by night as your sky is now; then the live
  forest fades in behind the title in today's season and sky, the camera
  circling the redwood, lifted at night so the dark does not read as black. The title, a one-line introduction, **Start driving**, **Guided
  tour** and **About** sit bottom-left over a dark gradient, after the Art
  Techno plaza's start. The long description and the key boxes moved to
  About; a row of keys stays on desktop, one line on touch screens.
  **Exit**, the last button in the bar (on a phone, in the three-dot menu),
  goes back to it: panels shut, a tour ended, the camera circling again.
- **The season and the clock set themselves.** Each visit opens in the
  season of the date where you are (astronomical seasons, flipped south of
  the equator) and on the Live clock. The season buttons on the start screen
  and down the right of the desktop view are gone; settings and the clock
  button still change either until you reload.
  Neither is saved any more.
- **Drag to look.** A mouse or one-finger drag anywhere on the forest looks
  around, with no button to hold. The sideways look eases back to straight
  ahead when you let go, as the arrows do, and the tilt stays. A drag that
  ends over a signpost or the redwood does not click it. Off in god's eye.
  On touch screens this replaces the right-hand look stick.
- **Twilight and the moon in the star field.** The faint stars go first as
  the sky brightens, so dusk and dawn show only the brightest, and the moon's
  disc hides the stars and planets behind it.
- **Less over the forest on touch screens.** The Ride the ring button is
  gone on touch, where the Guided tour button rides the ring; it stays on
  desktop. The keyboard hints are
  hidden on touch too.
- **A one-row top bar on phones.** In portrait the button row wrapped three
  deep and ran under the minimap. The bar now holds home, **Browse** and a
  three-dot menu with the clock, silent mode, screenshot, clean view and
  settings; from 640 px up every button stays in the bar. The minimap sits
  under the bar instead of at a fixed offset, so the buttons cannot cover it.
- **One Browse panel.** The grove atlas, the book list and the press are now
  the Groves, Books and Press tabs of one panel, opened by **Browse** or by
  G, B and L as before. The Browse button shows the press count.
  The atlas's own Home and Ride the ring buttons are gone; the bar and the
  tour button already have them.
- **The behind-the-cart camera tilts up a little on a portrait screen.**
  Looking level, a tall screen was half road and cart; it now rests about
  8° up, so the cart sits at the bottom edge and more of the forest ahead
  shows. The look stick still tilts from there.

### Fixed

- **Stuck touch sticks.** When iOS swallowed a stick's release (a touch
  taken over by an edge swipe, the app backgrounded), the cart kept driving
  and the stick ignored new touches. A new touch now always takes the stick,
  and the owning finger lifting anywhere, every finger lifting, or the page
  losing focus releases it.
- **Phone landscape layout.** On a phone on its side the book card was
  stacked above the controls and rode up over the top bar. It now sits on
  the left above the drive stick, without its excerpt, and the search field
  sits on the bottom edge between the sticks.

## [1.29.0] - 2026-10-05

### Added

- **Meteors and the major meteor showers.** The night sky shows sporadic
  meteors and, in season, the ten major annual showers, from Quadrantids to
  Ursids, at the rates a dark sky would show: each shower's rate follows
  its activity profile around the peak and the height of its radiant, and
  its meteors fan out from the radiant's true place among the stars. Fast
  meteors are brief and greenish, slow ones linger and run yellow. They
  dim with twilight, fog and cloud as the stars do. `?meteors=perseids`
  pins a shower to its peak and `?meteors=perseids:20` multiplies its rate.
- **God's eye zooms, and flies down to a tree.** The mouse wheel or a
  two-finger pinch zooms toward the point under the cursor or between the
  fingers, from the whole forest down to about one grove. Grove names float
  over each grove in this view only. A tree's card gains **Fly there**: the
  cart is set down at the tree and the camera dives from overhead to the
  camera you were using before god's eye, in about two and a half seconds.
- **An armillary sundial**, an eighth exhibit: a brass equatorial ring dial
  built for 39° N. Its rod points at the celestial pole (true north, 39° up),
  the hour ring stands square to it with IV to VIII engraved inside, and a
  horizon ring carries the compass points. The rod's shadow on the ring is
  computed from the sky's own sun, so it reads local solar time through the
  day and thins away at the equinoxes as a real ring dial's does. It is drawn
  only with the sun up and fades under fog and cloud.
- **A compass rose** inlaid in the hub plaza around the corpus redwood:
  sixteen points radiating from the trunk, a degree bezel, north in red. Its
  north is the forest's north.
- **An app guide** for the iPhone, iPad and Mac app, beside the forest guide:
  getting started on each device, asking a question and choosing a scope,
  reading an answer and its sources, the answer engines, Browse, chats and
  export, every setting, what leaves the device, and troubleshooting. It
  replaces "Inside the app" as the app section's front door; that page and
  the store listing move to a Reference tab.
- **A book gallery** in the user guide: sixteen trees, from Pepys's diary to
  *A Modest Proposal*, each photographed alone from the same distance with
  the cart beside it for scale, with what to notice and a link into the
  forest beside it. `web/scripts/gallery.mjs` (`make docs-gallery`) renders
  the pictures from the forest's `?shot=<slug>` mode.
- **Link to a tree.** `?tree=<slug>`, for example `?tree=hamlet`, starts the
  drive beside that book's tree with its card open and the lantern trail
  pointing at it. The start screen names the tree. An unknown slug is
  ignored.
- **A user guide for the forest**, built from `docs/` with mkdocs-material
  and published beside the forest at
  [knowledge_press/docs](https://flux-frontiers.github.io/knowledge_press/docs/):
  getting started and the controls, what the trees and groves mean, driving
  and the tour, reading and the press, finding books, the sky and weather,
  every setting, and troubleshooting. The start screen and the settings link
  to it. `make docs` builds it locally; the Web workflow builds it with
  `--strict`, so a broken link fails the build.
- **A look stick on touch.** The right-hand strip that only tilted is now a
  full round stick like the drive stick: up and down tilt and hold, left and
  right look around and ease back to ahead on release, as the arrow keys do.
- **Genre marks.** A round mark on the paved stop ahead of each grove, on
  the press seal's construction: the grove's color in the band, the cream
  rule, and a glyph for the genre in the ink disc, its top toward the grove.
  Twenty glyphs, a sternwheeler for American literature to Yorick for
  Shakespeare. The same glyph stands beside each genre in the book list and
  the atlas, in place of the colored dot.
- **The species under each genre in the book list**, common and Latin
  names, so the list says what the trees are.
- **Arrow keys in the reader.** Left and Right turn to the previous or next
  chapter; Up and Down scroll the page.
- **Reset all settings** (Pause, at the bottom). Puts the preferences, season
  and clock back as on a first visit, clears the books you have pressed, and
  forgets the ring tour's welcome, so the next tour gives it in full again.
  It asks first. The groves visited are kept.
- **A real night sky in the web forest.** The 750 random points are replaced
  by the 5,080 stars of magnitude 6 or brighter in the Yale Bright Star
  Catalogue. One matrix (precession, sidereal time, latitude) puts them where
  they stand for the sky's clock and place, the same math that places the sun
  and moon. Size follows magnitude and color follows B-V, and stars fade
  toward the horizon. `web/scripts/build-stars.mjs` regenerates the catalog
  from VizieR.
- **Random weather** (Settings, Environment; off by default). Morning fog
  that builds and burns off, from mist to pea soup, rolled per 12 minutes of
  wall-clock time and likeliest when the sky is at dawn. Fog color, the sky,
  sun strength, shadows and stars follow it. `?weather=clear`, `clouds`,
  `mist`, `fog` or `soup` pins it for testing.
- **A welcome for the ring tour.** The first tour on a device opens with a
  short greeting, a line on how the forest is made, and how to take over;
  later tours say a line. It shows as a caption and is read aloud when
  narration is on. The tour also says when it has been round every grove and
  says goodbye when you take the wheel. The copy is a set of named variables
  in `tourScript.ts`.

### Changed

- **The guided tour ends at the redwood.** After the last grove it says so,
  drives back in along the spoke and pulls up at home facing the tree, and
  the cart is the rider's again. It used to go round the rings forever.
- **The tour sweeps onto the ring.** Riding out from the redwood, the cart
  used to crawl for some seconds before the first junction and turn sharply;
  the spoke now joins the ring by a curve, as the loop's other corners do.
- **Junction plazas are smaller**: 3 m, down from 6 m, just enough paving
  for the tour's turn.
- **A new lantern cart**: an oak book wagon with open rails, a row of books
  and a stack, tall spoked wheels, and a brass lantern on an iron hook, in
  place of the box cart. Same size, and the wheels now roll at the rate the
  ground passes under them.
- **The splash describes the species.** It no longer mentions space
  colonization; it says that each genre grows as a real species with that
  tree's bark, leaf and habit, and names four of the nine.
- **The Flame of Knowledge is dated 1964**, not "about 1964", on its plaque.
- **The touch Brake button is gone.** Letting go of the drive stick already
  stops the cart in about a second, and steering or reversing hops off the
  tour. Space and the gamepad's left trigger still brake.

### Fixed

- **App docs say which commands run in `gutenberg_kg`.** `app/RUNBOOK.md`,
  `app/README.md` and `app/ios/README.md` still read as if the apps lived in
  `gutenberg_kg`: `gutenkg export-swift`, `make up` and `bundles/` paths were
  given "from the repo root". They now name the `gutenberg_kg` checkout, the
  golden-gate and corpus-copy commands use `../gutenberg_kg/bundles/...`, and
  the iPhone README's INSTALLATION.md link, which pointed at a file this repo
  does not have, goes to gutenberg_kg's copy.
- **Version comments name the check that exists.** Both `project.yml` files
  and `AppVersion.swift` said the app version tracks gutenberg-kg's and that
  `tests/test_app_version.py` enforces it. That test left with the split; the
  sites are kept in step by `scripts/check_version.py`.
- **Go to the grove no longer leaves a lantern trail behind.** The jump lands
  on the grove's stop, which is outside its radius, and the trail only
  cleared once the cart was inside the grove, so it led you back to where you
  had started. A jump now selects nothing, and a trail clears on reaching the
  stop.
- **The forest has PNG icons beside its SVG favicon**: a 32 px favicon for
  browsers that skip an SVG icon, and a 180 px `apple-touch-icon` for iOS
  home-screen bookmarks. Without them those kept showing the old tree icon.
  `make icons` renders both from the seal.
- **The opening screen scrolls, so Start driving is always reachable.** The
  start screen sat inside an `overflow-hidden`, `touch-action: none` shell
  with no scroller of its own, so on a short window or a phone the button
  fell below the fold and could not be reached. The screen is now its own
  vertical scroller.
- **The ring tour is heard on iPhone and iPad.** Safari ignores speech until
  the page has spoken once from a tap, and the tour narrates from the render
  loop, so with narration on the tour was silent. The first tap, click or key
  press anywhere now speaks one silent utterance to open the gate, and
  turning narration on does it again, and the utterance being spoken is now
  kept referenced, since Safari can drop one nothing points to. Speech is
  also muted by Silent Mode, unlike video, so an iPad with narration on that
  says nothing may just be muted.
- **Console warning about `PCFSoftShadowMap`.** The canvas asked for a shadow
  type three r186 removed; it now asks for the one that replaced it.

## [1.28.1] - 2026-09-29

### Fixed

- **Render is only offered when the worker can draw.** The button was always
  enabled, but rendering goes through the worker, which most readers do not
  have. It is now hidden when no worker address is set, and disabled with a
  reason and a Retry button when the worker is unreachable or reports no
  image backend. The check runs at launch, when the app returns to the
  foreground, when the address changes, and after a render fails on the
  network. It waits 5 seconds, not 60. A worker too old to report image
  backends keeps Render enabled.
- **The iPhone and iPad app lists all four orientations.** The iOS target
  declared Portrait, Landscape Left and Landscape Right and left out
  Portrait Upside Down, which iPad multitasking requires. App Store Connect
  rejected the first delivery of 1.28.0 (build 720) with error 90474 until
  it was added.
- **The privacy manifests are well-formed XML.** A comment in
  `PrivacyInfo.xcprivacy` contained a double hyphen, which XML forbids;
  `plutil` accepted it, but App Store Connect rejected build 720 with
  ITMS-91056. The comments are gone from the iOS and macOS manifests, and a
  pre-commit hook, `scripts/check_privacy_manifest.py`, now parses both
  strictly.

## [1.28.0] - 2026-09-28

### Added

- **The Flame of Knowledge**, a sculpture by George B. Suchanek, about 1964,
  scanned from his plaster model. It stands 8.5 m tall in polished silver,
  with its own reflection map, and its plaque tells its story. The web loads
  a geometry-only GLB (`web/public/models/flame_of_knowledge.glb`, 589 KB);
  the scan sources stay out of git.
- **Double Helix**, B-DNA on a spike, turning in the gusts: right-handed,
  10.5 base pairs a turn, the strands offset for the minor and major
  grooves, rungs in sequencing-trace colors. One strand spells KNOWLEDGE at
  two bits a base.
- **Weather Mast**: a cup anemometer, a vane and a wind sock that read the
  forest's own wind. The vane and sock follow a slowly veering heading about
  the axis the leaves sway on, and the sock lifts in the gusts.
- Each grove's signpost carries a plate naming its tree species, common and
  scientific.
- Signs are lit at night: gooseneck lamps over each grove signpost, exhibit
  plaque and the redwood's plaque, with the board washed brightest under the
  lamps and a pool of light on the ground. No real lights are added.
- A plan for press levels and a press reset, in `web/FEATURES.md`.

### Changed

- **Exhibits stand at the end of side spokes off the ring roads**, each on
  its own plaza, spread round the forest instead of bunched by the hub.
- The corpus redwood has its own bark, deep furrows between fibrous ridges
  at trunk scale, in place of fir bark tiled too small to read.
- The Flame, the helix and the Helical Rotor take a softer floodlight at
  night, fading up their height, so they no longer outshine the forest.

### Fixed

- The reader's book text is rebuilt from the corrected corpus: 25 books
  whose chapters are numbered with bare roman numerals (My Antonia, Tess,
  Candide, The Possessed, the Upanishads and others) now split at every
  chapter instead of running several together.

## [1.27.0] - 2026-09-28

### Added

- `scripts/synth_replay.py` and `scripts/make_tokenizer_fixture.py`, moved
  here from gutenberg_kg because they serve the app.

### Changed

- The README opens with the Knowledge Press lockup and names
  `gutenkg export-web-catalog` instead of the retired script.
- **The forest reads books without a worker, including on GitHub Pages.**
  Each book's chapters are a static `books/<slug>.json`, written by
  `gutenkg export-web-books` from the Swift packs (`make web-books`). The
  files are not in git: `make web-books-publish` uploads them as a tarball on
  a draft `book-text` release, and the Web and Release workflows unpack it
  into the build, so the Pages site and the release zip can both read. The
  reader fetches a book once and pages through its chapters locally. The
  `/worker` proxy and `WORKER_URL` are gone, and `docs/LOCAL_WORKER.md` is
  now `docs/BOOK_TEXT.md`.

## [1.26.0] - 2026-09-28

### Added

- **A brand folder, `assets/brand-system/`,** built around the press seal:
  the seal in full color and in one-color navy and cream, the name as a
  wordmark, horizontal and stacked lockups for light and dark grounds, the
  four colors in `colors.css`, and a README with the seal's construction,
  clear space, minimum sizes and misuse. TRADEMARK.md already claimed
  assets at that path; until now it did not exist here. The KP and the name
  are set in Merriweather Bold, committed under `fonts/` with its SIL Open
  Font License, and `build.py` traces them into every SVG in the folder and
  into the app icon sources and the favicon, so all of them share one KP.
- **`make icons`** re-renders every app icon PNG from the press-seal SVGs in
  `app/icon/`: the 1024 px master and its iOS and splash copies, the proof
  strip, and the ten macOS sizes. Its output is deterministic, so a run with
  unchanged SVGs leaves the tree clean. macOS only; it draws with AppKit.
- **Search the corpus by author.** The Browse tab's genre list has a search
  field. Results are grouped by author, list each book with the genre it is
  shelved under, and open into the book's chapters. Every word typed has to
  begin a word of the name, in any order, ignoring case and accents: "tolst"
  finds Tolstoy and "emile zola" finds Émile Zola. Works from the installed
  corpus and from the worker alike.
- **Simulator targets for App Store screenshots.** `make ios-sim` builds the
  app for a simulator, installs it with the corpus, sets a dark 9:41 status
  bar and launches it; `make ios-sim-screenshot` writes a screenshot at the
  exact size App Store Connect wants for that device. `SIM` names the
  simulator, `SIM_APPEARANCE` the appearance. `make ios-sim-kill` shuts every
  booted simulator down afterward; left running, each one is a full iOS
  userland that outlives Xcode and holds tens of GB.
- **`docs/APP_STORE_LISTING.md`** holds the store listing text: name,
  subtitle, promotional text, description, keywords, review notes and URLs.
- **The Mac app ships with the corpus.** `make mac-build` stages the exported
  packs into `app/macos/Corpus` and bundles them into the .app, as the iOS App
  Store build does, so the notarized app works on a Mac with no installed
  corpus. `make mac-stage-corpus` and `make mac-unstage-corpus` do the staging
  by hand; `make mac-verify` fails if the built app has no corpus. An installed
  corpus in Application Support still wins over the bundled one.
- **Mac App Store build.** `make mac-archive` makes a sandboxed Release
  archive with the corpus bundled, and `make mac-upload` exports it as a signed
  `.pkg` and sends it to App Store Connect, under the iOS app's record. The
  store build keeps Private Cloud Compute, which the Developer ID build cannot.
- **Staged corpora are gitignored.** Whatever `ios-stage-corpus` or
  `mac-stage-corpus` copies into `app/ios/Corpus` or `app/macos/Corpus` no
  longer shows up as 743 MB of untracked files; only the `.gitkeep` is tracked.
- **Ask again.** Every question in a chat has an **Ask again** button (and a
  context-menu item) that asks it once more, in the same corpus scope, with
  the answer engine and search settings as they are now.
- **The forest tour stops at every grove.** Riding the ring, the cart pulls
  up at each grove's stop, turns to face its signpost, holds there for five
  seconds, then turns back to the road and carries on. Any steering, braking
  or reversing still ends the tour.
- **Grove narration on the tour.** At each stop a caption summarizes the
  grove: how many books, its leading authors, its longest book, and for the
  diaries the years their entries span. It is generated from the catalog, so
  a new book changes it with nothing written by hand. A new setting, "Read
  each grove aloud on the ring" (off by default), speaks it with the
  browser's speech synthesis, which on Apple devices is the system's own
  voices; the cart waits at the sign until the sentence ends. Silent mode
  hides the caption and mutes the voice.

### Changed

- **A new icon: the press seal.** The graph mark with a Gutenberg "G" at its
  hub is gone. The app icon on iOS and macOS, the splash and About screens,
  and the web app's favicon now show a seal: a KP ligature for The Knowledge
  Press, the K's serifs landing on the P's stem, set in a ringed green disc
  like a printer's mark. The letters are Merriweather Bold, an openly
  licensed serif, traced to outlines, so the source SVGs in `app/icon/`
  render the same on any machine; the old live-text K, in Georgia, also ran
  past the green disc at its lower right.
- **The forest is a hub and spoke.** Groves stood on a golden-angle spiral at
  whatever distance they fitted, joined by roads routed around the trunks, so
  from above the roads wandered. Now the smaller groves stand outside a
  circular inner ring road and the larger ones outside an outer ring road,
  with six straight spokes from the redwood's plaza. The split between the
  tiers is whichever gives the smallest world: 284 m across instead of 301 m,
  with 1,720 m of road instead of 1,947 m. Home sits on a spoke, facing the
  redwood. The tour laps the inner ring first, then the outer, with its turns
  rounded.
- **The Mac app needs macOS 26**, the version its answer engines need and the
  store listing already states; it was 14.0.
- **The Mac dev build is sandboxed**, as the App Store build must be, so a
  sandbox failure shows up locally. `make mac-dev` now bundles the corpus,
  since its Application Support is the app's container. The notarized
  Developer ID build is unchanged: unsandboxed, sharing `swift run`'s corpus.
- **Settings: Delete all conversations.** The Settings row that deleted the
  open conversation now deletes every saved conversation and the chat on
  screen, after a confirmation. Deleting one conversation is still in the
  chat toolbar and in the sidebar's swipe and context menus.

### Fixed

- **The sacred texts' trees match the rebuilt corpus.** The web catalog is
  re-exported after a corpus rebuild: the Dhammapada, the Bhagavad Gita, the
  Bible, the Quran and the Upanishads each have one more chunk, and the Gita,
  the Bible and the Quran show new excerpts.
- **The web forest's README and FEATURES describe the forest as it is.**
  They still described a Fibonacci annulus with one ring road, listed the sky
  as next, and mapped 12 of the 43 source files. They now cover the
  hub-and-spoke layout, the tour's stops and narration, species, diary
  limbs, where the sky gets its location, the wind sculptures and the
  reader, and FEATURES moves the sky to Shipped and weather to Next.
- **The privacy page covers the web forest.** It described only the app.
  A new section says what the Knowledge Press Forest keeps in the browser,
  that it asks for the location to place the sky (rounded to 0.1 degree,
  kept in the browser), what reading aloud and reading books involve, and
  that GitHub Pages and Google Fonts see each visitor's IP address. Effective
  2026-09-28.
- **The forest credits the right authors.** The web catalog is regenerated
  from gutenberg_kg's corrected metadata: The Count of Monte Cristo is by
  Alexandre Dumas and Auguste Maquet rather than Maquet alone, The Federalist
  Papers by Hamilton, Jay and Madison, and names such as "Leo, graf Tolstoy"
  and "H. G. (Herbert George) Wells" read Leo Tolstoy and H. G. Wells. The
  Audel manuals show their author, Frank D. Graham, instead of "Unknown", and
  the five sacred texts, which name no author, are credited to "Various".
  The eight Audel trees are sized and excerpted from gutenberg_kg's cleaned
  OCR, which drops drawings read as text: 8 to 11 percent fewer chunks each,
  and most excerpts now open on prose instead of diagram debris.
- **The Browse reader shows clean text.** A chapter is assembled from
  overlapping chunks, so a sentence at every seam appeared twice ("It was an
  awful sight of money when it was piled up", twice, in Huckleberry Finn's
  first chapter); the overlap is now dropped by matching text. Prose kept
  the printed edition's hard line wrap and broke mid-sentence on a phone; it
  is now unwrapped, while verse and lists keep their lines. On the iPhone
  the chapter title no longer prints twice.
- **Retrieval in the simulator.** The query embedder ran on Core ML's GPU
  path, which the simulator lacks ("Espresso compiled without MPSGraph
  engine"), and its vectors matched nothing, so every search came back
  empty. The simulator now runs the embedder on the CPU; devices are
  unchanged.
- **The help page "What leaves this device" said conversations are not
  backed up.** They are part of the device backup on purpose (the corpus is
  excluded; conversations cannot be regenerated). The page now says so. The
  privacy and support pages on the web site also said answers are off by
  default; on-device is the default wherever Apple Intelligence is on.
- **The opening screen says what the seed questions are.** A line above
  them now explains that tapping one asks it, and that the tag is the part
  of the corpus it searches. Before, the list had no label.
- **iPad: the answer engine and corpus scope are back in Settings.** They
  were only in the sidebar, which portrait hides, so Settings on an iPad had
  no way to change them. The iPhone always had them; the iPad now matches.

## [1.25.0] - 2026-09-27

### Added

- **Knowledge Press Forest: read a book from its tree.** **Open the book** on
  a book card, and **Open** beside each book in the press, open a reader: a
  chapter picker, the chapter's text, and Previous / Next. A diary's chapters
  are its dated entries. The text comes from the GutenbergKG worker through a
  `/worker` proxy on the Vite dev and preview servers, so reading needs a
  local worker; the GitHub Pages build shows the excerpt and says so.
  `docs/LOCAL_WORKER.md` covers the setup, phones and iPads on the same
  network, and troubleshooting. Diaries need a worker built from gutenberg_kg
  after its diary-browsing fix.
- **Knowledge Press Forest: pick a tree.** Clicking or tapping a tree pins its
  card, even in silent mode; so does picking a book from search or the book
  list. The close button or a click on open ground clears it.
- **Knowledge Press Forest: look around.** The Left and Right arrows, and the
  gamepad's right stick, turn the view up to about 110 degrees either way and
  ease it back ahead on release. A and D still steer, so looking around no
  longer ends the guided tour.
- **Knowledge Press Forest: Environment settings.** A new group in settings
  holds the season and a fog density (Clear, Light, Normal, Heavy).
- **Knowledge Press Forest: reading feedback.** A book already in the press
  shows "In your press" in place of the read button, the touch Read button says
  "In press", and reading it again says it is already there.
- The forest's catalog carries each book's worker key (its corpus folder
  name), so the nine books whose title differs from the folder resolve too.

### Changed

- Book cards pop up only when the cart slows within reading range of a tree,
  and go away once out of range or past it. Driving at speed shows none.
- Roads keep 6.5 m from every trunk, outside reading range, instead of 2.75 m.
  The network is about 3% longer.
- The behind-the-cart camera sits 2.5 m up and looks level down the road.
- The Bible's catalog entry follows its 66-book rebuild.

### Fixed

- Grove signposts stand beside the road, toward their grove, instead of on the
  ring where the cart ran them over.
- On-device search gives a reciprocal-rank-fusion tie to the exact-phrase
  (BM25) hit instead of the dense one, matching gutenberg_kg's worker.
  "pillar of salt" now puts Genesis 19:26 ahead of Ruskin's "pillar of
  sand". Needs the `golden.json` from a gutenberg_kg `export-swift` run made
  after the matching change there.

## [1.24.0] - 2026-09-26

### Added

- **Knowledge Press Forest: tree species that grow differently.** Each
  species carries a growth habit: a crown envelope (dome, ellipsoid, cone,
  ovoid, vase, umbrella, spindle), clear bole, central leader, and its own
  space-colonization parameters (tropism, influence radius, internode step,
  jitter, pipe-model exponent), plus a post-growth gravity droop that bends
  thin wood and carries each chunk with its twig. The book still sets the
  height, the sections and one crown point per chunk; the habit only sets
  where they sit and how the wood reaches them. Oak, chestnut, fir, plane and
  blackthorn no longer share one silhouette, and four species join them --
  stone pine (ancient-classical, sacred-texts), silver birch
  (russian-literature, letters, diaries), weeping willow (shakespeare, drama)
  and Lombardy poplar (travel, audel-electric) -- with CC0 ambientCG bark.
  Each book nudges its species' habit a few percent, so no two trees in a
  grove are clones. `web/species-preview.html` (dev only) grows the same books
  as every species side by side.
- **Knowledge Press Forest: screenshot button.** A camera button beside the
  clean-view eye saves the 3-D view as a PNG, without the HUD. Desktop
  browsers download it; phones and tablets open the share sheet, where Save
  Image puts it in Photos.
- **Knowledge Press Forest on GitHub Pages.** The Web workflow publishes
  `web/dist` to https://flux-frontiers.github.io/knowledge_press/ on every
  push to `main` that touches `web/`, and on a manual run from `main`.
- **Knowledge Press Forest: three wind sculptures.** Each is a vertical-axis
  rotor of a real design, on its own roadside plaza with a reading plaque:
  Gorlov's helical rotor (three stainless blades, each twisted half a turn),
  a Darrieus eggbeater (three white blades bowed in a sine arch), and a
  Savonius tower (six copper S-rotor tiers, staggered, alternate tiers
  mirrored and turning the other way). They spin with the "Wind & gentle cart
  motion" setting, faster in the same gusts that move the leaves, and carry a
  red obstruction light that blinks at night. They appear in the exhibit list
  and on the minimap like the Mysterium. The Mysterium's plaque became a
  shared `ExhibitPlaque`.
- **Knowledge Press Forest: read an exhibit's plaque full size.** Click or tap
  a plaque to open its text in a panel styled like the plaque itself; Escape,
  the close button or a click outside closes it, and the cart stays parked
  while it is open.
- **Knowledge Press Forest: the sky keeps time.** The sun and moon stand
  where they really are for the device clock, the date and the place
  (`sky.ts`, after SunCalc): the sun crosses the sky, rises and sets with a
  warm glow, and lights the forest from where it stands, with long shadows at
  either end of the day. At night the moon casts the light, brighter as it
  fills, and is drawn with its real phase: the disc is lit from the sun's
  direction, so the terminator falls where it does in the sky. Stars fade in
  through twilight. The time button now cycles Live, Day (today's solar noon)
  and Night (the darkest part of tonight, with the moon up if it rises); its
  tooltip gives the next sunrise or sunset and the moon's phase, and the status
  line shows the time. The place comes from the browser's location, asked once
  when play starts and kept rounded to 0.1 degree in this browser only; without
  it (refused, or a plain-http address such as the LAN dev server) the sky uses
  latitude 40 N and the time zone's longitude. Saves keep a night setting.
  Only a sun more than a few degrees up casts shadows: a low sun or the moon
  drove the shadow camera through far more forest, and skipping that pass
  makes nights and sunsets about 50% faster than before the clock.
  The moon's face is NASA SVS's LRO colour map (`textures/moon/`), mapped onto
  the near side and lit by the same terminator, so every phase shows the real
  maria, with a faint earthshine on the dark side.
  `docs/images/moon_phases.png` shows all eight phases as the shader draws
  them; `scripts/render_moon_phases.py` regenerates it.
- **Knowledge Press Forest: click the corpus redwood, or its plaque, to browse
  every book.**
- **Knowledge Press Forest: floodlights at night.** The corpus redwood and the
  wind sculptures are lit from lamps at their foot as the sky darkens: each
  glows in its own colour, strongest at the ground and fading with height,
  with the lamps and a pool of light on the paving (`Uplights.tsx`). It is
  faked in the materials rather than done with real lights, which three.js
  would shade on every pixel of the forest; the night frame rate is unchanged.
- **`make web-kill`** stops every running Vite dev or preview server,
  matched by command line rather than port.
- **Knowledge Press Forest: season in Settings.** The season picker was only
  on the start screen and in the season buttons, which phones hide; Settings
  now has it too.
- **Knowledge Press Forest: clean view.** A button at the top right hides the
  other buttons, the title card, the search box and the pop-up cards, leaving
  the map and the driving controls. The same button brings them back.

### Removed

- **Knowledge Press Forest: the "The Press" signpost** on the hub plaza.

### Changed

- **Mac app: the Developer ID build answers on-device only.** Apple's
  Developer ID profile does not grant Private Cloud Compute, so `make
  mac-build` signs without the entitlements file. Every other build keeps
  Private Cloud Compute.
- **Knowledge Press Forest: clearer day sky.** Daytime fog is about half as
  dense (0.28 of the night density, was 0.5) and blue, the sky's horizon is
  blue instead of grey-green, and the zenith blue is deeper and reaches
  further down the dome. The day colours are chosen for what ACES tone
  mapping shows: the old pale horizon came out near grey. Night and
  autumn's warm horizon are unchanged.
- **Knowledge Press Forest: dawn and dusk.** The time button cycles live,
  dawn, day, dusk and night. Dawn and dusk pin the sky to today's sun 4°
  above the horizon, rising or setting, near the peak of the glow.
- **Knowledge Press Forest: home is closer to the redwood.** The drive
  starts, and H returns, 11.5 m from the hub instead of 15 m. From 15 m the
  chase camera sat beside the Ancient & Classical signpost, which filled the
  opening view.
- **Knowledge Press Forest: stronger wind in the leaves.** Crowns sway
  together, more the higher the leaf, in waves across each grove, and every
  leaf flaps about its stalk at about 1 Hz. The wind is applied in world space
  now; before, each leaf only drifted about its own width, too little to see
  beyond a few metres. It follows the same gusts as the wind sculptures and
  moves the leaf shadows with it.
- **Knowledge Press Forest: the "In the cart" camera is at eye level.** It sits
  at a standing adult's 1.65 m (was 1.3 m), gazes level instead of slightly
  down, and uses a 60 degree field of view (was 72), so the horizon, plaques
  and plinths sit where they would on foot and tall pieces are not stretched
  at the frame's edges. Tilt up to take in a sculpture or the redwood.
- **Knowledge Press Forest: the "Behind the cart" camera is closer.** It
  follows 6.5 m back and 3.5 m up (was 8.4 m and 4.5 m).

### Fixed

- **Knowledge Press Forest: blackthorn and fir limbs no longer wander.** Two
  species reached too short a way for their growth to steer: the blackthorn's
  limbs coiled into helices and the fir grew a branch back down to its lowest
  whorl. Blackthorn influence 6 -> 10 and jitter 0.3 -> 0.18, fir influence
  7 -> 12, mirroring `kgmodule-utils` 0.25.1's `SPECIES`.
- **Knowledge Press Forest: forest build could hang.** A tree whose crown fit
  nowhere on a grove's candidate spiral was left unplaced, the grove's radius
  became NaN, and packing the groves round the hub looped forever. The spiral
  now extends until every tree fits, and packing rejects a non-finite radius.
  Hot hash grids use integer keys, so the build stays at ~11 s.
- **Knowledge Press Forest: the ring road could cut across the hub** between
  two near grove stops on opposite sides. The ring's stop order now counts
  such a leg as the drive around the hub, and ring legs are routed round a
  keep-out disc at the centre.
- **Knowledge Press Forest: no more road hairpins.** Road routing
  string-pulls each route until it is taut, resampling and pulling from the
  far end too. One forward pull kept the corners of any road A* had hugged,
  so the ring swung in to the hub's north spoke and doubled back 107° to the
  Ancient & Classical stop. The sharpest turn away from a stop is now 35°,
  the network is 49 m shorter, and three exhibits, placed along the roads,
  stand in new spots.
- **Knowledge Press Forest: grove signposts.** The sign stands on a post at
  each end instead of one centre post, which came out through the back of
  the board, over the text as read from behind.
- **Knowledge Press Forest: plaque posts no longer show through the text.**
  The lectern posts rose to 1.6 m, past the tilted board's centre, and came
  out through its face at either end; they now stop at 1.3 m, behind it.
- **Knowledge Press Forest: opening Settings no longer selects the pace
  menu.** The dialog focused its first control, which phones showed as
  picked; it now focuses "Back to the forest".
- **Knowledge Press Forest: roads, plazas and bark are no longer black in
  Safari.** WebKit (Safari, and every browser on iOS) renders a texture black
  when anisotropic filtering is on, which every brick and bark texture set.
  Anisotropy is now off in WebKit only (`textureAnisotropy` in
  `Environment.tsx`); other browsers keep it for sharp roads at grazing angles.

## [1.23.0] - 2026-09-25

The first release from this repository. The iOS/macOS app and Knowledge Press
Forest moved here from gutenberg_kg with their history; gutenberg_kg still
builds and exports the corpus.

### Added

- **Knowledge Press Forest: truthful trees, textured and driveable on a phone.**
  Tree growth now mirrors the Python viz3d (`kg_utils.viz3d.organic.colonize`,
  `grow_tree_geometry`): every chunk is a crown point, growth reaches for up to
  3000 of them with no node cap, and at the Ultra leaf level every one of the
  corpus's 398,214 chunks is a leaf. Lower levels show the same fraction of every
  book (1 in 10, 4, 2), so crowns stay proportional. Genres grow as five species
  with CC0 ambientCG bark and species leaf outlines on continuous swept bark
  meshes; roads are herringbone brick; each grove stands on its own tinted ground.
  One render chunk per grove lets the renderer skip groves out of view or lost in
  the fog, and the forest grows in a Web Worker. Measured: 60 fps at Ultra on a
  laptop and an iPhone 17 Pro, 50-60 on an iPad. Also: brake, turn-in-place and a
  settings dialog; search with a results list, jump-to-tree and minimap pins; an
  in-the-cart camera; Up/Down (or a touch look strip) to tilt the view; touch
  layouts for phones and tablets; an optional triangles / draw-calls / fps readout.
- **Knowledge Press Forest: a compact, drivable world with a hub monument.** Trees
  sit on an even grid about 9 m apart and groves pack around the hub (world radius
  418 m to 210 m). Roads are routed around the trunks on a clearance map, so every
  road keeps the cart clear of every tree. Trunks now rise plumb instead of all
  leaning one way. The hub holds Kepler's *Mysterium Cosmographicum* (the five
  Platonic solids nested between planetary shells, at Kepler's ratios) with a reading
  plaque, and a Home button returns to it. Also: slower driving, larger signposts,
  textured rocks and bladed grass, gusty wind, and leaves on visible stalks.
- **`make ios-push-all`: app and corpus to every device in one step.** It builds
  once, then on each reachable device installs the app, copies the corpus and
  relaunches. `ios-deploy-all` still installs only the app. If a device drops
  off mid-copy, the target records it, moves on to the next device, and exits
  non-zero at the end with the list of devices to retry.
- **Releases.** Pushing a `v*` tag runs `.github/workflows/release.yml`, which
  checks that every version site matches the tag (`scripts/check_version.py`),
  builds the web forest, and publishes a GitHub Release with the build attached
  as `knowledge-press-forest-vX.Y.Z.zip`.
- **CI and pre-commit.** `.github/workflows/ci.yml` runs the pre-commit hooks
  on every push and pull request to `main`: file hygiene, ruff, detect-secrets
  and the version check. Locally the hooks also run the web typecheck and
  tests when `web/` changes. The Swift package and Xcode builds stay in
  `app.yml`.
- **`CITATION.cff`** and a citation section in the README.

### Changed

- **The iOS and macOS apps carry a real version.** They had stayed at `1.0 (1)`.
  `MARKETING_VERSION` in both `project.yml` files is now 1.23.0, the Info.plist
  reads it and the build number from build settings instead of literals, and
  every `xcodebuild` in the Makefile sets the build number to the git commit
  count plus `APP_BUILD_OFFSET`, so each App Store Connect upload outranks the
  last. The web app's `package.json` carries the same version.
- **The corpus comes from a sibling gutenberg_kg checkout.** The Makefile finds
  it through `GUTENBERG_KG_DIR` (default `../gutenberg_kg`).
