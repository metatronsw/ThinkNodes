// A konténer szövegének körbefuttatása (a szöveg kikerüli a benne lévő dobozokat) a szerkesztőben (Public/geometry.js
// labelLayout, textSlot) pontosan egyezzen a szerverével (Rendering.swift ideaDrawing, textSlot). Az elvárt eredmény:
// Tests/Fixtures/text-flow.json – a Swift-teszt (textFlowMatchesSharedFixtures) ugyanezt ellenőrzi a kirajzolt SVG-n.
// Futtatás a server/ mappából, Node 22+. A fixture újraírása (ha a tördelés szándékosan változott): --write.
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync, writeFileSync} from "node:fs";

// A konténer szövegének blokkjai a tesztkészletből (a szerver canvasMarkdown-ja írja: RenderingTests.swift
// textFlowMatchesSharedFixtures, THINKNODES_WRITE_FIXTURES=1); a böngészőben nincs markdown-elemző.
const {labelLayout, editLabelLayout} = await import("../../Public/geometry.js");
const {decodeWorksheet} = await import("../../Public/worksheet-json.js");

const lorem = "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat.";
const text = "# Címsor a konténerben\n\n" + lorem + "\n\n" + lorem + "\n\n- első felsorolási elem\n- második, valamivel hosszabb felsorolási elem, amely átfordul\n\nZáró bekezdés rövid szöveggel.";
const box = (id, x, y, w, h, extra = {}) => ({id, type: "box", text: "", shape: "rectangle", fill: 2, textCol: 1, fontSz: 16,
  align: "center", pos: {x, y}, w, h, ...extra});
const container = extra => box("kontener", 40, -20, 760, 620, {text, container: true, align: "left", vAlign: "top", ...extra});
const child = (id, x, y, w, h) => box(id, x, y, w, h, {parent: "kontener"});
// Minden eset: a konténer beállításai és a benne lévő dobozok (vászon-koordinátákkal, a fájl kulcsaival).
const setups = {
  "nincs doboz, felül": [container({})],
  "egy doboz jobbra fent": [container({}), child("a", 280, -200, 200, 140)],
  "egy doboz balra középen": [container({}), child("a", -220, 0, 180, 160)],
  "két doboz, sorkizárt": [container({justified: true}), child("a", 260, -180, 220, 120), child("b", -200, 120, 200, 140)],
  "doboz a közepén (két oldalt kevés hely)": [container({}), child("a", 40, -60, 420, 120)],
  "középre igazítva": [container({align: "center", vAlign: "middle"}), child("a", 280, -220, 180, 120)],
  "jobbra és alulra igazítva, sorkizárt": [container({align: "right", vAlign: "bottom", justified: true}), child("a", 40, -200, 240, 140)],
  "keskeny konténer": [box("kontener", 0, 0, 360, 900, {text, container: true, align: "left", vAlign: "top"}), box("a", 60, -280, 180, 140, {parent: "kontener"})],
  "körbefuttatás kikapcsolva": [container({textFlow: false, vAlign: "middle"}), child("a", 280, -200, 200, 140)],
  // A szavak közti több szóköz megmarad (wrapRuns), a tördelés helyén és a sor elején nem.
  "több szóköz a szavak között": [box("kontener", 0, 0, 300, 240, {text: "Két  szóköz,   három szóköz és    négy, majd egy hosszabb    sor, amely    átfordul a következőbe.", container: true, align: "center", vAlign: "top"})],
  // Keret nélkül (se keret, se háttér): a szöveg oldalanként 1 egységnyi margóval tölti ki a dobozt (labelArea).
  "félkapszula balra zárt": [box("kontener", 0, 0, 300, 160, {text: lorem, shape: "capsuleRight", align: "left"})],
  "félkapszula jobbra zárt": [box("kontener", 0, 0, 300, 160, {text: lorem, shape: "capsuleLeft", align: "right"})],
  "félkapszula középre": [box("kontener", 0, 0, 300, 160, {text: lorem, shape: "capsuleLeft"})],
  "keret nélkül, kis margó": [box("kontener", 0, 0, 240, 120, {text: lorem, container: true, align: "left", vAlign: "top", backgroundMode: "free"})],
  // Keret nélkül, a dobozhoz illesztve: a betűk látható része tölti ki a dobozt (inkSpan), nem a sormagasság.
  "keret nélkül illesztett A": [box("kontener", 0, 0, 544, 544, {text: "A", fitText: true, backgroundMode: "free"})],
  "keret nélkül illesztett két sor felül": [box("kontener", 0, 0, 400, 300, {text: "Ágy\n\npárna", fitText: true, backgroundMode: "free", vAlign: "top"})],
  // A kerek betű kissé az alapvonal alá és a nagybetű-magasság fölé nyúlik (inkExtent roundOver).
  "keret nélkül illesztett Ő és O": [box("kontener", 0, 0, 300, 300, {text: "ŐO", fitText: true, backgroundMode: "free"})],
  "szöveg nem fér ki": [box("kontener", 0, 0, 520, 300, {text, container: true, align: "left", vAlign: "top"}), box("a", 120, -60, 200, 120, {parent: "kontener"})],
};

