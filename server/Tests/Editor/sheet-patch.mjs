// Lapok különbsége és alkalmazása (Public/sheet-patch.js) – a közös esetek (Tests/Fixtures/sheet-patch.json) a Swift-párral
// (Sources/ThinkRender/WorksheetPatch.swift, worksheetPatchMatchesSharedFixtures) egyezően.
// Futtatás a server/ mappából: node Tests/Editor/sheet-patch.mjs
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync} from "node:fs";
import {applyPatch, decodePatch, diffSheet, emptyPatch, encodePatch, sameContent, touchedEdges, touchedNodes} from "../../Public/sheet-patch.js";
import {decodeWorksheet, encodeWorksheet} from "../../Public/worksheet-json.js";

const cases = JSON.parse(readFileSync("Tests/Fixtures/sheet-patch.json", "utf8"));
assert.ok(cases.length >= 16);
const clone = value => JSON.parse(JSON.stringify(value));
for (const item of cases) {
  const before = decodeWorksheet(clone(item.before)), after = decodeWorksheet(clone(item.after));
  const untouched = JSON.stringify(before);
  const patch = diffSheet(before, after);
  // A vezetéken a rövid mezőnevek mennek: a várt különbség ebben az alakban áll.
  assert.ok(sameContent(encodePatch(patch), item.patch), item.name + ": a különbség eltér: " + JSON.stringify(encodePatch(patch)));
  assert.ok(sameContent(decodePatch(encodePatch(patch)), patch), item.name + ": a mezőnevek oda-vissza");
  const result = applyPatch(before, decodePatch(clone(item.patch)));
  assert.ok(sameContent(result, after), item.name + ": az alkalmazott lap eltér");
  assert.deepEqual(result.nodes.map(node => node.id), after.nodes.map(node => node.id), item.name + ": dobozok sorrendje");
  assert.deepEqual(result.edges.map(edge => edge.id), after.edges.map(edge => edge.id), item.name + ": vonalak sorrendje");
  // A lapfájl alakja (összevont példányokkal) is egyezik, és a bemenet nem változott.
  assert.ok(sameContent(encodeWorksheet(result), encodeWorksheet(after)), item.name + ": a mentett alak eltér");
  assert.equal(JSON.stringify(before), untouched, item.name + ": a bemenet megváltozott");
  assert.equal(emptyPatch(patch), item.name === "nincs változás", item.name + ": üres-e");
  // Visszafelé is: az `after`-ból a `before` előáll.
  assert.ok(sameContent(applyPatch(after, diffSheet(after, before)), before), item.name + ": visszafelé");
}

// A nem érintett objektumok közösek a bemenettel (nincs fölösleges másolás nagy lapon).
{
  const sheet = decodeWorksheet(clone(cases[1].before)), next = applyPatch(sheet, decodePatch(clone(cases[1].patch)));
  assert.equal(next.nodes[0], sheet.nodes[0]);
  assert.notEqual(next.nodes[1], sheet.nodes[1]);
  assert.equal(next.revision, sheet.revision);
}
// A kulcsok sorrendje és a nem definiált mező nem számít változásnak.
{
  const a = {title: "Lap", nodes: [{id: "n", position: {x: 1, y: 2}, text: "x", bold: undefined}], edges: []};
  const b = {nodes: [{text: "x", position: {y: 2, x: 1}, id: "n"}], edges: [], title: "Lap"};
  assert.ok(emptyPatch(diffSheet(a, b)));
  assert.ok(!sameContent({a: null}, {}) && sameContent({a: undefined}, {}) && !sameContent([1, 2], [2, 1]) && !sameContent({a: 1}, {a: 1, b: 2}));
}
// Érintett objektumok, a szerver kezelte mezők, és a közben más által hozzáadott elem helye sorrendváltásnál.
{
  const patch = {nodes: [{id: "a"}], removedNodes: ["b"], edges: [{id: "e"}], removedEdges: ["f"]};
  assert.deepEqual([...touchedNodes(patch)].sort(), ["a", "b"]);
  assert.deepEqual([...touchedEdges(patch)].sort(), ["e", "f"]);
  const sheet = {title: "Lap", revision: 3, creator: "admin", schemaVersion: 3, nodes: [{id: "a"}, {id: "b"}, {id: "x"}], edges: []};
  const next = applyPatch(sheet, {sheet: {title: "Más"}, nodeOrder: ["b", "a"], removedNodes: ["nincs"], nodes: [{id: "a", text: "új"}, {id: "n"}]});
  assert.deepEqual(next.nodes.map(node => node.id), ["b", "a", "x", "n"]);
  assert.equal(next.nodes[1].text, "új");
  assert.deepEqual([next.title, next.revision, next.creator, next.schemaVersion], ["Más", 3, "admin", 3]);
  // A lap mezőinek elhagyása: ami a módosítás `sheet` részében nincs, az megszűnik (a szerver kezelte mezők maradnak).
  assert.equal(applyPatch({title: "Lap", background: "#fff", revision: 1, nodes: [], edges: []}, {sheet: {title: "Lap"}}).background, undefined);
  assert.equal(diffSheet({title: "a", revision: 1, nodes: [], edges: []}, {title: "a", revision: 9, creator: "x", nodes: [], edges: []}).sheet, undefined);
}
passed("sheet-patch.mjs: ok (" + cases.length + " eset)");
