# A vászonszerkesztő teljesítménye – mérések és változatok (2026-11-24)

## Irányelvek a további fejlesztéshez (AI és ember) – kötelező

Cél: a szerkesztő maximális teljesítménye. Olcsó témák maradjanak olcsók; drága látvány csak téma-függően, mért költséggel.

**Fontossági sorrend (a felhasználó döntése, 2026-12-15):**
1. a doboz húzásának indulása,
2. a pásztázás,
3. a zoom.

Optimalizálás csak akkor hagyható jóvá, ha nem megy egyetlen magasabb prioritású szempont kárára sem: a pásztázás javítása
nem lassíthatja a húzás indulását, a zoom javítása pedig sem azt, sem a pásztázást. Ezt méréssel kell igazolni (húzás
indulása: `chrome-dragdelay.mjs`, Safariban `safari-full-drag.py`; pásztázás és zoom: `safari-human.py` / `chrome-human.mjs`,
12. szabály); mérés nélkül a változtatás kapcsoló mögött, kikapcsolva marad.
Zárolt képernyőnél a Chrome-mérések fej nélkül is futnak (a `TN_CHROME` egy `--headless=new --force-device-scale-factor=2`
kapcsolós indítóra mutat; valódi GPU, 60 képkocka / mp, 2026-12-15 ellenőrizve). Safarinak nincs fej nélküli módja.

**Szabályok – ezeket ne írd át mérés nélkül:**
1. **Nyugalomban nincs munka.** Mozdulat nélkül nem futhat végtelen animáció, időzítő vagy rAF-ciklus, ami rajzoltat. Kivétel csak a tartalom-animáció (2.).
2. **Tartalom-animáció (doboz, vonal) a szerkesztőben csak CSS:** `app.css` „Tartalom-animációk”, `steps()`, minden szakasz 50 ms egész többszöröse, közös ütem (`editor.js queueMotionAlign`). SMIL a szerkesztőben tilos (Safariban animációnként 14–19% CPU). Csak `transform` (forgatás nélkül), `opacity`, `stroke-width`, `stroke-dashoffset` animálható; CSS `d` tilos (Safari), **`offset-distance` / `offset-path` és a forgatás tilos** (Chrome: minden lépésük a teljes lap újrarétegezése, lásd 10.). Nincs elemenként eltérő ütem (pl. téma sebességszorzó).
3. **A letölthető SVG önálló:** SMIL maradhat benne; a látvány egyezzen a szerkesztővel, az időzítés nem. Minden tartalma a fájlban van: a képek, hangok, letölthető fájlok, ikonok és textúrák data URL-ként / beágyazott szimbólumként (Server.swift `selfContainedSVG`); a szerverre mutató cím nem maradhat benne.
4. **Kapcsolók:** minden új folyamatos animáció kerüljön a `[data-still]` („Animációk leállítása”), minden díszítő háttér / textúra a `[data-plain]` („Díszítő háttér kikapcsolása”) szabály alá. Díszítő háttér nem animált.
5. **Nézet:** mozdulat közben csak a réteg CSS-transzformja változik; a `view` rögzítése halasztott (`wheelCommit`, `panCommit`). A vászon gyökerén mozdulat közben ne változzon stílus / attribútum; `transform: none ↔ matrix` váltás tilos (`restingTransform`).
6. **Eseménykezelő (pointerdown stb.) kritikus útján nincs drága szinkron munka:** pl. `new AudioContext()` (290 ms volt), nagy fetch / parse, ciklusban kényszerített elrendezés (`getBoundingClientRect`, `getScreenCTM`), első modulbetöltés.
7. **Célzott újrarajzolás:** doboz / vonal csak a saját állapotát olvassa (`nodeUi` / `edgeUi` / `syncUi`); globális állapot (`view`, `gesture`, kijelölés) olvasása rajzoláskor minden elemet újrarajzoltat.
11. **A doboz megfogása és a húzás indulása a legfontosabb élmény: a lenyomás és az első mozduló képkocka között nem lehet
    hálózati várakozás, a lap méretével arányos munka pedig csak mérve.** A doboz a szerver foglalásának megérkezése előtt
    is mozdul és kijelöltnek látszik (`editor.js claimGesture`: optimista indulás; a modellbe és a többiekhez a foglalás után
    kerül). Mozdulat indulásakor és végén a munkaterület gyökerén (vagy más közös ősön) **nem változhat olyan osztály /
    attribútum, amelyre a dobozok vagy vonalak CSS-szabálya hivatkozik** (a `data-moving` váltása p1000-en 2594 elem stílusát
    számoltatta újra: ~50 ms) – a jelző a mozgó elemre kerül (`steadyLift`). A rétegsorrendet mozdulat közben `z-index`
    adja, nem a DOM átrendezése. Globális `computed` (pl. a lap határa) nem függhet a kijelölés jelzőitől. Mérés:
    `chrome-dragdelay.mjs` (lenyomás → mozduló doboz), bontás: `chrome-dragstart.mjs`.
8. **CSP** (`style-src 'self'`): beszúrt `<style>` és inline `style` attribútum nem működik; dinamikus stílus Vue `style`-lal vagy CSSOM-mal.
10. **Chrome – újrarétegezés (`PaintArtifactCompositor::Update`):** a teljes lap minden rajzelemét újra bejárja (p300: 9–50 ms, p1000: 40–150 ms), ezért mozdulat és animáció közben nem futhat le képkockánként. Kiváltja: bármely elem `transform`-jának változása JS-ből (SVG `transform` attribútum, CSS `transform` – saját rétegen, `will-change` mellett is), `offset-distance`, forgató animáció, vágóút (`clipPath`) és maszk tartalmának változása, láthatatlan (átlátszó, csak találatra szolgáló) alakzat útjának változása, és ha egy festési egység határa megváltozik. Nem váltja ki: látható alakzat útjának (`d`), szaggatásának, színének változása a határon belül; natív görgetés; **szüneteltetett animáció kulcskockáinak cseréje** (`editor.js steadyTransform`: így mozog a nézet és a húzott doboz). **Kijelölés, rámutatás (2026-11-29, kísérlettel igazolva):** újrarétegez, ha egy festési egység (pl. egy doboz) határa megváltozik – vastagabb körvonal, a határon túlra kerülő fogó vagy jelölés; ha kitöltött sima `<rect>` (lekerekítés nélkül) jelenik meg, tűnik el, vagy az átlátszatlansága pontosan 1-re vált; ha CSS `opacity` áttűnés indul vagy ér véget; ha az elem SVG-jének mérete / `viewBox`-a változik. Nem rétegez újra: szín, körvonal-átlátszóság, 1 alatti kitöltés-átlátszóság változása; kör, út vagy lekerekített (`rx` ≥ 0,01) téglalap megjelenése; kitöltés nélküli, `pointer-events: all` találati alakzat – ha közben a határ nem változik. A határ két szinte láthatatlan ponttal rögzíthető (`renderNode` rögzítő pontjai, a mozgó vonalak rétege). Új mozgó elemnél `node Tests/Perf/chrome-trace.mjs` mutatja meg, fut-e újrarétegezés; `chrome-layers.mjs` a kompozitor-rétegek számát (túllógó, `overflow: visible` elemek a mozgatott réteg alatt dobozonként külön réteget adnak).
9. **Kapcsolatvesztés:** kapcsolat nélkül a lap álló kép marad, és működik (pásztázás, nézés): nincs teljes újratöltés, nincs ismétlődő DOM-írás (a jelzés egyszer jelenik meg), az újrapróbálkozás fokozatosan ritkul (1, 2, 4, 5 mp). Visszatéréskor újratöltés csak akkor, ha a jogosultság változott; a munkamenet tartós (`FileSessions`), a token újraindítás után sem változik.
12. **Pásztázás és nagyítás mérése: az emberi mozgást utánzó szkripttel** (a felhasználó jóváhagyta, 2026-12-14 – ezt kell
    használni, nem rövid, egyenes, szintetikus húzásokat). Safari (a mérvadó, a felhasználó böngészője):
    `TN_FRONT=1 python3 -u Tests/Perf/safari-human.py LAP [körök=2] [mag=1] ['tnPerf JSON']`; Chrome:
    `TN_TRACE=1 node Tests/Perf/chrome-human.mjs LAP [körök=2] [mag=1] ['tnPerf JSON']`. A bejárás: szakaszos (nem folyamatos)
    jobb gombos húzások a középponttól távolodva, mindig a tartalom felé; lassabb ütemű húzások; lépcsős kicsinyítés és
    azonnali visszapásztázás a másik irányba; hirtelen 500%, ott 3–5 képernyőnyi pásztázás több irányba; kicsinyítés 100
    vagy 30%-ra és rögtön pásztázás. Az ablak a teljes 5K-s képernyő (2520×1380; kisebb ablakban a hibák nem jönnek elő),
    tesztmódú szerver kell hozzá. A szkript hibának veszi az üres lapot és a nem haladó kamerát (`haladás` ≈ 1,00). Az
    eredmény szakaszonként a leghosszabb képkocka és az 50 / 100 ms felettiek száma; előtte szólni, 1 kör ~1 perc.

**Mérés – minden rajzolást, animációt, témát, effektet vagy eseménykezelőt érintő változás után:**
- Böngésző: **valódi Chrome (elsődleges) és Safari.** Nem hiteles: a beépített böngészőpanel, a fej nélküli Chromium (szoftveres GPU), a takart ablak (a Safari ott a CSS-animációt leállítja, a SMIL-t nem).
- Szerver: release build (`deploy/build.sh`), `run.sh --port:8888 --test`.
- **Lapok: a belső teszteléshez és méréshez a helyi Test és ThinkDemo projekt** (README „Belső tesztelés”): a Test projekt mérőlapjai (`test/perf/doboz-1000`, `doboz-300`, `animalt-300`: `node Tests/Perf/bench-test.mjs CÍMKE`) és a legdrágább téma sok animációval (`thinkdemo/themes/liquidglass`). A régi mérő-adatmappa lapjai (`p300` / `p1000`, `node Tests/Perf/make-data.mjs`) csak a korábbi eredményekkel való összevetéshez.
- **A Test és a ThinkDemo projektet módosítani nem szabad**, hogy minden mérés ugyanabból a projektből induljon, és hiteles, összevethető legyen. Ami módosítja őket (a `drag` forgatókönyv, kézi próba), utána újragenerálás: leállított szerverrel `python3 tools/demo/make-demo.py`, majd `node tools/demo/warm-pages.mjs` (`server/docs/demo-projektek.md`). Hiteles mérés előtt mindig frissen generált projekt kell. Változtatni csak a generátorban (`server/tools/demo`) lehet; ha a mérőlapok tartalma így változik, a korábbi eredmények nem vethetők össze az újakkal (az eredményhez fel kell jegyezni a commitot).
- **Üresjárat:** betöltés, 4 mp várakozás, 8–10 mp CPU a böngésző teljes folyamatfáján (Chrome: renderer + GPU + böngésző; Safari: WebContent + WindowServer). Elvárás: animáció nélkül ~0–2%; Liquid Glass lap ≤ ~25%; „Animációk leállítása” mellett ~0%.
- **Akadás:** frissen indított böngésző (hideg), majd újratöltés (meleg): első kijelölés, első mozgatás, **összetett pásztázás 100%-on** (az egész vászon bejárása oda-vissza, húzásonként rántás + lassú finomhúzás). Képkockaidő rAF-ből. Elvárás: 0 képkocka 50 ms fölött, lenyomás → képkocka < 50 ms.
- **Ha nem teljesül:** kizárásos keresés. Változatonként kapcsolj ki egy forrást (animációk szüneteltetése, elem eltávolítása, CSS-szabály), és mérj újra; a fogyasztó az, amelyiknek a kikapcsolása visszaadja a nullát. Utána nyomkövetés (CDP Tracing / JS-profil) a hosszú feladatokra.
- Buktatók: alvó kijelzőnél a mérés hamis (a `perf.py` és a `chrome.mjs` `caffeinate`-tel ébren tartja; saját szkriptnél `caffeinate -d -u`); a beszúrt `<style>`-t a CSP tiltja (CSSOM / `Page.setBypassCSP`); a saját rAF-számláló maga is képkockát kér (CPU-mérésnél ne fusson); mérés közben ne fusson másik böngésző-teszt; a Safari WebDriverhez „Távoli automatizálás engedélyezése” kell.
- **Mérés előtt szólni kell (AI-nak kötelező):** hiteles mérés (`bench-all`, fázisok végi mérés, régi ↔ új összevetés) előtt meg kell állni és jelezni, hogy a felhasználó leállíthassa a gépen a többi folyamatot; a mérés csak a jelzése után indul. A mérőeszközök fejlesztés közbeni rövid próbája nem mérés, a számai nem közölhetők eredményként.
- A Safari vezérelt ablaka legyen látható (elöl, nem másik Space-en, a kijelző ne aludjon): takarva nem fut a `requestAnimationFrame` (0 képkocka), a `bench-all.py` ilyenkor megszakad. A `bench-all.py` a Safarit minden munkamenet elején előtérbe hozza (`TN_FRONT=1`).
- Minden futás végén a böngésző előbb üres lapra lép (a `chrome.mjs` és a `perf.py` `close`-a): hirtelen leállítva a jelenléte és a kijelölt doboza foglaltsága másodpercekig megmarad, és a következő futás nem tudja kijelölni ugyanazt a dobozt.
- A forgatókönyvek a lapot abban az állapotban hagyják, ahogy találták (oda-vissza húzás, visszavonás, a táblázat görgetése vissza a tetejére): a dobozok görgetési helyzete és minden módosítás a lapba mentődik. Ha a mérőlapok mégis elállítódtak: `node Tests/Perf/make-data.mjs` (a szerver leállítása után).

**Jelenlegi eszközök (`Tests/Perf`) – mire valók, mikor avulnak el:**

| Eszköz | Mire | Elavul, ha |
|---|---|---|
| `bench-all.mjs CÍMKE [?query]`, `bench-all.py CÍMKE [?query]`, `compare.mjs RÉGI ÚJ` | egységes futtató Chrome-ra, illetve Safarira: minden forgatókönyv a mérőlapokon (`p300`, `p1000`, `p1000-glass`, `LiquidGlass`, `tabla`), 3 futás mediánja → `.build/perf-results/CÍMKE-chrome.json` / `-safari.json` (környezet, commit); összevetés Markdown-táblázatban. Szűkítés: `TN_RUNS`, `TN_SHEETS`, `TN_ONLY`, `TN_PAN_MAX` | változik egy forgatókönyv mutatóinak neve (a régi és az új eredmény kulcsai nem egyeznek) |
| `bench-test.mjs CÍMKE [?query]` | a `bench-all.mjs` a helyi **Test** projekt mérőlapjain (`test/perf/doboz-1000`: 1000 doboz rácsban, `doboz-300`: 300 összekötött doboz, `animalt-300`: 300 doboz animációkkal és animált vonalakkal), forgatókönyvek: load, idle, pan, zoom, hitch, drag; a szerveridő-mérés itt kimarad. A lapokat a `tools/demo/make-demo.py` állítja elő; a `drag` módosítja a lapot (doboz mozgatása, új vonal), ezért mérés után a projekteket újra kell generálni (a lapokat módosítani nem szabad, lásd fent) | a `make-demo.py` lapjainak azonosítói vagy a `bench-all.mjs` szerkezete változik |
| `chrome.mjs` | valódi Chrome külön profillal, CDP, CPU és memória a folyamatfán; közös bemenet (egér, görgő, billentyű), ráközelítés (`zoomAt`, `focusNode`), rögzített szakasz (`recorded`) | a Chrome helye (`TN_CHROME`) vagy a CDP változik |
| `chrome-trace.mjs LAP [?query] [mp] [idle\|pan\|zoom\|select] [nagyítás]` | hol megy el az idő: az események saját ideje szálanként (főszál: stílus, festés, **újrarétegezés**; raszter, kompozitor); `select`: sorozatos kijelölés, a főszál lépéseinek darabszáma és átlagos ideje kattintásonként | a Chrome nyomkövetési eseménynevei változnak |
| `chrome-vue.mjs [LAP]` | mennyi a Vue (`vendor/vue.js`) része a főszál munkájából: betöltés, kijelölő kattintás, doboz húzása és elengedése, visszavonás, görgős nagyítás, pásztázás; JS-profil mintánként a legbelső script-URL-hez rendelve (vue.js / editor.js / `(program)` = böngésző), „Vue a veremben” a Vue által hívott render-függvényekkel, és műveletenként az újrarajzolt dobozok és vonalak száma. Alapból `test/perf/doboz-1000`; `DETAIL=1`: a Vue alatt futó és a Vue-t hívó saját függvények. A húzást visszavonja, de a lap revíziója nő | a `__perf.start/stop` számlálói (`node`, `edge`) vagy a `vendor/vue.js` neve változik |
| `chrome-undo.mjs [LAP]`, `safari-undo.py [LAP]` | elengedés és visszavonás: a mentés utáni leghosszabb képkocka, a visszavonás késése (a Ctrl előre lenyomva, a Z-től a második képkockáig) és az utána következő leghosszabb képkocka, 5 művelet; a Safari-változat a helyességet is nézi (visszavonás, újra, törlés és visszavonása a vonalakkal). Alapból `p1000` (mérő-adatmappa); a lap a végén visszaáll | a `__perf.latencies` / `g.node` `transform` változik |
| `chrome-undo-peer.mjs [LAP]`, `chrome-undo-delete.mjs` | két Chrome ugyanazon a lapon: húzás, a másik húzása, visszavonás, újra, illetve törlés és visszavonása; a dobozok helye és a vonalak száma mindkét oldalon és újratöltve (működési próba, nem mérés) | a közös szerkesztés vagy a billentyűk változnak |
| `chrome-release.mjs [LAP] [?query]` | a doboz elengedésének első képkockája (trace): a felengedéstől az első Commit végéig, és a részei (kezelő, stílus, elrendezés, festés, újrarétegezés); alapból szabad (`n…`) dobozok, `TN_BOXES='^c\d+m'`-mel konténertagok; mindegyik után visszavonás. Soronként a doboz / vonal / jelenet / szelet rajzolásainak száma is. Alapból `p1000` (mérő-adatmappa) | a `__perf.latencies` vagy a trace eseményneve (`EventDispatch` `pointerup`, `Commit`) változik |
| `chrome-wire-release.mjs [LAP] [?query]` | az új vonal (Ctrl + húzás dobozból dobozba) elengedésének első képkockája (trace) és a részei, a doboz / vonal / jelenet / szelet rajzolásainak száma; minden vonal után visszavonás, a megmaradt vonalat jelzi. Egy pár csak egyszer köthető: `TN_SKIP=N` vagy a mérőlap visszaállítása. Alapból `p1000` | a `__perf.latencies` vagy a trace eseményneve változik |
| `chrome-click.mjs [LAP] [?query] [kattintások]` | mi fut egy kijelölő kattintás eseménykezelőiben: az `EventDispatch` hossza eseményenként, benne a JS-profil függvényei (teljes és saját idő) | – |
| `safari-group.py LAP tnPerf NAGYÍTÁS HÚZÁSOK` | téglalappal kijelölt csoport húzása Safariban: fps, indulás, a húzókép megjelenése | a csoportos húzás vagy a `.drag-ghost` változik |
| `safari-zoomdrag.py LAP tnPerf NAGYÍTÁS VÁRAKOZÁS` | doboz húzásának indulása közvetlenül kicsinyítés után | a nézet rögzítése vagy a húzás indulása változik |
| `safari-dom.py [LAP ...]` | a rajzoló **működési** ellenőrzése Safariban (nem mérés): kijelölés, pásztázás, nagyítás, találati méretek, doboz- és konténerhúzás, táblázat, szövegfájl, távoli dobozok elrejtése. `TN_PERF`: a `tnPerf` JSON-ja (pl. a nyugalmi kép kapcsolója). A WebDriver dupla kattintást nem tud adni (`detail` mindig 1): a táblázatszerkesztés ilyenkor a helyi menü „Cellák szerkesztése” pontjával nyílik (`tableMenu`). A régi rajzolóval való összevetés megszűnt (az összevető lépések önmagukkal vetnek össze) | a DOM-szerződés változik; a Safari ablaka nem látszik (0 képkocka: megáll) |
| `chrome-reflow.mjs [LAP] [konténer]` | újratördelődik-e a konténer szövege a konténer húzása közben | a konténer szövegének elemei (`g[data-node] text`) változnak |
| `chrome-layers.mjs LAP [?query]` | kompozitor-rétegek száma és a legnagyobb rétegek nyugalomban és kijelölés után | a CDP `LayerTree` változik |
| `chrome-visual.mjs [LAP ...]` | képi összevetés két beállítás között (alapból élő HTML ↔ nyugalmi kép; `TN_A` / `TN_B`: tetszőleges `tnPerf`): az eltérő képpontok aránya és helye | – |
| `chrome-load.mjs` | betöltés hidegen és melegen: első kép, a dobozok megjelenése, kattintható állapot, átvitt adat, kérések; memória, DOM-elemszám | – |
| `chrome-zoom.mjs` | görgős, lassú, gyors nagyítás és a nagyítás vége (az utolsó görgőesemény utáni leghosszabb képkocka) | a nagyítás nem görgő a vászon üres pontján |
| `node-rebase-bench.mjs [LAPFÁJL] [ISMÉTLÉS]` | **a fogadó összefésülésének költsége** böngésző nélkül: egy megérkező különbség átvétele a teljes és a szűkített úton (`tnPerf.scopedRebase`), a két eredmény egyezésével. |
| `select-size-check.mjs [LAP] [N=5,10]` | **a kijelölés válaszának mérete** teljes és szűkített (`slim`) formában N virtuális résztvevő mellett (futó tesztmódú szerver kell). |
| `chrome-sync-peer.mjs [LAP]` | **két Chrome ugyanazon a lapon** (működési próba, nem mérés): a mentés különbség, más húzása / csoportos húzása / átméretezése / gépelése menet közben látszik, csoportzár, megszakítás, szerverállapot, JS-hibák; tesztmódú szerver kell | változik a közös szerkesztés (mentés, mozgáskeretek, foglalás) |
| `sync-check-sheets.mjs [MAPPA]` | **a szinkronellenőrzés két kódolója** (Swift a szerveren, JS a kliensen) ugyanazt a lapkódot adja-e a helyi adatmappa minden lapjára (virtuális résztvevő, nem módosít); alap: `test`. A terheléses próba (`node-collab-load.mjs`) a végén a szerver ítéletét is kiírja, `--corrupt`: mesterséges eltérés és a javítás ellenőrzése. |
| `THINKNODES_SAVE_LOG=1` (a szerver környezetében) | **egy mentés szakaszainak ideje** a szerver hibakimenetén (`save: különbség <lap> összesen … ms`, utána a szakaszok: várakozás a lap zárjára, betöltés, mentés és szétküldés; és a tároló része: mennyi fut a közös zár alatt). A `THINKNODES_LIVE_LOG=1` azt mutatja, mi vált ki teljes lapírást. | – |
| `THINKNODES_LOCK_LOG=50` (a szerver környezetében) | **ki tartja sokáig a tároló közös zárját**: a megadott ms-nál (alap 50) hosszabb zártartásról vagy várakozásról egy sor a szerver hibakimenetén (`lock: <függvény> tartotta … ms, várt rá … ms`). Ebből látszik, melyik művelet akasztja meg a többi kérést (2026-12-13: a lapok első beolvasása újraindulás után). |
| `THINKNODES_COST_PROBE=1` + a `saveCostProbe` Swift-teszt | a mentés lépéseinek költsége az 1000 dobozos lapon (`COST …` sorok: ellenőrzés, összevetés, ujjlenyomat, teljes mentés) | – |
| `chrome-dragdelay.mjs [LAP] [?query] [darab]` | **a húzás indulási késése**: lenyomás → az első képkocka, amelyen a doboz elmozdult, és → amelyen kijelöltnek látszik (medián, max); `TN_LAG=ms`: mesterséges hálózati késés a foglalás kérésére (`/api/presence`) | változik a foglalás címe vagy a doboz `own-selected` jelzője |
| `chrome-dragstart.mjs [LAP] [?query] [darab] [ablak ms] [tartás ms]` | mi fut a lenyomás utáni első ~350 ms-ban: a főszál lépései időrendben (eseménykezelő, képkocka-visszahívás, stílus – elemszámmal –, elrendezés, festés, újrarétegezés), a JS vezető függvényei és a stílusváltozás kiváltói (`TN_MIN` µs: a kiírás küszöbe, `TN_TOP`: függvények száma) | a Chrome nyomkövetési eseménynevei változnak |
| `chrome-drag.mjs` | egy doboz, téglalapos kijelölés, csoport, konténer húzása (indulás és elengedés késése külön); Alt / Ctrl lenyomása; vonalvég áthúzása; új vonal (Ctrl + húzás) | változnak a gesztusok (útmutató) vagy a `recorder.js` segédei |
| `chrome-table.mjs` | táblázat: görgetés megjelenítve és szerkesztve, cellakijelölés késése, tartomány húzása | a táblázat osztályai (`.tn-table-scroll`, `.tn-table.tn-editing`, `.node-note`) változnak |
| `chrome-type.mjs` | gépelés doboz szövegében (Alt + dupla kattintás) és szövegfájlban (dupla kattintás): billentyű → képkocka | változik a helyben szerkesztés megnyitása |
| `chrome-idle.mjs`, `safari-idle-wd.py` + `Public/bench-idle.js` | üresjárati CPU változatonként (`?bench=NÉV&list=NÉV&hold=1`) | a kikapcsolt elemek osztályai változnak (`.canvas-aurora`, `.node-motion`, `wire-motion-*`, `.canvas-grid-draw`) |
| `chrome-pan.mjs`, `safari-pan.py` + `pan-plan.js` | összetett pásztázás 100%-on, hideg / meleg kör (`TN_TRACE=kör`: hosszú feladatok) | a pásztázás nem üres vászon húzása, vagy megszűnik a `.canvas-area.__zoom` (d3) |
| `chrome-hitch.mjs`, `chrome-first.mjs` | első kijelölés / mozgatás / pásztázás; a legelső kattintás profilja és kérései | változik a `recorder.js` felülete (`__perf.nodes`, `emptyPoint`, `latencies`) |
| `recorder.js` | a lapba töltött képkocka-rögzítő és **mérőfelület** (`window.__perf`): a forgatókönyvek a szerkesztő DOM-ját csak ezen át érik el | a DOM-szerződés (lent) változik – ilyenkor csak ezt a fájlt kell követni |
| `editor-anim-probe.js` | futnak-e a `tn-*` animációk, igazítva vannak-e, a pötty a vonalon van-e | változnak az animációk osztály- vagy kulcskockanevei |
| `anim-probe.*` + `Public/bench-anim.svg` | CSS-animációs képességek böngészőnként | csak új animációtípus bevezetésekor kell |
| `perf.py` (+ `summary.py`) | régi Safari-forgatókönyvek nagy lapon (`p300`) | a régi forgatókönyvek elemazonosítói változnak |
| `idle.mjs`, `trace-idle.mjs`, `layers.mjs` | fej nélküli Chromium: csak trend és nyomkövetés, abszolút szám nem | – |
| `safari-idle.py`, `safari-url-idle.py` | WebDriver nélkül (csak ha a Safari elöl van) / tetszőleges címek | – |
| `safari-web-states.py`, `remote-drag.mjs` | Safari, **működési** ellenőrzés: a .web három állapota (aktív / felfüggesztett / passzív), kiszorítás képpel, Esc, képkészítés; egy Chrome-résztvevő (`remote-drag.mjs`) dobozt húz, a Safari képkockánként követi (simítás) | változik a `__webProbe` felület, a `webSuspended` vagy a mozgásüzenetek simítása |
| `safari-web-cover.py` | Safari, **működési** ellenőrzés: nyugalomban élő oldal minden léptékben, zoom közben színes keret, egyszeri betöltés | a `suspendLive` / `settleLive` változik |
| `safari-web-select.py LAP [tnPerf]` | Safari: élő doboz kijelölése, használata, megszüntetése álló vászonnál, majd nagyítás és visszatérés – fps, leghosszabb képkocka szakaszonként | az élő ablak útja változik |
| `web-states-probe.mjs` | élő weboldal a vásznon – **működési** ellenőrzés (nem mérés) valódi Chrome-ban a `web-live` próbalapon: saját előnézet (a böngésző tárában, feltöltés nélkül), a három állapot (aktív / felfüggesztett / passzív, kiszorítás képpel, Esc), előadás-követés két résztvevővel | változik a `__webProbe` felület, a `webSuspended`, az előnézet tárolása vagy a próbalap (`make-data.mjs webLive`) |
| `chrome-offline.mjs` (`TN_RETURN=1`, `TN_SEQ=1`), `safari-offline.py` | kapcsolatvesztés: DOM-változások, képbetöltések, kérések a szerver leállítása alatt és visszatérése után (a szervert kívülről kell leállítani / elindítani) | a jelenlévők sávjának osztályai (`.participants`, `.connection-lost`) változnak |

