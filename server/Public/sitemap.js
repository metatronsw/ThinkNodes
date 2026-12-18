// A mappa oldaltérképe (Server.swift sitemapPage). Az oldal szkript nélkül is teljes: itt csak a
// fokozatos javítás van – az oldal részei változáskor teljes újratöltés nélkül cserélődnek, és a kártyák helyi menüje
// (cards.js). A lapok csak bélyegképként látszanak; a kártya a szerkesztőt nyitja (a nagy megtekintő vászon megszűnt).
import {fetchPage, keepImages, morph, updateSection, watchPageUpdates, restartPageUpdates} from "./page-updates.js";
import {isPost, submitInPlace} from "./inplace-forms.js";
import "./cards.js?v=7";
import "./peer-popup.js?v=3";
import {importPackage, isPackageZip} from "./package.js";
import {copySheet, moveSheet} from "./sheet-move.js";
import {droppedItems, isHTMLFile, readFolder, singlePageFolder, uploadFolder, uploadFolderAsWeb} from "./folder-upload.js";
import {writeWebFile} from "./web-update.js";
import {chatLogDialog, element} from "./chat-log.js?v=1";
import {avatarSymbol, usePhotos} from "./presence.js?v=3";

let main = document.querySelector("#sitemap");

// Csak szkripttel működő gombok (pl. Mappa feltöltése): a szerver rejtve küldi őket.
const revealScripted = () => {
  for (const element of main.querySelectorAll("[data-needs-script][hidden]")) element.hidden = false;
  // A fájlok és mappák „⋯” gombja helyett jobb kattintásos helyi menü (lent, `contextmenu`).
  main.classList.add("context-menus");
};
revealScripted();

// A Log sorainál a szerző nevének színe (a Log oldalán is szkript teszi rá: a stílus-attribútum tiltott).
function paintPeople() { for (const name of main.querySelectorAll(".track-person-name[data-color]")) name.style.color = name.dataset.color; }
paintPeople();

// Csevegés-szekció: a lista az aljára görgetve (a legújabb üzenet látszik), és a látott üzenetek olvasottak – a Fiókom
// oldal említései ettől tűnnek el (TrackRoutes / Chat.swift `markChatRead`).
let reportedChat = "", scrolledList = null, scrolledLast = null;
function mountChat() {
  const section = main.querySelector("[data-sitemap-chat]");
  const list = section?.querySelector("[data-chat-list]");
  // Csak új listánál vagy új üzenetnél görget az aljára (egy változatlan frissítés nem ugrasztja el a felolvasott részt).
  if (list && (list !== scrolledList || section.dataset.last !== scrolledLast)) {
    list.scrollTop = list.scrollHeight;
    scrolledList = list;
    scrolledLast = section.dataset.last;
  }
  // A projekt csevegés-csatornája: ha a szekció új feliratkozást hozott, a figyelés átáll.
  if ((section?.dataset.updatesId ?? "") !== watchedChat) watchChat();
  const last = section?.dataset.last, project = section?.dataset.chatProject;
  if (!last || !project || reportedChat === project + "|" + last) return;
  reportedChat = project + "|" + last;
  fetch("/api/chat-read/" + project, {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": main.dataset.csrf ?? ""},
    body: JSON.stringify({time: last})}).catch(() => { reportedChat = ""; });
}

// A szekció frissítése: ugyanannak a projektnek a csevegése helyben igazodik (csak az új / változott üzenet kerül be, a
// többi kártya és a félig megírt üzenet a helyén marad, nem villan); más projekté cserével, a félig megírt szöveggel.
function replaceChat(current, next) {
  if (current.dataset.chatProject === next.dataset.chatProject) { morph(current, next); paintPeople(); return; }
  const typing = current.querySelector("textarea");
  // Az elküldött szöveg nem marad meg, a fókusz igen (lehet folytatni a gépelést).
  const keep = typing && current.dataset.chatProject === next.dataset.chatProject
    ? {text: typing.dataset.sending ? "" : typing.value, focused: document.activeElement === typing || !!typing.dataset.sending} : null;
  current.replaceWith(next);
  const area = next.querySelector("textarea");
  if (area && keep?.text) area.value = keep.text;
  if (area && keep?.focused) { area.focus(); area.setSelectionRange(area.value.length, area.value.length); }
  paintPeople();
}

