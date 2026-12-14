// A Circuit vonalak derékszögű vázának vezetése a böngészőben (docs/vonalvezetes-plan.md 3. szakasz,
// docs/kliens-vezetes-circuit-plan.md); a ferdítést utána a circuit-core.js végzi. A rajzolt úthoz a szerver
// OrthoLine.swift orthoRoute / orthoEnd / orthoShift párja. (Eredetileg a szerver – azóta törölt – útkeresőjének
// pontos párja volt; a Swift-hivatkozások ebből maradtak.) Önálló modul: nincs import, DOM, Vue – Web Workerben és
// Node-ban változatlanul fut.
//
// Lépések: 1. ritka rács a dobozok margóval növelt széleiből, a szomszédos dobozok közti rések közepéből és a végek
// helyéből; 2. vonalanként A* a rácson (hossz + törés + kereszteződés + közös sáv költsége); 3. sávkiosztás: az egy
// sávban futó szakaszok egymás mellé kerülnek, a doboz oldalán a csatlakozási pontok szétosztva.

// Az oldalak sorrendje (RouteSide.allCases) és az oldalról kifelé mutató irány (0: +x, 1: +y, 2: −x, 3: −y).
const sideNames = ["right", "bottom", "left", "top"];
const stepX = [1, 0, -1, 0], stepY = [0, 1, 0, -1];
const bendCost = 40, crossingCost = 26, shareCost = 0.18;
// A nyilas Circuit vég rövid (sávköznyi) kilépésének többletköltsége: csak ha a hosszú nem fér el.
const shortExit = 400;
// A Circuit vonal soha nem csatlakozik ferdén a dobozhoz: minden vége vízszintes vagy függőleges egyenessel ér az
// oldalra (circuit-core.js is ezt használja). `run`: a kívánt egyenes; nyilas végen legalább `arrowRun` (vastag vonalon a
// nyílhegy + 4, ha az több), nyíl nélkül `endRun`. `tight`: szűk helyen ennél kevesebb nem lehet: a nyílhegy + 4 (a
// nyílhegy egészen egyenesen áll), nyíl nélkül `endTight`. `arrow`: a nyílhegy hossza, 0: nincs nyíl.
export const arrowRun = 50, endRun = 12, endTight = 6;
// Ennél kisebb rés a két vég doboza között (egyik tengely mentén sem nagyobb): egyenes vonal (LineRouter.tooClose).
export const circuitClose = 40;
// Az előző oldal elhagyásának ára (Circuit): a két doboz távolságának ötöde, legalább 40.
const stickCost = line => Math.max(40, 0.2 * (Math.abs(line.source.centre.x - line.target.centre.x) + Math.abs(line.source.centre.y - line.target.centre.y)));
export function endStraight(arrow) {
  return arrow > 0 ? {run: Math.max(arrowRun, arrow + 4), tight: arrow + 4} : {run: endRun, tight: endTight};
}
// A köteg törzséről nem az elágazási pontban leforduló vonal többletköltsége (`bundleTrunk`).
const forkBend = 160;
const thinAbove = 60000, thinTarget = 45000, greedy = 1.2;
// A hidak és a töréspontok legnagyobb száma vonalanként (Connection.viaLimit).
const viaLimit = 64;

// A Swift `rounded()` párja: a felet a nullától elfelé kerekíti (a Math.round a negatív felet fölfelé).
const roundAway = value => value < 0 ? -Math.round(-value) : Math.round(value);
const rounded2 = value => roundAway(value * 100) / 100;
const sign = value => value > 0 ? 1 : value < 0 ? -1 : 0;

// A köteg közös doboza a jeléből (a Swift `split(separator: "|").first`: az üres darabok kimaradnak).
function bundleHub(bundle) {
  for (const part of bundle.split("|")) if (part.length) return part;
  return null;
}

// MARK: Rajzolt út (OrthoLine.swift)

// A vonalvég doboza: közép és fél méretek; szabad vég és csomópont nulla méretű.
const orthoBox = (x, y, w = 0, h = 0) => ({x, y, w, h});
const boxContains = (box, p) => Math.abs(p.x - box.x) <= box.w && Math.abs(p.y - box.y) <= box.h;

// A vég helye a doboz oldalán a szomszédos törésponthoz (`p`): annak merőleges vetülete. Ha a pont a doboz egyik oldala
// elé sem esik, a vonal egy könyökkel jut el hozzá (`q`: a pont utáni töréspont, híján a másik vég).
function orthoEnd(box, p, q) {
  const dx = p.x - box.x, dy = p.y - box.y;
  const overX = Math.abs(dx) - box.w, overY = Math.abs(dy) - box.h;
  const across = overX <= 0.5, down = overY <= 0.5;
  if (across && (!down || overY >= overX)) return {point: {x: p.x, y: box.y + sign(dy) * box.h}, elbow: null};
  if (down) return {point: {x: box.x + sign(dx) * box.w, y: p.y}, elbow: null};
  const level = Math.abs(q.y - p.y) <= Math.abs(q.x - p.x);
  const upright = level ? dx * (q.x - p.x) > 0 : dy * (q.y - p.y) <= 0;
  if (upright) return {point: {x: box.x, y: box.y + sign(dy) * box.h}, elbow: {x: box.x, y: p.y}};
  return {point: {x: box.x + sign(dx) * box.w, y: box.y}, elbow: {x: p.x, y: box.y}};
}

// A rajzolt út: a két vég a dobozok téglalapján, köztük a töréspontok. A dobozba eső szélső töréspontok kimaradnak.
// Töréspont nélkül: közös sávban álló dobozok között egyenes, különben Z alak a köztük lévő rés közepén törve.
// `ends`: a két vég közepe a töréspontok számolásakor; ha azóta mindkét vég ugyanannyival mozdult el, a töréspontok is.
function orthoRoute(s, t, via, ends) {
  let points = via.slice();
  if (ends && ends.length === 4 && points.length) {
    const dx = s.x - ends[0], dy = s.y - ends[1];
    if ((dx !== 0 || dy !== 0) && Math.abs(t.x - ends[2] - dx) < 0.01 && Math.abs(t.y - ends[3] - dy) < 0.01) {
      points = points.map(p => ({x: p.x + dx, y: p.y + dy}));
    }
  }
  let head = 0, tail = points.length;
  while (head < tail && boxContains(s, points[head])) head += 1;
  while (tail > head && boxContains(t, points[tail - 1])) tail -= 1;
  points = points.slice(head, tail);
  if (!points.length) {
    const dx = t.x - s.x, dy = t.y - s.y;
    if (Math.abs(dx) - s.w - t.w >= Math.abs(dy) - s.h - t.h) {
      const sx = s.x + sign(dx) * s.w, tx = t.x - sign(dx) * t.w;
      const low = Math.max(s.y - s.h, t.y - t.h), high = Math.min(s.y + s.h, t.y + t.h);
      if (low <= high) return {from: {x: sx, y: (low + high) / 2}, points: [], to: {x: tx, y: (low + high) / 2}};
      const x = (sx + tx) / 2;
      return {from: {x: sx, y: s.y}, points: [{x, y: s.y}, {x, y: t.y}], to: {x: tx, y: t.y}};
    }
    const sy = s.y + sign(dy) * s.h, ty = t.y - sign(dy) * t.h;
    const low = Math.max(s.x - s.w, t.x - t.w), high = Math.min(s.x + s.w, t.x + t.w);
    if (low <= high) return {from: {x: (low + high) / 2, y: sy}, points: [], to: {x: (low + high) / 2, y: ty}};
    const y = (sy + ty) / 2;
    return {from: {x: s.x, y: sy}, points: [{x: s.x, y}, {x: t.x, y}], to: {x: t.x, y: ty}};
  }
  const first = orthoEnd(s, points[0], points.length > 1 ? points[1] : {x: t.x, y: t.y});
  const last = orthoEnd(t, points[points.length - 1], points.length > 1 ? points[points.length - 2] : {x: s.x, y: s.y});
  if (first.elbow) points.unshift(first.elbow);
  if (last.elbow) points.push(last.elbow);
  return {from: first.point, points, to: last.point};
}

// A töréspontok (és a hidak) eltolása, ha a vonal mindkét vége ugyanannyival mozdult el a számolás óta; különben nulla.
function orthoShift(s, t, ends) {
  if (!ends || ends.length !== 4) return {x: 0, y: 0};
  const dx = s.x - ends[0], dy = s.y - ends[1];
  return (dx !== 0 || dy !== 0) && Math.abs(t.x - ends[2] - dx) < 0.01 && Math.abs(t.y - ends[3] - dy) < 0.01 ? {x: dx, y: dy} : {x: 0, y: 0};
}

// A híd ívének sugara a vonal vastagságából (geometry.js hopRadius; egyezniük kell).
const hopRadius = lineWidth => Math.max(5, Math.min(lineWidth * 1.5 + 2, Math.max(20, lineWidth)));

// Hidak (docs/vonal-athidalas-plan.md): ahol egy vonal vízszintes szakasza egy másik vonal függőleges szakaszát
// keresztezi, a vízszintes kap hidat. Nincs híd saroknál és vonalvégnél, és egy köteg tagjai között.
// `lines`: [{id, source, target, via, ends, width, bundle}] – `source` / `target`: {x, y, w, h} (közép és fél méretek),
// `via`: [{x, y}], `ends`: a két vég közepe a számoláskor (vagy null). Eredmény: vonal → [[x, y]] (két tizedesre,
// legfeljebb 64, a töréspontok koordinátáiban: az `ends` szerinti eltolás levonva); a híd nélküli vonal kimarad.
export function orthoHops(lines) {
  const across = [], down = [];
  lines.forEach((line, index) => {
    const route = orthoRoute(line.source, line.target, line.via ?? [], line.ends);
    // Az egy vonalba eső szomszédos szakaszok egy szakasznak számítanak (az egyenes vonal közbenső pontja nem sarok).
    const path = [];
    for (const point of [route.from, ...route.points, route.to]) {
      if (path.length >= 2) {
        const p = path[path.length - 2], q = path[path.length - 1];
        if ((Math.abs(p.y - q.y) <= 0.5 && Math.abs(q.y - point.y) <= 0.5) || (Math.abs(p.x - q.x) <= 0.5 && Math.abs(q.x - point.x) <= 0.5)) path.pop();
      }
      path.push(point);
    }
    for (let k = 0; k + 1 < path.length; k += 1) {
      const a = path[k], b = path[k + 1];
      if (Math.abs(a.y - b.y) <= 0.5 && Math.abs(a.x - b.x) > 0.5) across.push({line: index, at: a.y, low: Math.min(a.x, b.x), high: Math.max(a.x, b.x)});
      else if (Math.abs(a.x - b.x) <= 0.5 && Math.abs(a.y - b.y) > 0.5) down.push({line: index, at: a.x, low: Math.min(a.y, b.y), high: Math.max(a.y, b.y)});
    }
  });
  const result = {};
  if (!across.length || !down.length) return result;
  down.sort((a, b) => a.at - b.at);
  // A sarok lekerekítése (10) a függőleges szakasz végén; a vízszintesén az ív sugara is.
  const corner = 10;
  const found = new Map();
  for (const run of across) {
    const radius = hopRadius(lines[run.line].width ?? 2), low = run.low + radius + corner, high = run.high - radius - corner;
    if (!(low <= high)) continue;
    // Az első függőleges szakasz, amelynek helye ≥ low (felezéses keresés).
    let first = 0, last = down.length;
    while (first < last) { const mid = (first + last) >> 1; if (down[mid].at < low) first = mid + 1; else last = mid; }
    const bundle = lines[run.line].bundle ?? null;
    for (let k = first; k < down.length && down[k].at <= high; k += 1) {
      const other = down[k];
      if (other.line === run.line || !(run.at >= other.low + corner) || !(run.at <= other.high - corner)) continue;
      if (bundle != null && bundle === (lines[other.line].bundle ?? null)) continue;
      let list = found.get(run.line);
      if (!list) found.set(run.line, list = []);
      list.push({x: other.at, y: run.at});
    }
  }
  for (const [index, points] of found) {
    const line = lines[index];
    const shift = (line.via ?? []).length ? orthoShift(line.source, line.target, line.ends) : {x: 0, y: 0};
    const unique = [];
    points.sort((a, b) => a.y !== b.y ? a.y - b.y : a.x - b.x);
    for (const point of points) {
      const pair = [rounded2(point.x - shift.x), rounded2(point.y - shift.y)], last = unique[unique.length - 1];
      if (!last || last[0] !== pair[0] || last[1] !== pair[1]) unique.push(pair);
    }
    result[line.id] = unique.slice(0, viaLimit);
  }
  return result;
}

// MARK: Útkereső

// A vezetés beállításai (RouteOptions): `margin`: a vonalak távolsága a dobozoktól; `spacing`: az egymás mellett futó
// vonalaké; `clear`: a doboz körüli sáv, amelybe vonal nem léphet.
function routeOptions(margin = 16, spacing = 12) {
  const m = Math.min(80, Math.max(8, margin));
  return {margin: m, spacing: Math.min(60, Math.max(4, spacing)), clear: Math.min(6, m / 2)};
}

// Kupac az A*-hoz (a Swift `Heap` párja: azonos f mellett a nagyobb g kerül előre, a csere feltételei betűre egyeznek).
class Heap {
  constructor() {
    this.size = 0; this.capacity = 1024;
    this.f = new Float64Array(this.capacity); this.g = new Float64Array(this.capacity); this.state = new Int32Array(this.capacity);
    // A legutóbb kivett elem.
    this.outG = 0; this.outState = 0;
  }
  clear() { this.size = 0; }
  grow() {
    this.capacity *= 2;
    const f = new Float64Array(this.capacity), g = new Float64Array(this.capacity), state = new Int32Array(this.capacity);
    f.set(this.f); g.set(this.g); state.set(this.state);
    this.f = f; this.g = g; this.state = state;
  }
  push(f, g, state) {
    if (this.size === this.capacity) this.grow();
    const F = this.f, G = this.g, S = this.state;
    let i = this.size;
    this.size += 1;
    F[i] = f; G[i] = g; S[i] = state;
    while (i > 0) {
      const up = (i - 1) >> 1;
      if (F[up] < F[i] || (F[up] === F[i] && G[up] >= G[i])) break;
      const tf = F[up], tg = G[up], ts = S[up];
      F[up] = F[i]; G[up] = G[i]; S[up] = S[i];
      F[i] = tf; G[i] = tg; S[i] = ts;
      i = up;
    }
  }
  pop() {
    const F = this.f, G = this.g, S = this.state;
    this.outG = G[0]; this.outState = S[0];
    const count = this.size - 1;
    this.size = count;
    if (count > 0) {
      F[0] = F[count]; G[0] = G[count]; S[0] = S[count];
      let i = 0;
      while (true) {
        const l = 2 * i + 1, r = l + 1;
        let small = i;
        if (l < count && (F[l] < F[small] || (F[l] === F[small] && G[l] > G[small]))) small = l;
        if (r < count && (F[r] < F[small] || (F[r] === F[small] && G[r] > G[small]))) small = r;
        if (small === i) break;
        const tf = F[small], tg = G[small], ts = S[small];
        F[small] = F[i]; G[small] = G[i]; S[small] = S[i];
        F[i] = tf; G[i] = tg; S[i] = ts;
        i = small;
      }
    }
  }
}

