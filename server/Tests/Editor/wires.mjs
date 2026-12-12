// A vonalak rajzolt útvonala a szerkesztőben (Public/geometry.js: edgeGeometry, wireHeads, pairShift) pontosan egyezzen
// a szerverével (Rendering.swift): oda-vissza kötések eltolása a vonalvastagság szerint, és a vonal vége a nyílhegy
// talpánál. Az elvárt eredmény: Tests/Fixtures/wires.json – a Swift-teszt (wirePathsMatchSharedFixtures) ugyanezt
// ellenőrzi a kirajzolt SVG-n. Futtatás a server/ mappából, Node 22+. A fixture újraírása: --write.
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync, writeFileSync} from "node:fs";

const {labelPiece, labelStretch, splitOrthoPath, anchorBox, anchoredBox, edgeEndpoint, edgeGeometry, placedBox, edgePaint, reverseWidth, wireHeads, wireRoutes, taperedArc, lineBundles, bundleShape,
  orthoTrunks, autoBundleFrom} = await import("../../Public/geometry.js");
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
  // Közös törzs (docs/nagy-lap-vonalvezetes-plan.md 3.): a köteg leghosszabb vonala a teljes útját rajzolja, a többi
  // csak a saját ágát az elágazástól, a közös végén nyílhegy nélkül.
  "köteg: a törzs egyszer, az ágak az elágazástól": {nodes: [box("h", -400, 0, {bundle: true}), box("a", 300, -200), box("b", 300, 0), box("c", 300, 200)],
    edges: [wire("e1", "h", "a", {type: "ortho", via: [[0, 0], [0, -200]]}), wire("e2", "h", "b", {type: "ortho"}),
      wire("e3", "h", "c", {type: "ortho", via: [[0, 0], [0, 200]]})]},
  "köteg a célvégen: egy nyílhegy a közös dobozon": {nodes: [box("h", 400, 0, {bundle: true}), box("a", -300, -200), box("b", -300, 200), box("c", -500, 420)],
    edges: [wire("e1", "a", "h", {type: "ortho", via: [[100, -200], [100, 0]]}), wire("e2", "b", "h", {type: "ortho", via: [[100, 200], [100, 0]]}),
      wire("e3", "c", "h", {type: "ortho", via: [[100, 420], [100, 0]], startArrow: true})]},
  // Circuit vonal (docs/kliens-vezetes-circuit-plan.md 3.): a váz sarkai helyén 60°-os ferde szakasz, éles sarkokkal.
  "circuit: Z alak egy hosszú ferde szakasszal": {nodes: slanted, edges: [wire("e1", "a", "b", {type: "circuit", via: [[0, -120], [0, 160]], cuts: [60, 101.66]})]},
  "circuit: alap levágás (cuts nélkül), U alak": {nodes: [box("a", -300, -120), box("b", -300, 160)],
    edges: [wire("e1", "a", "b", {type: "circuit", via: [[0, -120], [0, 160]]})]},
  "circuit: a szárnál hosszabb levágás igazodik": {nodes: slanted, edges: [wire("e1", "a", "b", {type: "circuit", via: [[0, -120], [0, 160]], cuts: [500, 3]})]},
  "circuit: hidak ferde és függőleges szakaszon": {nodes: slanted,
    edges: [wire("e1", "a", "b", {type: "circuit", via: [[0, -120], [0, 160]], cuts: [40, 40], hops: [[-20, -85.36], [0, 20]]})]},
  "circuit: köteg ferdén kiváló ágakkal": {nodes: [box("h", -400, 0, {bundle: true}), box("a", 300, -200), box("b", 300, 0), box("c", 300, 200)],
    edges: [wire("e1", "h", "a", {type: "circuit", via: [[0, 0], [0, -200]], cuts: [30, 30]}), wire("e2", "h", "b", {type: "circuit"}),
      wire("e3", "h", "c", {type: "circuit", via: [[0, 0], [0, 200]], cuts: [50, 20]})]},
  // Rövid közös törzs (docs/oldal-kozep-torzs-plan.md): a célba befutó Circuit vonalak egy pontban érnek a törzsbe;
  // a törzset egy vonal rajzolja (egy nyílhegy), a többi az összefutási pontig; a más oldalra futó vonal külön marad.
  "circuit: rövid közös törzs a célnál": {nodes: [box("t", 400, 0, {h: 60}), box("a", -200, -260, {h: 60}), box("b", -200, -60, {h: 60}),
      box("c", -200, 200, {h: 60}), box("d", 420, 400, {h: 60})],
    edges: [wire("at", "a", "t", {type: "circuit", via: [[400, -260]], cuts: [98.15]}), wire("bt", "b", "t", {type: "circuit", via: [[400, -60]], cuts: [5.77]}),
      wire("ct", "c", "t", {type: "circuit", via: [[100, 200], [100, 0]], cuts: [57.74, 57.74]}),
      wire("dt", "d", "t", {type: "circuit", via: [[420, 70], [400, 70]], cuts: [10, 10]})]},
  "circuit: rövid közös törzs, eltérő kinézet külön": {nodes: [box("t", 400, 0, {h: 60}), box("a", -200, -260, {h: 60}), box("b", -200, -60, {h: 60})],
    edges: [wire("at", "a", "t", {type: "circuit", via: [[400, -260]], cuts: [98.15]}),
      wire("bt", "b", "t", {type: "circuit", appearance: "dashed", via: [[400, -60]], cuts: [5.77]})]},
  "köteg: egy irányban továbbhaladó ágak és eltérő megjelenés": {nodes: [box("h", -400, 0, {bundle: true}), box("a", 200, -200), box("b", 500, -320), box("c", 300, 200)],
    edges: [wire("e1", "h", "a", {type: "ortho", via: [[0, 0], [0, -200]]}), wire("e2", "h", "b", {type: "ortho", via: [[0, 0], [0, -320]]}),
      wire("e3", "h", "c", {type: "ortho", size: 2, via: [[0, 0], [0, 200]]})]},
  "konténer és belső doboza (nincs eltolás)": {nodes: [box("a", 0, 0, {w: 600, h: 400, container: true}), box("b", 120, 60, {parent: "a"})],
    edges: [wire("e1", "a", "b"), wire("e2", "b", "a")]},
};

