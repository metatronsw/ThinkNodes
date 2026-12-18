// Munkafüzet munkalap-műveletei (docs/munkalapok-plan.md 2–3. fejezet): új, átnevezés, másolat, törlés, áthelyezés.
// A műveletek a munkafüzetet helyben módosítják, a rá mutató képleteket átírják, és újraszámolnak. Swift párja:
// Sources/ThinkTable/TableSheets.swift (az MCP munkalap-műveletei).

import {attachSheet, defaultSheetName, limits, newSheetID, uniqueSheetName, validSheetName} from "./table-document.js";
import {removeSheet as removeFormulaSheet, renameSheet as renameFormulaSheet} from "./table-formula.js";
import {recalculateWorkbook} from "./table-engine.js";

// Az új munkalap mérete (mint az új üres táblázaté).
export const newSheetSize = {rows: 10, cols: 5};

const cellTotal = book => book.sheets.reduce((sum, sheet) => sum + Object.keys(sheet.cells).length, 0);

// A munkalapnév hibája (üres: rendben), kis- és nagybetű nélkül egyedi a munkafüzetben (`except`: a saját helye).
export function sheetNameProblem(book, name, except = -1) {
  if (!validSheetName(name)) return "A munkalap neve 1–31 karakter lehet, a ! ' [ ] : * ? / \\ jelek nélkül, szóközzel nem kezdődhet és nem végződhet.";
  const lower = name.toLowerCase();
  if (book.sheets.some((sheet, index) => index !== except && sheet.name.toLowerCase() === lower)) return "Már van ilyen nevű munkalap.";
  return "";
}

// Új, üres munkalap az `at` helyre (alapból a végére); a neve „MunkaN”. Visszaadja a munkalapot, vagy null-t (korlát).
export function addSheet(book, at = book.sheets.length, name = null) {
  if (book.sheets.length >= limits.maxSheets) return null;
  const sheet = attachSheet(book, {id: newSheetID(), name: uniqueSheetName(book, name ?? ""), size: {...newSheetSize}, grid: true, cells: {}});
  book.sheets.splice(Math.max(0, Math.min(at, book.sheets.length)), 0, sheet);
  // A nem létező munkalapra mutató képlet (#REF!) most érvényessé válhat.
  recalculateWorkbook(book);
  return sheet;
}

// Átnevezés: a rá mutató képletek (minden munkalapon) az új nevet kapják. Hibánál a hibaüzenetet adja, különben "".
export function renameSheet(book, index, name) {
  const sheet = book.sheets[index];
  if (!sheet) return "Nincs ilyen munkalap.";
  if (name === sheet.name) return "";
  const problem = sheetNameProblem(book, name, index);
  if (problem) return problem;
  const old = sheet.name;
  rewriteFormulas(book, formula => renameFormulaSheet(formula, old, name));
  sheet.name = name;
  recalculateWorkbook(book);
  return "";
}

// Másolat a munkalap után („Név 2”); a képletei változatlanok. Visszaadja az új munkalapot, vagy null-t (korlát).
export function duplicateSheet(book, index) {
  const source = book.sheets[index];
  if (!source || book.sheets.length >= limits.maxSheets || cellTotal(book) + Object.keys(source.cells).length > limits.maxBookCells) return null;
  const copy = JSON.parse(JSON.stringify(source));
  copy.id = newSheetID();
  copy.name = uniqueSheetName(book, source.name);
  book.sheets.splice(index + 1, 0, attachSheet(book, copy));
  recalculateWorkbook(book);
  return copy;
}

// Törlés (az utolsó munkalap nem törölhető): a rá mutató képletekből #REF! lesz.
export function deleteSheet(book, index) {
  const sheet = book.sheets[index];
  if (!sheet || book.sheets.length < 2) return false;
  book.sheets.splice(index, 1);
  rewriteFormulas(book, formula => removeFormulaSheet(formula, sheet.name), false);
  recalculateWorkbook(book);
  return true;
}

// Áthelyezés: a `from` helyről a `to` helyre (a többi eltolódik). A képletek nevekkel hivatkoznak, nem változnak.
export function moveSheet(book, from, to) {
  if (from === to || !book.sheets[from] || to < 0 || to >= book.sheets.length) return false;
  const [sheet] = book.sheets.splice(from, 1);
  book.sheets.splice(to, 0, sheet);
  return true;
}

// `notes`: a rögzített értékű cella megőrzött képlete (`fx`) is (átnevezésnél igen, törlésnél nem: az az eredeti képlet).
function rewriteFormulas(book, rewrite, notes = true) {
  for (const sheet of book.sheets) for (const cell of Object.values(sheet.cells)) {
    if (cell.f != null && cell.f.includes("!")) cell.f = rewrite(cell.f);
    if (notes && cell.fx != null && cell.fx.includes("!")) cell.fx = rewrite(cell.fx);
  }
}

export {defaultSheetName};
