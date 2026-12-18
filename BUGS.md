Jelölés – minden tétel ezzel kezdődik:
+ Szaggatott vonal kapuja (Ω-forma: az ív két végén kifelé álló talp, hossza max(5, 2 × vonalvastagság)) és a csomópont jobb kattintása vonal fölött: megírva, lefordítva, de szemmel nincs ellenőrizve (2026-12-14) – próbalap: `test/kijeloles/kapu-kontener`.
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### Táblázat a szerkesztőben: egyezés, egyenközű betű (2026-12-18)

+ Safari: a macOS felugró ablaka elveszi a fókuszt, a WebDriver kattintásai nem érkeznek meg – a nézetteszt csak a „szerkesztett” állapotot mérte (ott a rács, a sorok és a betű egyezik, csak a számjegyek élsimítása tér el ~0,1 képponttal); a gépelési teszt és a kattintásos állapotok Safariban megismétlendők.
- Chrome, illesztett (fit) táblázat szerkesztés közben: a HTML élesebb, mint a nyugalmi SVG (`t-illesztett` ~25 000 eltérő képpont, csak élsimítás, elcsúszás nincs).
- Aláhúzott cellaszöveg: az aláhúzás a nyugalmi képen fél képponttal lejjebb van, mint a böngésző HTML-jében (`t-formazott`, ~600 képpont).
- Maradék élsimítás-különbség: a fejléc félkövér betűi 11-es betűnél (`t-11`, ~1000 képpont), a görgetősáv vége (`t-sorok`, 71 képpont), görgetett táblán ~110–125 képpont.
- A nyilvános lap táblázata (`TableHTML.swift`) nem kapja meg a vastag egyedi keret miatti sormagasság-többletet (a szerkesztő és a nyugalmi kép igen).
- A CSV-táblázat új oszlopszélessége (doboz betűmérete, egyenközű betű) csak egységteszttel próbált, böngészőben nincs megnézve.
- A sor- és oszlopnövelő fogantyú húzása, a görgetősáv megfogása és a görgő a szerkesztőben ebben a körben nem lett újra automatán végigpróbálva a monospace-váltás után.

### Felugró panelek, Files panel, lapszám (2026-12-18)

+ A felugró panelek X gombja, a kívülre kattintás, a fókuszkeret és a Files panel Safariban szemmel nincs végignézve (Chrome: rendben; az új táblázat ablaka Safariban is).
- A lapszám-index törölt vagy áthelyezett lapnál csak a projekt felülvizsgálatakor (mindenki elhagyta a projektet) igazodik; addig egy szám eggyel több lehet.
- `Tests/Editor/gestures.mjs`: 27 ellenőrzés bukik, a HEAD-en is ugyanígy (nem ebben a körben jött); át kell nézni.
- Az ideiglenes próbaszkriptek (`server/Tests/Perf/zz-*.mjs`) nincsenek a tárolóban; törlésük vagy beépítésük eldöntendő.

### Dobozok szövege és szerkesztése (2026-12-17)

+ A sima doboz szövegének 1–2 képpontos vízszintes ugrása szerkesztés kezdetén a próbalapokon megszűnt (Safari: betűpár-szűkítés, mindkét böngésző: összevont szóközök; 2026-12-18) – valódi használatban, Safariban szemmel ellenőrizendő.
- Safari, NAGYBETŰS lap: a 13-as betűs (`u-2`) és az illesztett betűméretű (`u-4`) doboz szerkesztéskor függőlegesen 2–3 képponttal eltér (13-as betűnél a sorköz a rajzon 16,25, az élő szövegben 17 px); Chrome-ban egyezik.
- Safari: a doboz neve, megjegyzése és a vonalfelirat középre zárt SVG-sora még a betűpár-szűkítés nélküli hosszal igazodik (a doboz szövegén javítva, `justify.js` `kerningShift`), szerkesztéskor ~1 képpontot ugorhat.
* Túlcsorduló doboz (`u-5`, `md-over`, `egysoros-over`): nyugalomban „…” / „•••”, szerkesztéskor a teljes szöveg látszik – az értékelő eltérésnek jelzi; szándékos-e, vagy a próbának kell elfogadnia?
- `csv-wide`: szerkesztéskor csak a szerkesztett cella kerete tér el (Chrome 1,9%, Safari 3,4%) – várt különbség; az értékelő Safariban eltérésnek jelzi, a szabályt bővíteni kellene.
- A .md doboz három állapotának egyezése (nyugalmi, kijelölt, szerkesztett) csak 100%-os nagyításon mért; más nagyításon és a többi fájltípuson Chrome-ban megismétlendő.
- Nincs böngészőben kipróbálva: új fájl azonnali írása, a fájlböngésző „Törlés” gombja, törölt fájl visszahelyezése, az új fájl-, táblázat- és grafikondoboz 20-as betűmérettel.
- A húzás indulási késése (`chrome-dragdelay.mjs`) a kijelölés és a nyugalmi kép átadásának változása után nincs újramérve.