Ha egy eszköz hibát ad, vagy egy változat `[0 animáció]`-t, hiányzó elemet vagy gyanúsan 0%-ot jelez, előbb az eszközt kell javítani, csak utána szabad a számokban megbízni.

**DOM-szerződés (a mérőeszközök ezt feltételezik; a rajzoló cseréjekor az új rajzolónak is tartania kell, különben a `recorder.js`-t kell hozzá igazítani):**

| Elem | Mire használja a mérés |
|---|---|
| `.canvas-area` (a d3-zoom gazdája, `__zoom`: `k`, `x`, `y`) | nézet, a látható terület határa; a jobb oldali 420 képpontos sáv a panelé |
| `.editor-canvas` (a vászon gyökere: a látható területet kitöltő elem) | üres vászonpont keresése (`emptyPoint`), a görgőesemény célpontja, a pásztázási terv határai (`pan-plan.js`) |
| `[data-node]` + `[data-type]`, benne `.node-surface` / `.junction-surface` / `.node-file` | dobozok helye és típusa (`nodes`, `node`, `firstNode`), betöltés jele (`chrome.mjs open`) |
| `[data-node].has-children` | konténer fogási pontja (`container`) |
| `[data-node].own-selected` | a saját kijelölés (`selectedCount`, `selectedPoint`) |
| `[data-edge].wire`, benne `.wire-hit` (`getTotalLength`, `getPointAtLength`, `getScreenCTM`) | vonalvég fogási pontja (`edgeEnds`), vonalak száma |
| `.node-html[data-node-part]` és `svg.node-top[data-node-part]`: a HTML-tartalmú (kijelölt, szerkesztett, fájl-) doboz HTML-rétege és felső rétege a doboz SVG-je mellett, a `data-node-part` a doboz azonosítója (2026-12-07 óta nincs `foreignObject`) | az üres pont keresése kihagyja, a találat gazdája (`ownerId`), a doboz szövege és görgethető tartalma |
| `[data-node-part] .node-note` (görgethető tartalom), `.tn-table-scroll`, `.tn-table.tn-editing tbody td` | táblázat görgetése, cellák (`table.*`) |
| a fókuszban lévő `textarea` / `[contenteditable]` | helyben szerkesztés (`editable`) |
| `.canvas-aurora`, `.node-motion`, `wire-motion-*`, `.canvas-grid-draw` | az üresjárati változatok (`bench-idle.js`) |
| `.participants`, `.connection-lost` | kapcsolatvesztés (`chrome-offline.mjs`) |

Kapcsolók címből: a szerkesztő a `localStorage.tnPerf` mellett a `?tnPerf=<JSON>` címparamétert is olvassa (a cím felülír); a futtatók `[?query]` paramétere ezzel választ rajzolót és változatot (pl. `'?tnPerf={"overscan":2}'`).

---


A `perf` ágon készült, 2026-11-24-én beolvasztva a `main`-be az alapbeállításokkal. Mérés: Safari 18.6, release szerver, tesztmód, ideiglenes mérő-adatmappa
(`server/.build/perf-data`, sosem a valódi `projects`). A mérőeszközök: `server/Tests/Perf/`.

## Hogyan mérünk

- `node Tests/Perf/make-data.mjs` – mérőprojektek: `p300` (376 doboz, 434 vonal), `p1000` (1202 doboz, 1434 vonal), `p1000-glass`
  (a `p1000` tartalma Liquid Glass témával), `tabla` (1000×30-as és kisebb táblázatok). `web-live`: élő weboldalak próbalapja
  (négy élő .web doboz – statikus, animált, reszponzív oldal –, horgonyos vonalak). Mindegyikben doboz, konténer, kép, szöveg- és CSV-fájl, táblázat, nyíl, csomópont,
  animált, áttetsző, elmosott és kiemelt elemek.
- Szerver: `.claude/launch.json` → `thinknodes-perf` (release, `--test`, a mérő-adatmappával).
- `python3 Tests/Perf/perf.py CÍMKE --sheet p300 [--only pan_fast,select,…] [--perf '{"overscan":0.5}']` – Safarit vezérel
  WebDriveren (valódi egéresemények), a lapon a `recorder.js` rögzíti a képkockaidőket. Kell hozzá a Safari
  „Távoli automatizálás engedélyezése” beállítása. Összefoglaló: `… | python3 Tests/Perf/summary.py [--timeline]`.
- Többfelhasználós mérés: egy másik böngészőben a `Tests/Perf/peer.js` `peer(30000)` függvénye jelöl ki és húz dobozokat,
  közben `perf.py … --only peers`.
- A szerkesztőben opcionális számlálók vannak (`tally`, `timed`): csak akkor mérnek, ha a rögzítő be van töltve.
- Pásztázás / nagyítás emberi mozdulatokkal (2026-12-14): `TN_FRONT=1 python3 -u Tests/Perf/safari-human.py LAP [körök] [mag] ['tnPerf JSON']`
  (Safari, ez a mérvadó: a felhasználó böngészője) és `TN_TRACE=1 node Tests/Perf/chrome-human.mjs LAP [körök] [mag] ['tnPerf JSON']`
  (Chrome, a ténylegesen megjelenített képkockákkal). Szakaszos jobb gombos húzások a tartalom felé, lépcsős kicsinyítés és
  azonnali visszapásztázás, 500%, 3–5 képernyőnyi pásztázás, kicsinyítés és azonnali pásztázás. Az ablak alapból
  2520×1380 (az 5K-s kijelző teljes képernyője – kisebb ablakban a hibák nem jönnek elő). Kizárásos kísérlet:
  `TN_CSS='szabály'` / `TN_JS='aszinkron függvénytörzs'` (a szabály a lap saját stíluslapjába kerül, mert a CSP a beszúrt
  `<style>` elemet letiltja – a jelentés kiírja, hány szabály érvényes); nyers adat: `TN_DUMP=fájl.json`.
- Ha a hosszú képkockában nincs szkript (Safari): a laprajzoló folyamat mintavétele megmutatja, mit csinál a böngésző –
  `sample <a legtöbb CPU-t használó com.apple.WebKit.WebContent pid-je> 38 1 -file ki.txt` a mérés alatt.

Mutatók: fps; a 25 / 50 ms-nál hosszabb képkockák száma (akadás); a leghosszabb képkocka; kijelölésnél a késés a
lenyomástól a következő kirajzolt képkockáig.

## Mit találtunk (Safari)

1. **Minden doboz és vonal újrarajzolódott szinte bármire.** A dobozok és vonalak rajzolása közvetlenül olvasta a közös
   állapotot (kijelölés, jelenlévők, mozdulat, Alt/Ctrl, keresés, konténer-célpontok). Egy doboz húzásakor egérmozdulatonként
   mind a 376 doboz, kijelöléskor a dobozok és vonalak is, másik felhasználó húzásakor másodpercenként 30-szor a teljes vászon.
2. **A vászon gyökerén változó stílus megakadást okoz.** A CSS-transzform be- és kikapcsolása (none ↔ matrix) 40–70 ms; a
   húzás-kurzor attribútuma és a `--zoom-step` változó a teljes vászon (10 000 elem) stílusát újraszámoltatta (30–60 ms).
   Ez adta a pásztázás és húzás eleji/végi akadást és a kijelölés késését. Mátrixról mátrixra váltani ingyen van.
3. **A háttérrács SVG-mintája drága.** Külön rétegként minden képkockában újrafestődött (nagyításnál egyre lassabban: ez volt
   a nagyítás fő lassítója), a vászon rétegében pedig a nézet minden rögzítését ~135 ms-mal lassította.
4. **Transzformált réteg alatt a HTML-tartalom (foreignObject) változása a teljes réteget újrafesti.** Ezért a nyugalmi
   transzform táblázatszerkesztés közben kikapcsol.
5. **Szűrők húzás közben.** A saját kijelölés glow-ja elemenként egy SVG-szűrő; csoport húzásakor ez ~100 ms képkockánként.
6. **Mentés után minden vonal újrarajzolódott** (a vonalak a teljes dobozlistától függtek).
7. Safari-sajátosság: a `position`-nel, `contain`-nel vagy más módon rétegződő elem foreignObject-ben nem kattintható
   nagyított vásznon (ezért nem használható a `contain: strict` gyorsítás). 2026-12-07 óta nincs foreignObject: a doboz
   HTML-je külön rétegben van (`.node-html`), a natív görgetősáv Safariban is húzható.

## Változatok (commitok a `perf` ágon, egymásra épülnek)

| Változat | Tartalom |
|---|---|
| A | Célzott állapot dobozonként és vonalanként (`nodeUi` / `edgeUi`, `syncUi`): csak az érintett elem rajzolódik újra. |
| B | A réteg nyugalomban is transzformált (egységmátrix), a transzform a vásznat körülvevő rétegen van; kurzor-pajzs a gyökér-attribútum helyett; a „mozgás” jelző csak dobozhúzásnál. |
| C | Háttérrács CSS-háttérként saját rétegben; nagyítástól független fogantyúk és találati sávok (`non-scaling-stroke`). |
| D | Egérmozdulatok képkockánként egyszer; vonalanimációk szünetelnek mozgás közben; saját kijelölés glow-ja kikapcsol húzáskor; táblázatszerkesztő: kulcsolt sorok, nagyobb virtuális ablak. |

### Kapcsolók (kísérletezéshez, újratöltés után érvényes)

`localStorage.tnPerf = '{"overscan":1.5}'` a böngésző konzoljában; törlés: `localStorage.removeItem("tnPerf")`.

| Kulcs | Alap | Más értékek |
|---|---|---|
| `shield` | `true` | `false`: húzás-kurzor a vászon attribútumával (régi). |
| `moving` | `"gesture"` | `"all"`: pásztázásnál és nagyításnál is (régi); `"none"`: soha. |
| `grid` | `"draw"` | `"css"`: csempézett CSS-háttér (2026-11-24-ig az alap; Safariban nagyítás közben ugrál, mert a csempe mérete egész képpontra kerekül); `"none"`: nincs rács. |
| `gridPad` | `200` | (`grid: "draw"`) a rajzolt rács vászoneleme oldalanként ennyi képponttal nagyobb a látható területnél; mozdulat közben a CSS-transzformja követi a nézetet, újra csak akkor rajzolódik, ha a látható terület kilógna belőle vagy a nagyítás érdemben eltér. `0`: minden képkockában újrarajzol (régi). |
| `coalesce` | `true` | `false`: minden egérmozdulat külön feldolgozva (régi). |
| `pause` | `true` | `false`: az animációk mozgás közben is futnak (régi). |
| `lift` | `true` | A húzott dobozok (egy doboz, csoport, konténer a tartalmával) a saját elemükön kapnak eltolást, amelyet a grafikus kártya mozgat; a modellbe a mozdulat végén kerülnek. `false`: minden képkockán a modellben mozognak, és újrarajzolódnak. |
| `liftLayer` | Chrome: `true`, más: `false` | A húzott elem saját rétegen mozog (`will-change`). Safariban a réteg keletkezése és megszűnése a teljes lapot újrafesti (PERF.md „Safari: a doboz elengedése”). |
| `liftLimit` | `150` | Safari (a `liftLayer` megadása nélkül): a húzott elem akkor kap saját réteget, ha a nézetben legfeljebb ennyi doboz látszik (PERF.md „Safari: a húzott elem rétege a nézettől függ”). |
| `liftLive` | be | Safari: a `liftLimit` feltétele az élő nézet dobozait is számolja (nem csak a legutóbb rögzítettét); `false`: a régi viselkedés (docs/kicsinyites-akadas-plan.md). |
| `liftPlain` | `false` | Safari: `true` esetén az egyedül húzott egyszerű doboz is saját réteget kap (régi; lassabb indulás). |
| `batchLean` | be | Nagy csoport húzása: gyors befogadó-keresés, a belső vonalak és fogantyúik nem rajzolódnak képkockánként; `false`: régi (docs/csoport-huzasa-plan.md). |
| `dragGhost` | `"auto"` | Lassú (~30 fps alatti) csoportos húzásnál egyszerűsített húzókép; `true`: 8 doboztól mindig, `false`: soha (docs/csoport-huzasa-plan.md). |
| `lod` | `true` | Részletességi szintek (`data-lod` a világon): nyugalomban 36% alatt a szokásos, 18% alatt a nagy (≥ 24) betűs szöveg, a doboznév, megjegyzés, vonalfelirat, fájlnév, nyugalmi kép, árnyék, fény és udvar nem rajzolódik; mozdulat közbeni újrarögzítéskor (Safari) a küszöb 60% / 30%. A saját kijelölésű doboz mindig teljes. `false`: ki (PERF.md „Kicsinyítés … 2026-12-14”). |
| `lod` (táblázat, CSV) | – | A táblázat és a CSV nem a lap szintjével, hanem dobozonként tűnik el: ha a betűje a képernyőn kisebb, mint 3,25 px (13-as betű 25%-on; mozdulat közben 60/36-szor szigorúbb). Helyette egyszerűsített kép: belső keret, táblázatikon, fájlnév (`editor.js` farGrid / renderGridFar, `data-grid-far`, 2026-12-18). `lod: false` ezt is kikapcsolja. |
| `textLines` | `"commit"` | A részletességi szintek (`lod`) által elrejtett szöveg helyén soronként egy sáv (`text-lines.js`, a bélyegkép sávjaival egyező): nyugalomban 36%, nagy betűnél 18% alatt, Safariban a mozdulat közbeni újrarögzítéskor 60 / 30% alatt. `"start"` / `true` (próba): minden kicsinyítés kezdetén vált, a lépcsős kicsinyítést lassította. `false`: ki, a szöveg helye üres. |
| `animLayer` | Safari: `"auto"`, Chrome: `false` | Az animált vonalrészek (futó pötty, mozgó szaggatás) külön, legfelső rétegben, saját kompozitorréteggel (`.wire-layer.animating`): egy animációs lépés csak ezt festi. `"auto"`: csak ha az animált vonalak száma legfeljebb a dobozok és vonalak 10%-a; `true`: mindig; `false`: ki. Következmény: az animált rész a dobozok fölött fut (PERF.md „… vonalanimáció – 2026-12-14”). |
| `wireStill` | `0.15` | Ennél kisebb nagyításon (15%) a vonalak animációja áll (`data-still`): kicsiben nem látszik, de Safariban minden lépése a látható lapot festi újra (PERF.md „Táblázat margó nélkül, Safari minimális betűméret, álló vonalak”). |
| `movingLayer` | Chrome: `"gesture"`, más: `"always"` | A mozgó vonalak rétege csak a mozdulat alatt létezik (`"gesture"`) vagy állandóan (`"always"`; Safariban a be- és kikerülése a teljes lapot újrafestette). |
| `raisedLayer` | `"always"` | A felső vonalréteg (kijelölt vonal, kijelölt doboz vonalai) állandóan megvan (`"always"`), vagy csak kijelöléskor (`"selection"`). A kijelölt doboz vonalai húzás közben is itt maradnak, nem költöznek a mozgó rétegbe (Chrome, `test/perf/doboz-1000`: 67 ms, előtte 65 ms; tájékoztató). |
| `raisedLimit` | `150` | Legfeljebb ennyi, kijelölt dobozhoz kötött vonal kerül a felső rétegbe. |
| `movingLow` | `"always"` | A dobozok alatt futó (legalsó rétegbeli) mozgó vonalak rétege (2026-12-12 óta a vonal a dobozok alatt fut) állandóan megvan (`"always"`), vagy csak a mozdulat alatt (`"gesture"`). A jelenet elejére kerülő réteg keletkezése a húzás indulását lassította (Chrome, `test/perf/doboz-1000`: 68 → 74 ms; állandóan 65 ms; tájékoztató, nem hiteles mérés). |
| `overlay` | `"canvas"` | A többiek egérmutatói és a kijelölő téglalap a vászon fölötti canvasra rajzolódnak (a lézer canvasa, `laser.js addPainter`). `"svg"`: a vászon-SVG-ben (régi; minden mozdulatuk a vászon festését váltja ki). |
| `renderer` | – | Megszűnt (2026-12-01): egyetlen rajzoló van (világkonténer, dobozonként külön SVG-elem, vonalrétegek; lásd „Az új („dom”) rajzoló”). A régi, egy vászon-SVG-s rajzoló kódja és a kapcsolói (`overscan`, `rest`, `layer`, `sharp`, a `grid` `"separate"` / `"canvas"` módja, a húzási réteg) törölve; a lenti régebbi mérések „régi” oszlopai erre vonatkoznak. |
| `optimistic` | `true` | `false`: a doboz húzása és a kijelölés megjelenése megvárja a szerver foglalását (régi; méréshez). |
| `steady` | `true` | `false`: a rétegek transzformja közvetlen stílusírással (Chrome-ban képkockánként újrarétegezés). |
| `cull` | `true` | `false`: a képernyőtől távoli dobozok is rajzolódnak. |
| `contentRest` | `"html"` | `"img"`: a tartalmas dobozok (szöveg-, kód-, CSV-, táblázatfájl, grafikon) nyugalomban a szerver képét mutatják (`/api/box-svg`), élő HTML csak kijelölve / szerkesztve. Lásd „Tartalmas dobozok nyugalmi képe”. |
| `webLive` | `true` | `false`: nincs élő weboldal a vásznon – minden .web doboz az előnézeti képet mutatja. |
| `webPictures` | `false` | `true`: a kiszoruló élő ablak látott állapotáról helyi kép készül (2026-12-16 óta alapból nem). A megosztott képre (új doboz, átméretezés: `autoSnapshot`) nem hat. |
| `webCover` | `"color"` | Léptékváltáskor az élő oldal helyén a háttérszínével kitöltött keret (2026-12-16 óta Chrome-ban is); `"none"`: az oldal látszik. |
| `webPan` | Safariban `"peer"`, Chrome-ban `"none"` | Pásztázáskor is keret minden élő oldalon, ha az utóbbi 5 mp-ben valamelyiken más dolgozott; `"all"`: mindig; `"none"`: soha. |
| `hideIdle` | Safariban `true` | Élő oldal mellett az üres állandó vonalrétegek (mozgó, felső) rejtettek; a doboz, vonal vagy fogantyú lenyomásakor megjelennek. |
| `webEffects` | Safariban `true` | Léptékváltáskor az élő oldal elmosásai, szűrői és saját rétegei szünetelnek a megállásig. |
| `webCalm` | `400` | A vászon megállása után ennyi ms-mal jön vissza az első élő oldal. |
| `webSuspended` | nincs korlát | Csak méréshez: a felfüggesztett (memóriában tartott) élő ablakok legnagyobb száma; `0`: a kijelölésből kikerült azonnal kiürül. |
| `webBudget` | nincs korlát | Csak méréshez: a betöltött élő ablakok becsült memóriakerete MB-ban (25 MB + 20 MB / 1000 elem); efölött a legrégebben használt kiürül. |
| `motionLerp` | `true` | `false`: más felhasználó dobozmozgatása simítás nélkül, üzenetenként ugrik (a 2026-12-03 előtti működés). |
| `rate` | – | A mozgásüzenetek üteme ms-ban ezen a kliensen (próbához; alapból a szerver `--rate` értéke). |
| `syncCheck` | `true` | `false`: nincs szinkronellenőrzés (a lap tartalomkódja nem megy a hosszú lekérdezéssel, eltérésnél nincs csendes újratöltés). |
| `syncProbe` | – | `true`: mérőfelület a szinkronellenőrzés próbáihoz (`window.__syncProbe`: `state()`, `corrupt(doboz, dx)` – mesterséges eltérés; `chrome-sync-peer.mjs`). |
| `typingSave` | `500` | A gépelés üteme ms-ban (az első leütéstől; 100–5000): ennyi időnként megy a gépelt szöveg élő kerete a többieknek (mentés nélkül), illetve – ahol élő keret nem mehet – a mentés. |
| `scopedRebase` | `true` | `false`: a megérkező különbségnél és a saját mentés válaszánál mindig a teljes lap fésülődik össze (a 2026-12-13 előtti működés; mérő: `node Tests/Perf/node-rebase-bench.mjs`). |
| `typingLive` | `true` | `false`: gépelés közben élő keret helyett mentés megy a gépelés ütemében (a 2026-12-13 előtti működés). |
| `typingIdle` | `5000` | Gépelés közben ennyi ms szünet után megy biztonsági mentés (500–60000); `0`: nincs, csak a mező elhagyásakor ment. |
| `webProbe` | – | `true`: mérőfelület a próbaszkripteknek (`window.__webProbe`: állapotok, pillanatkép; `web-states-probe.mjs`, `safari-web-states.py`). |

A régi, egy vászon-SVG-s rajzoló és a hozzá tartozó kapcsolók 2026-12-01-én megszűntek (nem kapcsolhatók vissza).

## Eredmények (régi = `main` kliens, új = `perf` alapbeállításokkal)

### 300 doboz (`p300`)

| Forgatókönyv | Régi | Új |
|---|---|---|
| Lassú pásztázás | 53,6 fps; 4 képkocka > 50 ms; max 100 ms | 60 fps; 0; max 22 ms |
| Gyors, nagy pásztázás | 49 fps; 4 > 50 ms; max 98 ms | 60 fps; 0; max 20 ms |
| Lassú nagyítás | 16,7 fps; 41 > 50 ms; max 271 ms | 53,4 fps; 3; max 123 ms |
| Gyors nagyítás | 20 fps; 35 > 50 ms; max 331 ms | 46,1 fps; 9; max 91 ms |
| Doboz kijelölése (késés) | 108 ms (max 164) | 26 ms (max 43) |
| Egy doboz húzása | 53,8 fps; 25 képkocka > 25 ms | 60 fps; 2 |
| Téglalapos kijelölés | 39,4 fps; 98 > 25 ms | 55,3 fps; 5 |
| Csoport húzása (15–17 doboz) | 17,4 fps; 119 > 50 ms | 48 fps; 1 |
| Táblázat görgetése (megjelenítés) | 60 fps | 60 fps |
| Táblázat görgetése (szerkesztés) | 43,8 fps; 36 > 25 ms | 51,3 fps; 12 |
| Cella kijelölése (késés) | 44 ms | 44 ms |
| Cellatartomány húzása | 49,5 fps; 41 > 25 ms | 45,7 fps; 49 (nem javult) |
| Másik felhasználó húz, mi figyelünk | 36,1 fps; 62 > 50 ms | 60 fps; 0 |
| … közben pásztázunk | 35,3 fps; 49 > 50 ms | 60 fps; 0 |
| … közben kijelölünk (késés) | 166 ms (max 295) | 23 ms (max 43) |

### 1000 doboz (`p1000`)

