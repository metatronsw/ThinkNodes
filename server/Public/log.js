import {logCounts, watchLogProject} from "./log-badge.js?v=4";
import {sourceEditor} from "./source-editor.js?v=5";
import {attachSuggestions} from "./mention-suggest.js";
import {watchPageUpdates} from "./page-updates.js";

// Log oldal (/<projekt>/?log): hibakövető és üzenőfal. A lista az indexből jön (`/api/track/<p>`),
// változáskor csak a különbség (`?since=`); a változásról a log-badge.js WebSocketje szól, időzítő nincs.
// Útvonalak a címsor `#` része után: üres = lista, `12` = a 12-es ticket, `new` = új bejegyzés, `tag/x` = címke, `groups`.
const main = document.querySelector("#track");
const {project, csrf, back} = main.dataset;
const api = "/api/track/" + encodeURIComponent(project);
// A kulcs változott (2): a korábban mentett „Nyitott” alapszűrő ne rejtse el az alsó szekciót.
const prefsKey = "thinknodes:track-view-2";

const kinds = {bug: "Hiba", warning: "Figyelmeztetés", idea: "Ötlet", question: "Kérdés", note: "Megjegyzés", task: "Feladat"};
const statuses = {open: "Nyitott", progress: "Folyamatban", done: "Elvégezve", approved: "Jóváhagyva", inactive: "Inaktív"};
// Felhasználónként egy reakció (a szerver az újjal felváltja a régit).
const reactions = {like: "👍", dislike: "👎", heart: "❤️", laugh: "😄", wow: "😮", sad: "😢", party: "🎉", question: "❓", exclaim: "❗"};
// Változásnapló (Ticket.history): mezőnként a felirat; az értékek a felület nyelvén.
const historyLabels = {created: "létrehozta", title: "cím", text: "szöveg módosítva", kind: "típus", status: "állapot",
  important: "fontos", pinned: "rögzítés", due: "határidő", assignee: "felelős", recipients: "címzettek", trashed: "lomtárba tette",
  restored: "visszaállította", reaction: "reakció", comment: "hozzászólt", commentEdited: "hozzászólást szerkesztett", commentDeleted: "hozzászólást törölt"};

const defaults = {status: "all", kinds: [], important: false, unread: false, mine: false, sort: "updated", person: "", lowerOpen: true};
let view = {...defaults};
try { view = {...view, ...JSON.parse(localStorage.getItem(prefsKey) ?? "{}")}; } catch {}
const saveView = () => { try { localStorage.setItem(prefsKey, JSON.stringify(view)); } catch {} };

const data = {rev: -1, tickets: new Map(), rows: new Map(), unseen: new Set(), groups: [], members: [], people: {}, me: null,
  writable: false, manager: false, counts: {unseen: 0, direct: 0}};
let detail = null, tagView = null, problem = "", loading = true, query = "", searchIDs = null, limit = 100;
let editing = null; // {title, text} a ticket szerkesztésekor
let editingComment = null; // {id, text}
let composer = {kind: "note", title: "", text: "", recipients: [], assignee: "", due: "", important: false};
let commentDraft = "", groupDraft = null;

// MARK: Segédek

function element(tag, props = {}, children = []) {
  const el = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (key === "class") { if (value) el.className = value; }
    else if (key.startsWith("on")) el.addEventListener(key.slice(2), value);
    else if (key === "text") el.textContent = value;
    else if (key === "value") el.value = value;
    else if (key === "checked") el.checked = !!value;
    else if (value === true) el.setAttribute(key, "");
    else if (value !== false && value != null) el.setAttribute(key, value);
  }
  el.append(...children.filter(child => child != null && child !== false));
  return el;
}
// Ikonok és avatarok beágyazva: az icons.svg szimbólumai és az avatarok egyszer töltődnek le, utána a tartalmuk közvetlenül
// kerül az elembe. Külső `<use href>` hivatkozásnál a böngésző minden újrarajzoláskor egy pillanatra üresen rajzolta
// (villogás a ticketek váltásakor és élő frissítéskor).
const svgNS = "http://www.w3.org/2000/svg";
const sprites = new Map(), avatars = new Map();
const parseSVG = text => new DOMParser().parseFromString(text, "image/svg+xml");
async function loadSprites() {
  try {
    for (const symbol of parseSVG(await (await fetch("/icons.svg", {cache: "no-cache"})).text()).querySelectorAll("symbol"))
      sprites.set(symbol.id, {viewBox: symbol.getAttribute("viewBox") ?? "0 0 24 24", nodes: [...symbol.childNodes]});
  } catch {}
}
async function loadAvatars(numbers) {
  await Promise.all([...numbers].filter(number => Number.isInteger(number) && !avatars.has(number)).map(async number => {
    avatars.set(number, null);
    try { avatars.set(number, parseSVG(await (await fetch("/icons/avatar-" + number + ".svg")).text()).getElementById("a")); } catch {}
  }));
}
function svgElement(className, viewBox, content, fallback) {
  const svg = document.createElementNS(svgNS, "svg");
  svg.setAttribute("class", className);
  svg.setAttribute("viewBox", viewBox);
  svg.setAttribute("aria-hidden", "true");
  if (content) svg.append(...content.map(node => node.cloneNode(true)));
  else { const use = document.createElementNS(svgNS, "use"); use.setAttribute("href", fallback); svg.append(use); }
  return svg;
}
const icon = (name, className = "ui-icon") => svgElement(className, sprites.get(name)?.viewBox ?? "0 0 24 24", sprites.get(name)?.nodes, "/icons.svg#" + name);
function avatarIcon(number, color, photo) {
  // Google-profilkép (a szerver csak bejelentkezett nézőnek küldi, saját címről): kerek kép a színnel keretezve.
  if (typeof photo === "string" && /^\/avatar\/[A-Za-z0-9-]+\?v=\d+$/.test(photo)) {
    const image = element("img", {class: "track-avatar avatar-photo", src: photo, alt: "", decoding: "async"});
    if (color) image.style.setProperty("--avatar-ring", color);
    return image;
  }
  const svg = svgElement("track-avatar", "0 0 24 24", avatars.get(number) ? [avatars.get(number)] : null, "/icons/avatar-" + number + ".svg#a");
  if (color) svg.setAttribute("fill", color);
  return svg;
}
// A gombok ikonja a felirat szerint.
const buttonIcons = {"Elvégezve": "check", "Jóváhagyás": "approve", "Újranyitás": "undo", "Inaktív": "pause", "Fontos": "star",
  "Rögzítés felül": "pin", "Rögzítve": "pin", "Olvasatlan": "eye", "Szerkesztés": "edit", "Lomtárba": "trash", "Visszaállítás": "restore",
  "Végleges törlés": "trash", "Törlés": "trash", "Mégse": "close", "Mentés": "save", "Küldés": "send", "Közzététel": "send",
  "Új csoport": "plus", "Mind olvasott": "check", "Csoportok": "users", "Szűrők törlése": "close", "Továbbiak": "plus"};
const button = (label, onclick, props = {}) => element("button", {type: "button", class: "button", ...props, onclick},
  [buttonIcons[label] ? icon(buttonIcons[label]) : null, label]);
