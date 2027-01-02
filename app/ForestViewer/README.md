# Forest Viewer

A Metal viewer for the web forest's geometry with twig sprays: step 3 of
the native cinematic forest. It reads a forest3d export from a folder named
on the command line, or from inside the app once installed. It is a developer tool and does not ship in the app.

The renderer, the cart and the tour are the `NativeForest` target of the
app's package (`../GutenbergKGKit/Sources/NativeForest`), which the
Mac app's Forest tab also runs. The Swift files and shaders named below are there.
`Sources` here holds the window, its keys, and the command line.

## Build and run

From the repository root, the Makefile does all of it:

```bash
make viewer-run      # build, then fly; VIEWER_ARGS="--k 128" passes options
make cinema          # build, then open the movie maker
make viewer-install  # the movie maker as an app, with a shortcut on the Desktop
make viewer-dmg      # the same app in a disk image, for another Mac
make viewer-sign     # that image signed with your Developer ID
make viewer-build    # xcodegen, then an unsigned Release build
make forest-export   # export the forest again
```

`viewer-install` puts `Forest Viewer.app` in `~/Applications`, with the forest
inside it, and links it on the Desktop. A double-click opens the movie maker, with
no Terminal and no checkout. Run it again to update the app. It is signed for this
Mac only.

`viewer-dmg` writes `build/ForestViewer.dmg` here: the same app, with the forest
inside it, beside a link to Applications. The Forest Viewer workflow
(`.github/workflows/viewer.yml`) runs it and keeps the image as the run's
artifact. It runs on a pull request that changes the viewer. Once the file is on
`main` it also runs by hand, from the Actions tab or with
`gh workflow run viewer.yml`. Download the image from the run's page in a
browser: the artifact is the image itself, not a zip, and `gh run download`
(2.105) cannot fetch one. The image is signed ad hoc and is not
notarized. A Mac that downloads it with a browser refuses to open the app until
you choose Open Anyway in System Settings > Privacy & Security, or run
`xattr -dr com.apple.quarantine "/Applications/Forest Viewer.app"`.

`viewer-sign` writes `build/signed/ForestViewer.dmg`: the app, with the hardened
runtime, and the image, both signed with the Developer ID Application
certificate in your login keychain. They carry your name, and macOS can tell if
anything in them changed. Nothing is uploaded and no Apple login is needed; the
timestamp sends only a hash of each signature to Apple's time server. The image
is not notarized, so a Mac that downloads it still asks once (Open Anyway).

`viewer-run`, `cinema` and `viewer-install` export the forest into `build/forest`
here when it is missing or older than its sources in `web/`, with the Mac app's
settings. They first install web's packages and fetch the floor photos if those
are missing; you need only Node 22, Python 3, Xcode and XcodeGen. `FOREST_EXPORT=DIR` opens another export instead.
`EXPORT_ARGS` passes options to `export.mjs`, for example
`make forest-export EXPORT_ARGS="--season winter"`. By hand, run from `web/`,
then from `app/ForestViewer`:

```bash
# 1. Export the forest with sprays (about 5 s, 75 MB).
node scripts/forest3d/export.mjs /tmp/forest-sprays --sprays 128 --spray-reach 1.5

# 1b. Optional: add the ten exhibits and the Wayfarer's Wheel to that export (about 10 s).
node scripts/forest3d/export_exhibits.mjs /tmp/forest-sprays

# 2. Build the viewer.
cd ../app/ForestViewer
xcodegen generate
xcodebuild -project ForestViewer.xcodeproj -scheme ForestViewer -configuration Release \
    -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
V=build/Build/Products/Release/ForestViewer.app/Contents/MacOS/ForestViewer

# 3. Fly. Without --eye it starts at the game's home spot.
$V /tmp/forest-sprays --k 128
```

