import {code, isWord} from "./scanner.js?v=3";
import {jsonLanguage} from "./json.js?v=2";
import {cssLanguage} from "./css.js?v=2";
import {javaScriptLanguage, jsxLanguage} from "./javascript.js?v=3";
import {swiftLanguage} from "./swift.js?v=3";
import {htmlLanguage, xmlLanguage} from "./html.js?v=4";

// Markdown (MarkdownLanguage.swift): a szerkesztő forrásnézete. Soronként
// olvas, nem teljes CommonMark-elemzés: a tévedés legfeljebb rossz szín. A jelek ASCII-k, a döntések csak ASCII
// egységeken születnek, így a szakaszok szövege a Swift-párral azonos.
//
// Színek (a kódszínezés kategóriái): `o` a formázó jelek (halvány), `k` a címsor, `n` a lista- és idézetjel,
// `f` a kiemelt szöveg, `s` a kód, `p` a link szövege, `t` a cím (URL) és a HTML-címke, `c` a HTML-megjegyzés.
// Ismert nyelvű kódblokk belsejét a nyelv saját színezője színezi.
const NEWLINE = 10, SPACE = 32, TAB = 9, CR = 13, HASH = code("#"), GT = code(">"), LT = code("<"), STAR = code("*"), UNDERSCORE = code("_"),
  PLUS = code("+"), MINUS = code("-"), DOT = code("."), RPAREN = code(")"), LPAREN = code("("), LBRACKET = code("["), RBRACKET = code("]"),
  BANG = code("!"), BACKTICK = code("`"), TILDE = code("~"), PIPE = code("|"), BACKSLASH = code("\\"), COLON = code(":"), EQUALS = code("="),
  SLASH = code("/"), AT = code("@"), X = code("x"), BIG_X = code("X"), H = code("h"), LBRACE = code("{");

const isBlank = unit => unit === SPACE || unit === TAB || unit === CR;
const isDigit = unit => unit >= 48 && unit <= 57;
const isAsciiLetter = unit => unit < 0x80 && (unit | 0x20) >= 97 && (unit | 0x20) <= 122;
/// ASCII írásjel (CommonMark: ezek elé tehető `\`).
const isPunctuation = unit => (unit >= 33 && unit <= 47) || (unit >= 58 && unit <= 64) || (unit >= 91 && unit <= 96) || (unit >= 123 && unit <= 126);
/// A cím végéről levágott írásjelek (GFM autolink); a `)` csak pár nélkül.
const trailing = new Set([".", ",", ":", ";", "!", "?", "*", "_", "~", "'", '"'].map(code));

/// Kódblokk nyelve az információs szó szerint (kisbetűsen).
const fenceLanguages = new Map([
  ["json", jsonLanguage], ["css", cssLanguage], ["js", javaScriptLanguage], ["javascript", javaScriptLanguage], ["mjs", javaScriptLanguage], ["jsx", jsxLanguage],
  ["swift", swiftLanguage], ["html", htmlLanguage], ["xml", xmlLanguage], ["svg", xmlLanguage],
]);

/// `kind` szakasz a [from, to) részen (az olvasó ott áll meg).
function put(scanner, kind, from, to) {
  if (to <= from) return;
  scanner.position = to;
  scanner.mark(kind, from);
}

function lineEnd(scanner, from) {
  let index = from;
  while (index < scanner.end && scanner.unit(index) !== NEWLINE) index++;
  return index;
}
/// Legfeljebb három szóköz átlépése.
function indent(scanner, from, stop) {
  let index = from;
  while (index < stop && index - from < 3 && scanner.unit(index) === SPACE) index++;
  return index;
}
function skipBlanks(scanner, from, stop) {
  let index = from;
  while (index < stop && isBlank(scanner.unit(index))) index++;
  return index;
}
/// Az utolsó nem üres egység utáni hely a [from, stop) részen.
function trimEnd(scanner, from, stop) {
  let index = stop;
  while (index > from && isBlank(scanner.unit(index - 1))) index--;
  return index;
}
function run(scanner, from, stop, unit) {
  let index = from;
  while (index < stop && scanner.unit(index) === unit) index++;
  return index - from;
}