// Egy egyenesbe eső pontok és a nulla hosszú szakaszok nélkül.
function simplified(points) {
  const result = [];
  for (const point of points) {
    const last = result[result.length - 1];
    if (last && Math.abs(last.x - point.x) < 0.01 && Math.abs(last.y - point.y) < 0.01) continue;
    if (result.length >= 2) {
      const a = result[result.length - 2], b = last;
      if ((Math.abs(a.x - b.x) < 0.01 && Math.abs(b.x - point.x) < 0.01) || (Math.abs(a.y - b.y) < 0.01 && Math.abs(b.y - point.y) < 0.01)) {
        result[result.length - 1] = point; continue;
      }
    }
    result.push(point);
  }
  return result;
}

// Önmagát keresztező vagy visszaforduló derékszögű út hurok nélkül (2026-12-14): ha a vonal egy szakasza egy későbbi,
// nem szomszédos szakaszával közös pontban találkozik, a kettő közti rész kimarad, és a vonal a találkozási pontban
// fordul (egy vonalba eső szakaszoknál a célhoz legközelebbi közös pontban). Az eredmény a régi út része: új akadályon
// nem mehet át. A két vég pontja megmarad.
function untangled(points) {
  let path = points;
  for (let round = 0; round < 64; round += 1) {
    let cut = null;
    for (let i = 0; i + 1 < path.length && !cut; i += 1) {
      const a = path[i], b = path[i + 1];
      for (let j = path.length - 2; j >= i + 2; j -= 1) {
        const c = path[j], d = path[j + 1];
        const x0 = Math.max(Math.min(a.x, b.x), Math.min(c.x, d.x)), x1 = Math.min(Math.max(a.x, b.x), Math.max(c.x, d.x));
        const y0 = Math.max(Math.min(a.y, b.y), Math.min(c.y, d.y)), y1 = Math.min(Math.max(a.y, b.y), Math.max(c.y, d.y));
        if (x0 > x1 + 0.01 || y0 > y1 + 0.01) continue;
        // A közös rész (pont vagy egy vonalba eső átfedés) célhoz legközelebbi pontja.
        cut = {i, j, at: {x: Math.min(Math.max(d.x, x0), Math.max(x0, x1)), y: Math.min(Math.max(d.y, y0), Math.max(y0, y1))}};
        break;
      }
    }
    if (!cut) return path;
    path = [...path.slice(0, cut.i + 1), cut.at, ...path.slice(cut.j + 1)];
  }
  return path;
}

// Akadály: {id, x0, y0, x1, y1, parent, dot, owner}; vonalvég: {node, centre: {x, y}, pinned, sides: null | [oldal]};
// vonal: {id, source, target, width, bundle}. `fixed`: a nem újraszámolt vonalak rajzolt útjai (a sávkiosztás kikerüli).
class LineRouter {
  constructor(obstacles, lines, fixed, options, hooks) {
    this.obstacles = obstacles; this.lines = lines; this.fixed = fixed; this.options = options; this.hooks = hooks;
    this.byID = new Map();
    // Doboz → a dobozon kívüli szövegeinek akadályai.
    this.texts = new Map();
    const count = obstacles.length;
    // Az akadály tiltott téglalapja (a doboz a `clear` sávval; a csomópont kis négyzet).
    this.kx0 = new Float64Array(count); this.ky0 = new Float64Array(count); this.kx1 = new Float64Array(count); this.ky1 = new Float64Array(count);
    obstacles.forEach((o, index) => {
      if (!this.byID.has(o.id)) this.byID.set(o.id, index);
      if (o.owner != null) {
        const list = this.texts.get(o.owner);
        if (list) list.push(index); else this.texts.set(o.owner, [index]);
      }
      if (o.dot) {
        const cx = (o.x0 + o.x1) / 2, cy = (o.y0 + o.y1) / 2, r = Math.max(4, (o.x1 - o.x0) / 2 + 2);
        this.kx0[index] = cx - r; this.ky0[index] = cy - r; this.kx1[index] = cx + r; this.ky1[index] = cy + r;
      } else {
        this.kx0[index] = o.x0 - options.clear; this.ky0[index] = o.y0 - options.clear; this.kx1[index] = o.x1 + options.clear; this.ky1[index] = o.y1 + options.clear;
      }
    });
    this.buildIndex();
    // Rács.
    this.xs = new Float64Array(0); this.ys = new Float64Array(0); this.xWeight = new Float64Array(0); this.yWeight = new Float64Array(0);
    this.nx = 0; this.ny = 0;
    // A rácsszakaszon futó közös törzsek jelei (szakasz * 2 + irány → kötegek), és rácspont → az ott áthaladó kötegek.
    this.bundleUse = new Map(); this.bundleNodes = new Map();
    // Köteg → a közös doboz kilépési pontja (rácspont, irány), amelyet az első vonala választott.
    this.bundlePort = new Map();
    // Köteg → a törzs rácspontjai: itt a köteg vonala csak drágán fordulhat el (közös elágazási oszlop).
    this.bundleTrunk = new Map();
    this.thin = false;
    // A szemben álló dobozok közti rések közepe a rés szélességével (a szűk rés sávja ritkításkor is megmarad).
    this.gapX = []; this.gapY = [];
    // A* munkaterület (vonalanként bélyeggel érvényesítve, törlés nélkül).
    this.best = new Float64Array(0); this.from = new Int32Array(0); this.stamp = new Int32Array(0);
    this.heap = new Heap();
  }

  // MARK: Rács

  buildGrid() {
    const {obstacles, lines, options} = this, m = options.margin;
    // Érték és súly: a doboz melletti sáv kicsit drágább, mint a rés közepe vagy a végek vonala (egyenlő hosszú utak
    // közül így a rés közepén törő nyer).
    const xValues = [], yValues = [];
    for (const o of obstacles) {
      if (o.dot) continue;
      xValues.push([o.x0 - m, 1.03], [o.x1 + m, 1.03]);
      yValues.push([o.y0 - m, 1.03], [o.y1 + m, 1.03]);
    }
    // Circuit vonal vége: a kilépési pont az egyenes vég után (`reachOf`, szűk helyen `shortOf`), saját rácsvonallal.
    for (const line of lines) {
      for (const [end, k] of [[line.source, 0], [line.target, 1]]) {
        const box = this.host(end);
        if (!box) continue;
        for (const reach of new Set([this.reachOf(line, k), this.shortOf(line, k)])) {
          if (reach <= m) continue;
          xValues.push([box.x0 - reach, 1.03], [box.x1 + reach, 1.03]);
          yValues.push([box.y0 - reach, 1.03], [box.y1 + reach, 1.03]);
        }
      }
    }
    // A résekhez a doboz a kívüli szövegével együtt számít (a szöveg nem külön tag: a párok száma nem nő).
    const boxes = [];
    for (const box of obstacles) {
      if (box.dot || box.owner != null) continue;
      const whole = {id: box.id, x0: box.x0, y0: box.y0, x1: box.x1, y1: box.y1};
      for (const index of this.texts.get(box.id) ?? []) {
        const t = obstacles[index];
        whole.x0 = Math.min(whole.x0, t.x0); whole.y0 = Math.min(whole.y0, t.y0); whole.x1 = Math.max(whole.x1, t.x1); whole.y1 = Math.max(whole.y1, t.y1);
      }
      boxes.push(whole);
    }
    for (const line of lines) {
      xValues.push([line.source.centre.x, 1], [line.target.centre.x, 1]);
      yValues.push([line.source.centre.y, 1], [line.target.centre.y, 1]);
    }
    // A szemben álló dobozok közti rés közepe (a szűk résben ez az egyetlen járható sáv).
    const limit = 640, least = 2 * options.clear + 2;
    if (boxes.length <= 1500) {
      for (let index = 0; index < boxes.length; index += 1) {
        const a = boxes[index];
        for (let other = index + 1; other < boxes.length; other += 1) {
          const b = boxes[other];
          const overlapY = Math.min(a.y1, b.y1) + m > Math.max(a.y0, b.y0) - m, overlapX = Math.min(a.x1, b.x1) + m > Math.max(a.x0, b.x0) - m;
          if (overlapY) {
            const gap = Math.max(b.x0 - a.x1, a.x0 - b.x1);
            if (gap > least && gap < limit) { const x = (b.x0 > a.x1 ? a.x1 + b.x0 : b.x1 + a.x0) / 2; xValues.push([x, 1]); this.gapX.push([x, gap]); }
          }
          if (overlapX) {
            const gap = Math.max(b.y0 - a.y1, a.y0 - b.y1);
            if (gap > least && gap < limit) { const y = (b.y0 > a.y1 ? a.y1 + b.y0 : b.y1 + a.y0) / 2; yValues.push([y, 1]); this.gapY.push([y, gap]); }
          }
        }
      }
    }
    // Közös törzs: a köteg dobozától minden irányban a legközelebbi társ-végig tartó rés közepe külön sáv – itt áll a
    // közös elágazási oszlop (`forkColumn`); a doboz és a cél nem szemben álló pár, ezért a fenti résközép hiányozhat.
    const byBox = new Map();
    for (const box of boxes) if (!byBox.has(box.id)) byBox.set(box.id, box);
    // A kötegek sorrendje itt nem számít: az értékek rendezve olvadnak össze, a rések helye szerint jelölődnek.
    const ahead = new Map();
    for (const line of lines) {
      if (line.bundle == null) continue;
      const hubID = bundleHub(line.bundle);
      if (hubID == null) continue;
      const other = line.source.node === hubID ? line.target : line.source;
      const hub = byBox.get(hubID), o = other.node != null ? byBox.get(other.node) : undefined;
      if (!hub || !o) continue;
      let gaps = ahead.get(line.bundle);
      if (!gaps) ahead.set(line.bundle, gaps = [Infinity, Infinity, Infinity, Infinity]);
      if (o.x0 > hub.x1) gaps[0] = Math.min(gaps[0], o.x0 - hub.x1);
      if (o.y0 > hub.y1) gaps[1] = Math.min(gaps[1], o.y0 - hub.y1);
      if (o.x1 < hub.x0) gaps[2] = Math.min(gaps[2], hub.x0 - o.x1);
      if (o.y1 < hub.y0) gaps[3] = Math.min(gaps[3], hub.y0 - o.y1);
    }
    for (const [bundle, gaps] of ahead) {
      const hub = byBox.get(bundleHub(bundle));
      if (!hub) continue;
      for (let direction = 0; direction < 4; direction += 1) {
        const gap = gaps[direction];
        if (!Number.isFinite(gap) || !(gap > least)) continue;
        if (direction === 0) { xValues.push([hub.x1 + gap / 2, 1]); this.gapX.push([hub.x1 + gap / 2, gap]); }
        else if (direction === 1) { yValues.push([hub.y1 + gap / 2, 1]); this.gapY.push([hub.y1 + gap / 2, gap]); }
        else if (direction === 2) { xValues.push([hub.x0 - gap / 2, 1]); this.gapX.push([hub.x0 - gap / 2, gap]); }
        else { yValues.push([hub.y0 - gap / 2, 1]); this.gapY.push([hub.y0 - gap / 2, gap]); }
      }
    }
    const merged = values => {
      const coordinates = [], weights = [];
      values.sort((a, b) => a[0] !== b[0] ? a[0] - b[0] : a[1] - b[1]);
      for (const [value, weight] of values) {
        if (coordinates.length && value - coordinates[coordinates.length - 1] < 0.5) {
          weights[weights.length - 1] = Math.min(weights[weights.length - 1], weight); continue;
        }
        coordinates.push(value); weights.push(weight);
      }
      return [Float64Array.from(coordinates), Float64Array.from(weights)];
    };
    [this.xs, this.xWeight] = merged(xValues); [this.ys, this.yWeight] = merged(yValues);
    this.nx = this.xs.length; this.ny = this.ys.length;
    const count = this.nx * this.ny;
    // Akadályok száma a rácspontban, a vízszintes (→ i+1) és a függőleges (→ j+1) rácsszakaszon.
    this.nodeBlock = new Int16Array(count); this.hBlock = new Int16Array(count); this.vBlock = new Int16Array(count);
    // A már levezetett vonalak: hány fut a rácsszakaszon, és hány megy át a ponton vízszintesen / függőlegesen.
    this.hUse = new Int16Array(count); this.vUse = new Int16Array(count); this.hThrough = new Int16Array(count); this.vThrough = new Int16Array(count);
    for (let index = 0; index < obstacles.length; index += 1) this.mark(index, 1);
    this.chooseLanes();
  }

