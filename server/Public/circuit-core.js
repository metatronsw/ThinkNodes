// Circuit vonalak (docs/kliens-vezetes-circuit-plan.md 3.): a vezetés (route-core.js) után a váz sarkainak ferdítése
// (`cuts`) és a kapuk (hidak) az egész lapra, a rajzolt (ferde) utakból. Csak a böngészőben fut (háttérszálon:
// layout-task.js); a szerveren nincs párja. A rajzoló a tárolt vázból és levágásokból rajzol (geometry.js circuitRoute,
// OrthoLine.swift circuitRoute).
//
// Sarkonként a lehető legnagyobb levágás, amelynél a ferde szakasz
// - a dobozoktól `boxClear` távolságot tart (a végek konténerei és a vég saját feliratai nem számítanak),
// - nem keresztez több vonalat, mint a derékszögű sarok, és a nem keresztezett vonalaktól legalább `lineGap`-et
//   (vagy annyit, amennyire a sarok volt) tart,
// - a szárakon elfér: a vég mellett egyenes marad (a nyílhegynek is), két sarok közös szárán Z alaknál a két ferde
//   szakasz összeérhet (egy hosszú ferde szakasz lesz), U alaknál `uGap` egyenes marad köztük.
// Két kör: az elsőben a közös szár fele jut egy sarokra, a másodikban a szomszéd tényleges levágása után maradó rész.
// Egy köteg tagjainak azonos (közös törzsön álló) sarka a legkisebb levágást kapja, hogy a törzs közös maradjon.
//
// Kapuk: ahol két vonal szakasza keresztezi egymást, a vízszinteshez közelebbi szakasz kap hidat (egyenlő szögnél a
// lapon előbb álló vonal); a szakaszok végétől (sarkától) távol, köteg tagjai között nem (route-core.js orthoHops
// szabályai, bármilyen irányú szakaszra).
import {circuitCorners, circuitRoute, circuitSlope, orthoRoute, arrowLength, hopRadius} from "./geometry.js?v=62";

const minCut = 6, boxClear = 6, lineGap = 5, uGap = 8, cornerGap = 10, cellSize = 96, viaLimit = 64;
const roundAway = value => value < 0 ? -Math.round(-value) : Math.round(value);
const rounded2 = value => roundAway(value * 100) / 100;

// Két szakasz metszése (a végpontokon való érintés nem számít): a paraméterek az első (`t`) és a második (`u`) mentén.
function crossing(a, b, c, d) {
  const rx = b.x - a.x, ry = b.y - a.y, sx = d.x - c.x, sy = d.y - c.y, den = rx * sy - ry * sx;
  if (Math.abs(den) < 1e-9) return null;
  const qx = c.x - a.x, qy = c.y - a.y, t = (qx * sy - qy * sx) / den, u = (qx * ry - qy * rx) / den;
  return t > 1e-6 && t < 1 - 1e-6 && u > 1e-6 && u < 1 - 1e-6 ? {t, u} : null;
}
function pointSegment(p, a, b) {
  const dx = b.x - a.x, dy = b.y - a.y, length = dx * dx + dy * dy;
  const t = length ? Math.max(0, Math.min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / length)) : 0;
  return Math.hypot(p.x - a.x - t * dx, p.y - a.y - t * dy);
}
function segmentDistance(a, b, c, d) {
  if (crossing(a, b, c, d)) return 0;
  return Math.min(pointSegment(a, c, d), pointSegment(b, c, d), pointSegment(c, a, b), pointSegment(d, a, b));
}
// A szakasz belemetsz-e a téglalapba (Liang–Barsky vágás).
function hitsRect(a, b, x0, y0, x1, y1) {
  let low = 0, high = 1;
  const dx = b.x - a.x, dy = b.y - a.y;
  for (const [p, q] of [[-dx, a.x - x0], [dx, x1 - a.x], [-dy, a.y - y0], [dy, y1 - a.y]]) {
    if (Math.abs(p) < 1e-12) { if (q < 0) return false; continue; }
    const r = q / p;
    if (p < 0) { if (r > high) return false; if (r > low) low = r; }
    else { if (r < low) return false; if (r < high) high = r; }
  }
  return low < high;
}

