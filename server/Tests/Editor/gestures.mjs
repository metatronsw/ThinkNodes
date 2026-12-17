// Run from the repository root with Node 22 or later. The Vue runtime is the same one served to browsers.
import {assert, step, passed, stepCount} from "./soft-assert.mjs";
import {readFileSync} from "node:fs";
import {runInThisContext} from "node:vm";

// Gyorsított idő: a szerkesztő és a teszt minden időzítése (mentés 70 ms, gépelési szünet, dupla kattintás ablaka …)
// nyolcadannyi valós ideig tart, az óra (performance.now) pedig ugyanennyivel gyorsabban jár – az arányok így
// megmaradnak, a teszt viszont töredék idő alatt lefut. TEST_SPEED=1 a valós idejű futás (hibakereséshez).
const speed = Number(process.env.TEST_SPEED) || 8;
const realSetTimeout = globalThis.setTimeout, realNow = performance.now.bind(performance);
globalThis.setTimeout = (callback, delay = 0, ...rest) => realSetTimeout(callback, delay / speed, ...rest);
performance.now = () => realNow() * speed;
const read = name => readFileSync("Public/vendor/" + name + ".js", "utf8");
globalThis.ThinkNodesNodeTypes = JSON.parse(readFileSync("Public/node-types.json", "utf8"));
globalThis.ThinkNodesQuickTools = JSON.parse(readFileSync("Public/quick-tools.json", "utf8"));
runInThisContext(read("vue"));
// A d3 szűkített csomagja (zoom, zoomIdentity, select, pointer): Public/lib/d3-zoom.js, deploy/d3-slim.sh.
runInThisContext(readFileSync("Public/lib/d3-zoom.js", "utf8"));
const {Vue, d3} = globalThis;
// Ál-DOM. A Vue egyéni megjelenítője (lent) ebbe ír: az attribútumok és eseménykezelők a `props`-ban állnak. Az új
// („dom”) rajzoló a saját elemeit közvetlenül is kezeli (a húzott doboz eleme, a világkonténer, a távoli dobozok
// elrejtése), ezért az elem ismeri azt a keveset, amit a szerkesztő használ: beírt stílus (`style`, CSS-változókkal),
// attribútumok írása, és egyszerű elemkeresés (`querySelector(All)`, `closest`, `matches`: címke, `.osztály`,
// `[attr]` / `[attr="érték"]` összetett választó, vesszővel elválasztott lista; kombinátor nélkül).
const classList = c => typeof c === "string" ? c.split(/\s+/).filter(Boolean) : Array.isArray(c) ? c.flatMap(classList) : c && typeof c === "object" ? Object.keys(c).filter(k => c[k]) : [];
function compound(selector) {
  const parts = selector.trim().match(/^[a-zA-Z*][\w-]*|\.[\w-]+|\[[^\]]+\]/g) ?? [];
  return node => parts.every(part => {
    if (part === "*") return true;
    if (part[0] === ".") return classList(node.props?.class).includes(part.slice(1));
    if (part[0] === "[") {
      const [, name, value] = part.match(/^\[([\w:-]+)(?:=["']?([^"'\]]*)["']?)?\]$/) ?? [];
      const actual = node.props?.[name];
      return value === undefined ? actual !== undefined && actual !== null && actual !== false : String(actual) === value;
    }
    return node.tag === part;
  });
}
const matcher = selector => { const tests = selector.split(",").map(compound); return node => !!node?.props && tests.some(test => test(node)); };
function styleObject() {
  const variables = new Map();
  return {getPropertyValue: name => variables.get(name) ?? "", setProperty(name, value) { variables.set(name, String(value)); }, removeProperty(name) { variables.delete(name); }};
}
function element(tag, text) {
  return Vue.markRaw({tag, text, children: [], props: {}, style: styleObject(), clientWidth: 1200, clientHeight: 800,
    focus() {}, blur() {}, scrollIntoView() {}, setPointerCapture() {}, releasePointerCapture() {}, hasPointerCapture: () => false, isConnected: true,
    matches(selector) { return matcher(selector)(this); },
    closest(selector) { const test = matcher(selector); for (let at = this; at; at = at.parent) if (test(at)) return at; return null; },
    querySelectorAll(selector) {
      const test = matcher(selector), found = [];
      const visit = node => { for (const child of node.children) { if (test(child)) found.push(child); visit(child); } };
      visit(this);
      return found;
    },
    querySelector(selector) { return this.querySelectorAll(selector)[0] ?? null; },
    setAttribute(name, value) { this.props[name] = String(value); },
    getAttribute(name) { return this.props[name] ?? null; },
    hasAttribute(name) { return this.props[name] !== undefined; },
    removeAttribute(name) { delete this.props[name]; },
    toggleAttribute(name, on = this.props[name] === undefined) { if (on) this.props[name] = ""; else delete this.props[name]; return on; },
    get parentElement() { return this.parent ?? null; },
    get dataset() { return this.datasetValue ?? new Proxy({}, {get: (_, key) => this.props["data-" + String(key).replace(/[A-Z]/g, c => "-" + c.toLowerCase())]}); },
    set dataset(value) { this.datasetValue = value; },
    // A távoli dobozok elrejtése (cullNodes) a doboz SVG-jének `viewBox`-át olvassa.
    get viewBox() { const [x, y, width, height] = String(this.props.viewBox ?? "0 0 0 0").split(" ").map(Number); return {baseVal: {x, y, width, height}}; },
    getBoundingClientRect: () => ({left: 0, top: 0, right: 1200, bottom: 800, width: 1200, height: 800, x: 0, y: 0}),
    // A tesztek eseménycéljai gyakran csak `closest`-tel bíró álobjektumok (a vászon egy pontja): ezeket a vászon
    // tartalmazza, a lebegő mezők (mezőgomb) viszont nem – azokon kívüli kattintásnak számítanak.
    contains(other) {
      if (!other || !("tag" in other)) return !classList(this.props.class).includes("field-button");
      for (let at = other; at; at = at.parent) if (at === this) return true;
      return false;
    }});
}
function remove(node) {
  if (node.parent) node.parent.children.splice(node.parent.children.indexOf(node), 1);
  node.parent = null;
}
const renderer = Vue.createRenderer({
  createElement: tag => element(tag), createText: text => element("#text", text), createComment: text => element("#comment", text),
  patchProp(node, key, old, value) { node.props[key] = value; },
  setText(node, text) { node.text = text; },
  setElementText(node, text) { node.text = text; node.children = []; },
  insert(node, parent, before) {
    if (node === before) return;
    remove(node);
    const index = before ? parent.children.indexOf(before) : -1;
    parent.children.splice(index < 0 ? parent.children.length : index, 0, node);
    node.parent = parent;
  },
  remove, parentNode: n => n.parent, nextSibling: n => n.parent?.children[n.parent.children.indexOf(n)+1],
});
const root = element("root");
root.dataset = {themes: JSON.stringify(["ThinkDefault","LiquidGlass","Blueprint"].map(name =>
  JSON.parse(readFileSync("Public/themes/" + name + ".json", "utf8")))), path: "test", role: "admin", user: "admin"};
// Ablakszintű figyelők: típusonként több is lehet (a szerkesztő, a lézer, a lenyíló listák …); a `listeners[típus]`
// mindet meghívja, a regisztrálás sorrendjében.
const listeners = {}, windowHandlers = {};
function listen(key, fn) {
  (windowHandlers[key] ??= new Set()).add(fn);
  listeners[key] = event => {
    const full = {preventDefault() {}, stopPropagation() {}, stopImmediatePropagation() {}, ...event};
    for (const handler of [...windowHandlers[key]]) handler(full);
  };
}
function unlisten(key, fn) { windowHandlers[key]?.delete(fn); }
const zoomEvents = {};
let requestedZoom;
function zoom() {
  const behavior = () => {};
  behavior.scaleExtent = () => behavior;
  behavior.constrain = () => behavior;
  behavior.wheelDelta = delta => { zoomEvents.wheelDelta = delta; return behavior; };
  behavior.filter = filter => { zoomEvents.filter = filter; return behavior; };
  behavior.on = (key, fn) => { zoomEvents[key] = fn; return behavior; };
  behavior.transform = (_, transform) => { requestedZoom = transform; };
  return behavior;
}
// A gyökérelem attribútumai és stílusa: a szöveges képernyős (NCurses) téma ide írja a jelzőjét és a színváltozóit.
const documentElement = {dataset: {display: "light"}, attributes: new Map(), style: {
  values: new Map(), setProperty(key, value) { this.values.set(key, value); }, removeProperty(key) { this.values.delete(key); }},
  hasAttribute(key) { return this.attributes.has(key); }, getAttribute(key) { return this.attributes.get(key) ?? null; },
  setAttribute(key, value) { this.attributes.set(key, String(value)); }, removeAttribute(key) { this.attributes.delete(key); }};
globalThis.document = {documentElement, querySelector: () => root,
  // A jelenlét-figyelés (collaboration.js: nézi-e a lapot) a fókuszt és a láthatóságot kérdezi.
  hidden: false, hasFocus: () => true, addEventListener() {},
  // A dobozon szerkesztés (editor.js codeEdit) a kurzort a szövegcsomópontok szerint állítja be; itt nincs valódi DOM.
  createTreeWalker: () => ({nextNode: () => null})};
const storage = new Map();
globalThis.window = {getSelection: () => ({rangeCount: 0, setBaseAndExtent() {}, toString: () => ""}), localStorage: {getItem: key => storage.get(key), setItem: (key, value) => storage.set(key, value)},
  Vue: {...Vue, createApp: renderer.createApp}, addEventListener: listen, removeEventListener: unlisten,
  d3: {...d3, zoom, pointer: e => [e.clientX, e.clientY],
    select: () => ({call(fn, ...args) { fn(this, ...args); return this; }, on() { return this; }})}};
globalThis.addEventListener = listen;
globalThis.removeEventListener = unlisten;
// A szerkesztő egyetlen rajzolója a világkonténeres („dom”) rajzoló; a régi, egy vászon-SVG-s rajzoló megszűnt (2026-12-01).
globalThis.localStorage = window.localStorage;
globalThis.NodeFilter = {SHOW_TEXT: 4};
// Az új rajzoló az elemeit azonosító szerint keresi ki (`CSS.escape`); az ál-DOM-ban nincs elemkeresés.
globalThis.CSS = {escape: value => String(value)};
globalThis.ResizeObserver = class { observe() {} };
globalThis.confirm = () => true;
globalThis.getComputedStyle = () => ({lineHeight: "20px", fontSize: "14px", paddingTop: "0px", paddingBottom: "0px"});

function node(id, x, y, width, height) {
  return {id, type: "box", position: {x, y}, width, height, shape: "rectangle", text: id,
    fill: "#bbbbbb", textColor: "#111111", alignment: "center", fontSize: 16};
}
const {decodeWorksheet, encodeWorksheet} = await import("../../Public/worksheet-json.js");
const {applyPatch, decodePatch, printHash, sheetPrint} = await import("../../Public/sheet-patch.js");
// A WebSocket-keretek rövid kulcsokkal mennek (frame-keys.js): a teszt a beszédes alakot írja, és így küldi / olvassa.
const {shortFrame, longFrame} = await import("../../Public/frame-keys.js");
let sheet = {schemaVersion: 3, appearance: {theme:1,palette:1}, creator: "admin", title: "Próba", revision: 1, nodes: [
  {...node("outer", 0, 0, 300, 240), text: "outer\n\nchild"}, node("inner", 10, 10, 160, 120), node("child", 10, 10, 64, 40),
  node("outside", 340, 0, 100, 80), {...node("auto", -420, 0, 120, 60), fitText: true},
], edges: [{id: "one", source: "outside", target: {point: {x: 400, y: 230}}, type: "straight", appearance: "plain"}]};
let socket, finishPoll, fetchWorksheet;
let changesReply = null, sheetDownloads = 0, patchReply = null;
// A hosszú lekérdezések kérései (szinkronellenőrzés: a lap kódja és a javítás jelentése ezekben megy).
const pollBodies = [];
const patchBodies = [];
const changeRequests = [];
globalThis.location = new URL("http://localhost/test");
globalThis.WebSocket = window.WebSocket = class {
  constructor() { socket = this; }
};
// `otherPeers`: a többi résztvevő a jelenléti kérések válaszában (más foglalásának próbájához).
let otherPeers = [];
let selectedNode, archiveNode, holdSelect = null, denySelect = false, denyGrab = false;
const grabRequests = [], grabWireRequests = [];
// A szövegformázó kérések (forráslisták); `textGate`: amíg nem teljesül, a válasz várakozik (lassú szerver).
const textRequests = [];
let textGate = null;
let writes = 0;
const attachmentUploads = [];
let svgUpload;
let checkpoint = structuredClone(sheet);
let savedPreferences;
globalThis.fetch = async (url, options) => {
  if (url === "/api/preferences") {
    savedPreferences = JSON.parse(options.body);
    return new Response(null, {status: 204});
  }
  if (url === "/api/worksheet-file/test?name=lap.thnode" && options?.method === "POST") {
    return Response.json({path: "test/lap"});
  }
  // Új munkalap a lap mappájába: névvel, a fájlnevet a szerver képzi (Server.swift createNamed).
  if (url === "/api/create/test" && options?.method === "POST" && JSON.parse(options.body).kind === "sheet" && JSON.parse(options.body).name === "jegyzet") {
    return Response.json({path: "test/jegyzet", address: "/test/?page=jegyzet"});
  }
  if (url === "/api/media/test?filename=pelda.png" && options?.method === "POST") {
    return Response.json({asset: "pelda.png"});
  }
  if (url === "/api/media/test?filename=mozgas.SVG" && options?.method === "POST") {
    svgUpload = options;
    return Response.json({asset: "mozgas.svg"});
  }
  if (url.startsWith("/api/attachment/") && options?.method === "POST") {
    attachmentUploads.push({url, file: options.body});
    return new Response(null, {status: 201});
  }
  if (url.startsWith("/api/usage/")) return Response.json([]);
  if (url.startsWith("/api/release/")) return Response.json({failed: []});
  if (url.includes("/presence/")) {
    const {action, node, since} = JSON.parse(options.body);
    if (since) { pollBodies.push(JSON.parse(options.body)); return new Promise(resolve => { finishPoll = resolve; }); }
    if (action === "select") {
      // A foglalás válasza visszatartható (`holdSelect`) és megtagadható (`denySelect`): az azonnali húzás próbájához.
      if (holdSelect) await holdSelect;
      if (denySelect) return Response.json({reason: "Más már megfogta ezt a dobozt."}, {status: 409});
      selectedNode = node;
    }
    // Csoportzár (5. fázis): a kérések rögzítve; megtagadható (`denyGrab`).
    if (action === "grab") {
      grabWireRequests.push(JSON.parse(options.body).edges);
      grabRequests.push(JSON.parse(options.body).nodes);
      if (denyGrab) return Response.json({reason: "bela már fogja a kijelölés egy részét."}, {status: 423});
    }
    if (action === "checkpoint") checkpoint = structuredClone(sheet);
    if (action === "resign") {
      const revision = sheet.revision + 1;
      sheet = {...structuredClone(checkpoint), revision, resetRevision: revision};
      checkpoint = structuredClone(sheet);
    }
    return Response.json({version: "1", revision: sheet.revision, checkpointRevision: checkpoint.revision,
      checkpointChanged: sheet.revision !== checkpoint.revision,
      participants: [{mine: true, name: "admin", color: "#365bd6", node: selectedNode}, ...otherPeers]});
  }
  // Pótlás a szobanaplóból (sheet-patch): alapból nem érhető el (410), ekkor a szerkesztő a teljes lapot tölti le.
  if (url.startsWith("/api/worksheet-changes/")) {
    changeRequests.push(url);
    return changesReply ? Response.json(changesReply) : new Response(null, {status: 410});
  }
  if (url.startsWith("/api/worksheet/") && !options?.method) sheetDownloads++;
  if (url.includes("text/canvas")) {
    const sources = JSON.parse(options.body).sources;
    textRequests.push(sources);
    if (textGate) await textGate;
    return Response.json({blocks: sources.map(source => [{kind: "body", runs: [{text: source}]}])});
  }
  // Mentés különbségként (3. fázis): az ál-szerver a lapjára alkalmazza, és a különbséget adja vissza a lánc végeként.
  // `patchReply`: egyszeri, előre megadott válasz (ütközés, elutasítás próbájához); `patchBodies`: a kapott különbségek.
  if (url.startsWith("/api/worksheet-patch/") && options?.method === "POST") {
    writes++;
    const patch = JSON.parse(options.body);
    assert.ok(patch.id && Number.isInteger(patch.base), "a különbség azonosítóval és alap-sorszámmal megy");
    assert.ok((patch.nodes ?? []).every(node => node.pos && !node.position), "rövid mezőnevek a vezetéken");
    patchBodies.push(patch);
    if (patchReply) {
      const reply = patchReply;
      patchReply = null;
      return typeof reply === "function" ? reply(patch) : reply;
    }
    const from = sheet.revision, {id, base, ...change} = patch;
    sheet = applyPatch(sheet, decodePatch(change));
    sheet.revision = from + 1;
    if (fetchWorksheet) await fetchWorksheet;
    return Response.json({revision: sheet.revision, saved: true, patches: [{...change, from, rev: sheet.revision}]});
  }
  if (options?.method === "PUT") {
    writes++;
    const submitted = JSON.parse(options.body);
    assert.equal(submitted.schemaVersion, 3);
    assert.ok(submitted.nodes.every(node => node.pos && !node.position));
    sheet = decodeWorksheet(submitted);
    sheet.revision++;
  }
  if (fetchWorksheet) await fetchWorksheet;
  return Response.json(encodeWorksheet(sheet));
};
await import("../../Public/editor.js");
const tick = async () => { await new Promise(resolve => setTimeout(resolve, 0)); await Vue.nextTick(); };
await tick();
function find(test, rootNode = root) {
  if (test(rootNode)) return rootNode;
  for (const child of rootNode.children) {
    const result = find(test, child);
    if (result) return result;
  }
}
// `class`: az osztálylistában (a `class` tömb vagy objektum is lehet).
const prop = (key, value, scope) => find(n => key === "class" ? classList(value).every(name => classList(n.props.class).includes(name)) : n.props[key] === value, scope);
const graphic = id => prop("data-node", id);
// A doboz minden része: a csoportja és – HTML-tartalmú doboznál – a mellette álló HTML-réteg és felső réteg
// (editor.js NodeHtml, NodeTop; `data-node-part`). Keresési hatókörnek (find / prop) való ál-elem.
function partsOf(id, node = root, found = []) {
  if (node.props?.["data-node-part"] === id) found.push(node);
  for (const child of node.children) partsOf(id, child, found);
  return found;
}
const box = id => ({props: {}, children: [graphic(id), ...partsOf(id)].filter(Boolean)});
const inBoxOf = (cls, id) => prop("class", cls, box(id));
// A saját kijelölés a doboz "own-selected" osztálya (világosabb, vastagabb keret); a glow a többi felhasználóé.
const ownSelected = id => classList(graphic(id).props.class).includes("own-selected") && !prop("class", "selection-glow", graphic(id));
const canvas = () => prop("aria-label", "Ötletvászon");
const text = n => n.text ?? n.children.map(text).join("");
const button = label => find(n => n.tag === "button" && (text(n) === label || n.props["aria-label"] === label));
const endpoint = (id, end) => find(n => n.props["data-edge"] === id && n.props["data-endpoint"] === end);
const event = (target, x, y, extra = {}) => ({currentTarget: target, target, button: 0, pointerId: 1,
  clientX: x+600, clientY: y+400, preventDefault() {}, stopPropagation() {}, ctrlKey: false, altKey: false, ...extra});
async function drag(target, x, y, toX, toY, keys = {}, cancel = false) {
  const down = event(target, x, y, keys);
  target.props.onPointerdown(down);
  const move = event(canvas(), toX, toY);
  canvas().props.onPointermove(move);
  // A húzás közbeni jelzők (nodeUi.shifted) a Vue ütemezőjével frissülnek; böngészőben a mozdulat és a felengedés külön feladat.
  await tick();
  if (cancel) canvas().props.onPointercancel(move);
  else canvas().props.onPointerup(move);
  await tick();
}
// Az objektum gyors eszközei: mozgás nélküli jobb kattintás az objektumon (a felengedéskor nyílik).
async function properties(id) {
  // Egy már nyitott (másik objektumhoz tartozó) gyors eszköztár előbb bezárul.
  if (panel()) { toggle("Escape", true); await tick(); }
  const target = graphic(id) ?? prop("data-edge", id);
  const hit = {dataset: graphic(id) ? {node: id} : {edge: id}};
  const press = event(canvas(), 0, 0, {button: 2, target: {closest: selector => /\[data-(node|edge)\]/.test(selector) ? hit : null}});
  canvas().props.onPointerdownCapture(press);
  target.props.onContextmenu(press);
  listeners.pointerup({...press, type: "pointerup"});
  // Megvárja, hogy az eszköztár a megadott objektumé legyen (kijelölve).
  const mine = () => panel() && (graphic(id) ? ownSelected(id)
    : !!find(n => classList(n.props.class).includes("wire-own"), prop("data-edge", id) ?? element("none")));
  for (let attempt = 0; !mine() && attempt < 20; attempt++) await tick();
  if (!mine()) throw Error("a gyors eszközök nem nyíltak meg: " + id);
}
// A gyors eszközök lenyíló csoportjai (Forma, Animáció, Háttér mód, Vonalméret …) csak megnyitva mutatják a gombjaikat.
const flyoutTriggers = () => {
  const found = [];
  const visit = n => { if (classList(n.props.class).includes("quick-flyout-trigger")) found.push(n); n.children.forEach(visit); };
  if (panel()) visit(panel());
  return found;
};
const openGroup = async trigger => { trigger.props.onClick({button: 0, preventDefault() {}, stopPropagation() {}}); await tick(); };
// Gomb a felirata vagy akadálymentes neve szerint; ha nem látszik, a gyors eszközök lenyíló csoportjaiban is keresve.
async function findTool(label) {
  const visible = button(label);
  if (visible) return visible;
  for (const trigger of flyoutTriggers()) {
    if (trigger.props["aria-expanded"] !== true) await openGroup(trigger);
    const hit = button(label);
    if (hit) return hit;
  }
}
async function press(label) {
  const target = await findTool(label);
  if (!target) throw Error("nincs ilyen gomb: " + label);
  target.props.onClick({button: 0, preventDefault() {}, stopPropagation() {}}); await tick();
}
// Azonos nevű gomb több csoportban is lehet: a csoport (lenyíló lista, role="group", aria-label) alatt keresve.
const groupButton = (group, label) => find(n => n.tag === "button" && (text(n) === label || n.props["aria-label"] === label),
  find(n => n.props.role === "group" && n.props["aria-label"] === group, panel()) ?? element("none"));
async function pressIn(group, label) {
  if (!groupButton(group, label)) {
    const trigger = flyoutTriggers().find(n => String(n.props["aria-label"]).startsWith(group));
    if (trigger && trigger.props["aria-expanded"] !== true) await openGroup(trigger);
  }
  // Nincs ilyen nevű lenyíló csoport (pl. a vonal „Megjelenés” gombjai közvetlenül a sorban): a nem lenyíló listában lévő gomb.
  const inFlyout = n => { for (let at = n.parent; at; at = at.parent) if (at.props?.role === "group") return true; return false; };
  const target = groupButton(group, label) ?? find(n => n.tag === "button" && (text(n) === label || n.props["aria-label"] === label) && !inFlyout(n), panel());
  if (!target) throw Error("nincs ilyen gomb: " + group + " / " + label);
  target.props.onClick({button: 0, preventDefault() {}, stopPropagation() {}}); await tick();
}
// A munkalap magától ment (editor.js scheduleSave: 70 ms, gépelés közben 0,5 mp); a „Mentés” gomb verziót ment.
async function save() { await new Promise(resolve => setTimeout(resolve, 110)); await tick(); }
const model = id => sheet.nodes.find(n => n.id === id);
const edge = id => sheet.edges.find(e => e.id === id);
assert.equal(prop("class", "canvas-creator"), undefined, "the editor omits its own creator name");
const toggle = (key, down) => listeners[down ? "keydown" : "keyup"]({key, ctrlKey: down && key === "Control", altKey: down && key === "Alt"});
async function detachDrag(id, end, x, y, cancel = false) {
  toggle("Control", true); await tick();
  const handle = endpoint(id, end);
  assert.equal(handle.props.class, "wire-handle is-attached");
  const [cx, cy] = handleAt(handle);
  await drag(handle, cx, cy, x, y, {ctrlKey: true}, cancel);
  toggle("Control", false); await tick();
}

await step("Revízió-értesítés húzás közben", async () => {
  // The revision notice can arrive well before the worksheet GET finishes.
  socket.onmessage({data: JSON.stringify(shortFrame({node: "outside", revision: sheet.revision, delta: {x: 25, y: 0}}))});
  await tick();
  const peerState = {participants: [{node: "outside", mine: false, name: "peer"}]};
  let deliverWorksheet;
  fetchWorksheet = new Promise(resolve => { deliverWorksheet = resolve; });
  sheet.revision++;
  model("outside").position.x = 365;
  finishPoll(Response.json({...peerState, version: "2", revision: sheet.revision}));
  await tick();
  // A másik kliens húzása a doboz elemén (motionShift), a rajz a modell szerinti helyen marad (a levágó elemmel együtt).
  // (A lenti `shownAt` itt még nem érhető el.)
  const shownAt = id => {
    const g = graphic(id), [, x, y] = /translate\(([^ ]+) ([^)]+)\)/.exec(g.props.transform);
    const lifted = /translate\(([-\d.e]+)px, ([-\d.e]+)px\)/.exec(String(g.closest(".world-svg")?.style.transform ?? ""));
    return "translate(" + (+x + (lifted ? +lifted[1] : 0)) + " " + (+y + (lifted ? +lifted[2] : 0)) + ")";
  };
  assert.equal(graphic("outside").props.transform, "translate(340 0)");
  assert.equal(shownAt("outside"), "translate(365 0)", "keep the drag preview until the GET completes");
  deliverWorksheet();
  await tick();
  assert.equal(shownAt("outside"), "translate(365 0)");
  assert.equal(graphic("outside").props.transform, "translate(365 0)");
  model("outside").position.x = 340;
  sheet.revision++;
  finishPoll(Response.json({participants: [], version: "3", revision: sheet.revision}));
  await tick();
  checkpoint = structuredClone(sheet);

});