function paths({nodes: stored, edges: storedEdges, anchors = {}}) {
  const {nodes, edges} = decodeWorksheet({nodes: stored, edges: storedEdges});
  const index = new Map(nodes.map(node => [node.id, node])), routes = wireRoutes(edges);
  // Kötegek: a nem-gazda vonal csak a saját ágát rajzolja (a szerkesztőben: editor.js renderEdge, bundleShapeOf).
  const groups = new Map(), trunks = new Map();
  for (const [id, bundle] of lineBundles(edges, index)) {
    const edge = edges.find(item => item.id === id);
    (groups.get(bundle.key) ?? groups.set(bundle.key, []).get(bundle.key)).push({edge, atSource: bundle.atSource});
  }
  for (const members of groups.values()) if (members.length > 1) for (const [id, trunk] of bundleShape(members, index).trunks) trunks.set(id, trunk);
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
    const trunk = anchored ? null : trunks.get(edge.id) ?? null;
    const geometry = edgeGeometry(edge, id => ends[id], nested, anchored ? 0 : reverseWidth(edge, routes), null, false, trunk);
    const paint = edgePaint(trunk ? {...edge, ...(trunk.atSource ? {startArrow: false} : {endArrow: false})} : edge);
    assert.equal(taperedArc(geometry, paint), null, "ívelt (kúpos) vonal nincs az esetek között");
    const heads = wireHeads(geometry, paint);
    return {id: edge.id, d: geometry.path(heads.source.base, heads.target.base)};
  });
}
// Az útvonal betűi és számai (3 tizedesre), hogy a két oldal számformátuma ne számítson.
const tokens = d => d.match(/[A-Za-z]|-?\d+(?:\.\d+)?(?:e-?\d+)?/g).map(token => /[A-Za-z]/.test(token) ? token : Math.round(Number(token) * 1000) / 1000);

