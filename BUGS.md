Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott


### A rajzoló (2026-11-29 – 2026-12-01; a régi rajzoló 2026-12-01-én törölve, egyetlen rajzoló van)
- Egyszer előfordult Chrome-ban, hogy Alt+húzás a végpont-fogantyún (n00058 / n00055 egy adott nézetben) nem adott másolatot; sok ismétléssel sem jött elő újra, a régi kód ugyanígy viselkedett.

### Fájl- és munkalapkezelés – használati logika és felhasználói élmény (2026-11-29)
Elméleti hibák (a működés logikájából adódnak):

Használati logika, érthetőség:

### Teljesítmény: nagyítás, éles kirajzolás (2026-11-24)
+ Safariban (WebDriver) a táblázat nyugalmi képére kattintás egy alkalommal háromszor egymás után sem jelölte ki a táblázatot (p1000, pásztázás után; 2026-12-08), a további öt futásban igen. Valódi egérrel kipróbálandó; a `perf.py` addig háromszor próbálkozik.
- A doboz elengedésének első képkockája p1000-en (2026-12-07 este, `chrome-release.mjs`): szabad doboznál Chrome-ban kb. 66 ms. Ebből a kezelő kb. 38 ms (a visszavonási lépés teljes másolata, a `contentBox` dobozciklusa, `syncUi`), a festés és az újrarétegezés kb. 7 + 6 ms. Konténerből húzott doboznál (`TN_BOXES='^c\d+m'`) a jelenet már nem rajzolódik újra, de az elengedés Chrome-ban kb. 87 ms (kezelő kb. 62 ms: `contentBox`, a visszavonási lépés teljes másolata, `syncUi`), Safariban (`safari-undo.py`, animációkkal) 2026-12-07 éjjel óta kb. 150 ms (a teljes lap újrafestése megszűnt, PERF.md „Safari: a doboz elengedése”). A húzás első mozdulatának kényszerített stílusszámolása (`worldScreenMatrix`, `chrome-click.mjs drag`) 150 ms-os lenyomva tartással nem jelent meg; rövid lenyomásnál még vizsgálandó. 2026-12-08 (tájékoztató, terhelt gépen): a rétegméret késleltetése és a kisebb visszavonási pillanatkép után a kezelő kb. 30 ms, a képkocka kb. 67 ms; csendes gépen újramérendő (`chrome-release.mjs`, `chrome-dragdelay.mjs`), maradék: `syncUi`, `finishPointer`, a mentés teljes másolata (PERF.md).
- Safariban a `p1000` teljes nézetének nagyítása (`perf.py`, 2026-12-08): lassú 23,6, gyors 26,3 fps, 100–350 ms-os képkockákkal; a JS elhanyagolható, a Safari minden új léptéknél újrafesti a látható lapot. Az üresjárat (59,9) és a pásztázás (52,8–58,8 fps) 2026-12-08 óta rendben.
- Safariban a `test/gorgetes/tipusok` lassú nagyítása a HTML-réteg óta kissé lassabb (`perf.py`, release, 2026-12-07: 55,7–56,8 fps, 51–59 ms-os képkockák; előtte 58,9 fps, 41–46 ms). Nem a nyugalmi kép helye, nem a kihagyás és nem a `contain`; élő HTML-lel nincs lassulás. Részletek: `server/docs/foreignobject-kivaltasa-plan.md`.
- Safariban a nagyítás lassú (`test/perf/doboz-300`, `perf.py`, 2026-12-07 délután, release): lassú nagyítás 52,5 fps (73 ms-os csúcs), gyors 42,7 fps (előtte 30), 60–86 ms-os képkockákkal; a pásztázás 60 fps. Lehetséges ok: 100% fölött a nyugalmi réteg megszűnik (`restLayer`).
