// CSV közös görgetése (szerkesztő és megtekintő). A sima olvasó nézet (table.node-csv) sorai alacsonyabbak, mint a
// táblázatnézeté (cellaszerkesztés, illesztett nézet), így ugyanaz a képpont más sort mutatna. A megosztott és a mentett
// függőleges helyzet ezért a táblázatnézet képpontjaiban megy: fájlsor × sormagasság + a görgető belső térköze. Az olvasó
// nézet a saját soraira számolja át – a sorok a fájlbeli sorszámuk (`data-row`) szerint, ennek hiányában a sorrendjük
// szerint. Más tartalomnál (szövegfájl, táblázat) a képpont változatlanul megy.

// table-view.js defaultRowHeight; app.css .tn-table-scroll felső belső térköze.
const rowHeight = 24, scrollPad = 8;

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
  const rows = readerRows(note);
  if (!rows?.length) return y;
  const target = Math.max(0, y - scrollPad) / rowHeight, line = Math.floor(target);
  const found = rows.find(item => item.line >= line) ?? rows.at(-1);
  const box = rowBox(note, found.row);
  return Math.max(0, Math.round(box.top + (found.line === line ? (target - line) * box.height : 0)));
}

/// Az olvasó nézet görgetési értékéből a közös (táblázatnézet-) helyzet.
export function csvFromReader(note, y) {
  const rows = readerRows(note);
  if (!rows?.length) return y;
  let found = rows[0], box = rowBox(note, found.row);
  for (const item of rows) { const next = rowBox(note, item.row); if (next.top > y) break; found = item; box = next; }
  return Math.round((found.line + Math.min(1, Math.max(0, (y - box.top) / (box.height || 1)))) * rowHeight + scrollPad);
}
