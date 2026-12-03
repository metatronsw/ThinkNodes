// Élő weboldal a vásznon: a helykiosztás (Public/web-live.js liveSlots) és az üzenetek kezelője (liveFrames).
// Futtatás a server/ mappából, Node 22+.
import {assert, passed} from "./soft-assert.mjs";

const {liveSlots, liveFrames, liveLimit, sleepAfter, smallestSide, validSelector, frameAttributes} = await import("../../Public/web-live.js");

const box = (id, distance, more = {}) => ({id, inView: true, screenSide: 400, distance, ...more});

// Alapból (2026-12-03) csak az interaktív és a kijelölt doboz kap élő ablakot; a látható, nem kijelölt doboz a képét mutatja.
{
  const leftAt = new Map();
  const five = [box("a", 500), box("b", 100), box("c", 300), box("d", 200), box("e", 400)];
  assert.deepStrictEqual(liveSlots(five, {leftAt}).awake, [], "kijelölés nélkül nincs élő ablak");
  assert.deepStrictEqual(liveSlots(five, {leftAt, selected: new Set(["a"])}).awake, ["a"], "csak a kijelölt");
  assert.deepStrictEqual(liveSlots(five, {leftAt, selected: new Set(["a"]), active: "e"}).awake, ["e", "a"], "az interaktív és a kijelölt");
  assert.deepStrictEqual(liveSlots(five, {leftAt, selected: new Set(["a", "b", "c", "d"])}).awake, ["b", "d", "c"], "több kijelöltből legfeljebb három");
  assert.deepStrictEqual(liveSlots([box("a", 1, {inView: false})], {leftAt, running: new Set(["a"]), now: 0}).awake, [], "a kijelölésből kikerült azonnal elalszik");
  assert.equal(leftAt.size, 0);
}

// A régi működés (`selectedOnly: false`, tnPerf.webAll): a látható dobozok is futnak.
const slots = (candidates, options = {}) => liveSlots(candidates, {selectedOnly: false, ...options});
// Korlát és elsőbbség: interaktív, kijelölt, majd a nézet közepéhez legközelebbi.
let leftAt = new Map();
const five = [box("a", 500), box("b", 100), box("c", 300), box("d", 200), box("e", 400)];
assert.deepStrictEqual(slots(five, {leftAt}).awake, ["b", "d", "c"], "a három legközelebbi fut");
assert.equal(liveLimit, 3);
assert.deepStrictEqual(slots(five, {leftAt, selected: new Set(["a"])}).awake, ["a", "b", "d"], "a kijelölt megelőzi a közelebbieket");
assert.deepStrictEqual(slots(five, {leftAt, selected: new Set(["a"]), active: "e"}).awake, ["e", "a", "b"], "az interaktív az első");
assert.equal(slots(five, {leftAt}).next, null, "nincs időzítő, ha minden futó ablak látszik");

// Kicsi (160 px alatti) és nem látható doboz nem indul el; az interaktív kicsiben is fut.
assert.deepStrictEqual(slots([box("a", 1, {screenSide: smallestSide - 1}), box("b", 2, {inView: false}), box("c", 3)], {leftAt}).awake, ["c"]);
assert.deepStrictEqual(slots([box("a", 1, {screenSide: 20})], {leftAt, active: "a"}).awake, ["a"]);

