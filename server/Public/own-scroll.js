// Saját görgetés és görgetősáv a tartalomdobozokhoz (szöveg, kód, .md, CSV, táblázat).
// Miért nem a böngészőé: a Safari a görgethető elemet külön rétegen rajzolja, ott a betű vékonyabb, mint a nyugalmi képen, és a
// sávja sem a képé. Itt a tartalom `overflow: hidden` (nincs külön réteg), a görgőt a `wheelScroll` viszi, a sáv pedig ugyanaz a
// rajz, mint a nyugalmi képen (StaticBoxes.swift staticScrollbars): 11 px-es sáv, 7 px-es hüvelyk, legalább 50 px hosszú.
// Érintőképernyőn marad a böngésző görgetése (az ujjal húzást csak az tudja).
const track = 11, inset = 2, shortest = 50;
export const ownScroll = typeof matchMedia !== "function" || !matchMedia("(any-pointer: coarse)").matches;

const barsOf = note => note.parentElement?.querySelector?.(":scope > .note-bars");
// A hüvelyk hossza és helye egy irányban: {length: a sín, thumb, at}, vagy null, ha nincs mit görgetni.
function measure(note, vertical) {
  const room = vertical ? note.clientHeight : note.clientWidth, total = vertical ? note.scrollHeight : note.scrollWidth;
  if (total <= room || room <= 30) return null;
  const thumb = Math.min(room, Math.max(shortest, room * room / total)), at = vertical ? note.scrollTop : note.scrollLeft;
  return {length: room, thumb, at: (room - thumb) * Math.min(1, Math.max(0, at / (total - room)))};
}

/// A sáv a görgetés mostani helyén.
export function placeBars(note) {
  const bars = barsOf(note);
  if (!bars) return;
  for (const [name, vertical] of [["y", true], ["x", false]]) {
    let bar = bars.querySelector("." + name);
    const now = note.classList.contains("bar-" + name) ? measure(note, vertical) : null;
    if (!now) { bar?.remove(); continue; }
    if (!bar) { bar = document.createElement("i"); bar.className = name; bars.append(bar); }
    const start = (vertical ? note.offsetTop : note.offsetLeft) + now.at + inset, side = vertical ? note.offsetLeft + note.clientWidth : note.offsetTop + note.clientHeight;
    bar.style.cssText = (vertical ? `left:${side + inset}px;top:${start}px;width:${track - 2 * inset}px;height:` : `left:${start}px;top:${side + inset}px;height:${track - 2 * inset}px;width:`) + (now.thumb - 2 * inset) + "px";
  }
}

/// Kell-e sáv: előbb sáv nélkül tördelve, és ha a tartalom úgy nem fér el, a sáv elveszi a helyét (mint a böngészőé és a
/// nyugalmi képé). Biztosan hosszú tartalomnál (leütésenként) nem tördeljük újra a sáv nélküli szélességre.
export function syncScroll(note) {
  if (!note?.classList?.contains("own-scroll")) return;
  const marks = note.classList, table = !!note.querySelector(":scope > [data-table-editor], .tn-table-editor");
  if (table) { marks.remove("bar-x", "bar-y"); placeBars(note); return; }
  if (marks.contains("no-wrap") && note.querySelector(":scope > pre")) {
    // Tördelés nélkül a sáv nem rendezi át a tartalmat: a méretekből egyszerre megvan, melyik sáv kell (leütésenként is gyors).
    const size = (total, room, bar) => ({total: total > room ? total : 0, room: room + (marks.contains(bar) ? track : 0)});
    const wide = size(note.scrollWidth, note.clientWidth, "bar-y"), tall = size(note.scrollHeight, note.clientHeight, "bar-x");
    let y = tall.total > tall.room;
    const x = wide.total > wide.room - (y ? track : 0);
    if (x && !y) y = tall.total > tall.room - track;
    marks.toggle("bar-x", x);
    marks.toggle("bar-y", y);
  } else if (!(marks.contains("bar-y") && !marks.contains("bar-x") && note.scrollHeight > note.clientHeight * 1.5 && note.scrollWidth <= note.clientWidth)) {
    const top = note.scrollTop, left = note.scrollLeft, tall = () => note.scrollHeight > note.clientHeight, wide = () => note.scrollWidth > note.clientWidth;
    marks.remove("bar-x", "bar-y");
    marks.toggle("bar-y", tall());
    marks.toggle("bar-x", wide());
    if (!marks.contains("bar-y")) marks.toggle("bar-y", tall());
    if (note.scrollTop !== top) note.scrollTop = top;
    if (note.scrollLeft !== left) note.scrollLeft = left;
  }
  placeBars(note);
}

// A tartalom és a doboz mérete rajzolás előtt követve (betöltődő kép, átméretezés, gépelés).
const sizes = typeof ResizeObserver === "function" ? new ResizeObserver(entries => {
  for (const note of new Set(entries.map(entry => entry.target.closest(".own-scroll")))) if (note) syncScroll(note);
}) : null;
export function watchScroll(note) {
  if (!note?.classList?.contains("own-scroll")) return;
  if (!note.__ownScroll) { note.__ownScroll = true; note.addEventListener("scroll", () => placeBars(note)); sizes?.observe(note); }
  const body = note.firstElementChild;
  if (body && note.__ownBody !== body) { if (note.__ownBody) sizes?.unobserve(note.__ownBody); note.__ownBody = body; sizes?.observe(body); }
  syncScroll(note);
}

/// Görgő a saját görgetésű elemen; `scale`: a vászon nagyítása (a tartalom a képernyőn annyit mozdul, amennyit a görgő kér).
/// A belső, oldalra görgethető részt (széles táblázat, kódsor) a böngésző görgeti.
export function wheelScroll(event, note, scale = 1) {
  const sideways = Math.abs(event.deltaX) > Math.abs(event.deltaY);
  if (sideways) for (let el = event.target; el && el !== note; el = el.parentElement)
    if (el.scrollWidth > el.clientWidth && /auto|scroll/.test(getComputedStyle(el).overflowX)) return;
  event.preventDefault();
  const unit = event.deltaMode === 1 ? 16 : event.deltaMode ? note.clientHeight : 1;
  // A törtrész megmarad a következő eseményre (a böngésző fél képpontra kerekíti a helyet).
  const rest = note.__wheelRest ??= {x: 0, y: 0};
  for (const [axis, delta, key] of [["y", event.deltaY, "scrollTop"], ["x", event.deltaX, "scrollLeft"]]) {
    if (!delta) continue;
    const from = note[key], wanted = from + rest[axis] + delta * unit / scale;
    note[key] = wanted;
    const left = wanted - note[key];
    rest[axis] = Math.abs(left) < 1 ? left : 0;
  }
}

/// A sáv megfogása: `at` a mutató helye a látható tartalom elejétől (a doboz egységében). A hüvelyken megfogva a fogás helye
/// marad, a sínen a hüvelyk közepe ugrik a mutató alá. Eredmény: függvény, amely a mutató új helyére görget.
export function grabBar(note, vertical, at) {
  const now = measure(note, vertical);
  if (!now) return () => {};
  const hold = at >= now.at && at <= now.at + now.thumb ? at - now.at : now.thumb / 2;
  const scroll = place => {
    const size = measure(note, vertical);
    if (!size || size.length <= size.thumb) return;
    const share = Math.min(1, Math.max(0, (place - hold) / (size.length - size.thumb)));
    if (vertical) note.scrollTop = share * (note.scrollHeight - note.clientHeight); else note.scrollLeft = share * (note.scrollWidth - note.clientWidth);
  };
  scroll(at);
  return scroll;
}
