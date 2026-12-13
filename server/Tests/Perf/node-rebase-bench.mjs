// A fogadó oldal összefésülésének költsége böngésző nélkül: egy megérkező különbség (egy doboz elmozdul) átvétele a
// teljes úton (rebaseWorksheet a visszavonás alapjára és a helyi lapra, lapmásolatok) és a szűkített úton
// (collaboration.js scopedChange + objektumonkénti összefésülés). A szerkesztő (editor.js adoptLatest) lépéseit követi,
// Vue nélkül: a valódi szerkesztőben a teljes út a reaktív lapon ennél drágább.
// Használat: node Tests/Perf/node-rebase-bench.mjs [LAPFÁJL=../projects/test/perf/doboz-1000.thnode] [ISMÉTLÉS=200]
import {readFileSync} from "node:fs";
import {applyPatch, carryPrints, diffSheet} from "../../Public/sheet-patch.js";
import {decodeWorksheet} from "../../Public/worksheet-json.js";
import {rebaseEntity, rebaseWorksheet, scopedChange} from "../../Public/collaboration.js";
import {mergeWorksheet, patchEntity} from "../../Public/editor-history.js";

const [file = "../projects/test/perf/doboz-1000.thnode", rounds = "200"] = process.argv.slice(2);
const copy = value => JSON.parse(JSON.stringify(value));
const sheet = decodeWorksheet(JSON.parse(readFileSync(file, "utf8")));
const patchFor = (base, index, step) => {
  const next = {...base, nodes: base.nodes.slice()};
  const node = next.nodes[index];
  next.nodes[index] = {...node, position: {x: node.position.x + step, y: node.position.y + 1}};
  return diffSheet(base, next);
};
function full(state, patch) {
  const latest = applyPatch(state.baseline, patch);
  latest.revision = state.baseline.revision + 1;
  state.history = rebaseWorksheet(state.baseline, state.history, latest);
  mergeWorksheet(state.board, rebaseWorksheet(state.baseline, copy(state.board), latest));
  const baseline = copy(latest);
  carryPrints(latest, baseline);
  state.baseline = baseline;
}
function scoped(state, patch) {
  const latest = applyPatch(state.baseline, patch);
  latest.revision = state.baseline.revision + 1;
  const scope = scopedChange(state.baseline, latest, new Set(patch.nodes.map(node => node.id)), new Set());
  if (!scope) throw new Error("nem szűkíthető");
  const nodes = state.history.nodes.slice();
  for (const {list, before, after} of scope) {
    const index = state.board[list].findIndex(item => item.id === before.id);
    if (index >= 0) patchEntity(state.board[list][index], rebaseEntity(list, before, state.board[list][index], copy(after)));
    const past = nodes.findIndex(item => item.id === before.id);
    if (past >= 0) nodes[past] = rebaseEntity(list, before, nodes[past], copy(after));
  }
  state.history = {...state.history, revision: latest.revision, nodes};
  state.board.revision = latest.revision;
  state.baseline = latest;
}
const results = {};
for (const [name, adopt] of [["teljes", full], ["szűkített", scoped]]) {
  const state = {baseline: copy(sheet), board: copy(sheet), history: copy(sheet)};
  const times = [];
  for (let i = 0; i < Number(rounds) + 20; i++) {
    const patch = patchFor(state.baseline, (i * 37) % state.baseline.nodes.length, 3);
    const start = performance.now();
    adopt(state, patch);
    if (i >= 20) times.push(performance.now() - start);
  }
  times.sort((a, b) => a - b);
  results[name] = {state, avg: times.reduce((a, b) => a + b, 0) / times.length, p95: times[Math.floor(times.length * 0.95)], max: times.at(-1)};
  console.log(`${name}: átlag ${results[name].avg.toFixed(2)} ms | 95% ${results[name].p95.toFixed(2)} ms | max ${results[name].max.toFixed(2)} ms (${sheet.nodes.length} doboz, ${times.length} különbség)`);
}
const same = JSON.stringify(results.teljes.state.board) === JSON.stringify(results["szűkített"].state.board)
  && JSON.stringify(results.teljes.state.baseline) === JSON.stringify(results["szűkített"].state.baseline);
console.log(same ? "A két út eredménye egyezik." : "ELTÉRÉS a két út eredménye között.");
process.exit(same ? 0 : 1);