// Elalvás: a látható területről kiesett futó ablak 10 mp-ig megtartja a helyét, utána elalszik.
leftAt = new Map();
const out = [box("a", 100, {inView: false}), box("b", 200)];
let result = slots(out, {leftAt, running: new Set(["a", "b"]), now: 1000});
assert.deepStrictEqual(result.awake, ["b", "a"], "a kiesett ablak még fut");
assert.equal(result.next, 1000 + sleepAfter, "az elalvás ideje");
result = slots(out, {leftAt, running: new Set(["a", "b"]), now: 1000 + sleepAfter - 1});
assert.deepStrictEqual(result.awake, ["b", "a"]);
result = slots(out, {leftAt, running: new Set(["a", "b"]), now: 1000 + sleepAfter});
assert.deepStrictEqual([result.awake, result.next, leftAt.size], [["b"], null, 0], "10 mp után elalszik, időzítő nem marad");
// Visszatér a látható területre: a számláló törlődik.
leftAt = new Map();
slots(out, {leftAt, running: new Set(["a"]), now: 0});
slots([box("a", 100), box("b", 200)], {leftAt, running: new Set(["a"]), now: 5000});
assert.equal(leftAt.size, 0);
assert.deepStrictEqual(slots(out, {leftAt, running: new Set(["a"]), now: 9000}).next, 9000 + sleepAfter, "újra kiesve elölről számol");
// A kiesett ablak csak a maradék helyre fér: három látható mellett azonnal elalszik.
leftAt = new Map();
result = slots([box("x", 1, {inView: false}), box("a", 2), box("b", 3), box("c", 4)], {leftAt, running: new Set(["x"]), now: 0});
assert.deepStrictEqual([result.awake, result.next], [["a", "b", "c"], null]);
// Törölt doboz: a nyilvántartásból is kikerül.
leftAt = new Map([["gone", 5]]);
slots([box("a", 1)], {leftAt, now: 10});
assert.equal(leftAt.size, 0);

// Az iframe attribútumai: homokozó szkripttel, de azonos origin, felugró ablak, űrlap és felső navigáció nélkül.
assert.equal(frameAttributes.sandbox, "allow-scripts");
assert.ok(validSelector("#gomb") && validSelector('main > button:nth-of-type(2)'));
assert.ok(!validSelector("") && !validSelector("a".repeat(257)) && !validSelector("a\nb") && !validSelector(5));

// Üzenetek: csak a saját iframe-től, helyes alakkal; a csomagoló DOM-helyét a kezelő nem mozgatja (nincs DOM-írás).
const listeners = new Map();
globalThis.window = {addEventListener: (type, fn) => listeners.set(type, fn), removeEventListener: type => listeners.delete(type)};
const frame = name => { const sent = [], handlers = {};
  return {name, sent, handlers, contentWindow: {postMessage: message => sent.push(message)}, addEventListener: (type, fn) => { handlers[type] = fn; }, getAttribute: () => "/p/x.web/"}; };
const events = [];
const frames = liveFrames({onState: (id, state) => events.push([id, state]), onEscape: id => events.push([id, "escape"]),
  onDelete: (id, ctrl) => events.push([id, "delete", ctrl]),
  onRects: (id, message) => events.push([id, "rects", Object.keys(message.rects).length]), onPicked: (id, target) => events.push([id, "picked", target?.selector ?? null])});
const one = frame("one"), other = frame("other");
frames.attach("n1", one);
assert.ok(listeners.has("message"), "figyel, amíg van ablak");
frames.watch("n1", ["#a"]);
one.handlers.load();
assert.deepStrictEqual(one.sent.map(message => message.type), ["watch", "hello", "watch"], "betöltéskor kézfogás és a figyelt horgonyok újra");
const deliver = (source, data) => listeners.get("message")({source: source.contentWindow, data});
deliver(other, {tn: 1, type: "ready", path: "/x", title: "t"});
deliver(one, {type: "ready", path: "/x", title: "t"});
deliver(one, {tn: 1, type: "ready", path: 5, title: "t"});
assert.equal(frames.state("n1"), "loading", "idegen forrás, jel nélküli és hibás alakú üzenet eldobva");
deliver(one, {tn: 1, type: "ready", path: "/p/x.web/", title: "Cím"});
assert.equal(frames.state("n1"), "ready");
deliver(one, {tn: 1, type: "rects", viewport: [300, 200], scroll: [0, 0], rects: {"#a": [1, 2, 3, 4], "#b": null}});
deliver(one, {tn: 1, type: "rects", viewport: [300, 200], scroll: [0, 0], rects: {"#a": [1, 2, 3, "x"]}});
deliver(one, {tn: 1, type: "rects", viewport: [300, 200], scroll: [0, 0], rects: Object.fromEntries(Array.from({length: 65}, (_, i) => ["#k" + i, null]))});
deliver(one, {tn: 1, type: "picked", target: {selector: "#a", label: "Gomb", rect: [1, 2, 3, 4]}});
deliver(one, {tn: 1, type: "picked", target: {selector: "", label: "x", rect: [1, 2, 3, 4]}});
deliver(one, {tn: 1, type: "picked", target: null});
deliver(one, {tn: 1, type: "escape"});
deliver(one, {tn: 1, type: "delete", ctrl: false});
deliver(one, {tn: 1, type: "delete", ctrl: "igen"});
deliver(one, {tn: 1, type: "delete", ctrl: true});
assert.deepStrictEqual(events, [["n1", "loading"], ["n1", "ready"], ["n1", "rects", 2], ["n1", "picked", "#a"], ["n1", "picked", null], ["n1", "escape"],
  ["n1", "delete", false], ["n1", "delete", true]]);