// Automatikus kötegek nagy lapon: a szabály a két oldalon egyezzen (Tests/Fixtures/bundles.json; a Swift-teszt:
// lineBundlesMatchSharedFixture). A lap: 60 doboz, köztük összefogott doboz és csomópont; vegyes megjelenésű, részben
// kézi töréspontú vonalak, néhány vonalanként be- (bundle: true) vagy kikapcsolt (false) törzzsel; a derékszögű vonalak
// száma a küszöb fölött. A vonalak egy része Circuit (a célnál rövid közös törzs, `tail`), köztük szabad helyre (`at`)
// vagy horgonyra kötött célú, amely kimarad a törzsből.
function bundleSheet() {
  const nodes = [], edges = [];
  for (let i = 0; i < 60; i++) nodes.push(i === 7 ? {...box("n7", 700, 0), bundle: true}
    : i % 19 === 5 ? {...box("n" + i, i * 100, 300, {w: 10, h: 10}), type: "junction", shape: "ellipse", text: ""} : box("n" + i, i * 100, (i % 6) * 200));
  let seed = 12345;
  const next = n => (seed = (seed * 48271) % 2147483647) % n;
  for (let i = 0; i < 260; i++) {
    const hubby = next(3) > 0, a = hubby ? [0, 7, 10, 15, 24, 25, 30, 35][next(8)] : next(60), b = next(60);
    const circuit = i % 5 === 1 || i % 5 === 2;
    edges.push(wire("e" + i, "n" + (i % 2 ? a : b), "n" + (i % 2 ? b : a), {type: i % 13 === 4 ? "straight" : circuit ? "circuit" : "ortho",

      ...(i % 11 === 3 ? {size: 2} : {}), ...(i % 17 === 6 ? {route: "manual"} : {}), ...(i % 23 === 9 ? {endArrow: false} : {}), ...(i % 29 === 2 ? {color: 3} : {}),
      ...(i % 31 === 7 ? {bundle: false} : {}), ...(i % 37 === 11 ? {bundle: true} : {})}));
    const target = edges[edges.length - 1].target;
    if (circuit && i % 7 === 3) target.at = [.25, .75];
    if (circuit && i % 9 === 4) target.anchor = "#elem";
  }
  return {nodes, edges};
}
function bundlesOf({nodes: stored, edges: storedEdges}) {
  const {nodes, edges} = decodeWorksheet({nodes: stored, edges: storedEdges});
  // A köteg jelében a kinézet kódolása a két oldalon eltér (csak a saját oldalán belül számít): a jel helyett a fajtája
  // (`kind`: tail / out / in / kézi) és a csoport (a jelű kötegtagok közül a legkisebb azonosító) kerül a fixture-be.
  const found = [...lineBundles(edges, new Map(nodes.map(node => [node.id, node])))], first = new Map();
  for (const [id, bundle] of found) if (!first.has(bundle.key) || id < first.get(bundle.key)) first.set(bundle.key, id);
  const kind = key => /\|(tail|out|in)$/.exec(key)?.[1] ?? "";
  return found.map(([id, bundle]) => ({id, kind: kind(bundle.key), group: first.get(bundle.key), hub: bundle.hub, atSource: bundle.atSource, ...(bundle.tail ? {tail: true} : {})}))
    .sort((a, b) => a.id < b.id ? -1 : 1);
}
const bundleFixture = "Tests/Fixtures/bundles.json";