  // Nagy rácson a keresés sávjainak ritkítása. A sávok közül a legszabadabbak maradnak (amelyeken a legtöbb hely
  // járható), egymástól legalább `t` távolságra; a szűk rések közepe mindig. A vonal saját sávjai (a végei és a
  // kilépési pontjai) keresésenként adódnak hozzá.
  chooseLanes() {
    const {nx, ny, xs, ys, obstacles, options, nodeBlock} = this;
    this.laneX = new Uint8Array(nx).fill(1); this.laneY = new Uint8Array(ny).fill(1);
    this.thin = nx * ny > thinAbove;
    if (!this.thin) return;
    // A szabadság mérésekor a konténerek nem számítanak (a bennük futó vonalaknak nem akadályok).
    const parents = new Set();
    for (const o of obstacles) if (o.parent != null) parents.add(o.parent);
    const containers = [];
    obstacles.forEach((o, index) => { if (parents.has(o.id)) containers.push(index); });
    for (const index of containers) this.mark(index, -1);
    const freeX = new Float64Array(nx), freeY = new Float64Array(ny);
    for (let j = 0; j < ny; j += 1) {
      const height = (ys[Math.min(j + 1, ny - 1)] - ys[Math.max(j - 1, 0)]) / 2;
      for (let i = 0; i < nx; i += 1) {
        if (nodeBlock[j * nx + i] !== 0) continue;
        freeX[i] += height; freeY[j] += (xs[Math.min(i + 1, nx - 1)] - xs[Math.max(i - 1, 0)]) / 2;
      }
    }
    for (const index of containers) this.mark(index, 1);
    const pick = (values, free, gaps, t) => {
      const count = values.length, kept = new Uint8Array(count);
      for (const [value, gap] of gaps) if (gap < 2 * options.margin + 4) kept[this.index(value, values)] = 1;
      const order = Array.from({length: count}, (_, i) => i).sort((a, b) => free[a] !== free[b] ? free[b] - free[a] : a - b);
      for (const i of order) {
        if (kept[i] || !(free[i] > 0)) continue;
        let near = false, k = i - 1;
        while (k >= 0 && values[i] - values[k] < t) { if (kept[k]) { near = true; break; } k -= 1; }
        k = i + 1;
        while (!near && k < count && values[k] - values[i] < t) { if (kept[k]) near = true; k += 1; }
        if (!near) kept[i] = 1;
      }
      return kept;
    };
    let t = options.spacing;
    while (true) {
      this.laneX = pick(xs, freeX, this.gapX, t); this.laneY = pick(ys, freeY, this.gapY, t);
      let wide = 0, tall = 0;
      for (let i = 0; i < nx; i += 1) wide += this.laneX[i];
      for (let j = 0; j < ny; j += 1) tall += this.laneY[j];
      if (wide * tall <= thinTarget || t >= 48) break;
      t *= 1.3;
    }
  }

  // Térbeli index az akadályokhoz (csak gyorsítás: a lekérdezés a téglalapot metsző akadályok bővebb halmazát adja, a
  // hívó a pontos feltételt maga vizsgálja, a sorrendtől független módon). Cellánként a tiltott téglalap és a doboz
  // uniójába eső akadályok sorszámai. Kevés akadálynál nincs index (a teljes lista a jelölt).
  buildIndex() {
    const {obstacles} = this, count = obstacles.length;
    this.grid = null;
    if (count < 48) return;
    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
    const lowX = i => Math.min(this.kx0[i], obstacles[i].x0), lowY = i => Math.min(this.ky0[i], obstacles[i].y0);
    const highX = i => Math.max(this.kx1[i], obstacles[i].x1), highY = i => Math.max(this.ky1[i], obstacles[i].y1);
    for (let i = 0; i < count; i += 1) {
      minX = Math.min(minX, lowX(i)); minY = Math.min(minY, lowY(i)); maxX = Math.max(maxX, highX(i)); maxY = Math.max(maxY, highY(i));
    }
    if (!(maxX > minX) || !(maxY > minY)) return;
    // Cellaméret: nagyjából négy akadály cellánként, legalább 64.
    const cell = Math.max(64, Math.sqrt((maxX - minX) * (maxY - minY) / count) * 2);
    const cols = Math.max(1, Math.ceil((maxX - minX) / cell)), rows = Math.max(1, Math.ceil((maxY - minY) / cell));
    const cells = Array.from({length: cols * rows}, () => []);
    for (let i = 0; i < count; i += 1) {
      const c0 = Math.max(0, Math.floor((lowX(i) - minX) / cell)), c1 = Math.min(cols - 1, Math.floor((highX(i) - minX) / cell));
      const r0 = Math.max(0, Math.floor((lowY(i) - minY) / cell)), r1 = Math.min(rows - 1, Math.floor((highY(i) - minY) / cell));
      for (let r = r0; r <= r1; r += 1) for (let c = c0; c <= c1; c += 1) cells[r * cols + c].push(i);
    }
    this.grid = {minX, minY, cell, cols, rows, cells, seen: new Int32Array(count), query: 0, found: []};
  }

  // A téglalapot (zárt) metsző akadályok jelöltjei (index nélkül mind). Az eredmény tömbjét a következő hívás felülírja.
  near(x0, y0, x1, y1) {
    const grid = this.grid;
    if (!grid) return this.everyone ??= this.obstacles.map((_, index) => index);
    const {minX, minY, cell, cols, rows, cells, seen, found} = grid;
    found.length = 0;
    const query = ++grid.query;
    const c0 = Math.max(0, Math.floor((x0 - minX) / cell)), c1 = Math.min(cols - 1, Math.floor((x1 - minX) / cell));
    const r0 = Math.max(0, Math.floor((y0 - minY) / cell)), r1 = Math.min(rows - 1, Math.floor((y1 - minY) / cell));
    for (let r = r0; r <= r1; r += 1) for (let c = c0; c <= c1; c += 1) {
      const list = cells[r * cols + c];
      for (let k = 0; k < list.length; k += 1) {
        const index = list[k];
        if (seen[index] !== query) { seen[index] = query; found.push(index); }
      }
    }
    return found;
  }

  // A legközelebbi rácsvonal sorszáma.
  index(value, values) {
    let low = 0, high = values.length - 1;
    while (low < high) {
      const middle = (low + high) >> 1;
      if (values[middle] < value) low = middle + 1; else high = middle;
    }
    if (low > 0 && Math.abs(values[low - 1] - value) <= Math.abs(values[low] - value)) return low - 1;
    return low;
  }

  // Az akadály felvétele (+1) vagy levétele (−1) a rács tiltásaiból.
  mark(obstacle, delta) {
    const {xs, ys, nx, ny, nodeBlock, hBlock, vBlock} = this;
    const rx0 = this.kx0[obstacle], ry0 = this.ky0[obstacle], rx1 = this.kx1[obstacle], ry1 = this.ky1[obstacle];
    // A téglalap belsejébe (szigorúan) eső rácsvonalak.
    let i0 = this.index(rx0, xs), i1 = this.index(rx1, xs), j0 = this.index(ry0, ys), j1 = this.index(ry1, ys);
    while (i0 < nx && xs[i0] <= rx0) i0 += 1;
    while (i1 >= 0 && xs[i1] >= rx1) i1 -= 1;
    while (j0 < ny && ys[j0] <= ry0) j0 += 1;
    while (j1 >= 0 && ys[j1] >= ry1) j1 -= 1;
    // Pontok a belsejében.
    if (i0 <= i1 && j0 <= j1) for (let j = j0; j <= j1; j += 1) for (let i = i0; i <= i1; i += 1) nodeBlock[j * nx + i] += delta;
    // Vízszintes szakaszok (i → i+1) a belső sorokban: amelyek nyílt szakasza belemetsz.
    if (j0 <= j1) {
      const first = Math.max(0, i0 - 1), last = Math.min(nx - 2, i1);
      for (let j = j0; j <= j1; j += 1) for (let i = first; i <= last; i += 1) if (xs[i + 1] > rx0 && xs[i] < rx1) hBlock[j * nx + i] += delta;
    }
    if (i0 <= i1) {
      const first = Math.max(0, j0 - 1), last = Math.min(ny - 2, j1);
      for (let i = i0; i <= i1; i += 1) for (let j = first; j <= last; j += 1) if (ys[j + 1] > ry0 && ys[j] < ry1) vBlock[j * nx + i] += delta;
    }
  }

  // MARK: Útkeresés

  // A vonal számára nem akadály: a végeit tartalmazó konténerek, a saját csomópontjai, és a végdobozai kívüli szövege.
  // (A sorrend nem számít: a levétel / visszatétel összeadás, a többi helyen halmazként szerepel.)
  excluded(line) {
    const result = new Set(), {obstacles, byID} = this;
    for (const end of [line.source, line.target]) {
      const own = end.node != null ? byID.get(end.node) : undefined;
      if (own === undefined) continue;
      for (const index of this.texts.get(end.node) ?? []) result.add(index);
      if (obstacles[own].dot) result.add(own);
      let current = obstacles[own].parent, depth = 0;
      while (current != null && depth < 64) {
        const index = byID.get(current);
        if (index === undefined) break;
        result.add(index); current = obstacles[index].parent; depth += 1;
      }
    }
    return result;
  }

  // Túl közeli végek (geometry.js circuitTooClose párja, egyezniük kell): a két vég doboza (csomópont, szabad helyre
  // kötött vég: pont) között egyik tengely mentén sincs `circuitClose`-nál nagyobb rés – a vonal egyenes, nem vezetődik.
  tooClose(line) {
    const a = line.source, b = line.target;
    if (a.node == null || b.node == null) return false;
    const rect = end => {
      const o = end.pinned ? null : this.host(end);
      return o ? {x: (o.x0 + o.x1) / 2, y: (o.y0 + o.y1) / 2, w: (o.x1 - o.x0) / 2, h: (o.y1 - o.y0) / 2} : {x: end.centre.x, y: end.centre.y, w: 0, h: 0};
    };
    const p = rect(a), q = rect(b);
    return Math.max(Math.abs(p.x - q.x) - p.w - q.w, Math.abs(p.y - q.y) - p.h - q.h) < circuitClose;
  }

  // Szemben álló végek: a két doboz sávja (függőlegesen vagy vízszintesen) átfed, köztük rés van, és a rés kisebb a két
  // szokásos kilépés (`reachOf`) összegénél. Eredmény: {source, target: a szemközti oldalak, reach: a két szokásos
  // kilépés} vagy null. Rögzített (szabad helyre kötött) vég és csomópont esetén nincs.
  facing(line) {
    if (line.source.pinned || line.target.pinned) return null;
    const a = this.host(line.source), b = this.host(line.target);
    if (!a || !b) return null;
    const reach = [this.reachOf(line, 0), this.reachOf(line, 1)], need = reach[0] + reach[1];
    if (a.x0 < b.x1 && b.x0 < a.x1) {
      if (b.y0 - a.y1 > 0 && b.y0 - a.y1 < need) return {source: 1, target: 3, reach};
      if (a.y0 - b.y1 > 0 && a.y0 - b.y1 < need) return {source: 3, target: 1, reach};
    }
    if (a.y0 < b.y1 && b.y0 < a.y1) {
      if (b.x0 - a.x1 > 0 && b.x0 - a.x1 < need) return {source: 0, target: 2, reach};
      if (a.x0 - b.x1 > 0 && a.x0 - b.x1 < need) return {source: 2, target: 0, reach};
    }
    return null;
  }

  // A vég doboza (ha dobozra kötött és nem csomópont).
  host(end) {
    const index = end.node != null ? this.byID.get(end.node) : undefined;
    return index === undefined || this.obstacles[index].dot ? null : this.obstacles[index];
  }

  parentOf(id) {
    const index = this.byID.get(id);
    return index === undefined ? null : this.obstacles[index].parent ?? null;
  }

  isAncestor(outer, inner) {
    let current = this.parentOf(inner), depth = 0;
    while (current != null && depth < 64) {
      if (current === outer) return true;
      current = this.parentOf(current); depth += 1;
    }
    return false;
  }

  // A vég kilépési pontjának távolsága a doboztól: az egyenes vég (`endStraight` `run`) + 18, de legalább a sávköz
  // (`margin`): a doboz előtt egyenes marad, előtte még a legalább 14-es ferde szakasz (circuit-core.js `sharp`) is elfér.
  reachOf(line, k) {
    return Math.max(this.options.margin, Math.ceil(endStraight(line.arrows[k]).run + 18));
  }
  // Szűk helyen (drágábban, `shortExit`) a rövid kilépés: legalább a szűk egyenes (`tight`) + 8, és a sávköz.
  shortOf(line, k) {
    return Math.max(this.options.margin, Math.ceil(endStraight(line.arrows[k]).tight + 8));
  }

  // Az előző út két végének oldala (0: jobb, 1: lent, 2: bal, 3: fent; null: nem állapítható meg) a doboz akkori
  // helyéhez mérve: az első, illetve az utolsó töréspont melyik oldal sávjában áll.
  previousSides(line) {
    const before = line.before;
    if (!before) return null;
    const side = (end, point, cx, cy) => {
      const box = this.host(end);
      if (!box || end.pinned || !point) return null;
      const w = (box.x1 - box.x0) / 2, h = (box.y1 - box.y0) / 2, dx = point.x - cx, dy = point.y - cy;
      if (Math.abs(dy) <= h + 0.5 && Math.abs(dx) > w) return dx > 0 ? 0 : 2;
      if (Math.abs(dx) <= w + 0.5 && Math.abs(dy) > h) return dy > 0 ? 1 : 3;
      return null;
    };
    const [sx, sy, tx, ty] = before.ends;
    const result = [side(line.source, before.via[0], sx, sy), side(line.target, before.via.at(-1), tx, ty)];
    return result[0] == null && result[1] == null ? null : result;
  }

