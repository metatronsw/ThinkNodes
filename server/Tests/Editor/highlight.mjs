// A böngészőbeli kódszínezés (Public/highlight, szerkesztés közben) pontosan egyezzen a szerverével
// (Sources/ThinkHighlight). Az elvárt eredmény: Tests/Fixtures/highlight.json – a Swift-teszt
// (highlightMatchesSharedFixtures) ugyanezt ellenőrzi. Két rész: rövid esetek a szakaszok teljes listájával, és
// mintafájlok (Tests/Fixtures/highlight/) a szakaszok számával és ellenőrző összegével.
// Futtatás a server/ mappából, Node 22+. A fixture újraírása (új nyelv, új eset): --write, utána a Swift-teszt dönt.
import {assert, passed} from "./soft-assert.mjs";
import {readFileSync, writeFileSync} from "node:fs";

const {highlightTokens, highlightHTML, supportsHighlight} = await import("../../Public/highlight/index.js");

const fixtureURL = new URL("../Fixtures/highlight.json", import.meta.url);
const marks = (source, ext) => highlightTokens(source, ext).map(token => token.kind + ":" + source.slice(token.start, token.end));
// FNV-1a (32 bit) a szakaszok UTF-8 bájtjain, szakaszonként egy elválasztó bájttal.
function checksum(list) {
  let hash = 0x811c9dc5;
  const encoder = new TextEncoder();
  for (const item of list) {
    for (const byte of encoder.encode(item)) hash = Math.imul(hash ^ byte, 0x01000193) >>> 0;
    hash = Math.imul(hash ^ 1, 0x01000193) >>> 0;
  }
  return hash;
}

