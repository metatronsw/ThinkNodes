import {askName} from "./name-dialog.js";
import {fetchPage, updateSection, watchPageUpdates} from "./page-updates.js";
import {chooseZip, exportPackage, importPackage} from "./package.js";
function updateCardColors() {
  const dark = document.documentElement.dataset.display === "dark";
  for (const card of document.querySelectorAll(".project-card")) {
    card.style.setProperty("--sheet-color", dark ? card.dataset.colorDark : card.dataset.colorLight);
  }
}
window.addEventListener("thinknodes-display", updateCardColors);
updateCardColors();

if (document.querySelector("#worksheet-cards")) {
  watchPageUpdates(async (signal, incoming) => {
    const {page, response} = incoming ?? await fetchPage(signal);
    if (signal.aborted) return;
    if (response.status >= 500) throw Error("Az oldal nem érhető el.");
    if (response.redirected || !page.querySelector("#worksheet-cards")) { location.reload(); return; }
    if (!response.ok) throw Error("A projektlista nem érhető el.");
    updateSection(document, page, "#worksheet-cards");
    updateSection(document, page, ".site-header .header-actions");
    updateCardColors();
  });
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
    if ((action === "rename" || action === "main") && card.matches("[data-current-document]")) location.assign("/" + result.path);
    else if (action === "delete" && card.matches("[data-current-document]")) {
      // A projekt törlése után a főoldal; a lap törlése után a mappa (főlapja vagy listája).
      location.assign(scope === "project" ? "/" : pathOf(card).slice(0, pathOf(card).lastIndexOf("/")) || "/");
    } else location.reload();
  } catch (error) { alert(error.message); }
}