  // A vég kilépési pontjai: {node: rácspont, direction: a doboztól kifelé mutató irány, side: a doboz oldalán álló pont,
  // reach: a kilépési pont távolsága, extra: többletköltség}. Rögzített, doboz nélküli végnél egyetlen pont, irány nélkül
  // (−1). Ha `reach` nagyobb a rövid kilépésnél (`short`), az is megmarad, de drágábban (szűk hely).
  ports(end, skipping, reach = this.options.margin, short = reach) {
    const {xs, ys, nx, nodeBlock, obstacles} = this;
    const box = this.host(end);
    if (!box) {
      const i = this.index(end.centre.x, xs), j = this.index(end.centre.y, ys);
      return nodeBlock[j * nx + i] > 0 ? [] : [{node: j * nx + i, direction: -1, side: end.centre}];
    }
    // Rögzített hely a dobozon belül: a kilépés a pont vonalában; különben a doboz közepének vonalában.
    const c = end.pinned ? end.centre : {x: (box.x0 + box.x1) / 2, y: (box.y0 + box.y1) / 2};
    const result = [];
    // Oldalanként a közép vonalában (a Circuit vonal csak az oldal közepére csatlakozik: docs/oldal-kozep-torzs-plan.md).
    const places = [];
    for (let side = 0; side < 4; side += 1) if (!end.sides || end.sides.includes(sideNames[side])) places.push([side, c]);
    const distances = reach > short ? [[reach, 0], [short, shortExit]] : [[reach, 0]];
    for (const [side, at] of places) for (const [m, extra] of distances) {
      let onSide, exit;
      if (side === 0) { onSide = {x: box.x1, y: at.y}; exit = {x: box.x1 + m, y: at.y}; }
      else if (side === 2) { onSide = {x: box.x0, y: at.y}; exit = {x: box.x0 - m, y: at.y}; }
      else if (side === 1) { onSide = {x: at.x, y: box.y1}; exit = {x: at.x, y: box.y1 + m}; }
      else { onSide = {x: at.x, y: box.y0}; exit = {x: at.x, y: box.y0 - m}; }
      const i = this.index(exit.x, xs), j = this.index(exit.y, ys);
      if (!(Math.abs(xs[i] - exit.x) < 0.6) || !(Math.abs(ys[j] - exit.y) < 0.6) || nodeBlock[j * nx + i] !== 0) continue;
      // A doboztól a kilépési pontig tartó csonk nem mehet át más dobozon.
      const x0 = Math.min(onSide.x, exit.x), x1 = Math.max(onSide.x, exit.x), y0 = Math.min(onSide.y, exit.y), y1 = Math.max(onSide.y, exit.y);
      let free = true;
      const candidates = this.near(x0, y0, x1, y1);
      for (let k = 0; k < candidates.length; k += 1) {
        const index = candidates[k];
        if (obstacles[index].id === box.id || skipping.has(index)) continue;
        if (x1 > this.kx0[index] && x0 < this.kx1[index] && y1 > this.ky0[index] && y0 < this.ky1[index]) { free = false; break; }
      }
      if (free) result.push({node: j * nx + i, direction: side, side: onSide, reach: m, extra});
    }
    return result;
  }

  // A* a rácson az `i0...i1` × `j0...j1` ablakban. Eredmény: a (finom) rácspontok sora a forrás kilépési pontjától a
  // célig, és a két választott kilépés. Állapot: az élő sávok (`laneX` / `laneY`, a vonal saját sávjai; `all`: minden
  // sáv) metszéspontja és az érkezés iránya; egy lépés a következő élő sávig megy, a közbeeső finom rácsszakaszok
  // tiltását, foglaltságát és kereszteződéseit összegezve.
  search(number, starts, goals, window, bundle, all = false) {
    const heap = this.heap;
    heap.clear();
    if (window.i0 > window.i1 || window.j0 > window.j1) return null;
    const {nx, ny, xs, ys, xWeight, yWeight, nodeBlock, hBlock, vBlock, hUse, vUse, hThrough, vThrough, bundleUse, bundleNodes} = this;
    const m = this.options.margin;
    const rankX = new Int32Array(nx).fill(-1), rankY = new Int32Array(ny).fill(-1);
    let ax, ay;
    if (all || !this.thin) {
      ax = new Int32Array(window.i1 - window.i0 + 1); ay = new Int32Array(window.j1 - window.j0 + 1);
      for (let k = 0; k < ax.length; k += 1) ax[k] = window.i0 + k;
      for (let k = 0; k < ay.length; k += 1) ay[k] = window.j0 + k;
    } else {
      const ownX = new Set(), ownY = new Set(), listX = [], listY = [];
      for (const end of starts) { ownX.add(end.node % nx); ownY.add(Math.floor(end.node / nx)); }
      for (const end of goals) { ownX.add(end.node % nx); ownY.add(Math.floor(end.node / nx)); }
      for (let i = window.i0; i <= window.i1; i += 1) if (this.laneX[i] || ownX.has(i)) listX.push(i);
      for (let j = window.j0; j <= window.j1; j += 1) if (this.laneY[j] || ownY.has(j)) listY.push(j);
      ax = Int32Array.from(listX); ay = Int32Array.from(listY);
    }
    for (let rank = 0; rank < ax.length; rank += 1) rankX[ax[rank]] = rank;
    for (let rank = 0; rank < ay.length; rank += 1) rankY[ay[rank]] = rank;
    const wide = ax.length, tall = ay.length;
    if (!wide || !tall) return null;
    // Ritkított sávokon a sávok súlya egyforma: a doboz melletti sáv 3%-os felára ott nem dönt (a ritkítás már a
    // legszabadabb sávot hagyta meg), viszont hosszú úton a becslést annyira alulmúlná, hogy a keresés szétterül.
    const even = this.thin && !all;
    // …és a becslés kicsit túlsúlyozva (a talált út legfeljebb ennyivel drágább a legjobbnál): sok keresztezett
    // vonal között a pontos keresés minden kitérőt végigpróbálna.
    const greed = even ? greedy : 1;
    const need = wide * tall * 4;
    if (this.best.length < need) {
      // Új munkaterület (a régi bélyegei nem kellenek: minden keresés száma egyedi).
      const size = Math.max(need, this.best.length * 2);
      this.best = new Float64Array(size); this.from = new Int32Array(size).fill(-1); this.stamp = new Int32Array(size).fill(-1);
    }
    const best = this.best, from = this.from, stamp = this.stamp;
    const cell = node => {
      const ri = rankX[node % nx], rj = rankY[Math.floor(node / nx)];
      return ri >= 0 && rj >= 0 ? rj * wide + ri : -1;
    };
    const goalCount = goals.length;
    const goalCells = new Int32Array(goalCount), goalDirection = new Int32Array(goalCount);
    const goalX = new Float64Array(goalCount), goalY = new Float64Array(goalCount);
    for (let k = 0; k < goalCount; k += 1) {
      const node = goals[k].node;
      goalCells[k] = cell(node); goalDirection[k] = goals[k].direction;
      goalX[k] = xs[node % nx]; goalY[k] = ys[Math.floor(node / nx)];
    }
    const visit = (state, g, parent) => {
      if (stamp[state] === number && best[state] <= g) return;
      stamp[state] = number; best[state] = g; from[state] = parent;
      const place = state >> 2;
      const x = xs[ax[place % wide]], y = ys[ay[(place / wide) | 0]];
      let least = Infinity;
      for (let k = 0; k < goalCount; k += 1) {
        const dx = Math.abs(goalX[k] - x), dy = Math.abs(goalY[k] - y);
        // Ha a cél egyik tengelyen sincs egy vonalban, legalább egy törés még kell.
        const value = dx + dy + (dx > 0.5 && dy > 0.5 ? bendCost : 0);
        if (value < least) least = value;
      }
      heap.push(g + least * greed, g, state);
    };
    for (const start of starts) {
      const place = cell(start.node);
      if (place < 0) continue;
      if (start.direction < 0) { for (let d = 0; d < 4; d += 1) visit(place * 4 + d, 0, -1); }
      else visit(place * 4 + start.direction, (start.reach ?? m) + (start.extra ?? 0), -1);
    }
    const trunk = bundle != null ? this.bundleTrunk.get(bundle) : undefined;
    const hasBundle = bundle != null;
    let foundCost = 0, foundState = -1, foundGoal = -1;
    while (heap.size > 0) {
      if (foundState >= 0 && heap.f[0] >= foundCost) break;
      heap.pop();
      const state = heap.outState, g = heap.outG, place = state >> 2, d = state & 3;
      if (stamp[state] !== number || best[state] < g) continue;
      // Cél: a kilépési pontba a doboz felé (befelé) fordulva kell megérkezni; szemből nem lehet.
      for (let k = 0; k < goalCount; k += 1) {
        if (goalCells[k] !== place) continue;
        let total = g;
        const direction = goalDirection[k];
        if (direction >= 0) {
          if (d === direction) continue;
          total += (goals[k].reach ?? m) + (goals[k].extra ?? 0) + (d === (direction + 2) % 4 ? 0 : bendCost);
        }
        if (foundState < 0 || total < foundCost) { foundCost = total; foundState = state; foundGoal = k; }
      }
      const ri = place % wide, rj = (place / wide) | 0, i = ax[ri], j = ay[rj];
      const back = (d + 2) % 4;
      for (let nd = 0; nd < 4; nd += 1) {
        if (nd === back) continue;
        const nri = ri + stepX[nd], nrj = rj + stepY[nd];
        if (nri < 0 || nri >= wide || nrj < 0 || nrj >= tall) continue;
        let cost = nd !== d ? bendCost : 0, blocked = false;
        if (nd !== d && trunk !== undefined && trunk.has(j * nx + i)) cost += forkBend;
        if (nd % 2 === 0) {
          const target = ax[nri], step = target > i ? 1 : -1, weight = even ? 1 : yWeight[j], row = j * nx;
          let k = i;
          while (k !== target) {
            const next = k + step, node = row + next, edge = row + (k < next ? k : next);
            if (nodeBlock[node] > 0 || hBlock[edge] > 0) { blocked = true; break; }
            const length = Math.abs(xs[next] - xs[k]);
            cost += length * weight;
            const used = hUse[edge];
            if (used > 0) {
              // A saját törzsével (közös kötegével) futás nem kerül többe; más vonallal közös sáv igen.
              const own = hasBundle && bundleUse.get(edge * 2)?.has(bundle) === true;
              cost += own ? -length * 0.05 : length * shareCost * (used < 4 ? used : 4);
            }
            // A saját kötegéről leágazás nem kereszteződés.
            if (vThrough[node] > 0 && !(hasBundle && bundleNodes.get(node)?.has(bundle) === true)) cost += crossingCost;
            k = next;
          }
        } else {
          const target = ay[nrj], step = target > j ? 1 : -1, weight = even ? 1 : xWeight[i];
          let k = j;
          while (k !== target) {
            const next = k + step, node = next * nx + i, edge = (k < next ? k : next) * nx + i;
            if (nodeBlock[node] > 0 || vBlock[edge] > 0) { blocked = true; break; }
            const length = Math.abs(ys[next] - ys[k]);
            cost += length * weight;
            const used = vUse[edge];
            if (used > 0) {
              const own = hasBundle && bundleUse.get(edge * 2 + 1)?.has(bundle) === true;
              cost += own ? -length * 0.05 : length * shareCost * (used < 4 ? used : 4);
            }
            if (hThrough[node] > 0 && !(hasBundle && bundleNodes.get(node)?.has(bundle) === true)) cost += crossingCost;
            k = next;
          }
        }
        if (blocked) continue;
        visit((nrj * wide + nri) * 4 + nd, g + cost, state);
      }
    }
    if (foundState < 0) return null;
    const corners = [];
    let state = foundState, seed = 0;
    while (state >= 0) {
      const place = state >> 2;
      corners.push(ay[(place / wide) | 0] * nx + ax[place % wide]); seed = state & 3; state = from[state];
    }
    corners.reverse();
    // A finom rács pontjai az élő sávok közti lépések mentén (a foglaltság ezeken számol).
    const path = [corners[0]];
    for (let c = 1; c < corners.length; c += 1) {
      const next = corners[c];
      let now = path[path.length - 1];
      const step = Math.floor(now / nx) === Math.floor(next / nx) ? (next > now ? 1 : -1) : (next > now ? nx : -nx);
      while (now !== next) { now += step; path.push(now); }
    }
    const first = path[0];
    const start = starts.find(item => item.node === first && (item.direction < 0 || item.direction === seed));
    if (!start) return null;
    return {path, start, goal: goals[foundGoal]};
  }

  // A köteg törzse (`bundleTrunk`) egy útból, a közös doboztól indulva (`path`: finom rácspontok): az első egyenes
  // szakasz a törés pontja nélkül, és a törés utáni egyenes folytatása az első akadályig. Egyenes (törés nélküli) útból
  // nincs törzs: a következő megtört vonal adja.
  trunkNodes(path) {
    if (path.length < 3) return null;
    const {nx, ny, nodeBlock} = this, step = path[1] - path[0];
    let k = 1;
    while (k + 1 < path.length && path[k + 1] - path[k] === step) k += 1;
    if (!(k + 1 < path.length)) return null;
    const trunk = new Set(path.slice(0, k));
    const corner = path[k], horizontal = Math.abs(step) === 1, row = Math.floor(corner / nx);
    let node = corner + step;
    while (node >= 0 && node < nx * ny && (!horizontal || Math.floor(node / nx) === row) && nodeBlock[node] === 0) {
      trunk.add(node); node += step;
    }
    return trunk;
  }

  // A köteg közös elágazási oszlopa (`bundleTrunk`): a közös doboz kilépési pontjától (`port`) a kilépés irányában a
  // legközelebbi társ-vég (a köteg többi vonalának másik doboza) felé eső rés közepéhez legközelebbi rácsvonalig tart a
  // törzs; ezen, és az oszlopon túli egyenes folytatásán a köteg vonala csak drágán fordulhat. Null, ha nincs előre eső
  // társ-vég vagy a résben nincs rácsvonal.
  forkColumn(bundle, port, hubAtSource) {
    if (port.direction < 0) return null;
    const {nx, ny, xs, ys, nodeBlock, options} = this;
    const horizontal = port.direction % 2 === 0;
    const direction = horizontal ? stepX[port.direction] : stepY[port.direction];
    const step = horizontal ? direction : direction * nx;
    const start = horizontal ? xs[port.node % nx] : ys[Math.floor(port.node / nx)];
    let nearest = Infinity, label = 0;
    for (const line of this.lines) {
      if (line.bundle !== bundle) continue;
      label = Math.max(label, labelAlong(line.label, horizontal));
      const other = hubAtSource ? line.target : line.source, o = this.host(other);
      const edge = o ? (horizontal ? (direction > 0 ? o.x0 : o.x1) : (direction > 0 ? o.y0 : o.y1)) : (horizontal ? other.centre.x : other.centre.y);
      const ahead = (edge - start) * direction;
      if (ahead > options.margin) nearest = Math.min(nearest, ahead);
    }
    if (!Number.isFinite(nearest)) return null;
    // Feliratos köteg: az elágazás a közös doboz felé tolódik, hogy az ágakon a felirat elférjen (a rés közepéig).
    const wanted = label > 0 ? Math.min(nearest / 2, Math.max(options.margin, nearest - label)) : nearest / 2;
    // A rés közepéhez legközelebbi rácspont a kilépés sorában (a doboztól és a céltól legalább fél margónyira).
    const trunk = new Set(), walked = [], row = Math.floor(port.node / nx);
    let node = port.node, column = -1, best = Infinity;
    while (node >= 0 && node < nx * ny && (!horizontal || Math.floor(node / nx) === row) && (node === port.node || nodeBlock[node] === 0)) {
      const along = ((horizontal ? xs[node % nx] : ys[Math.floor(node / nx)]) - start) * direction;
      if (along >= nearest - options.margin / 2) break;
      if (along > options.margin / 2 && Math.abs(along - wanted) < best) { best = Math.abs(along - wanted); column = node; }
      walked.push(node); node += step;
    }
    if (column < 0) return null;
    for (const item of walked) { if (item === column) break; trunk.add(item); }
    // Az oszlopon túli egyenes folytatás az első akadályig.
    node = column + step;
    const columnRow = Math.floor(column / nx);
    while (node >= 0 && node < nx * ny && (!horizontal || Math.floor(node / nx) === columnRow) && nodeBlock[node] === 0) { trunk.add(node); node += step; }
    return trunk;
  }

