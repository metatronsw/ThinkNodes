// Módosításalapú szinkron (docs/szinkron-modositasok-plan.md, 1. fázis): két lap különbsége és annak alkalmazása.
// Objektumszintű: a megváltozott doboz és vonal a teljes új alakjával megy, a törölt az azonosítójával; a lap saját
// mezői (cím, szöveg, megjelenés, háttér, rács) együtt egy egység (`sheet`). A szerveroldali pár:
// Sources/ThinkRender/WorksheetPatch.swift; a közös esetek: Tests/Fixtures/sheet-patch.json.
// A függvények a szerkesztő alakján dolgoznak (teljes mezőnevek, minden példány teljes doboz: decodeWorksheet után);
// a vezetéken a rövid mezőnevek mennek (encodePatch / decodePatch).
import {decodeKeys, encodeKeys} from "./worksheet-json.js?v=5";

// Amit a módosítás nem visz: a dobozok és vonalak (külön mennek), és amit a szerver kezel.
const reserved = new Set(["nodes", "edges", "revision", "resetRevision", "schemaVersion", "creator", "instances"]);

// Tartalmi egyezés: a kulcsok sorrendje nem számít, a nem definiált mező a hiányzóval egyezik (a JSON elhagyja).
export function sameContent(a, b) {
  if (a === b) return true;
  if (typeof a !== "object" || typeof b !== "object" || a === null || b === null) return false;
  if (Array.isArray(a) !== Array.isArray(b)) return false;
  if (Array.isArray(a)) {
    if (a.length !== b.length) return false;
    for (let i = 0; i < a.length; i++) if (!sameContent(a[i] ?? null, b[i] ?? null)) return false;
    return true;
  }
  for (const key in a) if (a[key] !== undefined && !sameContent(a[key], b[key])) return false;
  for (const key in b) if (b[key] !== undefined && a[key] === undefined) return false;
  return true;
}

// A lap saját mezői (minden, ami nem doboz, nem vonal, és nem a szerveré).
export function sheetHeader(sheet) {
  const header = {};
  for (const key in sheet) if (!reserved.has(key) && sheet[key] !== undefined) header[key] = sheet[key];
  return header;
}

function changes(old, now) {
  const before = new Map(old.map(item => [item.id, item]));
  const order = now.map(item => item.id), kept = new Set(order);
  const changed = now.filter(item => !before.has(item.id) || !sameContent(before.get(item.id), item));
  const removed = old.filter(item => !kept.has(item.id)).map(item => item.id);
  // A sorrend külön csak akkor megy, ha nem a magától adódó: a megmaradtak a régi sorrendben, utánuk az újak.
  const implied = old.filter(item => kept.has(item.id)).map(item => item.id).concat(order.filter(id => !before.has(id)));
  return {changed, removed, order: implied.every((id, index) => id === order[index]) ? null : order};
}

// A `now` lap különbsége a `base`-hez képest: applyPatch(base, diffSheet(base, now)) tartalma a `now`-val egyezik.
// A visszaadott módosítás a `now` objektumaira hivatkozik (nem másolat): küldés előtt JSON lesz belőle.
export function diffSheet(base, now) {
  const patch = {};
  if (!sameContent(sheetHeader(base), sheetHeader(now))) patch.sheet = sheetHeader(now);
  const nodes = changes(base.nodes ?? [], now.nodes ?? []), edges = changes(base.edges ?? [], now.edges ?? []);
  if (nodes.changed.length) patch.nodes = nodes.changed;
  if (edges.changed.length) patch.edges = edges.changed;
  if (nodes.removed.length) patch.removedNodes = nodes.removed;
  if (edges.removed.length) patch.removedEdges = edges.removed;
  if (nodes.order) patch.nodeOrder = nodes.order;
  if (edges.order) patch.edgeOrder = edges.order;
  return patch;
}

