// A markdown forrásnézete a vásznon: a szerkesztő (Public/geometry.js
// sourceLabelLayout, editLabelLayout `source` módja, Public/highlight markdown nyelve) pontosan egyezzen a szerverével
// (Rendering.swift sourceLabelLines). Az elvárt eredmény: Tests/Fixtures/source-layout.json – a Swift-teszt
// (sourceLayoutMatchesSharedFixtures) ugyanezt ellenőrzi. Futtatás a server/ mappából, Node 22+. Újraírás: --write.
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync, writeFileSync} from "node:fs";

const {sourceLabelLayout} = await import("../../Public/geometry.js?v=39");
const {highlightTokens} = await import("../../Public/highlight/index.js?v=3");
const {decodeWorksheet} = await import("../../Public/worksheet-json.js");

const note = "# Címsor **félkövér** szóval\n\nEgy hosszabb bekezdés, amely több sorba tördelődik, *dőlt* és `kód` részekkel, [linkkel](https://example.com/a).\n\n- első elem\n  - beágyazott elem\n1. számozott\n> idézet ~~törölt~~\n\n```swift\nlet a = 1 // megjegyzés\n```";
const box = (id, x, y, w, h, extra = {}) => ({id, type: "box", text: "", shape: "rectangle", fill: 2, textCol: 1, fontSz: 14,
  align: "center", pos: {x, y}, w, h, ...extra});
const main = extra => box("doboz", 0, 0, 420, 360, {text: note, ...extra});
const setups = {
  "alap, középre": [main({})],
  "felülre igazítva": [main({vAlign: "top"})],
  "alulra igazítva": [main({vAlign: "bottom"})],
  "lekerekített alak": [main({shape: "rounded"})],
  "szöveg a dobozhoz": [main({fitText: true})],
  "keret nélkül (12 egység margó)": [main({backgroundMode: "free"})],
  "jobbra kerek félkapszula": [main({shape: "capsuleRight"})],
  "balra kerek félkapszula": [main({shape: "capsuleLeft"})],
  "nem fér ki": [box("doboz", 0, 0, 260, 120, {text: note})],
  "hosszú szó betűnként": [box("doboz", 0, 0, 200, 200, {text: "Nagyonhosszúszóamelynemférelegysorban és utána rövid"})],
  "üres sorok és szóközök": [box("doboz", 0, 0, 300, 240, {text: "\n\n  két szóközzel\n\n\nvége  "})],
  "körbefuttatás": [box("doboz", 0, 0, 520, 420, {text: note, container: true, vAlign: "top"}),
    box("a", 140, -80, 160, 120, {parent: "doboz"})],
  "körbefuttatás középre": [box("doboz", 0, 0, 520, 420, {text: note, container: true}), box("a", -150, 40, 140, 100, {parent: "doboz"})],
  "ékezetek és emoji": [box("doboz", 0, 0, 280, 160, {text: "Árvíztűrő **tükörfúrógép** 😀 és `kód` – vége"})],
  "üres szöveg": [box("doboz", 0, 0, 200, 100, {text: ""})],
  "előnézetes link": [box("doboz", 0, 0, 200, 100, {text: "x", link: {kind: "url", target: "https://example.com"}})],
};

function lines(nodes) {
  const [owner, ...inner] = decodeWorksheet({nodes}).nodes;
  const obstacles = inner.map(node => ({x: node.position.x - owner.position.x, y: node.position.y - owner.position.y, width: node.width, height: node.height}));
  const layout = sourceLabelLayout(owner, owner.text, obstacles, highlightTokens(owner.text, "md") ?? []);
  if (!layout) return null;
  const round = value => Math.round(value * 1000) / 1000;
  return {overflow: layout.overflow, lines: layout.lines.map(line => ({x: round(line.x), y: round(line.y), size: line.size,
    runs: line.runs.map(run => (run.kind ?? "") + ":" + run.text)}))};
}

const fixture = "Tests/Fixtures/source-layout.json";
if (process.argv.includes("--write")) {
  writeFileSync(fixture, JSON.stringify(Object.entries(setups).map(([name, nodes]) => ({name, nodes, layout: lines(nodes)})), null, 1) + "\n");
  console.log("Fixture újraírva: " + fixture);
} else {
  const cases = JSON.parse(readFileSync(fixture, "utf8"));
  assert.equal(cases.length, Object.keys(setups).length, "a fixture és az esetek száma eltér (--write)");
  for (const {name, nodes, layout} of cases) assert.deepStrictEqual(lines(nodes), layout, "Eltérés: " + name);
  passed("Passed source layout parity (" + cases.length + " cases).");
}
