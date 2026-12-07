# Forest Rendering Optimization & Hardening Plan

**Status:** Draft (assessment-backed implementation plan)  
**Baseline:** `develop` @ `05c563b` · `web` v1.60.0 (`three ^0.187.0`, `@react-three/fiber ^9.7.0`, `react ~19.2.0`)  
**Analysis Basis:** `tscodekg` 0.8.2 (786 nodes, 2,389 edges, 106 modules), `swiftkg` 0.5.1 (2,969 nodes, 6,555 edges, 109 modules), and direct source audit of the WebGL/R3F rendering pipeline and Swift `WKWebView` host.  
**Status Review:** 2026-12-07 against `develop` @ `e89eae8`, `web` v1.61.0: 1 of 8 items done, 1 tested with nothing to build, 2 merged in PR #270, 1 merged in PR #273, 1 merged in PR #275, 1 merged in PR #280, 1 done on a branch, none open. See [Current Status](#current-status-2026-12-07).

---

## Executive Summary

The forest renderer (`web/src/game/`) is already well architected — per-grove bark batching, `InstancedMesh` foliage, vertex-shader `bookYear` timeline gating, shader-injected night lighting without extra Three.js lights, Solstice-inspired area-preserving leaf LOD, texel-snapped shadow caching, and off-main-thread tree generation.

No structural rewrite is needed. The items below are ordered strictly by user-visible impact and risk reduction: **iOS/WebKit stability and peak memory first**, followed by **desktop GPU power/fill-rate**, **React and per-frame CPU overhead**, and **draw-call hygiene + Three.js upgrade guardrails**.

### Priority Overview

| Priority | Item | Primary Target(s) | Impact | Effort | Status (2026-12-07) |
|---|---|---|---|---|---|
| **P0.1** | Transfer TypedArrays from `forestWorker.ts` instead of cloning | `forestWorker.ts`, `forest.ts` | Halves peak RAM during startup/regrow (protects iOS `WKWebView` Jetsam) | Low | **Done** (`f7b7c7d`) |
| **P0.2** | Add WebGL context-loss recovery (`webglcontextlost` / `restored`) | `ForestCanvas.tsx`, `ForestApp.tsx` | Prevents permanent blank Forest tab after iOS backgrounding/memory pressure | Low–Med | Tested; nothing to build |
| **P1.1** | Enable shadow caching on desktop & split desktop-browser vs Mac-app GPU tiers | `Environment.tsx`, `Trees.tsx`, `shadowCache.ts` | Cuts idle/laptop GPU fill-rate & thermal load; avoids 8K shadow cliff on weak browsers | Low–Med | Done, PR #280; browsers only |
| **P1.2** | Eliminate synchronous main-thread `CorpusRedwood` rebuilds on timeline scrub | `CorpusRedwood.tsx`, `corpusTree.ts`, `forest.ts` | Removes frame hitches during timeline playback | Medium | Merged, PR #273; cause was the plaque |
| **P2.1** | Stop per-frame `URLSearchParams` parsing and `trees.indexOf()` scans in `useFrame` | `World.tsx`, `Trees.tsx`, `forest.ts` | Eliminates 60 Hz GC churn & $O(N)$ night-time scans | Low | Merged, PR #270 |
| **P2.2** | Isolate 5-second `sky` store updates from static `World` subtrees | `World.tsx`, `Uplights.tsx` | Stops full-scene React re-renders every 5 s | Medium | Done smaller, merged PR #275 |
| **P3.1** | Add Three.js shader-patch contract tests (`fadeShadowChunk` & `onBeforeCompile`) | `web/tests/` (via `make web-test`), `shadowFade.ts`, `Trees.tsx`, `Uplights.tsx` | Turns Three.js upgrade breakages into immediate CI failures | Low | Merged, PR #270 |
| **P3.2** | Tighten `ForestFloor` buffer sizing, share `UplightFixtures` & grove ring geometry, fix empty-grove `mesh.count` | `Environment.tsx`, `Uplights.tsx`, `World.tsx`, `Trees.tsx` | Reduces GPU buffer waste and ~12+ draw calls per exhibit | Low | Done on branch |

### Current Status (2026-12-07)

Checked by reading the source at `develop` @ `e89eae8` (`web` v1.61.0). No tests or profiles were run for this review.

