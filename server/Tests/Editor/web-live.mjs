// Élő weboldal a vásznon: a helykiosztás (Public/web-live.js liveSlots) és az üzenetek kezelője (liveFrames).
// Futtatás a server/ mappából, Node 22+.
import {assert, passed} from "./soft-assert.mjs";

const {liveSlots, liveFrames, liveLimit, pageCost, validSelector, frameAttributes, escaped} = await import("../../Public/web-live.js");

const box = (id, distance) => ({id, distance});

// Csak az interaktív és a kijelölt doboz kap aktív ablakot; a látható, nem kijelölt doboz a képét mutatja.
{
  const five = [box("a", 500), box("b", 100), box("c", 300), box("d", 200), box("e", 400)];
  assert.equal(liveLimit, 3);
  assert.deepStrictEqual(liveSlots(five).awake, [], "kijelölés nélkül nincs élő ablak");
  assert.deepStrictEqual(liveSlots(five, {selected: new Set(["a"])}).awake, ["a"], "csak a kijelölt");
  assert.deepStrictEqual(liveSlots(five, {selected: new Set(["a"]), active: "e"}).awake, ["e", "a"], "az interaktív és a kijelölt");
  assert.deepStrictEqual(liveSlots(five, {selected: new Set(["a", "b", "c", "d"])}).awake, ["b", "d", "c"], "több kijelöltből legfeljebb három");
  assert.deepStrictEqual(liveSlots([box("a", 1)], {running: new Set(["a"])}).awake, [], "felfüggesztés nélkül a kijelölésből kikerült azonnal passzív");
  assert.deepStrictEqual(liveSlots(five, {selected: new Set(["gone"]), active: "gone"}).awake, [], "törölt doboz nem kap ablakot");
}
// Felfüggesztés (`suspend`): a kijelölésből kikerült, betöltött ablak a memóriában marad, a legutóbb használtak.
{
  const four = [box("a", 1), box("b", 2), box("c", 3), box("d", 4)];
  const usedAt = new Map([["a", 10], ["b", 30], ["c", 20]]);
  let result = liveSlots(four, {selected: new Set(["d"]), running: new Set(["a", "b", "c"]), suspend: 2, usedAt});
  assert.deepStrictEqual(result.awake, ["d", "b", "c"], "a kijelölt fut, a két legutóbb használt felfüggesztve marad");
  assert.deepStrictEqual(result.suspended, ["b", "c"]);
  result = liveSlots(four, {running: new Set(["a"]), suspend: 2, usedAt});
  assert.deepStrictEqual([result.awake, result.suspended], [["a"], ["a"]], "kijelölés nélkül a betöltött ablak felfüggesztve marad");
  assert.deepStrictEqual(liveSlots(four, {running: new Set(), suspend: 2, usedAt}).awake, [], "be nem töltött ablak nem töltődik be");
  assert.deepStrictEqual(liveSlots(four, {selected: new Set(["a"]), running: new Set(["a", "b"]), suspend: 0, usedAt}).awake, ["a"], "suspend: 0 – nincs felfüggesztett");
  assert.deepStrictEqual(liveSlots(four, {selected: new Set(["b"]), running: new Set(["a", "b", "c"]), suspend: 1, usedAt}).awake, ["b", "c"], "az újra kijelölt nem számít felfüggesztettnek");
}
// Memóriakeret (`budget`, `cost`): a betöltött ablakok becsült memóriája nem lépheti túl; az aktívaké is számít.
{
  const four = [box("a", 1), box("b", 2), box("c", 3), box("d", 4)];
  const usedAt = new Map([["a", 10], ["b", 30], ["c", 20]]), cost = id => ({a: 30, b: 30, c: 100, d: 40})[id];
  const run = budget => liveSlots(four, {selected: new Set(["d"]), running: new Set(["a", "b", "c"]), suspend: 24, usedAt, budget, cost}).awake;
  assert.deepStrictEqual(run(1000), ["d", "b", "c", "a"], "bő keretben minden betöltött ablak marad");
  assert.deepStrictEqual(run(170), ["d", "b", "c"], "szűk keretben a legrégebbi esik ki");
  assert.deepStrictEqual(run(100), ["d", "b"], "ha a frissebb nem fér be, a régebbi sem marad");
  assert.deepStrictEqual(run(10), ["d"], "a kijelölt keret fölött is fut");
  assert.ok(pageCost(0) === 25 && pageCost(undefined) === 25 && pageCost(1000) === 45 && pageCost(1e6) === 250);
}