// Új üzenet (bárhonnan, a szerkesztőből is): a projekt csevegés-csatornája (PageUpdates `chat`) jelez, és csak a csevegés-
// szekció kerül újra lekérésre (`/api/chat-section/…`) – az oldal többi része nem, és a szerver sem rajzolja újra.
let chatWatch = null, watchedChat = "";
async function refreshChat(signal) {
  const current = main.querySelector("[data-sitemap-chat]");
  if (!current) return;
  // A Chat oldal (`data-full`) a teljes csevegést kéri; az oldaltérkép a mutatott lapot és a Chat gomb Vissza-címét (`from`).
  const params = new URLSearchParams();
  if (current.dataset.sheet) params.set("sheet", current.dataset.sheet);
  if (current.dataset.full) {
    // A Chat oldal: a mutatott lap (`older`) és a Vissza-cím (`from`, a lapozó linkjeihez) megmarad.
    params.set("full", "1");
    if (current.dataset.older) params.set("older", current.dataset.older);
    const back = new URLSearchParams(location.search).get("from");
    if (back) params.set("from", back);
  } else params.set("from", location.pathname + location.search);
  const response = await fetch("/api/chat-section/" + current.dataset.chatProject + "?" + params, {cache: "no-store", signal});
  if (!response.ok || signal?.aborted) return;
  const fragment = new DOMParser().parseFromString(await response.text(), "text/html");
  const next = fragment.querySelector("[data-sitemap-chat]");
  const now = main.querySelector("[data-sitemap-chat]");
  if (!next || !now || now.dataset.chatProject !== next.dataset.chatProject) return;
  // A Felhasználók szekció ugyanazzal a csatornával frissül (belépés, kilépés).
  const users = main.querySelector("[data-sitemap-users]"), nextUsers = fragment.querySelector("[data-sitemap-users]");
  if (users && nextUsers && !users.isEqualNode(nextUsers)) morph(users, nextUsers);
  replaceChat(now, next);
  mountChat();
  filterChat();
  renderChatLog();
}
function watchChat() {
  chatWatch?.abort();
  const section = main.querySelector("[data-sitemap-chat]");
  watchedChat = section?.dataset.updatesId ?? "";
  if (!watchedChat) { chatWatch = null; return; }
  const controller = chatWatch = new AbortController(), signal = controller.signal;
  const id = watchedChat;
  let since = section.dataset.updatesVersion;
  (async () => {
    let failures = 0;
    while (!signal.aborted) {
      try {
        const response = await fetch("/api/page-changes/" + id + "?since=" + since, {cache: "no-store", signal});
        if (response.status === 410) { watchedChat = ""; await refreshChat(signal); return; }
        if (!response.ok) throw Error("A csevegés frissítése nem érhető el.");
        const version = await response.text();
        failures = 0;
        if (version !== since && !signal.aborted) { since = version; await refreshChat(signal); }
      } catch {
        if (signal.aborted) return;
        await new Promise(resolve => setTimeout(resolve, Math.min(5000, 1000 * 2 ** failures++)));
      }
    }
  })();
}
window.addEventListener("pagehide", () => chatWatch?.abort());
window.addEventListener("pageshow", event => { if (event.persisted) { watchedChat = ""; mountChat(); } });
mountChat();
// A Chat oldal keresője (`data-chat-search`): a szöveget vagy a szerzőt tartalmazó üzenetek látszanak, a napelválasztók
// közül csak azok, amelyek napján van találat. Csak a böngészőben szűr (a szerver mindig a teljes listát adja).
function filterChat() {
  const field = document.querySelector("[data-chat-search]"), list = main.querySelector("[data-chat-list]");
  if (!field || !list) return;
  const needle = field.value.trim().toLocaleLowerCase("hu");
  let day = null, found = false;
  const closeDay = () => { if (day) day.hidden = !!needle && !found; };
  for (const item of list.children) {
    if (item.classList.contains("chat-day")) { closeDay(); day = item; found = false; continue; }
    const hit = !needle || item.textContent.toLocaleLowerCase("hu").includes(needle);
    item.hidden = !hit;
    found ||= hit;
  }
  closeDay();
}
document.addEventListener("input", event => { if (event.target.matches?.("[data-chat-search]")) filterChat(); });

// Chat oldal: üzenetek a Logba (chat-log.js, mint a szerkesztő csevegőjében). A fejléc „Logba” gombja kijelölő módot
// kapcsol: az üzenetekre kattintva jelölhetők, az űrlap helyén a sáv (Mégse / Tovább), majd a közös ablak. A kijelölés
// és az ablak a szekció élő cseréje (új üzenet) után is megmarad.
const chatLog = {selecting: false, ids: new Set(), dialog: null, bar: null};
function chatLogMessages() {
  return [...main.querySelectorAll("[data-chat-list] .sitemap-chat-line[data-id]")].filter(item => chatLog.ids.has(item.dataset.id))
    .map(item => ({author: item.querySelector(".track-person-name")?.textContent ?? "", time: item.querySelector("time")?.dateTime ?? "",
      text: item.querySelector(".sitemap-chat-text")?.textContent ?? ""}));
}
function stopChatLog() {
  chatLog.dialog?.close();
  Object.assign(chatLog, {selecting: false, dialog: null});
  chatLog.ids.clear();
  renderChatLog();
}
function renderChatLogBar() {
  const bar = chatLog.bar;
  if (!bar) return;
  if (chatLog.dialog) { bar.replaceChildren(chatLog.dialog.render()); return; }
  const count = chatLogMessages().length;
  bar.replaceChildren(
    element("span", {class: "chat-log-hint", text: count ? count + " üzenet kijelölve" : "Jelöld ki az üzeneteket"}),
    element("button", {type: "button", class: "button", text: "Mégse", onclick: stopChatLog}),
    element("button", {type: "button", class: "button primary", text: "Tovább", disabled: !count, onclick: () => {
      const section = main.querySelector("[data-sitemap-chat]");
      chatLog.dialog = chatLogDialog({project: decodeURIComponent(section?.dataset.chatProject ?? ""), messages: chatLogMessages(),
        token: () => main.dataset.csrf ?? "", changed: renderChatLogBar, finish: stopChatLog,
        back: () => { chatLog.dialog?.close(); chatLog.dialog = null; renderChatLogBar(); }});
      renderChatLogBar();
    }}));
}
function renderChatLog() {
  document.querySelector("[data-chat-log]")?.setAttribute("aria-pressed", String(chatLog.selecting));
  const section = main.querySelector("[data-sitemap-chat][data-full]");
  if (!section) return;
  for (const item of section.querySelectorAll(".sitemap-chat-line[data-id]")) {
    item.classList.toggle("is-selectable", chatLog.selecting);
    if (chatLog.selecting) item.setAttribute("aria-selected", String(chatLog.ids.has(item.dataset.id)));
    else item.removeAttribute("aria-selected");
  }
  const form = section.querySelector(".sitemap-chat-form");
  if (form) form.hidden = chatLog.selecting;
  if (!chatLog.selecting) { chatLog.bar?.remove(); chatLog.bar = null; return; }
  chatLog.bar ??= element("div", {class: "chat-log-bar sitemap-chat-log", "data-client-only": ""});
  if (!section.contains(chatLog.bar)) form ? form.before(chatLog.bar) : section.append(chatLog.bar);
  renderChatLogBar();
}
document.addEventListener("click", event => {
  if (event.target.closest?.("[data-chat-log]")) {
    if (chatLog.selecting) stopChatLog(); else { chatLog.selecting = true; renderChatLog(); }
    return;
  }
  const item = event.target.closest?.("#sitemap [data-sitemap-chat] .sitemap-chat-line.is-selectable");
  if (!item || chatLog.dialog || event.target.closest("a, button, form, input")) return;
  if (chatLog.ids.has(item.dataset.id)) chatLog.ids.delete(item.dataset.id); else chatLog.ids.add(item.dataset.id);
  renderChatLog();
});

// Enter: küldés, Shift+Enter: új sor (mint a szerkesztő csevegőjében).
document.addEventListener("keydown", event => {
  const area = event.target.closest?.("#sitemap .sitemap-chat-form textarea");
  if (!area || event.key !== "Enter" || event.shiftKey || event.isComposing) return;
  event.preventDefault();
  if (area.value.trim()) area.form.requestSubmit();
});