| Forgatókönyv | Régi | Új |
|---|---|---|
| Nyugalom (60 animált vonal fut) | 37,3 fps | 47,1 fps |
| Lassú pásztázás | 27,4 fps; 35 > 50 ms; max 272 ms | 53,5 fps; 2; max 133 ms |
| Gyors, nagy pásztázás | 20,7 fps; 19 > 50 ms; max 235 ms | 50,9 fps; 0; max 49 ms |
| Lassú nagyítás | 10,7 fps; 57 > 50 ms; max 427 ms | 43,5 fps; 8; max 194 ms |
| Gyors nagyítás | 9,8 fps; 69 > 50 ms; max 480 ms | 23,9 fps; 32; max 186 ms |
| Doboz kijelölése (késés) | 312 ms (max 356) | 28 ms (max 54) |
| Egy doboz húzása | 31,4 fps; 25 > 50 ms | 56 fps; 2 |
| Téglalapos kijelölés | 17,9 fps; 96 > 50 ms | 41,8 fps; 6 |
| Csoport húzása | 8 fps; 123 > 50 ms | 24,8 fps; 23 |

Újrarajzolások száma 300 doboznál (A változat): 12 kijelölés alatt 14 288 → 17 doboz; egy doboz húzása alatt 24 816 → 63;
mentés után 434 → 1–4 vonal.

### A puffer mérete (B változaton mérve, gyors pásztázás, 300 doboz)

| `overscan` | Újrarajzolás mozdulat közben | Megjegyzés |
|---|---|---|
| 0,25 | 4 | mindegyik egy ~50–60 ms-os képkocka |
| 0,5 | 4 | |
| 1 (alap) | 0–2 | |
| 2 | 0 | 5×5 képernyőnyi réteg: a memóriaigény kb. 2,8-szorosa az alapnak |

Egy újrarajzolás ideje nem függött érdemben a puffer méretétől, ezért a nagyobb puffer ritkább akadást jelent, a memória
rovására. A Safari nem adja meg az eszköz memóriáját (`navigator.deviceMemory` nincs), így automatikus méretezéshez más
jel kell (pl. a képernyő mérete és a `devicePixelRatio`).

## 2026-11-24 esti mérés (Safari 18.6, `p300`)

Új forgatókönyvek (egyszeri mérőszkript, nem része a `perf.py`-nak): egérgörgő-kattanások (200 ms-onként egy esemény), szakaszos nagyítás 100% fölött, táblázat húzása 700 képpont széles dobozzal.

| Forgatókönyv | Előtte | Utána |
|---|---|---|
| Egérgörgős nagyítás, kis nagyítás (minden doboz látszik) | 51,8 fps; 10 képkocka > 50 ms; max 134 ms | 59,5 fps; 1; max 59 ms |
| Egérgörgős nagyítás, 100% fölött | 59,2 fps; 1 > 50 ms | 59,5 fps; 1 |
| Gyors nagyítás (`zoom_fast`) | 46 fps; 6 > 50 ms; max 115 ms | 59,4 fps; 0; max 27 ms |
| Lassú nagyítás (`zoom_slow`) | 46,6 fps; 3 > 50 ms | 50,8 fps; 1 |
| Szakaszos nagyítás 100% fölött | 57,4 fps; 8 > 50 ms | 59,6 fps; 1 |
| Táblázat húzása (első, kijelöléssel) | 39,5 fps; max 382 ms | 59,5 fps; max 47 ms |
| Táblázat húzása (már kijelölve) | 51,6 fps; max 213 ms | 58,8 fps; max 46 ms |

- A nagyítás javulása a görgős rögzítés halasztásából jön (`wheelCommit`, alap 300 ms; 0 = régi viselkedés).
- A rács módja (`draw` / `css`) és az élesítés (`sharp`) egyik forgatókönyvben sem változtatott az eredményen.
- `overscan` 0,5 / 1 / 2 / 3: sebesség azonos; memória (`footprint`): a lap folyamata 163 / 163 / 165 / 165 MB betöltve, a grafikus folyamat 288 MB mindegyiknél. A korábbi „2,8-szoros memóriaigény” ezzel a módszerrel nem látszik (a réteg csempézett, csak a látható rész körül van háttértár).
- Táblázat húzása: a szkriptidő 295 → 6 ms (a táblázat fája nem épül újra képkockánként), a kijelölés- és elengedés-akadás a nagy felületű glow-szűrő elhagyásával szűnt meg.

## Ami nem javult vagy nyitva maradt

- **Nagyítás vége:** a nézet rögzítése nagyítás után még 80–190 ms-os képkocka (új méretarányon minden újrafestődik).
- **Táblázatszerkesztés:** a görgetés ~50 fps, a cellakijelölés késése (44 ms) és a tartomány húzása nem javult. A kizárásos
  próbák (ragadó fejléc, görgetősáv, rétegtranszform) nem mutatták meg az okot.
- **Alt / Ctrl lenyomása** egyszeri ~30 ms (a vászon osztálya változik, teljes stílusszámítás).
- **Animált vonalak nyugalomban:** 60 animált vonalnál 47 fps (mozgás közben szünetelnek).
- **Nem mértük:** csomópont és konténer húzása (a mérőszkript nem találta őket a látható részen), táblázat 1000 dobozos
  lapon, a `tabla` projekt végső futása, Chromium (ott csak működési ellenőrzés volt).
- **Szemmel ellenőrizendő:** a húzás közbeni kurzor (pajzs) Safariban és Chrome-ban; a CSS-rács kinézete a régihez képest;
  a saját kijelölés glow-jának eltűnése húzás közben.

## Betöltés és szerver – 2026-11-25

Mérés: release szerver helyben, `curl`; a megtekintőnél a folyamat mintavételezése (`sample`).

### Elkészült

- **Válasz-tömörítés** a szöveges típusokra (`responseCompression = .enabledForCompressibleTypes`): a szerkesztő első
  betöltése kb. 1 MB-ról a harmadára csökken (`editor.js` 280 → 80 KB, `d3.js` 280 → 93 KB, `vue.js` 103 → 39 KB,
  `app.css` 73 → 18 KB). Ára: `editor.js` kiadása 3 → 10 ms (menet közbeni tömörítés); a 304-es válaszokat nem érinti.
- **Táblázat dobozok HTML-je gyorsítótárazva** (`RenderedTables`, a fájl szövege szerint, 32 tétel / 48 MiB): a megtekintő
  a helyi `a` lapon 87–100 ms → 17 ms. Korábban minden kérés újradekódolta a `.tntable` fájlt (az idő ~70%-a).

### Lehetőségek (nincs megvalósítva)

Szerver:
- **HTTP/2** (`supportVersions`): a szerkesztő kb. 35 fájlt kér (27 modul); HTTP/1.1-en ez böngészőnként 6 párhuzamos
  kapcsolat. Élesben (TLS) kipróbálandó a WebSockettel együtt.
- **Előre tömörített statikus fájlok** (ETag szerint megőrzött gzip): a menet közbeni tömörítés 7 ms / nagy fájl.
- **Megtekintő oldal gyorsítótára** revízió, megjelenítési mód és jogosultság szerint: a maradék 15–17 ms a teljes vászon
  újrarajzolása kérésenként.
- **Fájldoboz törlése mentéskor:** a `usageLocked` a projekt minden munkalapját beolvassa törölt fájlonként; sok lapos
  projektben érdemes egyszer beolvasni kérésenként.
- **Munkalap megnyitása:** a `reconcile` minden betöltéskor kilistázza a mappa mellékleteit; mappa-módosítási idő
  szerint kihagyható.

Kliens:
- **Szűkített d3-csomag – kész (2026-11-25):** `Public/lib/d3-zoom.js` (`zoom`, `zoomIdentity`, `select`, `pointer`),
  280 → 55 KB, tömörítve 93 → 18,6 KB; újraépítés: `deploy/d3-slim.sh`.
  A grafikonok rajzoló csomagja külön fájl (`Public/lib/d3-chart.js`, 39 KB), és csak grafikont tartalmazó lapon töltődik le.
- **`modulepreload`** az `editor.js` importjaira: a modulok most lépcsőzetesen derülnek ki (2–3 körben).
- **`commonmark.js` halasztva** (99 KB): csak markdown-szöveg megjelenítésekor kell. (2026-11-29 óta megszűnt: a dobozok
  szövegének blokkjait a szerver adja – cmark-gfm, `POST /api/text/canvas` –, a böngészőben nincs markdown-elemző.
  2026-12-17 óta a doboz szövege sima szöveg, a végpont is megszűnt.)
- A korábbi nyitott tételek változatlanok („Ami nem javult vagy nyitva maradt”); az új táblázat-fejlécsávok görgetési
  sebessége nincs mérve.

## Üresjárat és első-alkalmas akadások – 2026-11-26 (Liquid Glass lap, Chrome 158 + Safari 18.6)

Probléma: a megnyitott Liquid Glass munkalap a szerkesztőben mozdulat nélkül 130–200% CPU-t vitt; pásztázáskor, az első
kijelöléskor és mozgatáskor „véletlenszerű” akadások.

### Mérőeszközök (Tests/Perf)

- `chrome.mjs`: valódi Google Chrome külön, ideiglenes profillal (a felhasználóét nem érinti), valódi GPU-val, CDP-n;
  CPU a példány folyamatfáján (renderer / GPU / böngésző). `TN_CHROME` a Chrome helye.
- `chrome-idle.mjs LAP [mp] [változatok]`, `safari-idle-wd.py LAP --list …`: üresjárati CPU változatonként. A változatokat a
  `Public/bench-idle.js` kapcsolja (a szerkesztő `?bench=NÉV&list=NÉV&hold=1` címre tölti be). Stílust CSSOM-mal
  (`adoptedStyleSheets`) szúr be: a CSP (`style-src 'self'`) a beszúrt `<style>` elemet tiltja.
- `chrome-pan.mjs`, `safari-pan.py`: összetett pásztázás 100%-on (`pan-plan.js`: a teljes vászon bejárása oda-vissza,
  húzásonként rántás – a táv 60%-a 4 képkocka alatt – majd lassú finomhúzás), hideg és meleg körben; `TN_TRACE=1`: a hideg
  kör hosszú főszál-feladatai.
- `chrome-hitch.mjs` (első kijelölés / mozgatás / pásztázás), `chrome-first.mjs` (a legelső kattintás JS-profilja, kérései).
- Buktató: takart (nem látható) ablakban a Safari a CSS-animációkat leállítja, a SMIL-t nem; a vezérelt ablak legyen elöl.

### Okok és eredmények

| Ok | Chrome | Safari (WebContent) |
|---|---|---|
| SMIL-animációk (4 animált doboz, 4 animált vonal): Safariban animációnként 14–19% CPU (akkor is, ha semmi nem látszik); Chrome-ban minden 60 Hz-es animáció képkockánként a teljes vásznat rajzoltatja (egy futó pötty ~15%) | ~80% | ~66% |
| A háttérfények végtelen CSS-animációja (csak a szerkesztőben volt; a mozgás nem is látszott) | ~17% (GPU) | ~3% + WindowServer 5–10% |
| **Összesen, régi kód** | **94–98%** | **69–71%** (+ WindowServer 17%) |
| CSS-animáció 60 Hz-en | 50% | 45% |
| CSS-animáció, 20 lépés/mp, igazítás nélkül | 29% | 20% |
| **CSS-animáció, 20 lépés/mp, közös ütemre igazítva (új)** | **15%** | **17%** |
| Minden animáció áll („Animációk ki”) | ~1% | ~0% |

- A lépések igazítása a lényeg: ha az animációk lépései nem ugyanarra a pillanatra esnek, együtt megint szinte minden
  képkockára jut változás. Minden szakasz 50 ms egész többszöröse, és a szerkesztő az animációkat a közös idővonal
  nullpontjához állítja (`editor.js queueMotionAlign`); a Chrome a `steps()` lépései között nem rajzol képkockát.
- A letölthető SVG SMIL-t használ (önállóan működik), ugyanazokkal a mértékekkel; az időzítés nem kulcskocka-pontos.
- A kúpos vastag vonal lüktetése a szerkesztőben és az SVG-ben is a kitöltés köré rajzolt, vastagodó körvonal (a Safari a
  CSS `d` tulajdonságot nem animálja).

### Akadások

- **Első lenyomás (kijelölés / pásztázás):** a ping hangjának Web Audio-környezete (`new AudioContext()`) Chrome-ban
  250–290 ms-ig szinkron blokkolt. Most előre generált `Public/ping.wav` szól `<audio>` elemmel (a CSP `media-src 'self'`
  miatt nem futás közben előállított blob). Első kijelölés: 564 ms helyett 27 ms késés, a leghosszabb képkocka 650 helyett
  18,6 ms.
- **Pásztázás vége:** a felengedéskor a nézet azonnal rögzült (`commitView`: teljes újrarajzolás, kényszerített
  elrendezés) – Safariban minden betöltés után az első húzások végén 55–72 ms, Chrome-ban hidegen 83–118 ms. Most a görgős
  nagyításhoz hasonlóan 400 ms nyugalom után rögzül (`perfOptions.panCommit`); egymás utáni húzások között nincs rögzítés.
- Összetett pásztázás 100%-on (34 húzás): Chrome meleg körben hibátlan (60 fps, max 17,9 ms).

## Lézer pointer: SVG helyett canvas – 2026-11-27 (Chrome, p1000, animációk ki)

- A vászon-SVG-ben képkockánként változó elem (lézervonal) minden képkockában festést (~10 ms) és rétegezést
  (`Layerize` / `PaintArtifactCompositor::Update`, ~9 ms) okoz a 20 ezer elemes lapon: rajzolás közben 38–44 fps.
- Külön SVG a vászon fölött (akár `will-change`-dzsel, akár anélkül) rosszabb: a rétegezés képkockánként a teljes lapon
  újrafut (~39 ms), 18 fps.
- `<canvas>` a látható terület méretében: a tartalom változása nem jár festéssel és rétegezéssel, 60 fps. A canvas a
  munkalap képernyő-mátrixával (`getScreenCTM`, a mozdulat közbeni CSS-transzformmal együtt) rajzol, így követi a
  pásztázást; vonal nélkül nincs háttértára és nincs rAF.
- Tanulság: képkockánként változó, nem mentett rajz (lézer, ideiglenes jelölés) canvasra kerüljön, ne a vászon-SVG-be.


## Konténer húzása – 2026-11-27 (Chrome, struktúra-konténer 151 dobozzal)

**Változtatás:** sok tartalmú konténer (legalább 4 tagú húzott csoport, csomópont nélkül) húzásakor képkockánként csak a
konténer helye változik a modellben; a leszármazottai a DOM-ban kapnak közös eltolást (a `transform` attribútum közvetlen
átírásával, Vue-újrarajzolás nélkül). A vonalak és a ledobás a `drawnNode` eltolt helyével számolnak (`liftShift`,
`liftTick`), a modellbe a mozdulat végén íródik (`commitLift`). Kapcsoló: `lift` (fent).

**Mérés** (valódi Chrome, 1600 × 1000, Retina; a konténer saját margójánál fogva, 40 lépés):

| Téma | Közös eltolás | Régi (minden gyermek újrarajzolódik) |
|---|---|---|
| ThinkDefault | 16,9 ms / képkocka (59 fps), leghosszabb 32 ms | 18,8 ms (53 fps), leghosszabb 35 ms |
| Liquid Glass | 600–1100 ms (1–2 fps) | 780–1100 ms (1 fps) |

**Liquid Glass – nyitott:** a fő szál JavaScriptje húzás közben szinte tétlen (profil: 6,7 s-ból 6,5 s üresjárat); az idő a
GPU raszterezésében megy el (nyomkövetés: RasterDecoder / RendererRasterWorker, képkockánként 40–240 ms feladatok). A
Chrome az SVG-n belüli elemeket nem kompozitálja külön, ezért a mozgó csoport teljes területét minden képkockán újra
raszterezi, a téma áttetsző felületeivel, színátmeneteivel és a csoport alatt futó adatvonallal együtt. Kísérletek (CSS-sel,
húzás közben): árnyék / csillogás / keret / háttérfény / szöveg elrejtése nem segített érdemben; vonalak nélkül ~9 fps;
dobozrétegek nélkül 60 fps. A mérések szórnak (a „teljes vászon” nagyítás a konténer helyétől függ), és a gépet erősen
terhelik, ezért félbehagyva. **Javasolt megoldás:** húzás közben a mozgó csoport egy külön, saját rétegű (`will-change:
transform`) SVG-be kerül ugyanabban a vászonrétegben, és csak azt tolja a GPU (raszterezés egyszer a húzás elején és végén);
mérni Chrome-ban és Safariban, rövid, kis terhelésű méréssel.

**Megoldva – húzási réteg (2026-11-28):** drága témában (`liquid()` vagy `graphics.glass`) a húzott csoport (a konténer a
tartalmával) a húzás elején egy külön SVG-be kerül (`DragLayerSvg`, `.drag-layer.active`: `will-change: transform`) a fő
vászon mellett, ugyanabban a vászonrétegben, ugyanazzal a nézettel; a fő jelenetből kimarad (`orderedNodes`). Képkockánként
csak a réteg CSS-transzformja változik (a GPU tolja, nincs újrafestés); a modell (a konténer helye is) a mozdulat végén íródik
(`commitLift`). A csoporthoz kötött vonalak a fő jelenetben maradnak (a `drawnNode` eltolt helyével), húzás közben a csoport
dobozai alatt futnak. Mérés (valódi Chrome, Liquid Glass, 151 doboz, oda-vissza húzás):

| | Húzás közben | Indulás | Elengedés |
|---|---|---|---|
| Húzási réteg | 18,3 ms / képkocka (55 fps) | 266 ms | 400 ms |
| Korábbi (DOM-transzform) | 744 ms (1 fps) | 283 ms | 867 ms |

Nyitva: az indulás és az elengedés egyszeri akadása (a csoport átkerül a rétegbe, illetve vissza: újrarajzolás és egyszeri
raszterezés); Safariban nincs mérve.

## Új rajzolás – alapmérés (2026-11-29, részleges)

A rajzolási terv 0. fázisának alapmérése a **régi rajzolóval** (`render-baseline` = `main` `c44aedc`; a `render-v2` ágon a rajzolás
változatlan), `bench-all.mjs baseline`. Gép: Intel i5-7600 (4 mag), 8 GB, macOS 13; Chrome 158, 1600 × 913-as lap, Retina (2×);
release szerver tesztmódban, friss mérőadatok. **A mérés a felhasználó döntésére félbemaradt:** kész a `p300` (3 futás mediánja,
24 húzásos pásztázás) és a `p1000` (2 futás, 12 húzás); a `p1000-glass` lapról csak a betöltés és az üresjárat; hiányzik a
`LiquidGlass`, a `tabla`, a szerveridők és a teljes Safari-mérés. Nyers adat: `.build/perf-results/baseline-chrome.json`
(nincs a gitben). Pótlás az új rajzoló mérése előtt: `TN_KEEP=1 TN_SHEETS=p1000-glass,LiquidGlass,tabla node Tests/Perf/bench-all.mjs baseline`,
majd `python3 -u Tests/Perf/bench-all.py baseline` – a `render-baseline` címkén vagy `tnPerf.renderer = "svg"` kapcsolóval.

Idők ms-ban, memória MB-ban, CPU a teljes folyamatfa %-a; „késés”: lenyomás → a következő kirajzolt képkocka.

| Mutató | p300 | p1000 | p1000-glass |
|---|---:|---:|---:|
| Betöltés hidegen: első kép / dobozok / kattintható | 448 / 921 / 1457 | 316 / 1270 / 2086 | 424 / 1480 / 2223 |
| Betöltés melegen: kattintható | 769 | 1795 | 3296 |
| Átvitt adat hidegen (KB) | 7157 | 13715 | 13712 |
| Memória: JS-halom / lapfolyamatok / grafikus folyamat | 39 / 693 / 78 | 108 / 1145 / 94 | 118 / 944 / 138 |
| DOM-elemek száma | 9995 | 20972 | 23170 |
| Üresjárat CPU (animációk futnak) | 65% | 158% | 122% |
| Összetett pásztázás 100%-on, hideg: fps / max / > 50 ms | 58 / 35 / 0 | 10 / 151 / 594 | – |
| Összetett pásztázás, meleg: fps / max / > 50 ms | 57,3 / 35 / 0 | 10 / 150 / 593 | – |
| Görgős nagyítás: fps / max / a nagyítás vége | 59,3 / 50 / 33 | 17,5 / 150 / 67 | – |
| Lassú nagyítás: fps / max / vége | 59,6 / 33 / 19 | 17 / 149 / 67 | – |
| Gyors nagyítás: fps / max / vége | 59,5 / 35 / 19 | 17,1 / 149 / 67 | – |
| Első kijelölés késése; sorozatos kijelölés (medián / max) | 31; 13 / 35 | 83; 79 / 84 | – |
| Egy doboz húzása: fps / max / indulás / elengedés | 41,8 / 51 / 37 / 60 | 9,2 / 218 / 113 / 232 | – |
| Téglalapos kijelölés: fps / max | 57,4 / 34 | 16,9 / 150 | – |
| Csoport húzása (4–5 doboz): fps / max / indulás / elengedés | 48,4 / 50 / 29 / 48 | 16,8 / 118 / 21 / 144 | – |
| Konténer húzása (4 gyerek): fps / max / indulás / elengedés | 39,3 / 68 / 38 / 55 | 8,2 / 216 / 108 / 222 | – |
| Alt / Ctrl lenyomásának késése | 65 / 39 | 177 / 171 | – |
| Vonalvég áthúzása: fps / max | 58,5 / 52 | 31,8 / 165 | – |
| Új vonal húzása (Ctrl + húzás): fps / max | 58,2 / 66 | 29,3 / 216 | – |
| Táblázat görgetése megjelenítve / szerkesztve: fps (max) | 60 (19) / 53,5 (50) | – | – |
| Cellakijelölés késése; tartomány húzása fps | 38; 48,4 | – | – |
| Gépelés késése dobozban / szövegfájlban (medián, max) | 23, 35 / 28, 32 | – | – |

Megfigyelések:
- **A `p1000` Chrome-ban minden mozdulatnál ~10–17 fps**, a képkockák ~150 ms-osak, és **nyugalomban 158% CPU** megy el: a 60 animált
  vonal lépései az egész (21 ezer elemes) vászon-SVG-t újrafestetik. A korábbi Chrome-mérések a `LiquidGlass` lapon (70 doboz)
  készültek, ott a pásztázás hibátlan volt; a nagy lapon nem az. Ez a fő érv a 4. pont szerinti felépítés mellett.
- A `p300`-on a nézet mozgatása rendben van (57–60 fps, 0 képkocka 50 ms fölött), a dobozhúzás 42 fps, a konténeré 39 fps.
- Az „Animációk leállítása” melletti üresjárati értékek (23–68%) **nem hitelesek**: a mérő a változat újratöltése közben mért
  (az eszköz javítva, a mérés megismétlendő).
- Eszközpróba közben (nem hiteles mérés): a `p1000` SVG-exportja ~18 mp és 37 MB.

## Egérmutatók és kijelölő téglalap: SVG helyett canvas – 2026-11-29 (render-plan 1. fázis)

- A többiek egérmutatói (`mouse.js`) és a téglalapos kijelölés kerete (`editor.js`) a lézer canvasára kerültek (`laser.js addPainter`:
  a canvas csak akkor kap háttértárat és képkockát, ha van rajzolnivaló). Kapcsoló: `overlay` (fent).
- Működési próba valódi Chrome-ban (LiquidGlass lap, két böngésző): a kép a régivel egyezik (név, avatar, csak avatar; folytonos és
  szaggatott keret); canvas-módban a vászon-SVG-ben nincs kurzor- és keretelem, a nézetréteg (`ViewLayer`) a téglalap húzása közben
  egyszer sem rajzolódik újra (SVG-módban egérmozdulatonként egyszer: 20 mozdulat → 20). A megtekintő (`viewer.js`) változatlanul
  SVG-jelölőket használ.
- **Mérés nincs** (a felhasználó döntésére elhalasztva): pótlandó `bench-all.mjs f1` és `'?tnPerf={"overlay":"svg"}'` összevetésével
  (`drag.rectangle`); a másik résztvevő kurzorának hatására nincs forgatókönyv a Chrome-készletben (Safarira: `perf.py --only peers` + `peer.js`).

## Az új („dom”) rajzoló – 2026-11-29 (render-plan 2. fázis, kapcsoló: `tnPerf.renderer = "dom"`)

**Felépítés** (`editor.js canvasLayer`, `DomViewLayer`, `DomScene`, `NodeBox`; `app.css` „dom rajzoló”):

```
.editor-canvas.dom-canvas (a látható terület; események)
├─ svg.canvas-defs (közös <defs>)
└─ .world-shift (will-change; eltolás + a mozdulat közbeni nagyítás – steadyTransform)
   └─ .world (a rögzített nagyítás és a középpont)
      ├─ svg.mark-layer, svg.wire-layer (adatvonalak)
      ├─ svg.node-layer × doboz (a doboz helyén, ráhagyással; viewBox = munkalap-koordináták; overflow: hidden)
      ├─ svg.wire-layer (vonalak), svg.wire-layer.moving (mozgó vonalak, csak húzás közben)
      ├─ svg.node-layer × Kiemelt doboz, svg.handle-layer, svg.overlay-layer (előnézetek, ping, egérréteg)
```

A doboz és a vonal rajza (`renderNode`, `renderEdge`) ugyanaz, mint a régi rajzolónál; a koordináták (`world`) a nem mozgó
vászonterülethez és az élő nézethez mérnek (DOM-mátrix nélkül).

**Amit a Chrome-ról megtudtunk** (próbalapokkal és nyomkövetéssel; ezek a 10. szabály alapjai):