await step("Más mentése különbségként érkezik (patch)", async () => {
  // docs/szinkron-modositasok-plan.md, 2. fázis: a WebSocketen érkező különbség letöltés nélkül épül a lapra.
  const moveTo = x => {
    const from = sheet.revision;
    model("outside").position.x = x;
    sheet.revision++;
    return {from, rev: sheet.revision, nodes: encodeWorksheet({nodes: [model("outside")]}).nodes};
  };
  const receive = async patch => { socket.onmessage({data: JSON.stringify({patch})}); await tick(); await tick(); };
  const downloads = sheetDownloads, requests = changeRequests.length;
  await receive(moveTo(400));
  assert.equal(graphic("outside").props.transform, "translate(400 0)", "a különbség a lapra került");
  assert.equal(sheetDownloads, downloads, "nincs teljes letöltés");
  assert.equal(changeRequests.length, requests, "a soron következő különbséghez pótlás sem kell");
  // Kimaradt egy különbség: a hiányzó a szobanaplóból jön (egy kérés), teljes letöltés nélkül.
  const missed = moveTo(410), late = moveTo(420);
  changesReply = {revision: sheet.revision, patches: [missed, late]};
  await receive(late);
  assert.equal(graphic("outside").props.transform, "translate(420 0)", "pótlás a naplóból");
  assert.equal(sheetDownloads, downloads);
  assert.equal(changeRequests.length, requests + 1);
  assert.ok(changeRequests.at(-1).endsWith("?since=" + missed.from), changeRequests.at(-1));
  // Régi (már ismert) különbség: nem történik semmi.
  await receive(missed);
  assert.equal(graphic("outside").props.transform, "translate(420 0)");
  assert.equal(changeRequests.length, requests + 1);
  // A napló nem ér vissza (410): a teljes lap töltődik le.
  changesReply = null;
  moveTo(430);
  await receive(moveTo(340));
  assert.equal(graphic("outside").props.transform, "translate(340 0)", "teljes letöltés a hézag után");
  assert.equal(sheetDownloads, downloads + 1);
  // A hosszú lekérdezés állapota újabb sorszámmal: ugyanez a pótlás (itt a naplóból).
  const polled = moveTo(350);
  changesReply = {revision: sheet.revision, patches: [polled]};
  finishPoll(Response.json({participants: [], version: "4", revision: sheet.revision}));
  await tick(); await tick();
  assert.equal(graphic("outside").props.transform, "translate(350 0)", "a lekérdezés utáni pótlás");
  assert.equal(sheetDownloads, downloads + 1);
  changesReply = null;
  await receive(moveTo(340));
  assert.equal(graphic("outside").props.transform, "translate(340 0)");
  checkpoint = structuredClone(sheet);
});

await step("Más foglalása keretként érkezik (hold)", async () => {
  // docs/szinkron-modositasok-plan.md, 3b fázis: más kijelölése / elengedése a WebSocketen jön, sorszámmal; a régebbi
  // (úton lévő) jelenléti állapot nem írja felül az újabb keretet.
  const state = (holds, node) => Response.json({version: "h" + holds, revision: sheet.revision, holds, participants: [
    {mine: true, id: "me", name: "admin", color: "#365bd6", node: null, viewing: false, away: false},
    {mine: false, id: "p2", name: "bela", color: "#d63636", node, viewing: false, away: false}]});
  const poll = async reply => { finishPoll(reply); await tick(); await tick(); };
  const hold = async (seq, node) => { socket.onmessage({data: JSON.stringify(shortFrame({hold: "p2", seq, ...(node ? {node} : {}), viewing: false}))}); await tick(); };
  const glow = id => !!prop("class", "selection-glow", graphic(id));
  await poll(state(1, null));
  assert.ok(!glow("outside"), "még senki nem fogja");
  await hold(2, "outside");
  assert.ok(glow("outside"), "más foglalása a keretből látszik");
  // Kis dobozon az izzás pulzál; nagy dobozon / konténeren áll (a pulzálás a teljes területet újrafestené).
  const glowOf = id => find(n => n.props?.class === "selection-glow", graphic(id));
  assert.equal(glowOf("outside").props["data-calm"], undefined, "kis dobozon pulzál");
  await poll(state(1, null));
  assert.ok(glow("outside"), "a régebbi állapot nem írja felül az újabb keretet");
  await hold(3, null);
  assert.ok(!glow("outside"), "az elengedés is keretként jön");
  await hold(2, "outside");
  assert.ok(!glow("outside"), "a régi keret kimarad");
  await poll(state(4, "outside"));
  assert.ok(glow("outside"), "az újabb állapot érvényes");
  await hold(5, "outer");
  assert.equal(glowOf("outer").props["data-calm"], "", "nagy dobozon az izzás áll");
  await hold(6, "outside");
  await poll(Response.json({participants: [{mine: true, id: "me", name: "admin", color: "#365bd6", node: null}], version: "h7", revision: sheet.revision, holds: 7}));
  assert.ok(!glow("outside"));
});

await step("Más által fogott doboz megfogása üzenetet ad", async () => {
  // Ki fogja, és mikor vehető át; a megfogás nem küld kijelölést, a doboz (és a konténere) nem mozdul.
  const poll = async (holds, peer) => {
    otherPeers = [{mine: false, id: "p2", name: "bela", color: "#d63636", node: null, viewing: false, away: false, ...peer}];
    finishPoll(Response.json({version: "f" + holds, revision: sheet.revision, holds, participants: [
      {mine: true, id: "me", name: "admin", color: "#365bd6", node: null, viewing: false, away: false},
      ...otherPeers]}));
    await tick(); await tick();
  };
  const said = text => !!find(n => typeof n.text === "string" && n.text.includes(text));
  const pull = async (id, x, y) => {
    graphic(id).props.onPointerdown(event(graphic(id), x, y)); await tick();
    canvas().props.onPointermove(event(canvas(), x + 40, y)); await tick();
    canvas().props.onPointerup(event(canvas(), x + 40, y)); await tick();
  };
  const was = selectedNode, at = structuredClone(model("outside").position);
  await poll(20, {node: "outside"});
  assert.ok(!said("bela már kijelölte"), "megfogás előtt nincs üzenet");
  graphic("outside").props.onPointerdown(event(graphic("outside"), at.x, at.y)); await tick();
  assert.ok(said("bela már kijelölte ezt a dobozt. 1 perc tétlenség után automatikusan átveheted."), "a megfogás már lenyomáskor megmondja, ki fogja");
  canvas().props.onPointerup(event(canvas(), at.x, at.y)); await tick();
  await pull("outside", at.x, at.y);
  assert.deepEqual(model("outside").position, at, "a foglalt doboz nem mozdul");
  assert.equal(selectedNode, was, "a foglalt doboz megfogása nem küld kijelölést");
  // Más éppen húzza: tétlenség után sem vehető át, csak elengedés után.
  await poll(21, {grab: ["outside"]});
  await pull("outside", at.x, at.y);
  assert.ok(said("bela éppen mozgatja ezt a dobozt. Amint elengedi, megfoghatod."), "a húzott doboznál nincs szó átvételről");
  // Konténer, amelynek egyik belső dobozát más fogja.
  const nest = async parent => {
    const child = model("child"), from = sheet.revision++;
    if (parent) child.parent = parent; else delete child.parent;
    socket.onmessage({data: JSON.stringify({patch: {from, rev: sheet.revision, nodes: encodeWorksheet({nodes: [child]}).nodes}})});
    await tick(); await tick();
  };
  await nest("outer");
  await poll(22, {node: "child"});
  await pull("outer", -100, -80);
  assert.ok(said("bela kijelölte a konténer egyik dobozát"), "a konténer húzása megmondja, miért nem mozdul");
  assert.deepEqual(model("outer").position, {x: 0, y: 0}, "a konténer a helyén marad");
  await poll(23, {});
  otherPeers = [];
  toggle("Escape", true); await tick();
  await nest(null);
  checkpoint = structuredClone(sheet);
});

const oneWire = () => find(n => n.tag === "g" && n.props["data-edge"] === "one");
// A tulajdonságpanel megszűnt (2026-11-27): az objektum gombjai a gyors eszközökben vannak (jobb kattintás az objektumon),
// a szöveg, a címke és a név a vásznon, helyben szerkeszthető (editor.js editOverlay, „inline-edit”).
const panel = () => prop("aria-label", "Gyors eszközök");
// A Tulajdonságok panel (properties-panel.js): a helyi menüből nyílik, a doboz adataival és ritkább műveleteivel.
const propertySheet = () => find(n => n.props.role === "dialog" && n.props["aria-label"] === "Tulajdonságok");
const propertyField = label => find(n => n.tag === "input" && n.props["aria-label"] === label, propertySheet());
async function openPropertySheet(id) { await properties(id); await press("Tulajdonságok"); }
async function setProperty(label, value) {
  const field = propertyField(label);
  field.props.onInput({target: {value}}); field.props.onBlur({target: {value}}); await tick(); await save();
}
const titleActions = [];
const labelInput = () => find(n => classList(n.props.class).includes("caption-edit"));
// A helyben szerkesztő mező: gépelés (input), majd a mező elhagyása (change) menti az értéket.
const typeInline = value => { const input = labelInput(); input.props.onInput({target: {innerText: value}}); input.props.onBlur({target: {innerText: value}}); };
// Új dobozon a szöveg a dobozon (renderBoxEditor, „box-edit”), tartalmas dobozon a megjegyzés a helyén (renderComment,
// „comment-edit”) írható – egyik sem a vászonra tett, kitöltött hátterű mező (inline-edit).
const boxEditor = id => inBoxOf("box-edit", id);
const commentEditor = id => inBoxOf("comment-edit", id);
const typeComment = (id, value) => commentEditor(id).props.onBlur({target: {innerText: value}});
root.querySelector = () => null;
const canvasPanel = () => find(n => n.tag === "aside" && n.props["aria-label"] === "Munkalap");
// A munkalap megjelenése a vászonpanel „Megjelenés” gombjára középen felugró panelben (editor.js renderAppearancePopup).
const appearancePanel = () => find(n => n.tag === "aside" && n.props["aria-label"] === "Megjelenés");
const openAppearance = async () => {
  if (appearancePanel()) return;
  find(n => n.tag === "button" && text(n) === "Megjelenés", canvasPanel()).props.onClick(); await tick();
};
const canvasToggle = () => find(n => n.tag === "button" && n.props["aria-label"]?.startsWith("Vászonbeállítások "));
const emptyCanvasEvent = (x, y) => event(canvas(), x, y, {target: {closest: () => null}});
const plainPress = {button: 0, type: "mousedown", target: {closest: () => null}};
const rightPan = {...plainPress, button: 2};
const touches = (coordinates) => ({preventDefault() {}, touches: coordinates.map(([clientX, clientY], identifier) =>
  ({identifier, clientX, clientY}))});
// A rögzített nézet [x, y, k]. Új rajzoló: a világkonténer a rögzített nagyítást hordozza (`.world`: scale(k₀) …), a
// rétege az eltolást és a mozdulat közbeni arányt (`.world-shift`: matrix(k / k₀, 0, 0, k / k₀, x, y)); editor.js placeWorld.
const committedView = () => {
  const world = find(n => classList(n.props.class).includes("world")), shift = world.parent;
  // Az első nézetváltásig a világ nincs elhelyezve (a keret nagyítás-pótlása nem ad eseményt): ez az alapnézet.
  if (!world.style.transform || !shift.style.transform) return [0, 0, 1];
  const scale = Number(/^scale\(([-\d.e]+)\)/.exec(String(world.style.transform))[1]);
  const numbers = /^matrix\(([^)]*)\)/.exec(String(shift.style.transform))[1].split(",").map(Number);
  const ratio = numbers[0], x = numbers[4], y = numbers[5];
  return [+x.toFixed(3), +y.toFixed(3), +(ratio * scale).toFixed(3)];
};
// Rétegsorrend az új rajzolón: a világkonténer közvetlen gyermekei sorban; a felső szint (`upper`: a vonalak felső
// rétege, a Kiemelt dobozok, a fogantyúk) mindig a többi fölött áll, a húzott doboz (`data-lifted`) közéjük kerül
// (app.css `.world > .upper`, `[data-lifted]`). Eredmény: összehasonlítható sorszám.
const paintOrder = node => {
  let top = node;
  while (top.parent && !classList(top.parent.props.class).includes("world")) top = top.parent;
  const level = classList(top.props.class).includes("upper") ? 2 : top.props["data-lifted"] !== undefined ? 1 : 0;
  return level * 100000 + top.parent.children.indexOf(top);
};
// A fogantyú helye a munkalapon: az új rajzolón a fogantyú útja maga hordozza („M x y h.01”, transzform nélkül).
const handleAt = handle => { const [, x, y] = /^M([-\d.e]+) ([-\d.e]+)/.exec(handle.props.d); return [+x, +y]; };
// A doboz megjelenített helye „translate(x y)” alakban: a rajza a modell szerinti helyen áll, a húzás közbeni eltolást
// az eleme (`.world-svg`) hordozza beírt transzformként (editor.js steadyLift / steadyTransform), a végén kerül a modellbe.
const shownAt = id => {
  const g = graphic(id), [, x, y] = /translate\(([^ ]+) ([^)]+)\)/.exec(g.props.transform);
  const lifted = /translate\(([-\d.e]+)px, ([-\d.e]+)px\)/.exec(String(g.closest(".world-svg")?.style.transform ?? ""));
  return "translate(" + (+x + (lifted ? +lifted[1] : 0)) + " " + (+y + (lifted ? +lifted[2] : 0)) + ")";
};
const contextMenuOpen = () => !!button("Objektum létrehozása");
const rightAt = (x, y, extra = {}) => event(canvas(), x, y, {button: 2, target: {closest: () => null}, ...extra});
const rightRelease = (x, y, type = "pointerup") => listeners[type]({...rightAt(x, y), type});
const shieldCursor = () => prop("class", "drag-shield").props.style.cursor;
function selectArea(x, y, endX, endY, keys = {}) {
  const area = canvas();
  area.props.onPointerdownCapture(event(area,x,y,{altKey:true,...keys,target:{closest:()=>null}}));
  area.props.onPointermove(event(area,endX,endY,{altKey:true}));
  area.props.onPointerup(event(area,endX,endY,{altKey:true}));
}
function shiftClick(id) {
  const target = {closest: selector => selector.includes("[data-node]") ? {dataset: {node:id}} : null};
  canvas().props.onPointerdownCapture(event(canvas(),0,0,{shiftKey:true,target}));
}
const candidateBorder = id => prop("data-container-candidate", "", graphic(id));
const isContainer = id => sheet.nodes.find(n => n.id === id)?.container === true;
const edit = (control, value) => control.props.onInput({target: {value}});
await step("Fejléc és panelek", async () => {
  const headerHistory = prop("class", "worksheet-history");
  const closeEditor = find(n => n.tag === "a" && n.props["aria-label"] === "Bezárás");
  for (const control of [...headerHistory.children, closeEditor, canvasToggle()]) {
    assert.ok(classList(control.props.class).includes("header-button"), control.props["aria-label"]);
  }
  assert.ok(!panel() && !canvasPanel(), "no selection shows neither the quick tools nor the canvas panel initially");
  assert.equal(find(n => n.tag === "aside" && classList(n.props.class).includes("object-inspector")), undefined, "the object panel is gone");
  // Vonal gyors eszközei: jobb kattintás a vonalon.
  await properties("one");
  assert.ok(button("Egyenes") && button("Kapcsolat törlése"), "right-clicking a wire shows its quick tools");
  toggle("Escape", true); await tick();
  assert.equal(panel(), undefined, "Escape closes the quick tools");
  canvasToggle().props.onClick(); await tick();
  assert.ok(canvasPanel());
  assert.ok(find(n => n.tag === "input" && n.props.value === sheet.title, canvasPanel()));
  assert.equal(find(n => n.tag === "button" && text(n) === "Sorkizárás", canvasPanel()), undefined);
  assert.ok(button("Fájl feltöltése"));
});
await step("Pásztázás és csípés", async () => {
  // Egérrel csak a jobb gomb pásztáz (objektum fölött is); a bal gomb és a szóköz nem.
  assert.equal(zoomEvents.filter(plainPress), false, "the left button does not pan");
  assert.equal(zoomEvents.filter({...plainPress, target: {closest: () => graphic("outer")}}), false);
  assert.equal(zoomEvents.filter(rightPan), true, "the right button pans the empty canvas");
  assert.equal(zoomEvents.filter({...rightPan, target: {closest: () => graphic("outer")}}), true, "the right button pans over objects too");
  assert.equal(zoomEvents.filter({...rightPan, ctrlKey: true}), false, "Ctrl + right button is left for cables");
  // Csípés: mozdulat közben csak előnézet (nincs nézet-rögzítés, zoom.transform), a felengedés után rövid nyugalommal rögzül.
  const pinchStart = requestedZoom;
  const pinch = async (moves) => {
    canvas().props.onTouchstartCapture(touches(moves[0]));
    for (const move of moves.slice(1)) canvas().props.onTouchmoveCapture(touches(move));
    assert.equal(requestedZoom, pinchStart, "no view commit while pinching");
    canvas().props.onTouchendCapture(touches([]));
    await new Promise(resolve => setTimeout(resolve, 450)); await tick();
  };
  const before = committedView();
  await pinch([[[10, 10], [30, 10]], [[18, 16], [38, 16]]]);
  assert.deepEqual(committedView(), [before[0] + 8, before[1] + 6, before[2]], "a two finger move pans");
  const panned = committedView();
  await pinch([[[0, 10], [200, 10]], [[10, 20], [228, 20]], [[20, 30], [238, 30]]]);
  assert.equal(committedView()[2], panned[2], "a slightly changing finger distance only pans (pinch threshold)");
  await pinch([[[0, 10], [100, 10]], [[-100, 10], [200, 10]], [[-98, 10], [200, 10]]]);
  // 100 → 300 képpont: a 30 képpontos küszöb után ugrás nélkül indul ((300 − 30 − 6 tűrés) / 100).
  assert.equal(committedView()[2], 2.64, "pinching zooms beyond the threshold without a jump");
  assert.equal(zoomEvents.filter({...plainPress, type: "wheel"}), true);
  // Egérgörgő: kattanásonként 10 százalékpont, kerek értékre (82 % → + 90 %, − 70 %); érintőpad folyamatos.
  const wheelTo = (k, deltaY, extra = {}) => Math.round(k * 2 ** zoomEvents.wheelDelta.call({__zoom: {k}}, {deltaY, deltaMode: 0, wheelDeltaY: -deltaY * 1.2, ...extra}) * 1000) / 1000;
  assert.equal(wheelTo(.82, -100), .9);
  assert.equal(wheelTo(.82, 100), .7);
  assert.equal(wheelTo(1, -100), 1.1);
  assert.equal(wheelTo(1, 100), .9);
  assert.equal(wheelTo(.1, 100), .09);
  assert.equal(wheelTo(.09, -100), .1);
  assert.ok(Math.abs(wheelTo(1, 3.5, {wheelDeltaY: -4}) - 2 ** -.007) < .001, "trackpad scrolling stays continuous");
  listeners.keydown({key: " ", code: "Space", preventDefault() {}});
  await tick();
  assert.equal(canvas().props["data-drag-cursor"], undefined, "Space no longer switches to panning");
  listeners.keyup({type: "keyup", key: " ", code: "Space"});
});
await step("Jobb kattintás és helyi menü", async () => {
  // Jobb kattintás: a helyi menü a felengedéskor nyílik, ha közben nem volt (küszöb fölötti) mozgás.
  globalThis.innerWidth = 1200;
  globalThis.innerHeight = 800;
  // macOS: a contextmenu már a lenyomáskor jön; a menü csak felengedéskor nyílik.
  canvas().props.onPointerdownCapture(rightAt(300, -100));
  canvas().props.onContextmenu(rightAt(300, -100));
  await tick();
  assert.ok(!contextMenuOpen(), "the menu waits for the release");
  rightRelease(302, -98);
  await tick();
  assert.ok(contextMenuOpen(), "a still right click opens the menu on release");
  toggle("Escape", true); await tick();
  // Mozgással (pásztázás) nincs menü, akármikor jön a contextmenu.
  canvas().props.onPointerdownCapture(rightAt(300, -100));
  canvas().props.onContextmenu(rightAt(300, -100));
  listeners.pointermove({...rightAt(340, -60), type: "pointermove"});
  rightRelease(300, -100);
  await tick();
  assert.ok(!contextMenuOpen(), "a right drag pans without opening the menu");
  // Windows: a contextmenu a felengedés után jön.
  canvas().props.onPointerdownCapture(rightAt(300, -100));
  rightRelease(301, -100);
  canvas().props.onContextmenu(rightAt(301, -100));
  await tick();
  assert.ok(contextMenuOpen(), "contextmenu after a still release opens the menu");
  toggle("Escape", true); await tick();
  canvas().props.onPointerdownCapture(rightAt(300, -100));
  listeners.pointermove({...rightAt(300, -140), type: "pointermove"});
  rightRelease(300, -100);
  canvas().props.onContextmenu(rightAt(300, -100));
  await tick();
  assert.ok(!contextMenuOpen(), "contextmenu after a right drag is ignored");
});
// A kijelölt vonalat a csoportja „wire-own” osztálya jelzi (app.css).
const wireSelected = () => !!find(n => classList(n.props.class).includes("wire-own"), oneWire());
await step("Pásztázás közben a kijelölés megmarad", async () => {
  oneWire().props.onClick(); await tick();
  assert.ok(wireSelected() && canvasPanel());
  const wirePointerHandler = oneWire().props.onPointerdown;
  canvas().props.onPointerdownCapture(emptyCanvasEvent(280, 180));
  zoomEvents.zoom({transform: d3.zoomIdentity.translate(25, 15), sourceEvent: {type: "mousemove"}});
  await tick();
  assert.equal(shieldCursor(), "grabbing");
  zoomEvents.end();
  canvas().props.onPointerup(emptyCanvasEvent(305, 195));
  await tick();
  assert.equal(shieldCursor(), "auto");
  assert.equal(canvas().props["data-drag-cursor"], undefined);
  assert.ok(wireSelected() && canvasPanel(), "panning keeps the selection and the canvas panel");
  assert.equal(oneWire().props.onPointerdown, wirePointerHandler, "panning keeps the scene render intact");
  zoomEvents.zoom({transform: d3.zoomIdentity});
  const backgroundClick = emptyCanvasEvent(280, 180);
  canvas().props.onPointerdownCapture(backgroundClick);
  canvas().props.onPointerup(backgroundClick);
  canvas().props.onClick(backgroundClick);
  await tick();
  assert.ok(!wireSelected() && !canvasPanel(), "clicking empty canvas clears the selection and closes the canvas panel");
  canvasToggle().props.onClick(); await tick();
  assert.ok(canvasPanel());
  canvasToggle().props.onClick(); await tick();
  assert.ok(!canvasPanel(), "the canvas toggle closes the canvas panel");
  toggle("Escape", true); await tick();
});

await step("Dupla kattintás: szerkesztés a dobozon", async () => {
  for (const ctrlKey of [false, true]) {
    for (let click = 0; click < 2; click++) {
      const target = graphic("outer");
      target.props.onPointerdown(event(target, 0, 0, {ctrlKey}));
      canvas().props.onPointerup(event(canvas(), 0, 0, {ctrlKey}));
      await tick();
    }
    assert.ok(!panel(), "left clicks do not open the quick tools");
    // A doboz szövege a dobozon, a szöveg helyén szerkeszthető (nincs fölé tett szövegmező).
    assert.equal(inBoxOf("inline-edit", "outer"), undefined);
    graphic("outer").props.onDblclick({stopPropagation() {}, ctrlKey}); await tick(); await tick();
    assert.ok(inBoxOf("box-edit", "outer"), "double-click edits the box text in place");
    assert.equal(prop("class", "node-text", graphic("outer")), undefined, "the editor replaces the drawn text");
    // Shift + Enter új sor (a böngésző beviteli eseménye), az Enter befejezi a szerkesztést.
    const editor = prop("aria-label", "Doboz szövege", box("outer"));
    let kept = false;
    editor.props.onKeydown({key: "Enter", shiftKey: true, stopPropagation() {}, preventDefault() { kept = true; }}); await tick();
    assert.ok(!kept && inBoxOf("box-edit", "outer"), "Shift + Enter stays in the editor");
    editor.props.onKeydown({key: "Enter", stopPropagation() {}, preventDefault() {}}); await tick();
    assert.equal(inBoxOf("box-edit", "outer"), undefined, "Enter finishes editing the box text");
    toggle("Escape", true); await tick();
  }
});

await step("Húzás és visszavonás", async () => {
  const down = event(graphic("outer"), 0, 0);
  graphic("outer").props.onPointerdown(down);
  await tick();
  const beforeDrag = writes;
  for (let x = 1; x <= 24; x++) {
    canvas().props.onPointermove(event(canvas(), x, 20));
    await new Promise(resolve => setTimeout(resolve, 8));
  }
  assert.equal(writes, beforeDrag, "holding and moving must not write the worksheet");
  canvas().props.onPointerup(event(canvas(), 24, 20));
  await new Promise(resolve => setTimeout(resolve, 150));
  assert.equal(writes, beforeDrag + 1);
  await press("Visszavonás"); await save();
  assert.deepEqual(model("outer").position, {x: 0, y: 0});
  assert.ok(button("Visszavonás").props.disabled);
  await press("Újra");
  await new Promise(resolve => setTimeout(resolve, 100));
  await save();
  await drag(graphic("outer"), 24, 20, 0, 0);
  await save();
});

// Azonnali (optimista) húzás az új rajzolón (editor.js claimGesture): a doboz a szerver foglalásának megérkezése előtt
// mozdul és kijelöltnek látszik; a húzás a végéig csak látvány (az elem beírt transzformja), a modellbe a foglalás után,
// a felengedéskor kerül. A „mozgás” jelző a mozgó elemen van, nem a munkaterület gyökerén; a húzott doboz a rétegsorrendben
// a helyén marad (`data-lifted`: z-index emeli).
await step("Azonnali húzás a foglalás előtt", async () => {
  const box = () => graphic("outside").closest(".world-svg");
  const workspace = find(n => classList(n.props.class).includes("editor-workspace"));
  const start = structuredClone(model("outside").position), order = paintOrder(graphic("outer"));
  // A dobozok elemeinek sorrendje a világkonténerben (a mozgó vonalak külön rétege a húzás idejére jön létre).
  const siblings = () => box().parent.children.filter(child => child.props["data-layer"] === "node-layer").map(child => find(n => n.props["data-node"], child)?.props["data-node"]);
  const arranged = siblings().join(",");
  let grant;
  holdSelect = new Promise(resolve => { grant = resolve; });
  graphic("outside").props.onPointerdown(event(graphic("outside"), start.x, start.y));
  await tick();
  assert.ok(classList(graphic("outside").props.class).includes("own-selected"), "a megfogott doboz a foglalás előtt is kijelöltnek látszik");
  assert.notEqual(selectedNode, "outside", "a szerver még nem adta meg a foglalást");
  canvas().props.onPointermove(event(canvas(), start.x + 40, start.y + 30)); await tick();
  assert.equal(box().style.transform, "translate(40px, 30px)", "a doboz a foglalás előtt is mozdul");
  assert.equal(box().props["data-lifted"], "", "a húzott elem z-index-szel emelkedik");
  assert.equal(box().props["data-moving"], "", "a mozgás jelzője a mozgó elemen van");
  assert.equal(workspace.props["data-moving"], undefined, "a munkaterület gyökerén nincs mozgás-jelző (teljes lapos stílusszámítás lenne)");
  assert.equal(siblings().join(","), arranged, "a húzás nem rendezi át a dobozok elemeit");
  assert.ok(paintOrder(graphic("outside")) > order, "a húzott doboz a nem kiemelt dobozok fölött áll");
  assert.equal(graphic("outside").props.transform, "translate(" + start.x + " " + start.y + ")", "a doboz rajza a modell szerinti helyén marad");
  assert.equal(shownAt("outside"), "translate(" + (start.x + 40) + " " + (start.y + 30) + ")");
  const written = writes;
  canvas().props.onPointerup(event(canvas(), start.x + 40, start.y + 30)); await tick();
  assert.equal(writes, written, "a felengedés megvárja a foglalást: addig nincs mentés");
  holdSelect = null; grant(); await save();
  assert.equal(selectedNode, "outside");
  assert.deepEqual(model("outside").position, {x: start.x + 40, y: start.y + 30}, "a foglalás után a doboz az új helyére kerül");
  assert.ok(!box().style.transform && box().props["data-lifted"] === undefined && box().props["data-moving"] === undefined, "a végén az elem jelzői lekerülnek");
  await press("Visszavonás"); await save();
  assert.deepEqual(model("outside").position, start);

  // Megtagadott foglalás (közben más fogta meg): a doboz visszaugrik, a lap nem változik.
  toggle("Escape", true); await tick();
  graphic("outer").props.onPointerdown(event(graphic("outer"), 0, 0)); await tick();
  canvas().props.onPointerup(event(canvas(), 0, 0)); await save();
  holdSelect = new Promise(resolve => { grant = resolve; });
  denySelect = true;
  const before = writes;
  graphic("outside").props.onPointerdown(event(graphic("outside"), start.x, start.y)); await tick();
  canvas().props.onPointermove(event(canvas(), start.x + 60, start.y + 10)); await tick();
  assert.equal(box().style.transform, "translate(60px, 10px)");
  holdSelect = null; grant(); await tick(); await tick();
  assert.ok(!box().style.transform && box().props["data-lifted"] === undefined, "megtagadott foglalásnál a doboz visszaugrik");
  assert.ok(!classList(graphic("outside").props.class).includes("own-selected"), "és nem látszik kijelöltnek");
  canvas().props.onPointermove(event(canvas(), start.x + 90, start.y + 10)); await tick();
  assert.ok(!box().style.transform, "a megtagadott húzás nem mozgat tovább");
  canvas().props.onPointerup(event(canvas(), start.x + 90, start.y + 10)); await save();
  denySelect = false;
  assert.equal(writes, before, "a megtagadott húzás nem ment");
  assert.deepEqual(model("outside").position, start);
});