// Az oldal részeinek cseréje egy lekért oldalból (változáskor, illetve a mutatott lap váltásakor).
const sections = ["[data-current-document]", "[data-sitemap-log]", "[data-sitemap-tree]", "[data-sitemap-webs]", "[data-sitemap-folders]", "[data-sitemap-users]",
  "[data-sitemap-settings]", "[data-sitemap-chat]"];
// Élő frissítéskor minden rész helyben igazodik (csak a változott kártya, üzenet, Log-sor frissül). A felhasználó saját
// beküldött űrlapja után (`submitted`) a beállítások és a csevegés cserével jön: ott friss, üres mezők kellenek.
const imageSections = new Set(["[data-current-document]", "[data-sitemap-tree]", "[data-sitemap-webs]", "[data-sitemap-folders]"]);
function adopt(page, {submitted = false} = {}) {
  const next = page.querySelector("#sitemap");
  if (!next) return false;
  // A csevegés-szekció megjelenik / eltűnik (pl. kijelentkezve): a jobb sáv tetejére kerül, illetve kikerül.
  const chat = main.querySelector("[data-sitemap-chat]"), nextChat = next.querySelector("[data-sitemap-chat]");
  if (chat && !nextChat) chat.remove();
  else if (!chat && nextChat) main.querySelector(".sitemap-main")?.prepend(nextChat);
  const users = main.querySelector("[data-sitemap-users]"), nextUsers = next.querySelector("[data-sitemap-users]");
  if (users && !nextUsers) users.remove();
  else if (!users && nextUsers) main.querySelector(".sitemap-main")?.prepend(nextUsers);
  // A Szerkesztők kezelése panel nyitva marad, ha a felhasználó lenyitotta (az élő frissítés nem csukja be).
  const editorsOpen = main.querySelector("[data-editor-manager]")?.open;
  // A csevegés félig megírt üzenete (és a fókusz) megmarad, ha közben más üzenete érkezik – ugyanabban a projektben.
  const typing = main.querySelector("[data-sitemap-chat] textarea");
  const draft = typing && !typing.dataset.sending && nextChat?.dataset.chatProject === chat?.dataset.chatProject ? {text: typing.value, focused: document.activeElement === typing} : null;
  // A képes részek (lapkártyák, fa, weboldalak, mappák, a mutatott lap) helyben igazítva: csak a változott kártya frissül.
  for (const selector of sections) updateSection(main, next, selector, {inPlace: !submitted || imageSections.has(selector)});
  const editors = main.querySelector("[data-editor-manager]");
  if (editors && editorsOpen) editors.open = true;
  revealScripted();
  paintPeople();
  const area = main.querySelector("[data-sitemap-chat] textarea");
  if (area && draft?.text && !area.value) area.value = draft.text;
  if (area && draft?.focused) area.focus();
  mountChat();
  filterChat();
  renderChatLog();
  Object.assign(main.dataset, next.dataset);
  if (document.title !== page.title) document.title = page.title;
  return true;
}

// Változáskor az oldal újra lekérve, a részei helyben cserélve (a kártyák képe csak új bélyegképnél változik: a lap
// szerkesztése közben a régi marad, a kép az utolsó résztvevő kilépésekor készül újra). Szerkesztés közben ritkítva: a frissítés a
// változások után 3 mp csendet vár, de folyamatos szerkesztésnél is legalább 10 mp-enként megjön; nyugalomból jövő egyetlen
// változás (pl. a lap elhagyása után elkészült bélyegkép) fél mp után.
watchPageUpdates(async (signal, incoming) => {
  const {response, page} = incoming ?? await fetchPage(signal);
  if (signal?.aborted) return;
  if (response.status >= 500) throw new Error("Az oldal nem érhető el.");
  const next = page.querySelector("#sitemap");
  if (response.redirected || !next) { location.reload(); return; }
  if (next.dataset.editable !== main.dataset.editable || next.dataset.member !== main.dataset.member) { location.reload(); return; }
  if (!adopt(page)) { location.reload(); return; }
  const header = document.querySelector(".site-header"), nextHeader = page.querySelector(".site-header");
  if (header && nextHeader) for (const selector of [".header-left", ".header-parent", ".header-actions"]) updateSection(header, nextHeader, selector);
}, {quiet: 3000, maxWait: 10000});

// Mappaváltás újratöltés nélkül: a fa mappái, a fájlok útvonala, a fejléc útvonala és Fel gombja egy másik mappa
// oldaltérképére visznek. Szkripttel az oldal lekérve, a fő rész és a fejléc helyben cserélődik (a változásfigyelés az új
// mappára iratkozik át, a cím az előzményekbe kerül); szkript nélkül ugyanezek sima linkek. Ha a cél nem oldaltérkép
// (pl. belépés, jelszó), a böngésző rendesen megnyitja.
// Sima bal kattintás (módosító nélkül): a Ctrl / Cmd / Shift / Alt kattintás a böngészőé (új lap, ablak, letöltés).
const plainClick = event => event.button === 0 && !event.ctrlKey && !event.metaKey && !event.shiftKey && !event.altKey;
const folderLink = event => {
  const link = event.target.closest?.("a[href]");
  if (!link || link.target || link.origin !== location.origin) return null;
  return link.matches("#sitemap .tree-folder > summary > a, #sitemap a.file-path, .site-header a.crumb, .site-header a.nav-up") ? link : null;
};
let navigating = null;
async function openFolder(address, push) {
  const turn = navigating = {};
  try {
    const response = await fetch(address, {cache: "no-store"});
    if (turn !== navigating) return;
    const page = new DOMParser().parseFromString(await response.text(), "text/html");
    const next = page.querySelector("#sitemap");
    if (!response.ok || response.redirected || !next) { location.assign(address); return; }
    // A két mappában közös képek (pl. a főlap kártyája) a helyükön maradnak, nem villannak.
    keepImages(main, next);
    main.replaceWith(next);
    main = next;
    revealScripted();
    paintPeople();
    mountChat();
    const header = document.querySelector(".site-header"), nextHeader = page.querySelector(".site-header");
    if (header && nextHeader) header.replaceWith(nextHeader);
    const meta = document.querySelector('meta[name="thinknodes-updates"]'), nextMeta = page.querySelector('meta[name="thinknodes-updates"]');
    if (meta && nextMeta) meta.replaceWith(nextMeta);
    for (const [name, value] of [["og:title"], ["og:image"], ["og:url"], ["og:description"]].map(([p]) => [p, page.querySelector(`meta[property="${p}"]`)])) {
      const current = document.querySelector(`meta[property="${name}"]`);
      if (current && value) current.replaceWith(value); else if (current) current.remove();
    }
    document.title = page.title;
    if (push) history.pushState({sitemap: true}, "", address);
    scrollTo(0, 0);
    restartPageUpdates();
    visit();
  } catch { location.assign(address); }
}
document.addEventListener("click", event => {
  const link = folderLink(event);
  if (!link || !plainClick(event)) return;
  event.preventDefault();
  openFolder(link.href, true);
});
window.addEventListener("popstate", () => openFolder(location.href, false));