| Option | Meaning |
|---|---|
| `--k N` | Leaves drawn per spray near the camera (default and maximum: the export's N) |
| `--lod M` | Meters out to which sprays keep `k` leaves (default 30). Past it, leaves halve each time the distance grows by sqrt 2, down to 4. `0` turns tiers off |
| `--thin` | Keep the leaf size when `k` is small, so thinner sprays show gaps. By default leaves grow by sqrt(N / k) to keep the canopy's cover |
| `--eye X Y Z --target X Y Z --fov DEG` | Camera, in game coordinates (Y-up, meters), as `build_blend.py` takes them |
| `--no-shadows` | Turn the sun and moon shadows off |
| `--lighting rays\|maps` | Ray tracing or shadow maps (default: rays on M3 and later, maps on M1 and M2) |
| `--season NAME` | Start in spring, summer, autumn or winter (default: the export's `--season`) |
| `--time NAME` | Start at dawn, day, noon, dusk, twilight or night, the export's own sunrise or sunset, or any ISO time, such as `2026-12-07T16:30:00-05:00`, seen from your time zone (default: the export's `--time`) |
| `--grove GENRE` | Lead the lantern trail to this grove, such as `diaries` (default: no trail) |
| `--books N` | Books in the cart, up to 277 (default 0) |
| `--year N` | The app's timeline: the forest as it stood in that year; below 0 is BC |
| `--fireworks SECONDS` | Snapshot: the app's fireworks, this far into a volley |
| `--strike SECONDS` | Snapshot: a lightning bolt ahead of the camera, this long after it struck (with `--weather storm`) |
| `--christmas` | Snapshot: every book's tree lit, with `--season winter` and a night `--time` |
| `--newyear SECONDS` | Snapshot: the New Year's sign on the redwood with next year on it, this far into its drop; the year lights at 10 |
| `--meteors RATE` | The game's `?meteors=`: `10` for ten times the real rates, `perseids` for a shower at its peak, `perseids:20` for twenty times that (default: the real rates) |
| `--ride VIEW` | Start in the cart, seen from `behind`, `seat` or `high`, at the start spot or under `--eye` (default: fly) |
| `--drive T S` | Snapshots: hold the cart's throttle and steer, each -1 to 1, left positive, at 60 frames a second |
| `--tour` | Start on the guided tour, in the cart |
| `--after S` | Snapshots: ride S seconds before the first frame. With `--tour`, prints what the tour says and when |
| `--wind S` | The Forest's leaf wind at S times the game's strength (default 0.6; 1 is the game's; 0 is off). Snapshots run its clock at 60 frames a second |
| `--ao N [--ao-range M]` | Ray-traced ambient occlusion, N rays a pixel each frame within M meters (default 1 ray, 100 m; 0 is off) |
| `--upscale native\|spatial\|temporal` | MetalFX scaler (default temporal; it falls back to spatial, then native, if refused) |
| `--dolly M --pan DEG` | Snapshot: move and turn the camera each frame, to check motion vectors |
| `--quality best\|high\|balanced\|fast` | Start at a picture level, over the flags for what it sets |
| `--sky-grid` | Ambient occlusion from the sky grid instead of rays; with shadow maps it always is |
| `--scale S` | Render at S times the output resolution and upscale with MetalFX. The window defaults to the display's point resolution (0.5 on Retina); snapshots default to 1 |
| `--exposure E` | Exposure (default 1 by day, rising to 1.5 at night) |
| `--drones SECONDS` | Snapshot: the drone show over the landing field, this far into it, from its own camera unless `--eye` is given. Use `--time night --fog 0` |
| `--still` | With `--drones`: the camera Reduce Motion holds still |
| `--flyover T` | Start the Cyberwing's clock at T seconds. A snapshot shows it as it is at T; without the option, no craft flies in a snapshot |
| `--airship` | Stage the airship event: the Book Courier moors at the Mooring Mast at the forest's edge, every 300 s from 10 s on the Cyberwing's clock, instead of crossing the forest now and then. With `--flyover 100` a snapshot shows it moored |
| `--fog D` | Fog density per meter at the ground (default 0.01; 0 is off). It thins with height |
| `--weather NAME` | The game's `?weather=`: clear, clouds, mist, fog or soup (default clear) |
| `--fog-ambient A --fog-g G --fog-falloff F` | Fog tuning: sky light it scatters (0.2), forward scatter of sunlight (0.75), thinning per meter of height (0.08) |
| `--snapshot OUT.png [--size W H] [--frames N]` | Render offscreen, with no window, write a PNG, and print the GPU time per frame |
| `--check REF.json` | Compare the spray composition with a dump of `twigSpray.ts` `flattenSprays` |

In the window:

| Key | Action |
|---|---|
| W A S D | Walk level; looking up or down does not change ground speed |
| Arrow keys | Look around |
| M | Mouse-look: the cursor hides and the mouse turns the camera; M or Esc leaves it |
| Esc | Stop: let go of every key and leave mouse-look. Keys also let go when the window loses focus or Command is pressed |
| E or Space / Q or C | Up / down |
| Shift | Move 4x faster |
| Drag or two-finger scroll | Look |
| `-` `=` or mouse wheel | Slower / faster; the speed shows in the title |
| `[` `]` | Halve or double `k` |
| `,` `.` `0` | Shrink or grow the full-density distance; distance tiers off |
| T / F / V / O | Keep cover on or off; fog 0.01, 0.02, 0.04, off; sprays on or off; shadows on or off |
| 1 2 3 4 | Picture level: best, high, balanced, fast (on M1 and M2, 1 is balanced and 2 is fast) |
| Tab | Hide or show the panel of picture levels |
| B | Ambient occlusion: 1, 2, 4 rays a pixel, off. From the sky grid, the first three are the same |
| G | Wind on or off; its clock stops while it is off |
| N | Next season: spring, summer, autumn, winter, as the game's HUD season button does |
| L | Next time of day: dawn, day, noon, dusk, twilight, night, as the game's HUD clock does |
| J | Lantern trail: to each grove in the tour's order, then off; the title names the grove |
| K | Meteors: the real rates, ten times them, then each shower whose radiant is up at 20 times its peak; the title names it |
| R | Into the cart, or out of it. It stands where you left it; from over 15 m away it comes to you |
| X | In the cart: the view from behind, from the seat, from high |
| I | The guided tour of every grove, from where the cart stands; I again ends it |
| Z | Read the tour aloud, or stop; off at the start, as in the game |
| U | Render scale: 50, 67, 75, 100% |
| Y | Upscaler: native, spatial, temporal |
| H / P | Back to the start; print the camera as `--eye --target` arguments |
| Cmd-Q | Quit |

In the cart the keys are the game's: W and S drive, A and D steer, Shift
goes faster, Space brakes, and the arrows or a drag look around. `-` is the
game's gentle pace and `=` its brisk one. H goes back to the start, cart and
all. On the tour, steering, braking or reversing takes the cart back, and W
hurries it along. The next tour picks up the lap where it was broken off,
until you quit.

The title bar shows frames per second, GPU time, `k`, and the leaves and
triangles drawn.

The window idles so it does not hold the GPU at full load while you look. It
draws at 120 frames a second while you move. Half a second after the last
key, mouse or scroll event it drops to 30 frames a second, as the game's
start screen does (not while the tour drives), if the wind blows, a beacon blinks or the sky is dark enough for meteors; with nothing moving
it stops drawing a second later and the title says so. A minimized or
covered window draws nothing. Any input brings back the full rate. Time
frames with `--snapshot`, which does not idle, and close the window first.

## The movie maker

`make cinema` (or `--cinema`) opens a window for flying a camera through the
forest and filming it. `SHOT=path.json` opens a saved shot.

The five steps, from drawing a path to filming it, are in [HELP.md](HELP.md).
The app shows that page and [CHEATSHEET.md](CHEATSHEET.md) under Help >
Forest Viewer Help (Cmd-?), in the viewer's window too. About Forest Viewer is
in the app menu.

The view thins distant leaves to keep up; a movie does not have to, and draws
every leaf and twig. Leaves a few pixels long show a simpler outline of the same
area, which films about 2.7 times faster and looks the same; **Finest** keeps
every outline whole. What is out of frame is still skipped, which changes nothing
in the picture: its shadows are traced all the same. Each frame averages 16 full
pictures (Good), each with the camera nudged by part of a pixel and a little later
while the shutter is open. That smooths edges and gives real motion blur, with
none of the temporal upscaler's smearing. On an M5 Max, one second
of a flight over the groves at 1920 x 1080 (Best, Good, haze 0.01, 30 frames)
took 0.5 s a frame. Motion blur can be turned off. The GPU is the limit and is
already full: two films at once take as long as one after the other.
**Draft** thins leaves as the view does and averages 4.

The movie runs on its own clock and the same random meteors each time, so a shot
films the same way however long it takes.

To film a saved shot with no window:

```bash
ForestViewer EXPORT_DIR --path shot.json --movie out.mp4 [--size W H] [--samples N] [--draft]
```

`Shot.swift` has the file format and the path math, tested by `make viewer-test`;
`Movie.swift` films; `Cinema.swift`, `CinemaMap.swift`, `CinemaPanel.swift` and
`Places.swift` are the window; `Help.swift` and `HelpText.swift` are About and Help. A file may leave out anything that has a default.

## How it draws

The input contract is the "Twig sprays" section of
[web/scripts/forest3d/README.md](../../web/scripts/forest3d/README.md).

- **Two levels, never flattened.** One buffer holds every passage leaf:
  position plus lift, quaternion, uniform scale (leaf scale y times reach),
  color and prototype. A second holds the prototypes: species x variant x
  rank. The vertex shader composes them as `flattenSprays` does.
- **GPU culling.** Each frame a compute pass tests every spray's bounding
  sphere against the frustum and picks a tier by distance. Tier t draws the
  first N >> t leaves. Leaves are in rank order, so any prefix is an even
  spray. Each species and tier is one indirect indexed draw.
- **Leaves are real outline geometry.** The game's leaf outlines are
  triangulated, not alpha-tested cards, so the GPU's hidden-surface removal
  works.
- **Ray-traced sun shadows.** At load the viewer builds one acceleration
  structure per spray prototype (all N leaves) and per bark mesh, and one
  instance per passage leaf, the same two levels as the draw (`RayScene.swift`).
  Every leaf, trunk and ground pixel traces one ray toward the sun. Shadows
  always use the full spray, so they do not change with the camera's tier.
  This needs ray-tracing hardware: M3 or later.
- **Shadow maps on M1 and M2,** which can trace rays only in software
  (`ShadowMaps.swift`). Four 4096-pixel maps look down the light, reaching
  14, 45 and 130 m round the rider and then the whole forest. They are kept
  between frames and redrawn in 24 parts as the rider moves, so they cost
  about 1 ms a frame (M4 Pro). The fog reads them too. Swaying crowns'
  shadows hold still; the cart's and the rotors' move.
- **Picture levels** (`ForestQuality.swift`) set the shadows, the sky
  shading and the leaves together, and switch live. Best is all ray tracing;
  High takes the sky from the grid; Balanced has shadow maps too; Fast also
  thins leaves past 10 m instead of 30. GPU time at home and inside a grove
  (M4 Pro with 20 GPU cores, 3200x1800 from 50%, k 1024, fog 0.01, wind on,
  sunset): Best 33.9 and 73.2 ms, High 21.5 and 57.8, Balanced 12.7 and
  40.4, Fast 6.6 and 12.7.
- **The sky grid: ambient occlusion without rays** (`SkyGrid.swift`), used
  with shadow maps, or with `--sky-grid`. A grid of 1.5 m cells over the
  forest holds how much sky each cell sees and from which way. It is filled
  from 64 depth maps of the forest as seen from all over the sky, in the
  first 8 frames and again, over 32 frames, when the season changes. It
  has no noise and costs almost nothing a frame. Detail finer than a cell,
  such as the dark under a rock, is lost.
- **Wind,** as in the Forest (`web/src/game/Trees.tsx`, the leaf vertex
  shader). Each spray sways as a whole by the crown sway the game gives its
  passage leaf, about 0.2 m at the top of a 20 m tree, under the same slow
  gusts. Each leaf flaps about its stalk along its face normal, phased by
  its own place in the spray. A compute pass works out each spray's sway
  once a frame, moves its instance in the ray scene and refits the instance
  structure, so shadows, ambient occlusion and the fog's sun shafts follow
  the sway. The flap stays out of the ray scene, so a leaf's rays start
  from its swayed, unflapped place and it never shades itself. Motion
  vectors use last frame's wind, so the temporal upscaler keeps swaying
  leaves sharp. Bark and the redwood's needle cards stay still, as in the
  game. Wind costs about 2 ms a frame (M5 Max, viewer closed, 3200x1800
  from 50%, k = 1024, lod 30, shadows, AO 1, fog 0.01, the conifer-sunset
  export at N = 1024):

  | View, eye level | Before wind | Wind off | Wind on |
  |---|---|---|---|
  | Oak grove (`--eye -58 1.7 160 --target -72 6 180`) | 18.8 ms | 20.1 ms | 21.0 ms |
  | Pine grove (`--eye 150 1.7 -78 --target 138 7 -92`) | 34.2 ms | 35.9 ms | 36.1 ms |

  With wind off, the leaves still carry last frame's position and the flap
  to the fragment shader, which costs most of the difference.
- **Spray twigs.** Each prototype's twigs (the export's
  `spray_<species>_<v>_twigs`) are swept into three-sided tubes as
  `twigSpray.ts` `sprayTwigMesh` does, in the passage leaf's frame, so
  they are instanced and sway with their spray. They carry the species'
  bark photo in the season's wood tint. Twigs are 4 to 22 mm thick, so
  only sprays within 20 m draw them: the cull pass lists those per
  species, and each species is one indirect draw. They are not in the ray
  scene, as their shadows would be under a pixel. On the oak and pine
  grove views they cost no measurable time.
- **Grass tufts and rocks,** the game's own (`forestFloor.ts`
  `floorLitter`): up to 24 round every trunk, in the same places, sizes and
  colors; winter shows no grass. Each is one instanced mesh. The grass is shaded dark at the root
  and light at the tip, and sways in the wind as `Environment.tsx` sways
  it. The rocks carry the game's rock photo (not yet its normal map) and,
  as in the game, cast shadows: they are in the ray scene; the grass is
  not. On the oak grove they cost no measurable time.