### Szerkesztő: Tulajdonságok panel, új fájl, automatikus betűszín (2026-12-17)

+ A Tulajdonságok panel, a vászonpanel, az egységes fájlböngésző és a helyi menü új sorrendje Safariban szemmel nincs ellenőrizve (Chrome: rendben, `Tests/Perf/chrome-new-file.mjs`; a vászonpanel a ThinkDefault, Blueprint, Liquid Glass és NCurses témában, és világos módban is).
- A keret vastagsága, a címkék és a Publikus kapcsoló a panelen csak egységteszttel van próbálva, böngészőben nem.
- Az automatikus betűszín grafikonon és táblázaton böngészőben nincs megnézve (a szerveroldali rajz tesztelve).
- Az `agentSeesAndRequestsSelections` és a `liveSheetFlushTriggers` Swift-teszt a teljes körben egyszer elbukott, előtte a teljes körben, utána a `collab` témában kétszer is átment: valószínűleg időzítésfüggő.

### Szerkesztő: helyi menü, sarokfogók, vonalvég (2026-12-16)

+ A sarokfogók és a példány kurzora böngészőben szemmel még nincs ellenőrizve.
- A helyi menü lépcsős háttere világos, üveges és NCurses témában, illetve Chrome-ban nincs megnézve.
+ Lapléptető a főlapon: helyben csak rejtett főlapnál hiányozhatott; ha máshol is hiányzik, a lap címe kell hozzá.

### Élő `.web` doboz Safariban, két felhasználóval (2026-12-16; PERF.md „Élő weboldal: rétegek memóriája”)
+ A több másodperces megállások helyben megszűntek (pásztázás, jobb gomb, nyugalom). Ellenőrizendő a valódi lapon, Safariban, két felhasználóval.
- Maradék akadás: 3 futásból egyszer 0,9 mp-es képkocka az oldalban kattintáskor, egyszer 41 fps-es görgős kicsinyítés. Az ok nincs meg.
- Pásztázáskor a színes keret 4 próbából egyszer nem jelent meg, pedig a másik résztvevő az oldalon dolgozott (`chrome-web-cover.mjs`); az ok nincs meg (lehet, hogy a műveletei nem érkeztek meg).

### Élő `.web` közös használata (2026-12-15; `server/docs/web-kovetes-prezentacio-nelkul-plan.md`)
+ **Lassú kicsinyítés és pásztázás élő weboldal mellett, Safariban** (felhasználói jelzés 2026-12-16; `test/flexpont/?page=kezelo_felulet`, PERF.md „Élő weboldal használata után akadó vászon”): a színes keretes megoldás helyben megmérve jó (az összes akadás 8–12 mp helyett ~1 mp). Ellenőrizendő a valódi használatban: kattintgatás az oldalon, kijelölés megszüntetése, kicsinyítés, pásztázás.
- Az élő oldalnak nincs memóriakorlátja: sok, nagy élő oldalt tartalmazó lap memóriaigénye nincs megmérve.
- Amíg az élő weboldal képkészítése ki van kapcsolva (`webPictures`): új élő doboznak nincs képe (bélyegkép, betöltés előtti kép, export), a meglévő kép nem frissül.
- A követő húzása és pásztázása, miközben a másik az oldalon dolgozik, nincs megmérve (a mérés a felhasználó jelzésére vár).
- A „Nem teljes állapot” jelzés (200-nál több művelet vagy 64 KB után későn érkezőnél) böngészőben nincs kipróbálva.
- A szerkesztő fejlécének linkjei (pl. a × bezárás) a vászonra húzva linkdobozt hoznak létre a lapon (a `.web` próbája közben derült ki).

### A weboldalak részletes projektengedélye (2026-12-15; `server/docs/web-plan.md` 7.)
* „Belső” szinten a saját lapján megnyitott oldal átléphet külső címre, és adatot vihet a címben (Chrome, Safari; `SECURITY.md` K10): keretbe ágyazott megnyitás zárná.
+ Teljes képernyő élő dobozból: az engedély átjut az oldalnak, de maga a váltás a gépi próbaablakban nem nézhető meg.
- Az új engedélyek közös használatnál, a követőnél (űrlap, párbeszédablak, új lap, letöltés) böngészőben nincsenek kipróbálva, csak ál-böngészős teszttel.
- `.web` GET-űrlap elküldésekor a beírt adat az aloldal címével a munkalapba mentődik (`webPage`, pl. `kuldve.html?nev=a`).
+ Saját betű és JS-modul védett projektben, HTTPS-en (az éles szerveren): süti nélküli kéréssel kell betöltődnie.
- Közös használatnál a követő oldala eltérhet, ha az oldal `confirm` / `prompt` válaszától vagy elküldött űrlaptól függ (a követőnél ezek nem futnak); az Újratöltés hozza egyformára.

