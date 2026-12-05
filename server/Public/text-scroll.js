// Szövegfájl, kód és markdown-forrás közös görgetése és helye (szerkesztő). A sorok magassága böngészőnként eltérhet
// (pl. a Safari „legkisebb betűméret” beállítása a kis betűt nagyobbra veszi), így ugyanaz a képpont más sort mutatna.
// A megosztott és a mentett függőleges helyzet, valamint a dobozba kötött vonalvég (`@x,y` horgony) ezért a forrássorok
// szerint megy: a szöveg teteje + (forrássor + a soron belüli arány) × a CSS szerinti sormagasság (app.css .node-code,
// .node-plain: 0,92 em × 1,4; jegyzetfüzet témában 1 em). Hosszú, több sorba törő forrássornál az arány a sor teljes
// magasságán belül számít. A sorok helyét a böngésző méri (Range), és tartalmanként, szélességenként gyorsítótárazza.
// Más tartalomnál (CSV: csv-scroll.js, passzív .web kép) a képpont változatlanul megy.

const lineHeight = 1.4, maxLines = 20000;
const layouts = new WeakMap();

function textPre(note) {
  // A formázott nézet betűjével szerkesztett markdown (.md-styled) a formázott nézethez hasonlóan képpontban megy.
  return note?.querySelector?.(":scope > pre.node-code, :scope > pre.node-plain:not(.md-styled)") ?? null;
}

function layout(note) {
  const pre = textPre(note);
  if (!pre) return null;
  const text = pre.textContent, size = getComputedStyle(pre).fontSize;
  const key = text.length + "|" + note.clientWidth + "|" + size + "|" + note.style.fontSize;
  const known = layouts.get(note);
  if (known?.key === key && known.text === text) return known;
  const starts = [0];
  for (let i = text.indexOf("\n"); i >= 0 && i + 1 < text.length && starts.length < maxLines; i = text.indexOf("\n", i + 1)) starts.push(i + 1);
  // A forrássorok eleje szövegcsomópontként (a színezett kód sok <span>-ból áll).
  const walker = document.createTreeWalker(pre, NodeFilter.SHOW_TEXT), places = [];
  let node, base = 0, line = 0;
  while ((node = walker.nextNode()) && line < starts.length) {
    const length = node.data.length;
    while (line < starts.length && starts[line] < base + length) places.push([node, starts[line++] - base]);
    base += length;
  }
  const frame = note.getBoundingClientRect(), scale = frame.height / (note.offsetHeight || frame.height) || 1;
  const range = document.createRange(), at = top => (top - frame.top) / scale + note.scrollTop;
  const tops = places.map(([node, offset]) => {
    range.setStart(node, offset);
    range.setEnd(node, Math.min(node.data.length, offset + 1));
    // Safari a sor elején a sortörés utánra két téglalapot ad: egy nulla szélességűt az előző sor végén, és a
    // valódit – a sor helye az utolsó, szélességgel bíró téglalap.
    const rects = [...range.getClientRects()], rect = rects.findLast(r => r.width > 0) ?? rects.findLast(r => r.height > 0);
    return rect ? at(rect.top) : NaN;
  });
  const preRect = pre.getBoundingClientRect(), start = at(preRect.top), end = at(preRect.bottom);
  // Mérhetetlen sor (pl. üres sor egyes böngészőkben): a szomszédok közé osztva.
  for (let i = 0; i < tops.length; i++) {
    if (Number.isFinite(tops[i])) continue;
    let j = i;
    while (j < tops.length && !Number.isFinite(tops[j])) j++;
    const from = i ? tops[i - 1] : start, to = j < tops.length ? tops[j] : end;
    for (let k = i; k < j; k++) tops[k] = from + (to - from) * (k - i + 1) / (j - i + 1);
    i = j;
  }
  // A mért hely a betű doboza (a sorban a betűmérettől függően máshol ül): a sor dobozához igazítva, az első sor
  // teteje a szöveg (pre) teteje – ez böngészőtől független (a görgető belső térköze).
  const shift = Number.isFinite(tops[0]) ? tops[0] - start : 0;
  for (let i = 0; i < tops.length; i++) tops[i] -= shift;
  const em = parseFloat(note.style.fontSize) || parseFloat(getComputedStyle(note).fontSize) || 13;
  const result = {key, text, tops, end, unit: em * (note.closest(".paper-notebook") ? 1 : .92) * lineHeight};
  layouts.set(note, result);
  return result;
}

/// A doboz görgethető elemének függőleges képpontjából (a tartalomban) a közös, sorokhoz kötött helyzet.
export function textFromReader(note, y) {
  const known = layout(note);
  if (!known?.tops.length) return y;
  const {tops, end, unit} = known, first = tops[0];
  if (y <= first) return y;
  if (y >= end) return first + tops.length * unit + (y - end);
  let low = 0, high = tops.length - 1;
  while (low < high) { const middle = (low + high + 1) >> 1; if (tops[middle] <= y) low = middle; else high = middle - 1; }
  const next = low + 1 < tops.length ? tops[low + 1] : end;
  return first + (low + Math.min(1, Math.max(0, (y - tops[low]) / ((next - tops[low]) || 1)))) * unit;
}

/// A közös, sorokhoz kötött helyzetből a doboz görgethető elemének függőleges képpontja (ebben a böngészőben).
export function textToReader(note, y) {
  const known = layout(note);
  if (!known?.tops.length) return y;
  const {tops, end, unit} = known, first = tops[0];
  if (y <= first) return y;
  const position = (y - first) / unit, line = Math.floor(position);
  if (line >= tops.length) return end + (y - first - tops.length * unit);
  const next = line + 1 < tops.length ? tops[line + 1] : end;
  return tops[line] + (position - line) * (next - tops[line]);
}
