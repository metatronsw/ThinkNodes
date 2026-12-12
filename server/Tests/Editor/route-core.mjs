// A böngészőben futó vonalvezetés (Public/route-core.js) pontosan azt adja, amit a szerver (LineRouting.swift,
// RouteRoutes.swift RouteLinesRequest.answer): a Tests/Fixtures/route-core.json a Swift-megvalósítás rögzített válaszai
// ({name, request, response}). Futtatás a server/ mappából (vagy bárhonnan), Node 22+.
import {readFileSync} from "node:fs";
import {performance} from "node:perf_hooks";

const {routeLinesRequest} = await import("../../Public/route-core.js");
const cases = JSON.parse(readFileSync(new URL("../Fixtures/route-core.json", import.meta.url), "utf8"));
const tolerance = 0.011;

const brief = value => { const text = JSON.stringify(value); return text === undefined ? "nincs" : text.length > 400 ? text.slice(0, 400) + "…" : text; };
const sameNumbers = (a, b) => {
  if (Array.isArray(a) && Array.isArray(b)) return a.length === b.length && a.every((item, k) => sameNumbers(item, b[k]));
  return typeof a === "number" && typeof b === "number" && Math.abs(a - b) <= tolerance;
};

// Az első eltérés szövege (vagy null): a `via`, `at`, `hops` kulcsai és számai, a listák rendezve.
function difference(got, expected) {
  for (const field of ["via", "at", "hops"]) {
    const a = got[field] ?? {}, b = expected[field] ?? {};
    const ids = [...new Set([...Object.keys(b), ...Object.keys(a)])].sort();
    for (const id of ids) {
      if (!(id in a)) return field + "[" + id + "]: hiányzik; várt: " + brief(b[id]);
      if (!(id in b)) return field + "[" + id + "]: fölösleges; kapott: " + brief(a[id]);
      if (!sameNumbers(a[id], b[id])) return field + "[" + id + "]: kapott: " + brief(a[id]) + "; várt: " + brief(b[id]);
    }
  }
  for (const field of ["cleared", "blocked", "unfinished"]) {
    const a = [...(got[field] ?? [])].sort(), b = [...(expected[field] ?? [])].sort();
    if (a.length !== b.length || a.some((id, k) => id !== b[k])) return field + ": kapott: " + brief(a) + "; várt: " + brief(b);
  }
  return null;
}

let failed = 0;
for (const {name, request, response} of cases) {
  const started = performance.now();
  let got, error = null;
  try { got = routeLinesRequest(request); } catch (thrown) { error = String(thrown?.stack ?? thrown); }
  const time = (performance.now() - started).toFixed(0) + " ms";
  const wrong = error ?? difference(got, response);
  const size = request.boxes.length + " doboz, " + request.lines.length + " vonal, " + Object.keys(response.via).length + " újravezetve";
  if (wrong) { failed += 1; console.error("✘ " + name + " (" + size + ", " + time + "): " + wrong); }
  else console.log("✔ " + name + " (" + size + ", " + time + ")");
}
if (failed) {
  console.error("Failed route-core parity (" + failed + " / " + cases.length + " cases).");
  process.exit(1);
}
console.log("Passed route-core parity (" + cases.length + " cases).");
