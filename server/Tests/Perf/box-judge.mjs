// Egy doboz mérésének értékelése (chrome-doboz-szoveg.mjs, safari-doboz-szoveg.py közös szabálya): egy sor doboz, a hibák jelölve.
// Parancssorból: node Tests/Perf/box-judge.mjs MAPPA – a safari-doboz-szoveg.py mentett képei és feljegyzése (meres.json).
// `limits`: a kijelölt kép megengedett eltérése a nyugalmitól (%, az élsimítás miatt nem 0).
import {decode, compare, rowShift} from "./png-compare.mjs";
import {readFileSync} from "node:fs";
import {pathToFileURL} from "node:url";

export function judge(id, {frames, leaving = [], chosen, editing, selected, edited, after}, limit = 3) {
  const faults = [];
  // Elcsúszás: a szöveg egyik sora sem mozdulhat egynél több eszközképpontot (Retina kijelzőn fél képpont).
  // Táblázat szerkesztésekor a kijelölt cella kerete és színe is különbség: ott csak a nagyobb eltérés számít elcsúszásnak.
  const grid = /^(csv|table)/.test(id);
  for (const [name, {row, differing}] of Object.entries({kijelölve: selected, szerkesztve: edited, "kijelölés után": after}))
    if (!(grid && name === "szerkesztve" && differing < 3) && Math.max(Math.abs(row.x), Math.abs(row.y)) > 1) faults.push(`${name} elcsúszó sor: ${row.x}, ${row.y} (y = ${row.at})`);
  // A próba csak akkor ér valamit, ha a kattintás valóban kijelölte, a dupla kattintás megnyitotta a dobozt.
  if (!chosen.selected) faults.push("a doboz nem lett kijelölve");
  // A legnagyobb táblázatnál (1000 sor) hosszabb CSV a dobozon nem szerkeszthető, csak külön ablakban.
  if (!editing.editing && id !== "csv-huge") faults.push("a doboz nem nyílt meg szerkesztésre");
  const last = frames.at(-1) ?? {};
  // Villanás: nincs kép, és az élő tartalom még nem a végleges (üres, más magas, máshol áll vagy még színezetlen).
  const flash = frames.filter((f, i) => i < frames.length - 1 && !f.image && (!f.live || f.chars !== last.chars || f.height !== last.height || f.top !== last.top || f.spans !== last.spans));
  if (last.live && flash.length) faults.push("villan (" + flash.map(f => f.t + " ms: " + (f.live ? `${f.chars} jel, ${f.height} px, görgetés ${f.top}, ${f.spans} elem` : "üres")).join("; ") + ")");
  // Visszafelé: a kijelölés végén a nyugalmi kép betöltéséig sem lehet üres a doboz.
  const empty = leaving.filter((f, i) => i < leaving.length - 1 && !f.live && !f.image);
  if (last.live && empty.length) faults.push("a kijelölés végén üres (" + empty.map(f => f.t + " ms").join(", ") + ")");
  if (frames.some(f => f.both)) faults.push("a kép és az élő tartalom egyszerre látszik");
  // Egy irányban egy sáv (tördelés nélkül vízszintes is lehet).
  const doubled = bars => new Set(bars.map(b => b.cls)).size !== bars.length || bars.length > 1 && !bars.every(b => /^own-[xy]$/.test(b.cls));
  if (doubled(chosen.bars)) faults.push("több görgetősáv: " + chosen.bars.map(b => b.cls).join(" + "));
  if (doubled(editing.bars)) faults.push("szerkesztve több görgetősáv: " + editing.bars.map(b => b.cls).join(" + "));
  // Egyetlen eszközképpontnyi (Retina kijelzőn fél képpont) eltolás szemmel nem látszik: ott az eltolt kép eltérése számít.
  if ((Math.max(...selected.shift.map(Math.abs)) <= 1 ? selected.left : selected.differing) > limit) faults.push("kijelölve más kép");
  if (after.differing > limit) faults.push("kijelölés után más kép");
  const show = c => `${String(c.differing).padStart(5)}% [${c.row.x},${c.row.y}]${c.shift.some(Boolean) ? ` (eltolva ${c.shift} → ${c.left}%)` : ""}`;
  console.log(`${faults.length ? "✘" : "✔"} ${id.padEnd(14)} kijelölve ${show(selected)}  szerkesztve ${show(edited)}  újra passzív ${show(after)}${faults.length ? "\n    " + faults.join("\n    ") : ""}`);
  return faults.length;
}

export const measure = (first, second) => ({...compare(first, second), row: rowShift(first, second)});

// A kép egy téglalapja (CSS-képpontban; `scale`: eszközképpont / CSS-képpont).
function cut(image, {x, y, width, height}, scale) {
  const [l, t, w, h] = [x, y, width, height].map(v => Math.round(v * scale)), gray = new Uint8Array(w * h), data = new Uint8Array(w * h * image.channels);
  for (let row = 0; row < h; row++) {
    const from = (t + row) * image.width + l;
    gray.set(image.gray.subarray(from, from + w), row * w);
    data.set(image.data.subarray(from * image.channels, (from + w) * image.channels), row * w * image.channels);
  }
  return {width: w, height: h, gray, data, channels: image.channels};
}

if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  const dir = process.argv[2];
  let failed = 0;
  for (const {id, rect, inner, ...rest} of JSON.parse(readFileSync(dir + "/meres.json", "utf8"))) {
    const [passive, chosen, edited, after] = ["1-passziv", "2-kijelolt", "3-szerkesztett", "4-ujra-passziv"].map(name => { const image = decode(readFileSync(`${dir}/${id}-${name}.png`)); return cut(image, rect, image.width / inner); });
    failed += judge(id, {...rest, selected: measure(passive, chosen), edited: measure(chosen, edited), after: measure(passive, after)});
  }
  console.log(failed ? `\n${failed} eltérés` : "\nMinden doboz egyezik.");
  process.exit(failed ? 1 : 0);
}
