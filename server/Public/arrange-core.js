// A dobozok rendezése (`/api/arrange`) a böngészőben: DOM és Vue nélkül, Web Workerben és Node-ban is fut.
// A Swift párjai – pontosan egyezniük kell (Tests/Fixtures/arrange-core.json, Tests/Editor/arrange-core.mjs):
//   SheetRequests.swift ArrangeRequest.answer()                          → arrangeRequest
//   McpStyle.swift      Worksheet.arrange(_:kept:only:inside:), makeRoom → arrangeSheet, makeRoom
//   McpOutline.swift    Outline.placement, arrange, layers, grid, tree, radial, scatter, separated, textSize, outside
//   Rendering.swift     outsideTextBoxes, occupiedTextBoxes              → occupiedTextBoxes
//   StaticBoxes.swift   staticBelowHeight, plainCommentLayout, sansLetter, sansWidth (a `sansWidths` táblával)
//   DrawingModel.swift  Idea / Connection / Worksheet init(from:)        → decodeNode, decodeEdge, decodeSheet
// A név és a megjegyzés tördelése a geometry.js közös függvényeivel megy (nameLayout, commentRows, textWidth, wrapText).
import {nameLayout, textWidth, commentRows, wrapText} from "./geometry.js?v=81";

// Az elrendezések a Swift sorrendjében (OutlineLayout.allCases).
export const arrangeLayouts = ["down", "right", "grid", "radial", "playful", "layered"];

const labelPadding = 48, siblingGap = 32, levelGap = 80, rootGap = 64, gridGap = 40, padding = 24;
const separateByGridFrom = 200;

// Megszakítás (hooks.cancelled): a rendezés kivétellel áll le, az eredmény null.
const cancelledMark = Symbol("cancelled");
// A vázlat hibája (OutlineError): a szerver ilyenkor üres választ ad.
class OutlineError extends Error {}

// Swift `.rounded()`: a fél a nullától távolodva kerekít (a Math.round negatív félnél fölfelé).
const rounded = value => value < 0 ? -Math.floor(-value + 0.5) : Math.floor(value + 0.5);
// Azonos kulcsnál az első érték marad (Dictionary(..., uniquingKeysWith: { first, _ in first })).
function firstWins(pairs) {
  const map = new Map();
  for (const [key, value] of pairs) if (!map.has(key)) map.set(key, value);
  return map;
}
const least = values => values.reduce((a, b) => Math.min(a, b), Infinity);
const most = values => values.reduce((a, b) => Math.max(a, b), -Infinity);

// MARK: - Betűszélesség (StaticBoxes.swift)

// A Swift `Character` írásjel-fürt: ahol van Intl.Segmenter, a szöveg úgy bomlik; a kulcs NFC alakban egyezik.
const segmenter = typeof Intl !== "undefined" && Intl.Segmenter ? new Intl.Segmenter(undefined, {granularity: "grapheme"}) : null;
const letters = text => segmenter ? Array.from(segmenter.segment(text), part => part.segment) : Array.from(text);

// A rendszerbetű szélessége ezredem-ben 400, 600 és 700 vastagságnál (StaticBoxes.swift sansWidths).
const sansWidths = {
  " ": [281, 266, 258], "!": [311, 341, 356], "\"": [478, 539, 569], "#": [630, 658, 671], "$": [630, 658, 671], "%": [925, 999, 1036],
  "&": [711, 733, 745], "'": [297, 331, 348], "(": [382, 413, 429], ")": [382, 413, 429], "*": [472, 480, 484], "+": [630, 658, 671],
  ",": [297, 331, 348], "-": [472, 480, 484], ".": [297, 331, 348], "/": [305, 325, 334], "0": [630, 667, 685], "1": [464, 496, 512],
  "2": [604, 630, 643], "3": [627, 655, 669], "4": [644, 672, 687], "5": [618, 648, 664], "6": [637, 668, 684], "7": [588, 611, 623],
  "8": [639, 675, 694], "9": [637, 668, 684], ":": [297, 331, 348], ";": [297, 331, 348], "<": [630, 658, 671], "=": [630, 658, 671],
  ">": [630, 658, 671], "?": [513, 542, 557], "@": [918, 924, 927], "A": [674, 713, 732], "B": [657, 681, 693], "C": [716, 733, 741],
  "D": [727, 740, 748], "E": [596, 613, 622], "F": [572, 589, 598], "G": [747, 756, 760], "H": [742, 770, 783], "I": [268, 301, 318],
  "J": [538, 580, 601], "K": [659, 692, 709], "L": [568, 586, 595], "M": [874, 896, 907], "N": [742, 759, 768], "O": [771, 781, 787],
  "P": [635, 661, 674], "Q": [771, 781, 787], "R": [653, 681, 694], "S": [637, 663, 675], "T": [634, 651, 660], "U": [737, 752, 760],
  "V": [674, 706, 721], "W": [968, 996, 1009], "X": [679, 712, 729], "Y": [655, 690, 708], "Z": [662, 671, 676], "[": [382, 413, 429],
  "\\": [305, 325, 334], "]": [382, 413, 429], "^": [630, 658, 671], "_": [546, 576, 590], "`": [500, 500, 500], "a": [552, 577, 590],
  "b": [614, 639, 651], "c": [560, 578, 587], "d": [614, 639, 651], "e": [571, 591, 601], "f": [362, 396, 413], "g": [609, 633, 646],
  "h": [588, 618, 632], "i": [247, 274, 287], "j": [247, 273, 287], "k": [543, 582, 602], "l": [253, 281, 295], "m": [870, 912, 932],
  "n": [583, 613, 627], "o": [591, 610, 620], "p": [610, 635, 647], "q": [609, 635, 647], "r": [390, 423, 440], "s": [514, 543, 557],
  "t": [363, 399, 417], "u": [583, 613, 627], "v": [542, 569, 583], "w": [774, 823, 847], "x": [524, 562, 581], "y": [543, 579, 597],
  "z": [539, 557, 566], "{": [382, 413, 429], "|": [259, 286, 299], "}": [382, 413, 429], "~": [630, 658, 671], "á": [552, 577, 590],
  "é": [571, 591, 601], "í": [247, 274, 287], "ó": [591, 610, 620], "ö": [591, 610, 620], "ő": [591, 610, 620], "ú": [583, 613, 627],
  "ü": [583, 613, 627], "ű": [583, 613, 627], "Á": [674, 713, 732], "É": [596, 613, 622], "Í": [268, 301, 318], "Ó": [771, 781, 787],
  "Ö": [771, 781, 787], "Ő": [771, 781, 787], "Ú": [737, 752, 760], "Ü": [737, 752, 760], "Ű": [737, 752, 760], "–": [583, 613, 627],
  "—": [874, 896, 907], "…": [805, 904, 954], "•": [472, 480, 484], "€": [630, 677, 701], "„": [459, 522, 553], "”": [459, 522, 553],
  "’": [297, 331, 348],
};
// Egy betű szélessége em-ben (sansLetter). A táblán kívüli betű a közös becslés (geometry.js letterWidth) 0,9-szerese:
// a letterWidth nem exportált, de 16-os méreten a textWidth pontosan a 16-szorosa (kettő hatványa: az osztás pontos).
function sansLetter(letter, weight = 400) {
  const key = letter.normalize("NFC"), known = Object.hasOwn(sansWidths, key) ? sansWidths[key] : null;
  if (!known) return textWidth(key, 16) / 16 * 0.9;
  const [a, b, c] = known, t = (Math.max(400, Math.min(700, weight)) - 400) / 300;
  return (t <= 2.0 / 3 ? a + (b - a) * t * 1.5 : b + (c - b) * (t - 2.0 / 3) * 3) / 1000;
}
function sansWidth(text, size, weight = 400) {
  let sum = 0;
  for (const letter of letters(text)) sum += sansLetter(letter, weight);
  return sum * size;
}
// A rendszerbetű méretfüggő betűköze ezredem-ben (StaticBoxes.swift sansSpacing / sansTracking) és a vele számolt
// szélesség (StaticBoxes.swift sansWidth párja): a munkafüzet fülei ezzel a szélességgel állnak a szerkesztőben és a
// nyugalmi képen is (editor.js renderSheetTabs, StaticBoxes.swift sheetTabsSVG), így képpontra egyeznek.
const sansSpacing = [[10, 10, 10], [11, 4.2, 4.2], [12, -1.7, -1.7], [13, -7.5, -7.6], [14, -12.4, -12.5], [15, -17.3, -17.4], [16, -21.2, -21.3],
  [17, -27.1, -27.1], [18, -29, -28.6], [20, -38.7, -36.8], [22, -45.8, -41.5], [24, -49, -42.2], [26, -49.2, -41.6], [28, -49.4, -40.9],
  [32, -50.4, -41.9], [40, -53.8, -45.3], [64, -59.7, -51.2]];
