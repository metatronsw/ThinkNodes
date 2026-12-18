Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi Google-fiók, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető
* mindenképpen megbeszélendő (döntés, igény, terv)

# Táblázatfüggvények (`excel` ág, `server/docs/numbers-functions.csv`, 2026-12-18)
- TODAY, NOW, DATE: változó érték (újraszámolás megnyitáskor, a nyugalmi képen a mentés napja), az eredmény kapjon dátumformátumot.
- Tömb eredmény (kiömlés több cellába): FILTER, UNIQUE, SORT, SEQUENCE, TRANSPOSE; utána INDEX / XLOOKUP sort vagy oszlopot is adhat.
- A numbers-functions.csv következő tételei sorrendben (TEXTJOIN, SUBSTITUTE, SUMPRODUCT, IFS, MEDIAN, WEEKDAY, …).
- Böngészőben kipróbálni az új függvényeket (képletírás, automatikus zárójel a függvénynév után).
* A SUMIF / AVERAGEIF kisebb összegzendő tartománya nem nyúlik túl a megadotton (Excel kinyújtja): maradjon így, vagy a függőségkövetés is kövesse.

# Arányos nagyítás Alt + sarokhúzással (2026-12-19, a táblázat „Tartalom a dobozhoz” kapcsolója helyett)
* Táblázaton kész (`editor.js` scalesContent / finishContentScale): kipróbálás után kiterjeszteni a sima dobozra, CSV-re, szöveg- és kódfájlra, Markdownra, xlsx-re; a CSV és az xlsx „Tartalom a dobozhoz” kapcsolója még megvan.
* Kicsinyítésnél (Alt + sarok) a sor 24 px alá nem mehet (a böngésző sem rajzolja kisebbre): kis betűnél a tábla elengedés után magasabb lesz, mint húzás közben látszott. Megoldás lehet a betűmérethez igazodó legkisebb sormagasság.
* Eltérő méretű munkalapok egy dobozban: most a doboz marad, a kisebb munkalap mellett üres hely látszik, sima átméretezésnél a mutatott munkalap mérete a felső korlát (ötletek a 2026-12-19-i válaszban).
- A régi „Tartalom a dobozhoz” táblázatok (contentFit) Alt + sarokkal alakulnak át; sima átméretezésnél a régi viselkedés marad – később a contentFit teljes kivezetése (szerkesztő, StaticBoxes, MCP).

# Munkafüzet munkalapokkal (`server/docs/munkalapok-plan.md`, `munkalapok` ág, 2026-12-18)
- WebKit-próba (fej nélküli WebKit 18: `~/X-Code/RunTime/WebKit`, Playwright 1.48 – macOS 13-ra az utolsó): a fülsor és az Alt-os átméretezés (Tests/Perf/zz-tabla-fulek.mjs mintájára).
- Böngészőben kipróbálni (próbalap: `test/munkalapok`): fülsor (váltás, „+”, átnevezés, helyi menü, visszavonás), illesztett táblázat fülekkel, grafikon munkalapválasztója, xlsx feltöltés mindhárom választással, teljes munkafüzet cseréje, xlsx letöltés.
* Nem kijelölt táblázat fülére kattintva az első kattintás csak kijelöl (a nyugalmi kép nem kattintható), a váltás a második kattintásra jön: váltson-e rögtön.
- Képlet írásakor fülre kattintva hivatkozás a másik munkalapra.
- Fülek húzással rendezése; nyilak sok fülnél (most kerékkel görgethető).
- A többi résztvevő cellajelölése munkalap szerint (most minden munkalapon látszik).
+ A letöltött .xlsx megnyitása valódi Excelben, Numbersben, LibreOffice-ban.
* A régi `.tntable` fájlok az éles szerveren elvesznek (döntés: nincs átalakító) – beolvasztás és release előtt még egyszer jelezni.

# Excel-import (`server/docs/xlsx-import-plan.md`, 2026-12-18)
- Böngészőben kipróbálni: feltöltéskor a kérdés, mindhárom választás, a csak nézhető doboz görgetése / nagyítása / munkalapváltása, „Szerkeszthető táblázat készítése”.
+ Valódi (Excelből, Numbersből, LibreOffice-ból mentett) munkafüzetekkel kipróbálni.
- `/` parancs a „Szerkeszthető táblázat készítése” művelethez (commands.js).
- Témaszínek és az indexelt színpaletta, egyesített cellák (a munkalapos formátummal együtt).

