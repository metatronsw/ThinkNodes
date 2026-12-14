// Circuit vonal: oldalközép és rövid közös törzs (docs/oldal-kozep-torzs-plan.md), és a vezető térbeli indexe.
// - Kötegszámítás (geometry.js lineBundles): a becsatlakozó Circuit vég rövid törzs csoport (`tail`), a kivételek nélkül;
//   a célnál hosszú köteg Circuit vonalon nincs (sem kézi, sem automatikus), a forrásnál marad.
// - Vezetés (route-core.js): a vég az oldal közepén, kinézetenként külön hely (a leggyakoribb középen), a rögzített
//   (szabad helyre kötött) vég nem mozdul; a törzs hossza szűk helyen rövidebb (`tailLength`).
// - Térbeli index (`near`): minden akadályt visszaad, amelynek téglalapja a kérdezett téglalapba ér.
// Futtatás a server/ mappából: node Tests/Editor/circuit-tail.mjs
import assert from "node:assert/strict";

const {lineBundles, bundleLook} = await import("../../Public/geometry.js");
const {routeLinesRequest, tailLength, LineRouter, routeOptions} = await import("../../Public/route-core.js");
const {layoutTask} = await import("../../Public/layout-task.js");

const node = (id, x, y, extra = {}) => ({id, type: "box", text: id, shape: "rectangle", position: {x, y}, width: 140, height: 60, ...extra});
const link = (id, source, target, extra = {}) => ({id, source, target: {node: target}, type: "circuit", appearance: "plain", endArrow: true, ...extra});
const bundlesOf = (nodes, edges) => lineBundles(edges, new Map(nodes.map(item => [item.id, item])));

// 1. Kötegszámítás: kivételek és a két logika szétválása.
{
  const nodes = [node("t", 0, 0, {bundle: true}), node("a", -400, -200), node("b", -400, 0), node("c", -400, 200, {bundle: true}),
    {...node("j", 300, 0), type: "junction", shape: "ellipse", width: 10, height: 10}];
  const edges = [
    link("plain", "a", "t"),
    link("dashed", "b", "t", {appearance: "dashed"}),
    link("at", "a", "t", {target: {node: "t", at: [.2, .5]}}),
    link("anchor", "b", "t", {target: {node: "t", anchor: "#x"}}),
    link("manual", "a", "t", {route: "manual", via: [[-200, -200], [-200, 0]]}),
    link("off", "b", "t", {bundle: false}),
    link("junction", "a", "j"),
    link("self", "t", "t"),
    link("fromHub", "c", "t"),
  ];
  const found = bundlesOf(nodes, edges);
  assert.equal(found.get("plain")?.tail, true, "befutó Circuit: rövid törzs");
  assert.equal(found.get("plain").key, "t|" + bundleLook(edges[0]) + "|tail");
  assert.notEqual(found.get("dashed").key, found.get("plain").key, "eltérő kinézet: külön törzs");
  for (const id of ["at", "anchor", "manual", "off", "junction", "self"]) assert.ok(!found.get(id)?.tail, id + ": nincs rövid törzs");
  assert.equal(found.get("fromHub").atSource, true, "az összefogott forrás doboz köteget ad (induló logika)");
  assert.ok(!found.get("fromHub").tail);
}
// Nagy lapon (200 vezetett vonal fölött): az induló automatikus köteg Circuit vonalon is, a befutó nem.
{
  const nodes = [node("hub", 0, 0), node("sink", 2000, 0)];
  const edges = [];
  for (let k = 0; k < 120; k++) { nodes.push(node("o" + k, 600, k * 100)); edges.push(link("out" + k, "hub", "o" + k)); }
  for (let k = 0; k < 120; k++) { nodes.push(node("i" + k, 1400, k * 100)); edges.push(link("in" + k, "i" + k, "sink")); }
  const found = bundlesOf(nodes, edges);
  assert.ok(edges.filter(edge => edge.id.startsWith("out")).every(edge => found.get(edge.id)?.atSource === true), "induló automatikus köteg");
  assert.ok(edges.filter(edge => edge.id.startsWith("in")).every(edge => found.get(edge.id)?.tail === true), "befutó: rövid törzs, nem hosszú köteg");
}