// A Projekt beállítások űrlapjai (beállító gombok, jelszó, Szerkesztők kezelése) és a csevegés: JavaScript nélkül sima űrlapok (a
// szerver ide irányít vissza); szkripttel újratöltés nélkül mennek, és a válaszoldalból az oldal részei cserélődnek.
document.addEventListener("submit", event => {
  const form = event.target;
  // Megerősítést kérő űrlap (pl. fájl lomtárba): elutasításnál nem megy el.
  if (form instanceof HTMLFormElement && form.dataset.confirm && form.closest("#sitemap") && !confirm(form.dataset.confirm)) {
    event.preventDefault();
    return;
  }
  // Az átnevezés űrlapja (`data-full-submit`) rendesen megy: utána a projekt új címe töltődik be.
  if (!(form instanceof HTMLFormElement) || event.defaultPrevented || !isPost(form) || form.matches("[data-full-submit]")
    || !form.closest("#sitemap :is([data-sitemap-settings], [data-sitemap-chat], [data-sitemap-tree], [data-sitemap-webs], [data-sitemap-folders])")) return;
  // Csevegés: szkripttel a könnyű csevegés-címre megy (nem az űrlap visszairányítása, ami az egész oldalt adná vissza),
  // utána csak a szekció frissül.
  const chatSection = form.closest("[data-sitemap-chat]");
  // Üzenet törlése (a Chat oldalon): megerősítés, a könnyű csevegés-címre, utána a szekció frissül.
  if (chatSection && form.matches("[data-chat-delete]")) {
    event.preventDefault();
    const id = form.elements.delete?.value;
    if (!id || !confirm("Törlöd az üzenetet?")) return;
    fetch("/api/chat/" + chatSection.dataset.chatProject, {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": main.dataset.csrf ?? ""},
      body: JSON.stringify({delete: id})}).then(async response => {
      if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason || "Az üzenet nem törlődött.");
      await refreshChat();
    }).catch(error => alert(error.message));
    return;
  }
  if (chatSection) {
    event.preventDefault();
    const area = form.querySelector("textarea"), button = form.querySelector("button[type=submit]");
    const text = area?.value.trim();
    if (!text || button?.disabled) return;
    area.dataset.sending = "1";
    if (button) button.disabled = true;
    fetch("/api/chat/" + chatSection.dataset.chatProject, {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": main.dataset.csrf ?? ""},
      body: JSON.stringify({text})}).then(async response => {
      if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason || "Az üzenet nem ment el.");
      // A mező helyben marad (a szekció nem cserélődik): az elküldött szöveg innen törlődik, a fókusz marad.
      if (area.value.trim() === text) area.value = "";
      delete area.dataset.sending;
      if (button?.isConnected) button.disabled = false;
      await refreshChat();
    }).catch(error => {
      alert(error.message);
      delete area.dataset.sending;
      if (button?.isConnected) button.disabled = false;
    });
    return;
  }
  submitInPlace(event, page => adopt(page, {submitted: true}));
});

// A Projekt beállítások ablaka (`?tab=set`, account.js teszi modálissá): bezáráskor a cím `tab` paramétere (és a
// panel visszajelzései: `err`, `team`) lekerül, így az élő frissítés nem nyitja újra.
document.addEventListener("close", event => {
  // A modálissá tétel (account.js: close + showModal) is kivált egy „close” eseményt: akkor az ablak már újra nyitva.
  if (!(event.target instanceof HTMLDialogElement) || event.target.id !== "project-settings" || event.target.open) return;
  const url = new URL(location.href);
  if (!url.searchParams.has("tab")) return;
  url.searchParams.delete("tab");
  url.searchParams.delete("err");
  url.searchParams.delete("team");
  history.replaceState(history.state, "", url.pathname + url.search);
}, true);

