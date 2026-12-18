// Táblázat doboz fájlműveletei és párbeszédablaka (docs/EXCEL.md 7. fejezet): új táblázat (üres / fájlból), letöltés.
// A feltöltött .csv önálló szöveges dokumentum; táblázat csak kifejezett kérésre készül belőle, és utána
// nincs kapcsolat a fájl és a táblázat között (független másolat).

import {storeAttachment} from "../canvas-files.js";
import {cellName, emptyTable, encodeWorkbook, setCell, styleIndex} from "./table-document.js";
import {parseTSV} from "./table-clipboard.js";
import {parseInput} from "./table-format.js";
import {recalculate} from "./table-engine.js";
import {closeHeader} from "../panel-close.js";
import {defaultColumnWidth, leastRowHeight, rowHeight} from "./table-view.js";

// Táblázattá alakítható kiterjesztések (az xlsx minden munkalapja egy munkafüzetbe; később xls, ods).
export const importableExtensions = new Set(["csv", "tsv", "xlsx"]);
export const importableLabel = "CSV, TSV, XLSX";
export const extensionOf = name => name.includes(".") ? name.split(".").pop().toLowerCase() : "";

async function failure(response, fallback) {
  const detail = await response.json().catch(() => ({}));
  return Error(detail.reason || fallback + " (" + response.status + ")");
}

// A táblázat doboz tulajdonságai a sor- és oszlopszám alapján: a doboz a táblázat mérete (alapszélességű oszlopok,
// a 20-as betűhöz tartozó sormagasság, 1 px keret; margó nélkül, 2026-12-08), legfeljebb 760 × 520 – a többi görgethető.
// Ami az egyik irányban nem fér ki, annak görgetősávja (11 px, own-scroll.js) a másik irányban a doboz része: így a doboz
// és a rács között nem marad hézag, és a teljes rács látható marad. (Ha a beolvasott oszlopok szélessége más, a kijelölt
// doboz a táblázathoz igazodik: editor.js followGrid.)
export const newTableFont = 20;
function gridBox(rows, cols, fontSize) {
  const bar = 11, width = cols * defaultColumnWidth + 1, height = rows * rowHeight({}, 0, leastRowHeight(fontSize)) + 1;
  let w = Math.min(760, width), h = Math.min(520, height);
  if (w < width) h = Math.min(520, height + bar);
  if (h < height) w = Math.min(760, width + bar);
  if (w < width) h = Math.min(520, height + bar);
  return {width: Math.max(64, w), height: Math.max(40, h)};
}
export function tableBoxProperties({asset, filename, rows, cols}) {
  // A doboz a legnagyobb munkalaphoz igazodik (docs/munkalapok-plan.md 5. fejezet; a szerver válaszának rows / cols mezője).
  return {type: "table", file: {asset, filename, showFilename: true}, fontSize: newTableFont, ...gridBox(rows, cols, newTableFont)};
}

// Csak nézhető Excel-doboz (`xlsx` típus): a feltöltött munkafüzet, minden munkalapjával (az első látszik).
// A betű a táblázat alapmérete (13): a munkafüzetből így több látszik.
export function workbookBoxProperties({asset, filename, rows, cols}) {
  return {type: "xlsx", file: {asset, filename, showFilename: true}, ...gridBox(rows, cols, 13)};
}

// A feltöltött munkafüzet `.table`-JSON-ként (a szerver alakítja át; az attachment `table=1` kérése).
export async function workbookContent(url) {
  const response = await fetch(url + (url.includes("?") ? "&" : "?") + "table=1");
  if (!response.ok) throw await failure(response, "A munkafüzet nem olvasható");
  return response.json();
}

// Újraimportálás meglévő táblázatba: {into: a táblázat asset-je, sheet: munkalap-azonosító, mode: "partial" | "full",
// scope: "sheet" (a mutatott munkalap, a forrás első munkalapjából) | "book" (a teljes munkafüzet: a munkalapok név szerint
// párosítva, az újak hozzáadva)}.
const reimportQuery = ({into, sheet, mode, scope} = {}) => into ? "&into=" + encodeURIComponent(into) + (sheet ? "&sheet=" + encodeURIComponent(sheet) : "")
  + "&mode=" + (mode === "full" ? "full" : "partial") + (scope === "book" ? "&scope=book" : "") : "";

