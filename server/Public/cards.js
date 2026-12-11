import {askName} from "./name-dialog.js";
import {fetchPage, refreshPage, updateSection, watchPageUpdates} from "./page-updates.js";
import {chooseZip, exportPackage, importPackage} from "./package.js";
import {chooseFolder, moveSheet} from "./sheet-move.js";

// Változáskor a lista újra lekérve; folyamatos szerkesztésnél ritkítva, mint az oldaltérképen (sitemap.js): 3 mp csend,
// de legalább 10 mp-enként. A saját menüművelet utáni frissítés (refreshPage) azonnali.
if (document.querySelector("#worksheet-cards")) {
  watchPageUpdates(async (signal, incoming) => {
    const {page, response} = incoming ?? await fetchPage(signal);
    if (signal.aborted) return;
    if (response.status >= 500) throw Error("Az oldal nem érhető el.");
    if (response.redirected || !page.querySelector("#worksheet-cards")) { location.reload(); return; }
    if (!response.ok) throw Error("A projektlista nem érhető el.");
    updateSection(document, page, "#worksheet-cards", {inPlace: true});
    updateSection(document, page, ".site-header .header-actions");
  }, {quiet: 3000, maxWait: 10000});
}

// A kártya lapjának útvonala (`/mappa/lapnév`): az oldaltérkép kártyáin a `data-path` adja (ott a kártya címe a lap
// megtekintése is lehet: sitemap.js), máshol a link címe.
const pathOf = card => card.dataset.path ? "/" + card.dataset.path : card.pathname;

export function contextMenu(event, entries) {
  event.preventDefault();
  close();
  menu = document.createElement("div");
  menu.className = "context-menu panel";
  for (const [label, action, icon] of entries) {
    const button = document.createElement("button");
    button.className = "button";
    button.innerHTML = '<svg class="ui-icon" viewBox="0 0 24 24" aria-hidden="true"><use href="/icons.svg#' + icon + '"/></svg>';
    button.append(document.createTextNode(label));
    button.onclick = () => { close(); action(); };
    menu.append(button);
  }
  document.body.append(menu);
  menu.style.left = Math.max(0, Math.min(event.clientX, innerWidth-menu.offsetWidth)) + "px";
  menu.style.top = Math.max(0, Math.min(event.clientY, innerHeight-menu.offsetHeight)) + "px";
}

let menu;
function close() { menu?.remove(); menu = null; }

// `scope`: alapból a kártyáé; a projekt főlapján a „Lap átnevezése” a lapfájlra szól (scope: sheet), nem a projektre.
async function change(card, action, value, scope = card.dataset.scope) {
  const csrf = card.closest("[data-csrf]")?.dataset.csrf;
  try {
    const response = await fetch("/api/document" + (card.dataset.document ? "/" + card.dataset.document : pathOf(card)), {method: "POST", headers: {
      "Content-Type": "application/json", "X-CSRF-Token": csrf,
    }, body: JSON.stringify({scope, filename: card.dataset.filename, action, value})});
    const result = await response.json();
    if (!response.ok) throw Error(result.reason || "A művelet sikertelen.");
    // Átnevezés és főlappá tétel után a lap címe változhat (a főlap címe a mappáé).
    if ((action === "rename" || action === "main") && card.matches("[data-current-document]")) location.assign(result.map);
    else if (action === "delete" && card.matches("[data-current-document]")) {
      // A projekt törlése után a főoldal; a lap törlése után a szülőmappa oldaltérképe.
      const parent = pathOf(card).slice(0, pathOf(card).lastIndexOf("/"));
      location.assign(scope === "project" || !parent ? "/" : parent + "/?map");
    } else if (!(await refreshPage())) location.reload();  // az oldal részei helyben frissülnek (élő frissítés)
  } catch (error) { alert(error.message); }
}