// Szerkesztők: a felirat gomb a Projekt beállításokat nyitja, benne a Szerkesztők kezelését (a projekt oldalán helyben;
// máshol a projekt oldalára visz, ahol az ablak nyitva jön).
document.addEventListener("click", event => {
  const opener = event.target.closest?.("#sitemap [data-open-editors]");
  const dialog = document.getElementById("project-settings");
  if (!opener || !dialog || event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  if (!dialog.open) dialog.showModal();
  const editors = document.getElementById("sitemap-editors");
  if (editors) { editors.open = true; editors.scrollIntoView({block: "nearest"}); }
});

// Szerkesztők: a név (gomb vagy sima név) megemlítve (@név) a csevegés üzenetmezőjébe kerül, mint a szerkesztőben.
document.addEventListener("click", event => {
  const person = event.target.closest?.("#sitemap [data-mention]");
  const area = main.querySelector("[data-sitemap-chat] textarea");
  if (!person || !area) return;
  const mention = "@" + person.dataset.mention + " ";
  const before = area.value && !/\s$/.test(area.value) ? " " : "";
  if (!area.value.includes(mention.trim())) area.value += before + mention;
  area.focus();
  area.setSelectionRange(area.value.length, area.value.length);
});

// Jelenlét: az oldaltérkép nézője is látszik a projekt Felhasználók szekciójában (Collaboration `visit`). 20 mp-enként
// jelentkezik (rejtett lapfülön is, ritkábban nem kell); a lap bezárásakor kijelentkezik (sendBeacon). Mappaváltáskor a
// projekt az új címből jön.
const visitClient = crypto.randomUUID?.() ?? String(Math.random()).slice(2);
const projectOf = () => location.pathname.split("/")[1] ?? "";
// A nézett mappa (a projekt utáni rész) és a fókusz: a többiek felugró ablakában ez látszik (peer-popup.js); háttérben
// (másik ablak vagy fül előtérben) a gomb szürke.
const folderOf = () => location.pathname.split("/").slice(2).filter(Boolean).map(part => { try { return decodeURIComponent(part); } catch { return part; } }).join("/");
const visitAway = () => document.hidden || !document.hasFocus();
let reportedAway = null;
function visit(leave = false) {
  const project = projectOf();
  if (!project) return;
  reportedAway = visitAway();
  const body = new URLSearchParams({client: visitClient, csrf: main.dataset.csrf ?? "", folder: folderOf(), away: reportedAway ? "1" : "0",
    view: main.dataset.view ?? "map"});
  if (leave) { body.set("leave", "1"); navigator.sendBeacon?.("/api/sitemap-presence/" + project, body); return; }
  fetch("/api/sitemap-presence/" + project, {method: "POST", body, cache: "no-store"})
    .then(response => response.status === 200 ? response.json() : null)
    .then(result => { if (Array.isArray(result?.invites)) showInvites(project, result.invites); })
    .catch(() => {});
}

// Meghívás a munkalapra (docs/google-avatar-plan.md, 9. pont): a jelentkezés válasza hozza a nekem szóló meghívókat;
// felül sáv „Odamegyek” / „Most nem” gombbal. Elfogadáskor a lap a meghívó nézetével nyílik meg (a szerkesztő a
// sessionStorage-ból veszi át, mint a saját meghívósávjánál).
usePhotos(!!main.dataset.csrf);
const answeredInvites = new Set();
let inviteBar = null;
function showInvites(project, list) {
  const invite = list.find(item => !answeredInvites.has(item.id) && item.expires > Date.now());
  if (!invite) { inviteBar?.remove(); inviteBar = null; return; }
  if (inviteBar?.dataset.invite === invite.id) return;
  inviteBar?.remove();
  const bar = inviteBar = document.createElement("div");
  bar.className = "presentation-bar handover-bar invite-bar sitemap-invite";
  bar.dataset.invite = invite.id;
  bar.setAttribute("role", "alertdialog");
  bar.setAttribute("aria-label", "Meghívás a munkalapra");
  const text = document.createElement("span");
  text.textContent = (invite.display || invite.from) + " meghív" + (invite.agent ? " (MI-ügynökön keresztül)" : "") + " a(z) „" + invite.title + "” lapra.";
  const answer = async accept => {
    answeredInvites.add(invite.id);
    bar.remove();
    if (inviteBar === bar) inviteBar = null;
    try {
      await fetch("/api/invite-answer/" + project, {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": main.dataset.csrf ?? ""},
        body: JSON.stringify({id: invite.id, accept})});
    } catch {}
    if (!accept) return;
    try { sessionStorage.setItem("thinknodes:invite-view", JSON.stringify({sheet: invite.sheet, view: invite.view, at: Date.now()})); } catch {}
    if (invite.sheet.startsWith("/") && !invite.sheet.startsWith("//")) location.assign(invite.sheet);
  };
  const go = document.createElement("button"), later = document.createElement("button");
  go.type = later.type = "button";
  go.className = later.className = "button";
  go.textContent = "Odamegyek";
  later.textContent = "Most nem";
  go.addEventListener("click", () => answer(true));
  later.addEventListener("click", () => answer(false));
  bar.append(avatarSymbol(invite.avatar || 1, invite.color, "peer-avatar", invite.photo), text, go, later);
  document.body.append(bar);
  // Lejáratkor eltűnik.
  setTimeout(() => { if (inviteBar === bar) { bar.remove(); inviteBar = null; } }, Math.max(1000, invite.expires - Date.now()));
}
visit();
setInterval(() => visit(), 20000);
window.addEventListener("pagehide", () => visit(true));
// Fókuszváltáskor azonnal (nem a következő 20 mp-es jelentkezéskor).
const focusChanged = () => setTimeout(() => { if (visitAway() !== reportedAway) visit(); });
for (const type of ["focus", "blur"]) window.addEventListener(type, focusChanged);
document.addEventListener("visibilitychange", focusChanged);
window.addEventListener("pageshow", event => { if (event.persisted) visit(); });

// Feltöltés egy mappába (Server.swift: a vászon alatti „Feltöltés” gomb, a fa mappáinak „⋯” menüje, ráejtés a vászon alatti
// részre vagy a fában egy mappára). Egy út mindenre: a .thnode új lap (/api/sheet-upload), a ThinkNodes-csomag (.zip) az
// importálás ablaka, a mappa (ráejtve) a mappafeltöltés (weboldalas mappánál a kérdéssel), minden más a mappa fájljai
// közé – 12 MiB-ig a megszokott ellenőrzéssel (/api/attachment), nagyobb fájl streamelve (/api/folder-upload, legfeljebb
// 4 GiB). A haladás alul, rövid üzenetben látszik; utána az oldal részei helyben frissülnek.
const smallUpload = 12 * 1024 * 1024;
const isSheetFile = file => /\.thnode$/i.test(file.name);
const isZipFile = file => /\.zip$/i.test(file.name);
let uploading = false, statusBox = null;
function uploadStatus(text) {
  if (!text) { statusBox?.remove(); statusBox = null; return; }
  if (!statusBox) {
    statusBox = document.createElement("div");
    statusBox.className = "sheet-move-notice panel upload-status";
    statusBox.setAttribute("role", "status");
    document.body.append(statusBox);
  }
  statusBox.textContent = text;
}
async function uploadInto(folder, {files = [], folders = []} = {}) {
  if (uploading || !folder || (!files.length && !folders.length)) return;
  uploading = true;
  const failed = [];
  let changed = false, placed = null;
  try {
    const sheets = [], rest = [];
    for (const file of files) (isSheetFile(file) || (isZipFile(file) && await isPackageZip(file)) ? sheets : rest).push(file);
    for (const [index, file] of rest.entries()) {
      uploadStatus("Feltöltés: " + (index + 1) + " / " + rest.length + " – " + file.name);
      try {
        // Önálló HTML: saját .web mappa; weboldalas ZIP: .web (mint a vásznon) – a weboldal nélküli ZIP sima fájl marad.
        if (isHTMLFile(file)) {
          await uploadFolderAsWeb(singlePageFolder(file), folder, main.dataset.csrf ?? "");
          changed = true;
          continue;
        }
        if (isZipFile(file) && file.size <= 100 * 1024 * 1024) {
          const web = await fetch("/api/web-archive/" + folder + "?name=" + encodeURIComponent(file.name), {method: "POST",
            headers: {"X-CSRF-Token": main.dataset.csrf ?? "", "Content-Type": "application/zip"}, body: file});
          if (web.ok) { changed = true; continue; }
          if (!web.headers.has("X-ThinkNodes-Not-Website")) throw Error((await web.json().catch(() => ({}))).reason || "sikertelen");
        }
        const endpoint = file.size <= smallUpload ? "/api/attachment/" : "/api/folder-upload/";
        const response = await fetch(endpoint + folder + "?name=" + encodeURIComponent(file.name), {method: "POST",
          headers: {"X-CSRF-Token": main.dataset.csrf ?? "", "Content-Type": "application/octet-stream"}, body: file});
        if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason || "sikertelen");
        changed = true;
      } catch (error) { failed.push(file.name + ": " + error.message); }
    }
    for (const file of sheets) {
      uploadStatus("Lap feltöltése: " + file.name);
      try {
        if (isZipFile(file)) {
          uploadStatus(null);
          if (await importPackage(file, {target: folder, csrf: main.dataset.csrf ?? ""})) changed = true;
          continue;
        }
        const response = await fetch("/api/sheet-upload/" + folder + "?name=" + encodeURIComponent(file.name), {method: "POST",
          headers: {"X-CSRF-Token": main.dataset.csrf ?? "", "Content-Type": "application/octet-stream"}, body: file});
        const reply = await response.json().catch(() => ({}));
        if (!response.ok) throw Error(reply.reason || "sikertelen");
        placed = reply;
        changed = true;
      } catch (error) { failed.push(file.name + ": " + error.message); }
    }
    for (const source of folders) {
      try {
        uploadStatus("Mappa beolvasása: " + source.name);
        const read = source.isDirectory ? await readFolder(source) : source;
        const result = await uploadFolder(read, {folder, csrf: main.dataset.csrf,
          progress: (done, total, name) => uploadStatus("Feltöltés: " + read.name + " – " + done + " / " + total + (name ? " – " + name : ""))});
        if (!result) continue;
        changed = true;
        failed.push(...(result.failed ?? []).map(line => read.name + "/" + line));
      } catch (error) { failed.push(source.name + ": " + error.message); }
    }
    uploadStatus(null);
    if (failed.length) alert("Nem sikerült feltölteni:\n" + failed.slice(0, 30).join("\n") + (failed.length > 30 ? "\n… és még " + (failed.length - 30) : ""));
    // Egy feltöltött lap: az látszik a megtekintőben (ha a mappa ennek az oldalnak a része).
    const page = main.dataset.folder ?? "";
    if (placed?.sheet && (folder === page || folder.startsWith(page + "/"))) {
      const relative = folder === page ? placed.sheet : decodeURIComponent(folder.slice(page.length + 1)) + "/" + placed.sheet;
      location.assign("/" + page + "/?map&page=" + relative.split("/").map(encodeURIComponent).join("/"));
      return;
    }
    if (changed) { const current = await fetchPage(); if (!adopt(current.page)) location.reload(); }
  } finally {
    uploading = false;
    uploadStatus(null);
  }
}
// A „Feltöltés” gomb (szkript nélkül lenyíló űrlap) és a fa „⋯” menüjének „Feltöltés a mappába” pontja: fájlválasztó.
document.addEventListener("click", event => {
  const opener = event.target.closest?.(".upload-open");
  if (!opener || !main.contains(opener)) return;
  event.preventDefault();
  closePopups();
  const input = document.createElement("input");
  Object.assign(input, {type: "file", multiple: true, hidden: true});
  input.addEventListener("change", () => { uploadInto(opener.dataset.folder, {files: [...input.files]}); input.remove(); });
  input.addEventListener("cancel", () => input.remove());
  document.body.append(input);
  input.click();
});