// 2. Vezetés: helyek az oldalon.
const box = (id, x, y, w = 140, h = 60) => ({id, x, y, w, h});
const end = (b, extra = {}) => ({node: b.id, x: b.x, y: b.y, ...extra});
function route(boxes, lines) {
  const byID = new Map(boxes.map(b => [b.id, b]));
  const request = {all: true, boxes, lines: lines.map(([id, s, t, look = "plain", extra = {}]) => ({id, s: end(byID.get(s), extra.s), t: end(byID.get(t), extra.t),
    width: 2, circuit: true, heads: [false, true], look, ...(extra.pinned ? {} : {tail: t + "|" + look + "|tail"})}))};
  const result = routeLinesRequest(request);
  return {result, ends: id => { const via = result.via[id]; return via; }};
}
{
  // Kinézetek: három sima és egy szaggatott a bal oldalra; a sima középen, a szaggatott egy sávköznyire.
  const t = box("t", 600, 0, 140, 400), sources = [box("a", 0, -60), box("b", 0, 0), box("c", 0, 60), box("d", 0, 100)];
  const lines = [["a", "a", "t"], ["b", "b", "t"], ["c", "c", "t"], ["d", "d", "t", "dashed"]];
  const {result} = route([t, ...sources], lines);
  const lastY = id => result.via[id].at(-1)[1];
  const spacing = routeOptions().spacing;
  for (const id of ["a", "b", "c"]) assert.ok(Math.abs(lastY(id)) < .6, `${id}: a sima vonal az oldal közepére fut (${lastY(id)})`);
  assert.ok(Math.abs(Math.abs(lastY("d")) - spacing) < .6, `a szaggatott egy sávköznyire (${lastY("d")})`);
}
{
  // Rögzített (szabad helyre kötött) vég: nem mozdul az oldal közepére.
  const t = box("t", 600, 0, 140, 200), a = box("a", 0, 0);
  const request = {all: true, boxes: [t, a], lines: [{id: "p", s: end(a), t: {node: "t", x: 600, y: 70, pinned: true}, width: 2, circuit: true, heads: [false, true], look: "plain"}]};
  const via = routeLinesRequest(request).via.p;
  assert.ok(via.some(p => Math.abs(p[1] - 70) < .6), "a vég a rögzített pont vonalában marad");
}