function sansTracking(size, weight = 400) {
  const t = (Math.max(400, Math.min(700, weight)) - 400) / 300, at = ([, regular, bold]) => regular + (bold - regular) * t;
  const next = sansSpacing.findIndex(([at]) => at >= size);
  if (next < 0) return at(sansSpacing.at(-1)) / 1000;
  if (next === 0) return at(sansSpacing[0]) / 1000;
  const a = sansSpacing[next - 1], b = sansSpacing[next];
  return (at(a) + (at(b) - at(a)) * (size - a[0]) / (b[0] - a[0])) / 1000;
}
export function trackedSansWidth(text, size, weight = 400) {
  const spacing = sansTracking(size, weight);
  let sum = 0;
  for (const letter of letters(text)) {
    const width = letter === "\u00A0" ? sansLetter(" ", weight) : letter === "\u202F" ? sansLetter(" ", weight) / 2 : sansLetter(letter, weight);
    sum += width + spacing;
  }
  return sum * size;
}

// A doboz mérete a szövegéből (Outline.textSize; alakzat nélkül – a rendezés csak a konténer fejlécéhez használja).
const newlines = /\r\n|[\n\r\u000B\u000C\u0085\u2028\u2029]/;
function textSize(text, base = 16) {
  const limit = (letters(text).length > 160 ? 380.0 : 250.0) * Math.max(1, base / 16);
  let widest = 0, height = 0;
  for (const raw of text.split(newlines)) {
    const line = raw.replace(/^[ \t\p{Zs}]+|[ \t\p{Zs}]+$/gu, ""), font = base, space = sansWidth(" ", font, 600);
    let rows = 1, row = 0;
    for (const word of line.split(" ")) {
      if (!word) continue;
      const width = Math.min(limit, sansWidth(word, font, 600));
      if (row > 0 && row + space + width > limit) { rows += 1; widest = Math.max(widest, row); row = width; }
      else row += (row > 0 ? space : 0) + width;
    }
    widest = Math.max(widest, row);
    height += rows * font * 1.4;
  }
  const width = Math.max(96, Math.ceil(widest * 1.06 + 40)), tall = Math.max(48, Math.ceil(height + 28));
  return {w: Math.min(4096, width), h: Math.min(4096, tall)};
}

// MARK: - A dobozon kívüli szöveg helye (Rendering.swift, StaticBoxes.swift)

// A megjegyzés: fájl-, előnézetes és grafikondoboznál a `text`, sima doboznál a `comment` (Idea.hasComment, commentText).
const hasComment = node => node.file || node.type === "preview" || node.type === "chart";
const commentText = node => hasComment(node) ? node.text : node.type === "box" ? node.comment ?? "" : "";

// A doboz alatti rész magassága (staticBelowHeight; a megjegyzés sorai plainCommentLayout szerint, a rendszerbetűvel).
function staticBelowHeight(node, includeLink) {
  let height = includeLink && node.link ? 6 + 18.2 + 4 : 6;
  if (commentText(node).trim()) {
    const step = 13 * 1.35;
    let cursor = 0;
    for (const source of commentRows(node)) {
      const rows = wrapText(source.split(" ").filter(Boolean).join(" "), Math.max(10, node.width), letter => sansLetter(letter) * 13);
      for (let n = Math.max(1, rows.length); n > 0; n--) cursor += step;
    }
    height += cursor;
  }
  return height;
}

// occupiedTextBoxes (benne outsideTextBoxes): a név fölül, a megjegyzés alul; a doboz közepéhez mérve.
function occupiedTextBoxes(node) {
  const boxes = [];
  const name = nameLayout(node);
  if (name) {
    const half = most(name.lines.map(line => textWidth(line, 13, {bold: true}))) / 2 + 3;
    boxes.push({x0: -half, x1: half, y0: -node.height / 2 - name.height, y1: -node.height / 2});
  }
  const comment = commentText(node).trim();
  if (node.type === "box" && comment) {
    const rows = commentRows(node);
    const half = Math.max(0, most(rows.map(row => textWidth(row, 13)))) / 2 + 3;
    boxes.push({x0: -half, x1: half, y0: node.height / 2, y1: node.height / 2 + 6 + rows.length * 13 * 1.35});
  }
  if ((hasComment(node) && comment) || (node.file && node.link)) {
    boxes.push({x0: -node.width / 2, x1: node.width / 2, y0: node.height / 2, y1: node.height / 2 + staticBelowHeight(node, !!node.file)});
  }
  return boxes;
}

// A név és a megjegyzés helyigénye (Outline.outside): fölül, alul, és a legszélesebb sáv.
function outside(node) {
  const result = {top: 0, bottom: 0, width: 0};
  for (const area of occupiedTextBoxes(node)) {
    result.top = Math.max(result.top, -node.height / 2 - area.y0);
    result.bottom = Math.max(result.bottom, area.y1 - node.height / 2);
    result.width = Math.max(result.width, area.x1 - area.x0);
  }
  return result;
}

// MARK: - A lap betöltése (DrawingModel.swift; csak a rendezéshez kellő mezők, a hiányzók alapértékével)

