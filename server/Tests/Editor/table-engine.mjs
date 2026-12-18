// Közös tesztesetek (Tests/TableFixtures) a JavaScript-oldalra; a Swift párja: Tests/ThinkTableTests/FixtureTests.swift.
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {recalculate, recalculateWorkbook} from "../../Public/table/table-engine.js";
import {display, parseInput} from "../../Public/table/table-format.js";
import {completeFormula, move, removeSheet, renameSheet, shift, trailingFunction} from "../../Public/table/table-formula.js";
import {appendSheet, decodeTable, decodeWorkbook, emptyTable, emptyWorkbook, encodeTable, encodeWorkbook, parseAddress, setCell,
  sheetIndex, styleIndex, validSheetName} from "../../Public/table/table-document.js";
import {TableEditor} from "../../Public/table/table-edit.js";
import {detectSeparator} from "../../Public/table/table-csv.js";

const fixture = name => JSON.parse(readFileSync(new URL("../TableFixtures/" + name, import.meta.url), "utf8"));
let failures = 0;
const check = (label, run) => { try { run(); } catch (error) { failures++; console.error("✘ " + label + "\n  " + error.message.split("\n").slice(0, 6).join("\n  ")); } };

function apply(inputs, doc) {
  for (const [name, input] of Object.entries(inputs)) {
    const address = parseAddress(name);
    const parsed = parseInput(input), cell = {};
    if (parsed.kind === "formula") cell.f = parsed.formula;
    else if (parsed.kind === "value") {
      cell.v = parsed.value;
      if (parsed.format) cell.s = styleIndex(doc, {fmt: parsed.format});
    }
    setCell(doc, name, cell);
    doc.size.rows = Math.max(doc.size.rows, address.row + 1);
    doc.size.cols = Math.max(doc.size.cols, address.col + 1);
  }
}

for (const test of fixture("formulas.json")) {
  const doc = emptyTable(null, 1, 1);
  apply(test.cells, doc);
  recalculate(doc);
  for (const [name, expected] of Object.entries(test.expect))
    check(test.name + ": " + name, () => assert.deepEqual(doc.cells[name]?.v, expected));
  if (test.change) {
    apply(test.change, doc);
    recalculate(doc, Object.keys(test.change));
    for (const [name, expected] of Object.entries(test.after))
      check(test.name + " (változás után): " + name, () => assert.deepEqual(doc.cells[name]?.v, expected));
    const full = structuredClone(doc);
    recalculate(full);
    check(test.name + ": részleges = teljes", () => assert.deepEqual(full, doc));
  }
}

for (const test of fixture("formats.json"))
  check("formátum " + JSON.stringify(test.value) + " " + JSON.stringify(test.fmt), () => assert.equal(display(test.value, test.fmt), test.text));

for (const test of fixture("inputs.json")) check("bemenet " + JSON.stringify(test.input), () => {
  const parsed = parseInput(test.input);
  assert.equal(parsed.kind, test.kind);
  if (test.kind === "formula") assert.equal(parsed.formula, test.formula);
  if (test.kind === "value") { assert.deepEqual(parsed.value, test.v); assert.deepEqual(parsed.format ?? undefined, test.fmt); }
});

for (const test of fixture("rewrite.json")) check("átírás " + test.formula + " " + test.op, () => assert.equal(
  test.op === "shift" ? shift(test.formula, test.axis, test.at, test.count, test.sheet ?? null, test.own ?? true)
    : test.op === "renameSheet" ? renameSheet(test.formula, test.from, test.to)
    : test.op === "removeSheet" ? removeSheet(test.formula, test.name)
    : move(test.formula, test.rows, test.cols), test.expect));