// 3. A törzs hossza: legfeljebb 100, a szabad hely fele, de ha elfér, legalább 50; mindenképp legalább 24; a doboz saját
//    feliratai nem számítanak.
{
  const host = {id: "h", x0: 0, y0: 0, x1: 100, y1: 60};
  const rect = (id, x0, y0, x1, y1, extra = {}) => ({id, x0, y0, x1, y1, ...extra});
  assert.equal(tailLength([host], host, 0), 100, "szabad oldal: 100");
  assert.equal(tailLength([host, rect("n", 220, 0, 320, 60)], host, 0), 60, "120 a hely: 60");
  assert.equal(tailLength([host, rect("n", 190, 0, 290, 60)], host, 0), 50, "90 a hely: 50 (a fele kevesebb)");
  assert.equal(tailLength([host, rect("n", 160, 0, 260, 60)], host, 0), 30, "60 a hely: 30");
  assert.equal(tailLength([host, rect("n", 120, 0, 220, 60)], host, 0), 24, "szűk: legalább 24");
  assert.equal(tailLength([host, rect("n", 120, 200, 220, 260)], host, 0), 100, "nem szemben álló doboz nem számít");
  assert.equal(tailLength([host, rect("l", 110, 10, 180, 30, {owner: "h"})], host, 0), 100, "a doboz saját felirata nem számít");
  assert.equal(tailLength([host, rect("n", -100, 0, -40, 60)], host, 2), 24, "bal oldal: 40 a hely → 24");
  assert.equal(tailLength([host, rect("n", 0, -120, 100, -60)], host, 3), 30, "felső oldal: 60 a hely → 30");
}
// Szűk helyen a ferde ágak a rövidebb törzsbe futnak: a bal oldal előtt 80 a hely, a törzs 44 (50 nem fér el úgy, hogy 36 maradjon; a teljes vezetés után).
{
  const {routedPath, orthoBox} = await import("../../Public/geometry.js");
  const nodes = [node("t", 400, 0, {height: 200}), node("w", 180, 0, {height: 40}), node("a", -200, -100), node("b", -200, 100)];
  const edges = [link("at", "a", "t"), link("bt", "b", "t")];
  const index = new Map(nodes.map(item => [item.id, item])), bundles = lineBundles(edges, index);
  const request = {all: true, boxes: nodes.map(n => ({id: n.id, x: n.position.x, y: n.position.y, w: n.width, h: n.height})),
    lines: edges.map(edge => ({id: edge.id, s: {node: edge.source, ...index.get(edge.source).position}, t: {node: edge.target.node, ...index.get(edge.target.node).position},
      width: 2, circuit: true, heads: [false, true], look: bundleLook(edge), tail: bundles.get(edge.id).key}))};
  const result = layoutTask("route", request);
  const merges = [];
  for (const edge of edges) {
    Object.assign(edge, {via: result.via[edge.id], viaAt: result.at[edge.id], cuts: result.cuts[edge.id]});
    const s = index.get(edge.source), t = index.get(edge.target.node), r = routedPath(edge, orthoBox(s, s.position), orthoBox(t, t.position));
    const path = [r.from, ...r.points, r.to], last = path.at(-1);
    if (Math.abs(last.x - 330) < .6 && Math.abs(last.y) < .6) merges.push(330 - path.at(-2).x);
  }
  assert.ok(merges.length >= 2, `legalább két ág a bal oldal közepére (${merges.length})`);
  for (const gap of merges) assert.ok(gap > 0 && gap <= 44 + .6, `az ág a 44-es törzsbe fut, nem messzebb (${gap})`);
}