- **The redwood's needles** are the game's textured cards, cut out where
  the texture's alpha is under 0.5. In the ray scene they are the only
  geometry that is not opaque: a shadow ray that meets one samples the
  texture, so the needles cast needle-shaped shadows.
- **Ambient occlusion (1 ray a pixel by default).** Each pixel sends
  cosine-weighted rays over its hemisphere and dims the sky and ground
  ambient by the share that hit something within the range. Rays heading
  below the horizon count as blocked by the ground, which is not in the ray
  scene. The rays turn
  by a fixed per-pixel dither. Each ray costs about 5 to 6 ms on the oak
  grove view, against 1 ms for the sun ray: AO rays scatter and the sun's
  do not. Under the temporal upscaler the dither turns every frame, so 1
  ray a pixel accumulates into smooth occlusion: about 4.5 ms on the oak
  grove at 3200x1800 rendered at 50%.
- **MetalFX upscaling.** Everything renders offscreen at a fraction of the
  output size: tone-mapped color, per-pixel motion and a readable
  reversed-Z depth. MetalFX's temporal scaler (the default) jitters the
  camera by a Halton sub-pixel offset each frame and accumulates frames
  along the motion vectors, which anti-aliases leaf edges and twigs. The
  spatial scaler (Y) works one frame at a time and is blockier. Either way, so every per-pixel cost
  (shading, the shadow ray, ambient occlusion) falls with the square of the
  scale. At 3200x1800 and `k` = 64, the temporal scaler at 50% took 7.9 ms
  against 12.0 ms native. Earlier, with the spatial scaler, on the oak grove at 3200x1800 with shadows (M5 Max, viewer
  closed, 60 frames): 23.1 ms at full size, 16.2 ms rendered at 50%, and
  8.1 ms at 50% with `k` = 64. Ambient occlusion at 50% adds about 10 ms
  for 2 rays and 23 ms for 4. The scaler takes the tone-mapped 8-bit sRGB
  image in perceptual mode; it refuses linear mode for that format.
