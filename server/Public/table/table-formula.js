// Képletek: lexer, parser (AST), hivatkozás-átírás (docs/EXCEL.md 4. fejezet).
// Swift párja: Sources/ThinkTable/TableFormula.swift – a kettő viselkedése egyezzen (Tests/TableFixtures).

import {columnIndex, columnName} from "./table-document.js";

// A motor által ismert függvények (Swift: TableEngine.functionNames).
export const functions = new Set([
  "SUM", "AVERAGE", "MIN", "MAX", "COUNT", "ROUND", "IF",
  "AND", "OR", "NOT", "IFERROR", "ISBLANK", "ISNUMBER", "ISTEXT", "ISERROR",
  "ROUNDUP", "ROUNDDOWN", "ABS", "INT", "MOD",
  "COUNTA", "CONCATENATE", "CONCAT",
  "SUMIF", "COUNTIF", "AVERAGEIF", "SUMIFS", "COUNTIFS", "AVERAGEIFS", "MAXIFS", "MINIFS",
  "VLOOKUP", "HLOOKUP", "INDEX", "MATCH", "XLOOKUP",
  "LEFT", "RIGHT", "MID", "LEN", "TRIM", "UPPER", "LOWER",
  "YEAR", "MONTH", "DAY",
  // 2026-12-19
  "DATE", "TIME", "TODAY", "NOW", "WEEKDAY", "DAYS", "EDATE", "EOMONTH", "HOUR", "MINUTE", "SECOND",
  "TEXTJOIN", "SUBSTITUTE", "FIND", "SEARCH", "VALUE", "REPLACE", "REPT", "EXACT",
  "SUMPRODUCT", "MEDIAN", "STDEV", "PRODUCT", "COUNTBLANK", "SQRT", "POWER", "TRUNC", "CEILING", "FLOOR", "MROUND", "LARGE", "SMALL", "RANK",
  "IFS", "SWITCH",
]);
const errorCodes = ["#DIV/0!", "#REF!", "#VALUE!", "#NAME?", "#N/A", "#NUM!", "#CIRC!", "#NULL!"];

// Beírt képlet kiegészítése elfogadáskor (Enter, Tab, kattintás máshová), ahogy a táblázatkezelők:
// - csak egy tartomány (`=A1:B2`, `=B:B`): összeg lesz belőle, `=SUM(A1:B2)` (Numbers: „=” után kijelölt tartomány);
// - a hiányzó záró zárójelek a végére kerülnek (Excel, LibreOffice: `=SUM(A1:B2` → `=SUM(A1:B2)`, `=ROUND(SUM(A1:A3`
//   → `=ROUND(SUM(A1:A3))`). Az idézőjeles szövegben és a '…' táblanévben lévő zárójel nem számít.
// - függvényen kívül, műveletben álló tartomány is összeg lesz (`=A1:D4-1000` → `=SUM(A1:D4)-1000`): ott a tartomány
//   mindig #VALUE! volna; „=” után kijelölt tartomány, majd művelet – ugyanaz a szándék, mint a magában álló tartománynál.
// A felesleges záró zárójelhez nem nyúl (az hibás képlet marad, mint máshol). 2026-12-18.
const lonelyRange = /^(\$?[A-Z]{1,3}\$?[0-9]+:\$?[A-Z]{1,3}\$?[0-9]+|\$?[A-Z]{1,3}:\$?[A-Z]{1,3}|\$?[0-9]+:\$?[0-9]+)$/i;
export function completeFormula(text) {
  if (typeof text !== "string" || !text.startsWith("=") || text.length < 2) return text;
  const body = text.slice(1).trim();
  if (lonelyRange.test(body)) return "=SUM(" + body.toUpperCase() + ")";
  let depth = 0, quote = null;
  for (const ch of body) {
    if (quote) { if (ch === quote) quote = null; continue; }
    if (ch === '"' || ch === "'") quote = ch;
    else if (ch === "(") depth++;
    else if (ch === ")" && depth > 0) depth--;
  }
  const closed = quote || depth === 0 ? text : text.trimEnd() + ")".repeat(depth);
  return quote ? closed : sumLooseRanges(closed);
}