| Megfigyelés | Következmény |
|---|---|
| A vonalon futó pötty `offset-distance` animációja lépésenként a teljes lapot újrarétegezte (p300, 11 pötty: ~290 ms / mp a főszálon) | A pötty a vonal útjára fektetett, nulla hosszú, kerek végű szaggatás; a szaggatás eltolása viszi (mindkét rajzolónál). Üresjárat a főszálon p300-on: ~400 → 117 ms / mp (régi), 57 (új) |
| A réteg JS-ből írt transzformja saját rétegen is újrarétegez (a régi rajzolónál is: pásztázás p1000-en 10 fps) | `steadyTransform`: szüneteltetett animáció kulcskockáinak cseréje – 0 újrarétegezés, nyugalomban nem fut |
| Az origóba tett, túllógó SVG-gyökerek a mozgatott réteg alatt dobozonként külön kompozitor-réteget adtak (p300: 1017 réteg a 43 helyett; újrarétegezésenként 200 ms) | Minden SVG a tartalma helyén és méretében áll, `overflow: hidden`; a kijelölt doboz ráhagyása nagyobb (51 réteg) |
| A kijelölt vonal áttetsző sávjának maszkja ±200 000 egység volt (800 000 képpontos réteg), és húzás közben képkockánként változott | A maszk a vonal befoglaló doboza; húzás közben a sáv nem rajzolódik (új rajzoló) |
| SVG `transform` attribútum, vágóút, láthatatlan találati alakzat változása újrarétegez; látható út változása a festési egység határán belül nem | Új rajzoló: nyílhegy és fogantyú transzform nélkül (kiszámított út); a mozgó vonal külön rétegben, rögzített határral (két sarokpont), címke, címkekivágás és fogantyú nélkül, a találati sávja a mozdulat végéig a régi helyén |
| A régi rajzolónál a transzform nélküli nyílhegyek / fogantyúk nagy festési egységekbe olvadnak: egy elem változása az egész egység összevetése (konténerhúzás 24 → 72 ms újrarétegezésenként) | A régi rajzolónál a nyílhegy és a fogantyú transzformos maradt |
| `content-visibility: auto` a dobozokon: az újrarétegezés p1000-en 39 → 6 ms, de pásztázás közben folyamatosan kapcsolgat (59 → 50 fps) | Saját kihagyás (`cullNodes`): a látható terület körüli 3 × 3 képernyőnyi rész rajzolódik, a váltás a nézet rögzítésekor vagy a puffer szélén |
| Húzás közben képkockánként a teljes lapra futott: a tartalom befoglaló doboza (az új rétegdoboz miatt), a konténer-célpontok, a jelzők szinkronizálása | A rétegdoboz mozdulat közben nem számolódik újra; a célpontok halmaza változatlanul ugyanaz az objektum (mindkét rajzolónál) |
| A doboz rajza (`renderPosition`) a közös `gesture` állapotot olvasta: minden lenyomás és felengedés mind az 1202 dobozt újrarajzolta (p1000: 2 × ~35 ms; ez volt a kijelölés romlása, nem a doboz ráhagyásának változása – állandó ráhagyással ugyanannyi újrarétegezés fut) | A doboz a saját `batch` jelzőjét olvassa (`syncUi`); lenyomásonként 3, felengedésenként 1 doboz rajzolódik újra, mint a régi rajzolónál (7. szabály) |
| A `vector-effect: non-scaling-stroke` csak az SVG-n belüli nagyítást ellensúlyozza, a világ CSS-nagyítását nem: a fogantyúk találati sugara 50%-on 5, 200%-on 20 képpont volt a 10 helyett | A nagyítástól független vastagságok a `--world-k` változóból számolnak (`app.css` „dom rajzoló”, `placeWorld`); a változó csak a nagyítás rögzítésekor változik |
| Kijelöléskor kattintásonként 2–3 teljes újrarétegezés futott (p1000: ~37 ms egyenként, mindkét rajzolónál), a kijelölt doboz sarka fölé érve / onnan elmenve további 2–2. Kiváltók (kizárásos kísérlet): a vastagabb kijelölési keret és a fogók a doboz festési egységének határát növelték; a kijelölt doboz elemének ráhagyása megnőtt; a fogó `opacity` áttűnése; sima kitöltött téglalap megjelenése | Új rajzoló: állandó ráhagyás (80), rögzítő pontok a doboz elemének sarkaiban, lekerekített (`rx` 0,01) fedőréteg és fogó, a sarokfogó a kitöltés / körvonal átlátszóságával tűnik elő, a fogható területe nem festődik. Kattintásonként 0 újrarétegezés (doboz kijelölése); a rétegszám p300-on 51 → 54, p1000-en 32 → 41 |
| A mérőszkript kimenetének levágása (`… \| head -1`) a Node-ot a böngésző lezárása előtt léptette ki: a próba-Chrome futva maradt, nyolc bennragadt példány túlterhelte a gépet | `chrome.mjs`: a Chrome a szkript kilépésekor mindig leáll; nem indul új példány, ha már fut egy (`TN_MULTI=1` engedi). A futtatók kimenetét fájlba kell irányítani, nem `head`-del vágni |

**Tájékoztató összevetés** (nem hiteles mérés: egy futás, a gépen más is futott; a hiteles mérés a 7. fázis). Chrome 158, 100%-os
nagyítás, fps; a régi rajzoló oszlopa a `p1000`-nél az alapmérés:

| Forgatókönyv | p300 régi | p300 új | p1000 régi | p1000 új |
|---|---:|---:|---:|---:|
| Összetett pásztázás | 54 | 60 | 10 | 58 |
| Görgős / lassú nagyítás | 59 / 58 | 60 / 60 | 17,5 / 17 | 56 / 55 |
| Egy doboz húzása | 35 | 56 | 9,2 | 52 |
| Téglalapos kijelölés | 51 | 51 | 16,9 | 24 |
| Kijelölt csoport húzása | 35 | 56 | 16,8 | 35 |
| Konténer húzása | 34 | 58 | 8,2 | 54 |
| Vonalvég áthúzása / új vonal | 50 / 47 | 57 / 57 | 31,8 / 29,3 | 52 / 38 |

**Nyitott (új rajzoló):**
- Safariban két lapon géppel ellenőrizve (`safari-dom.py`: `tema-4`, `p300` – helyek, találatok, kép, pásztázás, nagyítás,
  húzás rendben; a `content-visibility` támogatott); a teljes kör (többi téma, `LiquidGlass`, `tabla`, táblázatszerkesztés) és
  a mérés hátravan.
- A HTML-tartalom (táblázat, fájl) 2026-12-07 óta a doboz SVG-je melletti HTML-rétegben van (`foreignobject-kivaltasa-plan.md`); az átlátszó, vászonszínű
  doboz alatti maszkolás (`underMasks`) nincs meg (2/6. lépés).
- A mozdulatok eleje és vége p1000-en 90–340 ms (egy újrarétegezés + a modell átírása); a „ring” (forgató) dobozanimáció
  lépésenként újrarétegez; a téglalapos kijelölés p1000-en JS-kötött (a találatok képkockánként minden dobozra és vonalra).
- A húzott doboz a mozdulat alatt a helyén marad a rétegsorrendben, a hozzá kötött mozgó vonalak a dobozok fölé kerülnek;
  a mozgó vonal felirata a mozdulat végéig nem látszik.
- Más felhasználó élő mozgatása (`motions`) a doboz csoportjának transzformját írja: képkockánként újrarétegez.

## Tartalmas dobozok nyugalmi képe és az export – 2026-11-29 (render-plan 3. és 4. fázis)

**Végpont:** `GET /api/box-svg/<lap>?id=<doboz>[&mode=…]` – a doboz önálló rajza a saját területén, átlátszó háttérrel, ugyanazzal a
rajzolóval, mint az export (`WorksheetStore.boxDrawing`, `boardSVG(frame:)`). `ETag` = tartalmi kulcs (a doboz, grafikonnál az
adatforrása és vonala, a fájl szövege, megjelenés, mód); változatlan doboznál `304`. Darab-gyorsítótár a memóriában (256 rajz).
Helyi idők (release, `p300`): 200 × 12-es táblázat első rajza 71 ms (14 KB), szövegfájl 16 ms; gyorsítótárból 5 ms.

**Szerkesztő:** `contentRest = "img"` – a doboz tartalma nyugalomban `<img>`; kijelöléskor (bárki), szerkesztéskor élő HTML.
`p300`: a DOM elemszáma nyugalomban 9995 → 5083 (a nagy táblázat 2400 cellája csak kijelölve épül fel). Mindkét rajzolóval működik.

**Képi eltérés** élő HTML ↔ szerver képe (`TN_A='{"contentRest":"html"}' TN_B='{"contentRest":"img"}' chrome-visual.mjs`): az eltérő
képpontok aránya `tabla` 4,0%, `p300` 1,3%, `tema-4` 1,7%; a táblázatos képrészekben 20–32% (sormagasság, tördelés, betűszélesség –
a szerver saját szövegmérése). A régi ↔ új rajzoló között ugyanez 0,1–1,2% (csak a szöveg élsimítása). A változatok közti döntés
a 7. fázis mérése után.

**Export:** a letöltött SVG beágyazása (`selfContainedSVG`) címenként a teljes szöveget cserélte; egymenetesre átírva
`/export/svg/p1000` 18,3 → 2,7 mp (37 MB), `/export/svg/p300` 7,2 → 1,3 mp (18 MB) – helyi, egyfutásos idők. Az export még nem a
darab-gyorsítótárból áll össze (a terv szerint a nyereség kicsi); a képek kétszer kerülnek a fájlba (megjelenítés + letöltési link).

## Régi ↔ új rajzoló – rövid mérés (2026-11-29, render-plan 7. fázis)

`bench-all.mjs svg` és `bench-all.mjs dom '?tnPerf={"renderer":"dom"}'`, ugyanazon a builden (`render-v2` `d61cdc7`, tiszta munkafa),
egymás után. **Rövid mérés: 1 futás, 2 lap, csak Chrome** (158, 1600 × 913, Retina; i5-7600, 8 GB); a gépen más nem futott, friss
mérőadatok. Safari, a többi lap és a `contentRest` változat nincs mérve. Nyers adat: `.build/perf-results/svg-chrome.json`,
`dom-chrome.json`. (A „régi” itt a mostani build alapbeállítása: a pötty-animáció javítása már benne van, ezért a `p1000`
pásztázása 17,5 fps a `render-baseline` 10 fps-e helyett.)

### p1000 (1202 doboz, 1434 vonal)

| Mutató | Régi (svg) | Új (dom) |
|---|---:|---:|
| Üresjárat CPU (animációk futnak / leállítva) | 109% / 16% | 62% / 4% |
| Összetett pásztázás, hideg: fps / max ms / > 50 ms | 17,5 / 150 / 351 | 59,2 / 117 / 3 |
| Összetett pásztázás, meleg: fps / max ms / > 50 ms | 17,4 / 167 / 362 | 59,3 / 101 / 3 |
| Görgős nagyítás: fps / max / a nagyítás vége | 49,6 / 151 / 118 | 58,6 / 66 / 33 |
| Lassú nagyítás: fps / max / vége | 37 / 135 / 51 | 55,2 / 100 / 19 |
| Gyors nagyítás: fps / max / vége | 38,7 / 151 / 33 | 46 / 117 / 19 |
| Egy doboz húzása: fps / indulás / elengedés (ms) | 10 / 68 / 241 | 52,7 / 83 / 231 |
| Téglalapos kijelölés: fps / max | 14,2 / 167 | 28,6 / 101 |
| Kijelölt csoport húzása: fps / indulás / elengedés | 9 / 81 / 253 | 37,8 / 126 / 219 |
| Konténer húzása: fps / indulás / elengedés | 9,6 / 66 / 240 | 55,1 / 78 / 203 |
| Vonalvég áthúzása: fps | 21,4 | 52,8 |
| Új vonal húzása: fps | 16,8 | 40 |
| Alt / Ctrl lenyomásának késése (ms) | 220 / 168 | 113 / 81 |
| **Első kijelölés késése (ms)** | **66** | **115** |
| **Sorozatos kijelölés késése: medián / max (ms)** | **38 / 71** | **82 / 147** |
| Betöltés hidegen: dobozok / kattintható (ms) | 1546 / 2751 | 1355 / 2194 |
| Memória összesen / JS-halom (MB); DOM-elemek | 1402 / 100; 20972 | 1356 / 114; 22179 |

### LiquidGlass (70 doboz, a legdrágább téma)

Mindkét rajzolóval 60 fps minden mozdulatnál (pásztázás, nagyítás, doboz, konténer, vonal), a késések azonosak (kijelölés 30–32 ms).
Eltérés: üresjárat 34,5% → 29,6%; az első (hideg) pásztázás leghosszabb képkockája 266 → 19 ms; a konténerhúzásnál az újban egy
50 ms-os képkocka volt (a régiben 18).

### Értékelés

- A nagy lapon az új rajzoló mozdulat közben 2–5-ször gyorsabb, a pásztázás akadásai gyakorlatilag megszűntek (351 → 3 képkocka
  50 ms fölött), az üresjárati terhelés közel a felére esett. Kis lapon nincs különbség (mindkettő 60 fps).
- **Romlott: a kijelölés késése a nagy lapon** (66 → 115 ms; sorozatban 38 → 82 ms). **Javítva a mérés után (2026-11-29):** az ok
  nem a doboz ráhagyása volt, hanem hogy minden kattintás minden dobozt újrarajzolt (lásd „Az új („dom”) rajzoló” tábláját).
  A fenti két sor a javítás előtti állapot; tájékoztató próbán (`chrome-hitch.mjs p1000`, nem hiteles) az új rajzoló késése már
  nem nagyobb a réginél – a hiteles mérés megismétlendő.
- A mozdulatok vége (elengedés 200–260 ms) nem javult: ott mindkét rajzolónál a modell átírása és egy újrarétegezés fut.
- A `LiquidGlass` üresjárata mindkét rajzolónál a 25%-os elvárás fölött van (34,5% / 29,6%).
- Szerver: SVG-export `p1000` 2,4 mp, `p1000-glass` 2,8 mp; lapoldal 20 ms; szerkesztő oldala 11 ms (a rajzolótól függetlenek).


## Régi ↔ új rajzoló – 2026-12-01 (az élő weboldal tervének 6. fázisa)

`bench-all.mjs wl-svg` és `bench-all.mjs wl-dom '?tnPerf={"renderer":"dom"}'`, ugyanazon a builden (`web-live` ág, nem commitolt
állapot), egymás után. **Rövid mérés: 1 futás, 2 lap (`TN_RUNS=1 TN_SHEETS=p1000,LiquidGlass`), csak Chrome** (158, 1600 × 913,
Retina; i5-7600, 8 GB); a gépet más nem használta, a kijelző ébren tartva (`caffeinate`), friss mérőadatok. Safari nincs mérve.
Nyers adat: `.build/perf-results/wl-svg-chrome.json`, `wl-dom-chrome.json`.

### p1000 (1260 doboz, 1434 vonal)

| Mutató | Régi (svg) | Új (dom) |
|---|---:|---:|
| Üresjárat CPU (animációk futnak / leállítva) | 110% / 12% | 62% / 3,5% |
| Összetett pásztázás, hideg: fps / max ms / > 50 ms | 18,2 / 183 / 342 | 59,1 / 150 / 2 |
| Összetett pásztázás, meleg: fps / max ms / > 50 ms | 17,7 / 250 / 345 | 59,5 / 100 / 2 |
| Görgős nagyítás: fps / max / a nagyítás vége | 49,7 / 133 / 116 | 57,3 / 134 / 100 |
| Lassú nagyítás: fps / max / vége | 35,8 / 117 / 34 | 56,3 / 100 / **100** |
| Gyors nagyítás: fps / max / vége | 39,9 / 133 / 33 | 48,9 / 117 / **50** |
| Egy doboz húzása: fps / indulás / elengedés (ms) | 10 / 70 / 199 | 55,2 / 21 / 180 |
| Téglalapos kijelölés: fps / max | 13,5 / 217 | 29,2 / 100 |
| Kijelölt csoport húzása: fps / indulás / elengedés | 8,9 / 79 / 215 | 42,3 / **96** / 171 |
| Konténer húzása: fps / indulás / elengedés | 9,1 / 97 / 189 | 57,1 / 21 / 126 |
| Vonalvég áthúzása: fps / indulás / elengedés | 20,1 / 131 / 256 | 55 / 56 / 209 |
| Új vonal húzása: fps / indulás / elengedés | 16,7 / 123 / 290 | 40,7 / 46 / 248 |
| Alt / Ctrl lenyomásának késése (ms) | 180 / 122 | 95 / 78 |
| Első kijelölés késése (ms) | 98 | 25 |
| Sorozatos kijelölés késése: medián / max (ms) | 38 / 107 | 25 / 46 |
| Betöltés hidegen / melegen: kattintható (ms) | 3998 / 1994 | 2096 / 1579 |
| Memória összesen / JS-halom (MB); DOM-elemek | 1292 / 47; 20972 | 1279 / 50; 23381 |

### LiquidGlass (70 doboz, a legdrágább téma)

Mindkét rajzolóval 60 fps minden mozdulatnál; a késések azonosak (kijelölés 30–32 ms). Eltérés: üresjárat 34,2% → 29,8%;
hideg betöltés (kattintható) 3002 → 1029 ms; a konténerhúzás indulása 49 → 29 ms.

### Értékelés

- A nagy lapon az új rajzoló minden mozdulatnál 2–6-szor gyorsabb, a pásztázás akadásai megszűntek (342 → 2 képkocka 50 ms
  fölött), az üresjárat közel a fele. A 2026-11-29-i mérés két romlása közül **a kijelölés késése megfordult** (98 → 25 ms;
  a javítás óta az új rajzoló a gyorsabb).
- **Rosszabb az új rajzolón** (félkövér a táblában): a lassú és a gyors nagyítás végén a leghosszabb képkocka (34 → 100 ms,
  33 → 50 ms), és a kijelölt csoport húzásának indulása (79 → 96 ms). Egy futás; megismétlendő, mielőtt javításba fogunk.
- A mozdulatok vége (elengedés 130–250 ms) mindkét rajzolónál lassú; a `LiquidGlass` üresjárata mindkettőnél a 25%-os elvárás
  fölött van.
- **Döntés (a felhasználóé):** legyen-e a `renderer: "dom"` az alapértelmezett. Amíg nem, az élő weboldal csak a
  `?tnPerf={"renderer":"dom"}` kapcsolóval érhető el. Nyitott az új rajzolón (lásd „Az új („dom”) rajzoló”): a teljes
  Safari-kör és -mérés, a HTML-tartalom kiemelése a doboz SVG-jéből, a „ring” animáció újrarétegezése.

## Élő weboldal a vásznon – 2026-12-01 (`web-live` ág; docs/web-elo-ablak-plan.md)

**Felépítés** (`editor.js LiveFrame`, `withLiveFrames`, `allocateLive`; `Public/web-live.js`, `web-bridge.js`, `web-snapshot.js`):
az élő módú .web doboz iframe-je egy `div.web-live` csomagolóban ül a `.world` közvetlen gyermekeként, a jelenet végén. A
rétegsorrendet `z-index` adja (a jelenet gyermekei a sorszámuk kétszeresét kapják, a csomagoló a dobozáét + 1), mert az
iframe a DOM-ban áthelyezve újratöltődne. `z-index` csak akkor kerül a jelenetre, ha van futó élő ablak. Egyszerre
legfeljebb 3 fut (`liveSlots`); a helyek kiosztása a nézet rögzítésekor és a kijelölés változásakor történik, mozdulat
közben nem; időzítő csak a látható területről kiesett ablak 10 mp-es elalvásához fut. A horgonyok helyét az oldal csak
változáskor, képkockánként legfeljebb egyszer küldi.

**Rövid mérés** (a 2026-12-03-án törölt `web-live-bench.mjs` és `webLimit` kapcsoló idejéből – ma legfeljebb a kijelöltek futnak; Chrome 158, a `web-live` próbalapon – 8 doboz, 4 élő .web: statikus, reszponzív és
két animált oldal; 1 futás, a kijelző ébren, a gépen más nem futott). A futó ablakok között animált oldal is van (a
próbalapon a nézet közepéhez legközelebbi ablakok futnak), az üresjárat ezért az oldalak saját munkáját is tartalmazza.

| Futó élő ablak (`webLimit`) | Üresjárat CPU (renderer / GPU) | Kompozitor-rétegek | Pásztázás 100%-on: fps / max ms / > 50 ms |
|---:|---:|---:|---:|
| 0 | 11,9% (0,1% / 0%) | 11 | 59,6 / 50 / 1 |
| 1 | 28,7% (6,3% / 10,1%) | 13 | 60,0 / 18 / 0 |
| 3 | 32,8% (10,1% / 10,3%) | 18 | 60,0 / 18 / 0 |

- **A vászon nem akad az élő oldalak miatt:** 1 és 3 futó ablakkal a pásztázás hibátlan (60 fps, 0 képkocka 50 ms fölött); a
  korábbi, tájékoztató nyomkövetésben (`chrome-trace.mjs web-live … pan`) az újrarétegezés nem volt a főszál vezető tételei között. A `z-index` és az iframe-ek
  rétegszáma 11 → 18 (ablakonként ~2 réteg), rétegrobbanás nincs.
- **Az üresjárat az oldalaké:** animált oldallal +17–21 százalékpont (az oldal saját képkockái és a kompozitor); ez a
  felhasználó választása (1. szabály alóli tudatos kivétel), „Animációk leállítása” mellett nincs élő ablak. A 0 ablakos
  12%-ból a lap folyamata (renderer) 0,1%, a grafikus folyamat 0%; a többi a böngésző többi folyamatáé.
- **Előnézet-generálás:** a kép készítése (sorosítás, képpé alakítás) a főszálon fut: az első mérésben egy 633 ms-os képkockát
  okozott pásztázás közben. Azóta csak tétlen szerkesztőnél indul (nincs mozdulat, 2,5 mp-e nincs bemenet), és azonos
  .web-re mutató, eltérő méretű dobozok közül csak a legnagyobb készít képet (különben minden megnyitáskor újragenerálódna).
  Képenként (Chrome): statikus oldal ~0,2–1 mp, 125 KB WebP; Safariban +600 ms várakozás, PNG.
- **Safari:** a működés géppel ellenőrizve (akkor: `safari-web-live.py`, ma: `safari-web-states.py`), mérés nincs. Safariban az élő oldal a szerkesztővel
  közös szálon fut: nehéz oldal a szerkesztőt is akaszthatja (ezt korlátozza a 3-as plafon és az elalvás).
- **Nincs mérve:** élő ablak átméretezésének képkockaideje reszponzív oldallal (a csomagoló és az iframe mérete
  képkockánként változik: Chrome-ban újrarétegezhet, 10. szabály); kijelölés és dobozhúzás nyomkövetése élő ablak mellett;
  `p300` + három élő doboz.
- **Buktató (új):** alvó kijelzőnél a Safari ablaka nem fut (időzítő 1 / mp, 0 képkocka), a Chrome rAF-je pedig a kijelző
  üteme helyett több száz képkocka / mp-cel futhat – a `perf.py` és a `chrome.mjs` ezért `caffeinate -d -u`-val ébren
  tartja a kijelzőt a futás alatt.

## A húzás indulása – 2026-12-01 (lenyomástól a mozduló dobozig)

**Kérés:** a doboz megfogásakor és mozgatásakor ne legyen késés – ez a legfontosabb élmény (11. szabály).

**Mérés** (`chrome-dragdelay.mjs`, Chrome 158, új rajzoló, 5 húzás mediánja; a lenyomás után 16 ms-onként jön mozdulat;
a „régi” a `608599f` commit kódja; `TN_LAG=150`: 150 ms mesterséges késés a foglalás kérésén). Tájékoztató: egy futás.

| Lap, hálózat | Régi: mozdul / kijelöltnek látszik | Új: mozdul / kijelöltnek látszik |
|---|---:|---:|
| `p300`, helyi szerver | 74 / 74 ms | 40 / 13 ms |
| `p300`, +150 ms | 188 / 188 ms | 39 / 12 ms |
| `p1000`, helyi szerver | 194 / 194 ms | 104 / 21 ms |
| `p1000`, +150 ms | 262 / 262 ms | 96 / 21 ms |

**Okok és javítások** (bontás: `chrome-dragstart.mjs`):

| Ok | Mennyi | Javítás |
|---|---|---|
| **A húzás megvárta a szerver foglalását:** a lenyomáskor a szerkesztő foglalást kér (`selectNode` → `POST /api/presence`), és a válaszig a mozdulatot csak feljegyezte – a doboz nem mozdult, és kijelöltnek sem látszott | helyben 60–180 ms, távoli szerveren a teljes hálózati késés (előtte a függő mentés is lefut) | Optimista indulás (`claimGesture`): az új rajzolón a húzás a végéig csak látvány (`liftShift`), ezért azonnal indul; a kijelölés jelzője is (`pendingClaim`). A többiekhez és a modellbe a foglalás után kerül; megtagadott foglalásnál a doboz visszaugrik |
| A `data-moving` jelző a munkaterület gyökerén: a váltása a lap minden `.node-surface` és `.wire-hit` elemének stílusát újraszámoltatta, induláskor és elengedéskor is | p1000: 2594 elem, 45–55 ms; p300: 806 elem, 14 ms | A jelző a mozgó doboz elemén van (`steadyLift`, `.world-svg[data-moving]`); a gyökéren csak a panelek jelzője (`data-moving-panels`), amelyre dobozszabály nem hivatkozik |
| A húzott doboz a rétegsorrend tetejére került: a teljes sorrend újraszámolása, a jelenet újrarajzolása és az elem áthelyezése a DOM-ban (induláskor és a végén) | p1000: az első képkocka-visszahívás 50 → 18–28 ms | A sorrend nem változik: a húzott elem `z-index`-szel kerül a többi fölé (`data-lifted`; a vonalak felső rétege és a Kiemelt dobozok állandó `upper` szinten). Futó élő weboldal mellett marad a csere |
| A lap határa (`contentBox`) minden kijelölésre újraszámolódott: a vonalak geometriája a dobozok jelzőit is olvassa, így bármely jelző változása az összes vonalat bejárta | p1000: 15–18 ms a lenyomás kezelőjében (kattintásonként is) | A határ számítása nem iratkozik fel a jelzőkre (`untrackedUi`) |