const text = value => typeof value === "string" ? value : null;
const filled = value => typeof value === "string" && value ? value : null;
const flag = value => typeof value === "boolean" ? value : null;
const number = value => typeof value === "number" ? value : null;
const point = value => value && typeof value === "object" && !Array.isArray(value) ? {x: number(value.x) ?? 0, y: number(value.y) ?? 0} : null;

function decodeNode(raw) {
  // A csomópont az egyetlen típus, amelynek a gyökere `junction` (node-types.json).
  const junction = raw.type === "junction", width = number(raw.w) ?? (junction ? 12 : 176);
  const node = {id: String(raw.id), type: String(raw.type), text: text(raw.text) ?? "", position: point(raw.pos) ?? {x: 0, y: 0},
    width, height: number(raw.h) ?? (junction ? width : 80), parent: text(raw.parent),
    file: raw.file && typeof raw.file === "object" ? raw.file : null, link: raw.link && typeof raw.link === "object" ? raw.link : null,
    structure: raw.structure && typeof raw.structure === "object" ? raw.structure : null,
    name: filled(raw.name), nameNote: filled(raw.nameNote), list: flag(raw.list), comment: filled(raw.comment),
    instance: text(raw.instance), no: null};
  if (node.instance != null && Number.isInteger(raw.no)) node.no = raw.no;
  // normalizePreview: a linkes doboz előnézetes, link nélkül a `preview` sima doboz.
  if (node.type === "box" && node.link) node.type = "preview";
  if (node.type === "preview" && !node.link) node.type = "box";
  return node;
}
function decodeEdge(raw, index) {
  const target = raw.target && typeof raw.target === "object" ? raw.target : {};
  const edge = {id: text(raw.id) ?? "line-" + index, source: text(raw.source), sourcePoint: point(raw.srcPt),
    target: {node: text(target.node), point: point(target.point)}};
  if (edge.target.node == null && !edge.target.point) edge.target.point = {x: 0, y: 0};
  if (edge.source == null && !edge.sourcePoint) edge.sourcePoint = {x: 0, y: 0};
  return edge;
}
// A példány saját mezői maradnak, minden más a csoport közös részéből jön (Idea.adopting).
const adopting = (node, shared) => ({...shared, id: node.id, position: node.position, parent: node.parent,
  comment: node.comment, instance: node.instance, no: node.no});
function decodeSheet(sheet) {
  let nodes = (sheet.nodes ?? []).map(decodeNode);
  const edges = (sheet.edges ?? []).map(decodeEdge);
  const shared = Array.isArray(sheet.instances) ? firstWins(sheet.instances.map(decodeNode).map(node => [node.id, node])) : null;
  nodes = nodes.map(node => {
    if (node.instance == null) return node;
    const source = shared?.get(node.instance);
    return source ? adopting(node, source) : {...node, instance: null, no: null};
  });
  return {nodes, edges};
}

// MARK: - A vázlat elrendezése (McpOutline.swift)