await step("Másolás Alt-tal", async () => {
  // Duplicate connections and the box as one operation, and discard a cancelled drag.
  const sourceBeforeClone = structuredClone(model("outside"));
  await drag(graphic("outside"),340,0,390,45,{altKey:true},true);
  await save();
  assert.equal(sheet.nodes.length,5);
  const cloneSource = graphic("outside");
  cloneSource.props.onPointerdown(event(cloneSource, 340, 0, {altKey: true}));
  canvas().props.onPointermove(event(canvas(), 390, 45, {altKey: true}));
  // Minden vonalrétegből (a szabad végű "one" az alsó rétegben van, a javasolt kapcsolat a felsőben).
  const wireCount = () => {
    const layers = [];
    const collect = n => { if (classList(n.props?.class).includes("wire-layer")) layers.push(n); else n.children?.forEach(collect); };
    collect(root);
    return layers.flatMap(layer => layer.children).filter(n => n.props["data-edge"]).length;
  };
  await tick();
  assert.equal(wireCount(), 2);
  listeners.keydown({key: "Shift", altKey: true, shiftKey: true});
  await tick();
  // Shift: példánymásolat lesz (a vonalak sajátok, a másolt vonal nem jön).
  assert.equal(wireCount(), 1, "Shift: a példánymásolat vonal nélkül készül");
  listeners.keyup({key: "Shift", altKey: true, shiftKey: false});
  await tick();
  assert.equal(wireCount(), 2, "Shift nélkül újra a másolt vonallal");
  titleActions.length = 0;
  canvas().props.onPointerup(event(canvas(), 390, 45, {altKey: true, shiftKey: true}));
  await save(); await tick();
  const duplicate = sheet.nodes.find(n => n.text === "outside" && n.id !== "outside");
  // A másolat kijelölve marad, de nem nyílik szerkesztésre (2026-12-16).
  assert.deepEqual(titleActions, []);
  assert.ok(!boxEditor(duplicate.id), "a másolt doboz nem nyílik szerkesztésre");
  assert.ok(ownSelected(duplicate.id), "a másolat kijelölve");
  assert.equal(inBoxOf("inline-edit", duplicate.id), undefined);
  toggle("Escape", true); await tick();
  assert.deepEqual(duplicate.position,{x:390,y:45});
  assert.equal(duplicate.fill,sourceBeforeClone.fill);
  // Shift-tel elengedve: az eredeti példánya (közös csoport, saját sorszám), vonal nélkül; az eredeti többi mezője változatlan.
  assert.ok(!sheet.edges.some(e => e.source === duplicate.id || e.target.node === duplicate.id), "a példánymásolatnak nincs vonala");
  assert.ok(model("outside").instance && duplicate.instance === model("outside").instance);
  assert.deepEqual([model("outside").no, duplicate.no], [1, 2]);
  assert.deepEqual({...model("outside"), instance: undefined, no: undefined}, {...sourceBeforeClone, instance: undefined, no: undefined});
  await press("Visszavonás"); await save();
  assert.deepEqual(model("outside"), sourceBeforeClone, "visszavonva az eredeti sem példány");
  assert.equal(sheet.nodes.length,5);
  assert.equal(sheet.edges.length,1);

  const unlinkedSource = graphic("outside");
  unlinkedSource.props.onPointerdown(event(unlinkedSource, 340, 0, {altKey: true, shiftKey: true}));
  canvas().props.onPointermove(event(canvas(), 390, 45, {altKey: true, shiftKey: true}));
  canvas().props.onPointerup(event(canvas(), 390, 45, {altKey: true, shiftKey: false}));
  await save();
  assert.equal(sheet.nodes.length, 6);
  assert.equal(sheet.edges.length, 2, "dropping after releasing Shift keeps only the duplicated connection");
  await press("Visszavonás"); await save();
});

await step("Másolás, kivágás, beillesztés", async () => {
  const clipboard = () => { const data = {}; return {files: [], data, setData(type, value) { data[type] = value; }, getData: type => data[type] ?? ""}; };
  const send = (type, clipboardData) => { let prevented = false; listeners[type]({preventDefault() { prevented = true; }, target: {}, clipboardData}); return prevented; };
  const start = structuredClone(sheet), objects = "application/x-thinknodes-objects";
  await properties("outside");
  const box = clipboard();
  assert.ok(send("copy", box));
  assert.equal(box.data["text/plain"], "outside");
  assert.deepEqual(JSON.parse(box.data[objects]).nodes.map(node => node.id), ["outside"]);
  assert.equal(JSON.parse(box.data[objects]).edges.length, 1, "a doboz szabad végű vonala vele megy");
  canvas().props.onPointermove(event(canvas(), 900, 700));
  send("paste", box); await tick(); await tick(); await save(); await tick();
  assert.equal(sheet.nodes.length, start.nodes.length + 1);
  const pasted = sheet.nodes.at(-1);
  assert.equal(pasted.text, "outside");
  assert.notEqual(pasted.id, "outside");
  assert.ok(Math.abs(pasted.position.x - 900) < 200 && Math.abs(pasted.position.y - 700) < 200, "a mutatónál");
  assert.equal(sheet.edges.at(-1).source, pasted.id);
  assert.ok(!boxEditor(pasted.id), "a beillesztett doboz nem nyílik szerkesztésre");
  assert.ok(ownSelected(pasted.id));
  // Kivágás: a kijelölt (most beillesztett) doboz eltűnik, és visszailleszthető.
  const cut = clipboard();
  assert.ok(send("cut", cut)); await save();
  assert.equal(sheet.nodes.length, start.nodes.length);
  send("paste", cut); await tick(); await tick(); await save(); await tick();
  assert.equal(sheet.nodes.length, start.nodes.length + 1);
  send("cut", clipboard()); await save();
  // Egy munkalapon egy fájl csak egyszer szerepelhet: másik lapról beilleszthető, másodszor nem; nem klónozható, nem példány.
  const foreign = clipboard(), origin = JSON.parse(box.data[objects]);
  foreign.setData(objects, JSON.stringify({...origin, path: origin.path + "/masik-lap", edges: [],
    nodes: [{...origin.nodes[0], id: "idegen", type: "text", text: "", file: {asset: "egyszeri.md", filename: "egyszeri.md", source: "masik"}}]}));
  send("paste", foreign); await tick(); await tick(); await save(); await tick();
  assert.equal(sheet.nodes.length, start.nodes.length + 1);
  const fileBox = sheet.nodes.at(-1);
  assert.equal(fileBox.file?.filename, "egyszeri.md");
  send("paste", foreign); await tick(); await tick(); await save(); await tick();
  assert.equal(sheet.nodes.length, start.nodes.length + 1, "ugyanaz a fájl másodszor nem illeszthető be");
  await properties(fileBox.id);
  assert.equal(await findTool("Példánymásolat"), undefined, "fájldobozból nem készül példány");
  for (const shiftKey of [false, true]) {
    const at = fileBox.position;
    await drag(graphic(fileBox.id), at.x, at.y, at.x + 60, at.y + 50, {altKey: true, shiftKey}, true); await save();
    assert.equal(sheet.nodes.length, start.nodes.length + 1, "a fájldoboz nem klónozható");
  }
  await properties(fileBox.id);
  const moved = clipboard();
  send("cut", moved); await save();
  assert.equal(sheet.nodes.length, start.nodes.length);
  send("paste", moved); await tick(); await tick(); await save(); await tick();
  assert.equal(sheet.nodes.length, start.nodes.length + 1, "kivágás után visszailleszthető");
  send("cut", clipboard()); await save();
  // Sérült vagy idegen tartalom nem objektum.
  const broken = clipboard(); broken.setData(objects, '{"nodes":[{"id":1}],"edges":[]}');
  assert.ok(!send("paste", broken));
  // Írás közben a vágólap a szövegé.
  listeners.copy({preventDefault() { assert.fail("szövegmezőben a lap nem veheti el a másolást"); }, target: {closest: () => ({})}, clipboardData: clipboard()});
  toggle("Escape", true); await tick(); await save();
  assert.deepEqual(sheet.nodes.map(node => node.id), start.nodes.map(node => node.id));
  assert.deepEqual(sheet.edges, start.edges);
});

await step("Téglalapos kijelölés, csoport, igazítás", async () => {
  // Rectangle selection, one-step group moves/deletes and alignment on release.
  selectArea(-160,-130,160,130);
  await tick();
  // A csoportos kijelölés összegzője a panellel megszűnt: a kijelölt dobozok és vonalak a saját kijelölés jelzéséből.
  const selection = () => {
    const boxes = sheet.nodes.filter(n => n.type !== "junction" && graphic(n.id) && ownSelected(n.id)).length;
    const wires = sheet.edges.filter(e => find(n => classList(n.props.class).includes("wire-own"), prop("data-edge", e.id) ?? element("none"))).length;
    return boxes + " doboz, " + wires + " vonal";
  };
  assert.equal(selection(), "3 doboz, 0 vonal");
  selectArea(389,-2,392,2,{shiftKey:true,ctrlKey:true}); await tick();
  assert.equal(selection(), "4 doboz, 0 vonal");
  shiftClick("outside"); await tick();
  assert.equal(selection(), "3 doboz, 0 vonal");
  selectArea(370,125,380,132,{ctrlKey:true,shiftKey:true}); await tick();
  assert.equal(selection(), "3 doboz, 1 vonal");
  selectArea(-160,-130,160,130); await tick();
  canvas().props.onPointerdownCapture(event(canvas(),0,0,{target:{closest: selector => selector.includes("[data-node]") ? {dataset:{node:"outer"}} : null}}));
  canvas().props.onPointermove(event(canvas(),25,35));
  canvas().props.onPointerup(event(canvas(),25,35));
  await save();
  assert.deepEqual(model("child").position,{x:35,y:45});
  assert.deepEqual(model("outer").position,{x:25,y:35});
  await press("Visszavonás"); await save();
  assert.deepEqual(model("child").position,{x:10,y:10});
  listeners.keydown({key:"Delete"}); await save();
  assert.ok(!model("child") && !model("outer") && !model("inner"));
  await press("Visszavonás"); await save();
  assert.ok(model("outer") && model("inner") && model("child"));
  const titleSpan = find(n => n.tag === "tspan" && text(n) === "outer",graphic("outer"));
  titleSpan.props.onPointerdown(event(titleSpan,0,0,{altKey:true,ctrlKey:true}));
  await tick();
  canvas().props.onPointermove(event(canvas(),125,-90,{altKey:true}));
  canvas().props.onPointerup(event(canvas(),125,-90,{altKey:true}));
  await save();
  assert.equal(model("outer").alignment,"right");
  assert.equal(model("outer").verticalAlignment,"top");
  await press("Visszavonás"); await save();
  assert.equal(model("outer").alignment,"center");
});
await step("Csoportzár és élő csoportos húzás (grab)", async () => {
  // docs/szinkron-modositasok-plan.md, 5. fázis: más húzott csoportja a foglalás-keretből (`grab`) ismert, és egyetlen
  // közös eltolással mozog; a mozgás nem a lapsorszámhoz kötött, a mentés megérkezése vagy az elengedés zárja le.
  const shownAt = id => {
    const g = graphic(id), [, x, y] = /translate\(([^ ]+) ([^)]+)\)/.exec(g.props.transform);
    const lifted = /translate\(([-\d.e]+)px, ([-\d.e]+)px\)/.exec(String(g.closest(".world-svg")?.style.transform ?? ""));
    return "translate(" + (+x + (lifted ? +lifted[1] : 0)) + " " + (+y + (lifted ? +lifted[2] : 0)) + ")";
  };
  const at = (id, dx = 0, dy = 0) => "translate(" + (model(id).position.x + dx) + " " + (model(id).position.y + dy) + ")";
  const me = {mine: true, id: "me", name: "admin", color: "#365bd6", node: null, viewing: false, away: false};
  const bela = {mine: false, id: "p2", name: "bela", color: "#d63636", node: null, viewing: false, away: false};
  const poll = async reply => { finishPoll(reply); await tick(); await tick(); };
  const frame = async data => { socket.onmessage({data: JSON.stringify(shortFrame(data))}); await tick(); await tick(); };
  await poll(Response.json({version: "g1", revision: sheet.revision, holds: 20, participants: [me, bela]}));
  // A vonal szabad végének megjelenített helye (a szár útjának utolsó pontja).
  const wireEnd = () => find(n => n.props.class === "wire-line", oneWire()).props.d.split(/[ ML]+/).filter(Boolean).slice(-2).map(Number);
  const restEnd = wireEnd();
  await frame({hold: "p2", seq: 21, viewing: false, grab: ["auto", "outside"], wires: ["one"]});
  // A húzott csoport tagjai a fogó színével jelöltek (foglaltak), a csoporton kívüli doboz nem.
  assert.ok(classList(graphic("outside").props.class).includes("occupied") && classList(graphic("auto").props.class).includes("occupied"),
    "a más által húzott csoport tagjai foglaltnak jelöltek");
  assert.ok(!classList(graphic("outer").props.class).includes("occupied"));
  await frame({grab: "p2", revision: sheet.revision - 1, delta: {x: 30, y: 10}});
  // A csoporttal húzott szabad végű vonal vége is a közös eltolással mozog (2026-12-13).
  assert.deepEqual(wireEnd(), [restEnd[0] + 30, restEnd[1] + 10], "a csoport szabad végű vonala a csoporttal mozog");
  assert.equal(shownAt("outside"), at("outside", 30, 10), "a csoport tagja a közös eltolással látszik (régebbi sorszámú keretnél is)");
  assert.equal(shownAt("auto"), at("auto", 30, 10), "a csoport minden tagja mozog");
  assert.equal(shownAt("outer"), at("outer"), "a csoporton kívüli doboz nem");
  // A csoport mentése megérkezik: a mozgás lezárul, nincs kettős eltolás.
  const from = sheet.revision;
  model("outside").position.x += 32; model("auto").position.x += 32;
  sheet.revision++;
  await frame({patch: {from, rev: sheet.revision, nodes: encodeWorksheet({nodes: [model("outside"), model("auto")]}).nodes}});
  assert.equal(shownAt("outside"), at("outside"), "a mentés megérkezése lezárja a mozgást");
  assert.equal(shownAt("auto"), at("auto"));
  // Záró keret, illetve elengedés (a foglalás megszűnik).
  await frame({grab: "p2", revision: sheet.revision, delta: {x: -16, y: 0}});
  assert.equal(shownAt("outside"), at("outside", -16, 0));
  await frame({grab: "p2", revision: sheet.revision});
  assert.equal(shownAt("outside"), at("outside"), "a záró keret megszünteti az eltolást");
  await frame({grab: "p2", revision: sheet.revision, delta: {x: 8, y: 8}});
  await frame({hold: "p2", seq: 22, viewing: false});
  assert.equal(shownAt("auto"), at("auto"), "elengedés után nincs eltolás");
  assert.ok(!classList(graphic("outside").props.class).includes("occupied"), "elengedés után a jelölés megszűnik");
  model("outside").position.x -= 32; model("auto").position.x -= 32;
  sheet.revision++;
  await frame({patch: {from: sheet.revision - 1, rev: sheet.revision, nodes: encodeWorksheet({nodes: [model("outside"), model("auto")]}).nodes}});
  assert.deepEqual(wireEnd(), restEnd, "elengedés után a vonal vége a helyén");
  // Csak vonalakból álló kijelölés húzása (2026-12-13): a húzott csoport dobozok nélkül, csak vonalakkal jön, és mozog.
  await frame({hold: "p2", seq: 22.5, viewing: false, wires: ["one"]});
  await frame({grab: "p2", revision: sheet.revision, delta: {x: -12, y: 6}});
  // (A másik vége a helyén maradó dobozhoz kötött: az irány változik, a vég levágása kicsit eltér.)
  const movedEnd = wireEnd();
  assert.ok(Math.hypot(movedEnd[0] - restEnd[0] + 12, movedEnd[1] - restEnd[1] - 6) < 1.5, "a csak vonalas húzott csoport vonala mozog: " + movedEnd + " / " + restEnd);
  assert.equal(shownAt("outside"), at("outside"), "a csak vonalas csoport mozgása dobozt nem visz");
  await frame({grab: "p2", revision: sheet.revision});
  await frame({hold: "p2", seq: 22.7, viewing: false});
  assert.deepEqual(wireEnd(), restEnd, "a csak vonalas csoport elengedése után a vonal a helyén");
  // Más többes kijelölése nyugalomban (2026-12-13): a dobozai és a vonalai a kijelölő színével jelöltek és foglaltak.
  const peerGlow = () => !!find(n => n.tag === "g" && classList(n.props.class).includes("wire-glow"), oneWire());
  assert.ok(!peerGlow());
  await frame({hold: "p2", seq: 23, viewing: false, group: ["outside"], groupEdges: ["one"]});
  assert.ok(classList(graphic("outside").props.class).includes("occupied"), "más többes kijelölésének doboza foglalt");
  assert.ok(!classList(graphic("auto").props.class).includes("occupied"), "a kijelölésen kívüli doboz nem");
  assert.ok(peerGlow(), "más többes kijelölésének vonala a kijelölő színével jelölt");
  await frame({hold: "p2", seq: 24, viewing: false, edge: "one"});
  assert.ok(peerGlow() && !classList(graphic("outside").props.class).includes("occupied"), "más egy kijelölt vonala is jelölt");
  await frame({hold: "p2", seq: 25, viewing: false});
  assert.ok(!peerGlow(), "elengedés után a vonal jelölése megszűnik");

  // Küldés: a többes kijelölés húzása lefoglalja a tagokat, közös eltolást küld, a mentés után elenged.
  const sent = [];
  socket.readyState = 1;
  socket.send = text => sent.push(longFrame(JSON.parse(text)));
  const dragGroup = async (x, y) => {
    selectArea(-160,-130,160,130); await tick();
    canvas().props.onPointerdownCapture(event(canvas(),0,0,{target:{closest: selector => selector.includes("[data-node]") ? {dataset:{node:"outer"}} : null}}));
    canvas().props.onPointermove(event(canvas(),x,y));
    await tick(); await tick();
    canvas().props.onPointerup(event(canvas(),x,y));
    await save();
  };
  grabRequests.length = 0;
  await dragGroup(25, 35);
  assert.deepEqual([...grabRequests[0]].sort(), ["child", "inner", "outer"], "a húzás indulása lefoglalja a csoportot");
  assert.deepEqual(grabRequests.at(-1), [], "a mentés után elengedi");
  assert.equal(grabRequests.length, 2);
  assert.deepEqual(sent.filter(item => item.grab === true).at(-1)?.delta, {x: 25, y: 35}, "a közös eltolás megy a többieknek");
  assert.deepEqual(model("outer").position, {x: 25, y: 35});
  await press("Visszavonás"); await save();
  assert.deepEqual(model("outer").position, {x: 0, y: 0});
  // Elutasítás (más előbb fogta meg valamelyik tagot): a húzás megszakad, semmi nem mozdul.
  denyGrab = true;
  grabRequests.length = 0; sent.length = 0;
  const revision = sheet.revision;
  await dragGroup(40, 20);
  denyGrab = false;
  assert.equal(grabRequests.length, 1);
  assert.deepEqual(model("outer").position, {x: 0, y: 0}, "az elutasított húzás nem ment semmit");
  assert.equal(sheet.revision, revision);
  assert.ok(sent.some(item => item.grab === true && !item.delta), "a megszakadt húzás záró keretet küld");
  delete socket.send;
  delete socket.readyState;
  await poll(Response.json({version: "g2", revision: sheet.revision, holds: 23, participants: [me]}));
  selectArea(-160,-130,160,130); await tick();
});
await step("Szövegformázás: egyszerre egy kérés, a közben változott szövegek egy kötegben", async () => {
  // 2026-12-13: a futó kérést az új változás nem szakítja meg; ami közben változik, a válasz után egyetlen kérésben megy.
  const wait = async ms => { await new Promise(resolve => setTimeout(resolve, ms)); await tick(); };
  const texts = ["outer", "outside", "auto"].map(id => model(id).text);
  let release;
  textGate = new Promise(resolve => { release = resolve; });
  textRequests.length = 0;
  const remote = async (id, text) => {
    const from = sheet.revision;
    model(id).text = text;
    sheet.revision++;
    socket.onmessage({data: JSON.stringify({patch: {from, rev: sheet.revision, nodes: encodeWorksheet({nodes: [model(id)]}).nodes}})});
    await tick(); await tick();
  };
  await remote("outer", "Első lassú szöveg");
  await wait(40);
  assert.deepEqual(textRequests, [["Első lassú szöveg"]], "az első változás kérése elindult");
  await remote("outside", "Második közben");
  await remote("auto", "Harmadik közben");
  await wait(60);
  assert.equal(textRequests.length, 1, "amíg a kérés fut, nem indul új");
  release(); textGate = null;
  await wait(60);
  assert.deepEqual(textRequests.slice(1).map(list => [...list].sort()), [["Harmadik közben", "Második közben"]],
    "a közben változott szövegek a válasz után egy kötegben mennek");
  for (const [index, id] of ["outer", "outside", "auto"].entries()) await remote(id, texts[index]);
  await wait(60);
});
await step("Más átméretezése élőben látszik (rect)", async () => {
  // docs/szinkron-modositasok-plan.md, 6. fázis: a fogott doboz ideiglenes mérete a `rect` keretekből; nem helyi
  // módosítás (nem mentődik), megszakításnál és elengedésnél az eredeti áll vissza, a mentés megérkezése véglegesít.
  const me = {mine: true, id: "me", name: "admin", color: "#365bd6", node: null, viewing: false, away: false};
  const bela = node => ({mine: false, id: "p2", name: "bela", color: "#d63636", node, viewing: false, away: false});
  const poll = async reply => { finishPoll(reply); await tick(); await tick(); };
  const frame = async data => { socket.onmessage({data: JSON.stringify(shortFrame(data))}); await tick(); await tick(); };
  // A doboz mérete a rajzból: a foglalást jelző keret (selection-glow) nagyobb, ezért a legkisebb téglalap a dobozé.
  const drawn = id => {
    const g = graphic(id), boxes = [];
    (function walk(n) { if (n.tag === "rect" && n.props.width > 0) boxes.push(n); for (const child of n.children) walk(child); })(g);
    const box = boxes.sort((a, b) => a.props.width * a.props.height - b.props.width * b.props.height)[0];
    return g.props.transform + " " + box.props.width + "×" + box.props.height;
  };
  const original = structuredClone(model("outside")), before = drawn("outside"), writesBefore = patchBodies.length;
  await poll(Response.json({version: "r1", revision: sheet.revision, holds: 30, participants: [me, bela("outside")]}));
  await frame({node: "outside", revision: sheet.revision, rect: [original.position.x + 20, original.position.y + 10, original.width + 40, original.height + 20]});
  assert.notEqual(drawn("outside"), before, "az ideiglenes méret látszik");
  assert.ok(drawn("outside").startsWith("translate(" + (original.position.x + 20) + " " + (original.position.y + 10) + ")"));
  await frame({node: "outer", revision: sheet.revision, rect: [0, 0, 500, 500]});
  assert.equal(model("outer").width, 300, "nem fogott dobozra nem hat (a lap változatlan)");
  // Megszakított átméretezés (záró keret): az eredeti áll vissza.
  await frame({node: "outside", revision: sheet.revision});
  assert.equal(drawn("outside"), before, "megszakításnál az eredeti méret");
  // Elengedés mentés nélkül (pl. megszakadt kapcsolat): szintén visszaáll.
  await frame({node: "outside", revision: sheet.revision, rect: [original.position.x, original.position.y, original.width + 80, original.height]});
  assert.notEqual(drawn("outside"), before);
  await frame({hold: "p2", seq: 31, viewing: false});
  assert.equal(drawn("outside"), before, "elengedésnél az eredeti méret");
  // A mentés megérkezése véglegesít: a későbbi elengedés már nem állít vissza.
  await frame({hold: "p2", seq: 32, node: "outside", viewing: false});
  await frame({node: "outside", revision: sheet.revision, rect: [original.position.x, original.position.y, original.width + 60, original.height + 30]});
  const from = sheet.revision;
  Object.assign(model("outside"), {width: original.width + 60, height: original.height + 30});
  sheet.revision++;
  await frame({patch: {from, rev: sheet.revision, nodes: encodeWorksheet({nodes: [model("outside")]}).nodes}});
  const final = drawn("outside");
  assert.notEqual(final, before);
  await frame({hold: "p2", seq: 33, viewing: false});
  assert.equal(drawn("outside"), final, "a mentett méret marad");
  // Az ideiglenes méret nem helyi módosítás: mentés nem indul tőle.
  await save();
  assert.equal(patchBodies.length, writesBefore, "az élő méret nem mentődik");
  Object.assign(model("outside"), {width: original.width, height: original.height});
  sheet.revision++;
  await frame({patch: {from: sheet.revision - 1, rev: sheet.revision, nodes: encodeWorksheet({nodes: [model("outside")]}).nodes}});
  assert.equal(drawn("outside"), before);
  await poll(Response.json({version: "r2", revision: sheet.revision, holds: 34, participants: [me]}));
});
await step("A már átvett különbség kerete is lezárja az élő mozgást", async () => {
  // Böngészős próbában talált hiba (2026-12-13): ha más mentése előbb érkezik meg más úton (a saját mentés válaszában
  // vagy pótlással), mint a WebSocket-kerete, a keret eldobásakor az élő eltolás megmaradt, és a doboz az új helyén
  // kétszeresen eltolva látszott.
  const shownAt = id => {
    const g = graphic(id), [, x, y] = /translate\(([^ ]+) ([^)]+)\)/.exec(g.props.transform);
    const lifted = /translate\(([-\d.e]+)px, ([-\d.e]+)px\)/.exec(String(g.closest(".world-svg")?.style.transform ?? ""));
    return "translate(" + (+x + (lifted ? +lifted[1] : 0)) + " " + (+y + (lifted ? +lifted[2] : 0)) + ")";
  };
  const at = (id, dx = 0, dy = 0) => "translate(" + (model(id).position.x + dx) + " " + (model(id).position.y + dy) + ")";
  const me = {mine: true, id: "me", name: "admin", color: "#365bd6", node: null, viewing: false, away: false};
  const bela = {mine: false, id: "p2", name: "bela", color: "#d63636", node: "outside", viewing: false, away: false};
  const poll = async reply => { finishPoll(reply); await tick(); await tick(); };
  const frame = async data => { socket.onmessage({data: JSON.stringify(shortFrame(data))}); await tick(); await tick(); };
  await poll(Response.json({version: "k1", revision: sheet.revision, holds: 40, participants: [me, bela]}));
  const start = structuredClone(model("outside").position), from = sheet.revision;
  model("outside").position.x += 48;
  sheet.revision++;
  const saved = {patch: {from, rev: sheet.revision, nodes: encodeWorksheet({nodes: [model("outside")]}).nodes}};
  await frame(saved);
  assert.equal(shownAt("outside"), at("outside"), "a mentés megérkezett");
  // Újabb mozgáskeret, majd ugyanaz a (már átvett) különbség még egyszer: a mozgás ettől is lezárul.
  await frame({node: "outside", revision: sheet.revision, delta: {x: 48, y: 0}});
  assert.equal(shownAt("outside"), at("outside", 48, 0), "az élő eltolás látszik");
  await frame(saved);
  assert.equal(shownAt("outside"), at("outside"), "a már átvett különbség kerete után nincs kettős eltolás");
  model("outside").position = start;
  sheet.revision++;
  await frame({patch: {from: sheet.revision - 1, rev: sheet.revision, nodes: encodeWorksheet({nodes: [model("outside")]}).nodes}});
  await poll(Response.json({version: "k2", revision: sheet.revision, holds: 41, participants: [me]}));
});
// A panel mezői helyett a címke a vásznon, helyben szerkeszthető; a módosítás egy lépésben visszavonható.
await step("Vonalcímke a vásznon, visszavonás", async () => {
  await properties("one");
  await press("Címke szerkesztése");
  assert.ok(labelInput(), "the label is edited on the canvas");
  assert.equal(panel(), undefined, "editing closes the quick tools");
  typeInline("Felirat");
  await save();
  assert.equal(edge("one").label, "Felirat");
  await press("Visszavonás"); await save();
  assert.equal(edge("one").label, undefined);
  await press("Újra"); await save();
  assert.equal(edge("one").label, "Felirat");
  await press("Visszavonás"); await save();
  toggle("Escape", true); await tick();
});
await step("A vásznon gépelt szöveg menet közben mentődik", async () => {
  // docs/szinkron-modositasok-plan.md, 7. fázis: a helyben szerkesztett mező piszkozata a gépelés ütemében (fél
  // másodperc) a lapba kerül és mentődik, a mező közben nyitva marad; a gépelés egyetlen visszavonási lépés.
  await properties("one");
  await press("Címke szerkesztése");
  const writes = patchBodies.length;
  labelInput().props.onInput({target: {innerText: "Fel"}});
  await tick();
  assert.equal(edge("one").label, undefined, "a leütés maga nem ír a lapba");
  await new Promise(resolve => setTimeout(resolve, 650)); await tick();
  assert.ok(labelInput(), "a mező nyitva maradt");
  assert.equal(edge("one").label, "Fel", "a piszkozat fél másodperc után mentve");
  assert.equal(patchBodies.length, writes + 1, "egy mentés ment");
  labelInput().props.onInput({target: {innerText: "Felirat"}});
  typeInline("Felirat kész");
  await save();
  assert.equal(edge("one").label, "Felirat kész", "a mező elhagyása a végső szöveget menti");
  await press("Visszavonás"); await save();
  assert.equal(edge("one").label, undefined, "a gépelés egyetlen visszavonási lépés");
  toggle("Escape", true); await tick();
});
await step("Gépelés közben nincs mentés: élő keret megy, a szöveg végén egy mentés", async () => {
  // 2026-12-13: nyitott kapcsolatnál a gépelés ütemében csak a `typing` keret megy (az eltérés a MENTETT szövegtől), a
  // mentés a mező elhagyásakor jön; biztonsági mentés a gépelés 5 mp-es szünetében. (Kapcsolat nélkül a régi út él:
  // az előző szakasz.)
  const me = {mine: true, id: "me", name: "admin", color: "#365bd6", node: null, viewing: false, away: false};
  const bela = {mine: false, id: "p2", name: "bela", color: "#d63636", node: null, viewing: false, away: false};
  const poll = async reply => { finishPoll(reply); await tick(); await tick(); };
  const wait = async ms => { await new Promise(resolve => setTimeout(resolve, ms)); await tick(); };
  await poll(Response.json({version: "t1", revision: sheet.revision, holds: 40, participants: [me, bela]}));
  const sent = [], typed = () => sent.filter(item => item.typing);
  socket.send = data => sent.push(longFrame(JSON.parse(data)));
  socket.readyState = 1;
  await properties("one");
  await press("Címke szerkesztése");
  const writes = patchBodies.length;
  labelInput().props.onInput({target: {innerText: "Fel"}});
  await wait(650);
  assert.equal(patchBodies.length, writes, "gépelés közben nincs mentés");
  assert.deepEqual(typed().at(-1), {typing: true, edge: "one", key: "label", at: 0, cut: 0, add: "Fel", size: 0, sum: printHash("")},
    "az élő keret a mentett (üres) szövegtől való eltérést viszi");
  assert.equal(edge("one").label, undefined, "a szerver lapja változatlan");
  labelInput().props.onInput({target: {innerText: "Felirat"}});
  await wait(650);
  assert.equal(patchBodies.length, writes, "a második ütemben sincs mentés");
  assert.equal(typed().at(-1).add, "Felirat", "a keret mindig a mentett szöveghez mér");
  assert.ok(labelInput(), "a mező nyitva maradt");
  typeInline("Felirat kész");
  await save();
  assert.equal(patchBodies.length, writes + 1, "a szöveg végén egyetlen mentés");
  assert.equal(edge("one").label, "Felirat kész");
  // Szünet a gépelésben (5 mp): biztonsági mentés, a mező nyitva marad.
  await properties("one");
  await press("Címke szerkesztése");
  labelInput().props.onInput({target: {innerText: "Felirat kész!"}});
  await wait(650);
  assert.equal(patchBodies.length, writes + 1);
  assert.deepEqual(typed().at(-1), {typing: true, edge: "one", key: "label", at: 12, cut: 0, add: "!", size: 12, sum: printHash("Felirat kész")},
    "mentés után a keret az új mentett szöveghez mér");
  await wait(5300);
  assert.equal(patchBodies.length, writes + 2, "a gépelés szünetében mentés megy");
  assert.equal(edge("one").label, "Felirat kész!");
  assert.ok(labelInput(), "a mező a szünetbeli mentésnél is nyitva maradt");
  // A mentettre visszaírt szöveg: a többieknél az ideiglenes szöveg megszűnik (üres eltérés), mentés nem megy.
  labelInput().props.onInput({target: {innerText: "Felirat kész!?"}});
  await wait(650);
  assert.equal(typed().at(-1).add, "?");
  labelInput().props.onInput({target: {innerText: "Felirat kész!"}});
  await wait(650);
  assert.deepEqual(typed().at(-1), {typing: true, edge: "one", key: "label", at: 0, cut: 0, add: "", size: 13, sum: printHash("Felirat kész!")},
    "a visszaírt szövegnél üres eltérés megy");
  typeInline("Felirat kész!");
  await save();
  assert.equal(patchBodies.length, writes + 2, "változatlan szövegnél nincs mentés");
  delete socket.send;
  delete socket.readyState;
  await press("Visszavonás"); await save();
  await press("Visszavonás"); await save();
  assert.equal(edge("one").label, undefined, "visszavonva");
  toggle("Escape", true); await tick();
  await poll(Response.json({version: "t2", revision: sheet.revision, holds: 41, participants: [me]}));
});
await step("Más gépelt szövege élőben látszik (typing)", async () => {
  // A fogott doboz / kijelölt vonal ideiglenes szövege a `typing` keretekből: nem helyi módosítás (nem mentődik), a
  // mentés megérkezése véglegesít, mentés nélküli elengedésnél a mentett szöveg áll vissza.
  const me = {mine: true, id: "me", name: "admin", color: "#365bd6", node: null, viewing: false, away: false};
  const bela = (node, edge) => ({mine: false, id: "p2", name: "bela", color: "#d63636", node, edge, viewing: false, away: false});
  const poll = async reply => { finishPoll(reply); await tick(); await tick(); };
  const frame = async data => { socket.onmessage({data: JSON.stringify(shortFrame(data))}); await tick(); await tick(); };
  // A vonal felirata a rajzolt vonal akadálymentes nevében is áll (felirat nélkül: „Vonal”).
  const shown = () => find(n => n.props?.["data-edge"] === "one" && n.props["aria-label"] != null)?.props["aria-label"] ?? "";
  const writesBefore = patchBodies.length, before = shown();
  const typing = (add, base = "", extra = {}) => ({typing: true, edge: "one", key: "label", at: base.length, cut: 0, add, size: base.length, sum: printHash(base), ...extra});
  await poll(Response.json({version: "y1", revision: sheet.revision, holds: 50, participants: [me, bela(null, "one")]}));
  await frame(typing("Élő"));
  assert.ok(shown().includes("Élő"), "az ideiglenes szöveg látszik: " + shown());
  await frame(typing("Élő felirat"));
  assert.ok(shown().includes("Élő felirat"), "a következő keret is a mentett szöveghez mér");
  await frame(typing("Hibás", "más alap"));
  assert.ok(shown().includes("Élő felirat"), "más mentett szöveghez mért keret kimarad");
  await frame({...typing("Idegen"), edge: undefined, node: "outer", key: "text"});
  assert.ok(!text(graphic("outer")).includes("Idegen"), "nem fogott dobozra nem hat");
  // Üres eltérés: a mentett szöveg áll vissza.
  await frame(typing(""));
  assert.equal(shown(), before, "üres eltérésnél a mentett szöveg");
  // Elengedés mentés nélkül: visszaáll.
  await frame(typing("Elvész"));
  assert.ok(shown().includes("Elvész"));
  await poll(Response.json({version: "y2", revision: sheet.revision, holds: 51, participants: [me, bela(null, undefined)]}));
  assert.equal(shown(), before, "mentés nélküli elengedésnél a mentett szöveg");
  // A mentés megérkezése véglegesít.
  await poll(Response.json({version: "y3", revision: sheet.revision, holds: 52, participants: [me, bela(null, "one")]}));
  await frame(typing("Mentve"));
  const from = sheet.revision;
  edge("one").label = "Mentve";
  sheet.revision++;
  await frame({patch: {from, rev: sheet.revision, edges: encodeWorksheet({nodes: [], edges: [edge("one")]}).edges}});
  await poll(Response.json({version: "y4", revision: sheet.revision, holds: 53, participants: [me]}));
  assert.ok(shown().includes("Mentve"), "a mentett szöveg marad az elengedés után");
  // Az ideiglenes szöveg nem helyi módosítás: mentés nem indul tőle.
  await save();
  assert.equal(patchBodies.length, writesBefore, "más gépelt szövege nem mentődik");
  delete edge("one").label;
  sheet.revision++;
  await frame({patch: {from: sheet.revision - 1, rev: sheet.revision, edges: encodeWorksheet({nodes: [], edges: [edge("one")]}).edges}});
  assert.equal(shown(), before);
});
await step("Konténerek", async () => {
  assert.equal(button("Konténer"), undefined);
  await drag(graphic("outer"), 0, 0, 9, 10); await save();
  assert.equal(model("outer").parent, undefined);
  assert.equal(model("inner").parent, undefined);
  assert.equal(model("child").parent, undefined);
  await drag(graphic("outer"), 9, 10, 0, 0); await save();
  const placeChild = event(graphic("child"), 10, 10);
  graphic("child").props.onPointerdown(placeChild);
  const childOverInner = event(canvas(), 20, 10);
  canvas().props.onPointermove(childOverInner); await tick();
  assert.equal(candidateBorder("inner").props["stroke-dasharray"], "10 7");
  assert.equal(candidateBorder("outer"), undefined);
  assert.equal(isContainer("inner"), false);
  canvas().props.onPointercancel(childOverInner); await tick();
  assert.equal(candidateBorder("inner"), undefined);
  await drag(graphic("child"), 10, 10, 20, 10); await save();
  assert.equal(isContainer("inner"), true);
  assert.equal(candidateBorder("inner"), undefined);
  await drag(graphic("child"), 20, 10, 10, 10); await save();
  await drag(graphic("inner"), 10, 10, 20, 10); await save();
  await drag(graphic("inner"), 20, 10, 10, 10);
  await save();
  assert.equal(model("child").parent, "inner");
  assert.equal(model("inner").parent, "outer");
  assert.equal(isContainer("outer"), true);
  const beforeInnerWire = sheet.edges.length;
  await drag(graphic("outer"), 140, 70, 105, 70, {ctrlKey: true});
  await save();
  assert.equal(sheet.edges.length, beforeInnerWire, "an inward drag over empty space cannot connect to the source");
  await drag(graphic("outer"), 140, 70, 10, 10, {ctrlKey: true});
  await save();
  const innerWire = sheet.edges.find(e => e.source === "outer" && e.target.node === "child");
  assert.ok(innerWire, "an inward drag connects to the innermost box");
  const wireGraphic = prop("data-edge", innerWire.id);
  assert.ok(paintOrder(wireGraphic) > paintOrder(graphic("inner")), "the wire paints over both containers");
  assert.ok(paintOrder(wireGraphic) > paintOrder(graphic("outer")), "the wire paints over both containers");
  assert.ok(paintOrder(wireGraphic) > paintOrder(graphic("child")), "the wire paints over the inner box too");
  await press("Visszavonás"); await save();
  // A konténer a szövegének első sorát mutatja (a panel szövegmezője – és vele a Markdown-várakozás próbája – megszűnt).
  const renderedBody = () => prop("data-body-row", "", graphic("outer"));
  await new Promise(resolve => setTimeout(resolve, 100));
  assert.equal(text(renderedBody()), model("outer").text.split("\n")[0]);
  await drag(graphic("outer"), -100, -100, -60, -70);
  await save();
  assert.deepEqual(model("child").position, {x: 50, y: 40});
  assert.deepEqual(model("inner").position, {x: 50, y: 40});
  await properties("outer");
  await press("Tartalom rögzítése");
  // A zárolt konténer kerete a sima dobozéval egyezik (1,6); kijelölve (itt az) a kijelölés kerete (editor.js selectWidth: 4).
  assert.equal(prop("data-locked-outline", "", graphic("outer")).props["stroke-width"], 4);
  await drag(graphic("child"), 50, 40, 95, 62);
  await save();
  assert.deepEqual(model("child").position, {x: 50, y: 40});
  await drag(graphic("outside"), 340, 0, 190, 30); await save();
  assert.equal(model("outside").parent, undefined, "exactly 50 percent is insufficient");
  await drag(graphic("outside"), 190, 30, 180, 30); await save();
  assert.equal(model("outside").parent, "outer");
  await properties("outer");
  assert.equal(button("Konténer feloldása"), undefined);
  await press("Tartalom rögzítése");
  await drag(graphic("outer"), 40, 30, 440, -270); await save();
  await drag(graphic("inner"), 450, -260, 50, 40); await save();
  await drag(graphic("outside"), 580, -270, 180, 30); await save();
  assert.equal(model("inner").parent, undefined);
  assert.equal(model("child").parent, "inner");
  assert.equal(model("outside").parent, undefined);
  // A kiürült konténer újra sima doboz: mozgatva nem fog be más dobozt, akárhogy fedi.
  assert.equal(isContainer("outer"), false, "an emptied container is a plain box again");
  await drag(graphic("outer"), 440, -270, 330, 30); await save();
  assert.equal(model("outside").parent, undefined);
  await drag(graphic("outer"), 330, 30, 320, 30); await save();
  assert.equal(model("outside").parent, undefined, "a plain box captures nothing when it is moved over another box");
  // A ráejtett doboztól újra konténer lesz.
  await drag(graphic("outside"), 180, 30, 195, 30); await save();
  assert.equal(model("outside").parent, "outer");
  assert.equal(isContainer("outer"), true);
  await drag(graphic("outside"), 195, 30, 180, 30); await save();
  assert.equal(model("outside").parent, "outer");
  assert.deepEqual(model("outside").position, {x: 180, y: 30});
  await properties("outside");
  assert.equal(button("Kiemelés").props["aria-pressed"], false);
  await press("Kiemelés"); await save();
  assert.equal(model("outside").elevated, true);
  assert.equal(model("outside").parent, undefined);
  assert.deepEqual(model("outside").position, {x: 180, y: 30});
  assert.equal(button("Kiemelés").props["aria-pressed"], true);
  const shadow = prop("class", "node-shadow", graphic("outside"));
  assert.ok(shadow);
  assert.equal(find(n => n.props.stroke !== undefined, shadow), undefined);
  assert.equal(text(button("Kiemelés")), "");
  assert.equal(prop("id", "elevated-box-shadow"), undefined);
  assert.ok(paintOrder(graphic("outside")) > paintOrder(graphic("outer")));
  await drag(graphic("outside"), 180, 30, 300, 40); await save();
  assert.equal(model("outside").parent, undefined, "an elevated box cannot be dropped into a container");
  await press("Visszavonás"); await save();
  await drag(graphic("outer"), 320, 30, 310, 30); await save();
  assert.equal(model("outside").parent, undefined, "a moving container cannot capture an elevated box");
  await press("Visszavonás"); await save();
  await properties("outside");
  await press("Kiemelés"); await save();
  assert.equal(prop("class", "node-shadow", graphic("outside")), undefined);
  await drag(graphic("outside"), 180, 30, 195, 30); await save();
  assert.equal(model("outside").parent, "outer", "turning elevation off allows containment again");
  await press("Visszavonás"); await save();
  await press("Visszavonás"); await save();
  await press("Visszavonás"); await save();
  assert.equal(model("outside").elevated, undefined);
  assert.equal(model("outside").parent, "outer");
  // A dobozt két húzás tette a konténerbe (oda és vissza a helyére): mindkettőt vissza kell vonni.
  await press("Visszavonás"); await save();
  await press("Visszavonás"); await save();
  assert.equal(model("outside").parent, undefined);
  await press("Visszavonás"); await save();
});