// Munkafüzet: munkalapközi képletek (Swift: sharedWorkbookFixtures).
const located = (book, key) => { const at = key.indexOf("!"); return [sheetIndex(book, key.slice(0, at)), key.slice(at + 1)]; };
for (const test of fixture("workbook.json")) {
  const book = emptyWorkbook(test.name, 1, 1);
  book.sheets = [];
  for (const sheet of test.sheets) {
    const doc = emptyTable(null, 1, 1);
    apply(sheet.cells, doc);
    appendSheet(book, doc, sheet.name);
  }
  recalculateWorkbook(book);
  const value = key => { const [index, name] = located(book, key); return book.sheets[index].cells[name]?.v; };
  for (const [key, expected] of Object.entries(test.expect)) check(test.name + ": " + key, () => assert.deepEqual(value(key), expected));
  if (test.change) {
    const changed = Object.keys(test.change).sort().map(key => {
      const [sheet, name] = located(book, key);
      apply({[name]: test.change[key]}, book.sheets[sheet]);
      return {sheet, name};
    });
    recalculateWorkbook(book, changed);
    for (const [key, expected] of Object.entries(test.after))
      check(test.name + " (változás után): " + key, () => assert.deepEqual(value(key), expected));
    const partial = encodeWorkbook(book);
    recalculateWorkbook(book);
    check(test.name + ": a részleges újraszámolás egyezik a teljessel", () => assert.equal(encodeWorkbook(book), partial));
  }
}

check("munkafüzet oda-vissza", () => {
  const doc = emptyTable("Próba", 3, 2);
  setCell(doc, "B2", {f: "1+1", v: 2, s: styleIndex(doc, {b: true, border: {bottom: {w: 2, color: "#333333"}}})});
  const text = encodeWorkbook(doc);
  const read = decodeWorkbook(text);
  assert.equal(encodeWorkbook(read), text);
  assert.deepEqual(decodeTable(text).cells, doc.cells);
  assert.equal(read.sheets[0].styles, read.styles);
  assert.ok(text.includes('"b":1') && text.includes('"version":2') && !text.includes('"book"'));
  assert.throws(() => decodeWorkbook('{"format":"thinknodes-table","version":2,"sheets":[{"size":{"rows":1,"cols":1},"cells":{"ZZZZ1":{"v":1}}}]}'));
  // A régi (.tntable, 1-es verziójú) táblázat nem olvasható.
  assert.throws(() => decodeWorkbook('{"format":"thinknodes-table","version":1,"id":"a","size":{"rows":1,"cols":1},"styles":[{}],"cells":{}}'));
  const fixed = decodeWorkbook('{"format":"thinknodes-table","version":2,"id":"a","styles":[],"sheets":[{"name":"A","cells":{}},{"id":"x","name":"a","cells":{}},{"id":"x","name":"B!","cells":{}}]}');
  assert.deepEqual(fixed.sheets.map(sheet => sheet.name), ["A", "a 2", "B"]);
  assert.equal(new Set(fixed.sheets.map(sheet => sheet.id)).size, 3);
  assert.ok(validSheetName("Bevétel 2024") && !validSheetName("a/b") && !validSheetName(" a") && !validSheetName("x".repeat(32)));
  // Másik munkafüzet munkalapja: a stílusai a közösek közé kerülnek.
  const other = emptyTable(null, 1, 1);
  setCell(other, "A1", {v: "x", s: styleIndex(other, {i: 1})});
  const added = appendSheet(read, other, "munka1");
  assert.equal(added.name, "munka1 2");
  assert.deepEqual(read.styles[added.cells.A1.s], {i: 1});
});

check("CSV-elválasztó (a Swift-tel egyezően)", () => {
  assert.equal(detectSeparator("a;b,c\n", "csv"), ",");
  assert.equal(detectSeparator("a;b;c,d\n", "csv"), ";");
  assert.equal(detectSeparator("a,b\n", "tsv"), "\t");
});