**Ami maradt** (p1000, ~100 ms; p300, ~40 ms): a lenyomás kezelője (p1000: 15 ms – `syncUi` minden dobozra és vonalra), az
első mozdulat képkocka-visszahívása (18–28 ms), és **egy újrarétegezés, amikor a húzott doboz saját réteget kap** (p1000:
~37 ms, p300: ~14 ms – a lap méretével arányos, a Chrome minden rétegváltozásnál a teljes lapot bejárja). Lehetőség: a
megfogott doboz rétege már a lenyomás utáni képkockában elkészül („előmelegítés”), így az első mozdulat azonnali – ára
kattintásonként egy fölösleges újrarétegezés; mérés után dönthető el. Az elengedés (130–250 ms a p1000-en: a modell
átírása, mentés előkészítése, újrarétegezés) külön téma.

**Eszközhiba, amit a mérés felfedett:** a `__perf.nodes('box')` első dobozai a `p1000` lapon rögzített konténer tartalmai –
ezek nem mozdíthatók, a „húzásuk” semmit nem mozgat. Az új eszközök csak a ténylegesen elmozdult dobozokat számolják; a
`chrome-drag.mjs` / `chrome-hitch.mjs` „doboz húzása” mutatói ezt nem ellenőrzik (megvizsgálandó).

## A háttérrács pásztázás közben – 2026-12-01 (Safari: a kép lemarad az egér mögött)

**Tünet (felhasználói jelentés):** Safariban, jobb gombos húzásnál a vászon késve követi az egeret, kicsinyítve sokkal
rosszabb; Chrome-ban az elején akadozik, utána kisimul. Helyben, bejelentkezve, 100 sima dobozos lapon is (`panteszt/p100`),
tehát nem a hálózat és nem a publikus felhasználó. Rács nélkül (`?tnPerf={"grid":"none"}`) a felhasználó szerint tökéletes.

**Ok:** a rajzolt rács (`grid: "draw"`, `drawGrid`) a teljes látható területű vászonelemet minden egérmozdulatra törölte és
újrarajzolta – pontonként külön kitöltéssel (2500 pontig), fölötte mintás kitöltéssel, textúrás témában még két teljes
mintás kitöltéssel. Safariban a canvas parancsait a grafikus folyamat hajtja végre: a szerkesztő képkockái közben időben
elkészültek, ezért **a `requestAnimationFrame`-alapú mérés ezt nem látja** (`safari-pan.py`: 60 fps, 0 hosszú képkocka,
miközben a kép szemmel láthatóan lemaradt).

**Javítás:** (1) a pontok egy útba kerülnek, képkockánként egy kitöltés; (2) a rács mozdulat közben nem rajzolódik újra:
a vászonelem a látható területnél oldalanként 200 képponttal nagyobb (`gridPad`), a nézetet a CSS-transzformja követi
(`applyGrid`, `gridShift`, `steadyTransform`) – eltolás és a mozdulat közbeni nagyítás is; újrarajzolás csak akkor, ha a
látható terület kilógna belőle, ha a nagyítás a kirajzolt 0,8–1,5-szörösén kívül esik, a nézet rögzítésekor (ha a nagyítás
változott), és ha a rács tartalma változik (rácsköz, szín, kivágások, méret). Ára: a rács vászoneleme nagyobb
(1600 × 913-as lapnál 3200 × 1826 helyett 4000 × 2626 eszközképpont).

**Ellenőrzés** (tájékoztató, nem hiteles mérés): Chrome-ban a mozgatott és a képkockánként újrarajzolt rács képe húzás
közben, a ráhagyáson túli húzásnál, nagyítás közben és utána képpontra egyezik (legnagyobb csatornakülönbség 1–2);
`chrome-pan.mjs panteszt/p100` hideg körben 0 képkocka 25 ms fölött (előtte 5, max 117 ms – az a futás nyomkövetéssel).
Safariban a lemaradást csak szemmel lehet megítélni.

**Tanulság:** ami a nézettel együtt mozog, azt mozdulat közben a grafikus kártya mozgassa (5. szabály) – a teljes
területű canvas képkockánkénti újrarajzolása Safariban késleltetést ad, amit a képkockaidő nem mutat. Ugyanez a gyanú áll
a rács kivágásaira (`cutGridHoles`) és a textúrára csoporthúzás közben, valamint a lézer / egérmutatók canvasára
(`laser.invalidate` minden nézetmozdulatra – az csak akkor rajzol, ha van mit).

## Élő weboldal pásztázás közben – 2026-12-01 (Safari: 13 képkocka / mp, erős utánhúzás)

**Tünet (felhasználói jelentés):** .web megjelenítős lapon a pásztázás katasztrofálisan lassú, erős utánhúzással
(`panteszt/weblap`: két élő doboz ugyanarra az oldalra, egy kép).

**Ok:** Safariban az élő oldal a szerkesztővel közös szálon fut. A próbaoldalon egy végtelen CSS-animáció
(`drift 46s infinite`) mozgat két elmosott SVG-csoportot (`feGaussianBlur stdDeviation="18"`): a Safari a szűrőt
szoftveresen, minden képkockában újraszámolja (minta: `SVGFilter::apply` → `vBoxConvolve`, képkockánként ~75 ms). A lap
**mozdulat nélkül is ~186% processzort** vitt (WebContent), a szerkesztő 13 képkockát kapott másodpercenként. Chrome-ban
az oldal külön folyamatban fut, ott a pásztázás 60 fps volt.

**Javítás:** a szerkesztő mozdulatai alatt az élő oldalak megállnak (`editor.js freezeLive` → `web-bridge.js freeze`): az
időalapú animációk szünetelnek (`document.getAnimations()`; a görgetéshez kötöttek nem), a `requestAnimationFrame`
visszahívásai várnak; 500 ms nyugalom után onnan folytatódnak. Megállít: a pásztázás / nagyítás / dobozmozdulat
(`pauseAnimations`), a lenyomás (a felengedésig), a billentyűleütés (300 ms), és a vászon fölött mozgó egér (400 ms) –
az utóbbi azért, hogy a lenyomás pillanatában az oldal már álljon. Az interaktív (éppen használt) ablak nem áll meg.

**Mérés** (tájékoztató; Safari 18.6, `panteszt/weblap`, hat jobb gombos húzás, saját szkript: rAF + folyamatonkénti CPU):

| Változat | fps | képkocka > 50 ms | WebContent CPU húzás közben |
|---|---:|---:|---:|
| megállítás nélkül (`webFreeze: false`) | 13,5 | 325 | 182% |
| megállítással (alap) | 57,7 | 4–5 (mind a mozdulat előtt / az elengedés után) | 22% |
| élő oldal nélkül (`webLive: false`) | 60 | 0 | 9% |

**Ami marad:** nyugalomban az oldal ugyanúgy terhel (a felhasználó választása: animált oldal élőben; „Animációk
leállítása” mellett nincs élő ablak) – amíg az egér nem mozdul a vászon fölött, a szerkesztő képkockái is lassúak (pl. más
résztvevő mozgatásának követése). Az elengedés utáni első képkocka hosszú (~130 ms: az oldal újraindul). JS-időzítővel
(`setInterval`) hajtott animációt és videót a megállítás nem érint.

## Szerver, 2. kör – főoldal és oldaltérkép nagy adatnál (2026-12-01)

**Mérés:** release build, normál mód, a `make-structure.py` adatmappáján (61 projekt, 1161 lap, 2610 fájl), bejelentkezve
adminként, `server-pages.py --runs 7` (címenként 7 lekérés mediánja, bemelegítés után; a háttérben induló bélyegkép-készítés
lecsengése után). A gépen más nem futott.

| Cím | Előtte | 1. javítás | 2. javítás |
|---|---:|---:|---:|
| főoldal | 3889 ms | 1229 ms | 1001 ms |
| oldaltérkép: kis projekt | 117 ms | 49 ms | 46 ms |
| oldaltérkép: nagy projekt (400 lap) | 3215 ms | 686 ms | 701 ms |
| oldaltérkép: almappa | 1284 ms | 205 ms | 207 ms |
| szerkesztő: lap | 114 ms | 39 ms | 45 ms |
| lap JSON | 8,6 ms | 8,4 ms | 9,3 ms |
| fájlok oldala | 3189 ms | 671 ms | 645 ms |

**Ok (mintavétel, `sample`):** a főoldal idejének ~95%-a a projektkártyák lapszámlálása (`childSheetCount`) volt: laponként
a főlap kikeresése (`mainSheetLocked` → `sheetNamesLocked`: a mappa listázása és minden lapfájl vizsgálata) és az útvonal
minden szintjén a szülőmappa listázása (`checkName`: kis- és nagybetű-ellenőrzés). Egy 19 lapos mappánál ez laponként több
teljes mappalistázás. Az oldaltérképen (`folderTree` → `folderListingLocked`) és a fájlok oldalán ugyanez.

**Javítás – olvasási menet (`WorksheetStore.scanning`):** egy csak olvasó művelet (lapszámlálás, `list`, `folderTree`,
`folderListing`, `linkedFiles`) idejére a mappák tartalma, a lapnevek, a főlapok (1. javítás), a fájlok dátuma / mérete és a
hivatkozás-ellenőrzés eredménye (2. javítás) megmarad. A menet a tároló zárja alatt fut, közben nincs írás (íráskor a menet
adatai biztonsági hálóként törlődnek); a menet végén eldobja őket – tartós gyorsítótár nincs, a lemez változása a
következő kérésben látszik.

**Ami maradt:** a főoldal ~1 s ezen az adatmappán – projektkártyánként külön lapszámlálás és `lastEdited` mappabejárás,
laponként a jogok összeállítása (`context`). Tovább csak tartós gyorsítótárral (mappa + változásszám szerint) csökkenthető.

## A húzás indulása nagy lapon, 2. kör – 2026-12-01 (p1000, Chrome)

Tájékoztató próbák (`chrome-dragdelay.mjs`, `chrome-dragstart.mjs`, egy futás; nem hiteles mérés). Új: `TN_HOLD=ms` – a gomb
ennyi ideig lenyomva az első mozdulat előtt (emberi húzás), és mellette az első mozdulattól mért késés.

| | lenyomás → mozduló doboz | 150 ms tartás után: első mozdulat → mozduló doboz |
|---|---:|---:|
| előtte | 107 ms | 84 ms |
| a pöttyös javítás után | 98 ms | 80 ms |

**Talált ok és javítás:** a vonal rajza a közös `gesture.moved` állapotot olvasta (7. szabály): az első mozdulatnál a lap
**minden** animált vonala újrarajzolódott, és a 38 futó pötty kikerült a DOM-ból (újrarétegezés). Most csak a mozgó vonal
(`edgeUi.moving`) animációja áll meg.

**Kizárásos próbák (nem segítettek vagy keveset):** a húzott doboz rétegének előmelegítése (`will-change` a lenyomás utáni
második képkockában; az első mozdulat újrarétegezése megmaradt, és minden kattintás kapott volna egy plusz rétegezést –
elvetve), a transzform-animáció előre létrehozása (rosszabb), a `data-moving` / `data-lifted` jelző, a húzás-kurzor pajzs,
az animációk szüneteltetése, a konténer-célpontok jelzése (~10 ms), a vonalak újraszámolása.

**Ami maradt (a DOM-változások naplója szerint, az első mozdulatnál):** a húzott dobozhoz kötött vonalak átkerülnek a
mozgó vonalak rétegébe (új SVG), a vonalvég-fogantyúik és a doboz sarokfogója kikerül. Mindegyik szerkezeti változás, a
Chrome-ban a teljes lap újrarétegezése (p1000, teljes nézet: ~35–40 ms). Ezek együttes kiiktatása kísérletben 80 → ~65 ms;
mindegyik látható viselkedést érint (a vonal felirata, a fogantyúk), ezért döntésre vár (BUGS.md).

**Eszközjavítás:** a `chrome-drag.mjs` és a `chrome-hitch.mjs` a dobozlista végéről választ (az eleje rögzített konténer
tartalma lehet), és a `chrome-drag.mjs` ellenőrzi, hogy a doboz a húzás közben elmozdult (`drag.box.moved`).

## Élő weboldal: pillanatkép mérete és átméretezés – 2026-12-01 (tájékoztató próbák, Chrome)

- **Pillanatkép:** a híd (`web-bridge.js styleText`) elemenként a teljes számított stílust írta ki. Most egy tulajdonság
  kimarad, ha az értéke a tag alapértéke (árnyék-gyökérbeli mintaelem, `all: initial` gazdán – az oldal stíluslapjai nem
  érik el) és a szülőétől sem tér el; a gyökér és az SVG mindent visz. `panteszt/weblap`: sorosított oldal 3631 → 816 KB,
  SVG 3985 → 1083 KB, sorosítás 1017 → 659 ms, képpé alakítás 1214 → 554 ms; a két kép 0,002%-ban tér el (élsimítás).
  `web-live-probe.mjs`: 36 / 36 rendben.
- **Átméretezés:** a `web-live` lapon a reszponzív élő ablak sarokfogós átméretezése (Alt + húzás, 80 lépés), három futó
  ablakkal: ~45 fps, p95 34 ms, a képkockák ~33 ms-osak (az oldal minden képkockában újrarendeződik), 50 ms fölött egy sincs.

## Látható felfüggesztett élő ablakok – 2026-12-04 (docs/web-kep-ujragondolas-plan.md 3. lépés)

**Kérdés:** a kijelölésből kikerült élő .web ablak megállítva, de **láthatóan** marad (nincs képcsere), és megnyitáskor
minden élő doboz betöltődik – rontja-e ez a vásznat sok ablaknál?

**Mérőlap:** `web-live/meres` – 12 élő .web doboz (360 × 260; statikus, animált és reszponzív oldal, négyszer), 12 sima
doboz, 12 vonal; minden ablak betöltve, képpel. Rövid mérés, 1 futás, Chrome 158, debug szerver, a gép szabad volt. A
mérőeszközök `TN_CSP=1`-gyel futottak (`chrome.mjs`: a CSP érvényben marad, különben az élő ablak hibára fut).

| Változat | Üresjárat CPU (folyamatfa) | Pásztázás 100%-on: fps / p95 / max / > 25 ms | Húzás indulása (lenyomás → mozduló doboz) |
|---|---:|---:|---:|
| élő ablak nélkül (`webLive: false`) | 10% (böngésző 6%, hálózat 4% – az első betöltés utóhatása) | 60 / 17,5 ms / 18,4 ms / 0 | 30 ms (max 32) |
| 12 látható, felfüggesztett ablak | 1% | 60 / 17,6 ms / 17,8 ms / 0 | 31 ms (max 32) |

- **Chrome-ban a 12 látható, megállított ablak nem mérhető teher:** a pásztázás hibátlan (0 képkocka 25 ms fölött), a
  húzás indulása változatlan (11. szabály), nyugalomban a lap nem dolgozik (a megállított oldalak nem futnak). A becsült
  memória 12 ablakra 360 MB a 800 MB-os keretből.
- **Safari: nincs mérve.** A `safaridriver` a mérés idején nem indult el („Operation not permitted”, minden kapun); az
  élő ablak nélküli alapfutás még lefutott (60 fps, max 18 ms), a 12 ablakos nem. Safariban az oldalak a szerkesztővel
  közös szálon futnak, ezért ott külön mérendő (TODO.md).


## Hátralévő mérések – 2026-12-06 (BUGS / TODO automata tételei)

**Környezet:** Chrome 158 (CDP, `Tests/Perf/chrome-*.mjs`, 1600 × 1000) és Safari 18.6 (WebDriver, `perf.py`), i5-7600, 8 GB.
Egy futás tételenként (tájékoztató, nem 3 futás mediánja). A Test projekt lapjai a debug szerveren (tesztmód), a régi
mérőlapok (`p300`, `p1000`, `p1000-glass`, `LiquidGlass`: `.build/perf-data`) és a szerveridők release builddel. A régi
`p300` / `LiquidGlass` név a mostani Test projektben `test/perf/doboz-300`, `test/perf/doboz-1000`, illetve nincs (a ThinkDemo
`themes/liquidglass` lapja más tartalmú, nem összevethető).

| Tétel | Eredmény |
|---|---|
| Másik résztvevő kurzora (`chrome-cursor.mjs`, `doboz-300`, két böngésző) | a figyelő 60 fps mindkét esetben, 0 képkocka 25 ms fölött; CPU nyugalomban 35%, köröző kurzornál 41,5% |
| Húzás indulása (`chrome-dragdelay.mjs`, `test/web-live/web-live`; új: `TN_KIND`, `TN_SELECTED`) | sima doboz 31 ms; élő .web doboz a keret sávjánál 31 ms; **kijelölt (aktív) élő doboz 48 ms** (egy képkockával több) |
| Betöltés (`chrome-load.mjs`) | `doboz-300`: kattintható hidegen 1,17 s / melegen 0,95 s, 718 MB; `doboz-1000`: 2,25 / 1,84 s, 1,1 GB |
| Gépelés nagy lapon (`chrome-type.mjs`) | `doboz-300` / `doboz-1000`: 60 fps, késés 26–27 ms (max 33) |
| Gépelés ~100 KB-os kódfájlban (`test/gepeles`, `TN_FILE_KIND=code`) | **175 ms / leütés (max 246), 25 fps** – a teljes szöveg újraszínezése; kis (6 KB) fájlban 22–25 ms |
| ↳ javítva 2026-12-06 (csak az érintett sorok, soronkénti blokkok) | **28 ms / leütés (max 37,5), 60 fps**; kis fájlban 23 ms. A maradék fő tétele a teljes szöveg színezése (~3–7 ms). Közbenső tanulság: folyó szövegben egy sor cseréje is a teljes `<pre>` újratördelését kényszeríti (a kijelölés beállításakor, ~80 ms) – ezért blokk soronként |
| Markdown forrásnézet (`test/gepeles/markdown`, 6 KB-os doboz) | 60 fps, 25 ms |
| 1000 × 60-as CSV (`test/csv-nagy`) | Chrome: 61 ezer DOM-elem, kattintható 1,7–1,9 s (hosszú feladat 0,9–1,4 s), ~950 MB, görgetés 57 fps (max 100 ms); Safari: üresjárat, pásztázás, nagyítás 59–60 fps |
| Előadás követése (`chrome-present.mjs`, új, `doboz-1000`, kötelező követés, az előadó jobb gombbal pásztáz) | a követő 60 fps, 0 képkocka 25 ms fölött; a nézete követ (351 px elmozdulás) |
| `LiquidGlass` üresjárat (régi mérőlap, Chrome) | 41% (böngésző 14, renderer 12, GPU 10, net 5); aurora nélkül 21%; minden animáció szünetel: 1% – hálózati forgalom nincs |
| SVG-export mérete (régi mérőlapok) | `p300` 18 → 9,5 MB, `p1000` 37 → 19,5 MB (a letöltési link nem ágyaz be másodszor); `test/media` 658 → 611 KB, ismétlődés nincs |
| Szerver, nagy adatmappa (`make-structure.py`, `server-pages.py --runs 7`, release) | főoldal 1270 ms (12-01: 1001), nagy oldaltérkép 970 (701), almappa 253 (207), kis oldaltérkép 83 (46), szerkesztő 50, lap JSON 8,7, fájlok oldala 625 |
| Safari `p300` (`perf.py`) | pásztázás 60 fps (a vászontextúra nem lassít); **nagyítás lassú: 41 / 30 fps, 120–130 ms-os képkockák**; kijelölés 24 ms; doboz 54 fps; téglalap 49 fps; **csoport (23 doboz) 39 fps** (vonalak újrarajzolása: 2898 `edge`, 173 ms) |
| Safari `p1000-glass` | doboz és csoport húzása 36 fps, 180–190 ms-os csúcsok |
| Safari `test/web-live/meres` (12 felfüggesztett élő ablak) | üresjárat és pásztázás 60 fps; CPU 1% (WindowServer 11–12%, mint animáció nélkül) |
| Safari: a szerver kiesése és visszatérése (`safari-offline.py`, új `TN_RETURN=1`) | kiesés alatt 0 DOM-változás, 18 ms-os leghosszabb képkocka; visszatérés után nincs újratöltés, a lap újra kapcsolódik (12 DOM-változás) |

**A szerver lassulásának oka (mintavétel):** a nagy oldaltérkép idejének ~25%-a a „nincs lapon” jelölés (`linkedFiles`, a
projekt minden lapjának beolvasása); a főoldalé ~75%-a továbbra is a projektkártyák lapszámlálása (`childSheetCount`).

**Talált és javított hiba:** a release szerver a nagy adatmappán a főoldal első lekérésekor összeomlott (EXC_BAD_ACCESS,
`directoryEntries`). Ok: az olvasási menet (`scan`) közös mező volt, a zár nélküli hívók (`projectPictureDate`, `lastEdited`)
egy másik szál menetébe írtak. Most szálanként él (a szál szótárában); a mintavételben a költsége elhanyagolható.

**Nem mérve:** a mappa ráejtése Safariban (WebDriverrel nem ejthető rá rendszerfájl).

### Pótolt mérések és ellenőrzések – 2026-12-06 este

| Tétel | Eredmény |
|---|---|
| Safari, soronkénti kódszerkesztés (`safari-code-edit.py`, `test/gepeles/gepeles` és `test/gorgetes/tipusok` `t-md`) | a DOM egyezik a teljes újrarajzolással; nyilak, egérkijelölés, visszavonás rendben; gépelés 27 ms (max 72) / 28 ms |
| Safari, markdown gépelés (`safari-type.py`, `test/gepeles/markdown` `hosszu`) | 28 ms (max 33), 60 fps |
| Safari, 150 dobozos konténer húzása (`perf.py` `container_move`, javított forgatókönyv; `test/kontener/alap`, `uveg`) | 1. téma 44,7 fps, indulás 33 ms, elengedés 104 ms; Liquid Glass 26,3 fps, 67 / 154 ms |
| Safari, lézer és filc (`safari-draw.py` + `chrome-draw-peer.mjs`) | a másik lézerét / filcét nézve 60 fps, a rajz látszik; saját filc és saját lézer 60 fps, akadás nélkül (javított mérés; az első mérés „saját lézer” sora hibás volt: a szkript kattintása a vászonra esett, a lézer be sem kapcsolt, és egy doboz húzását mérte 120–156 ms-os indulással, 70–94 ms-os elengedéssel) |
| Safari, 12 felfüggesztett élő ablak mellett dobozhúzás (`test/web-live/meres`) | 60 fps, indulás 28 ms, elengedés 31 ms |
| Oldaltérkép élő frissítése folyamatos szerkesztésnél (`chrome-sitemap-throttle.mjs`, 150 s, 81 mentés) | lekérés 11,1–11,2 s-onként, a végén egy a csend után 3,2 s-mal – a ritkítás működik; a főoldal 2026-12-06 óta ugyanígy ritkít |
| Késleltetett hálózat (`chrome-latency.mjs`, helyi proxy, két Chrome) | 0 ms: közök mediánja 17 / p95 33 ms, legnagyobb ugrás 4 px; 80 ± 40 ms: 17 / 51 ms, 16 px; 200 ± 150 ms: 17 / 150 ms, 45 px; visszaugrás egyikben sincs |
| „Nincs lapon” jelölés (`linkedFiles`, egységteszt `linkedFilesLargeProject`, 400 lap, debug build) | 337 → 158 ms ismételt hívásnál. Ok (mintavétel): az `URL.appendingPathComponent` jelző nélkül minden hívásnál lekérdezi, mappa-e (`getattrlist`), és az `attributesOfItem` a kiterjesztett attribútumokat is olvassa (`listxattr` / `getxattr`). Javítás: `isDirectory:` az útvonalépítésben, `lstat` a fájlidőhöz, a létezés a menetben megjegyezve. Minden oldalt érint (főoldal, oldaltérkép); release-ben `server-pages.py`-jal újramérendő |

## Záró mérés – 2026-12-07 (jóváhagyott tervek után: CSV, csoporthúzás, nyugalmi kép, szerver-gyorsítótár, export)

**Feltételek:**
- Release szerver, tesztmódban (`thinknodes-test`), helyi `projects` mappa.
- Chrome: CDP, egy böngésző egyszerre.
- Safari: WebDriver (`perf.py zaro`).
- **A Safari-ablak nem kapott fókuszt** (egy nyitva maradt macOS-felugró ablak miatt). A kattintásos lépések (kijelölés, doboz, konténer és csoport húzása) ezért nem futottak le hitelesen. Csak az üresjárat, a pásztázás és a nagyítás eredménye érvényes; a többi a fókusz rendezése után ismétlendő.

**Export (`curl /export/svg/…`, első / ismételt kérés; darab-gyorsítótár):**

| Lap | Első | Ismételt |
|---|---|---|
| `test/perf/doboz-1000` | 0,59 s | 0,17–0,18 s |
| `test/perf/doboz-300` | 0,19 s | 0,055 s |
| `test/media` | 0,17 s | 0,12 s |

A szerver oldalai (release, `server-pages.py`): főoldal 878 → 110 ms, nagy oldaltérkép 617 → 150 ms (`server/docs/szerver-gyorsitotar-plan.md`).

**Chrome:**

| Eset | fps | Lenyomás | Elengedés | Megjegyzés |
|---|---|---|---|---|
| Konténer húzása (`test/kontener/alap`, a tartalmával) | 53,5 | 30 ms | 128 ms | p95 17,7 ms, max 117 ms |
| 120 dobozos csoport ugyanott | 52,6 | 49 ms | 72 ms | p95 33,5 ms |
| Doboz (`doboz-300`) | 59,6 | 28 ms | 32 ms | |
| Csoport (`doboz-300`, 4 doboz) | 58,5 | 30 ms | 33 ms | |
| Vonalvég áthúzása | 56,8 | 32 ms | 69 ms | visszavonva rendben |
| Új vonal | 55,5 | 35 ms | 117 ms | korábban 592 ms; a visszavonás után a vonal megmarad (`restored false`, BUGS) |