// Változatlan horgonylistára nem megy új üzenet; kérés–válasz párosítás.
const before = one.sent.length;
frames.watch("n1", ["#a"]);
assert.equal(one.sent.length, before);
const reply = frames.request("n1", "capture", "captured", {}, 1000);
deliver(one, {tn: 1, type: "captured", error: "nem megy"});
assert.equal((await reply).error, "nem megy");
// Más elem leválasztása nem bántja; a sajátjáé igen, és utána a kezelő nem figyel tovább.
frames.detach("n1", other);
assert.equal(frames.state("n1"), "ready");
frames.detach("n1", one);
assert.deepStrictEqual([frames.state("n1"), listeners.has("message"), events.at(-1)], ["sleep", false, ["n1", "sleep"]]);

// Összefésülés (collaboration.js rebaseWorksheet): ugyanarra a dobozra menő, de más elemhez kötött vonal nem ismétlődő
// útvonal (a vége megmarad); a valódi ismétlődés (ugyanaz a horgony) vége továbbra is leválik.
const {rebaseWorksheet} = await import("../../Public/collaboration.js");
const sheet = edges => ({revision: 1, nodes: [{id: "a", type: "box", position: {x: 0, y: 0}}, {id: "w", type: "preview", position: {x: 300, y: 50}}], edges});
const plain = {id: "e1", source: "a", target: {node: "w"}}, anchored = {id: "e2", source: "a", target: {node: "w", anchor: "#gomb"}};
let merged = rebaseWorksheet(sheet([plain]), sheet([plain, anchored, {id: "e3", source: "a", sourceAnchor: "#x", target: {node: "w", anchor: "#gomb"}}]), {...sheet([plain]), revision: 2});
assert.deepStrictEqual(merged.edges.map(edge => edge.target), [{node: "w"}, {node: "w", anchor: "#gomb"}, {node: "w", anchor: "#gomb"}]);
assert.equal(merged.edges[2].sourceAnchor, "#x");
merged = rebaseWorksheet(sheet([plain]), sheet([plain, anchored, {...anchored, id: "e3"}]), {...sheet([plain]), revision: 2});
assert.deepStrictEqual(merged.edges.map(edge => edge.target), [{node: "w"}, {node: "w", anchor: "#gomb"}, {point: {x: 300, y: 50}}]);

// A kép kísérő horgonyai: arányok a nézetablakhoz mérve; a nem található elem kimarad.
const {anchorRatios} = await import("../../Public/web-snapshot.js");
assert.deepStrictEqual(anchorRatios({size: [400, 200], rects: {"#a": [40, 20, 100, 50], "#nincs": null}}), {"#a": [.1, .1, .25, .25]});
assert.deepStrictEqual(anchorRatios({size: [400, 200]}), {});

passed("Passed live web frames (slots, sleep, messages).");
