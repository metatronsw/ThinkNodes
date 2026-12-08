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
- A doboz elengedésének első képkockája p1000-en (`chrome-release.mjs`, release, csendes gép, 2026-12-08 délután): szabad doboznál a kezelő 38 → 24 ms, konténerből húzott doboznál (`TN_BOXES='^c\d+m'`) 62 → 40 ms; a felengedéstől a képkockáig 68 ms, illetve 87 → 64 ms. A maradék a kezelőben: `syncUi`, `finishPointer`, a mentés teljes másolata (`commit`) és a szemétgyűjtés; a képkocka többi része festés (6–8 ms) és újrarétegezés (6 ms). Safariban (`safari-undo.py`, animációkkal) 2026-12-07 éjjel kb. 150 ms, nincs újramérve. A húzás első mozdulatának kényszerített stílusszámolása (`worldScreenMatrix`, `chrome-click.mjs drag`) rövid lenyomásnál még vizsgálandó.
- Safariban a `p1000` teljes nézetének nagyítása (`perf.py`, 2026-12-08, délután újramérve): lassú 26,1, gyors 28,9 fps, 140–320 ms-os képkockákkal; a JS 5–7 ms, a Safari minden új léptéknél újrafesti a látható lapot. Az üresjárat (59,9) és a pásztázás (52,8–58,8 fps) rendben.
- Safariban a `test/gorgetes/tipusok` lassú nagyítása a HTML-réteg óta kissé lassabb (`perf.py`, release: 2026-12-07 55,7–56,8 fps, 2026-12-08 54,8 fps, 40–59 ms-os képkockák; előtte 58,9 fps, 41–46 ms; a gyors nagyítás 60 fps). Nem a nyugalmi kép helye, nem a kihagyás és nem a `contain`; élő HTML-lel nincs lassulás. Részletek: `server/docs/foreignobject-kivaltasa-plan.md`.
- Safariban a nagyítás lassú (`test/perf/doboz-300`, `perf.py`, release; 2026-12-08-án változatlan): lassú nagyítás 52,5 fps (72 ms-os csúcs), gyors 42,2 fps, 60–88 ms-os képkockákkal; a pásztázás 60 fps. Lehetséges ok: 100% fölött a nyugalmi réteg megszűnik (`restLayer`).