// Egyszerű rácsos térbeli index (téglalapok és szakaszok gyors kereséséhez).
class Grid {
  constructor() { this.cells = new Map(); }
  add(x0, y0, x1, y1, entry) {
    const cx0 = Math.floor(x0 / cellSize), cx1 = Math.floor(x1 / cellSize), cy0 = Math.floor(y0 / cellSize), cy1 = Math.floor(y1 / cellSize);
    for (let cx = cx0; cx <= cx1; cx++) for (let cy = cy0; cy <= cy1; cy++) {
      const key = cx * 65536 + cy;
      let list = this.cells.get(key);
      if (!list) this.cells.set(key, list = []);
      list.push(entry);
    }
  }
  visit(x0, y0, x1, y1, visit) {
    const cx0 = Math.floor(x0 / cellSize), cx1 = Math.floor(x1 / cellSize), cy0 = Math.floor(y0 / cellSize), cy1 = Math.floor(y1 / cellSize);
    for (let cx = cx0; cx <= cx1; cx++) for (let cy = cy0; cy <= cy1; cy++) {
      const list = this.cells.get(cx * 65536 + cy);
      if (list) for (const entry of list) visit(entry);
    }
  }
}

// A vonal szakaszai (az egy irányba eső szomszédos szakaszok egynek számítanak).
function segmentsOf(path) {
  const out = [];
  for (let k = 0; k + 1 < path.length; k++) {
    const a = path[k], b = path[k + 1];
    if (Math.hypot(b.x - a.x, b.y - a.y) < .01) continue;
    const last = out[out.length - 1];
    if (last) {
      const ax = last.b.x - last.a.x, ay = last.b.y - last.a.y, bx = b.x - a.x, by = b.y - a.y;
      if (Math.abs(ax * by - ay * bx) < .01 * Math.hypot(ax, ay) * Math.hypot(bx, by) && ax * bx + ay * by > 0) { last.b = b; continue; }
    }
    out.push({a, b});
  }
  return out;
}

