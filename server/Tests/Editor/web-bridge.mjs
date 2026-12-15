// A .web híd (Public/web-bridge.js) művelet-átvitele egy kis utánzott DOM-ban: mit küld a vezető oldala, és hogyan játssza
// le a követőé (docs/web-kovetes-prezentacio-nelkul-plan.md). Valódi böngészőt nem helyettesít.
import {readFileSync} from "node:fs";
import vm from "node:vm";
import {assert, passed} from "./soft-assert.mjs";

const source = readFileSync(new URL("../../Public/web-bridge.js", import.meta.url), "utf8");
const pause = ms => new Promise(resolve => setTimeout(resolve, ms));

function page({scripts = []} = {}) {
  const sent = [], log = [];
  class Event { constructor(type, init = {}) { Object.assign(this, {type, isTrusted: false, defaultPrevented: false}, init); } preventDefault() { this.defaultPrevented = true; } stopImmediatePropagation() {} }
  class MouseEvent extends Event {} class KeyboardEvent extends Event {} class FocusEvent extends Event {} class PointerEvent extends MouseEvent {}
  class Target {
    listeners = new Map();
    addEventListener(type, run) { this.listeners.set(type, [...this.listeners.get(type) ?? [], run]); }
    removeEventListener() {}
    emit(event) { for (const run of this.listeners.get(event.type) ?? []) run(event); }
  }
  class Element extends Target {
    constructor(id, name = "div", fields = {}) { super(); Object.assign(this, {id, localName: name, tagName: name.toUpperCase(), attributes: {}, isConnected: true, parentElement: null}, fields); }
    getAttribute(key) { return this.attributes[key] ?? null; }
    closest(selector) {
      const private_ = selector === "[data-tn-private]";
      return (private_ ? "data-tn-private" in this.attributes : selector.split(/,\s*/).some(part => part.replace(/\[.*/, "") === this.localName && (!part.includes("[href]") || this.pathname))) ? this : null;
    }
    contains(other) { return other === this; }
    appendChild() {}
    getBoundingClientRect() { return {left: 0, top: 0, width: 100, height: 100}; }
    dispatchEvent(event) { event.target = this; event.composedPath = () => [this]; log.push([this.id, event.type, event.key ?? event.value ?? ""]); windowTarget.emit(event); this.emit(event); return !event.defaultPrevented; }
  }
  class HTMLElement extends Element { focus() { log.push([this.id, "nativefocus", ""]); } click() { this.dispatchEvent(new MouseEvent("click", {bubbles: true})); } }
  class HTMLInputElement extends HTMLElement { #value = ""; type = "text"; get value() { return this.#value; } set value(next) { this.#value = next; } }
  class HTMLDialogElement extends HTMLElement { open = false; showModal() { this.open = true; } close() { this.open = false; } }
  class HTMLAnchorElement extends HTMLElement { hasAttribute(key) { return key in this.attributes; } }
  class HTMLFormElement extends HTMLElement { submit() { requests.push("submit " + this.id); } }
  class HTMLTextAreaElement extends HTMLElement {} class HTMLSelectElement extends HTMLElement {} class HTMLMediaElement extends HTMLElement {} class SVGElement extends Element {}
  const elements = new Map();
  const add = (Kind, id, name, fields, attributes = {}) => { const element = new Kind(id, name, fields); if (fields) Object.assign(element, fields); element.attributes = attributes; elements.set(id, element); return element; };
  const windowTarget = new Target(), parent = {postMessage: message => sent.push(message)};
  const documentElement = new Element("html", "html"), body = new Element("body", "body");
  const document = Object.assign(new Target(), {documentElement, body, head: body, title: "", readyState: "complete", scripts, baseURI: "http://localhost:8888/p/a.web/",
    activeElement: body, images: [], hasFocus: () => false, querySelector: selector => elements.get(selector.slice(1)) ?? null,
    querySelectorAll: selector => selector.startsWith("#") && elements.has(selector.slice(1)) ? [elements.get(selector.slice(1))] : [],
    elementFromPoint: () => null, elementsFromPoint: () => [], createElement: () => new Element("", "style"), getElementsByTagName: () => []});
  const requests = [];
  class XMLHttpRequest { open(method) { this.method = method; } send() { requests.push("xhr " + this.method); } }
  class WebSocket { send() { requests.push("ws"); } }
  const location = {pathname: "/p/a.web/", search: "", host: "localhost:8888", reload() {}, assign() {}};
  class Request {}
  const navigator = {sendBeacon: () => { requests.push("beacon"); return true; }};
  const context = {console, performance, URL, WeakMap, Event, MouseEvent, KeyboardEvent, FocusEvent, PointerEvent, Element, HTMLElement, HTMLInputElement, HTMLTextAreaElement, HTMLDialogElement, HTMLAnchorElement, HTMLFormElement,
    HTMLSelectElement, HTMLMediaElement, SVGElement, XMLHttpRequest, WebSocket, Request, navigator, document, location, parent, name: "", innerWidth: 100, innerHeight: 100, scrollX: 0, scrollY: 0,
    ResizeObserver: class { observe() {} disconnect() {} }, MutationObserver: class { observe() {} disconnect() {} },
    setTimeout, clearTimeout, setInterval, clearInterval, requestAnimationFrame: run => setTimeout(() => run(performance.now()), 16), cancelAnimationFrame: clearTimeout, getComputedStyle: () => ({}),
    fetch: (address, options) => { requests.push("fetch " + (options?.method ?? "GET")); return Promise.resolve({}); },
    confirm: () => { requests.push("confirm"); return true; }, open: address => { requests.push("open " + address); return {}; },
    addEventListener: (type, run) => windowTarget.addEventListener(type, run), removeEventListener() {}, scrollTo() {}};
  context.window = context;
  vm.runInContext(source, vm.createContext(context));
  const tell = message => windowTarget.emit({type: "message", source: parent, data: {tn: 1, ...message}});
  tell({type: "hello"});
  return {context, add, log, sent, requests, tell, HTMLInputElement, HTMLElement,
    acts: () => sent.filter(message => message.type === "act"),
    user(type, target, fields = {}) { const event = {type, target, isTrusted: true, defaultPrevented: false, detail: 1, clientX: 50, clientY: 50, preventDefault() { this.defaultPrevented = true; }, stopImmediatePropagation() {}, composedPath: () => [target], ...fields}; windowTarget.emit(event); return event; }};
}

{
  const own = page(), away = page({scripts: [{src: "https://cdn.example/x.js"}]});
  assert.deepStrictEqual([own, away].map(one => one.sent.find(message => message.type === "ready").outside), [false, true], "a külső szkript jelzése betöltéskor");
}

// --- A vezető oldala
{
  const lead = page(), field = lead.add(lead.HTMLInputElement, "nev", "input"), button = lead.add(lead.HTMLElement, "gomb", "button");
  const type = value => { field.value = value; lead.user("input", field); };
  type("x");
  await pause(20);
  assert.equal(lead.acts().length, 0, "nem vezető oldal nem küld");
  lead.tell({type: "lead", on: true, strict: true});
  type("a");
  await pause(20);
  type("ab"); type("abc");
  lead.user("click", button);
  assert.deepStrictEqual(lead.acts().map(act => [act.kind, act.selector, act.value]), [["input", "#nev", "a"], ["input", "#nev", "abc"], ["click", "#gomb", undefined]], "ritkított gépelés, az utolsó érték a kattintás előtt");
  assert.equal(lead.acts()[0].path, "/p/a.web/");
  type("abcd");
  lead.tell({type: "lead", on: false});
  assert.equal(lead.acts().at(-1).value, "abcd", "elengedéskor a függő érték elmegy");

  lead.tell({type: "lead", on: true, strict: true});
  const before = lead.acts().length;
  const secrets = [lead.add(lead.HTMLInputElement, "jelszo", "input", {type: "password"}), lead.add(lead.HTMLInputElement, "kartya", "input", {}, {autocomplete: "cc-number"}),
    lead.add(lead.HTMLInputElement, "kod", "input", {}, {autocomplete: "one-time-code"}), lead.add(lead.HTMLInputElement, "titok", "input", {}, {"data-tn-private": ""})];
  for (const secret of secrets) { secret.value = "titkos"; lead.user("input", secret); lead.user("keydown", secret, {key: "Enter", code: "Enter"}); lead.user("click", secret); }
  await pause(130);
  assert.equal(lead.acts().length, before, "védett mezőből semmi nem megy ki");

  const link = lead.add(lead.HTMLElement, "link", "a", {pathname: "/p/a.web/masik.html", search: "", host: "localhost:8888"});
  lead.user("click", link);
  await pause(10);
  assert.equal(lead.acts().length, before, "másik oldalra vivő link kattintása nem megy (a nav viszi)");
  lead.user("click", link).preventDefault();
  await pause(10);
  assert.equal(lead.acts().length, before + 1, "az oldal által kezelt link kattintása átmegy");

  const check = lead.add(lead.HTMLInputElement, "pipa", "input", {type: "checkbox"}), label = lead.add(lead.HTMLElement, "felirat", "label", {control: check});
  lead.user("click", label); lead.user("click", check); lead.user("input", check);
  await pause(130);
  assert.deepStrictEqual(lead.acts().slice(before + 1).map(act => act.selector), ["#felirat"], "a felirat kattintása egyszer megy át");

  // Belső görgethető elem: csak a felhasználó görgetése, ritkítva, a kattintás előtt az utolsó hellyel.
  const start = lead.acts().length, list = lead.add(lead.HTMLElement, "lista", "div", {scrollLeft: 0, scrollTop: 10});
  const scroll = top => { list.scrollTop = top; lead.user("scroll", list); };
  await pause(1050);
  scroll(20);
  await pause(120);
  assert.equal(lead.acts().length, start, "magától görgő elem nem megy át");
  lead.user("wheel", list, {deltaX: 0, deltaY: 5});
  scroll(30);
  await pause(10);
  scroll(40); scroll(55.4);
  lead.user("click", button);
  assert.deepStrictEqual(lead.acts().slice(start).map(act => [act.kind, ...(act.to ?? [])]), [["scroll", 0, 30], ["scroll", 0, 55], ["click"]], "görgetés: az utolsó hely a kattintás előtt");
}
{
  const lead = page(), field = lead.add(lead.HTMLInputElement, "jelszo", "input", {type: "password"});
  lead.tell({type: "lead", on: true});
  lead.user("keydown", field, {key: "Escape", code: "Escape"});
  assert.deepStrictEqual(lead.acts().map(act => [act.kind, act.key, act.selector]), [["key", "Escape", undefined]], "az Esc átmegy, a jelszómező nélkül");
  assert.ok(lead.sent.some(message => message.type === "escape"), "a vezető kilép");
}
{
  const outside = page({scripts: [{src: "https://cdn.example/x.js"}]}), button = outside.add(outside.HTMLElement, "gomb", "button");
  outside.tell({type: "lead", on: true, strict: true});
  outside.user("click", button);
  assert.equal(outside.acts().length, 0, "külső szkriptű oldal művelete előadás nélkül nem megy át");
  outside.tell({type: "lead", on: true});
  outside.user("click", button);
  assert.equal(outside.acts().length, 1, "előadásban igen");
}

// --- A követő oldala
{
  const follow = page(), field = follow.add(follow.HTMLInputElement, "nev", "input"), button = follow.add(follow.HTMLElement, "gomb", "button");
  button.addEventListener("click", () => {
    follow.context.fetch("/kuld", {method: "POST"}); follow.context.fetch("/olvas"); follow.context.navigator.sendBeacon("/jel");
    const request = new follow.context.XMLHttpRequest(); request.open("POST", "/kuld"); request.send();
    field.focus();
  });
  follow.tell({type: "freeze", on: true, pause: true});
  follow.tell({type: "replay", kind: "input", selector: "#nev", value: "Anna", checked: false});
  follow.tell({type: "replay", kind: "click", selector: "#gomb", point: [.5, .5]});
  await pause(30);
  assert.equal(follow.log.length, 0, "a szerkesztő mozdulata alatt a lejátszás vár");
  follow.tell({type: "freeze", on: true});
  await pause(40);
  assert.equal(field.value, "Anna");
  const order = follow.log.filter(([, type]) => ["input", "change", "click"].includes(type)).map(([id, type]) => id + " " + type);
  assert.deepStrictEqual(order, ["nev input", "nev change", "gomb click"], "sorrend; a change a szerkesztés végén");
  assert.deepStrictEqual(follow.requests, ["fetch GET"], "a lejátszott kattintás nem küld adatot");
  assert.equal(follow.log.some(([, type]) => type === "nativefocus"), false, "a lejátszás nem viszi el a fókuszt");
  assert.ok(follow.log.some(([id, type]) => id === "nev" && type === "focus"));
  assert.equal(follow.acts().length, 0, "a lejátszott művelet nem indul tovább");
  follow.tell({type: "replay", kind: "key", key: "Backspace", code: "Backspace", mods: [false, false, false, false]});
  await pause(20);
  assert.equal(follow.sent.some(message => message.type === "delete"), false, "lejátszott Backspace nem töröl dobozt");
  // Lejátszott Esc: a felugró ablakot zárja (a böngésző a szintetikus billentyűre nem teszi), a szerkesztőnek nem szól.
  const dialog = follow.add(follow.context.HTMLDialogElement, "ablak", "dialog");
  const escape = {type: "replay", kind: "key", key: "Escape", code: "Escape", mods: [false, false, false, false]};
  dialog.showModal();
  let hold = true;
  dialog.addEventListener("cancel", event => { if (hold) event.preventDefault(); });
  follow.tell(escape); await pause(20);
  assert.equal(dialog.open, true, "az oldal megállította a bezárást");
  hold = false;
  follow.tell(escape); await pause(20);
  assert.equal(dialog.open, false, "lejátszott Esc bezárja a felugró ablakot");
  assert.equal(follow.sent.some(message => message.type === "escape"), false, "lejátszott Esc nem lépteti ki a követőt");
  // Párbeszédablak, új lap, letöltés, űrlap: a lejátszás után a követőnél nem indul el; saját művelet után igen.
  const form = follow.add(follow.context.HTMLFormElement, "urlap", "form");
  const link = follow.add(follow.context.HTMLAnchorElement, "uj", "a", {target: "_blank"});
  const file = follow.add(follow.context.HTMLAnchorElement, "fajl", "a", {target: "", isConnected: false}, {download: ""});
  const submitEvent = () => new follow.context.Event("submit", {bubbles: true, cancelable: true});
  const quiet = follow.requests.length, linkEvent = new follow.context.MouseEvent("click");
  assert.deepStrictEqual([follow.context.confirm("Mehet?"), follow.context.open("/x")], [false, null], "lejátszás után nincs párbeszédablak és új lap");
  form.submit(); link.dispatchEvent(linkEvent);
  const logged = follow.log.length;
  file.click();
  assert.deepStrictEqual([follow.requests.length - quiet, form.dispatchEvent(submitEvent()), linkEvent.defaultPrevented, follow.log.slice(logged).some(([id]) => id === "fajl")],
    [0, false, true, false], "lejátszás után nincs űrlapküldés, új lapos link és letöltés");
  follow.user("pointerdown", button);
  form.submit();
  assert.deepStrictEqual([follow.context.confirm("Mehet?"), form.dispatchEvent(submitEvent()), follow.requests.at(-1), follow.requests.includes("submit urlap")], [true, true, "confirm", true], "saját művelet után minden megy");
  follow.context.fetch("/kuld", {method: "POST"});
  assert.equal(follow.requests.at(-1), "fetch POST", "saját művelet után a kérések mennek");
  // Saját fájl letöltése: a cím a kattintás idejére letöltési jelet kap, utána visszaáll; külső cím és sima link nem változik.
  const anchor = (id, href, attributes = {}) => {
    const one = follow.add(follow.context.HTMLAnchorElement, id, "a", {target: ""}, {href, ...attributes});
    let full = new URL(href, "http://localhost:8888/p/a.web/_tn-assets/public/a.web/").href;
    Object.defineProperty(one, "href", {get: () => full, set: value => { full = value; }});
    one.setAttribute = (key, value) => { one.attributes[key] = value; if (key === "href") full = new URL(value, "http://localhost:8888/p/a.web/_tn-assets/public/a.web/").href; };
    return one;
  };
  const own = anchor("sajat", "adat.csv", {download: "lista.csv"}), outer = anchor("kulso", "https://example.com/a.csv", {download: ""}), plain = anchor("sima", "adat.csv");
  for (const one of [own, outer, plain]) one.dispatchEvent(new follow.context.MouseEvent("click", {isTrusted: true}));
  assert.deepStrictEqual([own.href, outer.href, plain.href], ["http://localhost:8888/p/a.web/_tn-assets/public/a.web/adat.csv?_tn-download=lista.csv",
    "https://example.com/a.csv", "http://localhost:8888/p/a.web/_tn-assets/public/a.web/adat.csv"], "csak a saját fájl letöltése kap jelet");
  await pause(5);
  assert.equal(own.attributes.href, "adat.csv", "a kattintás után a cím visszaáll");
  // Belső görgetés: simítva a helyére áll, nagy ugrás azonnal.
  const list = follow.add(follow.HTMLElement, "lista", "div", {scrollLeft: 0, scrollTop: 0, clientWidth: 100, clientHeight: 100});
  list.scrollTo = ({left, top}) => { list.scrollLeft = left; list.scrollTop = top; };
  follow.tell({type: "replay", kind: "scroll", selector: "#lista", to: [0, 80]});
  await pause(180);
  assert.equal(list.scrollTop, 80);
  follow.tell({type: "replay", kind: "scroll", selector: "#lista", to: [0, 900]});
  await pause(10);
  assert.equal(list.scrollTop, 900, "nagy ugrás azonnal");
  // Később megjelenő elem: a lejátszás megvárja; ami nem jön meg, kimarad.
  follow.tell({type: "replay", kind: "click", selector: "#kesobb", point: [.5, .5]});
  await pause(120);
  follow.add(follow.HTMLElement, "kesobb", "button");
  await pause(150);
  assert.ok(follow.log.some(([id, type]) => id === "kesobb" && type === "click"), "a késve megjelenő elem megkapja");
}
passed("Passed web bridge (leading, following, privacy).");
process.exit(process.exitCode ?? 0);