### Teljes tesztkör (2026-12-15)
- `arrange-core.mjs` 6 és `gestures.mjs` 27 (2026-12-17 előtt 31) ellenőrzése hibás; a legutóbbi commiton (7c3a93c) pontosan ugyanezek, tehát nem a `.web`-engedélyek okozzák.

### Biztonsági hibák (2026-12-15; részletek, helyek, javaslatok: `SECURITY.md` 3.)
- K1–K9: ZIP- és csomagkorlátok, jelszópróba-keret, MCP `tasks` idegen szövege, élő jelzések olvasótól, korlátlan névtelen munkamenet, lassú leírásfeldolgozás.
- A4–A19: alacsony súlyosságú tételek.
- A linkelőnézet új fejlécolvasója valódi külső oldalakkal nincs kipróbálva (csak tesztekkel).
- `Tests/Perf/chrome-web-images.mjs` nem indul: a `test/web-live/js-jelzes.thnode` próbalap hiányzik.
* A2 (olvasó indíthat kötelező előadást) és A3 (a projekt zárolását bármely szerkesztő feloldhatja): szándékos-e.
+ Az éles szerver biztonsági ellenőrzőlistája: `SECURITY.md` 7.

### Projekt beállításai (2026-12-15)
- Az „AI-hozzáférés kikapcsolása” és a „Szerveres kép engedélyezése” gomb szélesebb az oszlopánál, és rálóg a mellette álló szövegre (Chrome, `.setting-control .button`).

### Beakadások közös munkánál (2026-12-15; a kódból, böngészőben nem mérve: `server/docs/kozos-munka-akadas-plan.md`)
- Struktúra-konténer egy belső módosítása két mentést és két visszavonási lépést ad.
- A négy javítás (gyors összefésülés konténeres lapon, `.web` belső munka jelzése, más oldalváltásának várakoztatása, régi szövegből épülő konténer) böngészőben két felhasználóval nincs kipróbálva; a konténeresek ál-böngészős próbán átmentek.

### Pásztázás / nagyítás Safariban (2026-12-14; mérés: PERF.md „Pásztázás és nagyítás emberi mozdulatokkal”)
* Képes lapon (Dark: 67 kép) a kicsinyítés első lépése megáll, közben 60–110 ms-os képkockák vannak: Safari minden újrafestésnél újra kibontja a képeket. A progresszív JPEG-ek szerveres alap JPEG változata 30–40%-ot javított (~265 → ~175 ms, a nézet rögzítése ~167 → ~102 ms), de az akadás nem szűnt meg; a folytatás döntést kér (TODO.md „Képek Safariban”). A nagyítás utáni azonnali pásztázás megakadása javítva (DONE.md).