function lines(nodes, blocks) {
  const [owner, ...inner] = decodeWorksheet({nodes}).nodes;
  const obstacles = owner.textFlow === false ? [] : inner.map(node => ({x: node.position.x - owner.position.x,
    y: node.position.y - owner.position.y, width: node.width, height: node.height}));
  const round = value => Math.round(value * 1000) / 1000;
  return labelLayout(owner, blocks ?? [], obstacles).lines.map(line => ({text: line.text, x: round(line.x), y: round(line.y), anchor: line.anchor}));
}

const fixture = "Tests/Fixtures/text-flow.json";
if (process.argv.includes("--write")) {
  // A blokkok a meglévő tesztkészletből maradnak (új esetnél előbb a Swift-teszt írja: THINKNODES_WRITE_FIXTURES=1).
  const known = new Map(JSON.parse(readFileSync(fixture, "utf8")).map(item => [item.name, item.blocks]));
  writeFileSync(fixture, JSON.stringify(Object.entries(setups).map(([name, nodes]) => ({name, nodes, blocks: known.get(name) ?? [],
    lines: lines(nodes, known.get(name))})), null, 1) + "\n");
  console.log("Fixture újraírva: " + fixture);
} else {
  const cases = JSON.parse(readFileSync(fixture, "utf8"));
  assert.equal(cases.length, Object.keys(setups).length, "a fixture és az esetek száma eltér (--write)");
  for (const {name, nodes, blocks, lines: expected} of cases) assert.deepStrictEqual(lines(nodes, blocks), expected, "Eltérés: " + name);
  // Szerkesztés Keret nélküli illesztett dobozon (editLabelLayout): a betűk kiférnek, a szerkesztő nem görgethető (`fixed`),
  // a sor teteje a doboz fölött kezdődhet; üres szövegnél a méret a sormagasság szerint (a kurzor sora a dobozban marad).
  const [free] = decodeWorksheet({nodes: [box("szabad", 0, 0, 400, 400, {text: "A", fitText: true, backgroundMode: "free"})]}).nodes;
  const letter = editLabelLayout(free, "A");
  assert.equal(letter.fixed, true, "illesztett nagy betű: a szerkesztő nem görgethető");
  assert.ok(letter.top < 0 && letter.size * 0.71 <= letter.labelHeight, "illesztett nagy betű: a betű kifér, a sor feljebb kezdődik");
  const empty = editLabelLayout(free, "");
  assert.equal(empty.fixed, false, "üres szöveg: nincs látható betű");
  assert.ok(empty.size * 1.25 <= empty.labelHeight && empty.size > empty.labelHeight / 1.25 - 1, "üres szöveg: a sor magassága a dobozé (" + empty.size + ")");
  // A szöveg végi sortörés (üres sor) nem emeli a szöveget, és az illesztett betűt sem kisebbíti (a megjelenítés sem számolja).
  const [plain] = decodeWorksheet({nodes: [box("sima", 0, 0, 260, 160, {text: "Hello"})]}).nodes;
  assert.equal(editLabelLayout(plain, "Hello\n\n").top, editLabelLayout(plain, "Hello").top, "záró sortörés: a szöveg helye nem változik");
  const [fitted] = decodeWorksheet({nodes: [box("illesztett", 0, 0, 300, 200, {text: "Hello", fitText: true})]}).nodes;
  assert.equal(editLabelLayout(fitted, "Hello\n").size, editLabelLayout(fitted, "Hello").size, "záró sortörés: az illesztett betű mérete nem változik");
  assert.equal(editLabelLayout(fitted, "Hello\n").rows.length, 2, "záró sortörés: az üres sor megvan (kurzor)");
  const [framed] = decodeWorksheet({nodes: [box("keretes", 0, 0, 400, 400, {text: "A", fitText: true})]}).nodes;
  assert.equal(editLabelLayout(framed, "A").fixed, false, "kerettel: a sormagasság illeszt, a szerkesztő a régi");
  passed("Passed text flow parity (" + cases.length + " cases).");
}