// A .web mappa a fában (docs/web-frissites-plan.md 5.): a „Feltöltés ide” (a .web egy mappájába, az azonos nevű fájlt
// cseréli) és a fájl „Csere…” pontja (a választott fájl a régi nevén kerül a helyére), illetve a .web mappájára ejtett
// fájlok (/api/web-file `dir`). Utána a nyitott szerkesztők újratöltik az oldalt (a szerver jelzi).
async function uploadIntoWeb(holder, dir, files, name = null) {
  const web = holder.closest("#sitemap [data-web]");
  if (!web || uploading || !files.length) return;
  uploading = true;
  const failed = [];
  try {
    for (const [index, file] of files.entries()) {
      uploadStatus("Feltöltés a weboldalba: " + (index + 1) + " / " + files.length + " – " + file.name);
      try { await writeWebFile(web.dataset.webFolder, main.dataset.csrf ?? "", web.dataset.web, file, {dir, name: name ?? file.name}); }
      catch (error) { failed.push(error.message); }
    }
    uploadStatus(null);
    if (failed.length) alert("Nem sikerült feltölteni:\n" + failed.slice(0, 30).join("\n"));
    const current = await fetchPage();
    if (!adopt(current.page)) location.reload();
  } finally {
    uploading = false;
    uploadStatus(null);
  }
}
document.addEventListener("click", event => {
  const opener = event.target.closest?.(".web-upload-open");
  if (!opener || !main.contains(opener)) return;
  event.preventDefault();
  closePopups();
  const name = opener.dataset.webName ?? null;
  const input = document.createElement("input");
  Object.assign(input, {type: "file", multiple: !name, hidden: true});
  input.addEventListener("change", () => { uploadIntoWeb(opener, opener.dataset.webDir ?? "", [...input.files], name); input.remove(); });
  input.addEventListener("cancel", () => input.remove());
  document.body.append(input);
  input.click();
});
// A .web mappák és a Weboldalak szekció nyitott / csukott állapota az élő frissítés (a rész cseréje) után is megmarad.
const webStates = new Map();
document.addEventListener("toggle", event => {
  const item = event.target;
  if (item instanceof HTMLDetailsElement && item.dataset.webKey) webStates.set(item.dataset.webKey, item.open);
}, true);
window.addEventListener("thinknodes-page-updated", () => {
  for (const item of main.querySelectorAll("details[data-web-key]")) {
    const open = webStates.get(item.dataset.webKey);
    if (open !== undefined && item.open !== open) item.open = open;
  }
});