### Kijelölés egyszerűsítése (2026-12-14; terv és előzmény: `server/docs/kijeloles-egyszerusites-plan.md`)
- **A változás nincs megmérve** (a mérések a felhasználó jelzésére várnak): Chrome – GPU-munka és kihagyott képkockák pásztázás közben nagy kijelöléssel (`doboz-1000`; előtte ~2500 ms / 81 kihagyott képkocka 5 mp alatt), a nagy téglalapos kijelölés elengedése (előtte 180–300 ms-os képkocka, utána ~1,5 mp 30 fps), a téglalap húzása; Safari – összetett pásztázás 100%-on kijelöléssel (előtte az első kör 38 fps); `chrome-dragdelay.mjs` (a húzás indulása); a pásztázás indulása az animáció-szünet jelzőjével és nélküle (`tnPerf.pauseView=false`).
- Ellenőrizendő (`chrome-trace.mjs … select`): a rétegenkénti sávcsoport (`g.wire-bands`, átlátszósággal) megjelenése és eltűnése kivált-e Chrome-ban teljes újrarétegezést kattintásonként; ha igen, a csoport állandó lesz, vagy a sáv sima körvonal-átlátszóságot kap.
- NCurses: a saját kijelölés szaggatott kerete a vászontól elütő színű (sárga), ezért fehér konténeren belüli vagy sárga (Kiemelt) dobozon alig látszik.
* NCurses: a keret mintája szaggatott (10 egység vonás, 7 köz) – ha valódi pontozott kell, az egy érték (`editor.js terminalDash`).
+ **Visszamaradó sávdarabok a kijelölés megszűnésekor** (felhasználói jelzés 2026-12-14: több vonal kijelölése után néhány vonal mögött félbevágott sáv maradt, újabb kattintásig): Chrome-ban és Safariban (WebDriver-pillanatkép) nem sikerült előidézni – a DOM-ból a sávok mindig eltűnnek, tehát festési hiba lehetett. Azóta a sávok egy állandó, közös alsó rétegben vannak (`BandLayer`), WebKitben a sávok eltűnésekor a réteg teljes újrafestésével; szemmel ellenőrizendő. Ha megmarad: melyik böngésző, milyen nagyításon, hogyan szűnt meg a kijelölés (Esc / kattintás).
- A vonal kijelölés-sávja a vonal saját (nem emelt) rétegében áll: a legalsó rétegé a jelenet legalján, a konténer fölött futóé a konténer fölött (2026-12-14). A doboz belsejébe horgonyzott (.web elemhez kötött) vonal sávja így a saját doboza fölött látszik – szemmel ellenőrizendő, hogy ez megfelel-e. A kijelölt vonal maga továbbra is minden doboz fölé emelkedik (egyelőre elfogadva; gyors és jó alternatíva: lásd TODO „Rétegrend és vonalak”).
- A kúpos íves vonal futó pöttye, találati sávja és a téglalap előjelzése a látható ív középvonalát követi (`wireDrawing` `center`); a felirat helye továbbra is a csúcsok közötti ívből számol (kis eltérés vastag vonalnál).
+ Működési próba Chrome-ban két felhasználóval (alap, NCurses, Liquid Glass, WhiteBoard): a saját és a más kijelölése is a kereten és a közös sávon (NCurses: szaggatott keret, sáv nélkül), maszk és szűrő nélkül, konzolhiba nélkül – Safariban, Blueprint témán, képen / .web dobozon (élő ablakkal is) szemmel megnézendő.
- Más kijelölésénél a vonal sávja a kijelölő színének 40%-a: a vonal saját színéhez közeli vagy fakó felhasználószínnél (pl. WhiteBoard, barnás szín kék vonalon) alig látszik – a dobozok kerete viszont jól jelzi.
- Ha egy dobozt a felhasználó és más is kijelöl, csak a saját szín látszik (a másik kijelölése addig nem).
- A tesztek a megszűnt nevekre hivatkoznak (`selection-glow`, `wire-own-halo`, `wire-glow`, `selection-own` szűrővel; `gestures.mjs`, `Tests/Perf/parity.js`, `chrome-layers.mjs`, `safari-dom.py`, `Tests/Fixtures/highlight/sample.js` a `glow.js` `peer` fajtájával) – a tesztkészletek átírása és futtatása kérésre elhalasztva.
- A korábbi próbák megmaradt megfigyelései (kijelölés nélkül; tájékoztató): a Chrome hideg körében az első jobb gombos lenyomás kényszerített stílus- és elrendezés-számítása (~90 ms a d3-zoom lenyomásában), és pásztázás közben a távoli dobozok kihagyásának átváltása (`cullNodes`, ~60 ms-os stílusszámítás) – a következő gyorsítási jelöltek a távoli változások / jelenlét rajzolásának halasztása mozdulat közben, a `cullNodes` kisebb lépésekben, és Safariban az újonnan látható terület első festése (árnyék, textúra).
- WhiteBoard témán 1500 képpont széles ablakban a fejléc „×” és „←” gombja egymásra csúszik (a próba képén látszott; nem ebből a változásból).

### Kijelölő téglalap előjelzése, befogó konténer (2026-12-14)
+ A téglalap húzás közbeni előjelzése (a végleges kijelölés képe a fedőrétegen) és a befogó konténer 50%-os átlátszósága Chrome-ban az alaptémán képernyőképpel ellenőrizve – Safariban és a többi témán (WhiteBoard, NCurses, Liquid Glass, kép / .web doboz) szemmel megnézendő.
- A téglalap húzásának sebessége az új előjelzéssel hitelesen nincs megmérve (tájékoztató próba: Chrome teljes nézet, 721 doboz + 829 vonal: 60 fps); Safariban a húzás szakasza külön nincs mérve.
- Az előjelzés a fedőrétegen van, ezért három helyen eltér a végleges képtől: a sáv a vonal fölött áll (a vonal kicsit elszíneződik), Liquid Glass témában nincs megemelt árnyék, és a téglalapba eső, de más doboz által takart doboz kerete is látszik.
- A befogó konténernek csak a felülete lesz félig átlátszó (a szövege és a saját tartalma nem); szabadkézi (WhiteBoard) és NCurses témában a befogás jelzése a sima szaggatott keret, a téma saját rajza nélkül (eddig is így volt).

