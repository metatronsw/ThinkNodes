import {avatarSymbol} from "./presence.js";
import {logCounts, watchLogProject} from "./log-badge.js?v=2";

// Log oldal (/<projekt>/log, docs/THINKTRACK.md): hibakövető és üzenőfal. A lista az indexből jön (`/api/track/<p>`),
// változáskor csak a különbség (`?since=`); a változásról a log-badge.js WebSocketje szól, időzítő nincs.
// Útvonalak a címsor `#` része után: üres = lista, `12` = a 12-es ticket, `new` = új bejegyzés, `tag/x` = címke, `groups`.
const main = document.querySelector("#track");
const {project, csrf, back} = main.dataset;
const api = "/api/track/" + encodeURIComponent(project);
const prefsKey = "thinknodes:track-view";

const kinds = {bug: "Hiba", warning: "Figyelmeztetés", idea: "Ötlet", question: "Kérdés", note: "Megjegyzés", task: "Feladat"};
const statuses = {open: "Nyitott", done: "Elvégezve", inactive: "Inaktív"};
const reactions = {like: "👍", heart: "❤️", laugh: "😄", party: "🎉", wow: "😮", sad: "😢"};
const historyLabels = {created: "létrehozta", title: "címét módosította", text: "szövegét módosította", kind: "típusát módosította",
  status: "állapotát módosította", important: "fontosságát módosította", pinned: "rögzítését módosította", due: "határidejét módosította",
  assignee: "felelősét módosította", recipients: "címzettjeit módosította", trashed: "lomtárba tette", restored: "visszaállította"};

const defaults = {status: "open", kinds: [], important: false, unread: false, mine: false, showHidden: false, sort: "updated", person: ""};
let view = {...defaults};
try { view = {...view, ...JSON.parse(localStorage.getItem(prefsKey) ?? "{}")}; } catch {}
const saveView = () => { try { localStorage.setItem(prefsKey, JSON.stringify(view)); } catch {} };

