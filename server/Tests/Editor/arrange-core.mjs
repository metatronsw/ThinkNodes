// A dobozok rendezése a böngészőben (Public/arrange-core.js: arrangeRequest) pontosan egyezzen a szerverével
// (`/api/arrange`: SheetRequests.swift ArrangeRequest.answer, McpStyle.swift Worksheet.arrange, McpOutline.swift Outline).
// Az elvárt eredmény: Tests/Fixtures/arrange-core.json – a Swift megvalósításból rögzített kérések és válaszok.
// Futtatás a server/ mappából (vagy bárhonnan), Node 22+.
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync} from "node:fs";

const {arrangeRequest, arrangeLayouts} = await import("../../Public/arrange-core.js");

const cases = JSON.parse(readFileSync(new URL("../Fixtures/arrange-core.json", import.meta.url), "utf8"));
const tolerance = 0.011;
const sameKeys = (a, b) => JSON.stringify(Object.keys(a).sort()) === JSON.stringify(Object.keys(b).sort());
const near = (a, b) => Array.isArray(a) && Array.isArray(b) && a.length === b.length && a.every((value, n) => Math.abs(value - b[n]) <= tolerance);

// Az első eltérés szövege, vagy null, ha a két válasz egyezik.
function difference(got, expected) {
  if (!got) return "nincs válasz";
  if (!sameKeys(got.boxes, expected.boxes)) {
    const missing = Object.keys(expected.boxes).filter(id => !(id in got.boxes)), extra = Object.keys(got.boxes).filter(id => !(id in expected.boxes));
    return "más dobozok: hiányzik [" + missing.join(", ") + "], többlet [" + extra.join(", ") + "]";
  }
  for (const id of Object.keys(expected.boxes)) {
    if (!near(got.boxes[id], expected.boxes[id])) return "doboz " + id + ": kapott " + JSON.stringify(got.boxes[id]) + ", várt " + JSON.stringify(expected.boxes[id]);
  }
  if (!sameKeys(got.ends, expected.ends)) return "más vonalvégek: kapott [" + Object.keys(got.ends).join(", ") + "], várt [" + Object.keys(expected.ends).join(", ") + "]";
  for (const id of Object.keys(expected.ends)) {
    if (!sameKeys(got.ends[id], expected.ends[id])) return "vonal " + id + ": más végek";
    for (const end of Object.keys(expected.ends[id])) {
      if (!near(got.ends[id][end], expected.ends[id][end])) return "vonal " + id + " (" + end + "): kapott " + JSON.stringify(got.ends[id][end]) + ", várt " + JSON.stringify(expected.ends[id][end]);
    }
  }
  return null;
}

for (const {name, request, response} of cases) {
  const problem = difference(arrangeRequest(request), response);
  console.log((problem ? "✘ " : "✓ ") + name + (problem ? ": " + problem : " (" + Object.keys(response.boxes).length + " doboz)"));
  assert.ok(!problem, name + ": " + problem);
}

assert.deepStrictEqual(arrangeLayouts, ["down", "right", "grid", "radial", "playful", "layered"], "az elrendezések a Swift sorrendjében");
assert.deepStrictEqual(arrangeRequest({...cases[0].request, layout: "nincs-ilyen"}), {boxes: {}, ends: {}}, "ismeretlen elrendezés: üres válasz");
// A folyamatjelzés a végére ér, a megszakítás null-t ad.
let last = null;
arrangeRequest(cases[0].request, {progress: (done, total) => { last = [done, total]; }});
assert.ok(last && last[0] === last[1] && last[1] > 0, "a folyamatjelzés a végén teljes: " + JSON.stringify(last));
assert.strictEqual(arrangeRequest(cases[0].request, {cancelled: () => true}), null, "megszakítva nincs eredmény");

passed("Passed arrange-core parity (" + cases.length + " cases).");
