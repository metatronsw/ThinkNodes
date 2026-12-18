// Táblázat kirajzolása a szerkesztőben (Vue render-függvények). Olvasó nézetben ugyanaz a szerkezet, mint a szerver
// TableHTML-je (Sources/ThinkTable/TableHTML.swift); szerkesztési módban fejlécek, képletsor, eszközsor (docs/EXCEL.md 5–6.).

import {cellName, columnName, styleOf} from "./table-document.js";
import {display} from "./table-format.js";
import {tokenize} from "./table-formula.js";
import {parseHTMLTable, tableMime} from "./table-clipboard.js";
import {clientRect} from "../font-zoom.js";
import {grabBar, ownScroll, watchScroll} from "../own-scroll.js?v=5";

export const defaultColumnWidth = 80, defaultRowHeight = 24, previewRows = 200;
const clamp = (value, low, high) => Math.min(Math.max(value, low), high);
// A legkeskenyebb kirajzolt oszlop: 2 betű 13-as egyenközű betűvel + margó (narrowestColumn(13)); a régi, ennél keskenyebbre
// mentett oszlop is ekkora, hogy a tartalma („1…”) látsszon (StaticBoxes.swift / TableHTML.swift narrowestColumn, 2026-12-18).
export const leastColumnWidth = 28;


const hexColor = value => typeof value === "string" && /^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(value) ? value : null;

function borderCSS(line) {
  if (!line || !(line.w > 0)) return null;
  const style = ["solid", "dashed", "dotted", "double"].includes(line.style) ? line.style : "solid";
  const width = style === "double" ? 3 : Math.min(Math.max(line.w, 1), 3);
  return width + "px " + style + " " + (hexColor(line.color) ?? "#000000");
}

// Cella stílusa (a Swift TableHTML.cellCSS párja). Az `o` kulcs az áthúzás (korábban felülvonás volt).
export function cellStyle(style) {
  const css = {};
  if (style.b) css.fontWeight = 700;
  if (style.i) css.fontStyle = "italic";
  const decorations = [style.u && "underline", style.o && "line-through"].filter(Boolean);
  if (decorations.length) css.textDecoration = decorations.join(" ");
  // A szöveg színe nem `color` (app.css .tn-table: a rács színe a `currentColor`-ból keveredik, a cella vonalai színesek lettek).
  if (hexColor(style.color)) { css.webkitTextFillColor = style.color; css.textDecorationColor = style.color; }
  if (hexColor(style.fill)) css.background = style.fill;
  if (["left", "center", "right"].includes(style.align)) css.textAlign = style.align;
  for (const side of ["top", "right", "bottom", "left"]) {
    const value = borderCSS(style.border?.[side]);
    if (value) css["border" + side[0].toUpperCase() + side.slice(1)] = value;
  }
  return css;
}

const kind = value => typeof value === "number" ? "num" : typeof value === "boolean" ? "bool" : value && typeof value === "object" ? "err" : "txt";
const columnWidth = (doc, c) => Math.max(leastColumnWidth, Math.min(doc.cols?.[columnName(c)]?.w ?? defaultColumnWidth, 2000));
// A sor magassága: a beállított (alap 24 px), de legalább a szöveg magassága (`least`, leastRowHeight). Mindig egész képpont,
// és a sor kifejezetten ekkora (a nyugalmi kép, az olvasó és a szerkesztő nézet ugyanígy; StaticBoxes.swift tableGrid):
// a tört sormagasság a rácsvonalat és a szöveget soronként más képpontra tette, a tartalomhoz nőtt sor pedig üres
// táblázatnál (24 px) és kitöltöttnél (nagy betűvel több) más volt. A sor legalább 24 px (app.css .tn-table td `height`:
// a böngésző ennél alacsonyabbra nem rajzolja; a 12 px-es alsó korláttal a doboz a rácsnál kisebb lett, 2026-12-18).
// `floor`: a beállított sormagasság alsó korlátja (rowFloor; a beállítatlan sor mindig 24 px).
export const rowHeight = (doc, r, least = 0, floor = defaultRowHeight) => Math.max(least && least + borderExtra(doc, r), Math.max(floor, Math.min(doc.rows?.[String(r + 1)]?.h ?? defaultRowHeight, 2000)));
// A beállított sormagasság alsó korlátja a betűméret szerint: 13-as betűtől 24 px, kisebb betűnél arányosan kevesebb (de
// legalább a szöveg magassága) – az arányos kicsinyítés (Alt + sarok) így a sorokat is kicsinyíti (2026-12-19;
// StaticBoxes.swift tableGrid ugyanígy).
export const rowFloor = fontSize => fontSize && fontSize < 13 ? Math.max(leastRowHeight(fontSize), Math.round(defaultRowHeight * fontSize / 13)) : defaultRowHeight;
// A cella CSS-magassága (app.css .tn-table td: var(--tn-floor)) a sor alsó korlátja.
const floorStyle = fontSize => rowFloor(fontSize) === defaultRowHeight ? null : {"--tn-floor": rowFloor(fontSize) + "px"};
// Saját cellakeret vastagsága (borderCSS; nincs: 0).
const lineWidth = line => !(line?.w > 0) ? 0 : line.style === "double" ? 3 : Math.min(Math.max(line.w, 1), 3);
// A cella felső és alsó vonalának vastagsága az összevont keretben: a cella saját és a szomszéd sor cellájának kerete
// közül a vastagabb, legalább a rács 1 képpontja.
export function cellLines(doc, r, c) {
  const own = styleOf(doc, doc.cells[cellName(r, c)]).border;
  const above = r > 0 ? styleOf(doc, doc.cells[cellName(r - 1, c)]).border : null;
  const below = r + 1 < doc.size.rows ? styleOf(doc, doc.cells[cellName(r + 1, c)]).border : null;
  return {top: Math.max(1, lineWidth(own?.top), lineWidth(above?.bottom)), bottom: Math.max(1, lineWidth(own?.bottom), lineWidth(below?.top))};
}
// Összevont keretnél a cella a vonal felét magába foglalja: az 1 képpontosnál vastagabb vonal a sort magasítja (2 px-es
// alsó keretnél 16 px-es betűvel 0,21 px-szel, a nyugalmi kép rácsa elcsúszott). A többlet egész képpontra felfelé
// kerekítve a legkisebb sormagassághoz adódik (StaticBoxes.swift tableGrid ugyanígy).
function borderExtra(doc, r) {
  if (!doc.styles?.some(style => style?.border)) return 0;
  let extra = 0;
  for (let c = 0; c < doc.size.cols; c++) { const {top, bottom} = cellLines(doc, r, c); extra = Math.max(extra, (top - 1) / 2 + (bottom - 1) / 2); }
  return Math.ceil(extra - 1e-6);
}
// A sor legalább a szöveg magas (app.css .tn-table: 0,9 em, 1,3-es sormagasság, 2 + 2 px belső margó, 1 px keret), egész
// képpontra felfelé kerekítve; `fontSize`: a doboz betűmérete (0: nincs alsó korlát).
// A legkeskenyebb oszlop: két egyenközű betű (0,9 em × 0,618) és a cella belső margója (2 × 6 px) meg a vonal (1 px). Egy
// szám elfér, a hosszabb tartalomból „1…” látszik: a böngésző az első betűt a „…” mellett is megtartja, egy betűnyi helyen a
// „…” levágva lógott ki; ennél keskenyebb cella üresnek tűnne (2026-12-18). A nyugalmi kép (StaticBoxes.swift fitted) ugyanígy.
export const narrowestColumn = fontSize => Math.ceil(2 * fontSize * .9 * .618 + 13);
// Az utolsó tartalmas sor / oszlop utáni index (hány sor / oszlop marad meg a fogóval törléskor): érték vagy képlet számít.
export function usedExtent(doc, axis) {
  let extent = 0;
  for (const [name, cell] of Object.entries(doc.cells ?? {})) {
    if (cell == null || ((cell.v == null || cell.v === "") && cell.f == null)) continue;
    const match = /^([A-Z]+)(\d+)$/.exec(name);
    if (!match) continue;
    let col = 0;
    for (const letter of match[1]) col = col * 26 + letter.charCodeAt(0) - 64;
    extent = Math.max(extent, axis === "row" ? Number(match[2]) : col);
  }
  return extent;
}
export const leastRowHeight = fontSize => fontSize ? Math.ceil(fontSize * .9 * 1.3 + 5 - 1e-6) : 0;
// A táblázat teljes magassága (legfeljebb `maxRows` sor); a „Tartalom a dobozhoz” skálájához (editor.js tableFitZoom).
export function tableHeight(doc, maxRows = Infinity, fontSize = 0) {
  const least = leastRowHeight(fontSize), floor = rowFloor(fontSize);
  let height = 0;
  for (let r = 0; r < Math.min(doc.size.rows, maxRows); r++) height += rowHeight(doc, r, least, floor);
  return height;
}