await step("Kapcsolat húzása dobozra", async () => {
  // A drag from the middle attaches to the box even when it starts away from its border.
  canvas().props.onPointermove(event(canvas(), 180, 30, {ctrlKey: true}));
  await tick();
  assert.equal(find(n => n.props["data-anchor"]), undefined);
  titleActions.length = 0;
  await drag(graphic("outside"), 180, 30, -420, 0, {ctrlKey: true});
  // Húzással létrehozott kapcsolat: nincs mező és kurzor, a címke az első leütött betűvel nyílik (2026-12-16).
  assert.equal(labelInput(), undefined, "új vonalnál nincs szövegmező");
  listeners.keydown({key: "g"}); await tick();
  assert.ok(labelInput(), "az első betű megnyitja a feliratot (nem a rács kapcsolója)");
  assert.equal(labelInput().props.contenteditable, "plaintext-only");
  typeInline("Új kapcsolat");
  await save();
  assert.equal(sheet.edges.at(-1).source, "outside");
  // A Ctrl a húzás közben felengedve (a mozdulat Ctrl nélkül): kötés a dobozon belül, a mutató helyén (itt a közepén).
  assert.deepEqual(sheet.edges.at(-1).target, {node: "auto", at: [0.5, 0.5]});
  assert.equal(sheet.edges.at(-1).label, "Új kapcsolat");
  await press("Visszavonás"); await save();
  await press("Visszavonás"); await save();
  // A Ctrl a végéig nyomva: a doboz széle.
  graphic("outside").props.onPointerdown(event(graphic("outside"), 180, 30, {ctrlKey: true}));
  const held = event(canvas(), -420, 0, {ctrlKey: true});
  canvas().props.onPointermove(held); await tick();
  canvas().props.onPointerup(held); await tick(); await save();
  assert.equal(sheet.edges.at(-1).source, "outside");
  assert.deepEqual(sheet.edges.at(-1).target, {node: "auto"});
  await press("Visszavonás"); await save();
});

await step("Vonalvégek és csomópontok", async () => {
  // A további lépések a (közben kiürült, így sima dobozzá vált) „outer" dobozt a régi, távoli helyén várják.
  const outerPlace = model("outer").position;
  if (outerPlace.x !== 440 || outerPlace.y !== -270) { await drag(graphic("outer"), outerPlace.x, outerPlace.y, 440, -270); await save(); }
  assert.deepEqual(model("outer").position, {x: 440, y: -270});
  const free = endpoint("one", "target");
  assert.ok(["circle", "path"].includes(free.tag));
  assert.ok(["all", "stroke"].includes(free.props["pointer-events"]));
  const attached = endpoint("one", "source");
  assert.ok(paintOrder(attached) > paintOrder(graphic("outside")), "a fogantyúk a dobozok fölött állnak");
  const [attachedX, attachedY] = handleAt(attached);
  const anchor = model("outside");
  const dx = +attachedX - anchor.position.x, dy = +attachedY - anchor.position.y;
  const outward = Math.abs(dx) / anchor.width >= Math.abs(dy) / anchor.height
    ? {x: 6 * Math.sign(dx), y: 0} : {x: 0, y: 6 * Math.sign(dy)};
  const originalCapture = canvas().setPointerCapture;
  let capturePointer;
  canvas().setPointerCapture = pointerId => { capturePointer = pointerId; };
  attached.props.onPointerdown(event(attached, +attachedX, +attachedY));
  assert.equal(capturePointer, 1);
  const shortPull = event(canvas(), +attachedX + outward.x, +attachedY + outward.y);
  canvas().props.onPointermove(shortPull); await tick();
  assert.equal(shieldCursor(), "grabbing");
  canvas().props.onPointerup(shortPull); await save();
  canvas().setPointerCapture = originalCapture;
  assert.equal(edge("one").source, undefined);
  assert.deepEqual(edge("one").sourcePoint, {x: +attachedX + outward.x, y: +attachedY + outward.y});
  await press("Visszavonás"); await save();
  assert.equal(edge("one").source, "outside");
  await drag(graphic("outside"), 180, 30, 400, 230, {ctrlKey: true});
  await save();
  assert.equal(sheet.nodes.some(n => n.type === "junction"), false, "duplicate route cannot create a junction");
  await drag(graphic("auto"), -420, 0, 400, 230, {ctrlKey: true});
  await save();
  const junction = sheet.nodes.find(n => n.type === "junction");
  assert.equal(edge("one").target.node, junction.id);
  const secondID = sheet.edges.at(-1).id;
  assert.equal(edge(secondID).target.node, junction.id);
  await drag(graphic("child"), 50, 40, 400, 230, {ctrlKey: true});
  await save();
  assert.equal(sheet.edges.at(-1).target.node, junction.id);
  const junctionWires = sheet.edges.filter(e => e.target.node === junction.id).map(e => e.id);
  await drag(graphic(junction.id), 400, 230, 180, 30); await save();
  assert.deepEqual(model(junction.id).position, junction.position, "an invalid loop leaves the junction in place");
  assert.ok(junctionWires.every(id => edge(id).target.node === junction.id));
  await drag(graphic(junction.id), 400, 230, 440, -270, {}, true); await save();
  assert.ok(junctionWires.every(id => edge(id).target.node === junction.id));
  await drag(graphic(junction.id), 400, 230, 440, -270); await save();
  // Az „outer" itt már üres, tehát sima doboz: a ráejtett csomópont feloldódik benne.
  assert.equal(model(junction.id), undefined);
  assert.ok(junctionWires.every(id => edge(id).target.node === "outer"));
  await press("Visszavonás"); await save();
  assert.ok(model(junction.id));
  assert.ok(junctionWires.every(id => edge(id).target.node === junction.id));
  // Tartalmas konténerre (az „inner”-ben ott a „child”) ejtve viszont a csomópont a konténer tartalma lesz, a vonalai
  // rajta maradnak (az „inner” a gyereke mellett, üres részén kapja).
  assert.equal(model("child").parent, "inner");
  await drag(graphic(junction.id), 400, 230, 110, 80); await save();
  assert.equal(model(junction.id)?.parent, "inner", "a junction dropped on a container with content becomes its content");
  assert.ok(junctionWires.every(id => edge(id).target.node === junction.id));
  await press("Visszavonás"); await save();
  assert.equal(model(junction.id).parent, undefined);
  assert.deepEqual(model(junction.id).position, junction.position);
  toggle("Escape", true); await tick();   // a húzott csomópont kijelölve maradt: a csoportos próba üres kijelölésből indul
  shiftClick(junction.id); await tick();
  const batchJunctionHit = {closest: selector => selector.includes("[data-node]") ? {dataset: {node: junction.id}} : null};
  canvas().props.onPointerdownCapture(event(canvas(), 400, 230, {target: batchJunctionHit}));
  canvas().props.onPointermove(event(canvas(), 440, -270));
  await tick();
  canvas().props.onPointerup(event(canvas(), 440, -270));
  await save();
  assert.equal(model(junction.id), undefined);
  assert.ok(junctionWires.every(id => edge(id).target.node === "outer"));
  await press("Visszavonás"); await save();
  await detachDrag("one", "target", 450, 245, true);
  assert.equal(endpoint("one", "target").props.class, "wire-handle is-attached", "cancel restores the attachment");
  await detachDrag("one", "target", 450, 245);
  await save();
  assert.ok(edge("one").target.point);
  assert.ok(model(junction.id));
  // Ctrl + húzás a szabad vonalvégen: új vonal indul onnan, a vég csomóponttá válik, a két vonal abban találkozik.
  {
    const free = endpoint("one", "target");
    assert.equal(free.props.class, "wire-handle", "free end");
    const [fx, fy] = handleAt(free);
    const before = {edges: sheet.edges.length, nodes: sheet.nodes.length};
    toggle("Control", true); await tick();
    await drag(free, +fx, +fy, +fx + 120, +fy + 80, {ctrlKey: true});
    toggle("Control", false); await tick();
    await save();
    assert.equal(sheet.edges.length, before.edges + 1);
    assert.equal(sheet.nodes.length, before.nodes + 1);
    const joint = model(edge("one").target.node);
    assert.equal(joint?.type, "junction");
    assert.deepEqual(joint.position, {x: +fx, y: +fy});
    assert.equal(sheet.edges.at(-1).source, joint.id);
    await press("Visszavonás"); await save();
    assert.ok(edge("one").target.point && sheet.edges.length === before.edges && sheet.nodes.length === before.nodes);
  }
  await detachDrag(secondID, "target", 430, 290);

  await save();
  assert.equal(model(junction.id), undefined);
  assert.deepEqual(sheet.edges.at(-1).target.point, junction.position);
  const originBox = graphic("outside");
  originBox.props.onPointerdown(event(originBox, 180, 30, {ctrlKey: true}));
  canvas().props.onPointermove(event(canvas(), 434, 292));
  await tick();
  const marker = find(n => n.tag === "circle" && n.props.stroke === "#078469");
  assert.deepEqual([marker.props.cx, marker.props.cy], [430, 290]);
  canvas().props.onPointerup(event(canvas(), 434, 292));
  await save();
  const joint = sheet.nodes.find(n => n.type === "junction");
  const incident = sheet.edges.filter(e => e.source === joint.id || e.target.node === joint.id).map(e => e.id);
  assert.equal(incident.length, 2);
  const {edgeGeometry: geometry} = await import("../../Public/geometry.js");
  const [longer, shorter] = incident.map(edge).sort((a,b) => geometry(b,model).length-geometry(a,model).length);
  await properties(joint.id);
  listeners.keydown({key:"Delete"}); await tick(); await save();
  assert.ok(!model(joint.id) && !edge(shorter.id) && edge(longer.id));
  assert.ok(![edge(longer.id).source, edge(longer.id).target.node].includes(joint.id));
  await press("Visszavonás"); await save();
  assert.ok(model(joint.id) && incident.every(edge));
  await properties(joint.id);
  listeners.keydown({key: "Backspace", ctrlKey: true}); await tick(); await save();
  assert.ok(!model(joint.id) && incident.every(id => edge(id) && ![edge(id).source,edge(id).target.node].includes(joint.id)));
  const freeStart = event(canvas(), -600, -320, {ctrlKey: true, target: {closest: () => null}});
  canvas().props.onPointerdownCapture(freeStart);
  canvas().props.onPointermove(event(canvas(), -510, -315));
  canvas().props.onPointerup(event(canvas(), -510, -315));
  await save();
  assert.deepEqual(sheet.edges.at(-1).sourcePoint, {x: -600, y: -320});
  assert.deepEqual(sheet.edges.at(-1).target.point, {x: -510, y: -315});
  assert.equal(sheet.edges.at(-1).endArrow, true);
  const freeWire = find(n => n.tag === "g" && n.props["data-edge"] === sheet.edges.at(-1).id);
  // A nyílhegy háromszöge a munkalap koordinátáiban, a csúcsával kezdve (editor.js arrowPath: transzform nélkül).
  assert.ok(find(n => n.props.class === "wire-arrow" && String(n.props.d).startsWith("M-510.00 -315.00L"), freeWire));
  const freeShaft = find(n => n.props.class === "wire-line", freeWire);
  // Kerek vonalvég (a nyíl alatt nem látszik); a szár 1 egységgel a nyílhegy alá fut (nincs rés köztük).
  assert.equal(freeShaft.props["stroke-linecap"], "round");
  const shaftEnd = freeShaft.props.d.split(" ").slice(-2).map(Number);
  assert.ok(Math.abs(Math.hypot(shaftEnd[0]+510,shaftEnd[1]+315)-(6.75*freeShaft.props["stroke-width"]-1)) < 1e-8);
  const freeHandle = endpoint(sheet.edges.at(-1).id, "source");
  assert.ok(freeHandle);

  const freeLength = Math.hypot(90, 5);
  freeWire.querySelector = () => ({
    getTotalLength: () => freeLength,
    getPointAtLength: distance => ({x: -600 + 90 * distance / freeLength, y: -320 + 5 * distance / freeLength}),
  });
  let selectionPrevented = false;
  freeWire.props.onPointerdown(event(freeWire, -555, -317.5, {
    preventDefault() { selectionPrevented = true; },
  }));
  assert.ok(selectionPrevented, "pressing the middle of a wire suppresses native text selection");
  titleActions.length = 0;
  await drag(freeWire, -555, -317.5, -550, -300, {ctrlKey: true});
  // Új csomópont: nincs mező és kurzor, a felirata az első leütött betűvel nyílik (2026-12-16).
  assert.equal(labelInput(), undefined, "új csomópontnál nincs szövegmező");
  await tick(); await tick();
  listeners.keydown({key: "s"}); await tick();
  assert.ok(labelInput(), "az első betű megnyitja a csomópont feliratát");
  labelInput().props.onBlur({target: {innerText: ""}}); await tick(); await save();
  await press("Visszavonás"); await save();

  const freeWireID = freeWire.props["data-edge"];
  const wireBeforeSplit = structuredClone(edge(freeWireID));
  await drag(freeWire, -555, -317.5, -420, 0, {ctrlKey: true}); await save();
  assert.equal(sheet.nodes.some(node => node.type === "junction"), false);
  assert.deepEqual(edge(freeWireID).target, {node: "auto"});
  assert.ok(sheet.edges.some(e => e.source === "auto" && e.target.point?.x === -510 && e.target.point?.y === -315));
  await press("Visszavonás"); await save();
  assert.deepEqual(edge(freeWireID), wireBeforeSplit);
  // Szabad (egyik végén sem kötött) vonal a középső harmadánál fogva, Ctrl nélkül: a két vége együtt mozdul (2026-12-13).
  await drag(freeWire, -555, -317.5, -515, -287.5); await save();
  const moved = edge(freeWireID), shiftX = moved.sourcePoint.x - wireBeforeSplit.sourcePoint.x, shiftY = moved.sourcePoint.y - wireBeforeSplit.sourcePoint.y;
  assert.ok(shiftX !== 0 && shiftY !== 0, "a szabad vonal elmozdult");
  assert.deepEqual(moved.target.point, {x: wireBeforeSplit.target.point.x + shiftX, y: wireBeforeSplit.target.point.y + shiftY}, "a két vége együtt mozdul");
  await press("Visszavonás"); await save();
  assert.deepEqual(edge(freeWireID), wireBeforeSplit);
});