/// Kerítés (```` ``` ```` vagy `~~~`, legalább három): {unit, length, at, info}; `null`, ha a sor nem az.
function openingFence(scanner, start, stop) {
  const at = indent(scanner, start, stop), unit = scanner.unit(at);
  if (unit !== BACKTICK && unit !== TILDE) return null;
  const length = run(scanner, at, stop, unit);
  if (length < 3) return null;
  const infoStart = skipBlanks(scanner, at + length, stop);
  let infoEnd = infoStart;
  for (let index = at + length; index < stop; index++) if (unit === BACKTICK && scanner.unit(index) === BACKTICK) return null;
  while (infoEnd < stop && !isBlank(scanner.unit(infoEnd)) && scanner.unit(infoEnd) !== LBRACE) infoEnd++;
  return {unit, length, at, info: scanner.slice(infoStart, infoEnd).toLowerCase()};
}
/// Záró kerítés: a nyitó jelből legalább ugyanannyi, utána csak üres egység. A jelek vége, vagy -1.
function closingFence(scanner, fence, start, stop) {
  const at = indent(scanner, start, stop), length = run(scanner, at, stop, fence.unit);
  if (length < fence.length || skipBlanks(scanner, at + length, stop) < stop) return -1;
  return at;
}

function codeBlock(scanner, fence, start, stop) {
  put(scanner, "o", fence.at, trimEnd(scanner, fence.at, stop));
  const contentStart = Math.min(stop + 1, scanner.end);
  let line = contentStart, closing = -1, closingAt = -1, closingStop = scanner.end;
  while (line < scanner.end) {
    const end = lineEnd(scanner, line), at = closingFence(scanner, fence, line, end);
    if (at >= 0) { closing = line; closingAt = at; closingStop = end; break; }
    line = end + 1;
  }
  const contentEnd = closing >= 0 ? closing : scanner.end;
  const language = fenceLanguages.get(fence.info);
  if (language && contentEnd > contentStart) {
    scanner.position = contentStart;
    scanner.scan(language, contentEnd);
  } else {
    // A záró sortörés nem része a kódnak.
    put(scanner, "s", contentStart, contentEnd > contentStart && scanner.unit(contentEnd - 1) === NEWLINE ? contentEnd - 1 : contentEnd);
  }
  if (closing >= 0) put(scanner, "o", closingAt, trimEnd(scanner, closingAt, closingStop));
  scanner.position = closing >= 0 ? Math.min(closingStop + 1, scanner.end) : scanner.end;
}

/// Vízszintes vonal (`***`, `- - -`, `___`) vagy setext aláhúzás (`===`): a jelek vége, vagy -1.
function ruleEnd(scanner, start, stop) {
  const at = indent(scanner, start, stop), unit = scanner.unit(at);
  if (unit === EQUALS) {
    const length = run(scanner, at, stop, EQUALS);
    return skipBlanks(scanner, at + length, stop) === stop ? at + length : -1;
  }
  if (unit !== STAR && unit !== MINUS && unit !== UNDERSCORE) return -1;
  let count = 0;
  for (let index = at; index < stop; index++) {
    const next = scanner.unit(index);
    if (next === unit) count++;
    else if (!isBlank(next)) return -1;
  }
  return count >= 3 ? trimEnd(scanner, at, stop) : -1;
}

/// Táblázat elválasztó sora (`|---|:--:|`): csak `|`, `-`, `:` és szóköz, van benne `-` és `|` vagy `:`.
function isTableDelimiter(scanner, from, stop) {
  let dash = false, edge = false;
  for (let index = from; index < stop; index++) {
    const unit = scanner.unit(index);
    if (unit === MINUS) dash = true;
    else if (unit === PIPE || unit === COLON) edge = true;
    else if (!isBlank(unit)) return false;
  }
  return dash && edge;
}