// A lap egy mellékletéből (pl. .csv) új, független táblázat a szerveren (vagy újraimportálás `target`-be).
export async function tableFromSource(path, csrf, from, target) {
  const response = await fetch("/api/table/" + path + "?from=" + encodeURIComponent(from) + reimportQuery(target), {method: "POST", headers: {"X-CSRF-Token": csrf}});
  if (!response.ok) throw await failure(response, "A táblázat létrehozása sikertelen");
  return response.json();
}

// Több munkalapos fájlból (xlsx) munkalaponként külön táblázat (`split=1`): a szerver válasza a táblázatok listája.
export async function tablesFromSource(path, csrf, from) {
  const response = await fetch("/api/table/" + path + "?split=1&from=" + encodeURIComponent(from), {method: "POST", headers: {"X-CSRF-Token": csrf}});
  if (!response.ok) throw await failure(response, "A táblázat létrehozása sikertelen");
  return response.json();
}
export async function tablesFromUpload(path, csrf, blob, name) {
  if (blob.size > 12 * 1024 * 1024) throw Error("A fájl legfeljebb 12 MiB lehet.");
  const response = await fetch("/api/table/" + path + "?split=1&name=" + encodeURIComponent(name), {method: "POST",
    headers: {"X-CSRF-Token": csrf, "Content-Type": "application/octet-stream"}, body: blob});
  if (!response.ok) throw await failure(response, "A táblázat létrehozása sikertelen");
  return response.json();
}

// Feltöltött (vagy máshonnan letöltött) fájlból új táblázat; maga a fájl nem tárolódik.
export async function tableFromUpload(path, csrf, blob, name, target) {
  if (blob.size > 12 * 1024 * 1024) throw Error("A fájl legfeljebb 12 MiB lehet.");
  const response = await fetch("/api/table/" + path + "?name=" + encodeURIComponent(name) + reimportQuery(target), {method: "POST",
    headers: {"X-CSRF-Token": csrf, "Content-Type": "application/octet-stream"}, body: blob});
  if (!response.ok) throw await failure(response, "A táblázat létrehozása sikertelen");
  return response.json();
}

// Új táblázatfájl feltöltése szabad néven ("Táblázat", "Táblázat 2", …); `doc`: a munkafüzet egy munkalapja.
export async function storeNewTable(path, csrf, doc, stem = "Táblázat") {
  for (let attempt = 1; attempt <= 50; attempt++) {
    const filename = (attempt === 1 ? stem : stem + " " + attempt) + ".table";
    try {
      const asset = await storeAttachment(new Blob([encodeWorkbook(doc)], {type: "application/json"}), path, csrf, filename);
      return {asset, filename, rows: doc.size.rows, cols: doc.size.cols};
    } catch (error) {
      if (!/létezik|409/.test(error.message)) throw error;
    }
  }
  throw Error("Nem található szabad fájlnév a táblázatnak.");
}

// Az új üres táblázat mérete: alapból 10 sor × 5 oszlop; a korlát 1000 sor × 100 oszlop (mint a beolvasásnál).
export const newTableLimits = {rows: [1, 1000], cols: [1, 100]};
export async function createEmptyTable(path, csrf, rows = 10, cols = 5) {
  const fit = (value, [min, max]) => Math.min(max, Math.max(min, Math.round(Number(value) || min)));
  return storeNewTable(path, csrf, emptyTable("Táblázat", fit(rows, newTableLimits.rows), fit(cols, newTableLimits.cols)));
}

// Beillesztett TSV (Excelből másolt tartomány) → új táblázat. Képlet nem jön át, az "=" kezdetű szöveg szöveg marad.
export async function createTableFromTSV(path, csrf, text) {
  const rows = parseTSV(text).slice(0, 1000);
  const cols = Math.min(100, Math.max(...rows.map(row => row.length)));
  const doc = emptyTable("Beillesztett táblázat", Math.max(1, rows.length), Math.max(1, cols));
  rows.forEach((row, r) => row.slice(0, 100).forEach((field, c) => {
    const parsed = parseInput(field);
    if (parsed.kind === "empty") return;
    const cell = {};
    if (parsed.kind === "formula") cell.v = field.trim();
    else {
      cell.v = parsed.value;
      if (parsed.format) cell.s = styleIndex(doc, {fmt: parsed.format});
    }
    setCell(doc, cellName(r, c), cell);
  }));
  recalculate(doc);
  return storeNewTable(path, csrf, doc, "Beillesztett táblázat");
}

