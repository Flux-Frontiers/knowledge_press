# The Knowledge Press — iPhone app

**First time? Follow [../RUNBOOK.md](../RUNBOOK.md)** — this file is the
target's reference, the runbook is the ordered checklist.

The iOS shell. One file (`Sources/KnowledgePressApp.swift`); everything it
draws comes from the `KnowledgePressUI` target in
[`../GutenbergKGKit`](../GutenbergKGKit), shared with the Mac app.

## What runs where

| | Where it runs | Needs the network |
|---|---|---|
| Answer | Apple Foundation Models, on the phone | no |
| Passages | the installed corpus packs | no |
| Browse | the same packs | no |

With the packs installed the app is offline end to end. Build them on the Mac,
in a `gutenberg_kg` checkout:

```sh
gutenkg export-swift        # core.pack, gutenberg.pack + .vectors, diaries.pack + .vectors
gutenkg export-embedder     # BGEEmbedder.mlpackage, vocab.txt, embedder.json
```

…then copy that directory into the app's `Application Support/Corpus`. Settings
▸ Corpus reports what was found, and why if it would not open.

Without packs the app falls back to the worker for passages, so it is usable
before the ~800 MB download.

## Requirements

- **iOS 26 or later** on an Apple Intelligence device (iPhone 15 Pro or newer)
  for on-device answers. Older phones run everything else and show why the
  on-device engine is unavailable — they are not blocked from the app.
