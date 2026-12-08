Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott


### Mérőszkriptek
- A `bench-all.mjs` húzásos forgatókönyvei nem állítják vissza teljesen a `p1000` mérőlapot: a doboz visszahúzása lebegőpontos eltérést hagy (az új vonal 2026-12-07 este óta visszavonható, már nem marad meg). A lap így futásról futásra elcsúszik (2026-12-07-én 57 doboz helye, 11 szülője, 2 többletvonal). Visszaállítás: a `p1000-glass` tartalma a `p1000` témájával, a szerver leállítása mellett.

### A rajzoló (2026-11-29 – 2026-12-01; a régi rajzoló 2026-12-01-én törölve, egyetlen rajzoló van)
- Safari minimális betűméret-beállításánál (pl. 14 px) a szöveg-, kód- és .md fájlok dobozai kijelöléskor még átméreteződhetnek (a nyugalmi kép kis betűje helyett az élő HTML nagyobbat kap); a táblázat és a CSV 2026-12-08 óta érzéketlen rá (`font-zoom.js`), a többi fájlra is ki kellene terjeszteni.
- A kitöltő (`fitted`) táblázat szerkesztésre nyitva Safariban kb. 1,5 px-et csúszik függőlegesen (a margó megszüntetése előtt is így volt).
* Ha a táblázat kisebb lesz (sor / oszlop törlése, keskenyebb oszlop), a doboz nem zsugorodik vele: üres terület marad, amíg az „Automatikus méret” nem igazítja.
- Egyszer előfordult Chrome-ban, hogy Alt+húzás a végpont-fogantyún (n00058 / n00055 egy adott nézetben) nem adott másolatot; sok ismétléssel sem jött elő újra, a régi kód ugyanígy viselkedett.

### Fájl- és munkalapkezelés – használati logika és felhasználói élmény (2026-11-29)
Elméleti hibák (a működés logikájából adódnak):

Használati logika, érthetőség:

### Teljesítmény: nagyítás, éles kirajzolás (2026-11-24)
- A doboz elengedésének első képkockája p1000-en (2026-12-07 este, `chrome-release.mjs`): szabad doboznál Chrome-ban kb. 66 ms. Ebből a kezelő kb. 38 ms (a visszavonási lépés teljes másolata, a `contentBox` dobozciklusa, `syncUi`), a festés és az újrarétegezés kb. 7 + 6 ms. Konténerből húzott doboznál (`TN_BOXES='^c\d+m'`) a jelenet már nem rajzolódik újra, de az elengedés Chrome-ban kb. 87 ms (kezelő kb. 62 ms: `contentBox`, a visszavonási lépés teljes másolata, `syncUi`), Safariban (`safari-undo.py`, animációkkal) 2026-12-07 éjjel óta kb. 150 ms (a teljes lap újrafestése megszűnt, PERF.md „Safari: a doboz elengedése”). A húzás első mozdulatának kényszerített stílusszámolása (`worldScreenMatrix`, `chrome-click.mjs drag`) 150 ms-os lenyomva tartással nem jelent meg; rövid lenyomásnál még vizsgálandó.
- `perf.py --only table --sheet p1000` a táblázatos lépéseket kihagyja (2026-12-07): a görgetett tartalmat (`.node-note`) nem találja, a kattintás után a táblázat „nem jelölődött ki”, a mesterséges `dblclick` kijelölés nélkül nem indít szerkesztést. Kijelölés után a mesterséges `dblclick` működik (lásd PERF.md „Safari: szerkeszthető mezők a vásznon”).
- Safariban a `p1000` teljes nézetének nagyítása (`perf.py`, 2026-12-08): lassú 23,6, gyors 26,3 fps, 100–350 ms-os képkockákkal; a JS elhanyagolható, a Safari minden új léptéknél újrafesti a látható lapot. Az üresjárat (59,9) és a pásztázás (52,8–58,8 fps) 2026-12-08 óta rendben.
- Safariban a `test/gorgetes/tipusok` lassú nagyítása a HTML-réteg óta kissé lassabb (`perf.py`, release, 2026-12-07: 55,7–56,8 fps, 51–59 ms-os képkockák; előtte 58,9 fps, 41–46 ms). Nem a nyugalmi kép helye, nem a kihagyás és nem a `contain`; élő HTML-lel nincs lassulás. Részletek: `server/docs/foreignobject-kivaltasa-plan.md`.
- Safariban a nagyítás lassú (`test/perf/doboz-300`, `perf.py`, 2026-12-07 délután, release): lassú nagyítás 52,5 fps (73 ms-os csúcs), gyors 42,7 fps (előtte 30), 60–86 ms-os képkockákkal; a pásztázás 60 fps. Lehetséges ok: 100% fölött a nyugalmi réteg megszűnik (`restLayer`).
