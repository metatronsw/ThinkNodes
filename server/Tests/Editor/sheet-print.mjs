// Szinkronellenőrzés: a lap tartalmának ujjlenyomata (Public/sheet-patch.js canonical / sheetPrint) – a közös esetek
// (Tests/Fixtures/sheet-print.json, előállítja: Tests/Fixtures/sheet-print.mjs) a Swift-párral
// (Sources/ThinkRender/SheetFingerprint.swift, SheetFingerprintTests) egyezően.
// Futtatás a server/ mappából: node Tests/Editor/sheet-print.mjs
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync} from "node:fs";
import {applyPatch, canonical, carryPrints, diffSheet, forgetPrint, printDifference, printHash, sheetPrint, warmPrints} from "../../Public/sheet-patch.js";
import {decodeWorksheet} from "../../Public/worksheet-json.js";

const fixture = JSON.parse(readFileSync("Tests/Fixtures/sheet-print.json", "utf8"));
const cases = JSON.parse(readFileSync("Tests/Fixtures/sheet-patch.json", "utf8"));

for (const item of fixture.canonical) assert.equal(canonical(JSON.parse(item.json)), item.canonical, item.name);
for (const item of fixture.hashes) assert.equal(printHash(item.text), item.hash, JSON.stringify(item.text));
// A kulcsok sorrendje és a nem definiált mező nem számít.
assert.equal(canonical({b: 1, a: undefined, c: 2}), canonical({c: 2, b: 1}));

const expected = new Map(fixture.sheets.map(sheet => [sheet.name, sheet]));
assert.equal(expected.size, cases.length * 2);
for (const item of cases) {
  const before = decodeWorksheet(structuredClone(item.before)), after = decodeWorksheet(structuredClone(item.after));
  for (const [side, sheet] of [["before", before], ["after", after]]) {
    const print = sheetPrint(sheet), want = expected.get(item.name + " / " + side);
    assert.equal(print.code, want.code, item.name + " / " + side);
    assert.deepEqual(Object.fromEntries(print.nodes), want.nodes, item.name + " / " + side + ": dobozok");
    assert.deepEqual(Object.fromEntries(print.edges), want.edges, item.name + " / " + side + ": vonalak");
  }
  // A különbség alkalmazása után a lap kódja az `after` kódja; a változatlan objektumok kódja megmarad (közös objektum).
  const applied = applyPatch(before, diffSheet(before, after));
  assert.equal(sheetPrint(applied).code, sheetPrint(after).code, item.name + ": alkalmazás után");
  // Az eltérés helye: pontosan a megváltozott, új és törölt objektumok.
  const patch = diffSheet(before, after), difference = printDifference(sheetPrint(before), sheetPrint(after));
  const ids = (changed, removed) => [...new Set([...(changed ?? []).map(item => item.id), ...(removed ?? [])])].sort();
  assert.deepEqual([...difference.nodes].sort(), ids(patch.nodes, patch.removedNodes), item.name + ": eltérő dobozok");
  assert.deepEqual([...difference.edges].sort(), ids(patch.edges, patch.removedEdges), item.name + ": eltérő vonalak");
  assert.equal(difference.sheet, !!patch.sheet, item.name + ": a lap mezői");
  // A sorszám és a szerver által kezelt mezők nem számítanak.
  assert.equal(sheetPrint({...after, revision: 999, creator: "más"}).code, sheetPrint(after).code);
}

// Mély másolat: a kódok átvihetők a másolatra, és a másolat kódja ugyanaz.
{
  const sheet = decodeWorksheet(structuredClone(cases[0].before)), code = sheetPrint(sheet).code;
  const clone = structuredClone(sheet);
  assert.equal(warmPrints(clone, 0), sheet.nodes.length + (sheet.edges?.length ?? 0) < 16, "másolaton még nincs kész kód (nagy lapnál a keret lejár)");
  carryPrints(sheet, clone);
  assert.equal(warmPrints(clone, 0), true, "az átvitt kódokkal minden kész");
  assert.equal(sheetPrint(clone).code, code);
  // A helyben módosított objektum kódja csak eldobás után frissül (ezért kötelező a forgetPrint).
  clone.nodes[0].position = {x: clone.nodes[0].position.x + 16, y: clone.nodes[0].position.y};
  assert.equal(sheetPrint(clone).code, code, "a megjegyzett kód marad");
  forgetPrint(clone.nodes[0]);
  assert.notEqual(sheetPrint(clone).code, code, "eldobás után az új tartalom számít");
  // A rajzolási sorrend is a kód része.
  const swapped = {...sheet, nodes: [...sheet.nodes].reverse()};
  if (sheet.nodes.length > 1) {
    assert.notEqual(sheetPrint(swapped).code, code);
    assert.equal(printDifference(sheetPrint(sheet), sheetPrint(swapped)).order, true);
  }
}
passed("sheet-print.mjs: ok (" + fixture.canonical.length + " kanonikus eset, " + fixture.sheets.length + " lap)");