// `outline`: {nodes: [{id, text, parent, inside}], links: [{from, to}], layout}; `leaf(i)`: a nem konténer doboz mérete;
// `extra(i, size)`: a név és a megjegyzés helyigénye. Eredmény: {size, corner, children, outer} (Outline.placement).
function placement(outline, leaf, extra, hooks) {
  const {nodes, links, layout} = outline;
  const index = firstWins(nodes.map((node, i) => [node.id, i]));
  // A vonalak felirata (a szerkesztő kéréséből; a Swift-rendezésben nincs párja): két doboz között a felirat a vonal
  // mentén elférjen. `vertical`: a vonal függőlegesen fut (vízszintes feliratnál ekkor a magasság számít). 0: nincs.
  const labelled = outline.labels ?? null;
  const labelGap = (i, j, vertical) => {
    if (!labelled) return 0;
    const one = labelled.get(nodes[i].id + ">" + nodes[j].id) ?? labelled.get(nodes[j].id + ">" + nodes[i].id);
    return one ? (one[2] === 2 && vertical ? one[1] : one[0]) + labelPadding : 0;
  };
  // A csoport tagjai közti legnagyobb feliratigény (a rácshoz és a szétcsúsztatáshoz).
  const groupLabelGap = (members, vertical) => {
    if (!labelled) return 0;
    const inGroup = new Set(members);
    let need = 0;
    for (const [key, one] of labelled) {
      const [a, b] = key.split(">"), i = index.get(a), j = index.get(b);
      if (i !== undefined && j !== undefined && inGroup.has(i) && inGroup.has(j)) need = Math.max(need, (one[2] === 2 && vertical ? one[1] : one[0]) + labelPadding);
    }
    return need;
  };
  let done = 0;
  const tick = count => {
    if (hooks.cancelled?.()) throw cancelledMark;
    done += count;
    hooks.progress?.(done, nodes.length);
  };
  // Konténerek: gyermeklista.
  const children = nodes.map(() => []), top = [];
  nodes.forEach((node, i) => {
    if (node.inside == null) { top.push(i); return; }
    const container = index.get(node.inside);
    if (container === undefined) throw new OutlineError("`inside` points to unknown node");
    if (container === i) throw new OutlineError("node cannot be inside itself");
    children[container].push(i);
  });
  // Körök a konténerláncon (a fa-szülők lánca a hívónál már körmentes).
  nodes.forEach((node, i) => {
    for (const key of ["inside", "parent"]) {
      const seen = new Set([i]);
      let current = i;
      for (;;) {
        const next = nodes[current][key] == null ? undefined : index.get(nodes[current][key]);
        if (next === undefined) break;
        if (seen.has(next)) throw new OutlineError("`" + key + "` forms a cycle");
        seen.add(next); current = next;
      }
    }
  });
  // Méretek (belülről kifelé) és helyek.
  const size = nodes.map(() => ({w: 0, h: 0})), foot = nodes.map(() => ({w: 0, h: 0})), inset = nodes.map(() => ({x: 0, y: 0}));
  function reserve(i) {
    const more = extra(i, size[i]), width = Math.max(size[i].w, more.width);
    foot[i] = {w: width, h: size[i].h + more.top + more.bottom};
    inset[i] = {x: (width - size[i].w) / 2, y: more.top};
  }
  const innerOffset = nodes.map(() => ({x: 0, y: 0})), innerPlace = nodes.map(() => new Map());

  // Egy csoport (a legfelső szint vagy egy konténer tartalma): {w, h, place: Map(tag → {x, y})} (Outline.arrange).
  function arrange(members, size) {
    if (!members.length) return {w: 0, h: 0, place: new Map()};
    tick(members.length);
    const inGroup = new Set(members), kids = new Map(), roots = [];
    for (const i of members) {
      const parent = layout !== "grid" && nodes[i].parent != null ? index.get(nodes[i].parent) : undefined;
      if (parent !== undefined && inGroup.has(parent)) { if (!kids.has(parent)) kids.set(parent, []); kids.get(parent).push(i); }
      else roots.push(i);
    }
    switch (layout) {
    case "grid": return grid(members, size, true);
    case "playful": return scatter(members, roots, kids, size) ?? grid(members, size, false);
    case "radial": return !kids.size ? grid(members, size, false) : radial(members, roots, kids, size) ?? tree(roots, kids, size);
    case "down": case "right": return !kids.size ? grid(members, size, false) : tree(roots, kids, size);
    default: {
      // A csoport tagjai közti minden vonal: a fa-szülők és a külön vonalak. (A Swift itt szótárt jár be; a sorrend
      // nem számít: egy szülő gyerekei egyben, sorban kerülnek a listába, a `layers` pedig szülőnként csoportosít.)
      const arrows = [];
      for (const [parent, below] of kids) for (const child of below) arrows.push([parent, child]);
      for (const link of links) {
        const from = index.get(link.from), to = index.get(link.to);
        if (from !== undefined && to !== undefined && from !== to && inGroup.has(from) && inGroup.has(to)) arrows.push([from, to]);
      }
      return !arrows.length ? grid(members, size, false) : layers(members, arrows, size);
    }
    }
  }

  // Rétegzett elrendezés (Outline.layers).
  function layers(members, arrows, size) {
    const out = new Map();
    for (const [from, to] of arrows) {
      if (!out.has(from)) out.set(from, []);
      if (!out.get(from).includes(to)) out.get(from).push(to);
    }
    // Visszamutató vonalak: mélységi bejárás a tagok sorrendjében; ami egy éppen bejárt dobozra mutat, kimarad.
    const state = new Map(), forward = [];
    function visit(i) {
      state.set(i, 1);
      for (const next of out.get(i) ?? []) {
        if (state.get(next) === 1) continue;
        forward.push([i, next]);
        if (!state.has(next)) visit(next);
      }
      state.set(i, 2);
    }
    const targets = new Set(arrows.map(arrow => arrow[1]));
    for (const i of members) if (!targets.has(i) && !state.has(i)) visit(i);
    for (const i of members) if (!state.has(i)) visit(i);
    // Réteg: a leghosszabb út hossza.
    const above = new Map(), below = new Map();
    const add = (map, key, value) => { if (!map.has(key)) map.set(key, []); map.get(key).push(value); };
    for (const [from, to] of forward) { add(above, to, from); add(below, from, to); }
    const rank = new Map();
    function level(i) {
      if (rank.has(i)) return rank.get(i);
      let value = 0;
      for (const up of above.get(i) ?? []) value = Math.max(value, level(up) + 1);
      rank.set(i, value);
      return value;
    }
    for (const i of members) level(i);
    const rows = Array.from({length: Math.max(0, ...rank.values()) + 1}, () => []);
    for (const i of members) rows[rank.get(i)].push(i);
    // Sorrend a rétegen belül: a szomszéd réteg szerinti súlypont, lefelé és fölfelé felváltva.
    const spot = new Map();
    for (const row of rows) row.forEach((i, n) => spot.set(i, n));
    function sweep(row, near) {
      const weight = new Map();
      for (const i of rows[row]) {
        const neighbours = near.get(i) ?? [];
        weight.set(i, !neighbours.length ? spot.get(i) : neighbours.reduce((sum, other) => sum + spot.get(other), 0) / neighbours.length);
      }
      const sorted = rows[row].map((element, offset) => ({element, offset}))
        .sort((a, b) => weight.get(a.element) - weight.get(b.element) || a.offset - b.offset).map(item => item.element);
      rows[row] = sorted;
      sorted.forEach((i, n) => spot.set(i, n));
    }
    for (let round = 0; round < 4; round++) {
      for (let row = 1; row < rows.length; row++) sweep(row, above);
      for (let row = rows.length - 2; row >= 0; row--) sweep(row, below);
    }
    // Helyek: a doboz a fölötte lévő szomszédai közepe alá igyekszik, a sorban az előző után.
    const centre = new Map(), topOf = new Map();
    // A sor alatti rés: a következő sorba tartó feliratos vonalak szerint is.
    const after = rows.map(() => levelGap);
    for (const [from, to] of arrows) {
      const a = rank.get(from), b = rank.get(to);
      if (a !== undefined && b !== undefined && Math.abs(a - b) === 1) after[Math.min(a, b)] = Math.max(after[Math.min(a, b)], labelGap(from, to, true));
    }
    let y = 0;
    rows.forEach((row, r) => {
      let cursor = -Infinity, packed = 0;
      for (const i of row) {
        const neighbours = above.get(i) ?? [];
        const wish = !neighbours.length ? packed + size[i].w / 2 : neighbours.reduce((sum, other) => sum + centre.get(other), 0) / neighbours.length;
        const x = Math.max(wish, cursor + size[i].w / 2);
        centre.set(i, x); topOf.set(i, y);
        cursor = x + size[i].w / 2 + siblingGap;
        packed = cursor;
      }
      y += Math.max(0, most(row.map(i => size[i].h))) + after[r];
    });
    const left = least(members.map(i => centre.get(i) - size[i].w / 2)), right = most(members.map(i => centre.get(i) + size[i].w / 2));
    const place = new Map();
    for (const i of members) place.set(i, {x: centre.get(i) - size[i].w / 2 - left, y: topOf.get(i)});
    return {w: right - left, h: y - (after[rows.length - 1] ?? levelGap), place};
  }

  // Rács (Outline.grid): szigorúan egyforma cellák, különben soronként / oszloponként a legnagyobb elemhez igazítva.
  function grid(members, size, strict) {
    const place = new Map();
    const columns = members.length <= 3 ? members.length : Math.ceil(Math.sqrt(members.length));
    let widths = new Array(columns).fill(0), heights = [];
    members.forEach((i, n) => {
      widths[n % columns] = Math.max(widths[n % columns], size[i].w);
      if (n % columns === 0) heights.push(0);
      const row = Math.trunc(n / columns);
      heights[row] = Math.max(heights[row], size[i].h);
    });
    if (strict) {
      widths = widths.map(() => Math.max(0, most(widths)));
      heights = heights.map(() => Math.max(0, most(heights)));
    }
    const lefts = [], tops = [];
    const gapX = Math.max(gridGap, groupLabelGap(members, false)), gapY = Math.max(gridGap, groupLabelGap(members, true));
    let x = 0, y = 0;
    for (const width of widths) { lefts.push(x); x += width + gapX; }
    for (const height of heights) { tops.push(y); y += height + gapY; }
    members.forEach((i, n) => {
      const column = n % columns, row = Math.trunc(n / columns);
      place.set(i, {x: lefts[column] + (widths[column] - size[i].w) / 2, y: tops[row] + (heights[row] - size[i].h) / 2});
    });
    return {w: x - gapX, h: y - gapY, place};
  }

  // Fa (Outline.tree): a részfák a körvonaluk szerint tolódnak össze, a szülő a gyerekei közepe fölött áll.
  function tree(roots, kids, size) {
    const place = new Map(), across = layout === "right";
    const breadth = i => across ? size[i].h : size[i].w, depth = i => across ? size[i].w : size[i].h;
    const levels = [];
    const after = [];
    function measure(i, level) {
      if (levels.length <= level) levels.push(0);
      if (after.length <= level) after.push(levelGap);
      for (const child of kids.get(i) ?? []) after[level] = Math.max(after[level], labelGap(i, child, !across));
      levels[level] = Math.max(levels[level], depth(i));
      for (const child of kids.get(i) ?? []) measure(child, level + 1);
    }
    for (const root of roots) measure(root, 0);
    // A testvérek egymás mellé tétele: mindegyik a lehető legközelebb az előzőkhöz.
    function pack(contours, gap) {
      const offsets = [], merged = [];
      for (const contour of contours) {
        let offset = 0;
        if (merged.length) {
          offset = -Infinity;
          for (let level = 0; level < Math.min(merged.length, contour.length); level++) offset = Math.max(offset, merged[level].hi + gap - contour[level].lo);
        }
        offsets.push(offset);
        contour.forEach((span, level) => {
          if (level < merged.length) merged[level] = {lo: Math.min(merged[level].lo, span.lo + offset), hi: Math.max(merged[level].hi, span.hi + offset)};
          else merged.push({lo: span.lo + offset, hi: span.hi + offset});
        });
      }
      return {offsets, merged};
    }
    const shift = new Map();
    // A részfa körvonala szintenként, a gyökere közepéhez mérve.
    function shape(i) {
      const half = breadth(i) / 2, below = kids.get(i) ?? [];
      if (!below.length) return [{lo: -half, hi: half}];
      const packed = pack(below.map(shape), siblingGap);
      const middle = (packed.offsets[0] + packed.offsets[packed.offsets.length - 1]) / 2;
      shift.set(i, packed.offsets.map(offset => offset - middle));
      return [{lo: -half, hi: half}, ...packed.merged.map(span => ({lo: span.lo - middle, hi: span.hi - middle}))];
    }
    const whole = pack(roots.map(shape), rootGap);
    const low = whole.merged.length ? least(whole.merged.map(span => span.lo)) : 0, high = whole.merged.length ? most(whole.merged.map(span => span.hi)) : 0;
    const starts = [];
    let offset = 0;
    levels.forEach((level, n) => { starts.push(offset); offset += level + after[n]; });
    function put(i, centre, level) {
      const a = centre - breadth(i) / 2, d = starts[level];
      place.set(i, across ? {x: d, y: a} : {x: a, y: d});
      (kids.get(i) ?? []).forEach((child, n) => put(child, centre + (shift.get(i)?.[n] ?? 0), level + 1));
    }
    roots.forEach((root, n) => put(root, whole.offsets[n] - low, 0));
    const wide = high - low, deep = offset - (after[levels.length - 1] ?? levelGap);
    return across ? {w: deep, h: wide, place} : {w: wide, h: deep, place};
  }

  const diagonal = (size, i) => Math.sqrt(size[i].w * size[i].w + size[i].h * size[i].h);

  // Sugaras (Outline.radial): gyökerenként egy kör, a szögtartomány a levelek számával arányos.
  function radial(members, roots, kids, size) {
    const centre = new Map();
    let left = 0;
    for (const root of roots) {
      const weight = new Map();
      function weigh(i) {
        const below = kids.get(i) ?? [];
        let sum = 0;
        if (!below.length) sum = 1; else for (const child of below) sum += weigh(child);
        weight.set(i, sum);
        return sum;
      }
      weigh(root);
      const levels = [];
      for (let frontier = [root]; frontier.length; frontier = frontier.flatMap(i => kids.get(i) ?? [])) levels.push(frontier);
      const radius = [0];
      for (let level = 1; level < Math.max(1, levels.length); level++) {
        const inner = Math.max(0, most(levels[level - 1].map(i => diagonal(size, i)))), outer = Math.max(0, most(levels[level].map(i => diagonal(size, i))));
        const step = inner / 2 + outer / 2 + 48;
        let ring = 0;
        for (const i of levels[level]) ring += diagonal(size, i) + 28;
        radius.push(Math.max(radius[level - 1] + step, ring / (2 * Math.PI)));
      }
      const local = new Map();
      function put(i, level, from, to) {
        const angle = (from + to) / 2;
        local.set(i, level === 0 ? {x: 0, y: 0} : {x: radius[level] * Math.cos(angle), y: radius[level] * Math.sin(angle)});
        let start = from;
        for (const child of kids.get(i) ?? []) {
          const share = (to - from) * weight.get(child) / weight.get(i);
          put(child, level + 1, start, start + share);
          start += share;
        }
      }
      put(root, 0, -Math.PI / 2, 1.5 * Math.PI);
      const minX = least([...local].map(([i, at]) => at.x - size[i].w / 2)), maxX = most([...local].map(([i, at]) => at.x + size[i].w / 2));
      for (const [i, at] of local) centre.set(i, {x: at.x - minX + left, y: at.y});
      left += maxX - minX + 2 * rootGap;
    }
    return separated(members, centre, size);
  }

  // Játékos (Outline.scatter): a „véletlen” a doboz-azonosítókból számolt mag (64 bites, a Swift &* és &+ műveleteivel).
  function scatter(members, roots, kids, size) {
    const mask = (1n << 64n) - 1n;
    let seed = 0x9E3779B97F4A7C15n;
    for (const i of members) for (const scalar of nodes[i].id) seed = ((seed ^ BigInt(scalar.codePointAt(0))) * 0x00000100000001B3n) & mask;
    const random = () => {
      seed = (seed * 6364136223846793005n + 1442695040888963407n) & mask;
      return Number(seed >> 11n) / 9007199254740992;
    };
    let sum = 0;
    for (const i of members) sum += diagonal(size, i);
    const average = sum / members.length;
    const centre = new Map();
    roots.forEach((root, n) => {
      // Aranyszög-spirál: a gyökerek egyenletesen, de nem rácsban terülnek szét.
      const angle = n * 2.399963 + random() * 0.6;
      const distance = (average + 90) * 1.5 * Math.sqrt(n);
      centre.set(root, {x: distance * Math.cos(angle), y: distance * Math.sin(angle) * 0.75});
      let frontier = [root];
      while (frontier.length) {
        const next = [];
        for (const parent of frontier) {
          const below = kids.get(parent) ?? [];
          const turn = random() * 2 * Math.PI;
          below.forEach((child, k) => {
            const angle = turn + 2 * Math.PI * (k + random() * 0.5) / below.length;
            const distance = (diagonal(size, parent) + diagonal(size, child)) / 2 + 36 + random() * 70;
            const from = centre.get(parent);
            centre.set(child, {x: from.x + distance * Math.cos(angle), y: from.y + distance * Math.sin(angle) * 0.8});
            next.push(child);
          });
        }
        frontier = next;
      }
    });
    return separated(members, centre, size);
  }

  // A középpontokból a csoport: az egymást fedő (vagy túl közeli) dobozok szétcsúsznak; null, ha nem sikerült
  // (Outline.separated; `separateByGridFrom` doboz fölött térbeli ráccsal, csak a közeli párok).
  function separated(members, start, size) {
    const count = members.length;
    if (!count) return null;
    const xs = new Array(count).fill(0), ys = new Array(count).fill(0);
    for (let n = 0; n < count; n++) {
      const at = start.get(members[n]);
      if (!at) return null;
      xs[n] = at.x; ys[n] = at.y;
    }
    const w = members.map(i => size[i].w), h = members.map(i => size[i].h), margin = Math.max(26, groupLabelGap(members, false));
    // Egy pár: ha fedik egymást, a kisebb átfedés irányában szétcsúsznak; igaz, ha mozdultak.
    function push(a, b) {
      const dx = xs[b] - xs[a], dy = ys[b] - ys[a];
      const overX = (w[a] + w[b]) / 2 + margin - Math.abs(dx), overY = (h[a] + h[b]) / 2 + margin - Math.abs(dy);
      if (!(overX > 0 && overY > 0)) return false;
      if (overX < overY) {
        const by = overX / 2 + 0.5, way = dx < 0 ? -1 : 1;
        xs[a] -= way * by; xs[b] += way * by;
      } else {
        const by = overY / 2 + 0.5, way = dy < 0 ? -1 : 1;
        ys[a] -= way * by; ys[b] += way * by;
      }
      return true;
    }
    // Nagy csoport túl sűrű kiindulásból: előbb a középpontok a közepük körül akkorára nyúlnak, hogy a dobozok elférjenek.
    if (count >= separateByGridFrom) {
      let need = 0;
      for (let n = 0; n < count; n++) need += (w[n] + margin) * (h[n] + margin);
      const have = Math.max(1, (most(xs) - least(xs)) * (most(ys) - least(ys)));
      const stretch = Math.sqrt(need * 2 / have);
      if (stretch > 1) {
        let midX = 0, midY = 0;
        for (let n = 0; n < count; n++) { midX += xs[n]; midY += ys[n]; }
        midX /= count; midY /= count;
        for (let n = 0; n < count; n++) { xs[n] = midX + (xs[n] - midX) * stretch; ys[n] = midY + (ys[n] - midY) * stretch; }
      }
    }
    const cellW = most(w) + margin + 1, cellH = most(h) + margin + 1;
    let clean = false;
    for (let round = 0; round < 400 && !clean; round++) {
      if (hooks.cancelled?.()) throw cancelledMark;
      clean = true;
      if (count < separateByGridFrom) {
        for (let a = 0; a < count; a++) for (let b = a + 1; b < count; b++) if (push(a, b)) clean = false;
        continue;
      }
      const cells = new Map(), cx = new Array(count), cy = new Array(count);
      for (let n = 0; n < count; n++) {
        cx[n] = Math.floor(xs[n] / cellW); cy[n] = Math.floor(ys[n] / cellH);
        const key = cx[n] + "," + cy[n];
        if (!cells.has(key)) cells.set(key, []);
        cells.get(key).push(n);
      }
      for (let a = 0; a < count; a++) {
        const near = [];
        for (let dx = -1; dx <= 1; dx++) for (let dy = -1; dy <= 1; dy++) {
          for (const b of cells.get((cx[a] + dx) + "," + (cy[a] + dy)) ?? []) if (b > a) near.push(b);
        }
        near.sort((p, q) => p - q);
        for (const b of near) if (push(a, b)) clean = false;
      }
    }
    if (!clean) return null;
    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
    for (let n = 0; n < count; n++) {
      minX = Math.min(minX, xs[n] - w[n] / 2); maxX = Math.max(maxX, xs[n] + w[n] / 2);
      minY = Math.min(minY, ys[n] - h[n] / 2); maxY = Math.max(maxY, ys[n] + h[n] / 2);
    }
    const place = new Map();
    members.forEach((i, n) => place.set(i, {x: xs[n] - w[n] / 2 - minX, y: ys[n] - h[n] / 2 - minY}));
    return {w: maxX - minX, h: maxY - minY, place};
  }

  function measure(i) {
    const node = nodes[i];
    if (!children[i].length) { size[i] = leaf(i); reserve(i); return; }
    const own = textSize(node.text);
    for (const child of children[i]) measure(child);
    const inner = arrange(children[i], foot);
    const header = !node.text.trim() ? 0 : own.h - 12;
    const width = Math.max(inner.w + 2 * padding, own.w), height = header + inner.h + 2 * padding;
    if (!(width <= 4096 && height <= 4096)) throw new OutlineError("container is too large");
    size[i] = {w: width, h: height};
    innerOffset[i] = {x: (width - inner.w) / 2, y: header + padding};
    innerPlace[i] = inner.place;
    reserve(i);
  }
  for (const i of top) measure(i);
  const outer = arrange(top, foot);
  const corner = nodes.map(() => ({x: 0, y: 0}));
  // `at`: a helyigény bal felső sarka; a doboz ettől `inset`-tel beljebb.
  function settle(i, at) {
    const box = {x: at.x + inset[i].x, y: at.y + inset[i].y};
    corner[i] = box;
    for (const child of children[i]) {
      const spot = innerPlace[i].get(child) ?? {x: 0, y: 0};
      settle(child, {x: box.x + innerOffset[i].x + spot.x, y: box.y + innerOffset[i].y + spot.y});
    }
  }
  for (const i of top) settle(i, outer.place.get(i) ?? {x: 0, y: 0});
  return {size, corner, children, outer: {w: outer.w, h: outer.h}};
}

