// Vizuális próba a vonalvezetéshez: a projects/test/vizualis lapjai (Tests/Perf/make-vizualis.py) a szerkesztőben.
// Laponként: megnyitás, várakozás a vezetés végéig (a mentett lapon minden Circuit vonalnak van útja), kép
// (<kimenet>/<lap>.png), és gépi ellenőrzés a mentett lapon, a rajzolóval azonos geometriával (geometry.js):
//   - Circuit vonalon csak 0° / 60° / 90° / 120°-os szakasz, derékszögű fordulás nincs;
//   - a vég az oldal közepén (± a kinézetek és az induló hely eltolása) – a kivételek (szabad hely, horgony, kézi út,
//     csomópont) nélkül;
//   - a vonal nem fut át más dobozon (a saját végei és azok konténerei kivételével);
//   - rövid közös törzs: a csoport ágai nem keresztezik egymást; legfeljebb 100-ra a doboztól érnek a törzsbe (ha egy
//     ág a keresztezés elkerülésére korábban csatlakozik, vagy L alakú, ezt csak jelzi);
//   - a vonal soha nem csatlakozik ferdén: minden vége vízszintes vagy függőleges egyenes, nyilas végen legalább 50,
//     nyíl nélkül 12 (route-core.js `endStraight`; szűk helyen kevesebb lehet: ezt csak jelzi), de mindenképp legalább
//     a szűk egyenes (nyílhegy + 4, illetve 6) – a szabad helyre, horgonyra kötött, kézi és csomóponti vég kivétel;
//   - közös szakaszon (amelyen más vonal is fut) nincs híd;
//   - ugyanannak a doboznak ugyanarra az oldalára befutó, különböző törzsű vonalak a doboz előtt (150-en belül) nem
//     keresztezik egymást, ha a két törzs forrásai az oldal mentén nem keverednek (az egyik mind a másik egyik
//     oldalán van: a hely a forrás felőli oldalon); keveredő forrásoknál a keresztezés elkerülhetetlen;
//   - nincs JavaScript-hiba, az üzenetsáv üres.
// A szerver tesztmódban fusson (bejelentkezés: server/run.sh --port:8888 --test). Futtatás a server/ mappából:
//   node Tests/Perf/chrome-vizualis.mjs [--out mappa] [lap ...]      (alap: minden lap, kimenet: /tmp/vizualis)
import {launch, sleep, openEditor} from "./chrome.mjs";
import {readFileSync, writeFileSync, mkdirSync, readdirSync} from "node:fs";
import {execFileSync} from "node:child_process";
import {fileURLToPath} from "node:url";
import path from "node:path";

const here = path.dirname(fileURLToPath(import.meta.url));
const folder = path.join(here, "..", "..", "..", "projects", "test", "vizualis");
const {lineBundles, routedPath, orthoBox, placedBox, arrowLength, edgePaint} = await import("../../Public/geometry.js");
const {decodeWorksheet} = await import("../../Public/worksheet-json.js");
const {endStraight} = await import("../../Public/route-core.js");

const args = process.argv.slice(2);
const outAt = args.indexOf("--out"), out = outAt >= 0 ? args.splice(outAt, 2)[1] : "/tmp/vizualis";
const pages = args.length ? args : readdirSync(folder).filter(name => name.endsWith(".thnode")).map(name => name.slice(0, -7)).sort();
mkdirSync(out, {recursive: true});
// A lapok vezetetlen állapotból indulnak.
execFileSync("python3", [path.join(here, "make-vizualis.py")], {stdio: "ignore"});