- **Fog and sun shafts.** A froxel volume covers the view: one cell per
  8x8 render pixels, 64 slices deep to 300 m, spaced exponentially. Each
  frame a compute pass fills every cell with height fog, lit by the sky and
  by the sun through one shadow ray, so the canopy and trunks cut shafts
  of light out of it. A second pass accumulates light and transmittance
  front to back, and every pixel reads the volume at its own depth. Each
  cell samples a new point inside itself every frame and blends 10% of it
  into its own value from last frame's volume, reprojected. Without that,
  each cell is lit or shadowed as a whole and looking into the sun shows
  the cells as squares. Fog costs about 1 ms (M5 Max, 1920x1080 from 50%,
  k = 128, fog 0.02). Shafts show best with a low sun:
  `--time dusk`, `--time dawn`, or an export made with `--time sunset`.
- **Sky, moon and stars,** as the game's (`Environment.tsx` Sky, `sky.ts`)
  at the time of day shown. The dome runs from horizon to zenith by
  daylight and season, warms toward a low sun, and draws the sun's glow and
  disc. The moon is half the game's size: about 1.1 degrees across its radius, NASA's
  LRO color map, lit from the sun's side, with earthshine at night. The
  5080 stars of the Yale Bright Star catalog are points, turned to the
  moment by the export for each time of day, brighter ones bigger, the faint ones gone first as
  the sky lightens, dimmed near the horizon and through the fog. The light
  is the game's: the sun by day, the moon by night (it casts ray-traced
  shadows; the game's moon casts none), or faint starlight, which casts
  none. Night exposure rises to 1.5; higher, the fog lit by a full moon
  washes the night out. For a full-moon night, export with
  `--date 2026-06-29`. The
  sky adds nothing measurable: the oak grove at sunset is 36.3 ms before
  and 36.5 ms after (M5 Max, 3200x1800 at full resolution, k 1024, shadows,
  AO 1, fog 0.01, wind on, `conifer-sunset`).
