// Kiértékelés, függőségi gráf, újraszámolás (docs/EXCEL.md 4. fejezet). Swift párja: Sources/ThinkTable/TableEngine.swift.
// Belső érték: {t: "empty"} | {t: "number", v} | {t: "text", v} | {t: "bool", v} | {t: "error", v}.

import {parse, references} from "./table-formula.js";
import {cellName, parseAddress} from "./table-document.js";
import {civilFromDays, dateRange, epochOffset, general, parseInput, roundHalfAway} from "./table-format.js";

const EMPTY = {t: "empty"};
const num = v => ({t: "number", v});
const err = v => ({t: "error", v});
const checked = n => Number.isFinite(n) ? num(n) : err("#NUM!");
const same = (a, b) => a.t === b.t && a.v === b.v;

// Cellaérték (fájl) → belső érték.
function fromCell(value) {
  if (value == null) return EMPTY;
  if (typeof value === "number") return num(value);
  if (typeof value === "string") return {t: "text", v: value};
  if (typeof value === "boolean") return {t: "bool", v: value};
  return err(value.err);
}

// Belső érték → cellaérték (fájl). Üres → 0, nem véges szám → #NUM!.
function toCell(value) {
  switch (value.t) {
    case "empty": return 0;
    case "number": return Number.isFinite(value.v) ? (value.v === 0 ? 0 : value.v) : {err: "#NUM!"};  // -0 → 0
    case "error": return {err: value.v};
    default: return value.v;
  }
}

const parseCache = new Map();
function parsed(formula) {
  if (parseCache.has(formula)) return parseCache.get(formula);
  let result;
  try { result = parse(formula); } catch { result = null; }
  if (parseCache.size > 5000) parseCache.clear();
  parseCache.set(formula, result);
  return result;
}

// A munkafüzet munkalapjainak kiértékelői: a munkalapközi hivatkozás (`Munka2!A1`) a másik munkalap kiértékelőjét kérdezi,
// így a kör munkalapokon át is #CIRC! (Swift TableEngine.Book).
class Book {
  constructor(docs, names, resolver, dirty) {
    this.names = new Map();
    names.forEach((name, index) => { if (!this.names.has(name.toLowerCase())) this.names.set(name.toLowerCase(), index); });
    this.contexts = docs.map((doc, index) => new Context(doc, resolver, dirty?.[index] ?? null, this));
  }

  context(table) {
    const index = this.names.get(String(table).toLowerCase());
    return index == null ? null : this.contexts[index];
  }
}

class Context {
  constructor(doc, resolver, dirty, book = null) {
    this.doc = doc; this.resolver = resolver; this.dirty = dirty; this.book = book;
    this.computed = new Map(); this.visiting = new Set();
  }

  // A hivatkozott táblázat mérete: a saját, a munkafüzet munkalapjáé, vagy a külső táblázaté.
  bounds(table) {
    if (table == null) return this.doc.size;
    const other = this.book?.context(table);
    if (other) return other.doc.size;
    return this.resolver?.bounds(table) ?? null;
  }

  cellValue(name) {
    const cell = this.doc.cells[name];
    if (!cell) return EMPTY;
    if (cell.f == null || (this.dirty && !this.dirty.has(name))) return fromCell(cell.v);
    if (this.computed.has(name)) return this.computed.get(name);
    if (this.visiting.has(name)) return err("#CIRC!");
    this.visiting.add(name);
    const expr = parsed(cell.f);
    let result;
    if (expr) {
      const value = evaluate(expr, this);
      result = value.range ? err("#VALUE!") : value.t === "empty" ? num(0) : value;
    } else result = err("#NAME?");
    this.visiting.delete(name);
    this.computed.set(name, result);
    return result;
  }

  lookup(ref, row) {
    if (ref.table != null) {
      const other = this.book?.context(ref.table);
      if (other) return other.cellValue(cellName(row, ref.col));
      const value = this.resolver?.value(ref.table, {row, col: ref.col});
      return value === undefined ? err("#REF!") : fromCell(value);
    }
    return this.cellValue(cellName(row, ref.col));
  }

  rangeValues(a, b) {
    const size = this.bounds(a.table);
    if (!size) return null;
    const c0 = Math.min(a.col, b.col), c1 = Math.min(Math.max(a.col, b.col), size.cols - 1);
    const r0 = Math.min(a.row ?? 0, b.row ?? 0);
    const r1 = a.row == null ? size.rows - 1 : Math.min(Math.max(a.row, b.row), size.rows - 1);
    const values = [];
    if (c0 > c1 || r0 > r1) return values;
    for (let r = r0; r <= r1; r++) for (let c = c0; c <= c1; c++) values.push(this.lookup({table: a.table, col: c}, r));
    return values;
  }
}

