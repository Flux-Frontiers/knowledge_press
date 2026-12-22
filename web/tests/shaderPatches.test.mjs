import { test } from "node:test";
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";

// The forest patches three's own shaders by exact text (onBeforeCompile in Trees.tsx,
// Uplights.tsx, Environment.tsx and World.tsx). These are the lines it replaces and the names its
// GLSL uses, by the shader each patched material compiles: `physical` for
// MeshStandardMaterial and `depth` for MeshDepthMaterial (three's WebGLPrograms.js
// shaderIDs). A three upgrade that moves one fails here, not on screen.
const ANCHORS = {
  "#include <begin_vertex>": ["physical.vertexShader", "depth.vertexShader"],
  "#include <color_fragment>": ["physical.fragmentShader"],
  "#include <project_vertex>": ["physical.vertexShader", "depth.vertexShader"],
  "#include <emissivemap_fragment>": ["physical.fragmentShader"],
  "#include <lights_fragment_begin>": ["physical.fragmentShader"],
  "#include <fog_fragment>": ["physical.fragmentShader"],
  "#include <map_fragment>": ["physical.fragmentShader"],
};

const count = (text, part) => text.split(part).length - 1;

test("every shader line the forest replaces is in three's shaders once", async () => {
  const { ShaderLib } = await import("three");
  for (const [anchor, shaders] of Object.entries(ANCHORS)) {
    for (const name of shaders) {
      const [lib, stage] = name.split(".");
      assert.equal(count(ShaderLib[lib][stage], anchor), 1, `${anchor} in ShaderLib.${name}; re-check the onBeforeCompile patches`);
    }
  }
});

test("the names the patches' GLSL uses are still three's", async () => {
  const { ShaderChunk, ShaderLib } = await import("three");
  assert.ok(ShaderChunk.begin_vertex.includes("vec3 transformed"), "begin_vertex no longer declares `transformed`");
  assert.ok(ShaderChunk.project_vertex.includes("vec4 mvPosition"), "project_vertex no longer declares `mvPosition`");
  // The leaves' begin_vertex patch brightens the color color_vertex has just set (treeMarks.ts foundLeaf).
  assert.ok(ShaderChunk.color_vertex.includes("vColor.rgb *= instanceColor.rgb"), "color_vertex no longer puts the instance color in `vColor`");
  const vertex = ShaderLib.physical.vertexShader;
  assert.ok(vertex.indexOf("#include <color_vertex>") < vertex.indexOf("#include <begin_vertex>"), "color_vertex no longer comes before begin_vertex");
  // The leaves take less of a high sun by scaling `directLight` after this line (Trees.tsx LEAF_SUN).
  assert.equal(count(ShaderChunk.lights_fragment_begin, "getDirectionalLightInfo( directionalLight, directLight );"), 1, "lights_fragment_begin no longer reads the sun on that line");
  // The snow's map_fragment (World.tsx snowOverPhoto) samples the map at this uv.
  assert.ok(ShaderChunk.map_fragment.includes("texture2D( map, vMapUv )"), "map_fragment no longer samples `map` at `vMapUv`");
  for (const name of ["vec4 diffuseColor", "vec3 totalEmissiveRadiance"]) {
    assert.ok(ShaderLib.physical.fragmentShader.includes(name), `the physical fragment shader no longer declares \`${name}\``);
  }
});

test("every line the source replaces is listed above", () => {
  const found = new Set();
  for (const file of readdirSync("src/game").filter((f) => /\.tsx?$/.test(f))) {
    for (const m of readFileSync(`src/game/${file}`, "utf8").matchAll(/\.replace\(\s*"(#include <\w+>)"/g)) found.add(m[1]);
  }
  assert.deepEqual([...found].sort(), Object.keys(ANCHORS).sort(), "a patch replaces a line this test does not check");
});