// MARK: - A lap rendezése (McpStyle.swift)

// Worksheet.arrange(_:kept:only:inside:): a `nodes` és az `edges` helyben módosul; eredmény: az elmozdított dobozok száma.
function arrangeSheet(nodes, edges, layout, only, inside, hooks, labels = null) {
  if (!nodes.length) return 0;
  const all = firstWins(nodes.map((node, i) => [node.id, i]));
  const parentOf = i => nodes[i].parent == null ? undefined : all.get(nodes[i].parent);
  const indices = nodes.map((_, i) => i);
  // A rendezés köre: a megnevezett dobozok a tartalmukkal, illetve a konténer tartalma (a konténer maga nem).
  let scope = null;
  if (only || inside != null) {
    scope = new Set();
    for (const i of indices) {
      let first = true;
      for (let current = i, depth = 0; current !== undefined && depth < 64; current = parentOf(current), depth++, first = false) {
        if (only?.has(nodes[current].id) || (!first && inside != null && nodes[current].id === inside)) { scope.add(i); break; }
      }
    }
  }
  const inScope = i => !scope || scope.has(i);
  const host = inside == null ? undefined : all.get(inside);
  if (host !== undefined && nodes[host].structure) return 0;
  // Helyben maradó dobozok (a megszűnt zárolt konténer öröksége, 2026-12-14): jelenleg nincs ilyen, a halmaz üres.
  const pinned = new Set();
  // Struktúra-konténer: a konténer egy darabként mozog, a tartalma vele együtt (a legkülső számít).
  const rigid = new Map();
  for (const i of indices) {
    if (pinned.has(i)) continue;
    for (let current = parentOf(i), depth = 0; current !== undefined && depth < 64; current = parentOf(current), depth++) {
      if (nodes[current].structure) rigid.set(i, current);
    }
  }
  for (let grew = pinned.size > 0; grew;) {
    grew = false;
    for (const i of indices) {
      if (pinned.has(i)) continue;
      const parent = parentOf(i);
      if (parent !== undefined && pinned.has(parent)) { pinned.add(i); grew = true; }
    }
  }
  const free = indices.filter(i => !pinned.has(i) && !rigid.has(i) && inScope(i));
  if (!free.length) return 0;
  // A szabad dobozok sorszáma a rendezendő vázlatban.
  const index = firstWins(free.map((i, n) => [nodes[i].id, n]));
  const find = id => id == null ? undefined : index.get(id);
  const parent = new Array(free.length).fill(null);
  for (const edge of edges) {
    const from = find(edge.source), to = find(edge.target.node);
    if (from === undefined || to === undefined || from === to || parent[to] !== null || nodes[free[from]].parent !== nodes[free[to]].parent) continue;
    // Kör nem lehet: ha a forrás ősei között ott a cél, ez a vonal nem fa-él.
    let loop = false;
    for (let current = from; current !== null; current = parent[current]) if (current === to) { loop = true; break; }
    if (!loop) parent[to] = from;
  }
  const outline = {
    nodes: free.map((i, n) => ({id: nodes[i].id, text: nodes[i].type === "junction" ? "" : nodes[i].text,
      parent: parent[n] === null ? null : nodes[free[parent[n]]].id, inside: nodes[i].parent != null && index.has(nodes[i].parent) ? nodes[i].parent : null})),
    // Rétegzett elrendezésnél a fán kívüli vonalak is számítanak.
    links: layout !== "layered" ? [] : edges.filter(edge => edge.source != null && edge.target.node != null && index.has(edge.source) && index.has(edge.target.node))
      .map(edge => ({from: edge.source, to: edge.target.node})),
    layout, labels,
  };
  const old = nodes.map(node => ({...node, position: {...node.position}}));
  // A doboz neve (fölötte) és megjegyzése (alatta) is helyet kap: rendezés után nem lóg másik dobozra.
  const placed = placement(outline, n => ({w: old[free[n]].width, h: old[free[n]].height}),
    (n, size) => outside({...old[free[n]], width: size.w, height: size.h}), hooks);
  const was = free.map(i => old[i]);
  const left = least(was.map(node => node.position.x - node.width / 2)), right = most(was.map(node => node.position.x + node.width / 2));
  const top = least(was.map(node => node.position.y - node.height / 2)), bottom = most(was.map(node => node.position.y + node.height / 2));
  let origin = {x: rounded((left + right - placed.outer.w) / 2), y: rounded((top + bottom - placed.outer.h) / 2)};
  // Részleges rendezésnél a csoport bal felső sarka marad a helyén (a lap többi része nem mozdul).
  if (scope) origin = {x: rounded(left), y: rounded(top)};
  // A helyben maradt (zárolt) dobozok kikerülése: a csoport a kisebb eltolással (jobbra vagy lefelé) melléjük kerül.
  // A Swift itt halmazt jár be (a sorrendje nem rögzített); itt mindig a legkisebb sorszámú útban lévő doboz az első.
  const gap = 48, fixed = [...pinned].sort((a, b) => a - b);
  for (let round = 0; round < 32; round++) {
    const hit = fixed.find(i => {
      if (!inScope(i)) return false;
      const node = old[i];
      return origin.x < node.position.x + node.width / 2 + gap && origin.x + placed.outer.w > node.position.x - node.width / 2 - gap
        && origin.y < node.position.y + node.height / 2 + gap && origin.y + placed.outer.h > node.position.y - node.height / 2 - gap;
    });
    if (hit === undefined) break;
    const across = old[hit].position.x + old[hit].width / 2 + gap - origin.x, down = old[hit].position.y + old[hit].height / 2 + gap - origin.y;
    if (across <= down) origin.x += Math.ceil(across); else origin.y += Math.ceil(down);
  }
  let moved = 0;
  const shift = new Map();
  free.forEach((i, n) => {
    const node = nodes[i];
    node.width = placed.size[n].w;
    node.height = placed.size[n].h;
    node.position = {x: rounded(origin.x + placed.corner[n].x + placed.size[n].w / 2), y: rounded(origin.y + placed.corner[n].y + placed.size[n].h / 2)};
    if (node.width !== old[i].width || node.height !== old[i].height || node.position.x !== old[i].position.x || node.position.y !== old[i].position.y) moved += 1;
    shift.set(node.id, {x: node.position.x - old[i].position.x, y: node.position.y - old[i].position.y});
  });
  // A struktúra-konténer tartalma a (legkülső) konténerével együtt mozdul.
  for (const [i, outer] of rigid) {
    if (pinned.has(outer) || !inScope(i)) continue;
    const delta = shift.get(nodes[outer].id);
    if (!delta || (delta.x === 0 && delta.y === 0)) continue;
    nodes[i].position = {x: nodes[i].position.x + delta.x, y: nodes[i].position.y + delta.y};
    shift.set(nodes[i].id, delta);
  }
  // Félig szabad vonal: a szabad vég a kötött vég dobozával együtt mozdul (mindkét végén szabad vonal marad).
  for (const edge of edges) {
    const fromSource = edge.target.point && edge.target.node == null && edge.source != null ? shift.get(edge.source) : undefined;
    if (fromSource) { edge.target.point = {x: edge.target.point.x + fromSource.x, y: edge.target.point.y + fromSource.y}; continue; }
    const fromTarget = edge.sourcePoint && edge.source == null && edge.target.node != null ? shift.get(edge.target.node) : undefined;
    if (fromTarget) edge.sourcePoint = {x: edge.sourcePoint.x + fromTarget.x, y: edge.sourcePoint.y + fromTarget.y};
  }
  // Konténer tartalmának rendezése: a konténer a bal felső sarkánál marad, és a tartalmához méreteződik (a régi bal és
  // felső belső margóval; ha az nem értelmezhető, 24-gyel).
  if (host !== undefined && moved > 0) {
    const box = old[host], now = free.map(i => ({right: nodes[i].position.x + nodes[i].width / 2, bottom: nodes[i].position.y + nodes[i].height / 2}));
    const corner = {x: box.position.x - box.width / 2, y: box.position.y - box.height / 2};
    const padX = left - corner.x >= 8 ? left - corner.x : 24, padY = top - corner.y >= 8 ? top - corner.y : 24;
    const dx = corner.x + padX - rounded(left), dy = corner.y + padY - rounded(top);
    if (dx !== 0 || dy !== 0) {
      for (const i of indices) if (scope?.has(i) && !pinned.has(i)) nodes[i].position = {x: nodes[i].position.x + dx, y: nodes[i].position.y + dy};
    }
    const far = {x: most(now.map(item => item.right)) + dx, y: most(now.map(item => item.bottom)) + dy};
    // A helyben maradt (zárolt) tartalom sem lóghat ki.
    for (const i of pinned) {
      if (!scope?.has(i)) continue;
      far.x = Math.max(far.x, old[i].position.x + old[i].width / 2); far.y = Math.max(far.y, old[i].position.y + old[i].height / 2);
    }
    const width = Math.ceil(far.x + padX - corner.x), height = Math.ceil(far.y + Math.min(padX, padY) - corner.y);
    nodes[host].width = Math.max(width, 60); nodes[host].height = Math.max(height, 40);
    nodes[host].position = {x: corner.x + nodes[host].width / 2, y: corner.y + nodes[host].height / 2};
    moved += makeRoom(nodes, host, old[host], all, pinned);
  }
  return moved;
}

