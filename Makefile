# The Knowledge Press: the iOS / macOS app (app/) and the web forest (web/).
#
# Author: Eric G. Suchanek, PhD -- Flux-Frontiers, Liberty TWP, OH
# Copyright (c) 2026 Eric G. Suchanek, PhD. Elastic License 2.0; see LICENSE.
#
# Both read a corpus that gutenberg_kg builds; nothing here builds one. Point
# GUTENBERG_KG_DIR at a gutenberg_kg checkout (default: a sibling directory)
# and run `make export-swift` there first. See app/RUNBOOK.md.
#
# The iPhone app (app/ios) -- see app/RUNBOOK.md section 6:
#   make ios-devices        -- list connected iPhones and their identifiers
#   make ios-generate       -- regenerate KnowledgePress.xcodeproj from project.yml
#   make ios-check          -- compile for arm64 device, unsigned; no phone needed
#   make ios-install-corpus -- push the corpus packs into the app's container
#   make ios-verify-corpus  -- list what is actually in that container
#   make ios-launch         -- relaunch the app so it re-reads the corpus
#   make ios-deploy         -- install-corpus + verify + launch, in order
#   make ios-build          -- signed device build, forest staged (needs a Team ID on this Mac)
#   make ios-deploy-all     -- install + relaunch the app on every reachable device
#   make ios-push-all       -- build, then install app + corpus + relaunch on every reachable device
#
# The iPhone app for the App Store -- see app/RUNBOOK.md section 8:
#   make ios-stage-corpus   -- copy the corpus packs into app/ios/Corpus
#   make ios-unstage-corpus -- empty app/ios/Corpus again
#   make ios-stage-forest   -- build the web forest and copy it into app/ios/Forest
#   make ios-unstage-forest -- empty app/ios/Forest again
#   make ios-archive        -- Release .xcarchive, corpus and both forests staged and bundled
#   make ios-upload         -- export the archive as an .ipa and send it to App Store Connect
#   make ios-sim            -- Simulator build with the corpus, for screenshots (SIM=<name>)
#                              (runs ios-sim-build, ios-sim-boot, ios-sim-install-corpus, ios-sim-launch)
#   make ios-sim-screenshot -- save the booted Simulator's screen under screenshots/
#   make ios-sim-kill       -- shut every booted Simulator down
#
# All the ios-* targets auto-detect a reachable device. With more than one
# paired, name it: make ios-deploy IOS_DEVICE=<udid|name>
#
# The Mac app (app/macos) -- see app/RUNBOOK.md section 7:
#   make mac-generate  -- regenerate KnowledgePress.xcodeproj from project.yml
#   make mac-check     -- compile unsigned; no certificate needed (the CI gate)
#   make mac-stage-corpus   -- copy the corpus packs into app/macos/Corpus
#   make mac-unstage-corpus -- empty app/macos/Corpus again
#   make mac-stage-forest   -- build the web forest and copy it into app/macos/Forest
#   make mac-unstage-forest -- empty app/macos/Forest again
#   make mac-dev       -- Debug .app, automatic signing, carries Private Cloud Compute,
#                         corpus and forest staged
#   make mac-dev-run   -- build mac-dev and open it
#   make mac-archive   -- sandboxed Release .xcarchive for the Mac App Store
#   make mac-upload    -- export the archive as a .pkg and send it to App Store Connect
#
# The web forest (web/):
#   make web-install   -- npm install (targets that need it run it themselves)
#   make web-dev       -- Vite dev server on port 5173, for this computer only
#   make web-dev-lan   -- the same, open to your network, to try on a phone or iPad
#   make web-test      -- the node test suite
#   make web-build     -- typecheck and production build
#   make web-preview   -- production build, served on the LAN like web-dev-lan
#   make web-kill      -- stop every running Vite dev or preview server
#   make web-books     -- write each book's text into web/public/books (gutenberg_kg)
#   make web-books-publish -- upload that text for the Pages build, then redeploy
#
# The Metal Forest Viewer (app/ForestViewer) -- see its README:
#   make cinema        -- build, then open the movie maker (SHOT=path.json opens a shot)
#   make viewer-run    -- build, then open the viewer (VIEWER_ARGS adds options)
#                         Both export the forest first if it is missing or older than its sources.
#   make forest-export -- export the forest again (EXPORT_ARGS adds options, e.g. --season winter)
#   make viewer-install -- put Forest Viewer, with its forest inside, in ~/Applications and on the
#                         Desktop; a double-click opens the movie maker. Run it again to update
#   make viewer-dmg    -- the same app in a disk image, app/ForestViewer/build/ForestViewer.dmg,
#                         for another Mac
#   make viewer-sign   -- that disk image signed with your Developer ID, uploading nothing
#                         (build/signed/ForestViewer.dmg)
#   make viewer-build  -- regenerate the project and build the Release viewer, unsigned
#   make viewer-test   -- test the movie maker's path math
#
# The user guide (docs/):
#   make docs-install  -- create .venv-docs with mkdocs-material
#   make docs          -- build the guide into site/, --strict
#   make docs-serve    -- serve the guide locally with live reload
#   make docs-gallery  -- render the book gallery's tree portraits (needs make web-dev)
#
# The app icon (app/icon):
#   make icons         -- re-render the splash and bookmark PNGs from press-seal.svg
#
# App Store screenshots:
#   make store-shots   -- caption screenshots/raw/ into screenshots/store/<version>/

GUTENBERG_KG_DIR ?= ../gutenberg_kg

# What building the forest needs, fetched by whichever target first wants it: web's packages (Node 22),
# installed when missing or older than the lock file, and the floor photos, kept in one cache for every checkout.
WEB_DEPS := web/node_modules/.package-lock.json
FLOOR_PHOTOS := $(foreach f,forrest_ground_01 leaves_forest_ground,$(foreach m,diff nor_gl,\
  $(HOME)/Library/Caches/knowledge_press/polyhaven/$(f)/$(m)_2k.jpg))

