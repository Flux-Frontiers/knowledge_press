import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);

test("existing collections survive preference changes and library jumps close the panel", () => {
  let save = JSON.stringify({ version: 1, library: ["hamlet", "a_book_no_longer_here"], grovesVisited: ["shakespeare"], season: "winter", timeOfDay: "night" });
  globalThis.window = { localStorage: { getItem: () => save, setItem: (_, value) => { save = value; } } };
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  assert.deepEqual(useGame.getState().library, ["hamlet"]);
  assert.equal(useGame.getState().preferences.pace, "gentle");
  useGame.getState().setPreferences({ camera: "high", sensitivity: 1.2 });
  const saved = JSON.parse(save);
  assert.deepEqual(saved.library, ["hamlet"]);
  assert.deepEqual(saved.grovesVisited, ["shakespeare"]);
  assert.equal(saved.preferences.camera, "high");
  // The season and clock are the date's and Live each visit, not the save's.
  assert.equal(saved.season, undefined);
  assert.equal(useGame.getState().timeMode, "live");
  useGame.getState().toggleLibrary();
  useGame.getState().requestJump({ x: 1, z: 2, yaw: 0 });
  assert.equal(useGame.getState().libraryOpen, false);
});

test("leaving the ring puts the lantern trail away; a grove jump keeps it", () => {
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().toggleCircuit();
  st().selectGrove("horror");
  st().toggleCircuit(); // End tour
  assert.equal(st().selectedGrove, null);
  st().toggleCircuit();
  st().selectGrove("drama");
  st().setTravelMode("free"); // steered off the ring
  assert.equal(st().selectedGrove, null);
  st().selectGrove("letters");
  st().requestJump({ x: 0, z: 0, yaw: 0 }); // atlas jump: trail should lead there
  assert.equal(st().selectedGrove, "letters");
});

test("reset puts every setting back and forgets the tour welcome, but keeps the press", () => {
  const store = new Map([["kpf-tour-heard", "1"]]);
  globalThis.window = {
    localStorage: {
      getItem: (k) => store.get(k) ?? null,
      setItem: (k, v) => { store.set(k, v); },
      removeItem: (k) => { store.delete(k); },
    },
  };
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const { tourHeard } = require(`${process.env.FOREST_TEST_BUILD}/tourScript.js`);
  const { seasonFor } = require(`${process.env.FOREST_TEST_BUILD}/seasons.js`);
  const { timeZonePlace } = require(`${process.env.FOREST_TEST_BUILD}/sky.js`);
  const st = () => useGame.getState();
  st().setPreferences({ camera: "god", narrate: true, weather: true, fog: "heavy" });
  st().setPreferences({ sounds: 0.5, silent: true, speakMoots: false, readVoice: "Samantha", readRate: 0.95, mootVoices: ["Daniel", ""] });
  st().setSeason("winter");
  st().toggleTimeOfDay();
  st().collect("hamlet", "Hamlet");
  assert.deepEqual(st().library, ["hamlet"]);
  assert.equal(tourHeard(), true);
  st().resetSettings();
  assert.equal(st().preferences.camera, "follow");
  assert.equal(st().preferences.narrate, false);
  assert.equal(st().preferences.weather, false);
  assert.equal(st().preferences.fog, "normal");
  assert.equal(st().season, seasonFor(new Date(), timeZonePlace(new Date())));
  assert.equal(st().timeMode, "live");
  assert.equal(tourHeard(), false);
  assert.deepEqual(st().library, ["hamlet"]);
  const saved = JSON.parse(store.get("kpf-library-v1"));
  assert.equal(saved.preferences.camera, "follow");
  // Everything heard goes to today's defaults, not the ones first saved.
  const { sounds, silent, speakMoots, readVoice, readRate, mootVoices } = saved.preferences;
  assert.deepEqual([sounds, silent, speakMoots, readVoice, readRate, mootVoices], [0.25, false, true, "", 0.8, ["", ""]]);
  assert.deepEqual(saved.library, ["hamlet"]);
});

test("emptying the press takes every book out and saves it", () => {
  const store = new Map();
  globalThis.window = {
    localStorage: {
      getItem: (k) => store.get(k) ?? null,
      setItem: (k, v) => { store.set(k, v); },
      removeItem: (k) => { store.delete(k); },
    },
  };
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().collect("hamlet", "Hamlet");
  st().emptyPress();
  assert.deepEqual(st().library, []);
  assert.equal(st().lastReadSlug, null);
  assert.deepEqual(JSON.parse(store.get("kpf-library-v1")).library, []);
});

test("exit goes back to the start screen with every panel shut and the tour over", () => {
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().play();
  st().toggleCircuit();
  st().openCatalog("drama");
  st().toggleHelp();
  st().setQuery("fire");
  st().exit();
  assert.equal(st().playing, false);
  assert.equal(st().travelMode, "free");
  assert.equal(st().catalogOpen, false);
  assert.equal(st().helpOpen, false);
  assert.equal(st().query, "");
});

test("the tour started from god's eye dives to the cart first", () => {
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const { sim } = require(`${process.env.FOREST_TEST_BUILD}/sim.js`);
  const st = () => useGame.getState();
  if (st().travelMode === "circuit") st().toggleCircuit();
  st().setPreferences({ camera: "high" });
  st().setPreferences({ camera: "god" });
  sim.x = 12; sim.z = -7; sim.yaw = 0.5;
  st().toggleCircuit();
  assert.equal(st().travelMode, "circuit");
  assert.deepEqual(st().jump, { x: 12, z: -7, yaw: 0.5 });
  assert.deepEqual(st().flight, { to: "high", reopen: null });
  st().endFlight();
  assert.equal(st().preferences.camera, "high");
  assert.equal(st().travelMode, "circuit");
  st().toggleCircuit();
  assert.equal(st().flight, null);
});

test("a jump from the Wheel's view or god's eye (Home, a tree) takes the cart's own view back", () => {
  globalThis.window = { localStorage: { getItem: () => null, setItem: () => {} } };
  const { useGame } = require(`${process.env.FOREST_TEST_BUILD}/store.js`);
  const st = () => useGame.getState();
  st().setPreferences({ camera: "high" });
  st().setPreferences({ camera: "wheel" });
  st().requestJump({ x: 0, z: 0, yaw: 0 }, "Home · the corpus redwood");
  assert.equal(st().preferences.camera, "high");
  // From god's eye the camera dives down to the cart's view.
  st().setPreferences({ camera: "god" });
  st().requestJump({ x: 0, z: 0, yaw: 0 }, "Home · the corpus redwood");
  assert.deepEqual(st().flight, { to: "high", reopen: null });
  st().endFlight();
  assert.equal(st().preferences.camera, "high");
  // A flight to a tree keeps its own landing view and card.
  st().setPreferences({ camera: "god" });
  st().flyTo({ x: 0, z: 0, yaw: 0 }, undefined, "hamlet");
  assert.deepEqual(st().flight, { to: "follow", reopen: "hamlet" });
});