function line(scanner, start, stop) {
  if (skipBlanks(scanner, start, stop) === stop) return;
  const rule = ruleEnd(scanner, start, stop);
  if (rule >= 0) { put(scanner, "o", indent(scanner, start, stop), rule); return; }
  // Idézet: egymás után több `>` is állhat.
  let index = start;
  for (;;) {
    const at = indent(scanner, index, stop);
    if (scanner.unit(at) !== GT) break;
    put(scanner, "n", at, at + 1);
    index = at + 1;
    if (index < stop && (scanner.unit(index) === SPACE || scanner.unit(index) === TAB)) index++;
  }
  const at = indent(scanner, index, stop), unit = scanner.unit(at);
  // Címsor: 1–6 `#`, utána szóköz vagy a sor vége; a záró `#`-sor halvány.
  if (unit === HASH) {
    const level = run(scanner, at, stop, HASH), after = at + level;
    if (level <= 6 && (after === stop || isBlank(scanner.unit(after)))) {
      put(scanner, "o", at, after);
      const textStart = skipBlanks(scanner, after, stop), textEnd = trimEnd(scanner, textStart, stop);
      let closing = textEnd;
      while (closing > textStart && scanner.unit(closing - 1) === HASH) closing--;
      if (closing === textStart || (closing < textEnd && !isBlank(scanner.unit(closing - 1)))) closing = textEnd;
      put(scanner, "k", textStart, trimEnd(scanner, textStart, closing));
      put(scanner, "o", closing, textEnd);
      return;
    }
  }
  let body = at;
  // Listajel: `-`, `*`, `+`, vagy 1–9 számjegy `.` / `)` jellel, utána szóköz vagy a sor vége; feladatlista: `[ ]`, `[x]`.
  let marker = -1;
  if (unit === MINUS || unit === STAR || unit === PLUS) marker = at + 1;
  else if (isDigit(unit)) {
    let end = at;
    while (end < stop && end - at < 9 && isDigit(scanner.unit(end))) end++;
    if (end < stop && (scanner.unit(end) === DOT || scanner.unit(end) === RPAREN)) marker = end + 1;
  }
  if (marker > at && (marker === stop || isBlank(scanner.unit(marker)))) {
    put(scanner, "n", at, marker);
    body = skipBlanks(scanner, marker, stop);
    const box = scanner.unit(body + 1);
    if (scanner.unit(body) === LBRACKET && (box === SPACE || box === X || box === BIG_X) && scanner.unit(body + 2) === RBRACKET && body + 2 < stop
        && (body + 3 === stop || isBlank(scanner.unit(body + 3)))) {
      put(scanner, "n", body, body + 3);
      body += 3;
    }
  } else if (isTableDelimiter(scanner, at, stop)) {
    put(scanner, "o", at, trimEnd(scanner, at, stop));
    return;
  } else if (unit === LBRACKET) {
    // Hivatkozás-definíció: `[név]: cím "cím"`.
    const close = bracketEnd(scanner, at, stop);
    if (close > 0 && scanner.unit(close + 1) === COLON) {
      put(scanner, "o", at, at + 1);
      put(scanner, "p", at + 1, close);
      put(scanner, "o", close, close + 2);
      const target = skipBlanks(scanner, close + 2, stop);
      let end = target;
      while (end < stop && !isBlank(scanner.unit(end))) end++;
      put(scanner, "t", target, end);
      inline(scanner, end, stop);
      return;
    }
  }
  inline(scanner, body, stop);
}

/// A `[` párja ugyanabban a sorban (egymásba ágyazott zárójelekkel, `\` védi a következő egységet); -1, ha nincs.
function bracketEnd(scanner, open, stop) {
  let depth = 0;
  for (let index = open; index < stop; index++) {
    const unit = scanner.unit(index);
    if (unit === BACKSLASH) index++;
    else if (unit === LBRACKET) depth++;
    else if (unit === RBRACKET && --depth === 0) return index;
  }
  return -1;
}
/// A `(` párja (cím zárójelekkel), -1, ha nincs.
function parenEnd(scanner, open, stop) {
  let depth = 0;
  for (let index = open; index < stop; index++) {
    const unit = scanner.unit(index);
    if (unit === BACKSLASH) index++;
    else if (unit === LPAREN) depth++;
    else if (unit === RPAREN && --depth === 0) return index;
  }
  return -1;
}