// Az iframe attribútumai: az űrlapot, párbeszédablakot, új lapot és letöltést átengedi (a szerver fejléce dönt a projekt
// beállítása szerint), a felső ablak navigálását soha. Az `allow-same-origin` csak a
// Safari CSP-hibáját kerüli meg; az origint a szerver `sandbox` fejléce tartja átlátszatlanul (docs/web-plan.md).
assert.equal(frameAttributes.sandbox, "allow-scripts allow-same-origin allow-forms allow-modals allow-popups allow-popups-to-escape-sandbox allow-downloads");
assert.equal(frameAttributes.allow, "");
// Betöltésfigyelő: az átlátszatlan originű oldal címe nem olvasható (rendben); a szerkesztő üres lapja sem gond; olvasható
// saját originű cím → az ablak kiürül.
{
  const frame = href => {
    const replaced = [];
    return {replaced, contentWindow: {location: {get href() { if (href === null) throw new Error("SecurityError"); return href; }, replace: to => replaced.push(to)}}};
  };
  const warn = console.warn; console.warn = () => {};
  const opaque = frame(null), blank = frame("about:blank"), own = frame("http://localhost:8888/");
  assert.ok(!escaped(opaque) && !escaped(blank) && opaque.replaced.length === 0 && blank.replaced.length === 0);
  assert.ok(escaped(own) && own.replaced[0] === "about:blank", "saját originű lap → kiürítve");
  console.warn = warn;
}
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
  onActive: id => events.push([id, "active"]),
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
deliver(one, {tn: 1, type: "active"});
assert.deepStrictEqual(events, [["n1", "loading"], ["n1", "ready"], ["n1", "rects", 2], ["n1", "picked", "#a"], ["n1", "picked", null], ["n1", "escape"],
  ["n1", "delete", false], ["n1", "delete", true], ["n1", "active"]]);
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
// A doboz méretkorlátja (fitBoxSize): a .web doboz hosszabb oldala 16 000, területe 4096²; a többi doboz 4096 × 4096.
{
  const {fitBoxSize, boxLimits} = await import("../../Public/web-live.js");
  assert.deepStrictEqual(fitBoxSize(1000, 20000, {web: true}), {width: 1000, height: 16000}, "a hosszabb oldal legfeljebb 16 000");
  assert.deepStrictEqual(fitBoxSize(1000, 20000), {width: 1000, height: 4096}, "más doboz legfeljebb 4096");
  assert.deepStrictEqual(fitBoxSize(2000, 12000, {web: true}), {width: 2000, height: Math.floor(boxLimits.webArea / 2000)}, "a terület: a magasság rövidül");
  assert.deepStrictEqual(fitBoxSize(2000, 12000, {web: true, reduce: "width"}), {width: Math.floor(boxLimits.webArea / 12000), height: 12000}, "a terület: a szélesség rövidül");
  assert.deepStrictEqual(fitBoxSize(10, 10, {web: true}), {width: 64, height: 40}, "alsó korlát");
  assert.deepStrictEqual(fitBoxSize(900, 900, {maxWidth: 500}), {width: 500, height: 900}, "további felső korlát (kép eredeti mérete)");
}
const {anchorRatios, ownURL} = await import("../../Public/web-snapshot.js");