- Korábban a konténer egyszeri akadása drága témában ~0,27 s (indulás) és ~0,4 s (elengedés) volt.
- **Nagy CSV** (`test/csv-nagy`, 1000 × 60):
  - 2007 DOM-elem a korábbi ~61 ezer helyett;
  - görgetés 58,9 fps, a legrosszabb képkocka 83 ms;
  - a görgetett helyzetben 129 sor van kirajzolva.

**Safari (érvényes részek):**

| Lap | Üresjárat | Lassú / gyors pásztázás | Lassú nagyítás | Gyors nagyítás |
|---|---|---|---|---|
| `test/perf/doboz-300` | 59,9 fps | 60 fps | 51,6 fps (max 73 ms) | – |
| `test/csv-nagy` | 60 | 60 / 59,9 | 56,3 (max 61 ms) | 60 |
| `test/tablazat` (nyugalmi kép) | 60 | 60 / 60 | 57,8 (max 43 ms) | 59 |

- A Safari lassú nagyítása a `p300`-on 2026-12-06-án 41 fps volt, 120–130 ms-os képkockákkal.
- Most 51,6 fps, 73 ms-os csúcs (más lap: `test/perf/doboz-300`, a `p300` utódja).

## Alapmérés az elengedés és a visszavonás javítása előtt – 2026-12-07 (docs/visszavonas-ujrarajzolas-plan.md)

Release szerver tesztmódban a mérő-adatmappával (`thinknodes-perf`), `p1000`, commit `414e63e`, egy futás. A gépen más nem
futott. Eredmény: `.build/perf-results/ujrarajz-elotte-chrome.json`, `-safari.json`, `-vue.txt`, `-dragdelay.txt`;
összevetés a javítás után: `node Tests/Perf/compare.mjs ujrarajz-elotte ÚJ`. Parancsok:
`TN_RUNS=1 TN_SHEETS=p1000 TN_ONLY=pan,drag node Tests/Perf/bench-all.mjs CÍMKE`,
`TN_RUNS=1 TN_SHEETS=p1000 TN_ONLY=perf,pan python3 -u Tests/Perf/bench-all.py CÍMKE`,
`node Tests/Perf/chrome-vue.mjs p1000`, `node Tests/Perf/chrome-dragdelay.mjs p1000`.

| Forgatókönyv | Chrome | Safari |
|---|---|---|
| Összetett pásztázás, hideg / meleg | 59,1 / 59,6 fps (max 167 / 67 ms) | 58,9 / 59,1 fps (max 60 / 62 ms) |
| Doboz húzása | 56,1 fps, max 134 ms; lenyomás 29 ms, **elengedés 155 ms** | 45,2 fps, max 260 ms; lenyomás 65 ms, **elengedés 166 ms** |
| Csoport húzása | 48,7 fps; lenyomás 64 ms, elengedés 136 ms | 47,2 fps, max 244 ms |
| Konténer húzása | – (nincs látható konténer) | 46,5 fps; lenyomás 26 ms, elengedés 131 ms |
| Vonal áthúzása / új vonal | elengedés 206 / 295 ms | – |
| Kijelölő téglalap | 25,8 fps (p95 67 ms) | 33,9 fps |
| A húzás indulása (`chrome-dragdelay`) | 68 ms (max 73), kijelölés 16 ms | – |

`chrome-vue.mjs` (Chrome-profil, műveletenként): elengedés 1027 ms főszál-munka, 1142 doboz és 1455 vonal rajzolódik
újra, ebből a Vue 39%; visszavonás 1192 ms, 2322 doboz és 2870 vonal, Vue 48%. Kattintás 223 ms (5 doboz), nagyítás
és pásztázás alatt 1–2 elem. Safariban a húzás alatt is minden doboz újrarajzolódik (`perf.py` számlálói: `node` 1124,
`edge` 1559 egy húzásban).

- Safariban a `perf.py` teljes nézetű (minden doboz látszik) forgatókönyvei lassúak: üresjárat 19,5, lassú / gyors
  pásztázás 22,6 / 20,3, lassú / gyors nagyítás 15,5 / 11,8 fps. Ehhez nincs korábbi `p1000`-as Safari-mérés; ez nem
  része a mostani munkának.
- A `bench-all.py` `flat()` a húzás `[lenyomás, elengedés]` késését nem tudta feldolgozni (a `perf.py` 2026-12-07-i
  változása óta); javítva, a mostani Safari-eredmény a naplóból utólag került a JSON-ba.

## Elengedés és visszavonás – 2026-12-07 (a javítás után; docs/visszavonas-ujrarajzolas-plan.md)

Ugyanazon a gépen és szerveren, mint az alapmérés (fent). A „régi” oszlop a javítás előtti kód ugyanazzal a szkripttel,
közvetlenül utána mérve (`git stash`). Visszavonás: a Ctrl előre lenyomva (valós használat), a Z lenyomásától a második
képkockáig; „utána” a mentés válaszával együtt 1,2 mp alatti leghosszabb képkocka. 5 művelet mediánja.

| p1000 | Chrome régi → új | Safari régi → új |
|---|---|---|
| Visszavonás késése | 649 → **96 ms** | 713 → **152 ms** |
| Leghosszabb képkocka a visszavonás után | 584 → 50 ms | 685 → 140 ms |
| Leghosszabb képkocka az elengedés után (mentéssel) | 217 → **34 ms** | 268 → **90 ms** |
| Elengedés első képkockája | 155 → 150 ms | 211 → 203 ms (a festés és újrarétegezés, BUGS.md) |
| Újrarajzolt doboz / vonal: elengedés, visszavonás | 1142 / 1455, 2322 / 2870 → 23 / 21, 3 / 1 | – |

Általános (`compare.mjs ujrarajz-elotte ujrarajz-utana`, egy futás): Chrome pásztázás 59,1 / 59,6 → 59,7 / 59,9 fps,
hideg pásztázás leghosszabb képkockája 167 → 50 ms; új vonal elengedése 295 → 219 ms, a húzás indulása 68 → 68 ms
(`chrome-dragdelay`). Safari `perf.py` mozgatás: doboz 45,2 → 50,7 fps (max 260 → 108 ms), konténer 46,5 → 52,8 fps
(max 246 → 94 ms), csoport 47,2 → 52,3 fps (max 244 → 94 ms); pásztázás változatlan (58,9 / 59,1 fps). A Safari lassú
nagyításának 322 → 798 ms-os csúcsa nem a javításé: ismételve a régi kóddal is 801 ms (`ujrarajz-elotte2`).
`chrome-vue.mjs p1000`: visszavonás 1192 → 393 ms főszál-munka (Vue 572 → 62 ms), húzás + elengedés 1027 → 873 ms
(Vue 402 → 280 ms; a maradék a jelenet 2–3 teljes újrarajzolása lenyomáskor és elengedéskor, 1000 doboz-elem
összevetése).

Működés: két Chrome ugyanazon a lapon (húzás, másik felhasználó húzása, visszavonás, újra, törlés és visszavonása a
vonalakkal, újratöltés után a szerver állapota), Safari WebDriverrel ugyanez egy klienssel – mind rendben.

## Öt további tétel a lenyomás, az elengedés és a módosítóbillentyűk körül – 2026-12-07

Release szerver tesztmódban (`thinknodes-perf`), `p1000`. A tételeket egyenként mértem, és csak a javulást hozókat tartottam
meg. A mérőlap a korábbi próbák húzásaitól elcsúszott (57 doboz helye, 11 szülője, 2 többletvonal); a mérések előtt a
generált eredetire állt vissza (a `p1000-glass` tartalma a `p1000` témájával).

1. **Húzás indulása, kényszerített stílusszámolás (elvetve).** A mátrix küldéskori számolása (`mouse.js` `flush()`) nem
   javított, a változás kikerült. 150 ms-os lenyomva tartással a trace-ben nincs nagy stílusszámolás. A maradék indulási
   költség a mozgó vonalak rétegének szerkezeti változásából jövő újrarétegezés (fent, 2026-12-01).
2. **Ctrl / Alt lenyomása.** A vászon `ctrl-held` / `alt-held` osztálya a kurzoron át (öröklődő tulajdonság) és a
   leszármazott-szelektorokon át a lap minden elemének stílusát újraszámolta. Most a vászon közvetlen gyermekei saját
   kurzort kapnak (`.editor-canvas > *`), a dobozok, vonalak és szövegsorok célkereszt / másolás / szöveg kurzora pedig
   csak a mutató alatti elemen, inline (`modifierCursor`, `pointerover`).
   - Osztályváltás stílusköltsége: Ctrl 70,5 → 0 ms, Alt → 9,8 ms (a megmaradt `.alt-held .wire-handle` szabály).
   - Kurzorok Chrome-ban és Safariban: doboz Ctrl = célkereszt, Ctrl+Alt a szövegsoron = szöveg, Alt = másolás, üres
     vászon = célkereszt; felengedés után nem marad inline kurzor.
3. **A jelenet újrarajzolása lenyomáskor és elengedéskor.** Két ok:
   - A `DomScene` minden vonal `moving` jelzőjét olvasta. A vonalrétegek most külön komponensek, 64 vonalas szeletekben
     (`WireLayer` / `WireChunk`), a mozgó vonalak rétege is külön (`MovingWires`). A jelző változása csak a mozgó vonalat
     tartalmazó szeletet rajzolja újra: ~0,1 ms a jelenet ~4,4 ms-a helyett.
   - Elengedéskor a `dropParent` a szülő nélküli dobozra is kiírta a `parent: undefined` értéket. A Vue ezt új mezőnek
     vette, és a `containerIDs` → `orderedNodes` → `wireLayers` lánc miatt a teljes jelenet újrarajzolódott. Most csak
     valódi változásnál ír.
   - Húzásonként a jelenet 2–3 → 0, a doboz 21–26 → 4–6, a vonal 15–34 → 4–9 rajzolást kap.
4. **Visszavonási lépés rögzítése.** A `worksheetChanges` gyors utat kapott: a változatlan elemet egy összevetéssel
   kezeli, mezőnkénti kulcshalmaz nélkül (1000 doboz, 1400 vonal: 3,1 → 2,1 ms). A teljes másolat (~3,6 ms) marad. A mentés
   (~14–22 ms, 70 ms-mal később) nem okoz lassú képkockát, ezért nem változott.
5. **Az elengedés első képkockája.** A festés és az újrarétegezés szabad dobozoknál már csak ~7 + 6 ms. A fő tétel a
   kezelő volt, benne a `layerBox` → `contentBox` újraszámolása: mind az 1436 vonal `wireGeometry`-gyorstárának
   ellenőrzése, vonalanként ~10 µs reaktív olvasás (~25 ms). Most a `contentBox` vonalanként megjegyzi a pontokat
   (`edgeBounds`), és csak annak a vonalnak számol újra, amelynek a végdoboza vagy a saját mezője változott. A horgonyos
   vonal mindig újraszámolódik. A kulcs a dobozokat nyersen olvassa, a követést a dobozciklus adja (`parent`, `shape`,
   hely, méret).
   - A `layerBox` ~25 → ~7–10 ms.
   - Helyesség: két messzi húzás után a rétegdoboz egyezik a friss lapon számolttal (ugyanazon a nagyításon), két
     visszavonás után a kezdetivel.

Első képkocka elengedéskor (`chrome-release.mjs`, szabad dobozok, 6 húzás mediánja, két futás; a régi oszlop a `b34f716`
commit ugyanazzal a szkripttel, `git stash`):

| Chrome, p1000 | `b34f716` | most |
|---|---|---|
| Felengedés → első képkocka | 99,6 / 99,9 ms | **66,3 / 67,1 ms** |
| ebből a kezelő (EventDispatch) | 72,2 / 72,4 ms | 37,3 / 38,1 ms |
| festés / újrarétegezés | 7,6 / 6,8 ms | 7,2 / 6,8 ms |

Összevetés az alapméréssel (`compare.mjs ujrarajz-elotte tetelek-utana`, illetve a reggeli javítás utáni
`ujrarajz-utana`), ugyanazokkal a parancsokkal, egy futás:

| p1000, Chrome | alapmérés | reggeli javítás után | most |
|---|---|---|---|
| Doboz húzása: elengedés / leghosszabb képkocka | 155 / 134 ms | 150 / 134 ms | **64 / 50 ms** |
| Csoport húzása: fps, lenyomás / elengedés | 48,7; 64 / 136 ms | 49,6; 43 / 122 ms | **55,2; 37 / 70 ms** |
| Ctrl / Alt lenyomása (késés) | 66 / 72 ms | 64 / 74 ms | **28 / 31 ms** |
| Kijelölő téglalap: fps, leghosszabb képkocka | 25,8; 249 ms | 26,4; 233 ms | 28,1; 133 ms |
| Új vonal: elengedés | 295 ms | 219 ms | 197 ms |
| Pásztázás hideg / meleg, fps | 59,1 / 59,6 | 59,7 / 59,9 | 59,4–59,7 / 59,7–59,9 |
| A húzás indulása (`chrome-dragdelay`) | 68 ms | 68 ms | 63–68 ms |

- A hideg pásztázás leghosszabb képkockája az első futásban 116 ms volt; két ismétlésben 49,8 / 49,8 ms (a reggeli
  javítás után 50 ms), tehát egyszeri kiugrás.
- `chrome-vue.mjs`: húzás + elengedés 873 → 797 ms főszál-munka, visszavonás 393 → 309 ms, nagyítás 1113 → 948 ms,
  pásztázás 709 → 594 ms. Az ott húzott dobozok konténerben állnak, a ledobás valódi szülőváltás, ezért náluk a jelenet
  továbbra is újrarajzolódik (23 doboz / 21 vonal).
- `chrome-undo.mjs`: visszavonás 96 → 20–30 ms (medián), a mentés utáni leghosszabb képkocka 34 → 17,7 ms.

Safari (`bench-all.py tetelek-utana`, `perf.py`; a reggeli javítás utánihoz képest):

- Doboz húzása: max 108 → 79 ms, elengedés 145 → 107 ms.
- Csomópont húzása: lenyomás 72 → 50 ms, elengedés 154 → 89 ms.
- Konténer húzása: elengedés 116 → 86 ms (lenyomás 21 → 27 ms).
- Kijelölő téglalap: 33,3 → 36,5 fps.
- `safari-undo.py`: visszavonás 152 → 85 ms. Az elengedés első képkockája ~200 ms maradt: ott konténerből húzott
  dobozok, a szülőváltás miatt a jelenet újrarajzolódik.
- A teljes nézetű pásztázás egy futásban gyengébbnek látszott (23,5 → 20,2 fps). Felváltva ismételve (új / régi kód,
  2-2 futás) lassú 22,3 / 21,6 ↔ 21,7 / 22,8, gyors 22,5 / 20,0 ↔ 18,3 / 20,5 fps, tehát zaj.

Működés: `./test.sh editor`; két Chrome (`chrome-undo-peer`, `chrome-undo-delete`); Safari (`safari-undo.py`, a Ctrl / Alt
kurzor) – mind rendben.

## Konténertag elengedése és az Alt lenyomása – 2026-12-07 este

Release szerver tesztmódban (`thinknodes-perf`), `p1000`, Chrome és Safari.

1. **Konténerből húzott doboz elengedése.** A szülőváltás új `containerIDs` / `elevatedNodes` halmazt, új `orderedNodes`
   és `wireLayers` tömböt adott akkor is, ha a tartalmuk nem változott, így a teljes jelenet és mind a 24 vonalszelet
   újrarajzolódott. Most a négy számított érték változatlan tartalomnál a korábbi példányt adja vissza (`sameSet` /
   `sameList`), a `layerOrder` a nyers dobozokon fut (proxy-olvasás nélkül), és a vonalszelet a teljes listát és a
   kezdőindexet kapja (a lista azonos, ha a rétege nem változott).
2. **Alt lenyomása.** A `.alt-held .wire-handle { pointer-events: none }` szabály az osztályváltáskor a lap minden
   elemének stílusát érintette (~10 ms). Most az Alt alatt csak a mutató alatti végpont-fogantyú kap inline
   `pointer-events: none`-t (`modifierCursor`), felengedéskor visszakerül.

| p1000 | előtte | most |
|---|---|---|
| Konténertag elengedése, Chrome (`chrome-release.mjs`, `TN_BOXES='^c\d+m'`, két futás) | 98,4 / 95,7 ms | **88,7 / 86,2 ms** |
| ebből a kezelő | 74 / 69 ms | 64 / 61 ms |
| újrarajzolt vonalszelet elengedésenként | 24 | 1 |
| Szabad doboz elengedése, Chrome | ~69 ms | ~69 ms |
| Alt osztályváltás stílusköltsége | 11–13,7 ms | **0 ms** |
| Alt / Ctrl lenyomásának késése | 31,2 / 27,7 ms | 31,3 / 27,3 ms (képkocka-alsó határ) |
| Safari `safari-undo.py`: elengedés / visszavonás (medián) | 203 / 85 ms | **192 / 73 ms** |

- Húzásos forgatókönyvek (felváltva új / régi, kétszer): kijelölő téglalap 27,3 / 26,9 fps vs 27,4 / 26,9 fps, csoport
  49,3 / 48,4 vs 48 / 48 fps, a doboz elengedése 68,7 / 69,7 vs 78,1 / 68,7 ms – visszaesés nincs. Húzás indulása
  (`chrome-dragdelay`) 69 ms.
- Helyesség: egységtesztek, `chrome-undo-peer`, `chrome-undo-delete` rendben; Alt a végpont-fogantyún 12 helyen
  (Chrome): előtte fogantyú-kurzor, Alt alatt másolás kurzor, Alt+húzás másolatot ad, felengedés után a fogantyú ismét
  megfogható. Safariban a `safari-undo.py` és a kurzorpróba rendben; a fogantyús próba Safariban nem futtatható (lásd
  BUGS.md: a WebKit nem találja el a fogantyút).
- A konténertag elengedéséből maradt: a kezelőben a `contentBox`, a visszavonási lépés teljes másolata és a `syncUi`.

## Új vonal elengedése – 2026-12-07 este

Release szerver tesztmódban (`thinknodes-perf`), `p1000`, Chrome és Safari. Új mérőszkript: `chrome-wire-release.mjs`.

1. **Az oda-vissza párok útvonaltérképe.** Minden vonal a teljes `routes` térképet olvasta (az ellenirányú pár
   vastagsága, `reverseWidth`), és a lap határoló dobozának (`contentBox`) kulcsában is a térkép azonossága állt. Új vonal
   felvételekor a térkép lecserélődött: mind az 1434 vonal újrarajzolódott, a `contentBox` mindegyik geometriáját
   újraszámolta. Most útvonalanként külön számított érték (`pairedWidth`): a vonal csak a saját párjának változására
   rajzolódik újra; a `contentBox` a pár vastagságát csak akkor veti össze, ha az útvonalak halmaza változott.
2. **Célkeresés elengedéskor.** A felengedés helyén az előnézet és a végleges vég is kiszámolódott (kétszer a dobozok,
   a vonalvégek és az `elementsFromPoint`). Új vonalnál az előnézet elmarad. A dobozkeresés (`snap`) befoglaló dobozzal
   szűr a formavizsgálat előtt, a szabad vonalvégek keresése (`nearbyEnd`) nyers vonalakon fut.
3. **A határoló doboz két lépésben.** A dobozok kiterjedése (`nodeExtent`) külön számított érték: vonal felvételekor
   nem járja be újra az 1202 dobozt.
4. **Stabil szeletek.** A vonalrétegek és a végpont-fogantyúk 64-es szeletei a tartalmuk szerint azonos tömbök
   maradnak: új vonalnál 1 szelet rajzolódik újra a 23 helyett, a fogantyúrétegben 64 vonal az 1434 helyett.
5. **Hiba közben: a vonal felirat-mezője.** A 033a43c (HTML-réteg) óta a vonal címkéjének mezője `foreignObject`
   nélkül az SVG-ben állt: nem rajzolódott ki és nem volt fókuszálható. Új vonal után a fókusz a dobozon maradt, a
   Ctrl+Z-t a gépelésvédő elnyelte, a vonal nem volt visszavonható (`chrome-drag` `drag.wire.restored false`). A mező most
   a világ HTML-elemeként áll a címke helyén (`EdgeLabelEdit`), és a megjelenésekor kap fókuszt.

| p1000, Chrome | előtte (`37b7886`) | most |
|---|---|---|
| Új vonal elengedése (`chrome-drag`, két futás) | 202 / 208 ms | **109 / 100 ms** |
| – trace szerint (`chrome-wire-release`, medián) | ~310 ms (kezelő 286 ms) | **~93 ms** (kezelő ~77 ms) |
| – újrarajzolt vonal / vonalszelet | 1437 / 23 | 3–6 / 1 |
| Új vonal húzása, fps | 48,8 / 50,9 | **56,9 / 57,7** |
| Vonalvég áthúzása: elengedés / fps | 178 / 55 | **79 / 58** |
| Új vonal visszavonása | megmaradt | rendben |
| Szabad doboz elengedése (`chrome-release`, két futás) | 67,7 / 67,4 ms | 68,6 / 65,8 ms |
| Húzás indulása (`chrome-dragdelay`) | 63–69 ms | 66 ms |

- Safariban az új vonal elengedése nem gyorsult (régi kód ~225 ms, most ~235–240 ms). Ebből ~125–135 ms a felirat
  mezőjének `focus()`-a: a DOM-változás utáni teljes stílus- és elrendezés-számolás itt fut le (a régi kódban a láthatatlan
  mező fókuszálása ugyanígy kikényszerítette). Kirajzolás utánra halasztva sem csökken – az első képkocka így is ennyi.
  Safari `safari-undo.py`: elengedés 196, visszavonás 73 ms (a korábbival egyező).
- Helyesség (Chrome): egységtesztek, `chrome-undo-peer`, `chrome-undo-delete` rendben; új vonal felirata beírható és
  visszavonható; meglévő vonal felirata dupla kattintással írható; ellenirányú vonal felvételekor a meglévő pár eltolódik,
  visszavonás után visszaáll. Safari: új vonal felirata beírható, öt vonal létrehozása és visszavonása rendben.

## Kijelölő téglalap – 2026-12-07 este

Release szerver tesztmódban (`thinknodes-perf`), `p1000`, Chrome és Safari.

1. **Pillanatkép a húzás elején.** A `marqueeHits` képkockánként a teljes lapot reaktívan bejárta (1202 doboz, 1434
   `wireGeometry`): a teljes nézetben ~40 ms JS képkockánként. Most a gesztus elején egyszer felvett pillanatképből számol
   (nyers dobozok, vonalanként a geometria és a befoglaló doboza); a befoglaló dobozon kívüli vonal egy összevetéssel
   kiesik, a teljesen belül álló egyenes vonal találat, csak a határon állók kapnak pontos vizsgálatot (`edgeInRectangle`).
   Elengedéskor a kijelölés a friss lapból számolódik. Változatlan tagságnál az előző eredmény marad: a `syncUi` csak
   tagságváltáskor fut.
2. **A mozgásjelzők külön.** A vonal `moving` / `dragged` és a doboz `shifted` jelzője külön reaktív térképben is áll
   (`edgeMotion`, `nodeShift`). A vonalszelet, a végpont-fogantyú, a mozgó réteg és a vonal geometriája (`drawnNode`) csak
   ezeket olvassa, így egy doboz vagy vonal kiemelése nem rajzolja újra a szeletét, a fogantyúit és a hozzá kötött vonalakat.

| p1000 | előtte (`1a953bd`) | most |
|---|---|---|
| Téglalap, Chrome, 100% (`chrome-drag`, két futás) | 28,5 / 28,5 fps | **57,6 / 59,2 fps** |
| Téglalap, Chrome, teljes nézet (367 doboz), fps | 11,2–12,6 | 18,5–20 |
| – rajzolás egy húzás alatt: vonal / fogantyú / szelet / mozgó réteg | 3240 / 3240 / 617 / 84 | 1426 / 0 / 0 / 0 |
| – JS a húzás alatt | 6,8 s | 1,5 s |
| Téglalap, Safari (`perf.py --only rectangle`) | 27,6 fps, max 103 ms | **45,4 fps, max 51 ms** |

- A teljes nézetben a maradék a Chrome újrarétegezése és festése (a húzás alatt Layerize ~1,1 s, Paint ~0,7 s): minden
  tagságváltáskor a téglalapba eső dobozok kijelölt képe valóban megváltozik. Ez csak úgy szűnne meg, ha a húzás közbeni
  kiemelés a fedőrétegre (a téglalap vásznára) rajzolódna – megjelenésbeli kérdés, TODO.md.
- A kiemelés és a végleges kijelölés mindkét irányban (benne lévők 373 / 367, érintettek 406 / 394) egyezik a régi
  kóddal. A többi húzás (doboz, csoport, vonalvég, új vonal), az Alt / Ctrl és a húzás indulása (64 ms) változatlan;
  egységtesztek, `chrome-undo-peer`, `chrome-undo-delete` rendben.


## Safari: szerkeszthető mezők a vásznon – 2026-12-07 este

Release szerver tesztmódban (`thinknodes-perf`), `p1000`, Safari WebDriver (próbák: a világ elemei közé tett mező).

A Safari az új vonal elengedésekor mért ~130 ms-os stílus- és elrendezés-számolása nem a DOM-változásé volt, hanem a
mező fajtájáé. A vásznon (a `.world` alatt) álló szerkeszthető `<input>` fókuszálása p1000-en ~50 ms (kirajzolással
~180 ms), és szinte minden leütése ~70 ms; a lapon kívül 22 ms. A `textarea` és a `contenteditable` fókusza ~1–2 ms, a
leütés ~5 ms. Valószínű ok a Safari automatikus kitöltése, amely a mező környezetét bejárja. Nem segít: `autocomplete=off`
(mezőn, `form`-on), `type=search`, `autocorrect` / `spellcheck` ki, `form`-ba tétel. Az írásvédetten fókuszált, utána
szerkeszthetővé tett `<input>` fókusza 4 ms, de a leütései ugyanúgy ~70 ms-osak, ezért ez nem megoldás.

