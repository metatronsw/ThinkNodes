// A vonalfeliratok helyigénye a böngészős vezetésben és rendezésben (docs/kliens-vezetes-circuit-plan.md 8.):
// - rendezés (arrange-core.js `labels`): a feliratos vonal két doboza között a felirat (+48) is elfér; vízszintes
//   felirat függőleges vonalon csak a magasságát kéri;
// - vezetés (route-core.js vonal `label`): a feliratos vonal leghosszabb szakasza mellett kevesebb szomszéd fut túl közel.
// A Swift-megvalósításban nincs párja (a rögzített esetekben nincs felirat; ott az egyezés változatlan). Node 22+.
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync} from "node:fs";

const {arrangeRequest} = await import("../../Public/arrange-core.js");
const {routeLinesRequest} = await import("../../Public/route-core.js");
const {orthoRoute} = await import("../../Public/geometry.js");

const box = (id, x, y) => ({id, type: "box", text: id, shape: "rectangle", pos: {x, y}, w: 140, h: 60});
const sheet = {nodes: [box("a", 0, 0), box("b", 0, 200), box("c", 300, 200)],
  edges: [{id: "e1", source: "a", target: {node: "b"}}, {id: "e2", source: "a", target: {node: "c"}}]};
const gap = labels => { const r = arrangeRequest({sheet, layout: "down", labels}).boxes; return r.b[1] - r.a[1] - 60; };
assert.equal(gap(undefined), 80, "felirat nélkül a szintek közti rés 80");
assert.equal(gap({"a>b": [220, 18, 1]}), 268, "vonalban álló felirat: a rés a felirat hossza + 48");
assert.equal(gap({"a>b": [220, 18, 2]}), 80, "vízszintes felirat függőleges vonalon: a magassága elfér a 80-ban");
const right = arrangeRequest({sheet, layout: "right", labels: {"a>c": [300, 18, 0]}}).boxes;
assert.ok(right.c[0] - right.a[0] - 140 >= 348, "jobbra: a vonal fölötti felirat a szintek közt elfér");

const cases = JSON.parse(readFileSync(new URL("../Fixtures/route-core.json", import.meta.url), "utf8"));
function crowded(sample, label) {
  const request = structuredClone(sample.request);
  request.lines.forEach((line, k) => { if (label && k % 3 === 0) line.label = label; });
  const result = routeLinesRequest(request);
  const sizes = new Map(request.boxes.map(b => [b.id, b]));
  const end = raw => { const h = raw.node != null ? sizes.get(raw.node) : null; return !h || h.dot || raw.pinned ? {x: raw.x, y: raw.y, w: 0, h: 0} : {x: h.x, y: h.y, w: h.w / 2, h: h.h / 2}; };
  const segments = new Map();
  for (const line of request.lines) {
    if ((result.cleared ?? []).includes(line.id)) continue;
    const r = orthoRoute(end(line.s), end(line.t), result.via?.[line.id] ?? line.via ?? [], result.at?.[line.id] ?? line.at ?? null);
    const p = [r.from, ...r.points, r.to];
    segments.set(line.id, {list: p.slice(1).map((q, k) => [p[k], q]), bundle: line.bundle});
  }
  let close = 0;
  request.lines.forEach((line, k) => {
    const own = segments.get(line.id);
    if (k % 3 || !own) return;
    const length = ([a, b]) => Math.hypot(b.x - a.x, b.y - a.y);
    const [a, b] = own.list.reduce((best, item) => length(item) > length(best) ? item : best);
    const level = Math.abs(a.y - b.y) < .01;
    for (const [id, other] of segments) {
      if (id === line.id || (own.bundle && other.bundle === own.bundle)) continue;
      if (other.list.some(([c, d]) => (level ? Math.abs(c.y - d.y) < .01 : Math.abs(c.x - d.x) < .01)
        && (level ? Math.min(Math.max(a.x, b.x), Math.max(c.x, d.x)) - Math.max(Math.min(a.x, b.x), Math.min(c.x, d.x))
          : Math.min(Math.max(a.y, b.y), Math.max(c.y, d.y)) - Math.max(Math.min(a.y, b.y), Math.min(c.y, d.y))) >= 40
        && (level ? Math.abs(c.y - a.y) : Math.abs(c.x - a.x)) < 16)) { close++; return; }
    }
  });
  return close;
}
for (const name of ["szort-kicsi", "szort-nagy"]) {
  const sample = cases.find(item => item.name === name);
  const without = crowded(sample, null), withLabel = crowded(sample, [80, 18, 1]);
  assert.ok(withLabel < without, `${name}: a feliratos szakasz mellett kevesebb a túl közeli szomszéd (${without} → ${withLabel})`);
}
passed("Passed layout-labels (rendezés és vezetés felirattal).");