// Rövid esetek: nyelvenként a nehéz helyek, és hibás / lezáratlan bemenetek minden nyelven.
const sources = {
  json: ['{"a": 1, "b" : [true, null, -2.5e+3, "x\\"y"]}', '// jegyzet\n{"név": "árvíztűrő"} /* vége */', '["nyitott\n, 3]', "[igen, a1, falsey]", '"a""b":1'],
  css: ["a.b:hover > #id, * { color: red; margin: -1.5px 10% 0 !important }", "@media (min-width: 700px) { .a { b:hover { top: 0 } } }",
    '/* x */ p { --gap: 4px; background: url(data:a;b) var(--gap) #fff "é;" }', "@import \"a.css\";\n@charset 'utf-8';",
    "a\\:b { content: '\\'' ; width: calc(100% - .5em + +2px) }", "@font-face { font-family: X; src: URL( a b ) }", "a{b:c", "é { ő: ű }"],
  js: ["// x\nconst a = new Map(); let n = 0x1F + 1e-3;", "x = a / b / c; y = /[/]\\/+/gi.test(s); return /re/", "`a ${f({b: 1})} c` + 'd'",
    "Array.from(x).default; this / 2", "#!/usr/bin/env node\nlet a = 10n ** 2n, b = 1_000.5e+10, c = .5, d = 0b101, e = 1..toString();",
    "`a\\`b${`c${d}e`}f` / 2", "a = b\n/ c /\nd; f = (x) / 2 /i; g = [1] /2/ 3", "class Á extends B { #p = $x?.y ?? z; static async *g() { yield* this } }",
    "x = '\\\ny'; s = \"a\\\"b\" + 'c\nd", "label: for (const [k, v] of Object.entries(o)) { if (k in o) continue label }", "...rest, a.b.c(), a?.[0], a.for",
    "if (x) /a+/.test(y); while (i) /b/g; z = (a) / 2 / i", "const o = {a: 1, b: c ? d : e, 'k': 2, default: f}; function f() {}\n/re/g.exec(s)",
    "f = () => {}\n/x/.test(y); g = (a, {b: 1}); h = x => ({c: [1] / 2})", "switch (a) { case b: { c: 1 } }; return {d: 1} / 2"],
  jsx: ["const el = <div className=\"x\" onClick={() => go({a: 1})}>Szia {name}<br /><b>x</b></div>; n = a < b",
    "return <><Card.Head data-x='1' {...rest}>{list.map(i => <li key={i}>{i}</li>)}</Card.Head></>", "x = <a b={c", "y = <a href=\"x\">nyitott",
    "if (a < b) <c>d</c>"],
  swift: ["@MainActor final class A: B { var n = 1_000.5 /* a /* b */ c */ }", 'let s = "a \\(f("b") + (1)) c" + #"x\\(y)"\\#(z)"# ',
    '"""\nsor "idézet"\n""" + x', "#if DEBUG\nlist.prefix(3).count; set = [.red]; get { self }",
    "func f<T: Hashable>(_ x: inout T?, `class`: Int = 0xFF, y: Double = 1e-5) async throws -> [String: Any] { try await g($0) }",
    '##"a "# b \\#(c) \\##(d + "e")"## + "\\u{1F600}\\"\\\\" + "nyitott', "let r = 1...5, h = 1..<n, t = a.0.1; open class C {}; open(file)",
    "#selector(a) #available(iOS 17, *) @objc(x) @_spi(y) prefix operator +++", '"""\n\\(a\n + "b")\\\nc"""x',
    "let r = /ab+c/; let q = a / b / c; let e = #/\n  a / b\n/#; f(/ x/); g = x! / 2; h = (y) / 3 /i",
    "if s.contains(/[a-z]\\/+/) { return /x/ } else { self / 2 }", "let n = ##/a/#b/##, m = /nyitott\nx"],
  xml: ['<?xml version="1.0" encoding="UTF-8"?>\n<plist><dict><key>Név</key><string>a &amp; b</string></dict></plist>',
    '<root><![CDATA[ <a> & ]] > ]]><x:y attr="1"/></root>', "<a><![CDATA[ nyitott", '<!-- a --><b c=\'d\'/>'],
  svg: ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><style>.a { fill: red }</style><rect class="a" width="10"/></svg>',
    '<svg><script><![CDATA[ let x = 1 < 2; ]]></script><linearGradient id="g"/></svg>'],
  html: ['<!DOCTYPE html><!-- j --><a href="x" hidden>T &amp; U</a><br/>', "<style>a { top: 0 }</STYLE><script>let x = '</b>';</script><p>",
    '<script type="application/json">{"a": null}</script>', '<script type="text/plain">a < b</script><script type=module>import a from "b"</script>',
    "<p class=a data-x='1\n2' é=ő>&#123; &x; & &nbsp</p><?xml version=\"1.0\"?>", "<a <b> c=\"d", "a < b && c > d </ x", "<SCRIPT>if (a</b/) `</scr`</SCRIPT x>",
    '<p style="color: red; margin: 0 auto" onclick="go(1); return false" ON-x="y" one=\'z\'>x</p>', "<a style='top: 0' onmouseover=\"a('b')", '<i style=color:red onclick=f()>'],
};
sources.md = ["# Cím *x* ##", "Szöveg **félkövér** és *dőlt* meg _alá_húzás és ~~törölt~~", "- elem\n  * al\n1. szám\n- [x] kész\n10) tíz",
  "> idézet `kód` és [link](https://a.hu/x \"T\") ![kép](k.png)", "```swift\nlet a = 1 // x\n```\nutána", "~~~\nnyers *x*\n", "| a | b |\n|---|:-:|\n| 1 | 2 |",
  "---\n***\nCím\n===", "<b>x</b> <!-- m --> <https://x.hu> <a@b.hu> \\*nem\\*", "Lásd https://example.com/a(b). és [ref][r]\n[r]: http://x.hu \"t\"",
  "a * b * c", "árvíztűrő **tükörfúrógép** _ő_", "``a ` b``", "#nem cím", "####### hét", "```js\nconst a = `${b}`\n````\nvége", "  ```\n  bent\n   ```",
  "***félkövér dőlt*** és **nyitott", "[nyitott](link és [x]", "<a@b c> <1> </> <!-- nyitott", "https:// rövid", "> # idézett cím\n>- lista"];
