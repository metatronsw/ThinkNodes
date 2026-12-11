// A vonalak rajzolt útvonala a szerkesztőben (Public/geometry.js: edgeGeometry, wireHeads, pairShift) pontosan egyezzen
// a szerverével (Rendering.swift): oda-vissza kötések eltolása a vonalvastagság szerint, és a vonal vége a nyílhegy
// talpánál. Az elvárt eredmény: Tests/Fixtures/wires.json – a Swift-teszt (wirePathsMatchSharedFixtures) ugyanezt
// ellenőrzi a kirajzolt SVG-n. Futtatás a server/ mappából, Node 22+. A fixture újraírása: --write.
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync, writeFileSync} from "node:fs";

const {anchorBox, anchoredBox, edgeEndpoint, edgeGeometry, placedBox, edgePaint, reverseWidth, wireHeads, wireRoutes, taperedArc} = await import("../../Public/geometry.js");
const {decodeWorksheet} = await import("../../Public/worksheet-json.js");

const box = (id, x, y, extra = {}) => ({id, type: "box", text: id, shape: "rectangle", fill: 2, textCol: 1, fontSz: 16, align: "center",
  pos: {x, y}, w: 140, h: 80, ...extra});
const wire = (id, source, target, extra = {}) => ({id, source, target: {node: target}, type: "straight", appearance: "plain", endArrow: true, ...extra});
const row = [box("a", -300, 0), box("b", 300, 0)], slanted = [box("a", -300, -120), box("b", 280, 160)];
// A `w` (régi egyedi vastagság) esetek a régi munkalapok átváltását is ellenőrzik: ≤3,5 vékony, ≤7,5 közepes, fölötte
// vastag méret (geometry.js lineSize, Model.swift Connection.init(from:)); az új munkalapok `size` mezőt írnak.
const setups = {
  "egy vonal, nyíllal": {nodes: row, edges: [wire("e1", "a", "b")]},
  "egy vonal, nyíl nélkül": {nodes: row, edges: [wire("e1", "a", "b", {endArrow: false})]},
  "vastag vonal, nyíllal": {nodes: slanted, edges: [wire("e1", "a", "b", {w: 24})]},
  "két nyílhegy rövid vonalon": {nodes: [box("a", -150, 0), box("b", 150, 0)], edges: [wire("e1", "a", "b", {w: 32, startArrow: true})]},
  "oda-vissza pár, vékony": {nodes: row, edges: [wire("e1", "a", "b"), wire("e2", "b", "a")]},
  "oda-vissza pár, ferde": {nodes: slanted, edges: [wire("e1", "a", "b"), wire("e2", "b", "a")]},
  "oda-vissza pár, 12-es": {nodes: row, edges: [wire("e1", "a", "b", {w: 12}), wire("e2", "b", "a", {w: 12})]},
  "oda-vissza pár, 2-es és 24-es": {nodes: slanted, edges: [wire("e1", "a", "b"), wire("e2", "b", "a", {w: 24})]},
  "oda-vissza pár, ellipszis és doboz": {nodes: [box("a", -300, 0, {shape: "ellipse", w: 120, h: 120}), box("b", 300, 60)], edges: [wire("e1", "a", "b"), wire("e2", "b", "a")]},
  "S-görbe, vastag": {nodes: slanted, edges: [wire("e1", "a", "b", {type: "sCurve", w: 12})]},
  "kötél, vastag": {nodes: slanted, edges: [wire("e1", "a", "b", {type: "rope", w: 12})]},
  "közepes méret (size 2), pár": {nodes: slanted, edges: [wire("e1", "a", "b", {size: 2}), wire("e2", "b", "a", {size: 3, appearance: "thick"})]},
  // Horgonyos vég (élő .web doboz eleme): a doboz helyett a horgony téglalapja; `anchors`: doboz → választó → arányok.
  "horgony a dobozban": {nodes: slanted, edges: [wire("e1", "a", "b", {target: {node: "b", anchor: "#gomb"}})],
    anchors: {b: {"#gomb": [.1, .1, .25, .3]}}},
  "horgony a forrásvégen, S-görbe": {nodes: slanted, edges: [wire("e1", "a", "b", {srcAnchor: "#cim", type: "sCurve"})],
    anchors: {a: {"#cim": [.6, .5, .3, .4]}}},
  "kigörgetett horgony (a doboz szélére vágva)": {nodes: row, edges: [wire("e1", "a", "b", {target: {node: "b", anchor: "#lent"}})],
    anchors: {b: {"#lent": [.2, 1.5, .3, .2]}}},
  "horgony ismert hely nélkül (a doboz széle)": {nodes: row, edges: [wire("e1", "a", "b", {target: {node: "b", anchor: "#nincs"}})], anchors: {}},
  "horgonyos vonal és visszafelé menő párja": {nodes: slanted, edges: [wire("e1", "a", "b", {target: {node: "b", anchor: "#gomb"}}), wire("e2", "b", "a")],
    anchors: {b: {"#gomb": [.5, .5, .2, .2]}}},
  // Szabad helyre (SHIFT) kötött vég: pontnyi ál-doboz a dobozon belül, a hely arány a doboz méretéhez.
  "szabad hely a célvégen": {nodes: slanted, edges: [wire("e1", "a", "b", {target: {node: "b", at: [.25, .75]}})]},
  "szabad hely mindkét végen, oda-vissza párral": {nodes: row, edges: [wire("e1", "a", "b", {srcAt: [.9, .1], target: {node: "b", at: [.1, .9]}}), wire("e2", "b", "a")]},
  // Nagy weboldal-elemre (CTRL) kötött vég: horgony és benne arányos hely; ismeretlen helyű elemnél a hely nem számít.
  "horgony és hely benne (nagy elem)": {nodes: slanted, edges: [wire("e1", "a", "b", {target: {node: "b", anchor: "#kartya", at: [.75, .25]}})],
    anchors: {b: {"#kartya": [.1, .1, .6, .8]}}},
  // A dobozból kilógó (görgetett, széles) elem: a hely a teljes elemben számít, a vég a dobozon belül marad (2026-12-09).
  "horgony és hely benne, a dobozból kilógó elem": {nodes: slanted, edges: [wire("e1", "a", "b", {target: {node: "b", anchor: "#keret", at: [.4, .3]}})],
    anchors: {b: {"#keret": [-.2, -1.5, 1.4, 6]}}},
  "horgony és hely a forrásvégen, ismeretlen elem (a doboz széle)": {nodes: row, edges: [wire("e1", "a", "b", {srcAnchor: "#nincs", srcAt: [.2, .2]})], anchors: {}},
  // Derékszögű vonal (docs/vonalvezetes-plan.md): az út a tárolt töréspontokból, a végek a dobozok oldalára vetítve.
  "derékszögű, töréspont nélkül, egy sorban (egyenes)": {nodes: [box("a", -300, 0), box("b", 300, 30)], edges: [wire("e1", "a", "b", {type: "ortho"})]},
  "derékszögű, töréspont nélkül, ferdén (Z alak)": {nodes: slanted, edges: [wire("e1", "a", "b", {type: "ortho"})]},
  "derékszögű, töréspont nélkül, egymás alatt": {nodes: [box("a", 0, -200), box("b", 300, 200)], edges: [wire("e1", "a", "b", {type: "ortho", size: 2})]},
  "derékszögű, töréspontokkal (felül kerül)": {nodes: slanted, edges: [wire("e1", "a", "b", {type: "ortho", via: [[-300, -250], [280, -250]]})]},
  "derékszögű, a töréspont átlósan áll (könyök)": {nodes: slanted, edges: [wire("e1", "a", "b", {type: "ortho", via: [[-100, 300], [100, 300]], startArrow: true})]},
  "derékszögű, a könyök nem fordul vissza": {nodes: slanted, edges: [wire("e1", "a", "b", {type: "ortho", via: [[0, -300], [-600, -300], [-600, 400], [280, 400]]})]},
  "derékszögű, a dobozba eső töréspont kimarad": {nodes: slanted, edges: [wire("e1", "a", "b", {type: "ortho", via: [[-280, -100], [0, -120], [0, 160], [260, 170]]})]},
  "derékszögű, ellipszis és rombusz": {nodes: [box("a", -300, 0, {shape: "ellipse", w: 160, h: 120}), box("b", 300, 200, {shape: "diamond", w: 160, h: 120})],
    edges: [wire("e1", "a", "b", {type: "ortho", via: [[-250, -200], [340, -200]]})]},
  "derékszögű, együtt elmozdult végek (a töréspontok is tolódnak)": {nodes: slanted,
    edges: [wire("e1", "a", "b", {type: "ortho", via: [[-400, -350], [180, -350]], viaAt: [-400, -220, 180, 60]})]},
  "derékszögű, csak az egyik vég mozdult (nincs tolás)": {nodes: slanted,
    edges: [wire("e1", "a", "b", {type: "ortho", via: [[-300, -250], [280, -250]], viaAt: [-300, -120, 100, 160]})]},
  // Hidak (docs/vonal-athidalas-plan.md): a tárolt pontoknál a vízszintes szakasz félkörrel lép át; a sarokhoz túl közeli,
  // a függőleges szakaszra eső és az egymáshoz túl közeli pont kimarad.
  "derékszögű, hidak a vízszintes szakaszon": {nodes: slanted,
    edges: [wire("e1", "a", "b", {type: "ortho", via: [[-300, -250], [280, -250]], hops: [[-100, -250], [50, -250], [54, -250], [277, -250], [280, -100]]})]},
  "derékszögű, híd visszafelé haladva, vastag vonalon": {nodes: slanted,
    edges: [wire("e1", "b", "a", {type: "ortho", size: 3, via: [[280, -250], [-300, -250]], hops: [[0, -250]]})]},
  "derékszögű, híd egyenes vonalon": {nodes: row, edges: [wire("e1", "a", "b", {type: "ortho", via: [[0, 0]], hops: [[40, 0]]})]},
  "derékszögű, a híd a töréspontokkal együtt tolódik": {nodes: slanted,
    edges: [wire("e1", "a", "b", {type: "ortho", via: [[-400, -350], [180, -350]], viaAt: [-400, -220, 180, 60], hops: [[-100, -350]]})]},
  "derékszögű, csomópont": {nodes: [box("a", -300, 0), {...box("j", 200, 150, {w: 10, h: 10}), type: "junction", shape: "ellipse", text: ""}],
    edges: [wire("e1", "a", "j", {type: "ortho", via: [[0, 0], [0, 150]]}), wire("e2", "j", "a", {type: "ortho", endArrow: false})]},
  // (A szabad végű vonal a szerveren a többi vonal alatt, előbb rajzolódik: külön esetben áll.)
  "derékszögű, szabad vég": {nodes: [box("a", -300, 0)],
    edges: [{id: "e1", srcPt: {x: 400, y: -200}, target: {node: "a"}, type: "ortho", appearance: "plain", via: [[-300, -200]]}]},
  "derékszögű, szabad hely a dobozon": {nodes: slanted, edges: [wire("e1", "a", "b", {type: "ortho", srcAt: [1, .25], target: {node: "b", at: [.5, 0]}, via: [[280, -140]]})]},
  "derékszögű, konténer és belső doboza (egyenes)": {nodes: [box("a", 0, 0, {w: 600, h: 400, container: true}), box("b", 120, 60, {parent: "a"})],
    edges: [wire("e1", "a", "b", {type: "ortho"})]},
  "konténer és belső doboza (nincs eltolás)": {nodes: [box("a", 0, 0, {w: 600, h: 400, container: true}), box("b", 120, 60, {parent: "a"})],
    edges: [wire("e1", "a", "b"), wire("e2", "b", "a")]},
};