  // Az `occupy` visszavonása (a köteg első vonala az oszlophoz igazodva újra keres; a jelek csak tőle valók).
  release(path, bundle) {
    const nx = this.nx;
    for (let k = 0; k + 1 < path.length; k += 1) {
      const a = path[k], b = path[k + 1], horizontal = Math.floor(a / nx) === Math.floor(b / nx), edge = Math.min(a, b);
      if (horizontal) { this.hUse[edge] -= 1; this.hThrough[a] -= 1; this.hThrough[b] -= 1; }
      else { this.vUse[edge] -= 1; this.vThrough[a] -= 1; this.vThrough[b] -= 1; }
      this.bundleUse.get(edge * 2 + (horizontal ? 0 : 1))?.delete(bundle);
      this.bundleNodes.get(a)?.delete(bundle); this.bundleNodes.get(b)?.delete(bundle);
    }
  }

  // A levezetett út felvétele a foglaltságba (a későbbi vonalak költségéhez).
  occupy(path, bundle) {
    const nx = this.nx;
    const add = (map, key) => { const set = map.get(key); if (set) set.add(bundle); else map.set(key, new Set([bundle])); };
    for (let k = 0; k + 1 < path.length; k += 1) {
      const a = path[k], b = path[k + 1], horizontal = Math.floor(a / nx) === Math.floor(b / nx), edge = Math.min(a, b);
      if (horizontal) { this.hUse[edge] += 1; this.hThrough[a] += 1; this.hThrough[b] += 1; }
      else { this.vUse[edge] += 1; this.vThrough[a] += 1; this.vThrough[b] += 1; }
      if (bundle != null) { add(this.bundleUse, edge * 2 + (horizontal ? 0 : 1)); add(this.bundleNodes, a); add(this.bundleNodes, b); }
    }
  }

  // MARK: Sávkiosztás

  // Az út szakaszai. `coordinate`: a sáv helye (vízszintes szakasznál y, függőlegesnél x); `low` / `high`: a szakasz két
  // vége a sáv mentén; `limit`: a doboz oldalára kötött szakasz megengedett tartománya (az oldal hossza a sarkok nélkül).
  segments(route) {
    const points = route.points, line = this.lines[route.line];
    if (points.length < 2) return [];
    const inset = 8, result = [];
    for (let k = 0; k < points.length - 1; k += 1) {
      const a = points[k], b = points[k + 1], horizontal = Math.abs(a.y - b.y) < 0.01;
      const segment = {line: route.line, horizontal, coordinate: horizontal ? a.y : a.x,
        low: horizontal ? Math.min(a.x, b.x) : Math.min(a.y, b.y), high: horizontal ? Math.max(a.x, b.x) : Math.max(a.y, b.y),
        pinned: false, limit: null, turnLow: 0, turnHigh: 0, reachLow: 0, reachHigh: 0, bundle: line.bundle};
      const attach = (end, box) => {
        if (!box || end.pinned) { segment.pinned = true; return; }
        const low = horizontal ? box.y0 : box.x0, high = horizontal ? box.y1 : box.x1;
        const cut = Math.min(inset, (high - low) / 4);
        const range = [low + cut, high - cut];
        if (segment.limit) {
          const from = Math.max(segment.limit[0], range[0]), to = Math.min(segment.limit[1], range[1]);
          if (from <= to) segment.limit = [from, to];
        } else segment.limit = range;
      };
      if (k === 0) attach(line.source, route.sourceHost);
      if (k === points.length - 2) attach(line.target, route.targetHost);
      // Circuit vonal: a vég helye az oldalon rögzített (`slots`), a rövid közös törzs előtti szakasz a törzs hosszán túl.
      if (this.slots) {
        if (k === 0) { const slot = this.slots.get(route.line + ">"); if (slot !== undefined) { segment.limit = [slot, slot]; segment.forced = true; } }
        if (k === points.length - 2) { const slot = this.slots.get(route.line + "<"); if (slot !== undefined) { segment.limit = [slot, slot]; segment.forced = true; } }
        if (k > 0 && k === points.length - 3) {
          const floor = this.tailFloors.get(route.line);
          if (floor) {
            segment.limit = floor; segment.forced = true; segment.away = this.tailAway.get(route.line);
            // A rövid törzs ágainak sorrendjéhez: a csoport (jel + az összefutás helye), és honnan, milyen messziről jön.
            const along = p => horizontal ? p.x : p.y, across = p => horizontal ? p.y : p.x, from = along(a) - along(b);
            // `inside`: az előző szakasz a doboz felől jön (a sávoktól a doboz felé eső oldalról).
            const inside = k > 0 && Math.sign(across(points[k - 1]) - across(a)) === -segment.away;
            segment.branch = {group: line.tail + "|" + (horizontal ? "h" : "v") + segment.away + "|" + Math.round(along(b)) + "|" + Math.sign(from), span: Math.abs(from), inside};
          }
        }
        // Circuit vég: a vég előtti (az oldallal párhuzamos) szakasz legalább a kilépési távolságra a doboztól (az egyenes
        // vég elfér előtte); ha az nem fér a szakasz helyére, a szűk (rövid) kilépésre.
        for (const [index, key] of [[1, ">"], [points.length - 3, "<"]]) {
          const floor = k === index && k > 0 && k < points.length - 2 ? this.arrowFloors.get(route.line + key) : undefined;
          if (!floor) continue;
          const [low, high] = segment.limit ?? [-Infinity, Infinity];
          for (const range of floor.ranges) {
            const both = [Math.max(low, range[0]), Math.min(high, range[1])];
            if (both[0] > both[1]) continue;
            segment.limit = both; segment.forced = true; segment.away ??= floor.away;
            break;
          }
        }
      }
      // A szomszédos szakaszok iránya és hossza a két végen (a sorrendhez).
      const turn = (corner, far) => {
        const delta = horizontal ? far.y - corner.y : far.x - corner.x;
        return [sign(delta), Math.abs(delta)];
      };
      const along = p => horizontal ? p.x : p.y;
      const before = k > 0 ? turn(a, points[k - 1]) : [0, 0], after = k < points.length - 2 ? turn(b, points[k + 2]) : [0, 0];
      if (along(a) <= along(b)) { [segment.turnLow, segment.reachLow] = before; [segment.turnHigh, segment.reachHigh] = after; }
      else { [segment.turnLow, segment.reachLow] = after; [segment.turnHigh, segment.reachHigh] = before; }
      result.push(segment);
    }
    return result;
  }

  // A sávban szabad tartomány a `coordinate` körül a `low...high` szakaszon (a dobozok tiltott sávjai között).
  corridor(horizontal, coordinate, low, high) {
    let least = coordinate - 2000, most = coordinate + 2000;
    const obstacles = this.obstacles;
    // Csak a ±2000-es sávba eső akadály változtathat a határokon.
    const candidates = horizontal ? this.near(low, least, high, most) : this.near(least, low, most, high);
    for (let k = 0; k < candidates.length; k += 1) {
      const index = candidates[k];
      if (obstacles[index].dot) continue;
      const a0 = horizontal ? this.kx0[index] : this.ky0[index], a1 = horizontal ? this.kx1[index] : this.ky1[index];
      const c0 = horizontal ? this.ky0[index] : this.kx0[index], c1 = horizontal ? this.ky1[index] : this.kx1[index];
      if (!(a1 > low && a0 < high)) continue;
      if (c0 < coordinate - 0.01 && c1 > coordinate + 0.01) continue; // a sáv a dobozon belül fut: a vonalnak nem akadály
      if (c1 <= coordinate + 0.01) least = Math.max(least, c1);
      if (c0 >= coordinate - 0.01) most = Math.min(most, c0);
    }
    return [least, most];
  }

  // A Circuit vonalak végeinek helye az oldalon (docs/oldal-kozep-torzs-plan.md): oldalanként (doboz, oldal) a befutó
  // vonalak kinézetenként a közép körül (a leggyakoribb a közepén, a többi `spacing` távolságra felváltva), az indulók
  // ugyanígy – ha az oldalon befutó is van, az oldal harmadánál. A rövid közös törzsbe (`tail`) futó, legalább kéttagú
  // csoportban a törzs előtti szakasz a törzs hosszán (`tailLength`) túl, hogy az ág ferdén érkezhessen.
  circuitSlots(routes) {
    const {lines, options} = this;
    this.slots = new Map(); this.tailFloors = new Map(); this.tailAway = new Map(); this.arrowFloors = new Map();
    const sides = new Map(), ends = [], totals = new Map();
    routes.forEach((route, r) => {
      const line = lines[route.line];
      if (route.points.length < 2) return;
      for (const atSource of [true, false]) {
        const end = atSource ? line.source : line.target, host = atSource ? route.sourceHost : route.targetHost;
        if (!host || end.pinned) continue;
        const p = atSource ? route.points[0] : route.points[route.points.length - 1];
        const side = Math.abs(p.x - host.x1) < .6 ? 0 : Math.abs(p.x - host.x0) < .6 ? 2 : Math.abs(p.y - host.y1) < .6 ? 1 : Math.abs(p.y - host.y0) < .6 ? 3 : -1;
        if (side < 0) continue;
        const key = host.id + "|" + side;
        let entry = sides.get(key);
        if (!entry) sides.set(key, entry = {host, side, in: new Map(), out: new Map(), tails: new Map(), heading: 0, from: new Map()});
        // Az induló vonal merre tart az oldal mentén (a doboztól a második töréspont felé): az induló hely erre esik.
        if (atSource && route.points.length > 2) {
          const level = side % 2 === 0, next = route.points[2];
          entry.heading += Math.sign((level ? next.y - (host.y0 + host.y1) / 2 : next.x - (host.x0 + host.x1) / 2));
        }
        const role = atSource ? entry.out : entry.in, total = host.id + "|" + (atSource ? "out" : "in") + "|" + line.look;
        totals.set(total, (totals.get(total) ?? 0) + 1);
        role.set(line.look, (role.get(line.look) ?? 0) + 1);
        // Honnan érkezik (merre tart) a vonal az oldal mentén: a végtől visszafelé az első pont, amely az oldal mentén
        // máshol áll; egyenes vonalnál a másik vég közepe. Kinézetenként átlagolva ez adja a helyek sorrendjét.
        {
          const level = side % 2 === 0, along = q => level ? q.y : q.x, points = route.points;
          let from = along(atSource ? line.target.centre : line.source.centre);
          for (let k = 1; k < points.length; k++) {
            const q = atSource ? points[k] : points[points.length - 1 - k];
            if (Math.abs(along(q) - along(p)) > .6) { from = along(q); break; }
          }
          const tally = (atSource ? "out|" : "in|") + line.look, sum = entry.from.get(tally) ?? [0, 0];
          sum[0] += from; sum[1] += 1; entry.from.set(tally, sum);
        }
        if (!atSource && line.tail != null) entry.tails.set(line.tail, (entry.tails.get(line.tail) ?? 0) + 1);
        ends.push({route, key, atSource, look: line.look, tail: atSource ? null : line.tail});
      }
    });
    const slotOf = new Map();
    for (const [key, entry] of sides) {
      const {host, side} = entry, level = side % 2 === 0;
      const whole = (counts, look) => totals.get(host.id + "|" + (counts === entry.in ? "in" : "out") + "|" + look) ?? 0;
      const low = level ? host.y0 : host.x0, high = level ? host.y1 : host.x1, inset = Math.min(8, (high - low) / 4);
      const centre = (low + high) / 2, third = (high - low) / 6;
      // A leggyakoribb kinézet (holtversenyben a doboz egészén gyakoribb, majd a jel szerint) a `base` helyre kerül, a
      // többi mellé, a vonalaik iránya szerinti sorrendben (honnan érkeznek az oldal mentén, `from`): így a különböző
      // dobozokból jövő vonalak nem keresztezik egymást a doboz előtt. Visszaadja az eltolásokat.
      const spread = (counts, base) => {
        const role = counts === entry.in ? "in" : "out";
        const ranked = [...counts].sort((a, b) => b[1] - a[1] || whole(counts, b[0]) - whole(counts, a[0]) || (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0)).map(([look]) => look);
        const from = look => { const [sum, n] = entry.from.get(role + "|" + look) ?? [0, 0]; return n ? sum / n : (low + high) / 2; };
        const ordered = ranked.map((look, rank) => ({look, rank, from: from(look)})).sort((a, b) => a.from - b.from || a.rank - b.rank);
        const middle = ordered.findIndex(item => item.rank === 0), offsets = [];
        ordered.forEach((item, j) => {
          const offset = (j - middle) * options.spacing;
          offsets.push(offset);
          slotOf.set(key + "|" + role + "|" + item.look, Math.min(Math.max(base + offset, low + inset), high - inset));
        });
        return offsets;
      };
      const incoming = spread(entry.in, centre);
      // Az induló az oldal harmadánál, a befutók szétosztásának másik oldalán, tőlük legalább egy sávköznyire.
      let base = centre;
      if (entry.in.size) {
        const up = Math.max(...incoming), down = Math.min(...incoming), sign = entry.heading !== 0 ? Math.sign(entry.heading) : up > -down ? -1 : 1;
        base = centre + sign * Math.max(third, (sign > 0 ? up : -down) + options.spacing);
      }
      spread(entry.out, base);
    }
    for (const item of ends) {
      // Circuit vég (`reachOf`): az előtte futó, az oldallal párhuzamos szakasz ne kerüljön a kilépési pontnál közelebb.
      const exit = this.reachOf(lines[item.route.line], item.atSource ? 0 : 1);
      if (exit > options.margin) {
        const {host, side} = sides.get(item.key);
        const edge = side === 0 ? host.x1 : side === 2 ? host.x0 : side === 1 ? host.y1 : host.y0, sign = side === 0 || side === 1 ? 1 : -1;
        const short = this.shortOf(lines[item.route.line], item.atSource ? 0 : 1), range = d => sign > 0 ? [edge + d, Infinity] : [-Infinity, edge - d];
        this.arrowFloors.set(item.route.line + (item.atSource ? ">" : "<"), {away: sign, ranges: short < exit ? [range(exit), range(short)] : [range(exit)]});
      }
      const slot = slotOf.get(item.key + "|" + (item.atSource ? "out" : "in") + "|" + item.look);
      if (slot !== undefined) this.slots.set(item.route.line + (item.atSource ? ">" : "<"), slot);
      if (item.tail == null || item.route.points.length < 4) continue;
      const entry = sides.get(item.key);
      if ((entry.tails.get(item.tail) ?? 0) < 2) continue;
      // A törzs előtti szakasz távolsága az oldaltól: a törzs hossza + 12 és a törzs hossza + amennyit a 60°-os ferde
      // szakasz a szakasz hosszán (`span`) befut – így az ág ferde szakasza pont az összefutási pontban ér a törzsbe.
      // A doboz-akadályok közti folyosón belül; ha ez nem fér bele, csak a minimális távolság marad.
      const {host, side} = entry, level = side % 2 === 0;
      const length = entry.tailLength ??= tailLength(this.obstacles, host, side);
      const points = item.route.points, before = points[points.length - 3];
      const span = slot === undefined ? 0 : Math.abs((level ? before.y : before.x) - slot);
      const reach = level ? span / Math.sqrt(3) : span * Math.sqrt(3), near = Math.max(length + 12, exit), far = length + Math.max(0, reach - 2);
      const edge = side === 0 ? host.x1 : side === 2 ? host.x0 : side === 1 ? host.y1 : host.y0, sign = side === 0 || side === 1 ? 1 : -1;
      let window = far >= near ? [edge + sign * near, edge + sign * far] : [edge + sign * near, edge + sign * Infinity];
      if (sign < 0) window = [window[1], window[0]];
      if (slot !== undefined && far >= near) {
        const at = level ? before.x : before.y, low = Math.min(slot, level ? before.y : before.x), high = Math.max(slot, level ? before.y : before.x);
        const [least, most] = this.corridor(!level, Math.min(Math.max(at, window[0]), window[1]), low, high);
        const narrowed = [Math.max(window[0], least), Math.min(window[1], most)];
        window = narrowed[0] <= narrowed[1] ? narrowed : sign > 0 ? [edge + near, Infinity] : [-Infinity, edge - near];
      }
      this.tailFloors.set(item.route.line, window); this.tailAway.set(item.route.line, sign);
    }
  }