# The web forest staged into an app shell's Forest folder, and taken out again;
# used by the ios-/mac-stage-forest targets. $(1) is the folder.
define stage_forest
	@$(MAKE) web-build
	@cd web && node scripts/export-catalog.mjs
	@rm -rf $(1) && cp -R web/dist $(1)
	@# web/public/books (make web-books) is 175 MB the app answers from its packs.
	@rm -rf $(1)/books
	@git checkout -- $(1)/.gitkeep 2>/dev/null || true
	@echo "Staged forest $$(node -p 'require("./web/package.json").version') into $(1) ($$(du -sh $(1) | cut -f1))."
endef

# The native forest's export, with its exhibits, into $(1).
define stage_native
	@cd web && node scripts/forest3d/export.mjs ../$(1) --sprays 1024 --spray-reach 1.5 \
	  --leaf-area --time sunset --date 2026-06-29
	@cd web && node scripts/forest3d/export_exhibits.mjs ../$(1)
	@for f in forrest_ground_01 leaves_forest_ground; do for m in diff nor_gl; do \
	  test -f $(1)/textures/ground/$$f/$${m}_2k.jpg \
	  || { echo "No $$f photo -- run 'python3 web/scripts/forest3d/fetch_polyhaven.py' first."; exit 1; }; done; done
	@du -sh $(1)
endef

define unstage_forest
	@rm -rf $(1) && mkdir -p $(1)
	@git checkout -- $(1)/.gitkeep 2>/dev/null || true
	@echo "$(1) emptied."
endef

.PHONY: icons store-shots ios-devices ios-generate ios-check ios-install-corpus ios-verify-corpus ios-launch ios-deploy ios-sim-build ios-sim-boot ios-sim-install-corpus ios-sim-launch ios-sim ios-sim-screenshot ios-deploy-all ios-push-all ios-sim-kill ios-stage-corpus ios-unstage-corpus ios-stage-forest ios-unstage-forest ios-archive ios-upload ios-build mac-generate mac-check mac-stage-corpus mac-unstage-corpus mac-stage-forest mac-unstage-forest mac-stage-native mac-unstage-native mac-dev mac-dev-run mac-archive mac-upload web-install web-dev web-dev-lan web-test web-build web-preview web-kill web-books web-books-publish forest-export viewer-build viewer-test viewer-run viewer-install viewer-install-check viewer-dmg viewer-sign viewer-sign-check cinema forest-picture-check

# ---------------------------------------------------------------------------
# The web forest (web/)
# ---------------------------------------------------------------------------

# The user guide: docs/*.md rendered by mkdocs-material into site/, as the Web
# workflow renders it into web/dist/docs beside the forest. --strict fails on
# a broken link, so a bad link stops here rather than on the published site.
DOCS_VENV ?= .venv-docs

.PHONY: docs docs-install docs-serve docs-gallery

docs-install:
	python3 -m venv $(DOCS_VENV) && $(DOCS_VENV)/bin/pip install -q -r docs/requirements.txt

docs:
	$(DOCS_VENV)/bin/mkdocs build --strict

docs-serve:
	$(DOCS_VENV)/bin/mkdocs serve

# The gallery's tree portraits, from a running dev server (make web-dev).
docs-gallery:
	cd web && npm i --no-save puppeteer-core && node scripts/gallery.mjs

web-install:
	cd web && npm install

$(WEB_DEPS): web/package-lock.json
	cd web && npm install
	@touch $@

$(FLOOR_PHOTOS):
	python3 web/scripts/forest3d/fetch_polyhaven.py

web-dev: $(WEB_DEPS)
	cd web && npm run dev

web-dev-lan: $(WEB_DEPS)
	cd web && npm run dev:lan

web-test: $(WEB_DEPS)
	cd web && npm test

web-build: $(WEB_DEPS)
	cd web && npm run build

# The compiled bundle, as the release zip ships it: the fair place to judge the
# frame rate, since the dev server runs React in development mode. Port 5173, or
# the next free one if web-dev is still up.
web-preview: web-build
	cd web && npm run preview

# Matched by command line, not port: `npm run dev` moves to 5174 when 5173 is
# taken, and a preview server shares 5173. Only node processes running Vite's
# binary match, not a shell whose command merely mentions it. Stops Vite from
# any checkout.
web-kill:
	@pids=$$(pgrep -f '^([^ ]*/)?node [^ ]*node_modules/(\.bin/vite|vite/bin/vite\.js)( |$$)'); \
	if [ -z "$$pids" ]; then echo "no Vite servers running"; exit 0; fi; \
	ps -o pid=,command= -p "$$(echo $$pids | tr ' ' ',')"; \
	kill $$pids && echo "stopped: $$(echo $$pids)"

# The reader opens each book from web/public/books/<slug>.json, written by
# `gutenkg export-web-books` from the Swift packs (run `make export-swift` in
# gutenberg_kg first). The files are gitignored: about 175 MB, 63 MB as a
# tarball. web-books-publish uploads the tarball to the BOOK_TEXT_TAG release,
# which web.yml unpacks into the build, and redeploys Pages. The release stays
# a draft because Zenodo archives every published release, prereleases
# included; web.yml needs contents: write to read a draft.
BOOK_TEXT_TAG ?= book-text
BOOK_TEXT_TARBALL := $(patsubst %/,%,$(or $(TMPDIR),/tmp))/books.tar.gz

web-books:
	$(MAKE) -C "$(GUTENBERG_KG_DIR)" export-web-books KNOWLEDGE_PRESS_DIR="$(CURDIR)"

web-books-publish:
	@test -n "$$(ls web/public/books 2>/dev/null)" \
	  || { echo "No book text in web/public/books -- run 'make web-books' first."; exit 1; }
	tar -czf "$(BOOK_TEXT_TARBALL)" -C web/public/books .
	gh release view $(BOOK_TEXT_TAG) >/dev/null 2>&1 \
	  || gh release create $(BOOK_TEXT_TAG) --draft --title "Book text for the web forest" \
	       --notes "books.tar.gz: every book's chapters for the forest reader, from 'make web-books'. Kept a draft so Zenodo does not archive it; do not publish."
	gh release upload $(BOOK_TEXT_TAG) "$(BOOK_TEXT_TARBALL)" --clobber
	rm -f "$(BOOK_TEXT_TARBALL)"
	gh workflow run web.yml --ref main

# ---------------------------------------------------------------------------
# The Metal Forest Viewer (app/ForestViewer): a developer tool, not shipped.
# ---------------------------------------------------------------------------

