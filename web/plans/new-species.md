# Plan: sugar maple and Douglas fir

Status: proposed, 2026-11-30. Branch `claude/funny-euler-r32of1` in knowledge_press
and kg_utils.

## Why

The forest grows nine species for 21 genres, so several genres share a tree.
The two biggest overlaps:

- **American literature (27 books)** grows chestnut, the same tree as English
  literature (38) and biography (12): three groves that look alike.
- **Natural history (7)** grows silver fir, the same tree as science fiction (16).

A Gemini prototype (AI Studio, five species: Douglas fir, white oak, silver
birch, red maple, Scots pine) prompted this review. Its per-species builder
functions don't fit our engine, where a species is data (a `Habit`) and the
book's chunks drive the growth. So nothing is ported from it; only the species
choice is reused:

| Gemini species | Decision |
|---|---|
| Red maple, *Acer rubrum* | **Add** for american-literature. A new crown, a new leaf, red autumn foliage. |
| Douglas fir, *Pseudotsuga menziesii* | **Add** for natural-history (named for the naturalist David Douglas). |
| Silver birch | Already grown. |
| White oak | Skip: the same habit as our English oak. |
| Scots pine | Later (phase 3): its look depends on bark that turns orange higher up the trunk, which our one-texture bark can't show. |

## App Store safety

The app is live on the App Store; nothing here may change it by accident.

- The iOS and macOS apps bundle a copy of `web/dist` that is fixed when the
  archive is made (`make ios-archive` / `mac-archive` stage it into
  `app/*/Forest`). The live app changes only when a new build is submitted.
- The Swift side never names a species (no matches for `species` in `app/`),
  and the forest bridge carries books, not trees.
- GitHub Pages deploys only from `main` (`.github/workflows/web.yml`). Work
  on this branch reaches no user until it is merged and released.
- No species index is saved: bookmarks, resume and deep links store book
  slugs and genres. Still, **new species are appended** to `SPECIES`, never
  inserted, so the existing nine keep their indices and bark materials.
- **Botanist achievement (must fix before a maple build ships).**
  `achievements.ts` sets the gold tier at `t.species`, every species in the
  forest, and computes the tiers live. With 11 species, a player who already
  earned gold ("all 9 kinds of tree") drops to silver. A player who pressed
  American-literature books also loses those presses from chestnut, because
  they now count as maple. **Decision (2026-11-30): no code change.** Adding
  books or groves already lowers Reader and Explorer gold the same way.
  A note in `docs/forest/reading.md` tells players the "every" levels count
  what is in the forest now. The maple's CHANGELOG entry repeats it for
  Botanist.
- Before any App Store build: run the full web suite, `npm run build`,
  `make ios-build` on a device, and walk both new groves. The `release` and
  `build` skills cover the rest.

## Source of truth

`kg_utils.viz3d.species.SPECIES` (Python, Z-up) is the source of truth;
`web/src/game/species.ts` mirrors it by hand. The two tables already differ
in one place:

| species | field | web | python |
|---|---|---|---|
| fir | clearBole / clear_bole | 0.16 | 0.10 |
| fir | lift | 0.2 | -0.3 |

The web values are the later fix (the comment in `species.ts` explains why the
low tier sagged onto the grass). **Copy them back to Python** in phase 1.

Field names map as follows: `clearBole` = `clear_bole` and `pipeExp` =
`pipe_exponent`; every other field has the same name in both tables.
Python's `plumb_trunk` has no web field: the web trunk is always plumb.

## Phase 1: kg_utils (Python)

1. `src/kg_utils/viz3d/species.py`:
   - Sync the fir (`clear_bole=0.16`, `lift=0.2`) with a comment.
   - Add `"maple"` and `"douglas"` habits (starting values below).
   - Update the "nine" wording in the module docstring, in the `SPECIES`
     comment and in `viz3d/__init__.py`.
2. `tests/test_viz3d_species.py`: change `len(table) == 9` to 11, and add
   growth tests for the new species mirroring the existing per-species tests
   (crown within its envelope, trunk reaches the crown).
3. Add `scripts/species_table.py`, which writes `species_table()` as JSON for
   the web parity test (phase 2, step 6).
4. README species list, CHANGELOG `[Unreleased]`.
5. Run `pytest tests/test_viz3d_species.py`, then the full suite. Releasing
   uses the kg_utils `release` skill and is a separate decision: the web never
   imports the Python package, so the release doesn't block phase 2.

### Starting habits (to be tuned in the preview, phase 2, step 4)

