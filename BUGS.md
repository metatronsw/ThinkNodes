Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### Mérőszkriptek
- A `bench-all.mjs` húzásos forgatókönyvei nem állítják vissza teljesen a `p1000` mérőlapot: a doboz visszahúzása lebegőpontos eltérést hagy (az új vonal 2026-12-07 este óta visszavonható, már nem marad meg). A lap így futásról futásra elcsúszik (2026-12-07-én 57 doboz helye, 11 szülője, 2 többletvonal). Visszaállítás: a `p1000-glass` tartalma a `p1000` témájával, a szerver leállítása mellett.

### A rajzoló (2026-11-29 – 2026-12-01; a régi rajzoló 2026-12-01-én törölve, egyetlen rajzoló van)
+ Safariban (valódi egérrel) a nyugalomban lévő táblázaton és szövegfájlon a dupla kattintás elsőre nyissa a szerkesztést (2026-12-07: a doboz HTML-je külön rétegben; a WebDriver dupla kattintást nem tud adni, a géppel futó próba a helyi menüt használja).

- Safariban a vonal végpont-fogantyúja (szinte nulla hosszú `path`, 0×0-s határoló doboz) nem jön elő a `document.elementsFromPoint`-ban: a középpontján a `wire-hit` vagy a doboz felülete a találat (2026-12-07, p1000). Ellenőrizni kell, hogy valódi egérrel megfogható-e Safariban; ha nem, a fogantyú kapjon kitöltött kört vagy nem nulla hosszt.
- Egyszer előfordult Chrome-ban, hogy Alt+húzás a végpont-fogantyún (n00058 / n00055 egy adott nézetben) nem adott másolatot; sok ismétléssel sem jött elő újra, a régi kód ugyanígy viselkedett.

### Fájl- és munkalapkezelés – használati logika és felhasználói élmény (2026-11-29)
Elméleti hibák (a működés logikájából adódnak):

Használati logika, érthetőség:

### Teljesítmény: nagyítás, éles kirajzolás (2026-11-24)
- A doboz elengedésének első képkockája p1000-en (2026-12-07 este, `chrome-release.mjs`): szabad doboznál Chrome-ban kb. 66 ms. Ebből a kezelő kb. 38 ms (a visszavonási lépés teljes másolata, a `contentBox` dobozciklusa, `syncUi`), a festés és az újrarétegezés kb. 7 + 6 ms. Konténerből húzott doboznál (`TN_BOXES='^c\d+m'`) a jelenet már nem rajzolódik újra, de az elengedés Chrome-ban kb. 87 ms (kezelő kb. 62 ms: `contentBox`, a visszavonási lépés teljes másolata, `syncUi`), Safariban (`safari-undo.py`) kb. 192 ms. A húzás első mozdulatának kényszerített stílusszámolása (`worldScreenMatrix`, `chrome-click.mjs drag`) 150 ms-os lenyomva tartással nem jelent meg; rövid lenyomásnál még vizsgálandó.
- Safariban az új vonal elengedése `p1000`-en kb. 240 ms (Chrome-ban kb. 95 ms). Ebből kb. 130 ms a vonal felirat-mezőjének fókuszálásakor kikényszerített stílus- és elrendezés-számolás (2026-12-07; a fókusz halasztása nem segít, az első képkocka így is ennyi). Meg kell nézni, mely DOM-változás teszi ennyire drágává Safariban (új vonal, kijelölésváltás, a mező a világ elemei között).
- Safariban a `p1000` teljes nézetű (minden doboz látszik) `perf.py`-forgatókönyvei lassúak: üresjárat kb. 19, pásztázás kb. 20–23 (futásonként ±2 fps zaj), nagyítás 11–15 fps, a lassú nagyításban egy kb. 800 ms-os képkocka (a 2026-12-07-i javítás előtti kóddal is). Korábbi összevethető mérés nincs.
- Safariban a `test/gorgetes/tipusok` lassú nagyítása a HTML-réteg óta kissé lassabb (`perf.py`, release, 2026-12-07: 55,7–56,8 fps, 51–59 ms-os képkockák; előtte 58,9 fps, 41–46 ms). Nem a nyugalmi kép helye, nem a kihagyás és nem a `contain`; élő HTML-lel nincs lassulás. Részletek: `server/docs/foreignobject-kivaltasa-plan.md`.
- Safariban a nagyítás lassú (`test/perf/doboz-300`, `perf.py`, 2026-12-07 délután, release): lassú nagyítás 52,5 fps (73 ms-os csúcs), gyors 42,7 fps (előtte 30), 60–86 ms-os képkockákkal; a pásztázás 60 fps. Lehetséges ok: 100% fölött a nyugalmi réteg megszűnik (`restLayer`).