### Minimalist téma megszűnt, konténer kerete (2026-12-14)
* A téma keret nélküli dobozrajza (`graphics.frame.kind: "none"`, editor.js `themeFrameless`, Swift `frame.hidden`) a Minimalist megszűnésével egy témában sincs használatban – maradjon lehetőségként, vagy törlendő?
- A ThinkDemo `themes/minimalist` bemutatólapja megnyitáskor az alaptémára vált (Pasztell paletta): a lap címe és szövege még a megszűnt témáról szól.
- A zárolt konténer megszűnése (2026-12-14) után a `Tests/Editor/gestures.mjs` 1296. sor körüli része („Tartalom rögzítése” gomb, `data-locked-outline`) biztosan hibás – a tesztek javításakor ki kell venni; a Swift-tesztekből a zárolt részek kikerültek (a célzott tesztek lefutottak).

### Saját kijelölés egységes kerete (2026-12-14)
+ Az új kijelölőkeret (2× vastag, 4–16, a vászontól elütő szín) Chrome-ban hat témán, képen, fájlon és .web dobozon képernyőképpel ellenőrizve – Safariban szemmel megnézendő (világos módban is).
- A húzás indulásának késése (`chrome-dragdelay.mjs`) az átírás után nincs megmérve (kevesebb elem jelenik meg kijelöléskor, lassulás nem várható).
- A sémahibás (piros, szaggatott keretű) dobozon a kijelölés kerete nem látszik: a hibajelzés CSS-szabálya felülírja a keret színét és vastagságát.
- A `Tests/Editor/gestures.mjs` 10 ellenőrzése hibás a konténer-befogás (1.88) óta: a teszt még azt várja, hogy sima doboz nem fog be másikat (1250, 1251, 1318, 1358), a csoport- és konténermozgatás helyei 24 / 20 egységgel eltérnek (870, 873, 1291, 1292, 1299), és a csomópont nem lesz a tartalmas konténer tartalma (1448) – el kell dönteni, melyik a teszt elavulása és melyik valódi hiba.

### Rétegrend, befogás, közös törzs (2026-12-14)
+ Safariban a más felhasználó kijelölésének kerete pásztázás / egy másik doboz mozgatása után csak félig rajzolódott ki: a mozdulat végén a szűrő újraszámolódik (WebKit-gyorsítótár) – a gépi képernyőkép újrarajzol, valódi képernyőfelvétel nincs engedélyezve, ezért szemmel kipróbálandó. Ha más felhasználó mozgat dobozt a keret mellett, arra nincs frissítés.
+ Android tableten ceruzával a lézer és a filc: a rajz-canvas `touch-action: none`-t kapott (a böngésző görgetésnek vette a toll mozdulatát, és az első pont után megszakította) – valódi tableten kipróbálandó.
+ Macen a ⌘ + húzás vonalat húz, a Ctrl + kattintás a rendszer jobb kattintása (Chrome-ban automatikusan ellenőrizve) – Safariban, valódi trackpaddel is kipróbálandó (⌘ + húzás vonal, ⌘ + Alt-os mozdulatok, ⌘ + téglalap érintő kijelölés).
- Az Admin-jelvény csak ugyanabban a böngészőben frissül a többi lapon (BroadcastChannel); másik böngészőben vagy gépen továbbra is újratöltéskor.
- Textúrás vásznon a vászonszínű doboz alatt a szerkesztő kivágja a rácsot, a szerveres képen a rács átlátszik (a vászonmásolat megszűnt) – apró eltérés.
- Az MCP-befoglalás a befoglaló téglalapokkal számol (a szerkesztő az alakzattal): ellipszis vagy sokszög konténernél határesetben eltérhet.
- A ráhúzásos befogás és az MCP-befoglalás nem vesz ki dobozt a konténeréből, ha az AI kimozgatja (csak a kisebb, benne álló dobozba helyezi át); a szerkesztőben a kihúzás kiveszi.
* Az automatikus közös törzs (10-nél több kimenő vonal) a meglévő lapokon a megnyitáskor magától megjelenik ott, ahol eddig nem volt (kis lapokon is) – szemmel érdemes megnézni egy-két valódi lapon.