// Minden képletes cella újraszámolása (changed == null), vagy csak a megváltozottak és a tőlük függők.
// A dokumentumot helyben módosítja; a visszatérési érték a megváltozott értékű cellák neve. Munkafüzet munkalapjánál
// (`doc.book`) a munkafüzet egésze számol: a más munkalapon lévő függők is frissülnek.
export function recalculate(doc, changed = null, resolver = null) {
  if (doc.book) {
    const sheet = doc.book.sheets.indexOf(doc);
    return recalculateWorkbook(doc.book, changed && changed.map(name => ({sheet, name})), resolver)
      .filter(item => item.sheet === sheet).map(item => item.name);
  }
  const dirty = changed ? dependents(changed, doc) : null;
  const context = new Context(doc, resolver, dirty);
  const targets = (dirty ? [...dirty] : Object.keys(doc.cells).filter(name => doc.cells[name].f != null))
    .sort(compareNames);
  const updated = [];
  for (const name of targets) {
    const cell = doc.cells[name];
    if (cell?.f == null) continue;
    const value = toCell(context.cellValue(name));
    if (JSON.stringify(cell.v) !== JSON.stringify(value)) updated.push(name);
    cell.v = value;
  }
  return updated;
}

// A Swift String-rendezés párja (a sorrend csak a determinizmushoz kell; az eredmény nem függ tőle).
const compareNames = (a, b) => a < b ? -1 : a > b ? 1 : 0;

// Munkafüzet újraszámolása: minden képletes cella (changed == null), vagy a megváltozott cellák ({sheet, name}) és a tőlük
// (más munkalapon is) függők. A visszatérési érték a megváltozott értékű cellák ({sheet, name}).
export function recalculateWorkbook(book, changed = null, resolver = null) {
  const names = book.sheets.map(sheet => sheet.name);
  const dirty = changed ? workbookDependents(changed, book.sheets, names) : null;
  const evaluator = new Book(book.sheets, names, resolver, dirty);
  const updated = [];
  evaluator.contexts.forEach((context, sheet) => {
    const cells = book.sheets[sheet].cells;
    const targets = (dirty ? [...dirty[sheet]] : Object.keys(cells).filter(name => cells[name].f != null)).sort(compareNames);
    for (const name of targets) {
      const cell = cells[name];
      if (cell?.f == null) continue;
      const value = toCell(context.cellValue(name));
      if (JSON.stringify(cell.v) !== JSON.stringify(value)) updated.push({sheet, name});
      cell.v = value;
    }
  });
  return updated;
}

// A megváltozott cellák és a tőlük (munkalapokon át, közvetve is) függő képletes cellák, munkalaponként (Set-ek tömbje).
export function workbookDependents(changed, docs, names) {
  const lookup = new Map();
  names.forEach((name, index) => { if (!lookup.has(name.toLowerCase())) lookup.set(name.toLowerCase(), index); });
  const target = (table, own) => table == null ? own : lookup.get(String(table).toLowerCase());
  const single = new Map(), ranges = [];
  docs.forEach((doc, sheet) => {
    for (const [name, cell] of Object.entries(doc.cells)) {
      if (cell.f == null) continue;
      const expr = parsed(cell.f);
      if (!expr) continue;
      const refs = references(expr), user = sheet + "\u0000" + name;
      for (const ref of refs.cells) {
        const to = target(ref.table, sheet);
        if (to == null) continue;
        const key = to + "\u0000" + cellName(ref.row ?? 0, ref.col);
        if (!single.has(key)) single.set(key, []);
        single.get(key).push(user);
      }
      for (const [a, b] of refs.ranges) { const to = target(a.table, sheet); if (to != null) ranges.push([to, a, b, user]); }
    }
  });
  const result = docs.map(() => new Set());
  for (const {sheet, name} of changed) if (docs[sheet]?.cells[name]?.f != null) result[sheet].add(name);
  const keys = changed.map(({sheet, name}) => sheet + "\u0000" + name);
  const queue = [...keys], seen = new Set(keys);
  while (queue.length) {
    const key = queue.pop(), split = key.indexOf("\u0000");
    const sheet = Number(key.slice(0, split)), address = parseAddress(key.slice(split + 1));
    if (!address) continue;
    const users = [...(single.get(key) ?? [])];
    for (const [to, a, b, user] of ranges) {
      if (to !== sheet) continue;
      const inRows = a.row == null || (address.row >= Math.min(a.row, b.row) && address.row <= Math.max(a.row, b.row));
      if (inRows && address.col >= Math.min(a.col, b.col) && address.col <= Math.max(a.col, b.col)) users.push(user);
    }
    for (const user of users) if (!seen.has(user)) {
      seen.add(user); queue.push(user);
      const at = user.indexOf("\u0000");
      result[Number(user.slice(0, at))].add(user.slice(at + 1));
    }
  }
  return result;
}

export function dependents(changed, doc) {
  const single = new Map(), ranges = [];
  for (const [name, cell] of Object.entries(doc.cells)) {
    if (cell.f == null) continue;
    const expr = parsed(cell.f);
    if (!expr) continue;
    const refs = references(expr);
    for (const ref of refs.cells) if (ref.table == null) {
      const key = cellName(ref.row ?? 0, ref.col);
      if (!single.has(key)) single.set(key, []);
      single.get(key).push(name);
    }
    for (const [a, b] of refs.ranges) if (a.table == null) ranges.push([a, b, name]);
  }
  const result = new Set(changed.filter(name => doc.cells[name]?.f != null));
  const queue = [...changed], seen = new Set(changed);
  while (queue.length) {
    const name = queue.pop(), address = parseAddress(name);
    if (!address) continue;
    const users = [...(single.get(name) ?? [])];
    for (const [a, b, user] of ranges) {
      const inRows = a.row == null || (address.row >= Math.min(a.row, b.row) && address.row <= Math.max(a.row, b.row));
      if (inRows && address.col >= Math.min(a.col, b.col) && address.col <= Math.max(a.col, b.col)) users.push(user);
    }
    for (const user of users) if (!seen.has(user)) { seen.add(user); result.add(user); queue.push(user); }
  }
  return result;
}

