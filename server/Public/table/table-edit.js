// Táblázat szerkesztési mód: kijelölés, beírás, formázás, sor/oszlop, vágólap, visszavonás (docs/EXCEL.md 6. fejezet).
// DOM nélküli vezérlő; a nézet (table-view.js) rajzolja, az editor.js menti. Node-ban is tesztelhető.

import {attachSheet, cellName, columnName, limits, parseAddress, setCell, styleIndex, styleOf} from "./table-document.js";
import {display, parseInput, precise} from "./table-format.js";
import {completeFormula, move, sheetPrefix, shift, trailingFunction} from "./table-formula.js";
import {recalculate} from "./table-engine.js";
import {copySelection, parseTSV} from "./table-clipboard.js";

// Cellahivatkozás vagy tartomány, munkalap-előtaggal is (`B2`, `A1:C3`, `Költség!B2`, `'Terv 2027'!A1:A9`).
const SHEET_REF = /(?:(?:'(?:[^']|'')+'|[\p{L}_][\p{L}\p{N}_.]*)!)?\$?[A-Z]{1,3}\$?\d+(?::\$?[A-Z]{1,3}\$?\d+)?/;

const clamp = (value, low, high) => Math.max(low, Math.min(high, value));

export class TableEditor {
  // doc: a táblázat munkapéldánya (a vezérlő módosítja); onChange(doc): mentéskor hívódik.
  // plain: formázás és képletek nélküli mód (önálló CSV): minden cella szöveg, ahogy be van írva.
  // onSheet(doc): a mutatott munkalap megváltozott (váltás, visszavonás, munkalap-művelet).
  constructor(doc, {onChange = () => {}, onSheet = () => {}, plain = false} = {}) {
    this.doc = doc;
    this.onChange = onChange;
    this.onSheet = onSheet;
    this.plain = plain;
    this.active = {r: 0, c: 0};
    this.anchor = {r: 0, c: 0};
    this.draft = null;        // szerkesztett cella nyers szövege (null: nincs cellaszerkesztés)
    this.undoStack = [];
    this.redoStack = [];
    this.version = 0;         // a nézet ebből tudja, hogy újra kell rajzolni
  }

  get sel() {
    return {r0: Math.min(this.active.r, this.anchor.r), r1: Math.max(this.active.r, this.anchor.r),
      c0: Math.min(this.active.c, this.anchor.c), c1: Math.max(this.active.c, this.anchor.c)};
  }

  get activeName() { return cellName(this.active.r, this.active.c); }

  *selectedNames() {
    const {r0, r1, c0, c1} = this.sel;
    for (let r = r0; r <= r1; r++) for (let c = c0; c <= c1; c++) yield cellName(r, c);
  }

  touch() { this.version++; }

  // A cella szerkeszthető nyers szövege: képletnél "=…", számnál teljes pontosságú alak (15 értékes jegy) a formátum
  // jelével (%, pénznem), dátumnál a dátum. A kerekített kiírás nem kerülhet ide: F2+Enter után elveszne a pontosság.
  rawText(name) {
    const cell = this.doc.cells[name];
    if (!cell) return "";
    if (this.plain) return typeof cell.v === "string" ? cell.v : display(cell.v, null);
    if (cell.f != null) return "=" + cell.f;
    const v = cell.v, fmt = styleOf(this.doc, cell).fmt;
    if (typeof v === "number") {
      if (fmt?.kind === "date") return display(v, fmt).replace(/\u00a0/g, " ");
      if (fmt?.kind === "percent") return precise(v * 100) + "%";
      if (fmt?.kind === "currency") return fmt.before ? (fmt.symbol ?? "Ft") + " " + precise(v) : precise(v) + " " + (fmt.symbol ?? "Ft");
      return precise(v);
    }
    if (typeof v === "string") return parseInput(v).kind === "value" && typeof parseInput(v).value === "string" ? v : "'" + v;
    return display(v, null);
  }

  // MARK: Kijelölés

  select(r, c, extend = false) {
    this.commitDraft();
    // A széle fölé lépve a táblázat bővül (Enter / nyíl az utolsó soron, oszlopon), a korlátokon belül.
    r = clamp(r, 0, limits.maxRows - 1); c = clamp(c, 0, limits.maxCols - 1);
    if (r >= this.doc.size.rows) this.doc.size.rows = r + 1;
    if (c >= this.doc.size.cols) this.doc.size.cols = c + 1;
    this.active = {r, c};
    if (!extend) this.anchor = {...this.active};
    this.touch();
  }

  selectRow(r, extend = false) {
    this.commitDraft();
    this.anchor = extend ? {r: this.anchor.r, c: 0} : {r, c: 0};
    this.active = {r, c: this.doc.size.cols - 1};
    this.touch();
  }

  selectColumn(c, extend = false) {
    this.commitDraft();
    this.anchor = extend ? {r: 0, c: this.anchor.c} : {r: 0, c};
    this.active = {r: this.doc.size.rows - 1, c};
    this.touch();
  }