  nudge(routes) {
    const {lines, options} = this;
    this.circuitSlots(routes);
    const all = [];
    for (const route of routes) for (const segment of this.segments(route)) all.push(segment);
    // A helyükön maradó vonalak szakaszai: foglalt helyek.
    const taken = [];
    for (const path of this.fixed) {
      for (let k = 0; k + 1 < path.length; k += 1) {
        const a = path[k], b = path[k + 1];
        if (Math.abs(a.y - b.y) < 0.01) taken.push({horizontal: true, coordinate: a.y, low: Math.min(a.x, b.x), high: Math.max(a.x, b.x)});
        else if (Math.abs(a.x - b.x) < 0.01) taken.push({horizontal: false, coordinate: a.x, low: Math.min(a.y, b.y), high: Math.max(a.y, b.y)});
      }
    }
    const coordinates = all.map(segment => segment.coordinate);
    // Feliratos vonal: a felirat a leghosszabb szakaszra kerül (geometry.js labelPiece); ez a szakasz szélesebb sávot kap.
    const longest = new Map();
    all.forEach((segment, index) => {
      if (!lines[segment.line].label) return;
      const best = longest.get(segment.line);
      if (best === undefined || segment.high - segment.low > all[best].high - all[best].low) longest.set(segment.line, index);
    });
    const halfOf = index => longest.get(all[index].line) === index ? labelHalf(lines[all[index].line].label, all[index].horizontal) : 0;
    // Sávonként: az átfedő szakaszok csoportjai.
    const lanes = new Map();
    all.forEach((segment, index) => {
      if (!(segment.high - segment.low > 0.01)) return;
      const key = (segment.horizontal ? "h" : "v") + String(roundAway(segment.coordinate * 2) + 0);
      const list = lanes.get(key);
      if (list) list.push(index); else lanes.set(key, [index]);
    });
    const place = cluster => {
      if (!cluster.length) return [];
      const first = all[cluster[0]], horizontal = first.horizontal, coordinate = first.coordinate;
      let low = Infinity, high = -Infinity;
      for (const index of cluster) { low = Math.min(low, all[index].low); high = Math.max(high, all[index].high); }
      // Közös törzs: az azonos jelű, ugyanonnan induló szakaszok egy helyet kapnak.
      const units = [], unitOf = new Map();
      for (const index of cluster) {
        if (all[index].pinned) continue;
        const bundle = all[index].bundle;
        if (bundle != null) {
          const unit = unitOf.get(bundle);
          if (unit !== undefined) { units[unit].push(index); continue; }
          unitOf.set(bundle, units.length);
        }
        units.push([index]);
      }
      const pinned = [];
      for (const index of cluster) if (all[index].pinned) pinned.push(all[index].coordinate);
      for (const item of taken) {
        if (item.horizontal === horizontal && item.high > low && item.low < high && Math.abs(item.coordinate - coordinate) < options.spacing * (units.length + 2)) pinned.push(item.coordinate);
      }
      if (units.length <= 1 && !pinned.length) return [];
      if (!units.length) return [];
      const key = unit => {
        const s = all[unit[0]];
        const one = s.turnLow + s.turnHigh;
        const two = (s.turnHigh < 0 ? s.high : s.turnHigh > 0 ? -s.high : 0) + (s.turnLow < 0 ? -s.low : s.turnLow > 0 ? s.low : 0);
        const three = (s.turnHigh < 0 ? -s.reachHigh : s.turnHigh > 0 ? s.reachHigh : 0) + (s.turnLow < 0 ? -s.reachLow : s.turnLow > 0 ? s.reachLow : 0);
        return [one, two, three, lines[s.line].id];
      };
      const ordered = units.map(unit => ({unit, key: key(unit)})).sort((a, b) => {
        for (let k = 0; k < 4; k += 1) if (a.key[k] !== b.key[k]) return a.key[k] < b.key[k] ? -1 : 1;
        return 0;
      }).map(item => item.unit);
      let [least, most] = this.corridor(horizontal, coordinate, low, high);
      // A doboz oldalára kötött szakaszok: az oldal hosszán belül (ha a csoport tagjainak van közös tartománya).
      let common = null, disjoint = false;
      for (const index of cluster) {
        const limit = all[index].limit;
        if (!limit) continue;
        if (common) {
          const a = Math.max(common[0], limit[0]), b = Math.min(common[1], limit[1]);
          if (a <= b) common = [a, b]; else disjoint = true;
        } else common = limit;
      }
      if (common && !disjoint) { least = Math.max(least, common[0]); most = Math.min(most, common[1]); }
      if (most < least) { least = coordinate; most = coordinate; }
      const count = ordered.length;
      // Feliratos szakasz a csoportban: a szomszédjától a felirat fél vastagságával (és egy kis réssel) távolabb áll;
      // ha nem fér el, arányosan szűkül (a foglalt helyek kihagyása itt nincs).
      const halves = longest.size ? ordered.map(unit => Math.max(0, ...unit.map(halfOf))) : null;
      if (halves && halves.some(value => value > 0)) {
        const gaps = [];
        for (let k = 0; k + 1 < count; k += 1) gaps.push(Math.max(options.spacing, halves[k] + halves[k + 1] + 4));
        const total = gaps.reduce((sum, value) => sum + value, 0), room = Math.max(0, most - least);
        const scale = total > room ? (total ? room / total : 0) : 1, span = total * scale;
        let position = Math.min(Math.max(coordinate - span / 2, least), Math.max(least, most - span));
        const slots = [position];
        for (const gap of gaps) slots.push(position += gap * scale);
        const result = [];
        ordered.forEach((unit, k) => {
          for (const index of unit) {
            let value = slots[k];
            const limit = all[index].limit;
            if (limit) value = Math.min(Math.max(value, limit[0]), limit[1]);
            result.push([index, value]);
          }
        });
        return result;
      }
      const step = count > 1 ? Math.min(options.spacing, (most - least) / (count - 1)) : options.spacing;
      const start = Math.min(Math.max(coordinate - step * (count - 1) / 2, least), Math.max(least, most - step * (count - 1)));
      // Helyek sorban; a foglalt helyek közelébe eső kimarad, amíg van hely.
      let slots = [], position = start;
      while (slots.length < count && position <= most + 0.01) {
        const at = position;
        if (!pinned.some(value => Math.abs(value - at) < step * 0.6)) slots.push(position);
        if (step < 0.5) break;
        position += step;
      }
      // Nem fért el a foglalt helyek kihagyásával: egyenletesen, a foglaltságtól függetlenül.
      if (slots.length < count) slots = ordered.map((_, k) => start + step * k);
      const result = [];
      ordered.forEach((unit, k) => {
        for (const index of unit) {
          let value = slots[k];
          const limit = all[index].limit;
          if (limit) value = Math.min(Math.max(value, limit[0]), limit[1]);
          result.push([index, value]);
        }
      });
      return result;
    };
    for (const laneKey of [...lanes.keys()].sort()) {
      const members = lanes.get(laneKey).sort((a, b) => {
        if (all[a].low !== all[b].low) return all[a].low - all[b].low;
        const ida = lines[all[a].line].id, idb = lines[all[b].line].id;
        return ida < idb ? -1 : ida > idb ? 1 : 0;
      });
      let cluster = [], reach = -Infinity;
      const placed = [];
      for (const index of members) {
        if (all[index].low >= reach - 0.01 && cluster.length) { placed.push(...place(cluster)); cluster = []; reach = -Infinity; }
        cluster.push(index); reach = Math.max(reach, all[index].high);
      }
      placed.push(...place(cluster));
      for (const [index, value] of placed) coordinates[index] = value;
    }
    // Circuit vonal: a rögzített hely (oldalközép, a rövid törzs előtti távolság) a sávjában egyedül álló szakaszra is.
    all.forEach((segment, index) => {
      if (segment.forced) coordinates[index] = Math.min(Math.max(coordinates[index], segment.limit[0]), segment.limit[1]);
    });
    // A szorítás egy helyre tolhatta a rövid törzs előtti szakaszokat (ha a sávjuk az ablakon kívül volt): az átfedő,
    // egymáshoz `spacing`-nél közelebbi szakaszok a doboztól kifelé széthúzva, mindegyik a saját ablakán belül
    // (különben a két ág hosszan egymáson futna).
    const floors = [];
    all.forEach((segment, index) => { if (segment.away) floors.push(index); });
    floors.sort((a, b) => coordinates[a] * all[a].away - coordinates[b] * all[b].away || a - b);
    const settled = [];
    for (const index of floors) {
      const segment = all[index];
      for (let attempt = 0; attempt < 8; attempt += 1) {
        const clash = settled.find(other => all[other].horizontal === segment.horizontal && Math.abs(coordinates[other] - coordinates[index]) < options.spacing - 0.01
          && Math.min(all[other].high, segment.high) - Math.max(all[other].low, segment.low) > 1);
        if (clash === undefined) break;
        const wanted = coordinates[clash] + segment.away * options.spacing;
        if (wanted < segment.limit[0] - 0.01 || wanted > segment.limit[1] + 0.01) break;
        coordinates[index] = wanted;
      }
      settled.push(index);
    }
    // Egy szakasz új helyén nem fut dobozon át, és a sávköznél (`margin`) nem megy közelebb egyetlen dobozhoz sem (a
    // vonal saját végeinek dobozai és a kihagyottak kivételével).
    const routeOf = new Map(routes.map(route => [route.line, route]));
    // A két szomszédos (merőleges) szár is: a mostani helyről mért túlsó végükig.
    const laneFree = (index, value) => {
      const g = all[index], route = routeOf.get(g.line);
      if (!route) return false;
      const own = new Set([route.sourceHost?.id, route.targetHost?.id]), now = coordinates[index];
      const free = (a0, a1, b0, b1) => {
        const x0 = g.horizontal ? Math.min(a0, a1) : Math.min(b0, b1), x1 = g.horizontal ? Math.max(a0, a1) : Math.max(b0, b1);
        const y0 = g.horizontal ? Math.min(b0, b1) : Math.min(a0, a1), y1 = g.horizontal ? Math.max(b0, b1) : Math.max(a0, a1);
        for (const candidate of this.near(x0, y0, x1, y1)) {
          const o = this.obstacles[candidate];
          if (o.dot || own.has(o.id) || route.skipped?.has(candidate)) continue;
          const m = options.margin - 0.5;
          if (x1 > o.x0 - m && x0 < o.x1 + m && y1 > o.y0 - m && y0 < o.y1 + m) return false;
        }
        return true;
      };
      return free(g.low, g.high, value, value) && free(g.low, g.low, value, now + g.turnLow * g.reachLow) && free(g.high, g.high, value, now + g.turnHigh * g.reachHigh);
    };
    // Rövid törzs ágai: az ugyanarról az oldalról érkező ágak sávjai a törzs ablakának doboz felőli szélétől kifelé,
    // sávközönként: előbb a doboz felől érkezők, a közelebbről jövővel kezdve, utánuk a túloldalról érkezők, a
    // messzebbről jövővel kezdve – így egyik ág sem vágja át a másik szárát. Ha egy
    // ág nem fér a helyére (doboz), marad, ahol van, és a többi kívül kerül tőle – szükség esetén az ablakán túl is (akkor
    // korábban csatlakozik a törzsbe, de nem keresztez).
    const branches = new Map();
    for (const index of floors) {
      const branch = all[index].branch;
      if (branch) (branches.get(branch.group) ?? branches.set(branch.group, []).get(branch.group)).push(index);
    }
    for (const group of branches.values()) {
      if (group.length < 2) continue;
      const away = all[group[0]].away;
      group.sort((a, b) => {
        const p = all[a].branch, q = all[b].branch;
        if (p.inside !== q.inside) return p.inside ? -1 : 1;
        return (p.inside ? p.span - q.span : q.span - p.span) || a - b;
      });
      const base = away > 0 ? Math.min(...group.map(index => all[index].limit[0])) : Math.max(...group.map(index => all[index].limit[1]));
      let previous = null;
      for (const index of group) {
        const [low, high] = all[index].limit, target = previous === null ? base : previous + away * options.spacing;
        const beyond = value => previous === null || (value - previous) * away >= options.spacing - 0.01;
        const choice = [Math.min(Math.max(target, low), high), coordinates[index], target].find(value => beyond(value) && laneFree(index, value));
        if (choice !== undefined) coordinates[index] = choice;
        previous = coordinates[index];
      }
    }
    // Egymás melletti vég előtti szakaszok sorrendje: ha két átfedő, párhuzamos, egymáshoz közeli (legfeljebb négy
    // sávköznyire futó) szakasz helycseréjével kevesebb a keresztezés (a végeikről induló merőleges szárak a másik
    // szakaszon), és a határaik engedik, helyet cserélnek.
    const stubs = (index, at) => {
      const g = all[index];
      return [[g.low, at, at + g.turnLow * g.reachLow], [g.high, at, at + g.turnHigh * g.reachHigh]];
    };
    const hits = (index, at, other, otherAt) => {
      const o = all[other];
      let count = 0;
      for (const [place, from, to] of stubs(index, at)) {
        if (place <= o.low + .5 || place >= o.high - .5) continue;
        if (Math.min(from, to) < otherAt - .5 && Math.max(from, to) > otherAt + .5) count += 1;
      }
      return count;
    };
    const crossings = (p, pAt, q, qAt) => hits(p, pAt, q, qAt) + hits(q, qAt, p, pAt);

    for (let round = 0; round < 3; round += 1) {
      let swapped = false;
      for (let i = 0; i < floors.length; i += 1) for (let j = i + 1; j < floors.length; j += 1) {
        const p = floors[i], q = floors[j], a = coordinates[p], b = coordinates[q];
        if (all[p].horizontal !== all[q].horizontal || all[p].line === all[q].line || Math.abs(a - b) < 0.01 || Math.abs(a - b) > 4 * options.spacing + 0.01) continue;
        if (Math.min(all[p].high, all[q].high) - Math.max(all[p].low, all[q].low) <= 1) continue;
        const fits = (index, value) => value >= all[index].limit[0] - 0.01 && value <= all[index].limit[1] + 0.01 && laneFree(index, value);
        if (!fits(p, b) || !fits(q, a)) continue;
        if (crossings(p, b, q, a) < crossings(p, a, q, b)) { coordinates[p] = b; coordinates[q] = a; swapped = true; }
      }
      if (!swapped) break;
    }
    // Feliratos szakasz: a más sávba került, túl közel futó párhuzamos szakaszok (más vonalé, nem a köteg társáé)
    // arrébb kerülnek a felirat fél vastagságán túlra, ha a folyosójuk (és a doboz oldala) engedi. A dobozon áthaladó
    // út az újraépítésnél úgyis visszaáll.
    if (longest.size) {
      for (const index of [...longest.values()].sort((a, b) => a - b)) {
        const half = halfOf(index);
        if (!(half > 0)) continue;
        const own = all[index], at = coordinates[index];
        for (let other = 0; other < all.length; other += 1) {
          const s = all[other];
          if (s.line === own.line || s.horizontal !== own.horizontal || s.pinned) continue;
          if (own.bundle != null && s.bundle === own.bundle) continue;
          if (Math.min(s.high, own.high) - Math.max(s.low, own.low) < 20) continue;
          const distance = coordinates[other] - at, need = half + halfOf(other) + 4;
          if (Math.abs(distance) >= need) continue;
          const wanted = at + (distance >= 0 ? 1 : -1) * need;
          if (s.limit && (wanted < s.limit[0] || wanted > s.limit[1])) continue;
          const [least, most] = this.corridor(s.horizontal, coordinates[other], s.low, s.high);
          if (wanted >= least && wanted <= most) coordinates[other] = wanted;
        }
      }
    }
    // Az utak újraépítése a szakaszok új helyéből.
    const result = routes.map(route => route.points);
    let offset = 0;
    routes.forEach((route, r) => {
      const count = Math.max(0, route.points.length - 1);
      if (count > 0) {
        const points = route.points.map(p => ({x: p.x, y: p.y}));
        for (let k = 0; k <= count; k += 1) {
          if (k > 0) { const index = offset + k - 1; if (all[index].horizontal) points[k].y = coordinates[index]; else points[k].x = coordinates[index]; }
          if (k < count) { const index = offset + k; if (all[index].horizontal) points[k].y = coordinates[index]; else points[k].x = coordinates[index]; }
        }
        // Biztonsági ellenőrzés: az eltolt út sem mehet át dobozon; különben a rácson talált út marad.
        if (this.clear(points, route)) result[r] = points;
      }
      offset += count;
    });
    return result;
  }