- **Baseline drift.** HEAD is 132 commits past the `05c563b` baseline. Only 13 files under `web/src/game` changed, so the line references for the open items still hold.
- **The native forest.** This plan predates it. The Mac app is moving to the native Metal forest (`kgrag_priv/docs/FOREST_NATIVE_PLAN.md`), which leaves iPhone and iPad on the web forest. Release Mac builds ship the web forest until that plan's cutover step. After cutover the web forest's audience is iPhone, iPad and browsers, so the Mac-app branch of P1.1 is not worth building.
- **Recommended order for what remains:**
  1. P0.2 is closed: tested, nothing to build (see its Status).
  2. P2.1 and the rest of P3.1: merged in PR #270 (`15c3f18`).
  3. P1.2: merged in PR #273 (the plaque, not the tree). P2.2: done a smaller way in PR #275.
  4. P1.1: done, for browsers only, in PR #280.
  5. P3.2: done on branch `perf/forest-draw-calls`. Nothing is left open.

---

## P0 — Memory Safety & WebKit Stability

### P0.1 Transfer TypedArray Buffers Out of `forestWorker.ts`

- **Status (2026-12-07): Done.** Landed in `f7b7c7d` (2026-12-01), the day after the baseline, so the Problem below describes the code before that commit. The helper is named `forestBuffers` (`forest.ts` line 226), not `collectForestBuffers`. `forestWorker.ts` calls `buildForest` directly and posts with the transfer list; `web/tests/forestBuffers.test.mjs` covers the list and a handed-over forest. Still owed from Verification: the heap-peak profile.

