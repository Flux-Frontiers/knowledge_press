<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/knowledgepress_banner.png">
    <img src="assets/knowledgepress_banner_paper.png" alt="Knowledge Press: genres, books, passages" width="720">
  </picture>
</p>

[![Version](https://img.shields.io/badge/version-2.1.0-blue.svg)](https://github.com/Flux-Frontiers/knowledge_press/releases)
[![DOI](https://img.shields.io/badge/DOI-10.5281%2Fzenodo.22969736-blue.svg)](https://doi.org/10.5281/zenodo.22969736)
[![License: Elastic-2.0](https://img.shields.io/badge/License-Elastic%202.0%20%7C%20app%20proprietary-blue.svg)](LICENSE)
[![Platforms](https://img.shields.io/badge/platforms-iOS%2026%20%7C%20macOS%2026%20%7C%20web-lightgrey.svg)](app/RUNBOOK.md)
[![App](https://github.com/Flux-Frontiers/knowledge_press/actions/workflows/app.yml/badge.svg)](https://github.com/Flux-Frontiers/knowledge_press/actions/workflows/app.yml)
[![Web](https://github.com/Flux-Frontiers/knowledge_press/actions/workflows/web.yml/badge.svg)](https://github.com/Flux-Frontiers/knowledge_press/actions/workflows/web.yml)

# The Knowledge Press: The Forest

This repository is the source of The Knowledge Press, an app on the App Store
for iPhone, iPad and Mac, and of Knowledge Press Forest, the same library as a
forest you drive through in a browser. Both read a
[GutenbergKG](https://github.com/Flux-Frontiers/gutenberg_kg) corpus: 261
public-domain books and four diaries in 20 genres.

*Author: Eric G. Suchanek, PhD -- Flux-Frontiers, Liberty TWP, OH*

## Get the app

<p align="center">
  <img src="assets/brand-system/seal.svg" alt="The Knowledge Press seal" width="96">
</p>
<p align="center">
  <a href="https://apps.apple.com/us/app/the-knowledge-press/id6812116080"><img src="https://tools.applemediaservices.com/api/badges/download-on-the-app-store/black/en-us?size=250x83" alt="Download on the App Store" height="54"></a>
  &nbsp;&nbsp;
  <a href="https://apps.apple.com/us/app/the-knowledge-press/id6812116080?mt=12"><img src="https://tools.applemediaservices.com/api/badges/download-on-the-mac-app-store/black/en-us?size=250x83" alt="Download on the Mac App Store" height="54"></a>
</p>

| Where | Link | Needs |
| --- | --- | --- |
| iPhone and iPad | [The Knowledge Press on the App Store](https://apps.apple.com/us/app/the-knowledge-press/id6812116080) | iOS or iPadOS 26 |
| Mac | [The Knowledge Press on the Mac App Store](https://apps.apple.com/us/app/the-knowledge-press/id6812116080?mt=12) | macOS 26 on Apple silicon |
| Browser | [Knowledge Press Forest](https://flux-frontiers.github.io/knowledge_press/) | A current browser |

The app is free. On-device answers need Apple Intelligence turned on. Without
it you can still search, read the passages, and browse and read the books.

## What's new in 2.1.0

- **Leaf fall.** Through autumn the broadleaf trees lose their leaves day by
  day, and the fallen leaves color the floor under each grove until the
  winter solstice. Seven groves grow new trees, among them a ginkgo, a larch,
  a fig and a copper beech, and every grove changes with the seasons.
- **The Metal forest on iPad.** An iPad with 8 GB of memory or more draws the
  forest with Metal, as the Mac does, driven by touch or an attached keyboard.
- **Flights over the forest.** The Cyberwing crosses the sky about every five
  minutes and now and then lands at the Landing Field with a crate of books.
  The Book Courier airship passes over the redwood, and the Mooring Mast
  stands at the forest's edge. Catching a crate starts **Courier**, the eighth
  achievement.
- **Sounds that follow the ear.** Forest sounds is a 0 to 100% slider in
  every forest, and its low end is now truly quiet. When a holiday show
  starts with the sounds off or Silent mode on, a button offers its sounds
  for that show.
- **Also:** an Exhibits tab in Browse (X on a keyboard), stone curbs on
  every road, clouds that hide the stars, and brighter bark in the Metal
  forest.

[CHANGELOG.md](CHANGELOG.md) lists every change.

## What the app does

- **Answers from the books.** Ask a question and the app searches the whole
  library by meaning and by exact wording, then writes an answer from the
  passages it found. Every answer lists its sources.
- **Works offline.** The books, the search index and the language model
  (Apple Foundation Models) are on the device. A question is not sent
  anywhere, and the app works in airplane mode.
- **Has no account and no tracking.** No sign-in, no analytics and no
  advertising. [What leaves your device](docs/app/privacy.md) covers the two
  optional engines that use a network: Apple's Private Cloud Compute and a
  worker you run yourself.
- **Reads and listens.** Browse by genre, open any book, read it chapter by
  chapter, or have a chapter read aloud.
- **Grows the library as a forest.** Every book is a tree, and every passage
  is a leaf. A **Tree** button on a book or a citation takes you to its tree,
  and a tree's card asks a question about its book.

## The native forest in the Mac and iPad app

On the Mac, and on an iPad with 8 GB of memory or more, the app draws its
forest with Metal. The renderer is the
`NativeForest` target of the app's Swift package, not a web view.

**The picture**

- **Twig sprays.** Each passage is a branchlet of real leaves at the species'
  real blade length, up to 1,024 leaves a spray. Conifers carry shoots of
  needles.
- **Ray tracing on M3 and later.** Sun and moon shadows and sky shading are
  ray traced. M1 and M2 have no ray-tracing hardware, so they get shadow maps
  and a sky grid that darkens crowns and grove floors the same way.
- **MetalFX upscaling.** The forest renders at a fraction of the window's size
  and the temporal upscaler anti-aliases the foliage.
- **Fog and wind.** Height fog is shadow-tested against the sun, which gives
  sun shafts through the canopy. Sprays sway with their crowns, and the
  shadows follow.
- **Picture levels.** Best, High, Balanced and Fast set shadows, sky shading
  and leaves together. Automatic, the default, steps down from the best level
  only if the forest runs slowly.

**The sky and the seasons**

- The sky opens on the sky outside at that moment and moves with it: sun,
  moon and phase, stars, the five naked-eye planets, and meteors at their real
  rates. With your permission it uses your location for true sunrise and
  sunset.
- The forest opens in the date's season. Spring, summer, autumn and winter
  switch live, and so does the time of day. Through autumn the broadleaf
  trees drop their leaves day by day, and the fallen leaves lie under them
  in their autumn colors.
- Weather, when you turn it on, brings drifting clouds, mist and fog. Sounds
  follow the hour:
  crickets and frogs from dusk, a dawn chorus, birdsong by day.

**The game**

- Drive the lantern cart round the groves, or take the guided tour, read
  aloud if you like.
- Stop at a tree to press its book, open it in **Browse**, or ask a question
  about it.
- Search by title, author, genre or word. The trees that answer keep their
  leaves, the rest go bare, and lanterns lead to the nearest.
- See the whole forest from above in god's eye, click a tree, and fly down to
  it.
- Follow the minimap: the ring roads, the groves, the exhibits, a search's
  answers and you. Click a grove to go to its marker.
- Play the timeline to grow the forest by literary date, year by year.
- Play a moot: two books talk about a topic, each from its own text, read
  aloud in voices that fit the two authors. With a worker set in the app's
  Settings, hold a new one on a topic you choose.
- Earn the 13 quests and eight achievements, with fireworks over the trees.
  The Wayfarer's Wheel beside the redwood lights a stud for each grove the
  tour has stopped at.
- Keep your progress. The app saves it, and takes over what you had in the
  Mac app's earlier web forest.

On iPhone, and on an iPad with less memory, the app carries the web forest inside it, where it works
without a network. [The forest in the app](docs/app/forest.md) has
the details.

## Knowledge Press Forest on the web

[Knowledge Press Forest](https://flux-frontiers.github.io/knowledge_press/)
is the same forest in a browser: Vite, React and Three. Each genre grows as a
real tree species, from English oak for philosophy to European larch for natural
history, in groves on two ring roads around a redwood that stands for the
whole corpus. A tree's size follows its book, one leaf for each passage, and
its shape follows the species.

<p align="center">
  <a href="https://flux-frontiers.github.io/knowledge_press/?tree=the_diary_of_samuel_pepys_complete"><img src="docs/assets/trees/the_diary_of_samuel_pepys_complete.jpg" alt="The Diary of Samuel Pepys as a tree: a tall single trunk with its leaves in coils up its length" width="270"></a>
  <a href="https://flux-frontiers.github.io/knowledge_press/?tree=hamlet"><img src="docs/assets/trees/hamlet.jpg" alt="Hamlet as a tree: a small weeping willow with drooping limbs" width="270"></a>
  <a href="https://flux-frontiers.github.io/knowledge_press/?tree=moby_dick"><img src="docs/assets/trees/moby_dick.jpg" alt="Moby Dick as a tree: a sugar maple with a broad oval crown on a straight trunk" width="270"></a>
</p>

*The Diary of Samuel Pepys*, *Hamlet* and *Moby Dick*, from the
[book gallery](https://flux-frontiers.github.io/knowledge_press/docs/forest/gallery/).
Each picture opens the forest beside that tree.

## The source of a shipping app

`app/` is the complete source code of the app that Apple reviews and
distributes. The books it carries come from the GutenbergKG corpus.
It is not a sample or a cut-down edition.

- **One channel.** The App Store is the only way the app reaches anyone.
  `make ios-archive` and `make mac-archive` build the store archives from this
  tree. There is no Developer ID or DMG build.
- **Signed and sandboxed.** Store builds are signed with an Apple Distribution
  certificate and run in the App Sandbox. The Mac app's entitlements are
  declared in [`app/macos/project.yml`](app/macos/project.yml): the sandbox,
  outgoing network connections, files you choose, location for the forest's
  sunrise and sunset, and Private Cloud Compute.
- **Privacy manifests.** Each platform declares what it uses in its
  `PrivacyInfo.xcprivacy`.
- **A check on every archive.**
  [`scripts/check_private_api.py`](scripts/check_private_api.py) reads every
  binary in an archive and fails if a debug-only private call was compiled in.
  It runs after the archive is made and again before the upload.
- **No credentials in the tree.** Certificates, profiles and App Store Connect
  keys stay on the build machine.

You may read the app's source, and build and run it on hardware you own, to
evaluate it, study it, verify these claims or contribute. You may not
redistribute it or publish it to any store; see [`app/LICENSE`](app/LICENSE).

To compile the app without an Apple account or a signature, run
`make ios-check` or `make mac-check`. To build a signed app, you need your own
Apple developer team; [`app/RUNBOOK.md`](app/RUNBOOK.md) covers it.

## What is in the repository

| Directory | What it is | License |
| --- | --- | --- |
| [`app/`](app/) | The Knowledge Press for iPhone, iPad and Mac. Swift, XcodeGen. | Proprietary, see [`app/LICENSE`](app/LICENSE) |
| [`app/GutenbergKGKit/`](app/GutenbergKGKit/) | The app's Swift package: search and synthesis (`GutenbergKGKit`), the shared SwiftUI interface (`KnowledgePressUI`), and the Metal forest (`NativeForest`, macOS only). | Proprietary |
| [`app/ForestViewer/`](app/ForestViewer/) | A developer window over `NativeForest`, for snapshots, checks and timings. It does not ship in the app. | Proprietary |
| [`app/fm-repro/`](app/fm-repro/) | A standalone reproducer for Apple. | Elastic-2.0 |
| [`web/`](web/) | Knowledge Press Forest. Vite, React, Three. | Elastic-2.0 |
| [`docs/`](docs/) | The Forest user guide and the app guide, built by mkdocs. | Elastic-2.0 |
| [`assets/brand-system/`](assets/brand-system/) | The press seal, lockups and colors. | Trademarks, see [`TRADEMARK.md`](TRADEMARK.md) |

The names and artwork are covered by [`TRADEMARK.md`](TRADEMARK.md), not by
either license.

## Documentation

The [Forest user guide](https://flux-frontiers.github.io/knowledge_press/docs/)
and the app guide are built from `docs/` by mkdocs and published beside the
forest. To build them locally into `site/`, run `make docs-install` and then
`make docs`.

| You want to | Read |
| --- | --- |
| Ask the app your first question | [Getting started with the app](docs/app/getting-started.md) |
| Play the forest for the first time | [Getting started with the forest](docs/forest/getting-started.md) |
| Know how the app is built | [Inside the app](docs/APP_INTERNALS.md) |
| Go from a built corpus to the app answering on a phone with the network off | [`app/RUNBOOK.md`](app/RUNBOOK.md) |
| Know the web forest's controls and layout | [`web/README.md`](web/README.md) |
| See what changed in each release | [`CHANGELOG.md`](CHANGELOG.md) |

## Where the corpus comes from

Nothing here builds a corpus. The app searches the packs that
`gutenkg export-swift` writes, and the web forest's catalog is written by
`gutenkg export-web-catalog`; both are gutenberg_kg commands. The Makefile looks
for a gutenberg_kg checkout next to this one; point it elsewhere with
`GUTENBERG_KG_DIR=/path/to/gutenberg_kg`.

## Quick start

```bash
# App: compile for a device without signing (no phone or account needed)
make ios-check
make mac-check

# App on your devices, with the corpus exported in gutenberg_kg
make ios-push-all

# Mac app, signed for development with your own developer team, with the
# corpus exported in gutenberg_kg and the native forest
make mac-stage-native
make mac-dev-run

# Web forest
make web-dev

# The native forest in its developer window, and its movie maker
make viewer-run
make cinema
```

`make mac-stage-native` exports the forest into the Mac app, and says what to
run first if the ground photos are not in the local cache. Run it again after
a change to the forest's export.

## A single tree as an image

The forest's trees are grown by the same rules as gutenberg_kg's Python
viewer, so any one of them can be rendered there as a still. From the
gutenberg_kg checkout:

```bash
gutenkg quilt --book Pepys --still                  # one 1600x1600 PNG in renders/quilts/
gutenkg quilt --book Hamlet --still --season winter --size 2400
```

`--plain`, `--season`, `--zoom` and `--size` apply. Without `--still`, the
same command renders a Looking Glass light-field quilt.

## History

This code lived in gutenberg_kg until September 2026 and was split out with
its history intact. Its commit messages refer to gutenberg_kg pull requests by
number.

## Citation

If you use The Knowledge Press in your research or project, please cite it:

> Suchanek, E. G. (2026). *The Knowledge Press: Reading a GutenbergKG Corpus* (Version 2.1.0) [Software]. Flux-Frontiers. https://doi.org/10.5281/zenodo.22969736

```bibtex
@software{suchanek_knowledgepress,
  author    = {Suchanek, Eric G.},
  title     = {The {Knowledge Press}: Reading a {GutenbergKG} Corpus},
  version   = {2.1.0},
  year      = {2026},
  publisher = {Flux-Frontiers},
  doi       = {10.5281/zenodo.22969736},
  url       = {https://github.com/Flux-Frontiers/knowledge_press},
}
```

The same metadata is in [`CITATION.cff`](CITATION.cff).