// Kiértékelés: skalár belső érték, vagy {range: [értékek]}.
function evaluate(expr, context) {
  switch (expr.type) {
    case "number": return num(expr.value);
    case "text": return {t: "text", v: expr.value};
    case "bool": return {t: "bool", v: expr.value};
    case "error": return err(expr.value);
    case "name": return err("#NAME?");
    case "ref": return context.lookup(expr.ref, expr.ref.row ?? 0);
    case "range": {
      const values = context.rangeValues(expr.a, expr.b);
      return values ? {range: values} : err("#REF!");
    }
    case "unary": {
      const value = number(scalar(expr.x, context));
      if (value.t !== "number") return value;
      return num(expr.op === "-" ? -value.v : value.v);
    }
    case "percent": {
      const value = number(scalar(expr.x, context));
      return value.t === "number" ? num(value.v / 100) : value;
    }
    case "binary": return binary(expr.op, scalar(expr.a, context), scalar(expr.b, context));
    case "call": return call(expr.name, expr.args, context);
  }
  return err("#VALUE!");
}

function scalar(expr, context) {
  const value = evaluate(expr, context);
  return value.range ? err("#VALUE!") : value;
}

function number(value) {
  switch (value.t) {
    case "empty": return num(0);
    case "number": case "error": return value;
    case "bool": return num(value.v ? 1 : 0);
    case "text": {
      const trimmed = value.v.replace(/^[ \t ]+|[ \t ]+$/g, "");
      if (!trimmed) return num(0);
      const input = parseInput(trimmed);
      if (input.kind === "value" && typeof input.value === "number" && !trimmed.startsWith("=")) return num(input.value);
      return err("#VALUE!");
    }
  }
  return err("#VALUE!");
}

function text(value) {
  switch (value.t) {
    case "empty": return {t: "text", v: ""};
    case "number": return {t: "text", v: general(value.v)};
    case "bool": return {t: "text", v: value.v ? "IGAZ" : "HAMIS"};
    default: return value;
  }
}

function binary(op, left, right) {
  if (left.t === "error") return left;
  if (right.t === "error") return right;
  switch (op) {
    case "&": return {t: "text", v: text(left).v + text(right).v};
    case "=": case "<>": case "<": case ">": case "<=": case ">=": {
      const order = compare(left, right);
      return {t: "bool", v: {"=": order === 0, "<>": order !== 0, "<": order < 0, ">": order > 0, "<=": order <= 0, ">=": order >= 0}[op]};
    }
  }
  const a = number(left), b = number(right);
  if (a.t !== "number") return a;
  if (b.t !== "number") return b;
  switch (op) {
    case "+": return checked(a.v + b.v);
    case "-": return checked(a.v - b.v);
    case "*": return checked(a.v * b.v);
    case "/": return b.v === 0 ? err("#DIV/0!") : checked(a.v / b.v);
    case "^": return a.v === 0 && b.v === 0 ? err("#NUM!") : checked(Math.pow(a.v, b.v));
  }
  return err("#VALUE!");
}

// Az Excel 15 értékes jegyig hasonlít: a csak a 15. jegy után eltérő számok egyenlők (0,1+0,2 = 0,3 IGAZ).
const approximatelyEqual = (x, y) => x === y || Math.abs(x - y) <= Math.max(Math.abs(x), Math.abs(y)) * 1e-15;

// Excel-sorrend: szám < szöveg < logikai; a szöveg kis- és nagybetűtől függetlenül (Swift lowercased + <).
function compare(left, right) {
  const rank = v => ({number: 0, empty: 0, text: 1, bool: 2, error: 3})[v.t];
  let a = left, b = right;
  if (a.t === "empty") a = b.t === "text" ? {t: "text", v: ""} : b.t === "bool" ? {t: "bool", v: false} : num(0);
  if (b.t === "empty") b = a.t === "text" ? {t: "text", v: ""} : a.t === "bool" ? {t: "bool", v: false} : num(0);
  if (rank(a) !== rank(b)) return rank(a) < rank(b) ? -1 : 1;
  if (a.t === "number") return approximatelyEqual(a.v, b.v) ? 0 : a.v < b.v ? -1 : 1;
  if (a.t === "text") {
    const p = a.v.toLowerCase(), q = b.v.toLowerCase();
    return p < q ? -1 : p > q ? 1 : 0;
  }
  if (a.t === "bool") return a.v === b.v ? 0 : !a.v ? -1 : 1;
  return 0;
}

// Cellahivatkozás argumentumként úgy viselkedik, mint egy egycellás tartomány (Excel).
function asRange(arg, context) {
  const value = evaluate(arg, context);
  return arg.type === "ref" && !value.range ? {range: [value]} : value;
}