- **Problem:** `web/src/game/forestWorker.ts` (lines 8–11) calls `postMessage({ id, forest })` without a transfer list. Structured cloning duplicates every `Float32Array`, `Uint32Array`, `Uint16Array`, and `Uint8Array` inside `forest.chunks[].bark`, `forest.leaves`, and `forest.corpusTree` across the worker/main-thread boundary, transiently doubling peak RAM during initial build and leaf-level regrows. Inside iOS `WKWebView`, this pushes close to Jetsam termination limits.
- **Key Constraint:** `getForest()` in `web/src/game/forest.ts` (lines 185–215) retains a module-level `cached` `Forest`. Transferring its underlying `ArrayBuffer`s would detach `cached` inside the worker. However, the expensive work — space colonization — is already cached separately in `growTree.ts`'s `skeletonCache` (line 604).
- **Plan:**
  1. Export a pure helper `collectForestBuffers(forest: Forest): ArrayBuffer[]` (deduplicated via `Set<ArrayBuffer>`) covering:
     - Each `chunk.bark.{pos, normal, uv, index}.buffer`
     - `forest.leaves.{pos, scale, quat, tint, treeIndex, species}.buffer`
     - `forest.corpusTree.bark.{pos, normal, uv, index}.buffer` and `forest.corpusTree.foliage.{pos, scale, quat, shade}.buffer`
  2. Have `forestWorker.ts` call `buildForest(e.data.leafScale)` directly (bypassing the worker-side `cached` singleton, while keeping `growTree.ts`'s `skeletonCache` intact) and post with `postMessage({ id, forest }, transferList)`.
  3. Keep `getForest()` unchanged for the main-thread fallback path (no Worker support) and tests.
- **Verification:**
  - Unit test `collectForestBuffers` in `make web-test` (all buffers unique, non-empty, no detached buffers after build).
  - Profile heap peak in Chrome DevTools / Safari Web Inspector during initial load and a leaf-density preference switch.

### P0.2 Handle `webglcontextlost` and `webglcontextrestored`

- **Status (2026-12-07): Tested; nothing to build.** The Problem below overstates the gap. three r187 registers its own `webglcontextlost` (with `preventDefault`) and `webglcontextrestored` handlers on the canvas (`WebGLRenderer.js` lines 405-406 and 1117-1147) and rebuilds its GL state on restore. A Playwright run on the production build at `develop` @ `e03ba13` forced a loss (`gl.forceContextLoss()`) and a restore (`gl.forceContextRestore()`) through the `?profile` hook in seven cases: Chromium (software WebGL) on the start screen, driving by day, driving at night and with a touch screen emulated; WebKit driving by day, at night and with a touch screen emulated. In all six driving cases the frame after the restore had the same draw calls and triangles as the frame before, colors within 0.7 of 255 in every cell of an 8 x 8 grid, no GL error and no console error. The start screen redrew whole; its frames are not comparable because the camera circles. The cached shadow map on touch screens came back without help within the test's 9 s wait; how fast was not measured. Not tested, and not testable off a device: whether iOS always restores a context it took. No blank Forest tab has been seen on iPhone or iPad. Separately, the Swift host reloads the page when the web process is killed (`webViewWebContentProcessDidTerminate`, `ForestView.swift` line 330). No forest code was changed; the Plan below is not needed unless a device shows a loss that is not restored. The check is kept as `web/scripts/contextLoss.mjs` (PR #270, commit `d06ca3a`).

- **Problem:** `web/src/game/ForestCanvas.tsx` (lines 38–42) configures the WebGL renderer in `onCreated`, but attaches no `webglcontextlost` or `webglcontextrestored` listeners to `gl.domElement`. When iOS backgrounds the app or reclaims GPU memory in `WKWebView`, WebGL context loss leaves the canvas frozen or blank until reload.
- **Plan:**
  1. Register `webglcontextlost` (`e.preventDefault()`, set a `contextLost` flag/toast in `useGame` or local state, pause `StartPace`/simulation updates) and `webglcontextrestored` on `gl.domElement` inside `ForestCanvas.tsx` (with cleanup on unmount).
  2. On `webglcontextrestored`, re-apply renderer settings (`setClearColor`, `toneMapping`, `toneMappingExposure`), trigger shadow map refresh (`gl.shadowMap.needsUpdate = true`), and re-key or remount `<Canvas>` cleanly if Three.js cannot restore custom `onBeforeCompile` / `InstancedBufferAttribute` state reliably in WebKit.
  3. Test recovery explicitly with `WEBGL_lose_context` (`gl.getContext().getExtension("WEBGL_lose_context")?.loseContext()` followed by `restoreContext()`).
- **Verification:**
  - Manual/automated `?profile` test forcing `loseContext()` + `restoreContext()` confirms the scene renders again without console errors or black geometry.
  - iOS device check: background app for several minutes under memory load, return to Forest tab, confirm automatic recovery.

---

## P1 — GPU Fill-Rate & Main-Thread Frame Time

### P1.1 Refine Desktop Shadow Caching & GPU Tier Selection

- **Status (2026-12-07): Done, for browsers only; merged in PR #280.** Desktop browsers now take the touch screens' rules: a shadow map 60 m each way round the cart, redrawn only when stale, and leaves thinned past 60 m. The map is 4096 (texels 2.9 cm, about 64 MB) with a normal bias of 0.02 m, which brings back the cart's thin shadows. The Mac app (`MAC_APP` in `Environment.tsx`) keeps the 8192 whole-world map, redrawn every frame, and every leaf. Triangles at the hub, High leaves: 11.6M to 6.2M in a frame that redraws shadows, 3.9M to 2.6M in others. Also tried: the whole world on 4096 (11.6M, the same) and 120 m on 4096 (11.5M at the hub), so a smaller map alone saves little. In software WebGL, thinning alone cut a frame with shadows off from 2.1 s to 1.3 s. Not measured on a weak laptop GPU; an M5 Max is too fast to separate the settings by time.

- **Problem:** In `web/src/game/Environment.tsx` (lines 281–296, 320–329) and `web/src/game/Trees.tsx` (line 113):
  - `whole = !COARSE_POINTER && gl.capabilities.maxTextureSize >= WORLD_MAP` allocates an 8192×8192 shadow map (~256 MB VRAM) on **any** non-touch browser whose driver reports 8K textures (including integrated laptop GPUs), not just the known-GPU Mac app.
  - `SHADOW_CACHE = COARSE_POINTER && !NOLOD` disables shadow caching completely on desktops/Macs, re-rendering the 8K shadow map **every frame** even when the camera/cart is stationary.
  - `LEAF_FULL = COARSE_POINTER ? 60 : Infinity` disables distance leaf thinning on all desktop browsers, sending 100% of forest leaves into every 8K shadow pass.
- **Plan:**
  1. Separate **Mac app (known Apple Silicon GPU)** from **arbitrary desktop web browsers**, mirroring `DOUBLE_LEAVES` (`!COARSE_POINTER && host.available` in `Environment.tsx` line 254):
     - Mac app (`host.available && !COARSE_POINTER`): keep 8192 whole-world shadow map, **or** enable staleness-based `SHADOW_CACHE` at rest (redraw every `SHADOW_IDLE_FRAMES` while wind blows, every frame or every 2nd frame while moving, immediately on sun/timeline change) — saving substantial laptop GPU power with zero visual degradation because the whole-world map does not slide with the cart!
     - Generic desktop web browser (`!COARSE_POINTER && !host.available`): evaluate defaulting to the 4096 cart-centered map (120 m half-width, ~64 MB VRAM) with `SHADOW_CACHE` enabled, or gate 8K behind a quality/shadow preference.
  2. Consider a generous desktop distance thinning floor (e.g., `LEAF_FULL = 140` or `160` m, `LEAF_FLOOR = 0.35`) when not in Mac app mode — far groves behind fog lose nothing visually while trimming shadow-pass triangle count.
- **Verification:**
  - Compare `gl.info.render` (`calls`, `triangles`, FPS) and GPU % in Activity Monitor on `make web-preview` (both stationary and driving) and in `make mac-dev-run`.
  - Confirm `?nolod` still bypasses caching/snapping for A/B comparisons and existing `shadowCache` unit tests pass.

### P1.2 Remove Main-Thread Geometry Rebuilds in `CorpusRedwood` During Timeline Playback

- **Status (2026-12-07): Cause found and fixed; merged in PR #273 (`822f8c7`). Options A and B below are not needed.** The Problem below names the wrong cost. Measured on `develop` @ `15c3f18`: growing the redwood at a timeline stop takes 0.4 ms at the median and 1.8 ms at most (167 stops, Apple M5 Max, Node), and a full play of the timeline spends about 1 ms a stop in `growCorpusTree` (Chromium CPU profile). The hitch is real but is WebKit's alone: in headless WebKit on the real GPU, the worst frame after each stop was 32 ms at the median against 17 ms with the timeline held still, and 167 frames of a full play ran over 25 ms, one a stop. Chromium on the same GPU had 4. The cause: the redwood's plaque (`RedwoodPlaque`, `Lectern` in `Signposts.tsx`) redraws its byline at every stop, and its two 1536 x 768 canvas textures (face and night glow) are uploaded again, about 8 ms each in WebKit (330 `texSubImage2D` calls, 2.6 s over one play). The fix: the plaque waits until the redwood has stayed the same for twice the timeline's step, 560 ms (`useSettled` in `CorpusRedwood.tsx`). So while the timeline plays, the plaque shows the count from before it started, and is right again about half a second after it rests; the Verification below asked for it at every stop, which is now true at rest only. After the fix, on the production build, frames over 25 ms fell from 167 to 8 (desktop) and from 164 to 7 (touch emulated), and the worst frame after a stop to 18 ms at the median. The plaque's face is replaced once after the year last changed (measured at 540 ms with a 500 ms wait), and again when the timeline closes. An alternative was measured and not taken: software-backed canvases (`willReadFrequently`) keep the plaque live and cut each upload from about 8 ms to 2.5 ms, but every stop still costs about 5 ms more than other frames. The redwood itself and the HUD's counts still follow every stop. The frames still over 25 ms fall on years an exhibit arrives (shader links and its plaque): all 8 on desktop, 5 of 7 with touch emulated; the other 2 were 27 ms. Those numbers are Playwright's WebKit on a Mac. On an iPad mini (A20 Pro) the frame rate while the timeline played was 56 before the fix (build 1323) and holds 60 after it (build 1324). Also seen, not changed: `HUD.tsx` calls `useCorpusTree` too, so the redwood is grown twice a stop, about 1 ms.

- **Problem:** While all book trees toggle visibility via the `bookYear` vertex shader attribute (`Trees.tsx`), `CorpusRedwood.tsx` (lines 75–150) calls `corpusTreeAt(forest, year)` → `growCorpusTree(...)` (`forest.ts` lines 202–207) synchronously on the main thread every time `timelineYear` updates, rebuilding `BufferGeometry`, disposing the previous geometry, and rewriting all foliage instance matrices.
- **Plan:** Choose one of two clean approaches (Option A is simpler; Option B eliminates geometry rebuilds entirely):
  - **Option A (GPU-gated single mesh, matching `Trees.tsx`):** Tag each redwood limb's bark vertices and foliage spray instances with the limb's `bookYear` attribute (just like `Trees.tsx`), and scale the redwood group uniformly by `Math.sqrt(share)` via a uniform/transform. Eliminates all CPU regrowth, geometry disposal, and matrix re-uploads during timeline scrubbing. *(Check whether trunk taper / root flare scaling looks natural at small `share`; if root flare needs re-tapering, fall back to Option B.)*
  - **Option B (Precomputed or memoized quantized keyframes + worker offload):** Quantize `timelineYear` updates for the redwood to discrete steps (e.g., only rebuild when `shown.length` changes, not every year tick with zero new books) and cache `CorpusTree` by `shown.length` (capped LRU) so scrubbing back and forth is instant.
- **Verification:**
  - Scrub the timeline continuously from earliest year to present with HUD stats enabled (`preferences.stats = true`) and verify zero frame-time spikes > 16 ms.
  - Confirm redwood height, limb count, and plaque byline (`RedwoodPlaque`) remain accurate at every timeline stop.

---

## P2 — React Re-Render & Per-Frame CPU Hygiene

### P2.1 Remove Per-Frame Allocations and Linear Scans in `useFrame`

- **Status (2026-12-07): Merged in PR #270 (commit `65e0f0d`).** `PINNED_WEATHER` is read once at module load in `World.tsx`. `TreeSite` has an `index` set where `forest.trees` is built, and the tree light uses `t.index`. The native forest's export (`web/scripts/forest3d/export.mjs --sprays 128 --spray-reach 1.5`) is the same with and without the new field: 920 files, compared file by file. No forest is stored between sessions, so no old copy lacks the field. `web/tests/trees.test.mjs` checks every tree's `index` is its place in the list. In headless WebKit the fog density was 0.00294 with no pin, 0.08792 with `?weather=soup` (0.085 more) and 0.03293 with `?weather=fog` (0.03 more); an unknown name pins nothing. 314 tests pass on `develop` @ `2154773` and the build is clean.

- **Problem:**
  1. `web/src/game/World.tsx` (lines 76–78) calls `weatherOverride(window.location.search)` inside `useFrame`, which allocates `new URLSearchParams(search)` (`weather.ts` lines 99–102) 60 times per second.
  2. `web/src/game/Trees.tsx` (lines 274–278) calls `forest.trees.indexOf(t)` inside the `treesNear(...)` loop on every night frame — an $O(N)$ linear scan per nearby tree.
- **Plan:**
  1. Compute `const PINNED_WEATHER = typeof window !== "undefined" ? weatherOverride(window.location.search) : null;` once at module load (matching `TREE_LIGHT_POOL`, `GOD_LOD`, and `NOLOD`).
  2. Add `index: number` to `TreeSite` in `forest.ts` (populated when constructing `forest.trees`), and replace `forest.trees.indexOf(t)` in `Trees.tsx` with `t.index`.
- **Verification:**
  - `make web-test` and `make web-build` (`tsc --noEmit`).
  - Confirm `?weather=soup` / `?weather=fog` URL override still works identically.

### P2.2 Decouple 5-Second `sky` Updates from Static `World` Subtrees

- **Status (2026-12-07): Done a smaller way; merged in PR #275.** The cost was small: in headless WebKit on a Mac no frame ran over 25 ms in 59 ticks each by day, at dusk and at night, and nothing was uploaded to the GPU. A Chromium CPU profile put one tick (every 5 s) at about 2.0 ms of main thread, 8.3 ms with the CPU slowed 4x. So `World` was not split. Instead its sky-independent children (`Roads`, `ForestFloor`, `LanternTrail`, `Signposts`, `CompassRose`, `GroveMarks`, the grove rings, `CorpusRedwood`, `WayfarersWheel`, the exhibits) are one `useMemo` element, which React skips on a tick, and `useNightLamps` selects the lamp level, not the daylight, so lamps that are fully off or fully on do not re-render. A tick now takes about 0.7 ms by day and 0.8 ms at dusk (3.0 and 3.2 ms slowed 4x). While the lamps fade (daylight 0.6 to 0.15) the lit pieces still re-render, about 2 ms a tick. `GroveGrounds` still makes its colors inline; it measured under 0.01 ms. Not measured on a device.

- **Problem:** `ForestApp.tsx` (line 44) runs `tickSky()` every 5 seconds. `World.tsx` (line 54) subscribes to `s.sky`, causing `World` and all of its non-memoized children (`Roads`, `GroveGrounds`, `CorpusRedwood`, `Signposts`, `CompassRose`, `GroveMarks`, `WayfarersWheel`, and all 10 `EXHIBIT_VIEWS`) to re-render every 5 seconds. Inside `GroveGrounds` (`World.tsx` lines 245–246), each re-render also allocates two `new Color(...)` objects per grove. Similarly, `useUplitMaterials` (`Uplights.tsx` line 31) subscribes to `s.sky.daylight` via React state instead of updating its uniform ref in `useFrame` or a Zustand subscriber.
- **Plan:**
  1. Split `World.tsx` into:
     - A thin `<Atmosphere>` component subscribing to `s.sky` (driving `<color>`, `<fogExp2>`, `<hemisphereLight>`, `<Sunlight>`, `<Sky>`, `<MeteorSky>`, ground disc tint, and `GroveGrounds` tint).
     - Memoized static/low-frequency children (`Roads`, `Signposts`, `CompassRose`, `GroveMarks`, `CorpusRedwood`, `WayfarersWheel`, `ForestFloor`, exhibits) that do **not** re-render on `tickSky()`.
  2. In `Uplights.tsx`, update `lamp.value` and `clear.value` via a `useGame.subscribe((s) => s.sky.daylight, ...)` effect (or `useFrame`) instead of a React selector — updating shader uniforms directly with zero React re-renders of `CorpusRedwood` and `WindSculptures` during dusk/dawn.
  3. In `GroveGrounds`, memoize the per-grove `Color` array on `[forest.groves, ground, winter]` (or update material colors in `useEffect`) instead of allocating `new Color()` inline in JSX.
- **Verification:**
  - React DevTools Profiler (or render counters in dev mode) over a 15-second window confirms `Roads`, `Signposts`, `CorpusRedwood`, and `EXHIBIT_VIEWS` render **0 times** on `tickSky()`.

---

## P3 — Draw-Call Hygiene & Three.js Upgrade Guardrails

### P3.1 Add Shader-Patch Contract Tests for Three.js Upgrades

- **Status (2026-12-07): Merged in PR #270 (commit `bf516f6`).** `web/tests/shadowCache.test.mjs` (line 48) already asserted `fadeShadowChunk(...).patched === 3`. New `web/tests/shaderPatches.test.mjs` checks that each replaced `#include` line is in `ShaderLib.physical` (what `MeshStandardMaterial` compiles) or `ShaderLib.depth` exactly once, that the names the patches use (`transformed`, `mvPosition`, `diffuseColor`, `totalEmissiveRadiance`) are still three's, and that every line the source replaces is on its list. A patch changed on purpose failed it. The comment on the tree light's order asked for below is already in `Trees.tsx` (line 151).

- **Problem:** Four files patch Three.js shader internals via exact string matching:
  - `web/src/game/shadowFade.ts` (mutates `ShaderChunk.shadowmap_pars_fragment` on `"\t\t\treturn mix( 1.0, shadow, shadowIntensity );"`)
  - `web/src/game/Trees.tsx` (replaces `#include <begin_vertex>`, `#include <project_vertex>`, `#include <emissivemap_fragment>`)
  - `web/src/game/Uplights.tsx` (replaces `#include <begin_vertex>`, `#include <emissivemap_fragment>`, `#include <fog_fragment>`)
  - `web/src/game/Environment.tsx` (replaces `#include <begin_vertex>` for grass sway)
  - Note also a subtle ordering detail in `Trees.tsx` (lines 152–175): `addTreeLight` captures `vTreeLightWorld` before wind sway runs, which is visually negligible today but worth documenting in a comment so future edits don't accidentally reorder the `#include <project_vertex>` replacement.
- **Plan:**
  1. Add a Node test in `web/tests/` (run by `make web-test`) that imports `ShaderChunk` and `ShaderLib` from `"three"` and asserts:
     - `fadeShadowChunk(ShaderChunk.shadowmap_pars_fragment).patched >= 3`
     - `ShaderLib.standard.vertexShader` and `ShaderLib.depth.vertexShader` contain `#include <begin_vertex>` and `#include <project_vertex>`
     - `ShaderLib.standard.fragmentShader` contains `#include <emissivemap_fragment>` and `#include <fog_fragment>`
  2. Whenever `three` is bumped in `web/package.json`, `make web-test` will fail immediately if any anchor changed.
- **Verification:** `make web-test` passes and fails fast when a dummy/altered chunk string is passed.

### P3.2 Tighten Buffers, Batch Fixtures & Clean Up Minor Render Edge Cases

- **Status (2026-12-07): Done on branch `perf/forest-draw-calls`, the two parts worth doing.** `UplightFixtures` draws each ring's housings and lenses as two instanced meshes: 60 meshes become 18, and the hub view goes from 260 draw calls to 238 by day. `ForestFloor` sizes its buffers from the litter's own counts (4,754 tufts and 1,593 rocks, from 6,360 each), about 0.5 MB less. Screenshots before and after match by day and night, in summer and winter. Not done: the bare winter grove (no grove draws a single leaf in winter, so it does not happen), the shared grove ring geometry (it saves no draw calls), and dropping the rocks' shadows (it would show).

- **Problem:**
  1. `ForestFloor` (`Environment.tsx` lines 447–448) allocates `forest.trees.length * 24` instances for **both** `grass` and `rocks`, even though rocks are ~25% of litter (~4× over-allocated GPU matrix/color buffers), and every pebble has `castShadow` enabled.
  2. `UplightFixtures` (`Uplights.tsx` lines 90–106) creates 2 unshared meshes/geometries/materials per fixture (`count` = 6 on the redwood, plus exhibits) — 12+ draw calls per monument.
  3. Grove selection rings (`World.tsx` lines 132–142) change `<ringGeometry args={[2.2, on ? 3.1 : 2.7, 20]} />` on selection, disposing and recreating geometry instead of scaling a shared `RingGeometry` (or instancing all grove rings in 1 draw call).
  4. `Trees.tsx` (line 325) uses `Math.max(1, Math.ceil(full * ...))`, which still submits 1 degenerate leaf instance per bare deciduous grove in winter (`full === 0`).
- **Plan:**
  1. Size `ForestFloor`'s `grass` and `rocks` `InstancedMesh` capacities from `floorLitter(forest, season)` (computing `litter` in `useMemo` before JSX, or sizing rocks to `Math.ceil(forest.trees.length * 8)` and grass to `forest.trees.length * 20`), and consider dropping `castShadow` on small ground rocks (or gating it to desktop) to reduce shadow-pass cost.
  2. Hoist shared cylinder/circle geometries and standard housing material for `UplightFixtures` (or render all fixtures in a single `InstancedMesh` per monument) and share a single `RingGeometry` across grove rings (scaling via `scale` prop on selection).
  3. Change `Trees.tsx` line 325 to `full === 0 ? 0 : Math.max(1, ...)` so completely bare winter groves skip their instanced leaf draw call entirely.
- **Verification:**
  - Record before/after `gl.info.render.calls` and `gl.info.memory.geometries` via `?profile` in `make web-preview`.
  - Visual spot-check in spring and winter (day + night) to confirm uplight fixtures, grove rings, litter, and bare winter crowns look identical.

---

## Execution & Verification Checklist

Run after each priority tier:

1. `make web-test` — pure logic, LOD, shadow cache, and shader-patch contract tests.
2. `make web-build` — strict `tsc --noEmit` + production Vite bundle.
3. `make web-preview` with `?profile` and HUD stats enabled — verify draw calls, triangle counts, FPS, and heap peak across:
   - Start screen (`StartPace`)
   - Ground drive (day & night, spring & winter)
   - God's-eye zoom & dive (`godLeafBlend`)
   - Timeline playback scrubbing
   - `?shot=<slug>` portrait mode
4. `make mac-dev-run` and iOS device test (`make ios-deploy`) — verify `WKWebView` + `kp-forest://` worker transfer, memory footprint, and WebGL context-loss recovery.
