// A mappa oldaltérképe (Server.swift sitemapPage). Az oldal szkript nélkül is teljes: itt csak a
// fokozatos javítás van – a jobb oldali megtekintő keret (`<noscript><iframe>`) helyén sima kép, az oldal részei
// változáskor teljes újratöltés nélkül cserélődnek, és a kártyák helyi menüje (cards.js).
import {fetchPage, updateSection, watchPageUpdates, restartPageUpdates} from "./page-updates.js";
import {isPost, submitInPlace} from "./inplace-forms.js";
import "./cards.js";
import {importPackage, isPackageZip} from "./package.js";
import {copySheet, moveSheet} from "./sheet-move.js";
import {droppedItems, pickFolder, readFolder, uploadFolder} from "./folder-upload.js";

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
  ".sitemap-view-foot", ".sitemap-notes", "[data-sitemap-files]", "[data-sitemap-settings]", "[data-sitemap-chat]"];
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
  // Feltöltés: fájlonként, a szekció frissítésével (lent, `uploadFiles`); a többi fájlűrlap a szokott módon, helyben.
  if (form instanceof HTMLFormElement && form.matches("#sitemap [data-file-upload]")) {
    event.preventDefault();
    const input = form.querySelector("input[type=file]");
    uploadFiles(form, input?.files ?? []).finally(() => { if (input) input.value = ""; });
    return;
  }
  // Az átnevezés űrlapja (`data-full-submit`) rendesen megy: utána a projekt új címe töltődik be.
  if (!(form instanceof HTMLFormElement) || event.defaultPrevented || !isPost(form) || form.matches("[data-full-submit]")
    || !form.closest("#sitemap :is([data-sitemap-settings], [data-sitemap-chat], [data-sitemap-files])")) return;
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

// Feltöltés a lap mappájába (a régi mappalista helyett; Server.swift `upload` űrlap). Fájlonként: 12 MiB-ig a megszokott
// ellenőrzéssel (/api/attachment), nagyobb fájl streamelve (/api/folder-upload, legfeljebb 4 GiB); utána a Fájlok szekció
// helyben frissül. A szekcióra húzott fájlok is ide kerülnek. Szkript nélkül az űrlap a szervernek megy (12 MiB-ig).
const smallUpload = 12 * 1024 * 1024;
let uploading = false;
async function uploadFiles(form, files) {
  if (uploading || !files.length) return;
  uploading = true;
  const status = form.querySelector(".file-upload-status"), button = form.querySelector("button[type=submit]");
  if (button) button.disabled = true;
  const failed = [];
  try {
    for (const [index, file] of [...files].entries()) {
      if (status) status.textContent = "Feltöltés: " + (index + 1) + " / " + files.length + " – " + file.name;
      try {
        const endpoint = file.size <= smallUpload ? "/api/attachment/" : "/api/folder-upload/";
        const response = await fetch(endpoint + form.dataset.folder + "?name=" + encodeURIComponent(file.name), {method: "POST",
          headers: {"X-CSRF-Token": main.dataset.csrf ?? "", "Content-Type": "application/octet-stream"}, body: file});
        if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason || "sikertelen");
      } catch (error) { failed.push(file.name + ": " + error.message); }
    }
    if (failed.length) alert("Nem sikerült feltölteni:\n" + failed.join("\n"));
    const current = await fetchPage();
    if (!adopt(current.page)) location.reload();
  } finally {
    uploading = false;
    if (button?.isConnected) button.disabled = false;
    if (status?.isConnected) status.textContent = "";
  }
}
// Teljes mappa feltöltése (folder-upload.js) a lap mappájába: ráejtve (a mappa bejegyzése) vagy a „Mappa feltöltése”
// gombbal (beolvasott mappa). Weboldalt tartalmazó mappánál a felhasználó választ: weboldalként (.web) vagy fájlokként
// (új almappa). Utána a lap részei helyben frissülnek.
async function uploadFolders(form, sources) {
  if (uploading || !sources.length) return;
  uploading = true;
  const status = form.querySelector(".file-upload-status"), buttons = form.querySelectorAll("button");
  for (const button of buttons) button.disabled = true;
  const failed = [];
  let changed = false;
  try {
    for (const source of sources) {
      try {
        if (status) status.textContent = "Mappa beolvasása: " + source.name;
        const folder = source.isDirectory ? await readFolder(source) : source;
        const result = await uploadFolder(folder, {folder: form.dataset.folder, csrf: main.dataset.csrf,
          progress: (done, total, name) => { if (status) status.textContent = "Feltöltés: " + folder.name + " – " + done + " / " + total + (name ? " – " + name : ""); }});
        if (!result) continue;
        changed = true;
        failed.push(...(result.failed ?? []).map(line => folder.name + "/" + line));
      } catch (error) { failed.push(source.name + ": " + error.message); }
    }
    if (failed.length) alert("Nem sikerült feltölteni:\n" + failed.slice(0, 30).join("\n") + (failed.length > 30 ? "\n… és még " + (failed.length - 30) : ""));
    if (changed) { const current = await fetchPage(); if (!adopt(current.page)) location.reload(); }
  } finally {
    uploading = false;
    for (const button of buttons) if (button.isConnected) button.disabled = false;
    if (status?.isConnected) status.textContent = "";
  }
}
document.addEventListener("click", async event => {
  const opener = event.target.closest?.(".folder-upload-open");
  const form = opener?.closest("[data-file-upload]");
  if (!form || !main.contains(form)) return;
  event.preventDefault();
  try {
    const folder = await pickFolder();
    if (folder) await uploadFolders(form, [folder]);
  } catch (error) { alert(error.message); }
});