// Ráejtés: a célpont a vászon alatti rész (a megnyitott mappa) vagy a fában egy mappa (`data-drop-folder`); a célpont
// kiemelődik, amint a fájl fölé ér (a `dragenter` is elfogadja – különben a Safari egy ideig a `body`-t tekinti célnak).
// Ahol a kérő nem tölthet fel (vendég, nem tag, zárolt – a szerver adja az okot: `data-upload-denied`), üzenetet kap. Az
// oldal más részén a böngésző nem nyitja meg a fájlt, de feltöltés sincs.
const dragsFiles = event => !!event.dataTransfer?.types.includes("Files");
function uploadTarget(event) {
  const element = event.target?.nodeType === 1 ? event.target : event.target?.parentElement;
  // A kezelhető .web (vagy egy mappája): a fájlok oda kerülnek.
  const web = element?.closest("#sitemap [data-web-dir]");
  if (web) return {holder: web, web: true, dir: web.dataset.webDir, allowed: true};
  const holder = element?.closest("#sitemap [data-drop-folder]");
  return holder ? {holder, folder: holder.dataset.dropFolder, allowed: holder.dataset.upload === "true"} : null;
}
function overUploadTarget(event) {
  if (!dragsFiles(event) || draggedSheet) return;
  event.preventDefault();
  const target = uploadTarget(event);
  highlight(target?.allowed ? target.holder : null);
  event.dataTransfer.dropEffect = target?.allowed ? "copy" : "none";
}
document.addEventListener("dragenter", overUploadTarget);
document.addEventListener("dragover", overUploadTarget);
document.addEventListener("dragleave", event => { if (dragsFiles(event) && !event.relatedTarget) highlight(null); });
document.addEventListener("drop", event => {
  if (!dragsFiles(event) || draggedSheet) return;
  event.preventDefault();
  highlight(null);
  const target = uploadTarget(event);
  if (!target) return;
  if (!target.allowed) { alert("Nem tölthetsz fel ide. " + (main.dataset.uploadDenied ?? "")); return; }
  // A ráejtett mappák (szinkron kell kiolvasni őket) a mappafeltöltésbe, a fájlok a szokott útra.
  const {folders, files} = droppedItems(event.dataTransfer);
  if (target.web) {
    if (folders.length) alert("A weboldalba csak fájlok ejthetők; mappát az „Új mappa” után fájlonként, vagy a dobozon a Weboldal frissítésével (teljes csere) lehet feltenni.");
    uploadIntoWeb(target.holder, target.dir, files);
    return;
  }
  uploadInto(target.folder, {files, folders});
});

// Felugró menük (a fájlok és mappák „⋯” menüje, a lap Tulajdonságai, Új munkalap / Új mappa / Feltöltés, Lomtár): egyszerre
// egy van nyitva; kívülre kattintva vagy Esc-re bezárul. Ha alul nem fér el, a gomb fölött nyílik (`opens-up`).
const popupSelector = "#sitemap details:is(.file-actions, .new-item)";
function closePopups(except = null) {
  for (const popup of document.querySelectorAll(popupSelector + "[open]")) if (popup !== except && !popup.contains(except)) popup.open = false;
}
document.addEventListener("toggle", event => {
  const popup = event.target;
  if (!(popup instanceof HTMLDetailsElement) || !popup.matches(popupSelector)) return;
  if (!popup.open) {
    // Az egér helyén nyílt helyi menü bezárult: a panel visszakapja a szokott helyét.
    if (popup.classList.contains("at-pointer")) {
      popup.classList.remove("at-pointer");
      const panel = popup.querySelector(":scope > .file-actions-panel");
      if (panel) panel.style.left = panel.style.top = "";
    }
    return;
  }
  closePopups(popup);
  // A fájl áthelyezésének célmappái: az oldal egyetlen listájából (Server.swift fileActions `pick`), a fájl saját mappája nélkül.
  for (const select of popup.querySelectorAll("select[data-move-targets]")) {
    if (select.options.length) continue;
    const template = document.querySelector("#move-targets");
    for (const option of template?.content.querySelectorAll("option") ?? []) {
      if (option.value !== select.dataset.exclude) select.append(option.cloneNode(true));
    }
  }
  popup.classList.remove("opens-up");
  const panel = popup.querySelector(":scope > :is(.file-actions-panel, .new-item-form)");
  if (!panel || popup.matches(".sheet-properties, .at-pointer")) return;
  const below = window.innerHeight - popup.getBoundingClientRect().bottom, above = popup.getBoundingClientRect().top;
  if (panel.getBoundingClientRect().height + 12 > below && above > below) popup.classList.add("opens-up");
}, true);
document.addEventListener("pointerdown", event => {
  const inside = event.target.closest?.(popupSelector);
  closePopups(inside ?? null);
});

