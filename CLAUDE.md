# knowledge_press

The Knowledge Press app (iPhone, iPad, Mac) and Knowledge Press Forest (web).
Both read a GutenbergKG corpus. This repo is public: keep private notes,
device details and App Store business out of it.

## Layout

- `app/` -- Swift. `GutenbergKGKit` (shared package; the Metal forest
  renderer is in `Sources/NativeForest`), `ios/` and `macos/` (XcodeGen
  projects; `project.yml` is the source, the `.xcodeproj` is generated),
  `ForestViewer` (the desktop Forest Viewer and movie maker), `ForestPad`
  (an iPad test bed for the Metal forest; nothing in it ships).
- `web/` -- the forest in TypeScript and Vite.
- `docs/` -- the MkDocs site. `app/RUNBOOK.md` and `docs/APP_INTERNALS.md`
  explain how the app works.
- `scripts/check_version.py` -- every file that carries the version.

## Branches

- Branch from `develop` and open PRs with `--base develop`. `main` moves
  only on release. Never push `main` onto `develop`.
- When merging `develop` into `main`, do not delete `develop`.
- After a release, fast-forward `release` to `main` at the tag
  (`git push origin origin/main:release`). Never force it.
- Several sessions share the main checkout. Do your work in your own
  worktree, and never switch or commit to the branch the main checkout has.

## Build and test

Use the `build` skill for every build, install and archive; use the
`release` skill to cut a version. The tests:

- Web: `cd web && npm test` and `npx tsc --noEmit`, after any `web/` change.
- Swift: `cd app/GutenbergKGKit && swift test`.
- Metal viewer: `make viewer-test`.

Run `make ios-stage-native` before `make ios-build`, or the build packs a
stale forest.

## Forest rules

- Web and Metal stay in sync: every forest change lands in both. iPhone,
  browsers and iPads under 8 GB run the web forest; Macs and iPads with
  8 GB or more run Metal.
- Every frame rate states its fog level.

## Ask first

- Anything that uploads to Apple (`ios-upload`, `mac-upload`, notarizing).
- Headless browser checks: they take focus. Prefer a dev build the user
  can try.

## Code graphs

`.tscodekg` indexes `web/` and `.swiftkg` indexes the Swift code. Git tracks
only their snapshots; the index files are local, so a fresh worktree has none.
Query them with the `tscodekg` and `swiftkg` CLIs before falling back to `rg`.