// A táblázat teljes szélessége: rögzített oszlopszélességekhez (table-layout: fixed) kell a kifejezett szélesség,
// különben a böngésző a tartalomhoz igazít, és pl. a félkövér betű szélesíti az oszlopot.
export const rowHeadWidth = 36;
export function tableWidth(doc, withHeader = false) {
  let width = withHeader ? rowHeadWidth : 0;
  for (let c = 0; c < doc.size.cols; c++) width += columnWidth(doc, c);
  return width;
}

function colgroup(h, doc, withHeader) {
  const cols = [];
  if (withHeader) cols.push(h("col", {style: {width: rowHeadWidth + "px"}}));
  for (let c = 0; c < doc.size.cols; c++) cols.push(h("col", {style: {width: columnWidth(doc, c) + "px"}}));
  return h("colgroup", cols);
}

const rowHeightOf = (doc, r, least, floor) => rowHeight(doc, r, least, floor);

// Más résztvevők cellakijelölése egy cellán (olvasó nézet): `marks` = [{color, range: {r0, c0, r1, c1, r, c, editing}}].
// A kijelölt tartomány a résztvevő színével árnyalt, az aktív cella keretes; szerkesztés közben a keret szaggatott.
export function peerMark(marks, r, c) {
  if (!marks?.length) return null;
  for (const {color, range} of marks) {
    if (r < range.r0 || r > range.r1 || c < range.c0 || c > range.c1) continue;
    const active = r === range.r && c === range.c;
    return {class: ["tn-peer", {"tn-peer-active": active, "tn-peer-editing": active && range.editing}], color};
  }
  return null;
}

// Olvasó nézet: a szerver HTML-jével egyező szerkezet. `fontSize`: a doboz betűmérete (a legkisebb sormagassághoz).
// `range` ({first, last}): csak ezek a törzssorok rajzolódnak ki, a többit térközsor tartja, ugyanúgy, mint a szerkesztőben
// (renderTableEditor `spacer`) – a nagy CSV olvasó nézete (editor.js renderGridWindow, 2026-12-18), így a szerkesztésbe lépve
// semmi sem mozdul. A fejlécsorok mindig kirajzolódnak.
export function renderTable(h, doc, {maxRows = previewRows, marks = null, fontSize = 0, range = null} = {}) {
  const rows = Math.min(doc.size.rows, maxRows), headerRows = Math.min(doc.header?.rows ?? 0, rows), least = leastRowHeight(fontSize), floor = rowFloor(fontSize);
  const rowHeight = (doc, r, least) => rowHeightOf(doc, r, least, floor);
  const from = range ? clamp(range.first, headerRows, rows) : headerRows, to = range ? clamp(range.last, from, rows) : rows;
  let above = 0, below = 0;
  if (range) { for (let r = headerRows; r < from; r++) above += rowHeight(doc, r, least); for (let r = to; r < rows; r++) below += rowHeight(doc, r, least); }
  const spacer = (key, height) => height ? [h("tr", {key, class: ["tn-spacer", key], style: {height: height + "px"}}, [h("td", {colspan: doc.size.cols})])] : [];
  // A sor száma (data-row): a kattintott cella ebből (editor.js cellOf), mert a térközsor a táblázat sorindexét eltolja.
  const row = (r, tag) => h("tr", rowHeight(doc, r, least) === defaultRowHeight ? {key: r, "data-row": r} : {key: r, "data-row": r, style: {height: rowHeight(doc, r, least) + "px"}},
    Array.from({length: doc.size.cols}, (_, c) => {
      const cell = doc.cells[cellName(r, c)], style = styleOf(doc, cell), mark = peerMark(marks, r, c);
      return h(tag, {class: [kind(cell?.v), {fixed: cell?.fx != null}, mark?.class], style: mark ? {...cellStyle(style), "--tn-peer": mark.color} : cellStyle(style), title: cell?.fx ? "Rögzített érték: " + cell.fx : undefined},
        display(cell?.v, style.fmt));
    }));
  return h("div", {class: "tn-table-wrap"}, [
    h("table", {class: ["tn-table", {"no-grid": doc.grid === false}], style: {width: tableWidth(doc) + "px", ...floorStyle(fontSize)}}, [
      colgroup(h, doc, false),
      headerRows ? h("thead", Array.from({length: headerRows}, (_, r) => row(r, "th"))) : null,
      h("tbody", [...spacer("top", above), ...Array.from({length: Math.max(0, to - from)}, (_, i) => row(from + i, "td")), ...spacer("bottom", below)]),
    ]),
    doc.size.rows > rows ? h("p", {class: "tn-table-more"}, "… további " + (doc.size.rows - rows) + " sor") : null,
  ]);
}