# Markdown csak a .md fájldobozban (2026-12-17)
* A ThinkDemo, a Manual és a Test generált lapjainak dobozaiban Markdown-jelek vannak (`Tools/demo`), ezek most nyersen látszanak: a generátor és a lapok átírása (címsor külön, nagyobb betűs dobozba), vagy maradjanak így.

# Módosításalapú szinkron (`server/docs/szinkron-modositasok-plan.md`, 2026-12-13)
- Hiteles időmérés a rögzített készlettel (`Tests/Perf/sync-measure.mjs`, release build, előtte szólni); a forgalom fázisonként a `server/docs/szinkron-meresek-plan.md` naplóban van, az időadatok ott debug buildből valók.
- A virtuális résztvevő (`virtual-client.mjs`) egy dobozt mozgat vagy gépel (`--type`): csoportos húzás (`grab`), átméretezés, törlés, új doboz, vonal és a lap mezői is kellenek a konvergencia-próbába és a mérésbe.
- A főoldal lapszámlálása 2026-12-13 óta mappánként megjegyzett (a Test projektre debugban 35 → 6 ms); a projekt saját (gyökér-) mappájának lapjai továbbra is minden számlálásnál újraszámolódnak, és az élő szerkesztés naplója a projekt gyökérmappájában (a főlap mellett) minden mentéskor érvényteleníti a `lastEdited` / `usage` / `linked` gyorsítótárat is (`memoFolders`): ha releasben számottevő, a napló írása ne számítson mappaváltozásnak.
- A közös szerkesztés régebbi Chrome-próbái az új úton: `chrome-latency.mjs`, `chrome-undo-peer.mjs` (a `chrome-sync-peer.mjs` és a `chrome-dragdelay.mjs` 2026-12-13-án lefutott, rendben).
+ `tc netem` a másodlagos Fedora szerveren: a konténerben nem megy, a gazdagépen kell betölteni a `sch_netem` kernelmodult (a `tc` már telepítve van); utána megismételhető a próba csomagvesztéssel (a TCP újraküldéseit a Mac-oldali proxy nem hozza elő).
- A virtuális résztvevő (`virtual-client.mjs`) tűrje a megszakadt HTTP-kérést (újrapróbálás, mint a szerkesztő): ekkor a `node-collab-load.mjs --drop-any` távoli HTTPS-szerveren is futtatható (most „fetch failed”-del leáll).
- A teljes lapírás időzítése közös szerkesztésnél (Döntés 2026-12-14): rövidebb legyen – 1 perc szünet vagy 3 perc folyamatos szerkesztés után (most 5 / 10 perc); a többi alkalom (szobazárás, leállás, címváltozás, nagy napló) marad.
- A kilépéskori zárvárakozás javítása (tartós mappalisták) a Fedorán zárnaplóval még igazolandó (kitelepítés után; a tesztmódhoz külön jóváhagyás kell).
- A szerkesztett lap mappája gyakran változik, ezért a megjegyzett mappalista (`DirectoryListings`) ott sokszor érvénytelen (a frissen változott mappát 50 ms-ig, egész másodperces fájlrendszeren 1 mp-ig nem tárolja): a tároló saját írásai (mentés, létrehozás, törlés, átnevezés) helyben frissíthetnék a listát. A symlink-ellenőrzés (`rejectLink`) 2026-12-13 óta ebből a listából dolgozik: a kilépés-visszajátszás zárnaplója egy futásban rendben volt (227 sor, korábban 202–223), egy terhelt futásban több (360); a Fedorán zárnaplóval igazolandó.
- Ingadozó tesztek terhelt gépen (a teljes körben, egyedül átmennek): `gestures.mjs` „Azonnali húzás a foglalás előtt” (egyszer, 2026-12-13); az `agentSeesAndRequestsSelections` tétlenségi idejét 6 mp-re emeltem, figyelni kell (2026-12-13-án egyszer újra elbukott, a teljes körben 27 mp-ig futott). A teljes Swift-körben az `await` folytatása mp-eket késhet: időkorlátot az eseményhurkon mért pillanattal kell vizsgálni (mint a `departuresWakeWaitersOnce`), a `shutdownReleasesLongPolls` korlátját 5 mp-re emeltem.
- Az élő lapot a tároló fájlokkal dolgozó műveletei továbbra is kiírják előbb (`StoreLock.withLock`; a lapnyitás olvasói már nem). Belépett felhasználókkal (nem tesztmódban) `THINKNODES_LIVE_LOG=1` mellett megnézendő, marad-e gyakori kiváltó; összeomlás után a félbemaradt `.<lap>.thnode.write-…` ideiglenes fájl a lap mellett marad (takarítandó a napló helyreállításánál).
- Hiteles (release) mérés a laponkénti zárról és a mentés költségéről (`isolation` jellegű próba: könnyű lap egy terhelt lap mellett; `THINKNODES_SAVE_LOG=1`); előtte szólni kell.
- A mappa főlapja rögzített létrehozási idő nélküli lapoknál a fájl idejétől függ, amit a lap újraírása megváltoztat (a `test/szinkron` próbalapjainál a főlap futás közben váltott); a főlap kiválasztása ne függjön a fájl újraírásától.
- A 4. fázis böngészős próbája: szerkesztés közben a szerver leállítása / megölése, újraindulás után a lap az utolsó mentéssel nyílik (a napló visszajátszása).
- Safari-próba a kétszerkesztős forgatókönyvvel (a `chrome-sync-peer.mjs` csak Chrome-ban futott).
- Élő gépelés: a csomópont felirata és a doboz neve a tulajdonságpanel mezőiből, a név jele (`nameNote`) és a súgószöveg (`hint`) még csak a szerkesztés végén látszik a többieknél; a fájldoboz neve (a fájl neve) és az élő adatkapcsolatú struktúra nevei szándékosan nem élők. A doboznév élő gépelésének nincs gesztustesztje (a megjegyzésé van).
- Más kijelölésének jelzése és a vonalfoglalás (2026-12-13) böngészőben, két felhasználóval még kipróbálandó: nyugalmi többes kijelölés kerete, vonal kijelölése / húzása más fogásánál, szabad vonal húzása középen, a húzott doboz feletti mutató.
- Élő csoportos húzás: 300 tagnál nagyobb húzott csoporton nincs foglalás-jelölés (a rajza drága), csak a mozgás látszik; a küldő oldal vonallistájának (`grab` … `edges`, a csak vonalas kijelölésé is) nincs gesztustesztje; a csak vonalas húzás két felhasználóval böngészőben kipróbálandó.
- Szinkronellenőrzés: az eltérés csak a következő hosszú lekérdezésnél derül ki (legfeljebb kb. 12 mp); saját mentés vagy más különbségének átvétele után hamarabb is mehetne egy ellenőrzés.
- Szinkronellenőrzés: a „régi egyezés nem nyomhatja el a megváltozott kód küldését” esetet csak a böngészős próba őrzi (`chrome-sync-peer.mjs`); a „három sikertelen javítás után kikapcsol” ágnak nincs tesztje – `gestures.mjs` szakasz kell hozzájuk.
- Szinkronellenőrzés: csak a nyugtázott lapot nézi; a helyi (megjelenített) lap és a nyugtázott lap közti hibás összefésülést nem fogja meg.
- Mentés előtti kiírás (Döntés 2026-12-14): parancs (pl. `run.sh flush`), amely a biztonsági mentés előtt minden élő lapot kiír a lapfájlba, hogy a mentés a rejtett naplófájlok nélkül is teljes legyen; a mentési leírásba is bekerül.