// Szerkesztésvezérlő (DOM nélkül).
check("szerkesztés: beírás, Σ, beszúrás, beillesztés, visszavonás, keret", () => {
  const doc = emptyTable("T", 4, 3);
  let saves = 0;
  const edit = new TableEditor(doc, {onChange: () => saves++});
  edit.select(0, 0); edit.startDraft("10"); edit.commitDraft();
  edit.select(1, 0); edit.startDraft("1 200 Ft"); edit.commitDraft();
  assert.equal(doc.cells.A2.v, 1200);
  assert.equal(doc.styles[doc.cells.A2.s].fmt.kind, "currency");
  edit.select(2, 0); edit.autoSum();
  assert.equal(doc.cells.A3.f, "SUM(A1:A2)");
  assert.equal(doc.cells.A3.v, 1210);
  edit.select(0, 0); edit.insertRows(true);
  assert.equal(doc.cells.A4.f, "SUM(A2:A3)");
  assert.equal(doc.cells.A4.v, 1210);
  assert.equal(doc.size.rows, 5);
  edit.undo();
  assert.equal(doc.cells.A3.f, "SUM(A1:A2)");
  edit.redo();
  edit.select(1, 0); edit.select(3, 0, true);
  const clip = edit.copy();
  assert.equal(clip.tsv.split("\n").length, 3);
  edit.select(1, 2); edit.paste({json: clip.json});
  assert.equal(doc.cells.C4.f, "SUM(C2:C3)");
  assert.equal(doc.cells.C4.v, 1210);
  edit.select(0, 1); edit.paste({tsv: "a\t=1+1\n2\t3"});
  assert.equal(doc.cells.C1.v, "=1+1");
  assert.equal(doc.cells.C1.f, undefined);
  assert.equal(doc.cells.B2.v, 2);
  edit.select(0, 0); edit.select(1, 1, true); edit.border("outer", {w: 3, color: "#ff0000", style: "solid"});
  assert.deepEqual(doc.styles[doc.cells.A1.s].border, {top: {w: 3, color: "#ff0000", style: "solid"}, left: {w: 3, color: "#ff0000", style: "solid"}});
  edit.toggle("b");
  assert.equal(doc.styles[doc.cells.B2.s].b, 1);
  edit.select(0, 0); edit.deleteRows();
  assert.equal(doc.cells.A3.f, "SUM(A1:A2)");
  assert.ok(saves > 5);
  assert.ok(edit.keydown({key: "ArrowDown"}) && edit.active.r === 1);
  assert.ok(edit.keydown({key: "x"}) && edit.draft === "x");
});

// Képlet kiegészítése elfogadáskor: magában álló tartományból összeg, a hiányzó záró zárójelek (2026-12-18).
check("képlet: automatikus SUM és zárójelezés", () => {
  const cases = [["=A1:B2", "=SUM(A1:B2)"], ["= b2:c3 ", "=SUM(B2:C3)"], ["=$A$1:B$2", "=SUM($A$1:B$2)"], ["=B:B", "=SUM(B:B)"], ["=2:3", "=SUM(2:3)"],
    ["=A1", "=A1"], ["=SUM(A1:B2", "=SUM(A1:B2)"], ["=ROUND(SUM(A1:A3", "=ROUND(SUM(A1:A3))"], ["=SUM(A1:B2)", "=SUM(A1:B2)"],
    ["=IF(A1>0;\"(\";B1", "=IF(A1>0;\"(\";B1)"], ["=\"(\"", "=\"(\""], ["=A1+(B1", "=A1+(B1)"], ["=SUM(A1))", "=SUM(A1))"], ["A1:B2", "A1:B2"],
    // Függvényen kívül, műveletben álló tartomány is összeg lesz (2026-12-18); függvényben, idézőjelben, más táblán nem.
    ["=A1:B2*2", "=SUM(A1:B2)*2"], ["=a1:d4-1000", "=SUM(A1:D4)-1000"], ["=(A1:D4)-1", "=(SUM(A1:D4))-1"], ["=b:b+C1:C3", "=SUM(B:B)+SUM(C1:C3)"],
    ["=MAX(A1:A3-1)", "=MAX(A1:A3-1)"], ["=IF(A1>0;A1:A3;0)", "=IF(A1>0;A1:A3;0)"], ["='T'!A1:B2-1", "='T'!A1:B2-1"], ["=T!A1:B2-1", "=T!A1:B2-1"],
    ["=\"A1:B2\"&A1", "=\"A1:B2\"&A1"], ["=SUM(A1:A2)+(B1:B2)*2", "=SUM(A1:A2)+(SUM(B1:B2))*2"]];
  for (const [input, output] of cases) assert.equal(completeFormula(input), output, input);
  assert.equal(trailingFunction("=SUM"), "SUM");
  assert.equal(trailingFunction("=2*average"), "average");
  assert.equal(trailingFunction("=A1"), null);
  assert.equal(trailingFunction("=SUMMA"), null);
  const doc = emptyTable("T", 4, 3), edit = new TableEditor(doc, {});
  edit.select(0, 0); edit.startDraft("1"); edit.commitDraft();
  edit.select(1, 0); edit.startDraft("2"); edit.commitDraft();
  edit.select(0, 1); edit.startDraft("3"); edit.commitDraft();
  // „=”, kijelölés, Enter → =SUM(A1:B2)
  edit.select(3, 0); edit.startDraft("=");
  assert.ok(edit.pointing);
  edit.insertReference(0, 0); edit.insertReference(0, 0, 1, 1);
  assert.equal(edit.draft, "=A1:B2");
  edit.commitDraft();
  assert.equal(doc.cells.A4.f, "SUM(A1:B2)");
  assert.equal(doc.cells.A4.v, 6);
  // „=average”, kijelölés → nyitó zárójel magától, Enter → záró is.
  edit.select(3, 1); edit.startDraft("=average");
  assert.ok(edit.pointing);
  edit.insertReference(0, 0); edit.insertReference(0, 0, 1, 0);
  assert.equal(edit.draft, "=average(A1:A2");
  edit.commitDraft();
  assert.equal(doc.cells.B4.f, "average(A1:A2)");
  assert.equal(doc.cells.B4.v, 1.5);
  // Egyetlen cella hivatkozás marad.
  edit.select(3, 2); edit.startDraft("="); edit.insertReference(0, 1); edit.commitDraft();
  assert.equal(doc.cells.C4.f, "B1");
});