// A megnőtt konténer (`grown`, előtte `was`; a bal felső sarka a helyén) helyet csinál magának: a jobbra, illetve lefelé
// eső testvérei (a tartalmukkal) arrébb kerülnek, a külső konténere megnő; fölfelé haladva (Worksheet.makeRoom).
function makeRoom(nodes, grown, was, all, pinned) {
  const parentOf = i => nodes[i].parent == null ? undefined : all.get(nodes[i].parent);
  const rect = i => {
    const node = nodes[i];
    return {x0: node.position.x - node.width / 2, y0: node.position.y - node.height / 2, x1: node.position.x + node.width / 2, y1: node.position.y + node.height / 2};
  };
  function shift(i, dx, dy) {
    for (let j = 0; j < nodes.length; j++) {
      for (let current = j, depth = 0; current !== undefined && depth < 64; current = parentOf(current), depth++) {
        if (current === i) { nodes[j].position = {x: nodes[j].position.x + dx, y: nodes[j].position.y + dy}; break; }
      }
    }
  }
  let count = 0, current = grown;
  let before = {x0: was.position.x - was.width / 2, y0: was.position.y - was.height / 2, x1: was.position.x + was.width / 2, y1: was.position.y + was.height / 2};
  for (let round = 0; round < 64; round++) {
    const parent = nodes[current].parent, now = rect(current);
    const siblings = nodes.map((_, i) => i).filter(i => i !== current && nodes[i].parent === parent && !pinned.has(i));
    // Sáv: a megnőtt doboz, és amit már arrébb tettünk; ami a régi széle mögött áll és a sávba lógna, az is megy.
    for (const horizontal of [true, false]) {
      const grow = horizontal ? now.x1 - before.x1 : now.y1 - before.y1;
      if (!(grow > 0.5)) continue;
      const band = [now], pushed = new Set();
      for (let more = true; more;) {
        more = false;
        for (const i of siblings) {
          if (pushed.has(i)) continue;
          const r = rect(i);
          const behind = horizontal ? r.x0 >= before.x1 - 1 : r.y0 >= before.y1 - 1;
          if (!behind || !band.some(b => horizontal ? r.y1 > b.y0 && r.y0 < b.y1 : r.x1 > b.x0 && r.x0 < b.x1)) continue;
          pushed.add(i); band.push(r); more = true;
        }
      }
      for (const i of pushed) shift(i, horizontal ? grow : 0, horizontal ? 0 : grow);
      count += pushed.size;
    }
    // A külső konténer: a tartalma (24 egység szegéllyel) beleférjen; a bal felső sarka marad.
    const outer = parent == null ? undefined : all.get(parent);
    if (outer === undefined || pinned.has(outer)) break;
    const box = rect(outer), kids = nodes.map((_, i) => i).filter(i => nodes[i].parent === parent).map(rect);
    const needX = (kids.length ? most(kids.map(kid => kid.x1)) : box.x1) + 24, needY = (kids.length ? most(kids.map(kid => kid.y1)) : box.y1) + 24;
    if (!(needX > box.x1 + 0.5 || needY > box.y1 + 0.5)) break;
    nodes[outer].width = Math.ceil(Math.max(box.x1, needX) - box.x0); nodes[outer].height = Math.ceil(Math.max(box.y1, needY) - box.y0);
    nodes[outer].position = {x: box.x0 + nodes[outer].width / 2, y: box.y0 + nodes[outer].height / 2};
    count += 1; before = box; current = outer;
  }
  return count;
}

