# Release Notes -- v2.2.0

> Released: 2026-12-22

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

---

_Full changelog: [CHANGELOG.md](CHANGELOG.md)_