// Nyíllal rámutatás képletírás közben (Excel Beírás mód), 2026-12-18.
check("képlet: hivatkozás nyíllal", () => {
  const doc = emptyTable("T", 5, 3), edit = new TableEditor(doc, {});
  edit.select(0, 0); edit.startDraft("1"); edit.commitDraft();
  edit.select(1, 0); edit.startDraft("2"); edit.commitDraft();
  edit.select(2, 0); edit.startDraft("3"); edit.commitDraft();
  const key = (k, shift = false) => edit.keydown({key: k, shiftKey: shift});
  // A4-ben: „=”, fel, fel, fel → A1; Shift+le, le → A1:A3; Enter → SUM(A1:A3)
  edit.select(3, 0); edit.startDraft("=");
  assert.ok(key("ArrowUp")); assert.equal(edit.draft, "=A3");
  key("ArrowUp"); key("ArrowUp"); assert.equal(edit.draft, "=A1");
  key("ArrowUp"); assert.equal(edit.draft, "=A1", "a tábla tetején megáll");
  key("ArrowDown", true); key("ArrowDown", true); assert.equal(edit.draft, "=A1:A3");
  key("Enter");
  assert.equal(doc.cells.A4.f, "SUM(A1:A3)"); assert.equal(doc.cells.A4.v, 6);
  // Operátor után új hivatkozás az aktív cellától: B1-ben „=”, balra → A1, „*2+”, le → B2
  edit.select(0, 1); edit.startDraft("=");
  key("ArrowLeft"); assert.equal(edit.draft, "=A1");
  edit.setDraft(edit.draft + "*2+"); key("ArrowDown"); assert.equal(edit.draft, "=A1*2+B2");
  // Begépelt hivatkozás után a nyíl nem rámutat (a szövegmező kezeli).
  edit.setDraft("=A1"); assert.equal(key("ArrowDown"), false);
  // Függvénynév után: zárójel magától.
  edit.setDraft("=max"); key("ArrowLeft"); assert.equal(edit.draft, "=max(A1");
  // A kurzor nem a végén: nem rámutat.
  edit.setDraft("=1+"); assert.equal(edit.keydown({key: "ArrowDown", target: {value: "=1+", selectionStart: 1, selectionEnd: 1}}), false);
  // F2: szerkesztés mód, a nyíl a kurzort mozgatja; újabb F2 vissza.
  key("F2"); assert.equal(key("ArrowDown"), false);
  key("F2"); assert.ok(key("ArrowDown"));
  key("Escape");
  // Szerkesztésként (F2 / dupla kattintás) indult vázlat: a nyíl a kurzort mozgatja.
  edit.select(3, 0); edit.startDraft(); edit.setDraft("=SUM(A1:A3)+"); assert.equal(key("ArrowUp"), false);
});