// Függvényargumentumok számai; hiba esetén {error}.
function numbers(args, context) {
  const result = [];
  for (const arg of args) {
    const value = asRange(arg, context);
    if (value.range) {
      for (const item of value.range) {
        if (item.t === "error") return {error: item.v};
        if (item.t === "number") result.push(item.v);
      }
    } else {
      if (value.t === "empty") continue;
      const n = number(value);
      if (n.t === "number") result.push(n.v);
      else if (n.t === "error") return {error: n.v};
    }
  }
  return {values: result};
}

function call(name, args, context) {
  switch (name) {
    case "SUM": case "AVERAGE": case "MIN": case "MAX": {
      if (!args.length) return err("#VALUE!");
      const {values, error} = numbers(args, context);
      if (error) return err(error);
      const sum = () => values.reduce((total, n) => total + n, 0);
      if (name === "SUM") return checked(sum());
      if (name === "AVERAGE") return values.length ? checked(sum() / values.length) : err("#DIV/0!");
      if (!values.length) return num(0);
      return num(name === "MIN" ? values.reduce((m, n) => n < m ? n : m) : values.reduce((m, n) => n > m ? n : m));
    }
    case "COUNT": {
      let count = 0;
      for (const arg of args) {
        const value = asRange(arg, context);
        if (value.range) count += value.range.filter(item => item.t === "number").length;
        else if (value.t !== "empty" && number(value).t === "number") count++;
      }
      return num(count);
    }
    case "ROUND": {
      if (args.length < 1 || args.length > 2) return err("#VALUE!");
      const value = number(scalar(args[0], context));
      if (value.t !== "number") return value;
      let digits = 0;
      if (args.length === 2) {
        const d = number(scalar(args[1], context));
        if (d.t !== "number") return d;
        if (!Number.isFinite(d.v)) return err("#NUM!");
        // ±308 fölött a 10-hatvány már nem ábrázolható (a szerver motorja is így korlátoz).
        digits = Math.max(-308, Math.min(308, Math.trunc(d.v)));
      }
      return checked(roundHalfAway(value.v, digits));
    }
    case "IF": {
      if (args.length < 2 || args.length > 3) return err("#VALUE!");
      const condition = scalar(args[0], context);
      let truth;
      switch (condition.t) {
        case "error": return condition;
        case "empty": truth = false; break;
        case "bool": truth = condition.v; break;
        case "number": truth = condition.v !== 0; break;
        case "text": {
          const upper = condition.v.toUpperCase();
          if (upper === "TRUE" || upper === "IGAZ") truth = true;
          else if (upper === "FALSE" || upper === "HAMIS") truth = false;
          else return err("#VALUE!");
        }
      }
      const pick = index => { const v = scalar(args[index], context); return v.t === "empty" ? num(0) : v; };
      if (truth) return pick(1);
      return args.length === 3 ? pick(2) : {t: "bool", v: false};
    }
  }
  return extended(name, args, context);
}

// MARK: A SUM / AVERAGE / MIN / MAX / COUNT / ROUND / IF utáni függvények (Swift: TableFunctions.swift).

const bool = v => ({t: "bool", v});
const txt = v => ({t: "text", v});
const EMPTY_TEXT = txt("");
const orZero = value => value.t === "empty" ? num(0) : value;
const clampIndex = n => Math.max(-1, Math.min(1e9, Math.trunc(n)));
const scalars = text => Array.from(text);

// Logikai érték: szám ≠ 0, „TRUE” / „FALSE” (és a kiírt IGAZ / HAMIS), üres → hamis; más szöveg #VALUE!.
function truthValue(value) {
  switch (value.t) {
    case "error": case "bool": return value;
    case "empty": return bool(false);
    case "number": return bool(value.v !== 0);
    case "text": {
      const upper = value.v.toUpperCase();
      if (upper === "TRUE" || upper === "IGAZ") return bool(true);
      if (upper === "FALSE" || upper === "HAMIS") return bool(false);
      return err("#VALUE!");
    }
  }
  return err("#VALUE!");
}

// SUM / AVERAGE / MAX / MIN a tartomány számain (a szöveg és a logikai érték kimarad, a hiba továbbmegy).
function aggregate(kind, values) {
  const numbers = [];
  for (const value of values) {
    if (value.t === "error") return value;
    if (value.t === "number") numbers.push(value.v);
  }
  const sum = () => numbers.reduce((total, n) => total + n, 0);
  switch (kind) {
    case "SUM": return checked(sum());
    case "AVERAGE": return numbers.length ? checked(sum() / numbers.length) : err("#DIV/0!");
    case "MAX": return num(numbers.length ? numbers.reduce((m, n) => n > m ? n : m) : 0);
    default: return num(numbers.length ? numbers.reduce((m, n) => n < m ? n : m) : 0);
  }
}

