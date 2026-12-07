Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

+ Safari-mérések 2026-12-08 éjjel: egy nyitva maradt macOS-ablak alatt a WebDriver egere nem éri el a lapot (`document.hasFocus()` hamis, nincs `pointerdown`), a `perf.py` ilyenkor hibátlannak látszó 60 fps-t ad. Az ablakot kézzel kell lezárni; utána újramérendő: `perf.py --only rectangle,move --sheet p1000`.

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
- A doboz elengedésének első képkockája p1000-en (2026-12-07 este, `chrome-release.mjs`): szabad doboznál Chrome-ban kb. 66 ms. Ebből a kezelő kb. 38 ms (a visszavonási lépés teljes másolata, a `contentBox` dobozciklusa, `syncUi`), a festés és az újrarétegezés kb. 7 + 6 ms. Konténerből húzott doboznál (`TN_BOXES='^c\d+m'`) a jelenet már nem rajzolódik újra, de az elengedés Chrome-ban kb. 87 ms (kezelő kb. 62 ms: `contentBox`, a visszavonási lépés teljes másolata, `syncUi`), Safariban (`safari-undo.py`, animációkkal) 2026-12-07 éjjel óta kb. 150 ms (a teljes lap újrafestése megszűnt, PERF.md „Safari: a doboz elengedése”). A húzás első mozdulatának kényszerített stílusszámolása (`worldScreenMatrix`, `chrome-click.mjs drag`) 150 ms-os lenyomva tartással nem jelent meg; rövid lenyomásnál még vizsgálandó.
- `perf.py --only table --sheet p1000` a táblázatos lépéseket kihagyja (2026-12-07): a görgetett tartalmat (`.node-note`) nem találja, a kattintás után a táblázat „nem jelölődött ki”, a mesterséges `dblclick` kijelölés nélkül nem indít szerkesztést. Kijelölés után a mesterséges `dblclick` működik (lásd PERF.md „Safari: szerkeszthető mezők a vásznon”).
- Safariban közeli nézetben a csomópont és a konténer folyamatos húzása ~45–47 fps (előtte 55 / 53): a mozgó elem 2026-12-07 éjjel óta nem kap saját réteget (`tnPerf.liftLayer`), mert annak keletkezése és megszűnése a teljes lapot újrafestette (a húzás indulása és az elengedés így 60–70%-kal gyorsabb). Meg kell keresni, mi festődik újra képkockánként a csomópont húzásakor (a doboz húzása 55 fps). 2026-12-08: a képernyőn kívüli pöttyök azóta valóban állnak – újra kell mérni (a 2026-12-08 éjjeli Safari-mérés egy nyitott macOS-ablak miatt egéresemények nélkül futott, érvénytelen).
- Safariban a `p1000` teljes nézetű (minden doboz látszik) `perf.py`-forgatókönyvei lassúak: üresjárat kb. 19, pásztázás kb. 20–23 (futásonként ±2 fps zaj), nagyítás 11–15 fps, a lassú nagyításban egy kb. 800 ms-os képkocka (a 2026-12-07-i javítás előtti kóddal is). Korábbi összevethető mérés nincs. Ok (2026-12-07 éjjel): a 38 futó pötty (`tn-dot`) lépésenként a teljes látható lapot újrafesteti – üresjáratban ~67 ms-os képkockák, „Animációk ki” állásban 17 ms. 2026-12-08: a pöttyök kis nagyításon állnak, az üresjárat teljes nézetben 60 fps; a pásztázást és a nagyítást újra kell mérni.
- Safariban a `test/gorgetes/tipusok` lassú nagyítása a HTML-réteg óta kissé lassabb (`perf.py`, release, 2026-12-07: 55,7–56,8 fps, 51–59 ms-os képkockák; előtte 58,9 fps, 41–46 ms). Nem a nyugalmi kép helye, nem a kihagyás és nem a `contain`; élő HTML-lel nincs lassulás. Részletek: `server/docs/foreignobject-kivaltasa-plan.md`.
- Safariban a nagyítás lassú (`test/perf/doboz-300`, `perf.py`, 2026-12-07 délután, release): lassú nagyítás 52,5 fps (73 ms-os csúcs), gyors 42,7 fps (előtte 30), 60–86 ms-os képkockákkal; a pásztázás 60 fps. Lehetséges ok: 100% fölött a nyugalmi réteg megszűnik (`restLayer`).