// Ráhúzás az oldaltérkép bármely részére: szerkesztőnél a lap mappájába töltődik fel (a Fájlok szekció kiemelve); akinek
// nincs joga (vendég, nem tag, zárolt lap – a szerver adja az okot: `data-upload-denied`), az a Fájlok szekcióban kap
// üzenetet. Mindkét esetben a böngésző nem nyitja meg magát a fájlt.
const dragsFiles = event => !!event.dataTransfer?.types.includes("Files") && !!event.target.closest?.("#sitemap");
function showUploadDenied(section) {
  let note = section.querySelector(".file-upload-denied");
  if (!note) {
    note = document.createElement("p");
    note.className = "error file-upload-denied";
    note.setAttribute("role", "alert");
    section.querySelector("h2")?.after(note);
  }
  note.textContent = "Nem tölthetsz fel fájlt. " + section.dataset.uploadDenied;
  clearTimeout(showUploadDenied.timer);
  showUploadDenied.timer = setTimeout(() => note.remove(), 10000);
  section.scrollIntoView?.({block: "nearest", behavior: "smooth"});
}
document.addEventListener("dragover", event => {
  if (!dragsFiles(event)) return;
  event.preventDefault();
  const section = main.querySelector("[data-sitemap-files]");
  if (section && main.querySelector("[data-file-upload]")) section.classList.add("is-drop-target");
});
document.addEventListener("dragleave", event => {
  const section = main.querySelector("[data-sitemap-files]");
  if (section && !main.contains(event.relatedTarget)) section.classList.remove("is-drop-target");
});
document.addEventListener("drop", async event => {
  if (!dragsFiles(event)) return;
  event.preventDefault();
  const section = main.querySelector("[data-sitemap-files]"), form = main.querySelector("[data-file-upload]");
  section?.classList.remove("is-drop-target");
  // A ráejtett mappák (szinkron kell kiolvasni őket) a Fájlok közé kerülnek, weboldalnál a felhasználó választ.
  const {folders, files: dropped} = droppedItems(event.dataTransfer);
  if (folders.length) { if (form) await uploadFolders(form, folders); else if (section) showUploadDenied(section); }
  if (!dropped.length) return;
  // Munkalapfájl (.thnode) és projektcsomag (.zip) – akinek van joga lapot létrehozni (a „Lap feltöltése” gomb
  // látszik) – lapként kerül a mappába; minden más fájl a Fájlok közé.
  const opener = main.querySelector(".sheet-upload-open"), sheets = [], rest = [];
  for (const file of dropped) {
    if (opener && (isSheetFile(file) || (isZipFile(file) && await isPackageZip(file)))) sheets.push(file); else rest.push(file);
  }
  if (rest.length) { if (form) await uploadFiles(form, rest); else if (section) showUploadDenied(section); }
  if (sheets.length) await uploadSheets(opener.dataset.folder, sheets);
});

// Lap feltöltése (Server.swift: „Lap feltöltése” a lapfa alatt): .thnode → új lap ebbe a mappába (/api/sheet-upload,
// a név a fájlnévből, foglaltnál sorszámmal); .zip projektcsomag → a meglévő „Importálás allapként” ablak, ide.
// Szkript nélkül a gomb lenyíló űrlap (csak .thnode).
const isSheetFile = file => /\.thnode$/i.test(file.name);
const isZipFile = file => /\.zip$/i.test(file.name);
let sheetUploading = false;
async function uploadSheets(folder, files) {
  if (sheetUploading || !files.length) return;
  sheetUploading = true;
  const failed = [];
  let placed = null;
  try {
    for (const file of files) {
      try {
        if (isZipFile(file)) {
          if (await importPackage(file, {target: folder, csrf: main.dataset.csrf ?? ""})) placed ??= {};
          continue;
        }
        const response = await fetch("/api/sheet-upload/" + folder + "?name=" + encodeURIComponent(file.name), {method: "POST",
          headers: {"X-CSRF-Token": main.dataset.csrf ?? "", "Content-Type": "application/octet-stream"}, body: file});
        const reply = await response.json().catch(() => ({}));
        if (!response.ok) throw Error(reply.reason || "sikertelen");
        placed = reply;
      } catch (error) { failed.push(file.name + ": " + error.message); }
    }
    if (failed.length) alert("Nem sikerült feltölteni:\n" + failed.join("\n"));
    // Az utolsó feltöltött lap látszik a megtekintőben; csomag után a mappa frissül.
    if (placed?.sheet) { location.assign("/" + folder + "?sheet=" + encodeURIComponent(placed.sheet)); return; }
    if (placed) { const current = await fetchPage(); if (!adopt(current.page)) location.reload(); }
  } finally { sheetUploading = false; }
}
document.addEventListener("click", event => {
  const opener = event.target.closest?.(".sheet-upload-open");
  if (!opener || !main.contains(opener)) return;
  event.preventDefault();
  const input = document.createElement("input");
  Object.assign(input, {type: "file", multiple: true, accept: ".thnode,.zip", hidden: true});
  input.addEventListener("change", () => { uploadSheets(opener.dataset.folder, [...input.files]); input.remove(); });
  input.addEventListener("cancel", () => input.remove());
  document.body.append(input);
  input.click();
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