# Rétegrend és vonalak (2026-12-12)
* **A kijelölt vonal ne emelkedjen minden doboz fölé** (2026-12-14: „egyelőre elfogadható, ha nincs gyors és jó megoldás”): javaslat – a kijelölt vonal a saját rétegében marad (nem kerül a felső `RaisedWires` rétegbe, így nincs rétegváltás sem kijelöléskor), a kijelölést a sáv és a végpont-fogók jelzik; a dobozzal takart szakaszát a fogók rétegében egy vékony, szaggatott „szellemvonal” mutatja (csak a kijelölt vonalakra, legfeljebb 150-re). Gyors (nincs DOM-átrendezés), de a takart szakasz halványabb; megbeszélendő.
- Konténer saját szövege és neve külön, a vonalak fölötti rétegben (Döntés 2026-12-14): elkészül, utána húzásindítási mérés (előtte szólni); ha mérhetően lassít, visszakérdezni.
- Csoportos (téglalapos, Shift) kijelölésnél a kijelölt vonalak is a felső rétegbe kerülnek, legfeljebb 150 (Döntés 2026-12-14).
- Az állandó alsó mozgó vonalréteg (`tnPerf.movingLow`) ára pásztázáskor és üresjáratban nincs mérve (üres, rögzítő pontos réteg; Chrome-ban a húzás indulása vele 65 ms, nélküle 74 ms a `test/perf/doboz-1000`-en, tájékoztató futás). Hiteles mérés: `bench-test.mjs` (előtte szólni).

