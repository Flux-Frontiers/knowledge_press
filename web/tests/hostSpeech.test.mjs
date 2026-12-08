import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);

// The forest inside the app: no speech of its own, and a handler that records what is posted.
const posted = [];
globalThis.window = { setTimeout, clearTimeout, webkit: { messageHandlers: { forest: { postMessage: (m) => posted.push(m) } } } };
globalThis.document = { visibilityState: "visible", addEventListener() {} };
globalThis.SpeechSynthesisUtterance = class {
  constructor(text) { this.text = text; }
  // WebKit's own rule; the app's voices are plain objects.
  set voice(_v) { throw new TypeError("The SpeechSynthesisUtterance.voice attribute must be an instance of SpeechSynthesisVoice"); }
};

const speech = require(`${process.env.FOREST_TEST_BUILD}/speech.js`);
const tell = (command) => window.__forestHost.dispatch(command);
const spoken = () => posted.filter((m) => m.kind === "speak");
const last = () => spoken().at(-1);
const settle = () => new Promise((r) => setTimeout(r, 0));
const TWAIN = { gender: "male", accent: "en-US" };
tell({ kind: "voices", names: ["Aaron (Enhanced)", "Daniel"], epoch: 0 });

test("a book's blocks go to the app one at a time, with the author's voice wanted", () => {
  speech.readAloud({ blocks: ["One.", "Two."], from: 0, want: TWAIN });
  assert.deepEqual([last().text, last().wants, last().chosen], ["One.", [TWAIN], [""]]);
  const count = spoken().length;
  tell({ kind: "said", id: last().id, finished: true });
  assert.equal(spoken().length, count + 1);
  assert.equal(last().text, "Two.");
  tell({ kind: "said", id: last().id, finished: true });
  assert.equal(speech.readingState(), "idle");
});

test("a moot line carries both authors and who speaks, and the app's voices fill Settings", () => {
  const wants = [TWAIN, { gender: "female", accent: "en-GB" }];
  speech.speak("Well.", false, { speaker: 1, wants, chosen: ["", "Daniel"] });
  assert.deepEqual([last().wants, last().chosen, last().speaker], [wants, ["", "Daniel"], 1]);
  assert.deepEqual(speech.mootVoiceNames(), ["Aaron (Enhanced)", "Daniel"]);
  speech.hush();
});

test("a block that ends as the listener pauses does not bring on the next until play", async () => {
  speech.readAloud({ blocks: ["One.", "Two."], from: 0 });
  const { id } = last();
  speech.pauseReading();
  tell({ kind: "said", id, finished: true });
  await settle();
  assert.equal(last().id, id);
  assert.equal(speech.readingState(), "paused");
  speech.resumeReading();
  await settle();
  assert.equal(last().text, "Two.");
  assert.equal(speech.readingState(), "playing");
  speech.stopReading();
});

test("an end that arrives after a cancel is stale, and the next reading is untouched", async () => {
  speech.readAloud({ blocks: ["Old one.", "Old two."], from: 0 });
  const { id } = last();
  speech.readAloud({ blocks: ["New one.", "New two."], from: 0 });
  tell({ kind: "said", id, finished: true });
  await settle();
  assert.equal(last().text, "New one.");
  assert.equal(speech.readingState(), "playing");
  speech.stopReading();
});

test("after quiet, what is said carries the new epoch; a refused line leaves nothing speaking", () => {
  tell({ kind: "quiet", epoch: 5 });
  speech.speak("Welcome.");
  assert.equal(last().epoch, 5);
  assert.equal(speech.speaking(), true);
  tell({ kind: "said", id: last().id, finished: false });
  assert.equal(speech.speaking(), false);
});

test("unlocking speech says nothing in the app, so a tap does not pause Browse", () => {
  const count = posted.length;
  speech.unlockSpeech(true);
  assert.equal(posted.length, count);
});