// A szerkesztett képlet hivatkozásai (kiemeléshez): [{r0, r1, c0, c1}].
function referencedRanges(draft, doc) {
  if (!draft?.startsWith("=")) return [];
  try {
    const result = [];
    const tokens = tokenize(draft.slice(1));
    for (let i = 0; i < tokens.length; i++) {
      const token = tokens[i];
      if (token.type !== "ref" || token.ref.table != null) continue;
      const a = token.ref;
      let b = a;
      if (tokens[i + 1]?.type === "op" && tokens[i + 1].value === ":" && tokens[i + 2]?.type === "ref") { b = tokens[i + 2].ref; i += 2; }
      result.push({r0: Math.min(a.row ?? 0, b.row ?? 0), r1: a.row == null ? doc.size.rows - 1 : Math.max(a.row, b.row),
        c0: Math.min(a.col, b.col), c1: Math.max(a.col, b.col)});
    }
    return result;
  } catch { return []; }
}

export const numberFormats = [
  ["general", "Általános", null],
  ["number", "Szám", {kind: "number", dec: 2, group: true}],
  ["ft", "Pénznem (Ft)", {kind: "currency", dec: 0, symbol: "Ft"}],
  ["eur", "Pénznem (€)", {kind: "currency", dec: 2, symbol: "€", before: true}],
  ["percent", "Százalék", {kind: "percent", dec: 0}],
  ["date", "Dátum", {kind: "date", pattern: "yyyy.MM.dd."}],
  ["datetime", "Dátum és idő", {kind: "date", pattern: "yyyy.MM.dd. HH:mm"}],
  ["time", "Idő", {kind: "date", pattern: "HH:mm"}],
  ["fraction", "Tört", {kind: "fraction"}],
  ["text", "Szöveg", {kind: "text"}],
];

export function formatKey(fmt) {
  if (!fmt || fmt.kind === "general") return "general";
  if (fmt.kind === "currency") return fmt.symbol === "€" ? "eur" : "ft";
  if (fmt.kind === "date") return fmt.pattern === "HH:mm" ? "time" : fmt.pattern?.includes("HH") ? "datetime" : "date";
  return fmt.kind;
}

export const borderModes = [
  ["all", "Minden rács"], ["outer", "Külső keret"], ["top", "Felül"], ["bottom", "Alul"], ["left", "Balra"], ["right", "Jobbra"],
  ["innerH", "Belső vízszintes"], ["innerV", "Belső függőleges"], ["none", "Keret törlése"],
];

// Eszközsor (a doboz fölött és a panelen is): formázás, számformátum, keret, Σ, sorok/oszlopok.
// `icon(név)`: a szerkesztő ikonrajzolója (icons.svg); az igazítás a szövegeknél megszokott ikonokat kapja.
export function tableToolbar(h, edit, {compact = false, icon = null} = {}) {
  const style = edit.activeStyle();
  const toggle = (key, label, title) => h("button", {type: "button", class: ["button", "tn-tool", "tn-tool-" + key], "aria-pressed": String(!!edit.isOn(key)),
    title, "aria-label": title, onClick: () => edit.toggle(key)}, label);
  const tool = (label, title, action) => h("button", {type: "button", class: "button tn-tool", title, "aria-label": title, onClick: action}, label);
  edit.borderLine ??= {w: 1, color: "#000000", style: "solid"};
  return h("div", {class: ["tn-toolbar", {compact}], role: "toolbar", "aria-label": "Táblázat formázása"}, [
    toggle("b", "B", "Félkövér (Ctrl+B)"), toggle("i", "I", "Dőlt (Ctrl+I)"), toggle("u", "U", "Aláhúzott (Ctrl+U)"), toggle("o", "S", "Áthúzott"),
    h("label", {class: "tn-color", title: "Betűszín"}, ["A", h("input", {type: "color", "aria-label": "Betűszín", value: hexColor(style.color) ?? "#000000",
      onChange: e => edit.setStyle("color", e.target.value)})]),
    h("label", {class: "tn-color tn-fill", title: "Cellaszín"}, ["▧", h("input", {type: "color", "aria-label": "Cellaszín", value: hexColor(style.fill) ?? "#ffffff",
      onChange: e => edit.setStyle("fill", e.target.value)})]),
    tool("⌫", "Színek törlése", () => edit.styleSelection(s => ({...s, color: undefined, fill: undefined}))),
    ...[["left", "⇤", "Balra"], ["center", "↔", "Középre"], ["right", "⇥", "Jobbra"]].map(([align, label, title]) =>
      h("button", {type: "button", class: "button tn-tool tn-tool-align", "aria-pressed": String(style.align === align), title, "aria-label": title,
        onClick: () => edit.setStyle("align", style.align === align ? undefined : align)}, icon ? [icon("text-" + align)] : label)),
    h("select", {class: "tn-select", "aria-label": "Számformátum", title: "Számformátum", value: formatKey(style.fmt),
      onChange: e => edit.setStyle("fmt", numberFormats.find(([key]) => key === e.target.value)?.[2] ?? undefined)},
      numberFormats.map(([key, label]) => h("option", {value: key}, label))),
    tool(",0−", "Kevesebb tizedesjegy", () => edit.stepDecimals(-1)),
    tool(",0+", "Több tizedesjegy", () => edit.stepDecimals(1)),
    h("select", {class: "tn-select", "aria-label": "Keret", title: "Keret", value: "",
      onChange: e => { if (e.target.value) edit.border(e.target.value, {...edit.borderLine}); e.target.value = ""; }},
      [h("option", {value: ""}, "Keret…"), ...borderModes.map(([key, label]) => h("option", {value: key}, label))]),
    h("select", {class: "tn-select", "aria-label": "Keret vastagsága", title: "Keret vastagsága", value: String(edit.borderLine.w),
      onChange: e => edit.setBorderLine({w: Number(e.target.value)})},
      [["1", "Vékony"], ["2", "Közepes"], ["3", "Vastag"]].map(([v, label]) => h("option", {value: v}, label))),
    h("select", {class: "tn-select", "aria-label": "Keret stílusa", title: "Keret stílusa", value: edit.borderLine.style,
      onChange: e => edit.setBorderLine({style: e.target.value})},
      [["solid", "Folytonos"], ["dashed", "Szaggatott"], ["dotted", "Pontozott"], ["double", "Dupla"]].map(([v, label]) => h("option", {value: v}, label))),
    h("label", {class: "tn-color", title: "Keret színe"}, ["▢", h("input", {type: "color", "aria-label": "Keret színe", value: edit.borderLine.color,
      onChange: e => edit.setBorderLine({color: e.target.value})})]),
    tool("Σ", "Összegzés", () => edit.autoSum()),
    tool("+sor", "Sor beszúrása fölé", () => edit.insertRows(true)),
    tool("−sor", "Sor törlése", () => edit.deleteRows()),
    tool("+osz", "Oszlop beszúrása elé", () => edit.insertCols(true)),
    tool("−osz", "Oszlop törlése", () => edit.deleteCols()),
    tool("↶", "Visszavonás (Ctrl+Z)", () => edit.undo()),
    tool("↷", "Újra (Ctrl+Y)", () => edit.redo()),
  ]);
}

