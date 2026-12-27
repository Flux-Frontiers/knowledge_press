# Architecture overview

How the iPhone, iPad and Mac app and the web forest fit together. An arrow
points from a caller to what it uses, or from a build input to what it makes.

[![Architecture of the Knowledge Press: the app shells use KnowledgePressUI, which uses GutenbergKGKit for search and answers and NativeForest for the Metal forest](images/architecture-overview.svg)](images/architecture-overview.svg)

Select the diagram to open it at full size.

- **Three package targets.** `GutenbergKGKit` finds passages, writes answers
  and reads books. `NativeForest` draws the forest with Metal. Neither uses
  the other; `KnowledgePressUI` joins them.
- **Search.** With a corpus installed, `LocalRetrieval` searches it on the
  device. Without one, `WorkerRetrieval` asks the worker.
- **Answers.** `QueryOrchestrator` returns the passages first, then the answer
  from Apple's on-device model or Private Cloud Compute. When the worker
  writes the answer, `AppModel` calls it directly.
- **The forest.** Macs, and iPads with 8 GB or more, show the Metal forest.
  Other devices show the web forest, and so does the app when the Metal forest
  is missing or fails to build. `web/` is the source of both.

The Swift part comes from the repository's SwiftKG code graph, checked against
the source. [Inside the app](APP_INTERNALS.md) explains each part.
