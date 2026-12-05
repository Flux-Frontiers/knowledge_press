// Dumps flattenSprays leaves for one grove, to check the Metal viewer's composition.
// Run export.mjs first (it compiles the game modules this reads), then from web/:
//   node scripts/forest3d/spray_ref.mjs . GROVE N REACH OUT.json [EXPORT_DIR]
// with the N and reach of the export. The forest viewer's --check reads OUT.json. Give
// EXPORT_DIR for an export made with --real-leaves, so the sprays use its leaf size.
// It assumes the default 8 spray variants and the summer season.
import { createRequire } from "node:module";
import { join } from "node:path";
import { readFileSync, writeFileSync } from "node:fs";
const [web, grove, N, reach, out, exportDir] = process.argv.slice(2);
const require = createRequire(join(web, "package.json"));
process.noDeprecation = true;
const game = (m) => require(join(web, "node_modules/.forest-export", `${m}.js`));
const { getForest } = game("forest");
const { SPECIES } = game("species");
const { SEASONS } = game("seasons");
const { leafHash } = game("leafLod");
const { growSpray, flattenSprays } = game("twigSpray");
const forest = getForest();
const c = forest.chunks[+grove];
const name = SPECIES[c.species].name;
const sprays = exportDir ? JSON.parse(readFileSync(join(exportDir, "manifest.json"), "utf8")).sprays : null;
const leafSize = sprays?.realLeaves ? sprays.species[name].leafSize : undefined;
const protos = Array.from({ length: 8 }, (_, v) => growSpray(name, v, +N, leafSize));
const pal = SEASONS.summer;
const keep = (i) => !(pal.density < 0.999 && leafHash(i) >= pal.density);
const f = flattenSprays(forest.leaves, c.leafStart, c.leafCount, protos, keep, +reach);
const m = f.pos.length / 3 / +N;
const pick = [];
for (const slot of [0, 1, 7, 100, m - 1]) for (const r of [0, 1, 63, +N - 1]) {
  const o = r * m + slot;
  pick.push({ slot, r, pos: [...f.pos.slice(o * 3, o * 3 + 3)], quat: [...f.quat.slice(o * 4, o * 4 + 4)], scale: [...f.scale.slice(o * 3, o * 3 + 3)] });
}
writeFileSync(out, JSON.stringify({ grove: +grove, species: name, m, pick }, null, 1));
console.log(name, "sprays", m);
