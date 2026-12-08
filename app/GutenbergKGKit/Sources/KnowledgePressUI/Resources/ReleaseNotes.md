# Release Notes -- v2.0.1

> Released: 2026-12-08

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

## Also new, from 2.0.0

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

---

_Full changelog: [CHANGELOG.md](CHANGELOG.md)_
