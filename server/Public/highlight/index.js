import {CodeScanner} from "./scanner.js?v=3";
import {jsonLanguage} from "./json.js?v=2";
import {cssLanguage} from "./css.js?v=2";
import {javaScriptLanguage, jsxLanguage} from "./javascript.js?v=3";
import {swiftLanguage} from "./swift.js?v=3";
import {htmlLanguage, xmlLanguage} from "./html.js?v=4";
import {markdownLanguage} from "./markdown.js?v=4";

// A színezett nyelvek (CodeHighlight.languages). Új nyelv: egy fájl itt és a Sources/ThinkHighlight mappában, egy-egy
// sor a két listában, és esetek a közös tesztkészletben (Tests/Fixtures/highlight.json).
const languages = [jsonLanguage, cssLanguage, javaScriptLanguage, jsxLanguage, swiftLanguage, htmlLanguage, xmlLanguage, markdownLanguage];
const byExtension = new Map(languages.flatMap(language => language.extensions.map(ext => [ext, language])));

/// E fölött (kódegység) a szakaszok már nem kapnak színt (CodeHighlight.colouredLimit).
export const colouredLimit = 100000;

export const supportsHighlight = ext => byExtension.has(String(ext ?? "").toLowerCase());

/// A forrás szakaszai: [{kind, start, end}]; `null`, ha a kiterjesztéshez nincs nyelv.
export function highlightTokens(text, ext) {
  const language = byExtension.get(String(ext ?? "").toLowerCase());
  if (!language) return null;
  const scanner = new CodeScanner(text);
  language.scan(scanner);
  return scanner.tokens;
}

const escapes = {"&": "&amp;", "<": "&lt;", ">": "&gt;"};
const escaped = text => text.replace(/[&<>]/g, character => escapes[character]);

/// A forrás HTML-ként, a szakaszok `<span class="hl-…">` elemekben; `null`, ha a kiterjesztéshez nincs nyelv.
export function highlightHTML(text, ext) {
  const tokens = highlightTokens(text, ext);
  return tokens ? tokensHTML(text, tokens) : null;
}

/// A forrás [from, to) része HTML-ként a már kiszámolt szakaszokkal (a soronként rajzolt dobozszerkesztő ezt kéri soronként).
export function tokensHTML(text, tokens, from = 0, to = text.length) {
  // Az első szakasz, amely a rész elejénél tovább ér (a szakaszok sorban, átfedés nélkül állnak).
  let low = 0, high = tokens.length;
  while (low < high) { const middle = (low + high) >> 1; if (tokens[middle].end <= from) low = middle + 1; else high = middle; }
  let output = "", position = from;
  for (let index = low; index < tokens.length; index++) {
    const token = tokens[index];
    if (token.start >= to || token.start >= colouredLimit) break;
    const start = Math.max(token.start, from), end = Math.min(token.end, to, text.length);
    if (start < position || end <= start) continue;
    output += escaped(text.slice(position, start)) + '<span class="hl-' + token.kind + '">' + escaped(text.slice(start, end)) + "</span>";
    position = end;
  }
  return output + escaped(text.slice(position, to));
}