// Szerkesztési mód: képletsor és rács (az eszközsor a panelen van, hogy kis dobozban is látsszon a rács). `onExit`: kilépés (Esc). A vezérlő (TableEditor) állapotát rajzolja; a `version` mező
// változása váltja ki az újrarajzolást (a hívó olvassa).
// A virtuális ablak ráhagyása (képpont) a látható rész fölött és alatt, és az újrarajzolás küszöbe: a küszöbnél kevesebb
// görgetés nem rajzol újra. A ráhagyásnak a küszöbnél nagyobbnak kell lennie, különben üres sáv látszana.
const windowAbove = 480, windowBelow = 640, windowStep = 320;

// `onScroll(el)`: a rács görgetésekor hívódik (a görgetési helyzet megosztásához).
// `fontSize`: a doboz betűmérete (legkisebb sormagasság); `wheel(event, el)`:
// görgő a saját görgetésű rácson (a vászon nagyításával, editor.js); `grow(axis, phase)`: a sor / oszlop fogó húzása.
// `contextMenu(event)`: jobb kattintás cellán, sor- vagy oszlopfejlécen (a kattintott cella / sor / oszlop kijelölődik, ha
// nincs a kijelölésben), a cellás helyi menü megnyitása (editor.js cellMenu). A cellában szerkesztett szövegen a böngésző
// saját szövegmenüje marad.
export function renderTableEditor(h, edit, {onExit = () => {}, focusGrid = false, onScroll = null, fontSize = 0, wheel = null, grow = null, contextMenu = null} = {}) {
  const doc = edit.doc, sel = edit.sel, draft = edit.draft, least = leastRowHeight(fontSize), own = ownScroll;
  const narrowest = narrowestColumn(fontSize || 13);
  const floor = rowFloor(fontSize), rowHeight = (doc, r) => rowHeightOf(doc, r, least, floor);
  // Képletírás közben másik munkalapon (TableEditor.formulaHome): a vázlat a képletsorban áll, a kattintott cella
  // munkalap-előtagos hivatkozás lesz; a név mezőben a kiinduló cella.
  const home = edit.formulaHome, away = !!home && home.doc !== doc;
  const highlighted = away ? [] : referencedRanges(draft, doc);
  const inRange = (range, r, c) => r >= range.r0 && r <= range.r1 && c >= range.c0 && c <= range.c1;
  edit.scrollTop ??= 0; edit.viewport ??= 400;

  // Virtualizálás: csak a látható sorok (és egy kis ráhagyás) rajzolódnak ki; a többit térköz helyettesíti.
  let first = 0, top = 0;
  // Ráhagyás fölül és alul: a görgetés csak akkor rajzol újra, ha a ráhagyás fogytán van (lásd az onScroll küszöbét);
  // így gyors görgetésnél nem minden második képkocka újrarajzolás.
  while (first < doc.size.rows && top + rowHeight(doc, first) < edit.scrollTop - windowAbove) { top += rowHeight(doc, first); first++; }
  let last = first, bottom = top;
  while (last < doc.size.rows && bottom < edit.scrollTop + edit.viewport + windowBelow) { bottom += rowHeight(doc, last); last++; }
  let rest = 0;
  for (let r = last; r < doc.size.rows; r++) rest += rowHeight(doc, r);

  let dragging = false;
  // A szerkesztett szöveg kurzora (a cella beviteli mezője vagy a képletsor, amelyiken a fókusz van).
  const caretOf = () => {
    const field = document.activeElement;
    return field?.matches?.(".tn-cell-input, .tn-formula") && field.selectionStart != null ? field.selectionStart : edit.draft?.length ?? 0;
  };
  // Rámutatás után a kurzor a beszúrt hivatkozás mögé kerül (a szöveg közepén is), a fókuszban lévő mezőben.
  const placeCaret = ({el}) => {
    if (edit.caretPending == null || el.ownerDocument.activeElement !== el) return;
    const at = Math.min(edit.caretPending, el.value.length);
    edit.caretPending = null;
    el.setSelectionRange(at, at);
  };
  const pressCell = (event, r, c) => {
    event.stopPropagation();
    if (event.button !== 0) return;
    // A billentyűzet a táblázathoz menjen (a panel gombjáról vagy a vászonról idekattintva is).
    if (edit.draft == null) focusSink(event.currentTarget);
    // Képletírás közben a kurzor helyétől függ, hogy a kattintás / húzás hivatkozás lesz-e (TableEditor.pointSpanAt):
    // a meglévő képletben a kijelölés a kurzornál álló (vagy az utolsó) hivatkozást cseréli.
    if (edit.draft != null && edit.beginPoint(caretOf())) { event.preventDefault(); edit.insertReference(r, c); edit.pointStart = {r, c}; return; }
    edit.pointStart = null;
    edit.select(r, c, event.shiftKey);
    dragging = true;
    edit.dragging = true;
  };
  // Fejlécen a jobb kattintás csak akkor tartja meg a kijelölést, ha az a teljes sort / oszlopot fogja át (Excel).
  const wholeRow = r => r >= sel.r0 && r <= sel.r1 && sel.c0 === 0 && sel.c1 === doc.size.cols - 1;
  const wholeColumn = c => c >= sel.c0 && c <= sel.c1 && sel.r0 === 0 && sel.r1 === doc.size.rows - 1;
  const openMenu = (event, r, c) => {
    event.stopPropagation();
    if (!contextMenu || event.target.matches?.(".tn-cell-input, .tn-formula")) return;
    event.preventDefault();
    if (edit.draft != null) edit.commitDraft();
    const s = edit.sel, inside = r == null ? wholeColumn(c) : c == null ? wholeRow(r) : r >= s.r0 && r <= s.r1 && c >= s.c0 && c <= s.c1;
    if (!inside) { if (r == null) edit.selectColumn(c); else if (c == null) edit.selectRow(r); else edit.select(r, c); }
    focusSink(event.currentTarget);
    contextMenu(event);
  };
  const enterCell = (event, r, c) => {
    if (!(event.buttons & 1)) { edit.dragging = false; return; }
    if (edit.pointStart && edit.pointSpan) { edit.insertReference(edit.pointStart.r, edit.pointStart.c, r, c); return; }
    if (edit.dragging) edit.select(r, c, true);
  };

  // Oszlopszélesség és sormagasság húzása: a doboz közben is követi a rácsot (`grow(axis, "move")`, editor.js followTable),
  // nem csak elengedéskor (2026-12-18). A legkisebb oszlop egy betűt (vagy a „…”-ot) mutat, a legkisebb sor a betű magasságát.
  const dragSize = (event, axis, index) => {
    event.stopPropagation(); event.preventDefault();
    const row = axis === "row", el = event.currentTarget, pointer = event.pointerId;
    const scale = (row ? clientRect(el).height / (el.offsetHeight || 1) : clientRect(el).width / (el.offsetWidth || 1)) || 1;
    const from = row ? event.clientY : event.clientX, start = row ? rowHeight(doc, index) : columnWidth(doc, index);
    edit.commitDraft();
    edit.record();
    grow?.(axis, "start");
    const move = e => {
      if (e.pointerId !== pointer) return;
      const size = start + ((row ? e.clientY : e.clientX) - from) / scale;
      if (row) edit.setRowHeight(index, size, {record: false, min: floor});
      else edit.setColumnWidth(index, size, {record: false, min: narrowest});
      grow?.(axis, "move");
    };
    const up = e => {
      if (e.pointerId !== pointer) return;
      removeEventListener("pointermove", move, true); removeEventListener("pointerup", up, true); removeEventListener("pointercancel", up, true);
      grow?.(axis, "end");
      edit.changed([]);
    };
    addEventListener("pointermove", move, true); addEventListener("pointerup", up, true); addEventListener("pointercancel", up, true);
  };
  const resizeColumn = (event, c) => dragSize(event, "col", c);

  const cellInput = row => lineField(h, {class: "tn-cell-input", style: {"--tn-row": rowHeight(doc, row) + "px"}, value: draft, spellcheck: false, "aria-label": "Cella " + edit.activeName,
    onVnodeMounted: ({el}) => { el.focus({preventScroll: true}); el.setSelectionRange?.(el.value.length, el.value.length); },
    onVnodeUpdated: placeCaret,
    onInput: e => edit.setDraft(e.target.value), onPointerdown: e => e.stopPropagation()});

  // Fejlécek: az oszlopbetűk sora és a sorszámok oszlopa külön sávban áll a görgethető rács mellett (rácselrendezésben),
  // és a rács görgetését követi (syncHeads). Ragadó (sticky) cellákkal Safariban a foreignObject-en belül a fejléc
  // görgetés után nem rajzolódott ki, és a helyén az alatta lévő cella kapta a kattintást.
  const selectAll = e => { e.stopPropagation(); edit.anchor = {r: 0, c: 0}; edit.active = {r: doc.size.rows - 1, c: doc.size.cols - 1}; edit.touch(); };
  // Oszlopszélesség: a fogó a fejléccella jobb szélén áll normál elrendezésben, és a lenyomást a fejléccella maga is
  // felismeri a széle közelében (a következő oszlop bal szélén is).
  const headerRow = h("tr", {class: "tn-colhead"},
    Array.from({length: doc.size.cols}, (_, c) => h("th", {class: ["tn-col", {selected: c >= sel.c0 && c <= sel.c1}],
      onPointerdown: e => {
        const box = clientRect(e.currentTarget), scale = box.width / (e.currentTarget.offsetWidth || 1) || 1;
        if (e.clientX >= box.right - 6 * scale) { resizeColumn(e, c); return; }
        if (c > 0 && e.clientX <= box.left + 3 * scale) { resizeColumn(e, c - 1); return; }
        e.stopPropagation();
        // Jobb gomb a kijelölt oszlopon: a kijelölés marad (a helyi menü erre vonatkozik).
        if (e.button === 2 && wholeColumn(c)) return;
        edit.selectColumn(c, e.shiftKey);
      }, onContextmenu: e => openMenu(e, null, c)}, [h("div", {class: "tn-col-inner"}, [
        h("span", {class: "tn-col-name"}, columnName(c)), h("span", {class: "tn-resize", title: "Oszlopszélesség"}),
      ])])));
  // A sorszám cellájának széle: a lenyomás melyik sor magasságát fogja (alsó szél: ez a sor, felső szél: az előző), vagy null.
  const rowEdge = (e, r) => {
    const box = clientRect(e.currentTarget), scale = box.height / (e.currentTarget.offsetHeight || 1) || 1;
    if (e.clientY >= box.bottom - 5 * scale) return r;
    if (r > 0 && e.clientY <= box.top + 3 * scale) return r - 1;
    return null;
  };
  // Térköz-sor a ki nem rajzolt sorok helyén, csak ha van mit kihagyni: a keret nélküli első vagy utolsó sor az összevont keretből
  // fél képpontot elvett, és szerkesztésbe lépéskor a táblázat ennyivel elmozdult (app.css .tn-spacer td).
  const spacer = (key, height, columns) => height ? [h("tr", {key, class: ["tn-spacer", key], style: {height: height + "px"}}, [h("td", {colspan: columns})])] : [];
  const headRows = spacer("top", top, 1);

  const bodyRows = [];
  // A sorok kulcsa a sorszám: görgetéskor a megmaradó sorok DOM-ja érintetlen marad, csak a belépő és kilépő sorok
  // jönnek létre, illetve tűnnek el. Kulcs nélkül minden látható cella tartalma kicserélődött (teljes újraelrendezés).
  bodyRows.push(...spacer("top", top, doc.size.cols));
  for (let r = first; r < last; r++) {
    // Sormagasság: a sorszám cellájának alsó szélén (és a következő sor felső szélén) fogható, mint az oszlopszélesség.
    // Nem pozicionált fogóval (Safariban a foreignObject-beli pozicionált elem nem kattintható): a kurzort a mozgás állítja.
    headRows.push(h("tr", {key: r, style: {height: rowHeight(doc, r) + "px"}}, [h("th", {class: ["tn-rowhead", {selected: r >= sel.r0 && r <= sel.r1}],
      onPointermove: e => { if (!e.buttons) e.currentTarget.style.cursor = rowEdge(e, r) == null ? "" : "row-resize"; },
      onPointerdown: e => {
        const edge = rowEdge(e, r);
        if (edge != null) { dragSize(e, "row", edge); return; }
        e.stopPropagation();
        if (e.button === 2 && wholeRow(r)) return;
        edit.selectRow(r, e.shiftKey);
      }, onContextmenu: e => openMenu(e, r, null)}, String(r + 1))]));
    const cells = [];
    for (let c = 0; c < doc.size.cols; c++) {
      const name = cellName(r, c), cell = doc.cells[name], style = styleOf(doc, cell);
      const isActive = r === edit.active.r && c === edit.active.c;
      const refIndex = highlighted.findIndex(range => inRange(range, r, c));
      cells.push(h("td", {
        class: [kind(cell?.v), {
          selected: r >= sel.r0 && r <= sel.r1 && c >= sel.c0 && c <= sel.c1, active: isActive, header: r < (doc.header?.rows ?? 0),
          fixed: cell?.fx != null, ["tn-ref tn-ref-" + (refIndex % 4)]: refIndex >= 0,
        }],
        style: cellStyle(style), title: cell?.fx ? "Rögzített érték (az eredeti képlet: " + cell.fx + ")" : undefined,
        onPointerdown: e => pressCell(e, r, c), onPointerenter: e => enterCell(e, r, c), onContextmenu: e => openMenu(e, r, c),
        onDblclick: e => { e.stopPropagation(); edit.select(r, c); edit.startDraft(); },
      }, isActive && draft != null && !away ? [cellInput(r)] : display(cell?.v, style.fmt)));
    }
    // A fejlécsor háttere a soron (app.css .tn-table thead tr), mint az olvasó nézetben.
    const head = r < (doc.header?.rows ?? 0) ? {class: "header"} : null;
    bodyRows.push(h("tr", rowHeight(doc, r) === defaultRowHeight ? {key: r, "data-row": r, ...head} : {key: r, "data-row": r, ...head, style: {height: rowHeight(doc, r) + "px"}}, cells));
  }
  bodyRows.push(...spacer("bottom", rest, doc.size.cols));
  // A sávok alján / végén ráhagyás van, hogy a rács görgetősávja miatti többletet is követni tudják.
  headRows.push(...spacer("bottom", rest + headSlack, 1));

  const stop = e => e.stopPropagation();
  return h("div", {class: "tn-table-editor", tabindex: -1, "data-table-editor": "",
    onVnodeMounted: ({el}) => { if (focusGrid && edit.draft == null) focusSink(el); },
    // A böngésző helyi menüje csak szövegmezőben (cella, képletsor) jelenik meg.
    onPointerdown: stop, onDblclick: stop, onClick: stop, onContextmenu: e => { e.stopPropagation(); if (!e.target.matches?.("textarea, input")) e.preventDefault(); },
    onKeydown: event => {
      event.stopPropagation();
      if (event.key === "Escape" && edit.draft == null) { event.preventDefault(); onExit(); return; }
      // Gyors gépelés: amíg a cella beviteli mezője meg nem jelenik, a betűk a vázlathoz fűződnek.
      if (edit.draft != null && event.target.matches?.(".tn-sink, .tn-table-editor") && event.key.length === 1 && !event.ctrlKey && !event.metaKey && !event.altKey) {
        event.preventDefault();
        edit.setDraft(edit.draft + event.key);
        return;
      }
      if (edit.keydown(event)) {
        event.preventDefault();
        if (edit.draft == null) focusSink(event.currentTarget);
      }
    },
    onCopy: event => { if (edit.draft != null) return; event.stopPropagation(); event.preventDefault(); writeClip(event, edit.copy()); },
    onCut: event => { if (edit.draft != null) return; event.stopPropagation(); event.preventDefault(); writeClip(event, edit.cut()); },
    onPaste: event => {
      if (edit.draft != null) { event.stopPropagation(); return; }
      event.stopPropagation(); event.preventDefault();
      const data = event.clipboardData;
      const json = data?.getData(tableMime);
      const html = data?.getData("text/html");
      const rows = !json && html ? parseHTMLTable(html) : null;
      try { edit.paste({json: json || null, rows, tsv: data?.getData("text/plain") ?? ""}); }
      catch (error) { edit.problem = error.message; edit.touch(); }
    },
    onWheel: stop,
  }, [
    // Billentyűzet-nyelő: a fókusz itt van, amíg nincs cellaszerkesztés. A gépelést (IME, érintőbillentyűzet,
    // szövegbeszúrás is) elkapja, és cellaszerkesztést indít vele.
    lineField(h, {class: "tn-sink", "aria-label": "Táblázat, aktív cella: " + edit.activeName, autocomplete: "off", spellcheck: false,
      onInput: e => { const text = e.target.value; e.target.value = ""; if (text && edit.draft == null) edit.startDraft(text); },
      onPointerdown: stop}),
    h("div", {class: "tn-formula-bar"}, [
      h("span", {class: "tn-name"}, away ? home.doc.name + "!" + cellName(home.active.r, home.active.c) : edit.activeName),
      edit.plain ? null : h("span", {class: "tn-fx"}, "fx"),
      lineField(h, {class: "tn-formula", spellcheck: false, "aria-label": edit.plain ? "Cella tartalma" : "Képletsor", value: draft ?? edit.rawText(edit.activeName),
        onFocus: () => { if (edit.draft == null) edit.startDraft(); },
        onVnodeMounted: ({el}) => { if (away) el.focus({preventScroll: true}); },
        onVnodeUpdated: vnode => { if (away && vnode.el.ownerDocument.activeElement !== vnode.el) vnode.el.focus({preventScroll: true}); placeCaret(vnode); },
        onInput: e => edit.setDraft(e.target.value), onPointerdown: stop}),
    ]),
    edit.problem ? h("p", {class: "tn-problem", role: "alert"}, edit.problem) : null,
    h("div", {class: "tn-grid"}, [
      h("div", {class: "tn-corner", title: "Minden cella kijelölése", onPointerdown: selectAll}),
      h("div", {class: "tn-colstrip"}, [h("div", {style: {width: tableWidth(doc) + headSlack + "px"}}, [
        h("table", {class: ["tn-table", "tn-editing", {"no-grid": doc.grid === false}], style: {width: tableWidth(doc) + "px", ...floorStyle(fontSize)}}, [
          colgroup(h, doc, false), h("thead", [headerRow])]),
      ])]),
      growHandle(h, edit, "col", grow, least),
      h("div", {class: "tn-rowstrip"}, [
        h("table", {class: ["tn-table", "tn-editing", {"no-grid": doc.grid === false}], style: {width: rowHeadWidth + "px", ...floorStyle(fontSize)}}, [h("tbody", headRows)]),
      ]),
      growHandle(h, edit, "row", grow, least),
      // A görgethető rács külön tartóban áll, pontosan a doboz belsejében. A görgetés és a sáv a sajátunk (own-scroll.js),
      // mint az olvasó nézetben: a böngésző görgetője Safariban külön rétegre teszi a tartalmat (vékonyabb betű), a sávja
      // más méretű, és a nyugalmi képen sincs ilyen. Érintőképernyőn a böngészőé marad.
      h("div", {class: "tn-table-scroll-host"}, [h("div", {class: ["tn-table-scroll", {"own-scroll": own, "shift-scroll": own}],
        // Előbb a saját görgetés (eltolásos, own-scroll.js), utána a hely: az `overflow: clip` tartót a böngésző nem görgeti.
        onVnodeMounted: ({el}) => { if (own) watchScroll(el); edit.viewport = el.clientHeight || 400; el.scrollTop = edit.scrollTop; el.scrollLeft = edit.scrollLeft ?? 0; syncHeads(el); },
        onVnodeUpdated: ({el}) => { if (own) watchScroll(el); syncHeads(el); },
        onPointerdown: e => { if (own && pressTrack(e)) { e.stopPropagation(); e.preventDefault(); } },
        onWheel: e => { e.stopPropagation(); if (own && !e.ctrlKey) wheel?.(e, e.currentTarget); },
        onScroll: e => {
          const el = e.currentTarget;
          syncHeads(el);
          onScroll?.(el);
          edit.viewport = el.clientHeight || 400;
          if (Math.abs(el.scrollTop - edit.scrollTop) > windowStep) { edit.scrollTop = el.scrollTop; edit.touch(); }
        }}, [
        h("table", {class: ["tn-table", "tn-editing", {"no-grid": doc.grid === false}], style: {width: tableWidth(doc) + "px", ...floorStyle(fontSize)}}, [
          colgroup(h, doc, false),
          h("tbody", bodyRows),
        ]),
      ]), own ? h("div", {class: "note-bars", onPointerdown: e => {
        const scroller = e.currentTarget.parentElement?.querySelector(":scope > .tn-table-scroll");
        e.stopPropagation(); e.preventDefault();
        if (e.button === 0 && scroller) pressBar(scroller, e, e.target.classList.contains("x") ? "x" : "y"); }}) : null]),
    ]),
  ]);
}