Javítás: a vásznon álló egysoros mezők `textarea`-k (`rows=1`, `wrap=off`, sortörés nélkül; Enter nem tör sort, beillesztett
sortörésből szóköz): a vonal felirat-mezője (`editOverlay`) és a táblázat három mezője – a billentyűzet-nyelő, a cella
szerkesztőmezője és a képletsor (`table-view.js` `lineField`). A méret és a viselkedés változatlan (Chrome és Safari:
azonos befoglaló dobozok; gépelés, Enter, Alt+Enter, Escape, képletsor egyező).

| p1000, Safari | előtte | most |
|---|---|---|
| Új vonal elengedése (`safari-wire`, medián) | ~240 ms | **~117 ms** |
| – a felirat-mező fókusza | 123–134 ms | 0–1 ms |
| Táblázat: első betű a cellán (a mező megjelenik) | 79 ms | **29–31 ms** |
| Táblázat: további betűk | 30 ms | 19 ms |
| Táblázat: Escape (vissza a nyelőre) | 75–76 ms | 31–32 ms |
| Táblázat: cellára kattintás | 26 ms | 27 ms |

- A táblázatos próba (8 cella: kattintás, „abc”, Escape; a lapon nem változik semmi) a WebDriver kettős kattintása
  helyett kijelölés után mesterséges `dblclick`-kel lép a szerkesztőbe (BUGS.md).
- A panelek (tulajdonságok, keresés) mezői a vásznon kívül állnak: maradtak `<input>`-ok.

## Safari: a doboz elengedése és a húzás indulása – 2026-12-07 éjjel

Release szerver tesztmódban (`thinknodes-perf`), `p1000`, Safari WebDriver. Mérés a lapon belül: a felengedés kezelői, a
mikrofeladatok, a kényszerített elrendezés, majd a következő képkockák (rAF → setTimeout); a húzás indulásánál az első
mozdulattól. Az „animációk ki” jelzővel (`data-still`), hogy a futó pöttyök ne zavarjanak (lásd lent).

**Ok.** A felengedés után ~105 ms-ig nem fut JS. A világ elrejtésével (`visibility: hidden`) ez 3 ms, tehát festés: a
teljes lap újrafestődik. Kiváltói (külön próbákkal, egyenként ~85–220 ms):
1. a húzott doboz saját rétegének (`will-change: transform`, `steadyLift`) keletkezése és megszűnése a lap közepén;
2. a mozgó vonalak teljes lap méretű, sarokpontos rétegének (`MovingWires`) be- és kikerülése.

Bármelyik egyedül is teljes újrafestést vált ki: csak az egyiket kiiktatva az elengedés 90–105 ms marad. Ha a réteg az
elengedés után megmarad, a képkocka 12 ms. A Chrome-ban mindkettő kell (újrarétegezés nélküli mozgás, PERF.md 10. szabály).

**Javítás (csak a Chrome-on kívül):** a húzott elem a festésben mozog, nem kap saját réteget (`tnPerf.liftLayer`), a
mozgó vonalak rétege pedig állandóan megvan (`tnPerf.movingLayer`). A Chrome alapértékei változatlanok.

| p1000, Safari | előtte | most |
|---|---|---|
| Szabad doboz: a húzás indulása, teljes nézet (első mozdulattól a képkockákig) | 268 ms | **77 ms** |
| – elengedés, teljes nézet | 166 ms | **68 ms** |
| Konténertag: a húzás indulása / elengedés, teljes nézet | 147 / 128 ms | **67 / 54 ms** |
| Doboz, közeli nézet (140 px-es doboz): indulás / elengedés | 107 / 94 ms | **71 / 75 ms** |
| Csomópont, közeli nézet: elengedés | 84 ms | 63 ms |
| `safari-undo.py` (animációkkal): elengedés / visszavonás | 181 / 72 ms | 150 / 76 ms |
| `perf.py move` (közeli nézet): doboz / csomópont / konténer / csoport, fps | 53 / 55 / 53 / 60 | 55 / **45** / **47** / 60 |

- Az ár: közeli nézetben a csomópont és a konténer folyamatos húzása ~8–10 fps-sel lassabb (a mozgó elem minden
  képkockában újrafestődik). A mozgó vonalak rétegének állandó saját rétege ezen nem segít (44 fps). BUGS.md.
- A felső, lap méretű rétegek (fogantyúk, fedőréteg) állandó saját rétege nem segített (105 ms).
- Nem segített a `lift: false` sem (a modellben mozgatás): az elengedés 90 ms, a konténer húzásának JS-e 66 → 1077 ms.
- **Animált vonalak teljes nézetben:** a 38 futó pötty (`tn-dot`) miatt Safariban üresjáratban is minden képkocka ~67 ms
  (15 fps); „Animációk ki” állásban 17 ms. Minden művelet után ennyi még rárakódik. BUGS.md.
- Helyesség: Safari `safari-undo.py` (húzás, visszavonás, újra, törlés és visszavonása) és `safari-wire` rendben; Chrome
  `chrome-dragdelay` 68 ms, `chrome-drag` változatlan; egységtesztek rendben.

## Futó pöttyök kis nagyításon, kijelölő téglalap a fedőrétegen – 2026-12-08 (döntések: 2026-12-08)

Release szerver tesztmódban (`thinknodes-perf`), `p1000`.

1. **Futó pötty kis nagyításon.** Ahol a pötty a képernyőn 3 képpontnál kisebb (p1000 teljes nézete: ~0,8 px), a pötty
   nem animál (`data-tiny`, a nézet rögzítésekor, `pauseOffscreen`), a vonal elején áll; ránagyítva a közös ütemre igazodva
   újra fut. Safariban a szüneteltetett (`animation-play-state: paused`), de látható animáció is minden képkockát
   drágít (65 ms), ezért az animáció teljesen lekerül (`animation: none`).
2. **Hiba közben: a képernyőn kívüli animáció nem állt meg.** A pötty animációja a saját `style`-jában áll (`animation:`
   rövidítés), amely a lejátszás állapotát is beállítja, és felülírta az app.css `animation-play-state: paused`
   szabályát: a képernyőn kívüli pöttyök (2026-12-06 óta szüneteltetendők) futottak. A szabályok most `!important`-ok.
3. **Kijelölő téglalap.** Húzás közben a téglalapba eső dobozok és vonalak a fedő-canvasra kapnak kiemelést (a saját
   kijelölés színével: a doboz körvonala, a vonal útja), a dobozok csak elengedéskor kapják meg a kijelölést. A dobozok és
   vonalak húzás közben nem rajzolódnak újra.

| p1000 | előtte | most |
|---|---|---|
| Safari, üresjárat teljes nézetben (38 pötty) | 15 fps (65–67 ms) | **60 fps (17 ms)** |
| Chrome, közeli nézet: futó / álló pötty (35 a képernyőn kívül) | 38 / 0 | 3 / 35 |
| Chrome, téglalap teljes nézetben (367 doboz) | 18,5–20 fps | **54–56 fps** |
| Chrome, téglalap 100%-on (`chrome-drag`) | 57,6 / 59,2 fps | 57,6 fps |
| Végleges kijelölés (benne / érint) | 367 / 394 | 367 / 394 |

- A kiemelés húzás közben más, mint a végleges kijelölés képe (keret / áttetsző sáv a fedőrétegen, fényudvar nélkül).
- Safari-mérés (téglalap, közeli nézetű húzások) nem hiteles: 2026-12-08 éjjel egy nyitva maradt macOS-ablak miatt a
  WebDriver egéreseményei nem jutottak el a laphoz (BUGS.md).

## Safari: a húzott elem rétege a nézettől függ – 2026-12-08

Release szerver tesztmódban (`thinknodes-perf`), `p1000`, Safari WebDriver (a macOS-ablak lezárása után).

Az újramérés (`perf.py --only rectangle,move`, közeli nézet) a „Safari: a doboz elengedése” javítása után: a csomópont és
a konténer húzása réteg nélkül 41 / 43 fps, a régi beállítással (`liftLayer: true`) 54 / 51. Külön próbával a különbséget a
húzott elem saját rétege adja, a mozgó vonalak rétege nem. A réteg keletkezésének ára a látható lap méretével nő: közeli
nézetben a húzás indulása és az elengedés mindkét változatban hasonló, teljes nézetben viszont réteggel drága.

**Változtatás (csak a Chrome-on kívül):** a húzott elem akkor kap saját réteget (`will-change`), ha a nézetben legfeljebb
`liftLimit` (150) doboz látszik. A látható dobozokat a nézet rögzítésekor a `pauseOffscreen` számolja. Ha a `liftLayer`
meg van adva, az dönt.

| p1000, Safari | réteg nélkül (előtte) | a nézettől függő réteg (most) | mindig réteg (`liftLayer: true`) |
|---|---|---|---|
| `perf.py move` (közeli nézet): doboz / csomópont / konténer, fps | 54 / 41 / 43 | 54 / **51** / **51** | 53–55 / 53–54 / 49–51 |
| – lenyomás / felengedés → képkocka (közeli nézet), ms | doboz 42 / 117, csomópont 41 / 76, konténer 31 / 85 | doboz 43 / 129, csomópont 31 / 115, konténer 27 / 105 | doboz 23 / 144, csomópont 40 / 103, konténer 24 / 107 |
| Csomópont, teljes nézet (1226 látható doboz): fps, lenyomás / felengedés → képkocka | – | 55–56 fps, 26–41 / 61–67 ms (nincs réteg) | 42–46 fps, 43–55 / **172–220 ms** |

- A kijelölő téglalap (közeli nézet): 54 fps (régi beállítással 58); a különbség a zajon belül van.
- A teljes nézetű mérés a `Tests/Perf/safari-full-drag.py` próbával készült (H: teljes nézet, két húzás dobozonként).

## Táblázat margó nélkül, Safari minimális betűméret, álló vonalak – 2026-12-08

Release szerver tesztmódban (`thinknodes-perf`), Safari WebDriver.

- **Vonalanimáció 15% alatt áll** (`wireStill`). A p1000 teljes nézete (minden doboz látszik) Safariban, `perf.py`: üresjárat
  59,9 fps, lassú pásztázás 58,8, gyors 52,8 (előtte kb. 19–23); lassú nagyítás 23,6, gyors 26,3 fps (előtte 11–15). A
  nagyításban maradnak 100–350 ms-os képkockák; a JS-idő elhanyagolható, ez a Safari újrafestése minden új léptéknél (BUGS.md).
- **Safari minimális betűmérete** (a felhasználó gépén 14 px): a böngésző a `font-size × zoom` értéket emeli meg, a
  transzformot nem. A táblázat és a CSV élő HTML-je ezért `zoom: F` + `transform: scale(1/F)` keretben áll
  (`font-zoom.js`, F = ⌈minimum / 9⌉; a `left` / `top` is F-fel osztva). A régi WebKit-zoom alatt a
  `getBoundingClientRect` a látványt F-fel osztva adja: az abszolút méréseket a `clientRect()` javítja (az arányos mérések
  kiejtik). A nyugalmi kép, a kijelölt és a szerkesztett táblázat így Safariban is azonos betűvel, ugrás nélkül jelenik meg.
  Később aznap a szöveg-, kód- és .md fájl dobozára is (a kód kijelölve 14 → 11,96 px, mint a nyugalmi képen); a súgó
  (`tooltip.js`) horgonya is `clientRect`-tel mér.
- **Táblázat margó nélkül:** a táblázat (saját és CSV) bal és felső széle a doboz kerete, a szerver nyugalmi képe is így
  rajzol; a 300 sornál kisebb CSV olvasóképe a szerkesztő rácsa (24 px-es sorok), így a szerkesztés nem ugrik.
- **Végpont-fogantyú Safariban:** valódi egérrel mind a 6 kipróbált fogantyú megkapja a `pointerdown`-t (p300). A korábbi
  „nem találja” eredményt a mérés okozta: Safariban a fogantyúréteg `getScreenCTM`-je rossz (a `screen-matrix.js` ismert
  esete), a doboz közepe (`getBoundingClientRect`) 29/30 találat.
- **A doboz elengedése p1000-en (2026-12-08, Chrome, tájékoztató – közben más folyamat is futott):** a CPU-profil szerint
  a kezelő nagy része a lap határainak újraszámolása (`nodeExtent` + `contentBox`: az 1434 vonal reaktív bejárása és a
  Vue függőségkönyvelése, kb. 15–18 ms). A rétegek mérete (`layerBox`) a mozdulat vége után 150 ms-ig a húzás közbeni marad
  (`layerHold`), így a számolás az elengedés képkockája után, nyugalomban fut. A visszavonási pillanatkép (`snapshotBoard`)
  csak a változott dobozt / vonalat másolja. Kezelő (EventDispatch, medián) 42 → 30 ms, a képkocka 77 → 67 ms; pontos
  újramérés csendes gépen kell. A maradék: `syncUi`, `finishPointer`, a mentés JSON-másolata (`commit`: a teljes lap
  `copy` + `encodeWorksheet`) és az ebből eredő szemétgyűjtés.
- **Mérőszkriptek Safariban, nagyított rétegben:** a `perf.py` cellakeresője és görgő-lépése a `zoom: F` réteg
  (font-zoom.js) régi WebKit-téglalapját F-fel szorozva is kipróbálja; a nézetmódbeli görgő eddig a valódi hely felére esett,
  és a táblázat görgetése helyett a vásznat kicsinyítette (k 0,89 → 0,03).
- **Újramérés csendes gépen (2026-12-08 délután, release):**

  | Mérés | Előtte | Most |
  |---|---|---|
  | Chrome, p1000, doboz elengedése – kezelő / képkocka | 38 / 66 ms | 24 / 68 ms |
  | Chrome, p1000, konténerből húzott doboz elengedése – kezelő / képkocka | 62 / 87 ms | 40 / 64 ms |
  | Chrome, p1000, húzás indulása (`chrome-dragdelay`) | 63–69 ms | 70–73 ms; a régi `editor.js`-szel váltott párban ugyanígy 69–71 ms (zaj) |
  | Safari, p1000 teljes nézet nagyítása, lassú / gyors | 23,6 / 26,3 fps | 26,1 / 28,9 fps (140–320 ms-os képkockák, JS 5–7 ms) |
  | Safari, `doboz-300` nagyítása, lassú / gyors | 52,5 / 42,7 fps | 52,5 / 42,2 fps |
  | Safari, `gorgetes/tipusok` lassú nagyítása | 55,7–56,8 fps | 54,8 fps |
  | Safari, konténer húzása (`kontener/alap`): fps, indulás / elengedés | 53,5 fps, 134 / 80 ms | 56,2–56,7 fps, 68–71 / 64–71 ms |
  | Safari, csoport húzása (`doboz-300`, 16 doboz): fps, legnagyobb képkocka | 55,6 fps, 66 / 74 ms | 59,4 fps, 43 ms |

  Az elengedés képkockája Chrome-ban a kisebb kezelő ellenére sem rövidebb szabad doboznál: a képkocka a következő
  vsync-re vár (a részek összege kb. 49 ms, a többi várakozás).
- **Konténer húzásának indulása (2026-12-08 délután):** a csoporton belüli vonalak (mindkét végük a húzott dobozok között)
  eddig „mozgónak” számítottak: az első mozdulatnál átköltöztek a mozgó vonalak rétegébe (vonalanként új komponens), és a
  végpont-fogantyúik is újrarajzolódtak (150 dobozos konténer: 141 + 141 rajzolás az indulás képkockájában). A mozdulat
  alatt amúgy is közös eltolással mozognak (`moveGroupLive`, `batchShift`), ezért Safariban már nem mozgók
  (`interiorStill`, kapcsoló: `tnPerf.interiorStill`). Safari, `test/kontener/alap`: indulás 68–71 → 49–50 ms, elengedés
  64–71 → 56–59 ms, 56–57 fps; az indulás képkockájában a JS ~1 ms. Chrome-ban kipróbálva (p1000, váltott párok) az
  elengedés 86 → 110–135 ms lett (a nagy vonalrétegben eltolt elemek), ott marad a mozgó réteg. Safariban a konténer saját
  rétege (`liftLayer: true`) rosszabb: indulás 107 ms; az alapbeállítás (150 látható doboz fölött nincs réteg) a jó.

## Safari: nagyítás (p1000, doboz-300, gorgetes/tipusok) – 2026-12-08

Csendes gépen mérve (`perf.py --only zoom_slow,zoom_fast`, release), előtte → utána:

| Lap | Lassú nagyítás | Gyors nagyítás |
|---|---|---|
| `p1000` teljes nézet | 26,1 → 53,8 fps (140–320 ms-os képkockák → egy 239 ms-os) | 28,9 → 60 fps |
| `test/perf/doboz-300` | 52,5 → 59,4 fps | 42,2 → 60 fps |
| `test/gorgetes/tipusok` | 54,8 → 60 fps | 60 fps |

Chrome `p1000` (`chrome-zoom.mjs`): lassú 49 → 57,8, gyors 56,2 fps, a rögzítés csúcsa 133 → 50 ms.

Három külön ok, kizárásos és lépésenkénti méréssel (a JS lépésenként 0–5 ms, a stílus és az elrendezés ~1 ms volt, mégis
voltak 50–320 ms-os képkockák):

1. **A háttérrács mintája** (`drawGrid`, sok pont): az egypontos, 2–5 képpontos csempét Safari 2D-vászna csempénként rakta
   ki; egy újrarajzolás 40–320 ms (a canvas-munka a GPU-folyamatban fut, a JS-időben nem látszik). A csempe most legalább
   64 képpontos, több ponttal (a kép ugyanaz).
2. **A nézet rétege** (`.world-shift`): ha a mozdulat a rögzített lépték felénél (0,5) kisebbre kicsinyít, Safari minden
   további lépésnél 110–250 ms-ot rajzolt; a rögzített lépték felett, vagy kisebb léptékről indulva, nem. Safariban ilyenkor a
   világ a mozdulat közben is új léptékre rögzül (`editor.js previewView`, `tnPerf.recommit`, 0 = ki): egyetlen újrafestés
   (p1000: ~240 ms). Chrome-ban nem kell. A `.world-shift` animációként (szüneteltetett Web Animation) való mozgatása
   Safariban nem segített.
3. **Görgethető dobozok** (`overflow: auto`): Safari külön rétegként tartja őket, és kb. 40% alatti nagyításon minden
   léptékváltásnál újrarajzolta (35–60 ms, kisebb léptékről indulva akár 125–490 ms). 50% alatt (`[data-far]`) a nem
   kijelölt dobozok tartalma `overflow: hidden` (app.css); a görgetési helyzet megmarad.

Mellékesen: a nézet rögzítésekor a `pauseOffscreen` a vonalak kiterjedését az eltárolt pontjaikból számolja (`wireExtent`)
a `getBBox` helyett (Chrome p1000: ~115 ms rögzítésenként). Nyitva: Chrome-ban a 15% átlépésekor a `getAnimations`
(`queueMotionAlign`) ~170 ms.

## Élő weboldal kicsinyítés közben – Safari (2026-12-09, WebTeszt lap, G9 .web doboz)

**Tünet:** élő .web dobozos lapon a kicsinyítés Safariban erősen lassul (minél kisebb a nagyítás, annál inkább).

**Mérés** (`perf.py --only zoom_slow,zoom_fast`, debug szerver tesztmódban, `test/webteszt/webteszt`, rövid próbák, 1 futás):
élő ablakkal lassú / gyors kicsinyítés 11,8 / 24,3 fps, a leghosszabb képkocka 2230 ms; élő ablak nélkül (`webLive: false`)
60 / 60 fps. Chrome-ban nem lassú (`chrome-trace.mjs … zoom`: 1 → 0,5 → 0,2 nagyításon 39 / 37 / 56 fps, a GPU raszterez).

**Ok** (kizárással, a G9 oldal másolatán, `test/webteszt-meres`): Safari az élő oldal **saját rétegű elemeit** – `backdrop-filter`
(a ragadós fejléc elmosása), `filter` (árnyék), `will-change` – a szerkesztővel közös szálon minden léptékváltáskor újrarajzolja.
Egyenként kikapcsolva nem javul (több forrás van), mindhármat kikapcsolva 60 fps; egyszerű oldal ugyanakkora dobozban 60 fps. Nem
számít: a világréteg újrarögzítése (`recommit`), a csomagoló lekerekített vágása, `will-change` a csomagolón vagy az iframe-en,
a képek, betűk, animációk, rögzített elemek, a dokumentum hossza. Ha az iframe nagyítás közben rejtve van: 54,8 / 57,3 fps.

**Javítás:** Safariban (`tnPerf.webZoomPicture`, alapból `!chromeEngine`) nagyítás / kicsinyítés közben az élő ablak rejtve van
(`data-zooming` a csomagolón, Vue-újrarajzolás nélkül), alatta a doboz képe látszik – csak ha a kép a látott állapotot mutatja (a
látott állapot helyi képe, vagy a kezdőoldal tetején a doboz pillanatképe); az interaktív ablak látszik. A görgetett / aloldalon
álló ablakról tétlen pillanatban helyi kép készül (`refreshLocalView`), hogy a következő nagyításkor is képre válthasson.

**Utána** (ugyanígy mérve, a végleges kóddal): lassú / gyors kicsinyítés 58,3 / 57,9 fps, a leghosszabb képkocka 79 / 55 ms;
ugyanekkor `webZoomPicture: false`-szal 31,3 / 25,7 fps, 343 / 808 ms.

## Interaktív élő ablak kicsinyítés közben – Safari (2026-12-11, `test/webteszt-meres/interaktiv`, G9)

Eddig zoom közben csak a nem interaktív élő ablak váltott képre (fent); az éppen használt ablak élő maradt. Most az
interaktív ablak is képre vált, amíg a felhasználó nem érintette meg (kattintás, billentyű, mező: a híd egyszer szól,
`touched`; görgetés és aloldal után amúgy sincs a látott állapotot mutató kép). A rejtett ablak elveszti a fókuszt: a zoom
végén visszakapja (`focusLive`). Kapcsoló: `tnPerf.webZoomActive` (alapból be, ahol a `webZoomPicture` él: Safari).

(2026-12-16 óta elavult: a képre váltást a színes keret váltotta, lent; a szkript a régi `data-zooming` képcserét vizsgálja.)

Mérés: `python3 -u Tests/Perf/safari-web-zoom-active.py 2` (debug szerver tesztmódban, `TN_FRONT=1`), 2 kör:

| Interaktív G9 ablak | lassú kicsinyítés | gyors kicsinyítés | p95 | leghosszabb képkocka |
|---|---|---|---|---|
| élő marad (`webZoomActive: false`) | 54,3 / 28,0 fps | 52,3 / 53,1 fps | 35–39 ms | 63 / 1501 ms |
| képre vált (alap) | 59,5 / 59,5 fps | 59,4 / 58,4 fps | 18–22 ms | 54 / 45 ms |
| megérintve (élő marad) | 56,8 / 53,4 fps | 54,1 / 54,0 fps | 31–36 ms | 43 / 109 ms |

A fókusz mindhárom esetben az oldalnál maradt, az ablak interaktív maradt. Szemmel (villanás) nincs megnézve.

## Élő weboldal használata után akadó vászon – Safari (2026-12-16)

**Tünet (felhasználói jelzés):** munka egy élő `.web` dobozban, a kijelölés megszüntetése, majd kicsinyítés: a vászon sokáig akad.
Az 1.97 próbája (felhasználó, éles szerver, 2026-12-16): egy felhasználóval is akad, tehát nem a közös munka a fő ok. Ezért az élő
weboldal automatikus képkészítése (`webPictures`) ideiglenesen, a zoom közbeni képcsere csak a mérés idejére volt kikapcsolva.

**Mérés** (`safari-human.py test/flexpont/kezelo_felulet 1 1 … wheel`, debug szerver, 2520×1380, vendégként, kattintás nélkül; egy felhasználó,
futásonként 1 kör, azonos mozgás; a FlexPont lap helyi másolata, két élő oldal):

| | összes akadás | leghosszabb képkocka | hol |
|---|---|---|---|
| kép nélkül, végig élő (a próba) – 1. / 4. futás | 23,3 / 10,3 mp | 2998 / 1818 ms | zoom közben és utána is |
| képcserével (1.97) – 2. / 3. futás | 8,6 / 8,1 mp | 2759 / 3276 ms | a zoom sima; az utána induló pásztázás akad |
| élő oldal nélkül, csak a képek (`webLive: false`) – 5. futás | 0,3 mp | 36 ms | sehol |

(Az 1. futás elején a Safari-ablak nem volt fókuszban, és ez volt az első betöltés: a két „kép nélkül” futás szórása nagy.)

**Ok:** az **élő oldal** újrarajzolása a szerkesztővel közös szálon (a hosszú képkockákban nincs szkript) – ugyanaz a jelenség, mint a G9
oldalnál (fent). A képek nem okoznak akadást: csak képpel 0,3 mp, és képcserével a zoom sima. A képcsere csak elhalasztja a munkát: amikor
a mozdulat után az élő ablak visszajön, egyszerre rajzolódik újra (akár 3 mp), és a már induló pásztázást fogja meg. A képkészítés ezen a
lapon nem játszott szerepet. Hogy az oldal melyik eleme drága (elmosás, árnyék, animáció), nincs kizárással megmérve.

**Háttérszál – nem lehet** (Safari 18.6, macOS 13.7, igen/nem próba): egy lefoglalt iframe a szülőlapot is megállítja, azonos címről, másik
címről (`127.0.0.1` ↔ `localhost`) és `sandbox`-ban betöltve is, tehát az élő oldal mindig a szerkesztő szálán fut. Workerben nincs DOM.

**Megoldás (felhasználói döntés, 2026-12-16):** nyugalomban minden léptékben az élő oldal látszik, egy kattintással interaktív; kép nincs a
helyén. Pásztázás és nagyítás közben minden élő oldal áll, az interaktív is (`freeze`). Léptékváltáskor Safariban az oldal helyén a saját
háttérszínével kitöltött keret áll (`webCover`), az oldal elmosásai és szűrői szünetelnek (`webEffects`, a híd `effects` üzenete); a vászon
megállása után 0,4 mp-cel (`webCalm`) ablakonként jönnek vissza (`suspendLive`, `settleLive`), közben induló pásztázás ezt elhalasztja.
Az élő oldal egyszer töltődik be: nincs memóriakeret és darabkorlát, LowPerformance módban sem ürül ki.

