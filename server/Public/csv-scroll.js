// CSV közös görgetése (szerkesztő és megtekintő). A sima olvasó nézet (table.node-csv) sorai alacsonyabbak, mint a
// táblázatnézeté (cellaszerkesztés, illesztett nézet), így ugyanaz a képpont más sort mutatna. A megosztott és a mentett
// függőleges helyzet ezért a táblázatnézet képpontjaiban megy: fájlsor × sormagasság + a görgető belső térköze. Az olvasó
// nézet a saját soraira számolja át – a sorok a fájlbeli sorszámuk (`data-row`) szerint, ennek hiányában a sorrendjük
// szerint. Más tartalomnál (szövegfájl, táblázat) a képpont változatlanul megy.

// table-view.js defaultRowHeight; app.css .tn-table-scroll felső belső térköze (2026-12-08 óta nincs: 0).
const rowHeight = 24, scrollPad = 0;

// Nagy CSV (2026-12-07, docs/csv-lathato-sorok-plan.md): az olvasó nézet csak a látható sorokat rajzolja ki
// (`table.node-csv[data-virtual]`), a többit kitöltő sorok tartják. A sorok egyforma magasak, így a helyük számolható:
// a táblán a megjelenített sorok fájlbeli sorszáma (`__csvLines`, elöl a fejléc) és a sorok távolsága (`__csvPitch`).
function virtualRows(note) {
  const table = note?.querySelector?.(":scope > table.node-csv[data-virtual], :scope > * > table.node-csv[data-virtual]");
  const lines = table?.__csvLines, pitch = table?.__csvPitch;
  if (!lines?.length || !(pitch > 0)) return null;
  const head = table.tHead?.rows[0];
  if (!head) return null;
  return {lines, pitch, top: rowBox(note, head).top};
}
// Az első sor, amelynek fájlbeli sorszáma legalább `line` (bináris kereséssel).
function lowerBound(lines, line) {
  let low = 0, high = lines.length;
  while (low < high) { const mid = (low + high) >> 1; if (lines[mid] < line) low = mid + 1; else high = mid; }
  return low;
}
/// A görgető tetején álló megjelenített sor (a fejléc 0, az első adatsor 1) a virtuális CSV-nézetben; más tartalomnál null.
export function csvTopRow(note) {
  const rows = virtualRows(note);
  return rows ? Math.max(0, Math.floor((note.scrollTop - rows.top) / rows.pitch)) : null;
}

function readerRows(note) {
  if (!note?.querySelector?.(":scope > table.node-csv, :scope > * > table.node-csv")) return null;
  return [...note.querySelectorAll("table.node-csv tr")].map((row, index) => ({row, line: row.dataset.row != null ? +row.dataset.row : index}));
}

function rowBox(note, row) {
  const frame = note.getBoundingClientRect(), scale = frame.height / (note.offsetHeight || frame.height) || 1, box = row.getBoundingClientRect();
  return {top: (box.top - frame.top) / scale + note.scrollTop, height: box.height / scale};
}

/// A közös (táblázatnézet-) helyzetből az olvasó nézet görgetési értéke.
export function csvToReader(note, y) {
  const virtual = virtualRows(note);
  if (virtual) {
    const target = Math.max(0, y - scrollPad) / rowHeight, line = Math.floor(target);
    const index = Math.min(lowerBound(virtual.lines, line), virtual.lines.length - 1);
    return Math.max(0, Math.round(virtual.top + index * virtual.pitch + (virtual.lines[index] === line ? (target - line) * virtual.pitch : 0)));
  }
  const rows = readerRows(note);
  if (!rows?.length) return y;
  const target = Math.max(0, y - scrollPad) / rowHeight, line = Math.floor(target);
  const found = rows.find(item => item.line >= line) ?? rows.at(-1);
  const box = rowBox(note, found.row);
  return Math.max(0, Math.round(box.top + (found.line === line ? (target - line) * box.height : 0)));
}

/// Az olvasó nézet görgetési értékéből a közös (táblázatnézet-) helyzet.
export function csvFromReader(note, y) {
  const virtual = virtualRows(note);
  if (virtual) {
    const at = Math.max(0, (y - virtual.top) / virtual.pitch), index = Math.min(Math.floor(at), virtual.lines.length - 1);
    return Math.round((virtual.lines[index] + Math.min(1, Math.max(0, at - index))) * rowHeight + scrollPad);
  }
  const rows = readerRows(note);
  if (!rows?.length) return y;
  let found = rows[0], box = rowBox(note, found.row);
  for (const item of rows) { const next = rowBox(note, item.row); if (next.top > y) break; found = item; box = next; }
  return Math.round((found.line + Math.min(1, Math.max(0, (y - box.top) / (box.height || 1)))) * rowHeight + scrollPad);
}
