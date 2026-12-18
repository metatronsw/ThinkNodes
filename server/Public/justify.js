// Sorkizárás SVG-ben: a `data-justify` sorok (tspan) a szóközök tágításával érik el a kért szélességet.
// A `textLength`/`lengthAdjust="spacing"` a betűk közé osztaná szét a helyet (betűritkítás), a CSS `word-spacing`-et pedig
// a Safari SVG-szövegen nem alkalmazza. Ezért a sor `dx` listát kap: minden szóköz utáni betű ennyivel kerül jobbra
// (a lista betűnként egy értéket tartalmaz, a beágyazott tspan-ek betűire is érvényes).
// A szélességet a böngésző méri, így félkövér, dőlt és kódrészlet mellett is pontos.
// A mérés (getComputedTextLength) kényszerített elrendezés, ezért:
// - egy sor csak akkor kerül sorra, ha a tartalma, kért szélessége vagy betűje változott (a doboz mozgatása nem mér);
// - az azonos tartalmú sor természetes hosszát megjegyezzük (körbefuttatásnál a sorok nagy része változatlan marad);
// - a többit egy körben mérjük: előbb minden érintett sorról lekerül az eltolás, aztán jön az összes mérés, végül az
//   összes írás – így a böngésző egyszer rendez, nem soronként.
let fontEpoch = 0;
const lengths = new Map();
// A Safari SVG-szövegének getComputedTextLength-je (és a text-anchor) a betűpárok szűkítése (kerning) nélküli hossz, a
// betűk viszont szűkítve rajzolódnak: a NAGYBETŰS sorban 1–3 képpont eltérés. Ott a sor hossza a kirajzolt első és
// utolsó betű helyéből (2026-12-18).
const webkit = /^Apple/.test(globalThis.navigator?.vendor ?? "");
function drawnLength(row) {
  if (!webkit) return row.getComputedTextLength?.() ?? 0;
  const count = row.getNumberOfChars?.() ?? 0;
  if (!count) return 0;
  try { return row.getEndPositionOfChar(count - 1).x - row.getStartPositionOfChar(0).x; }
  catch { return row.getComputedTextLength?.() ?? 0; }
}
globalThis.document?.fonts?.addEventListener?.("loadingdone", () => { fontEpoch += 1; lengths.clear(); widths.clear(); });

export function justifyRows(root) {
  const pending = [];
  for (const row of root?.querySelectorAll?.("[data-justify], [data-justified]") ?? []) {
    if (!row.hasAttribute("data-justify")) {
      // A sor már nem sorkizárt (kikapcsolták, vagy bekezdés utolsó sora lett): a korábbi eltolás megszűnik.
      row.removeAttribute("dx");
      row.removeAttribute("data-justified");
      row.__justified = undefined;
      continue;
    }
    const target = Number(row.getAttribute("data-justify"));
    // A szerkesztő a sor kulcsát maga adja (data-justify-key), így a megjegyzett pontos hosszt rajzoláskor is megtalálja.
    const content = row.getAttribute("data-justify-key") ?? [row.getAttribute("font-size"), row.getAttribute("font-weight"),
      row.parentNode?.getAttribute?.("font-family"), row.innerHTML].join("|");
    const key = fontEpoch + "|" + target + "|" + content;
    if (row.__justified === key) continue;
    row.__justified = key;
    row.setAttribute("data-justified", "");
    const text = row.textContent;
    const gaps = (text.match(/ /g) ?? []).length;
    const known = lengths.get(content);
    if (known === undefined || !(target > 0) || !gaps) row.removeAttribute("dx");
    if (target > 0 && gaps) pending.push({row, target, text, gaps, content, known, cached: known !== undefined});
  }
  for (const item of pending) {
    if (item.known !== undefined) continue;
    item.known = drawnLength(item.row);
    // Nem megjelenített (pl. rejtett) vásznon 0 a mért hossz: ilyenkor balra zárt marad, és a következő rajzoláskor újra mér.
    if (item.known > 0) {
      if (lengths.size > 4000) lengths.clear();
      lengths.set(item.content, item.known);
    } else item.row.__justified = undefined;
  }
  const fresh = [];
  for (const item of pending) {
    const {row, target, text, gaps, known} = item;
    const shifts = known > 0 && known < target ? shiftList(text, (target - known) / gaps) : null;
    if (webkit && shifts !== null && !item.cached) fresh.push(item);
    if (row.getAttribute("dx") === shifts) continue;
    if (shifts === null) row.removeAttribute("dx"); else row.setAttribute("dx", shifts);
  }
  // Safari: a szóköz utáni eltolás megszakítja a szóköz körüli betűpárok szűkítését, így a kész sor hosszabb a mértnél.
  // Egy második méréssel a sor a kért szélességre kerül; a megjegyzett hossz ezt a „szűkítés nélküli” hosszt tartja.
  for (const item of fresh) {
    const error = drawnLength(item.row) - item.target;
    if (!(Math.abs(error) > 0.05)) continue;
    const natural = item.known + error;
    lengths.set(item.content, natural);
    if (natural > 0 && natural < item.target) item.row.setAttribute("dx", shiftList(item.text, (item.target - natural) / item.gaps));
  }
}