const resizeFrames = [];
await step("Átméretezés", async () => {
  // Más is van a lapon: a fogott doboz átméretezése közben a mérete megy a többieknek (6. fázis, `rect` keret).
  const meOnly = {mine: true, id: "me", name: "admin", color: "#365bd6", node: null, viewing: false, away: false};
  finishPoll(Response.json({version: "s1", revision: sheet.revision, holds: 40, participants: [meOnly,
    {mine: false, id: "p2", name: "bela", color: "#d63636", node: null, viewing: false, away: false}]}));
  await tick(); await tick();
  for (const [id, x, y, automatic] of [["outside",180,30,false], ["auto",-420,0,true]]) {
    canvas().props.onPointermove(event(canvas(), x, y));
    toggle("Alt", true); await tick();
    assert.equal(find(n => n.props.cursor === "nwse-resize", graphic(id === "auto" ? "outside" : "auto")), undefined);
    const corner = find(n => n.props.cursor === "nwse-resize" && n.props.cx > 0, graphic(id));
    const cx = x + corner.props.cx, cy = y + corner.props.cy;
    const sent = [];
    socket.readyState = 1;
    socket.send = text => sent.push(longFrame(JSON.parse(text)));
    await drag(corner, cx, cy, cx+40, cy+30, {altKey: true});
    await save();
    delete socket.send; delete socket.readyState;
    resizeFrames.push(...sent.filter(item => item.rect));
    assert.ok(model(id).width > (automatic ? 64 : 100));
    assert.equal(model(id).fontSize, 16);
  }
  assert.deepEqual(resizeFrames.map(item => item.node), ["outside", "auto"], "mindkét átméretezés elküldte a méretet");
  const last = resizeFrames.at(-1), auto = model("auto");
  assert.deepEqual(last.rect, [auto.position.x, auto.position.y, auto.width, auto.height], "az utolsó keret a végleges méret");
  finishPoll(Response.json({version: "s2", revision: sheet.revision, holds: 41, participants: [meOnly]}));
  await tick(); await tick();
});
await step("Szín, animáció, háttér", async () => {
  await properties("outside");
  prop("aria-label","Háttér színválasztó").props.onClick(); await tick();
  prop("aria-label","Moha").props.onClick(); await tick();
  assert.ok(prop("fill","#29a383", graphic("outside")));
  assert.equal(find(n => n.props.type === "range", panel()), undefined);
  assert.ok(prop("aria-label", "Korall"), "the palette stays open after choosing a color");
  prop("aria-label", "Korall").props.onClick(); await tick();
  prop("aria-label", "Moha").props.onClick(); await tick();
  assert.ok(prop("fill","#29a383", graphic("outside")));
  // Az animáció a gyors eszközök „Animáció” lenyíló csoportjában.
  await openGroup(flyoutTriggers().find(n => String(n.props["aria-label"]).startsWith("Animáció")));
  const animationPicker = find(n => n.props.role === "group" && n.props["aria-label"] === "Animáció", panel());
  assert.equal(animationPicker.children.length, 5);
  assert.ok(animationPicker.children.every(option => text(option) === ""));
  assert.equal(button("Nincs animáció").props["aria-pressed"], true);
  // A szerkesztőben CSS-animáció (app.css „Tartalom-animációk”): a csoport jelzi a módot, SMIL-elem nincs benne.
  for (const [option, mode] of [["Pulzálás", "pulse"], ["Villogás", "blink"], ["Ringatózás", "rock"], ["Ugrálás", "hop"]]) {
    await press(option);
    const animated = prop("data-box-animation", mode, graphic("outside"));
    assert.equal(animated.props.class, "node-motion");
    assert.deepEqual(animated.children.filter(n => n.tag.startsWith("animate")), []);
  }
  await save();
  assert.equal(model("outside").animation, "hop");
  await press("Nincs animáció");
  assert.equal(prop("data-box-animation", "hop", graphic("outside")), undefined);
  assert.equal((await findTool("Keret nélkül")).props["aria-pressed"], false);
  // Egyetlen háttérkapcsoló: Keret nélkül (a régi Üres és Áttetsző mód megszűnt).
  assert.equal(button("Üres"), undefined);
  assert.equal(button("Áttetsző"), undefined);
  await press("Keret nélkül"); await save();
  assert.equal(model("outside").backgroundMode, "free");
  // Keret nélkül a színválasztó a szöveg színe: a háttér nem jön vissza, a kitöltés színe megmarad.
  assert.equal(prop("aria-label", "Háttér színválasztó"), undefined);
  const hiddenFill = model("outside").fill;
  prop("aria-label", "Szöveg színválasztó").props.onClick(); await tick();
  assert.ok(prop("aria-label", "Automatikus szín"));
  assert.equal(prop("aria-label", "A vászon színe"), undefined);
  prop("aria-label", "Korall").props.onClick(); await save();
  assert.deepEqual([model("outside").backgroundMode, model("outside").textColor, model("outside").fill], ["free", 7, hiddenFill]);
  prop("aria-label", "Automatikus szín").props.onClick(); await save();
  assert.equal(model("outside").textColor, 1);
  prop("aria-label", "Korall").props.onClick(); await save();
  // Keret nélküli doboz: kijelölve (itt az) a kijelölés kerete látszik rajta (4 vastag, a vászontól elütő színnel),
  // külön jelölő elem nélkül; a kitöltése nincs.
  assert.match(prop("pointer-events", "fill", graphic("outside")).props.stroke, /^#[0-9a-f]{6}$/);
  assert.equal(prop("pointer-events", "fill", graphic("outside")).props["stroke-width"], 4);
  assert.equal(prop("pointer-events", "fill", graphic("outside")).props.fill, "none");
  assert.equal(find(n => /selection-own|selection-own-tint/.test(n.props?.class ?? ""), graphic("outside")), undefined);
  assert.equal(find(n => n.tag === "clipPath", graphic("outside")), undefined);
  await press("Keret nélkül"); await save();
  assert.equal(model("outside").backgroundMode, undefined);
  // Háttérrel a betűszín újra automatikus, a háttér a korábbi színű.
  assert.deepEqual([model("outside").textColor, model("outside").fill], [1, hiddenFill]);
  assert.equal((await findTool("Keret nélkül")).props["aria-pressed"], false);
  // A vászonszín (a munkalap háttérszíne, rács nélkül) az első gomb, minden dobozon választható; utána 24 szín: öt
  // oszlopban öt teljes sor (DESIGN.md).
  const backgroundPicker = () => prop("aria-label", "Háttér színválasztó");
  const ownFill = model("outside").fill;
  if (!backgroundPicker().props["aria-expanded"]) backgroundPicker().props.onClick();
  await tick();
  const swatches = () => find(n => n.props?.class?.includes?.("color-tools"), backgroundPicker().parent);
  const choices = swatches().children.filter(n => n.tag === "button");
  assert.equal(prop("aria-label", "A vászon színe", swatches()), choices[0]);
  assert.equal(choices.length, 25);
  assert.equal(prop("aria-label", "Alapértelmezett szín"), undefined);
  choices[0].props.onClick(); await save();
  assert.equal(model("outside").fill, 0);
  assert.equal(model("outside").backgroundMode, undefined);
  const canvasSurface = prop("class", "node-surface", graphic("outside"));
  assert.notEqual(canvasSurface.props.fill, "none");
  // A hamis DOM a frissítéskor eltávolított tulajdonságot null-ként tartja: nincs átlátszóság és szűrő.
  assert.ok(canvasSurface.props["fill-opacity"] == null);
  assert.ok(canvasSurface.props.filter == null);
  // Közvetlen szín a #hex mezőből (a rövid alak is); témaváltáskor is ez marad.
  const hexField = () => prop("class", "color-hex", swatches());
  hexField().props.onChange({target: {value: "#1A2"}}); await save();
  assert.equal(model("outside").fill, "#11aa22");
  assert.equal(prop("class", "node-surface", graphic("outside")).props.fill, "#11aa22");
  assert.equal(hexField().props.value, "#11aa22");
  hexField().props.onChange({target: {value: "zöld"}}); await save();
  assert.equal(model("outside").fill, "#11aa22");
  if (typeof ownFill === "number") {
    const name = JSON.parse(readFileSync("Public/themes/ThinkDefault.json", "utf8")).palettes[0].colors.find(c => c.id === ownFill).name;
    find(n => n.tag === "button" && n.props["aria-label"] === name, swatches()).props.onClick();
  } else hexField().props.onChange({target: {value: ownFill}});
  await save();
  assert.equal(model("outside").fill, ownFill);
  // Egyetlen háttérkapcsoló: Keret nélkül (a régi Üres és Áttetsző mód megszűnt).
  assert.equal(button("Üres"), undefined);
  assert.equal(button("Áttetsző"), undefined);
  await press("Keret nélkül"); await save();
  assert.equal(model("outside").backgroundMode, "free");
  assert.equal(prop("class", "node-surface", graphic("outside")), undefined);
  await press("Keret nélkül");
  assert.ok(prop("fill", "#29a383", graphic("outside")));
  assert.equal(find(n => n.tag === "clipPath", graphic("outside")), undefined);
});
// A panel Text-szakasza helyett a gyors eszközök: a betűméret mezőgomb (kattintásra lebegő mező), a betűtípus és az
// igazítás lenyíló csoport, a többi kapcsoló közvetlenül.
const openField = async label => {
  const trigger = await findTool(label);
  if (trigger.props["aria-expanded"] !== true) { trigger.props.onClick(); await tick(); }
};
const fieldInput = label => find(n => n.tag === "input", find(n => n.props.role === "dialog" && n.props["aria-label"] === label) ?? element("none"));
await step("Szövegbeállítások", async () => {
  if (!panel()) await properties("outside");
  await openField("Betűméret");
  const titleSize = () => fieldInput("Betűméret");
  assert.equal(titleSize().props.min, 10);
  assert.equal(titleSize().props.max, 10000);
  // A léptető 10-zel lép (a 10-es rácsra), beírni bármilyen egész méret lehet.
  assert.equal(titleSize().props.step, 10);
  const oversizedTitle = {value: "10001"};
  titleSize().props.onInput({target: oversizedTitle}); await tick(); await save();
  assert.equal(oversizedTitle.value, "10000");
  assert.equal(model("outside").fontSize, 10000);
  // A legkisebb (10) alatti szám gépelés közben nem íródik át („1” → még írható „12”), a mező elhagyásakor 10 lesz.
  const typingTitle = {value: "1"};
  titleSize().props.onInput({target: typingTitle}); await tick(); await save();
  assert.equal(typingTitle.value, "1");
  assert.equal(model("outside").fontSize, 10000);
  const undersizedTitle = {value: "4"};
  titleSize().props.onChange({target: undersizedTitle}); await tick(); await save();
  assert.equal(undersizedTitle.value, "10");
  assert.equal(model("outside").fontSize, 10);
  edit(titleSize(), "16"); await tick();
  const justifyButton = () => button("Sorkizárás");
  assert.equal(text(justifyButton()), "");
  assert.ok(prop("href", "/icons.svg#text-center", justifyButton()));
  assert.equal(justifyButton().props["aria-pressed"], false);
  justifyButton().props.onClick(); await tick(); await save();
  assert.equal(model("outside").justified, true);
  assert.equal(justifyButton().props["aria-pressed"], true);
  assert.ok(prop("href", "/icons.svg#justify", justifyButton()));
  justifyButton().props.onClick(); await tick();
  // Az összecsukás gombja megszűnt: ha a szöveg nem fér el, a doboz magától rövidít („…”).
  assert.equal(button("Összecsukás (csak az első sor)"), undefined);
  edit(titleSize(), "18.7");
  await press("Jobb oldal");
  await press("Második betűtípus");
  await save();
  const bodyLabel = () => find(n => n.tag === "tspan" && text(n) === "outside", graphic("outside"));
  for (let attempt = 0; !bodyLabel() && attempt < 25; attempt++) {
    await new Promise(resolve => setTimeout(resolve, 40));
    await tick();
  }
  const details = bodyLabel();
  assert.ok(details, "the Markdown response renders the box text");
  assert.equal(details?.props["font-size"], 19);
  assert.equal(details?.props["font-style"], undefined);
  assert.equal(details?.props["text-anchor"], "end");
  assert.equal(model("outside").font, 2);
  assert.equal(details?.parent.props["font-family"], "Georgia, 'Times New Roman', serif");
  assert.equal((await findTool("Második betűtípus")).props["aria-pressed"], true);
  const autoSize = () => button("AutoSize");
  autoSize().props.onClick(); await tick(); await save();
  assert.equal(autoSize().props["aria-pressed"], true);
  assert.equal(model("outside").fitText, true);
  await openField("Betűméret");
  assert.equal(button("Betűméret").props.disabled, true, "AutoSize disables the font size");
  autoSize().props.onClick(); await tick(); await save();
  assert.equal(button("Betűméret").props.disabled, false);
  assert.equal(model("outside").fontSize, 19);
  await press("Alap betűtípus");
  await press("Közép");
  await save();
  toggle("Escape", true); await tick();
});
await step("Vászonpanel és megjelenés", async () => {
  canvasToggle().props.onClick(); await tick();
  assert.ok(!text(canvasPanel()).includes("Rácsköz"), "the appearance opens in its own popup");
  assert.ok(find(n => n.tag === "a" && n.props.href === "/test/?log&from=%2Ftest", canvasPanel()), "the project log is linked from the canvas panel");
  await openAppearance();
  assert.ok(text(appearancePanel()).includes("Rácsköz"), "the grid spacing is part of the canvas appearance");
  for (const label of ["Rácspontok színe", "Pontrács megjelenítése", "Tulajdonos", "Rejtett a főoldalon", "Nyilvános munkalap", "Szerkesztők"]) {
    assert.ok(!text(canvasPanel()).includes(label) && !text(appearancePanel()).includes(label));
  }
  listeners.keydown({key: "Escape"}); await tick();
  assert.equal(appearancePanel(), undefined, "Escape closes the appearance popup");
  canvasToggle().props.onClick(); await tick();
  // A háttérrács vászonelemre (canvas) rajzolódik (editor.js drawGrid), a hamis DOM-ban nem vizsgálható.
  const {automaticGridColor} = await import("../../Public/geometry.js");
  assert.equal(automaticGridColor("#ffffff"), "#808080");
  assert.equal(automaticGridColor("#000000"), "#808080");
  assert.equal(automaticGridColor("#112233"), "#889199");
  assert.equal(automaticGridColor("#ddeeff"), "#6f7780");
});
await step("Rács és nézet", async () => {
  // A rácsra igazítás, a rács és a LowPerformance mód a „Rács és megjelenítés” csoportban van (S, G, L billentyűvel is).
  // A tesztkörnyezet típusonként egy figyelőt tárol: a csoport megnyitásakor a lenyíló Esc-figyelője felülírná.
  const editorKeys = listeners.keydown;
  const viewGroup = () => prop("aria-label", "Rács és megjelenítés");
  const openView = async () => { if (viewGroup().props["aria-expanded"] !== true) { viewGroup().props.onClick(); await tick(); } };
  const labelled = prefix => find(n => n.tag === "button" && String(n.props["aria-label"] ?? "").startsWith(prefix));
  const snapSwitch = () => labelled("Rácsra igazítás");
  assert.equal(labelled("Rácsra igazítás"), undefined, "the view settings are inside the closed group");
  viewGroup().props.onContextmenu({preventDefault() {}, stopPropagation() {}}); await tick();
  assert.equal(viewGroup().props["aria-expanded"], true, "right click opens a group");
  await openView();
  assert.equal(snapSwitch().props["aria-pressed"], false);
  editorKeys({key: "s"}); await tick();
  assert.equal(snapSwitch().props["aria-pressed"], true, "S toggles snapping");
  editorKeys({key: "s"}); await tick();
  assert.equal(snapSwitch().props["aria-pressed"], false);
  editorKeys({key: "s", target: {closest: selector => selector.includes("input") ? {} : null}}); await tick();
  assert.equal(snapSwitch().props["aria-pressed"], false, "S does nothing while typing");
  const lowSwitch = () => labelled("LowPerformance mód");
  assert.equal(lowSwitch().props["aria-pressed"], false);
  editorKeys({key: "l"}); await tick();
  assert.equal(lowSwitch().props["aria-pressed"], true, "L toggles the low performance mode");
  editorKeys({key: "l"}); await tick();
  assert.equal(lowSwitch().props["aria-pressed"], false);
  snapSwitch().props.onClick(); await tick();
  const start = model("auto").position;
  await drag(graphic("auto"), start.x, start.y, 121, -83);
  await save();
  // Rácsra illesztésnél a doboz bal felső sarka kerül rácspontra (32-es rácsköz).
  const snappedBox = model("auto");
  assert.deepEqual([snappedBox.width, snappedBox.height], [160, 90]);
  assert.deepEqual(snappedBox.position, {x:112, y:-83});
  assert.deepEqual({x: snappedBox.position.x - snappedBox.width / 2, y: snappedBox.position.y - snappedBox.height / 2}, {x:32, y:-128});
  const freeCableStart = event(canvas(), -593, -352, {ctrlKey: true, target: {closest: () => null}});
  canvas().props.onPointerdownCapture(freeCableStart);
  canvas().props.onPointermove(event(canvas(), -492, -357));
  canvas().props.onPointerup(event(canvas(), -492, -357));
  await save();
  const snappedWire = sheet.edges.at(-1).id;
  assert.deepEqual(edge(snappedWire).sourcePoint, {x:-608, y:-352});
  assert.deepEqual(edge(snappedWire).target.point, {x:-480, y:-352});
  await drag(endpoint(snappedWire, "target"), -480, -352, -452, -380);
  await save();
  assert.deepEqual(edge(snappedWire).target.point, {x:-448, y:-384});
  await press("Visszavonás"); await save();
  await press("Visszavonás"); await save();
  assert.equal(edge(snappedWire), undefined);

  await openView();
  snapSwitch().props.onClick(); await tick();
  const transform = d3.zoomIdentity.translate(35, 75).scale(2);
  zoomEvents.zoom({transform}); await tick();
  const gridWrites = writes;
  await openView();
  assert.equal(labelled("Saját pontrács").props["aria-pressed"], true);
  editorKeys({key: "g"}); await tick();
  await new Promise(resolve => setTimeout(resolve, 100));
  assert.equal(writes, gridWrites);
  assert.equal(sheet.gridVisible, undefined);
  assert.equal(savedPreferences.showGrid, false);
  viewGroup().props.onClick(); await tick();
  listeners.keydown = editorKeys;
});
await step("Keresés", async () => {
  toggle("Enter", true); await tick();
  const search = prop("aria-label", "Keresés a munkalapon");
  assert.ok(search);
  const beforeSearch = selectedNode;
  const candidate = id => prop("class", "search-candidate", graphic(id));
  search.props.onInput({target: {value: "t"}}); await tick();
  // A mező a `.search-field` burkolóban van; a sorok a kereső panelén.
  const rows = () => search.parent.parent.children.filter(n => n.props?.class === "search-row");
  const first = text(rows()[0].children[0]), second = text(rows()[1].children[0]);
  assert.ok(candidate(first));
  rows()[0].children[1].props.onClick(); await tick();
  toggle("ArrowDown", true); await tick();
  assert.ok(candidate(first) && candidate(second));
  assert.ok(rows()[0].props["data-candidate"] && rows()[1].props["data-candidate"]);
  toggle("ArrowUp", true); await tick();
  assert.ok(candidate(first) && !candidate(second));
  rows()[0].children[1].props.onClick(); await tick();
  assert.ok(!candidate(first));
  assert.equal(rows()[0].props["data-candidate"], false);
  rows()[1].props.onMouseenter(); await tick();
  assert.ok(candidate(second));
  rows()[1].children[1].props.onClick(); await tick();
  rows()[0].props.onMouseenter(); await tick();
  assert.equal(selectedNode, beforeSearch);
  toggle("Enter", true); await tick();
  assert.ok(!candidate(first) && !candidate(second));
  assert.ok(ownSelected(first) && ownSelected(second));
  toggle("Enter", true); await tick();
  prop("aria-label", "Keresés a munkalapon").props.onInput({target: {value: "outs"}}); await tick();
  assert.ok(candidate("outside"));
  toggle("Escape", true); await tick();
  assert.ok(!candidate("outside"));
  toggle("Escape", true); await tick();
  toggle("Enter", true); await tick();
  prop("aria-label", "Keresés a munkalapon").props.onInput({target: {value: "child"}}); await tick();
  listeners.keydown({key: "ArrowDown", shiftKey: true}); await tick();
  assert.ok(candidate("child") && candidate("outer"));
  listeners.keydown({key: "ArrowUp", shiftKey: true}); await tick();
  assert.ok(candidate("child") && candidate("outer"));
  listeners.keydown({key: "Enter", shiftKey: true}); await tick();
  assert.ok(prop("aria-label", "Keresés a munkalapon"));
  assert.ok(ownSelected("child"));
  assert.ok(!ownSelected("outer"));
  toggle("ArrowDown", true); await tick();
  listeners.keydown({key: "Enter", shiftKey: true}); await tick();
  assert.ok(prop("aria-label", "Keresés a munkalapon"));
  toggle("Escape", true); await tick();
  assert.ok(!candidate("child") && !candidate("outer"));
  assert.ok(ownSelected("child") && ownSelected("outer"));
  const mean = axis => (model("child").position[axis] + model("outer").position[axis]) / 2;
  assert.equal(requestedZoom.k, 2);
  assert.equal(requestedZoom.x, 600 - (600 + mean("x")) * 2);
  assert.equal(requestedZoom.y, 400 - (400 + mean("y")) * 2);
  toggle("Enter", true); await tick();
  prop("aria-label", "Keresés a munkalapon").props.onInput({target: {value: "child"}}); await tick();
  assert.ok(candidate("child") && button("outer") && !candidate("outer"));
  assert.ok(prop("href", "/icons.svg#file", button("child")));
  assert.ok(prop("href", "/icons.svg#comment", button("outer")));
  toggle("Enter", true); await tick();
  assert.ok(!prop("aria-label", "Keresés a munkalapon"));
  assert.equal(selectedNode, "child");
  toggle("Enter", true); await tick();
  const historyInput = prop("aria-label", "Keresés a munkalapon");
  const historyList = () => prop("aria-label", "Keresési előzmények");
  const activeHistory = () => prop("data-active", true, historyList());
  const beforeHistoryZoom = requestedZoom;
  toggle("ArrowDown", true); await tick();
  assert.equal(text(activeHistory()), "child");
  assert.equal(historyInput.props.value, "");
  assert.ok(prop("href", "/icons.svg#search", activeHistory()));
  assert.equal(historyList().children.every(row => row.children.length === 1), true);
  assert.ok(!candidate("child"));
  toggle("ArrowUp", true); await tick();
  assert.equal(text(activeHistory()), "t");
  toggle("ArrowDown", true); await tick();
  assert.equal(text(activeHistory()), "child");
  toggle("ArrowDown", true); await tick();
  assert.equal(text(activeHistory()), "t");
  toggle("ArrowUp", true); await tick();
  assert.equal(text(activeHistory()), "child");
  toggle("Enter", true); await tick();
  assert.equal(historyInput.props.value, "child");
  assert.ok(!historyList() && candidate("child"));
  assert.equal(requestedZoom, beforeHistoryZoom);
  toggle("ArrowDown", true); await tick();
  assert.ok(candidate("outer"));
  toggle("Escape", true); await tick();
  for (let index = 0; index < 11; index++) {
    toggle("Enter", true); await tick();
    prop("aria-label", "Keresés a munkalapon").props.onInput({target: {value: "history " + index}});
    toggle("Enter", true); await tick();
  }
  assert.deepEqual(JSON.parse(storage.get("thinknodes/search-history/admin")),
    Array.from({length: 10}, (_, index) => "history " + (10 - index)));
});
await step("Törlés kapcsolatokkal", async () => {
  await properties("outside");
  await drag(graphic("inner"), 50, 40, 50, 40);
  assert.ok(ownSelected("inner") && !panel(), "a click selects the box and closes the quick tools");
  await drag(graphic("child"), 50, 40, 50, 40, {ctrlKey: true});
  await properties("inner");
  listeners.keydown({key: "Delete", ctrlKey: true}); await tick(); await save();
  assert.ok(!model("inner") && !model("child"));
  assert.ok(!sheet.edges.some(e => [e.source,e.target.node].includes("child")));
  await properties("outside");
  globalThis.confirm = () => { throw Error("Connected nodes must delete without a prompt"); };
  listeners.keydown({key: "Backspace"}); await tick(); await save();
  assert.ok(!model("outside") && !edge("one"));
  await press("Visszavonás"); await save();
  assert.ok(model("outside"));
  assert.equal(edge("one").source, "outside");
  await press("Újra"); await save();
  assert.ok(!model("outside") && !edge("one"));
  await press("Visszavonás"); await save();
  toggle("Escape", true); await tick();
});
await step("Fájlfeltöltés", async () => {
  canvasToggle().props.onClick(); await tick();
  const picker = find(n => n.tag === "input" && n.props.type === "file", canvasPanel());
  assert.ok(picker.props.multiple && !picker.props.accept);
  const documentFile = new File(["# Leírás"], "Tervezési vázlat.md");
  const archive = new File([new Uint8Array([0x50,0x4b,0x05,0x06])], "anyag.zip");
  titleActions.length = 0;
  await picker.props.onChange({target: {files: [documentFile, archive], value: archive.name}});
  await save();
  // Tartalmas (fájl-) doboz létrehozásakor a megjegyzés rögtön írható, a helyén (a doboz alatt), fölé tett mező nélkül.
  await tick();
  assert.deepEqual(titleActions, []);
  assert.ok(commentEditor(sheet.nodes.at(-1).id), "az új fájldoboz megjegyzése a helyén írható");
  assert.equal(inBoxOf("inline-edit", sheet.nodes.at(-1).id), undefined);
  typeComment(sheet.nodes.at(-1).id, ""); await tick();
  assert.deepEqual(attachmentUploads, [
    {url: "/api/attachment/test?name=" + encodeURIComponent(documentFile.name), file: documentFile},
    {url: "/api/attachment/test?name=anyag.zip", file: archive},
  ]);
  assert.ok(sheet.nodes.some(n => n.type === "text" && n.file.filename === documentFile.name && n.text === ""));
  archiveNode = sheet.nodes.find(n => n.file?.asset === archive.name);
  assert.equal(archiveNode.type, "document");
  assert.equal(archiveNode.file.showFilename, true);
  // A fájlnév képnél és hangnál rejtett, más fájlnál alapból látszik; a helyi menü ShowName gombja kapcsolja.
  const shownName = () => find(n => n.text === "anyag.zip", box(archiveNode.id));
  assert.ok(shownName(), "a fájlnév alapból látszik");
  await properties(archiveNode.id);
  await press("ShowName: ON (fájlnév a doboz fölött)"); await save();
  assert.equal(model(archiveNode.id).showName, false);
  assert.equal(shownName(), undefined, "kikapcsolva nem látszik a fájlnév");
  await press("ShowName: OFF (fájlnév a doboz fölött)"); await save();
  assert.equal(model(archiveNode.id).showName, undefined, "az alapérték nem tárolódik");
  assert.ok(button("Fájlnév szerkesztése") && button("Megjegyzés szerkesztése") && await findTool("Keret nélkül"));
  // A megjegyzéshez sincs elrejtés / igazítás / NAGYBETŰS gomb.
  assert.ok(!button("Fájlnév elrejtése") && !button("Text elrejtése") && !button("Balra") && !button("NAGYBETŰS"));
  assert.equal((await findTool("Keret nélkül")).props["aria-pressed"], false);
  await press("Keret nélkül"); await save();
  assert.equal(prop("class", "node-surface", box(archiveNode.id)), undefined);
  assert.ok(prop("aria-label", "Letöltés · anyag.zip", box(archiveNode.id)));
  await press("Keret nélkül");
  // Fájlnév: a doboz fölötti feliratban, helyben (a kiterjesztés nélkül); a mező elhagyása nevez át.
  await press("Fájlnév szerkesztése");
  const archiveName = prop("aria-label", "Fájlnév", box(archiveNode.id));
  assert.equal(archiveName.textContent, "anyag", "the name is edited without its extension");
  archiveName.props.onBlur({target: {textContent: "új csomag"}});
  await tick();
  await save();
  assert.equal(model(archiveNode.id).file.filename, "új csomag.zip");
  globalThis.Image = class {
    naturalWidth = 160;
    naturalHeight = 80;
    async decode() {}
  };
  const image = new File(["image"], "pelda.png", {type: "image/png"});
  titleActions.length = 0;
  await picker.props.onChange({target: {files: [image], value: image.name}});
  await tick();
  // A kép megjegyzése rögtön írható a helyén; a gyors eszközök „Megjegyzés szerkesztése” gombja is ugyanezt nyitja.
  await tick();
  assert.ok(commentEditor(sheet.nodes.at(-1).id), "a kép megjegyzése a helyén írható");
  typeComment(sheet.nodes.at(-1).id, "Kép"); await save();
  assert.equal(sheet.nodes.at(-1).text, "Kép");
  await properties(sheet.nodes.at(-1).id);
  await press("ShowName: OFF (fájlnév a doboz fölött)"); await save();
  assert.equal(sheet.nodes.at(-1).showName, true, "képen a fájlnév alapból rejtett");
  await press("ShowName: ON (fájlnév a doboz fölött)"); await save();
  assert.equal(sheet.nodes.at(-1).showName, undefined);
  await press("Megjegyzés szerkesztése"); await tick();
  assert.deepEqual(titleActions, []);
  typeComment(sheet.nodes.at(-1).id, "Képcím");
  await save();
  assert.equal(sheet.nodes.at(-1).text, "Képcím");
  assert.equal(sheet.nodes.at(-1).file.filename, "pelda");
  // A megjegyzés gépelés közben élő keretként megy a többieknek (mentés nélkül), a mező elhagyásakor egy mentés;
  // Escape-nél az eredeti szöveg áll vissza, mentés nélkül (2026-12-13).
  {
    const id = sheet.nodes.at(-1).id, sent = [];
    socket.send = data => sent.push(longFrame(JSON.parse(data)));
    socket.readyState = 1;
    const pause = async ms => { await new Promise(resolve => setTimeout(resolve, ms)); await tick(); };
    // Van másik résztvevő is (közönség nélkül a keret nem megy ki).
    const me = {mine: true, id: "me", name: "admin", color: "#365bd6", node: id, viewing: false, away: false};
    const bela = {mine: false, id: "p2", name: "bela", color: "#d63636", node: null, viewing: false, away: false};
    await properties(id);
    finishPoll(Response.json({version: "c1", revision: sheet.revision, holds: 70, participants: [me, bela]})); await tick(); await tick();
    await press("Megjegyzés szerkesztése"); await tick();
    const writes = patchBodies.length;
    commentEditor(id).props.onInput({target: {innerText: "Képcím élőben"}});
    await pause(650);
    assert.equal(patchBodies.length, writes, "a megjegyzés gépelése közben nincs mentés");
    assert.deepEqual(sent.filter(item => item.typing).at(-1), {typing: true, node: id, key: "text", at: 6, cut: 0, add: " élőben", size: 6, sum: printHash("Képcím")},
      "a megjegyzés élő kerete a mentett szövegtől való eltérést viszi");
    typeComment(id, "Képcím élőben"); await save();
    assert.equal(patchBodies.length, writes + 1, "a megjegyzés végén egy mentés");
    assert.equal(sheet.nodes.at(-1).text, "Képcím élőben");
    await properties(id);
    await press("Megjegyzés szerkesztése"); await tick();
    commentEditor(id).props.onInput({target: {innerText: "Esc után is marad"}});
    await pause(650);
    const editor = commentEditor(id);
    editor.props.onKeydown({key: "Escape", stopPropagation() {}, preventDefault() {}, target: {blur() { editor.props.onBlur({target: {innerText: "Esc után is marad"}}); }}});
    await save();
    assert.equal(sheet.nodes.at(-1).text, "Esc után is marad", "Esc: az írás befejeződik, a szöveg megmarad");
    delete socket.send;
    delete socket.readyState;
    await properties(id);
    await press("Megjegyzés szerkesztése"); await tick();
    typeComment(id, "Képcím"); await save();
    assert.equal(sheet.nodes.at(-1).text, "Képcím");
    finishPoll(Response.json({version: "c2", revision: sheet.revision, holds: 71, participants: [me]})); await tick(); await tick();
  }
  const animation = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 10"><rect width="10" height="10"><animate attributeName="x" from="0" to="10" dur="1s" repeatCount="indefinite"/></rect></svg>';
  const animatedImage = new File([animation], "mozgas.SVG");
  assert.ok(!picker.props.accept);
  await picker.props.onChange({target: {files: [animatedImage], value: animatedImage.name}});
  await save();
  const animatedNode = sheet.nodes.at(-1);
  assert.equal(animatedNode.type, "image");
  assert.equal(svgUpload.headers["Content-Type"], "image/svg+xml");
  assert.equal(await svgUpload.body.text(), animation, "the original animation is uploaded intact");
  assert.ok(prop("src", "/api/attachment/test?inline=1&name=mozgas.svg", box(animatedNode.id)));
  // Képnél a megjelenés-módosítók közül csak a Kiemelés maradt; a kép háttér (felület) nélkül jelenik meg.
  const imageSurface = () => prop("class", "node-surface", graphic(animatedNode.id));
  await properties(animatedNode.id);
  assert.ok(button("Kiemelés"));
  assert.equal(await findTool("Keret vastagsága"), undefined, "a keret vastagsága nem a helyi menüben van");
  await press("Keret: ki"); await save();
  await openPropertySheet(animatedNode.id);
  assert.equal(propertyField("Keret vastagsága (0,5–32)").props.value, "3.2", "a kép keretének alapvastagsága");
  await setProperty("Keret vastagsága (0,5–32)", "5,5");
  assert.equal(model(animatedNode.id).frameWidth, 5.5, "tizedesvesszővel is");
  await setProperty("Keret vastagsága (0,5–32)", "99");
  assert.equal(model(animatedNode.id).frameWidth, 5.5, "a tartományon kívüli érték nem mentődik");
  assert.ok(prop("class", "link-add", propertySheet()), "link a Tulajdonságok panelen adható");
  const sheetButtons = [];
  find(n => { if (n.tag === "button") sheetButtons.push(text(n)); return false; }, propertySheet());
  assert.equal(sheetButtons.at(-1), "File letöltése", "a letöltés a panel legalsó sora");
  assert.ok(sheetButtons.includes("Log létrehozása") && !sheetButtons.some(label => /Log-hivatkozás/.test(label)), "Log létrehozása a hivatkozás másolása helyett");
  await properties(animatedNode.id);
  await press("Keret: be"); await save();
  for (const mode of ["Keret nélkül", "Üres", "Áttetsző"]) assert.equal(await findTool(mode), undefined, "an image has no background mode: " + mode);
  assert.equal(prop("aria-label", "Kép háttérszíne színválasztó", panel()), undefined);
  assert.equal(imageSurface(), undefined);
  delete globalThis.Image;
  toggle("Escape", true); await tick();
  assert.ok(!text(canvasPanel()).includes("fájl feltöltve"));
  canvasToggle().props.onClick(); await tick();
});

await step("Vászonpanel bezárása vászonra kattintva", async () => {
  canvas().props.onPointerup(emptyCanvasEvent(600, 500)); await tick();
  if (!canvasPanel()) { canvasToggle().props.onClick(); await tick(); }
  await openAppearance();
  assert.ok(canvasPanel() && appearancePanel());
  // A panelen lenyomott, a vászon fölött felengedett egér nem zár be.
  canvas().props.onPointerup(emptyCanvasEvent(600, 500)); await tick();
  assert.ok(canvasPanel() && appearancePanel(), "csak a vászonra kattintás zár be");
  canvas().props.onPointerdownCapture(emptyCanvasEvent(600, 500));
  canvas().props.onPointerup(emptyCanvasEvent(600, 500)); await tick();
  assert.ok(!canvasPanel() && !appearancePanel(), "a vászonra kattintva mindkettő bezárul");
});

await step("Beillesztés és link", async () => {
  zoomEvents.zoom({transform: d3.zoomIdentity}); await tick();
  const paste = text => listeners.paste({preventDefault() {}, clipboardData: {files: [], getData: () => text}});
  canvas().props.onPointermove(event(canvas(), 200, 72));
  paste("A kurzorhoz");
  await tick(); await save();
  assert.deepEqual(sheet.nodes.at(-1).position, {x: 200, y: 72});
  toggle("Escape", true); await tick();
  canvas().props.onPointerleave();
  paste("A középre");
  await tick(); await save();
  assert.deepEqual(sheet.nodes.at(-1).position, {x: 0, y: 0});
  const pasted = sheet.nodes.at(-1).id;
  await properties(pasted);
  listeners.keydown({key: "Delete"}); await tick(); await save();
  assert.ok(!model(pasted), "an unconnected box is deleted without confirmation");
  toggle("Escape", true); await tick();
  paste("https://example.org/oldal");
  await tick(); await save();
  const linkedBox = sheet.nodes.at(-1);
  assert.equal(linkedBox.type, "preview", "a linked box becomes a preview box");
  assert.equal(linkedBox.shape, "rectangle");
  assert.deepEqual(linkedBox.link, {kind: "url", target: "https://example.org/oldal"});
  assert.ok(prop("data-link-kind", "url", graphic(linkedBox.id)), "the link marker sits on the box");
  {
    // Átméretezés közben a képet tartalmazó dobozon középen a méret, a kép 50%-kal sötétebb; elengedés után eltűnik.
    const {x, y} = linkedBox.position;
    canvas().props.onPointermove(event(canvas(), x, y));
    toggle("Alt", true); await tick();
    const corner = find(n => n.props.cursor === "nwse-resize" && n.props.cx > 0, box(linkedBox.id));
    const cx = x + corner.props.cx, cy = y + corner.props.cy;
    corner.props.onPointerdown(event(corner, cx, cy, {altKey: true}));
    canvas().props.onPointermove(event(canvas(), cx + 40, cy + 30));
    await tick();
    const badge = find(n => n.props.class === "resize-size", box(linkedBox.id));
    assert.ok(badge, "resizing shows the size badge");
    assert.match(text(badge), /^\d+ × \d+$/);
    assert.ok(find(n => n.props["fill-opacity"] === .5, badge), "the image is darkened by 50%");
    canvas().props.onPointerup(event(canvas(), cx + 40, cy + 30));
    toggle("Alt", false); await tick();
    assert.equal(find(n => n.props.class === "resize-size", box(linkedBox.id)), undefined);
  }
  await properties(linkedBox.id);
  for (const label of ["Link törlése", "Link hozzáadása", "Link másolása", "Címkék"]) assert.equal(await findTool(label), undefined, "nem a helyi menüben: " + label);
  await openPropertySheet(linkedBox.id);
  assert.ok(button("Link törlése"), "a linked box offers removing its link");
  assert.equal(prop("class", "link-add", propertySheet()), undefined, "an existing link hides the add button");
  const confirmBeforeLink = globalThis.confirm;
  let linkQuestion;
  globalThis.confirm = question => { linkQuestion = question; return true; };
  await press("Link törlése"); await tick(); await save();
  globalThis.confirm = confirmBeforeLink;
  assert.ok(linkQuestion.includes("example.org"), "removing a link asks first");
  assert.equal(model(linkedBox.id).link, undefined);
  assert.ok(prop("class", "link-add", propertySheet()));
  // Betűszín: alapból a dobozhoz illő automatikus szín; a beírt #hexa pontosan megmarad, üresen újra automatikus.
  const inkField = "Betűszín (#rrggbb)", automatic = propertyField(inkField).props.value;
  assert.match(automatic, /^#[0-9a-f]{6}$/i, "a jelenlegi szín hexa kódja látszik");
  await setProperty(inkField, automatic.toUpperCase());
  assert.equal(model(linkedBox.id).textColor, 1, "a változatlan szín nem rögzíti az automatikusat");
  await setProperty(inkField, "ABC");
  assert.equal(model(linkedBox.id).textColor, "#aabbcc", "rövid alak, # nélkül is");
  assert.equal(propertyField(inkField).props.value, "#aabbcc", "a kézi szín kontraszttól függetlenül marad");
  await setProperty(inkField, "piros");
  assert.equal(model(linkedBox.id).textColor, "#aabbcc", "érvénytelen bevitel nem mentődik");
  await setProperty(inkField, "");
  assert.equal(model(linkedBox.id).textColor, 1, "üresen: automatikus");
  // Címke a panelen; az Esc a panelt zárja, a doboz kijelölve marad.
  const tagInput = propertyField("Új címke");
  tagInput.props.onInput({target: {value: "#Fontos "}}); await tick(); await save();
  assert.deepEqual(model(linkedBox.id).tags, ["fontos"]);
  toggle("Escape", true); await tick();
  assert.equal(propertySheet(), undefined, "Esc: a panel bezárul");
  await properties(linkedBox.id);
  listeners.keydown({key: "Delete"}); await tick(); await save();
  assert.ok(!model(linkedBox.id));
});
await step("Dupla kattintás és helyi menü", async () => {
  const doubleClick = (x, y, hit) => canvas().props.onDblclick(event(canvas(), x, y, {target: {closest: () => hit}}));
  titleActions.length = 0;
  const beforeDoubleClick = sheet.nodes.length;
  doubleClick(340, 0, graphic("outside"));
  doubleClick(400, 230, oneWire());
  doubleClick(240, -180, null);
  await tick(); await save();
  assert.equal(sheet.nodes.length, beforeDoubleClick + 1);
  assert.deepEqual(sheet.nodes.at(-1).position, {x: 240, y: -180});
  // Az új doboz szövege rögtön írható, a dobozon (nincs fölé tett, kitöltött hátterű mező).
  await tick();
  assert.deepEqual(titleActions, []);
  assert.ok(boxEditor(sheet.nodes.at(-1).id), "az új doboz szövege a dobozon írható");
  // Új sorok: a doboz lefelé nő, a teteje a helyén marad; a hely és a méret mindig érvényes szám (a vonalak is ebből élnek).
  const grown = sheet.nodes.at(-1).id, top = node => node.position.y - node.height / 2;
  // A kurzor mérése a próbakörnyezetben nem ad téglalapot (a szöveg helye nem számít ide).
  document.createRange ??= () => ({setStart() {}, setEnd() {}, collapse() {}, selectNodeContents() {}, getClientRects: () => [], getBoundingClientRect: () => null});
  const started = {...model(grown)}, writer = prop("aria-label", "Doboz szövege", box(grown));
  assert.ok(Number.isFinite(top(started)), "az üres új doboz helye érvényes");
  for (let i = 0; i < 6; i++) writer.props.onPaste({stopPropagation() {}, preventDefault() {}, clipboardData: {getData: () => "sor\n"}});
  await tick(); toggle("Escape", true); await tick(); await save();
  assert.ok(model(grown).height > started.height + 60, "új soroknál a doboz nő: " + started.height + " -> " + model(grown).height);
  assert.ok(Math.abs(top(model(grown)) - top(started)) < .01, "a doboz teteje a helyén marad");
  toggle("Escape", true); await tick();

  globalThis.innerWidth = 1200;
  globalThis.innerHeight = 800;
  const contextClick = event(canvas(), 310, -130, {button: 2, target: {closest: () => null}});
  canvas().props.onPointerdownCapture(contextClick);
  canvas().props.onContextmenu(contextClick);
  listeners.pointerup({...contextClick, type: "pointerup"});
  await tick();
  await press("Objektum létrehozása"); await save();
  assert.deepEqual(sheet.nodes.at(-1).position, {x: 310, y: -130});
  await tick();
  assert.deepEqual(titleActions, []);
  assert.ok(boxEditor(sheet.nodes.at(-1).id), "a helyi menüből létrehozott doboz szövege a dobozon írható");
  toggle("Escape", true); await tick();
  window.prompt = () => "jegyzet";
  canvas().props.onPointerdownCapture(contextClick);
  canvas().props.onContextmenu(contextClick);
  listeners.pointerup({...contextClick, type: "pointerup"});
  await tick();
  titleActions.length = 0;
  const beforeCreatingWorksheet = sheet.nodes.length;
  let openedWorksheet;
  location.assign = target => { openedWorksheet = target; };
  // A vászon menüje: a Ping a kattintás túloldalán, külön; új munkalap és mappa a vászon panelén, fájl külön gombbal.
  const opposite = prop("class", "quick-tools-opposite");
  assert.ok(opposite && find(n => n.tag === "button" && n.props["aria-label"] === "Ping", opposite), "a Ping külön áll");
  assert.ok(button("Új fájl létrehozása"));
  for (const label of ["Új munkalap", "Új mappa", "A mappa fájljai a vászonra"]) assert.equal(button(label), undefined, "nincs a vászonmenüben: " + label);
  toggle("Escape", true); await tick();
  canvasToggle().props.onClick(); await tick();
  assert.ok(find(n => n.tag === "button" && text(n) === "Új mappa", canvasPanel()));
  for (const [label, key] of [["Log", "log"], ["Chat", "chat"]])
    assert.ok(find(n => n.tag === "a" && text(n).startsWith(label), canvasPanel()).props.href.startsWith("/test/?" + key + "&from="), label + ": a projekt teljes oldala");
  await press("Új munkalap");
  assert.equal(openedWorksheet, "/test/?page=jegyzet");
  assert.equal(sheet.nodes.length, beforeCreatingWorksheet);
  assert.deepEqual(titleActions, []);
  if (canvasPanel()) { canvasToggle().props.onClick(); await tick(); }
  delete location.assign;
  delete window.prompt;
  delete root.querySelector;
});

await step("Munkalaplinkek", async () => {
  const {worksheetLink} = await import("../../Public/links.js");
  assert.equal(worksheetLink("https://example.com/" + "é".repeat(1024), "main"), null);
  // Laplinknél a `/open` cím: a szerver dönti el, mappa vagy lap a cél (docs/url-plan.md).
  assert.deepEqual(worksheetLink("../közös", "main/lab"), {kind: "worksheet", href: "/open?path=main/k%C3%B6z%C3%B6s", path: "main/k%C3%B6z%C3%B6s"});
  assert.equal(worksheetLink("/..", "main/lab").href, "/open?path=main");
  assert.equal(worksheetLink("sub/one", "main").href, "/open?path=main/sub/one");
  assert.equal(worksheetLink("https://example.org", "main").kind, "website");
  assert.equal(worksheetLink("javascript:alert(1)", "main"), null);
});

await step("Szövegelrendezés", async () => {
  const {labelLayout} = await import("../../Public/geometry.js");
  const sample = node("label", 0, 0, 240, 200);
  const codeBlock = {kind: "code", runs: [{text: "  a  b\n\n c\n", format: {code: true}}]};
  assert.deepEqual(labelLayout(sample, [codeBlock]).lines.filter(line => line.runs).map(line => line.text),
    ["  a  b", "", " c"]);
  // A régi összecsukás (hideText) már nem hat: minden sor látszik, ami elfér.
  const twoBlocks = [{kind: "body", runs: [{text: "Első sor"}]}, {kind: "body", runs: [{text: "Második sor"}]}];
  const former = labelLayout({...sample, hideText: true}, twoBlocks);
  assert.deepEqual(former.lines.map(line => line.text), ["Első sor", "Második sor"]);
  assert.equal(former.overflow, false);
  assert.equal(labelLayout({...sample,fontSize:28},[{kind:"body",runs:[{text:"body"}]}]).lines[0].size, 28);
  const headings = labelLayout(sample, [1, 2, 3].map(level => ({kind: "heading", level, runs: [{text: "H" + level}]})));
  assert.deepEqual(headings.lines.map(line => line.size), [26, 21, 18]);
  assert.deepEqual(headings.lines.map(line => line.weight), [700, 700, 700]);
  // A Félkövér gomb megszűnt: a régi bold mező már nem változtat a megjelenésen.
  const strongHeading = labelLayout({...sample, bold: true}, [{kind: "heading", level: 1, runs: [{text: "H"}]}, {kind: "body", runs: [{text: "b"}]}]);
  assert.deepEqual(strongHeading.lines.map(line => line.weight), [700, 400]);
  const listed = labelLayout({...sample, alignment: "center"}, [{kind: "body", indent: 2, runs: [{text: "• mély"}]}]);
  assert.equal(listed.lines[0].anchor, "start");
  assert.ok(listed.lines[0].x > -sample.width / 2 * 0.94 + 8);
  const blocks = [{kind: "body", runs: [{text: "Text"}]}];
  const justifiedRows = labelLayout({...sample, width: 130, justified: true},
    [{kind: "body", runs: [{text: "Ez egy rövid példa több szövegsorral."}]}]).lines;
  // Sorkizárás: a tördelt sorok kifeszülnek, a bekezdés utolsó (rövid) sora nem.
  assert.ok(justifiedRows[0].justifyWidth > 0);
  assert.equal(justifiedRows.at(-1).justifyWidth, undefined);
  assert.equal(justifiedRows.at(-1).anchor, "start");
  const largeLabel = {...sample, width: 64, height: 40, fontSize: 80};
  const bounded = labelLayout(largeLabel, [{kind: "body", runs: [{text: "Hosszú szöveg"}]}]);
  assert.equal(bounded.overflow, true);
  assert.equal(bounded.lines.length, 0);
  const freeLayout = labelLayout({...largeLabel, backgroundMode: "free"}, [{kind: "body", runs: [{text: "Hosszú szöveg"}]}]);
  assert.deepEqual(freeLayout.lines, bounded.lines);
  assert.equal(freeLayout.overflow, true);
  const fitted = labelLayout({...sample, fitText: true}, blocks);
  const smaller = labelLayout({...sample, fitText: true, width: 120, height: 100}, blocks);
  assert.equal(fitted.overflow, false);
  assert.equal(smaller.overflow, false);
  assert.ok(fitted.lines[0].size > smaller.lines[0].size);
  const compact = labelLayout({...sample, fitText: true, width: 64, height: 40, shape: "triangle"}, twoBlocks);
  assert.equal(compact.overflow, false);
  assert.equal(compact.lines.length, 2);
  for (const vertical of ["top", "middle", "bottom"]) {
    for (const align of ["left", "center", "right"]) {
      const layout = labelLayout({...sample, alignment: align, verticalAlignment: vertical}, blocks);
      assert.equal(layout.lines[0].anchor, {left: "start", center: "middle", right: "end"}[align]);
      assert.equal(Math.sign(Math.round(layout.lines[0].y - 5.28)) || 0, {top: -1, middle: 0, bottom: 1}[vertical]);
    }
  }
  const linked = labelLayout({...sample, link: {kind: "web", target: "a.web"}}, blocks);
  assert.ok(linked.webPreview && linked.previewSpace === sample.height && linked.lines.length === 0 && linked.overflow,
    "a presentation box is filled by its preview; the text appears only as a tooltip");
  const sheetLinked = labelLayout({...sample, link: {kind: "sheet", target: "masik"}}, blocks);
  assert.ok(sheetLinked.webPreview && sheetLinked.lines.length === 0, "a worksheet link is filled by its preview too");
  const sheetText = labelLayout({...sample, staticPreview: true, link: {kind: "sheet", target: "masik"}}, blocks);
  assert.ok(!sheetText.webPreview && sheetText.previewSpace === 0 && sheetText.lines.length > 0, "with the preview off the text is shown");
  assert.equal(labelLayout({...sample, type: "image"}, blocks).lines.length, 0);
});

await step("Párhuzamos szerkesztés összefésülése", async () => {
  const {rebaseWorksheet} = await import("../../Public/collaboration.js");
  const base = {revision: 1, nodes: [node("a", 0, 0), node("b", 40, 10)], edges: []};
  const local = structuredClone(base), remote = structuredClone(base);
  local.nodes[0].text = "Anna";
  remote.nodes[1].text = "Béla";
  remote.revision++;
  const merged = rebaseWorksheet(base, local, remote);
  assert.deepEqual(merged.nodes.map(n => n.text), ["Anna", "Béla"]);
  local.edges.push({id: "added", source: "a", target: {node: "b"}});
  remote.nodes.pop();
  assert.deepEqual(rebaseWorksheet(base, local, remote).edges[0].target, {point: {x: 40, y: 10}});
});

await step("Átvett doboz: a félbehagyott helyi módosítás elvész", async () => {
  const {forfeitNodes, rebaseWorksheet} = await import("../../Public/collaboration.js");
  const base = {revision: 1, nodes: [node("a", 0, 0), node("b", 40, 10), node("c", 80, 0)], edges: []};
  base.nodes[0].text = "Régi";
  // Helyben: az átvett „a” szövegét gépelte, „b”-t (nem átvett) is módosította, „c”-t törölte (átvett).
  const local = structuredClone(base);
  local.nodes[0].text = "Félbe";
  local.nodes[1].text = "Saját";
  local.nodes.pop();
  // Közben az AI ügynök (az átvevő) „a”-t átírta és mentette.
  const remote = structuredClone(base);
  remote.nodes[0].text = "AI";
  remote.revision++;
  const ids = new Set(["a", "c"]);
  const aligned = forfeitNodes(local.nodes, base, ids);
  assert.deepEqual(aligned.map(n => n.id), ["a", "b", "c"], "a helyben törölt átvett doboz visszakerül");
  assert.equal(aligned[0].text, "Régi");
  assert.notEqual(aligned[0], base.nodes[0], "másolat, nem a közös állapot objektuma");
  const merged = rebaseWorksheet(base, {...local, nodes: aligned}, remote);
  assert.deepEqual(merged.nodes.map(n => n.text ?? null), ["AI", "Saját", base.nodes[2].text ?? null],
    "az átvevő módosítása érvényesül, a többi helyi módosítás megmarad");
  // Lemondás nélkül a helyi gépelés felülírná az AI-ét (ezt kerüli el).
  assert.equal(rebaseWorksheet(base, local, remote).nodes[0].text, "Félbe");
  // A `base`-ben nem lévő átvett doboz kiesik; üres halmaz: változatlan lista.
  assert.deepEqual(forfeitNodes([node("x", 0, 0)], base, new Set(["x"])), []);
  assert.equal(forfeitNodes(local.nodes, base, new Set()), local.nodes);
});

await step("Visszavonás-előzmény", async () => {
  const {replayChanges, worksheetChanges} = await import("../../Public/editor-history.js");
  const parent = {id: "parent", type: "box", container: true};
  const member = {id: "member", type: "box", container: true};
  const separated = {nodes: [parent, member], edges: []};
  const nested = {nodes: [parent, {...member, parent: "parent"}], edges: []};
  const outsiderMove = {nodes: [{...parent, parent: "member"}, member], edges: []};
  assert.equal(replayChanges(outsiderMove, worksheetChanges(nested, separated), false, () => false), null);
  const originalWire = {id: "old", source: "parent", target: {node: "member"}};
  const deletedWire = worksheetChanges({...separated, edges: [originalWire]}, separated);
  const replacementWire = {...separated, edges: [{...originalWire, id: "replacement"}]};
  assert.equal(replayChanges(replacementWire, deletedWire, false, () => false), null);
  const historyJunction = {id: "j", type: "junction"};
  const cables = ["one", "two", "three"].map((id, x) => ({id, source: "j", target: {point: {x, y: 0}}}));
  const junctionSheet = edges => ({nodes: [historyJunction], edges});
  const thirdCable = worksheetChanges(junctionSheet(cables.slice(0, 2)), junctionSheet(cables));
  assert.equal(replayChanges(junctionSheet(cables.slice(1)), thirdCable, false, () => false), null);
  // Ugyanarra a dobozpárra más szabad helyre (SHIFT) vagy elemhez kötött vonal nem ismétlődés: a visszavonás működik.
  const pairSheet = edges => ({nodes: [{id: "p", type: "box"}, {id: "q", type: "box"}], edges});
  const plainWire = {id: "plain", source: "p", target: {node: "q"}}, placedWire = {id: "placed", source: "p", target: {node: "q", at: [.2, .8]}};
  const anchoredWire = {id: "anchored", source: "p", sourceAt: [.9, .1], target: {node: "q", anchor: "#gomb"}};
  const added = worksheetChanges(pairSheet([plainWire, placedWire]), pairSheet([plainWire, placedWire, anchoredWire]));
  assert.deepEqual(replayChanges(pairSheet([plainWire, placedWire, anchoredWire]), added, false, () => false)?.edges.map(edge => edge.id), ["plain", "placed"]);
  assert.equal(replayChanges(pairSheet([plainWire]), worksheetChanges(pairSheet([]), pairSheet([{...plainWire, id: "twin"}])), true, () => false), null,
    "ugyanaz az útvonal kétszer továbbra is ütközés");
});

await step("Vonal beállításai", async () => {
  await properties("one");
  assert.equal(button("Egyenes").props["aria-pressed"], true);
  assert.equal(button("Sima").props["aria-pressed"], true);
  for (const label of ["Egyenes", "Sima", "Nyíl a vonal elején", "Nyíl a vonal végén", "Animáció bekapcsolása"]) {
    assert.equal(text(button(label)), "", label + " uses an icon and an accessible name");
  }
  assert.equal(button("Nyíl a vonal elején").props["aria-pressed"], false);
  assert.equal(button("Nyíl a vonal végén").props["aria-pressed"], true);
  await press("Animáció bekapcsolása");
  assert.equal(button("Animáció bekapcsolása").props["aria-pressed"], true);
  // Sima animált vonal: egy kis pötty fut végig a vonalon a nyíl irányában (a korábbi gradiens animáció megszűnt);
  // két nyílnál oda-vissza (editor.js animatedWire: a vonal útjára fektetett nulla hosszú, kerek végű szaggatás, amelyet
  // a szaggatás eltolása visz végig, 20 lépés/mp; Rendering.swift wireAnimation: SMIL).
  const wireDot = () => find(n => n.tag === "path" && n.props.class === "wire-dot", oneWire());
  const wireMotion = () => wireDot().props.style.animation;
  assert.ok(wireDot(), "az animált sima vonalon pötty fut");
  assert.ok(!find(n => n.tag === "linearGradient", oneWire()), "nincs gradiens animáció");
  assert.ok(!find(n => n.tag?.startsWith("animate"), oneWire()), "a szerkesztőben nincs SMIL");
  assert.match(wireDot().props.d, /^M /);
  assert.deepEqual([wireDot().props.pathLength, wireDot().props["stroke-dasharray"], wireDot().props["stroke-linecap"]], [1, "0 2", "round"]);
  assert.match(wireMotion(), /^tn-dot [\d.]+s steps\(\d+\) infinite$/);
  assert.ok(wireDot().props.stroke !== "#0090ff", "a kijelölt vonal pöttye a vonal saját színét tartja; csak a glow kapja a felhasználó színét");
  const oneWay = parseFloat(wireMotion().split(" ")[1]);
  await press("Nyíl a vonal elején");
  assert.match(wireMotion(), / alternate$/);
  assert.equal(parseFloat(wireMotion().split(" ")[1]), oneWay);
  await press("Nyíl a vonal végén");
  await press("S-forma");
  await press("Pontozott");
  assert.equal(button("S-forma").props["aria-pressed"], true);
  assert.equal(button("Pontozott").props["aria-pressed"], true);
  assert.ok(find(n => n.props.d?.includes(" C ") && n.props["stroke-dasharray"] === "0 16", oneWire()));
  assert.equal(find(n => n.props?.style?.["--tn-shift"], oneWire()).props.style["--tn-shift"], "16px");
  await save();
  assert.equal(edge("one").animated, true);
  assert.equal(edge("one").type, "sCurve");
  assert.equal(edge("one").appearance, "dotted");
  assert.equal(edge("one").startArrow, true);
  assert.equal(edge("one").endArrow, false);
  await press("Nyíl a vonal elején");
  await press("Nyíl a vonal végén");
  assert.equal(find(n => n.props?.style?.["--tn-shift"], oneWire()).props.style["--tn-shift"], "-16px");
  await press("Szaggatott");
  assert.equal(find(n => n.props?.style?.["--tn-shift"], oneWire()).props.style["--tn-shift"], "-12px");
  await pressIn("Vonalméret", "Vastag");
  // A címke a vásznon szerkeszthető; utána a gyors eszközök újra megnyílnak.
  const setWireLabel = async value => { await press("Címke szerkesztése"); typeInline(value); await tick(); await properties("one"); };
  await setWireLabel("Középen");
  const wireLabel = () => prop("class", "wire-label", oneWire());
  const labelRows = () => wireLabel().children.filter(n => n.tag === "tspan");
  // A felirat kapcsolója fordított: bekapcsolva a vonal fölött áll (a régi, jelöletlen vonal ilyen), kikapcsolva a vonalban.
  assert.equal(button("Felirat a vonal fölött").props["aria-pressed"], true);
  assert.equal(prop("id", "editor-wire-gap-one", oneWire()), undefined);
  // A vastag (3) vonal felirata 12 + 10,5, legfeljebb 22; normál betűvastagság.
  assert.equal(wireLabel().props["font-weight"], 400);
  assert.equal(wireLabel().props["font-size"], 22);
  assert.ok(labelRows()[0].props.y < 0);
  await press("Felirat a vonal fölött");
  const wireGap = prop("id", "editor-wire-gap-one", oneWire());
  const inlineLabel = wireLabel();
  // A vonalban: a nagybetű magasságának közepe a vonalon (az alapvonal 0,35 betűméretnyivel lejjebb), számolt alapvonallal.
  assert.ok(Math.abs(labelRows()[0].props.y - .35 * 22) < 1e-9, "a betű közepe a vonalon: " + labelRows()[0].props.y);
  assert.equal(inlineLabel.props["dominant-baseline"], undefined);
  assert.equal(inlineLabel.props.textLength, undefined, "inline labels keep their natural glyph proportions");
  assert.equal(wireGap.children[0].props.transform, inlineLabel.props.transform);
  assert.ok(prop("clip-path", "url(#editor-wire-gap-one)", oneWire()));
  await save();
  assert.equal(edge("one").labelInLine, true);
  await press("Szaggatott");
  assert.ok(prop("id", "editor-wire-gap-one", oneWire()));
  assert.equal(wireLabel().props["font-size"], 22);
  await pressIn("Vonalméret", "Vékony");
  assert.equal(wireLabel().props["font-size"], 14);
  assert.equal(wireLabel().props["font-weight"], 400);
  // Vonalméret: a „Közepes” (5) szaggatott vonal felirata 12 + 5.
  await pressIn("Vonalméret", "Közepes");
  assert.equal(wireLabel().props["font-size"], 17);
  await pressIn("Vonalméret", "Vékony");
  // Vízszintes felirat: nem forgatott, a vonal a felirat téglalapjában kivágva; kikapcsolva újra a vonal fölött.
  await press("Felirat vízszintesen a vonal közepén");
  await save();
  assert.equal(edge("one").labelFlat, true);
  assert.ok(!String(wireLabel().props.transform).includes("rotate"));
  assert.ok(prop("id", "editor-wire-gap-one", oneWire()));
  await press("Felirat vízszintesen a vonal közepén");
  await pressIn("Vonalméret", "Vastag");
  await press("Felirat a vonal fölött");
  await setWireLabel("");
  assert.equal(prop("id", "editor-wire-gap-one", oneWire()), undefined);
  // A megszűnt vastag stílus lüktetése nincs többé.
  assert.equal(find(n => classList(n.props.class).includes("wire-motion-thick"), oneWire()), undefined);
  const arrow = find(n => n.props.class === "wire-arrow", oneWire());
  // Kijelölve a nyílhegy is kap kijelölés-sávot (a szár sávjával közös, áttetsző csoportban).
  assert.ok(find(n => n.props.class === "wire-arrow-halo", oneWire()));
  assert.ok(!classList(arrow.props.class).includes("wire-arrow-pulse"));
  // Saját kijelölés: glow nélkül, világosabb és vastagabb vonal (alátét); a nyíl megtartja az eredeti színét.
  assert.equal(prop("class", "wire-glow", oneWire()), undefined);
  // A saját kijelölést a vonal csoportjának "wire-own" osztálya jelzi (app.css), külön alátét-elem nincs.
  assert.ok(find(n => classList(n.props.class).includes("wire-own"), oneWire()));
  assert.notEqual(arrow.props.fill, "#0090ff");
  assert.equal(prop("class", "wire-selected", oneWire()), undefined);
  assert.equal(prop("class", "selection-glow", oneWire()), undefined);
  await press("Íves");
  assert.equal(find(n => classList(n.props.class).includes("wire-motion-taper"), oneWire()), undefined);
  await press("Animáció bekapcsolása");
  assert.equal(find(n => classList(n.props.class).includes("wire-motion-taper"), oneWire()), undefined);
  await press("Egyenes");
  await press("Sima");
  await save();
});

// Rétegrend (2026-12-12, editor.js wireLayers / RaisedWires / WireLayer): a vonal a dobozok alatt fut; a kijelölt vonal a
// felirattal együtt minden doboz fölé kerül; a rétegben a feliratok a vonalak után, külön menetben (wire-text) rajzolódnak.
await step("Vonalak rétegrendje", async () => {
  const layerOf = n => { let at = n; while (at && !classList(at.props?.class).includes("wire-layer")) at = at.parent; return at; };
  await properties("one");
  await press("Címke szerkesztése"); typeInline("Réteg"); await tick();
  await properties("one");
  assert.ok(classList(layerOf(oneWire()).props.class).includes("raised"), "a kijelölt vonal a kijelöltek rétegében");
  assert.ok(paintOrder(oneWire()) > paintOrder(graphic("outside")) && paintOrder(oneWire()) > paintOrder(graphic("outer")), "a kijelölt vonal minden doboz fölött");
  assert.ok(prop("class", "wire-label", oneWire()), "a kijelölt vonal felirata a vonallal együtt, a felső rétegben");
  toggle("Escape", true); await tick();
  toggle("Escape", true); await tick();
  assert.ok(!classList(layerOf(oneWire()).props.class).includes("raised"), "a kijelölés után a vonal visszakerül a helyére");
  assert.ok(paintOrder(oneWire()) < paintOrder(graphic("outside")), "a vonal a dobozok alatt fut");
  assert.equal(prop("class", "wire-label", oneWire()), undefined, "a rétegben a felirat nem a vonal csoportjában van");
  const label = find(n => classList(n.props?.class).includes("wire-text") && n.props["data-edge"] === "one");
  assert.ok(label && prop("class", "wire-label", label), "a felirat külön csoportban");
  assert.equal(layerOf(label), layerOf(oneWire()), "a felirat a vonal rétegében");
  assert.ok(paintOrder(label) === paintOrder(oneWire()) && find(n => n === label, layerOf(label)), "egy rétegben");
  const order = [];
  const walk = n => { if (n === oneWire()) order.push("line"); if (n === label) order.push("label"); n.children?.forEach(walk); };
  walk(layerOf(label));
  assert.deepEqual(order, ["line", "label"], "a felirat a vonalak után");
  await properties("one");
  await press("Címke szerkesztése"); typeInline(""); await tick();
  toggle("Escape", true); await tick();
  toggle("Escape", true); await tick();
  // A kijelölt doboz vonala a felső rétegbe kerül (minden doboz fölé), de nem jelölődik ki.
  await properties("outside");
  assert.ok(classList(layerOf(oneWire()).props.class).includes("raised"), "a kijelölt doboz vonala a felső rétegben");
  assert.ok(paintOrder(oneWire()) > paintOrder(graphic("outside")) && paintOrder(oneWire()) > paintOrder(graphic("outer")), "a kijelölt doboz vonala minden doboz fölött");
  assert.equal(find(n => classList(n.props?.class).includes("wire-own"), oneWire()), undefined, "a vonal nem jelölődik ki");
  toggle("Escape", true); await tick();
  toggle("Escape", true); await tick();
  assert.ok(!classList(layerOf(oneWire()).props.class).includes("raised"), "a kijelölés végén a vonal visszakerül a helyére");
  await save();
});

await step("Dobozformák", async () => {
  await properties("outside");
  assert.equal(prop("class", "wire-selected", oneWire()), undefined);
  assert.ok(prop("stroke", "#60646c", oneWire()));
  for (const [label, shape, vertices] of [["Háromszög", "triangle", 3], ["Ötszög", "pentagon", 5],
    ["Hatszög", "hexagon", 6], ["Paralelogramma", "parallelogram", 4]]) {
    // A formák a gyors eszközök „Forma” lenyíló csoportjában.
    const option = await findTool(label);
    assert.equal(text(option), "");
    await press(label);
    assert.equal((await findTool(label)).props["aria-pressed"], true);
    await save();
    assert.equal(model("outside").shape, shape);
    const polygon = find(n => n.tag === "polygon" && n.props.fill === "#29a383", graphic("outside"));
    assert.equal(polygon.props.points.split(" ").length, vertices);
  }
  await press("Téglalap"); await save();
});

await step("Geometria", async () => {
  const {edgeGeometry, edgePaint, edgeInRectangle, borderPoint, polygonVertices, selectionOutline} = await import("../../Public/geometry.js");
  for (const [shape, x] of [["triangle", 30], ["pentagon", 55.587096774], ["hexagon", 60], ["parallelogram", 53.25]]) {
    const box = {...node("polygon", 0, 0, 120, 80), shape};
    assert.ok(Math.abs(borderPoint(box, {x: 200, y: 0}).x - x) < 1e-8);
  }
  for (const shape of ["triangle", "pentagon"]) {
    for (const [width, height] of [[880, 40], [64, 680]]) {
      const vertices = polygonVertices(shape, width / 2, height / 2);
      const [, outline] = selectionOutline(shape, width, height);
      const outer = outline.points.split(" ").map(point => point.split(",").map(Number));
      vertices.forEach(([x, y], index) => {
        const [ax, ay] = outer[index];
        const [bx, by] = outer[(index + 1) % outer.length];
        const gap = Math.abs((bx - ax) * (y - ay) - (by - ay) * (x - ax)) / Math.hypot(bx - ax, by - ay);
        assert.ok(gap >= 10 - 1e-8, shape + " has clearance along every edge");
        assert.ok(Math.abs(x * ay - y * ax) < 1e-8, shape + " preserves its proportions");
      });
    }
  }
  const route = (type, y = 0) => edgeGeometry({
    type, sourcePoint: {x: -100, y: 0}, target: {point: {x: 100, y}},
  }, () => undefined);
  assert.equal(route("sCurve").d, "M -100 0 L 100 0");
  assert.equal(route("sCurve", 60).d, "M -100 0 C 0 0 0 60 100 60");
  assert.ok(Math.abs(route("lightning").labelPosition.x) < 1e-10);
  // A zigzag két vége egyenes (50 egység, itt a hossz negyede; a nyíl a vonal irányába mutat), köztük 100 / 38,5 ≈ 3 törés.
  assert.equal(route("lightning").boundsPoints.length, 7);
  assert.equal(route("lightning").corners.length, 0);
  assert.ok(route("arc").labelPosition.y < 0 && route("rope").labelPosition.y > 0);
  const arc = route("arc");
  assert.ok(edgeInRectangle(arc, {x:-1,y:-30,width:2,height:2}, true), "the rectangle touches the arc at its apex");
  assert.ok(!edgeInRectangle(arc, {x:-1,y:-32,width:2,height:2}, true), "a control hull alone is insufficient");
  assert.ok(edgeInRectangle(arc, {x:-100,y:-28,width:200,height:28}, false));
  assert.equal(edgePaint({appearance: "thick"}).width, 2, "a régi vastag stílus sima vonal");
  assert.equal(edgePaint({appearance: "dotted"}).linecap, "round");
});

await step("Fájlimport", async () => {
  const {importFile} = await import("../../Public/canvas-files.js");
  const doc = await importFile(new File(['{"large":90071992547409931,"nested":[{},{"literal":"a,b"}]}'], "adat.json"), "test", "token");
  assert.equal(doc.type, "code");
  assert.equal(doc.text, undefined, "a text file keeps its content only in the file");
  const uploadedJSON = await attachmentUploads.at(-1).file.text();
  assert.ok(uploadedJSON.includes('"large": 90071992547409931'));
  assert.deepEqual(JSON.parse(uploadedJSON).nested, [{},{literal:"a,b"}]);
  await assert.rejects(importFile(new File(["szöveg"], "hibás.json"), "test", "token"), /JSON/);
  assert.equal((await importFile(new File(["a,b\n1,2"], "tabla.csv"), "test", "token")).type, "csv");
  assert.equal((await importFile(new File(["let a = 1"], "app.swift"), "test", "token")).type, "code");
  assert.equal((await importFile(new File(["sima szöveg"], "jegyzet.log"), "test", "token")).type, "text");
  assert.equal((await importFile(new File([new Uint8Array([1, 2, 3])], "adat.bin"), "test", "token")).type, "document");
  const {classify, traits} = await import("../../Public/node-types.js");
  assert.equal(classify("hang.wav", new Uint8Array()), "audio");
  assert.equal(classify("kep.webp", new Uint8Array()), "image");
  assert.ok(traits("code").has("fileText") && traits("image").has("link") && !traits("document").has("link"));
  const importedWorksheet = await importFile(new File(['{"title":"Lap"}'], "lap.thnode"), "test", "token");
  // A behúzott .thnode új allap lesz, a vászonra pedig rá mutató laplinkes doboz kerül.
  assert.deepEqual(importedWorksheet, {text: "lap", link: {kind: "sheet", target: "lap"}, width: 220, height: 90});
  // Csomag-ZIP felismerése a tartalomjegyzékből: nyitott (Név/Név.thnode) és titkosított csomag; a sima ZIP nem az.
  const {isPackageZip} = await import("../../Public/package.js");
  function zipOf(...names) {
    const encoder = new TextEncoder(), chunks = [], entries = [];
    let offset = 0;
    const bytes = (...parts) => { const view = new DataView(new ArrayBuffer(parts.reduce((sum, [size]) => sum + size, 0)));
      let at = 0; for (const [size, value] of parts) { if (size === 2) view.setUint16(at, value, true); else view.setUint32(at, value, true); at += size; }
      return new Uint8Array(view.buffer); };
    for (const name of names) {
      const raw = encoder.encode(name);
      const local = bytes([4, 0x04034b50], [2, 20], [2, 0x800], [2, 0], [2, 0], [2, 0], [4, 0], [4, 0], [4, 0], [2, raw.length], [2, 0]);
      entries.push({raw, offset});
      chunks.push(local, raw);
      offset += local.length + raw.length;
    }
    const start = offset;
    for (const {raw, offset: at} of entries) {
      const header = bytes([4, 0x02014b50], [2, 20], [2, 20], [2, 0x800], [2, 0], [2, 0], [2, 0], [4, 0], [4, 0], [4, 0],
        [2, raw.length], [2, 0], [2, 0], [2, 0], [2, 0], [4, 0], [4, at]);
      chunks.push(header, raw);
      offset += header.length + raw.length;
    }
    chunks.push(bytes([4, 0x06054b50], [2, 0], [2, 0], [2, entries.length], [2, entries.length], [4, offset - start], [4, start], [2, 0]));
    return new Blob(chunks);
  }
  assert.equal(await isPackageZip(zipOf("Terv/.settings.json", "Terv/Terv.thnode", "Terv/kep.png")), true);
  assert.equal(await isPackageZip(zipOf("thinknodes-encrypted.json", "content.bin")), true);
  assert.equal(await isPackageZip(zipOf("index.html", "Terv/masik.thnode", "a/b/b.thnode")), false);
  assert.equal(await isPackageZip(new Blob(["nem zip, csak szöveg, de elég hosszú hozzá"])), false);
});

await step("Téma, paletta, sötét mód", async () => {
  const {edgePaint, edgeInRectangle} = await import("../../Public/geometry.js");
  if (!canvasPanel()) { canvasToggle().props.onClick(); await tick(); }
  await openAppearance();
  const chooseAppearance = async (label, value) => {
    const control = prop("aria-label", label, appearancePanel());
    assert.equal(control.props.disabled, false);
    control.props.onChange({target: {value}});
    await tick();
  };
  // Ugyanazt a modulpéldányt kell betölteni, amelyet a szerkesztő használ (más ?v= más példány, téma nélkül): a verzió
  // az editor.js importjából.
  const geometryModule = readFileSync("Public/editor.js", "utf8").match(/from "\.\/(geometry\.js\?v=\d+)"/)[1];
  const {edgeGeometry: themedGeometry, shapeGeometry: themedShape, taperedArc, arrowLength} = await import("../../Public/" + geometryModule);
  await chooseAppearance("Téma", "3");
  assert.deepEqual(themedShape("rounded", 100, 80),
    ["polygon", {points: "-45,-40 45,-40 50,-35 50,35 45,40 -45,40 -50,35 -50,-35"}]);
  assert.equal(prop("aria-label", "Mód", appearancePanel()), undefined);
  document.documentElement.dataset.display = "dark";
  listeners["thinknodes-display"](); await tick();
  // A munkalap háttérszíne a vászonterület (canvas-area) háttere, a rács és az átlátszó vászonréteg alatt.
  assert.equal(prop("class", "canvas-area").props.style.background, "#14273a");
  assert.ok(prop("fill", "#bbbbbb", canvas()));
  // Üveges látványcsomag (LiquidGlass, id 4): csillogás és fénylő perem a doboz felületén, lekerekített ívű vonalak.
  await chooseAppearance("Téma", "4");
  assert.ok(prop("data-glass", "dark"));
  assert.ok(prop("fill", "url(#fx-sheen)", canvas()));
  assert.ok(prop("stroke", "url(#fx-rim)", canvas()).props["stroke-width"] > 0);
  const from = {x: 0, y: 0}, to = {x: 200, y: 0};
  assert.equal(prop("id", "glass-ambient", canvas()), undefined);
  // Zigzag 600 hosszon: a két vég 50-50 egységnyi egyenes, köztük 500 / 38,5 ≈ 13 törés (a távolsággal arányos).
  const zigzagWire = themedGeometry({type: "lightning", sourcePoint: from, target: {point: {x: 600, y: 0}}}, () => undefined);
  const boltWire = themedGeometry({type: "zigzag", sourcePoint: from, target: {point: to}}, () => undefined);
  // Az egyenes kezdő- és végszakasz vége két további töréspont.
  assert.equal(zigzagWire.corners.length, 15);
  assert.equal(boltWire.corners.length, 2);
  assert.equal((zigzagWire.d.match(/ Q /g) ?? []).length, 15);
  // Az első töréspont az egyenes kezdőszakasz vége; a cikcakk első éles csúcsa a második (lekerekítve).
  const [entry, sharpTip] = zigzagWire.corners[1];
  assert.ok(Math.hypot(entry.x - sharpTip.x, entry.y - sharpTip.y) > 5);
  assert.ok(!edgeInRectangle(zigzagWire, {x: sharpTip.x - .1, y: sharpTip.y - .1, width: .2, height: .2}, true));
  const shallowArc = themedGeometry({type: "straight", sourcePoint: from, target: {point: to}}, () => undefined);
  assert.equal(shallowArc.path(from, to), "M 0 0 Q 100 -24 200 0");
  assert.ok(Math.abs(shallowArc.labelPosition.x - 100) < 1e-8);
  assert.ok(Math.abs(shallowArc.labelPosition.y + 12) < 1e-8);
  const widths = (startArrow, endArrow) => {
    // 3-as méret (10,5): a vékony vég a vastagság negyede (Rendering.swift taperedWireArc párja).
    const outline = taperedArc(shallowArc, edgePaint({size: 3, startArrow, endArrow})).outline();
    const points = outline.slice(2, -2).split(" L ").map(pair => pair.split(" ").map(Number));
    return [0, 16, 32].map(i => Math.hypot(points[i][0] - points[65 - i][0], points[i][1] - points[65 - i][1]))
      .map(Math.round);
  };
  // A laposabb íven (lineArc 0,06) a vastag vég a teljes 10,5-ös vastagság (a mért szélesség a görbület miatt kerekítve 10
  // vagy 11: a szár 1 egységgel a nyílhegy alá fut).
  const near = (got, want) => got.every((value, i) => Math.abs(value - want[i]) <= 1);
  assert.ok(near(widths(false, true), [3, 7, 11]));
  assert.ok(near(widths(true, false), [11, 7, 3]));
  assert.ok(near(widths(true, true), [11, 3, 11]));
  assert.equal(taperedArc(shallowArc, edgePaint({startArrow: false, endArrow: false})), null);
  assert.equal(taperedArc(shallowArc, edgePaint({appearance: "dashed"})), null);
  assert.equal(arrowLength(2), 13.5);
  assert.equal(arrowLength(4), 17.5);
  const curveEnd = {x: 200, y: 80};
  assert.equal(themedGeometry({type: "sCurve", sourcePoint: from, target: {point: curveEnd}}, () => undefined).path(from, curveEnd),
    "M 0 0 C 100 0 100 80 200 80");
  await chooseAppearance("Téma", "1");
  await chooseAppearance("Paletta", "10");
  assert.equal(prop("class", "canvas-area").props.style.background, "#18191b");
  await chooseAppearance("Paletta", "1");
  document.documentElement.dataset.display = "light";
  listeners["thinknodes-display"](); await tick();
  assert.equal(prop("class", "canvas-area").props.style.background, "#f9f9fb");
  prop("aria-label", "Munkalap háttérszíne színválasztó", appearancePanel()).props.onClick();
  await tick();
  // A háttér a téma vászonszínei közül választható (a paletta színei nem).
  assert.equal(prop("aria-label", "Korall", appearancePanel()), undefined);
  prop("aria-label", "Hűvös kék", appearancePanel()).props.onClick();
  await tick();
  assert.equal(prop("class", "canvas-area").props.style.background, "#f3f7fc");
  prop("aria-label", "Semleges", appearancePanel()).props.onClick();
  await tick();
  assert.equal(prop("class", "canvas-area").props.style.background, "#f9f9fb");
  prop("aria-label", "Hűvös kék", appearancePanel()).props.onClick();
  await tick();
  // Más témában nincs 2-es vászonszín: az alap vászonszín jön, nem a paletta 2-es színe.
  await chooseAppearance("Téma", "3");
  assert.equal(prop("class", "canvas-area").props.style.background, "#14273a");
  await chooseAppearance("Téma", "1");
  prop("aria-label", "Hűvös kék", appearancePanel()).props.onClick();
  await save();
  assert.deepEqual(sheet.appearance, {theme:1, palette:1});
  assert.equal(sheet.background, 2);
  assert.ok(sheet.nodes.some(node => node.fill === "#bbbbbb"));
});

await step("Fájldoboz törlése lomtárba", async () => {
  // Fájldoboz törlése: a lomtár-párbeszéd (file-browser.js chooseRemoval) valódi DOM-elemeket épít; itt egy apró utánzat.
  function fakeElement(tag) {
    return {tag, items: [], handlers: {}, textContent: "", append(...nodes) { this.items.push(...nodes); }, setAttribute() {},
      addEventListener(key, fn) { this.handlers[key] = fn; }, showModal() {}, remove() {},
      close() { this.handlers.close?.(); }};
  }
  let removalDialog;
  document.createElement = fakeElement;
  document.body = {append(dialog) { removalDialog = dialog; }};
  const dialogText = item => item.textContent + item.items.map(dialogText).join(" ");
  const dialogButton = (item, label) => item.tag === "button" && item.textContent === label ? item
    : item.items.map(child => dialogButton(child, label)).find(Boolean);
  const removalShown = async () => {
    for (let i = 0; i < 40 && !removalDialog; i++) { await new Promise(resolve => setTimeout(resolve, 20)); await tick(); }
    return removalDialog;
  };
  // Törlés a gyors eszközök „Törlés” gombjával.
  await properties(archiveNode.id);
  await press("Törlés");
  assert.match(dialogText(await removalShown()), /új csomag\.zip/);
  dialogButton(removalDialog, "Mégse").handlers.click();
  await tick(); await save();
  assert.ok(model(archiveNode.id));
  removalDialog = null;
  await properties(archiveNode.id);
  await press("Törlés");
  dialogButton(await removalShown(), "A fájl is a lomtárba kerül").handlers.click();
  await tick(); await tick(); await save();
  assert.equal(model(archiveNode.id), undefined);
});
await step("Parancsok a keresőben", async () => {
  // A kereső `/`-rel parancsot vár (commands.js): szürke kiegészítés, Tab, Enter; összekötés, vonalak, út, középre.
  const {compositionBounds} = await import("../../Public/commands.js");
  if (panel()) { toggle("Escape", true); await tick(); }
  const [first, second] = sheet.nodes.filter(n => n.type !== "junction" && !n.parent && graphic(n.id)).map(n => n.id);
  assert.ok(first && second, "két doboz a próbához");
  const input = () => prop("aria-label", "Keresés a munkalapon");
  const command = async (line, keys = []) => {
    toggle("Enter", true); await tick();
    input().props.onInput({target: {value: line}}); await tick();
    for (const key of keys) { listeners.keydown({key, preventDefault() {}}); await tick(); }
  };
  const pick = async (...ids) => {
    await properties(ids[0]);
    for (const id of ids.slice(1)) {
      const hit = {dataset: {node: id}};
      canvas().props.onPointerdownCapture(event(canvas(), 0, 0, {shiftKey: true, target: {closest: selector => /\[data-(node|edge)\]/.test(selector) ? hit : null}}));
      await tick();
    }
  };
  // Kiegészítés: a szó vége szürkén, Tab a teljes szót írja be; a lista a parancsokat mutatja.
  await command("/ö");
  assert.equal(text(prop("class", "command-ghost")), "/összeköt", "a beírt rész és a szürke vég");
  assert.equal(input().props.value, "/ö");
  assert.ok(find(n => n.props?.class === "search-row command-row"), "parancslista");
  // A Tab a következő elágazásig (összeköt / összeskijelölése); a közös elejük után a „k” dönt.
  listeners.keydown({key: "Tab", preventDefault() {}}); await tick();
  assert.equal(input().props.value, "/össze", "Tab: kiegészítve az elágazásig");
  input().props.onInput({target: {value: "/összek"}}); await tick();
  listeners.keydown({key: "Tab", preventDefault() {}}); await tick();
  assert.equal(input().props.value, "/összeköt ", "Tab: kiegészítve");
  toggle("Escape", true); await tick();
  // Összekötés: a két kijelölt doboz között Circuit vonal, az elsőként kijelöltből; másodszor a meglévő marad.
  await pick(first, second);
  const before = sheet.edges.length;
  await command("/össz", ["Enter"]); await save();
  const made = sheet.edges.find(e => e.source === first && e.target?.node === second);
  assert.ok(made && made.type === "circuit" && sheet.edges.length === before + 1, "új Circuit vonal");
  await pick(first, second);
  await command("/összeköt", ["Enter"]); await save();
  assert.equal(sheet.edges.length, before + 1, "meglévő kapcsolatnál nincs új vonal");
  // Vonalak: a kijelölt doboz kimenő vonalai kijelölve.
  await pick(first);
  await command("/vonalak ki", ["Enter"]);
  assert.ok(find(n => classList(n.props.class).includes("wire-own"), prop("data-edge", made.id)), "a vonal kijelölve");
  // Út: a két doboz és a köztük futó vonal.
  await pick(second, first);
  await command("/ut", ["Enter"]);
  assert.ok(ownSelected(first) && ownSelected(second), "az út dobozai kijelölve");
  // Középre: minden együtt mozdul, a kompozíció közepe a 0, 0 pont; visszavonható egy lépésben.
  const gap = model(second).position.x - model(first).position.x, start = {...model(first).position};
  await command("/középre", ["Enter"]); await save();
  const bounds = compositionBounds(sheet.nodes, sheet.edges);
  assert.ok(Math.abs(bounds.left + bounds.right) <= 1 && Math.abs(bounds.top + bounds.bottom) <= 1, "a kompozíció középen");
  assert.equal(model(second).position.x - model(first).position.x, gap, "egymáshoz képest nem mozdult");
  assert.equal(requestedZoom.x, 600 - 600 * requestedZoom.k, "a nézet a vászon közepére áll");
  const centred = {...model(first).position};
  assert.notDeepEqual(centred, start, "a próbalap nem volt középen");
  listeners.keydown({key: "z", ctrlKey: true, preventDefault() {}}); await tick(); await save();
  assert.deepEqual(model(first).position, start, "egy visszavonással a régi helyére");
  listeners.keydown({key: "y", ctrlKey: true, preventDefault() {}}); await tick(); await save();
  assert.deepEqual(model(first).position, centred, "újra középre");
  // Nyilak: a kijelölt sor lép, a szürke vég és a Tab a kijelölt sorét követi; Enter szót váró parancsnál kiegészít.
  await command("/vo");
  assert.equal(text(prop("class", "command-ghost")), "/vonalak", "az első sor kijelölve");
  listeners.keydown({key: "ArrowDown", preventDefault() {}}); await tick();
  assert.equal(text(prop("class", "command-ghost")), "/vonaltípus ", "a nyíl a következő sorra lép");
  listeners.keydown({key: "Enter", preventDefault() {}}); await tick();
  assert.equal(input().props.value, "/vonaltípus ", "szót váró parancs: az Enter kiegészít");
  toggle("Escape", true); await tick();
  await command("/vo", ["Tab"]);
  assert.equal(input().props.value, "/vonal", "Tab: a következő elágazásig");
  toggle("Escape", true); await tick();
  // Megjelenés értékkel: betűméret, forma, szín a kijelölt dobozon; a vonaltípus és a nyíl a kijelölt doboz vonalain.
  await pick(first);
  await command("/betűméret 30", ["Enter"]); await save();
  await command("/forma rombusz", ["Enter"]); await save();
  await command("/szín #ff0000", ["Enter"]); await save();
  assert.ok(model(first).fontSize === 30 && model(first).shape === "diamond" && model(first).fill === "#ff0000", "betűméret, forma, szín");
  await command("/vonaltípus egyenes", ["Enter"]); await save();
  await command("/nyíl mindkettő", ["Enter"]); await save();
  const line = sheet.edges.find(e => e.id === made.id);
  assert.ok(line.type === "straight" && !line.via && line.startArrow === true && line.endArrow === true, "vonaltípus és nyilak a doboz vonalán");
  // Közös törzs: kijelölt vonalaknál a vonalak sajátja, csak dobozzal kijelölve a doboz kapcsolója.
  await command("/vonaltípus circuit", ["Enter"]); await save();
  await pick(first);
  await command("/vonalak ki", ["Enter"]);
  await command("/törzs ki", ["Enter"]); await save();
  assert.equal(sheet.edges.find(e => e.id === made.id).bundle, false, "/törzs ki a kijelölt vonalon: sosem kötegelt");
  listeners.keydown({key: "Escape", preventDefault() {}}); await tick();
  await pick(first);
  await command("/törzs", ["Enter"]); await save();
  assert.equal(model(first).bundle, true, "/törzs a dobozon: be");
  await command("/betűméret 3", ["Enter"]);
  assert.equal(model(first).fontSize, 30, "hibás érték: nem változik");
  assert.ok(input(), "hibás értéknél a kereső nyitva marad");
  toggle("Escape", true); await tick();
  // Igazítás: a két kijelölt doboz bal széle egy vonalba.
  await pick(first, second);
  await command("/igazítás bal", ["Enter"]); await save();
  const left = id => model(id).position.x - model(id).width / 2;
  assert.ok(Math.abs(left(first) - left(second)) < 1, "bal szélük egy vonalban");
  // Új doboz szöveggel a nézet közepén; a név parancs átírja; törlés.
  const count = sheet.nodes.length;
  await command("/doboz Parancsból", ["Enter"]); await save();
  const added = sheet.nodes.find(n => n.text === "Parancsból");
  assert.ok(added && sheet.nodes.length === count + 1, "új doboz a megadott szöveggel");
  await pick(added.id);
  await command("/név Átírva", ["Enter"]); await save();
  assert.equal(model(added.id).text, "Átírva", "a név parancs átírja a szöveget");
  await command("/törlés", ["Enter"]); await save();
  assert.ok(sheet.nodes.length === count && !model(added.id), "törlés");
  // Magányos: a vonal nélküli dobozok kijelölve, a bekötöttek nem.
  await command("/doboz Egyedül", ["Enter"]); await save();
  const alone = sheet.nodes.find(n => n.text === "Egyedül");
  await command("/magányos", ["Enter"]);
  assert.ok(alone && ownSelected(alone.id) && !ownSelected(first), "a vonal nélküli doboz kijelölve, a bekötött nem");
  // Összes kijelölése fajta szerint: minden sima doboz (a bekötött is), majd a képek.
  await command("/összeskijelölése doboz", ["Enter"]);
  assert.ok(ownSelected(alone.id) && ownSelected(first) && ownSelected(second), "minden doboz kijelölve");
  const image = sheet.nodes.find(n => n.type === "image");
  await command("/összeskijelölése kép", ["Enter"]);
  assert.ok(image && ownSelected(image.id) && !ownSelected(alone.id), "a képek kijelölve, a dobozok nem");
  // Csomópont nincs a lapon: a kijelölés nem változik.
  assert.ok(!sheet.nodes.some(n => n.type === "junction"), "nincs csomópont a lapon");
  await command("/összeskijelölése csomópont", ["Enter"]);
  assert.ok(ownSelected(image.id), "nincs csomópont: a kijelölés marad");
  // Ismeretlen parancs: nem fut semmi, a kereső nyitva marad.
  await command("/nincsilyen", ["Enter"]);
  assert.ok(input(), "ismeretlen parancsnál a kereső nyitva marad");
  toggle("Escape", true); await tick();
});
await step("A mentés különbségként megy fel (patch)", async () => {
  // docs/szinkron-modositasok-plan.md, 3. fázis: a mentés csak a változott objektumokat küldi; a válasz a `base` óta
  // történt különbségek lánca; az elutasított objektum a szerver állapotára áll vissza; az elveszett válasz után
  // ugyanaz a különbség megy újra.
  const input = () => prop("aria-label", "Keresés a munkalapon");
  const command = async (line, keys = []) => {
    toggle("Enter", true); await tick();
    input().props.onInput({target: {value: line}}); await tick();
    for (const key of keys) { listeners.keydown({key, preventDefault() {}}); await tick(); }
  };
  const rename = async (id, value) => { await properties(id); await command("/név " + value, ["Enter"]); await save(); };
  const shown = id => text(box(id));
  // Más módosítása az ál-szerveren: a lap következő sorszáma és a hozzá tartozó különbség.
  const foreign = (id, value) => {
    const from = sheet.revision;
    model(id).text = value;
    sheet.revision++;
    return {from, rev: sheet.revision, nodes: encodeWorksheet({nodes: [model(id)]}).nodes};
  };
  const accept = patch => {
    const from = sheet.revision, {id, base, ...change} = patch;
    sheet = applyPatch(sheet, decodePatch(change));
    sheet.revision = from + 1;
    return {...change, from, rev: sheet.revision};
  };
  if (panel()) { toggle("Escape", true); await tick(); }
  await command("/doboz Küldő", ["Enter"]); await save();
  await command("/doboz Másik", ["Enter"]); await save();
  const mine = sheet.nodes.find(n => n.text === "Küldő").id, other = sheet.nodes.find(n => n.text === "Másik").id;
  const downloads = sheetDownloads;
  // Csak a változott doboz megy, a nyugtázott sorszámmal.
  await rename(mine, "Átnevezve");
  let sent = patchBodies.at(-1);
  assert.deepEqual(sent.nodes.map(n => n.id), [mine], "csak a változott doboz megy fel");
  assert.ok(!sent.sheet && !sent.edges && !sent.removedNodes && !sent.nodeOrder, JSON.stringify(Object.keys(sent)));
  assert.equal(sent.base, sheet.revision - 1);
  assert.equal(model(mine).text, "Átnevezve");
  // Elutasítás: más már módosította ugyanazt a dobozt. A szerver állapota érvényesül, üzenet jelzi, nincs újraküldés.
  patchReply = () => Response.json({revision: sheet.revision + 1, patches: [foreign(mine, "Másé")], rejected: {nodes: [mine]}});
  let written = writes;
  await rename(mine, "Enyém");
  assert.ok(shown(mine).includes("Másé") && !shown(mine).includes("Enyém"), "az elutasított doboz a szerver állapotán: " + shown(mine));
  assert.ok(find(n => (n.text ?? "").includes("nem került mentésre")), "üzenet az elutasításról");
  await save();
  assert.equal(writes, written + 1, "az elutasított változtatás nem megy újra");
  // Lánc: más közben mást módosított; a válasz az ő különbségét és a sajátot is hozza, letöltés nélkül.
  patchReply = patch => {
    const first = foreign(other, "Közben");
    return Response.json({revision: sheet.revision + 1, saved: true, patches: [first, accept(patch)]});
  };
  await rename(mine, "Lánc");
  assert.ok(shown(other).includes("Közben") && shown(mine).includes("Lánc"), shown(other) + " / " + shown(mine));
  assert.equal(model(mine).text, "Lánc");
  // 412 (a napló nem ér vissza a kliens sorszámáig): pótlás, majd új különbség az új sorszámra.
  patchReply = () => {
    changesReply = {revision: sheet.revision + 1, patches: [foreign(other, "Pótolt")]};
    return new Response(null, {status: 412});
  };
  let count = patchBodies.length;
  await rename(mine, "Újra");
  changesReply = null;
  assert.equal(patchBodies.length, count + 2, "412 után újra megy");
  assert.equal(patchBodies.at(-1).base, patchBodies.at(-2).base + 1);
  assert.notEqual(patchBodies.at(-1).id, patchBodies.at(-2).id, "új különbség, új azonosító");
  assert.ok(model(mine).text === "Újra" && shown(other).includes("Pótolt"));
  // Elveszett válasz: a szerver alkalmazta, de a válasz nem ért ide. Ugyanaz megy újra, ugyanazzal az azonosítóval.
  patchReply = patch => {
    const own = accept(patch);
    patchReply = again => {
      assert.equal(again.id, patch.id, "az ismétlés azonosítója ugyanaz");
      return Response.json({revision: sheet.revision, patches: [own]});
    };
    throw new TypeError("fetch failed");
  };
  count = patchBodies.length;
  await rename(mine, "Elveszett");
  await new Promise(resolve => setTimeout(resolve, 1400)); await tick();
  assert.equal(patchBodies.length, count + 2, "az elveszett válasz után egyszer megy újra");
  assert.deepEqual(patchBodies.at(-1), patchBodies.at(-2), "ugyanaz a különbség");
  assert.equal(model(mine).text, "Elveszett");
  // Utána a mentés a szokott módon megy tovább, a szerver sorszámáról.
  await rename(mine, "Utána");
  sent = patchBodies.at(-1);
  assert.ok(sent.base === sheet.revision - 1 && sent.nodes.length === 1 && model(mine).text === "Utána", JSON.stringify(sent));
  assert.equal(sheetDownloads, downloads, "a teljes lap egyszer sem töltődött le");
  // A lapfájlt a szerveren kicserélték (a sorszám visszaesett): a mentés 412-t kap, a pótlás 410-et; a teljes lap
  // letöltése után a szerkesztő átáll a szerver lapjára, és a helyi változtatás egyszer, az új sorszámra megy fel
  // (2026-12-13: a Fedora-próbán egy nyitott szerkesztő 26-szor ismételte a 412-es mentést).
  const replaced = structuredClone(sheet);
  replaced.revision = 2;
  replaced.nodes.find(n => n.id === other).text = "Kicserélt lap";
  sheet = replaced;
  patchReply = () => new Response(null, {status: 412});
  count = patchBodies.length;
  await rename(mine, "Csere után");
  assert.equal(patchBodies.length, count + 2, "a csere után egy 412, majd egy sikeres mentés (nincs ismétlődő 412)");
  assert.equal(patchBodies.at(-1).base, 2, "az új mentés a kicserélt lap sorszámára megy");
  assert.equal(sheetDownloads, downloads + 1, "a teljes lap egyszer töltődött le");
  assert.ok(shown(other).includes("Kicserélt lap") && model(mine).text === "Csere után" && sheet.revision === 3, shown(other));
  toggle("Escape", true); await tick();
  checkpoint = structuredClone(sheet);
});
await step("Szinkronellenőrzés: a lap kódja, eltérésnél csendes újratöltés", async () => {
  // docs/szinkron-modositasok-plan.md, 8. fázis. (A szakasz a végén áll: a „két kódoló nem egyezik” eset az
  // ellenőrzést a munkamenetre kikapcsolja.)
  const me = {mine: true, id: "me", name: "admin", color: "#365bd6", node: null, viewing: false, away: false};
  const state = extra => Response.json({version: "s" + Math.random(), revision: sheet.revision, holds: 60, participants: [me], ...extra});
  const poll = async reply => { finishPoll(reply); for (let i = 0; i < 6; i++) await tick(); };
  const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
  // Kicserélt lap mentés nélkül (csak nézi): a jelenlét válaszában a szerver sorszáma kisebb a nyugtázottnál. Egyszer
  // még nem történik semmi (a válasz a saját mentés előtt is készülhetett), másodszorra a teljes lap letöltődik.
  {
    const target = sheet.nodes.find(n => n.kind !== "container" && n.text != null)?.id ?? sheet.nodes[0].id;
    const swapped = structuredClone(sheet);
    swapped.revision = 1;
    swapped.nodes.find(n => n.id === target).text = "Figyelve";
    sheet = swapped;
    const before = sheetDownloads;
    await poll(state());
    assert.equal(sheetDownloads, before, "egyetlen kisebb sorszámú válasz még nem tölt le");
    await poll(state());
    assert.equal(sheetDownloads, before + 1, "a második után a teljes lap letöltődik");
    assert.ok(text(box(target)).includes("Figyelve"), text(box(target)));
    checkpoint = structuredClone(sheet);
  }
  // Az ál-szerver lapjának kódja friss másolatból (a teszt helyben módosítja a lapot: a megjegyzett kód elavulna).
  const serverCode = () => sheetPrint(structuredClone(sheet)).code;
  toggle("Escape", true); await tick(); await save();
  // A kódok a háttérben, rövid szakaszokban készülnek el: az első lekérdezések még kód nélkül mehetnek.
  for (let i = 0; i < 8 && (i === 0 || pollBodies.at(-1)?.check?.revision !== sheet.revision); i++) { await poll(state()); await pause(60); }
  const first = pollBodies.at(-1).check;
  assert.ok(first, "a hosszú lekérdezés viszi a lap kódját");
  assert.deepEqual(first, {revision: sheet.revision, code: serverCode()}, "a nyugtázott lap sorszáma és kódja (a szerver lapjáéval egyezik)");
  // Egyezés: amíg a lap nem változik, nem megy újra.
  await poll(state({synced: {revision: sheet.revision, code: serverCode()}}));
  assert.equal(pollBodies.at(-1).check, undefined, "egyezés után ugyanarra a sorszámra nem megy kód");
  await poll(state({synced: {revision: sheet.revision, code: serverCode()}}));
  assert.equal(pollBodies.at(-1).check, undefined);
  // Eltérés: a szerver lapja ugyanannál a sorszámnál más (mintha itt egy különbség hibásan lett volna alkalmazva).
  const shown = () => graphic("outside").props.transform, before = shown(), downloads = sheetDownloads, writes = patchBodies.length;
  model("outside").position.x += 32;
  await poll(state({drift: sheet.revision}));
  await pause(30); await tick();
  assert.equal(sheetDownloads, downloads + 1, "eltérésnél a teljes lap egyszer letöltődik");
  assert.notEqual(shown(), before, "a doboz a szerver szerinti helyre került");
  assert.ok(shown().startsWith("translate(" + model("outside").position.x + " "), shown());
  const report = pollBodies.at(-1);
  assert.deepEqual(report.healed, {revision: sheet.revision, kind: "drift", nodes: ["outside"], edges: []}, "a következő kérés jelenti, mi tért el");
  assert.deepEqual(report.check, {revision: sheet.revision, code: serverCode()}, "és viszi az új kódot");
  await save();
  assert.equal(patchBodies.length, writes, "a javítás nem helyi módosítás: mentés nem indul");
  // A jelentés egyszer megy; egyezés után csend.
  await poll(state({synced: {revision: sheet.revision, code: serverCode()}}));
  assert.ok(!pollBodies.at(-1).healed && !pollBodies.at(-1).check);
  // Mentetlen helyi módosítás a javítás alatt megmarad: a doboz szövege helyben változik, közben eltérés jön egy másik dobozon.
  // (A helyi módosítás mentése után a sorszám nő: újra megy kód.)
  model("auto").position.y += 16;
  await poll(state({drift: sheet.revision}));
  await pause(30); await tick();
  assert.equal(pollBodies.at(-1).healed?.kind, "drift");
  assert.deepEqual(pollBodies.at(-1).healed.nodes, ["auto"]);
  // A két kódoló nem egyezik: az eltérés jelzése után a letöltött lap kódja ugyanaz → az ellenőrzés kikapcsol.
  await poll(state({synced: {revision: sheet.revision, code: serverCode()}}));
  const again = sheetDownloads;
  await poll(state({drift: sheet.revision}));
  await pause(30); await tick();
  assert.equal(sheetDownloads, again + 1);
  assert.deepEqual(pollBodies.at(-1).healed, {revision: sheet.revision, kind: "codec"}, "a változatlan kódú letöltés: a kódolók térnek el");
  assert.equal(pollBodies.at(-1).check, undefined, "az ellenőrzés a munkamenetre kikapcsolt");
  await poll(state({drift: sheet.revision}));
  await pause(30); await tick();
  assert.equal(sheetDownloads, again + 1, "kikapcsolva nincs több letöltés");
  assert.ok(!pollBodies.at(-1).check && !pollBodies.at(-1).healed);
});
passed("Passed editor gestures (" + stepCount() + " szakasz).");
