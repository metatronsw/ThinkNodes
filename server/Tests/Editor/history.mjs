// Visszavonás és új lapállapot átvétele (Public/editor-history.js): a mergeWorksheet a meglévő objektumokba írja az új
// állapotot, így a változatlan dobozok és vonalak azonossága megmarad, és a szerkesztő valódi Vue-reaktivitásával
// (vendor/vue.js) csak a ténylegesen változott elemek „rajzolódnak újra” (docs/visszavonas-ujrarajzolas-plan.md).
// Futtatás a server/ mappából, Node 22+.
import {assert, passed, step} from "./soft-assert.mjs";
import {readFileSync} from "node:fs";
import vm from "node:vm";

const {mergeWorksheet, patchEntity, replayChanges, undoable, worksheetChanges} = await import("../../Public/editor-history.js");
const context = {console};
vm.createContext(context);
vm.runInContext(readFileSync(new URL("../../Public/vendor/vue.js", import.meta.url), "utf8") + ";this.Vue = Vue;", context);
const {reactive, effect, toRaw} = context.Vue;

const box = (id, x, extra = {}) => ({id, type: "box", text: id, position: {x, y: 0}, width: 100, height: 60, ...extra});
const wire = (id, source, target) => ({id, source, target: {node: target}});
const sheet = () => ({revision: 3, background: 1, appearance: {theme: 2, palette: 1},
  nodes: [box("a", 0), box("b", 200), box("c", 400, {parent: "a"})], edges: [wire("ab", "a", "b"), wire("bc", "b", "c")]});
const copy = value => JSON.parse(JSON.stringify(value));

// A szerkesztő rajzolóinak mása: dobozonként és vonalanként egy hatás, amely a saját objektuma mezőit olvassa, és a lap
// egy közös mezőjét (háttér). Visszaadja, melyik elem futott újra a művelet alatt.
function watched(board) {
  const runs = new Map();
  const count = key => runs.set(key, (runs.get(key) ?? 0) + 1);
  for (const node of board.nodes) effect(() => { node.position.x; node.text; board.background; count("node:" + node.id); });
  for (const edge of board.edges) effect(() => { edge.target.node; count("edge:" + edge.id); });
  effect(() => { board.nodes.length; count("list"); });
  return action => { runs.clear(); action(); return [...runs.keys()].sort(); };
}

await step("Változatlan állapot: semmi sem fut újra, az azonosság megmarad", () => {
  const board = reactive(sheet());
  const before = toRaw(board).nodes.slice();
  const rerun = watched(board);
  assert.deepEqual(rerun(() => mergeWorksheet(board, copy(toRaw(board)), toRaw)), []);
  assert.ok(toRaw(board).nodes.every((node, i) => node === before[i]), "a dobozok objektuma ugyanaz");
});

await step("Egy doboz helye változik: csak az a doboz fut újra, a lista nem cserélődik", () => {
  const board = reactive(sheet());
  const nodes = toRaw(board).nodes, a = toRaw(board).nodes[0];
  const next = copy(toRaw(board));
  next.revision = 4;
  next.nodes[0].position = {x: 50, y: 0};
  const rerun = watched(board);
  assert.deepEqual(rerun(() => mergeWorksheet(board, next, toRaw)), ["node:a"]);
  assert.equal(toRaw(board).nodes, nodes, "a dobozlista ugyanaz a tömb");
  assert.equal(toRaw(board).nodes[0], a, "a doboz ugyanaz az objektum");
  assert.deepEqual(a.position, {x: 50, y: 0});
  assert.equal(board.revision, 4);
});

await step("A lap közös mezője változik: minden azt olvasó elem újrafut, más nem", () => {
  const board = reactive(sheet());
  const next = copy(toRaw(board));
  next.background = 5;
  const rerun = watched(board);
  assert.deepEqual(rerun(() => mergeWorksheet(board, next, toRaw)), ["node:a", "node:b", "node:c"]);
});