// A böngészős kép csak a doboz projektjének .web-címeiről tölthet le erőforrást: a letöltés a néző sütijével megy, a kép
// pedig a közös dobozba kerül (SECURITY.md H5). A projekt neve a szerkesztőtől jön, nem az oldaltól.
{
  const before = Object.getOwnPropertyDescriptor(globalThis, "location");
  Object.defineProperty(globalThis, "location", {value: new URL("https://tn.test/kozos/lap"), configurable: true});
  const base = "https://tn.test/kozos/al/oldal.web/_tn-assets/public/al/oldal.web/", own = (address, project = "kozos", from = base) => ownURL(address, from, project);
  assert.equal(own("img/a.png"), base + "img/a.png", "saját fájl");
  assert.equal(own("../kep.png"), "https://tn.test/kozos/al/oldal.web/_tn-assets/public/al/kep.png", "a projekt fájlja a .web címterén");
  assert.ok(own("/kozos/masik.web/a.png"), "a projekt másik .web oldala");
  assert.ok(own("/%C3%A1rv%C3%ADz/x.web/a.png", "árvíz"), "ékezetes projektnév");
  for (const address of ["/api/preview/titkos", "/api/thumbnail/kozos/lap", "/titkos/x.web/a.png", "/titkos/kep.png", "/kozos/kep.png", "/kozos/x.web", "/api/x.web/a.png",
    "/kozos/../titkos/x.web/a.png", "/kozos/%2e%2e/titkos/x.web/a.png", "//masik.test/kozos/x.web/a.png", "https://masik.test/kozos/x.web/a.png", "/kozos/.web/a.png", "/%", "blob:https://tn.test/kozos/x.web/a"])
    assert.equal(own(address), null, "tiltott cím: " + address);
  assert.equal(own("a.png", "kozos", "https://tn.test/api/preview/"), null, "az oldal hamis alapcíme sem segít");
  assert.equal(own("img/a.png", null), null, "projekt nélkül semmi");
  if (before) Object.defineProperty(globalThis, "location", before); else delete globalThis.location;
}
assert.deepStrictEqual(anchorRatios({size: [400, 200], rects: {"#a": [40, 20, 100, 50], "#nincs": null}}), {"#a": [.1, .1, .25, .25]});
assert.deepStrictEqual(anchorRatios({size: [400, 200]}), {});

// Műveletnapló (actLog): összevonás, saját művelet, újratöltés, a szerver naplójával egyeztetés, korlát.
{
  const {actLog, actLimit, validAct} = await import("../../Public/web-live.js");
  const input = (selector, value) => ({kind: "input", selector, value, checked: false}), click = selector => ({kind: "click", selector, point: [.5, .5]});
  const log = actLog();
  log.enter("/a.web/");
  log.add(input("#n", "a")); log.add(input("#n", "ab")); log.add(click("#g"));
  assert.deepStrictEqual(log.take("/b.web/"), [], "más oldalon nem játszódik le");
  assert.deepStrictEqual(log.take("/a.web/").map(act => act.value ?? act.selector), ["ab", "#g"], "a mező utolsó értéke, sorrendben");
  log.add(click("#sajat"), true);
  assert.equal(log.waiting, false, "a saját művelet nem játszódik vissza");
  log.add(click("#h"));
  assert.deepStrictEqual(log.take("/a.web/").map(act => act.selector), ["#h"]);
  log.rewind();
  assert.equal(log.take("/a.web/").length, 4, "újratöltés után elölről");
  // Újracsatlakozás: a folytatás lejátszódik, az eltérő előzmény újratöltést kér.
  const server = [input("#n", "ab"), click("#g"), click("#sajat"), click("#h"), click("#uj")];
  assert.equal(log.sync("/a.web/", server), false);
  assert.deepStrictEqual(log.take("/a.web/").map(act => act.selector), ["#uj"]);
  assert.equal(log.sync("/a.web/", [click("#mas")]), true, "más előzmény: újratöltés");
  log.enter("/g.web/");
  for (const top of [10, 20, 30]) log.add({kind: "scroll", selector: "#lista", to: [0, top]});
  assert.deepStrictEqual(log.take("/g.web/").map(act => act.to[1]), [30], "görgetésből az utolsó hely");
  assert.equal(validAct({kind: "scroll", selector: "#lista", to: [0, 30]}), true);
  assert.equal(validAct({kind: "scroll", selector: "#lista", to: [0, -1]}), false);
  log.enter("/a.web/", true);
  assert.equal(log.waiting, false, "a vezető újratöltése üríti");
  assert.equal(log.sync("/b.web/", [click("#b")]), false);
  assert.equal(log.take("/b.web/").length, 1, "később érkező");
  for (let index = 0; index <= actLimit; index++) log.add(click("#x" + index));
  assert.equal(log.partial, true);
  log.rewind();
  assert.equal(log.waiting, false, "csonka napló nem játszódik elölről");
  assert.equal(validAct({...click("#g"), path: "/a.web/"}), true);
  assert.equal(validAct({...click("#g"), path: 5}), false);
}

passed("Passed live web frames (slots, sleep, messages).");