- **Planets and meteors** (`planets.ts`, `meteors.ts`, `MeteorSky.tsx`). The
  five naked-eye planets are points among the stars, a little larger and
  stronger, where they stood at the export's moment. On 2026-06-29, Mars and
  Saturn are up at twilight, and at night only Saturn, too low to see.
  Meteors fall at the real rates: 10 sporadic an hour, and each shower in
  season from its radiant. Every export holds all ten showers, so any can be
  pinned to its peak without a new export. A shower shows only while its
  radiant is up. The trails write motion vectors; without them the temporal
  upscaler stretches the tails and dims the heads more. At 50% a faint
  meteor's head still peaks about a fifth under native. Snapshots repeat the same
  meteors; the window does not. An event's meteor swarm is not drawn. They
  cost nothing measurable: the start spot at night is 9.8 ms before and
  9.9 ms after, the best of three runs each (M5 Max, 3200x1800 from 50%, k 1024, shadows,
  AO 1, fog 0.01, wind on, no viewer window open).
- **Forest floor and brick.** The ground is Poly Haven's
  `forrest_ground_01` photo (autumn: `leaves_forest_ground`) at its true
  size with its normal map. `export.mjs` copies it into the export from the
  cache `web/scripts/forest3d/fetch_polyhaven.py` fills
  (`~/Library/Caches/knowledge_press/polyhaven`, 2K maps). Without it the
  ground falls back to the game's own copy, scaled to a forest floor's
  brightness, with a bump from its brightness. Unlike the game it is not
  multiplied by the season's green, which turns the brown litter green.
  Winter is the game's snowy gray: the photo gives it light and dark at a
  third of the contrast, and none of its color.
  The grove patches are the same floor, half tinted toward the grove's
  color. Roads, rings and plazas are the game's brick with its normal map.
  The oak grove at sunset is 21.2 ms (M5 Max, 3200x1800 from 50%, k 1024,
  shadows, AO 1, fog 0.01, wind on, `conifer-sunset`, a viewer window
  open), against about 20.7 ms before.
