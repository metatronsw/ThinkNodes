// Munkafüzet munkalap-műveletei (Public/table/table-workbook.js) és a szerkesztő munkalapkezelése (table-edit.js):
// új, átnevezés, másolat, törlés, áthelyezés, váltás, visszavonás, sor beszúrása munkalapközi hivatkozással.
import assert from "node:assert/strict";
import {decodeWorkbook, encodeWorkbook, limits} from "../../Public/table/table-document.js";
import {addSheet, deleteSheet, duplicateSheet, moveSheet, renameSheet, sheetNameProblem} from "../../Public/table/table-workbook.js";
import {TableEditor} from "../../Public/table/table-edit.js";

let failures = 0;
const check = (label, run) => { try { run(); } catch (error) { failures++; console.error("✘ " + label + "\n  " + error.message.split("\n").slice(0, 8).join("\n  ")); } };

const sample = () => decodeWorkbook(JSON.stringify({format: "thinknodes-table", version: 2, id: "tbl-x", styles: [{}], sheets: [
  {id: "sh-a", name: "Bevétel", size: {rows: 3, cols: 2}, cells: {A1: {v: 10}, A2: {v: 20}, B1: {f: "SUM(A1:A2)", v: 30}}},
  {id: "sh-b", name: "Összesítő", size: {rows: 2, cols: 2}, cells: {A1: {f: "Bevétel!B1*2", v: 60}, A2: {f: "SUM(Bevétel!A1:A2)", v: 30}}},
]}));

check("új munkalap: MunkaN név, a végére vagy a megadott helyre", () => {
  const book = sample();
  const added = addSheet(book);
  assert.equal(added.name, "Munka3");
  assert.equal(book.sheets.at(-1), added);
  assert.equal(added.styles, book.styles);
  const second = addSheet(book, 1);
  assert.equal(book.sheets[1], second);
  assert.equal(second.name, "Munka4");
});

check("új munkalap: a hiányzó munkalapra mutató képlet érvényes lesz", () => {
  const book = sample();
  book.sheets[1].cells.B1 = {f: "Munka3!A1+1"};
  addSheet(book);
  // Az új munkalap üres: a hivatkozás 0, a képlet 1.
  assert.equal(book.sheets[1].cells.B1.v, 1);
});

check("átnevezés: a rá mutató képletek követik, a név ellenőrzött", () => {
  const book = sample();
  assert.equal(renameSheet(book, 0, "Bevétel 2024"), "");
  assert.equal(book.sheets[0].name, "Bevétel 2024");
  assert.equal(book.sheets[1].cells.A1.f, "'Bevétel 2024'!B1*2");
  assert.equal(book.sheets[1].cells.A2.f, "SUM('Bevétel 2024'!A1:A2)");
  assert.equal(book.sheets[1].cells.A1.v, 60);
  assert.match(renameSheet(book, 0, "összesítő"), /Már van ilyen/);
  assert.match(renameSheet(book, 0, "Rossz/név"), /31 karakter/);
  assert.match(sheetNameProblem(book, "x".repeat(limits.maxSheetName + 1)), /31 karakter/);
  assert.equal(sheetNameProblem(book, "Bevétel 2024", 0), "");
});

check("másolat: a munkalap után, új azonosítóval és „Név 2” névvel", () => {
  const book = sample();
  const copy = duplicateSheet(book, 0);
  assert.equal(book.sheets[1], copy);
  assert.equal(copy.name, "Bevétel 2");
  assert.notEqual(copy.id, "sh-a");
  assert.deepEqual(copy.cells, book.sheets[0].cells);
  copy.cells.A1.v = 99;
  assert.equal(book.sheets[0].cells.A1.v, 10);
});

check("törlés: a rá mutató képletek #REF!-et kapnak; az utolsó munkalap nem törölhető", () => {
  const book = sample();
  assert.equal(deleteSheet(book, 0), true);
  assert.equal(book.sheets.length, 1);
  assert.equal(book.sheets[0].cells.A1.f, "#REF!*2");
  assert.deepEqual(book.sheets[0].cells.A1.v, {err: "#REF!"});
  assert.equal(deleteSheet(book, 0), false);
});

check("áthelyezés: a sorrend változik, a képletek nem", () => {
  const book = sample();
  assert.equal(moveSheet(book, 1, 0), true);
  assert.deepEqual(book.sheets.map(sheet => sheet.id), ["sh-b", "sh-a"]);
  assert.equal(book.sheets[0].cells.A1.f, "Bevétel!B1*2");
  assert.equal(moveSheet(book, 0, 5), false);
});