const fixture = "Tests/Fixtures/wires.json";
if (process.argv.includes("--write")) {
  const sheet = bundleSheet();
  writeFileSync(bundleFixture, JSON.stringify({...sheet, bundles: bundlesOf(sheet)}) + "\n");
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
  // Közös törzs: a gazda (a leghosszabb út) teljes, a többi az elágazástól; közös szakasz nélkül nincs vágás.
  const P = (...list) => { const out = []; for (let i = 0; i < list.length; i += 2) out.push({x: list[i], y: list[i + 1]}); return out; };
  assert.deepStrictEqual(orthoTrunks([P(0, 0, 100, 0, 100, 50), P(0, 0, 100, 0, 100, -300), P(0, 0, 100, 0, 300, 0)]),
    [P(100, 0, 100, 50), null, P(100, 0, 300, 0)], "az ágak a törzs végétől");
  assert.deepStrictEqual(orthoTrunks([P(0, 0, 100, 0, 100, 500), P(0, 0, 60, 0, 60, 90)]), [null, P(60, 0, 60, 90)], "egy irányban: a rövidebb szakasz végétől");
  assert.deepStrictEqual(orthoTrunks([P(0, 0, 0, 500), P(0, 0, 90, 0)]), [null, null], "közös szakasz nélkül nincs vágás");
  assert.deepStrictEqual(orthoTrunks([P(0, 0, 100, 0, 100, 500), P(0, 0, 100, 0)]), [null, null], "a másik útján véget érő vonal teljes marad");
  // Automatikus kötegek: a tárolt lapon ugyanaz, mint a szerveren; a küszöb alatt nincs automatikus köteg.
  const stored = JSON.parse(readFileSync(bundleFixture, "utf8"));
  assert.deepStrictEqual(bundlesOf(stored), stored.bundles, "a kötegek eltérnek a tárolttól (--write)");
  const own = new Set(stored.edges.filter(edge => edge.bundle === true).map(edge => edge.id));
  assert.ok(stored.edges.filter(edge => edge.type === "ortho" || edge.type === "circuit").length >= autoBundleFrom
    && stored.bundles.some(item => item.hub !== "n7" && !item.tail && !own.has(item.id)), "van automatikus köteg");
  // A Circuit vonal rövid törzse (`tail`) nem automatikus köteg: a küszöb alatt is megvan.
  const few = bundlesOf({nodes: stored.nodes, edges: stored.edges.slice(0, 150)});
  assert.ok(few.length > 0 && few.every(item => item.hub === "n7" || own.has(item.id) || item.tail), "kis lapon csak az összefogott doboz és a saját törzsű vonal kötegel");
  assert.ok(few.some(item => item.tail), "kis lapon is van rövid törzs");
  assert.ok(few.some(item => own.has(item.id)), "a vonal saját törzse kis lapon is kötegel");
  // Kettévágás (csomópont beszúrása): a két fél az eddigi úton, a hidak a saját felükön.
  const cut = splitOrthoPath({from: {x: 0, y: 0}, points: [{x: 100, y: 0}, {x: 100, y: 200}], to: {x: 300, y: 200}}, {x: 103, y: 120},
    [[50, 0], [100, 150], [100, 60], [250, 200]]);
  assert.deepStrictEqual(cut.at, {x: 100, y: 120}, "a pont a legközelebbi szakaszra vetítve");
  assert.deepStrictEqual([cut.head, cut.tail], [[{x: 100, y: 0}], [{x: 100, y: 200}]], "a töréspontok szétosztva");
  assert.deepStrictEqual([cut.headHops, cut.tailHops], [[[50, 0], [100, 60]], [[100, 150], [250, 200]]], "a hidak szétosztva");
  const straight = splitOrthoPath({from: {x: 0, y: 0}, points: [], to: {x: 300, y: 0}}, {x: 120, y: 4});
  assert.deepStrictEqual([straight.at, straight.head, straight.tail], [{x: 120, y: 0}, [], []], "egyenes vonalon nincs töréspont");
  // A köteg tagjának felirata az elágazás után (a Swift párja: LineRoutingTests labelStretchSkipsTheTrunk).
  const host = [{x: 0, y: 0}, {x: 400, y: 0}, {x: 400, y: 60}];
  assert.deepStrictEqual(labelStretch(host, [{x: 100, y: 0}, {x: 300, y: 0}], true), [{x: 300, y: 0}, {x: 400, y: 0}, {x: 400, y: 60}], "a legtávolabbi elágazástól");
  assert.deepStrictEqual(labelStretch(host, [{x: 100, y: 0}, {x: 300, y: 0}], false), [{x: 0, y: 0}, {x: 100, y: 0}], "célnál kötegelve a forrás felőli rész");
  assert.deepStrictEqual(labelStretch(host, [{x: 400, y: 60}], true), host, "a vonal végén lévő pontnál a teljes út");
  assert.deepStrictEqual(labelStretch(host, [], true), host);
  const labelled = {id: "g", source: "a", target: {node: "b"}, type: "ortho", label: "gazda", via: [[400, 0]], viaAt: [0, 0, 400, 100]};
  const ends = id => ({a: {id: "a", position: {x: 0, y: 0}, width: 2, height: 2}, b: {id: "b", position: {x: 400, y: 100}, width: 40, height: 40}})[id];
  const free = edgeGeometry(labelled, ends), cut2 = edgeGeometry(labelled, ends, 0, 0, null, false, null, {atSource: true, forks: [{x: 300, y: 0}]});
  assert.ok(free.labelPosition.y === 0 && free.labelPosition.x < 300, "köteg nélkül a leghosszabb (közös) szakaszon");
  assert.ok(cut2.labelPosition.x >= 300, "a gazda felirata az elágazás után: " + JSON.stringify(cut2.labelPosition));
  // A felirat a leghosszabb hídmentes darabon (a Swift párja: LineRoutingTests labelPieceAvoidsHops).
  const road = [{x: 0, y: 0}, {x: 300, y: 0}, {x: 300, y: 120}];
  assert.deepStrictEqual(labelPiece(road, [{x: 150, y: 0}], 6), {p: {x: 0, y: 0}, q: {x: 144, y: 0}, length: 144}, "a híd kettévágja a szakaszt");
  assert.deepStrictEqual(labelPiece(road, [{x: 100, y: 0}], 6), {p: {x: 106, y: 0}, q: {x: 300, y: 0}, length: 194});
  assert.deepStrictEqual(labelPiece([...road].reverse(), [{x: 100, y: 0}, {x: 250, y: 0}], 6), {p: {x: 244, y: 0}, q: {x: 106, y: 0}, length: 138}, "visszafelé, két híddal: a középső darab");
  assert.deepStrictEqual(labelPiece(road, null, 6).length, 300);
  const crossed = edgeGeometry({...labelled, hops: [[200, 0]], via: [[400, 0]]}, ends);
  assert.ok(Math.abs(crossed.labelPosition.x - 303) < 1 && crossed.labelPosition.y === 0, "a felirat nem a hídon: " + JSON.stringify(crossed.labelPosition));
  passed("Passed wire path parity (" + cases.length + " cases).");
}