| field | maple (*Acer rubrum*) | douglas (*Pseudotsuga menziesii*) |
|---|---|---|
| envelope | ovoid | cone |
| width | 1.0 | 0.85 |
| clearBole | 0.25 | 0.30: old Douglas firs shed their lower limbs |
| leader | 0.35 | 0.95 |
| whorl | 1 | 1 |
| spread | 1.0 | 0.7 |
| lift | 1.1 | 0.1 |
| tropism | 0.22: limbs ascending | 0.28 |
| influence | 12 | 12: not below, see the 0.25.1 fir note |
| step | 1.0 | 0.85 |
| jitter | 0.13 | 0.09 |
| pipeExp | 2.2 | 2.5 |
| droop | 0.04 | 0.25: drooping side shoots, unlike the stiff silver fir |

The Douglas fir has to read differently from the silver fir at a distance.
The levers are taller bare trunk, narrower cone and droop, so tune those
first. If it still looks like a clone of the fir, drop it rather than ship a
near-duplicate.

## Phase 2: knowledge_press web

1. **`species.ts`**
   - Extend `SpeciesName` with `"maple" | "douglas"`.
   - Add `MAPLE_HALF`: a palmate leaf with three main lobes and two small
     basal ones, sharp sinuses and a few teeth. Keep it under ~45 triangles,
     like the pine and fir sprays (the leaf count is the cost that matters).
     `smooth: false`.
   - Douglas leaf: a variant of the `FIR_HALF` generator with shorter,
     blunter needles, built by the same generator with other numbers.
   - `foliageShift`: maple `[0, 0.02, 0.02]`; douglas `[0.03, -0.06, -0.08]`.
     It is unused while `evergreen` is set (see `Trees.tsx`), but keep it
     sensible.
   - `GENRE_SPECIES`: `american-literature: "maple"`, `natural-history: "douglas"`.
   - Update the "Habits mirror" comment.
2. **Autumn colour (new feature)**
   - Add an optional `seasonFoliage?: Partial<Record<SeasonName, string[]>>`
     to `Species`. Maple autumn colours: `#C8281E #E0452B #A3191B #F06A2A
     #D9A23A`.
   - In `Trees.tsx` (the `foliage` const near line 364), prefer
     `species.seasonFoliage?.[palette.name]` over `palette.foliage`, and skip
     `foliageShift` when it is used: the colours are already the species' own,
     like the evergreen colours.
   - This is the first species to override a season's colours. The autumn
     blurb in `seasons.ts` ("Colour by genre still holds") stays true.