  moveBy(dr, dc, extend = false) {
    this.select(this.active.r + dr, this.active.c + dc, extend);
  }

  // Ctrl+nyíl: a következő kitöltött/üres határig (Excel).
  jump(dr, dc, extend = false) {
    const filled = (r, c) => this.doc.cells[cellName(r, c)]?.v != null || this.doc.cells[cellName(r, c)]?.f != null;
    let {r, c} = this.active;
    const inside = (r, c) => r >= 0 && c >= 0 && r < this.doc.size.rows && c < this.doc.size.cols;
    const startFilled = filled(r, c) && inside(r + dr, c + dc) && filled(r + dr, c + dc);
    while (inside(r + dr, c + dc)) {
      r += dr; c += dc;
      if (startFilled ? !inside(r + dr, c + dc) || !filled(r + dr, c + dc) : filled(r, c)) break;
    }
    this.select(r, c, extend);
  }

  // MARK: Beírás

  startDraft(text = null) {
    this.draft = text ?? this.rawText(this.activeName);
    // Beírás (gépeléssel indult) vagy szerkesztés (F2, dupla kattintás, Enter): beírásnál a nyilak képletben hivatkozást
    // szúrnak be, szerkesztésnél a kurzort mozgatják; F2 vált a kettő között (Excel: Beírás / Szerkesztés mód).
    this.draftMode = text == null ? "edit" : "enter";
    this.pointRef = null; this.pointSpan = null;
    // Változatlan vázlat (F2 / dupla kattintás, majd Enter) nem írja felül a cellát: így a 15 jegyen túli pontosság
    // és a beírt alak sem vész el (audit, 2026-11-24).
    this.draftOriginal = text == null ? this.draft : null;
    this.touch();
  }

  // Gépelés: a rámutatás véget ér (a következő kattintás / nyíl a kurzor helyéről dönt).
  setDraft(text) { this.draft = text; this.pointSpan = null; this.pointRef = null; this.touch(); }

  cancelDraft() { this.draft = null; this.returnHome(); this.touch(); }

  // Képletírás közben kattintott cella hivatkozásként a képletbe kerül: a `pointSpan` helyére (beginPoint, pointByKey),
  // ennek híján a végére (a végén álló hivatkozás helyére). Függvénynév után a nyitó zárójel magától jön.
  insertReference(r, c, r1 = r, c1 = c) {
    if (this.plain || this.draft == null || !this.draft.startsWith("=")) return false;
    // Másik munkalapon (képletírás közben fülre kattintva, formulaHome) a hivatkozás munkalap-előtagot kap.
    const prefix = this.formulaHome && this.formulaHome.doc !== this.doc ? sheetPrefix(this.doc.name) : "";
    const ref = prefix + cellName(Math.min(r, r1), Math.min(c, c1)) + (r1 !== r || c1 !== c ? ":" + cellName(Math.max(r, r1), Math.max(c, c1)) : "");
    let span = this.pointSpan;
    if (!span) {
      const end = this.draft.length, last = new RegExp(SHEET_REF.source + "$", "iu").exec(this.draft);
      span = {from: last ? last.index : end, to: end};
    }
    let head = this.draft.slice(0, span.from);
    if (span.from === span.to && trailingFunction(head)) head = head.trimEnd() + "(";
    this.draft = head + ref + this.draft.slice(span.to);
    this.pointSpan = {from: head.length, to: head.length + ref.length};
    // A kurzor a beszúrt hivatkozás mögé (a nézet a következő rajzoláskor állítja be).
    this.caretPending = head.length + ref.length;
    // A legutóbb rámutatott hivatkozás (r, c a kiinduló sarok, r1, c1 a mozgó): a nyíl innen lép tovább.
    this.pointRef = {r, c, r1, c1, text: ref};
    this.touch();
    return true;
  }