async function folderChange(card, action, value) {
  try {
    const response = await fetch("/api/folder/" + card.dataset.folderParent, {method: "POST",
      headers: {"Content-Type": "application/json", "X-CSRF-Token": card.closest("[data-csrf]")?.dataset.csrf},
      body: JSON.stringify({action, name: card.dataset.folderName, value})});
    const result = await response.json().catch(() => ({}));
    if (!response.ok) throw Error(result.reason || "A művelet sikertelen.");
    if (!(await refreshPage())) location.reload();
  } catch (error) { alert(error.message); }
}

async function placeFiles(card) {
  try {
    const response = await fetch("/api/place-files" + pathOf(card), {method: "POST",
      headers: {"X-CSRF-Token": card.closest("[data-csrf]")?.dataset.csrf}});
    const result = await response.json();
    if (!response.ok) throw Error(result.reason || "A művelet sikertelen.");
    alert(result.added ? result.added + " fájl került a lap vásznára." : "Minden fájl a vásznon van már.");
  } catch (error) { alert(error.message); }
}

function passwordDialog(card) {
  const dialog = document.createElement("dialog");
  dialog.className = "panel password-dialog";
  const form = document.createElement("form");
  form.className = "stack";
  form.method = "dialog";
  const label = document.createElement("label");
  label.textContent = "Új jelszó";
  const password = document.createElement("input");
  password.type = "password";
  password.required = true;
  password.autocomplete = "new-password";
  label.append(password);
  const save = document.createElement("button");
  save.className = "button primary";
  save.textContent = "Mentés";
  const cancel = document.createElement("button");
  cancel.className = "button";
  cancel.type = "button";
  cancel.textContent = "Mégse";
  cancel.onclick = () => dialog.close();
  form.onsubmit = () => change(card, "password", password.value);
  form.append(label, save, cancel);
  dialog.append(form);
  dialog.addEventListener("close", () => dialog.remove(), {once: true});
  document.body.append(dialog);
  dialog.showModal();
}

