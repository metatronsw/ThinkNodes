Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### A rajzoló (2026-11-29 – 2026-12-01; a régi rajzoló 2026-12-01-én törölve, egyetlen rajzoló van)
+ Safariban (valódi egérrel) a nyugalomban lévő táblázaton és szövegfájlon a dupla kattintás elsőre nyissa a szerkesztést (2026-12-07: a doboz HTML-je külön rétegben; a WebDriver dupla kattintást nem tud adni, a géppel futó próba a helyi menüt használja).

### Fájl- és munkalapkezelés – használati logika és felhasználói élmény (2026-11-29)
Elméleti hibák (a működés logikájából adódnak):

Használati logika, érthetőség:

### Teljesítmény: nagyítás, éles kirajzolás (2026-11-24)
- A Ctrl lenyomásakor a vászon gyökerére `ctrl-held` osztály kerül, ettől a teljes lap stílusa újraszámolódik (p1000, Chrome: kb. 80 ms `UpdateLayoutTree`); a Ctrl+Z / Ctrl+húzás előtt egy akadás. Megoldás lehet: a jelzés egyetlen elemen (pl. a kurzorhoz) vagy csak az érintett szelektorokkal.
- A doboz elengedésének első képkockája p1000-en Chrome-ban kb. 150 ms, Safariban kb. 140–200 ms: a kezelő csak kb. 24 ms, a többi a festés és az újrarétegezés (Paint kb. 42, Layerize kb. 37 ms), mert a húzott doboz kikerül a saját rétegéből (PERF.md 10. pont). A húzás első mozdulatánál a `worldScreenMatrix` `getBoundingClientRect`-je kényszerített stílusszámolást vált ki (kb. 90 ms egy eseményben, `chrome-click.mjs drag`).
- Safariban a `p1000` teljes nézetű (minden doboz látszik) `perf.py`-forgatókönyvei lassúak: üresjárat kb. 19, pásztázás kb. 23, nagyítás 11–15 fps, a lassú nagyításban egy kb. 800 ms-os képkocka (a 2026-12-07-i javítás előtti kóddal is). Korábbi összevethető mérés nincs.
- Safariban a `test/gorgetes/tipusok` lassú nagyítása a HTML-réteg óta kissé lassabb (`perf.py`, release, 2026-12-07: 55,7–56,8 fps, 51–59 ms-os képkockák; előtte 58,9 fps, 41–46 ms). Nem a nyugalmi kép helye, nem a kihagyás és nem a `contain`; élő HTML-lel nincs lassulás. Részletek: `server/docs/foreignobject-kivaltasa-plan.md`.
- Safariban a nagyítás lassú (`test/perf/doboz-300`, `perf.py`, 2026-12-07 délután, release): lassú nagyítás 52,5 fps (73 ms-os csúcs), gyors 42,7 fps (előtte 30), 60–86 ms-os képkockákkal; a pásztázás 60 fps. Lehetséges ok: 100% fölött a nyugalmi réteg megszűnik (`restLayer`).