  // Az út nem megy át dobozon (a saját végei és az azokat tartalmazó konténerek kivételével).
  clear(points, route) {
    const obstacles = this.obstacles, skip = route.skipped;
    const sourceID = route.sourceHost ? route.sourceHost.id : null, targetID = route.targetHost ? route.targetHost.id : null;
    for (let k = 0; k + 1 < points.length; k += 1) {
      const a = points[k], b = points[k + 1];
      const x0 = Math.min(a.x, b.x), x1 = Math.max(a.x, b.x), y0 = Math.min(a.y, b.y), y1 = Math.max(a.y, b.y);
      const candidates = this.near(x0, y0, x1, y1);
      for (let c = 0; c < candidates.length; c += 1) {
        const index = candidates[c], o = obstacles[index];
        if (o.dot || skip.has(index)) continue;
        if (k === 0 && sourceID !== null && o.id === sourceID) continue;
        if (k === points.length - 2 && targetID !== null && o.id === targetID) continue;
        if (x1 > o.x0 + 1 && x0 < o.x1 - 1 && y1 > o.y0 + 1 && y0 < o.y1 - 1) return false;
      }
    }
    return true;
  }

  // MARK: Futás

  // Eredmény: {via: Map(vonal → töréspontok), blocked, nested, unfinished}.
  run() {
    const result = {via: new Map(), blocked: [], nested: [], unfinished: []};
    const {lines, obstacles, hooks} = this;
    if (!lines.length) return result;
    this.buildGrid();
    const {xs, ys, nx, ny} = this;
    // Rövidebb vonalak előbb; azonos bemenetre azonos sorrend.
    const span = line => Math.abs(line.source.centre.x - line.target.centre.x) + Math.abs(line.source.centre.y - line.target.centre.y);
    const spans = lines.map(span);
    const order = lines.map((_, index) => index).sort((a, b) => spans[a] !== spans[b] ? spans[a] - spans[b] : lines[a].id < lines[b].id ? -1 : lines[a].id > lines[b].id ? 1 : 0);
    const routes = [];
    for (let number = 0; number < order.length; number += 1) {
      const index = order[number], line = lines[index];
      // Időkorlát / megszakítás: a hátralévő vonalak útja a mostani marad.
      if ((hooks.deadline != null && Date.now() >= hooks.deadline) || (hooks.cancelled && hooks.cancelled() === true)) {
        result.unfinished = order.slice(number).map(k => lines[k].id).sort();
        break;
      }
      const a = line.source.node, b = line.target.node;
      // Egymásba ágyazott vagy túl közeli dobozok: egyenes vonal (a rajzoló sem vezeti), a töréspontjai törlődnek.
      if (a != null && b != null && (a === b || this.isAncestor(a, b) || this.isAncestor(b, a) || this.tooClose(line))) result.nested.push(line.id);
      else {
        const skipped = this.excluded(line);
        for (const obstacle of skipped) this.mark(obstacle, -1);
        const route = this.routeOne(number, index, skipped);
        for (const obstacle of skipped) this.mark(obstacle, 1);
        if (route) routes.push(route); else result.blocked.push(line.id);
      }
      if (hooks.progress) hooks.progress(number + 1, order.length);
    }
    const nudged = this.nudge(routes);
    routes.forEach((route, r) => {
      const path = simplified(untangled(simplified(nudged[r])));
      let via = path.slice(1, -1);
      // Egyenes vonal: egy pont viszi a sáv helyét (a rajzoló ebből vetíti a két véget).
      if (!via.length && path.length === 2) via = [{x: (path[0].x + path[1].x) / 2, y: (path[0].y + path[1].y) / 2}];
      result.via.set(lines[route.line].id, via);
    });
    result.blocked.sort(); result.nested.sort();
    return result;
  }

  // Egy vonal útja a rácson (a saját akadályai levéve); null, ha nincs szabad út.
  routeOne(number, index, skipped) {
    const {xs, ys, nx, ny} = this, line = this.lines[index];
    let starts = this.ports(line.source, skipped, this.reachOf(line, 0), this.shortOf(line, 0));
    let goals = this.ports(line.target, skipped, this.reachOf(line, 1), this.shortOf(line, 1));
    // Szemben álló dobozok szűk résben (2026-12-14): ha a két szokásos kilépési pont a résben egymáson túl esne (a rés
    // kisebb a két kilépés összegénél), a szemközti oldalak rövid kilépése nem drágább – különben az út a résben
    // hurkot vetne, vagy a doboz mellett kerülne, csak hogy a szokásos kilépés meglegyen.
    const facing = this.facing(line);
    if (facing) {
      const free = (list, side) => list.map(item => item.direction === side && item.extra > 0 && item.reach < facing.reach[side === facing.source ? 0 : 1] ? {...item, extra: 0} : item);
      starts = free(starts, facing.source); goals = free(goals, facing.target);
    }
    // Ragaszkodás az előző úthoz (Circuit): a vég a doboza másik oldalára csak akkor kerül, ha ott érezhetően rövidebb
    // vagy egyszerűbb az út – a többi oldal kilépése drágább (`stickCost`). Így a doboz kis mozgatására (élő vezetés
    // húzás közben is) a vonal nem billeg két oldal között.
    const sides = this.options.stick ? this.previousSides(line) : null;
    if (sides) {
      const extra = stickCost(line);
      const prefer = (list, side) => side == null ? list : list.map(item => item.direction < 0 || item.direction === side ? item : {...item, extra: (item.extra ?? 0) + extra});
      starts = prefer(starts, sides[0]); goals = prefer(goals, sides[1]);
    }
    // Közös törzs: a köteg vonalai ugyanott hagyják el a közös dobozt, ahol az első (a legrövidebb) vonaluk.
    const bundle = line.bundle;
    const hubAtSource = bundle != null && line.source.node != null && bundle.startsWith(line.source.node + "|");
    const known = bundle != null ? this.bundlePort.get(bundle) : undefined;
    if (known) {
      if (hubAtSource) {
        const same = starts.filter(item => item.node === known.node && item.direction === known.direction);
        if (same.length) starts = same;
      } else {
        const same = goals.filter(item => item.node === known.node && item.direction === known.direction);
        if (same.length) goals = same;
      }
    }
    if (!starts.length || !goals.length) return null;
    // Előbb a két vég környékén keres, csak utána az egész rácson.
    const sx = line.source.centre.x, sy = line.source.centre.y, tx = line.target.centre.x, ty = line.target.centre.y;
    const reach = Math.max(240, (Math.abs(sx - tx) + Math.abs(sy - ty)) * 0.6);
    const x0 = Math.min(sx, tx) - reach, x1 = Math.max(sx, tx) + reach, y0 = Math.min(sy, ty) - reach, y1 = Math.max(sy, ty) + reach;
    // A rácsvonalak növekvő sorban: bináris kereséssel (az első ≥ least, híján 0; az utolsó ≤ most, híján az utolsó).
    const firstFrom = (values, least) => {
      let low = 0, high = values.length;
      while (low < high) { const middle = (low + high) >> 1; if (values[middle] >= least) high = middle; else low = middle + 1; }
      return low < values.length ? low : 0;
    };
    const lastTo = (values, most) => {
      let low = 0, high = values.length;
      while (low < high) { const middle = (low + high) >> 1; if (values[middle] <= most) low = middle + 1; else high = middle; }
      return low > 0 ? low - 1 : values.length - 1;
    };
    const near = {i0: firstFrom(xs, x0), i1: lastTo(xs, x1), j0: firstFrom(ys, y0), j1: lastTo(ys, y1)};
    const whole = {i0: 0, i1: nx - 1, j0: 0, j1: ny - 1};
    let found = this.search(number * 4, starts, goals, near, bundle);
    if (!found) found = this.search(number * 4 + 1, starts, goals, whole, bundle);
    // Ritkított sávokon nincs út: a két vég környékén minden sávval (szűk hely, amelyet a ritkítás elzárt).
    if (!found && this.thin) found = this.search(number * 4 + 2, starts, goals, near, bundle, true);
    if (!found) return null;
    this.occupy(found.path, bundle);
    if (bundle != null && !this.bundlePort.has(bundle)) {
      this.bundlePort.set(bundle, hubAtSource ? {node: found.start.node, direction: found.start.direction} : {node: found.goal.node, direction: found.goal.direction});
    }
    if (bundle != null && !this.bundleTrunk.has(bundle)) {
      // A köteg első vonala: a közös oszlop a doboz és a legközelebbi társ-vég közti rés közepén (`forkColumn`);
      // az első vonal ehhez igazodva újra keres. Ha nincs ilyen rés, a törzs az első megtört vonal első szakasza.
      const port = this.bundlePort.get(bundle);
      const column = this.forkColumn(bundle, port, hubAtSource);
      if (column) {
        this.bundleTrunk.set(bundle, column);
        this.release(found.path, bundle);
        const close = hubAtSource ? starts.filter(item => item.node === port.node && item.direction === port.direction) : starts;
        const into = hubAtSource ? goals : goals.filter(item => item.node === port.node && item.direction === port.direction);
        const again = this.search(number * 4 + 3, close, into, whole, bundle);
        if (again) found = again;
        this.occupy(found.path, bundle);
      } else {
        const trunk = this.trunkNodes(hubAtSource ? found.path : found.path.slice().reverse());
        if (trunk) this.bundleTrunk.set(bundle, trunk);
      }
    }
    const points = found.path.map(node => ({x: xs[node % nx], y: ys[Math.floor(node / nx)]}));
    // A doboz oldalán álló pont a rácspont vonalába igazítva: az egymáshoz fél képpontnál közelebbi rácsvonalak
    // egybeolvadnak, a csonk enélkül enyhén ferde volna (a sávkiosztás rossz irányúnak venné, és a vég elcsúszna).
    const aligned = (end, point) => end.direction % 2 === 0 ? {x: end.side.x, y: point.y} : {x: point.x, y: end.side.y};
    if (found.start.direction >= 0) points.unshift(aligned(found.start, points[0]));
    if (found.goal.direction >= 0) points.push(aligned(found.goal, points[points.length - 1]));
    return {line: index, points: simplified(points), sourceHost: this.host(line.source), targetHost: this.host(line.target), skipped};
  }
}

