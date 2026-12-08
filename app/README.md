# The Knowledge Press — native app

Swift workspace for the native app described in
[analysis/APP_ARCHITECTURE.md](../analysis/APP_ARCHITECTURE.md).

**Setting it up for the first time? Follow [RUNBOOK.md](RUNBOOK.md)** — build
the packs, convert the embedder, compile, install, verify.
**New to Apple platforms?** [docs/APP_INTERNALS.md](../docs/APP_INTERNALS.md)
explains how the whole thing fits together.

## Layout

```
app/
├── GutenbergKGKit/                 Swift package — the app core
│   ├── Sources/GutenbergKGKit/     headless, testable
│   │   ├── WorkerClient.swift        async /runsync client (Swift port of
│   │   │                             kg_utils.worker.client.WorkerClient)
│   │   ├── Models.swift              Codable mirrors of the worker JSON schema
│   │   ├── QueryOrchestrator.swift   retrieval → budget → synthesis, streamed
│   │   ├── Embedding/                WordPieceTokenizer, BGEEmbedder (Core ML)
│   │   ├── Retrieval/                RetrievalEngine + WorkerRetrieval,
│   │   │                             CorpusPacks/PassagePack/CatalogPack,
│   │   │                             VectorIndex (mmap + vDSP), LocalRetrieval
│   │   ├── Synthesis/                SynthesisBackend protocol, ContextBudgeter,
│   │   │                             SynthesisPrompt, OnDeviceSynthesis
│   │   └── Forest/                   ForestServer (bundle files + book text
│   │                                 from the packs), ForestBridge messages
│   ├── Sources/KnowledgePressUI/   shared SwiftUI — chat, browse, forest,
│   │                               settings, and one root view per platform
│   ├── Sources/NativeForest/       the forest drawn with Metal, macOS only: the
│   │                               Forest tab on a Mac with Apple silicon
│   ├── Sources/KnowledgePress/     macOS shell (`swift run KnowledgePress`)
│   └── Tests/                      Swift Testing suites
├── ForestViewer/                   developer window and snapshots for NativeForest
└── ios/                            iPhone shell + XcodeGen spec — see its README
```

## Where the work happens

| | Runs | Offline |
|---|---|---|
| Answer | Apple Foundation Models, on the device | yes |
| Passages | the installed corpus packs | yes |
| Browse | the same packs | yes |
| Forest | on a Mac with Apple silicon the native forest; elsewhere the web forest staged into the bundle, book text from the packs | yes |

With packs installed the app answers with the network off. Build them in a
`gutenberg_kg` checkout with `gutenkg export-swift` and
`gutenkg export-embedder`, then copy the output into
Application Support ▸ Corpus — see [On-device corpus packs](https://github.com/Flux-Frontiers/gutenberg_kg/blob/main/docs/ON_DEVICE.md) in gutenberg_kg.
With no packs the app falls back to the worker, so nothing breaks before the
first download.

The on-device engine needs macOS 26 / iOS 26 on Apple Intelligence hardware.
Everywhere else the app still runs — the provider picker says why the engine
is unavailable and falls back to the worker, the same way `chat.py` falls back
when no local model is reported.

## Build & test

```sh
cd app/GutenbergKGKit
swift build
swift test
```

`swift test` needs the full Xcode toolchain for the Testing framework
(CommandLineTools alone can build the library but not run the tests). If
`xcode-select -p` reports CommandLineTools, either switch once with
`sudo xcode-select -s /Applications/Xcode-beta.app/Contents/Developer` or
prefix commands with `DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer`.

The iPhone app builds from `app/ios` — see [ios/README.md](ios/README.md).

The Forest tab needs the web forest staged into the shell:
`make ios-stage-forest` or `make mac-stage-forest` (Node 22, after
`make web-install`). The archives and `make mac-dev` stage it themselves,
and an unstaged build shows a placeholder that says what to run. How it is
served is covered in
[Inside the app §9](../docs/APP_INTERNALS.md#9-the-forest-inside-the-app).

A Mac with Apple silicon shows the native forest instead, which
`make mac-stage-native` stages; the archive and `make mac-dev` run it. Its keys are the
game's: W A S D, Shift and Space drive, arrows or a drag look, E presses, R
opens the book, C changes the view, H goes home, Q starts the tour; Z reads
the tour aloud. The Picture button at the top right, or 1 to 4, picks how much
it draws; 0 is automatic, which starts at the best level the Mac's GPU has the
hardware for and steps down while it runs under about 35 frames a second. A
debug build run with `-ForestTiming YES` prints its frame
rate and GPU time.

## Live smoke test

Start the worker (`make up` or `make run` in a `gutenberg_kg` checkout), then
any client call against `http://localhost:8000` — e.g.
`WorkerClient(baseURL:).stats()` — returns live corpus totals. The fixture
JSON in `Tests/GutenbergKGKitTests/ModelDecodingTests.swift` is the
worker-schema contract: update it in lockstep with `serve/handler.py`.

`ContextBudgeterTests` is the other contract worth keeping honest: it pins the
prompt shape against `kg_utils/synthesis/_text.py`, so a change there should
break a test here.

## License

This directory is **not** under the repository's Elastic License 2.0. It is
the source of a shipping App Store application and carries a separate
proprietary license: read it, build it, run it on your own hardware, but do
not redistribute it or publish it to any app marketplace. See
[LICENSE](LICENSE) here, and [TRADEMARK.md](../TRADEMARK.md) for the name and
the icon, which no code license covers.

`fm-repro/` is excepted and stays Elastic-2.0, so that Apple and anyone else
can run the reproducer freely.
