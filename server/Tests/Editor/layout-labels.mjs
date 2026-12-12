// A vonalfeliratok helyigénye a böngészős rendezésben (docs/kliens-vezetes-circuit-plan.md 8.; arrange-core.js `labels`):
// a feliratos vonal két doboza között a felirat (+48) is elfér; vízszintes felirat függőleges vonalon csak a magasságát
// kéri. Node 22+.
import {assert, passed} from "./soft-assert.mjs";

const {arrangeRequest} = await import("../../Public/arrange-core.js");

const box = (id, x, y) => ({id, type: "box", text: id, shape: "rectangle", pos: {x, y}, w: 140, h: 60});
const sheet = {nodes: [box("a", 0, 0), box("b", 0, 200), box("c", 300, 200)],
  edges: [{id: "e1", source: "a", target: {node: "b"}}, {id: "e2", source: "a", target: {node: "c"}}]};
const gap = labels => { const r = arrangeRequest({sheet, layout: "down", labels}).boxes; return r.b[1] - r.a[1] - 60; };
assert.equal(gap(undefined), 80, "felirat nélkül a szintek közti rés 80");
assert.equal(gap({"a>b": [220, 18, 1]}), 268, "vonalban álló felirat: a rés a felirat hossza + 48");
assert.equal(gap({"a>b": [220, 18, 2]}), 80, "vízszintes felirat függőleges vonalon: a magassága elfér a 80-ban");
const right = arrangeRequest({sheet, layout: "right", labels: {"a>c": [300, 18, 0]}}).boxes;
assert.ok(right.c[0] - right.a[0] - 140 >= 348, "jobbra: a vonal fölötti felirat a szintek közt elfér");

passed("Passed layout-labels (rendezés felirattal).");
