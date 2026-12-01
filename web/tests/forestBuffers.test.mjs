import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);

/** Every typed array reachable from a value, in a fixed order: through objects, arrays and Maps. */
function typedArrays(value, found = [], seen = new Set()) {
  if (value === null || typeof value !== "object" || seen.has(value)) return found;
  seen.add(value);
  if (ArrayBuffer.isView(value)) found.push(value);
  else if (value instanceof Map) for (const v of value.values()) typedArrays(v, found, seen);
  else for (const v of Array.isArray(value) ? value : Object.values(value)) typedArrays(v, found, seen);
  return found;
}

/** A typed array's kind, length and contents, as one string. */
function print(a) {
  const bytes = new Uint8Array(a.buffer, a.byteOffset, a.byteLength);
  return `${a.constructor.name}:${a.length}:${createHash("sha1").update(bytes).digest("hex")}`;
}

// One test, so the forest is grown twice and not three times: growing it is the slow part.
test("the transfer list names every buffer once; a forest handed over arrives whole, and the next grows the same", () => {
  const { buildForest, forestBuffers } = require(`${process.env.FOREST_TEST_BUILD}/forest.js`);
  const first = buildForest(1);
  const arrays = typedArrays(first);
  const buffers = forestBuffers(first);
  const want = new Set(arrays.map((a) => a.buffer));
  // A typed array added to Forest and left off the list would be copied, not moved.
  assert.equal(new Set(buffers).size, buffers.length, "a buffer listed twice cannot be transferred");
  assert.equal(buffers.length, want.size);
  for (const b of buffers) assert.ok(want.has(b));
  // The leaves' six, the redwood's eight, and four per grove.
  assert.equal(want.size, 14 + 4 * first.chunks.length);
  for (const b of buffers) assert.ok(b.byteLength > 0);

  const before = arrays.map(print);
  // What postMessage does with a transfer list, forestWorker.ts.
  const moved = structuredClone({ id: 1, forest: first }, { transfer: buffers });
  for (const a of arrays) assert.ok(a.buffer.detached, "the sender keeps no copy");
  assert.deepEqual(typedArrays(moved.forest).map(print), before);
  // The worker keeps growTree's skeleton cache between requests. Nothing it keeps
  // may share a buffer with what it handed over, or the next forest grows wrong.
  assert.deepEqual(typedArrays(buildForest(1)).map(print), before);
});