// Meglévő képlet szerkesztése egérrel: a kijelölés a kurzornál álló / az utolsó hivatkozást cseréli (2026-12-18).
check("képlet: meglévő hivatkozás cseréje egérrel", () => {
  const doc = emptyTable("T", 6, 4), edit = new TableEditor(doc, {});
  for (const [r, v] of [[0, "1"], [1, "2"], [2, "3"], [3, "4"]]) { edit.select(r, 0); edit.startDraft(v); edit.commitDraft(); }
  edit.select(5, 0); edit.startDraft("=SUM(A1:A2)"); edit.commitDraft();
  // Dupla kattintás (a kurzor a végén): kijelölés A2:A4 → =SUM(A2:A4)
  edit.startDraft();
  assert.ok(edit.beginPoint(edit.draft.length));
  edit.insertReference(1, 0); edit.insertReference(1, 0, 3, 0);
  assert.equal(edit.draft, "=SUM(A2:A4)");
  assert.equal(edit.caretPending, "=SUM(A2:A4".length);
  edit.commitDraft();
  assert.equal(doc.cells.A6.v, 9);
  const at = (text, caret) => { edit.select(5, 1); edit.startDraft(); edit.setDraft(text); return edit.pointSpanAt(caret); };
  // A kurzor egy hivatkozáson: azt cseréli.
  assert.deepEqual(at("=A1+B2*2", 5), {from: 4, to: 6});
  assert.deepEqual(at("=A1+B2*2", 1), {from: 1, to: 3});
  // Operátor után: beszúrás a kurzorhoz.
  assert.deepEqual(at("=A1+", 4), {from: 4, to: 4});
  // Zárójel(ek) után: az előtte álló hivatkozás.
  assert.deepEqual(at("=ROUND(SUM(A1:A3))", 18), {from: 11, to: 16});
  // Szám után, vagy idézőjeles szövegben: nincs rámutatás.
  assert.equal(at("=SUM(A1:A3)*2", 13), null);
  assert.equal(at('="A1"', 4), null);
  // Függvénynév ( előtt: nem szúr be új zárójelet.
  assert.deepEqual(at("=SUM(A1)", 4), null);
  // Középen álló hivatkozás cseréje, a kurzor a hivatkozás mögé kerül.
  edit.setDraft("=A1+B2*2"); edit.beginPoint(5); edit.insertReference(2, 2, 3, 3);
  assert.equal(edit.draft, "=A1+C3:D4*2");
  assert.equal(edit.caretPending, 9);
  // Gépelés után a rámutatás véget ér.
  edit.setDraft("=A1+C3:D4*2+"); assert.equal(edit.pointSpan, null);
  edit.cancelDraft();
});

// MakeSnapshoot: a képlet helyére az értéke, a képlet `fx` megjegyzés; a rá hivatkozó képlet tovább számol (2026-12-18).
check("MakeSnapshoot: képletek értékének rögzítése", () => {
  const doc = emptyTable("T", 6, 3), edit = new TableEditor(doc, {});
  const put = (r, c, text) => { edit.select(r, c); edit.startDraft(text); edit.commitDraft(); };
  put(0, 0, "10"); put(1, 0, "20"); put(2, 0, "=SUM(A1:A2)"); put(3, 0, "=A3*2"); put(0, 1, "szöveg");
  edit.select(0, 0); edit.select(2, 1, true);
  assert.ok(edit.hasFormula());
  assert.ok(edit.snapshot());
  assert.deepEqual(doc.cells.A3, {v: 30, fx: "SUM(A1:A2)"});
  assert.equal(doc.cells.A4.f, "A3*2", "a kijelölésen kívüli képlet marad");
  assert.equal(edit.rawText("A3"), "30");
  put(0, 0, "100");
  assert.equal(doc.cells.A3.v, 30, "a rögzített érték nem számol újra");
  assert.equal(doc.cells.A4.v, 60);
  edit.undo(); edit.undo();
  assert.equal(doc.cells.A3.f, "SUM(A1:A2)", "visszavonható");
  edit.select(0, 1); assert.equal(edit.hasFormula(), false); assert.equal(edit.snapshot(), false);
});

if (failures) { console.error(failures + " hiba"); process.exit(1); }
console.log("table-engine: minden közös teszteset rendben");
