import {code, isDigit, isLetter, isSpace, isWord} from "./scanner.js?v=3";

// JavaScript és JSX (JavaScriptLanguage.swift). A `/` jelről a megelőző szakasz dönt: érték után osztás, egyébként
// reguláris kifejezés; a `)` a vezérlő zárójel (`if (…)`) után nem érték, a `}` csak objektum után az. Objektumban a
// `{` / `,` utáni `név:` kulcsként (tulajdonság) színeződik.
const keywords = new Set(["async", "await", "break", "case", "catch", "class", "const", "continue", "debugger", "default", "delete", "do", "else",
  "export", "extends", "finally", "for", "from", "function", "if", "import", "in", "instanceof", "let", "new", "of", "return",
  "static", "switch", "throw", "try", "typeof", "var", "void", "while", "with", "yield"]);
/// Érték jellegű kulcsszavak: utánuk a `/` osztás.
const values = new Set(["false", "Infinity", "NaN", "null", "super", "this", "true", "undefined"]);
/// Egymásba ágyazott sablonszövegek legnagyobb mélysége: a rekurzió korlátja.
const maximumDepth = 24;

const SLASH = code("/"), STAR = code("*"), HASH = code("#"), BANG = code("!"), DQ = code('"'), SQ = code("'"), BACKTICK = code("`"), DOT = code("."),
  UNDERSCORE = code("_"), DOLLAR = code("$"), LPAREN = code("("), RPAREN = code(")"), LBRACKET = code("["), RBRACKET = code("]"), OPEN = code("{"),
  CLOSE = code("}"), PLUS = code("+"), MINUS = code("-"), E = code("e"), ZERO = code("0"), NEWLINE = 10, BACKSLASH = code("\\");

const isNameStart = unit => isLetter(unit) || unit === UNDERSCORE || unit === DOLLAR || unit >= 0x80;
/// Ezek után a `(…)` vezérlő zárójel: a `)` után nem érték áll (`if (x) /re/.test(y)`).
const controls = new Set(["if", "while", "for", "with"]);
/// Ezek után a `{` objektum (érték), nem blokk.
const objectAfterWord = new Set(["return", "yield", "await", "typeof", "case", "in", "of", "new", "delete", "void", "throw", "default", "extends"]);
const objectAfterPunctuation = new Set(["(", ",", "=", ":", "[", "?", "!", "&", "|", "+", "-", "*", "%", "<", ">", "~", "^"].map(code));
const LT = code("<"), GT = code(">"), EQUALS = code("="), COLON = code(":"), COMMA = code(",");

