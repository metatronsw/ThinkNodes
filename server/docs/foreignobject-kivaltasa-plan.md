# A HTML-tartalom kiváltása a `foreignObject`-ből (terv, 2026-12-06)

## Helyzet

A szerkesztő (`Public/editor.js`) ma is `foreignObject`-be teszi azokat a dobozokat, amelyeknek a tartalma HTML:

| Hely (editor.js) | Mi van benne |
|---|---|
| `node-file-frame` (~6988, ~7407, ~7439) | szöveg-, kód-, CSV- és táblázatfájl, „Tartalom a dobozhoz” táblázat |
| `node-github` (~8069) | .md GitHub-nézet (`/api/text` HTML-je) |
| `web-plain-frame` (~8037) | passzív .web doboz szeletei és saját sávja |
| ~7654 | hang, YouTube |
| `box-edit`, `inline-edit`, `box-name-frame` (~6312, ~6673, ~6778) | szerkesztés közben a beviteli mező |

A Safari kerülőutak (BUGS: „A rajzoló”) mind ebből adódnak:
- a `getBoundingClientRect` nem követi a vászon nagyítását,
- a találatvizsgálat görgetett dobozban téves,
- a pozicionált elemeket rossz helyre rajzolja,
- a `foreignObject`-en kívülre eső rész nem látszik és nem kattintható,
- a CSS `transform` / `zoom` belül nem működik.

Ezek miatt van saját görgetősáv (`scrollbar-drag.js`), cellakeresés kattintási helyből (`clickedCell`) és a „Tartalom a dobozhoz” SVG-szintű `scale()`-je.

## Cél

Nyugalomban és kijelölve minden doboz tiszta SVG (vagy egy, a vászon fölött álló HTML-réteg). `foreignObject` legfeljebb a szerkesztés idejére marad, egyetlen dobozon. Ez egyezik a „Szerkesztésnél egy réteg” elvvel: a szerkesztett dobozon nincs két egymásra rétegzett elem.

## Két út

**A) Nyugalmi kép mindenhol (ajánlott, folytatás).**
- A szerver már most rajzol dobozonként tiszta SVG-t (`WorksheetStore.boxDrawing`, darab-gyorsítótár, `/api/box-drawing`). A `contentRest` (PERF.md, „nyugalmi kép”) ezt használja a táblázatra, a CSV-re és a fájlokra.
- Lépés: a nyugalmi kép legyen az alap minden HTML-tartalmú dobozon, élő HTML csak a kijelöléskor és a szerkesztéskor.
- A kijelölt doboz élő HTML-je egy vászon fölötti, abszolút pozicionált rétegbe kerül (`position: fixed` + a vászon transzformációjából számolt `transform`), nem a `foreignObject`-be. Így a Safari-kerülőutak nagy része megszűnik: a réteg normál HTML.

**B) Mindent a vászon fölötti HTML-rétegben.** Minden HTML-doboz külön rétegben, a vászonnal együtt transzformálva. Gyorsabb átállás, de pásztázáskor és nagyításkor sok elemet kell mozgatni, és a vonalak takarása (a doboz a vonal fölött vagy alatt) elvész. Nem javasolt.

## Lépések (A)

1. **Mérés és egyezés.** chrome-visual `TN_A={"contentRest":"html"}` alapján (2026-12-06: 2,4% eltérő képpont). A görgethető táblázat, a CSV és a grafikon nyugalmi képén a belső margó, a belső keret és a méret javítása (BUGS „Rajzolási terv, 3–4. fázis”). Ez az átállás feltétele: a kép → élő váltás nem villanhat.
2. **Nyugalmi kép alapból:** a `contentRest` kapcsoló alapértéke `image` minden HTML-tartalmú dobozon (.md GitHub-nézet, hang, YouTube-bélyegkép is). A görgetési helyzet a doboz `scroll` mezőjéből jön (már mentjük).
3. **Kijelölt doboz HTML-rétege** (`editor.js`, új `live-layer`): egyetlen dobozhoz, a vászon `transform`-jából számolva; pásztázás és nagyítás alatt a réteg rejtve, a nyugalmi kép látszik (mint a .web élő ablakánál, `web-elo-ablak-plan.md`). A vonalak a réteg alatt maradnak; a kijelölt dobozon ez elfogadott (a .web élő ablaka is így működik).
4. **Szerkesztés:** a `box-edit` / `inline-edit` ugyanebbe a rétegbe kerül; a `foreignObject`-es ág törölhető.
5. **Takarítás:** a Safari-kerülőutak (`clickedCell`, saját cellakeresés, `scale()`-es táblázat, a `foreignObject` balra / fölfelé nagyítása) egyenként kivehetők; mindegyik után `safari-*.py` próba.

## Kockázatok

- **Villanás a váltáskor** (kép → HTML): a .web élő ablakánál bevált sorrend kell (előbb a HTML betölt és görget, utána tűnik el a kép).
- **Szövegkijelölés, keresés (Ctrl+F) nyugalmi képen:** a böngésző keresője az SVG-szöveget megtalálja, a szöveg tördelése viszont becsült (sansLetter). Ha zavar, a fájldoboz szövege rejtett HTML-ként is ott maradhat.
- **Teljesítmény:** sok doboz nyugalmi képe egyszerre töltődik (darab-gyorsítótár, 256 rajz). Nagy lapon mérni (`p300`, `test/tablazat`).

## Mérés / elfogadás

- Chrome és Safari: `chrome-visual` (nyugalmi kép ↔ élő HTML eltérés < 1%) és `chrome-dragdelay.mjs` (a húzás indulása nem lassulhat).
- `perf.py` Safariban a `test/tablazat` és `test/gorgetes/tipusok` lapon.

## Állapot (2026-12-07)

**1. lépés kész** (`chrome-visual`, élő HTML ↔ nyugalmi kép, eltérő képpontok):

| Lap | Előtte | Utána |
|---|---|---|
| `test/tablazat` | 2,4% | 0,5% |
| `test/gorgetes/tipusok` | 3,9% | 1,5% |
| `test/programozas` | 0,34% | 0,21% |

Javítások:
- a kép csak a tartalmat rajzolja (`StaticRest.contentOnly`: felület, keret, fájlnév, megjegyzés nélkül), és a doboz teljes területét kitölti (a `.node-file` belső margója nélkül): eltűnt a kettős keret és a kicsinyítés;
- a kód és a szöveg sor eleji / többszörös szóközei nem törő szóközként (a Chrome az SVG-szövegben `white-space: pre` mellett is elhagyta a behúzást);
- a görgetősáv helye (11 px) a szöveg tördelésénél és a táblázat látható területénél;
- a mentett függőleges helyzet a forrássorokhoz kötött (text-scroll.js), a kép is így számol (a tördelt sorokkal).

**2. lépés kész:** `contentRest` alapértéke `img`.
- A megfogott doboz a mozdulat végéig a képét mutatja, ha a lenyomáskor képet mutatott (a húzás indulása így nem lassul: kóddoboz 29–53 ms, élő HTML-lel 30–98 ms, Chrome, rövid mérés).
- A már élő (kijelölt) doboz élő marad: dupla kattintás, táblázatszerkesztés és görgetés változatlan (`chrome-table.mjs test/tablazat` mindkét módban egyezik).

**Hátra:** a 3–5. lépés (a kijelölt doboz HTML-je a vászon fölötti rétegben, a szerkesztő ugyanott, a Safari-kerülőutak kivétele). Nagy átalakítás, külön menetben; előtte Safari-mérés a nyugalmi képpel (`perf.py`, `test/tablazat`, `test/gorgetes/tipusok`).