// A sáv megfogása (hüvelyk) vagy a sín lenyomása (a görgető átlátszó szegélye, app.css .tn-table-scroll.bar-y): a
// mutató helye a sávon adja a görgetés helyét (own-scroll.js grabBar), a mozdulat végéig.
function pressBar(scroller, event, axis) {
  const vertical = axis === "y", pointer = event.pointerId;
  const place = e => {
    const box = clientRect(scroller), scale = (vertical ? box.height / scroller.offsetHeight : box.width / scroller.offsetWidth) || 1;
    return vertical ? (e.clientY - box.top) / scale - scroller.clientTop : (e.clientX - box.left) / scale - scroller.clientLeft;
  };
  const grip = grabBar(scroller, vertical, place(event));
  const move = e => { if (e.pointerId === pointer) { e.preventDefault(); grip(place(e)); } };
  const end = e => {
    if (e.pointerId !== pointer) return;
    removeEventListener("pointermove", move, true); removeEventListener("pointerup", end, true); removeEventListener("pointercancel", end, true);
  };
  addEventListener("pointermove", move, true); addEventListener("pointerup", end, true); addEventListener("pointercancel", end, true);
  return true;
}
function pressTrack(event) {
  const el = event.currentTarget, box = clientRect(el), scale = box.width / (el.offsetWidth || 1) || 1;
  const x = (event.clientX - box.left) / scale, y = (event.clientY - box.top) / scale;
  if (el.classList.contains("bar-y") && x >= el.clientLeft + el.clientWidth) return pressBar(el, event, "y");
  if (el.classList.contains("bar-x") && y >= el.clientTop + el.clientHeight) return pressBar(el, event, "x");
  return false;
}