- Xcode 26 (iOS 26 SDK) to build.
- A worker reachable from the phone: `make up` at the root of a `gutenberg_kg`
  checkout, then set the worker URL in Settings to
  `http://<your-mac>.local:8000`. `localhost` is the phone, not the Mac — the
  app cannot find your worker there. If the phone cannot connect but
  `curl http://localhost:8000` works on the Mac, check that only one container
  runtime is running (`make down-all`, then `make up`, both in `gutenberg_kg`)
  and that the app has Local Network access in iOS Settings. The full
  checklist is in gutenberg_kg's
  [INSTALLATION.md](https://github.com/Flux-Frontiers/gutenberg_kg/blob/main/docs/INSTALLATION.md#serving-phones-and-other-devices-on-your-lan).

## Build

With [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
cd app/ios
xcodegen generate
open KnowledgePress.xcodeproj
```

Set your signing team on the KnowledgePress target, pick your device, run.

Without XcodeGen, the same target by hand:

1. **File ▸ New ▸ Project ▸ iOS ▸ App**, name `KnowledgePress`, interface
   SwiftUI, language Swift. Save it in `app/ios/`.
2. Delete the generated `ContentView.swift` and `<name>App.swift`; drag in
   `Sources/KnowledgePressApp.swift` instead.
3. **File ▸ Add Package Dependencies… ▸ Add Local…**, choose
   `app/GutenbergKGKit`, and add the **KnowledgePressUI** library product to
   the app target.
4. In the target's Info tab add `NSAppTransportSecurity` →
   `NSAllowsLocalNetworking` = YES, and an `NSLocalNetworkUsageDescription`
   string, so the phone may talk to the worker over plain HTTP on your LAN.
5. Set the deployment target to iOS 18 and your signing team.

## Simulator note

The Simulator does not run Apple Foundation Models. `SystemLanguageModel
.default.availability` reports `deviceNotEligible` there, the app says so in
Settings, and the answer engine falls back — which is the same path an
ineligible phone takes, so it is worth seeing once. Test real answers on
hardware.

## Checking touch on an iPad

On an iPad with an M-series chip, the Forest tab shows the native Metal
forest, driven by touch. Two files handle touch:

- `TouchInput.swift` decides what each finger and key means.
- `ForestTouchView.swift` passes it UIKit's events.

The first is tested on a Mac. The second runs only on an iPad, so check it
there by hand.

### Run the automated tests

```sh
cd app/GutenbergKGKit
swift test --filter ForestTouchTests   # the touch tests, under a second
swift test                             # everything, as CI runs it
```

`ForestTouchTests.swift` covers these cases:

- The left thumb drives, and its signs match W, A, S and D.
- The thumb reaches full speed 80 points (about 1.5 cm) from where it landed, and
  goes no faster past that.
- A finger that moves under 10 points taps. The 10 points are the distance
  the finger traveled, not how far it ended from where it started.
- The second finger looks around, and a third finger is ignored.
- A pinch neither looks nor taps.
- God's eye lets go of fingers but keeps keys held.
- Esc lets go of everything.
- Shift is held but the app is not told of it.
- The key table matches the iOS SDK's HID usages and the Mac's key codes
  from Carbon.

CI runs the same tests on every pull request into `main` or `develop`.
`make ios-check` compiles `ForestTouchView.swift` for iOS but never runs it.

### Install a test copy on the iPad

Use a separate bundle ID so that the App Store copy on the iPad stays as it
is. Do not archive or upload from a checkout where you staged the native
forest: the staged forest (about 130 MB) would go into the archive.

1. Find the iPad's UDID:

   ```sh
   make ios-devices
   ```

2. Stage the native forest into `app/ios/NativeForest`. This needs Node 22;
   the first run also installs web's packages.

   ```sh
   make ios-stage-native
   ```

3. Build the test copy. Replace `<TEAM>` with your signing team ID. The
   empty `CODE_SIGN_ENTITLEMENTS` is there because the test bundle ID cannot
   carry the App Store app's entitlements.

   ```sh
   cd app/ios
   xcodebuild -project KnowledgePress.xcodeproj -scheme KnowledgePress \
     -configuration Release -destination 'generic/platform=iOS' \
     -derivedDataPath build/padtest \
     PRODUCT_BUNDLE_IDENTIFIER=com.fluxfrontiers.knowledgepress.padtest \
     CODE_SIGN_ENTITLEMENTS= DEVELOPMENT_TEAM=<TEAM> \
     CODE_SIGN_STYLE=Automatic build
   ```

4. Install the test copy and push the corpus to it. Replace `<UDID>` with
   the iPad's UDID.

   ```sh
   xcrun devicectl device install app --device <UDID> \
     build/padtest/Build/Products/Release-iphoneos/KnowledgePress.app
   cd ../..
   make ios-install-corpus IOS_BUNDLE_ID=com.fluxfrontiers.knowledgepress.padtest \
     IOS_DEVICE=<UDID>
   ```

5. Open the test copy on the iPad and go to the Forest tab. The first load
   takes several seconds.

### Check touch by hand

Hold the iPad in landscape. Work through the table in order. Each row is a
check that `swift test` cannot do.

| # | Do this | Expect | A failure looks like |
|---|---|---|---|
| 1 | Put your left thumb anywhere on the left half and slide it up. Nothing is drawn: where the thumb lands is the center. | A short slide drives slowly. About 1.5 cm (a thumb's width) is full speed; farther adds nothing. | Nothing moves, or the cart reverses. |
| 2 | Slide the left thumb left, then right. | The cart steers left, then right. | The cart steers the wrong way. |
| 3 | Lift the left thumb. | The cart coasts to a stop. | The cart keeps driving. |
| 4 | Drag a finger on the right half. | The view turns with the finger. | The view does not move, or jumps. |
| 5 | Drive with the left thumb and look with the right at the same time. | Both work together. | One of them stops while the other is down. |
| 6 | Tap a tree. | Its card opens. | Nothing happens, or the card for another tree opens. |
| 7 | Tap the redwood. | Every book is listed. | Nothing happens. |
| 8 | Press the camera button until you reach god's eye. Drag one finger. | The map moves, and the cart does not drive. | The cart drives. |
| 9 | In god's eye, pinch out, then in. | The map zooms in, then out. | Nothing zooms, or the map also slides. |
| 10 | Pinch, then lift both fingers. | No card opens. | A tap fires at the end of the pinch. |
| 11 | Drive with the left thumb, then swipe up to go home. Open the app again. | The cart is stopped. | The cart is still driving. |
| 12 | Attach a keyboard. Hold W, then A. Hold Shift with W, then press Space. | W drives, A steers, Shift boosts and Space brakes. | A key does nothing, or a key stays held after you let go. |
| 13 | Hold W and press Esc. | The cart stops. | The cart keeps driving. |
| 14 | Hold Command and press W. | The cart does not drive. Command keys go to the app and the system. | The cart drives forward. |
| 15 | Send the New Year's link (below). | Night falls and the fireworks show plays, from a cold start and again with the app open. | The web forest opens, or no show plays. |

The test copy registers the same `knowledgepress` URL scheme as the App
Store app. Two apps on one iPad that claim the same scheme leave Safari's
choice undefined, so send the link to the test copy by its bundle ID:

```sh
xcrun devicectl device process launch --device <UDID> --terminate-existing \
  --payload-url knowledgepress://newyears com.fluxfrontiers.knowledgepress.padtest
```

Drop `--terminate-existing` to send it to the app while it is open.

### Remove the test copy

```sh
xcrun devicectl device uninstall app --device <UDID> \
  com.fluxfrontiers.knowledgepress.padtest
make ios-unstage-native
```
