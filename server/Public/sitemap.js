// A mappa oldaltérképe (Server.swift sitemapPage). Az oldal szkript nélkül is teljes: itt csak a
// fokozatos javítás van – a jobb oldali megtekintő keret (`<noscript><iframe>`) helyén sima kép, az oldal részei
// változáskor teljes újratöltés nélkül cserélődnek, és a kártyák helyi menüje (cards.js).
import {fetchPage, updateSection, watchPageUpdates, restartPageUpdates} from "./page-updates.js";
import {isPost, submitInPlace} from "./inplace-forms.js";
import "./cards.js";
import {importPackage, isPackageZip} from "./package.js";
import {copySheet, moveSheet} from "./sheet-move.js";
import {droppedItems, readFolder, uploadFolder} from "./folder-upload.js";

let main = document.querySelector("#sitemap");

// A megtekintő képe: a szerver rajza a revízióval címezve; a link a lap címe (szerkesztő).
function mountView(source = main) {
  const frame = main.querySelector(".sitemap-frame"), from = source.querySelector(".sitemap-frame");
  if (!frame || !from) return;
  // A keret mérete állandó (16 : 10, Server.swift): csak a kép cserélődik, a rajz arányosan illeszkedik bele.
  for (const key of ["viewSrc", "viewHref", "viewTitle"]) frame.dataset[key] = from.dataset[key] ?? "";
  let link = frame.querySelector("a.sitemap-picture");
  if (!link) {
    link = document.createElement("a");
    link.className = "sitemap-picture";
    link.append(document.createElement("img"));
    frame.append(link);
  }
  const image = link.firstElementChild;
  link.href = frame.dataset.viewHref;
  link.title = "Megnyitás";
  image.alt = frame.dataset.viewTitle;
  if (image.getAttribute("src") !== frame.dataset.viewSrc) image.setAttribute("src", frame.dataset.viewSrc);
  const background = frame.querySelector(".canvas-background rect"), next = from.querySelector(".canvas-background rect");
  if (background && next) background.setAttribute("fill", next.getAttribute("fill"));
}
mountView();
// Csak szkripttel működő gombok (pl. Mappa feltöltése): a szerver rejtve küldi őket.
const revealScripted = () => { for (const element of main.querySelectorAll("[data-needs-script][hidden]")) element.hidden = false; };
revealScripted();

// A Log sorainál a szerző nevének színe (a Log oldalán is szkript teszi rá: a stílus-attribútum tiltott).
function paintPeople() { for (const name of main.querySelectorAll(".track-person-name[data-color]")) name.style.color = name.dataset.color; }
paintPeople();

// Csevegés-szekció: a lista az aljára görgetve (a legújabb üzenet látszik), és a látott üzenetek olvasottak – a Fiókom
// oldal említései ettől tűnnek el (TrackRoutes / Chat.swift `markChatRead`).
let reportedChat = "";
function mountChat() {
  const section = main.querySelector("[data-sitemap-chat]");
  const list = section?.querySelector("[data-chat-list]");
  if (list) list.scrollTop = list.scrollHeight;
  // A projekt csevegés-csatornája: ha a szekció új feliratkozást hozott, a figyelés átáll.
  if ((section?.dataset.updatesId ?? "") !== watchedChat) watchChat();
  const last = section?.dataset.last, project = section?.dataset.chatProject;
  if (!last || !project || reportedChat === project + "|" + last) return;
  reportedChat = project + "|" + last;
  fetch("/api/chat-read/" + project, {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": main.dataset.csrf ?? ""},
    body: JSON.stringify({time: last})}).catch(() => { reportedChat = ""; });
}