// Kerekítés felfelé (nullától el) vagy lefelé (nulla felé); 15 értékes jegyen belül az egészhez közeli érték az egész.
function roundToward(value, digits, up) {
  if (!Number.isFinite(value)) return value;
  const factor = Math.pow(10, Math.abs(digits));
  const scaled = digits >= 0 ? Math.abs(value) * factor : Math.abs(value) / factor;
  if (scaled >= 4503599627370496) return value;  // 2^52 fölött már egész
  const nearest = Math.round(scaled);
  const whole = approximatelyEqual(scaled, nearest) ? nearest : up ? Math.ceil(scaled) : Math.floor(scaled);
  const result = digits >= 0 ? whole / factor : whole * factor;
  return value < 0 ? -result : result;
}

// Terület (sor × oszlop). limitRows / limitCols: csak a képletben álló terület cellái olvashatók, a többi üres.
class Area {
  constructor(table, row, col, rows, cols, limitRows = rows, limitCols = cols) {
    Object.assign(this, {table, row, col, rows, cols, limitRows, limitCols});
  }
  value(r, c, context) {
    if (r >= this.limitRows || c >= this.limitCols) return EMPTY;
    return context.lookup({table: this.table, col: this.col + c}, this.row + r);
  }
  linear(context) {
    const out = [];
    if (this.rows === 1) for (let c = 0; c < this.cols; c++) out.push(this.value(0, c, context));
    else for (let r = 0; r < this.rows; r++) out.push(this.value(r, 0, context));
    return out;
  }
  // Az összegzendő terület a feltétel területének méretére igazítva, a bal felső sarkától (Excel SUMIF).
  resized(rows, cols) {
    return new Area(this.table, this.row, this.col, rows, cols, Math.min(this.rows, rows), Math.min(this.cols, cols));
  }
}

function area(expr, context) {
  if (expr.type === "ref") return new Area(expr.ref.table, expr.ref.row ?? 0, expr.ref.col, 1, 1);
  if (expr.type !== "range") return null;
  const a = expr.a, b = expr.b;
  const size = context.bounds(a.table);
  if (!size) return null;
  const c0 = Math.min(a.col, b.col), c1 = Math.min(Math.max(a.col, b.col), size.cols - 1);
  const r0 = Math.min(a.row ?? 0, b.row ?? 0);
  const r1 = a.row == null ? size.rows - 1 : Math.min(Math.max(a.row, b.row), size.rows - 1);
  return new Area(a.table, r0, c0, Math.max(0, r1 - r0 + 1), Math.max(0, c1 - c0 + 1));
}

// Feltétel (COUNTIF, SUMIF, …): ">5", "<>alma", "al*", "" (üres), szám, logikai érték. Üres feltételcella: 0 (Excel).
function criterion(expr, context) {
  const value = evaluate(expr, context);
  if (value.range) return null;
  switch (value.t) {
    case "empty": return {kind: "number", op: "=", v: 0};
    case "number": return {kind: "number", op: "=", v: value.v};
    case "bool": return {kind: "bool", op: "=", v: value.v};
    case "error": return {kind: "error", v: value.v};
  }
  let op = "=", rest = value.v;
  for (const candidate of ["<=", ">=", "<>", "<", ">", "="]) {
    if (rest.startsWith(candidate)) { op = candidate; rest = rest.slice(candidate.length); break; }
  }
  if (!rest) {
    if (op === "=") return {kind: "blank", v: true};
    if (op === "<>") return {kind: "blank", v: false};
    return {kind: "text", op, v: ""};
  }
  const n = number(txt(rest));
  if (n.t === "number") return {kind: "number", op, v: n.v};
  const upper = rest.toUpperCase();
  if (upper === "TRUE" || upper === "IGAZ") return {kind: "bool", op, v: true};
  if (upper === "FALSE" || upper === "HAMIS") return {kind: "bool", op, v: false};
  return {kind: "text", op, v: rest.toLowerCase()};
}

function holds(op, order) {
  switch (op) {
    case "<": return order < 0;
    case ">": return order > 0;
    case "<=": return order <= 0;
    case ">=": return order >= 0;
  }
  return order === 0;
}

function matches(crit, value) {
  switch (crit.kind) {
    case "blank": return (value.t === "empty" || (value.t === "text" && value.v === "")) === crit.v;
    case "error": return value.t === "error" && value.v === crit.v;
    case "number": {
      if (crit.op === "<>") return !matches({...crit, op: "="}, value);
      if (value.t === "number") return holds(crit.op, approximatelyEqual(value.v, crit.v) ? 0 : value.v < crit.v ? -1 : 1);
      if (value.t === "text" && crit.op === "=") { const n = number(value); return n.t === "number" && approximatelyEqual(n.v, crit.v); }
      return false;
    }
    case "bool": {
      if (crit.op === "<>") return !matches({...crit, op: "="}, value);
      if (value.t !== "bool") return false;
      return holds(crit.op, value.v === crit.v ? 0 : !value.v ? -1 : 1);
    }
    case "text": {
      if (crit.op === "<>") return !matches({...crit, op: "="}, value);
      if (value.t !== "text") return false;
      const s = value.v.toLowerCase();
      if (crit.op === "=") return wildcardMatch(crit.v, s);
      return holds(crit.op, s < crit.v ? -1 : s > crit.v ? 1 : 0);
    }
  }
  return false;
}