// Helyi menü (2026-12-08): a fájl sorára, illetve a mappa (és a weboldal mappájának) sorára jobb gombbal
// kattintva a „⋯” menü panelje nyílik az egér helyén – a gomb maga szkripttel nem látszik (app.css `context-menus`).
// Billentyűvel (helyi menü gomb, Shift+F10) a sor bal alsó sarkánál, érintéssel hosszú nyomásra (lent). Ahol nincs menü
// (nincs jogod), a böngészőé marad.
function contextPopup(target) {
  const row = target.closest?.("#sitemap .tree-files > li");
  if (row) return row.querySelector(":scope > .file-actions");
  const summary = target.closest?.("#sitemap .tree-folder > summary");
  const holder = summary?.parentElement.parentElement;
  return holder?.matches(".folder-entry, .web-entry") ? holder.querySelector(":scope > .folder-actions") : null;
}
// A menü megnyitása a megadott pontnál (a képernyő szélén belül tartva). `focus`: billentyűvel nyitva az első mező kapja
// a fókuszt (egérrel és érintéssel nem – érintésnél a billentyűzet felugrana).
function openAtPointer(popup, x, y, focus) {
  const panel = popup.querySelector(":scope > .file-actions-panel");
  if (!panel) return false;
  closePopups();
  popup.classList.add("at-pointer");
  popup.open = true;
  const size = panel.getBoundingClientRect();
  panel.style.left = Math.max(8, Math.min(x, innerWidth - size.width - 8)) + "px";
  panel.style.top = (y + size.height + 8 > innerHeight ? Math.max(8, y - size.height) : y) + "px";
  if (focus) panel.querySelector("input:not([type=hidden]), select, button")?.focus({preventScroll: true});
  return true;
}
const menuReady = popup => popup && !popup.hidden && main.classList.contains("context-menus");
document.addEventListener("contextmenu", event => {
  const popup = contextPopup(event.target);
  if (!menuReady(popup)) return;
  event.preventDefault();
  // Androidon a hosszú nyomás maga is `contextmenu`-t küld: ha a menü már nyitva van (lent), nem nyílik újra.
  if (popup.open && popup.classList.contains("at-pointer")) return;
  let x = event.clientX, y = event.clientY;
  const keyboard = !x && !y;
  if (keyboard) {
    const box = (event.target.closest("li, summary") ?? event.target).getBoundingClientRect();
    x = box.left; y = box.bottom;
  }
  openAtPointer(popup, x, y, keyboard);
});
// Érintésre: hosszú nyomás (kb. fél másodperc) a fájl vagy mappa során – az iPad / iPhone Safari nem küld `contextmenu`-t.
// Elmozduló ujj (görgetés) vagy korábbi felengedés nem nyitja meg; a megnyitás után a felengedés nem követi a linket.
const pressDelay = 500, pressSlop = 10;
let press = null, swallowClick = 0;
function cancelPress() { if (press) { clearTimeout(press.timer); press = null; } }
document.addEventListener("pointerdown", event => {
  cancelPress();
  if (event.pointerType !== "touch" || !event.isPrimary) return;
  const popup = contextPopup(event.target);
  if (!menuReady(popup)) return;
  const {clientX: x, clientY: y} = event;
  press = {x, y, timer: setTimeout(() => {
    press = null;
    if (popup.open && popup.classList.contains("at-pointer")) return;
    if (openAtPointer(popup, x, y + 16, false)) swallowClick = Date.now();
  }, pressDelay)};
}, true);
document.addEventListener("pointermove", event => {
  if (press && Math.hypot(event.clientX - press.x, event.clientY - press.y) > pressSlop) cancelPress();
}, {passive: true});
for (const type of ["pointerup", "pointercancel"]) document.addEventListener(type, cancelPress, true);
document.addEventListener("click", event => {
  if (!swallowClick || Date.now() - swallowClick > 1500) return;
  // A nyomás felengedése utáni kattintás akkor is elnyelve, ha a frissen nyílt panel egyik gombjára esne.
  swallowClick = 0;
  event.preventDefault();
  event.stopPropagation();
}, true);
// Görgetéskor az egér helyén nyílt menü bezárul (a helye a képernyőhöz kötött, a sor elmozdulna alóla).
addEventListener("scroll", () => { cancelPress(); for (const popup of document.querySelectorAll("#sitemap details.at-pointer[open]")) popup.open = false; }, {passive: true});
document.addEventListener("keydown", event => {
  if (event.key !== "Escape" || !document.querySelector(popupSelector + "[open]")) return;
  closePopups();
  event.preventDefault();
});

// Lap áthelyezése áthúzással (sheet-move.js): a kezelhető kártya (a főlapé is) a vászon alatti lapsorra (a megnyitott
// mappa), a Mappák fájának egy mappájára vagy a fejléc útvonalának egy mappájára (Fel gomb is) húzható. A célpont
// kiemelődik; a lap saját mappája nem célpont. Alt-tal (elengedéskor nyomva) a lap másolata kerül oda – a saját mappájába
// is –, a mutató a böngésző másoló kurzora (mint a szerkesztőben a doboz klónozásakor). Szkript nélkül nincs húzás.
// A célpont a `dragenter`-ben is elfogad: enélkül a böngésző (a szabvány szerint, a Safari szigorúan) a `body`-t tekinti
// célnak, és a `dragover` késve, csak a következő elemváltáskor ér a mappához – a kiemelés késett.
const sheetType = "application/x-thinknodes-sheet";
const cardOf = event => event.target.closest?.("#sitemap .tree-sheet > a.sub-preview[data-path]");
let draggedSheet = null;
const crumbFolder = link => {
  if (link.origin !== location.origin) return null;
  const folder = link.pathname.slice(1).replace(/\/$/, "");
  return folder && folder.split("/")[0] === draggedSheet?.path.split("/")[0] ? folder : null;
};
function sheetDropTarget(event) {
  if (!draggedSheet) return null;
  const element = event.target?.nodeType === 1 ? event.target : event.target?.parentElement;
  const crumb = element?.closest(".site-header a.crumb, .site-header a.nav-up");
  const holder = crumb ?? element?.closest("#sitemap [data-drop-folder]");
  const folder = crumb ? crumbFolder(crumb) : holder?.dataset.dropFolder;
  return holder && folder && (folder !== draggedSheet.folder || event.altKey) ? {holder, folder} : null;
}
let highlighted = null;
function highlight(element) {
  if (highlighted === element) return;
  highlighted?.classList.remove("is-sheet-drop-target");
  highlighted = element;
  element?.classList.add("is-sheet-drop-target");
}
document.addEventListener("dragstart", event => {
  const card = cardOf(event);
  if (!card || !card.dataset.path || card.dataset.manage !== "true") return;
  const path = card.dataset.path;
  draggedSheet = {path, folder: path.split("/").slice(0, -1).join("/"), title: card.dataset.title};
  event.dataTransfer.setData(sheetType, path);
  event.dataTransfer.effectAllowed = "copyMove";
  main.classList.add("is-moving-sheet");
});
function overSheetTarget(event) {
  if (!draggedSheet) return;
  const target = sheetDropTarget(event);
  highlight(target?.holder ?? null);
  if (!target) return;
  event.preventDefault();
  event.dataTransfer.dropEffect = event.altKey ? "copy" : "move";
}
document.addEventListener("dragenter", overSheetTarget);
document.addEventListener("dragover", overSheetTarget);
document.addEventListener("drop", event => {
  const target = sheetDropTarget(event);
  if (!target) return;
  event.preventDefault();
  const sheet = draggedSheet;
  const options = {csrf: main.dataset.csrf, title: sheet.title};
  if (event.altKey) copySheet(sheet.path, target.folder, options); else moveSheet(sheet.path, target.folder, options);
});
document.addEventListener("dragend", () => {
  draggedSheet = null;
  highlight(null);
  main.classList.remove("is-moving-sheet");
});