# Teljesítmény
+ **Szöveg helyett vonalak a távoli nézetben** (2026-12-15) szemmel, Safariban: a szöveg–vonal váltás 36% körül nem zavaró-e, világos és LiquidGlass-témán is jól látszanak-e a sávok.
- **Csoport húzóképe** (`drag-ghost.js`): ellenőrizendő Liquid Glass témában, élő .web dobozzal és lejátszott videóval a csoportban, két felhasználóval; a `gestures.mjs` a 2026-12-15-i húzásváltozásokkal nem futott.
+ **Csoport húzóképe**: szemmel Safariban – zavaró-e a váltás pillanata (egyszeri 140–280 ms) és az egyszerűsített kép.
- **Szöveg helyett vonalak**: a `gestures.mjs` az új sávelemekkel nem futott; a vonalfeliratnak és a fájlnévnek nincs sávja (a vonalfelirat helyén rés marad).
* **Korábbi léptékváltás kicsinyítéskor (Safari, `tnPerf.recommit` 0,7)**: a Dark lapon jobb (zoomOut akadás 190 → 105), p1000-en rosszabb (370 → 425), ezért az alap 0,5. Eldöntendő: 0,7 csak kevés látható doboznál (pl. legfeljebb 150).
+ **Animált vonalak a saját rétegükben** (Safari, 2026-12-14, `tnPerf.animLayer`): a futó pötty és a mozgó szaggatás most a dobozok fölött fut (ahol a lapon az animált vonalak legfeljebb 10%-ot tesznek ki, pl. p1000) – szemmel: zavaró-e, ha egy animált vonal doboz mögött halad; a szaggatás és a pötty ugyanott van-e, mint korábban.
* **Sok animációs lap Safariban** (`test/perf/animalt-300`: 175 animált vonal, 100 animált doboz): a főszál nyugalomban is telített; a külön réteg ott rontott. Mérlegelendő: kis nagyításon / sok animációnál a vonalanimációk megállítása vagy ritkítása.
+ **Részletességi szintek szemmel** (Safari): kis nagyításon (36% alatt) a szöveg, árnyék, felirat eltűnik, nagyításkor visszajön – a váltás nem zavaró-e.
* **A vonal kijelölés-sávjának vége áttetsző / kitöltetlen dobozon** (2026-12-14, félretéve, megbeszélendő): a sáv a dobozok alatt van, tömör doboz takarja, de áttetsző dobozon (Liquid Glass, WhiteBoard, Keret nélküli) a vége pár egységnyit átlátszik a doboz széle alatt. Maszk nélküli javaslat: a sáv vége egyenes (nem kerek), a nyílhegy sávja a hegy vonalánál egyenesen záródó trapéz.
- **Képek méretszintjei – mérés** (2026-12-14, elkészült; terv: `server/docs/kepvaltozatok-plan.md`): `safari-human.py dark/dark` A/B (`tnPerf.displayImage`: `false` / `"full"` / alap) és `chrome-human.mjs`, `chrome-dragdelay.mjs` – a felhasználó jelzésére. Utána: kell-e indításkori háttérbejárás a meglévő képekre (most az első megjelenéskor készülnek), és érdemes-e a 64–128-as szinteken tömörítetlen BMP (gyorsabb kibontás).
+ Fedora szerveren: az `update.sh` telepíti-e a `vips-tools`-t, és elkészülnek-e a szintek (`.display-images/<kulcs>/64.jpg` …); a telefonos (EXIF-forgatott) fotók szintjei jó állásúak-e.
+ Safariban szemmel: kicsinyítéskor a képek élesek-e (nem homályosak a szintváltás után), és a legtávolabbi nézetben az átlagszínes foltok nem zavaróak-e.
+ Kézzel, Safariban a Dark lapon: nagyítás (görgő) után azonnal jobb gombos pásztázás (a javítás után nem akadhat meg az indulás), és a kicsinyítés érzete a megjelenítési változattal (összevetéshez a régi: `?tnPerf={"displayImage":false}` a cím végén).
+ Fedora szerveren: a frissítés (`update.sh`) telepíti-e a `jpegtran`-t (`libjpeg-turbo-utils`), és létrejön-e az adatmappában a `.display-images` (a szolgáltatás írni tudja-e).
- A bal gombos lenyomás is halasztja a nézet rögzítését (2026-12-14, `settleView`: mozdulat közben vár, utána rögzít; `tnPerf.pressFlush = "left"` a régi bal gombos viselkedés) – mérés kell (a felhasználó jelzésére): `chrome-dragdelay.mjs dark/dark` és Safariban a nagyítás utáni dobozhúzás indulása; működési próba a kijelölésre, téglalapra, méretezésre közvetlenül görgős nagyítás után.
- A négy gyorsítás elkészült, kapcsolókkal (`tnPerf.cullKeep` / `cullLazy` / `cullSlice`, `worldKStep` / `worldKRule`, `pauseLean`, `idleCommit`), de **a hasznuk külön-külön nincs kimérve** (az új `safari-human.py` / `chrome-human.mjs` bejárás alapbeállításként már velük fut, Safariban is). Működési próba (kézzel is): nagy lapon gyors kicsinyítésnél nem maradnak-e későn megjelenő dobozok (`cullLazy`), a vonalak megfoghatósága és a fogantyúk mérete nagyításkor (`--world-k` hordozó-szabály), az animációk megállása / újraindulása a képernyőn kívül (`pauseLean`).
- Bélyegkép: a megmaradó szöveg fix ára ~0,4 mp (a librsvg minden konvertáláskor betölti a betűkészletet); állandóan futó rajzolóval eltűnne.