function paths({nodes: stored, edges: storedEdges, anchors = {}}) {
  const {nodes, edges} = decodeWorksheet({nodes: stored, edges: storedEdges});
  const index = new Map(nodes.map(node => [node.id, node])), routes = wireRoutes(edges);
  const inside = (node, outer) => { for (let at = node; at?.parent; at = index.get(at.parent)) if (at.parent === outer.id) return true; return false; };
  return edges.map(edge => {
    const source = index.get(edge.source), target = index.get(edge.target.node);
    const nested = inside(target, source) ? 1 : inside(source, target) ? -1 : 0;
    // Horgonyos vég: ál-doboz a tárolt arányokból (a szerkesztőben: editor.js wireGeometry, anchorRect).
    // Horgony melletti szabad hely: az elem téglalapján belül, csak ha az elem helye ismert.
    const placed = (node, anchor, at) => {
      if (!node) return node;
      if (anchor) {
        const ratios = anchors[node.id]?.[anchor];
        if (!ratios) return node;
        return anchoredBox(node, {x: node.position.x - node.width / 2 + ratios[0] * node.width, y: node.position.y - node.height / 2 + ratios[1] * node.height,
          width: ratios[2] * node.width, height: ratios[3] * node.height}, at);
      }
      return at ? placedBox(node, at) : node;
    };
    const anchored = !!(((edge.sourceAnchor || edge.sourceAt) && source) || ((edge.target.anchor || edge.target.at) && target));
    const ends = {[edge.source]: placed(source, edge.sourceAnchor, edge.sourceAt), [edge.target.node]: placed(target, edge.target.anchor, edge.target.at)};
    const geometry = edgeGeometry(edge, id => ends[id], nested, anchored ? 0 : reverseWidth(edge, routes));
    const paint = edgePaint(edge);
    assert.equal(taperedArc(geometry, paint), null, "ívelt (kúpos) vonal nincs az esetek között");
    const heads = wireHeads(geometry, paint);
    return {id: edge.id, d: geometry.path(heads.source.base, heads.target.base)};
  });
}
// Az útvonal betűi és számai (3 tizedesre), hogy a két oldal számformátuma ne számítson.
const tokens = d => d.match(/[A-Za-z]|-?\d+(?:\.\d+)?(?:e-?\d+)?/g).map(token => /[A-Za-z]/.test(token) ? token : Math.round(Number(token) * 1000) / 1000);

