// Táblázat doboz adatmodellje (docs/EXCEL.md 3. fejezet, docs/munkalapok-plan.md). Swift párja: Sources/ThinkTable/TableDocument.swift.
// A fájl (`.table`) JSON munkafüzet: közös stílusok (`styles`) és munkalapok (`sheets`); a cellák ritkán, "A1" kulccsal.
// A munkalap objektuma egyben a munkapéldány: a `styles` (a munkafüzeté) és a `book` nem felsorolható hozzáférő rajta, így
// a táblázatot kezelő kód (motor, nézet, szerkesztő) változatlanul a `doc.cells`, `doc.styles`, `doc.size` mezőket látja.

export const limits = {maxRows: 1000, maxCols: 100, maxCells: 50000, maxBookCells: 200000, maxSheets: 50, maxSheetName: 31,
  maxBytes: 10 * 1024 * 1024};

export function columnName(col) {
  let n = col + 1, result = "";
  while (n > 0) { const r = (n - 1) % 26; result = String.fromCharCode(65 + r) + result; n = Math.floor((n - 1) / 26); }
  return result;
}

export function columnIndex(letters) {
  let value = 0;
  for (const ch of letters.toUpperCase()) {
    const code = ch.charCodeAt(0);
    if (code < 65 || code > 90) return null;
    value = value * 26 + (code - 64);
    if (value > 16384) return null;
  }
  return value > 0 ? value - 1 : null;
}

export const cellName = (row, col) => columnName(col) + (row + 1);

export function parseAddress(name) {
  const match = /^([A-Za-z]{1,3})([1-9][0-9]*)$/.exec(name);
  if (!match) return null;
  const col = columnIndex(match[1]);
  return col == null ? null : {row: Number(match[2]) - 1, col};
}

export function newTableID() {
  return "tbl-" + (crypto.randomUUID?.() ?? Math.random().toString(16).slice(2) + "00000000").slice(0, 8).toLowerCase();
}

export function newSheetID() {
  return "sh-" + (crypto.randomUUID?.() ?? Math.random().toString(16).slice(2) + "00000000").slice(0, 8).toLowerCase();
}

export const defaultSheetName = number => "Munka" + number;

// A munkalap munkapéldánnyá kötése: `styles` a munkafüzeté (olvasás és csere is), `book` a munkafüzet.
export function attachSheet(book, sheet) {
  Object.defineProperty(sheet, "styles", {get: () => book.styles, set: value => { book.styles = value; }, enumerable: false, configurable: true});
  Object.defineProperty(sheet, "book", {value: book, enumerable: false, configurable: true, writable: true});
  return sheet;
}

export function attachSheets(book) {
  for (const sheet of book.sheets) attachSheet(book, sheet);
  return book;
}

// Üres, egymunkalapos munkafüzet; a visszatérési érték maga a munkafüzet (`book.sheets[0]` a munkalap).
export function emptyWorkbook(name = null, rows = 10, cols = 5) {
  const book = {format: "thinknodes-table", version: 2, id: newTableID(), styles: [{}],
    sheets: [{id: newSheetID(), name: defaultSheetName(1), size: {rows, cols}, grid: true, cells: {}}]};
  if (name) book.name = name;
  return attachSheets(book);
}

// Üres munkalap (munkapéldány) egy új munkafüzetben: a régi „üres táblázat” párja.
export const emptyTable = (name = null, rows = 10, cols = 5) => emptyWorkbook(name, rows, cols).sheets[0];

