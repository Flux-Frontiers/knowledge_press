/// <reference lib="webworker" />
// Grows the forest off the main thread. Space colonization over ~400k chunk
// points takes a couple of seconds; here it never freezes the page. The
// worker keeps growTree's skeleton cache between requests, so a leaf-level
// change only re-places leaves. The forest's arrays are handed to the page,
// not copied (forestBuffers), which empties them here: so each request grows
// afresh, and the worker keeps no forest of its own.
import { buildForest, forestBuffers } from "./forest";

self.onmessage = (e: MessageEvent<{ id: number; leafScale: number }>) => {
  const forest = buildForest(e.data.leafScale);
  (self as unknown as DedicatedWorkerGlobalScope).postMessage({ id: e.data.id, forest }, forestBuffers(forest));
};