/// Link vagy kép a `[` (képnél a `!`) helyén: a feldolgozott rész vége.
function link(scanner, start, open, stop) {
  if (!scanner.mayTry) return open + 1;
  const close = bracketEnd(scanner, open, stop);
  if (close < 0) { scanner.spend(stop - open); return open + 1; }
  const after = close + 1;
  if (scanner.unit(after) === LPAREN) {
    const end = parenEnd(scanner, after, stop);
    if (end < 0) { scanner.spend(stop - open); return open + 1; }
    put(scanner, "o", start, open + 1);
    put(scanner, "p", open + 1, close);
    put(scanner, "o", close, after + 1);
    const target = skipBlanks(scanner, after + 1, end);
    let targetEnd = target;
    if (scanner.unit(target) === LT) {
      while (targetEnd < end && scanner.unit(targetEnd) !== GT) targetEnd++;
      targetEnd = Math.min(targetEnd + 1, end);
    } else {
      while (targetEnd < end && !isBlank(scanner.unit(targetEnd))) targetEnd++;
    }
    put(scanner, "t", target, targetEnd);
    put(scanner, "o", end, end + 1);
    return end + 1;
  }
  if (scanner.unit(after) === LBRACKET) {
    const reference = bracketEnd(scanner, after, stop);
    if (reference < 0) { scanner.spend(stop - open); return open + 1; }
    put(scanner, "o", start, open + 1);
    put(scanner, "p", open + 1, close);
    put(scanner, "o", close, after + 1);
    put(scanner, "t", after + 1, reference);
    put(scanner, "o", reference, reference + 1);
    return reference + 1;
  }
  scanner.spend(close - open);
  return open + 1;
}

/// Kiemelés (`*`, `_`, `**`, `__`, `***`) vagy áthúzás (`~~`) a nyitó jelsor helyén: a feldolgozott rész vége.
function emphasis(scanner, start, stop, unit) {
  const length = run(scanner, start, stop, unit);
  const open = start + length;
  if ((unit === TILDE && length !== 2) || length > 3) return open;
  // Nyitó jel: utána nem szóköz; `_` szó belsejében nem nyit.
  if (open >= stop || isBlank(scanner.unit(open))) return open;
  if (unit === UNDERSCORE && start > 0 && isWord(scanner.unit(start - 1))) return open;
  if (!scanner.mayTry) return open;
  for (let index = open + 1; index < stop; index++) {
    const next = scanner.unit(index);
    if (next === BACKSLASH) { index++; continue; }
    if (next !== unit) continue;
    const closeLength = run(scanner, index, stop, unit);
    if (closeLength >= length && !isBlank(scanner.unit(index - 1))
        && !(unit === UNDERSCORE && isWord(scanner.unit(index + length)) && index + length < stop)) {
      put(scanner, "o", start, open);
      put(scanner, unit === TILDE ? "o" : "f", open, index);
      put(scanner, "o", index, index + length);
      return index + length;
    }
    index += closeLength - 1;
  }
  scanner.spend(stop - open);
  return open;
}

/// `<` helyén: autolink (`<https://…>`, `<név@hely>`), HTML-megjegyzés vagy -címke. A feldolgozott rész vége.
function angle(scanner, start, stop) {
  if (scanner.startsWith("<!--", start)) {
    if (!scanner.mayTry) return start + 1;
    for (let index = start + 4; index + 3 <= stop; index++) {
      if (scanner.startsWith("-->", index)) { put(scanner, "c", start, index + 3); return index + 3; }
    }
    scanner.spend(stop - start);
    return start + 1;
  }
  let end = start + 1;
  while (end < stop && scanner.unit(end) !== GT && scanner.unit(end) !== LT) end++;
  if (end >= stop || scanner.unit(end) !== GT) return start + 1;
  const first = scanner.unit(start + 1);
  let spaced = false, colon = -1, at = false;
  for (let index = start + 1; index < end; index++) {
    const unit = scanner.unit(index);
    if (isBlank(unit)) spaced = true;
    else if (unit === COLON && colon < 0) colon = index;
    else if (unit === AT) at = true;
  }
  let scheme = colon > start + 2 && isAsciiLetter(first);
  for (let index = start + 1; scheme && index < colon; index++) {
    const unit = scanner.unit(index);
    if (!(isAsciiLetter(unit) || isDigit(unit) || unit === PLUS || unit === DOT || unit === MINUS)) scheme = false;
  }
  if (!spaced && (scheme || at)) {
    put(scanner, "o", start, start + 1);
    put(scanner, "t", start + 1, end);
    put(scanner, "o", end, end + 1);
    return end + 1;
  }
  if (isAsciiLetter(first) || (first === SLASH && isAsciiLetter(scanner.unit(start + 2)))) {
    put(scanner, "t", start, end + 1);
    return end + 1;
  }
  return start + 1;
}

