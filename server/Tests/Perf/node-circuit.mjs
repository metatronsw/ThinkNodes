// A Circuit vezetés ideje Node-ban (böngésző nélkül): a route-core.json lapjai Circuit vonalakkal, és egy generált nagy
// lap (rács, befutó csomópontokkal a rövid közös törzshöz). Fázisonként: vezetés (route-core.js) és ferdítés
// (circuit-core.js). Futtatás: node Tests/Perf/node-circuit.mjs [--big N] [--runs K] [--only név]
import {readFileSync} from "node:fs";
import {performance} from "node:perf_hooks";

const {routeLinesRequest} = await import("../../Public/route-core.js");
const {finishCircuit} = await import("../../Public/circuit-core.js");

const args = process.argv.slice(2), option = (name, fallback) => {
  const at = args.indexOf(name);
  return at >= 0 ? args[at + 1] : fallback;
};
const runs = Number(option("--runs", 3)), side = Number(option("--big", 32)), only = option("--only", null);

// Circuit kérés: a forrás-köteg marad, a többi vonal a célnál rövid törzs csoport (`tail`), mint a szerkesztőben.
function circuitRequest(request) {
  const copy = structuredClone(request);
  for (const line of copy.lines) {
    line.circuit = true; line.heads = [false, true]; line.look = "/0/plain//e";
    if (line.bundle && !line.bundle.startsWith(line.s.node + "|")) delete line.bundle;
    if (!line.bundle && line.t.node != null) line.tail = line.t.node + "|" + line.look + "|tail";
  }
  return copy;
}

// Rács: side × side doboz, minden dobozból 1–2 vonal egy legfeljebb 3 cellányira lévőbe; minden 20. doboz 6 befutót kap.
function bigRequest(size) {
  let seed = 7;
  const random = () => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648;
  const boxes = [], lines = [];
  for (let r = 0; r < size; r++) for (let c = 0; c < size; c++) {
    boxes.push({id: "b" + r + "_" + c, x: c * 320 + (random() - .5) * 60, y: r * 230 + (random() - .5) * 40, w: 160, h: 70});
  }
  const at = (r, c) => boxes[r * size + c], end = box => ({node: box.id, x: box.x, y: box.y});
  const link = (a, b) => { if (a !== b) lines.push({id: "e" + lines.length, s: end(a), t: end(b), width: 2}); };
  for (let r = 0; r < size; r++) for (let c = 0; c < size; c++) {
    const count = 1 + (random() < .4 ? 1 : 0);
    for (let k = 0; k < count; k++) {
      const rr = Math.min(size - 1, Math.max(0, r + Math.round((random() - .5) * 6))), cc = Math.min(size - 1, Math.max(0, c + Math.round((random() - .5) * 6)));
      link(at(r, c), at(rr, cc));
    }
    if ((r * size + c) % 20 === 0) for (let k = 0; k < 6; k++) {
      const rr = Math.min(size - 1, Math.max(0, r + Math.round((random() - .5) * 8))), cc = Math.min(size - 1, Math.max(0, c + Math.round((random() - .5) * 8)));
      link(at(rr, cc), at(r, c));
    }
  }
  return {all: true, boxes, lines};
}

const cases = JSON.parse(readFileSync(new URL("../Fixtures/route-core.json", import.meta.url), "utf8"))
  .filter(item => item.request.all).map(item => ({name: item.name, request: circuitRequest(item.request)}));
if (side > 0) cases.push({name: `nagy-${side}x${side}`, request: circuitRequest(bigRequest(side))});

const median = values => [...values].sort((a, b) => a - b)[values.length >> 1];
for (const {name, request} of cases) {
  if (only && name !== only) continue;
  const route = [], finish = [];
  let check = "";
  for (let k = 0; k < runs; k++) {
    const input = structuredClone(request);
    let started = performance.now();
    const routed = routeLinesRequest(input);
    route.push(performance.now() - started);
    started = performance.now();
    const done = finishCircuit(input, routed);
    finish.push(performance.now() - started);
    check = Object.keys(done.cuts ?? {}).length + " ferdített";
  }
  console.log(`${name.padEnd(16)} ${String(request.boxes.length).padStart(5)} doboz ${String(request.lines.length).padStart(5)} vonal  vezetés ${median(route).toFixed(0).padStart(6)} ms  ferdítés ${median(finish).toFixed(0).padStart(5)} ms  (${check})`);
}
