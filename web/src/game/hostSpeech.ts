/**
 * The app's voices, behind the part of `speechSynthesis` that speech.ts uses.
 *
 * Inside the Knowledge Press app a page's own speech offers only the built-in
 * voices, so the app speaks for it: every utterance goes to one engine there
 * (ForestSpeech.swift), in the voice Browse would pick. The queue kept here is
 * the truth about what is being said; word from the app about an utterance no
 * longer in it is stale and dropped.
 */

import { host } from "./host";

/** Whose voice an utterance wants: one author for a book, two and the one speaking for a moot, none for narration. */
export type Cast = {
  wants: readonly { gender: string | null; accent: string | null }[];
  /** The voice names chosen in Settings, one per author; "" for automatic. */
  chosen: readonly string[];
  speaker: 0 | 1;
};

const NARRATION: Cast = { wants: [], chosen: [], speaker: 0 };
const casts = new WeakMap<SpeechSynthesisUtterance, Cast>();

/** Tell the app whose voice `u` wants. A browser's own engine goes by `u.voice` and never sees this. */
export function setCast(u: SpeechSynthesisUtterance, cast: Cast): void {
  casts.set(u, cast);
}

let nextId = 0;
/** Counts the times the app's reader took over; the app refuses an utterance sent before the last one. */
let epoch = 0;
let queue: { id: number; u: SpeechSynthesisUtterance }[] = [];
let names: string[] = [];
let paused = false;
/** An end that crossed with a pause. It waits for resume(), or a paused book would go on to its next block. */
let late: (() => void) | null = null;
const watchers = new Set<() => void>();

const fire = (handler: unknown) => { (handler as (() => void) | null | undefined)?.(); };

host.on((c) => {
  if (c.kind === "quiet") epoch = c.epoch;
  else if (c.kind === "voices") {
    epoch = c.epoch;
    names = c.names;
    for (const fn of [...watchers]) fn();
  } else if (c.kind === "saying") fire(queue.find((q) => q.id === c.id)?.u.onboundary);
  else if (c.kind === "said") {
    const said = queue.find((q) => q.id === c.id);
    if (!said) return;
    const end = () => {
      if (!queue.includes(said)) return;
      queue = queue.filter((q) => q !== said);
      fire(c.finished ? said.u.onend : said.u.onerror);
    };
    if (paused) late = end;
    else end();
  }
});

const engine = {
  get speaking() { return queue.length > 0; },
  get pending() { return queue.length > 1; },
  get paused() { return paused; },
  getVoices: () => names.map((name) => ({ name, lang: "en-US", default: false, localService: true, voiceURI: name })),
  speak(u: SpeechSynthesisUtterance) {
    const id = ++nextId;
    queue.push({ id, u });
    host.post({ kind: "speak", id, epoch, text: u.text, rate: u.rate, ...(casts.get(u) ?? NARRATION) });
  },
  cancel() {
    paused = false;
    late = null;
    const cut = queue;
    queue = [];
    host.post({ kind: "speechCancel" });
    queueMicrotask(() => { for (const { u } of cut) fire(u.onerror); });
  },
  pause() {
    paused = true;
    host.post({ kind: "speechPause" });
  },
  resume() {
    paused = false;
    host.post({ kind: "speechResume" });
    const end = late;
    late = null;
    if (end) queueMicrotask(end);
  },
  addEventListener(_type: string, fn: () => void) { watchers.add(fn); },
  removeEventListener(_type: string, fn: () => void) { watchers.delete(fn); },
};

/** The app's voices as a `SpeechSynthesis`, or null outside the app. */
export function hostSynth(): SpeechSynthesis | null {
  return host.available ? (engine as unknown as SpeechSynthesis) : null;
}