3. **Bark**: two ambientCG CC0 sets, 1K JPG colour and normal maps,
   downscaled to 384 like pine, birch, willow and poplar.
   - Maple: smooth grey bark breaking into long plates (search "Bark", grey,
     not furrowed).
   - Douglas: thick, deeply furrowed red-brown (distinct from `fir_*`'s Bark014).
   - Add rows to `public/textures/bark/CREDITS.md`, and set `barkAspect` from
     the image size.
4. **Tune** in `species-preview.html` (`?chunks=250,1000,2500`, side and top
   views). Add both to `REP_GENRE` in `src/preview/speciesPreview.ts`. Check
   at every size:
   - the crown fills its envelope;
   - no limb spirals or grows back down;
   - the trunk is thinner than the bole.

   Copy the tuned numbers back to Python (phase 1).
5. **Signposts, HUD, About**: these read `SPECIES` and `speciesFor`, so they
   update themselves. Check that the About dialog groups genres under the new
   trees and that the grove signpost shows *Acer rubrum* and
   *Pseudotsuga menziesii*.
6. **Parity test (new)**: commit `web/tests/fixtures/species_table.json`,
   generated by kg_utils `scripts/species_table.py`. A test fails if any
   `SPECIES[i].habit` differs from it, which catches drift like the fir's.
   Regenerate the fixture whenever Python changes.
7. **Cost check**: `Trees.tsx` builds one bark material and one leaf geometry
   per species, so two more species means more draw calls in a full view.
   - Compare frame time against `main` on the drone/tour script, on an iPad
     and in desktop Safari.
   - The new leaf triangle counts must stay within the existing range.
8. **Docs**:
   - `docs/forest/the-forest.md` and `docs/forest/gallery.md`, which list
     species per genre;
   - `CHANGELOG.md` `[Unreleased]`;
   - `web/FEATURES.md` if it lists species.

## Phase 3 (later): Scots pine and bark tint by height

- Add a per-species tint that changes with height on the bark material (a
  `barkGradient: [lowHex, highHex, fromFrac, toFrac]` passed into the bark
  shader as world-y over tree height).
- Then add *Pinus sylvestris*, with dark scaly lower bark and cinnamon-orange
  upper bark. A candidate home is german-literature, now blackthorn with
  horror; decide when we get there.
- The same tint could give birch its dark base.

## Verification

- kg_utils: `pytest` green.
- web:
  - `npm test`, including the new parity test;
  - `npm run build` (tsc + vite);
  - Playwright screenshots of the species preview, plus in-game shots of the
    American-literature and natural-history groves in summer, autumn and
    winter.
- Manual: walk both groves on an iPad build (`build` skill) for the frame time.

## Order of work

1. ~~kg_utils: fir sync, the JSON script, tests for the current nine.~~
   Done (kg_utils `claude/funny-euler-r32of1`). The 0.25.0 fir regression
   guard now restores the whole 0.25.0 fir (influence 7 with the old low
   tier): with the synced tier, influence 7 alone no longer wanders.
2. ~~web: parity test against that fixture.~~ Done: `tests/species.test.mjs`,
   fixture `tests/fixtures/species_table.json`. It passes on the nine and
   fails when the fir is set back to the old Python values.
2b. ~~Botanist~~: a note to players instead of a fix (see App Store safety).
3. ~~Maple~~: done as a **sugar maple** (*Acer saccharum*), New England's
   tree.
   - **History:** a red maple was planned; a Japanese maple was tried for its
     look, then dropped, because a Japanese tree doesn't fit American
     literature. The other groves follow a cultural logic: the London plane
     for French literature, birch for Russian, the willow for Shakespeare.
     Keep the Japanese maple in mind if a Japanese-literature genre is ever
     added.
   - **Habit:** ovoid, `leader` 0.35, `clearBole` 0.25, `tropism` 0.14,
     `width` 1.25.
   - **Leaf:** five lobes, about 43 triangles.
   - **Bark:** Bark 011.
   - **Colour:** autumn via `seasonFoliage`.

   Lessons from tuning:
   - **`width` is pinned by the layout.** The ring layout follows grove
     sizes, and exhibits are placed by clearance from trunks, so the grove
     has to stay the size the chestnut's was (49.6 m).
     - Too wide (Japanese maple at 1.5, sugar maple at 1.3): the grove
       reached 52-59 m and the Darrieus and mast moved 30-40 m.
     - Too narrow (sugar maple at 1.1 and 1.15): 46-49 m, and every exhibit
       moved, some 200 m.
     - Even 1.22 moved two. 1.2 and 1.25 give 50.0 m and move nothing.
     - So check exhibit positions, not just reach, for any species change.
   - **`tropism`** above about 0.2 tips more blades below the horizontal.
     The old leaf test failed on that (it wanted 70% of tips pointing up);
     every face still turned to the sky. See the note on the face-tilt test
     below.
   - **`leader`** near 0 on a low trunk leaned trunks up to 38 deg before
     the first fork.
4. **Still to do before merge:** re-render the gallery portraits
   `moby_dick`, `adventures_of_huckleberry_finn` and
   `on_the_origin_of_species_charles_darwin` on a Mac (`make docs-gallery`, or
   `node scripts/gallery.mjs` with those three slugs). The text already says sugar maple.
   Headless Chromium in the cloud container ran out of memory rendering them.
5. ~~Douglas fir~~: done, for natural history.
   - **Habit:** cone, `leader` 0.95, `clearBole` 0.3, `droop` 0.15,
     `tropism` 0.2, `width` 1.0.
   - **Leaf:** short, blunt needles all round the twig.
   - **Bark:** Poly Haven `pine_bark`, 512 x 512.
   - **How it differs from the silver fir:** a taller, darker bare trunk, a
     crown that starts higher, and limbs that dip at their ends.

   Tuning:
   - **`width`:** 0.85 shrank the grove from 22.61 to 20.7 m and moved eight
     exhibits; 1.0 keeps it at 22.61 m, and no exhibit moves.
   - **`tropism`:** 0.28 gave 66% of blade tips pointing up; 0.2 gives 69%.
     By face tilt, which is what the leaf test now checks: 77% of faces lie
     within 45 deg of the sky, average tilt 28 deg (silver fir 83%, 24 deg).
   - **Gallery:** `on_the_origin_of_species_charles_darwin` needs
     re-rendering too.
5b. ~~Leaf test~~: `tests/trees.test.mjs` checked that 70% of blade *tips*
   pointed above the horizontal, on the catalog's first eight books (all
   American literature, so only ever one species). That stood in for "leaves
   face the sky", and loosely: the silver fir lies flattest of all, yet only
   54% of its tips point up.
   - **Now:** every leaf of every book must have its face, as drawn (the
     emitLeaves quaternion), turned to the sky, and at least 60% must lie
     within 45 deg of it.
   - **Data:** the lowest of the 265 books is 61%, Aristotle's *Poetics*, an
     oak.
   - **Check:** flipping the faces in a scratch build fails it at the first
     leaf.
6. Docs, CHANGELOGs, cost check.

No PRs until asked.