- **Signposts, genre marks and the redwood's plaque,** as the game builds
  them (`Signposts.tsx`, `GroveMarks.tsx`, `CorpusRedwood.tsx`). The export
  writes their places and finished strings; `Signs.swift` builds the
  posts, boards and plates and paints the faces the game paints on
  canvases, with the same layout. The game's fonts, Cormorant Garamond and
  Source Sans 3 (SIL Open Font License), are in the package. Genre marks are the export's SVG of the
  game's mark, laid on each stop plaza with its top toward the grove.
  `FOREST_FACES=DIR` writes every painted face as a PNG. At night
  the signs light as the game fakes it: gooseneck lamps whose lenses glow,
  each face glowing through a lamp-lit copy of itself, and a pool of light
  spilling on the ground (no real lights). They cost
  nothing measurable: the oak grove at sunset is 20.4 ms and the start spot
  10.7 ms (M5 Max, 3200x1800 from 50%, k 1024, shadows, AO 1, fog 0.01,
  wind on, `conifer-sunset`, a viewer window open).
- **The ten exhibits and the Wayfarer's Wheel,** from the game's own components. `export_exhibits.mjs`
  mounts each one (`World.tsx` `EXHIBIT_VIEWS`) with
  `@react-three/test-renderer`, which builds the three.js scene in Node with
  no WebGL, ticks one frame to find the groups that turn, and writes every
  mesh grouped by material: the still parts in world space, the turning
  ones in their group's frame. The Spirit of Gutenberg's textures come out
  of its GLB as they are. Each exhibit's plaque goes in the manifest's
  `plaques`, so it is drawn as the redwood's is. `Exhibits.swift`
  turns the groups by the game's rules (`WindSculptures.tsx`,
  `windRotors.ts`, `Mysterium.tsx`) as functions of the wind's clock: the
  rotors with the gusts, Kepler's shells steadily, and the weather mast's
  cups, vane and sock. The vane lags the wind as the game's does: the game
  eases it at 0.8 a second, and for the wind's two slow sines that lag has
  a closed form, so the pose is still a function of time. The exhibits are in the ray scene:
  still parts as one instance each, each turning group as its own instance,
  moved before the refit by a copy inside the frame's command buffer. They
  are shaded with the game's metalness and roughness: GGX for the sun, and
  the real sky in the reflection where the game used a painted one. At night
  they take the game's floodlights and the masts' beacons blink. The export
  waits for the two GLB models to load, and pins the landing field to no
  event, so it is the empty pad whatever the date. The textures the game
  paints on canvases at runtime (the sundial's horizon and hour ring, the
  floodlights' pools) are recorded call by call and replayed with
  CoreGraphics (`Canvas.swift`). At night Mysterium's point light
  lights its frame and plaza, and the Wheel's lamp lights its bronze map (up
  to four point lights). The Wheel is as a new player sees it: no ride yet,
  so its studs and gold pin are unlit and its rim is plain bronze. It has no
  lectern; in the game a tap on the table opens its text. The helical rotor's floodlight is 0.6 of the
  game's, since its stainless blades read too bright, and
  the Darrieus and Savonius rotors' are 0.4. The landing field's visitor
  comes only in the Mac app, while its event is on. They cost about 0.3 ms or less: the start spot is
  9.46 ms before and 9.58 ms after, the helical rotor's plaza 13.32 and
  12.76, Mysterium's 9.65 and 9.96 (M5 Max, 3200x1800 from 50%, k 1024,
  shadows, AO 1, fog 0.01, wind on, `conifer-sunset`, no viewer window
  open).
