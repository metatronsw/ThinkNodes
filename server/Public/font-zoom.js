// A böngésző „legkisebb betűméret” beállítása ellen (Safari: Beállítások → Haladó → „Soha ne használjon N-nél kisebb
// betűméretet”; döntés: 2026-12-08). A beállítás a HTML-szöveget felnagyítja (pl. a táblázat 11,7 px-es betűjét 14 px-re),
// a szerver nyugalmi képét (SVG-kép) nem: kijelöléskor a táblázat „elugrott”. A minimum a CSS `zoom`-mal nagyított
// betűméretre vonatkozik, a transzformra nem: a táblázat- és szövegfájl-doboz HTML-rétege `zoom: F`-et kap és `scale(1 / F)`-fel
// visszakicsinyedik, így a betű a megadott méretű marad (editor.js htmlFrame `zoom`).
//
// A régi WebKit-zoom mellékhatása: a nagyított rétegen belüli elemek getBoundingClientRect-je a zoom nélküli egységben
// jön (a valódi hely / F); a `clientRect` ezt visszaszorozza. A szabványos zoomot követő böngészőben (Chrome) nincs
// eltérés. Ahol a mérés csak arányt számol (két téglalap különbsége / a saját méret), a hiba kiesik.

function measure() {
  if (typeof document === "undefined" || !document.body || typeof getComputedStyle !== "function") return {zoom: 1, factor: 1, minimum: 0};
  const probe = document.createElement("div");
  probe.style.cssText = "position:absolute;left:-9999px;top:0;visibility:hidden;font-size:1px;width:100px;height:1px";
  document.body.append(probe);
  const minimum = parseFloat(getComputedStyle(probe).fontSize) || 0;
  // A legkisebb használt betű ~9 px (a táblázat „… további N sor” felirata): ennél kisebb minimum nem változtat semmin.
  const zoom = minimum > 9 ? Math.ceil(minimum / 9) : 1;
  let factor = 1;
  if (zoom > 1) {
    probe.style.zoom = String(zoom);
    const width = probe.getBoundingClientRect().width;
    // Szabványos zoom: a téglalap a valódi (nagyított) méret; régi WebKit: a zoom nélküli.
    if (Math.abs(width - 100) < Math.abs(width - 100 * zoom)) factor = zoom;
  }
  probe.remove();
  return {zoom, factor, minimum};
}

const measured = measure();
/// A táblázat- és szövegfájl-doboz HTML-rétegének nagyítása (1: nincs szükség rá; 2026-12-08: a szöveg-, kód- és .md fájlra is).
export const fontZoom = measured.zoom;
/// A böngésző legkisebb betűmérete (0: nincs beállítva). A Safari a vászon SVG-szövegét (a sima doboz szövegét) is legalább
/// ekkorára rajzolja: kisebb betűméreten a szöveg nagyobb lenne, mint amivel a szerkesztő számol, és kifutna a dobozból; a
/// doboz szövege ezért felnagyítva rajzolódik és visszakicsinyedik (editor.js renderNode `up`). Próbához kikényszeríthető:
/// localStorage `tnPerf` = {"minFont": 14} (a fej nélküli böngészőben a beállítás nem állítható).
const forcedMinimum = (() => { try { return Number(JSON.parse(localStorage.getItem("tnPerf") ?? "{}")?.minFont) || 0; } catch { return 0; } })();
export const browserMinimumFont = forcedMinimum || (measured.minimum > 9 ? measured.minimum : 0);
const rectFactor = measured.factor;

// A rendszerbetű (SF Pro) rajza és betűköze a mérettől függ: a nagyított rétegben a nagyobb betűé jönne, és a visszakicsinyített
// szöveg vékonyabb és szűkebb volna a nyugalmi képnél (más tördelés, kijelöléskor elmozduló szavak). A rajzot az `opsz`
// tengely adja vissza (17…28), a maradék betűközt ez a táblázat: méret → ezred-em (Safariban mérve, 2026-12-17: a `size`
// méretű szöveg szélessége mínusz a kétszeres méretűé, `size` opsz-értékével).
const spacing = [[9, 43], [10, 34.1], [11, 17.6], [11.7, 2.9], [12, -2.9], [13, -14.1], [14, -24.4], [15, -28.8], [16, -32.2], [17, -36.7], [18, -34.6],
  [20, -31.7], [22, -20], [24, -4.4], [26, 2], [28, 8.3], [32, 9.3]];
function letterFix(size) {
  const next = spacing.findIndex(([known]) => known >= size);
  if (next < 0) return spacing.at(-1)[1];
  if (!next) return spacing[0][1];
  const [[a, from], [b, to]] = [spacing[next - 1], spacing[next]];
  return from + (to - from) * (size - a) / (b - a);
}
/// Egy doboz minden szövegméretének betűköze (`--ls…`) és rajza (`--opsz…`) a nagyított rétegben, CSS-változóként (app.css
/// `--ls`): alap, táblázat (.9em), címsorok. Nagyítás nélkül nincs.
export const letterFixes = size => fontZoom > 1 ? Object.fromEntries([["", 1], ["-table", .9], ...[2, 1.5, 1.25, 1, .875, .85].map((scale, index) => ["-h" + (index + 1), scale])]
  .flatMap(([name, scale]) => [["--ls" + name, (letterFix(size * scale) / 1000).toFixed(4) + "em"],
    ["--opsz" + name, '"opsz" ' + Math.min(28, Math.max(17, size * scale))]])) : null;

/// getBoundingClientRect a valódi képernyő-képpontokban akkor is, ha az elem a nagyított rétegben áll.
export function clientRect(element) {
  const rect = element.getBoundingClientRect();
  if (rectFactor === 1 || !element.closest?.("[data-font-zoom]")) return rect;
  return new DOMRect(rect.x * rectFactor, rect.y * rectFactor, rect.width * rectFactor, rect.height * rectFactor);
}