const when = value => new Date(value).toLocaleString("hu-HU", {year: "numeric", month: "short", day: "numeric", hour: "2-digit", minute: "2-digit"});
function ago(value) {
  const seconds = (Date.now() - new Date(value).getTime()) / 1000;
  if (seconds < 60) return "most";
  if (seconds < 3600) return Math.floor(seconds / 60) + " perce";
  if (seconds < 86400) return Math.floor(seconds / 3600) + " órája";
  if (seconds < 86400 * 7) return Math.floor(seconds / 86400) + " napja";
  return new Date(value).toLocaleDateString("hu-HU", {year: "numeric", month: "short", day: "numeric"});
}
const aiBadge = on => on ? element("span", {class: "ai-badge", title: "AI írta, a szerző nevében", text: "AI"}) : null;
function person(name, withName = true) {
  const info = data.people[name] ?? {avatar: 1, color: "#888888"};
  const label = element("span", {class: "track-person-name", text: name});
  label.style.color = info.color;
  return element("span", {class: "track-person", title: name}, [avatarIcon(info.avatar, info.color, info.photo), withName ? label : null]);
}
const sheetHref = link => {
  const parts = [project, ...(link.sheet ? link.sheet.split("/") : [])].map(encodeURIComponent).join("/");
  const params = new URLSearchParams();
  if (link.node) params.set("node", link.node);
  else if (link.x != null && link.y != null) { params.set("x", link.x); params.set("y", link.y); if (link.zoom) params.set("k", link.zoom); }
  // A cél mappa vagy lap: a `/open` cím dönti el (server/docs/url-plan.md); a nézet kulcsai (`node`, `x`, `y`, `k`) mennek tovább.
  params.set("path", parts);
  return "/open?" + params.toString().replaceAll("%2F", "/");
};
const myGroups = () => new Set(data.groups.filter(group => group.members.includes(data.me)).map(group => group.name));
function isDirect(ticket) {
  if (!data.me) return false;
  const names = new Set([...ticket.recipients, ...ticket.mentions, ticket.assignee].filter(Boolean));
  if (names.has(data.me)) return true;
  for (const group of myGroups()) if (names.has(group)) return true;
  return false;
}
const known = () => new Set([...data.members, ...data.groups.map(group => group.name)]);

// MARK: Kommunikáció

async function request(path = "", body) {
  const response = await fetch(api + path, body ? {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf},
    body: JSON.stringify(body)} : {cache: "no-store"});
  if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason || "A Log nem érhető el (" + response.status + ").");
  return response.json();
}

let refreshing = null, again = false;
async function refresh() {
  if (refreshing) { again = true; return refreshing; }
  refreshing = (async () => {
    try {
      const listing = await request(data.rev >= 0 ? "?since=" + data.rev : "");
      const snap = listing.snapshot;
      if (snap.full) { data.tickets.clear(); data.rows.clear(); }
      for (const ticket of snap.tickets) data.tickets.set(ticket.id, ticket);
      // A sorok kész HTML-je a szervertől (lásd row).
      for (const [id, html] of Object.entries(listing.rows ?? {})) data.rows.set(id, html);
      for (const id of snap.removed) { data.tickets.delete(id); data.rows.delete(id); }
      Object.assign(data, {rev: snap.rev, unseen: new Set(snap.unseen), groups: snap.groups, me: snap.me,
        writable: snap.writable, manager: snap.manager, admin: snap.admin, counts: snap.counts, members: listing.members,
        people: {...data.people, ...listing.people}});
      problem = "";
      await loadAvatars(new Set(Object.values(data.people).map(info => info.avatar)));
      if (detail && (data.tickets.get(detail.id)?.rev ?? -1) !== detail.rev) await loadDetail(detail.id, false);
      if (searchIDs && query) await runSearch(false);
    } catch (error) { problem = error.message; }
    loading = false;
    render();
  })();
  await refreshing;
  refreshing = null;
  if (again) { again = false; await refresh(); }
}

async function loadDetail(id, mark = true) {
  try {
    detail = await request("/ticket/" + encodeURIComponent(id));
    if (mark && data.me && data.unseen.has(id)) act({action: "seen", id}, false);
  } catch (error) { detail = null; problem = error.message; }
}

/// Művelet: a válasz ticketje frissíti a nézetet, a lista különbsége utána jön.
async function act(body, rerender = true) {
  try {
    const result = await request("", body);
    if (result.ticket && detail?.id === result.ticket.id) detail = result.ticket;
    problem = "";
    await refresh();
    return result;
  } catch (error) {
    problem = error.message;
    if (rerender) render();
    return null;
  }
}

let searchTimer = null;
async function runSearch(rerender = true) {
  const current = query.trim();
  if (!current) { searchIDs = null; if (rerender) render(); return; }
  try {
    const ids = await request("/search?q=" + encodeURIComponent(current) + (view.status === "trash" ? "&trash=true" : ""));
    if (current === query.trim()) searchIDs = new Set(ids);
  } catch (error) { problem = error.message; }
  if (rerender) render();
}

// MARK: Jelölések a szövegben