async function folderChange(card, action, value) {
  try {
    const response = await fetch("/api/folder/" + card.dataset.folderParent, {method: "POST",
      headers: {"Content-Type": "application/json", "X-CSRF-Token": card.closest("[data-csrf]")?.dataset.csrf},
      body: JSON.stringify({action, name: card.dataset.folderName, value})});
    const result = await response.json().catch(() => ({}));
    if (!response.ok) throw Error(result.reason || "A művelet sikertelen.");
    location.reload();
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

async function editorsDialog(card) {
  try {
    const response = await fetch("/api/worksheet-users" + pathOf(card));
    if (!response.ok) throw Error("A szerkesztőfiókok listája nem érhető el.");
    const accounts = await response.json();
    const members = new Set(card.dataset.editors.split(" ").filter(Boolean));
    const dialog = document.createElement("dialog");
    dialog.className = "panel password-dialog";
    dialog.setAttribute("aria-label", "Szerkesztők kezelése");
    const heading = document.createElement("h3");
    heading.textContent = "Szerkesztők kezelése";
    const rows = document.createElement("div");
    rows.className = "stack";
    for (const name of new Set([...members, ...accounts])) {
      if (name === card.dataset.owner) continue;
      const row = document.createElement("div");
      row.className = "editor-membership";
      const label = document.createElement("span");
      label.textContent = name;
      const button = document.createElement("button");
      button.className = "button small";
      button.textContent = members.has(name) ? "Eltávolítás" : "Hozzáadás";
      button.setAttribute("aria-label", button.textContent + " · " + name);
      button.onclick = () => change(card, members.has(name) ? "revoke" : "grant", name);
      row.append(label, button);
      rows.append(row);
    }
    if (!rows.childElementCount) rows.textContent = "Nincs hozzáadható szerkesztőfiók.";
    const close = document.createElement("button");
    close.className = "button";
    close.textContent = "Bezárás";
    close.onclick = () => dialog.close();
    dialog.append(heading, rows, close);
    dialog.addEventListener("close", () => dialog.remove(), {once: true});
    document.body.append(dialog);
    dialog.showModal();
  } catch (error) { alert(error.message); }
}

export function documentEntries(card) {
  const entries = [["Megnyitás", () => location.assign(pathOf(card)), "folder"]];
  if (card.dataset.manage !== "true") return entries;
  const input = (label, action, question, icon) => [label, () => {
    const value = window.prompt(question);
    if (value != null) change(card, action, value.trim());
  }, icon];
  if (card.dataset.scope === "attachment") return entries;
  entries.push(["Letöltés (.zip)", () => exportPackage({path: pathOf(card).slice(1), csrf: card.closest("[data-csrf]")?.dataset.csrf,
    protected: card.dataset.password === "true"}), "download"]);
  entries.push(
    ["Törlés", () => { if (confirm("Lomtárba helyezed?")) change(card, "delete"); }, "trash"],
    [card.dataset.hidden === "true" ? "Megjelenítés" : "Elrejtés", () => change(card, "hide"), "eye"],
  );
  // Jelszót csak a projekt kaphat; az allapok és a .web prezentációk ezt öröklik.
  if (card.dataset.scope === "project") entries.push(
    card.dataset.password === "true" ? ["Jelszár feloldása", () => change(card, "password", ""), "unlock"] : ["Jelszár beállítása", () => passwordDialog(card), "lock"],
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
    [card.dataset.frozen === "true" ? "Szerkesztés feloldása" : "Szerkesztés zárolása", () => change(card, "freeze"), "hand"],
    card.dataset.scope === "project" ? ["Projekt átnevezése", async () => {
      const value = await askName({heading: "Projekt átnevezése", label: "Új név", initial: card.dataset.title ?? decodeURIComponent(segments[0]),
        kind: "project", parent: "", current: decodeURIComponent(segments[0])});
      if (value) change(card, "rename", value);
    }, "edit"] : ["Átnevezés", renameSheet, "edit"],
  );
  // A projekt főlapjának saját neve (a projektmappa neve nem változik); csak a lapon magán (megtekintő).
  if (card.dataset.scope === "project" && card.matches("[data-current-document]") && segments.length > 1) entries.push(["Lap átnevezése", renameSheet, "edit"]);
  // Főlap: ennek a lapnak a címe lesz a mappa címe (a projekt beállítása).
  if (card.dataset.main === "false") entries.push(["Főlap beállítása", () => change(card, "main"), "star"]);
  // Almappa főlapjának kártyája (megtekintő): a mappa átnevezése és lomtárba tétele.
  if (card.dataset.folderName) entries.push(
    ["Mappa átnevezése", async () => {
      const value = await askName({heading: "Mappa átnevezése", label: "Új név", initial: card.dataset.folderTitle ?? card.dataset.folderName,
        kind: "folder", parent: card.dataset.folderParent, current: card.dataset.folderName});
      if (value) folderChange(card, "rename-folder", value);
    }, "edit"],
    ["Mappa lomtárba", () => { if (confirm("Lomtárba helyezed a mappát a tartalmával együtt: " + card.dataset.folderName + "?")) folderChange(card, "trash-folder"); }, "trash"]);
  // Mappalista: a mappa azon fájljai, amelyek ezen a lapon nincsenek dobozon, a lap vásznára kerülnek.
  if (card.closest(".folder-view")) entries.push(["Fájlok a vászonra", () => placeFiles(card), "file"]);
  // Szerkesztőt csak a projekt létrehozója és az admin hívhat meg (data-invite).
  if (card.dataset.scope === "project" && card.dataset.invite === "true") entries.push(["Szerkesztők kezelése", () => editorsDialog(card), "plus"]);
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

document.addEventListener("click", async event => {
  // Projekt beállítások (oldaltérkép): ugyanazok a műveletek, mint a kártya helyi menüjében, a mappa / projekt dokumentumán.
  const setting = event.target.closest("[data-document-action]");
  if (setting) {
    const card = document.querySelector("[data-current-document]");
    if (!card) return;
    const {documentAction: action, value} = setting.dataset;
    if (action === "password" && value === undefined) passwordDialog(card);
    else change(card, action, value);
    return;
  }
  if (event.target.closest("[data-manage-editors]")) {
    const card = document.querySelector("[data-current-document][data-scope=project][data-invite=true]");
    if (card) await editorsDialog(card);
    return;
  }
  const packageExport = event.target.closest("[data-package-export]");
  if (packageExport) {
    const card = document.querySelector("[data-current-document]");
    exportPackage({path: pathOf(card).slice(1), csrf: packageExport.closest("[data-csrf]")?.dataset.csrf, protected: card.dataset.password === "true"});
    return;
  }
  if (event.target.closest(".import-package")) {
    const file = await chooseZip();
    if (!file) return;
    const path = await importPackage(file, {csrf: event.target.closest("[data-csrf]").dataset.csrf});
    if (path) location.assign("/" + path);
    return;
  }
  const button = event.target.closest(".new-worksheet");
  if (!button) return;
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
    location.assign("/edit/" + result.path);
  } catch (error) { alert(error.message); }
});