await step("Új, törölt és hiányzó mező: a lista cserélődik, a megmaradt elemek objektuma marad", () => {
  const board = reactive(sheet());
  const [a, , c] = toRaw(board).nodes;
  const next = copy(toRaw(board));
  next.nodes.splice(1, 1);
  next.nodes.push(box("d", 600));
  next.edges = next.edges.filter(edge => edge.id === "ab").map(edge => ({...edge, target: {node: "d"}}));
  delete next.nodes[1].parent;
  delete next.appearance;
  mergeWorksheet(board, next, toRaw);
  const raw = toRaw(board);
  assert.deepEqual(raw.nodes.map(node => node.id), ["a", "c", "d"]);
  assert.equal(raw.nodes[0], a);
  assert.equal(raw.nodes[1], c);
  assert.equal("parent" in c, false, "a hiányzó mező törlődik");
  assert.equal("appearance" in raw, false);
  assert.deepEqual(raw.edges, [wire("ab", "a", "d")]);
  assert.ok(raw.nodes.every(node => toRaw(node) === node), "a listában nyers objektumok vannak");
  assert.deepEqual(copy(raw), next);
});

await step("Sorrend változik: a lista cserélődik, az elemek objektuma marad", () => {
  const board = reactive(sheet());
  const [a, b, c] = toRaw(board).nodes;
  const next = copy(toRaw(board));
  next.nodes.reverse();
  mergeWorksheet(board, next, toRaw);
  assert.deepEqual(toRaw(board).nodes, [c, b, a]);
  assert.ok(toRaw(board).nodes[0] === c && toRaw(board).nodes[2] === a);
});

await step("Visszavonás és újra a reaktív lapon: helyes állapot, csak a mozgatott doboz fut újra", () => {
  const board = reactive(sheet());
  const start = copy(toRaw(board));
  board.nodes[1].position = {x: 260, y: 40};
  const moved = copy(toRaw(board));
  const entry = worksheetChanges(start, moved);
  const rerun = watched(board);
  const undone = replayChanges(copy(toRaw(board)), entry, false, () => false);
  assert.deepEqual(rerun(() => mergeWorksheet(board, undone, toRaw)), ["node:b"]);
  assert.deepEqual(copy(toRaw(board)), start);
  const redone = replayChanges(copy(toRaw(board)), entry, true, () => false);
  assert.deepEqual(rerun(() => mergeWorksheet(board, redone, toRaw)), ["node:b"]);
  assert.deepEqual(copy(toRaw(board)), moved);
});

await step("patchEntity: csak a változott mező íródik, a beágyazott változatlan érték objektuma marad", () => {
  const target = reactive(box("x", 0, {style: {fill: 1}}));
  const style = toRaw(target).style;
  let runs = 0;
  effect(() => { target.style; runs++; });
  patchEntity(target, {...copy(toRaw(target)), text: "új"}, toRaw);
  assert.equal(toRaw(target).style, style);
  assert.equal(runs, 1, "a változatlan stílus olvasója nem fut újra");
  assert.equal(target.text, "új");
});

await step("a fájl mentése (file.rev) nem visszavonási lépés, és a változatszám sosem lép vissza", () => {
  const file = (rev, filename = "a.md") => ({asset: "f", filename, rev});
  const plain = sheet(), created = sheet(), saved = sheet(), renamed = sheet();
  created.nodes.push(box("f", 0, {file: file(0)})); saved.nodes.push(box("f", 0, {file: file(4)})); renamed.nodes.push(box("f", 0, {file: file(4, "b.md")}));
  assert.deepEqual(undoable(worksheetChanges(created, saved)), []);
  const rename = undoable(worksheetChanges(saved, renamed));
  const later = copy(renamed); later.nodes.at(-1).file.rev = 7;
  assert.deepEqual(replayChanges(later, rename, false, () => false).nodes.at(-1).file, file(7));
  // A létrehozás visszavonása a későbbi mentések után is megy, és újra a mostani változattal jön vissza.
  const add = worksheetChanges(plain, created), gone = replayChanges(saved, add, false, () => false);
  assert.equal(gone.nodes.length, 3);
  assert.deepEqual(replayChanges(gone, add, true, () => false).nodes.at(-1).file, file(4));
});

passed("history");