- **The compass rose,** inlaid in the hub plaza round the redwood, its top
  to the forest's north. `export.mjs` records the game's own drawing of it
  (`compassRoseArt.ts`) and `Canvas.swift` replays it.
- **The lantern trail** (`World.tsx` `LanternTrail`): 20 unlit lanterns in a
  straight line to the picked grove. It starts at the cart you ride, which
  puts it out on arriving, or at the camera while you fly. With no grove picked there is no trail, as in the game.
  On the tour the lanterns light the road ahead instead. Not yet: the trail
  to a searched book, which needs the game's search. It costs nothing measurable: 10.87 ms
  without it and 10.88 with it, looking from the hub to the diaries grove
  at sunset (M5 Max, 3200x1800 from 50%, k 1024, shadows, AO 1, fog 0.01,
  wind on, `conifer-sunset`, no viewer window open).
- **Grove rings** (`World.tsx`): a flat, unlit ring in the grove's color at
  each grove's center, wider and stronger while the trail leads there. They
  look brighter at night, when the viewer's exposure rises. They cost
  nothing measurable: 12.2 ms before and 12.1 ms after, in the diaries
  grove at sunset, the best of three runs each (M5 Max, 3200x1800 from 50%,
  k 1024, shadows, AO 1, fog 0.01, wind on, no viewer window open).
- **The cart** (`Cart.tsx`, `sim.ts`, `Player.tsx`) is not there until you
  first get in. `Cart.swift` drives it with the game's handling,
  collisions and cameras. Over five scripted drives, into the redwood, a
  trunk and the forest's edge among them, it ends within 0.1 mm of the
  game's. It rides on top of the paving, and its ray-traced shadow follows it with
  the wind on or off. The lantern is the game's spot light, on day and
  night, and casts no shadow, as in the game. The bed holds the books of the
  gallery's parked cart, since the viewer has no library. Not yet: pressing
  books, god's eye, and a game controller. It costs nothing
  measurable: 11.8 ms with and without it, behind the start spot at night,
  the best of three runs each (M5 Max, 3200x1800 from 50%, k 1024, shadows,
  AO 1, fog 0.01, wind on, no viewer window open).
- **The guided tour** (`tour.ts`, `leadIn.ts`, `tourScript.ts`): out to the
  ring from wherever the cart is, round the trunks if it starts in a grove,
  a stop at each of the 20 signs, and home to the redwood in about ten
  minutes. `Tour.swift` and `LeadIn.swift` plan and drive
  it. From 29 starts the route and the stops are the game's, the stops come
  within 5 frames of the game's, and the cart ends within 2 mm of it.
  From home the cart turns round the other way, a mirror image: it starts
  facing directly away from the road. `TourGuide.swift` shows the game's
  cards and reads them in the system's voice. With no tour under way it
  costs nothing measurable: 9.26 ms before and 9.28 after, riding at the
  start spot at sunset, the best of six runs each (M5 Max, 2560x1440 from
  50%, k 1024, shadows, AO 1, fog 0.01, wind on, no viewer window open). On
  the tour it draws the lantern trail's 20 lanterns.