### Fiókom, avatar, Admin Projekt engedélyek (2026-12-14)
- Böngészőben nincs megnézve (a fejléc kivételével, az Chrome-ban rendben): a Profilom ablak (három rész alcímmel, hosszú tartalomnál görgethető), a számlálógombok (tiltott állapot nullánál), a megosztott mutató avatarjának új helye, és a keret nélküli Google-fotó a felhasználók sorában (valódi fotóval; az Admin oldal elrendezése Chrome-ban rendben).

### Időzítésre érzékeny Swift-tesztek a teljes körben (2026-12-13)
- A teljes `./test.sh --swift` körben, terhelt gépen a `shutdownReleasesLongPolls` (1 mp-es korlát) egyszer 1,65 mp-et mért, a `idleHoldsCanBeTakenAndDisconnectedPeersLeave` pedig a tartalékok növelése előtt többször elcsúszott; külön futtatva mindkettő rendben. A korlátok terheléstől függetlenné teendők.
- Összeomlás a teljes lapírás közben a lap mellett hagyhat egy `.<lap>.thnode.write-…` ideiglenes fájlt (rejtett, a lapot nem érinti); a napló helyreállításánál takarítandó.

### Időzítésfüggő tesztek terhelés alatt (2026-12-12)
- A `shutdownReleasesLongPolls` (1 mp-es korlát) és az `idleHoldsCanBeTakenAndDisconnectedPeersLeave` (1,5 mp-es foglalási idő) a teljes készlet párhuzamos futásakor néha elbukik (a lépések között több idő telik el, mint a korlát), önállóan átmegy. Bővebb időkeret vagy közvetlenül indított szál kell (mint az `agentSeesAndRequestsSelections`-ben).

### MCP: kijelölés átvétele az AI ügynöktől (2026-12-12)
- Böngészőben nincs kipróbálva: a három üzenet a szerkesztő alján (saját AI átvette; más AI-ja el akarta venni – 10 mp-ig; tétlenség utáni átvétel AI-tól), és hogy átvételkor a fogás, a szövegszerkesztés és a kijelölés rendben megszűnik, a félbehagyott gépelés pedig elvész (szövegdobozon és szövegfájl-dobozon is). Szerveroldalon egységteszt ellenőrzi.

### Circuit vonal, vezetés és rendezés a böngészőben (2026-12-12)
- Feliratos vonal szűk folyosóban (két doboz között): a szomszéd vonalak a felirattal sem kerülnek távolabb (a rögzített nagy lapon a feliratos szakaszok ~⅓-ánál marad túl közeli szomszéd, felirat nélkül ~⅔).
- A szerveres (MCP) rendezés is vegye figyelembe a vonalfelirat helyigényét, mint a böngészős (Döntés 2026-12-14).
- Nincs mérve böngészőben: a háttérszálas vezetés és rendezés ideje nagy lapon, és hogy a fagyás megszűnt-e; a húzás indulási késése a változás után (`chrome-dragdelay.mjs`). Node-ban mérve (2026-12-12, `Tests/Perf/node-circuit.mjs`): 1600 doboz / 2624 Circuit vonal vezetése 0,7 s, ferdítése 0,2 s.
- A vezetés idejének nagyobbik része az A* keresés (`search`, route-core.js); a Swift-egyezés 2026-12-12-én megszűnt, így önállóan gyorsítható.
- Rövid törzs, kétszintű keresztezés: ha két ág a törzs előtti és az azt megelőző szakaszán is egymás mellett fut, és csak a kettő együttes cseréje oldaná fel (nagy lap: e131 és e134), az ágak keresztezik egymást; a csere most szakaszonként, egyesével történik.
- Rövid törzs, L alakú ág: az egyetlen sarkú ág sarka a forrásdobozhoz kötött, ha a 60°-os ferde nem ér el a 100-as törzs elejéig, hosszabb törzzsel fut be (nagy lap: e107, 117 px); az útkereső adhatna neki egy kitérőt.
- Azonos irányba induló ágak közös ferde szakasza: a rövid törzs csoportjában két ág ugyanazon a 60°-os ferdén fut a törzsig (géppel elfogadott, de szemre egy vonalnak tűnhet).
- Rövid törzs: ha a törzs előtti szakasz a dobozok közti folyosóba nem fér úgy, hogy a ferde ág pont az összefutási pontba érjen, az ág egyenesen fut tovább a törzsön (a törzsbe egy másik pontban csatlakozik); kézi vonalnál (manual) és szabad helyre kötött végnél nincs törzs.
- A szerveres rendezés zárolt dobozok kikerülésénél halmazon megy végig (`pinned.first(where:)`, `McpStyle.swift`): két zárolt doboznál futásonként más eredmény lehet; a böngészős változat a legkisebb sorszámút veszi.
- A fájl-, előnézet- és grafikondoboz alatti megjegyzés foglalt magasságát a szerver más szélességméréssel számolja, mint amivel rajzolja (`plainCommentLayout`), néha több helyet hagy.