/// Kód olvasása a végéig, illetve `depth > 0` esetén a sablonszöveg `${`-ját záró `}` jelig (a jelet nem lépi át).
function scanCode(scanner, depth, jsx) {
  // Nyitott `{` jelek: igaz, ha objektum (utána a `}` érték, és a `név:` kulcs), hamis, ha blokk.
  const braces = [];
  // Nyitott `(` jelek: igaz, ha vezérlő (`if (…)`).
  const parentheses = [];
  // Érték áll-e közvetlenül előttünk (ekkor a `/` osztás).
  let afterValue = false;
  // Az utolsó jelentős szakasz: írásjel (`punctuation`, egysége) vagy kulcsszó (`word`).
  let punctuation = 0, word = "", previousPunctuation = 0;
  while (!scanner.atEnd) {
    const unit = scanner.current, start = scanner.position;
    if (isSpace(unit)) { scanner.position++; continue; }
    if (unit === SLASH && scanner.peek() === SLASH) { scanner.scanLineComment(); continue; }
    if (unit === SLASH && scanner.peek() === STAR) { scanner.scanBlockComment(); continue; }
    if (unit === HASH && start === 0 && scanner.peek() === BANG) { scanner.scanLineComment(); continue; }
    const lastPunctuation = punctuation, lastWord = word;
    punctuation = 0; word = "";
    if (unit === DQ || unit === SQ) {
      scanner.scanString();
      afterValue = true;
    } else if (unit === BACKTICK) {
      template(scanner, depth, jsx);
      afterValue = true;
    } else if (unit === SLASH && !afterValue && regularExpression(scanner)) {
      afterValue = true;
    } else if (jsx && unit === LT && !afterValue && depth < maximumDepth && (isNameStart(scanner.peek()) || scanner.peek() === GT) && element(scanner, depth + 1)) {
      afterValue = true;
    } else if (isDigit(unit) || (unit === DOT && isDigit(scanner.peek()))) {
      number(scanner);
      afterValue = true;
    } else if (isNameStart(unit)) {
      scanner.skipWhile(next => isWord(next) || next === DOLLAR);
      const name = scanner.slice(start);
      const member = start > 0 && scanner.unit(start - 1) === DOT && !(start > 1 && scanner.unit(start - 2) === DOT);
      afterValue = true;
      if (!member && braces.at(-1) === true && (lastPunctuation === OPEN || lastPunctuation === COMMA) && scanner.nextSignificant === COLON) {
        scanner.mark("p", start);
      } else if (!member && keywords.has(name)) {
        scanner.mark("k", start);
        afterValue = false;
        word = name;
      } else if (!member && values.has(name)) {
        scanner.mark("k", start);
      } else if (unit >= 65 && unit <= 90) {
        scanner.mark("t", start);
      } else if (scanner.nextSignificant === LPAREN) {
        scanner.mark("f", start);
      } else if (member) {
        scanner.mark("p", start);
      }
    } else {
      afterValue = false;
      if (unit === LPAREN) parentheses.push(controls.has(lastWord));
      else if (unit === RPAREN) afterValue = !parentheses.pop();
      else if (unit === RBRACKET) afterValue = true;
      else if (unit === OPEN) {
        const arrow = lastPunctuation === GT && previousPunctuation === EQUALS;
        braces.push(!arrow && (objectAfterWord.has(lastWord) || objectAfterPunctuation.has(lastPunctuation)));
      } else if (unit === CLOSE) {
        if (depth > 0 && braces.length === 0) return;
        afterValue = braces.pop() === true;
      }
      scanner.position++;
      scanner.mark("o", start);
      previousPunctuation = lastPunctuation;
      punctuation = unit;
    }
  }
}

/// JSX-elem (`.jsx`): `<Név attribútum="…" {…}>gyerekek</Név>`, töredék (`<>…</>`) és önzáró (`<Név />`) alakban; a `{…}`
/// belseje kód. Ha a nyitó címke nincs lezárva, nem JSX (`false`, a pozíció változatlan).
function element(scanner, depth) {
  if (!scanner.mayTry) return false;
  const saved = scanner.checkpoint();
  if (!openTag(scanner, depth)) {
    scanner.spend(scanner.position - saved.position);
    scanner.restore(saved);
    return false;
  }
  if (scanner.unit(scanner.position - 2) === SLASH) return true;
  while (!scanner.atEnd) {
    const unit = scanner.current;
    if (unit === OPEN) {
      const open = scanner.position;
      scanner.position++;
      scanner.mark("o", open);
      scanCode(scanner, depth, true);
      if (scanner.current === CLOSE) {
        const close = scanner.position;
        scanner.position++;
        scanner.mark("o", close);
      }
    } else if (unit === LT && scanner.peek() === SLASH) {
      const close = scanner.position;
      scanner.position += 2;
      scanner.mark("o", close);
      const name = scanner.position;
      scanner.skipWhile(next => isWord(next) || next === DOLLAR || next === DOT || next === MINUS || next === COLON);
      scanner.mark("t", name);
      scanner.skipWhile(isSpace);
      if (scanner.current === GT) {
        const end = scanner.position;
        scanner.position++;
        scanner.mark("o", end);
      }
      return true;
    } else if (!(unit === LT && depth < maximumDepth && (isNameStart(scanner.peek()) || scanner.peek() === GT) && element(scanner, depth + 1))) {
      scanner.position++;
    }
  }
  return true;
}