# The viewer's own export of the forest, at the Mac app's quality. cinema and viewer-run make it when it
# is missing or a source is newer. FOREST_EXPORT=DIR opens another export, which they never write to.
FOREST_DATA := $(CURDIR)/app/ForestViewer/build/forest
FOREST_EXPORT ?= $(FOREST_DATA)
FOREST_SOURCES := $(wildcard web/src/game/*.ts web/src/game/*.tsx web/src/game/*.json web/scripts/forest3d/*.mjs)
EXPORT_ARGS ?=
VIEWER_ARGS ?=
VIEWER_DIR := app/ForestViewer
VIEWER := $(VIEWER_DIR)/build/Build/Products/Release/ForestViewer.app/Contents/MacOS/ForestViewer

# The first of a repeated option counts, so EXPORT_ARGS comes first. .exported marks a finished export.
define export_forest
	cd web && node scripts/forest3d/export.mjs "$(1)" $(EXPORT_ARGS) --sprays 1024 --spray-reach 1.5 \
	  --leaf-area --time sunset --date 2026-06-29
	cd web && node scripts/forest3d/export_exhibits.mjs "$(1)"
	@touch "$(1)/.exported"
endef

forest-export: $(WEB_DEPS) $(FLOOR_PHOTOS)
	$(call export_forest,$(abspath $(FOREST_EXPORT)))

$(FOREST_DATA)/.exported: $(FOREST_SOURCES) $(FLOOR_PHOTOS) | $(WEB_DEPS)
	$(call export_forest,$(FOREST_DATA))

viewer-build:
	cd $(VIEWER_DIR) && xcodegen generate
	cd $(VIEWER_DIR) && xcodebuild -project ForestViewer.xcodeproj -scheme ForestViewer \
	  -configuration Release -derivedDataPath build CODE_SIGNING_ALLOWED=NO build -quiet

# The path math of the movie maker (app/ForestViewer/Tests).
viewer-test:
	cd $(VIEWER_DIR) && xcodegen generate
	cd $(VIEWER_DIR) && xcodebuild -project ForestViewer.xcodeproj -scheme ForestViewer \
	  -derivedDataPath build CODE_SIGNING_ALLOWED=NO test -quiet

viewer-run: viewer-build $(if $(filter $(FOREST_DATA),$(FOREST_EXPORT)),$(FOREST_DATA)/.exported)
	@test -f "$(FOREST_EXPORT)/manifest.json" \
	  || { echo "No export in $(FOREST_EXPORT)."; exit 1; }
	"$(VIEWER)" "$(FOREST_EXPORT)" $(VIEWER_ARGS)

cinema: VIEWER_ARGS += --cinema $(if $(SHOT),--path "$(SHOT)")
cinema: viewer-run

# Forest Viewer as an app to double-click, with the forest inside it, so it needs neither this checkout
# nor a Terminal. The Desktop gets a link to it. It is signed for this Mac only, not to give away.
VIEWER_INSTALL := $(HOME)/Applications/Forest Viewer.app
VIEWER_LINK := $(HOME)/Desktop/Forest Viewer

# First, so it stops before the build and not after.
viewer-install-check:
	@! pgrep -qxf "$(VIEWER_INSTALL)/Contents/MacOS/ForestViewer" \
	  || { echo "Forest Viewer is open -- quit it first."; exit 1; }
	@test -L "$(VIEWER_LINK)" || test ! -e "$(VIEWER_LINK)" \
	  || { echo "$(VIEWER_LINK) is not a link -- move it first."; exit 1; }

viewer-install: viewer-install-check viewer-build $(if $(filter $(FOREST_DATA),$(FOREST_EXPORT)),$(FOREST_DATA)/.exported)
	@test -f "$(FOREST_EXPORT)/manifest.json" \
	  || { echo "No export in $(FOREST_EXPORT)."; exit 1; }
	mkdir -p "$(HOME)/Applications"
	rm -rf "$(VIEWER_INSTALL)"
	ditto "$(VIEWER_DIR)/build/Build/Products/Release/ForestViewer.app" "$(VIEWER_INSTALL)"
	ditto "$(FOREST_EXPORT)" "$(VIEWER_INSTALL)/Contents/Resources/Forest"
	codesign --force --sign - "$(VIEWER_INSTALL)"
	ln -sfn "$(VIEWER_INSTALL)" "$(VIEWER_LINK)"

# The same app in a disk image, beside a link to /Applications, for another Mac. It is signed ad hoc
# and not notarized, so that Mac asks before it opens it. .github/workflows/viewer.yml builds this one.
VIEWER_DMG_ROOT := $(VIEWER_DIR)/build/dmg
VIEWER_DMG := $(VIEWER_DIR)/build/ForestViewer.dmg

viewer-dmg: viewer-build $(FOREST_DATA)/.exported
	rm -rf "$(VIEWER_DMG_ROOT)" "$(VIEWER_DMG)"
	mkdir -p "$(VIEWER_DMG_ROOT)"
	ditto "$(VIEWER_DIR)/build/Build/Products/Release/ForestViewer.app" "$(VIEWER_DMG_ROOT)/Forest Viewer.app"
	ditto "$(FOREST_DATA)" "$(VIEWER_DMG_ROOT)/Forest Viewer.app/Contents/Resources/Forest"
	codesign --force --sign - "$(VIEWER_DMG_ROOT)/Forest Viewer.app"
	ln -s /Applications "$(VIEWER_DMG_ROOT)/Applications"
	hdiutil create -quiet -volname "Forest Viewer" -srcfolder "$(VIEWER_DMG_ROOT)" -format UDZO "$(VIEWER_DMG)"
	rm -rf "$(VIEWER_DMG_ROOT)"

# The same disk image, with the app and the image signed with the Developer ID Application
# certificate in your login keychain: they carry your name, and macOS can tell if anything in
# them changed. Nothing is uploaded and no Apple login is needed; --timestamp sends only a hash of
# each signature to Apple's time server, so the signature stays valid after the certificate expires.
# It is not notarized, so a Mac that downloads it still asks once (Open Anyway) before it opens.
VIEWER_SIGNED := $(VIEWER_DIR)/build/signed
VIEWER_SIGNED_APP := $(VIEWER_SIGNED)/dmg/Forest Viewer.app
VIEWER_IDENTITY = $$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)

# First, so it stops before the build and not after.
viewer-sign-check:
	@security find-identity -v -p codesigning | grep -q '"Developer ID Application: ' \
	  || { echo "No Developer ID Application certificate in the login keychain."; \
	       echo "Xcode > Settings > Accounts > Manage Certificates > + > Developer ID Application."; exit 1; }

viewer-sign: viewer-sign-check viewer-build $(FOREST_DATA)/.exported
	rm -rf "$(VIEWER_SIGNED)"
	mkdir -p "$(VIEWER_SIGNED)/dmg"
	ditto "$(VIEWER_DIR)/build/Build/Products/Release/ForestViewer.app" "$(VIEWER_SIGNED_APP)"
	ditto "$(FOREST_DATA)" "$(VIEWER_SIGNED_APP)/Contents/Resources/Forest"
	codesign --force --options runtime --timestamp --sign "$(VIEWER_IDENTITY)" "$(VIEWER_SIGNED_APP)"
	codesign --verify --strict --deep "$(VIEWER_SIGNED_APP)"
	ln -s /Applications "$(VIEWER_SIGNED)/dmg/Applications"
	hdiutil create -quiet -volname "Forest Viewer" -srcfolder "$(VIEWER_SIGNED)/dmg" -format UDZO \
	  "$(VIEWER_SIGNED)/ForestViewer.dmg"
	codesign --force --timestamp --sign "$(VIEWER_IDENTITY)" "$(VIEWER_SIGNED)/ForestViewer.dmg"
	codesign --verify --strict "$(VIEWER_SIGNED)/ForestViewer.dmg"
	rm -rf "$(VIEWER_SIGNED)/dmg"
	@echo "Signed: $(VIEWER_SIGNED)/ForestViewer.dmg"

# Checks that this checkout draws the Metal forest as BASE does, at Best, Balanced and Fast,
# on this Mac's GPU (about a minute). Run it before a release or a merge that touches
# NativeForest. The export is the one mac-stage-native writes; the pictures stay in
# PICTURE_OUT. See scripts/forest_picture_check.sh.
PICTURE_BASE ?= origin/main
PICTURE_EXPORT ?= app/macos/NativeForest
PICTURE_OUT ?= app/ForestViewer/build/picture-check

forest-picture-check:
	scripts/forest_picture_check.sh "$(PICTURE_EXPORT)" "$(PICTURE_BASE)" "$(PICTURE_OUT)"

# ---------------------------------------------------------------------------
# The app icon (app/icon)
#
# The app icon itself is app/icon/AppIcon.icon, an Icon Composer document that
# Xcode compiles. app/icon/press-seal.svg is the artwork for everything else.
# This re-renders the 1024 px master (with its splash copy), the proof strip
# and the web PNGs from it; commit the PNGs it writes. macOS only, since it
# draws the SVGs with AppKit.
# ---------------------------------------------------------------------------

icons:
	swift app/icon/render_icons.swift

# ---------------------------------------------------------------------------
# App Store screenshots
#
# Captions the raw captures in screenshots/raw/<device>/<slot>-<name>.png
# (device iphone, ipad or mac) with scripts/store_captions.tsv, at the exact
# store size, opaque, into screenshots/store/<version>/ with a contact sheet
# per device. The shot list and how to capture each one are in
# kgrag_priv docs/KNOWLEDGE_PRESS_APP_STORE_LISTING.md under Screenshots.
# macOS only (AppKit).
# ---------------------------------------------------------------------------

STORE_VERSION = $(shell sed -n 's/^version: "\(.*\)"/\1/p' CITATION.cff)

store-shots:
	swift scripts/store_shots.swift screenshots/raw scripts/store_captions.tsv screenshots/store/$(STORE_VERSION)

# ---------------------------------------------------------------------------
# The Knowledge Press -- iPhone app (app/ios)
#
# Codifies app/RUNBOOK.md section 6. The generated .xcodeproj is gitignored;
# project.yml is the source of truth, so `ios-generate` is safe to re-run and
# anything hand-edited in Xcode's target editor is lost by design.
# ---------------------------------------------------------------------------

IOS_BUNDLE_ID ?= com.fluxfrontiers.knowledgepress
IOS_CORPUS_DIR ?= $(GUTENBERG_KG_DIR)/bundles/gutenberg-all/swift
IOS_CONTAINER_PATH = Library/Application Support/Corpus
IOS_DEVICE ?=

# Resolve the target device inside a recipe: honour IOS_DEVICE when set, else
# take the single connected phone, else say so and stop.
# Picks the first device that is actually reachable, not simply the first one
# listed. `devicectl list devices` reports every device it has ever paired
# with, so d[0] was as likely to be an iPad asleep on another network as the
# phone on the desk -- and devicectl then failed on it with a usage-assertion
# error (CoreDeviceError 4016) that named no device at all.
#
# tunnelState is the field that distinguishes them. Only "unavailable" is
# disqualifying: "disconnected" is the resting state of a perfectly reachable
# device, since devicectl drops the tunnel between commands and reopens it on
# demand -- a phone that worked a minute ago reads "disconnected" now, so
# requiring "connected" would reject the very device you just deployed to. It
# is still worth preferring when present, hence the sort. sameMachine
# transport excludes simulators, which these targets never mean.
define ios_resolve_device
DEV="$(IOS_DEVICE)"; \
if [ -z "$$DEV" ]; then \
	DEV=$$(xcrun devicectl list devices --json-output /dev/stdout 2>/dev/null \
	  | python3 -c 'import json,sys; d=json.load(sys.stdin)["result"]["devices"]; c=lambda x: x.get("connectionProperties",{}); d=[x for x in d if c(x).get("tunnelState")!="unavailable" and c(x).get("transportType")!="sameMachine"]; d.sort(key=lambda x: c(x).get("tunnelState")!="connected"); print(d[0]["identifier"] if d else "")'); \
fi; \
if [ -z "$$DEV" ]; then \
	echo "No reachable iOS device. Wake one and unlock it, enable Developer Mode,"; \
	echo "or pass IOS_DEVICE=<udid|name>.  'make ios-devices' lists what is paired."; \
	exit 1; \
fi
endef

ios-devices:
	@xcrun devicectl list devices

ios-generate:
	@command -v xcodegen >/dev/null 2>&1 \
	  || { echo "xcodegen not found -- brew install xcodegen"; exit 1; }
	cd app/ios && xcodegen generate

# Compiles for a real device without a phone, an Apple account, or a
# signature -- so a code failure is never confused with a signing one.
ios-check: ios-generate
	cd app/ios && xcodebuild CURRENT_PROJECT_VERSION=$(APP_BUILD) -project KnowledgePress.xcodeproj -scheme KnowledgePress \
	  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build

# Run the app on the device at least once first, so its container exists.
# Unchanged files are skipped, so re-running after a fresh export only moves
# what actually differs.
ios-install-corpus:
	@test -f "$(IOS_CORPUS_DIR)/manifest.json" \
	  || { echo "No corpus at $(IOS_CORPUS_DIR) -- run 'gutenkg export-swift --verify' in $(GUTENBERG_KG_DIR) first."; exit 1; }
	@$(ios_resolve_device); \
	cd "$(IOS_CORPUS_DIR)" && xcrun devicectl device copy to --device "$$DEV" \
	  --domain-type appDataContainer --domain-identifier $(IOS_BUNDLE_ID) \
	  --destination "$(IOS_CONTAINER_PATH)" \
	  $$(for f in *; do printf -- '--source %s ' "$$f"; done)

# Sixteen entries, because BGEEmbedder.mlpackage lists its insides. The one
# that matters is .../weights/weight.bin at ~63 MB: a flattened copy of that
# bundle is what leaves the app reporting a corpus it cannot open.
ios-verify-corpus:
	@$(ios_resolve_device); \
	xcrun devicectl device info files --device "$$DEV" \
	  --domain-type appDataContainer --domain-identifier $(IOS_BUNDLE_ID) \
	  --subdirectory "$(IOS_CONTAINER_PATH)"

ios-launch:
	@$(ios_resolve_device); \
	xcrun devicectl device process launch --device "$$DEV" \
	  --terminate-existing $(IOS_BUNDLE_ID)

ios-deploy: ios-install-corpus ios-verify-corpus ios-launch
	@echo "Corpus installed and app relaunched. Settings > Corpus should say 'on this device'."

# ---------------------------------------------------------------------------
# Simulator, for App Store screenshots. The device targets above use devicectl,
# which does not talk to simulators; simctl does the same three jobs here:
# install the app, copy the corpus into its data container, and launch it.
# The status bar is overridden to Apple's own 9:41 / full-signal look, so the
# screenshots need no cropping and come out at the exact size App Store
# Connect wants for that device. On-device answers work in the simulator when
# this Mac has Apple Intelligence turned on.
#
#   make ios-sim SIM="iPhone 17 Pro Max"      # 6.9" iPhone slot
#   make ios-sim SIM="iPad Pro 13-inch (M5)"  # 13" iPad slot
#   make ios-sim-screenshot                   # -> screenshots/<SIM>-<time>.png
#   make ios-sim-kill                         # shut every booted simulator down
#   SIM_APPEARANCE=light for a light-mode set; dark is the default.
# ---------------------------------------------------------------------------

SIM ?= iPhone 17 Pro Max
IOS_SIM_APP = app/ios/build/sim/Build/Products/Debug-iphonesimulator/KnowledgePress.app

ios-sim-build: ios-stage-forest ios-generate
	cd app/ios && xcodebuild CURRENT_PROJECT_VERSION=$(APP_BUILD) -project KnowledgePress.xcodeproj -scheme KnowledgePress \
	  -destination "platform=iOS Simulator,name=$(SIM)" -derivedDataPath build/sim \
	  CODE_SIGNING_ALLOWED=NO build

# Xcode 27 replaced Simulator.app with DeviceHub.app; older Xcodes keep
# Simulator.app under Developer/Applications. Open whichever exists.
ios-sim-boot:
	@xcrun simctl boot "$(SIM)" 2>/dev/null || true
	@apps="$$(xcode-select -p)/../Applications"; \
	  if [ -d "$$apps/DeviceHub.app" ]; then open "$$apps/DeviceHub.app"; \
	  else open "$$(xcode-select -p)/Applications/Simulator.app"; fi
	@xcrun simctl bootstatus "$(SIM)" -b >/dev/null

# Copies the whole export, embedder included, into the app's container. The
# app must be installed first so the container exists.
ios-sim-install-corpus: ios-sim-boot
	@test -f "$(IOS_CORPUS_DIR)/manifest.json" \
	  || { echo "No corpus at $(IOS_CORPUS_DIR) -- run 'gutenkg export-swift --verify' in $(GUTENBERG_KG_DIR) first."; exit 1; }
	@xcrun simctl install "$(SIM)" "$(IOS_SIM_APP)"
	@dest="$$(xcrun simctl get_app_container "$(SIM)" $(IOS_BUNDLE_ID) data)/$(IOS_CONTAINER_PATH)"; \
	  mkdir -p "$$dest" && cp -R "$(IOS_CORPUS_DIR)/." "$$dest/" && du -sh "$$dest"

SIM_APPEARANCE ?= dark

ios-sim-launch: ios-sim-boot
	@xcrun simctl ui "$(SIM)" appearance $(SIM_APPEARANCE)
	@xcrun simctl status_bar "$(SIM)" override --time 9:41 --batteryState charged --batteryLevel 100 \
	  --cellularMode active --cellularBars 4 --wifiMode active --wifiBars 3
	@xcrun simctl launch --terminate-running-process "$(SIM)" $(IOS_BUNDLE_ID) >/dev/null

ios-sim: ios-sim-build ios-sim-install-corpus ios-sim-launch
	@echo "$(SIM) is up with the corpus. Settings > Corpus should say 'on this device'."

ios-sim-screenshot:
	@mkdir -p screenshots
	@out="screenshots/$$(echo '$(SIM)' | tr ' ' '-')-$$(date +%H%M%S).png"; \
	  xcrun simctl io "$(SIM)" screenshot "$$out" >/dev/null 2>&1 && echo "$$out"

# ios-sim boots a simulator and nothing shuts it down again: it outlives
# Xcode, the Simulator or DeviceHub window and the shell that ran make, and
# each one is a full iOS userland. The two screenshot devices left booted
# overnight held 43 GB between them and pinned swap. Closing the window does
# not stop the device; this does. Shuts down every booted simulator, not only
# $(SIM). Their installed apps and corpora survive a shutdown.
ios-sim-kill:
	@booted=$$(xcrun simctl list devices booted | sed -n 's/^ *\(.*\) (\([0-9A-F-]*\)) (Booted).*/\1/p'); \
	if [ -z "$$booted" ]; then echo "no simulators booted"; exit 0; fi; \
	echo "$$booted"; \
	xcrun simctl shutdown all && echo "shut down."

# App build number (CFBundleVersion) for every xcodebuild below: the git commit
# count, which only grows, so each App Store Connect upload outranks the last
# without anyone bumping it. The version string itself is MARKETING_VERSION in
# project.yml.
#
# The app moved here from gutenberg_kg, whose count stood at 605 when this
# repo's history (107 commits, the same tip) was split out of it. Builds
# already uploaded from there carry numbers up to 605, so this repo's count is
# offset by the difference: the tip it inherited builds as 605 again, and every
# new commit here numbers above anything App Store Connect has seen.
APP_BUILD_OFFSET := 498
APP_BUILD ?= $(shell echo $$(( $$(git rev-list --count HEAD 2>/dev/null || echo 1) + $(APP_BUILD_OFFSET) )))

IOS_APP = app/ios/build/Build/Products/Debug-iphoneos/KnowledgePress.app
IOS_TEAM ?=

# Resolve the Apple Developer Team ID from this machine, so no one's team is
# hardcoded here.
#
# project.yml carries no team and xcodegen wipes whatever was set in Xcode's
# Signing & Capabilities editor, so it has to arrive as a build setting; the
# question is only where it comes from.
#
# NOT from the Apple Development certificate: its parenthesised value is the
# certificate's own id, not the team's (23JL... vs 552T...), and a build
# signed against that fails in a way that names neither. A provisioning
# profile's TeamIdentifier is the real one, and automatic signing writes a
# profile the first time the app is Run on a device from Xcode. The Developer
# ID certificate carries it too and is the fallback.
define ios_resolve_team
TEAM="$(IOS_TEAM)"; \
if [ -z "$$TEAM" ]; then \
	TEAM=$$(for p in "$$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"/*.mobileprovision \
	                 "$$HOME/Library/MobileDevice/Provisioning Profiles"/*.mobileprovision; do \
		[ -f "$$p" ] || continue; \
		security cms -D -i "$$p" 2>/dev/null | plutil -extract TeamIdentifier.0 raw - 2>/dev/null; \
	done | head -1); \
fi; \
if [ -z "$$TEAM" ]; then \
	TEAM=$$(security find-identity -v -p codesigning \
	  | sed -n 's/.*"Developer ID Application: .*(\([A-Z0-9]*\))".*/\1/p' | head -1); \
fi; \
if [ -z "$$TEAM" ]; then \
	echo "No Apple Developer Team ID found on this machine."; \
	echo "Sign in at Xcode > Settings > Accounts and Run the app on a device once,"; \
	echo "or pass IOS_TEAM=<teamid>."; \
	exit 1; \
fi
endef

# Signed build for a real device -- unlike ios-check, signing is left on, so
# this only works once each target device has been Run from Xcode at least
# once (RUNBOOK.md section 6: automatic signing has to see and trust a device
# before a CLI build can install to it).
# The forest is only ever read from the bundle, so it is staged first; a
# stale app/ios/Forest would otherwise ship whatever was staged last.
ios-build: ios-stage-forest ios-generate
	@$(ios_resolve_team); \
	cd app/ios && xcodebuild CURRENT_PROJECT_VERSION=$(APP_BUILD) -project KnowledgePress.xcodeproj -scheme KnowledgePress \
	  -destination 'generic/platform=iOS' -derivedDataPath build \
	  -allowProvisioningUpdates \
	  DEVELOPMENT_TEAM="$$TEAM" build

# Copy the exported corpus into app/ios/Corpus so an archive ships it inside
# the app. Development builds do not need this -- `make ios-install-corpus`
# pushes the corpus to the device's Application Support instead, and
# CorpusPacks prefers that copy over the bundled one.
#
# 743 MB in, 743 MB out, read in place: the packs open SQLITE_OPEN_READONLY
# and nothing writes to them, so nothing is ever copied back out of the
# bundle at runtime. Users download about 296 MB, since the .ipa is
# compressed and the packs are SQLite.
ios-stage-corpus:
	@test -f "$(IOS_CORPUS_DIR)/manifest.json" \
	  || { echo "No exported corpus at $(IOS_CORPUS_DIR) -- run 'make export-swift' in $(GUTENBERG_KG_DIR) first."; exit 1; }
	@echo "Staging corpus into app/ios/Corpus ..."
	@rm -rf app/ios/Corpus && mkdir -p app/ios/Corpus
	@cp -R "$(IOS_CORPUS_DIR)/." app/ios/Corpus/
	@git checkout -- app/ios/Corpus/.gitkeep 2>/dev/null || true
	@du -sh app/ios/Corpus

# Remove the staged corpus, so an ordinary device build stops carrying it.
ios-unstage-corpus:
	@rm -rf app/ios/Corpus && mkdir -p app/ios/Corpus
	@git checkout -- app/ios/Corpus/.gitkeep 2>/dev/null || true
	@echo "app/ios/Corpus emptied."

# Build the web forest and copy it into app/ios/Forest, where the Forest tab
# serves it through a custom URL scheme (see ForestView.swift). Beside it goes
# catalog.json, the slug -> (genre, book) table the app uses to answer the
# reader's books/<slug>.json from its own corpus packs. Built from this
# checkout, so the forest and the app always carry the same version.
ios-stage-forest: $(WEB_DEPS)
	$(call stage_forest,app/ios/Forest)

# Remove the staged forest; the Forest tab goes back to its placeholder.
ios-unstage-forest:
	$(call unstage_forest,app/ios/Forest)

# Export the native forest into app/ios/NativeForest, as mac-stage-native does
# for the Mac. An iPad with the memory for it shows it; every other device
# keeps the web forest. ios-archive runs it.
ios-stage-native: $(WEB_DEPS) $(FLOOR_PHOTOS) ios-unstage-native
	$(call stage_native,app/ios/NativeForest)

# Remove the staged native forest from app/ios/NativeForest.
ios-unstage-native:
	$(call unstage_forest,app/ios/NativeForest)

# Release archive for App Store Connect. Requires the corpus to be staged --
# checked rather than assumed, because an archive that builds, uploads and
# passes review with an empty Corpus folder is an app that does nothing, and
# the only symptom is a reviewer's rejection a week later. Stages both forests
# too, built from this checkout: the web one, so the Forest tab never ships its
# placeholder, and the native one for an iPad with the memory for it. Needs
# Node 22; web's packages and the floor photos are fetched when missing.
#
# Ends by checking the archive holds none of the debug-only private WebKit
# calls (scripts/check_private_api.py); the upload targets check again, since
# `make -o ios-archive ios-upload` sends an archive made earlier. mac-archive
# and mac-upload do the same.
ios-archive: ios-stage-corpus ios-stage-forest ios-stage-native ios-generate
	@$(ios_resolve_team); \
	cd app/ios && xcodebuild CURRENT_PROJECT_VERSION=$(APP_BUILD) -project KnowledgePress.xcodeproj -scheme KnowledgePress \
	  -destination 'generic/platform=iOS' -archivePath build/KnowledgePress.xcarchive \
	  -allowProvisioningUpdates \
	  DEVELOPMENT_TEAM="$$TEAM" archive \
	  && python3 ../../scripts/check_private_api.py build/KnowledgePress.xcarchive

# Export the archive as a signed .ipa and upload it to App Store Connect.
#
# Needs an App Store Connect API key in the keychain or ~/.appstoreconnect;
# `xcodebuild -exportArchive` prompts otherwise. See app/RUNBOOK.md section 8.
ios-upload: ios-archive
	@$(ios_resolve_team); \
	cd app/ios && python3 ../../scripts/check_private_api.py build/KnowledgePress.xcarchive \
	  && xcodebuild -exportArchive \
	  -archivePath build/KnowledgePress.xcarchive \
	  -exportOptionsPlist ExportOptions.plist \
	  -exportPath build/export \
	  -allowProvisioningUpdates \
	  && xcrun altool --upload-app --type ios \
	     --file build/export/KnowledgePress.ipa \
	     --apiKey "$$ASC_KEY_ID" --apiIssuer "$$ASC_ISSUER_ID"

# Installs and (re)launches the build on every reachable physical device.
#
# Reads the JSON rather than the printed table, on the same rule as
# ios_resolve_device: tunnelState "unavailable" is out, "connected" and
# "disconnected" are both in, and sameMachine transport drops simulators. The
# table's own State column was the first attempt and does not survive contact
# -- it prints "available (paired)" for an idle device but "connected" for one
# with a live tunnel, so grepping for "available" silently skipped every device
# that was ready to receive.
define ios_reachable_devices
xcrun devicectl list devices --json-output /dev/stdout 2>/dev/null \
  | python3 -c 'import json,sys; d=json.load(sys.stdin)["result"]["devices"]; c=lambda x: x.get("connectionProperties",{}); print("\n".join(x["identifier"] for x in d if c(x).get("tunnelState")!="unavailable" and c(x).get("transportType")!="sameMachine"))'
endef

ios-deploy-all: ios-build
	@ids=$$($(ios_reachable_devices)); \
	if [ -z "$$ids" ]; then \
		echo "No reachable physical devices. Wake and unlock one; see 'make ios-devices'."; \
		exit 1; \
	fi; \
	for id in $$ids; do \
		echo "--- $$id ---"; \
		xcrun devicectl device install app --device "$$id" "$(IOS_APP)" && \
		xcrun devicectl device process launch --device "$$id" --terminate-existing $(IOS_BUNDLE_ID); \
	done

# ios-deploy-all plus the corpus: build once, then on every reachable device
# install the app, copy the packs and relaunch. About 690 MB per device over
# Wi-Fi, and a device can drop off mid-copy, so a failure on one is recorded
# and the loop moves on to the next; the target still exits non-zero at the
# end and names what to retry. Does not re-export -- run `make export-swift`
# first after a corpus change.
ios-push-all: ios-build
	@test -f "$(IOS_CORPUS_DIR)/manifest.json" \
	  || { echo "No corpus at $(IOS_CORPUS_DIR) -- run 'make export-swift' in $(GUTENBERG_KG_DIR) first."; exit 1; }
	@ids=$$($(ios_reachable_devices)); \
	if [ -z "$$ids" ]; then \
		echo "No reachable physical devices. Wake and unlock one; see 'make ios-devices'."; \
		exit 1; \
	fi; \
	failed=""; \
	for id in $$ids; do \
		echo "--- $$id ---"; \
		xcrun devicectl device install app --device "$$id" "$(IOS_APP)" \
		  && $(MAKE) --no-print-directory ios-install-corpus IOS_DEVICE="$$id" \
		  && xcrun devicectl device process launch --device "$$id" --terminate-existing $(IOS_BUNDLE_ID) \
		  || failed="$$failed $$id"; \
	done; \
	if [ -n "$$failed" ]; then \
		echo "Failed on:$$failed"; \
		echo "Wake and unlock them, then rerun this, or 'make ios-deploy IOS_DEVICE=<id>' for the corpus alone."; \
		exit 1; \
	fi; \
	echo "App and corpus pushed to every reachable device."

# ---------------------------------------------------------------------------
# The Knowledge Press -- Mac app (app/macos)
#
# `swift run KnowledgePress` from app/GutenbergKGKit is still the fast loop.
# These targets produce the signed, sandboxed bundle a SwiftPM executable
# cannot be. The Mac App Store is the only way the app reaches anyone else;
# there is no notarized Developer ID build.
#
# The store build carries the corpus inside the .app, as the App Store iOS
# build does; CorpusPacks.bundledDirectory() finds it in Contents/Resources.
# An installed corpus still wins over the bundled one.
#
# mac-dev and mac-archive carry App Sandbox, so their Application Support is
# inside ~/Library/Containers/com.fluxfrontiers.knowledgepress; both bundle
# the corpus rather than rely on one being copied there.
# ---------------------------------------------------------------------------

MAC_CORPUS_DIR ?= $(IOS_CORPUS_DIR)

mac-generate:
	@command -v xcodegen >/dev/null 2>&1 \
	  || { echo "xcodegen not found -- brew install xcodegen"; exit 1; }
	cd app/macos && xcodegen generate

# Compiles without a certificate, so a code failure is never confused with a
# signing one -- the same role ios-check plays, and what CI runs.
mac-check: mac-generate
	cd app/macos && xcodebuild CURRENT_PROJECT_VERSION=$(APP_BUILD) -project KnowledgePress.xcodeproj \
	  -scheme KnowledgePress -destination 'platform=macOS' \
	  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build | tail -3

# Copy the exported corpus into app/macos/Corpus so the release build ships it
# inside the app; the Mac twin of ios-stage-corpus. mac-dev and `swift run` do
# not need it -- they read ~/Library/Application Support/Corpus, which
# CorpusPacks prefers over the bundled copy anyway.
mac-stage-corpus:
	@test -f "$(MAC_CORPUS_DIR)/manifest.json" \
	  || { echo "No exported corpus at $(MAC_CORPUS_DIR) -- run 'make export-swift' in $(GUTENBERG_KG_DIR) first."; exit 1; }
	@echo "Staging corpus into app/macos/Corpus ..."
	@rm -rf app/macos/Corpus && mkdir -p app/macos/Corpus
	@cp -R "$(MAC_CORPUS_DIR)/." app/macos/Corpus/
	@git checkout -- app/macos/Corpus/.gitkeep 2>/dev/null || true
	@du -sh app/macos/Corpus

# Remove the staged corpus, so mac-check and mac-dev stop carrying it.
mac-unstage-corpus:
	@rm -rf app/macos/Corpus && mkdir -p app/macos/Corpus
	@git checkout -- app/macos/Corpus/.gitkeep 2>/dev/null || true
	@echo "app/macos/Corpus emptied."

# The Mac twin of ios-stage-forest.
mac-stage-forest: $(WEB_DEPS)
	$(call stage_forest,app/macos/Forest)

# Remove the staged forest from app/macos/Forest.
mac-unstage-forest:
	$(call unstage_forest,app/macos/Forest)

# Export the native forest (NativeForest, drawn with Metal) afresh from this
# checkout into app/macos/NativeForest. The photo floor comes from a cache, so
# it is checked: without it the forest would ship with a plainer one.
mac-stage-native: $(WEB_DEPS) $(FLOOR_PHOTOS) mac-unstage-native
	$(call stage_native,app/macos/NativeForest)

# Remove the staged native forest from app/macos/NativeForest.
mac-unstage-native:
	$(call unstage_forest,app/macos/NativeForest)

# A Debug build signed with the Apple Development identity through automatic
# signing, which is the only way a Mac build gets a provisioning profile
# carrying the Private Cloud Compute entitlement today. Runs from the build
# directory; it is not for anyone else's machine. Same
# `-allowProvisioningUpdates` lesson as ios-build: without it xcodebuild
# cannot mint the profile and fails with "No profiles for ... were found".
# A Mac App Development profile also names the Mac it runs on, so the first
# build on a machine fails with `Device "<host>" isn't registered in your
# developer account` unless `-allowProvisioningDeviceRegistration` lets
# xcodebuild add it. Both flags together are what Xcode's own Run button does.
#
# Sandboxed, like the App Store build, so it stages the corpus too: its
# Application Support is the app's container, not the one `swift run` fills.
# The forest is only ever read from the bundle, so both are staged as well:
# the native one, and the web one for Intel Macs.
mac-dev: mac-stage-corpus mac-stage-forest mac-stage-native mac-generate
	@$(ios_resolve_team); \
	cd app/macos && xcodebuild CURRENT_PROJECT_VERSION=$(APP_BUILD) -project KnowledgePress.xcodeproj \
	  -scheme KnowledgePress -destination 'platform=macOS' \
	  -derivedDataPath build -configuration Debug \
	  -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
	  CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM="$$TEAM" \
	  build

# Launch the mac-dev build; see mac-dev.
mac-dev-run: mac-dev
	open app/macos/build/Build/Products/Debug/KnowledgePress.app

# Mac App Store archive: the Mac twin of ios-archive. Automatic signing picks
# the Apple Distribution identity and a Mac App Store profile, which grants
# PCC, so this keeps the entitlements file: PCC plus the App Sandbox the
# store requires. Stages the corpus and the forest for ios-archive's reasons.
# The native forest is the one a Mac with Apple silicon shows. The web one is
# for the Intel Macs macOS 26 still runs on; drop mac-stage-forest to leave it out.
mac-archive: mac-stage-corpus mac-stage-forest mac-stage-native mac-generate
	@$(ios_resolve_team); \
	cd app/macos && xcodebuild CURRENT_PROJECT_VERSION=$(APP_BUILD) -project KnowledgePress.xcodeproj \
	  -scheme KnowledgePress -destination 'generic/platform=macOS' \
	  -archivePath build/KnowledgePress.xcarchive \
	  -allowProvisioningUpdates \
	  CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM="$$TEAM" archive \
	  && python3 ../../scripts/check_private_api.py build/KnowledgePress.xcarchive

# Export the archive as a signed installer .pkg and upload it; the Mac twin of
# ios-upload, with the same ExportOptions.plist and the same App Store Connect
# API key. Same bundle ID as the iOS app, so it lands on that app record once
# the record has macOS added as a platform. See app/RUNBOOK.md section 8.
mac-upload: mac-archive
	@$(ios_resolve_team); \
	cd app/macos && python3 ../../scripts/check_private_api.py build/KnowledgePress.xcarchive \
	  && xcodebuild -exportArchive \
	  -archivePath build/KnowledgePress.xcarchive \
	  -exportOptionsPlist ../ios/ExportOptions.plist \
	  -exportPath build/export \
	  -allowProvisioningUpdates \
	  && xcrun altool --upload-app --type macos \
	     --file build/export/KnowledgePress.pkg \
	     --apiKey "$$ASC_KEY_ID" --apiIssuer "$$ASC_ISSUER_ID"