// Sor / oszlop hozzáadása és törlése a fejlécsáv végén álló fogóval: kattintásra egy új sor / oszlop a végére, húzásra
// annyi, amennyit a mutató a sor / oszlop alapméretével elmegy (visszafelé húzva az utolsók törlődnek; a húzás egy
// visszavonási lépés). `grow(axis, phase)`: a szerkesztő (editor.js) jelzése, hogy a doboz kövesse-e a táblázatot.
function growHandle(h, edit, axis, grow, least) {
  const row = axis === "row", label = edit.growing?.axis === axis ? edit.growing.label : "◦";
  const title = row ? "Sor hozzáadása (húzva: több sor, visszafelé húzva törlés)" : "Oszlop hozzáadása (húzva: több oszlop, visszafelé húzva törlés)";
  return h("button", {type: "button", class: ["tn-grow", "tn-grow-" + axis, {active: edit.growing?.axis === axis}], title, "aria-label": row ? "Sor hozzáadása" : "Oszlop hozzáadása",
    onPointerdown: event => {
      event.stopPropagation(); event.preventDefault();
      if (event.button !== 0) return;
      const handle = event.currentTarget, pointer = event.pointerId;
      const scale = (row ? clientRect(handle).height / (handle.offsetHeight || 1) : clientRect(handle).width / (handle.offsetWidth || 1)) || 1;
      const start = {rows: edit.doc.size.rows, cols: edit.doc.size.cols}, from = row ? event.clientY : event.clientX;
      // A lépés az új sor / oszlop mérete (nem az utolsóé: magasított utolsó sor után a fogó elszaladt a mutató alól).
      const step = row ? rowHeight(edit.doc, start.rows, least) : defaultColumnWidth;
      // Visszafelé húzva csak az üres sorok / oszlopok törlődnek: a tartalmas utolsó sor / oszlop a határ (2026-12-18).
      const keep = Math.max(1, usedExtent(edit.doc, axis));
      edit.commitDraft();
      const base = JSON.stringify(edit.doc);
      let moved = false, count = 0;
      edit.growing = {axis, label: "◦"};
      grow?.(axis, "start");
      edit.touch();
      const move = e => {
        if (e.pointerId !== pointer) return;
        const distance = ((row ? e.clientY : e.clientX) - from) / scale;
        if (!moved && Math.abs(distance) < 4) return;
        if (!moved) { moved = true; edit.record(); }
        const next = Math.max(keep - (row ? start.rows : start.cols), Math.round(distance / step));
        if (next === count) return;
        count = next;
        edit.growing = {axis, label: count > 0 ? "+" + count : count < 0 ? "−" + -count : "◦"};
        edit.resizeTo(row ? start.rows + count : start.rows, row ? start.cols : start.cols + count, base);
      };
      const end = e => {
        if (e.pointerId !== pointer) return;
        removeEventListener("pointermove", move, true); removeEventListener("pointerup", end, true); removeEventListener("pointercancel", end, true);
        // Kattintás (mozdulat nélkül): egy sor / oszlop a végére.
        if (!moved && e.type === "pointerup") { edit.record(); edit.resizeTo(row ? start.rows + 1 : start.rows, row ? start.cols : start.cols + 1, base); }
        edit.growing = null;
        grow?.(axis, "end");
        edit.touch();
      };
      addEventListener("pointermove", move, true); addEventListener("pointerup", end, true); addEventListener("pointercancel", end, true);
    }}, label === "◦" ? h("span", {class: "tn-grow-mark", "aria-hidden": "true"}, label) : label);
}