/// A nyitó címke a `>` vagy `/>` jelig; `false`, ha nincs lezárva.
function openTag(scanner, depth) {
  let start = scanner.position;
  scanner.position++;
  scanner.mark("o", start);
  start = scanner.position;
  scanner.skipWhile(next => isWord(next) || next === DOLLAR || next === DOT || next === MINUS || next === COLON);
  scanner.mark("t", start);
  while (!scanner.atEnd) {
    const unit = scanner.current;
    start = scanner.position;
    if (unit === GT || (unit === SLASH && scanner.peek() === GT)) {
      scanner.position += unit === GT ? 1 : 2;
      scanner.mark("o", start);
      return true;
    }
    if (isSpace(unit)) scanner.position++;
    else if (unit === DQ || unit === SQ) scanner.scanString();
    else if (unit === EQUALS) { scanner.position++; scanner.mark("o", start); }
    else if (unit === OPEN) {
      scanner.position++;
      scanner.mark("o", start);
      scanCode(scanner, depth, true);
      if (scanner.current !== CLOSE) return false;
      const close = scanner.position;
      scanner.position++;
      scanner.mark("o", close);
    } else if (isNameStart(unit)) {
      scanner.skipWhile(next => isWord(next) || next === MINUS || next === COLON || next === DOLLAR);
      scanner.mark("p", start);
    } else return false;
  }
  return false;
}

/// Szám: tizedes, hexadecimális (0x…), kitevő (1e-5), elválasztó (1_000), BigInt (10n).
export function number(scanner) {
  const start = scanner.position;
  const prefixed = scanner.current === ZERO && isLetter(scanner.peek());
  while (!scanner.atEnd) {
    const unit = scanner.current;
    if (isWord(unit) || (unit === DOT && isDigit(scanner.peek()))) scanner.position++;
    else if (!prefixed && (unit === PLUS || unit === MINUS) && (scanner.peek(-1) | 0x20) === E && isDigit(scanner.peek())) scanner.position++;
    else break;
  }
  scanner.mark("n", start);
}

/// `/…/flags` a sor végéig; ha a sorban nincs záró `/`, nem reguláris kifejezés (`false`, a pozíció változatlan).
function regularExpression(scanner) {
  if (!scanner.mayTry) return false;
  const start = scanner.position;
  let index = start + 1, inClass = false;
  while (index < scanner.end) {
    const unit = scanner.unit(index);
    if (unit === NEWLINE) break;
    if (unit === BACKSLASH) { index += 2; continue; }
    if (unit === LBRACKET) inClass = true;
    else if (unit === RBRACKET) inClass = false;
    else if (unit === SLASH && !inClass) {
      scanner.position = index + 1;
      scanner.skipWhile(isLetter);
      scanner.mark("s", start);
      return true;
    }
    index++;
  }
  scanner.spend(index - start);
  return false;
}

/// Sablonszöveg: a szövegrészek szövegként, a `${…}` belseje kódként.
function template(scanner, depth, jsx) {
  let start = scanner.position;
  scanner.position++;
  while (!scanner.atEnd) {
    const unit = scanner.current;
    if (unit === BACKSLASH) { scanner.position = Math.min(scanner.position + 2, scanner.end); continue; }
    if (unit === BACKTICK) { scanner.position++; break; }
    if (unit === DOLLAR && scanner.peek() === OPEN && depth < maximumDepth) {
      scanner.mark("s", start);
      const open = scanner.position;
      scanner.position += 2;
      scanner.mark("o", open);
      scanCode(scanner, depth + 1, jsx);
      if (scanner.current === CLOSE) {
        const close = scanner.position;
        scanner.position++;
        scanner.mark("o", close);
      }
      start = scanner.position;
      continue;
    }
    scanner.position++;
  }
  scanner.mark("s", start);
}

export const javaScriptLanguage = {
  extensions: ["js", "mjs", "cjs"],
  scan(scanner) { scanCode(scanner, 0, false); },
};

/// JSX (`.jsx`): JavaScript, és érték helyén `<` után elem.
export const jsxLanguage = {
  extensions: ["jsx"],
  scan(scanner) { scanCode(scanner, 0, true); },
};
