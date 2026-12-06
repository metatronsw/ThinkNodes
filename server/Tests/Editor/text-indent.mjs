// Behúzás Tab / Shift + Tab (Public/text-indent.js). Futtatás a server/ mappából: node Tests/Editor/text-indent.mjs
import {assert, passed} from "./soft-assert.mjs";
import {indentLines} from "../../Public/text-indent.js";

function apply(text, start, end, outdent, unit) {
  const change = indentLines(text, start, end, outdent, unit);
  if (!change) return null;
  return {text: text.slice(0, change.from) + change.insert + text.slice(change.to), selection: change.selection};
}
// Kijelölés nélkül: beszúrás a kurzornál.
assert.deepEqual(apply("ab", 1, 1, false), {text: "a  b", selection: [3, 3]});
// Több sor behúzása (az üres sor marad üres), a kijelölés a sorokon marad.
assert.deepEqual(apply("a\n\nb\nc", 0, 4, false), {text: "  a\n\n  b\nc", selection: [2, 8]});
// A kijelölés a következő sor elején ér véget: az a sor nem húzódik be.
assert.deepEqual(apply("a\nb\nc", 0, 4, false).text, "  a\n  b\nc");
// Visszahúzás: legfeljebb egy egységnyi szóköz vagy egy tabulátor.
assert.deepEqual(apply("    a\n\tb\nc", 0, 9, true).text, "  a\nb\nc");
// Kijelölés nélküli Shift + Tab: a kurzor sora, a kurzor vele mozog, de nem lép a sor elé.
assert.deepEqual(apply("x\n  abc", 6, 6, true), {text: "x\nabc", selection: [4, 4]});
assert.deepEqual(apply("x\n abc", 3, 3, true), {text: "x\nabc", selection: [2, 2]});
// Nincs mit visszahúzni: nincs változás.
assert.equal(indentLines("abc", 1, 1, true), null);
// Tabulátoros egység (külön ablakos szerkesztő).
assert.deepEqual(apply("a\nb", 0, 3, false, "\t").text, "\ta\n\tb");
passed("text-indent.mjs: ok");
