// Entries contain only changed worksheet properties and entities, keyed by stable ID.
const collections = ["nodes", "edges"];
const metadata = new Set(["revision", "schemaVersion", "resetRevision", ...collections]);
const equal = (a, b) => {
  if (a === b) return true;
  if (!a || !b || typeof a !== "object" || typeof b !== "object") return false;
  const keys = Object.keys(a);
  return keys.length === Object.keys(b).length && keys.every(k => equal(a[k], b[k]));
};
export {equal as sameValue};

// Egy objektum (doboz, vonal) helyben az új állapotra: csak a ténylegesen változott mezők íródnak át, a hiányzók
// törlődnek. `raw`: a reaktív burok nyers objektuma (a szerkesztőben Vue toRaw), hogy az összevetés ne iratkozzon fel.
export function patchEntity(target, value, raw = item => item) {
  const base = raw(target);
  for (const key of Object.keys(base)) if (!(key in value)) delete target[key];
  for (const [key, item] of Object.entries(value)) if (!equal(base[key], item)) target[key] = item;
}

// Új lapállapot átvétele a meglévő objektumokba (mentés válasza, távoli frissítés, visszavonás): a lap, a dobozok és a
// vonalak azonossága megmarad, csak a változott mezők íródnak át; a dobozok és vonalak listája csak akkor cserélődik,
// ha elem kerül be, ki, vagy változik a sorrend. Így csak a ténylegesen változott elemek rajzolódnak újra
// (docs/visszavonas-ujrarajzolas-plan.md).
export function mergeWorksheet(current, next, raw = item => item) {
  const base = raw(current);
  for (const key of Object.keys(base)) if (!(key in next)) delete current[key];
  for (const [key, value] of Object.entries(next)) {
    const before = base[key];
    if (collections.includes(key) && Array.isArray(before) && Array.isArray(value)) {
      const known = new Map(current[key].map(item => [item.id, item]));
      const list = value.map(item => {
        const old = known.get(item.id);
        if (!old) return item;
        known.delete(item.id);
        patchEntity(old, item, raw);
        // A listába a nyers objektum kerül (a reaktív burok ugyanarra a nyers objektumra ugyanaz marad).
        return raw(old);
      });
      if (list.length !== before.length || list.some((item, i) => raw(item) !== raw(before[i]))) current[key] = list;
    } else if (!equal(before, value)) current[key] = value;
  }
  return current;
}

export function worksheetChanges(before, after) {
  const changes = [];
  function fields(group, id, old, next) {
    for (const key of new Set([...Object.keys(old), ...Object.keys(next)])) {
      if (!group && metadata.has(key)) continue;
      if (["text", "label", "link"].includes(key) && !old[key] && !next[key]) continue;
      if (!equal(old[key], next[key])) changes.push({group, id, key, before: old[key], after: next[key]});
    }
  }
  fields(null, null, before, after);
  for (const group of collections) {
    const old = new Map(before[group].map((item, index) => [item.id, {item, index}]));
    const next = new Map(after[group].map((item, index) => [item.id, {item, index}]));
    for (const id of new Set([...old.keys(), ...next.keys()])) {
      const a = old.get(id), b = next.get(id);
      // Gyors út: a változatlan elem (a lapon szinte mind) egy összevetéssel, mezőnkénti kulcshalmaz nélkül (p1000-en az
      // elengedés kódjának része, 2026-12-07).
      if (a && b) { if (!equal(a.item, b.item)) fields(group, id, a.item, b.item); }
      else changes.push({group, id, before: a?.item, after: b?.item, index: (a || b).index});
    }
  }
  return changes;
}

// A fájl változatszáma (`file.rev`) nem szerkesztés: a fájl minden mentésekor eggyel nő, soha nem lép vissza.
const steady = file => { if (!file || typeof file !== "object") return file; const {rev, ...rest} = file; return rest; };
const same = (a, b, key) => key === "file" ? equal(steady(a), steady(b)) : key || !a?.file || !b?.file ? equal(a, b) : equal({...a, file: steady(a.file)}, {...b, file: steady(b.file)});
/// A visszavonásba kerülő változások: a fájl mentése magában nem lépés.
export const undoable = changes => changes.filter(({group, key, before, after}) => !(group === "nodes" && key === "file" && before && after && same(before, after, key)));

export function replayChanges(sheet, changes, redo, occupied) {
  const result = structuredClone(sheet);
  for (const change of changes) {
    const {group, id, key} = change;
    const item = group ? result[group].find(entry => entry.id === id) : result;
    const expected = redo ? change.before : change.after;
    const value = redo ? change.after : change.before;
    if ((group === "nodes" && occupied(id)) || (key && !item) ||
        !same(key ? item[key] : item, expected, key)) return null;
    if (key) {
      const rev = key === "file" ? item.file?.rev : undefined;
      if (value === undefined) delete item[key];
      else item[key] = structuredClone(value);
      if (rev !== undefined && item.file) item.file.rev = rev;
    } else if (value) result[group].splice(change.index, 0, structuredClone(value));
    else {
      // Az eltűnő doboz a mostani változatszámával térjen majd vissza.
      if (item.file?.rev !== undefined) change[redo ? "before" : "after"] = structuredClone(item);
      result[group].splice(result[group].indexOf(item), 1);
    }
  }
  const nodes = new Map(result.nodes.map(node => [node.id, node]));
  const connections = new Set();
  const degrees = new Map();
  for (const edge of result.edges) {
    const target = edge.target.node;
    if ((edge.source && !nodes.has(edge.source)) || (target && !nodes.has(target))) return null;
    for (const id of [edge.source, target]) {
      if (id) degrees.set(id, (degrees.get(id) ?? 0) + 1);
    }
    if (!edge.source || !target) continue;
    // Ugyanarra a dobozpárra több vonal is mehet, ha más elemhez (horgony) vagy más szabad helyre (SHIFT) kötött – mint a
    // szerveren (Worksheet.duplicateConnections) és a közös szerkesztésben (collaboration.js).
    const pair = JSON.stringify([edge.source, edge.sourceAnchor ?? null, edge.sourceAt ?? null, target, edge.target.anchor ?? null, edge.target.at ?? null]);
    if (edge.source === target || connections.has(pair)) return null;
    connections.add(pair);
  }
  const checked = new Set();
  for (const node of result.nodes) {
    if (node.type === "junction" && (degrees.get(node.id) ?? 0) < 2) return null;
    if (node.elevated === true && (node.parent || node.type === "junction")) return null;
    const path = new Set();
    let current = node;
    while (current.parent && !checked.has(current.id)) {
      const parent = nodes.get(current.parent);
      if (parent?.type !== "box" || path.has(current.id)) return null;
      path.add(current.id);
      current = parent;
    }
    for (const id of path) checked.add(id);
  }
  return result;
}