const spacing = 12;
function check(stored) {
  const {nodes, edges} = decodeWorksheet(stored);
  const byID = new Map(nodes.map(node => [node.id, node])), problems = [];
  const rect = node => ({x0: node.position.x - node.width / 2, y0: node.position.y - node.height / 2, x1: node.position.x + node.width / 2, y1: node.position.y + node.height / 2});
  const ancestors = id => { const out = new Set(); let current = byID.get(id)?.parent, depth = 0; while (current && depth++ < 32) { out.add(current); current = byID.get(current)?.parent; } return out; };
  const drawn = new Map();
  let circuits = 0, unrouted = 0;
  const short = [];
  for (const edge of edges) {
    if (edge.type !== "circuit") continue;
    circuits++;
    const s = byID.get(edge.source), t = byID.get(edge.target.node);
    if (!s || !t || s === t) continue;
    if (!edge.via?.length) unrouted++;
    const end = (node, at) => at ? orthoBox(placedBox(node, at), placedBox(node, at).position) : orthoBox(node, node.position);
    const r = routedPath(edge, end(s, edge.sourceAt), end(t, edge.target.at));
    const points = [r.from, ...r.points, r.to];
    drawn.set(edge.id, points);
    // Szögek és fordulások.
    let last = null;
    for (let k = 0; k + 1 < points.length; k++) {
      const dx = points[k + 1].x - points[k].x, dy = points[k + 1].y - points[k].y;
      if (Math.hypot(dx, dy) < .05) continue;
      const angle = Math.atan2(dy, dx) * 180 / Math.PI, folded = ((Math.round(angle) % 180) + 180) % 180;
      if (![0, 60, 90, 120].some(a => Math.abs(folded - a) <= 1)) problems.push(`${edge.id}: ${folded}°-os szakasz`);
      if (last !== null) { let turn = Math.abs(angle - last) % 360; if (turn > 180) turn = 360 - turn; if (Math.abs(turn - 90) < 2) problems.push(`${edge.id}: derékszögű fordulás (${Math.round(points[k].x)}, ${Math.round(points[k].y)})`); }
      last = angle;
    }
    // A végek helye az oldalon.
    const manual = edge.route === "manual";
    for (const [node, point, next, free] of [[s, points[0], points[1], !!edge.sourceAt || !!edge.sourceAnchor], [t, points.at(-1), points.at(-2), !!edge.target.at || !!edge.target.anchor]]) {
      if (manual || free || node.type === "junction" || !next) continue;
      const level = Math.abs(point.x - next.x) > Math.abs(point.y - next.y);
      const side = level ? node.height : node.width, offset = level ? point.y - node.position.y : point.x - node.position.x;
      if (Math.abs(offset) > side / 6 + 3 * spacing + .6) problems.push(`${edge.id}: a vég nem az oldal közepén (${node.id}, eltérés ${Math.round(offset)})`);
    }
    // Egyenes vég: vízszintes vagy függőleges, legalább a szűk egyenes; a kívánt (50 / 12) alatt csak jelzés.
    const head = arrowLength(edgePaint(edge).width);
    for (const [on, a, b, node, free] of [[edge.startArrow, points[0], points[1], s, !!edge.sourceAt || !!edge.sourceAnchor],
      [edge.endArrow ?? true, points.at(-1), points.at(-2), t, !!edge.target.at || !!edge.target.anchor]]) {
      if (!b || manual || free || node.type === "junction") continue;
      const run = Math.hypot(a.x - b.x, a.y - b.y), {run: want, tight} = endStraight(on ? head : 0);
      const square = Math.abs(a.x - b.x) < .5 || Math.abs(a.y - b.y) < .5;
      if (!square || run < tight - .6) problems.push(`${edge.id}: ferdén vagy túl röviden csatlakozik (${node.id}, ${Math.round(run)} egyenes)`);
      else if (run < want - .6) short.push(`${edge.id} ${Math.round(run)}`);
    }
    // Más doboz keresztezése.
    const skip = new Set([s.id, t.id, ...ancestors(s.id), ...ancestors(t.id)]);
    for (const other of nodes) {
      if (skip.has(other.id) || other.type === "junction") continue;
      const o = rect(other);
      for (let k = 0; k + 1 < points.length; k++) {
        const a = points[k], b = points[k + 1];
        // Szakasz és téglalap (2 képpont beljebb) metszése, mintavétellel.
        const steps = Math.max(2, Math.ceil(Math.hypot(b.x - a.x, b.y - a.y) / 4));
        let hit = false;
        for (let i = 0; i <= steps && !hit; i++) {
          const x = a.x + (b.x - a.x) * i / steps, y = a.y + (b.y - a.y) * i / steps;
          hit = x > o.x0 + 2 && x < o.x1 - 2 && y > o.y0 + 2 && y < o.y1 - 2;
        }
        if (hit) { problems.push(`${edge.id}: átfut a(z) ${other.id} dobozon`); break; }
      }
    }
  }
  // Rövid közös törzs: csoportonként (rövid törzs jel + közös végpont) a tagok merőleges befutása (a végtől visszafelé,
  // amíg az út az oldalra merőleges egyenesen marad). Egy tag egyenesen is érkezhet messziről (a többi erre fut rá),
  // de a második leghosszabb befutás – ahol a második ág már a törzsön fut – legfeljebb 50.
  const groups = new Map();
  for (const [id, bundle] of lineBundles(edges, byID)) {
    const points = drawn.get(id);
    if (!bundle.tail || !points) continue;
    const end = points.at(-1), key = bundle.key + "|" + Math.round(end.x) + "," + Math.round(end.y);
    (groups.get(key) ?? groups.set(key, []).get(key)).push([id, points]);
  }
  let trunks = 0;
  for (const members of groups.values()) {
    if (members.length < 2) continue;
    trunks++;
    const runs = members.map(([id, points]) => {
      const end = points.at(-1), before = points.at(-2);
      const level = Math.abs(end.x - before.x) > Math.abs(end.y - before.y);
      let k = points.length - 2;
      while (k > 0 && (level ? Math.abs(points[k - 1].y - end.y) < .6 : Math.abs(points[k - 1].x - end.x) < .6)) k--;
      return [id, Math.hypot(points[k].x - end.x, points[k].y - end.y), points.length];
    }).sort((a, b) => b[1] - a[1]);
    // Egyetlen sarkú (L alakú) ág: a sarka a forrásdobozhoz kötött, a 60°-os ferde szakasz nem mindig ér el a törzs
    // elejéig – ezt csak jelzi.
    if (runs[1][1] > 100.6) short.push(`${runs[1][0]} ${runs[1][2] <= 4 ? "L alakú ág, " : ""}${Math.round(runs[1][1])} hosszú törzs`);
  }
  // Híd közös szakaszon: a híd pontján egy másik vonal is ugyanabban az irányban fut.
  const along = (points, p) => {
    for (let k = 0; k + 1 < points.length; k++) {
      const a = points[k], b = points[k + 1], length = Math.hypot(b.x - a.x, b.y - a.y);
      if (length < .05) continue;
      const ux = (b.x - a.x) / length, uy = (b.y - a.y) / length, t = (p.x - a.x) * ux + (p.y - a.y) * uy;
      if (t > -.5 && t < length + .5 && Math.abs((p.x - a.x) * uy - (p.y - a.y) * ux) < .75) return {ux, uy};
    }
    return null;
  };
  for (const edge of edges) {
    const points = drawn.get(edge.id);
    if (!points || !edge.hops?.length) continue;
    for (const [x, y] of edge.hops) {
      const own = along(points, {x, y});
      if (!own) continue;
      for (const [other, path] of drawn) {
        if (other === edge.id) continue;
        const theirs = along(path, {x, y});
        if (theirs && Math.abs(own.ux * theirs.uy - own.uy * theirs.ux) < .02) { problems.push(`${edge.id}: híd a(z) ${other} vonallal közös szakaszon (${Math.round(x)}, ${Math.round(y)})`); break; }
      }
    }
  }
  // Keresztezés a cél előtt: egy oldalra befutó, különböző törzsű (vagy törzs nélküli) vonalpárok.
  const crossAt = (p, q) => {
    for (let i = 0; i + 1 < p.length; i++) for (let j = 0; j + 1 < q.length; j++) {
      const [a, b, c, d] = [p[i], p[i + 1], q[j], q[j + 1]];
      const den = (b.x - a.x) * (d.y - c.y) - (b.y - a.y) * (d.x - c.x);
      if (Math.abs(den) < 1e-9) continue;
      const t = ((c.x - a.x) * (d.y - c.y) - (c.y - a.y) * (d.x - c.x)) / den, u = ((c.x - a.x) * (b.y - a.y) - (c.y - a.y) * (b.x - a.x)) / den;
      if (t > .001 && t < .999 && u > .001 && u < .999) return {x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t};
    }
    return null;
  };
  const bundles = lineBundles(edges, byID), arriving = new Map();
  for (const edge of edges) {
    const points = drawn.get(edge.id), t = byID.get(edge.target.node);
    if (!points || !t || edge.target.at || edge.target.anchor || edge.route === "manual") continue;
    const end = points.at(-1), r = rect(t);
    const side = Math.abs(end.x - r.x1) < .6 ? "r" : Math.abs(end.x - r.x0) < .6 ? "l" : Math.abs(end.y - r.y1) < .6 ? "b" : Math.abs(end.y - r.y0) < .6 ? "t" : null;
    if (!side) continue;
    const key = t.id + "|" + side;
    const s = byID.get(edge.source), from = s ? (side === "l" || side === "r" ? s.position.y : s.position.x) : 0;
    (arriving.get(key) ?? arriving.set(key, []).get(key)).push({edge, points, group: bundles.get(edge.id)?.key ?? edge.id, r, from});
  }
  for (const list of arriving.values()) for (let i = 0; i < list.length; i++) for (let j = i + 1; j < list.length; j++) {
    const a = list[i], b = list[j];
    if (a.edge.source === b.edge.source) continue;
    if (a.group === b.group) {
      const hit = crossAt(a.points, b.points);
      if (hit) problems.push(`${a.edge.id} és ${b.edge.id}: egy törzsbe futnak, de keresztezik egymást (${Math.round(hit.x)}, ${Math.round(hit.y)})`);
      continue;
    }
    const range = group => { const all = list.filter(item => item.group === group).map(item => item.from); return [Math.min(...all), Math.max(...all)]; };
    const [a0, a1] = range(a.group), [b0, b1] = range(b.group);
    if (!(a1 < b0 || b1 < a0)) continue;
    const hit = crossAt(a.points, b.points), r = a.r;
    if (hit && hit.x > r.x0 - 150 && hit.x < r.x1 + 150 && hit.y > r.y0 - 150 && hit.y < r.y1 + 150)
      problems.push(`${a.edge.id} és ${b.edge.id}: keresztezik egymást a(z) ${a.edge.target.node} előtt (${Math.round(hit.x)}, ${Math.round(hit.y)})`);
  }
  return {circuits, unrouted, trunks, problems, short};
}