// CSV: a `sheet` munkalap (nincs: a mutatott); xlsx: a teljes munkafüzet.
export const exportURL = (path, name, format = "csv", sheet = null) =>
  "/api/table-export/" + path + "?name=" + encodeURIComponent(name) + "&format=" + format + (sheet && format === "csv" ? "&sheet=" + encodeURIComponent(sheet) : "");

// MARK: Párbeszédablakok (natív <dialog>, a file-browser.js mintájára)

function element(tag, text, attrs = {}) {
  const item = document.createElement(tag);
  Object.assign(item, attrs);
  if (text) item.textContent = text;
  return item;
}

function dialogShell(title) {
  const dialog = element("dialog", "", {className: "panel table-dialog"});
  dialog.setAttribute("aria-label", title);
  dialog.append(element("h3", title));
  closeHeader(dialog);
  document.body.append(dialog);
  return dialog;
}

// Léptetős számmező: − [mező] +, a határok között; a mező gépelhető, a nyíl- és PageUp / PageDown billentyű is léptet
// (Shift vagy PageUp / PageDown: tízesével). `value()` a határok közé szorított egész értéket adja.
function stepper(label, start, [min, max], onChange) {
  const box = element("div", "", {className: "table-stepper"});
  const id = "table-stepper-" + label.toLowerCase().replace(/[^a-z]/g, "") + "-" + Math.random().toString(36).slice(2, 7);
  const name = element("label", label, {htmlFor: id});
  const field = element("input", "", {id, type: "number", min, max, step: 1, value: start, inputMode: "numeric"});
  const fit = value => Math.min(max, Math.max(min, Math.round(Number(value) || min)));
  const less = element("button", "−", {type: "button", className: "table-stepper-button", tabIndex: -1, title: label + " −1 (Shift: −10)"});
  const more = element("button", "+", {type: "button", className: "table-stepper-button", tabIndex: -1, title: label + " +1 (Shift: +10)"});
  less.setAttribute("aria-label", label + " csökkentése");
  more.setAttribute("aria-label", label + " növelése");
  const refresh = () => {
    const value = fit(field.value);
    less.disabled = value <= min;
    more.disabled = value >= max;
    onChange();
  };
  const step = amount => { field.value = fit(fit(field.value) + amount); refresh(); };
  less.addEventListener("click", event => step(event.shiftKey ? -10 : -1));
  more.addEventListener("click", event => step(event.shiftKey ? 10 : 1));
  field.addEventListener("input", refresh);
  field.addEventListener("change", () => { field.value = fit(field.value); refresh(); });
  field.addEventListener("keydown", event => {
    const amount = {ArrowUp: 1, ArrowDown: -1, PageUp: 10, PageDown: -10}[event.key];
    if (!amount) return;
    event.preventDefault();
    step(event.shiftKey && Math.abs(amount) === 1 ? amount * 10 : amount);
  });
  field.addEventListener("focus", () => field.select());
  const control = element("div", "", {className: "table-stepper-control"});
  control.append(less, field, more);
  box.append(name, control);
  return {box, field, value: () => fit(field.value), refresh};
}

// Új táblázat: {mode: "empty", rows, cols} | {mode: "upload", file} | {mode: "browse"} vagy null (bezárva).
// Felül a méret (sorok × oszlopok léptetővel) és a Létrehozás, alatta a másolat fájlból; bal felül X (Esc).
const newTableKey = "thinknodes.newTable";
function lastNewTable() {
  let saved = null;
  try { saved = JSON.parse(localStorage.getItem(newTableKey) ?? "null"); } catch {}
  const pick = (value, [min, max], fallback) => Number.isInteger(value) && value >= min && value <= max ? value : fallback;
  return {rows: pick(saved?.rows, newTableLimits.rows, 10), cols: pick(saved?.cols, newTableLimits.cols, 5)};
}