- **The redwood's floodlights and the night tree light.** At night the
  redwood glows from its ring of six lamps (`CorpusRedwood.tsx`,
  `Uplights.tsx`) at 0.4 of the game's strength, which read too bright here,
  and half the fog is lifted off it, so it reads from across the forest. The book tree nearest the camera, which stands in for
  the rider, glows too (`Trees.tsx` `treeLight`): fully within 16 m of its
  trunk, not at all past 32. Both are glows in the surface's own color, not
  lights, as in the game. They cost about 0.2 ms: 20.3 ms before and 20.5
  after, medians of nine runs, with both in view at night (M5 Max, 3200x1800
  from 50%, k 1024, shadows, AO 1, fog 0.01, wind on, `conifer-sunset`, no
  viewer window open).
- **The rest of the lighting is a placeholder.** Sun, sky and ground ambient,
  a little translucency, ACES tone mapping. Bounce light comes later.

## Seasons

Every export holds all four seasons, and N switches them live, as the
game's HUD season button does. A season changes the leaf colors (conifers'
evergreen needles, the maple's own autumn reds, the season's palette shifted
per species for the rest), which broadleaf leaves show (half in spring, 70%
in autumn, a tenth in winter, as `Trees.tsx` `keepLeaf` keeps them), the
grass and rock colors, the bark tint, the ground and grove patches (autumn's
floor is the leaf-litter photo), the redwood's needles and the sky dome. The
sun stays where it is; the game's season button does not move it either. The cull pass skips a dropped leaf's spray, and the sway pass
shrinks its ray instance to a speck, so it casts no shadow. An export from before seasons were baked does not load;
export it again.

## Time of day

Every export holds the times the game's HUD clock steps through, on the
export's date, and L switches them live: dawn and dusk (the sun 4 degrees
up), day (the place's solar noon), noon (the sun overhead), twilight and
night. An export made with `--time sunrise`, `--time sunset` or an ISO time
has that one too, and starts on it. The time changes the light, sky dome,
moon, stars, planets, meteors and exposure. It also changes the sign lamps and floodlights
and the point lights, beacons and glowing brass, by the game's rule (`sky.ts`
`lamps`).
`export_exhibits.mjs` writes each exhibit as it is at night, with what the
day changes. Views of six places match the one-time exports to render
noise, at sunset and at night. It costs nothing measurable: the oak grove at
sunset is 23.5 ms before and 23.3 ms after (M5 Max, 3200x1800 from 50%,
k 1024, shadows, AO 1, fog 0.01, wind on, `--date 2026-06-29`, no viewer
window open). An export with one time of day does not load; export it again.

## Checks and measurements

`--check` compares the viewer's CPU copy of the shader's composition
(`ForestExport.worldLeaf`) with `flattenSprays`. Make the reference with
`web/scripts/forest3d/spray_ref.mjs`. On the willow grove (grove 5, 20
leaves across slots and ranks) they agree to 1.2e-7 m in position. The
check covers the math, not the shader itself; the snapshots cover that.

Ambient occlusion, fog and wind are on by default now; every timing below was taken without them (`--ao 0 --fog 0 --wind 0` today), unless the line says otherwise.

GPU time per frame on an **Apple M5 Max**, 1920x1080, export at N = 128 and
reach 1.5, **no fog**, `k` = 128. This is not the base M3 budget, which is
still to be measured.

| View | Tiers off (`--lod 0`) | `--lod 30` |
|---|---|---|
| Willow grove from 40 m | 8.8M leaves, 11.9 ms | 1.1M leaves, 2.4 ms |
| Home spot, ground level | 13.1M leaves, 31.7 ms | 0.9M leaves, 2.9 ms |
| Inside the oak grove, eye level | 7.0M leaves, 21.2 ms | 2.1M leaves, 7.2 ms |
| Whole forest from above | 52.2M leaves, 102 ms | 1.6M leaves, 4.2 ms |

Shadows add about 1 ms: the oak grove view is 9.4 ms without them and
10.5 ms with them (408,364 instances over 2M prototype triangles, built in
0.1 s).

Before GPU culling (one draw per grove, groves culled on the CPU), the home
view drew 20.3M leaves in 50.8 ms.

The oak grove at `--lod 30` and `--lod 0` look the same at a glance.
Tier changes pop, because nothing blends between tiers yet.