/// Csupasz cím (`https://…`, GFM autolink): a vége a szóközig vagy `<`-ig, a végéről levágott írásjelek nélkül.
function bareURL(scanner, start, stop) {
  let end = start;
  while (end < stop && !isBlank(scanner.unit(end)) && scanner.unit(end) !== LT) end++;
  // A nyitó és záró zárójelek különbsége a [start, end) részen; a levágott írásjelek közt csak `)` változtat rajta.
  let balance = 0;
  for (let index = start; index < end; index++) balance += scanner.unit(index) === LPAREN ? 1 : scanner.unit(index) === RPAREN ? -1 : 0;
  for (;;) {
    const last = scanner.unit(end - 1);
    if (end <= start) break;
    if (last === RPAREN) {
      // A záró zárójel csak akkor marad, ha a címben van nyitó párja.
      if (balance >= 0) break;
      balance++;
    } else if (!trailing.has(last)) break;
    end--;
  }
  const head = scanner.startsWith("https://", start) ? 8 : 7;
  if (end <= start + head) return start + head;
  put(scanner, "t", start, end);
  return end;
}

function inline(scanner, from, stop) {
  let index = from;
  while (index < stop) {
    const unit = scanner.unit(index);
    if (unit === BACKSLASH) {
      if (index + 1 < stop && isPunctuation(scanner.unit(index + 1))) { put(scanner, "o", index, index + 1); index += 2; }
      else index++;
    } else if (unit === BACKTICK) {
      // Beágyazott kód: a nyitó jelsorral pontosan egyező hosszú záró jelsorig, ugyanabban a sorban.
      const length = run(scanner, index, stop, BACKTICK);
      let close = -1;
      for (let next = scanner.mayTry ? index + length : stop; next < stop; next++) {
        if (scanner.unit(next) !== BACKTICK) continue;
        const closeLength = run(scanner, next, stop, BACKTICK);
        if (closeLength === length) { close = next; break; }
        next += closeLength - 1;
      }
      if (close < 0) { scanner.spend(stop - index); index += length; continue; }
      put(scanner, "o", index, index + length);
      put(scanner, "s", index + length, close);
      put(scanner, "o", close, close + length);
      index = close + length;
    } else if (unit === STAR || unit === UNDERSCORE || unit === TILDE) {
      index = emphasis(scanner, index, stop, unit);
    } else if (unit === BANG && scanner.unit(index + 1) === LBRACKET && index + 1 < stop) {
      index = link(scanner, index, index + 1, stop);
    } else if (unit === LBRACKET) {
      index = link(scanner, index, index, stop);
    } else if (unit === LT) {
      index = angle(scanner, index, stop);
    } else if (unit === PIPE) {
      put(scanner, "o", index, index + 1);
      index++;
    } else if (unit === H && (scanner.startsWith("https://", index) || scanner.startsWith("http://", index))
               && (index === from || !isWord(scanner.unit(index - 1)))) {
      index = bareURL(scanner, index, stop);
    } else {
      index++;
    }
  }
}

export const markdownLanguage = {
  extensions: ["md", "markdown"],
  scan(scanner) {
    while (scanner.position < scanner.end) {
      const start = scanner.position, stop = lineEnd(scanner, start);
      const fence = openingFence(scanner, start, stop);
      if (fence) { codeBlock(scanner, fence, start, stop); continue; }
      line(scanner, start, stop);
      scanner.position = Math.min(stop + 1, scanner.end);
    }
  },
};
