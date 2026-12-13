// A WebSocket-keretek rövid kulcsai (Collaboration.swift: ugyanezek a nevek). A keretek gépnek szólnak, és a gyakoriak
// (mutató, mozgás, foglalás, vonalhúzás, görgetés, gépelés, rajz, cellák, előadás) résztvevőnként másodpercenként
// többször mennek minden résztvevőnek: a hosszú, beszédes kulcsok a keret nagy részét adták. A szerkesztő belül a hosszú
// neveket használja; a fordítás itt, a kapcsolat szélén történik (`shortFrame` küldéskor, `longFrame` érkezéskor). A többi
// keret (különbség, csevegés, meghívás, webes keretek) nem gyakori, és változatlanul megy.
//
// Fajták (az első kulcs dönt, ebben a sorrendben vizsgálva):
//   h  foglalás (hold)       c  mutató (cursor)      m  saját mutató (mouse)    wi vonalhúzás (wire)
//   sc görgetés (scroll)     ty gépelés (typing)     l  lézer / filc (laser)    ce cellák (cells)
//   pr előadás (present)     g  csoportmozgás (grab) n + r  dobozmozgás (node, revision)
const kinds = [
  ["h", "hold", {h: "hold", q: "seq", n: "node", e: "edge", v: "viewing", g: "grab", w: "wires", gn: "group", ge: "groupEdges"}],
  ["c", "cursor", {c: "cursor", k: "color", nm: "name", a: "avatar", ph: "photo", gu: "guest", p: "point", f: "follow", gp: "grip", cr: "corner", mq: "marquee"}],
  ["m", "mouse", {m: "mouse", p: "point", f: "follow", gp: "grip", cr: "corner", mq: "marquee"}],
  ["wi", "wire", {wi: "wire", k: "color", fr: "from", to: "to", e: "edge", sp: "split", x: "end", cm: "commit"}],
  ["sc", "scroll", {sc: "scroll", n: "node", x: "x", y: "y"}],
  ["ty", "typing", {ty: "typing", n: "node", e: "edge", ky: "key", at: "at", ct: "cut", ad: "add", sz: "size", su: "sum"}],
  ["l", "laser", {l: "laser", k: "color", st: "stroke", ps: "points", x: "end", kd: "kind", cl: "clear"}],
  ["ce", "cells", {ce: "cells", n: "node", k: "color", rg: "range"}],
  ["pr", "present", {pr: "present", rc: "rect", go: "goto"}],
  ["g", "grab", {g: "grab", r: "revision", d: "delta"}],
  ["n", "node", {n: "node", r: "revision", d: "delta", rc: "rect"}],
];
// A vonalhúzás végei ({node, anchor, at} vagy {point}).
const endKeys = {n: "node", an: "anchor", at: "at", p: "point"};
const invert = table => Object.fromEntries(Object.entries(table).map(([short, long]) => [long, short]));
const longKinds = kinds.map(([short, long, table]) => [long, short, invert(table)]);
const longEnd = invert(endKeys);

function rename(frame, table, nested) {
  const result = {};
  for (const [key, value] of Object.entries(frame)) {
    const name = table[key] ?? key;
    result[name] = nested && value && typeof value === "object" && !Array.isArray(value) && (key in nested || name in nested)
      ? rename(value, nested[key] ?? nested[name], null) : value;
  }
  return result;
}

// Érkező keret → hosszú kulcsok. A dobozmozgás (`n`) csak lapsorszámmal (`r`) együtt: így a többi `n` kulcsú keret nem
// téveszthető vele össze (azok a saját első kulcsukkal előbb kiválasztódnak).
export function longFrame(frame) {
  if (!frame || typeof frame !== "object") return frame;
  for (const [short, , table] of kinds) {
    if (!(short in frame)) continue;
    if (short === "n" && !("r" in frame)) continue;
    return rename(frame, table, short === "wi" ? {fr: endKeys, to: endKeys} : null);
  }
  return frame;
}

// Küldendő keret → rövid kulcsok (az első ismert hosszú kulcs dönti el a fajtát; ismeretlen keret változatlan).
export function shortFrame(frame) {
  for (const [long, , table] of longKinds) {
    if (!(long in frame)) continue;
    if (long === "node" && !("revision" in frame)) continue;
    return rename(frame, table, long === "wire" ? {from: longEnd, to: longEnd} : null);
  }
  return frame;
}
