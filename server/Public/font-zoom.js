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
  if (typeof document === "undefined" || !document.body || typeof getComputedStyle !== "function") return {zoom: 1, factor: 1};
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
  return {zoom, factor};
}

const measured = measure();
/// A táblázat- és szövegfájl-doboz HTML-rétegének nagyítása (1: nincs szükség rá; 2026-12-08: a szöveg-, kód- és .md fájlra is).
export const fontZoom = measured.zoom;
const rectFactor = measured.factor;

/// getBoundingClientRect a valódi képernyő-képpontokban akkor is, ha az elem a nagyított rétegben áll.
export function clientRect(element) {
  const rect = element.getBoundingClientRect();
  if (rectFactor === 1 || !element.closest?.("[data-font-zoom]")) return rect;
  return new DOMRect(rect.x * rectFactor, rect.y * rectFactor, rect.width * rectFactor, rect.height * rectFactor);
}