Mérés ugyanazzal a bejárással (egy kör futásonként, nem interaktív oldalak):

| | összes akadás | leghosszabb képkocka | 33 ms fölötti képkocka |
|---|---|---|---|
| színes keret + szüneteltetett effektek (**alap**), 2 futás | 1,3 / 0,9 mp | 195 / 114 ms (megálláskor), zoom közben 69 / 55 ms | 21 / 11 a ~1440-ből |
| élő oldal látszik, effektek szünetelnek, 2 futás | 8,3 / 8,7 mp | 1750 / 2474 ms | 40 / 47 |
| élő oldal látszik, minden effekt megy, 1 futás | 12,6 mp | 1503 ms | 43 |

Az effektek szüneteltetése tehát önmagában kevés, a keret a döntő. Keret mellett, megállás utáni visszatéréskor nem látszott különbség
(`safari-web-select.py`, 1-1 futás: leghosszabb 90 ms szüneteltetve, 76 ms nélküle). Álló vászonnál az asztaltérkép kijelölése, használata és a
kijelölés megszüntetése 60 fps (leghosszabb 27 ms): a teljes oldalas elmosás mint ok nem igazolódott. Az interaktív oldal
fölötti és a többfelhasználós mérés lent. Működési ellenőrzés: `safari-web-cover.py`.

**Pótolt mérések** (1.99, 2026-12-16; `safari-web-more.py hasznalat | ketten | sok`, debug szerver tesztmódban, FlexPont-másolat, 0,31-os
alapnézet; szakaszonként a leghosszabb képkocka; csak az elöl lévő Safari-ablakkal futott körök):

| | egy felhasználó (3 futás) | két felhasználó (2 futás) | 12 élő oldal (2 futás) |
|---|---|---|---|
| csippentés be / ki az interaktív oldal fölött | 34–45 / 115–224 ms | 57–130 / 198–448 ms | – |
| **pásztázás (jobb gomb)** | 31–94 ms | **3206 / 6435 ms** (összes akadás 6,4 / 14,1 mp) | 52–55 ms |
| görgő be / ki a kijelölés megszüntetése után | 33–42 / 90–108 ms | 92–142 / 274–411 ms (ki: ~36 fps) | 81–268 / 173–216 ms (ki: 41–53 fps) |

- Két felhasználó: a másik résztvevő Chrome-ja ugyanazon a gépen, végig az oldalban kattintgatott. Nem elöl lévő Safarival két további körben a
  pásztázás 151 / 205 ms volt, tehát a nagy megállás 4 körből 2-ben jött elő. Egy felhasználóval, nem elöl lévő ablakkal is volt 2 kör
  1,45–1,48 mp-es megállással. Az ok és a javítás lent („rétegek memóriája”).
- Memória (a Safari összes lapfolyamatának RSS-e, betöltés előtt → után): 2 élő oldal +180–240 MB a szerkesztővel együtt, 12 élő oldal +430 /
  +576 MB; a mérés végén 1,1–1,3 GB összesen (8 GB-os gép). A 12 oldal két oldal 6-6 másolata, különböző oldalaknál több lehet.
- **Chrome** (`chrome-web-more.mjs zoom`, 2520×1380, kijelölés nélküli görgős nagyítás / kicsinyítés, 2-2 futás): takarás nélkül 10,8 és 18,5 /
  3,9 és 6,3 fps, a leghosszabb képkocka 1368 ms; színes kerettel 59,6 és 57,5 / 53,1 és 51,4 fps, a leghosszabb 100 ms. Ezért 2026-12-16 óta
  Chrome-ban is ez az alap. Az interaktív oldal fölötti csippentés valódi bemenettel nem (vagy alig) mozdítja a vásznat, mert a görgőt az
  oldal kapja; a Safari-mérés csippentése a vászonra küldött esemény, nem valódi csippentés.
- **Jobb gomb, helyi menü** (`… jobb`): Chrome-ban üres vásznon, dobozon, élő és interaktív oldalon is sima (leghosszabb képkocka 18 ms, egyszer
  67 ms egy sima dobozon). Safariban javítás előtt 2 futásban szórványosan 480–1368 ms, a rétegek rejtése után 2 futásban legfeljebb 123 ms.
- Az első három kör nagyítási és pásztázási számai érvénytelenek voltak (a nézet nem mozdult: kijelölt weboldal fölött a sima görgő az oldalé,
  pásztázni a jobb gomb pásztáz); a szkript azóta jelzi, ha a nézet nem mozdult.

**Élő weboldal: rétegek memóriája (Safari, 2026-12-16).** A látható iframe fölött minden elem külön kompozitorréteget kap. A teljes lap méretű
SVG-rétegek (alapnézetben 7122×6963 képpont) 4 MB-os csempékből állnak, és az állandó, üres mozgó és felső vonalréteg is csempéket foglalt.
A 8 GB-os gépen a főszál a felületek kiosztására és a memória tömörítésére várt; nyugalomban is, 30 mp-enként (0,2–0,75 mp). Élő oldal
nélkül (`webLive: false`) nem volt megállás. A felületek összege (`vmmap`, IOSurface) nem azonos a tényleges memóriával, de összemérésre jó:

| `hideIdle` / `webPan` (egy felhasználó, 1-1 futás) | nyugalom | pásztázás után | 50 ms fölötti képkockák pásztázáskor |
|---|---|---|---|
| ki / `none` | 1704 MB | 3638 MB | 1152, 2894, 740, 344 ms |
| be / `none` | 1344 MB | 2202 MB | nincs |
| be / `all` | 1367 MB | 1608 MB | nincs |

- Két felhasználó (`safari-web-more.py ketten`), pásztázás, leghosszabb képkocka: csak rejtéssel 1491 / 2317 ms; rejtés és minden élő oldal
  takarása (az alap) 23 / 170 / 139 ms (58–60 fps). Csak a használt oldalt takarni elvben kevés: egyetlen látható iframe is külön rétegbe
  teszi a fölötte lévő rajzot (1 futás: 183 ms, utána egy 1695 ms-os megállás).
- 70 mp érintetlen nyugalom (`safari-web-stall.py`): nincs 100 ms fölötti megállás (1 futás).
- Húzás indulása (`safari-web-drag.py`, az első mozdulattól): rejtés nélkül 18–38 ms; ha a réteg az első mozdulatnál jelenik meg, 42–76 ms;
  ha már a lenyomáskor (az alap), 22–42 ms, a lenyomás képkockája 18 helyett 32–47 ms.
- Nem segített: a rétegek ráhagyásának csökkentése (pásztázás után 3,6–5,4 GB maradt). Kísérletben a legkisebb a rétegek 1×1 képpontos doboza
  túllógó rajzzal volt (1017 MB); nincs beépítve, mert a rajz levágása szándékos (`layerBox`).

**Megosztott kép (bélyegkép):** új doboznál és átméretezés után készül (`autoSnapshot`, `shotTime`): mozdulat és vászonmozgás nélkül, 2,5 mp
tétlenség után (használatban lévő oldalnál 10 mp), rejtett lapfülön azonnal. A készítés a főszálon fut, ezért az éppen akkor induló mozdulat
megakadhat (külön nem mérve). Működési ellenőrzés: `safari-web-thumb.py`, `chrome-web-thumb.mjs`.

Korábbi, a kódból levezetett javítások (1.97, több felhasználó; külön nem mérve):

- A friss helyi kép csak 2,5 mp nyugalom után készül; addig a görgetett / aloldalon álló oldal élőben nagyítódott. Most a nem
  interaktív ablaknál a meglévő, korábbi állapotú kép is elég (`zoomPicture`); az éppen használt ablakra a szigorú szabály maradt (`livePictured`).
- A néző tétlen, ezért a vezető minden görgetése képkészítést indított nála. Most vezetés alatt (`ledHere`) nincs, elengedés után egy.
- A vezető görgetése (`applyWebNav`) a saját mozdulat végéig vár, és csak az utolsó hely érvényes – mint az oldalváltás és a műveletek.

## Bélyegkép a lap elhagyása után (2026-12-09)

A lap elhagyása után az oldaltérkép kártyája ~7 mp-cel később váltott az új képre (Safari és Chrome, `Tests/Perf/safari-thumb-exit.py`,
`chrome-thumb-exit.mjs`, `test/webteszt-meres/g9`): a kép elkészítése ~1–2,5 mp (a G9 lapon a nagy .web-kép kicsinyítése is), utána
1,5 mp gyűjtés a szerveren (`thumbnailMade`), majd 3 mp csend a kliensen (page-updates.js `settle`). Most: a szerver 0,5 mp-et gyűjt, a
kliens nyugalmi állapotból jövő első változásnál 0,5 mp-et vár (folyamatos változásnál marad a 3 mp / legfeljebb 10 mp ritkítás) –
Safariban ~4 mp (1 mp-es mintavétellel). Kézi állapotmentés után a kép azonnal készül, bent ülő résztvevők mellett is (~3 mp a G9 lapon).

**Kipróbált alternatíva** (2026-12-09, `test/webteszt-meres/g9`, kép helyett az élő oldal marad, csak a hatásai kapcsolnak ki a
mozdulat idejére: a híd szerkeszthető stíluslapja `backdrop-filter / filter: none; will-change: auto !important` – ellenőrizve, hogy
az elmosás valóban eltűnik; visszakapcsolás 0,8 mp nyugalom után): lassú / gyors kicsinyítés 21,3 / 23,8 fps (max 1084 / 658 ms) –
beavatkozás nélkül 19,3 / 27,6, képpel 57,3 / 58,4. Ugyanez a szabály a forrásban, betöltéstől érvényben: 60 / 60. Safari a
már létrehozott rétegeket menet közben nem bontja le, a ki-be kapcsolás nem hozza vissza a sebességet → maradt a kép; a kísérlet
kódja kikerült.

## Passzív .web doboz a vászon nagyítása közben – Safari (2026-12-09, `test/webteszt-meres/auto`, G9)

A passzív kép szeletei a doboz kétszeres felbontásában készülnek (itt 3462 × 4096 képpont); Safari a foreignObject-ben
álló szeletet minden új léptéknél egészben újramintázza, akkor is, ha csak a teteje látszik.

| Változat (zoom_slow, WebDriver 1600 × 948) | fps | legnagyobb képkocka |
|---|---|---|
| teljes szeletek (eredeti) | 44–46 | 223–229 ms |
| fél felbontású szeletek | 47–58 | 56–187 ms |
| `<canvas>` a foreignObject-ben | 20–30 | 600–1400 ms (rosszabb!) |
| a látható rész képe `<img>`-ként (blob), zoom közben a szeletek rejtve | 60 | 19–36 ms |

- Megoldás: `preparePlainZoom` nyugalomban (görgetés, nagyítás, betöltés után) elkészíti a doboz látható részének
  képernyőméretű képét; `plainZoomPictures` a nagyítás idejére ezt mutatja (`data-zooming` a `.web-plain-host`-on).
- Szabály: foreignObject-be vásznat (`<canvas>`) ne tegyünk – Safari minden képkockán visszaolvassa.
- Kicsinyített nézetben a szeletek fél felbontásban töltődnek (`&half=1`, a szerver `cwebp`-vel készíti, `.slices/…half.webp`).

## Pásztázás és nagyítás emberi mozdulatokkal – 2026-12-14 (Dark lap: 101 doboz, 67 kép; Safari 18 és Chrome, 5K ablak)

**Tünet (felhasználói jelzés, Safari):** kicsinyítés után nem lehet azonnal pásztázni (megakad), és egy irányba többször
egymás után pásztázva is vannak akadások.

**Mérés:** `safari-human.py dark/dark 2 1` (2520×1380-as ablak), a leghosszabb képkocka szakaszonként (ms; 60 fps = 17):

| Szakasz | Régi (lenyomáskor rögzít) | Javítva | Javítva, képek rejtve (1 kör) |
|---|---|---|---|
| panOut – nagyítás után azonnali, távolodó húzások | 154 | **21–23** | – |
| panSlow – húzások fél–háromnegyed mp szünettel | 82 | 124 (lásd lent) | 34 |
| zoomStep – kicsinyítés egy lépcsővel | 271 | 243–259 | 62 |
| panBack – azonnali visszapásztázás | 221 | **85–87** | 51 |
| pan500 – 3–5 képernyőnyi pásztázás 500%-on | 44 | 36–40 | – |
| zoomOut – kicsinyítés 500%-ról | 120 | 119–120 | 58 |
| panAfter – utána azonnali pásztázás | 74 | **30–31** | – |
| rest – nyugalom (a nézet rögzítése) | 100 | 161–163 | 32 |

Chrome-ban (`chrome-human.mjs`, ugyanez a bejárás) a lap sima: a képkockák p95-e minden szakaszban 17,5 ms, a leghosszabb
67 ms (kicsinyítés után), ~3100 képkockából 26 eldobott – a felhasználó akadásai Safari-sajátosságok.

**Okok:**

1. **Lenyomáskor rögzített nézet** (`pressCanvas` → `flushView`): a nagyítás utáni első lenyomás a függő nézetet azonnal
   rögzítette, vagyis a teljes látható vásznat újrafestette az új léptéken – 90–260 ms a pásztázás indulásakor.
   **Javítva:** jobb gomb lenyomásakor a rögzítés elhalasztódik (`deferView`), a pásztázás a mozdulat közbeni nézetből megy
   tovább; bal gombnál (kijelölés, dobozhúzás) marad a rögzítés. Kapcsoló: `tnPerf.pressFlush = true` (régi). A rögzítés
   így az első legalább 0,4 mp-es szünetre esik (panSlow: 124 ms, a következő lenyomás előtt ~20 ms-mal ért véget).
2. **A képek kibontása minden újrafestésnél** – ez a maradék akadások fő oka. A hosszú képkockákban nincs szkript
   (5–7 ms); a laprajzoló folyamat mintavétele szerint a főszál a réteg festésekor a háttér rajzolási sorára vár
   (`CA::Transaction::commit` → `TileGrid::platformCALayerPaintContents`: 1657 mintából 1028 várakozás), a sorban pedig a
   legnagyobb tétel a képrajzolás, benne a JPEG kibontása (`AppleJPEGReadPlugin::copyIOSurface`,
   `aj_prog_decode_AC_refine`). A Dark lap mind a 67 képe **progresszív JPEG** (22 megapixel), ennek kibontása a
   leglassabb. Képek nélkül (rejtve) a lap közel sima (táblázat). A böngészőben újrakódolt változatok (blob – a szerverről
   jövő fájlnál kedvezőbbnek bizonyultak): alap JPEG 77 / 167, fél felbontás 70 / 91, PNG 96 / 190 ms (kicsinyítés első
   lépése / rögzítés). **Javítás: a szerver megjelenítési változata** – lásd lent.

**A szerver megjelenítési változata** (`DisplayImage.swift`, `/api/attachment … &display=1`: a progresszív JPEG
veszteségmentesen alap JPEG-re alakítva, `jpegtran`; kapcsoló a méréshez: `tnPerf.displayImage = false`). A/B/A mérés
ugyanazon a lapon, egymás után (`safari-human.py dark/dark 2 1`, este – a lap közben módosult, a gép terheltebb volt, ezért
a fenti táblázattal nem vethető össze), a leghosszabb képkocka (ms):

| Szakasz | Eredeti (progresszív), 2 futás | Változat (alap JPEG), 3 futás | Kész alap JPEG fájlok (`test/kepek-alap/dark`) |
|---|---|---|---|
| panOut | 103, 107 | 67, 68, 75 | 68 |
| panSlow | 132, 148 | 85, 85, 89 | 87 |
| zoomStep | 267, 265 | **170, 177, 186** | 178 |
| panBack | 173, 66 | 109, 114, 114 | 65 |
| pan500 | 44, 45 | 40, 40, 43 | 37 |
| zoomOut | 108, 103 | **86, 90, 92** | 95 |
| panAfter | 67, 68 | 66, 66, 68 | 66 |
| rest (a nézet rögzítése) | 168, 167 | **101, 102, 109** | 102 |

A 60 ms-nál hosszabb képkockák összideje: kicsinyítés lépcsőnként 815–884 → 554–612 ms, kicsinyítés 500%-ról 530–538 →
383–460 ms, rögzítés 293–296 → 101–170 ms. A javulás tehát **30–40%**, nem több: alap JPEG-gel is marad a kicsinyítés első
lépésén ~175 ms-os és a rögzítésnél ~100 ms-os képkocka, mert Safari az alap JPEG-et is újra kibontja minden újrafestésnél.
A kész fájlos kontroll-lap ugyanazt adja, mint a szerver változata (az átalakítás nem veszít semmit a formátum hasznából).
Nyitott: további csökkentés (kis nagyításon kisebb felbontású változat; a böngészős próbában a rögzítés 167 → 91 ms).

**Mérési hiba, amely téves állításhoz vezetett:** a `test/kepek-alap/dark` próbalap első változatán a képek be sem töltődtek
(a dobozok a képre belső azonosítóval hivatkoznak, amelyet a projekt `mediaFiles` beállítása old fel; a másolt lapon 404) –
az ott mért „alap JPEG: 74 / 45 ms” valójában képek nélküli futás volt. Próbalap másolásakor a képek betöltődését ellenőrizni
kell (a lap azóta az azonosító nevű fájlokkal működik).

**Ami nem segített (kimérve):** a háttérrács elhagyása vagy CSS-háttérre cserélése (`tnPerf.grid`); a teljes méretű
SVG-rétegek kisebb ráhagyása; `pauseView: false`; `liftLayer: false`; a képek olcsó méretezése (`image-rendering: pixelated`);
`decoding="async"` a képdobozok képein; a kicsinyítés utáni hosszabb rögzítési késleltetés (900 ms). **Ami ront:** a képek
saját rétege (`will-change: transform` az `img`-n): 2 másodperces képkockák; a nézet rétegének nem 1-szeres nyugalmi léptéke.
Kizárás: csak vonalakkal (dobozok nélkül) a lap sima (legfeljebb 47 ms), csak dobozokkal nem.

**Chrome – mozdulat közbeni újrarögzítés** (`tnPerf.recommit` 0 ↔ 0,5, `chrome-human.mjs dark/dark`, képkocka-nyomkövetéssel):
nem javít, kicsit ront – eldobott képkockák 26 → 54 (2 kör), 4 → 10 (1 kör, más bejárás); kicsinyítés utáni pásztázásnál
az 50 ms-nál hosszabb képkockák 1 → 6. Chrome-ban marad kikapcsolva.

A húzás indulása a változás után (`chrome-dragdelay.mjs dark/dark`): 31 ms (legfeljebb 46).

**Tanulság a méréshez:** az első kizárásos próbák (képek, rács, dobozok rejtése) érvénytelenek voltak, mert a beszúrt
`<style>` elemet a CSP letiltotta (8. irányelv) – a kísérlet hatását mindig ellenőrizni kell (a szkript most kiírja).

## Kicsinyítés: részletességi szintek és képszintek – 2026-12-14 (Safari 18 és Chrome, `safari-human.py` / `chrome-human.mjs`)

Próbalapok: `test/kicsinyites/` – a Dark lap (101 doboz, 67 progresszív JPEG) és a `test/perf/doboz-1000` másolata alap-
és LiquidGlass-témával. „Régi”: `{"lod":false,"displayImage":"full"}` (teljes méretű alap JPEG, LOD nélkül); „új”: az alap
(LOD + méretszintek). 2 kör, mag 1, 2520 × 1380-as ablak; számok: leghosszabb képkocka ms / akadás/s (Safari: + főszál ms/s).

| Lap, böngésző | Kicsinyítés | Kicsinyítés utáni pásztázás | Nyugalom |
|---|---|---|---|
| Dark alap, Safari | 110 / 352 → 85 / 184 | 25 / 9 → 23 / 9 | 131 / 63 → 120 / 61 |
| Dark Liquid, Safari | 101 / 235 → 103 / 237 | 58 / 96 → 53 / 91 | 137 / 64 → 120 / 74 |
| p1000 alap, Safari | 141 / 478 → 159 / 471 | 110 / 697 → 92 / 649 | 146 / 234 → 148 / 218 |
| p1000 Liquid, Safari | 324 / 724 → 195 / 682 | 415 / 910 → 185 / 832 | 212 / 413 → 224 / 430 |
| Dark alap, Chrome | 33 / 12 → 34 / 12 | 50 / 63 → 18 / 5 | 182 / 54 → 33 / 7 |
| Dark Liquid, Chrome | 66 / 68 → 99 / 125 | 168 / 614 → 134 / 590 | 317 / 140 → 133 / 128 |
| p1000 alap, Chrome | 67 / 39 → 68 / 39 | 50 / 151 → 50 / 54 | 50 / 19 → 51 / 15 |
| p1000 Liquid, Chrome | 117 / 192 → 83 / 187 | 166 / 482 → 167 / 640 | 150 / 322 → 317 / 251 |

Safariban a Dark lapon a kicsinyítés akadása feleződött, a pásztázás (`panSlow`) leghosszabb képkockája 165 → 73 ms; a
LiquidGlass-lapokon a leghosszabb kockák csökkentek. Chrome-ban a Dark lap kicsinyítés utáni pásztázása és nyugalma
lett sima. A **p1000 Safariban nem javult** – ott a vonalak a fő költség (lent). A húzás indulása (`chrome-dragdelay.mjs`):
Dark 31 ms, p1000 62 ms (változatlan / jobb, mint a korábbi 104 ms).

**Kizárásos mérés, p1000 alap, Safari** (1 kör, `TN_CSS`; főszál ms/s: lassú pásztázás 100%-on / kicsinyítés / utána
pásztázás 30%-on):

| Rejtve | panSlow | zoomOut | panAfter |
|---|---:|---:|---:|
| semmi | 656 | 768 | 971 |
| rács | 634 | 799 | 989 |
| dobozok HTML-része | 614 | 792 | 951 |
| dobozok SVG-je | 35 | 365 | 794 |
| **vonalréteg** (`.wire-layer`) | **0** | 621 | **0** |
| sávréteg (`.band-layer`) | 626 | 791 | 989 |
| csak a találati sáv / nyílhegyek / címkekivágás / szaggatás | 629–636 | 757–817 | 964–998 |
| a vonalak találatvizsgálata (`pointer-events: none`) | 629 | 790 | 986 |

A vonalréteg rejtése megszüntette a költséget, de nem egy része (találati sáv, nyíl, kivágás, szaggatás), és nem a
találatvizsgálat – az ok a vonalanimáció (lent).

## Safari: a vonalanimáció a teljes lapot festette – 2026-12-14 (p1000, `safari-human.py`, `sample`)

**Ok.** A `sample` (a Safari tartalomfolyamata, 38 mp, p1000 bejárás közben): a főszál ~40%-a a világréteg csempéinek
festése (`TileGrid` → `RenderLayerBacking::paintContents`), ennek fele SVG-rajz, másik fele a 2000+ dobozréteg (`RenderLayer`)
bejárása csempénként (`collectFragments`, `parentClipRects`, `offsetFromAncestor`). További kizárások (főszál ms/s,
`panSlow` / `utánaKicsi` / `panAfter` / `rest`):

| Változat | panSlow | utánaKicsi | panAfter | rest |
|---|---:|---:|---:|---:|
| semmi | 656 | 982 | 971 | 426 |
| vonalréteg `visibility: hidden` / tartalma nélkül (a mérete marad) | 0 | 108–110 | 81–82 | 121–123 |
| kitakarás ki (`cull: false`) | 405 | 580 | 541 | 573 |
| **vonalanimációk ki** (`animation: none`) | **0** | 184 | 65 | 135 |

A 38 animált vonal (futó pötty) minden lépése a vonal teljes befoglaló téglalapját érvénytelenítette a világ egyetlen
rétegében: a terület minden dobozát, szövegét, vonalát újra kellett festeni, és a festő ehhez a lap minden dobozrétegét
bejárta. A mozdulat alatt az animációk állnak (`data-view-moving`), de a mozdulatok közti szünetekben és nyugalomban futnak.

**Javítás** (`tnPerf.animLayer`): az animált vonalrészek külön, legfelső rétegben (`.wire-layer.animating`,
`will-change: transform`), így egy lépés csak ezt a réteget festi; az alapréteg az álló vonalat rajzolja (mozgó szaggatásnál
a szára ott rejtve). Ellenőrizve: p1000-en a 38 pötty, `animalt-300`-on a 8 szaggatás és 167 pötty a rétegben fut, az
alaprétegben nincs animáció.

| Lap (Safari, 2 kör) | panBack 50+ kocka | panAfter akadás/s | utánaKicsi főszál | rest akadás/s |
|---|---:|---:|---:|---:|
| p1000 alap: LOD → + animációs réteg | 144 → 7 | 649 → 162 | 967 → 288 | 218 → 106 |
| p1000 Liquid: LOD → + animációs réteg | 234 → 51 | 832 → 437 | 1043 → 794 | 430 → 158 |
| `test/perf/animalt-300` (175 animált vonal, 100 animált doboz): ki → be | 75 → 143 | 328 → 401 | 697 → 759 | 146 → 260 |

Ahol az animált vonalak a rajz nagy részét adják, ott a nagy, átlátszó réteg képkockánkénti festése többe kerül, mint amit
megspórol; ezért alapból (`"auto"`) a réteg csak akkor él, ha az animált vonalak legfeljebb a dobozok és vonalak 10%-át
teszik ki (p1000: 38 / 2130 – él; `animalt-300`: nem; animált vonal nélkül nincs réteg). Chrome-ban a réteg rontott
(p1000, `panBack` akadás/s 56 → 170, `rest` 15 → 70): ott ki. A húzás indulása Safariban (`safari-full-drag.py`, p1000
teljes nézet): lenyomás → képkocka 27 ms (réteg nélkül 29), 60 fps.
