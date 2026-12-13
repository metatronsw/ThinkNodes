const shortKeys = new Map(Object.entries({
  position: "pos",
  alignment: "align",
  textColor: "textCol",
  width: "w",
  height: "h",
  verticalAlignment: "vAlign",
  fontSize: "fontSz",
  gridSpacing: "gridStep",
  sourcePoint: "srcPt",
  sourceAnchor: "srcAnchor",
  sourceAt: "srcAt",
}));
const modelKeys = new Map([...shortKeys].map(([name, key]) => [key, name]));

function mapKeys(value, keys) {
  if (Array.isArray(value)) return value.map(element => mapKeys(element, keys));
  if (value === null || typeof value !== "object") return value;
  return Object.fromEntries(Object.entries(value).map(([key, field]) =>
    [keys.get(key) ?? key, mapKeys(field, keys)]));
}

// Példányok (docs/instance-plan.md): a lap JSON-jában a csoport közös mezői egyszer állnak (`instances`, `id` = a csoport
// azonosítója), a példány doboza csak a saját mezőit viszi; a szerkesztő memóriájában minden példány teljes doboz.
// A saját mezők listája a szerverével egyezik (DrawingModel.swift Idea.sharedPart / adopting); minden más mező közös.
export const instanceOwnKeys = ["id", "position", "parent", "locked", "elevated", "tags", "comment", "instance", "no"];
const own = new Set(instanceOwnKeys);
// A doboz közös része: a saját mezői nélkül.
export function sharedPart(node) {
  const part = {};
  for (const key in node) if (!own.has(key) && node[key] !== undefined) part[key] = node[key];
  return part;
}
function expandInstances(sheet) {
  if (!Array.isArray(sheet?.nodes)) return sheet;
  const groups = new Map((sheet.instances ?? []).map(item => [item.id, sharedPart(item)]));
  delete sheet.instances;
  if (!groups.size && !sheet.nodes.some(node => node.instance)) return sheet;
  sheet.nodes = sheet.nodes.map(node => {
    if (!node.instance) return node;
    const shared = groups.get(node.instance);
    // Csoport nélküli jelölés: a doboz önálló.
    if (!shared) { const {instance, no, ...rest} = node; return rest; }
    const result = structuredClone(shared);
    for (const key of instanceOwnKeys) if (node[key] !== undefined) result[key] = node[key];
    return result;
  });
  return sheet;
}
function collapseInstances(sheet) {
  if (!Array.isArray(sheet?.nodes) || !sheet.nodes.some(node => node.instance)) return sheet;
  const instances = [], seen = new Set();
  const nodes = sheet.nodes.map(node => {
    if (!node.instance) return node;
    if (!seen.has(node.instance)) { seen.add(node.instance); instances.push({...sharedPart(node), id: node.instance, position: {x: 0, y: 0}}); }
    const member = {type: node.type};
    for (const key of instanceOwnKeys) if (node[key] !== undefined) member[key] = node[key];
    return member;
  });
  return {...sheet, instances, nodes};
}

// A régi derékszögű (`ortho`) vonal beolvasáskor Circuit vonal (a szerver is így olvassa: DrawingModel.swift
// ConnectionType); a szerkesztő megnyitáskor újravezeti (levágás nélküli, sarkos váz).
function legacyLines(sheet) {
  for (const edge of Array.isArray(sheet?.edges) ? sheet.edges : []) if (edge?.type === "ortho") edge.type = "circuit";
  return sheet;
}
export const decodeWorksheet = document => legacyLines(expandInstances(mapKeys(document, modelKeys)));
export const encodeWorksheet = document => mapKeys(collapseInstances(document), shortKeys);
export const decodeConnection = document => mapKeys(document, modelKeys);
// A mezőnevek átírása bármely darabra (módosítás, egy doboz): a vezetéken a rövid, a szerkesztőben a teljes nevek élnek
// (Public/sheet-patch.js). A példányok itt nem vonódnak össze: a módosításban minden doboz teljes.
export const encodeKeys = document => mapKeys(document, shortKeys);
export const decodeKeys = document => mapKeys(document, modelKeys);