# Biztonság (`SECURITY.md`, 2026-12-15)
* A közepes és alacsony súlyosságú hibák javítása a `SECURITY.md` 6. pontjának sorrendjében (H1–H5 kész).

# .web: a projekt engedélyei (2026-12-15)
- Böngészős próba közös használatnál, a követőnél: űrlap, `alert` / `confirm`, új lap, letöltés.

# Tesztek (`server/docs/teszt-optimalizalas-plan.md`)
- A tesztmodul bontása modulonként (rajzoló, mag, MCP, HTTP-szerver), hogy a szerverréteg módosítása után csak a HTTP-tesztek forduljanak újra (Döntés 2026-12-14: jóváhagyva).
- Átfedő tesztek listája fájlonként (a nagy forgatókönyv-tesztek és a kisebb, célzott tesztek között) – elkészül, a törlésekről utána döntés (Döntés 2026-12-14).
- A bélyegkép- és a közös szerkesztés tesztek fix várakozásai (1–1,2 mp) állítható időzítéssel kiválthatók volnának; az éles időzítési logikát érinti.

# Nagy lap: vonalvezetés (`server/docs/nagy-lap-vonalvezetes-plan.md`)
- Közös törzs új szabálya (Döntés 2026-12-14, a felhasználó igénye): ha a közös törzs be van kapcsolva, már 2 vonaltól egy törzset rajzoljon, ha a vonalak azonos irányba indulnak; a doboz 4 oldala 4 irány, a közös törzs csak egyenes (vízszintes vagy függőleges) lehet, utána ágaznak szét. Terv kell (`server/docs/kozos-torzs-ketvonal-plan.md`). (Az automatikus bekapcsolás 10-nél több kimenő vonalnál 2026-12-14 óta kész; a 2 vonalas, irányonkénti törzs még nem.)
- Nagy lapon a „mindet újra” vezetés Esc-re megszakítható (mint a Megszakítás gomb); megerősítés nem kell (Döntés 2026-12-14).
- Közös törzs: egy kattintás a gazda vonalat, dupla kattintás a köteg összes vonalát jelöli ki (Döntés 2026-12-14).
- A bővített parancskészlet böngészős próbája (Chrome): `/ellenőrzés`, `/vázlat` (vágólap), `/rendezés`, `/szín` palettanévvel, `/nagyítás`, `/munkalap név`; a többit a gestures.mjs lefedi.
- Útkereső: ritka gráf a teljes finom rács helyett (1000 szórt doboznál a rács 210 MB), utána kötegelt párhuzamos keresés több szálon.