const data = {rev: -1, tickets: new Map(), unseen: new Set(), hidden: new Set(), groups: [], members: [], people: {}, me: null,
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
    if (key === "class") el.className = value;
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
const button = (label, onclick, props = {}) => element("button", {type: "button", class: "button", ...props, onclick}, [label]);
const when = value => new Date(value).toLocaleString("hu-HU", {year: "numeric", month: "short", day: "numeric", hour: "2-digit", minute: "2-digit"});
function ago(value) {
  const seconds = (Date.now() - new Date(value).getTime()) / 1000;
  if (seconds < 60) return "most";
  if (seconds < 3600) return Math.floor(seconds / 60) + " perce";
  if (seconds < 86400) return Math.floor(seconds / 3600) + " órája";
  if (seconds < 86400 * 7) return Math.floor(seconds / 86400) + " napja";
  return new Date(value).toLocaleDateString("hu-HU", {year: "numeric", month: "short", day: "numeric"});
}
function person(name, withName = true) {
  const info = data.people[name] ?? {avatar: 1, color: "#888888"};
  const label = element("span", {class: "track-person-name", text: name});
  label.style.color = info.color;
  return element("span", {class: "track-person", title: name}, [avatarSymbol(info.avatar, info.color, "track-avatar"), withName ? label : null]);
}
const sheetHref = link => {
  const parts = [project, ...(link.sheet ? link.sheet.split("/") : [])].map(encodeURIComponent).join("/");
  const params = new URLSearchParams();
  if (link.node) params.set("node", link.node);
  else if (link.x != null && link.y != null) { params.set("x", link.x); params.set("y", link.y); if (link.zoom) params.set("k", link.zoom); }
  const search = params.toString();
  return "/edit/" + parts + (search ? "?" + search : "");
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
      if (snap.full) data.tickets.clear();
      for (const ticket of snap.tickets) data.tickets.set(ticket.id, ticket);
      for (const id of snap.removed) data.tickets.delete(id);
      Object.assign(data, {rev: snap.rev, unseen: new Set(snap.unseen), hidden: new Set(snap.hidden), groups: snap.groups, me: snap.me,
        writable: snap.writable, manager: snap.manager, counts: snap.counts, members: listing.members,
        people: {...data.people, ...listing.people}});
      problem = "";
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

/// Markdown (nyers HTML nélkül), a jelölések kattinthatók; kódrészletben nincs jelölés.
function richText(source) {
  const box = element("div", {class: "track-text"});
  if (!source) return box;
  if (window.commonmark) {
    const parsed = new commonmark.Parser().parse(source);
    box.innerHTML = new commonmark.HtmlRenderer({safe: true, softbreak: "<br>"}).render(parsed);
    for (const a of box.querySelectorAll("a")) { a.target = "_blank"; a.rel = "noopener noreferrer"; }
  } else box.textContent = source;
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
    if (!view.showHidden && data.hidden.has(ticket.id)) return false;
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
const plain = text => text.replace(/(\*\*|__|~~|`+)/g, "").replace(/\[([^\]]*)\]\([^)]*\)/g, "$1");

function kindBadge(kind) { return element("span", {class: "track-kind kind-" + kind, text: kinds[kind] ?? kind}); }
function dueBadge(due, status) {
  if (!due) return null;
  const late = status === "open" && due < new Date().toISOString().slice(0, 10);
  return element("span", {class: "track-due" + (late ? " is-late" : ""), title: "Határidő", text: "⏱ " + due});
}

function row(ticket) {
  const unseen = data.unseen.has(ticket.id), direct = isDirect(ticket);
  const selected = detail?.id === ticket.id && route().name === "ticket";
  return element("li", {class: "track-row kind-" + ticket.kind + (unseen ? " is-unseen" : "") + (ticket.pinned ? " is-pinned" : "")
    + (ticket.status !== "open" ? " is-closed" : "") + (selected ? " is-selected" : ""), "aria-current": selected ? "true" : null}, [
    element("a", {class: "track-row-link", href: "#" + ticket.number}, [
      element("span", {class: "track-dot", title: unseen ? "Új" : "", "aria-label": unseen ? "Új" : null}),
      element("span", {class: "track-row-main"}, [
        element("span", {class: "track-row-title"}, [
          ticket.pinned ? element("span", {class: "track-pin", title: "Rögzítve", text: "📌"}) : null,
          ticket.important ? element("span", {class: "track-important", title: "Fontos", text: "★"}) : null,
          kindBadge(ticket.kind),
          element("span", {class: "track-number", text: "#" + ticket.number}),
          element("strong", {text: ticket.title}),
          direct ? element("span", {class: "track-direct", title: "Neked szól", text: "@"}) : null,
        ]),
        ticket.excerpt ? element("span", {class: "track-excerpt muted", text: plain(ticket.excerpt)}) : null,
        element("span", {class: "track-row-meta"}, [
          person(ticket.author),
          element("time", {datetime: ticket.updated, title: "Módosítva: " + when(ticket.updated), text: ago(ticket.updated)}),
          ticket.status !== "open" ? element("span", {class: "track-status status-" + ticket.status, text: statuses[ticket.status]}) : null,
          dueBadge(ticket.due, ticket.status),
          ticket.assignee ? element("span", {class: "track-assignee", title: "Felelős"}, ["→ ", person(ticket.assignee)]) : null,
          ticket.comments ? element("span", {class: "track-comments", title: ticket.comments + " hozzászólás", text: "💬 " + ticket.comments}) : null,
          ...ticket.tags.slice(0, 6).map(tag => element("span", {class: "track-tag", text: "#" + tag})),
          data.hidden.has(ticket.id) ? element("span", {class: "muted", text: "elrejtve"}) : null,
        ]),
      ]),
    ]),
  ]);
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
  return element("div", {class: "track-filters panel"}, [
    element("div", {class: "track-filter-row"}, [search,
      select("status", {open: "Nyitott", done: "Elvégezve", inactive: "Inaktív", all: "Minden állapot", trash: "Lomtár"}, "Állapot"),
      select("sort", {updated: "Legutóbb módosított", created: "Legújabb", due: "Határidő szerint"}, "Rendezés"),
      select("person", people, "Személy vagy csoport")]),
    kindChips,
    element("div", {class: "track-filter-row"}, [toggle("mine", "Nekem szól"), toggle("unread", "Olvasatlan"), toggle("important", "Fontos"),
      toggle("showHidden", "Elrejtettek is"),
      JSON.stringify({...view}) !== JSON.stringify({...defaults}) || query ? button("Szűrők törlése", () => {
        view = {...defaults}; query = ""; searchIDs = null; saveView(); render();
      }, {class: "button track-clear"}) : null]),
  ]);
}

function listView() {
  const all = [...data.tickets.values()].filter(visible);
  const list = ordered(all);
  const shown = list.slice(0, limit);
  return [
    filterBar(),
    element("p", {class: "muted track-summary", text: loading ? "Betöltés…" : list.length + " bejegyzés" + (list.length > shown.length ? ", ebből " + shown.length + " látszik" : "")}),
    element("ol", {class: "track-list"}, shown.length ? shown.map(row) : [element("li", {class: "muted track-empty", text: loading ? "" : "Nincs megjeleníthető bejegyzés."})]),
    list.length > shown.length ? button("Továbbiak", () => { limit += 100; render(); }, {class: "button track-more"}) : null,
  ];
}

// MARK: Új bejegyzés

function recipientPicker(selected, onchange) {
  const options = [...data.groups.map(group => ({name: group.name, group: true})), ...data.members.map(name => ({name, group: false}))];
  if (!options.length) return element("p", {class: "muted", text: "Nincs megszólítható tag."});
  return element("div", {class: "track-recipients", role: "group", "aria-label": "Címzettek"}, options.map(option => {
    const box = element("input", {type: "checkbox", checked: selected.includes(option.name)});
    box.addEventListener("change", () => onchange(box.checked ? [...selected, option.name] : selected.filter(name => name !== option.name)));
    return element("label", {class: "track-recipient" + (option.group ? " is-group" : "")}, [box, " ", option.group ? "👥 " + option.name : option.name]);
  }));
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
const hint = () => element("p", {class: "muted track-hint", text: "Markdown. Jelölések: #címke, @név vagy @csoport, @/lap/allap, @/lap#doboz, @/lap@x,y, #12 (ticket)."});

function composerView() {
  const title = element("input", {class: "track-title-input", maxlength: "200", placeholder: "Cím", value: composer.title, "aria-label": "Cím", "data-focus": "new-title"});
  title.addEventListener("input", () => { composer.title = title.value; });
  const text = element("textarea", {rows: "8", maxlength: "20000", placeholder: "Leírás", "aria-label": "Leírás", "data-focus": "new-text"});
  text.value = composer.text;
  text.addEventListener("input", () => { composer.text = text.value; });
  const due = element("input", {type: "date", value: composer.due, "aria-label": "Határidő"});
  due.addEventListener("change", () => { composer.due = due.value; });
  const important = element("input", {type: "checkbox", checked: composer.important});
  important.addEventListener("change", () => { composer.important = important.checked; });
  const submit = async () => {
    if (!composer.title.trim()) { problem = "Adj címet a bejegyzésnek."; render(); return; }
    const result = await act({action: "create", kind: composer.kind, title: composer.title, text: composer.text, recipients: composer.recipients,
      assignee: composer.assignee, due: composer.due, important: composer.important});
    if (result?.ticket) {
      composer = {kind: "note", title: "", text: "", recipients: [], assignee: "", due: "", important: false};
      location.hash = "#" + result.ticket.number;
    }
  };
  text.addEventListener("keydown", event => { if (event.key === "Enter" && (event.metaKey || event.ctrlKey)) submit(); });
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
    element("div", {class: "track-actions"}, [button("Mégse", () => { location.hash = ""; }), button("Közzététel", submit, {class: "button primary"})]),
  ])];
}

// MARK: Részletek

function reactionBar(reactionsOf, commentID) {
  const entries = Object.entries(reactions);
  return element("div", {class: "track-reactions"}, entries.map(([key, symbol]) => {
    const names = reactionsOf?.[key] ?? [];
    if (!names.length && !data.writable) return null;
    const mine = names.includes(data.me);
    return element("button", {type: "button", class: "track-reaction" + (names.length ? "" : " is-empty"), "aria-pressed": String(mine),
      disabled: !data.writable, title: names.length ? names.join(", ") : "Reakció", text: symbol + (names.length ? " " + names.length : ""),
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
  return element("div", {class: "track-meta panel"}, [
    element("div", {class: "track-form-row"}, [
      element("label", {}, ["Típus ", kind]), element("label", {}, ["Állapot ", status]),
      element("label", {}, ["Felelős ", assignee]), element("label", {}, ["Határidő ", due]),
    ]),
    element("div", {class: "track-recipient-list"}, ["Címzettek: ",
      ...(ticket.recipients.length ? ticket.recipients.map(name => element("span", {class: "track-mention" + (name === data.me || myGroups().has(name) ? " is-me" : ""), text: name})) : [element("span", {class: "muted", text: "—"})])]),
    recipients,
  ]);
}

function detailActions(ticket) {
  const can = data.writable, personal = !!data.me;
  const author = ticket.author === data.me || data.manager;
  const hidden = data.hidden.has(ticket.id);
  if (ticket.trashed) return element("div", {class: "track-actions"}, [
    can ? button("Visszaállítás", () => act({action: "restore", id: ticket.id})) : null,
    data.manager ? button("Végleges törlés", () => {
      if (confirm("Véglegesen törlöd a #" + ticket.number + " bejegyzést? Nem vonható vissza.")) act({action: "purge", id: ticket.id}).then(r => { if (r) location.hash = ""; });
    }, {class: "button danger"}) : null,
  ]);
  return element("div", {class: "track-actions"}, [
    can && ticket.status === "open" ? button("✓ Elvégezve", () => act({action: "update", id: ticket.id, status: "done"}), {class: "button primary"}) : null,
    can && ticket.status !== "open" ? button("Újranyitás", () => act({action: "update", id: ticket.id, status: "open"})) : null,
    can && ticket.status === "open" ? button("Inaktív", () => act({action: "update", id: ticket.id, status: "inactive"})) : null,
    can ? button(ticket.important ? "★ Fontos" : "☆ Fontos", () => act({action: "update", id: ticket.id, important: !ticket.important}), {"aria-pressed": String(ticket.important)}) : null,
    can ? button(ticket.pinned ? "📌 Rögzítve" : "Rögzítés felül", () => act({action: "update", id: ticket.id, pinned: !ticket.pinned}), {"aria-pressed": String(ticket.pinned)}) : null,
    personal ? button(hidden ? "Megjelenítés" : "Elrejtés", () => act({action: "hide", id: ticket.id, value: !hidden})) : null,
    personal ? button("Olvasatlan", () => act({action: "unread", id: ticket.id}).then(() => { location.hash = ""; })) : null,
    can && author && !editing ? button("Szerkesztés", () => { editing = {title: ticket.title, text: ticket.text}; render(); }) : null,
    can ? button("Lomtárba", () => { if (confirm("Lomtárba teszed a #" + ticket.number + " bejegyzést?")) act({action: "trash", id: ticket.id}); }, {class: "button danger"}) : null,
  ]);
}

function commentView(ticket, comment) {
  const mine = comment.author === data.me;
  const head = element("div", {class: "track-comment-head"}, [person(comment.author),
    element("time", {datetime: comment.created, title: when(comment.created), text: ago(comment.created)}),
    comment.edited ? element("span", {class: "muted", title: when(comment.edited), text: "(szerkesztve)"}) : null,
    data.writable && !ticket.trashed && mine && editingComment?.id !== comment.id
      ? button("Szerkesztés", () => { editingComment = {id: comment.id, text: comment.text}; render(); }, {class: "button track-small"}) : null,
    data.writable && !ticket.trashed && (mine || data.manager)
      ? button("Törlés", () => { if (confirm("Törlöd a hozzászólást?")) act({action: "deleteComment", id: ticket.id, commentID: comment.id}); }, {class: "button track-small danger"}) : null,
  ]);
  let body;
  if (editingComment?.id === comment.id) {
    const area = element("textarea", {rows: "4", maxlength: "10000", "aria-label": "Hozzászólás szerkesztése", "data-focus": "comment-edit"});
    area.value = editingComment.text;
    area.addEventListener("input", () => { editingComment.text = area.value; });
    body = element("div", {}, [area, element("div", {class: "track-actions"}, [
      button("Mégse", () => { editingComment = null; render(); }),
      button("Mentés", async () => { const text = editingComment.text; if (await act({action: "editComment", id: ticket.id, commentID: comment.id, comment: text})) { editingComment = null; render(); } }, {class: "button primary"}),
    ])]);
  } else body = richText(comment.text);
  return element("li", {class: "track-comment"}, [head, body, ticket.trashed ? null : reactionBar(comment.reactions, comment.id)]);
}

function detailView() {
  const ticket = detail;
  if (!ticket) return [element("p", {class: "muted", text: loading ? "Betöltés…" : "A bejegyzés nem található."})];
  const unseen = data.unseen.has(ticket.id);
  let header;
  if (editing) {
    const title = element("input", {class: "track-title-input", maxlength: "200", value: editing.title, "aria-label": "Cím", "data-focus": "edit-title"});
    title.addEventListener("input", () => { editing.title = title.value; });
    const text = element("textarea", {rows: "10", maxlength: "20000", "aria-label": "Leírás", "data-focus": "edit-text"});
    text.value = editing.text;
    text.addEventListener("input", () => { editing.text = text.value; });
    header = element("div", {class: "track-edit"}, [title, text, hint(), element("div", {class: "track-actions"}, [
      button("Mégse", () => { editing = null; render(); }),
      button("Mentés", async () => { if (await act({action: "update", id: ticket.id, title: editing.title, text: editing.text})) { editing = null; render(); } }, {class: "button primary"}),
    ])]);
  } else header = richText(ticket.text);
  const composerArea = data.writable && !ticket.trashed ? (() => {
    const area = element("textarea", {rows: "3", maxlength: "10000", placeholder: "Hozzászólás… (Ctrl/⌘+Enter: küldés)", "aria-label": "Hozzászólás", "data-focus": "comment"});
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
  return [element("article", {class: "track-detail panel kind-" + ticket.kind + (unseen ? " is-unseen" : "")}, [
    element("div", {class: "track-detail-head"}, [
      ticket.pinned ? element("span", {class: "track-pin", title: "Rögzítve", text: "📌"}) : null,
      ticket.important ? element("span", {class: "track-important", title: "Fontos", text: "★"}) : null,
      kindBadge(ticket.kind), element("span", {class: "track-number", text: "#" + ticket.number}),
      element("h2", {text: ticket.title}),
      element("span", {class: "track-status status-" + ticket.status, text: ticket.trashed ? "Lomtárban" : statuses[ticket.status]}),
    ]),
    element("div", {class: "track-row-meta"}, [person(ticket.author), element("time", {datetime: ticket.created, title: when(ticket.created), text: when(ticket.created)}),
      dueBadge(ticket.due, ticket.status)]),
    header,
    ticket.trashed ? null : reactionBar(ticket.reactions),
    detailActions(ticket),
  ]),
  metaEditor(ticket),
  element("section", {class: "track-discussion"}, [
    element("h3", {text: ticket.comments.length ? ticket.comments.length + " hozzászólás" : "Hozzászólások"}),
    element("ol", {class: "track-comments-list"}, ticket.comments.map(comment => commentView(ticket, comment))),
    composerArea,
  ]),
  element("details", {class: "track-history"}, [element("summary", {text: "Történet (" + ticket.history.length + ")"}),
    element("ol", {}, ticket.history.slice().reverse().map(event => element("li", {}, [
      element("time", {datetime: event.time, text: when(event.time)}), " ", element("strong", {text: event.user}), " " + (historyLabels[event.field] ?? event.field),
      event.from != null || event.to != null ? element("span", {class: "muted", text: ": " + (event.from || "—") + " → " + (event.to || "—")}) : null,
    ])))]),
  ];
}

// MARK: Címke és csoportok

function tagViewPanel() {
  if (!tagView) return [element("p", {class: "muted", text: "Betöltés…"})];
  return [element("section", {class: "panel track-tag-view"}, [
    element("h2", {text: "#" + tagView.tag}),
    element("h3", {text: "Bejegyzések (" + tagView.tickets.length + ")"}),
    tagView.tickets.length ? element("ol", {class: "track-list"}, tagView.tickets.map(row)) : element("p", {class: "muted", text: "Nincs ilyen címkéjű bejegyzés."}),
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
const wideQuery = matchMedia("(min-width: 1100px)");
const wide = () => wideQuery.matches;
wideQuery.addEventListener("change", () => render());

function header(current) {
  const count = data.counts;
  const home = wide() || current.name === "list";
  return element("div", {class: "track-header"}, [
    element("a", {class: "button", href: home ? back : "#"}, ["← ", home ? "Vissza" : "Lista"]),
    element("h1", {text: "Log · " + project}),
    element("span", {class: "track-counts", text: count.unseen ? count.unseen + " új" + (count.direct ? ", " + count.direct + " neked szól" : "") : ""}),
    element("span", {class: "track-spacer"}),
    data.me && count.unseen ? button("Mind olvasott", () => act({action: "readAll"})) : null,
    button("Csoportok", () => { location.hash = "#groups"; }),
    data.writable ? element("a", {class: "button primary", href: "#new"}, ["+ Új bejegyzés"]) : null,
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
  const content = !wide() ? (routed ?? listView()) : [element("div", {class: "track-columns"}, [
    element("div", {class: "track-column-list"}, listView().filter(Boolean)),
    element("div", {class: "track-column-detail"}, routed ?? [element("p", {class: "muted track-placeholder", text: "Válassz egy bejegyzést a listából."})]),
  ])];
  main.classList.toggle("is-wide", wide());
  main.replaceChildren(...[header(current),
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

async function navigate() {
  const current = route();
  editing = null; editingComment = null;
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
}

window.addEventListener("hashchange", navigate);
// Élő változás: a WebSocket a projekt új verzióját jelzi, ekkor jön a különbség.
window.addEventListener("thinknodes-log-counts", () => {
  const count = logCounts.get(project);
  if (count && count.rev !== data.rev && data.rev >= 0) refresh();
  else if (count && (count.unseen !== data.counts.unseen || count.direct !== data.counts.direct)) refresh();
});
watchLogProject(project);
await refresh();
await navigate();
