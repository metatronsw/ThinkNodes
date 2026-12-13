// Lapok különbsége és alkalmazása (Public/sheet-patch.js) – a közös esetek (Tests/Fixtures/sheet-patch.json) a Swift-párral
// (Sources/ThinkRender/WorksheetPatch.swift, worksheetPatchMatchesSharedFixtures) egyezően.
// Futtatás a server/ mappából: node Tests/Editor/sheet-patch.mjs
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync} from "node:fs";
import {applyPatch, decodePatch, diffSheet, emptyPatch, encodePatch, sameContent, touchedEdges, touchedNodes} from "../../Public/sheet-patch.js";
import {decodeWorksheet, encodeWorksheet} from "../../Public/worksheet-json.js";
import {rebaseScoped, rebaseWorksheet, scopedChange} from "../../Public/collaboration.js";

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
// Szűkített összefésülés (collaboration.js scopedChange / rebaseScoped): ahol alkalmazható, ugyanazt adja, mint a teljes
// lap összefésülése (rebaseWorksheet); ahol nem (új / törölt objektum, sorrend, szülő, vonalvég, lapmező), nullát ad.
{
  let seed = 7;
  const random = () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x7fffffff; };
  const pick = list => list[Math.floor(random() * list.length)];
  const sorted = value => JSON.stringify(value, (key, item) => item && typeof item === "object" && !Array.isArray(item)
    ? Object.fromEntries(Object.keys(item).sort().map(name => [name, item[name]])) : item);
  const base = {title: "Lap", revision: 10, creator: "admin", schemaVersion: 3, gridSpacing: 20, nodes: [], edges: []};
  for (let i = 0; i < 40; i++) {
    base.nodes.push({id: "n" + i, type: i % 9 === 0 ? "box" : "text", text: "Doboz " + i, position: {x: i * 30, y: i * 12},
      size: {width: 120, height: 60}, color: i % 5, ...(i % 9 === 3 ? {parent: "n" + (i - 3)} : {})});
  }
  for (let i = 0; i < 15; i++) base.edges.push({id: "e" + i, source: "n" + (i * 2 + 1), target: {node: "n" + (i * 2 + 2)}, type: "straight", label: "v" + i});
  const edit = (node, kind) => {
    if (kind === 0) node.position = {x: node.position.x + 15, y: node.position.y - 5};
    else if (kind === 1) node.text = node.text + " *";
    else if (kind === 2) node.color = (node.color + 1) % 6;
    else node.size = {width: node.size.width + 10, height: node.size.height};
  };
  let scoped = 0;
  for (let round = 0; round < 300; round++) {
    // A szerver változata: 1–3 meglévő doboz és esetleg egy vonal mezői.
    const remote = clone(base);
    remote.revision = 11;
    const nodes = new Set(), edges = new Set();
    for (let k = 1 + Math.floor(random() * 3); k > 0; k--) { const node = pick(remote.nodes); edit(node, Math.floor(random() * 4)); nodes.add(node.id); }
    if (random() < 0.4) { const edge = pick(remote.edges); edge.label = edge.label + "!"; edges.add(edge.id); }
    // A helyi, még nem mentett változat: mezőmódosítások (akár ugyanazon a dobozon), egy új doboz, egy törölt levél.
    const local = clone(base);
    for (let k = Math.floor(random() * 4); k > 0; k--) edit(pick(local.nodes), Math.floor(random() * 4));
    if (random() < 0.3) pick(local.edges).label = "helyi";
    if (random() < 0.3) local.nodes.push({id: "uj" + round, type: "text", text: "Új", position: {x: 5, y: 5}, size: {width: 50, height: 30}, color: 1});
    if (random() < 0.3) local.nodes = local.nodes.filter(node => node.id !== "n39");   // se szülő, se vonal nem hivatkozik rá
    if (random() < 0.2) local.title = "Helyben átnevezve";
    // Az átvétel a szerkesztőben: a `remote` a `base`-re alkalmazott különbség (a nem érintett objektumok közösek).
    const patched = applyPatch(base, diffSheet(base, remote));
    patched.revision = remote.revision;
    const scope = scopedChange(base, patched, nodes, edges);
    assert.ok(scope, "mezőmódosításnál a szűkítés alkalmazható (" + round + ")");
    if (!scope) continue;
    scoped++;
    assert.equal(sorted(rebaseScoped(local, patched, scope)), sorted(rebaseWorksheet(base, local, patched)), "a szűkített és a teljes összefésülés egyezik (" + round + ")");
  }
  assert.equal(scoped, 300);
  // Ahol a lap szerkezete változik, a teljes összefésülés kell.
  const variant = change => { const next = clone(base); next.revision = 11; change(next); const patched = applyPatch(base, diffSheet(base, next)); patched.revision = 11; return patched; };
  const all = new Set(base.nodes.map(node => node.id).concat(["uj"])), lines = new Set(base.edges.map(edge => edge.id));
  assert.equal(scopedChange(base, variant(next => next.nodes.push({id: "uj", type: "text", text: "", position: {x: 0, y: 0}})), all, lines), null, "új doboz");
  assert.equal(scopedChange(base, variant(next => { next.nodes = next.nodes.filter(node => node.id !== "n39"); }), all, lines), null, "törölt doboz");
  assert.equal(scopedChange(base, variant(next => next.nodes.reverse()), all, lines), null, "sorrend");
  assert.equal(scopedChange(base, variant(next => { next.nodes[5].parent = "n0"; }), all, lines), null, "szülő");
  assert.equal(scopedChange(base, variant(next => { next.edges[0].target = {node: "n30"}; }), all, lines), null, "vonalvég");
  assert.equal(scopedChange(base, variant(next => { next.title = "Más"; }), all, lines), null, "lapmező");
  assert.equal(scopedChange(base, variant(next => { next.nodes[5].text = "x"; }), new Set(["n1"]), lines), null, "a megadottakon kívüli változás");
  assert.deepEqual(scopedChange(base, variant(() => {}), all, lines), [], "változás nélkül üres");
}
passed("sheet-patch.mjs: ok (" + cases.length + " eset)");