const changeKeys = ["sheet", "nodes", "edges", "removedNodes", "removedEdges", "nodeOrder", "edgeOrder"];
// Nincs benne változás (a kísérő mezők – azonosító, sorszámok – nem számítanak).
export const emptyPatch = patch => changeKeys.every(key => patch[key] == null || (Array.isArray(patch[key]) && !patch[key].length));

function merged(items, changed = [], removed = [], order = null) {
  // Ugyanaz az azonosító kétszer: az utolsó érvényes. Ami törölt és módosított is: módosított (új elemként a végére).
  const pending = new Map(changed.map(item => [item.id, item])), gone = new Set(removed);
  const take = id => { const item = pending.get(id); pending.delete(id); return item; };
  const result = [];
  for (const item of items) if (!gone.has(item.id)) result.push(pending.has(item.id) ? take(item.id) : item);
  for (const item of changed) if (pending.has(item.id)) result.push(take(item.id));
  if (!order) return result;
  // A felsoroltak a megadott sorrendben; ami nincs a listában (közben más adta hozzá), a végén, a maga sorrendjében.
  const rank = new Map();
  order.forEach((id, index) => { if (!rank.has(id)) rank.set(id, index); });
  return result.filter(item => rank.has(item.id)).sort((a, b) => rank.get(a.id) - rank.get(b.id))
    .concat(result.filter(item => !rank.has(item.id)));
}

// A módosítás alkalmazása: új lapot ad (a bemenetet nem változtatja; a nem érintett dobozok és vonalak objektumai
// közösek a bemenettel). Sosem hibázik: a hiányzó törlendő kimarad, az ismeretlen azonosítójú új elemként kerül a
// végére. A sorszám (`revision`) nem változik: azt a hívó állítja a szerver válaszából.
export function applyPatch(sheet, patch) {
  const result = {};
  if (patch.sheet) {
    for (const key in sheet) if (reserved.has(key)) result[key] = sheet[key];
    Object.assign(result, patch.sheet);
  } else Object.assign(result, sheet);
  result.nodes = merged(sheet.nodes ?? [], patch.nodes, patch.removedNodes, patch.nodeOrder);
  result.edges = merged(sheet.edges ?? [], patch.edges, patch.removedEdges, patch.edgeOrder);
  return result;
}

// Az érintett dobozok / vonalak (módosított, új és törölt): az ütközés objektumonként dől el.
export const touchedNodes = patch => new Set([...(patch.nodes ?? []).map(node => node.id), ...(patch.removedNodes ?? [])]);
export const touchedEdges = patch => new Set([...(patch.edges ?? []).map(edge => edge.id), ...(patch.removedEdges ?? [])]);

// A vezetékre / a vezetékről: a mezőnevek átírása (a módosítás saját kulcsai egyik névtáblában sincsenek benne).
export const encodePatch = patch => encodeKeys(patch);
export const decodePatch = document => decodeKeys(document);

// --- Szinkronellenőrzés (8. fázis): a lap tartalmának ujjlenyomata. A szerveroldali pár és a leírás:
// Sources/ThinkRender/SheetFingerprint.swift; a közös esetek: Tests/Fixtures/sheet-print.json. ---

// Kanonikus alak: rendezett kulcsok, a hiányzó (null / undefined) mezők kihagyva, a számok ezredre kerekítve egészként.
export function canonical(value) {
  if (value === null || value === undefined) return null;
  switch (typeof value) {
    case "string": return '"' + value + '"';
    case "number": { const scaled = Math.floor(value * 1000 + 0.5); return Math.abs(scaled) < 9007199254740992 ? String(scaled) : "x"; }
    case "boolean": return value ? "true" : "false";
    case "object": {
      if (Array.isArray(value)) return "[" + value.map(item => canonical(item) ?? "null").join(",") + "]";
      const parts = [];
      for (const key of Object.keys(value).sort()) {
        const item = canonical(value[key]);
        if (item !== null) parts.push('"' + key + '":' + item);
      }
      return "{" + parts.join(",") + "}";
    }
  }
  return null;
}