// MARK: - A kérés (SheetRequests.swift ArrangeRequest.answer)

// `request`: {sheet, layout, only?, inside?}, ahogy a szerkesztő a `/api/arrange`-nek küldi (a lap a mentés formájában).
// `hooks`: {cancelled: () => boolean, progress: (kész, összes) => void} – mindkettő elhagyható.
// Eredmény: {boxes: {doboz: [x, y, szélesség, magasság]}, ends: {vonal: {source?: [x, y], target?: [x, y]}}} – csak a
// megváltozott dobozok és szabad vonalvégek; ismeretlen elrendezésnél és a vázlat hibájánál (pl. túl nagy konténer) üres.
// Megszakításkor (hooks.cancelled) null.
// A kérés felirat-listája ({"forrás>cél": [szélesség, magasság, mód]}, a mód 2: vízszintes felirat) → Map; üresen null.
function labelMap(raw) {
  if (!raw || typeof raw !== "object") return null;
  const map = new Map();
  for (const [key, value] of Object.entries(raw)) {
    if (Array.isArray(value) && value.length >= 3 && value.slice(0, 3).every(item => typeof item === "number" && Number.isFinite(item))) map.set(key, value);
  }
  return map.size ? map : null;
}
export function arrangeRequest(request, hooks = {}) {
  const response = {boxes: {}, ends: {}};
  if (!arrangeLayouts.includes(request?.layout)) return response;
  const sheet = decodeSheet(request.sheet ?? {});
  const before = firstWins(sheet.nodes.map(node => [node.id, {x: node.position.x, y: node.position.y, width: node.width, height: node.height}]));
  const lines = firstWins(sheet.edges.map(edge => [edge.id, {sourcePoint: edge.sourcePoint, point: edge.target.point}]));
  try {
    arrangeSheet(sheet.nodes, sheet.edges, request.layout, Array.isArray(request.only) ? new Set(request.only) : null,
      typeof request.inside === "string" ? request.inside : null, hooks, labelMap(request.labels));
  } catch (error) {
    if (error === cancelledMark) return null;
    if (error instanceof OutlineError) return response;
    throw error;
  }
  for (const node of sheet.nodes) {
    const old = before.get(node.id);
    if (old.x === node.position.x && old.y === node.position.y && old.width === node.width && old.height === node.height) continue;
    response.boxes[node.id] = [node.position.x, node.position.y, node.width, node.height];
  }
  const differs = (a, b) => !a || a.x !== b.x || a.y !== b.y;
  for (const edge of sheet.edges) {
    const old = lines.get(edge.id);
    if (edge.sourcePoint && differs(old.sourcePoint, edge.sourcePoint)) (response.ends[edge.id] ??= {}).source = [edge.sourcePoint.x, edge.sourcePoint.y];
    if (edge.target.point && differs(old.point, edge.target.point)) (response.ends[edge.id] ??= {}).target = [edge.target.point.x, edge.target.point.y];
  }
  return response;
}