// A szekció cseréje egy új példányra: a félig megírt üzenet (és a fókusz) megmarad, ha ugyanannak a projektnek a csevegése.
function replaceChat(current, next) {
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
  const query = current.dataset.sheet ? "?sheet=" + encodeURIComponent(current.dataset.sheet) : "";
  const response = await fetch("/api/chat-section/" + current.dataset.chatProject + query, {cache: "no-store", signal});
  if (!response.ok || signal?.aborted) return;
  const fragment = new DOMParser().parseFromString(await response.text(), "text/html");
  const next = fragment.querySelector("[data-sitemap-chat]");
  const now = main.querySelector("[data-sitemap-chat]");
  if (!next || !now || now.dataset.chatProject !== next.dataset.chatProject) return;
  // A Felhasználók szekció ugyanazzal a csatornával frissül (belépés, kilépés).
  const users = main.querySelector("[data-sitemap-users]"), nextUsers = fragment.querySelector("[data-sitemap-users]");
  if (users && nextUsers && !users.isEqualNode(nextUsers)) users.replaceWith(nextUsers);
  replaceChat(now, next);
  mountChat();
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
// Enter: küldés, Shift+Enter: új sor (mint a szerkesztő csevegőjében).
document.addEventListener("keydown", event => {
  const area = event.target.closest?.("#sitemap .sitemap-chat-form textarea");
  if (!area || event.key !== "Enter" || event.shiftKey || event.isComposing) return;
  event.preventDefault();
  if (area.value.trim()) area.form.requestSubmit();
});

// Az oldal részeinek cseréje egy lekért oldalból (változáskor, illetve a mutatott lap váltásakor).
const sections = ["[data-current-document]", ".viewer-heading", "[data-sitemap-log]", "[data-sitemap-tree]", "[data-sitemap-folders]", "[data-sitemap-users]", ".sitemap-view-head",
  ".sitemap-view-foot", ".sitemap-notes", "[data-sitemap-settings]", "[data-sitemap-chat]"];
function adopt(page) {
  const next = page.querySelector("#sitemap");
  if (!next) return false;
  // Más szerkezetű jobb oldal (a megtekintő keret megjelent vagy megszűnt: jelszavas / üres mappa): a nézet egészében
  // cserélődik (a <noscript> nélkül, a képet a mountView teszi ki); a lap leírása megjelenik / eltűnik a keret alatt.
  // Így a lapváltás sosem tölti újra az oldalt.
  const view = main.querySelector("[data-sitemap-view]"), nextView = next.querySelector("[data-sitemap-view]");
  if (!view || !nextView) return false;
  if (!!nextView.querySelector(".sitemap-frame") !== !!view.querySelector(".sitemap-frame")) {
    for (const element of nextView.querySelectorAll("noscript")) element.remove();
    view.replaceWith(nextView);
  } else {
    const notes = view.querySelector(".sitemap-notes"), nextNotes = nextView.querySelector(".sitemap-notes");
    if (notes && !nextNotes) notes.remove();
    else if (!notes && nextNotes) view.append(nextNotes);
  }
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
  for (const selector of sections) updateSection(main, next, selector);
  const editors = main.querySelector("[data-editor-manager]");
  if (editors && editorsOpen) editors.open = true;
  mountView(next);
  revealScripted();
  paintPeople();
  const area = main.querySelector("[data-sitemap-chat] textarea");
  if (area && draft?.text && !area.value) area.value = draft.text;
  if (area && draft?.focused) area.focus();
  mountChat();
  Object.assign(main.dataset, next.dataset);
  if (document.title !== page.title) document.title = page.title;
  return true;
}

// Kattintás egy lap kártyájára: az lesz a jobb oldalon mutatott lap (helyben, újratöltés nélkül); a már kijelölt lapra
// kattintva, illetve bármelyikre duplán kattintva a szerkesztő nyílik meg. Szkript nélkül ugyanezt a kártya címe adja
// (első kattintás: megtekintés, második: szerkesztő).
const cardOf = event => event.target.closest?.("#sitemap .tree-sheet > a.sub-preview[data-path]");
const plainClick = event => event.button === 0 && !event.ctrlKey && !event.metaKey && !event.shiftKey && !event.altKey;
let selecting = null;
document.addEventListener("click", async event => {
  const card = cardOf(event);
  if (!card || !plainClick(event)) return;
  event.preventDefault();
  const item = card.parentElement;
  if (item.classList.contains("is-current")) { location.assign("/" + card.dataset.path); return; }
  // Azonnali jelzés (a dupla kattintás második kattintása már a kijelöltre érkezik), majd az oldal részeinek cseréje.
  for (const other of main.querySelectorAll(".tree-sheet.is-current")) other.classList.remove("is-current");
  item.classList.add("is-current");
  const address = card.href, turn = selecting = {};
  try {
    const response = await fetch(address, {cache: "no-store"});
    if (turn !== selecting) return;
    const page = new DOMParser().parseFromString(await response.text(), "text/html");
    if (!response.ok || response.redirected || !adopt(page)) { location.assign(address); return; }
    history.replaceState(null, "", address);
  } catch { location.assign(address); }
});
document.addEventListener("dblclick", event => {
  const card = cardOf(event);
  if (card) { event.preventDefault(); location.assign("/" + card.dataset.path); }
});

// Változáskor az oldal újra lekérve, a részei helyben cserélve. A megtekintő keretét nem cseréljük (a lekért lapban a
// `<noscript>` tartalma élő elemként érkezne): csak a kép címe frissül. Szerkesztés közben ritkítva: a frissítés a
// változások után 3 mp csendet vár, de folyamatos szerkesztésnél is legalább 10 mp-enként megjön.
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
    // A lekért lapban a <noscript> tartalma élő elemként érkezne (a megtekintő keret): kimarad, a képet a mountView teszi ki.
    for (const element of next.querySelectorAll("noscript")) element.remove();
    main.replaceWith(next);
    main = next;
    mountView();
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
    || !form.closest("#sitemap :is([data-sitemap-settings], [data-sitemap-chat], [data-sitemap-tree], [data-sitemap-folders])")) return;
  // Csevegés: szkripttel a könnyű csevegés-címre megy (nem az űrlap visszairányítása, ami az egész oldalt adná vissza),
  // utána csak a szekció frissül.
  const chatSection = form.closest("[data-sitemap-chat]");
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
      await refreshChat();
    }).catch(error => {
      alert(error.message);
      delete area.dataset.sending;
      if (button?.isConnected) button.disabled = false;
    });
    return;
  }
  submitInPlace(event, page => adopt(page));
});

