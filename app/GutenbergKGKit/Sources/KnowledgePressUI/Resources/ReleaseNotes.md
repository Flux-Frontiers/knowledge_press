# Release Notes -- v1.61.0

> Released: 2026-12-01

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

---

_Full changelog: [CHANGELOG.md](CHANGELOG.md)_