### Vonalvezetés, dobozrendezés (2026-12-11, `route` ág)
- Nincs mérve: a húzás indulási késése és a pásztázás a változások után (`chrome-dragdelay.mjs`).

### Szerkesztő: üzenetsáv, csomópont, formák (2026-12-10)
- Circuit közeli dobozok között egyenes (2026-12-14): böngészőben nincs kipróbálva (két doboz közelítése húzással, majd eltávolítása – a vonal újra Circuit-vázat kap-e; nyilas vég; csomópontos vonal), és a 40 egységes küszöb megfelelő-e. Egységteszt sincs még rá (`circuit-core.mjs` / `wires.mjs`, Swift `RenderingTests`).
- Circuit szűk rés hurok nélkül (2026-12-14): böngészőben nincs kipróbálva; a már tárolt hurkos vonal a lap megnyitásakor magától nem javul, csak ha a vonal újravezetődik (valamelyik doboza megmozdul, vagy a `/újravezetés` paranccsal). Mellékhatás: ahol egy szemközti vonal most a szűk résen megy át, egy másik vonal a résen túl kerülhet (véletlen lapokon látott, összességében rövidebb utak).
- A csomópont megfogása (2026-12-14, új megoldás): a fogható terület a kijelölő karika, távoli nézetben legalább 14 képpont sugarú kör; a vászon elfogó kezelője (`junctionUnder`) a vonalvég és a vonal előtt a csomópontnak adja a lenyomást, kivéve ha fölötte doboz áll. Böngészős próba még nem volt (közeli és távoli nézet, kijelölt és nem kijelölt csomópont, többes kijelölés húzása, Ctrl-os vonalindítás csomópontból).

### MCP: ellenőrzés és rendezés a dobozon kívüli szöveggel (2026-12-11)
- A konténer saját neve a rendezésben helyet kap, de a konténer fejlécének szövegével együtt valódi AI-menetben nem próbáltuk ki (`test/` alatti próbalapon).

### Szöveg- és kódfájl doboz: kijelöléskor ugrik a szöveg (2026-12-09)
- `test/gorgetes` lap, `teszt.json` / `.css` / `.txt` doboz: szerkesztő módba lépéskor (kijelölés) a szöveg még mindig kb. 1 képpontot ugrik a nyugalmi (szerveres) képhez képest. A betűtípus, a sormagasság és a sortörés már egyezik (lásd DONE.md); a maradék eltérés oka nincs meg, a vizsgálat félbemaradt (a három doboztípus végigmérése Safariban és Chrome-ban nem készült el).

### Szerveres .web-raszterezés (HeadlessChrome, 2026-12-09)
+ A Fedora szerveren nincs kipróbálva: `install.sh` (chromium-headless, betűk), a Chrome homokozója a systemd-szolgáltatásban (NoNewPrivileges); ha nem indul, az Admin panel „Utolsó hibák” sora mutatja az okot (tartalék: `THINKNODES_CHROMIUM_NO_SANDBOX=1`).
- A renderelő hálózati korlátja (csak a saját szerver) helyben, curl-lel nem volt ellenőrizve külső címre mutató oldallal.

### Élő .web doboz: kicsinyítés, bélyegkép, vonal, mozgatás (2026-12-09)
- Az üzenetek besorolása (piros: kapcsolat- és szerverhiba, 5xx, modul betöltése; sárga: minden más) a szerkesztő üzenetein átnézve (2026-12-11); a szerver `reason` szövegű 5xx válasza szöveg alapján nem ismerhető fel, az sárga marad. Ugyanezt a többi lap (chat, csomag, web-snapshot) üzeneteire még nem néztük át meg.
- A Safari működési próba (scratch `func.py`) közvetlenül a szerver újraindítása után egyszer elakadt az első lépésnél (az élő ablak 30 mp alatt nem lett kész), újrafuttatva 20/20 – ha ismétlődik, vizsgálandó.
- A `chrome-dragdelay.mjs` alap mérőlapja (`p300`) nincs meg a helyi adatok között; a mérés a `test/webteszt/webteszt` lapon futott.
- Böngészőben nincs kipróbálva: a vonal vége nagy oldalelemen a mutató alatt marad-e (élő és kép mód, Safari), és mozgatáskor a kijelölés kerete együtt mozog-e (Safari, Chrome, más felhasználó mozgatásakor is).
- A Safariban készült pillanatkép (bélyegkép) egyszerűsített: az elmosás elmarad, az árnyék szögletes; a Chrome-ban készült hű (2026-12-16).
- Böngészőben nincs ellenőrizve: az oldaltérkép rövidebb (fél mp-es) első frissítése nem okoz-e sok újralekérést mások szerkesztése közben (`Tests/Perf/chrome-sitemap-throttle.mjs`, 75 mp).
- Az interaktív ablak érintés (kattintás, gépelés) vagy görgetés után zoom közben élő marad (nincs róla a látott állapotot mutató kép); ilyenkor továbbra is lassú lehet. Helyi kép csak tétlen pillanatban, a főszálon ~0,5–1 mp-ig készülhetne – ez az interaktív ablaknál látható akadás volna.