// A Projekt beállítások ablaka (`?panel=settings`, account.js teszi modálissá): bezáráskor a cím `panel` paramétere
// lekerül, így az élő frissítés nem nyitja újra.
document.addEventListener("close", event => {
  // A modálissá tétel (account.js: close + showModal) is kivált egy „close” eseményt: akkor az ablak már újra nyitva.
  if (!(event.target instanceof HTMLDialogElement) || event.target.id !== "project-settings" || event.target.open) return;
  const url = new URL(location.href);
  if (!url.searchParams.has("panel")) return;
  url.searchParams.delete("panel");
  url.searchParams.delete("settings");
  url.searchParams.delete("editors");
  history.replaceState(history.state, "", url.pathname + url.search);
}, true);

// Felhasználók: a jelenlévő gombja a nevét megemlítve (@név) a csevegés üzenetmezőjébe teszi, mint a szerkesztőben.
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
function visit(leave = false) {
  const project = projectOf();
  if (!project) return;
  const body = new URLSearchParams({client: visitClient, csrf: main.dataset.csrf ?? ""});
  if (leave) { body.set("leave", "1"); navigator.sendBeacon?.("/api/sitemap-presence/" + project, body); return; }
  fetch("/api/sitemap-presence/" + project, {method: "POST", body, cache: "no-store"}).catch(() => {});
}
visit();
setInterval(() => visit(), 20000);
window.addEventListener("pagehide", () => visit(true));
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
      location.assign("/" + page + "?sheet=" + encodeURIComponent(relative));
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

// Ráejtés: a célpont a vászon alatti rész (a megnyitott mappa) vagy a fában egy mappa (`data-drop-folder`); a célpont
// kiemelődik, amint a fájl fölé ér (a `dragenter` is elfogadja – különben a Safari egy ideig a `body`-t tekinti célnak).
// Ahol a kérő nem tölthet fel (vendég, nem tag, zárolt – a szerver adja az okot: `data-upload-denied`), üzenetet kap. Az
// oldal más részén a böngésző nem nyitja meg a fájlt, de feltöltés sincs.
const dragsFiles = event => !!event.dataTransfer?.types.includes("Files");
function uploadTarget(event) {
  const element = event.target?.nodeType === 1 ? event.target : event.target?.parentElement;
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
  if (!(popup instanceof HTMLDetailsElement) || !popup.matches(popupSelector) || !popup.open) return;
  closePopups(popup);
  popup.classList.remove("opens-up");
  const panel = popup.querySelector(":scope > :is(.file-actions-panel, .new-item-form)");
  if (!panel || popup.matches(".sheet-properties")) return;
  const below = window.innerHeight - popup.getBoundingClientRect().bottom, above = popup.getBoundingClientRect().top;
  if (panel.getBoundingClientRect().height + 12 > below && above > below) popup.classList.add("opens-up");
}, true);
document.addEventListener("pointerdown", event => {
  const inside = event.target.closest?.(popupSelector);
  closePopups(inside ?? null);
});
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