// Munkalapnév: 1–31 karakter, nincs benne ! ' [ ] : * ? / \, nem kezdődik és nem végződik szóközzel (Swift validSheetName).
const forbidden = /[!'[\]:*?/\\\n\r]/;
export const validSheetName = name => typeof name === "string" && name.length > 0 && [...name].length <= limits.maxSheetName
  && !forbidden.test(name) && name.trim() === name;

export function sheetIndex(book, key) {
  if (!key) return -1;
  const byID = book.sheets.findIndex(sheet => sheet.id === key);
  if (byID >= 0) return byID;
  const lower = String(key).toLowerCase();
  return book.sheets.findIndex(sheet => sheet.name.toLowerCase() === lower);
}

export const activeIndex = (book, key) => Math.max(0, sheetIndex(book, key));

// Egyedi név (kis- és nagybetű nélkül): foglaltnál „Név 2”, „Név 3” …; üresből „MunkaN” (Swift uniqueName).
export function uniqueSheetName(book, wanted, except = -1) {
  let base = [...String(wanted ?? "").replace(/[!'[\]:*?/\\\n\r]/g, "").trim()].slice(0, limits.maxSheetName).join("");
  const taken = new Set(book.sheets.filter((_, index) => index !== except).map(sheet => sheet.name.toLowerCase()));
  if (!base) {
    let number = book.sheets.length + 1;
    while (taken.has(defaultSheetName(number).toLowerCase())) number++;
    return defaultSheetName(number);
  }
  if (!taken.has(base.toLowerCase())) return base;
  for (let number = 2; ; number++) {
    const suffix = " " + number;
    base = [...base].slice(0, limits.maxSheetName - suffix.length).join("");
    if (!taken.has((base + suffix).toLowerCase())) return base + suffix;
  }
}

// Beolvasás és ellenőrzés (a Swift TableWorkbook.decode párja); a munkafüzetet adja, a munkalapok munkapéldányok.
// Hibás fájlra kivételt dob.
export function decodeWorkbook(text) {
  if (text.length > limits.maxBytes) throw Error("A táblázat túl nagy.");
  const book = JSON.parse(text);
  if (book?.format !== "thinknodes-table" || !(book.version >= 2) || !Array.isArray(book.sheets) || !book.sheets.length)
    throw Error("Ismeretlen táblázatformátum.");
  if (book.sheets.length > limits.maxSheets) throw Error("A táblázat túl nagy.");
  book.styles = Array.isArray(book.styles) && book.styles.length ? book.styles : [{}];
  const sheets = book.sheets, ids = new Set();
  let total = 0;
  book.sheets = [];
  for (const sheet of sheets) {
    sheet.cells ??= {};
    total += Object.keys(sheet.cells).length;
    if (Object.keys(sheet.cells).length > limits.maxCells || total > limits.maxBookCells) throw Error("A táblázat túl nagy.");
    if (!sheet.id || ids.has(sheet.id)) sheet.id = newSheetID();
    ids.add(sheet.id);
    sheet.name = validSheetName(sheet.name) && sheetIndex(book, sheet.name) < 0 ? sheet.name : uniqueSheetName(book, sheet.name);
    sheet.size ??= {rows: 1, cols: 1};
    sheet.size.rows = Math.min(Math.max(sheet.size.rows | 0, 1), limits.maxRows);
    sheet.size.cols = Math.min(Math.max(sheet.size.cols | 0, 1), limits.maxCols);
    for (const key of Object.keys(sheet.cells)) {
      const address = parseAddress(key);
      if (!address || address.row >= limits.maxRows || address.col >= limits.maxCols) throw Error("Érvénytelen cellacím: " + key);
      sheet.size.rows = Math.max(sheet.size.rows, address.row + 1);
      sheet.size.cols = Math.max(sheet.size.cols, address.col + 1);
    }
    book.sheets.push(sheet);
  }
  return attachSheets(book);
}

// A munkalap munkapéldánya: `sheet` azonosító vagy név (ismeretlennél az első munkalap).
export function decodeTable(text, sheet = null) {
  const book = decodeWorkbook(text);
  return book.sheets[activeIndex(book, sheet)];
}

// Munkalap hozzáadása egy másik munkafüzet munkalapjából (a stílusai a közösek közé kerülnek, a cellák indexe átszámozódik).
export function appendSheet(book, source, name = source.name, at = book.sheets.length) {
  const map = new Map();
  const cells = {};
  for (const [key, cell] of Object.entries(source.cells)) {
    const copy = {...cell};
    if (copy.s) {
      if (!map.has(copy.s)) map.set(copy.s, styleIndex(book, source.styles?.[copy.s] ?? {}));
      if (map.get(copy.s)) copy.s = map.get(copy.s); else delete copy.s;
    }
    cells[key] = copy;
  }
  const sheet = {id: newSheetID(), name: uniqueSheetName(book, name), size: {...source.size}, cells};
  for (const key of ["cols", "rows", "header"]) if (source[key]) sheet[key] = JSON.parse(JSON.stringify(source[key]));
  if (source.grid != null) sheet.grid = source.grid;
  book.sheets.splice(at, 0, attachSheet(book, sheet));
  return sheet;
}

// A munkafüzet szövege (a munkalap munkapéldányából is: a `book` hozzáférőn át).
export const encodeWorkbook = docOrBook => encodeTable(docOrBook.book ?? docOrBook);

// Kulcsok rendezve, mint a Swift JSONEncoder .sortedKeys: a fájl tartalma így mindkét oldalon azonos alakú.
// A munkalap munkapéldányának nem felsorolható mezői (`styles`, `book`) kimaradnak.
export function encodeTable(doc) {
  const sorted = value => Array.isArray(value) ? value.map(sorted)
    : value && typeof value === "object" ? Object.fromEntries(Object.keys(value).sort().map(key => [key, sorted(value[key])])) : value;
  return JSON.stringify(sorted(doc));
}

export const styleOf = (doc, cell) => doc.styles[cell?.s ?? 0] ?? {};

// Stílus indexe; ha még nincs ilyen, hozzáadja. Az üres mezők nem számítanak.
export function styleIndex(doc, style) {
  const clean = cleanStyle(style);
  const key = encodeTable(clean);
  if (key === "{}") return 0;
  const index = doc.styles.findIndex(existing => encodeTable(cleanStyle(existing)) === key);
  if (index >= 0) return index;
  doc.styles.push(clean);
  return doc.styles.length - 1;
}

export function cleanStyle(style) {
  const result = {};
  for (const [key, value] of Object.entries(style ?? {})) {
    if (value == null || value === false || value === 0 && ["b", "i", "u", "o"].includes(key)) continue;
    if (key === "border") {
      const border = Object.fromEntries(Object.entries(value).filter(([, line]) => line && line.w > 0));
      if (Object.keys(border).length) result.border = border;
      continue;
    }
    result[key] = ["b", "i", "u", "o"].includes(key) ? 1 : value;
  }
  return result;
}

export function setCell(doc, name, cell) {
  const empty = !cell || (cell.v == null && cell.f == null && !(cell.s > 0) && cell.fx == null);
  if (empty) delete doc.cells[name];
  else {
    const clean = {};
    for (const key of ["f", "fx", "s", "v"]) if (cell[key] != null && !(key === "s" && cell[key] === 0)) clean[key] = cell[key];
    doc.cells[name] = clean;
  }
}