// Helyettesítő karakterek: * (bármennyi), ? (egy), ~ (a következő jel betű szerint); Unicode-kódpontokon (Swift: unicodeScalars).
function wildcardMatch(pattern, text) {
  const tokens = [];
  let escaped = false;
  for (const ch of pattern) {
    if (escaped) { tokens.push({c: ch}); escaped = false; continue; }
    if (ch === "~") escaped = true;
    else if (ch === "*") tokens.push({any: true});
    else if (ch === "?") tokens.push({one: true});
    else tokens.push({c: ch});
  }
  if (escaped) tokens.push({c: "~"});
  const chars = scalars(text);
  let t = 0, c = 0, star = -1, mark = 0;
  while (c < chars.length) {
    if (t < tokens.length && (tokens[t].one || tokens[t].c === chars[c])) { t++; c++; }
    else if (t < tokens.length && tokens[t].any) { star = t; mark = c; t++; }
    else if (star >= 0) { t = star + 1; mark++; c = mark; }
    else return false;
  }
  while (t < tokens.length && tokens[t].any) t++;
  return t === tokens.length;
}

// Pontos egyezés: szám a számmal, szöveg a szöveggel (kis- és nagybetű nem számít), logikai a logikaival.
function equalsKey(key, value, wildcards) {
  if ((key.t === "number" || key.t === "empty") && value.t === "number") return key.t === "empty" ? value.v === 0 : approximatelyEqual(key.v, value.v);
  if (key.t === "text" && value.t === "text") return wildcards ? wildcardMatch(key.v.toLowerCase(), value.v.toLowerCase()) : key.v.toLowerCase() === value.v.toLowerCase();
  if (key.t === "bool" && value.t === "bool") return key.v === value.v;
  return false;
}

const exactPosition = (key, values, wildcards) => { const i = values.findIndex(v => equalsKey(key, v, wildcards)); return i < 0 ? null : i; };
const sameKind = (a, b) => b.t === "number" ? a.t === "number" || a.t === "empty" : a.t === b.t && (a.t === "text" || a.t === "bool");

// Rendezett lista közelítő keresése (VLOOKUP / MATCH 1: a legnagyobb, ami ≤; MATCH -1: a legkisebb, ami ≥).
function sortedPosition(key, values, descending) {
  let found = null;
  for (let i = 0; i < values.length; i++) {
    if (!sameKind(key, values[i])) continue;
    const order = compare(values[i], key);
    if (descending ? order >= 0 : order <= 0) found = i; else break;
  }
  return found;
}

// XLOOKUP: 0 pontos, 2 helyettesítő karakteres, -1 pontos vagy a következő kisebb, 1 pontos vagy a következő nagyobb.
function nearestPosition(key, values, order, mode) {
  const exact = order.find(i => equalsKey(key, values[i], mode === 2));
  if (exact !== undefined) return exact;
  if (mode !== -1 && mode !== 1) return null;
  let best = null;
  for (const i of order) {
    if (!sameKind(key, values[i])) continue;
    const side = compare(values[i], key);
    if (mode === -1 ? !(side < 0) : !(side > 0)) continue;
    if (best === null) best = i;
    else { const better = compare(values[i], values[best]); if (mode === -1 ? better > 0 : better < 0) best = i; }
  }
  return best;
}

// Szám argumentum: {n} vagy {error: érték}.
function numberArg(expr, context) {
  const value = number(scalar(expr, context));
  return value.t === "number" ? {n: value.v} : {error: value};
}