export function documentEntries(card) {
  const entries = [["Megnyitás", () => location.assign(card.href || "/open?path=" + pathOf(card).slice(1)), "folder"]];
  // Az oldaltérkép lapkártyáján a lap letöltései mindenkinek (a megszűnt nagy vászon Tulajdonságok menüjéből).
  if (card.closest("#sitemap") && card.dataset.scope === "sheet" && card.dataset.path) entries.push(
    ...[["svg", "SVG"], ["thnode", "ThinkNodes"], ["text", "Text"]].map(([format, title]) =>
      ["Letöltés: " + title, () => location.assign("/export/" + format + "/" + card.dataset.path), "download"]));
  if (card.dataset.manage !== "true") return entries;
  const input = (label, action, question, icon) => [label, () => {
    const value = window.prompt(question);
    if (value != null) change(card, action, value.trim());
  }, icon];
  if (card.dataset.scope === "attachment") return entries;
  entries.push([card.dataset.scope === "project" ? "Projekt letöltése (.zip)" : "Letöltés (.zip)", () => exportPackage({path: pathOf(card).slice(1), csrf: card.closest("[data-csrf]")?.dataset.csrf,
    protected: card.dataset.password === "true"}), "download"]);
  entries.push(
    // A megerősítés megmondja, mi kerül a lomtárba: az egész projekt, vagy csak a lap (a mappa és a fájlok maradnak).
    ["Törlés", () => {
      const name = card.dataset.title || decodeURIComponent(pathOf(card).split("/").pop() || "");
      const question = card.dataset.scope === "project"
        ? "Lomtárba helyezed az egész projektet – minden mappájával, lapjával és fájljával: " + name + "?"
        : "Lomtárba helyezed a munkalapot: " + name + "?\nA mappa és a fájlok megmaradnak." +
          // A főlap is törölhető: a helyére a mappa következő lapja lép (döntés 2026-12-10).
          (card.dataset.main === "true" ? "\nEz a mappa főlapja: a helyére a mappa következő lapja lép." : "");
      if (confirm(question)) change(card, "delete");
    }, "trash"],
    [card.dataset.hidden === "true" ? "Megjelenítés" : "Elrejtés", () => change(card, "hide"), "eye"],
  );
  // Jelszót csak a projekt kaphat; az allapok és a .web prezentációk ezt öröklik.
  if (card.dataset.scope === "project") entries.push(
    card.dataset.password === "true" ? ["Jelszó feloldása", () => change(card, "password", ""), "unlock"] : ["Jelszó beállítása", () => passwordDialog(card), "lock"],
  );
  // Átnevezés: a megadott név a megjelenített név, a mappa- / fájlnév az ASCII alakja; a névadó ablak (name-dialog.js) a
  // jóváhagyás előtt jelzi, ha foglalt.
  const segments = pathOf(card).slice(1).split("/");
  const renameSheet = async () => {
    const value = await askName({heading: "Munkalap átnevezése", label: "Új név", initial: card.dataset.title ?? decodeURIComponent(segments.at(-1)),
      kind: "sheet", parent: segments.slice(0, -1).join("/"), current: decodeURIComponent(segments.at(-1))});
    if (value) change(card, "rename", value, "sheet");
  };
  entries.push(
    // A projekt kártyáján a zárolás az egész projektre szól, a lapén csak arra a lapra.
    card.dataset.scope === "project"
      ? [card.dataset.frozen === "true" ? "Projekt feloldása" : "Projekt zárolása", () => change(card, "freeze"), "hand"]
      : [card.dataset.frozen === "true" ? "Lap feloldása" : "Lap zárolása", () => change(card, "freeze"), "hand"],
    card.dataset.scope === "project" ? ["Projekt átnevezése", async () => {
      const value = await askName({heading: "Projekt átnevezése", label: "Új név", initial: card.dataset.title ?? decodeURIComponent(segments[0]),
        kind: "project", parent: "", current: decodeURIComponent(segments[0])});
      if (value) change(card, "rename", value);
    }, "edit"] : ["Átnevezés", renameSheet, "edit"],
  );
  // A projekt főlapjának saját neve (a projektmappa neve nem változik); csak a lapon magán (megtekintő).
  if (card.dataset.scope === "project" && card.matches("[data-current-document]") && segments.length > 1) entries.push(["Lap átnevezése", renameSheet, "edit"]);
  // Főlap: ennek a lapnak a címe lesz a mappa címe (a projekt beállítása).
  if (card.dataset.main === "false") entries.push(["Főlap beállítása", () => change(card, "main"), "main-sheet"]);
  // Almappa főlapjának kártyája (megtekintő): a mappa átnevezése és lomtárba tétele.
  if (card.dataset.folderName) entries.push(
    ["Mappa átnevezése", async () => {
      const value = await askName({heading: "Mappa átnevezése", label: "Új név", initial: card.dataset.folderTitle ?? card.dataset.folderName,
        kind: "folder", parent: card.dataset.folderParent, current: card.dataset.folderName});
      if (value) folderChange(card, "rename-folder", value);
    }, "edit"],
    ["Mappa lomtárba", () => { if (confirm("Lomtárba helyezed a mappát a tartalmával együtt: " + card.dataset.folderName + "?")) folderChange(card, "trash-folder"); }, "trash"]);
  // Oldaltérkép: a mappa azon fájljai, amelyek ezen a lapon nincsenek dobozon, a lap vásznára kerülnek.
  if (card.closest("#sitemap") && card.dataset.scope === "sheet") entries.push(["Fájlok a vászonra", () => placeFiles(card), "file"]);
  // Áthelyezés másik mappába (az oldaltérképen áthúzással is: sitemap.js); a főlap is áthelyezhető (a célmappában nem
  // lesz főlap, a régi mappa főlapja a következő legrégebbi lap; ha nem marad lapja, a címe a mappa oldaltérképe).
  if (card.closest("#sitemap") && card.dataset.scope === "sheet" && card.dataset.path) entries.push(["Áthelyezés…", async () => {
    const path = pathOf(card).slice(1), title = card.dataset.title;
    const folder = await chooseFolder(path, {title});
    if (folder) moveSheet(path, folder, {csrf: card.closest("[data-csrf]")?.dataset.csrf, title});
  }, "folder"]);
  // Szerkesztőt csak a projekt létrehozója és az admin hívhat meg (data-invite).
  // A kezelés a projekt oldaltérképén, a Projekt beállítások lenyitott paneljén történik (szkript nélkül is működik).
  if (card.dataset.scope === "project" && card.dataset.invite === "true") entries.push(["Szerkesztők kezelése",
    () => location.assign("/" + segments[0] + "/?map&tab=set&team#sitemap-editors"), "plus"]);
  // Főoldali rögzítés (a Log „Rögzítés felül” párja, ugyanazzal az ikonnal): a projekt elöl áll mindenkinek – ezért csak
  // a létrehozó és az admin rögzítheti (data-invite).
  if (card.dataset.scope === "project" && segments.length === 1 && card.dataset.invite === "true") entries.push(
    card.dataset.pinned === "true" ? ["Rögzítés feloldása", () => change(card, "pin"), "pin"] : ["Rögzítés elöl", () => change(card, "pin"), "pin"]);
  if (card.dataset.scope === "project") entries.push(
    card.dataset.public === "true" ? ["Belső mód", () => change(card, "mode", "internal"), "folder"] : ["Nyilvános mód", () => change(card, "mode", "public"), "butterfly"],
  );
  return entries;
}