const utf8 = new TextEncoder();
// FNV-1a, 32 bit, a szöveg UTF-8 bájtjain.
export function printHash(text) {
  const bytes = utf8.encode(text);
  let value = 0x811c9dc5;
  for (let i = 0; i < bytes.length; i++) { value ^= bytes[i]; value = Math.imul(value, 0x01000193); }
  return value >>> 0;
}

// Az objektumok kódja az objektumhoz kötve marad meg: a nyugtázott lap változatlan dobozai és vonalai ugyanazok az
// objektumok maradnak (applyPatch), így mentés után csak a megváltozottak kódja számolódik újra. Aki egy már kódolt
// objektumot helyben módosít, annak a kódját el kell dobnia (`forgetPrint`).
const printed = new WeakMap();
function objectPrint(kind, item) {
  let code = printed.get(item);
  if (code === undefined) { code = printHash(kind + canonical(encodeKeys(item))); printed.set(item, code); }
  return code;
}
export const forgetPrint = item => { if (item) printed.delete(item); };
// A lap mély másolatánál (`to` a `from` másolata, azonos sorrendben) a kész kódok átkerülnek a másolatokra.
export function carryPrints(from, to) {
  for (const list of ["nodes", "edges"]) {
    const source = from?.[list] ?? [], target = to?.[list] ?? [];
    for (let i = 0; i < source.length && i < target.length; i++) {
      const code = printed.get(source[i]);
      if (code !== undefined && source[i].id === target[i].id) printed.set(target[i], code);
    }
  }
}
// A hiányzó objektumkódok kiszámolása legfeljebb `budget` ms-ig; igaz, ha minden kód kész (a sheetPrint ezután olcsó).
export function warmPrints(sheet, budget) {
  const start = performance.now();
  let count = 0;
  for (const [kind, list] of [["n", sheet.nodes ?? []], ["e", sheet.edges ?? []]]) {
    for (const item of list) {
      if (printed.has(item)) continue;
      if ((++count & 15) === 0 && performance.now() - start > budget) return false;
      objectPrint(kind, item);
    }
  }
  return true;
}

const headerKeys = ["appearance", "title", "text", "textJustified", "background", "gridSpacing"];
// A lap ujjlenyomata a szerkesztő alakján (decodeWorksheet után): a lap kódja és a részei (az eltérés helyének
// megkereséséhez: két ujjlenyomat összevetése megmondja, melyik doboz / vonal tér el).
export function sheetPrint(sheet) {
  const nodes = new Map(), edges = new Map();
  let code = 0;
  for (const node of sheet.nodes ?? []) if (!nodes.has(node.id)) { const own = objectPrint("n", node); nodes.set(node.id, own); code = (code + own) >>> 0; }
  for (const edge of sheet.edges ?? []) if (!edges.has(edge.id)) { const own = objectPrint("e", edge); edges.set(edge.id, own); code = (code + own) >>> 0; }
  const head = {};
  for (const key of headerKeys) if (sheet[key] !== undefined) head[key] = sheet[key];
  const header = printHash("s" + canonical(encodeKeys(head)));
  const order = printHash("o" + (sheet.nodes ?? []).map(node => node.id).join(",") + "|" + (sheet.edges ?? []).map(edge => edge.id).join(","));
  return {code: (code + header + order) >>> 0, nodes, edges, header, order};
}

// Két ujjlenyomat eltérései: a különböző (vagy csak az egyikben meglévő) dobozok és vonalak azonosítói.
export function printDifference(a, b) {
  const differing = (one, other) => [...new Set([...one.keys(), ...other.keys()])].filter(id => one.get(id) !== other.get(id));
  return {nodes: differing(a.nodes, b.nodes), edges: differing(a.edges, b.edges), sheet: a.header !== b.header, order: a.order !== b.order};
}