# Circuit vonal (`server/docs/kliens-vezetes-circuit-plan.md`)
- Félretett mérés (2026-12-12, zárolt képernyő miatt): nagy lapon (1000 doboz) a háttérszálas vezetés és rendezés ideje, megszűnt-e a fagyás; a húzás indulási késése (`chrome-dragdelay.mjs`). Előtte szólni kell, a képernyő legyen feloldva és ébren.
- Új tesztek a Circuit vonalra a 2026-12-12-én törölt derékszögű tesztek helyett: a váz rajza (végek, alakzatok, csomópont, szabad vég, hidak, eltolás – a régi `wires.json` esetek), kötegek nagy lapon (automatikus köteg), vezetés rögzített lapokon (csak 0° / 60° / 90° / 120°, derékszög nincs), feliratos vonal mellett kevesebb túl közeli szomszéd, az MCP `via` / `route` kezelése, Node-os mérés rögzített lapokon.
- Circuit: ferde 30°-os (lapos) szakasz ott, ahol a 60°-os nem fér el (Döntés 2026-12-14); íves sarkok később.

# Élő vezetés húzás közben (`server/docs/elo-vezetes-plan.md`)
- Automatikus mérő, amely nagy, lassú lapon kikapcsolja: az első változat kész (ha a kérés összeállítása 12 ms-nál vagy a háttérszál válasza 250 ms-nál tovább tart két egymás utáni megállásnál, az élő vezetés arra a lapra kikapcsol, egy üzenettel). Hátra van: a küszöbök beállítása mérés alapján nagy lapon (1000 doboz), a húzás képkockaidejének figyelése is (nem csak a háttérszálé), és hogy a lap újranyitásáig vagy csak egy ideig maradjon-e kikapcsolva.
- MCP-ből felvett Circuit vonal szerveroldali vezetése (Döntés 2026-12-14: teljes Swift-port): a `route-core.js` átírása Swiftre (ThinkRender), egyezésteszttel (közös fixture, mint a 12-12 előtti `Tests/Fixtures/route-core.json`); a mai szűk rés javítás, a 30°-os ferde és a ferde szakasz fogása után, hogy ne kelljen kétszer. Terv kell (`server/docs/swift-utkereso-plan.md`); a 12-12-i döntést (csak böngészős vezetés) felülírja.
- Kézi alakítás Circuit vonalon: a ferde szakaszok is megfoghatók és húzhatók (Döntés 2026-12-14).
- A szerveres `/api/arrange` végpont (és a kérés / válasz típusa) törlendő; a Swift-rendező az MCP `arrange_sheet`-hez marad (Döntés 2026-12-14).

# Vonalfelirat (MCP)
- Az MCP-vel létrehozott vonal felirata alapból a vonalban álljon, mint a szerkesztőben (`label_position` alapja; Döntés 2026-12-14).

# Oldaltérkép

# Görgethető dobozok: szinkron, mentés, Safari-lassulás (felhasználói visszajelzés, 2026-12-05, 1.33 után)
A vonal helye a teszt.json dobozban (`test/gorgetes/weblap`, `2bb3d71719d36fb034086ad7924d34dc`) a két böngészőben már pixelpontosan egyezik – ez rendben van.

# FILE KEZELÉS
- Az oldaltérkép „Áthelyezés…” ablaka is az egységes fájlböngészőt használja (`folder` mód, külön kör): `server/docs/fajlbongeszo-egysegesites-plan.md` 3. lépés.
Több lap egy mappában, vászontól független fájlok (files ág, minden szakasz kész 2026-11-29):