### Oldaltérkép és Admin javításai (2026-12-08)
- Böngészőben nincs kipróbálva (csak egységteszt és a HTML ellenőrzése): a Files blokkok, a Szerkesztők gomb igazítása, a lábléc az ablak alján (minden lapon), a „⋯” felugró rétegezése, az Admin Felhasználók táblázata széles és keskeny panelen, a bélyegképek megtartása élő frissítéskor.
- Böngészőben nincs kipróbálva a helyben igazító frissítés (page-updates.js `morph`) a csevegésben, a Log és a Szerkesztők szekcióban: új üzenet / ticket csak a saját kártyáját hozza-e, a félig megírt üzenet és a csevegés görgetése megmarad-e, küldés után kiürül-e a mező, a Chat oldal „Logba” kijelölősávja megmarad-e; a Log oldalon a sorok nem villannak-e élő frissítéskor (széles és keskeny nézetben).
- Böngészőben nincs kipróbálva: a kártyacím rámutatásos címkéje (hosszú cím, sötét mód), a sötét mód villanásmentes betöltése (nagy lap, Safari), a jobb kattintásos helyi menü (elhelyezés a képernyő szélén, billentyűzet, görgetés).
+ Helyi menü érintéssel (hosszú nyomás, kb. fél másodperc): valódi iPaden / iPhone-on és Androidon kipróbálandó – megnyílik-e, nem jön-e elő a böngésző saját link-előugrója, görgetésnél nem nyílik-e meg, és a felengedés nem nyitja-e meg a linket.
- A bélyegkép címébe kerüljön a megjelenítési mód (világos / sötét), és legyen hosszabban tárolható (`max-age`) (Döntés 2026-12-14).

### JSON Schema kétirányú szerkesztése (`json` ág, 2026-12-08)
- Két szerkesztő egyszerre: a séma visszaírása ugyanazt a szinkron-utat járja, mint a sima JSON; közös szerkesztésben nincs külön próbálva.
- JSON Schema: az egy szinkronon belül átnevezett és áttípusozott doboz átnevezésként kezelendő (most törlés + új tulajdonság, a nem ábrázolt kulcsai elvesznek) (Döntés 2026-12-14).


### A rajzoló (2026-11-29 – 2026-12-01; a régi rajzoló 2026-12-01-én törölve, egyetlen rajzoló van)

### Fájl- és munkalapkezelés – használati logika és felhasználói élmény (2026-11-29)
Elméleti hibák (a működés logikájából adódnak):

Használati logika, érthetőség:
- Debug buildben a 300 szórt dobozos / 400 vonalas próbalap (`test/nagy-lap/szort`) teljes újravezetése nem fér bele a 20 mp-es korlátba (107 vonal kimarad); release-ben mérni kell (a mérőprogram szerint ~1 mp) (2026-12-11).

### Szerkesztő: csomópont, vágólap, feliratok (2026-12-16)
+ Távoli nézetben új csomópont kivágott egy másik vonalrészletet (Safari): automatikus próbával nem sikerült előidézni (a WebDriver képe előtt a lap újrafestődik). A feltételezett ok, a létrehozáskor megnyíló szövegmező megszűnt; valódi Safariban szemmel ellenőrizendő.
- Másolás és beillesztés két külön projekt lapjai között (a fájl másolatával) és Windows / Chrome alatt nincs kipróbálva.
- A fájlnév, a képaláírás és a vonalfelirat új szerkesztőmezője világos témában és szöveges képernyőn (NCurses) böngészőben nincs megnézve.

### Színkezelés, fájldobozok (2026-12-17)
- Az új paletták és a színválasztó Safariban nincs megnézve (Chrome-ban az automatikus próba rendben; szemmel nincs átnézve: Liquid Glass sötét, WhiteBoard sötét, Blueprint és NCurses világos mód).
- A fájldoboz tiltott klónozása, a tiltó kurzor és az ismételt beillesztés üzenete böngészőben nincs kipróbálva, csak automatikus teszttel.