// A fejlécsávok (oszlopbetűk, sorszámok) a rács görgetési helyzetét követik.
const headSlack = 64;
function syncHeads(scroller) {
  const grid = scroller.parentElement?.closest(".tn-grid");
  const cols = grid?.querySelector(".tn-colstrip"), rows = grid?.querySelector(".tn-rowstrip");
  if (cols && cols.scrollLeft !== scroller.scrollLeft) cols.scrollLeft = scroller.scrollLeft;
  if (rows && rows.scrollTop !== scroller.scrollTop) rows.scrollTop = scroller.scrollTop;
}

// Egysoros mező textarea-ként (sortörés nélkül; Enter nem tör sort, beillesztett sortörésből szóköz lesz): Safariban a
// vásznon álló szerkeszthető <input> fókuszálása (p1000: ~50 ms) és minden leütése (~70 ms) a lap méretével nő (az
// automatikus kitöltés bejárja a környezetét), a textarea-é ~1–5 ms (2026-12-07, PERF.md). A billentyűket a szerkesztő
// gyökere kezeli tovább (az Enter itt csak az alapértelmezett sortörést veszti el).
function lineField(h, props) {
  return h("textarea", {...props, rows: 1, wrap: "off", class: [props.class, "tn-line"],
    onKeydown: e => { if (e.key === "Enter" && !e.isComposing) e.preventDefault(); },
    onInput: e => {
      const el = e.target;
      if (/[\r\n]/.test(el.value)) { const at = el.selectionStart; el.value = el.value.replace(/\r?\n|\r/g, " "); el.setSelectionRange(at, at); }
      props.onInput?.(e);
    }});
}