// A `dx` lista: minden szóköz utáni betű `extra` képponttal kerül jobbra.
function shiftList(text, extra) {
  const value = Math.round(extra * 100) / 100;
  let shifts = "";
  for (let i = 0; i < text.length; i++) shifts += (i ? " " : "") + (i && text[i - 1] === " " ? value : 0);
  return shifts;
}

// Sorkizárás a szerkesztőben, rajzolás előtt: a `dx` lista már a virtuális DOM-ban a sorra kerül, így a szöveg rögtön a
// végleges alakjában jelenik meg (a kirajzolás utáni mérés és visszaírás húzás közben, amikor a körbefuttatott sorok
// képkockánként változnak, minden képkockában második szövegelrendezés volt). A sor természetes hossza: ha a sort
// (`key`) a justifyRows már megmérte, a pontos érték; különben vászon-szövegmérés (futásonként megjegyezve), ami a
// Safari SVG-szövegétől néhány képponttal eltérhet – nyugalomban a justifyRows pontosítja.
// `run`: {text, weight, family}, `size` képpontban.
let pen;
const widths = new Map();
// A sor természetes (szűkített) szélessége vászon-szövegméréssel, futásonként megjegyezve; nincs vászon: undefined.
export function naturalWidth({text, weight, family}, size) {
  pen ??= globalThis.document?.createElement?.("canvas")?.getContext?.("2d") ?? null;
  if (!pen) return undefined;
  const font = weight + " " + size + "px " + family, known = fontEpoch + "|" + font + "|" + text;
  let natural = widths.get(known);
  if (natural === undefined) {
    pen.font = font;
    natural = pen.measureText(text).width;
    if (widths.size > 20000) widths.clear();
    widths.set(known, natural);
  }
  return natural;
}
// Safariban a középre / jobbra zárt SVG-sor eltolása (drawnLength): a text-anchor a szűkítés nélküli hosszal számol, a
// betűk szűkítve rajzolódnak, ezért a sor a szűkítés felével (jobbra zárva az egészével) balra csúszna. A szűkítés mértéke
// vászon-szövegméréssel: a betűnkénti szélességek összege és az egész sor szélessége közti különbség (a kis betűméretű
// SVG-szöveg a Safariban szélesebb, mint a vásznon, de a szűkítés ugyanannyi; 13 px-en ~0,2 px eltérés). Más böngészőben 0.
export function kerningShift(run, size, anchor) {
  if (!webkit || anchor === "start" || !run.text) return 0;
  const whole = naturalWidth(run, size);
  if (!(whole > 0)) return 0;
  const key = "Δ|" + fontEpoch + "|" + run.weight + " " + size + "px " + run.family + "|" + run.text;
  let delta = widths.get(key);
  if (delta === undefined) {
    let letters = 0;
    for (const letter of run.text) letters += naturalWidth({...run, text: letter}, size);
    delta = letters - whole;   // negatív is lehet: a Chalkboardban a kirajzolt sor hosszabb (betűkapcsolás)
    widths.set(key, delta);
  }
  return anchor === "end" ? delta : delta / 2;
}
export function justifyShifts(run, size, target, key) {
  if (!(target > 0)) return undefined;
  let natural = naturalWidth(run, size);
  if (natural === undefined) return undefined;
  const {text} = run;
  natural = lengths.get(key) ?? natural;
  const gaps = (text.match(/ /g) ?? []).length;
  return gaps && natural > 0 && natural < target ? shiftList(text, (target - natural) / gaps) : undefined;
}