export function askNewTable() {
  return new Promise(resolve => {
    const dialog = dialogShell("Új táblázat");
    dialog.classList.add("table-new-dialog");
    let result = null;
    const summary = element("span", "", {className: "table-new-summary"});
    const update = () => { summary.textContent = (rows.value() * cols.value()).toLocaleString("hu-HU") + " cella"; };
    // Az utoljára létrehozott táblázat mérete a következő ablak kiinduló értéke (a böngészőben megjegyezve).
    const last = lastNewTable();
    const rows = stepper("Sorok", last.rows, newTableLimits.rows, update);
    const cols = stepper("Oszlopok", last.cols, newTableLimits.cols, update);
    const fields = element("div", "", {className: "table-new-fields"});
    fields.append(rows.box, element("span", "×", {className: "table-new-times", ariaHidden: "true"}), cols.box);
    const create = element("button", "Létrehozás", {type: "button", className: "button primary"});
    const make = () => {
      result = {mode: "empty", rows: rows.value(), cols: cols.value()};
      try { localStorage.setItem(newTableKey, JSON.stringify({rows: result.rows, cols: result.cols})); } catch {}
      dialog.close();
    };
    create.addEventListener("click", make);
    fields.addEventListener("keydown", event => { if (event.key === "Enter" && !event.isComposing) { event.preventDefault(); make(); } });
    const go = element("div", "", {className: "table-new-go"});
    go.append(summary, create);
    // Másolat fájlból (CSV, TSV, XLSX): utána a fájl és a táblázat független.
    const copy = element("div", "", {className: "table-new-copy"});
    const browse = element("button", "Projektfájlból…", {type: "button", className: "button", title: "Önálló másolat egy projektfájlból (" + importableLabel + ")"});
    browse.addEventListener("click", () => { result = {mode: "browse"}; dialog.close(); });
    const input = element("input", "", {type: "file", accept: [...importableExtensions].map(ext => "." + ext).join(","), hidden: true});
    const upload = element("button", "A gépről…", {type: "button", className: "button", title: "Önálló másolat egy fájlból a gépről (" + importableLabel + ")"});
    upload.addEventListener("click", () => input.click());
    input.addEventListener("change", () => { if (input.files?.[0]) { result = {mode: "upload", file: input.files[0]}; dialog.close(); } });
    const sources = element("div", "", {className: "table-new-sources"});
    sources.append(browse, upload, input);
    copy.append(element("span", "Másolat fájlból (" + importableLabel + ")", {className: "table-new-label"}), sources);
    // Felül a másolat fájlból, alatta az üres táblázat mérete és a Létrehozás.
    dialog.append(copy, element("span", "Üres táblázat", {className: "table-new-label"}), fields, go);
    rows.refresh(); cols.refresh();
    dialog.addEventListener("close", () => { dialog.remove(); resolve(result); });
    dialog.showModal();
    rows.field.focus();
  });
}

