# Release Notes -- v2.1.0

> Released: 2026-12-14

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

---

_Full changelog: [CHANGELOG.md](CHANGELOG.md)_
