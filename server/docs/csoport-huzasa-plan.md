# Nagy csoport és konténer húzása (terv, 2026-12-06)

## Helyzet (mérések)

| Eset | Eredmény |
|---|---|
| `p300`, 23 kijelölt doboz, Safari | 39 fps; a vonalak újrarajzolása 173 ms (2898 `edge` frissítés) |
| `p1000-glass`, doboz és csoport, Safari | 36 fps, 180–190 ms-os csúcsok |
| 150+ doboz és 200+ vonal, olcsó téma, Safari | 14 fps |
| 150 dobozos konténer, `test/kontener/alap`, Safari | 44,7 fps; indulás 33 ms, elengedés 104 ms |
| ugyanez Liquid Glass (`uveg`), Safari | 26,3 fps; indulás 67 ms, elengedés 154 ms |
| ugyanez Chrome-ban, drága téma | indulás ~0,27 s, elengedés ~0,4 s egyszeri akadás |

Drága témában a mozgó csoport egy húzási rétegbe kerül (`editor.js` `liftShift`, „húzási réteg”): képkockánként csak a réteg eltolása változik. Olcsó témában minden kijelölt doboz és vonal képkockánként újrarajzolódik, a végpontfogantyúkkal együtt.

## Cél

- A csoport húzása minden témában 60 fps Chrome-ban, 50+ fps Safariban.
- Az indulás és az elengedés 50 ms alatt marad.
- A „Húzás indulása: legfontosabb” elv nem sérülhet: `chrome-dragdelay.mjs` minden lépés után.

## 1. Közös transzformáció minden témában

- A mozgó dobozok (és a csak mozgó dobozok közti belső vonalak) egy `<g transform>` csoportba kerülnek a húzás idejére, olcsó témában is. Ugyanaz a húzási réteg, mint a drága témáknál, csak a szűrők kikapcsolása nélkül.
- A mozgó és álló dobozok közti vonalak (határvonalak) képkockánként újraszámolódnak, de csak azok: a 2898 frissítésből a határvonalakéi maradnak.
- A végpontfogantyúk és a kijelölési keretek is a csoportban mozognak, nem rajzolódnak újra.

## 2. Indulás: a réteg előkészítése a lenyomáskor

- Ma a csoport a mozgás első képkockájában kerül a rétegbe, ez az indulási akadás.
- Javaslat: a lenyomáskor (`pointerdown`, a mozgás előtt) a csoport már átkerül, a küszöb (pár képpont) alatt még nem mozdul. Ha nem lesz húzás (kattintás), visszakerül.
- Kockázat: minden kattintás áthelyez. Csak akkor, ha a kijelölés legalább N dobozos (pl. 20), vagy konténert fogtak meg.

## 3. Elengedés: a végleges helyek egy lépésben

- Az elengedéskor a modell (a dobozok `position`-je) egyszerre frissül, és a réteg feloldódik. Ma ez egy hosszú feladat: újratördelés, konténer-akadályok, mentés.
- Megoldás:
  - a réteg feloldása a következő képkockában, a mentés utána (`requestIdleCallback`, legfeljebb 70 ms késéssel – ma is 70 ms a mentés);
  - a konténer körbefuttatott szövege a régi akadálylistával marad egy képkockáig.

## 4. Konténer tartalmának húzása

- A konténer a tartalmával együtt egy csoport (már így van drága témában).
- Liquid Glass: a mozgó konténer üvegpaneljeinek elmosása (`backdrop-filter`) húzás közben kikapcsol. Ma is kikapcsol a „mozgás közben” jelzővel; ellenőrizni, hogy a konténer gyerekein is.

## Mérés

- `perf.py` (Safari) `p300` csoport, `test/kontener/alap` és `uveg` konténer (`container_move`, 2026-12-06 óta működik), `p1000-glass`.
- `chrome-drag.mjs`, `chrome-dragdelay.mjs` (Chrome).
- Előtte-utána táblázat a PERF.md-be; mérés előtt szólni (hiteles mérés).

## Eredmény (2026-12-08)

- **1. pont, részben:** a csoporton belüli vonalak a mozdulat alatt a helyükön maradnak és eltolást kapnak, nem költöznek a
  mozgó vonalak rétegébe (Safariban; `tnPerf.interiorStill`). A végpont-fogantyúk sem rajzolódnak újra.
- Safari, `test/kontener/alap`: indulás 68–71 → 49–50 ms, elengedés 64–71 → 56–59 ms. Chrome-ban az elengedés romlott
  volna (86 → 110–135 ms), ott a régi út marad.
- Hátra: 2. pont (előkészítés a lenyomáskor), ha az indulás 50 ms alá kell; Liquid Glass (`uveg`) újramérése.

## Elkészült: nagy kijelölt csoport gyorsítása és automatikus egyszerűsítés (2026-12-15)

Safari, `test/kicsinyites/p1000-alap`, téglalappal kijelölt csoport (`Tests/Perf/safari-group.py`). Az indulás a mérés 120 ms-os
szándékos lenyomva tartásával együtt értendő.

| | 73 doboz (50%): fps / indulás | 266 doboz (30%): fps / indulás |
|---|---|---|
| régi (`batchLean: false`) | 19 / 416–455 ms | 8 / 930–1041 ms |
| 1. látványromlás nélkül (`dragGhost: false`) | 29–30 / 254–307 ms | 17–18 / 375–452 ms |
| 2. automatikus húzókép (alap) | **51–54** / 257–297 ms | **45–48** / 386–448 ms |

**1. Látványromlás nélkül (`tnPerf.batchLean`, alap be).** A JS-idő ~85%-át a befogadó keresése (`containerDropTargets`)
vitte: tagonként a lap minden dobozát reaktív olvasásokkal nézte végig. Most képkockánként egyszer számtömbbe kerülnek a
helyek (`placeIndex`), és a távoli dobozok kiesnek. A csoporton belüli, vele kijelölt vonalak, fogantyúik és animált részeik
nem rajzolódnak képkockánként, csak eltolódnak (a külön rétegben álló felirat is: eddig konténer húzásakor is a helyén
maradhatott). Az elemek összegyűjtése egyetlen bejárás (`nodeElementIndex`).

**2. Húzókép (`drag-ghost.js`, `tnPerf.dragGhost`: `"auto"` alap / `true` / `false`).** Legalább 8 húzott doboznál, ha öt
egymást követő mozduló képkocka átlaga 36 ms fölött van, a csoport bélyegképszerű rajza egyetlen vásznon mozog, az eredeti
elemek elengedésig rejtve; a kilógó vonalak egyenes csíkok (legfeljebb 120). A ledobás célja ~8-szor számolódik
másodpercenként. A váltás egyszeri 140–280 ms-os képkocka. A következő, hasonló méretű csoportnál egy percig már a harmadik
mozduló képkocka után vált. Az indulás mindig a szokásos úton megy: a rögtön húzóképpel induló változat ~55 ms-mal lassabb volt.

Ellenőrizve (fej nélküli Chrome): a részek együtt mozgása, konténer húzása, Esc, elengedés, visszavonás. Nincs ellenőrizve:
drága téma (Liquid Glass), élő .web doboz és lejátszott videó a csoportban, két felhasználó egyszerre.

**Egyszerű doboz réteg nélkül (Safari, `tnPerf.liftPlain`, `true`: régi):** 100%-on az indulás 189–203 ms a 223 helyett (120 ms
lenyomva tartással), 58–60 fps az 57–58 helyett. Csomópont, konténer, képes / HTML-tartalmú doboz továbbra is kap réteget.