// 4. Térbeli index: a `near` jelöltjei között ott van minden akadály, amely a téglalapba ér (véletlen lapokon).
{
  let seed = 3;
  const random = () => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648;
  for (let round = 0; round < 6; round++) {
    const obstacles = [];
    for (let k = 0; k < 60 + round * 40; k++) {
      const x = random() * 4000 - 2000, y = random() * 3000 - 1500, w = 10 + random() * 300, h = 10 + random() * 200;
      obstacles.push({id: "o" + k, x0: x, y0: y, x1: x + w, y1: y + h, dot: k % 17 === 0, owner: k % 23 === 0 ? "o1" : null});
    }
    const router = new LineRouter(obstacles, [], [], routeOptions(), {});
    assert.ok(router.grid, "sok akadálynál van index");
    for (let q = 0; q < 200; q++) {
      const x0 = random() * 5000 - 2500, y0 = random() * 4000 - 2000, x1 = x0 + random() * 1500, y1 = y0 + random() * 1500;
      const got = new Set(router.near(x0, y0, x1, y1));
      obstacles.forEach((o, index) => {
        const lx = Math.min(router.kx0[index], o.x0), hx = Math.max(router.kx1[index], o.x1), ly = Math.min(router.ky0[index], o.y0), hy = Math.max(router.ky1[index], o.y1);
        if (hx >= x0 && lx <= x1 && hy >= y0 && ly <= y1) assert.ok(got.has(index), `kör ${round}, kérdés ${q}: hiányzik ${o.id}`);
      });
    }
  }
  const few = new LineRouter([{id: "a", x0: 0, y0: 0, x1: 10, y1: 10}], [], [], routeOptions(), {});
  assert.deepEqual([...few.near(500, 500, 600, 600)], [0], "kevés akadálynál mind jelölt");
}
// 5. Egyenes vég: a nyilas vég előtt legalább 50 (`arrowRun`), a nyíl nélküli vég előtt 12 (`endRun`), mindkettő
//    vízszintes vagy függőleges; közös szakaszon (rövid törzs) nincs híd, a keresztező
//    vonal kap hidat.
{
  const {routedPath, orthoBox, arrowLength} = await import("../../Public/geometry.js");
  const {arrowRun, endRun} = await import("../../Public/route-core.js");
  const run = (nodes, edges) => {
    const index = new Map(nodes.map(item => [item.id, item])), bundles = lineBundles(edges, index);
    const request = {all: true, boxes: nodes.map(n => ({id: n.id, x: n.position.x, y: n.position.y, w: n.width, h: n.height})),
      lines: edges.map(edge => ({id: edge.id, s: {node: edge.source, ...index.get(edge.source).position}, t: {node: edge.target.node, ...index.get(edge.target.node).position},
        width: 2, circuit: true, heads: [false, true], arrows: [0, arrowLength(2)], look: bundleLook(edge),
        ...(bundles.get(edge.id)?.tail ? {tail: bundles.get(edge.id).key} : {})}))};
    const result = layoutTask("route", request);
    const paths = new Map();
    for (const edge of edges) {
      Object.assign(edge, {via: result.via[edge.id], viaAt: result.at[edge.id], cuts: result.cuts[edge.id]});
      const s = index.get(edge.source), t = index.get(edge.target.node), r = routedPath(edge, orthoBox(s, s.position), orthoBox(t, t.position));
      paths.set(edge.id, [r.from, ...r.points, r.to]);
    }
    return {result, paths};
  };
  // Ferde vonalak különféle irányokból: az utolsó egyenes legalább 50.
  const nodes = [node("t", 0, 0), node("a", -400, -260), node("b", 380, 300), node("c", 300, -420), node("d", -360, 180, {width: 80})];
  const edges = [link("at", "a", "t"), link("bt", "b", "t"), link("ct", "c", "t", {appearance: "dashed"}), link("dt", "d", "t", {appearance: "dotted"})];
  const {paths} = run(nodes, edges);
  for (const [id, path] of paths) {
    const run = Math.hypot(path.at(-1).x - path.at(-2).x, path.at(-1).y - path.at(-2).y);
    assert.ok(run >= arrowRun - .6, `${id}: a nyilas vég előtti egyenes ${Math.round(run)} (legalább ${arrowRun})`);
    // A nyíl nélküli (induló) vég sem ferde: vízszintes vagy függőleges, legalább 12 hosszú.
    const [a, b] = path, start = Math.hypot(b.x - a.x, b.y - a.y);
    assert.ok((Math.abs(a.x - b.x) < .5 || Math.abs(a.y - b.y) < .5) && start >= endRun - .6, `${id}: az induló vég egyenese ${Math.round(start)} (legalább ${endRun})`);
  }
  // Rövid törzs a t bal oldalán (a és b, megadott vázzal), és egy függőleges vonal (c → d) keresztben rajta: a törzs
  // közös szakasz, ezért nem ő, hanem a keresztező vonal kap hidat.
  const {finishCircuit} = await import("../../Public/circuit-core.js");
  const boxes = [["t", 400, 0, 140, 200], ["a", -200, -160], ["b", -200, 160], ["c", 280, -400], ["d", 280, 400]].map(([id, x, y, w = 140, h = 60]) => ({id, x, y, w, h}));
  const at = id => ({node: id, x: boxes.find(box => box.id === id).x, y: boxes.find(box => box.id === id).y});
  const line = (id, s, t, extra = {}) => ({id, s: at(s), t: at(t), width: 2, circuit: true, heads: [false, true], arrows: [0, arrowLength(2)], look: "plain", ...extra});
  const request = {boxes, lines: [line("at", "a", "t", {tail: "t|plain|tail"}), line("bt", "b", "t", {tail: "t|plain|tail"}), line("cd", "c", "d", {look: "dashed"})]};
  const hops = finishCircuit(request, {via: {at: [[150, -160], [150, 0]], bt: [[150, 160], [150, 0]], cd: []}, at: {}}).hops;
  for (const id of ["at", "bt"]) assert.ok(!(hops[id] ?? []).length, `${id}: a közös törzsön nincs híd (${JSON.stringify(hops)})`);
  assert.deepEqual(hops.cd, [[280, 0]], "a keresztező vonal kap hidat");
  // Ugyanez törzs nélkül (külön végpontok): a vízszintes vonal kap hidat, mint eddig.
  const single = finishCircuit({boxes, lines: [line("at", "a", "t"), line("cd", "c", "d")]}, {via: {at: [[150, -160], [150, 0]], cd: []}, at: {}}).hops;
  assert.deepEqual(single.at, [[280, 0]], "nem közös szakaszon a vízszintes kap hidat");
  assert.ok(!single.cd?.length);
}
// 6. Két dobozból egy harmadikba, különböző kinézettel (két hely egymás mellett): a bal oldali forrás vonala a bal
//    oldali helyre fut, a jobb oldalié a jobbra – a vonalak nem keresztezik egymást (mindkét kinézet-sorrendben).
{
  const {routedPath, orthoBox} = await import("../../Public/geometry.js");
  const crosses = (p, q) => {
    for (let i = 0; i + 1 < p.length; i++) for (let j = 0; j + 1 < q.length; j++) {
      const [a, b, c, d] = [p[i], p[i + 1], q[j], q[j + 1]];
      const den = (b.x - a.x) * (d.y - c.y) - (b.y - a.y) * (d.x - c.x);
      if (Math.abs(den) < 1e-9) continue;
      const t = ((c.x - a.x) * (d.y - c.y) - (c.y - a.y) * (d.x - c.x)) / den, u = ((c.x - a.x) * (b.y - a.y) - (c.y - a.y) * (b.x - a.x)) / den;
      if (t > .02 && t < .98 && u > .02 && u < .98) return true;
    }
    return false;
  };
  for (const [left, right] of [["dashed", "dotted"], ["dotted", "dashed"], ["plain", "dashed"], ["dashed", "plain"]]) {
    for (const flip of [1, -1]) {
      const nodes = [node("t", 0, 0, {width: 300, height: 160}), node("l", -220, -420 * flip), node("r", 220, -420 * flip)];
      const edges = [link("lt", "l", "t", {appearance: left}), link("rt", "r", "t", {appearance: right})];
      const index = new Map(nodes.map(item => [item.id, item])), bundles = lineBundles(edges, index);
      const request = {all: true, boxes: nodes.map(n => ({id: n.id, x: n.position.x, y: n.position.y, w: n.width, h: n.height})),
        lines: edges.map(edge => ({id: edge.id, s: {node: edge.source, ...index.get(edge.source).position}, t: {node: edge.target.node, ...index.get(edge.target.node).position},
          width: 2, circuit: true, heads: [false, true], arrows: [0, 13.5], look: bundleLook(edge), tail: bundles.get(edge.id).key}))};
      const result = layoutTask("route", request), paths = {};
      for (const edge of edges) {
        Object.assign(edge, {via: result.via[edge.id], viaAt: result.at[edge.id], cuts: result.cuts[edge.id]});
        const s = index.get(edge.source), t = index.get(edge.target.node), r = routedPath(edge, orthoBox(s, s.position), orthoBox(t, t.position));
        paths[edge.id] = [r.from, ...r.points, r.to];
      }
      const name = `${left}/${right}, ${flip > 0 ? "fölül" : "alul"}`;
      assert.ok(paths.lt.at(-1).x < paths.rt.at(-1).x, `${name}: a bal forrás a bal helyre (${paths.lt.at(-1).x} < ${paths.rt.at(-1).x})`);
      assert.ok(!crosses(paths.lt, paths.rt), `${name}: a két vonal nem keresztezi egymást`);
    }
  }
}
// 7. Egy törzsbe futó ágak nem keresztezik egymást (test/circuit/oldalkozep: Forrás 1 ága nem fér a doboz felőli
//    sávba Forrás 2 miatt, ezért a közelebbről jövő Forrás 3 kerül kívülre), teljes és csak egy vonalas vezetéssel is.
{
  const {routedPath, orthoBox} = await import("../../Public/geometry.js");
  const crosses = (p, q) => {
    for (let i = 0; i + 1 < p.length; i++) for (let j = 0; j + 1 < q.length; j++) {
      const [a, b, c, d] = [p[i], p[i + 1], q[j], q[j + 1]];
      const den = (b.x - a.x) * (d.y - c.y) - (b.y - a.y) * (d.x - c.x);
      if (Math.abs(den) < 1e-9) continue;
      const t = ((c.x - a.x) * (d.y - c.y) - (c.y - a.y) * (d.x - c.x)) / den, u = ((c.x - a.x) * (b.y - a.y) - (c.y - a.y) * (b.x - a.x)) / den;
      if (t > .001 && t < .999 && u > .001 && u < .999) return true;
    }
    return false;
  };
  const nodes = [node("cel", 500, 0, {width: 200, height: 120}), node("f1", -100, -320, {width: 160, height: 70}), node("f2", 200, -340, {width: 160, height: 70}),
    node("f3", -230, -85, {width: 160, height: 70}), node("f4", -137, 89, {width: 160, height: 70})];
  const edges = ["f1", "f2", "f3", "f4"].map(id => link("e" + id, id, "cel"));
  const index = new Map(nodes.map(item => [item.id, item])), bundles = lineBundles(edges, index);
  const lines = edges.map(edge => ({id: edge.id, s: {node: edge.source, ...index.get(edge.source).position}, t: {node: "cel", ...index.get("cel").position},
    width: 2, circuit: true, heads: [false, true], arrows: [0, 13.5], look: bundleLook(edge), tail: bundles.get(edge.id).key}));
  const boxes = nodes.map(n => ({id: n.id, x: n.position.x, y: n.position.y, w: n.width, h: n.height}));
  const full = layoutTask("route", {all: true, boxes, lines});
  for (const [name, result] of [["teljes", full], ["egy vonal", layoutTask("route", {only: ["ef3"], boxes, lines: lines.map(line => ({...line, via: full.via[line.id]}))})]]) {
    const paths = {};
    for (const edge of edges) {
      const routed = {...edge, via: result.via[edge.id] ?? full.via[edge.id], viaAt: result.at[edge.id] ?? full.at[edge.id], cuts: result.cuts[edge.id] ?? full.cuts[edge.id]};
      const s = index.get(edge.source), t = index.get("cel"), r = routedPath(routed, orthoBox(s, s.position), orthoBox(t, t.position));
      paths[edge.id] = [r.from, ...r.points, r.to];
    }
    for (let i = 0; i < edges.length; i++) for (let j = i + 1; j < edges.length; j++)
      assert.ok(!crosses(paths[edges[i].id], paths[edges[j].id]), `${name}: ${edges[i].id} és ${edges[j].id} nem keresztezik egymást`);
  }
}
// 8. Ragaszkodás az előző oldalhoz: a cél doboz lépésenkénti mozgatásakor (minden lépés az előző útból vezet tovább)
//    a vonalak vége ritkábban vált oldalt, mint ragaszkodás nélkül (élő vezetés húzás közben: kevesebb billegés).
{
  const nodes = [node("cel", 500, 0, {width: 200, height: 120}), node("f1", -100, -320, {width: 160, height: 70}), node("f2", 200, -340, {width: 160, height: 70}),
    node("f3", -230, -85, {width: 160, height: 70}), node("f4", -137, 89, {width: 160, height: 70}), node("f5", -177, 247, {width: 160, height: 70})];
  const index = new Map(nodes.map(item => [item.id, item]));
  const side = (point, box) => {
    const dx = point[0] - box.position.x, dy = point[1] - box.position.y;
    if (Math.abs(dy) <= box.height / 2 + .5 && Math.abs(dx) > box.width / 2) return dx > 0 ? 0 : 2;
    return dy > 0 ? 1 : 3;
  };
  const flips = stick => {
    const edges = ["f1", "f2", "f3", "f4", "f5"].map(id => link("e" + id, id, "cel")), bundles = lineBundles(edges, index), cel = index.get("cel");
    const routes = new Map(), last = new Map();
    let count = 0;
    for (let k = 0; k <= 20; k++) {
      cel.position = {x: 500 + 15 * k, y: -10 * k};
      const boxes = nodes.map(n => ({id: n.id, x: n.position.x, y: n.position.y, w: n.width, h: n.height}));
      const lines = edges.map(edge => ({id: edge.id, s: {node: edge.source, ...index.get(edge.source).position}, t: {node: "cel", ...cel.position}, width: 2, circuit: true,
        heads: [false, true], arrows: [0, 13.5], look: bundleLook(edge), tail: bundles.get(edge.id).key, via: routes.get(edge.id)?.via, at: routes.get(edge.id)?.at}));
      const result = layoutTask("route", {boxes, lines, stick, only: k ? [] : edges.map(edge => edge.id),
        changed: k ? [{id: "cel", x: 500 + 15 * (k - 1), y: -10 * (k - 1), w: 200, h: 120}] : []});
      for (const edge of edges) {
        const via = result.via[edge.id];
        if (!via?.length) continue;
        routes.set(edge.id, {via, at: result.at[edge.id]});
        const now = side(via.at(-1), cel);
        if (last.has(edge.id) && last.get(edge.id) !== now) count++;
        last.set(edge.id, now);
      }
    }
    cel.position = {x: 500, y: 0};
    return count;
  };
  const loose = flips(false), sticky = flips(true);
  assert.ok(sticky < loose, `ragaszkodással kevesebb oldalváltás (${sticky} < ${loose})`);
}
// Szemben álló dobozok szűk résben (2026-12-14, hibajelentés képernyőképe alapján): a nyilas cél szokásos kilépése a
// forrásé fölé esett, és az út a résben hurkot vetett (le, oldalra, fel, vissza, le), nagyobb nagyításon pedig a doboz
// mellett került. Most egyenes (egy vonalban álló közép) vagy egy kis Z-ugrás; nincs visszafordulás, nincs kitérő.
{
  const screen = {
    aligned: {s: [428, 918, 1054, 1102], sName: [588, 890, 894, 910], t: [428, 1220, 1054, 1404], tName: [695, 1192, 788, 1212]},
    shifted: {s: [428, 286, 1054, 470], sName: [588, 258, 894, 278], t: [404, 600, 1032, 748], tName: [670, 572, 765, 592]},
  };
  for (const [name, c] of Object.entries(screen)) for (const k of [1, 1.25, 1.5, 2, 2.5, 3]) for (const names of [true, false]) {
    const rect = ([x0, y0, x1, y1], id, extra = {}) => ({id, x: (x0 + x1) / 2 / k, y: (y0 + y1) / 2 / k, w: (x1 - x0) / k, h: (y1 - y0) / k, ...extra});
    const s = rect(c.s, "s"), t = rect(c.t, "t"), boxes = [s, t];
    if (names) boxes.push(rect(c.sName, "s#0", {owner: "s"}), rect(c.tName, "t#0", {owner: "t"}));
    const request = {all: true, boxes, lines: [{id: "l", s: {node: "s", x: s.x, y: s.y}, t: {node: "t", x: t.x, y: t.y}, width: 2, circuit: true,
      heads: [false, true], arrows: [0, 13.5], look: "plain", tail: "t|plain|tail"}]};
    const result = routeLinesRequest(request);
    if (result.cleared.includes("l")) continue;
    const label = `${name} ${k}× ${names ? "névvel" : "név nélkül"}`;
    const path = [{x: s.x, y: s.y + s.h / 2}, ...result.via.l.map(([x, y]) => ({x, y})), {x: t.x, y: t.y - t.h / 2}];
    for (let i = 1; i + 1 < path.length; i++) {
      const a = path[i - 1], b = path[i], d = path[i + 1];
      assert.ok((b.x - a.x) * (d.x - b.x) + (b.y - a.y) * (d.y - b.y) >= -0.1, `${label}: nem fordul vissza (${JSON.stringify(result.via.l)})`);
    }
    const xs = result.via.l.map(([x]) => x);
    assert.ok(Math.min(...xs) >= Math.min(s.x, t.x) - .6 && Math.max(...xs) <= Math.max(s.x, t.x) + .6, `${label}: nem kerül oldalra (${JSON.stringify(result.via.l)})`);
    assert.ok(result.via.l.length <= 2, `${label}: egyenes vagy egy Z-ugrás (${JSON.stringify(result.via.l)})`);
  }
}
console.log("Passed circuit-tail (oldalközép, rövid törzs, nyilas egyenes, híd, forrás felőli hely, ágak sorrendje, ragaszkodás, térbeli index, szűk rés hurok nélkül).");