const chrome = await launch({width: 1800, height: 1150});
const {js, listeners, send} = chrome;
let errors = [];
listeners.push(m => {
  if (m.method === "Runtime.exceptionThrown") errors.push(m.params.exceptionDetails?.exception?.description ?? m.params.exceptionDetails?.text);
  if (m.method === "Log.entryAdded" && m.params.entry.level === "error" && !/favicon|ERR_CONNECTION_REFUSED/.test(m.params.entry.text)) errors.push(m.params.entry.text);
});
const watchdog = setTimeout(() => { console.log("IDŐTÚLLÉPÉS"); chrome.close(); process.exit(2); }, 60000 * pages.length);
let failed = 0;
try {
  await send("Runtime.enable"); await send("Log.enable");
  for (const page of pages) {
    errors = [];
    const file = path.join(folder, page + ".thnode"), started = Date.now();
    await openEditor(chrome, "test/vizualis/" + page, "", 1500);
    // A vezetés vége: minden (nem kézi) Circuit vonalnak van útja a mentett lapon, és az üzenetsáv üres.
    let stored = null, status = "";
    for (let k = 0; k < 60; k++) {
      await sleep(500);
      stored = JSON.parse(readFileSync(file, "utf8"));
      status = await js("document.querySelector('.canvas-status')?.textContent?.trim() ?? ''");
      const waiting = stored.edges.filter(edge => edge.type === "circuit" && edge.route !== "manual" && edge.source !== edge.target?.node && !edge.via?.length && !edge.cuts);
      if (!waiting.length && !status) break;
    }
    await sleep(1200);
    stored = JSON.parse(readFileSync(file, "utf8"));
    const shot = await send("Page.captureScreenshot", {format: "png"});
    writeFileSync(path.join(out, page + ".png"), Buffer.from(shot.result.data, "base64"));
    const result = check(stored);
    const bad = result.problems.length + errors.length + (result.unrouted ? 1 : 0);
    if (bad) failed++;
    console.log(`${bad ? "✘" : "✔"} ${page.padEnd(10)} ${String(result.circuits).padStart(3)} Circuit, ${result.trunks} rövid törzs, ${((Date.now() - started) / 1000).toFixed(1)} s` +
      (status ? `, üzenetsáv: ${status}` : "") + (result.unrouted ? `, ${result.unrouted} vezetetlen` : ""));
    if (result.short.length) console.log(`    jelzés (egyenes vég a kívánt alatt, hosszabb törzs): ${result.short.slice(0, 10).join(", ")}${result.short.length > 10 ? ` … (${result.short.length})` : ""}`);
    for (const problem of result.problems.slice(0, 12)) console.log("    " + problem);
    if (result.problems.length > 12) console.log(`    … és még ${result.problems.length - 12}`);
    for (const error of errors.slice(0, 5)) console.log("    JS-hiba: " + error);
  }
} catch (error) {
  console.log("HIBA", error.stack); failed++;
} finally {
  clearTimeout(watchdog);
  await chrome.close();
}
console.log(failed ? `${failed} lapon hiba (képek: ${out})` : `Minden lap rendben (képek: ${out})`);
process.exit(failed ? 1 : 0);