const fixture = "Tests/Fixtures/wires.json";
if (process.argv.includes("--write")) {
  writeFileSync(fixture, JSON.stringify(Object.entries(setups).map(([name, sheet]) => ({name, ...sheet,
    paths: paths(sheet).map(({id, d}) => ({id, path: tokens(d)}))})), null, 1) + "\n");
  console.log("Fixture újraírva: " + fixture);
} else {
  const cases = JSON.parse(readFileSync(fixture, "utf8"));
  assert.equal(cases.length, Object.keys(setups).length, "a fixture és az esetek száma eltér (--write)");
  for (const item of cases) {
    assert.deepStrictEqual(paths(item).map(({id, d}) => ({id, path: tokens(d)})), item.paths, "Eltérés: " + item.name);
  }
  // A horgony a vonal végpontjában is megjelenik, és az ál-doboz a dobozon belül marad.
  assert.deepStrictEqual(edgeEndpoint({source: "a", sourceAnchor: "#x", target: {node: "b", anchor: "#y"}}, "source"), {node: "a", point: undefined, anchor: "#x"});
  assert.equal(edgeEndpoint({source: "a", target: {node: "b", anchor: "#y"}}, "target").anchor, "#y");
  assert.deepStrictEqual(edgeEndpoint({source: "a", sourceAt: [.2, .3], target: {node: "b"}}, "source").at, [.2, .3]);
  const node = {id: "n", type: "preview", shape: "rectangle", position: {x: 100, y: 50}, width: 200, height: 100};
  assert.deepStrictEqual(anchorBox(node, {x: 10, y: 10, width: 40, height: 20}), {id: "n", type: "box", shape: "rectangle", position: {x: 30, y: 20}, width: 40, height: 20});
  const below = anchorBox(node, {x: 50, y: 400, width: 40, height: 20});
  assert.deepStrictEqual([below.position.y, below.height], [100, 1], "a kigörgetett horgony a doboz alsó szélére kerül");
  assert.equal(anchorBox(node, null), node, "hely nélkül a doboz maga");
  // A dobozból kilógó elemen belüli hely a mutató alatt marad (a teljes elemhez mért arány, utána a dobozra szorítva).
  const tall = {x: -100, y: -500, width: 400, height: 2000}, under = [(120 + 100) / 400, (60 + 500) / 2000];
  const at = anchoredBox(node, tall, under).position;
  assert.ok(Math.abs(at.x - 120) < 1e-9 && Math.abs(at.y - 60) < 1e-9, "a vég a mutató alatt");
  assert.deepStrictEqual(anchoredBox(node, tall, [.95, .1]).position, {x: 200, y: 0}, "a dobozon kívüli hely a doboz szélére szorul");
  assert.deepStrictEqual(anchoredBox(node, tall), anchorBox(node, tall), "hely nélkül a vágott elem");
  passed("Passed wire path parity (" + cases.length + " cases).");
}