check("korlát: legfeljebb 50 munkalap", () => {
  const book = sample();
  while (book.sheets.length < limits.maxSheets) assert.ok(addSheet(book));
  assert.equal(addSheet(book), null);
  assert.equal(duplicateSheet(book, 0), null);
});

check("szerkesztő: váltás, munkalap-művelet visszavonása, a munkalap objektuma marad", () => {
  const book = sample();
  const shown = [];
  const editor = new TableEditor(book.sheets[0], {onSheet: doc => shown.push(doc.id)});
  editor.touch = () => {};
  assert.equal(editor.switchSheet(1), true);
  assert.equal(editor.doc.id, "sh-b");
  assert.deepEqual(shown, ["sh-b"]);
  const first = book.sheets[0];
  // Átnevezés a szerkesztőn át: visszavonható, a másik munkalap képlete is visszaáll.
  editor.sheetChange(target => renameSheet(target, 0, "Bevétel 2024") || true);
  assert.equal(book.sheets[1].cells.A1.f, "'Bevétel 2024'!B1*2");
  editor.undo();
  assert.equal(book.sheets[0].name, "Bevétel");
  assert.equal(book.sheets[1].cells.A1.f, "Bevétel!B1*2");
  assert.equal(book.sheets[0], first);
  // Új munkalap: átvált rá; visszavonva a korábbi munkalapra áll.
  const added = editor.sheetChange(target => addSheet(target, 2));
  assert.equal(editor.doc, added);
  assert.deepEqual(shown, ["sh-b", added.id]);
  editor.undo();
  assert.equal(book.sheets.length, 2);
  assert.equal(editor.doc.id, "sh-b");
  editor.redo();
  assert.equal(book.sheets.length, 3);
});

check("szerkesztő: sor beszúrása a hivatkozott munkalapon a másik munkalap képletét is tolja", () => {
  const book = sample();
  const editor = new TableEditor(book.sheets[0]);
  editor.touch = () => {};
  editor.active = {r: 0, c: 0};
  editor.anchor = {r: 0, c: 0};
  editor.insertRows(true);
  assert.equal(book.sheets[0].cells.B2.f, "SUM(A2:A3)");
  assert.equal(book.sheets[1].cells.A1.f, "Bevétel!B2*2");
  assert.equal(book.sheets[1].cells.A2.f, "SUM(Bevétel!A2:A3)");
  assert.equal(book.sheets[1].cells.A1.v, 60);
  editor.undo();
  assert.equal(book.sheets[1].cells.A1.f, "Bevétel!B1*2");
  assert.equal(book.sheets[0].cells.B1.f, "SUM(A1:A2)");
});

check("képletírás közben fülre kattintva: munkalap-előtagos hivatkozás, a képlet a kiinduló cellába kerül", () => {
  const book = sample(), shown = [];
  const editor = new TableEditor(book.sheets[0], {onSheet: doc => shown.push(doc.name)});
  editor.select(4, 2);
  editor.startDraft("=SUM(");
  assert.equal(editor.switchSheet(1), true);
  assert.equal(editor.doc, book.sheets[1]);
  assert.equal(editor.draft, "=SUM(", "a vázlat megmarad");
  assert.equal(editor.beginPoint(editor.draft.length), true);
  editor.insertReference(0, 0, 1, 0);
  const prefix = /^[\p{L}_][\p{L}\p{N}_.]*$/u.test(book.sheets[1].name) ? book.sheets[1].name + "!" : "'" + book.sheets[1].name + "'!";
  assert.equal(editor.draft, "=SUM(" + prefix + "A1:A2");
  // Újabb kattintás a hivatkozást cseréli (előtaggal együtt).
  editor.insertReference(2, 0);
  assert.equal(editor.draft, "=SUM(" + prefix + "A3");
  editor.commitDraft();
  assert.equal(editor.doc, book.sheets[0], "elfogadáskor vissza a kiinduló munkalapra");
  assert.equal(book.sheets[0].cells.C5.f, "SUM(" + prefix + "A3)");
  assert.deepEqual(shown, [book.sheets[1].name, book.sheets[0].name]);
  // Esc: a vázlat elvész, és a kiinduló munkalap látszik.
  editor.startDraft("=");
  editor.switchSheet(1);
  editor.cancelDraft();
  assert.equal(editor.doc, book.sheets[0]);
});

check("mentés: a munkafüzet minden munkalappal", () => {
  const book = sample();
  addSheet(book);
  const saved = JSON.parse(encodeWorkbook(book.sheets[0]));
  assert.equal(saved.sheets.length, 3);
  assert.equal(saved.version, 2);
});

if (failures) { console.error(failures + " hiba"); process.exit(1); }
console.log("table-workbook: rendben");