document.addEventListener("contextmenu", event => {
  const card = event.target.closest("a[data-scope]");
  if (card) contextMenu(event, documentEntries(card));
});
document.addEventListener("pointerdown", event => { if (menu && !menu.contains(event.target)) close(); });
document.addEventListener("keydown", event => { if (event.key === "Escape") close(); });

// A projektcsomag importálása szkripttel darabolt feltöltéssel megy (ez a gomb); szkript nélkül helyette a <noscript>
// űrlap látszik (Server.swift `/api/package/import-form`, méretkorláttal).
const showImport = () => { for (const button of document.querySelectorAll(".import-package[hidden]")) button.hidden = false; };
showImport();
window.addEventListener("thinknodes-page-updated", showImport);

document.addEventListener("click", async event => {
  const packageExport = event.target.closest("[data-package-export]");
  if (packageExport) {
    // A gomb szkript nélkül egy lenyíló űrlap feje (Server.swift): szkripttel az ablak nyílik, az űrlap nem.
    event.preventDefault();
    const card = document.querySelector("[data-current-document]");
    exportPackage({path: pathOf(card).slice(1), csrf: packageExport.closest("[data-csrf]")?.dataset.csrf, protected: card.dataset.password === "true"});
    return;
  }
  if (event.target.closest(".import-package")) {
    const file = await chooseZip();
    if (!file) return;
    const path = await importPackage(file, {csrf: event.target.closest("[data-csrf]").dataset.csrf});
    if (path) location.assign("/open?path=" + path);
    return;
  }
  const button = event.target.closest(".new-worksheet");
  if (!button) return;
  // Szkript nélkül lenyíló űrlap (név + Létrehozás, Server.swift `newItemControl`); szkripttel a névadó ablak.
  event.preventDefault();
  // `data-current-sheet`: a lap mappájának címe. Új munkalap: ebbe a mappába; Új mappa / Új projekt: új mappa az első lappal.
  const parent = button.closest("[data-current-sheet]")?.dataset.currentSheet;
  const kind = parent ? button.dataset.kind ?? "folder" : "project";
  // A név bármi lehet (szóközzel is): ez lesz a lap címe; a mappa- és fájlnevet a szerver képzi belőle (kisbetűs, szóköz
  // és nem odavaló jelek nélkül, foglaltnál sorszámmal).
  const name = await askName({heading: {sheet: "Új munkalap", folder: "Új mappa", project: "Új projekt"}[kind], label: "Név",
    kind, parent: parent ?? "", confirm: "Létrehozás"});
  if (!name) return;
  const csrf = button.closest("[data-csrf]").dataset.csrf;
  try {
    const response = await fetch("/api/create" + (parent ? "/" + parent : ""), {method: "POST",
      headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({kind, name})});
    const result = await response.json().catch(() => ({}));
    if (!response.ok) throw Error(result.reason || "A létrehozás sikertelen.");
    location.assign(result.address);
  } catch (error) { alert(error.message); }
});