// Tartalom cseréje fájlból (újraimportálás): {mode: "partial" | "full", scope: "sheet" | "book", source: "project" | "upload", file?}
// vagy null.
export function askReimport() {
  return new Promise(resolve => {
    const dialog = dialogShell("Tartalom cseréje fájlból");
    let result = null;
    const modes = element("fieldset", "", {className: "stack table-dialog-modes"});
    modes.append(element("legend", "Mi maradjon?"));
    const option = (value, label, hint, checked) => {
      const row = element("label", "", {className: "table-dialog-mode"});
      const radio = element("input", "", {type: "radio", name: "reimport-mode", value, checked});
      const text = element("span", "");
      text.append(element("b", label), element("small", hint));
      row.append(radio, text);
      modes.append(row);
    };
    option("partial", "Részleges – a formázás marad",
      "Minden érték az új fájlé (ami ott üres, itt is üres lesz); a színek, keretek, formátumok, oszlopszélességek maradnak.", true);
    option("full", "Teljes csere", "Az adat és a formázás is az új fájlé; a táblázat neve és helye marad.", false);
    const mode = () => modes.querySelector("input[name=reimport-mode]:checked")?.value ?? "partial";
    // Munkafüzet (docs/munkalapok-plan.md 4.): a mutatott munkalap, vagy az egész munkafüzet.
    const scopes = element("fieldset", "", {className: "stack table-dialog-modes"});
    scopes.append(element("legend", "Mit cserél?"));
    const scopeOption = (value, label, hint, checked) => {
      const row = element("label", "", {className: "table-dialog-mode"});
      const radio = element("input", "", {type: "radio", name: "reimport-scope", value, checked});
      const text = element("span", "");
      text.append(element("b", label), element("small", hint));
      row.append(radio, text);
      scopes.append(row);
    };
    scopeOption("sheet", "A mutatott munkalapot", "A fájl (Excel-munkafüzetnél az első munkalapja) a mutatott munkalapra kerül.", true);
    scopeOption("book", "Az egész munkafüzetet", "Excel-munkafüzetből: a munkalapok név szerint párosítva cserélődnek, az újak hozzáadódnak.", false);
    const scope = () => scopes.querySelector("input:checked")?.value ?? "sheet";
    const options = element("div", "", {className: "stack table-dialog-options"});
    const browse = element("button", "Fájl a projektből (" + importableLabel + ")…", {type: "button", className: "button primary"});
    browse.addEventListener("click", () => { result = {mode: mode(), scope: scope(), source: "project"}; dialog.close(); });
    const input = element("input", "", {type: "file", accept: [...importableExtensions].map(ext => "." + ext).join(","), hidden: true});
    const upload = element("button", "Fájl a gépről (" + importableLabel + ")…", {type: "button", className: "button"});
    upload.addEventListener("click", () => input.click());
    input.addEventListener("change", () => { if (input.files?.[0]) { result = {mode: mode(), scope: scope(), source: "upload", file: input.files[0]}; dialog.close(); } });
    options.append(browse, upload, input);
    dialog.append(modes, scopes, options);
    dialog.addEventListener("close", () => { dialog.remove(); resolve(result); });
    dialog.showModal();
    browse.focus();
  });
}

// Excel-munkafüzet (docs/munkalapok-plan.md 4.): "table" (szerkeszthető táblázat, egy doboz fülekkel; a munkalapközi
// képletek megmaradnak), "split" (munkalaponként külön táblázat), "view" (a fájl feltöltve, csak nézhető, fülekkel; `view`
// nélkül nincs ilyen választás) vagy null (Mégse, Esc). Az első két esetben az eredeti fájl nem tárolódik.
export function askWorkbook(name, {view = true} = {}) {
  return new Promise(resolve => {
    const dialog = dialogShell("Excel-munkafüzet");
    dialog.classList.add("table-workbook-dialog");
    let result = null;
    const options = element("div", "", {className: "stack table-dialog-options"});
    const option = (value, label, hint, primary) => {
      const button = element("button", "", {type: "button", className: "button table-dialog-choice" + (primary ? " primary" : "")});
      const text = element("span", "");
      text.append(element("b", label), element("small", hint));
      button.append(text);
      button.addEventListener("click", () => { result = value; dialog.close(); });
      options.append(button);
      return button;
    };
    const first = option("table", "Szerkeszthető táblázat – egy doboz, fülekkel",
      "A munkalapok fülekkel válthatók a doboz alján; a munkalapközi képletek megmaradnak (értékek, támogatott képletek, formázás).", true);
    option("split", "Szerkeszthető táblázat – munkalaponként külön doboz",
      "Minden munkalapból önálló táblázat; a más munkalapra mutató képletek helyén a kiszámolt érték marad.", false);
    if (view) option("view", "Csak feltöltés",
      "Az .xlsx fájl a lap mappájába kerül, és táblázatként látszik fülekkel: görgethető, nagyítható, de nem szerkeszthető.", false);
    if (view) options.append(element("small", "Az első két esetben az eredeti .xlsx fájl nem marad meg.", {className: "muted"}));
    dialog.append(element("p", "„" + name + "”"), options);
    dialog.addEventListener("close", () => { dialog.remove(); resolve(result); });
    dialog.showModal();
    first.focus();
  });
}
