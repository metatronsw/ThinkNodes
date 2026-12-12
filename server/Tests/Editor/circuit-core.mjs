// Circuit vonalak ferdítése (Public/circuit-core.js; docs/kliens-vezetes-circuit-plan.md 3.): a rögzített lapokon
// (Tests/Fixtures/route-core.json) minden vezetett vonalat Circuit-ként vezetve a rajzolt útban csak vízszintes,
// függőleges és 60° / 120°-os szakasz van, és nincs derékszögű fordulás (a 90° tiltott). Futtatás a server/ mappából, Node 22+.
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync} from "node:fs";

const {layoutTask} = await import("../../Public/layout-task.js");
const {circuitRoute, orthoRoute} = await import("../../Public/geometry.js");
const cases = JSON.parse(readFileSync(new URL("../Fixtures/route-core.json", import.meta.url), "utf8"));

for (const sample of cases) {
  const request = structuredClone(sample.request);
  for (const line of request.lines) { line.circuit = true; line.heads = [false, true]; }
  const result = layoutTask("route", request);
  const sizes = new Map(request.boxes.map(box => [box.id, box]));
  const end = raw => {
    const host = raw.node != null ? sizes.get(raw.node) : null;
    return !host || host.dot || raw.pinned ? {x: raw.x, y: raw.y, w: 0, h: 0} : {x: host.x, y: host.y, w: host.w / 2, h: host.h / 2};
  };
  let right = 0, slanted = 0, turns = 0;
  const bad = [];
  for (const line of request.lines) {
    if ((result.cleared ?? []).includes(line.id)) continue;
    const cuts = result.cuts[line.id];
    assert.ok(Array.isArray(cuts) && cuts.every(value => Number.isFinite(value) && value >= 0), `${sample.name} ${line.id}: levágások`);
    const route = circuitRoute(orthoRoute(end(line.s), end(line.t), result.via?.[line.id] ?? line.via ?? [], result.at?.[line.id] ?? line.at ?? null), cuts);
    const points = [route.from, ...route.points, route.to].filter((p, k, all) => !k || Math.hypot(p.x - all[k - 1].x, p.y - all[k - 1].y) > .01);
    for (let k = 0; k + 1 < points.length; k++) {
      const angle = ((Math.atan2(points[k + 1].y - points[k].y, points[k + 1].x - points[k].x) * 180 / Math.PI) % 180 + 180) % 180;
      if (![0, 60, 90, 120, 180].some(allowed => Math.abs(angle - allowed) < .5)) bad.push(`${line.id}: ${angle.toFixed(1)}°`);
      if (Math.abs(angle - 60) < .5 || Math.abs(angle - 120) < .5) slanted++;
    }
    for (let k = 1; k + 1 < points.length; k++) {
      const ax = points[k].x - points[k - 1].x, ay = points[k].y - points[k - 1].y, bx = points[k + 1].x - points[k].x, by = points[k + 1].y - points[k].y;
      turns++;
      if (Math.abs((ax * bx + ay * by) / Math.hypot(ax, ay) / Math.hypot(bx, by)) < .05) right++;
    }
  }
  assert.deepEqual(bad, [], `${sample.name}: csak 0° / 60° / 90° / 120°-os szakasz`);
  assert.equal(right, 0, `${sample.name}: nincs derékszögű fordulás (${turns} fordulásból)`);
  assert.ok(slanted > 0, `${sample.name}: van ferde szakasz`);
}
// Oldalközép és rövid közös törzs (docs/oldal-kozep-torzs-plan.md): a vég a doboz oldalának közepén (ha ugyanazon az
// oldalon befutó is van, az induló az oldal harmadánál); a célba befutó vonalak egy pontban érnek a ≤ 100 hosszú törzsbe.
const {lineBundles, bundleShape, bundleLook, routedPath, orthoBox} = await import("../../Public/geometry.js");
function routeSheet(nodes, edges) {
  const index = new Map(nodes.map(node => [node.id, node])), bundles = lineBundles(edges, index);
  const request = {all: true, boxes: nodes.map(n => ({id: n.id, x: n.position.x, y: n.position.y, w: n.width, h: n.height})),
    lines: edges.map(edge => {
      const end = id => ({node: id, x: index.get(id).position.x, y: index.get(id).position.y}), bundle = bundles.get(edge.id);
      const line = {id: edge.id, s: end(edge.source), t: end(edge.target.node), width: 2, circuit: true, heads: [false, true], look: bundleLook(edge)};
      if (bundle?.tail) line.tail = bundle.key; else if (bundle) line.bundle = bundle.key;
      return line;
    })};
  const result = layoutTask("route", request);
  for (const edge of edges) Object.assign(edge, {via: result.via[edge.id], viaAt: result.at[edge.id], cuts: result.cuts[edge.id]});
  const drawn = new Map(edges.map(edge => {
    const s = index.get(edge.source), t = index.get(edge.target.node);
    const r = routedPath(edge, orthoBox(s, s.position), orthoBox(t, t.position));
    return [edge.id, [r.from, ...r.points, r.to]];
  }));
  return {index, bundles: lineBundles(edges, index), drawn};
}
const node = (id, x, y, w = 140, h = 60) => ({id, type: "box", text: id, shape: "rectangle", position: {x, y}, width: w, height: h});
const link = (id, source, target, extra = {}) => ({id, source, target: {node: target}, type: "circuit", appearance: "plain", endArrow: true, ...extra});
const near = (p, x, y) => Math.abs(p.x - x) < .6 && Math.abs(p.y - y) < .6;
{
  const edges = [link("at", "a", "t"), link("bt", "b", "t"), link("ct", "c", "t"), link("dt", "d", "t"), link("te", "t", "e")];
  const {index, bundles, drawn} = routeSheet([node("t", 400, 0), node("a", -200, -260), node("b", -200, -60), node("c", -200, 200), node("d", 420, 400), node("e", 900, -200)], edges);
  const sides = [[470, 0], [330, 0], [400, 30], [400, -30]];
  for (const edge of edges) {
    const path = drawn.get(edge.id), end = edge.source === "t" ? path[0] : path.at(-1);
    assert.ok(sides.some(([x, y]) => near(end, x, y)), `${edge.id}: a vég a doboz oldalának közepén (${end.x}, ${end.y})`);
  }
  assert.ok(bundles.get("at")?.tail && bundles.get("bt")?.tail && bundles.get("at").key === bundles.get("bt").key, "a befutó Circuit vonalak egy rövid törzs csoportja");
  const members = edges.filter(edge => bundles.get(edge.id)?.key === bundles.get("at").key).map(edge => ({edge, atSource: false}));
  const shape = bundleShape(members, index), branches = [...shape.trunks];
  assert.ok(branches.length >= 1, "a törzset egy vonal rajzolja, a többi csak az ágát");
  for (const [id, branch] of branches) {
    const merge = branch.path[0], end = drawn.get(id).at(-1), gap = Math.hypot(merge.x - end.x, merge.y - end.y);
    const square = Math.abs(merge.x - end.x) < .6 || Math.abs(merge.y - end.y) < .6;
    assert.ok(square && gap > 0 && gap <= 100.6, `${id}: az ág az oldal közepével szemben, legfeljebb 100-ra a doboztól ér a törzsbe (${gap})`);
  }
  const top = edges.filter(edge => near(drawn.get(edge.id).at(-1), 400, -30));
  const merges = new Set(branches.filter(([id]) => top.some(edge => edge.id === id)).map(([, branch]) => Math.round(branch.path[0].y)));
  assert.ok(merges.size <= 1, "a tető ágai egy pontban érnek a törzsbe");
}
{
  const edges = [link("at", "a", "t"), link("tb", "t", "b")];
  const {drawn} = routeSheet([node("t", 400, 0, 140, 200), node("a", -200, -60), node("b", -200, 70)], edges);
  assert.ok(near(drawn.get("at").at(-1), 330, 0), "befutó: a bal oldal közepén");
  assert.ok(near(drawn.get("tb")[0], 330, 100 / 3), "induló ugyanazon az oldalon: az oldal harmadánál");
}
passed(`Passed circuit-core (${cases.length} lap, derékszög nélkül).`);