Közös fájlok / .web / lomtár – hátralévő (2026-11-23):

# Kódszínezés (server/Sources/ThinkHighlight) és dobozon szerkesztés


# Teljesítmény (PERF.md „Betöltés és szerver – 2026-11-25”)




# Beakadások közös munkánál (`server/docs/kozos-munka-akadas-plan.md`, 2026-12-15)
* A tanulmány további javaslatai (4., 6–10.) közül melyik készüljön el; a 8. (a mentési sor bontása) külön tervet kér.
- A tanulmány mérései (Chrome-nyomkövetés, Safari, két résztvevő, szerver zárnapló); előtte szólni kell.

# Élő weboldal képe (`server/Public/editor.js` `autoSnapshot`, 2026-12-16)
* Kép nélkül marad a bélyegkép, ha az új dobozt néhány másodpercen belül otthagyják, vagy a lapot azóta senki nem nyitotta meg (pl. AI hozta létre); a következő megnyitáskor pótlódik. A szerveres raszterezés megnyitás nélkül is pótolja, ha a projektben be van kapcsolva. Kell-e más megoldás a kikapcsolt projektekre?

# Élő `.web` doboz követése prezentáció nélkül (`server/docs/web-kovetes-prezentacio-nelkul-plan.md`, 2026-12-15)
* 4. fázis: eltérés jelzése (az oldal szövegének ujjlenyomata); csak ha a próbák szerint gyakori az eltérés.

# Struktúra-konténer (Public/structure-boxes.js)
* JSON Schema (`json` ág, `server/docs/json-schema-plan.md`): a 8. fejezet kérdései (mértékegység a szabálysorban, a nyilak feliratának nyelve, konténer kötelezőségének szerkesztése, a gyökér `closed` jele, szabálydoboz). (Döntés 2026-12-14: félretéve, nem most.)

# Konténer – szöveg körbefuttatása


# GYORS ESZKÖZÖK

# MCP szerver (`mcp` ág, `server/docs/mcp-plan.md`)
+ A témák AI-nak szóló egymondatos jellemzéseinek átnézése (`McpStyle.swift`, `McpThemes.notes`): jól írják-e le a hangulatot; és a stílusútmutató (alakok, színek jelentése) egyezik-e azzal, ahogy te használod.

# Példány (instance) dobozok (`server/docs/instance-plan.md`)
- Példány dobozok: még nem próbált esetek böngészőben: szín / alak / animáció módosítása a helyi menüből, csoportos Shift + Alt + húzás (több doboz, konténer), példány konténerben.
+ Példány dobozok: teljesítménymérés a próba után (`chrome-dragdelay.mjs`, `chrome-type.mjs` példányokkal teli lapon); előtte szólni kell.

### MCP: kijelölések lekérdezése és elkérése (2026-12-12)
- Böngészős próba (Chrome, két felhasználó): a többes kijelölés eljut a szerverhez (`selections` `boxes`), az „Átadom” / „Nem” sáv megjelenik, átadáskor a függő gépelés mentődik és a kijelölés megszűnik, lejáratkor a sáv eltűnik, előadás közben a sáv az előadásé alatt áll; egységteszt a szerveroldalt ellenőrzi.

### MCP: központi végpont, egy token (`server/docs/mcp-kozponti-vegpont-plan.md`, 2026-12-10)
- Később: OAuth a webes klienseknek (claude.ai, ChatGPT), `import_graph`, `mcp.szerver.com` a Vaporban (proxy nélkül), sablonok.

### MCP: félretett fejlesztések és javítások (2026-12-10)
+ Húzásindulási mérés (`chrome-dragdelay.mjs`) a soronkénti névszín után.
- Új doboz meglévő konténerbe (`add_to_sheet` `inside`): az elhelyezés egyszerű (a meglévő tartalom alá); élő szerveren nincs kipróbálva.

# Google-bejelentkezés (`server/deploy/GOOGLE.md`)
- Google-profilkép: Chrome-próba két felhasználóval a `projects/test/avatar` mappában (kérésre; a terv 5. fázisa).

# Log
* Log bejegyzések Markdown-formázása: megbeszélendő, hogy a későbbiekben kell-e.