  // Egérrel rámutatás képletírás közben, a kurzor (`caret`) helyétől függően (Excel, Google Táblázatok, LibreOffice):
  // - a kurzor egy hivatkozáson áll vagy közvetlenül mögötte: a kijelölés azt cseréli (=SUM(A1:B2) → =SUM(C1:C5));
  // - operátor, nyitó zárójel, elválasztó vagy függvénynév után: új hivatkozás a kurzor helyére;
  // - a kurzor előtt csak záró zárójel áll egy hivatkozás után (=SUM(A1:B2)| – így nyílik meg a meglévő képlet): az a
  //   hivatkozás cserélődik, vagyis a kijelölés lesz a képlet új adattartománya;
  // - különben nincs rámutatás (a kattintás elfogadja a képletet és kijelöl, mint eddig).
  // Idézőjeles szövegben nem keres hivatkozást.
  pointSpanAt(caret) {
    const text = this.draft;
    if (this.plain || text == null || !text.startsWith("=")) return null;
    caret = clamp(caret ?? text.length, 1, text.length);
    const quoted = new Array(text.length).fill(false);
    for (let i = 0, quote = null; i < text.length; i++) {
      if (quote) { quoted[i] = true; if (text[i] === quote) quote = null; }
      else if (text[i] === '"' || text[i] === "'") { quote = text[i]; quoted[i] = true; }
    }
    const refs = [];
    for (const m of text.matchAll(new RegExp(SHEET_REF.source, "giu"))) {
      const from = m.index, to = from + m[0].length, before = text[from - 1], after = text[to];
      if (quoted[from] || (before && /[\p{L}\p{N}_.$!]/u.test(before)) || (after && /[\p{L}\p{N}_(]/u.test(after))) continue;
      refs.push({from, to});
    }
    const inside = refs.find(ref => ref.from <= caret && caret <= ref.to);
    if (inside) return inside;
    const head = text.slice(0, caret);
    if (text[caret] !== "(" && (/[=+\-*/^&(;,<>:]\s*$/.test(head) || trailingFunction(head.trimEnd()))) return {from: caret, to: caret};
    const behind = refs.filter(ref => ref.to <= caret && /^[\s)]*$/.test(text.slice(ref.to, caret))).at(-1);
    return behind ?? null;
  }

  // Egérrel rámutatás kezdete (a cella lenyomásakor): igaz, ha a kattintás hivatkozás lesz.
  beginPoint(caret) {
    const span = this.pointSpanAt(caret);
    if (!span) return false;
    this.pointSpan = span;
    return true;
  }

  // Képletírás közben a vezérlő eldönti, hogy egy kattintás hivatkozás-beszúrás legyen-e: igen, ha a képlet
  // operátorra, nyitó zárójelre, elválasztóra, függvénynévre (`=SUM`) vagy már egy hivatkozásra végződik.
  get pointing() {
    if (this.plain || this.draft == null || !this.draft.startsWith("=")) return false;
    const text = this.draft.trimEnd();
    return /([=+\-*/^&(;,<>:]|\$?[A-Z]{1,3}\$?\d+)$/i.test(text) || !!trailingFunction(text) || (!!this.formulaHome && /!$/.test(text));
  }

  // Nyíl képletírás közben (Excel „Rámutatás”): ha a képlet operátorra, nyitó zárójelre, elválasztóra vagy függvénynévre
  // végződik, vagy az utolsó hivatkozás rámutatással került be, a nyíl hivatkozást szúr be / léptet, Shift+nyíl
  // tartományt nyit. A kiindulás az aktív cella; a táblázat széle nem bővül. Ha a kurzor nem a szöveg végén áll, vagy a
  // vázlat szerkesztésként (F2, dupla kattintás) indult, a nyíl a kurzort mozgatja.
  pointByKey(dr, dc, extend = false, caretAtEnd = true) {
    if (this.plain || this.draft == null || !this.draft.startsWith("=") || this.draftMode !== "enter" || !caretAtEnd) return false;
    const text = this.draft.trimEnd(), last = this.pointRef;
    const continuing = last && text.toUpperCase().endsWith(last.text.toUpperCase());
    if (!continuing && !/[=+\-*/^&(;,<>:]$/.test(text) && !trailingFunction(text)) return false;
    const clampR = r => clamp(r, 0, this.doc.size.rows - 1), clampC = c => clamp(c, 0, this.doc.size.cols - 1);
    if (!continuing) {
      const r = clampR(this.active.r + dr), c = clampC(this.active.c + dc);
      this.pointSpan = {from: this.draft.length, to: this.draft.length};
      return this.insertReference(r, c);
    }
    const r1 = clampR(last.r1 + dr), c1 = clampC(last.c1 + dc);
    return extend ? this.insertReference(last.r, last.c, r1, c1) : this.insertReference(r1, c1);
  }

  commitDraft() {
    if (this.draft == null) return false;
    // Képletnél a hiányzó záró zárójel és a magában álló tartomány összege (completeFormula).
    const text = this.plain ? this.draft : completeFormula(this.draft);
    this.draft = null;
    // Másik munkalapról hivatkozva: a képlet a kiinduló cellába kerül, és újra az a munkalap látszik.
    this.returnHome();
    if (text === this.draftOriginal) { this.touch(); return true; }
    this.setInput(this.activeName, text);
    return true;
  }

  // Egy cella beírt szövege → érték vagy képlet; a felismert formátum a cella stílusába kerül, ha még nincs.
  setInput(name, text, {record = true} = {}) {
    if (record) this.record();
    if (this.plain) {
      setCell(this.doc, name, text === "" ? null : {v: text});
      if (record) this.changed([name]);
      return;
    }
    const cell = {...(this.doc.cells[name] ?? {})};
    delete cell.f; delete cell.v; delete cell.fx;
    const parsed = parseInput(text);
    if (parsed.kind === "formula") {
      cell.f = parsed.formula;
      // Dátumot adó képlet (=TODAY(), =DATE(…), =NOW(), =TIME(…)): formátum nélküli cellában dátum- / időformátum.
      const outer = /^\s*(TODAY|NOW|DATE|TIME|EDATE|EOMONTH)\s*\(/i.exec(parsed.formula)?.[1]?.toUpperCase();
      const style = styleOf(this.doc, cell);
      if (outer && !style.fmt) {
        const pattern = outer === "NOW" ? "yyyy.MM.dd. HH:mm" : outer === "TIME" ? "HH:mm" : "yyyy.MM.dd.";
        cell.s = styleIndex(this.doc, {...style, fmt: {kind: "date", pattern}});
      }
    }
    else if (parsed.kind === "value") {
      cell.v = parsed.value;
      const style = styleOf(this.doc, cell);
      if (parsed.format && !style.fmt) cell.s = styleIndex(this.doc, {...style, fmt: parsed.format});
    }
    setCell(this.doc, name, cell);
    if (record) this.changed([name]);
  }

  clearSelection() {
    this.record();
    const names = [...this.selectedNames()];
    for (const name of names) {
      const cell = this.doc.cells[name];
      if (cell) setCell(this.doc, name, {s: cell.s});
    }
    this.changed(names);
  }

  // MARK: Formázás

  styleSelection(update) {
    if (this.plain) return;
    this.commitDraft();
    this.record();
    for (const name of this.selectedNames()) {
      const cell = {...(this.doc.cells[name] ?? {})};
      cell.s = styleIndex(this.doc, update({...styleOf(this.doc, cell)}));
      setCell(this.doc, name, cell);
    }
    this.changed([]);
  }

  // B / I / U / O: ha a kijelölés minden cellája be van kapcsolva, kikapcsol; különben bekapcsol.
  toggle(key) {
    const on = [...this.selectedNames()].every(name => styleOf(this.doc, this.doc.cells[name])[key]);
    this.styleSelection(style => ({...style, [key]: on ? undefined : 1}));
  }

  isOn(key) { return [...this.selectedNames()].every(name => styleOf(this.doc, this.doc.cells[name])[key]); }

  activeStyle() { return styleOf(this.doc, this.doc.cells[this.activeName]); }

  setStyle(key, value) { this.styleSelection(style => ({...style, [key]: value ?? undefined})); }

  // Tizedesjegy −/+ : a számformátum `dec` mezője (általános formátumból 2 tizedes számformátum lesz).
  stepDecimals(delta) {
    this.styleSelection(style => {
      const fmt = style.fmt && !["general", "date", "text", "fraction"].includes(style.fmt.kind)
        ? {...style.fmt} : {kind: "number", dec: 2, group: true};
      fmt.dec = clamp((fmt.dec ?? 2) + delta, 0, 10);
      return {...style, fmt};
    });
  }

  // Keret: mode = all | outer | none | top | bottom | left | right | innerH | innerV; line = {w, color, style}.
  border(mode, line = {w: 1, color: "#000000", style: "solid"}) {
    if (this.plain) return;
    const {r0, r1, c0, c1} = this.sel;
    this.commitDraft();
    this.record();
    for (let r = r0; r <= r1; r++) for (let c = c0; c <= c1; c++) {
      const name = cellName(r, c);
      const cell = {...(this.doc.cells[name] ?? {})};
      const style = {...styleOf(this.doc, cell)};
      const border = {...(style.border ?? {})};
      const sides = {
        all: ["top", "right", "bottom", "left"],
        outer: [r === r0 && "top", r === r1 && "bottom", c === c0 && "left", c === c1 && "right"],
        top: [r === r0 && "top"], bottom: [r === r1 && "bottom"], left: [c === c0 && "left"], right: [c === c1 && "right"],
        innerH: [r > r0 && "top", r < r1 && "bottom"], innerV: [c > c0 && "left", c < c1 && "right"],
        none: [],
      }[mode].filter(Boolean);
      if (mode === "none") { delete style.border; }
      else { for (const side of sides) border[side] = {...line}; style.border = border; }
      cell.s = styleIndex(this.doc, style);
      setCell(this.doc, name, cell);
    }
    this.changed([]);
  }

  // MakeSnapshoot (cellás helyi menü): a kijelölés képletes cellái a mostani értéküket kapják, a képlet megszűnik. Az
  // eredeti képlet `fx` megjegyzésként marad (mint a nem támogatott importált képletnél): a cella „rögzített” jelet kap, a
  // súgója mutatja a képletet. Visszavonható. Igaz, ha volt képletes cella.
  hasFormula() { return !this.plain && [...this.selectedNames()].some(name => this.doc.cells[name]?.f != null); }
  snapshot() {
    if (this.plain) return false;
    this.commitDraft();
    const names = [...this.selectedNames()].filter(name => this.doc.cells[name]?.f != null);
    if (!names.length) return false;
    this.record();
    for (const name of names) {
      const {f, ...cell} = this.doc.cells[name];
      setCell(this.doc, name, {...cell, fx: f});
    }
    this.changed(names);
    return true;
  }

  // A keret vonala (vastagság, stílus, szín): a következő keret ezt kapja, és a kijelölés meglévő keretei is átállnak
  // (így lehet utólag vastagítani vagy átszínezni a rácsot). Igaz, ha a táblázat változott.
  setBorderLine(change) {
    this.borderLine = {w: 1, color: "#000000", style: "solid", ...this.borderLine, ...change};
    const names = this.plain ? [] : [...this.selectedNames()].filter(name => Object.keys(styleOf(this.doc, this.doc.cells[name]).border ?? {}).length);
    if (!names.length) { this.touch(); return false; }
    this.commitDraft();
    this.record();
    for (const name of names) {
      const cell = {...this.doc.cells[name]}, style = {...styleOf(this.doc, cell)};
      style.border = Object.fromEntries(Object.entries(style.border).map(([side, line]) => [side, {...line, ...change}]));
      cell.s = styleIndex(this.doc, style);
      setCell(this.doc, name, cell);
    }
    this.changed([]);
    return true;
  }

  // Σ: több cellánál oszloponként SUM a kijelölés alá; egy cellánál a fölötte lévő összefüggő számok összege.
  autoSum() {
    if (this.plain) return;
    this.commitDraft();
    const {r0, r1, c0, c1} = this.sel;
    const isNumber = (r, c) => typeof this.doc.cells[cellName(r, c)]?.v === "number";
    this.record();
    const changed = [];
    if (r0 === r1 && c0 === c1) {
      let top = r0;
      while (top > 0 && isNumber(top - 1, c0)) top--;
      if (top === r0) { this.undoStack.pop(); return; }
      const name = cellName(r0, c0);
      setCell(this.doc, name, {...(this.doc.cells[name] ?? {}), f: "SUM(" + cellName(top, c0) + ":" + cellName(r0 - 1, c0) + ")", v: undefined});
      changed.push(name);
    } else {
      const target = r1 + 1;
      if (target >= limits.maxRows) { this.undoStack.pop(); return; }
      this.doc.size.rows = Math.max(this.doc.size.rows, target + 1);
      for (let c = c0; c <= c1; c++) {
        const name = cellName(target, c);
        setCell(this.doc, name, {...(this.doc.cells[name] ?? {}), f: "SUM(" + cellName(r0, c) + ":" + cellName(r1, c) + ")"});
        changed.push(name);
      }
    }
    this.changed(changed);
  }

  // MARK: Sorok és oszlopok

  // Beszúrás (count > 0) vagy törlés (count < 0) az `at` helytől; a cellák, a méretek és a képletek eltolódnak.
  shiftAxis(axis, at, count) {
    this.commitDraft();
    const doc = this.doc, size = axis === "row" ? "rows" : "cols";
    const maximum = axis === "row" ? limits.maxRows : limits.maxCols;
    if (count > 0 && doc.size[size] + count > maximum) return false;
    if (count < 0 && doc.size[size] + count < 1) return false;
    this.record();
    this.shiftCells(axis, at, count);
    this.active = {r: clamp(this.active.r, 0, doc.size.rows - 1), c: clamp(this.active.c, 0, doc.size.cols - 1)};
    this.anchor = {...this.active};
    this.changed(null);
    return true;
  }

  // A táblázat mérete a végén (a fejlécsávok +/− fogója, húzással): `base` a húzás elején mentett állapot (JSON), ebből
  // számol minden lépés, így oda-vissza húzva semmi nem vész el; a visszavonáshoz a húzás eleje egy lépés (record).
  resizeTo(rows, cols, base) {
    this.commitDraft();
    const start = JSON.parse(base);
    rows = clamp(Math.round(rows), 1, limits.maxRows); cols = clamp(Math.round(cols), 1, limits.maxCols);
    if (rows === this.doc.size.rows && cols === this.doc.size.cols) return false;
    for (const key of Object.keys(this.doc)) delete this.doc[key];
    Object.assign(this.doc, start);
    if (rows < start.size.rows) this.shiftCells("row", rows, rows - start.size.rows, false); else this.doc.size.rows = rows;
    if (cols < start.size.cols) this.shiftCells("col", cols, cols - start.size.cols, false); else this.doc.size.cols = cols;
    this.active = {r: clamp(this.active.r, 0, rows - 1), c: clamp(this.active.c, 0, cols - 1)};
    this.anchor = {r: clamp(this.anchor.r, 0, rows - 1), c: clamp(this.anchor.c, 0, cols - 1)};
    this.changed(null);
    return true;
  }

  // A cellák, a méretek és a képletek eltolása (rögzítés és mentés nélkül). Munkafüzetben a munkalapra név szerint mutató
  // hivatkozások is eltolódnak, a többi munkalapon is (docs/munkalapok-plan.md 2. fejezet).
  // `others`: a többi munkalap képletei is (a méretfogó húzása – resizeTo – csak üres szélső sort / oszlopot vesz el, és
  // lépésenként a kiinduló állapotból számol, ezért ott nem).
  shiftCells(axis, at, count, others = true) {
    const doc = this.doc, size = axis === "row" ? "rows" : "cols";
    const sheetName = doc.book ? doc.name : null;
    if (sheetName != null && others) for (const other of doc.book.sheets) if (other !== doc) {
      for (const cell of Object.values(other.cells)) if (cell.f != null && cell.f.includes("!")) cell.f = shift(cell.f, axis, at, count, sheetName, false);
    }
    const cells = {};
    for (const [name, cell] of Object.entries(doc.cells)) {
      const address = parseAddress(name);
      let index = axis === "row" ? address.row : address.col;
      if (count < 0 && index >= at && index < at - count) continue;
      if (index >= at) index += count;
      const moved = {...cell};
      if (moved.f != null) moved.f = shift(moved.f, axis, at, count, sheetName, true);
      cells[axis === "row" ? cellName(index, address.col) : cellName(address.row, index)] = moved;
    }
    doc.cells = cells;
    const info = axis === "row" ? doc.rows : doc.cols;
    if (info) {
      const next = {};
      for (const [key, value] of Object.entries(info)) {
        let index = axis === "row" ? Number(key) - 1 : parseAddress(key + "1").col;
        if (count < 0 && index >= at && index < at - count) continue;
        if (index >= at) index += count;
        next[axis === "row" ? String(index + 1) : columnName(index)] = value;
      }
      if (axis === "row") doc.rows = next; else doc.cols = next;
    }
    doc.size[size] += count;
  }

  insertRows(before = true) { const {r0, r1} = this.sel; return this.shiftAxis("row", before ? r0 : r1 + 1, r1 - r0 + 1); }
  insertCols(before = true) { const {c0, c1} = this.sel; return this.shiftAxis("col", before ? c0 : c1 + 1, c1 - c0 + 1); }
  deleteRows() { const {r0, r1} = this.sel; return this.shiftAxis("row", r0, -(r1 - r0 + 1)); }
  deleteCols() { const {c0, c1} = this.sel; return this.shiftAxis("col", c0, -(c1 - c0 + 1)); }

  // `min`: a legkisebb szélesség (table-view.js narrowestColumn: egy betű és a margó).
  setColumnWidth(c, width, {record = true, min = 28} = {}) {
    if (record) this.record();
    this.doc.cols ??= {};
    this.doc.cols[columnName(c)] = {w: clamp(Math.round(width), min, 2000)};
    if (record) this.changed([]); else this.touch();
  }

  // Sormagasság (a sorszám szélén húzva); `min`: a betű magassága (table-view.js leastRowHeight).
  // `min`: az alsó korlát (table-view.js rowFloor: 13-as betűtől 24 px, kisebb betűnél arányosan kevesebb).
  setRowHeight(r, height, {record = true, min = 24} = {}) {
    if (record) this.record();
    this.doc.rows ??= {};
    this.doc.rows[String(r + 1)] = {h: clamp(Math.round(height), min, 2000)};
    if (record) this.changed([]); else this.touch();
  }

  // MARK: Vágólap

  copy() { this.commitDraft(); return copySelection(this.doc, this.sel); }

  cut() {
    const data = this.copy();
    this.clearSelection();
    return data;
  }

  // Beillesztés az aktív cellától: saját formátum (képletekkel, eltolva), HTML-táblázat (stílussal) vagy TSV.
  paste({json, rows: htmlRows, tsv}) {
    this.commitDraft();
    const {r: r0, c: c0} = this.active;
    let grid;
    if (this.plain) grid = (htmlRows ? htmlRows.map(row => row.map(item => item.text)) : parseTSV(tsv ?? "")).map(row => row.map(text => ({text, plain: true})));
    else if (json) {
      const clip = JSON.parse(json);
      grid = clip.cells.map(row => row.map(cell => cell && {cell, origin: clip.origin}));
    } else if (htmlRows) grid = htmlRows.map(row => row.map(item => ({text: item.text, style: item.style})));
    else grid = parseTSV(tsv ?? "").map(row => row.map(text => ({text})));
    if (!grid.length) return;
    const rows = grid.length, cols = Math.max(...grid.map(row => row.length));
    if (r0 + rows > limits.maxRows || c0 + cols > limits.maxCols) throw Error("A beillesztett tartomány túl nagy.");
    this.record();
    this.doc.size.rows = Math.max(this.doc.size.rows, r0 + rows);
    this.doc.size.cols = Math.max(this.doc.size.cols, c0 + cols);
    const changed = [];
    grid.forEach((row, i) => row.forEach((item, j) => {
      const name = cellName(r0 + i, c0 + j);
      changed.push(name);
      if (!item) { setCell(this.doc, name, null); return; }
      if (item.plain) { this.setInput(name, item.text, {record: false}); return; }
      if (item.cell) {
        const {style, ...cell} = item.cell;
        if (cell.f != null) cell.f = move(cell.f, r0 - item.origin.row, c0 - item.origin.col);
        cell.s = style ? styleIndex(this.doc, style) : 0;
        setCell(this.doc, name, cell);
        return;
      }
      const current = this.doc.cells[name];
      setCell(this.doc, name, item.style ? {s: styleIndex(this.doc, {...styleOf(this.doc, current), ...item.style})} : {s: current?.s});
      // Külső forrásból képlet nem jön (CSV-hez hasonlóan): az "=" kezdetű szöveg szöveg marad.
      const parsed = parseInput(item.text);
      this.setInput(name, parsed.kind === "formula" ? "'" + item.text.trim() : item.text, {record: false});
    }));
    this.anchor = {r: r0, c: c0};
    this.active = {r: r0 + rows - 1, c: c0 + cols - 1};
    this.changed(changed);
  }

  // MARK: Visszavonás, mentés

  // Visszavonási pont. Munkafüzetben az egész munkafüzet és az aktív munkalap helye (a munkalap-műveletek és a más
  // munkalapon eltolt képletek is visszavonhatók); önálló táblázatnál (CSV) a táblázat.
  state() {
    const book = this.doc.book;
    return book ? JSON.stringify({sheet: book.sheets.indexOf(this.doc), styles: book.styles, sheets: book.sheets}) : JSON.stringify(this.doc);
  }

  record() {
    this.undoStack.push(this.state());
    if (this.undoStack.length > 100) this.undoStack.shift();
    this.redoStack = [];
  }

  restore(from, to) {
    if (!from.length) return false;
    this.commitDraft();
    to.push(this.state());
    const previous = JSON.parse(from.pop());
    const book = this.doc.book;
    if (book && previous.sheets) {
      const before = this.doc.id;
      // A megmaradó munkalapok objektuma ugyanaz marad (a hívók a munkalapot tarthatják), csak a tartalma cserélődik.
      const known = new Map(book.sheets.map(sheet => [sheet.id, sheet]));
      book.styles = previous.styles;
      book.sheets = previous.sheets.map(data => {
        const sheet = known.get(data.id);
        if (!sheet) return attachSheet(book, data);
        for (const key of Object.keys(sheet)) delete sheet[key];
        return Object.assign(sheet, data);
      });
      this.doc = book.sheets[clamp(previous.sheet, 0, book.sheets.length - 1)];
      if (this.doc.id !== before) this.onSheet(this.doc);
    } else {
      for (const key of Object.keys(this.doc)) delete this.doc[key];
      Object.assign(this.doc, previous);
    }
    this.active = {r: clamp(this.active.r, 0, this.doc.size.rows - 1), c: clamp(this.active.c, 0, this.doc.size.cols - 1)};
    this.anchor = {...this.active};
    this.touch();
    this.onChange(this.doc);
    return true;
  }

  // MARK: Munkalapok (docs/munkalapok-plan.md 3. fejezet)

  get book() { return this.doc.book ?? null; }
  get sheetIndex() { return this.book ? this.book.sheets.indexOf(this.doc) : 0; }

  // Munkalapváltás (nem visszavonható lépés, nem mentődik a munkafüzetbe; a doboz `file.sheet` mezőjét az onSheet állítja).
  // Képletírás közben (a vázlat „=”-rel kezdődik) a vázlat megmarad: a másik munkalap cellájára kattintva a hivatkozás
  // munkalap-előtaggal kerül a képletbe (`Költség!B2`, `'Terv 2027'!A1`), elfogadáskor a képlet a kiinduló cellába kerül.
  switchSheet(index) {
    const book = this.book;
    if (!book || !book.sheets[index] || book.sheets[index] === this.doc) return false;
    const formula = !this.plain && typeof this.draft === "string" && this.draft.startsWith("=");
    if (formula) {
      this.formulaHome ??= {doc: this.doc, active: {...this.active}, anchor: {...this.anchor}, scrollTop: this.scrollTop, scrollLeft: this.scrollLeft};
      this.pointSpan = null; this.pointRef = null;
      if (book.sheets[index] === this.formulaHome.doc) { this.returnHome(); return true; }
    } else this.commitDraft();
    this.doc = book.sheets[index];
    this.active = {r: 0, c: 0};
    this.anchor = {r: 0, c: 0};
    this.scrollTop = 0;
    this.scrollLeft = 0;
    this.onSheet(this.doc);
    this.touch();
    return true;
  }

  // Vissza a képlet kiinduló munkalapjára és cellájára (formulaHome), ha másik munkalapról hivatkoztunk.
  returnHome() {
    const home = this.formulaHome;
    if (!home) return;
    this.formulaHome = null;
    if (!this.book?.sheets.includes(home.doc)) return;
    const moved = home.doc !== this.doc;
    this.doc = home.doc;
    this.active = home.active;
    this.anchor = home.anchor;
    this.scrollTop = home.scrollTop;
    this.scrollLeft = home.scrollLeft;
    if (moved) this.onSheet(this.doc);
  }

  // Munkalap-művelet (table-workbook.js): visszavonható, utána mentés. `run(book)` igaz / a munkalap: sikerült, szöveg:
  // hibaüzenet. Utána a `select` (index) munkalap látszik; ha nincs, a művelet által adott (új, másolt) munkalap, különben
  // a mostani (ha törölték, az első).
  sheetChange(run, select = null) {
    const book = this.book;
    if (!book || this.plain) return false;
    this.commitDraft();
    const undo = this.state();
    const result = run(book);
    if (!result || typeof result === "string") return result;
    this.undoStack.push(undo);
    if (this.undoStack.length > 100) this.undoStack.shift();
    this.redoStack = [];
    const made = typeof result === "object" && book.sheets.includes(result) ? result : null;
    const target = typeof select === "number" ? book.sheets[select] : made ?? (book.sheets.includes(this.doc) ? this.doc : book.sheets[0]);
    if (target && target !== this.doc) {
      this.doc = target;
      this.active = {r: 0, c: 0};
      this.anchor = {r: 0, c: 0};
      this.onSheet(this.doc);
    }
    this.touch();
    this.onChange(this.doc);
    return result;
  }

  undo() { return this.restore(this.undoStack, this.redoStack); }
  redo() { return this.restore(this.redoStack, this.undoStack); }

  // Változás után: újraszámolás (null: minden; [] csak stílus, nincs számolás) és mentés.
  changed(names) {
    if (this.plain) { /* nincs képlet, nincs számolás */ }
    else if (names === null) recalculate(this.doc);
    else if (names.length) recalculate(this.doc, names);
    this.touch();
    this.onChange(this.doc);
  }

  // MARK: Billentyűzet

  // Billentyű kezelése; true, ha a vezérlő kezelte (ilyenkor a hívó megállítja az eseményt).
  keydown(event) {
    const key = event.key, ctrl = event.ctrlKey || event.metaKey, shiftKey = event.shiftKey;
    if (this.draft != null) {
      if (key === "Escape") { this.cancelDraft(); return true; }
      // Enter: elfogadja a beírást, a cella kijelölve marad (nem ugrik a következőre). Tovább a nyilakkal / Tabbal.
      if (key === "Enter" && !event.altKey) { this.commitDraft(); return true; }
      if (key === "Tab") { this.commitDraft(); this.moveBy(0, shiftKey ? -1 : 1); return true; }
      if (key === "F2") { this.draftMode = this.draftMode === "enter" ? "edit" : "enter"; this.pointRef = null; this.touch(); return true; }
      const pointArrows = !ctrl && !event.altKey && {ArrowUp: [-1, 0], ArrowDown: [1, 0], ArrowLeft: [0, -1], ArrowRight: [0, 1]}[key];
      if (pointArrows) {
        const field = event.target, value = typeof field?.value === "string" ? field.value : null;
        const caretAtEnd = value == null || field.selectionStart == null || (field.selectionStart === value.length && field.selectionEnd === value.length);
        if (this.pointByKey(...pointArrows, shiftKey, caretAtEnd)) return true;
      }
      return false;  // a szövegmező kezeli
    }
    if (ctrl) {
      const lower = key.toLowerCase();
      if (lower === "z") { shiftKey ? this.redo() : this.undo(); return true; }
      if (lower === "y") { this.redo(); return true; }
      if (["b", "i", "u"].includes(lower)) { if (!this.plain) this.toggle(lower); return true; }
      if (lower === "a") { this.anchor = {r: 0, c: 0}; this.active = {r: this.doc.size.rows - 1, c: this.doc.size.cols - 1}; this.touch(); return true; }
      const arrows = {ArrowUp: [-1, 0], ArrowDown: [1, 0], ArrowLeft: [0, -1], ArrowRight: [0, 1]}[key];
      if (arrows) { this.jump(...arrows, shiftKey); return true; }
      if (key === "Home") { this.select(0, 0, shiftKey); return true; }
      return false;
    }
    const arrows = {ArrowUp: [-1, 0], ArrowDown: [1, 0], ArrowLeft: [0, -1], ArrowRight: [0, 1]}[key];
    if (arrows) { this.moveBy(...arrows, shiftKey); return true; }
    if (key === "Tab") { this.moveBy(0, shiftKey ? -1 : 1); return true; }
    // Enter a kijelölt cellán: szerkesztés indítása (mint az F2).
    if (key === "Enter") { this.startDraft(); return true; }
    if (key === "Home") { this.select(this.active.r, 0, shiftKey); return true; }
    if (key === "End") { this.select(this.active.r, this.doc.size.cols - 1, shiftKey); return true; }
    if (key === "F2") { this.startDraft(); return true; }
    if (key === "Delete" || key === "Backspace") { this.clearSelection(); return true; }
    if (key.length === 1 && !event.altKey && !event.isComposing) { this.startDraft(key); return true; }
    return false;
  }
}