const linkPattern = /@(\/[^\s#@<>()[\]"'`\\]*)(?:#([a-z0-9-]+)|@(-?\d+(?:\.\d+)?,-?\d+(?:\.\d+)?(?:,\d+(?:\.\d+)?)?))?/y;
const tokenPattern = /(^|[^\p{L}\p{N}_\-./@:&#])([#@])/gu;

function decodeSheet(raw) {
  const parts = [];
  for (const segment of raw.split("/").filter(Boolean)) {
    let decoded;
    try { decoded = decodeURIComponent(segment); } catch { return null; }
    if (decoded === "." || decoded === "..") return null;
    parts.push(decoded);
  }
  return parts.join("/");
}

/// Egy szövegrész jelölései: linkek, címkék, ticketszámok, említések (TrackText.swift szabályai szerint).
function linkify(text) {
  const out = [];
  let last = 0;
  const names = known();
  tokenPattern.lastIndex = 0;
  for (let match; (match = tokenPattern.exec(text));) {
    const start = match.index + match[1].length, rest = start + 1;
    let node = null, end = rest;
    if (match[2] === "@" && text[rest] === "/") {
      linkPattern.lastIndex = start;
      const found = linkPattern.exec(text);
      if (found) {
        let path = found[1], length = found[0].length;
        if (!found[2] && !found[3]) { const trimmed = path.replace(/[.,;:!?]+$/, ""); length -= path.length - trimmed.length; path = trimmed || "/"; }
        const sheet = decodeSheet(path);
        if (sheet != null) {
          const [x, y, zoom] = found[3] ? found[3].split(",").map(Number) : [];
          const link = {sheet, node: found[2], x, y, zoom};
          end = start + length;
          node = element("a", {class: "track-sheet-link", href: sheetHref(link), title: "Munkalap: /" + sheet + (found[2] ? " · doboz" : found[3] ? " · pozíció" : "")},
            [text.slice(start, end)]);
        }
      }
    } else if (match[2] === "@") {
      const name = /^[A-Za-z0-9-]+/.exec(text.slice(rest))?.[0]?.replace(/-+$/, "");
      if (name && names.has(name)) {
        end = rest + name.length;
        node = element("span", {class: "track-mention" + (name === data.me || myGroups().has(name) ? " is-me" : ""), text: "@" + name});
      }
    } else {
      const number = /^\d+(?![\p{L}_])/u.exec(text.slice(rest))?.[0];
      const tag = number ? null : /^\p{L}[\p{L}\p{N}_-]*/u.exec(text.slice(rest))?.[0]?.replace(/[-_]+$/, "");
      if (number) {
        end = rest + number.length;
        node = element("a", {class: "track-ref", href: "#" + number, text: "#" + number});
      } else if (tag && tag.length <= 64) {
        end = rest + tag.length;
        node = element("a", {class: "track-tag", href: "#tag/" + encodeURIComponent(tag.toLowerCase()), text: "#" + tag});
      }
    }
    if (!node) continue;
    if (start > last) out.push(document.createTextNode(text.slice(last, start)));
    out.push(node);
    last = end;
    tokenPattern.lastIndex = end;
  }
  if (last < text.length) out.push(document.createTextNode(text.slice(last)));
  return out;
}

// GitHub-nézet (Rendering.swift githubMarkdownHTML): a szerver kötegben adja a HTML-t (táblázat,
// áthúzás, feladatlista, automatikus link, lábjegyzet, színezett kódblokk, nyers HTML nélkül), a sima sortörés új sor (mint a
// GitHub hozzászólásaiban). A kész HTML a forrás szerint tárolódik; amíg nem érkezik meg (vagy ha a kérés nem sikerül), a
// szöveg nyersen, a sortörésekkel látszik (más markdown-formázó nincs).
const rendered = new Map(), failed = new Set(), waiting = new Set();
let renderTimer = null;
function requestRendering(source) {
  if (failed.has(source) || waiting.has(source)) return;
  waiting.add(source);
  clearTimeout(renderTimer);
  renderTimer = setTimeout(async () => {
    const sources = [...waiting];
    waiting.clear();
    try {
      const response = await fetch("/api/text/github", {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf ?? ""},
        body: JSON.stringify({sources, breaks: true})});
      if (!response.ok) throw new Error(response.status);
      const {html} = await response.json();
      sources.forEach((source, index) => rendered.set(source, html[index] ?? ""));
      // Korlátos tár: a legrégebbi bejegyzések kiesnek.
      for (const key of rendered.keys()) { if (rendered.size <= 600) break; rendered.delete(key); }
      render();
    } catch {
      for (const source of sources) failed.add(source);
    }
  }, 0);
}

/// Markdown (nyers HTML nélkül), a jelölések kattinthatók; kódrészletben nincs jelölés.
function richText(source) {
  const box = element("div", {class: "track-text md-github"});
  if (!source) return box;
  if (rendered.has(source)) box.innerHTML = rendered.get(source);
  else {
    requestRendering(source);
    box.classList.add("plain-comment");
    box.textContent = source;
  }
  for (const a of box.querySelectorAll("a")) { a.target = "_blank"; a.rel = "noopener noreferrer"; }
  const walker = document.createTreeWalker(box, NodeFilter.SHOW_TEXT, {acceptNode: node =>
    node.parentElement.closest("code, pre, a") ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT});
  const nodes = [];
  while (walker.nextNode()) nodes.push(walker.currentNode);
  for (const node of nodes) {
    if (!/[#@]/.test(node.data)) continue;
    const parts = linkify(node.data);
    if (parts.length !== 1 || parts[0].nodeType !== Node.TEXT_NODE) node.replaceWith(...parts);
  }
  return box;
}

// MARK: Lista

function visible(ticket) {
  if (view.status === "trash") { if (!ticket.trashed) return false; }
  else {
    if (ticket.trashed) return false;
    if (view.status !== "all" && ticket.status !== view.status) return false;
  }
  if (view.kinds.length && !view.kinds.includes(ticket.kind)) return false;
  if (view.important && !ticket.important) return false;
  if (view.unread && !data.unseen.has(ticket.id)) return false;
  if (view.mine && !isDirect(ticket)) return false;
  if (view.person && ![ticket.author, ticket.assignee, ...ticket.recipients, ...ticket.mentions].includes(view.person)) return false;
  if (searchIDs && !searchIDs.has(ticket.id)) return false;
  return true;
}
function ordered(list) {
  const key = {
    updated: (a, b) => b.rev - a.rev,
    created: (a, b) => b.number - a.number,
    due: (a, b) => (a.due ?? "9999") < (b.due ?? "9999") ? -1 : (a.due ?? "9999") > (b.due ?? "9999") ? 1 : b.number - a.number,
  }[view.sort] ?? ((a, b) => b.rev - a.rev);
  return list.sort((a, b) => (view.status !== "trash" && a.pinned !== b.pinned) ? (a.pinned ? -1 : 1) : key(a, b));
}

// A kivonat a lista sorában: a Markdown kiemelő- és kódjelei nélkül.

function kindBadge(kind) { return element("span", {class: "track-kind kind-" + kind, text: kinds[kind] ?? kind}); }
function dueBadge(due, status) {
  if (!due) return null;
  const late = (status === "open" || status === "progress") && due < new Date().toISOString().slice(0, 10);
  return element("span", {class: "track-due" + (late ? " is-late" : ""), title: "Határidő", text: "⏱ " + due});
}

// Címzettek: a csoport 👥 jellel; a nekem (vagy a csoportomnak) szóló kiemelve.
function recipientList(names) {
  const groups = new Set(data.groups.map(group => group.name)), mine = myGroups();
  return names.map(name => element("span", {class: "track-mention" + (groups.has(name) ? " is-group" : "") + (name === data.me || mine.has(name) ? " is-me" : ""),
    title: groups.has(name) ? "Csoport: " + (data.groups.find(group => group.name === name)?.members.join(", ") || "—") : null,
    text: (groups.has(name) ? "👥 " : "") + name}));
}

// Egy ticket sora a listában. A sort a szerver készíti (TrackRoutes.swift trackRowHTML – ugyanezt írja az oldaltérkép is
// az oldalba): itt csak az kerül rá, ami a lap életében változik – az olvasatlan jele, a kijelölés, az eltelt idő –,
// és a nevek színe (a stílus-attribútum tiltott, ezért szkript teszi rá).
// Tartós tárolók (a listák és az oszlopok): újrarajzoláskor ugyanaz az elem marad a helyén, és csak a gyerekei igazodnak
// (`sync`). Ha a tároló minden kirajzoláskor új volt, a megőrzött sorok is kikerültek az oldalból és visszakerültek
// (saját rajzolási rétegük újra készült): élő frissítéskor minden kártya villant, egyetlen változott ticket miatt is.
const containers = new Map();
function kept(name, tag, props) {
  let el = containers.get(name);
  if (!el) containers.set(name, el = element(tag, props));
  return el;
}
// A szülő gyerekei a megadott sorrendben: ami a helyén van, nem mozdul; a fölösleg kikerül, az új / áthelyezett beszúródik.
function sync(parent, nodes) {
  const list = nodes.filter(node => node != null && node !== false).map(node => typeof node === "string" ? document.createTextNode(node) : node);
  const wanted = new Set(list);
  for (const child of [...parent.childNodes]) if (!wanted.has(child)) child.remove();
  let cursor = parent.firstChild;
  for (const node of list) {
    if (node === cursor) { cursor = cursor.nextSibling; continue; }
    parent.insertBefore(node, cursor);
  }
  return parent;
}

// A kész sorok elemei azonosítónként megőrizve: ha a sor HTML-je, az olvasatlansága és a kijelölése nem változott, ugyanaz a
// DOM-elem kerül vissza (újrarajzoláskor nem cserélődik, így az avatarok és a nevek nem villannak fel). Az avatar a
// betöltött jelből beágyazva (avatarIcon), nem külső `<use>` hivatkozással, amely minden új elemnél újra feloldódik.
const rowCache = new Map();
function row(ticket, rows = data.rows) {
  const html = rows.get(ticket.id) ?? "";
  const unseenNow = data.unseen.has(ticket.id), selectedNow = detail?.id === ticket.id && route().name === "ticket";
  const key = html + "|" + unseenNow + "|" + selectedNow;
  const cached = rowCache.get(ticket.id);
  // A relatív idő („5 perce”) a megtartott soron frissül, az elem nem cserélődik.
  if (cached?.key === key && html) {
    const time = cached.item.querySelector("time"), text = time ? ago(time.dateTime) : "";
    if (time && time.textContent !== text) time.textContent = text;
    return cached.item;
  }
  const template = document.createElement("template");
  template.innerHTML = html;
  const item = template.content.firstElementChild;
  if (item) {
    for (const svg of item.querySelectorAll("svg.track-avatar")) {
      const number = Number(/avatar-(\d+)/.exec(svg.querySelector("use")?.getAttribute("href") ?? "")?.[1]);
      if (number && avatars.get(number)) svg.replaceWith(avatarIcon(number, svg.getAttribute("fill")));
    }
    rowCache.set(ticket.id, {key, item});
  }
  if (!item) return element("li", {class: "track-row kind-" + ticket.kind}, [element("a", {class: "track-row-link", href: "#" + ticket.number, text: "#" + ticket.number + " " + ticket.title})]);
  const unseen = data.unseen.has(ticket.id), selected = detail?.id === ticket.id && route().name === "ticket";
  item.classList.toggle("is-unseen", unseen);
  item.classList.toggle("is-read", !unseen);
  item.classList.toggle("is-selected", selected);
  if (selected) item.setAttribute("aria-current", "true");
  // Az olvasatlan jele a bal oszlop végén (a szerver jelzőjével azonos felépítés: TrackRoutes.swift trackFlag).
  const side = item.querySelector(".track-side"), eye = side?.querySelector(".flag-unseen");
  if (unseen && side && !eye) side.insertAdjacentHTML("beforeend", '<span class="track-flag flag-unseen" role="img" title="Olvasatlan" aria-label="Olvasatlan">'
    + '<svg class="ui-icon" aria-hidden="true" viewBox="0 0 24 24"><use href="/icons.svg#eye"/></svg></span>');
  else if (!unseen) eye?.remove();
  for (const name of item.querySelectorAll(".track-person-name[data-color]")) name.style.color = name.dataset.color;
  const time = item.querySelector("time");
  if (time) time.textContent = ago(time.dateTime);
  return item;
}

function filterBar() {
  const search = element("input", {type: "search", class: "track-search", placeholder: "Keresés (cím, szöveg, hozzászólás, #szám)", value: query,
    "aria-label": "Keresés", "data-focus": "search"});
  search.addEventListener("input", () => {
    query = search.value;
    clearTimeout(searchTimer);
    searchTimer = setTimeout(runSearch, 250);
  });
  const select = (key, options, label) => {
    const el = element("select", {"aria-label": label, "data-focus": key}, Object.entries(options).map(([value, text]) =>
      element("option", {value, text, selected: view[key] === value})));
    el.addEventListener("change", () => { view[key] = el.value; limit = 100; saveView(); if (key === "status" && query) runSearch(); else render(); });
    return el;
  };
  const toggle = (key, label) => {
    const box = element("input", {type: "checkbox", checked: view[key]});
    box.addEventListener("change", () => { view[key] = box.checked; limit = 100; saveView(); render(); });
    return element("label", {class: "track-toggle"}, [box, " " + label]);
  };
  const kindChips = element("div", {class: "track-chips", role: "group", "aria-label": "Típus"}, Object.entries(kinds).map(([kind, label]) =>
    element("button", {type: "button", class: "track-chip kind-" + kind, "aria-pressed": String(view.kinds.includes(kind)), text: label,
      onclick: () => { view.kinds = view.kinds.includes(kind) ? view.kinds.filter(k => k !== kind) : [...view.kinds, kind]; saveView(); render(); }})));
  const people = {"": "Mindenki", ...Object.fromEntries([...new Set([...data.members, ...data.groups.map(g => g.name)])].sort().map(n => [n, n]))};
  // Az állapot és a rendezés választói ikonos gombsorok (egyszerre egy nyomott gomb); a csoport neve kis felirat előttük.
  const choice = (key, label, options) => {
    const buttons = options.map(([value, text, symbol]) => element("button", {type: "button", class: "button small track-choice",
      "aria-pressed": String(view[key] === value), "data-focus": key + "-" + value,
      onclick: () => { if (view[key] === value) return; view[key] = value; limit = 100; saveView(); if (key === "status" && query) runSearch(); else render(); }},
      [icon(symbol), text]));
    return element("div", {class: "track-filter-group"}, [element("span", {class: "track-filter-label", text: label}),
      element("div", {class: "track-choices", role: "group", "aria-label": label}, buttons)]);
  };
  const cleared = JSON.stringify({...view, lowerOpen: true}) !== JSON.stringify({...defaults}) || query;
  return element("div", {class: "track-filters panel"}, [
    element("div", {class: "track-filter-row track-filter-top"}, [search, select("person", people, "Személy vagy csoport")]),
    choice("status", "Állapot", [["all", "Mind", "list"], ["open", "Nyitott", "play"], ["progress", "Folyamatban", "clock"], ["done", "Elvégezve", "check"],
      ["approved", "Jóváhagyva", "approve"], ["inactive", "Inaktív", "pause"], ["trash", "Lomtár", "trash"]]),
    choice("sort", "Rendezés", [["updated", "Legutóbb módosított", "edit"], ["created", "Legújabb", "plus"], ["due", "Határidő szerint", "clock"]]),
    element("div", {class: "track-filter-group"}, [element("span", {class: "track-filter-label", text: "Típus"}), kindChips]),
    element("div", {class: "track-filter-row track-filter-toggles"}, [toggle("mine", "Nekem szól"), toggle("unread", "Olvasatlan"), toggle("important", "Fontos"),
      cleared ? button("Szűrők törlése", () => {
        view = {...defaults, lowerOpen: view.lowerOpen}; query = ""; searchIDs = null; saveView(); render();
      }, {class: "button small track-clear"}) : null]),
  ]);
}

// Alsó szekció: a jóváhagyott és az inaktív ticketek (minden típus), valamint az olvasott megjegyzések; fölül minden más.
const isLower = ticket => ticket.status === "approved" || ticket.status === "inactive" || (ticket.kind === "note" && !data.unseen.has(ticket.id));

function listView() {
  const list = ordered([...data.tickets.values()].filter(visible));
  const sections = view.status === "trash" ? [list, []] : [list.filter(ticket => !isLower(ticket)), list.filter(isLower)];
  const upper = sections[0].slice(0, limit), lower = view.lowerOpen ? sections[1].slice(0, Math.max(0, limit - upper.length)) : [];
  const hidden = sections[0].length - upper.length + (view.lowerOpen ? sections[1].length - lower.length : 0);
  const empty = element("li", {class: "muted track-empty", text: loading ? "" : "Nincs megjeleníthető bejegyzés."});
  return [
    filterBar(),
    element("p", {class: "muted track-summary", text: loading ? "Betöltés…"
      : (list.length - hidden) + " látható · összesen " + [...data.tickets.values()].filter(ticket => !ticket.trashed).length + " bejegyzés"
        + (list.length - hidden < list.length ? " (a szűrésnek " + list.length + " felel meg)" : "")}),
    sync(kept("list", "ol", {class: "track-list"}), upper.length ? upper.map(ticket => row(ticket)) : (sections[1].length ? [] : [empty])),
    sections[1].length ? element("div", {class: "track-divider"}, [
      element("button", {type: "button", class: "track-divider-toggle", "aria-expanded": String(view.lowerOpen),
        onclick: () => { view.lowerOpen = !view.lowerOpen; saveView(); render(); }},
        [(view.lowerOpen ? "▾ " : "▸ ") + "Lezárt és olvasott (" + sections[1].length + ")"]),
    ]) : null,
    lower.length ? sync(kept("lower", "ol", {class: "track-list track-list-lower"}), lower.map(ticket => row(ticket))) : null,
    hidden > 0 ? button("Továbbiak", () => { limit += 100; render(); }, {class: "button track-more"}) : null,
  ];
}

// MARK: Új bejegyzés

// Címzettválasztó: külön a csoportok és a felhasználók.
function recipientPicker(selected, onchange) {
  const option = (name, group) => {
    const box = element("input", {type: "checkbox", checked: selected.includes(name)});
    box.addEventListener("change", () => onchange(box.checked ? [...selected, name] : selected.filter(item => item !== name)));
    return element("label", {class: "track-recipient" + (group ? " is-group" : "")}, [box, " ", group ? "👥 " + name : name]);
  };
  if (!data.groups.length && !data.members.length) return element("p", {class: "muted", text: "Nincs megszólítható tag."});
  return element("div", {class: "track-recipient-picker", role: "group", "aria-label": "Címzettek"}, [
    data.groups.length ? element("div", {class: "track-recipient-section"}, [element("span", {class: "track-recipient-label", text: "Csoportok"}),
      element("div", {class: "track-recipients"}, data.groups.map(group => option(group.name, true)))]) : null,
    data.members.length ? element("div", {class: "track-recipient-section"}, [element("span", {class: "track-recipient-label", text: "Felhasználók"}),
      element("div", {class: "track-recipients"}, data.members.map(name => option(name, false)))]) : null,
  ]);
}
function memberSelect(value, onchange, label) {
  const el = element("select", {"aria-label": label}, [element("option", {value: "", text: "—"}),
    ...data.members.map(name => element("option", {value: name, text: name, selected: value === name}))]);
  el.addEventListener("change", () => onchange(el.value));
  return el;
}
function kindSelect(value, onchange) {
  const el = element("select", {"aria-label": "Típus"}, Object.entries(kinds).map(([kind, label]) => element("option", {value: kind, text: label, selected: value === kind})));
  el.addEventListener("change", () => onchange(el.value));
  return el;
}
// Javaslatlista a szövegmezőkhöz (mention-suggest.js): `@` a tagok és csoportok, `#` a Log címkéi, `@/` a projekt lapjai
// és mappái (a tallózón át, /api/browse – csak amit a felhasználó olvashat).
const browsed = new Map();
async function browseFolder(folder) {
  if (!browsed.has(folder)) browsed.set(folder, fetch("/api/browse/" + [project, ...folder.split("/").filter(Boolean)].map(encodeURIComponent).join("/"), {cache: "no-store"})
    .then(response => response.ok ? response.json() : {entries: []})
    .then(listing => (listing.entries ?? []).filter(entry => entry.kind === "sheet" || entry.kind === "folder").map(entry => ({name: entry.name, folder: entry.kind === "folder"})))
    .catch(() => { browsed.delete(folder); return []; }));
  return browsed.get(folder);
}
const suggest = editor => attachSuggestions(editor, {
  people: () => [...data.members, ...data.groups.map(group => group.name)],
  tags: () => [...data.tickets.values()].flatMap(ticket => ticket.tags ?? []),
  sheets: browseFolder,
});
const hint = () => element("p", {class: "muted track-hint", text: "Markdown. Jelölések: #címke, @név vagy @csoport, @/lap/allap, @/lap#doboz, @/lap@x,y, #12 (ticket)."});

function composerView() {
  // A cím kötelező: üresen nem lehet továbblépni (Enter) és közzétenni. Enter a címben: a Leírás következik.
  const title = element("input", {class: "track-title-input", maxlength: "128", placeholder: "Cím", value: composer.title, "aria-label": "Cím", "data-focus": "new-title", required: true});
  // Markdown forrásszerkesztő (Public/source-editor.js): színezett, egyenközű nyers szöveg, egy rétegben.
  const text = sourceEditor({rows: 8, maxLength: 20000, placeholder: "Leírás", label: "Leírás", key: "new-text"});
  suggest(text);
  title.addEventListener("input", () => { composer.title = title.value; publish.disabled = !composer.title.trim(); });
  title.addEventListener("keydown", event => {
    if (event.key !== "Enter" || event.isComposing) return;
    event.preventDefault();
    if (composer.title.trim()) text.focus();
  });
  text.value = composer.text;
  text.addEventListener("input", () => { composer.text = text.value; });
  const due = element("input", {type: "date", value: composer.due, "aria-label": "Határidő"});
  due.addEventListener("change", () => { composer.due = due.value; });
  const important = element("input", {type: "checkbox", checked: composer.important});
  important.addEventListener("change", () => { composer.important = important.checked; });
  const submit = async () => {
    if (!composer.title.trim()) { title.focus(); return; }
    const result = await act({action: "create", kind: composer.kind, title: composer.title, text: composer.text, recipients: composer.recipients,
      assignee: composer.assignee, due: composer.due, important: composer.important});
    if (result?.ticket) {
      composer = {kind: "note", title: "", text: "", recipients: [], assignee: "", due: "", important: false};
      location.hash = "#" + result.ticket.number;
    }
  };
  text.addEventListener("keydown", event => { if (event.key === "Enter" && (event.metaKey || event.ctrlKey)) submit(); });
  const publish = button("Közzététel", submit, {class: "button primary", disabled: !composer.title.trim()});
  return [element("section", {class: "panel track-composer"}, [
    element("h2", {text: "Új bejegyzés"}),
    element("div", {class: "track-form-row"}, [kindSelect(composer.kind, kind => { composer.kind = kind; render(); }), title]),
    text, hint(),
    element("h3", {text: "Címzettek"}), recipientPicker(composer.recipients, list => { composer.recipients = list; render(); }),
    element("div", {class: "track-form-row"}, [
      element("label", {}, ["Felelős ", memberSelect(composer.assignee, name => { composer.assignee = name; }, "Felelős")]),
      element("label", {}, ["Határidő ", due]),
      element("label", {class: "track-toggle"}, [important, " Fontos"]),
    ]),
    element("div", {class: "track-actions"}, [button("Mégse", () => { location.hash = ""; }), publish]),
  ])];
}

// MARK: Részletek

// A saját ticketre és hozzászólásra nem lehet reagálni (a szerver is elutasítja): ott csak a meglévő reakciók látszanak.
function reactionBar(reactionsOf, commentID, author) {
  const entries = Object.entries(reactions);
  const own = author === data.me, can = data.writable && !own;
  return element("div", {class: "track-reactions"}, entries.map(([key, symbol]) => {
    const names = reactionsOf?.[key] ?? [];
    if (!names.length && !can) return null;
    const mine = names.includes(data.me);
    return element("button", {type: "button", class: "track-reaction" + (names.length ? "" : " is-empty"), "aria-pressed": String(mine),
      disabled: !can, title: names.length ? names.join(", ") : own ? "A saját bejegyzésedre nem reagálhatsz" : "Reakció", text: symbol + (names.length ? " " + names.length : ""),
      onclick: () => act({action: "react", id: detail.id, commentID, reaction: key, value: !mine})});
  }));
}

function metaEditor(ticket) {
  const can = data.writable && !ticket.trashed;
  const status = element("select", {"aria-label": "Állapot", disabled: !can}, Object.entries(statuses).map(([value, text]) =>
    element("option", {value, text, selected: ticket.status === value})));
  status.addEventListener("change", () => act({action: "update", id: ticket.id, status: status.value}));
  const kind = kindSelect(ticket.kind, value => act({action: "update", id: ticket.id, kind: value}));
  kind.disabled = !can;
  const due = element("input", {type: "date", value: ticket.due ?? "", disabled: !can, "aria-label": "Határidő"});
  due.addEventListener("change", () => act({action: "update", id: ticket.id, due: due.value}));
  const assignee = memberSelect(ticket.assignee ?? "", value => act({action: "update", id: ticket.id, assignee: value}), "Felelős");
  assignee.disabled = !can;
  const recipients = can ? element("details", {class: "track-recipient-edit"}, [element("summary", {text: "Címzettek módosítása"}),
    recipientPicker(ticket.recipients, list => act({action: "update", id: ticket.id, recipients: list}))]) : null;
  // A műveletgombok (állapot, jelölés, kezelés) a ticket kártyája alatt, ennek a szekciónak az elején.
  return element("div", {class: "track-meta panel"}, [
    detailActions(ticket),
    element("div", {class: "track-form-row"}, [
      element("label", {}, ["Típus ", kind]), element("label", {}, ["Állapot ", status]),
      element("label", {}, ["Felelős ", assignee]), element("label", {}, ["Határidő ", due]),
    ]),
    element("div", {class: "track-recipient-list"}, ["Címzettek: ",
      ...(ticket.recipients.length ? recipientList(ticket.recipients) : [element("span", {class: "muted", text: "—"})])]),
    recipients,
  ]);
}

function detailActions(ticket) {
  const can = data.writable, personal = !!data.me;
  const author = ticket.author === data.me || data.manager;
  // Lomtárba tenni (és visszaállítani) csak a ticket szerzője és az admin tudja; másnak a gomb meg sem jelenik.
  const trasher = ticket.author === data.me || data.admin;
  if (ticket.trashed) return element("div", {class: "track-actions track-detail-actions"}, [
    can && trasher ? button("Visszaállítás", () => act({action: "restore", id: ticket.id})) : null,
    data.manager ? button("Végleges törlés", () => {
      if (confirm("Véglegesen törlöd a #" + ticket.number + " bejegyzést? Nem vonható vissza.")) act({action: "purge", id: ticket.id}).then(r => { if (r) location.hash = ""; });
    }, {class: "button danger"}) : null,
  ]);
  // Három csoport, balról jobbra: az állapot (a fő lépés kiemelve), a jelölések (be / ki kapcsolók), és jobbra a
  // kezelés (szerkesztés, lomtárba). Üres csoport nem jelenik meg.
  const group = (label, items) => items.some(Boolean) ? element("div", {class: "track-action-group", role: "group", "aria-label": label}, items) : null;
  const groups = [
    // Állapotgombok, minden típusra ugyanígy: nyitott → (folyamatban →) elvégezve → jóváhagyva (a szerző, a tulajdonos
    // vagy az admin); bármelyikből újranyitható. Folyamatban: valaki (ember vagy AI) felvette, de még nincs kész.
    group("Állapot", [
      can && ticket.status === "open" ? button("Folyamatban", () => act({action: "update", id: ticket.id, status: "progress"})) : null,
      can && (ticket.status === "open" || ticket.status === "progress") ? button("Elvégezve", () => act({action: "update", id: ticket.id, status: "done"}), {class: "button primary"}) : null,
      can && author && ticket.status === "done" ? button("Jóváhagyás", () => act({action: "update", id: ticket.id, status: "approved"}), {class: "button primary"}) : null,
      can && ticket.status === "progress" ? button("Vissza nyitottra", () => act({action: "update", id: ticket.id, status: "open"})) : null,
      can && ticket.status !== "open" && ticket.status !== "progress" ? button("Újranyitás", () => act({action: "update", id: ticket.id, status: "open"})) : null,
      can && ticket.status === "open" ? button("Inaktív", () => act({action: "update", id: ticket.id, status: "inactive"})) : null,
    ]),
    group("Jelölés", [
      can ? button("Fontos", () => act({action: "update", id: ticket.id, important: !ticket.important}), {"aria-pressed": String(ticket.important)}) : null,
      can ? button(ticket.pinned ? "Rögzítve" : "Rögzítés felül", () => act({action: "update", id: ticket.id, pinned: !ticket.pinned}), {"aria-pressed": String(ticket.pinned)}) : null,
      personal ? button("Olvasatlan", () => act({action: "unread", id: ticket.id}).then(() => { location.hash = ""; })) : null,
    ]),
    element("span", {class: "track-spacer"}),
    group("Kezelés", [
      can && author && !editing ? button("Szerkesztés", () => { editing = {title: ticket.title, text: ticket.text}; render(); }) : null,
      can && trasher ? button("Lomtárba", () => { if (confirm("Lomtárba teszed a #" + ticket.number + " bejegyzést?")) act({action: "trash", id: ticket.id}); }, {class: "button danger"}) : null,
    ]),
  ];
  // Gomb nélkül (pl. csak olvasó tag) nincs gombsor.
  return groups.some(group => group && !group.classList.contains("track-spacer"))
    ? element("div", {class: "track-actions track-detail-actions"}, groups) : null;
}

function commentView(ticket, comment) {
  const mine = comment.author === data.me;
  const head = element("div", {class: "track-comment-head"}, [person(comment.author), aiBadge(comment.ai),
    element("time", {datetime: comment.created, title: when(comment.created), text: ago(comment.created)}),
    comment.edited ? element("span", {class: "muted", title: when(comment.edited), text: "(szerkesztve)"}) : null,
    data.writable && !ticket.trashed && mine && editingComment?.id !== comment.id
      ? button("Szerkesztés", () => { editingComment = {id: comment.id, text: comment.text}; render(); }, {class: "button track-small"}) : null,
    data.writable && !ticket.trashed && (mine || data.manager)
      ? button("Törlés", () => { if (confirm("Törlöd a hozzászólást?")) act({action: "deleteComment", id: ticket.id, commentID: comment.id}); }, {class: "button track-small danger"}) : null,
  ]);
  let body;
  if (editingComment?.id === comment.id) {
    const area = sourceEditor({rows: 4, maxLength: 10000, label: "Hozzászólás szerkesztése", key: "comment-edit"});
    suggest(area);
    area.value = editingComment.text;
    area.addEventListener("input", () => { editingComment.text = area.value; });
    body = element("div", {}, [area, element("div", {class: "track-actions"}, [
      button("Mégse", () => { editingComment = null; render(); }),
      button("Mentés", async () => { const text = editingComment.text; if (await act({action: "editComment", id: ticket.id, commentID: comment.id, comment: text})) { editingComment = null; render(); } }, {class: "button primary"}),
    ])]);
  } else body = richText(comment.text);
  return element("li", {class: "track-comment"}, [head, body, ticket.trashed ? null : reactionBar(comment.reactions, comment.id, comment.author)]);
}

function detailView() {
  const ticket = detail;
  if (!ticket) return [element("p", {class: "muted", text: loading ? "Betöltés…" : "A bejegyzés nem található."})];
  const unseen = data.unseen.has(ticket.id);
  let header;
  if (editing) {
    const title = element("input", {class: "track-title-input", maxlength: "128", value: editing.title, "aria-label": "Cím", "data-focus": "edit-title"});
    title.addEventListener("input", () => { editing.title = title.value; });
    const text = sourceEditor({rows: 10, maxLength: 20000, label: "Leírás", key: "edit-text"});
    suggest(text);
    text.value = editing.text;
    text.addEventListener("input", () => { editing.text = text.value; });
    header = element("div", {class: "track-edit"}, [title, text, hint(), element("div", {class: "track-actions"}, [
      button("Mégse", () => { editing = null; render(); }),
      button("Mentés", async () => { if (await act({action: "update", id: ticket.id, title: editing.title, text: editing.text})) { editing = null; render(); } }, {class: "button primary"}),
    ])]);
  } else header = richText(ticket.text);
  const composerArea = data.writable && !ticket.trashed ? (() => {
    const area = sourceEditor({rows: 3, maxLength: 10000, placeholder: "Hozzászólás… (Ctrl/⌘+Enter: küldés)", label: "Hozzászólás", key: "comment"});
    suggest(area);
    area.value = commentDraft;
    area.addEventListener("input", () => { commentDraft = area.value; });
    const send = async () => {
      if (!commentDraft.trim()) return;
      const text = commentDraft;
      if (await act({action: "comment", id: ticket.id, comment: text})) { commentDraft = ""; render(); }
    };
    area.addEventListener("keydown", event => { if (event.key === "Enter" && (event.metaKey || event.ctrlKey)) send(); });
    return element("div", {class: "track-comment-composer"}, [area, element("div", {class: "track-actions"}, [button("Küldés", send, {class: "button primary"})])]);
  })() : null;
  return [element("article", {class: "track-detail panel kind-" + ticket.kind + (unseen ? " is-unseen" : "") + (ticket.important ? " is-important" : "")}, [
    element("div", {class: "track-detail-head"}, [
      ticket.pinned ? element("span", {class: "track-pin", title: "Rögzítve", text: "📌"}) : null,
      ticket.important ? element("span", {class: "track-important", title: "Fontos", text: "★"}) : null,
      element("span", {class: "track-number", text: ticket.number + "."}),
      element("h2", {class: ticket.important ? "is-important" : null, text: ticket.title}),
      element("span", {class: "track-status status-" + ticket.status, text: ticket.trashed ? "Lomtárban" : statuses[ticket.status]}),
      kindBadge(ticket.kind),
    ]),
    header,
    // Alul, mint a lista kis kártyáján: balra az adatok (szerző, idő, határidő), jobbra a reakciók.
    element("footer", {class: "track-detail-foot"}, [
      element("div", {class: "track-row-meta"}, [person(ticket.author), aiBadge(ticket.ai), element("time", {datetime: ticket.created, title: when(ticket.created), text: when(ticket.created)}),
        dueBadge(ticket.due, ticket.status)]),
      ticket.trashed ? null : reactionBar(ticket.reactions, undefined, ticket.author),
    ]),
  ]),
  metaEditor(ticket),
  element("section", {class: "track-discussion"}, [
    element("h3", {text: ticket.comments.length ? ticket.comments.length + " hozzászólás" : "Hozzászólások"}),
    element("ol", {class: "track-comments-list"}, ticket.comments.map(comment => commentView(ticket, comment))),
    composerArea,
  ]),
  changeLog(ticket),
  ];
}

// Változásnapló a hozzászólások alatt: ki, mikor, mit (automatikus, nem törölhető). Csak a végleges változások: a szerver
// a felhasználó változásait a ticket elhagyásakor (leaveTicket) vonja össze és írja be. A legutóbbi 5 látszik, a többi lenyitható.
let changeLogOpen = false;
function historyValue(field, value) {
  if (value == null || value === "") return "—";
  if (field === "status") return statuses[value] ?? value;
  if (field === "kind") return kinds[value] ?? value;
  if (field === "important" || field === "pinned") return value === "true" ? "igen" : "nem";
  if (field === "reaction") return reactions[value] ?? value;
  return value;
}
function changeLog(ticket) {
  const events = ticket.history.slice().reverse();
  const shown = changeLogOpen ? events : events.slice(0, 5);
  const line = event => {
    const label = event.field === "reaction" && event.target
      ? "reakció " + (ticket.comments.find(comment => comment.id === event.target)?.author ?? "egy") + " hozzászólására"
      : historyLabels[event.field] ?? event.field;
    const values = event.field.startsWith("comment") || ["created", "text", "trashed", "restored"].includes(event.field) ? ""
      : ": " + historyValue(event.field, event.from) + " → " + historyValue(event.field, event.to);
    return element("li", {}, [element("time", {datetime: event.time, title: when(event.time), text: when(event.time)}), " ",
      element("strong", {text: event.user}), " " + label + values + (event.field === "commentDeleted" && event.from ? " (" + event.from + ")" : "")]);
  };
  return element("section", {class: "track-changelog", "aria-label": "Változásnapló"}, [
    element("h3", {text: "Változásnapló"}),
    events.length ? element("ol", {}, shown.map(line)) : element("p", {class: "muted", text: "Még nincs bejegyzés."}),
    events.length > 5 ? element("button", {type: "button", class: "track-changelog-toggle", text: changeLogOpen ? "Kevesebb" : "Összes változás (" + events.length + ")",
      onclick: () => { changeLogOpen = !changeLogOpen; render(); }}) : null,
  ]);
}

// MARK: Címke és csoportok

function tagViewPanel() {
  if (!tagView) return [element("p", {class: "muted", text: "Betöltés…"})];
  return [element("section", {class: "panel track-tag-view"}, [
    element("h2", {text: "#" + tagView.tag}),
    element("h3", {text: "Bejegyzések (" + tagView.tickets.length + ")"}),
    tagView.tickets.length ? element("ol", {class: "track-list"}, tagView.tickets.map(ticket => row(ticket, new Map(Object.entries(tagView.rows ?? {}))))) : element("p", {class: "muted", text: "Nincs ilyen címkéjű bejegyzés."}),
    element("h3", {text: "Dobozok (" + tagView.boxes.length + ")"}),
    tagView.boxes.length ? element("ul", {class: "track-boxes"}, tagView.boxes.map(box => element("li", {}, [
      element("a", {class: "track-sheet-link", href: sheetHref({sheet: box.sheet, node: box.node})}, [box.name || "(névtelen doboz)"]),
      element("span", {class: "muted", text: " · " + box.title + " (/" + box.sheet + ")"}),
    ]))) : element("p", {class: "muted", text: "Nincs ilyen címkéjű doboz. Dobozt a szerkesztőben, a gyorseszközök „Címkék” gombjával lehet címkézni."}),
  ])];
}

function groupsPanel() {
  const list = data.groups.map(group => element("li", {class: "track-group"}, [
    element("strong", {text: "👥 " + group.name}), " ", element("span", {class: "muted", text: group.members.join(", ") || "—"}),
    data.manager ? button("Szerkesztés", () => { groupDraft = {original: group.name, name: group.name, members: [...group.members]}; render(); }, {class: "button track-small"}) : null,
    data.manager ? button("Törlés", () => { if (confirm("Törlöd a(z) " + group.name + " csoportot?")) act({action: "groupDelete", name: group.name}); }, {class: "button track-small danger"}) : null,
  ]));
  let editor = null;
  if (groupDraft) {
    const name = element("input", {maxlength: "64", placeholder: "csoport-neve", value: groupDraft.name, "aria-label": "Csoport neve", "data-focus": "group-name"});
    name.addEventListener("input", () => { groupDraft.name = name.value; });
    editor = element("div", {class: "panel track-group-edit"}, [name,
      element("div", {class: "track-recipients"}, data.members.map(member => {
        const box = element("input", {type: "checkbox", checked: groupDraft.members.includes(member)});
        box.addEventListener("change", () => { groupDraft.members = box.checked ? [...groupDraft.members, member] : groupDraft.members.filter(m => m !== member); });
        return element("label", {class: "track-recipient"}, [box, " " + member]);
      })),
      element("div", {class: "track-actions"}, [button("Mégse", () => { groupDraft = null; render(); }),
        button("Mentés", async () => {
          const draft = groupDraft;
          if (await act({action: "groupSave", name: draft.original ?? undefined, group: {name: draft.name.trim(), members: draft.members}})) { groupDraft = null; render(); }
        }, {class: "button primary"})]),
    ]);
  }
  return [element("section", {class: "panel track-groups"}, [
    element("h2", {text: "Csoportok"}),
    element("p", {class: "muted", text: "Egy csoport címzettként vagy @névvel megszólítva minden tagjának szól. Kezelni a projekt tulajdonosa és az admin tud."}),
    list.length ? element("ul", {}, list) : element("p", {class: "muted", text: "Még nincs csoport."}),
    data.manager && !groupDraft ? button("Új csoport", () => { groupDraft = {original: null, name: "", members: []}; render(); }) : null,
    editor,
  ])];
}

// MARK: Oldal

function route() {
  const hash = decodeURIComponent(location.hash.slice(1));
  if (!hash) return {name: "list"};
  if (hash === "new") return {name: "new"};
  if (hash === "groups") return {name: "groups"};
  if (hash.startsWith("tag/")) return {name: "tag", tag: hash.slice(4)};
  if (/^\d+$/.test(hash)) return {name: "ticket", number: Number(hash)};
  return {name: "list"};
}

// Széles képernyőn két sáv: balra a lista, jobbra a kiválasztott ticket (vagy az új bejegyzés, a címke, a csoportok);
// keskeny képernyőn (mobil) mindez külön oldal, mint eddig.
const wideQuery = matchMedia("(min-width: 1024px)");
const wide = () => wideQuery.matches;
wideQuery.addEventListener("change", () => render());

// A Log fejsávja: a cím és az új bejegyzések száma (mellette a „Mind olvasott”), jobbra a kiegészítő eszközök (Csoportok,
// Súgó) és a fő művelet (Új bejegyzés). A Vissza gomb a közös fejlécben van (Pages.swift siteHeader); keskeny képernyőn a
// részletnézetből a „Lista” visz vissza a listára.
function header(current) {
  const count = data.counts;
  const home = wide() || current.name === "list";
  return element("div", {class: "track-header"}, [
    home ? null : element("a", {class: "button", href: "#"}, [icon("left"), "Lista"]),
    element("h1", {text: "Log · " + project}),
    element("span", {class: "track-counts"}, [
      count.unseen ? count.unseen + " új" + (count.direct ? ", " + count.direct + " neked szól" : "") : "",
      data.me && count.unseen ? button("Mind olvasott", () => act({action: "readAll"}), {class: "button track-small"}) : null,
    ]),
    element("span", {class: "track-spacer"}),
    element("div", {class: "track-tools"}, [
      button("Csoportok", () => { location.hash = "#groups"; }, {title: "Csoportok"}),
      // Használati útmutató (Public/log-utmutato.html), új lapon, hogy a Log állapota megmaradjon.
      element("a", {class: "button", href: "/log-utmutato.html", target: "_blank", rel: "noopener", title: "A Log használati útmutatója"}, [icon("file"), "Súgó"]),
    ]),
    data.writable ? element("a", {class: "button primary track-new", href: "#new"}, [icon("plus"), "Új bejegyzés"]) : null,
  ]);
}

function render() {
  const active = document.activeElement?.dataset?.focus;
  const selection = active ? [document.activeElement.selectionStart, document.activeElement.selectionEnd] : null;
  const current = route();
  const routed = current.name === "new" ? (data.writable ? composerView() : [element("p", {class: "muted", text: "Írni a projekt szerkesztői tudnak."})])
    : current.name === "ticket" ? detailView()
    : current.name === "tag" ? tagViewPanel()
    : current.name === "groups" ? groupsPanel()
    : null;
  // A jobb sáv görgetése frissítéskor (pl. élő változás) megmarad.
  const paneScroll = main.querySelector(".track-column-detail")?.scrollTop ?? 0;
  const content = !wide() ? (routed ?? listView()) : [sync(kept("columns", "div", {class: "track-columns"}), [
    sync(kept("columnList", "div", {class: "track-column-list"}), listView()),
    sync(kept("columnDetail", "div", {class: "track-column-detail"}), routed ?? [element("p", {class: "muted track-placeholder", text: "Válassz egy bejegyzést a listából."})]),
  ])];
  main.classList.toggle("is-wide", wide());
  sync(main, [header(current),
    problem ? element("p", {class: "track-problem", role: "alert", text: problem}) : null,
    !data.writable && !loading && current.name === "list" ? element("p", {class: "muted", text: "A Logot olvashatod; írni a projekt szerkesztői tudnak."}) : null,
    ...content].filter(Boolean));
  const pane = main.querySelector(".track-column-detail");
  if (pane) pane.scrollTop = paneScroll;
  if (active) {
    const target = main.querySelector(`[data-focus="${active}"]`);
    if (target) {
      target.focus();
      try { if (selection && target.setSelectionRange) target.setSelectionRange(...selection); } catch {}
    }
  }
}

// Kilépés a ticketből (másik ticket, lista, lap bezárása): a függő változások véglegesen a naplóba kerülnek.
function leaveTicket(id, closing = false) {
  if (!id || !data.writable) return;
  const options = {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({action: "leave", id})};
  if (closing) { fetch(api, {...options, keepalive: true}).catch(() => {}); return; }
  request("", {action: "leave", id}).catch(() => {});
}
addEventListener("pagehide", () => { if (detail) leaveTicket(detail.id, true); });

async function navigate() {
  const current = route();
  const previous = detail?.id;
  const next = current.name === "ticket" ? [...data.tickets.values()].find(ticket => ticket.number === current.number)?.id : null;
  if (previous && previous !== next) leaveTicket(previous);
  editing = null; editingComment = null; changeLogOpen = false;
  if (current.name === "ticket") {
    const summary = [...data.tickets.values()].find(ticket => ticket.number === current.number);
    if (!summary) { detail = null; render(); return; }
    if (detail?.id !== summary.id) { commentDraft = ""; detail = null; render(); }
    await loadDetail(summary.id);
  } else if (current.name === "tag") {
    tagView = null;
    render();
    try { tagView = await request("/tag/" + encodeURIComponent(current.tag)); } catch (error) { problem = error.message; }
  } else detail = null;
  render();
  const pane = main.querySelector(".track-column-detail");
  if (pane) pane.scrollTop = 0;
  else window.scrollTo?.(0, 0);
  if (current.name === "new") main.querySelector('[data-focus="new-title"]')?.focus();
}

window.addEventListener("hashchange", navigate);
// Élő változás: a WebSocket a projekt új verzióját jelzi, ekkor jön a különbség.
window.addEventListener("thinknodes-log-counts", () => {
  const count = logCounts.get(project);
  if (count && count.rev !== data.rev && data.rev >= 0) refresh();
  else if (count && (count.unseen !== data.counts.unseen || count.direct !== data.counts.direct)) refresh();
});
watchLogProject(project);
await loadSprites();
await refresh();
await navigate();

// Kíméletes frissítés: új szerverváltozat után a Log oldala újratölt (page-updates.js; mezőbe gépelés közben megvárja,
// amíg a mezőt elhagyják). A Log tartalmát a saját élő kapcsolata frissíti, ezért a lapváltozásra nincs teendő.
watchPageUpdates(async () => {});