function extended(name, args, context) {
  switch (name) {
    case "AND": case "OR": {
      if (!args.length) return err("#VALUE!");
      let seen = false, result = name === "AND";
      for (const arg of args) {
        const flags = [];
        const value = asRange(arg, context);
        if (value.range) {
          for (const item of value.range) {
            if (item.t === "error") return item;
            if (item.t === "bool") flags.push(item.v);
            else if (item.t === "number") flags.push(item.v !== 0);
          }
        } else {
          if (value.t === "empty") continue;
          const truth = truthValue(value);
          if (truth.t !== "bool") return truth;
          flags.push(truth.v);
        }
        for (const flag of flags) { seen = true; result = name === "AND" ? result && flag : result || flag; }
      }
      return seen ? bool(result) : err("#VALUE!");
    }
    case "NOT": {
      if (args.length !== 1) return err("#VALUE!");
      const truth = truthValue(scalar(args[0], context));
      return truth.t === "bool" ? bool(!truth.v) : truth;
    }
    case "IFERROR": {
      if (args.length !== 2) return err("#VALUE!");
      const value = scalar(args[0], context);
      return orZero(value.t === "error" ? scalar(args[1], context) : value);
    }
    case "ISBLANK": case "ISNUMBER": case "ISTEXT": case "ISERROR": {
      if (args.length !== 1) return err("#VALUE!");
      const t = scalar(args[0], context).t;
      return bool(t === {ISBLANK: "empty", ISNUMBER: "number", ISTEXT: "text", ISERROR: "error"}[name]);
    }

    case "ROUNDUP": case "ROUNDDOWN": {
      if (args.length < 1 || args.length > 2) return err("#VALUE!");
      const x = numberArg(args[0], context);
      if (x.error) return x.error;
      let digits = 0;
      if (args.length === 2) {
        const d = numberArg(args[1], context);
        if (d.error) return d.error;
        if (!Number.isFinite(d.n)) return err("#NUM!");
        digits = Math.max(-308, Math.min(308, Math.trunc(d.n)));
      }
      return checked(roundToward(x.n, digits, name === "ROUNDUP"));
    }
    case "ABS": case "INT": {
      if (args.length !== 1) return err("#VALUE!");
      const x = numberArg(args[0], context);
      if (x.error) return x.error;
      return checked(name === "ABS" ? Math.abs(x.n) : Math.floor(x.n));
    }
    case "MOD": {
      if (args.length !== 2) return err("#VALUE!");
      const a = numberArg(args[0], context), b = numberArg(args[1], context);
      if (a.error) return a.error;
      if (b.error) return b.error;
      if (b.n === 0) return err("#DIV/0!");
      return checked(a.n - b.n * Math.floor(a.n / b.n));
    }

    case "COUNTA": {
      if (!args.length) return err("#VALUE!");
      let count = 0;
      for (const arg of args) {
        const value = asRange(arg, context);
        count += value.range ? value.range.filter(item => item.t !== "empty").length : 1;
      }
      return num(count);
    }
    case "CONCATENATE": case "CONCAT": {
      if (!args.length) return err("#VALUE!");
      let result = "";
      for (const arg of args) {
        const value = evaluate(arg, context);
        if (value.range && name !== "CONCAT") return err("#VALUE!");
        for (const item of value.range ?? [value]) {
          const piece = text(item);
          if (piece.t !== "text") return item;
          result += piece.v;
        }
      }
      return txt(result);
    }

    case "COUNTIF": case "SUMIF": case "AVERAGEIF": {
      const count = name === "COUNTIF";
      if (count ? args.length !== 2 : args.length < 2 || args.length > 3) return err("#VALUE!");
      const range = area(args[0], context);
      if (!range) return err("#VALUE!");
      const crit = criterion(args[1], context);
      if (!crit) return err("#VALUE!");
      let target = range;
      if (args.length === 3) {
        const given = area(args[2], context);
        if (!given) return err("#VALUE!");
        target = given.resized(range.rows, range.cols);
      }
      const cells = [];
      for (let r = 0; r < range.rows; r++) for (let c = 0; c < range.cols; c++) if (matches(crit, range.value(r, c, context))) cells.push([r, c]);
      if (count) return num(cells.length);
      return aggregate(name === "SUMIF" ? "SUM" : "AVERAGE", cells.map(([r, c]) => target.value(r, c, context)));
    }
    case "COUNTIFS": case "SUMIFS": case "AVERAGEIFS": case "MAXIFS": case "MINIFS": {
      const count = name === "COUNTIFS", offset = count ? 0 : 1;
      if (args.length < 2 + offset || (args.length - offset) % 2 !== 0) return err("#VALUE!");
      let target = null;
      if (!count) { target = area(args[0], context); if (!target) return err("#VALUE!"); }
      const pairs = [];
      for (let i = offset; i < args.length; i += 2) {
        const range = area(args[i], context), crit = range && criterion(args[i + 1], context);
        if (!range || !crit) return err("#VALUE!");
        pairs.push([range, crit]);
      }
      const rows = pairs[0][0].rows, cols = pairs[0][0].cols;
      if (!pairs.every(([range]) => range.rows === rows && range.cols === cols)) return err("#VALUE!");
      if (target && (target.rows !== rows || target.cols !== cols)) return err("#VALUE!");
      const values = [];
      let matched = 0;
      for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
        if (!pairs.every(([range, crit]) => matches(crit, range.value(r, c, context)))) continue;
        matched++;
        if (target) values.push(target.value(r, c, context));
      }
      if (count) return num(matched);
      return aggregate({SUMIFS: "SUM", AVERAGEIFS: "AVERAGE", MAXIFS: "MAX", MINIFS: "MIN"}[name], values);
    }

    case "VLOOKUP": case "HLOOKUP": {
      if (args.length < 3 || args.length > 4) return err("#VALUE!");
      const key = scalar(args[0], context);
      if (key.t === "error") return key;
      const table = area(args[1], context);
      if (!table) return err("#VALUE!");
      const indexArg = numberArg(args[2], context);
      if (indexArg.error) return indexArg.error;
      const index = clampIndex(indexArg.n), vertical = name === "VLOOKUP";
      if (index < 1) return err("#VALUE!");
      if (index > (vertical ? table.cols : table.rows)) return err("#REF!");
      let approximate = true;
      if (args.length === 4) {
        const flag = truthValue(scalar(args[3], context));
        if (flag.t !== "bool") return flag;
        approximate = flag.v;
      }
      const keys = [];
      for (let i = 0; i < (vertical ? table.rows : table.cols); i++) keys.push(vertical ? table.value(i, 0, context) : table.value(0, i, context));
      const found = approximate ? sortedPosition(key, keys, false) : exactPosition(key, keys, true);
      if (found === null) return err("#N/A");
      return orZero(vertical ? table.value(found, index - 1, context) : table.value(index - 1, found, context));
    }
    case "INDEX": {
      if (args.length < 2 || args.length > 3) return err("#VALUE!");
      const table = area(args[0], context);
      if (!table) return err("#VALUE!");
      const indices = [];
      for (const arg of args.slice(1)) {
        const value = numberArg(arg, context);
        if (value.error) return value.error;
        indices.push(clampIndex(value.n));
      }
      let row = indices[0], col = indices.length > 1 ? indices[1] : 0;
      if (indices.length === 1 && table.rows === 1) [row, col] = [1, indices[0]];
      if (row < 0 || col < 0) return err("#VALUE!");
      if (row === 0) { if (table.rows !== 1) return err("#VALUE!"); row = 1; }
      if (col === 0) { if (table.cols !== 1) return err("#VALUE!"); col = 1; }
      if (row > table.rows || col > table.cols) return err("#REF!");
      return orZero(table.value(row - 1, col - 1, context));
    }
    case "MATCH": {
      if (args.length < 2 || args.length > 3) return err("#VALUE!");
      const key = scalar(args[0], context);
      if (key.t === "error") return key;
      const list = area(args[1], context);
      if (!list) return err("#VALUE!");
      if (list.rows !== 1 && list.cols !== 1) return err("#N/A");
      let mode = 1;
      if (args.length === 3) {
        const value = numberArg(args[2], context);
        if (value.error) return value.error;
        mode = value.n;
      }
      const values = list.linear(context);
      const found = mode === 0 ? exactPosition(key, values, true) : sortedPosition(key, values, mode < 0);
      return found === null ? err("#N/A") : num(found + 1);
    }
    case "XLOOKUP": {
      if (args.length < 3 || args.length > 6) return err("#VALUE!");
      const key = scalar(args[0], context);
      if (key.t === "error") return key;
      const list = area(args[1], context), results = area(args[2], context);
      if (!list || !results) return err("#VALUE!");
      if (list.rows !== 1 && list.cols !== 1) return err("#VALUE!");
      const vertical = list.cols === 1;
      if (vertical ? results.rows !== list.rows || results.cols !== 1 : results.cols !== list.cols || results.rows !== 1) return err("#VALUE!");
      const modes = [0, 1];
      for (let i = 4; i < args.length; i++) {
        const value = numberArg(args[i], context);
        if (value.error) return value.error;
        modes[i - 4] = Math.max(-9, Math.min(9, Math.trunc(value.n)));
      }
      if (![-1, 0, 1, 2].includes(modes[0]) || ![-2, -1, 1, 2].includes(modes[1])) return err("#VALUE!");
      const values = list.linear(context);
      const order = values.map((_, i) => i);
      if (modes[1] < 0) order.reverse();
      const found = nearestPosition(key, values, order, modes[0]);
      if (found !== null) return orZero(vertical ? results.value(found, 0, context) : results.value(0, found, context));
      return args.length >= 4 ? orZero(scalar(args[3], context)) : err("#N/A");
    }

    case "LEFT": case "RIGHT": {
      if (args.length < 1 || args.length > 2) return err("#VALUE!");
      const source = text(scalar(args[0], context));
      if (source.t !== "text") return source;
      let count = 1;
      if (args.length === 2) {
        const value = numberArg(args[1], context);
        if (value.error) return value.error;
        if (!(value.n >= 0)) return err("#VALUE!");
        count = Math.min(1e9, Math.trunc(value.n));
      }
      const chars = scalars(source.v);
      return txt((name === "LEFT" ? chars.slice(0, count) : chars.slice(Math.max(0, chars.length - count))).join(""));
    }
    case "MID": {
      if (args.length !== 3) return err("#VALUE!");
      const source = text(scalar(args[0], context));
      if (source.t !== "text") return source;
      const start = numberArg(args[1], context), length = numberArg(args[2], context);
      if (start.error) return start.error;
      if (length.error) return length.error;
      if (!(start.n >= 1) || !(length.n >= 0)) return err("#VALUE!");
      const chars = scalars(source.v);
      const from = Math.min(1e9, Math.trunc(start.n)) - 1;
      if (from >= chars.length) return EMPTY_TEXT;
      return txt(chars.slice(from, Math.min(chars.length, from + Math.min(1e9, Math.trunc(length.n)))).join(""));
    }
    case "LEN": case "TRIM": case "UPPER": case "LOWER": {
      if (args.length !== 1) return err("#VALUE!");
      const source = text(scalar(args[0], context));
      if (source.t !== "text") return source;
      switch (name) {
        case "LEN": return num(scalars(source.v).length);
        case "TRIM": return txt(source.v.split(" ").filter(Boolean).join(" "));
        case "UPPER": return txt(source.v.toUpperCase());
        default: return txt(source.v.toLowerCase());
      }
    }

    case "YEAR": case "MONTH": case "DAY": {
      if (args.length !== 1) return err("#VALUE!");
      const value = numberArg(args[0], context);
      if (value.error) return value.error;
      const days = Math.floor(value.n);
      if (!Number.isFinite(value.n) || days < dateRange[0] || days > dateRange[1]) return err("#NUM!");
      const [y, m, d] = civilFromDays(days - epochOffset);
      return num(name === "YEAR" ? y : name === "MONTH" ? m : d);
    }
  }
  return err("#NAME?");
}

export {same as sameValue};