// MARK: Lap szintű vezetés: mely vonalak számolódnak újra

// A lap Circuit vonalainak (részleges) újravezetése.
// - `lines`: [{line, via: [{x, y}], ends, manual}]; `explicit`: név szerint kért vonalak (a kézi jelűek is).
// - `changed`: Map: a megváltozott dobozok azonosítója → **régi** téglalapja (új doboznál null). Az érintett automatikus
//   vonalak számolódnak újra: a dobozra kötöttek, az új helyén átfutók, a régi helyét kikerülők, és minden vonal, amely
//   most dobozon megy át vagy még nincs töréspontja. `all`: minden automatikus vonal.
// A köteg érintett vonalával a köteg többi automatikus vonala is újraszámolódik. A többi vonal a helyén marad, és
// foglalt sávként számít.
function routeScene(obstacles, lines, explicit, changed, all, options, hooks) {
  const byID = new Map();
  for (const o of obstacles) if (!byID.has(o.id)) byID.set(o.id, o);
  const box = end => {
    const o = !end.pinned && end.node != null ? byID.get(end.node) : undefined;
    if (!o || o.dot) return orthoBox(end.centre.x, end.centre.y);
    return orthoBox((o.x0 + o.x1) / 2, (o.y0 + o.y1) / 2, (o.x1 - o.x0) / 2, (o.y1 - o.y0) / 2);
  };
  const drawn = item => {
    const route = orthoRoute(box(item.line.source), box(item.line.target), item.via, item.ends);
    return [route.from, ...route.points, route.to];
  };
  const ancestors = (node, result) => {
    let current = node != null ? byID.get(node)?.parent : null, depth = 0;
    while (current != null && depth < 64) { result.add(current); current = byID.get(current)?.parent; depth += 1; }
  };
  const hits = (path, first, last, x0, y0, x1, y1) => {
    for (let k = first; k + 1 < last; k += 1) {
      const a = path[k], b = path[k + 1];
      if (Math.max(a.x, b.x) > x0 && Math.min(a.x, b.x) < x1 && Math.max(a.y, b.y) > y0 && Math.min(a.y, b.y) < y1) return true;
    }
    return false;
  };
  const reach = options.margin + options.spacing * 2;
  const old = [];
  for (const value of changed.values()) if (value) old.push(value);
  // A dobozok elmozdulása (régi → új közép): az együtt, ugyanannyival mozdult végű vonal töréspontjai érvényben maradnak.
  const shift = node => {
    const before = node != null ? changed.get(node) : null, now = node != null ? byID.get(node) : null;
    if (!before || !now) return null;
    return {x: (now.x0 + now.x1 - before.x0 - before.x1) / 2, y: (now.y0 + now.y1 - before.y0 - before.y1) / 2};
  };
  const picked = [];
  for (const item of lines) {
    let affected = explicit.has(item.line.id);
    if (!affected && !item.manual) {
      affected = all || !item.via.length;
      const a = item.line.source.node, b = item.line.target.node;
      if (!affected && ((a != null && changed.has(a)) || (b != null && changed.has(b)))) {
        const first = shift(a), second = shift(b);
        if (!(first && second && Math.abs(first.x - second.x) < 0.01 && Math.abs(first.y - second.y) < 0.01)) affected = true;
      }
      if (!affected) {
        const path = drawn(item), skip = new Set();
        ancestors(a, skip); ancestors(b, skip);
        for (const o of obstacles) {
          if (o.dot || skip.has(o.id) || o.id === a || o.id === b || (o.owner != null && (o.owner === a || o.owner === b))) continue;
          if (hits(path, 0, path.length, o.x0 + 1, o.y0 + 1, o.x1 - 1, o.y1 - 1)) { affected = true; break; }
        }
        // A saját dobozán is átmehet (a doboz rácsúszott a töréspontokra): a két szélső szakasz kivételével.
        if (!affected && path.length > 3) {
          for (const id of [a, b]) {
            const o = id != null ? byID.get(id) : undefined;
            if (o && !o.dot && hits(path, 1, path.length - 1, o.x0 + 1, o.y0 + 1, o.x1 - 1, o.y1 - 1)) affected = true;
          }
        }
        if (!affected) affected = old.some(o => hits(path, 0, path.length, o.x0 - reach, o.y0 - reach, o.x1 + reach, o.y1 + reach));
      }
    }
    picked.push(affected);
  }
  // A köteg és a rövid közös törzs (Circuit) társai is újravezetődnek: a helyük egymástól függ.
  const hot = new Set(), hotTails = new Set();
  lines.forEach((item, k) => {
    if (!picked[k]) return;
    if (item.line.bundle != null) hot.add(item.line.bundle);
    if (item.line.tail != null) hotTails.add(item.line.tail);
  });
  const chosen = [], fixed = [];
  lines.forEach((item, k) => {
    const companion = !item.manual && ((item.line.bundle != null && hot.has(item.line.bundle)) || (item.line.tail != null && hotTails.has(item.line.tail)));
    if (picked[k] || companion) chosen.push(item); else fixed.push(drawn(item));
  });
  const result = {via: new Map(), ends: new Map(), blocked: [], nested: [], unfinished: []};
  if (!chosen.length) return result;
  const routed = new LineRouter(obstacles, chosen.map(item => item.line), fixed, options, hooks).run();
  for (const item of chosen) {
    const via = routed.via.get(item.line.id);
    if (!via) continue;
    const s = box(item.line.source), t = box(item.line.target);
    result.via.set(item.line.id, via);
    result.ends.set(item.line.id, [s.x, s.y, t.x, t.y]);
  }
  result.blocked = routed.blocked; result.nested = routed.nested; result.unfinished = routed.unfinished;
  return result;
}

// MARK: Kérés → válasz

// `request`: a szerkesztő vezetési kérése ({boxes, lines, only, changed, all, margin, spacing, stick}; a vonalak mind
// Circuit vonalak). `hooks` (mind elhagyható): `deadline`: időpont (epoch ms), amely után a hátralévő vonalak útja a
// mostani marad (→ `unfinished`; híján nincs időkorlát); `cancelled()`: megszakítás, vonalanként kérdezi;
// `progress(kész, összes)`: vonalanként egyszer. Eredmény: {via, at, cleared, blocked, hops, unfinished}.
// A rövid közös törzs hossza (docs/oldal-kozep-torzs-plan.md): legfeljebb 100, és a doboz oldala előtti szabad hely
// (a legközelebbi, az oldallal szemben álló akadályig; a doboz saját feliratai és a csomópontok nem számítanak) fele,
// de ha elfér, legalább 50 (a nyilas vég egyenese, `arrowRun`; az akadály előtt 36 marad), és mindenképp legalább 24.
// A vezető osztály a tesztekhez (Tests/Editor/circuit-tail.mjs: a térbeli index).
export {LineRouter, routeOptions};
export function tailLength(obstacles, host, side) {
  let room = Infinity;
  for (const o of obstacles) {
    if (o.dot || o.id === host.id || o.owner === host.id) continue;
    if (side % 2 === 0 ? !(o.y1 > host.y0 && o.y0 < host.y1) : !(o.x1 > host.x0 && o.x0 < host.x1)) continue;
    if (side === 0 && o.x0 >= host.x1) room = Math.min(room, o.x0 - host.x1);
    else if (side === 2 && o.x1 <= host.x0) room = Math.min(room, host.x0 - o.x1);
    else if (side === 1 && o.y0 >= host.y1) room = Math.min(room, o.y0 - host.y1);
    else if (side === 3 && o.y1 <= host.y0) room = Math.min(room, host.y0 - o.y1);
  }
  return Math.max(24, Math.min(100, Math.max(room / 2, Math.min(arrowRun, room - 36))));
}
// A felirat a kérésben (a szerkesztőtől, geometry.js wireLabelExtent): [szélesség, magasság, mód]; a mód 0: a vonal
// fölött, 1: a vonalban, 2: vízszintesen.
function labelOf(raw) {
  if (!Array.isArray(raw) || raw.length < 3 || !raw.slice(0, 3).every(value => typeof value === "number" && Number.isFinite(value))) return null;
  return {w: Math.max(0, raw[0]), h: Math.max(0, raw[1]), mode: raw[2]};
}
// A felirat helyigénye a vonalra merőlegesen (fél vastagság), a szakasz iránya szerint.
function labelHalf(label, horizontal) {
  if (!label) return 0;
  if (label.mode === 2) return horizontal ? label.h / 2 + 3 : label.w / 2 + 6;
  if (label.mode === 1) return label.h / 2 + 3;
  return label.h + 10;
}
// A felirat helyigénye a vonal mentén (a köteg elágazása után).
const labelAlong = (label, horizontal) => !label ? 0 : (label.mode === 2 && !horizontal ? label.h : label.w) + 24;
export function routeLinesRequest(request, hooks = {}) {
  const boxes = request.boxes ?? [], lines = request.lines ?? [];
  const obstacles = boxes.map(box => ({id: box.id, x0: box.x - box.w / 2, y0: box.y - box.h / 2, x1: box.x + box.w / 2, y1: box.y + box.h / 2,
    parent: box.parent ?? null, dot: box.dot === true, owner: box.owner ?? null}));
  const changed = new Map();
  for (const box of request.changed ?? []) {
    const {x, y, w, h} = box;
    if ([x, y, w, h].every(value => typeof value === "number" && Number.isFinite(value))) {
      changed.set(box.id, {id: box.id, x0: x - w / 2, y0: y - h / 2, x1: x + w / 2, y1: y + h / 2, parent: null, dot: false, owner: null});
    } else changed.set(box.id, null);
  }
  const end = raw => ({node: raw.node ?? null, centre: {x: raw.x, y: raw.y}, pinned: raw.pinned === true || raw.node == null,
    sides: sideNames.includes(raw.side) ? [raw.side] : null});
  const points = via => (via ?? []).map(p => ({x: p[0], y: p[1]}));
  // Circuit vonal előző útja (a töréspontok és a két vég akkori helye): a vezető ragaszkodik az akkori oldalakhoz.
  const previousRoute = line => line.manual !== true && Array.isArray(line.via) && line.via.length &&
    Array.isArray(line.at) && line.at.length === 4 ? {via: points(line.via), ends: line.at} : null;
  // A nyílhegyek hossza (a szerkesztő küldi, geometry.js arrowLength); ha hiányzik, a `heads` és a szélesség szerint.
  const arrowsOf = line => {
    if (Array.isArray(line.arrows)) return [Number(line.arrows[0]) || 0, Number(line.arrows[1]) || 0];
    const width = typeof line.width === "number" && line.width > 0 ? line.width : 2, head = Math.min(width * 6.75, 13.5 + (width - 2) * 2);
    const heads = Array.isArray(line.heads) ? line.heads : [false, true];
    return [heads[0] ? head : 0, heads[1] ? head : 0];
  };
  const scene = lines.map(line => ({
    line: {id: line.id, source: end(line.s), target: end(line.t), width: line.width ?? 2, bundle: line.bundle ?? null, label: labelOf(line.label),
      look: typeof line.look === "string" ? line.look : "", tail: typeof line.tail === "string" ? line.tail : null,
      arrows: arrowsOf(line), before: previousRoute(line)},
    via: points(line.via), ends: line.at ?? null, manual: line.manual === true}));
  const options = {...routeOptions(request.margin ?? 16, request.spacing ?? 12), stick: request.stick !== false};
  const result = routeScene(obstacles, scene, new Set(request.only ?? []), changed, request.all === true, options, hooks);
  // Hidak az egész lapra, a vezetés utáni útvonalakból (az újraszámoltaké az új, a többié a küldött töréspontok).
  const sizes = new Map();
  for (const box of boxes) if (!sizes.has(box.id)) sizes.set(box.id, box);
  const box = raw => {
    const host = raw.node != null ? sizes.get(raw.node) : undefined;
    if (!host || host.dot === true || raw.pinned === true) return orthoBox(raw.x, raw.y);
    return orthoBox(host.x, host.y, host.w / 2, host.h / 2);
  };
  const dropped = new Set([...result.blocked, ...result.nested]);
  const hopLines = [];
  for (const line of lines) {
    if (dropped.has(line.id)) continue;
    const fresh = result.via.get(line.id);
    hopLines.push({id: line.id, source: box(line.s), target: box(line.t), via: fresh ?? points(line.via),
      ends: fresh ? result.ends.get(line.id) : line.at ?? null, width: line.width ?? 2, bundle: line.bundle ?? null});
  }
  const via = {}, at = {};
  for (const [id, list] of result.via) via[id] = list.map(p => [rounded2(p.x), rounded2(p.y)]);
  for (const [id, ends] of result.ends) at[id] = ends;
  return {via, at, cleared: [...result.blocked, ...result.nested].sort(), blocked: result.blocked, hops: orthoHops(hopLines),
    unfinished: result.unfinished};
}