// A fókusz a rejtett billentyűzet-nyelőre kerül (ha éppen nincs cellaszerkesztés).
function focusSink(from) {
  const root = from?.closest?.(".tn-table-editor") ?? from;
  // Ha már a nyelőn van a fókusz, nem hívjuk újra: a focus() azonnali elrendezést kényszerít ki (kattintásonként ~9 ms).
  const sink = root?.querySelector?.(".tn-sink");
  if (sink && sink.ownerDocument.activeElement !== sink) sink.focus({preventScroll: true});
}

// A legutóbb innen másolt tartomány: a helyi menü Beillesztése a rendszer vágólapjáról csak szöveget és HTML-t kap (a saját
// típust nem), ezért ha a vágólap szövege ezzel egyezik, a képletek és a formázás innen jönnek.
let lastClip = null;

function writeClip(event, data) {
  lastClip = data;
  event.clipboardData?.setData("text/plain", data.tsv);
  event.clipboardData?.setData("text/html", data.html);
  try { event.clipboardData?.setData(tableMime, data.json); } catch { /* egyes böngészők nem engedik a saját típust */ }
}

// Másolás / kivágás a helyi menüből (a rendszer vágólapjára, szöveg és HTML-táblázat).
export async function copyCells(edit, cut = false) {
  const data = cut ? edit.cut() : edit.copy();
  lastClip = data;
  try {
    const blob = (text, type) => new Blob([text], {type});
    await navigator.clipboard.write([new ClipboardItem({"text/plain": blob(data.tsv, "text/plain"), "text/html": blob(data.html, "text/html")})]);
  } catch {
    try { await navigator.clipboard.writeText(data.tsv); }
    catch { edit.problem = "A vágólap nem írható: használd a Ctrl/⌘ + C-t."; edit.touch(); }
  }
}

// Beillesztés a helyi menüből: a rendszer vágólapja (a böngésző engedélyt kérhet). Ha nem olvasható, a billentyűt ajánlja.
export async function pasteCells(edit) {
  let html = "", text = "";
  try {
    if (navigator.clipboard.read) {
      for (const item of await navigator.clipboard.read()) {
        if (item.types.includes("text/html")) html = await (await item.getType("text/html")).text();
        if (item.types.includes("text/plain")) text = await (await item.getType("text/plain")).text();
      }
    } else text = await navigator.clipboard.readText();
  } catch {
    edit.problem = "A vágólap nem olvasható: használd a Ctrl/⌘ + V-t."; edit.touch();
    return;
  }
  const own = lastClip && lastClip.tsv === text ? lastClip.json : null;
  try { edit.paste({json: own, rows: !own && html ? parseHTMLTable(html) : null, tsv: text}); }
  catch (error) { edit.problem = error.message; edit.touch(); }
}

// Az aktív cella látható maradjon (a görgetőn belül).
export function revealActive(root, edit) {
  const scroller = root?.querySelector?.(".tn-table-scroll");
  const cell = scroller?.querySelector?.("td.active");
  if (!scroller || !cell) return;
  const head = scroller.querySelector("thead")?.offsetHeight ?? 0;
  if (cell.offsetTop - head < scroller.scrollTop) scroller.scrollTop = cell.offsetTop - head;
  else if (cell.offsetTop + cell.offsetHeight > scroller.scrollTop + scroller.clientHeight) scroller.scrollTop = cell.offsetTop + cell.offsetHeight - scroller.clientHeight;
  const rowHead = scroller.querySelector(".tn-rowhead")?.offsetWidth ?? 0;
  if (cell.offsetLeft - rowHead < scroller.scrollLeft) scroller.scrollLeft = cell.offsetLeft - rowHead;
  else if (cell.offsetLeft + cell.offsetWidth > scroller.scrollLeft + scroller.clientWidth) scroller.scrollLeft = cell.offsetLeft + cell.offsetWidth - scroller.clientWidth;
}