// Függvényen kívüli (csak csoportosító zárójelben álló) tartományok SUM-ba: `=A1:B2*2`, `=(A1:A3)-1`. Idézőjelben, más
// táblára mutató hivatkozásban ('T'!A1:B2, T!A1:B2) és függvény argumentumában (`=SUM(A1:B2)`, `=MAX(A1:A3-1)`) nem.
const rangeAt = /\$?[A-Z]{1,3}\$?[0-9]+:\$?[A-Z]{1,3}\$?[0-9]+|\$?[A-Z]{1,3}:\$?[A-Z]{1,3}|\$?[0-9]+:\$?[0-9]+/iy;
function sumLooseRanges(text) {
  let out = "", quote = null;
  const stack = [];
  for (let i = 0; i < text.length;) {
    const ch = text[i];
    if (quote) { out += ch; if (ch === quote) quote = null; i++; continue; }
    if (ch === '"' || ch === "'") { quote = ch; out += ch; i++; continue; }
    // Név utáni zárójel függvényhívás ("f"), a többi csoportosítás ("g").
    if (ch === "(") { stack.push(/[\p{L}][\p{L}\p{N}_.]*$/u.test(out.trimEnd()) ? "f" : "g"); out += ch; i++; continue; }
    if (ch === ")") { stack.pop(); out += ch; i++; continue; }
    rangeAt.lastIndex = i;
    const found = i > 0 && !/[\p{L}\p{N}_.$!:]/u.test(text[i - 1]) ? rangeAt.exec(text) : null;
    const after = found ? text[i + found[0].length] : null;
    if (found && !(after && /[\p{L}\p{N}_.:(!]/u.test(after))) {
      out += stack.includes("f") ? found[0] : "SUM(" + found[0].toUpperCase() + ")";
      i += found[0].length;
      continue;
    }
    out += ch; i++;
  }
  return out;
}

// Képlet végén álló függvénynév (operátor, nyitó zárójel vagy elválasztó után), pl. `=SUM`, `=2*average`: kijelöléskor
// a nyitó zárójel magától kerül mögé (`=SUM(A1:B2`), elfogadáskor a záró is (completeFormula).
export function trailingFunction(text) {
  const found = /(^=|[+\-*/^&(;,<>=])\s*([\p{L}][\p{L}\p{N}_.]*)$/u.exec(text);
  if (!found) return null;
  const name = found[2].toUpperCase();
  return functions.has(name) ? found[2] : null;
}

export class FormulaSyntaxError extends Error {}
const fail = () => { throw new FormulaSyntaxError("Hibás képlet."); };

const isDigit = ch => ch != null && ch >= "0" && ch <= "9";
const isLetter = ch => ch != null && /\p{L}/u.test(ch);
const isIdentifier = ch => ch != null && /[\p{L}\p{N}_.$]/u.test(ch);
const isAsciiLetter = ch => ch != null && /[A-Za-z]/.test(ch);

export const refText = ref =>
  (ref.colAbs ? "$" : "") + columnName(ref.col) + (ref.row == null ? "" : (ref.rowAbs ? "$" : "") + (ref.row + 1));

// "A1", "$A$1", oszlop ("B", ha utána `:` jön).
export function parseRef(identifier, columnOnlyAllowed) {
  const chars = [...identifier];
  const ref = {table: null, row: null, col: 0, rowAbs: false, colAbs: false};
  let index = 0;
  if (chars[index] === "$") { ref.colAbs = true; index++; }
  let letters = "";
  while (index < chars.length && isAsciiLetter(chars[index])) letters += chars[index++];
  const col = letters ? columnIndex(letters) : null;
  if (!letters || letters.length > 3 || col == null) return null;
  ref.col = col;
  if (index === chars.length) return columnOnlyAllowed ? ref : null;
  if (chars[index] === "$") { ref.rowAbs = true; index++; }
  const digits = chars.slice(index).join("");
  if (!/^[1-9][0-9]*$/.test(digits)) return null;
  const row = Number(digits);
  if (row > 1048576) return null;
  ref.row = row - 1;
  return ref;
}

// Tokenek: {type, value?, ref?, prefix?, start, end}.
export function tokenize(source) {
  const decimalComma = source.includes(";");
  const chars = [...source];
  // Karakterindex → UTF-16 index (a Swift String.Index párja), hogy az átírás a forrásszöveget szeletelhesse.
  const offsets = [0];
  for (const ch of chars) offsets.push(offsets[offsets.length - 1] + ch.length);
  const tokens = [];
  let i = 0;
  const peek = (offset = 0) => chars[i + offset];
  const add = (token, start) => tokens.push({...token, start: offsets[start], end: offsets[i]});
  // Zárójelek: függvényhívásé-e. Függvényhíváson kívül a számjegyek közötti vessző tizedesvessző (=1,5*2),
  // belül elválasztó (SUM(1,5) = 6); pontosvesszős képletben mindig tizedesvessző (Swift: calls).
  const calls = [];

  // Egész oszlop (`B:B`): az első tag után `:` jön, a második előtt `:` és egy oszlophivatkozás áll.
  const afterColumnColon = () => {
    const last = tokens[tokens.length - 1], before = tokens[tokens.length - 2];
    return last?.type === "op" && last.value === ":" && before?.type === "ref" && before.ref.row == null;
  };
  const readRef = () => {
    let j = i, identifier = "";
    while (j < chars.length && isIdentifier(chars[j])) identifier += chars[j++];
    const ref = parseRef(identifier, chars[j] === ":" || afterColumnColon());
    if (ref) { i = j; return ref; }
    return null;
  };

  while (i < chars.length) {
    const c = chars[i], start = i;
    if (/\s/.test(c)) { i++; continue; }
    if (isDigit(c) || (c === "." && isDigit(peek(1)))) {
      let text = "";
      while (isDigit(peek())) text += chars[i++];
      if ((peek() === "." || (peek() === "," && (decimalComma || !calls.includes(true)))) && isDigit(peek(1))) {
        text += "."; i++;
        while (isDigit(peek())) text += chars[i++];
      } else if (peek() === ".") i++;
      if (peek() === "e" || peek() === "E") {
        const sign = peek(1), digitAt = sign === "+" || sign === "-" ? 2 : 1;
        if (isDigit(peek(digitAt))) {
          text += "e"; i++;
          if (digitAt === 2) { text += sign; i++; }
          while (isDigit(peek())) text += chars[i++];
        }
      }
      const value = Number(text.startsWith(".") ? "0" + text : text);
      if (Number.isNaN(value)) fail();
      add({type: "number", value}, start);
      continue;
    }
    if (c === "\"") {
      i++;
      let text = "", closed = false;
      while (i < chars.length) {
        const d = chars[i++];
        if (d === "\"") {
          if (peek() === "\"") { text += "\""; i++; } else { closed = true; break; }
        } else text += d;
      }
      if (!closed) fail();
      add({type: "text", value: text}, start);
      continue;
    }
    if (c === "#") {
      const rest = chars.slice(i).join("").toUpperCase();
      const code = errorCodes.find(code => rest.startsWith(code));
      if (!code) fail();
      i += [...code].length;
      add({type: "error", value: code}, start);
      continue;
    }
    if (c === "'" || c === "{") {
      const close = c === "'" ? "'" : "}";
      i++;
      let name = "", closed = false;
      while (i < chars.length) {
        const d = chars[i++];
        if (d === close) {
          if (close === "'" && peek() === "'") { name += "'"; i++; } else { closed = true; break; }
        } else name += d;
      }
      if (!closed || peek() !== "!") fail();
      i++;
      const prefix = chars.slice(start, i).join("");
      const ref = readRef();
      if (!ref) fail();
      ref.table = c === "{" ? "{" + name + "}" : name;
      add({type: "ref", ref, prefix}, start);
      continue;
    }
    if (isLetter(c) || c === "_" || c === "$") {
      let identifier = "";
      while (isIdentifier(peek())) identifier += chars[i++];
      if (peek() === "!") {
        i++;
        const prefix = chars.slice(start, i).join("");
        const ref = readRef();
        if (!ref) fail();
        ref.table = identifier;
        add({type: "ref", ref, prefix}, start);
        continue;
      }
      if (peek() === "(") {
        add({type: "function", value: identifier.toUpperCase()}, start);
        continue;
      }
      const ref = parseRef(identifier, peek() === ":" || afterColumnColon());
      if (ref) { add({type: "ref", ref, prefix: ""}, start); continue; }
      const upper = identifier.toUpperCase();
      if (upper === "TRUE" || upper === "IGAZ") add({type: "bool", value: true}, start);
      else if (upper === "FALSE" || upper === "HAMIS") add({type: "bool", value: false}, start);
      else add({type: "name", value: identifier}, start);
      continue;
    }
    const two = c + (peek(1) ?? "");
    if (["<=", ">=", "<>"].includes(two)) { i += 2; add({type: "op", value: two}, start); continue; }
    if ("+-*/^&=<>%:".includes(c)) { i++; add({type: "op", value: c}, start); continue; }
    if (c === "(") { calls.push(tokens[tokens.length - 1]?.type === "function"); i++; add({type: "open"}, start); continue; }
    if (c === ")") { calls.pop(); i++; add({type: "close"}, start); continue; }
    if (c === "," || c === ";") { i++; add({type: "separator"}, start); continue; }
    fail();
  }
  return tokens;
}

// AST: {type: "number"|"text"|"bool"|"error"|"name", value} | {type: "ref", ref} | {type: "range", a, b}
//      | {type: "unary", op, x} | {type: "percent", x} | {type: "binary", op, a, b} | {type: "call", name, args}
export function parse(source) {
  const tokens = tokenize(source);
  let position = 0;
  const peek = () => tokens[position];
  const next = () => tokens[position++];
  const isOp = op => peek()?.type === "op" && peek().value === op;
  const isOpIn = ops => peek()?.type === "op" && ops.includes(peek().value);

  const comparison = () => {
    let left = concat();
    while (isOpIn(["=", "<>", "<", ">", "<=", ">="])) { const op = next().value; left = {type: "binary", op, a: left, b: concat()}; }
    return left;
  };
  const concat = () => {
    let left = additive();
    while (isOp("&")) { next(); left = {type: "binary", op: "&", a: left, b: additive()}; }
    return left;
  };
  const additive = () => {
    let left = multiplicative();
    while (isOpIn(["+", "-"])) { const op = next().value; left = {type: "binary", op, a: left, b: multiplicative()}; }
    return left;
  };
  const multiplicative = () => {
    let left = power();
    while (isOpIn(["*", "/"])) { const op = next().value; left = {type: "binary", op, a: left, b: power()}; }
    return left;
  };
  const power = () => {
    let left = unary();
    while (isOp("^")) { next(); left = {type: "binary", op: "^", a: left, b: unary()}; }
    return left;
  };
  const unary = () => {
    if (isOpIn(["-", "+"])) { const op = next().value; return {type: "unary", op, x: unary()}; }
    return postfix();
  };
  const postfix = () => {
    let value = primary();
    while (isOp("%")) { next(); value = {type: "percent", x: value}; }
    return value;
  };
  const primary = () => {
    const token = next();
    if (!token) fail();
    switch (token.type) {
      case "number": case "text": case "bool": case "error": case "name": return {type: token.type, value: token.value};
      case "ref": {
        const first = token.ref;
        if (isOp(":") && tokens[position + 1]?.type === "ref") {
          const second = {...tokens[position + 1].ref};
          position += 2;
          if (second.table == null) second.table = first.table;
          if ((first.row == null) !== (second.row == null)) fail();
          return {type: "range", a: first, b: second};
        }
        if (first.row == null) fail();
        return {type: "ref", ref: first};
      }
      case "function": {
        if (next()?.type !== "open") fail();
        const args = [];
        if (peek()?.type === "close") { next(); return {type: "call", name: token.value, args}; }
        for (;;) {
          if (peek()?.type === "separator" || peek()?.type === "close") args.push({type: "text", value: ""});
          else args.push(comparison());
          const separator = next();
          if (!separator) fail();
          if (separator.type === "close") break;
          if (separator.type !== "separator") fail();
        }
        return {type: "call", name: token.value, args};
      }
      case "open": {
        const inner = comparison();
        if (next()?.type !== "close") fail();
        return inner;
      }
      default: fail();
    }
  };

  const expression = comparison();
  if (position !== tokens.length) fail();
  return expression;
}

export function references(expr) {
  const cells = [], ranges = [];
  const walk = e => {
    switch (e.type) {
      case "ref": cells.push(e.ref); break;
      case "range": ranges.push([e.a, e.b]); break;
      case "unary": case "percent": walk(e.x); break;
      case "binary": walk(e.a); walk(e.b); break;
      case "call": e.args.forEach(walk); break;
    }
  };
  walk(expr);
  return {cells, ranges};
}

// Token szintű átírás: csak a saját táblázatra mutató hivatkozások szövege változik (Swift rewrite).
// Token szintű átírás: csak az `applies` szerinti munkalapra mutató hivatkozások (null: a saját) szövege változik, minden más
// változatlan. A tartomány (`Munka2!A1:B5`) egyben. A `transform` null eredménye #REF!; `prefix`: új munkalap-előtag (átnevezés).
function rewrite(formula, transform, applies = table => table == null, newPrefix = null) {
  let tokens;
  try { tokens = tokenize(formula); } catch { return formula; }
  let result = "", cursor = 0;
  const same = (a, b) => b == null || (a != null && String(a).toLowerCase() === String(b).toLowerCase());
  for (let index = 0; index < tokens.length; index++) {
    const token = tokens[index];
    if (token.type !== "ref") continue;
    let end = token.end, second = null, secondPrefix = "";
    const colon = tokens[index + 1], following = tokens[index + 2];
    const paired = colon?.type === "op" && colon.value === ":" && following?.type === "ref" && same(token.ref.table, following.ref.table);
    if (paired) { second = following.ref; secondPrefix = following.prefix; end = following.end; }
    if (!applies(token.ref.table)) { if (paired) index += 2; continue; }
    if (paired) index += 2;
    result += formula.slice(cursor, token.start);
    const out = transform({...token.ref}, second && {...second});
    const head = token.prefix ? newPrefix ?? token.prefix : "", tail = secondPrefix ? newPrefix ?? secondPrefix : "";
    result += out && out[0] ? head + refText(out[0]) + (out[1] ? ":" + tail + refText(out[1]) : "") : "#REF!";
    cursor = end;
  }
  return result + formula.slice(cursor);
}

// Munkalap átnevezése: a rá mutató hivatkozások előtagja az új név (szükség esetén idézőjelben).
export function renameSheet(formula, from, to) {
  const old = String(from).toLowerCase();
  return rewrite(formula, (a, b) => [a, b], table => table != null && String(table).toLowerCase() === old, sheetPrefix(to));
}

// Munkalap törlése: a rá mutató hivatkozásokból #REF! lesz.
export function removeSheet(formula, name) {
  const old = String(name).toLowerCase();
  return rewrite(formula, () => null, table => table != null && String(table).toLowerCase() === old);
}

// Munkalap-előtag a képletbe: `Munka2!`, vagy idézőjelben, ha a név nem egyszerű azonosító (`'Bevétel 2024'!`).
export function sheetPrefix(name) {
  const plain = /^[\p{L}_][\p{L}\p{N}_.]*$/u.test(name) && !parseRef(name, true) && !["TRUE", "FALSE", "IGAZ", "HAMIS"].includes(name.toUpperCase());
  return plain ? name + "!" : "'" + name.replaceAll("'", "''") + "'!";
}

// Sorok/oszlopok beszúrása (count > 0) vagy törlése (count < 0) az `at` helytől (axis: "row" | "col").
// A saját munkalapra (`own`) és a `sheet` nevű munkalapra mutató hivatkozások eltolódnak (Swift shift).
export function shift(formula, axis, at, count, sheet = null, own = true) {
  const target = sheet == null ? null : String(sheet).toLowerCase();
  const applies = table => table == null ? own : String(table).toLowerCase() === target;
  const get = r => axis === "row" ? r.row : r.col;
  const set = (r, v) => { if (axis === "row") r.row = v; else r.col = v; };
  return rewrite(formula, (a, b) => {
    if (b) {
      const ia = get(a), ib = get(b);
      if (ia == null || ib == null) return [a, b];
      let lo = Math.min(ia, ib), hi = Math.max(ia, ib);
      if (count > 0) {
        if (lo >= at) lo += count;
        if (hi >= at) hi += count;
      } else {
        const end = at - count;
        if (lo >= at && hi < end) return null;
        if (lo >= end) lo += count; else if (lo >= at) lo = at;
        if (hi >= end) hi += count; else if (hi >= at) hi = at - 1;
      }
      set(a, ia <= ib ? lo : hi); set(b, ia <= ib ? hi : lo);
      return [a, b];
    }
    const ia = get(a);
    if (ia == null) return [a, null];
    if (count > 0) { if (ia >= at) set(a, ia + count); }
    else {
      const end = at - count;
      if (ia >= at && ia < end) return null;
      if (ia >= end) set(a, ia + count);
    }
    return [a, null];
  }, applies);
}

// Másolás / beillesztés: a relatív hivatkozások eltolódnak; ha a tábla szélén kívülre esnének, #REF!.
export function move(formula, rows, cols) {
  const moved = r => {
    if (!r.colAbs) r.col += cols;
    if (r.row != null && !r.rowAbs) r.row += rows;
    return r.col >= 0 && (r.row ?? 0) >= 0 ? r : null;
  };
  return rewrite(formula, (a, b) => {
    const ma = moved(a);
    if (!ma) return null;
    if (b) { const mb = moved(b); return mb ? [ma, mb] : null; }
    return [ma, null];
  }, () => true);
}
