// Módosításalapú szinkron (docs/szinkron-modositasok-plan.md, 1. fázis): két lap különbsége és annak alkalmazása.
// Objektumszintű: a megváltozott doboz és vonal a teljes új alakjával megy, a törölt az azonosítójával; a lap saját
// mezői (cím, szöveg, megjelenés, háttér, rács) együtt egy egység (`sheet`). A szerveroldali pár:
// Sources/ThinkRender/WorksheetPatch.swift; a közös esetek: Tests/Fixtures/sheet-patch.json.
// A függvények a szerkesztő alakján dolgoznak (teljes mezőnevek, minden példány teljes doboz: decodeWorksheet után);
// a vezetéken a rövid mezőnevek mennek (encodePatch / decodePatch).
import {decodeKeys, encodeKeys} from "./worksheet-json.js?v=4";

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