const broken = ["", "}", "{{{", "a { b: url(", "/* nyitott", '"', "a:b:c;;}}{{ @ ! # - .", "((((;;;;", "é😀{\u0000}", "x\\", "`a${`b${", '"a\\("b\\(', '#"""x',
  "<script>`${", "<style>a{", "<a b='c", "<!--", "</", "a / b /", "'\\é", '"\\é"é', "\\", "#", "@", "$", "\"\\", "é\\", "`${".repeat(200), '"\\('.repeat(200), "/*".repeat(200)];
const cases = [];
for (const [ext, list] of Object.entries(sources)) for (const source of [...list, ...broken]) cases.push({ext, source});
const samples = ["sample.json", "sample.css", "sample.js", "sample.swift", "sample.html", "sample.md"];

// Ismétlődő, le nem zárt jelek: az újraolvasás kerete (CodeScanner steps) nélkül exponenciális vagy négyzetes idejűek
// (SECURITY.md H3). A keret elfogyása után is egyezik a két oldal.
const floods = [["jsx", "<a {", 3000], ["jsx", "<a b={<c>{", 3000], ["jsx", "<a {<b/>", 3000], ["js", "/[", 40000], ["js", "`${", 20000], ["swift", "/a[", 30000], ["swift", "#/[", 30000],
  ["swift", "#", 60000], ["swift", '"\\(', 20000], ["md", "[", 60000], ["md", "[a](", 30000], ["md", "*a ", 30000], ["md", "~~a ", 30000], ["md", "<!--", 20000], ["md", "`a``b```c````d", 8000],
  ["md", "http://a" + ")".repeat(5000) + " ", 12], ["html", "<a b='", 20000], ["css", "a{b:c(", 20000]];

function measure() {
  return {
    floods: floods.map(item => { const list = marks(item[1].repeat(item[2]), item[0]); return {ext: item[0], source: item[1], count: item[2], marks: list.length, checksum: checksum(list)}; }),
    cases: cases.map(({ext, source}) => ({ext, source, marks: marks(source, ext)})),
    samples: samples.map(file => {
      const list = marks(readFileSync(new URL("../Fixtures/highlight/" + file, import.meta.url), "utf8"), file.split(".").pop());
      return {file, count: list.length, checksum: checksum(list)};
    }),
  };
}

// A HTML a jelölők nélkül mindig a teljes forrás, és minden nyitó jelölőnek van záró párja.
for (const {ext, source} of cases) {
  const html = highlightHTML(source, ext);
  const plain = html.replace(/<\/?span[^>]*>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&");
  assert.equal(plain, source, ext + ": a HTML szövege eltér a forrástól");
  assert.equal(html.match(/<span /g)?.length ?? 0, html.match(/<\/span>/g)?.length ?? 0);
}
assert.ok(supportsHighlight("JSON") && supportsHighlight("mjs") && supportsHighlight("md") && supportsHighlight("Markdown") && !supportsHighlight("py") && !supportsHighlight(undefined));
assert.equal(highlightHTML("a = 1", "py"), null);
assert.equal(highlightHTML('{"<b>&": "é>"}', "json"),
  '<span class="hl-o">{</span><span class="hl-p">"&lt;b&gt;&amp;"</span><span class="hl-o">:</span> <span class="hl-s">"é&gt;"</span><span class="hl-o">}</span>');

const measured = measure();
if (process.argv.includes("--write")) {
  writeFileSync(fixtureURL, JSON.stringify(measured, null, 1) + "\n");
  console.log("Fixture written: " + measured.cases.length + " cases, " + measured.samples.length + " samples.");
} else {
  const expected = JSON.parse(readFileSync(fixtureURL, "utf8"));
  assert.equal(measured.cases.length, expected.cases.length, "Az esetek száma eltér: --write, majd a Swift-teszt");
  measured.cases.forEach((item, index) => assert.deepEqual(item, expected.cases[index], item.ext + ": " + JSON.stringify(item.source.slice(0, 60))));
  assert.deepEqual(measured.samples, expected.samples);
  assert.deepEqual(measured.floods, expected.floods);
  passed("Passed highlight parity (" + measured.cases.length + " cases, " + measured.samples.length + " sample files).");
}