// `request`: a vezetés kérése (a Circuit vonalaknál `circuit: true`), `result`: a route-core.js válasza. A válasz
// kiegészítve: `cuts` (Circuit vonal → levágások; üres lista: nincs sarka) és `hops` (az egész lapra, a ferde utakból).
export function finishCircuit(request, result) {
  const lines = request.lines ?? [];
  if (!lines.some(line => line.circuit === true)) return result;
  const sizes = new Map();
  for (const box of request.boxes ?? []) if (!sizes.has(box.id)) sizes.set(box.id, box);
  const endBox = raw => {
    const host = raw.node != null ? sizes.get(raw.node) : undefined;
    if (!host || host.dot === true || raw.pinned === true) return {x: raw.x, y: raw.y, w: 0, h: 0};
    return {x: host.x, y: host.y, w: host.w / 2, h: host.h / 2};
  };
  const ancestors = (id, into) => {
    let current = id != null ? sizes.get(id)?.parent : null, depth = 0;
    while (current != null && depth < 64) { into.add(current); current = sizes.get(current)?.parent; depth++; }
  };
  const cleared = new Set(result.cleared ?? []);
  const items = lines.map((line, index) => {
    const gone = cleared.has(line.id);
    const via = gone ? [] : result.via?.[line.id] ?? line.via ?? [];
    const at = gone ? null : result.at?.[line.id] ?? line.at ?? null;
    const s = endBox(line.s), t = endBox(line.t), skeleton = orthoRoute(s, t, via, at);
    const skip = new Set();
    ancestors(line.s.node, skip); ancestors(line.t.node, skip);
    if (line.s.pinned && line.s.node != null) skip.add(line.s.node);
    if (line.t.pinned && line.t.node != null) skip.add(line.t.node);
    return {line, index, id: line.id, circuit: line.circuit === true, bundle: line.bundle ?? null, gone, s, t, via, at, skeleton,
      v: circuitCorners(skeleton), skip, ends: [line.s.node ?? null, line.t.node ?? null], version: 0, segments: []};
  });

  // Akadályok: a dobozok és a feliratok (a csomópont nem).
  const boxes = new Grid();
  for (const box of request.boxes ?? []) {
    if (box.dot === true) continue;
    const rect = {id: box.id, owner: box.owner ?? null, x0: box.x - box.w / 2, y0: box.y - box.h / 2, x1: box.x + box.w / 2, y1: box.y + box.h / 2};
    boxes.add(rect.x0 - boxClear, rect.y0 - boxClear, rect.x1 + boxClear, rect.y1 + boxClear, rect);
  }
  // A vonalak mostani rajza a térbeli indexben (változáskor új változat; a régi bejegyzések kimaradnak).
  const wires = new Grid();
  const place = item => {
    item.version++;
    item.segments = segmentsOf(item.path);
    item.segments.forEach((segment, k) => wires.add(Math.min(segment.a.x, segment.b.x) - lineGap, Math.min(segment.a.y, segment.b.y) - lineGap,
      Math.max(segment.a.x, segment.b.x) + lineGap, Math.max(segment.a.y, segment.b.y) + lineGap, {item, k, version: item.version}));
  };

  // Circuit vonalak: a szárak és a sarkok.
  for (const item of items) {
    const v = item.v, n = v.length;
    item.cut = new Float64Array(Math.max(0, n));
    if (!item.circuit || n < 3) continue;
    item.legs = [];
    for (let k = 0; k + 1 < n; k++) {
      const dx = v[k + 1].x - v[k].x, dy = v[k + 1].y - v[k].y, length = Math.hypot(dx, dy);
      item.legs.push({length, x: length ? dx / length : 0, y: length ? dy / length : 0, factor: Math.abs(dy) > Math.abs(dx) ? circuitSlope : 1});
    }
    const turn = i => { const p = item.legs[i - 1], q = item.legs[i]; return Math.sign(p.x * q.y - p.y * q.x); };
    const stub = Math.max(12, arrowLength(item.line.width ?? 2) + 4);
    item.room = item.legs.map((leg, k) => {
      const shared = k >= 1 && k + 1 <= n - 2;
      return Math.max(0, leg.length - (k === 0 ? stub : 0) - (k === n - 2 ? stub : 0) - (shared && turn(k) === turn(k + 1) ? uGap : 0));
    });
  }
  const drawPath = item => {
    if (!item.circuit || item.v.length < 3) return [item.skeleton.from, ...item.skeleton.points, item.skeleton.to];
    const route = circuitRoute(item.skeleton, Array.from(item.cut.subarray(1, item.v.length - 1)));
    return [route.from, ...route.points, route.to];
  };
  for (const item of items) { item.path = drawPath(item); if (!item.gone) place(item); }

  // A sarok ferde szakasza (`cut` levágással) megfelel-e a dobozoknak és a többi vonalnak.
  function fits(item, i, cut) {
    const corner = item.v[i], before = item.legs[i - 1], after = item.legs[i];
    const p = {x: corner.x - before.x * cut * before.factor, y: corner.y - before.y * cut * before.factor};
    const q = {x: corner.x + after.x * cut * after.factor, y: corner.y + after.y * cut * after.factor};
    const x0 = Math.min(p.x, q.x, corner.x), y0 = Math.min(p.y, q.y, corner.y), x1 = Math.max(p.x, q.x, corner.x), y1 = Math.max(p.y, q.y, corner.y);
    let blocked = false;
    boxes.visit(x0, y0, x1, y1, rect => {
      if (blocked || item.skip.has(rect.id) || (rect.owner != null && item.ends.includes(rect.owner))) return;
      if (hitsRect(p, q, rect.x0 - boxClear, rect.y0 - boxClear, rect.x1 + boxClear, rect.y1 + boxClear)) blocked = true;
    });
    if (blocked) return false;
    let before0 = 0, after0 = 0;
    const seen = new Set();
    wires.visit(x0 - lineGap, y0 - lineGap, x1 + lineGap, y1 + lineGap, entry => {
      if (blocked || entry.item === item || entry.version !== entry.item.version) return;
      if (item.bundle != null && entry.item.bundle === item.bundle) return;
      const key = entry.item.index * 1024 + entry.k;
      if (seen.has(key)) return;
      seen.add(key);
      const {a, b} = entry.item.segments[entry.k];
      const old = (crossing(p, corner, a, b) ? 1 : 0) + (crossing(corner, q, a, b) ? 1 : 0), now = crossing(p, q, a, b) ? 1 : 0;
      before0 += old; after0 += now;
      if (!now) {
        const was = Math.min(segmentDistance(p, corner, a, b), segmentDistance(corner, q, a, b));
        if (segmentDistance(p, q, a, b) < (was > 0 ? Math.min(lineGap, was) : lineGap)) blocked = true;
      }
    });
    return !blocked && after0 <= before0;
  }
  // A sarok legnagyobb levágása a szárak szerint (`first`: első kör, a közös szár fele).
  function limit(item, i, first) {
    const n = item.v.length;
    const along = (k, other) => {
      const leg = item.legs[k], shared = k >= 1 && k + 1 <= n - 2;
      const room = shared ? (first ? item.room[k] / 2 : item.room[k] - item.cut[other] * leg.factor) : item.room[k];
      return Math.max(0, room) / leg.factor;
    };
    return Math.min(along(i - 1, i - 1), along(i, i + 1));
  }
  function settle(item, first) {
    const n = item.v.length;
    let changed = false;
    for (let i = 1; i < n - 1; i++) {
      const most = limit(item, i, first), now = item.cut[i];
      if (!first && most <= now + 1) continue;
      let chosen = first ? Math.min(most, minCut) : now;
      for (let cut = most; cut >= Math.max(minCut, first ? 0 : now + 1); cut *= .8) {
        if (fits(item, i, cut)) { chosen = cut; break; }
      }
      if (chosen !== now) { item.cut[i] = chosen; changed = true; }
    }
    if (changed) { item.path = drawPath(item); place(item); }
  }
  const circuits = items.filter(item => item.circuit && !item.gone && item.v.length >= 3);
  // Köteg: a tagok közös (azonos helyű és irányú) sarka a legkisebb levágást kapja.
  function evenBundles() {
    const groups = new Map();
    for (const item of circuits) {
      if (item.bundle == null) continue;
      for (let i = 1; i < item.v.length - 1; i++) {
        const corner = item.v[i], before = item.legs[i - 1], after = item.legs[i];
        const key = item.bundle + "|" + Math.round(corner.x) + "," + Math.round(corner.y) + "|" + Math.round(before.x) + Math.round(before.y) + Math.round(after.x) + Math.round(after.y);
        (groups.get(key) ?? groups.set(key, []).get(key)).push([item, i]);
      }
    }
    const touched = new Set();
    for (const group of groups.values()) {
      if (group.length < 2) continue;
      const least = Math.min(...group.map(([item, i]) => item.cut[i]));
      for (const [item, i] of group) if (item.cut[i] !== least) { item.cut[i] = least; touched.add(item); }
    }
    for (const item of touched) { item.path = drawPath(item); place(item); }
  }
  for (const item of circuits) settle(item, true);
  evenBundles();
  for (const item of circuits) settle(item, false);
  evenBundles();

  // A tárolt levágások (két tizedesre), és a rajzolt út ezekből – ahogy a rajzoló is látja.
  const cuts = {};
  for (const item of items) {
    if (!item.circuit) continue;
    const list = item.v.length >= 3 ? Array.from(item.cut.subarray(1, item.v.length - 1), rounded2).slice(0, viaLimit) : [];
    cuts[item.id] = list;
    if (item.v.length >= 3) {
      const route = circuitRoute(item.skeleton, list);
      item.path = [route.from, ...route.points, route.to];
    }
  }

  // Kapuk az egész lapra.
  const all = new Grid(), found = new Set();
  const segs = [];
  for (const item of items) {
    if (item.gone) continue;
    for (const segment of segmentsOf(item.path)) {
      const dx = segment.b.x - segment.a.x, dy = segment.b.y - segment.a.y;
      const entry = {item, a: segment.a, b: segment.b, length: Math.hypot(dx, dy), angle: Math.atan2(Math.abs(dy), Math.abs(dx)), id: segs.length};
      segs.push(entry);
      all.add(Math.min(segment.a.x, segment.b.x), Math.min(segment.a.y, segment.b.y), Math.max(segment.a.x, segment.b.x), Math.max(segment.a.y, segment.b.y), entry);
    }
  }
  for (const first of segs) {
    all.visit(Math.min(first.a.x, first.b.x), Math.min(first.a.y, first.b.y), Math.max(first.a.x, first.b.x), Math.max(first.a.y, first.b.y), second => {
      if (second.id <= first.id || second.item === first.item) return;
      if (first.item.bundle != null && first.item.bundle === second.item.bundle) return;
      const hit = crossing(first.a, first.b, second.a, second.b);
      if (!hit) return;
      const x = first.a.x + (first.b.x - first.a.x) * hit.t, y = first.a.y + (first.b.y - first.a.y) * hit.t;
      // Több közös cellában is találkozhatnak: egy pár egyszer számít.
      const dedupe = first.id * 1e6 + second.id;
      if (found.has(dedupe)) return;
      found.add(dedupe);
      const level = first.angle < second.angle - .01 ? true : second.angle < first.angle - .01 ? false : first.item.index <= second.item.index;
      const hopper = level ? first : second, crossed = level ? second : first, along = level ? hit.t : hit.u, across = level ? hit.u : hit.t;
      const radius = hopRadius(hopper.item.line.width ?? 2);
      if (along * hopper.length < radius + cornerGap || (1 - along) * hopper.length < radius + cornerGap) return;
      if (across * crossed.length < cornerGap || (1 - across) * crossed.length < cornerGap) return;
      (hopper.item.hops ??= []).push({x, y});
    });
  }
  const hops = {};
  for (const item of items) {
    if (!item.hops?.length) continue;
    let shift = {x: 0, y: 0};
    if (item.via.length && item.at?.length === 4) {
      const dx = item.s.x - item.at[0], dy = item.s.y - item.at[1];
      if ((dx || dy) && Math.abs(item.t.x - item.at[2] - dx) < .01 && Math.abs(item.t.y - item.at[3] - dy) < .01) shift = {x: dx, y: dy};
    }
    const unique = [];
    item.hops.sort((p, q) => p.y !== q.y ? p.y - q.y : p.x - q.x);
    for (const point of item.hops) {
      const pair = [rounded2(point.x - shift.x), rounded2(point.y - shift.y)], last = unique[unique.length - 1];
      if (!last || last[0] !== pair[0] || last[1] !== pair[1]) unique.push(pair);
    }
    hops[item.id] = unique.slice(0, viaLimit);
  }
  return {...result, cuts, hops};
}
