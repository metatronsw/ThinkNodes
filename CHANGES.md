# Változások

## 2026-12-19 – Arányos nagyítás minden szöveges dobozon, munkafüzet, új függvények

- **Alt + sarokhúzás a sima dobozon és a fájldobozokon is** (CSV, szöveg-, kód-, Markdown-fájl, csak nézhető Excel-munkafüzet): a doboz és a tartalma arányosan nő vagy csökken, a betűméret lépéseiben; elengedéskor a betűméret marad. Sima dobozon a szöveg kicsinyítéskor sem lóghat ki (a doboz annyival nagyobb marad).
- **„Tartalom a dobozhoz” megszűnt** minden doboztípuson; a régi így beállított doboz a tartalma saját méretén látszik.
- **Kis betűs táblázat:** 13-asnál kisebb betűnél a beállított sor 24 px-nél alacsonyabb is lehet (legalább a szöveg magassága), így az Alt-os kicsinyítés a sorokat is kicsinyíti.
- **Munkafüzet fülei:** a nem kijelölt doboz fülére kattintva rögtön vált; a fülek húzással átrendezhetők (visszavonható); ha nem férnek ki, a fülsor jobb végén nyilak görgetnek.
- **Hivatkozás másik munkalapra képletírás közben:** a fülre kattintva a másik munkalap látszik, a kattintott cella munkalap-előtaggal kerül a képletbe (`=SUM(Költség!B2)`), Enterre a képlet a kiinduló cellába kerül.
- **Közös szerkesztés:** a többiek cellajelölése csak azon a munkalapon látszik, amelyiken dolgoznak.
- **Excel-import:** a témaszínek (árnyalással együtt) és az indexelt színek is átjönnek; a csak nézhető munkafüzet oszlopszélessége a betűmérettel arányos; új parancs: `/szerkeszthető` (szerkeszthető táblázat a csak nézhető munkafüzetből).
- **Új függvények:** DATE, TIME, TODAY, NOW, WEEKDAY, DAYS, EDATE, EOMONTH, HOUR, MINUTE, SECOND, TEXTJOIN, SUBSTITUTE, FIND, SEARCH, VALUE, REPLACE, REPT, EXACT, SUMPRODUCT, MEDIAN, STDEV, PRODUCT, COUNTBLANK, SQRT, POWER, TRUNC, CEILING, FLOOR, MROUND, LARGE, SMALL, RANK, IFS, SWITCH. A dátumot adó képlet (TODAY, NOW, DATE, TIME, EDATE, EOMONTH) formátum nélküli cellában magától dátum- / időformátumot kap.

## 2026-12-19 – Táblázat: arányos nagyítás, fülsor

- **Arányos nagyítás Alt + sarokhúzással:** a táblázat dobozát egyik sarkánál Alt-tal húzva a doboz és a tartalma együtt, arányosan nő vagy csökken (a betűméret lépéseiben). Elengedéskor a betűméret, az oszlopszélességek és a sormagasságok átíródnak, semmi nem ugrik vissza. Az Alt húzás közben is váltható (lenyomva arányos, felengedve sima átméretezés); egy lépésben visszavonható. A „Tartalom a dobozhoz” kapcsoló a táblázat panelén megszűnt; a régi így beállított táblázat Alt + sarokhúzásra alakul át.
- **Munkafüzet fülsora:** a mérete a doboz betűméretével arányos; a kijelölt fül kerete 1 px, a rács színével; az első fül a táblázat bal szélénél kezdődik. A fülek a nyugalmi képen, kijelölve és szerkesztés közben ugyanott állnak, munkalapváltáskor sem mozdulnak (a felirat középen).
- **Munkafüzet mérete:** a doboz kijelöléskor nem zsugorodik a kisebb munkalap rácsához.

## 2026-12-18 – Munkafüzet munkalapokkal

- **Új táblázatformátum (`.table`):** a táblázat munkafüzet, több munkalappal. A régi `.tntable` táblázatok nem olvashatók (átalakító nincs).
- **Munkalapfülek a doboz alján:** csak ha egynél több munkalap van. Kattintással vált, dupla kattintással átnevez, a „+” új munkalapot ad, a fül helyi menüje: átnevezés, másolat, áthelyezés balra / jobbra, új munkalap, törlés. „Új munkalap” a cellás menüben és a doboz helyi menüjében is. A doboz mérete munkalapváltáskor nem változik; a mutatott munkalap közös (mindenki ugyanazt látja), a görgetés munkalaponként megmarad. A munkalap-műveletek visszavonhatók.
- **Hivatkozás más munkalapra:** `=Költség!B2`, `='Bevétel 2024'!A1:A9`. Átnevezéskor a képletek követik a nevet, törléskor `#REF!` lesz belőlük; sor / oszlop beszúrása és törlése a többi munkalap rá mutató képleteit is igazítja.
- **Grafikon:** a grafikon saját munkalapot rajzol (a bekötéskor a táblázat mutatott munkalapját; a panelen választható).
- **Excel-munkafüzet feltöltése:** három választás: egy táblázat fülekkel (a munkalapközi képletek megmaradnak), külön táblázatok munkalaponként, vagy csak nézhető doboz (ez is fülekkel vált). A „Tartalom cseréje fájlból…” a mutatott munkalapot vagy a teljes munkafüzetet cseréli (a munkalapok név szerint párosítva).
- **Letöltés Excel-fájlként (.xlsx):** a táblázat panelén; minden munkalap, a képletek az értékükkel, formázás, számformátum, oszlopszélesség, sormagasság. A CSV-letöltés a mutatott munkalapot adja.
- **MCP:** új `table_sheets` eszköz (munkalap hozzáadása, átnevezése, másolása, törlése, áthelyezése, mutatása); `read_table` / `write_table` `sheet` mezővel, `read_table` `format: "xlsx"`; `add_chart` `sheet`. Kereső: `/táblázatlap új | másolat | törlés | balra | jobbra | átnevezés`.

## 2026-12-18 – Táblázat a szerkesztőben

- **Excel-munkafüzet (.xlsx) feltöltése:** a vászonra húzott vagy feltöltött .xlsx-nél választani kell. **Szerkeszthető táblázat:** munkalaponként önálló táblázat készül (értékek, támogatott képletek, formázás, számformátum, oszlopszélesség), az eredeti fájl nem marad meg. **Csak feltöltés:** a fájl a lap mappájába kerül, és munkalaponként egy csak nézhető táblázatdoboz mutatja (görgethető, nagyítható, nem szerkeszthető; panelen munkalapváltás, „Szerkeszthető táblázat készítése”). A nem támogatott képletnél a fájlban tárolt érték marad, „rögzített érték” jellel. Az új táblázat ablak és a „Tartalom cseréje fájlból…” is fogad .xlsx-et; MCP-n a `read_table` a csak nézhető dobozt is olvassa.
- **Táblázat és CSV messziről:** a tartalom a betű képernyőn látszó mérete szerint tűnik el (13-as betűnél 25% alatt; kisebb betűnél hamarabb, nagyobbnál később). Üres doboz helyett 16 px-es margóval belső keret, táblázatikon és nagy betűs fájlnév látszik; kijelölve a teljes táblázat.
- **Nagy CSV (300–1000 sor):** a nyugalmi kép, a kijelölt nézet és a szerkesztő ugyanaz a rács, szerkesztésbe lépéskor nem ugrik; a kattintott cella nyílik meg.
- **200 sornál hosszabb táblázat:** a nyugalmi kép és a kijelölt nézet is minden sort mutat (eddig az első 200-at és „… további N sor”).
- **Új táblázatfüggvények:** `AND`, `OR`, `NOT`, `IFERROR`, `ISBLANK`, `ISNUMBER`, `ISTEXT`, `ISERROR`, `ROUNDUP`, `ROUNDDOWN`, `ABS`, `INT`, `MOD`, `COUNTA`, `CONCATENATE`, `CONCAT`, `COUNTIF`, `SUMIF`, `AVERAGEIF`, `COUNTIFS`, `SUMIFS`, `AVERAGEIFS`, `MAXIFS`, `MINIFS`, `VLOOKUP`, `HLOOKUP`, `INDEX`, `MATCH`, `XLOOKUP`, `LEFT`, `RIGHT`, `MID`, `LEN`, `TRIM`, `UPPER`, `LOWER`, `YEAR`, `MONTH`, `DAY`. A feltételes függvények a `">5"`, `"<>alma"`, `"al*"` alakú feltételt is értik.
- **Függvénynevek:** a képletekben a függvények csak a nemzetközi (angol) nevükkel működnek (`SUM`, `AVERAGE`, `COUNT`, `ROUND`, `IF`); a magyar nevek (`SZUM`, `ÁTLAG`, `DARAB`, `KEREKÍTÉS`, `HA`) `#NAME?` hibát adnak.
- **Egyenközű betű:** a táblázat és a CSV cellái (szöveg és szám) egyenközű betűvel jelennek meg; a nyugalmi kép, a kijelölt és a szerkesztett állapot képpontra egyezik, a sorok és a szöveg nem csúsznak el módváltáskor.
- **Rács és keret:** a táblázat maga a rács, a sarka szögletes; a doboz kerete és a kijelölés teljesen kívül áll, csak a külső íve kerek.
- **Fejléc:** tömör háttérszín, rács nélküli táblán sincs varrat. A hibás (`#VALUE!`) és a színes szövegű cella nem színezi a rácsvonalakat.
- **Vastag egyedi keret:** a sor magassága a vonallal nő, a szöveg nem csúszik el.
- **CSV-táblázat:** az oszlopszélesség a doboz betűméretéből számol, a rövid mezők nem rövidülnek.
- **Görgetés:** a görgetett táblázat a görgetési helyzetét levált (újrarajzolt) doboznál sem veszíti el.
- **Átméretezés húzással:** az oszlop- és sorhúzásnál (a legszélső is) a doboz széle húzás közben is a rács szélén marad, nem jelennek meg görgetősávok. A sor magassága a sorszám alsó szélén fogható meg.
- **Sor / oszlop fogó:** a fejléc két szélén „◦” jel; visszahúzáskor csak az üres sorok és oszlopok törlődnek, tartalmasat nem töröl.
- **Legkisebb cella:** az oszlop legalább 2 betű széles, a sor legalább 24 px magas; a ki nem férő tartalom „…”-tal rövidül, a nagyon összehúzott cella sem tűnik üresnek (a régi, keskenyebbre mentett oszlop is).
- **Visszavonás:** a fejléc Visszavonás / Újra gombja és a Cmd + Z / Cmd + Shift + Z táblázat szerkesztése közben a táblázat lépéseire hat.
- **„Tartalom a dobozhoz” táblázat:** szerkesztés közben a nagyítás rögzül, a doboz élőben a táblázattal nő és zsugorodik (a betűméret nem változik, a fogott él a mutató alatt marad, kilépéskor nincs ugrás); kívülről jött változásnál is a nagyítás marad (a 2026-12-08-i „a szélesség marad” szabály helyett). A sorszámok a soraik mellett állnak.
- **Aláhúzás:** a cellaszöveg aláhúzása a nyugalmi képen és a szerkesztőben ugyanott, a betűszárakat nem kerüli ki.
- **Képletírás:** „=” után kijelölt tartományból Enterre `=SUM(…)` lesz; a hiányzó záró zárójel magától a végére kerül, függvénynév után kijelöléskor a nyitó is. Nyíllal is lehet hivatkozni (Shift + nyíl: tartomány, F2 vált a kurzormozgatásra).
- **Meglévő képlet egérrel:** dupla kattintással megnyitott képletben az egérrel kijelölt cellák a kurzornál álló (a végén: az utolsó) hivatkozást cserélik, a szerkesztés nem zárul le.
- **Cellás helyi menü:** szerkesztés közben jobb kattintás a cellán, sor- vagy oszlopfejlécen: kivágás / másolás / beillesztés, tartalom törlése, visszavonás; cellaszín, betűszín, félkövér, dőlt, aláhúzott, áthúzott; igazítás, számformátum, tizedesjegyek, Σ, formázás törlése; keret (szín, hová, vastagság, stílus – a vastagság a meglévő keretet is átállítja); sor és oszlop beszúrása, törlése.
- **MakeSnapshoot:** a cellás menü gombja a kijelölt képletek helyére a mostani értéküket teszi (a cella „rögzített” jelet kap, a súgója mutatja az eredeti képletet); visszavonható.
- **Tartomány műveletben:** „=” után kijelölt tartomány és utána művelet (`=A1:D4-1000`) elfogadáskor összeg lesz: `=SUM(A1:D4)-1000`.

## 2026-12-18 – Felugró panelek, Files panel, lapszám, képpéldányok

- **Felugró panelek:** minden panel bal felső sarkában X bezáró gomb; a panelen kívülre kattintás is bezár; a „Mégse” gombok megszűntek; a háttér egységesen sötétül. A panelek a tartalmukhoz méreteződnek.
- **Fókuszkeret:** egységes, legfeljebb 2 px vastag, élénk színű, és nem lóg rá más elemre.
- **Fájltörlés megerősítése:** a végleges („a lomtárba kerül”) gomb piros; az Enter az első gombot nyomja meg, a Tab a következőre lép.
- **Files (a korábbi „Új fájl létrehozása”):** a Létrehozás mellett **Beillesztés** gomb: a listában kijelölt fájl, weboldal vagy munkalap (linkként) kerül a vászonra. Más projekt fájlja is beilleszthető (másolatként, foglalt névnél számozva). A hosszú fájlnév az alsó sorban középen rövidül, az ablak nem ugrál. A szűrőmezőben az Esc lépcsőzetes: törlés, fókusz elvétele, bezárás.
- **Lapszám a fájlböngészőben:** a sor végén `[n]`, ha a fájl vagy weboldal több lapon szerepel a projektben (a rejtett lapokkal együtt), `⌀`, ha egyiken sem (a ☒ helyett). A lapon már szereplő, újra fel nem tehető fájl sora halvány. A munkalapok `.thnode` kiterjesztéssel látszanak.
- **Képek több példányban:** a kép (bitmap és SVG) klónozható és többször is a lapra tehető; a „Csak a doboz” törlés csak az adott példányt veszi le.
- **Rácshoz igazítás** klónozáskor, másoláskor és beillesztéskor is.
- **Vászon helyi menüje:** Objektum, Files, Táblázat az első sorban; a Középre állítás és a Dobozok rendezése új sorban. A rendezés kijelölés nélkül az egész lapot, kijelöléssel csak a kijelölt dobozokat rendezi.
- **Új táblázat:** tömör ablak, felül a „Másolat fájlból”, alatta a sor- és oszlopléptető; a legutóbbi méretet megjegyzi.
- **Tulajdonságok:** a Publikus kapcsoló az utolsó szakaszba, a Link másolása fölé került.

## 2026-12-18 – Füzetlap és dobozszöveg Safariban

- **Füzetlap:** az egyenközű jegyzet (.txt, kód, nyers .md) sorköze és vonaltávolsága egész képpont; Safariban a szöveg nem csúszik el a vonalaktól.
- **Doboz szövege:** a sor eleji és a szavak közti több szóköz a rajzon is megmarad. Safariban a középre / jobbra zárt és a sorkizárt (pl. NAGYBETŰS) szöveg szerkesztéskor nem ugrik el.
- **Formázott .md Safariban:** a görgetett doboz szerkesztésbe lépéskor a helyén marad.

## 2026-12-17 – Disable Wrap kapcsoló, helyi menük, fájlböngésző

- **Disable Wrap:** a .txt, a .md és a kódfájlok dobozán (a .md-n formázott és Nyers nézetben is) kikapcsolható a sortördelés, alapból tördel. Bekapcsolva a hosszú sorok egy sorban maradnak, a doboz vízszintes görgetősávot is kap; a kurzor és a kijelölés oldalra is görget. Helyi menü (a sorkizárás mellett), Tulajdonságok, `/tördelésnélkül` parancs, MCP: `no_wrap`.
- **Ceruza gomb = szerkesztés külön ablakban:** a .txt, .md, kód- és CSV-doboz helyi menüjében a ceruza a külön szerkesztőablakot nyitja.
- **Konténer: „Szöveg háttérbe”:** a konténer szövege alapból körbefolyja a benne lévő dobozokat; a gomb (alapból kikapcsolva) a szöveget a dobozok mögé teszi.
- **Sima doboz:** a Példány gomb a legalsó sor második gombja; a NAGYBETŰS kapcsoló félkövérré is teszi a szöveget.
- **A helyi menü bezárul,** ha a gombokon kívül kattintasz, a menü gombjai közti üres helyen is.
- **Lapok közti léptetés a fejlécben nem körbefutó:** a főlap az első, onnan csak előre, az utolsó lapról csak vissza lehet lépni; egy lapnál nincs nyíl.
- **Fájlböngésző:** a sor végén ☒ jelzi, ha a fájl nincs a megnyitott munkalapon; a kijelölt fájl neve nem ismétlődik az alsó sorban; a Törlés gomb balra került; a Projekt / Közös könyvtár, a szűrő és az Új mappa egy sorban áll, alatta az útvonal. Beillesztéskor másik munkalap is választható: link doboz lesz belőle.
- **Nagy CSV:** a doboz a táblázat méretéhez igazodik (nem marad üres sáv), a nyugalmi kép oszlopai az élő nézetéivel egyeznek.
- **Füzetlap Safariban:** szerkesztés közben a vonalak nem vastagodnak sávvá.
- **Szöveg- és kódfájlok szerkesztése:** a sorok a 13-astól eltérő betűméreteken (pl. az új dobozok 20-as betűjén) sem mozdulnak el szerkesztéskor.
- **A tabulátor négy oszlop** a szöveg- és kódfájlok dobozában, minden állapotban.

## 2026-12-17 – Helyi menük egységes rendje, főlap a fejlécben

- **A helyi menük sorai minden dobozon ugyanazt a rendet követik:** 1. megjegyzés, név, ShowName; 2. a tartalom formázása; 3. szín, keret, forma, animáció, kiemelés; 4. az adott doboz saját műveletei; 5. Tulajdonságok és Törlés. A sima doboz ceruza gombja megszűnt (szerkesztés: dupla kattintás).
- **Sorkizárás:** a sima dobozon ugyanaz az ikon és kiemelés, mint a .md dobozon.
- **Kicsinyítés:** a teljes nézetnél valamivel távolabb lehet menni (a 75%-áig, korábban 90%).
- **A szerkesztő fejlécében a főlap neve is látszik,** ⦿ jellel, mint az oldaltérképen.
- **Fájlböngésző:** az „a lapon” jelzés mutatja, mi van már rajta a megnyitott munkalapon.
- **A vászonpanel Esc-re is bezárul;** a Chat gomb a Log elé került.

## 2026-12-17 – Markdown csak a .md fájldobozban, új .md szerkesztő

- **A sima doboz szövege sima szöveg:** pontosan az látszik, amit beírsz; a sortörések, a behúzás és a szóközök megmaradnak, a `#`, `**` és `-` jelek nem formáznak. Ugyanígy a lap leírása, a Log és a buboréksúgó. A régi dobozokban lévő jelek nyersen látszanak.
- **Megszűnt** a sima doboz GitHub-nézete és külön ablaka. A „Markdown forrásnézetben” kapcsoló csak a .md fájlokra hat.
- **A .md doboz a formázott nézetben szerkeszthető:** a szöveg a helyén marad, a Markdown jelei gépelés közben sem látszanak. Enter: új bekezdés, listában új elem (üres elemen a lista vége), táblázatban új sor; Shift + Enter: sortörés. A több egymás utáni szóköz megmarad. A kurzor oda kerül, ahová duplán kattintottál.
- **Nyers nézet:** a .md doboz helyi menüjében (és a `/nyersnézet` paranccsal) dobozonként a színezett forrás látszik és szerkeszthető; MCP: `raw_markdown`.
- **Szövegfájl szerkesztése visszavonható:** szerkesztés közben lépésenként, a befejezése után egyetlen lépésben.
- **Új fájl** létrehozásakor a doboz azonnal írható.
- **Új dobozok betűmérete 20,** a fájl-, táblázat- és grafikondobozoké is.
- **NAGYBETŰS** a .txt, .md és kódfájl dobozán nincs többé.
- **A sima doboz nem görgethető:** ha nem fér ki minden sora, az utolsó látható sor helyén ••• áll.
- **Tallózás:** a kijelölt fájl a „Törlés” gombbal a lomtárba helyezhető.
- **Megszűnt** az Alt lenyomására megjelenő átméretezés; a kijelölt doboz a sarkainál fogva méretezhető.
- **A fájldobozok kijelöléskor nem villannak,** a szövegük és a görgetősávjuk kijelölve, szerkesztve és nyugalomban egyezik.
- **MCP:** a dobozok szövege sima szöveg, Markdown nélkül.

## 2026-12-17 – Új paletták, vászonpanel bezárása

- **Fakó pasztell:** új, deszaturált paletta az alaptémában, 4 meleg szürkével, 10 halvány és 10 tompa színnel.
- **Blueprint:** a palettája 24 színű lett (4 szürke, 10 pasztell és 10 mély tervrajzszín), a színskála sorrendjében.
- **A vászonpanel és a Megjelenés ablak a vászonra kattintva bezárul.**

## 2026-12-17 – Egységes színkezelés, új paletták

- **Színválasztó:** az első gomb egy vászon ikon a munkalap színével – az így színezett doboz a háttér átállításakor is a vászonnal egyezik. Az „Alapértelmezett szín” gomb megszűnt. Szabad szövegnél, vonalnál és csomópontnál az első gomb az **Automatikus szín**, amely a vászonhoz igazodva olvasható.
- **Keret nélkül:** a színválasztó ilyenkor a szöveg színét állítja, a háttér nem jön vissza tőle. A gomb újbóli megnyomására a háttér a korábbi színével tér vissza, rajta a betűszín újra automatikus. A `/szín` parancs ugyanígy működik.
- **Az alaptémának két új palettája van** a régi kilenc helyett: **Pasztell** (halvány és élénk színek) és **Mély tónusok** (élénk és mély színek), egyenként 4 szürkével és 20 színnel, a színskála sorrendjében. A megszűnt palettát használó lapok a Pasztellel nyílnak meg.
- **A munkalap háttere külön vászonszínekből választható;** az alaptémában négy van: Semleges, Meleg papír, Hűvös kék, Zsálya. Egyéni #hexa szín továbbra is megadható.
- **Blueprint:** a betűszín a doboz színének sötétebb vagy világosabb árnyalata.
- **Egy munkalapon egy fájl csak egyszer szerepelhet:** a fájldoboz nem klónozható, nem készül belőle példánymásolat, és nem illeszthető be olyan lapra, amelyen már rajta van. Kivágva áthelyezhető, másik lapra másolható. Az MCP `place_file` a meglévő dobozt adja vissza.
- **MCP:** új színnevek (`azure`, `magenta`, `grass`, `rose`, `peach`, `lavender`…), a `sheet.background` a téma vászonszíneinek nevét várja.

## 2026-12-17 – Szerkesztő: Tulajdonságok panel, új fájl, automatikus betűszín

- **Tulajdonságok panel minden objektumhoz,** a helyi menü legalsó sorának első gombjával: azonosító, fájlnév, hely, méret és a többi adat. Ide kerültek a címkék, a link létrehozása és törlése, a Publikus kapcsoló, a link másolása, a betűszín és a keret vastagsága; a helyi menüből ezek eltűntek.
- **Automatikus betűszín:** a szöveg a dobozhoz illő, jól olvasható színnel jelenik meg, a fájldobozokon és grafikonokon is. A Tulajdonságok panelen beírt #hexa kód felülírja, és pontosan úgy látszik, ahogy megadtad. Új doboz már nem örökli az előző betűszínét.
- **Új fájl létrehozása a vászon helyi menüjéből** (vagy `/újfájl`): mappa választása a projektben, név és formátum (txt, md, csv, xml, json, js, mjs, swift, html, css, sh); a doboza a vásznon jelenik meg.
- **Log létrehozása a Tulajdonságok panelről:** típus, cím és leírás után a bejegyzés a projekt Logjába kerül, a dobozra vagy vonalra mutató hivatkozással.
- **File letöltése** a Tulajdonságok panel legalsó sorában, minden fájldoboznál.
- **A fájlnév a képek és a hangok doboza fölött alapból nem látszik,** a többi fájlnál igen; a helyi menü ShowName gombja kapcsolja.
- **Egységes fájlböngésző** a beillesztéshez, a táblázat forrásához, a linkhez és az új fájlhoz: kattintható útvonal, szűrés, billentyűk, új mappa. Egy kattintás kijelöl, a dupla kattintás vagy a gomb választ. A lomtár innen kikerült, az oldaltérképen érhető el.
- **Vászonpanel:** egységes háttér, csoportokba rendezett, azonos méretű gombok, és a Log mellett új **Chat** gomb.
- **A kép- és fájldobozok kerete kétszer vastagabb** (alapból továbbra is ki van kapcsolva).
- **Helyi menü:** elöl a szerkesztés, a megjegyzés, a név és a fájlnév mutatása; a színválasztó a sora első gombja; a szövegfájloknál a „keret nélkül” és a „kiemelés” is közvetlenül elérhető.
- **A vászon helyi menüje:** a Ping külön áll; az Új munkalap és az Új mappa a vászonpanelre került; „A mappa fájljai a vászonra” gomb megszűnt (a `/fájlok` parancs megmaradt).
- **Új parancsok a keresőben:** `/tulajdonságok`, `/újfájl`, `/fájlnév`, `/keretvastagság`, és `/szövegszín auto`.
- **MCP:** `show_name`, `frame`, `frame_width` mező, és `text_color: "auto"`.

## 2026-12-16 – Szerkesztő: vágólap, egységes feliratszerkesztés, ping

- **Másolás, kivágás, beillesztés a szokásos billentyűkkel** (macOS: Command, máshol: Ctrl + C / X / V) kijelölt dobozra, képre, önálló (sehova nem kötött) vonalra és csoportra; másik munkalapra is beilleszthető. Szöveg írása közben a szövegre vonatkozik.
- **A klónozott, másolt és beillesztett objektum nem nyílik szerkesztésre,** csak ki van jelölve.
- **Új vonalnál és csomópontnál nem jelenik meg szövegmező és kurzor:** a felirat az első leütött betűvel nyílik meg.
- **A dobozon kívüli szövegek egyformán szerkeszthetők** (doboz neve, fájlnév, megjegyzés, vonal és csomópont felirata): sima szöveg, a vászontól elütő színű szaggatott keretben. Enter és Esc is befejezi az írást, a beírt szöveg megmarad.
- **A doboz szövegének margója nagyobb:** a szélesség, illetve a magasság 8%-a (eddig 5%).
- **Keret nélküli doboz:** a szöveg margója minden oldalon 12 egység (eddig 1).
- **Paralelogramma:** feleakkora dőlés, szélesebb hely a szövegnek; az átméretező fogók a tényleges sarkain állnak.
- **Fél kapszula:** a szöveg az egyenes oldaltól ugyanolyan messze van, mint fent és lent.
- **A ping kerete mindig teljes egészében, minden fölött látszik.**
- **Új doboz írás közben soronként nő;** az üres új doboz nem tűnik el, és nem viszi magával a vonalakat (az 1.101 hibája).
- **A helyi menü háttere a gombsorok alakját követi,** nem téglalap. A vászon menüje ugyanolyan méretű gombokból áll, és ugyanúgy a mutatónál nyílik, mint az objektumoké.

## 2026-12-16 – Szerkesztő: helyi menü, sarokfogók, vonalvég, példányok

- **Vonal húzása dobozra fordítva működik:** a Ctrl / Command nélkül a vonalvég a dobozon belül bárhová köthető, a billentyűt nyomva tartva a doboz széléhez igazodik.
- **Helyi menü:** egy sorban legfeljebb 6 gomb, a gombok mögött tömör háttér; a példány gombjai az utolsó sorban vannak.
- **A kijelölt doboz mind a négy sarkánál átméretezhető,** ha az egér a sarokhoz ér; a fogó korong alakú.
- **Új doboz írás közben lefelé nő,** így a sorai görgetés nélkül látszanak. Meglévő doboz mérete nem változik.
- **A doboz szövegének margója arányos:** a szélesség, illetve a magasság 5%-a.
- **Példányok:** a név után `[összes/sorszám]` áll (pl. `[10/9]`), és példány készítésekor (Shift + Alt + húzás) más a kurzor, mint sima másoláskor.
- **Esc befejezi az írást** a vonal, a csomópont és a többi objektum feliratánál is; a beírt szöveg megmarad.
- **Távoli nézetben a feliratos vonal folytonos,** nem marad rés a nem látszó felirat helyén.
- **Lapléptető:** a listában rejtett főlapon is megjelenik az előző / következő lap gombja.

## 2026-12-16 – Élő `.web` doboz: gyors nagyítás Chrome-ban, megállások nélkül Safariban

- **Nagyítás és kicsinyítés közben Chrome-ban is színes keret áll az élő weboldal helyén,** mint Safariban; a vászon megállása után rögtön visszajön az oldal.
- **Safariban pásztázáskor is keret áll az élő oldalak helyén, ha valamelyiken éppen más dolgozik.**
- **Safariban élő weboldal mellett a lap jóval kevesebb memóriát használ,** így pásztázáskor és jobb kattintáskor nem áll meg másodpercekre.

## 2026-12-16 – A `.web` doboz képe magától elkészül

- **Új `.web` doboznak és átméretezés után a háttérben magától készül kép** a bélyegképhez és az oldaltérképhez, tétlen pillanatban. Görgetés és az oldal tartalmának változása után nem – ilyenkor a fényképezőgép gomb frissíti.
- **Hűbb kép:** nincs többé szürke keret, széttördelt felirat és felesleges görgetősáv. A korábban készült képek a fényképezőgép gombbal vagy átméretezéskor újulnak meg.

## 2026-12-16 – Élő `.web` doboz: folyamatos nagyítás és pásztázás Safariban

- **Nagyítás és kicsinyítés közben az élő weboldal helyén az oldal háttérszínével kitöltött keret áll** (Safari), nem kép. Amikor a vászon megáll, rögtön visszajön az élő oldal – bármilyen nagyításon használható.
- **Pásztázás és nagyítás közben minden élő oldal megáll,** az is, amelyiket éppen használod; utána onnan folytatja.
- **Az élő oldal egyszer töltődik be,** és betöltve marad, amíg a lap nyitva van – LowPerformance módban és sok doboznál is. Képre csak a módváltó gomb vált.
- **Az élő oldalról egyelőre nem készül magától kép:** új `.web` doboz bélyegképéhez a fényképezőgép gomb kell.

## 2026-12-16 – Élő `.web` doboz: simább vászon közös munkánál

- **Kicsinyítés élő weboldal használata után (Safari):** a kijelölés megszüntetése után a zoom azonnal a doboz meglévő képével megy, nem az élő oldallal. A kép zoom közben korábbi állapotot is mutathat; utána az élő oldal jön vissza.
- **Amíg más dolgozik egy élő weboldalon, a nézők Safarija nem készít róla folyamatosan képet** – csak egyszer, az elengedés után.
- **Más görgetése az élő weboldalon megvárja a saját pásztázás, nagyítás vagy húzás végét,** utána az oldal rögtön a másik utolsó helyére áll.

## 2026-12-16 – A weboldalak engedélye projektenként, biztonsági javítások

- **Egy projekt, egy beállítás:** hogy a projekt `.web` oldalai mit tehetnek, azt az Admin egyszer állítja be az egész projektnek (Admin → Projekt engedélyek, vagy a projekt beállításai). Minden mostani és későbbi oldalra érvényes, az AI által készítettekre is.
- **Három gyorsgomb:** letiltva, belső (JavaScript, űrlap, párbeszédablak), minden. A **Részletes beállítás** alatt tíz engedély külön is választható: JavaScript, űrlap, párbeszédablak, új lap, letöltés, teljes képernyő, és négyféle külső elérés (betű, stílus, kép; szkript, pl. Tailwind; adat; beágyazott oldal).
- **Teendő frissítés után:** az oldalankénti jóváhagyás megszűnt, a korábban egyenként jóváhagyott oldalak JavaScriptje addig nem fut, amíg az Admin a projektet be nem állítja. Az 1.96-ban egész projektnek adott engedély megmarad.
- **Saját betű, JavaScript-modul és letöltés** a `.web` mappából az elkülönített oldalon is működik.
- **Rosszindulatú szöveg, kód vagy link nem akaszthatja meg a szervert;** a `.web` doboz képébe más projekt képe nem kerülhet. Egy dokumentumban legfeljebb kb. 1 MB kód színeződik.
- **`SECURITY.md`:** a weboldal-engedélyek pontos kockázata, biztonsági átvizsgálás és ellenőrzőlista az éles szerverhez.

## 2026-12-15 – Élő `.web` doboz közös használata, projektenkénti JavaScript-engedély

- **Élő `.web` doboz közös használata prezentáció nélkül is:** aki a dobozt fogja, annak kattintásai, gépelése, billentyűi és az oldal görgetése (a belső listáké is) a lapot néző többieknél is megjelennek. A később érkező ugyanarra az állapotra áll be; ha ez nem lehetséges pontosan, „Nem teljes állapot” jelzés látszik.
- **A begépelt szöveget mindenki látja, aki a lapot megnyitotta – publikus projektben a vendég is.** A jelszó, a bankkártya-mező, az egyszeri kód és a `data-tn-private` jelű mező nem megy át; adatot csak annak az oldala küld, aki a dobozt fogja.
- **Dobozonként kapcsolható:** „Közös használat” gomb, `/közöshasználat be | ki | alap` parancs, MCP: `web_sharing`. Kikapcsolva mindenkinek saját állapota van. Külső szkriptet használó oldalnál alapból ki van kapcsolva. Közös doboznál az Újratöltés mindenkinél elölről indítja az oldalt.
- **JavaScript engedélyezése egész projektnek:** az Admin → Projekt engedélyek alatt és a projekt beállításainál; az ilyen projektben nem kell oldalanként jóváhagyni. A listában egyszerre öt projekt látszik, a többi görgethető, a jóváhagyásra várók elöl.
- **Importált projektcsomag nem hozhat magával csak Admin által adható engedélyt** (szerveres raszterezés, JavaScript).

## 2026-12-15 – Kevesebb beakadás közös munkánál, hosszabb filcrajz, egyszerűbb fejléc

- **Struktúra-konténert (`.json`) tartalmazó lapon a mentés és a többiek változása is gyors:** csak az érintett dobozok frissülnek, nem az egész lap. A konténer nem épül újra a régi szövegből, amíg az új töltődik – eddig így a másik felhasználó módosítása elveszhetett.
- **A `.web` oldalon belüli munka tevékenységnek számít:** kattintás és gépelés közben nem indul automatikus képkészítés, és a dobozt nem vehetik el tétlenség miatt.
- **Más oldalváltása vagy frissítése egy `.web` dobozban megvárja, amíg befejezed a húzást, pásztázást vagy nagyítást.**
- **Tétlen felhasználó által fogott doboz nem akasztja meg a konténer húzását:** a mozgatás átveszi a foglalást. Ha más fogja a dobozt, üzenet mondja meg, ki fogja és mikor vehető át.
- **Filctoll:** a rajz 3 helyett 10 másodpercig folytatható, az új vonás csak ezután törli az előzőt.
- **Fejléc:** az előző / következő lap gomb balra, az útvonal mellé került; a „Vissza az előző oldalra” gomb megszűnt a szerkesztőből.

## 2026-12-15 – Fotók a bélyegképeken

- **A lapok bélyegképén újra látszanak a fotók** – a JPEG képdobozok helye üres volt. Ugyanez javult a közösségi megosztás képén, az AI-nak adott lapképen és az exportcsomag rajzain. Az 1,5 MB-nál nagyobb fotók is megjelennek, kisebb változatban. A régi bélyegképek a frissítés után maguktól újrakészülnek.
- **Sok fotós lap bélyegképe gyorsabban készül:** minden képből a látszó mérethez illő, kicsinyített változat kerül bele (67 fotós lapon az átalakítás kb. 1 helyett 0,2 másodperc).

## 2026-12-15 – Gyorsabb csoportos húzás

- **Sok kijelölt doboz húzása Safariban többszörösére gyorsult** (1000 dobozos lapon 73 doboz: 19 → 51–54, 266 doboz: 8 → 45–48 képkocka másodpercenként), és hamarabb indul.
- **Lassú csoportos húzásnál a szerkesztő magától egyszerűsít:** legalább 8 doboznál, ha a húzás akadozik, a csoport egyszerűsített képe mozog (szöveg helyett csíkok, a kilógó vonalak egyenesek); elengedéskor visszaáll a teljes rajz. Kapcsoló: `?tnPerf={"dragGhost":false}`.
- **Nagy csoport húzásakor a belső vonalak felirata is együtt mozog a vonallal** – eddig elengedésig a helyén maradhatott.
- **Safariban egy doboz húzása is hamarabb indul** közvetlenül kicsinyítés után, és az egyszerű dobozé közeli nézetben is.

## 2026-12-15 – Távolról a szöveg helyén vonalak

- **Kis nagyításon a szöveg helyén soronként egy halvány vonal látszik**, mint a bélyegképeken – eddig a helye üres volt. A doboz szövege, a doboznév, a megjegyzés és a képfelirat is vonalat kap 36% alatt (a nagy betűs szöveg 18% alatt); közelebb nagyítva a szöveg visszajön. Kapcsoló: `?tnPerf={"textLines":false}`.

## 2026-12-14 – Simább kicsinyítés: részletességi szintek, animált vonalak saját rétegben

- **Részletességi szintek:** kis nagyításon (36% alatt) a szöveg, a doboznév, a megjegyzés, a vonalfelirat, a fájlnév, az árnyék és a díszítés nem rajzolódik (18% alatt a nagy betűs szöveg sem); kicsinyítés közben Safariban már 60%-tól az egyszerűsített rajz fut, a teljes rajz nyugalomban jön vissza. A saját kijelölésű doboz mindig teljes. Képek nélküli lapon is simább a kicsinyítés.
- **Animált vonalak Safariban:** a futó pötty és a mozgó szaggatás saját rétegben fut, a dobozok fölött – a lépései nem festik újra a lapot (1000 dobozos lapon a pásztázás akadása a negyedére esett). Csak ha a lapon az animált vonalak legfeljebb 10%-ot tesznek ki.

## 2026-12-14 – Képek méretszintekben, legkisebb nagyítás, zárolt konténer megszűnt

- **A vászon képei méretszinteket kapnak**: a szerver minden képhez (JPEG, PNG, WebP, HEIC, TIFF, BMP) a háttérben kisebb változatokat készít (64 … 4096 képpont, alap JPEG, átlátszó képből PNG), és a szerkesztő a nagyítás szerint a legkisebb elégségeset kéri – Safari így kicsinyítéskor sokkal kevesebb képpontot bont ki. A legtávolabbi nézetben a kép helyén az átlagszíne látszik. Az eredeti fájl érintetlen (letöltés, vágólap, export). Új futásidejű eszköz: **libvips** (Fedora: `vips-tools`) – az `install.sh` telepíti, az `update.sh` pótolja; macOS-en nélküle a beépített `sips` dolgozik.
- **A legkisebb nagyítás** a teljes nézet (minden objektum látszik) 90%-a; korábban annak negyede, de legalább 25%.
- **Nagyítás után a bal gombos mozdulat (kijelölés, dobozhúzás) sem akad meg**: a lenyomás nem festi újra azonnal a vásznat, az újrafestés a mozdulat végét kivárja.
- **A zárolt konténer („Tartalom rögzítése”) megszűnt**: a gomb, a tiltások és az MCP `locked` mezője kikerült; a régi lapok gond nélkül megnyílnak.
- A szerveren rajzolt lapok JPEG képei is a gyorsabban rajzolható, alap JPEG változatot kapják.

## 2026-12-14 – Simább pásztázás és nagyítás képes lapon (Safari)

- **Nagyítás után azonnal lehet pásztázni**: a jobb gomb lenyomása már nem festi újra azonnal a vásznat az új nagyításon (ez akasztotta meg a pásztázás indulását), az újrafestés a mozdulat utáni szünetre marad.
- **A vászon progresszív JPEG képei alap JPEG változatként érkeznek**: a szerver a `jpegtran` programmal veszteségmentesen átalakítja őket (a kép bitre azonos, az eredeti fájl érintetlen – letöltéskor, vágólapra és exportnál az megy), mert Safari a progresszív képet minden újrafestésnél lassan bontja ki. A képes lapok kicsinyítésének akadása ettől 30–40%-kal rövidebb. A változatok az adatmappa `.display-images` mappájában tárolódnak.
- **Új futásidejű eszköz a szerveren: `jpegtran`** (Fedora: `libjpeg-turbo-utils`; MacPorts: `libjpeg-turbo`; Homebrew: `jpeg-turbo`). Az `install.sh` telepíti, a már működő Fedora szerveren az `update.sh` a frissítéskor pótolja; ha nincs meg, a szerver az eredeti képet adja.

## 2026-12-14 – Egységes kijelölés, csomópont-méretek és -szín, vonalhidak, Minimalist téma megszűnt

- **Egyféle kijelölés-jelzés minden dobozon**: a kijelölt doboz kerete vastagabb és a vászontól elütő színű (keret nélküli dobozon, képen, .web dobozon is megjelenik); a más felhasználó kijelölése ugyanilyen, csak az ő színével – az izzó, pulzáló keret megszűnt. A kijelölt vonalat sáv jelzi a vonal alatt, amely nem kerül doboz fölé.
- **A kijelölő téglalap húzás közben már a végleges kijelölés képét mutatja** (a dobozok kijelölt kerete, a vonalak sávja).
- **A (zárolt) konténer kerete ugyanolyan vastag, mint a sima dobozé**, kijelölve is.
- **A húzott konténer félig átlátszó, amíg egy alatta lévő dobozt befogna**, így látszik, mit fog be.
- **Csomópont**: három mérete 10 / 20 / 30 (a legkisebb a korábbi kétszerese; a régi, kisebb csomópont megnyitáskor 10 lesz), a színe a helyi menüből is állítható, és a jobb kattintás a csomópont fölött a csomópont menüjét nyitja (nem a belé futó vonalét). MCP-vel a címkéi (`tags`) is állíthatók.
- **Circuit és derékszögű vonal hídja (kapu) a vonal vastagságával arányos**: vastag vonalon nagyobb ív. Szaggatott vonalon a híd sima vonalú, omega alakú (ív, két végén kifelé álló talppal), pontozott vonalon sima ív, két végén egy-egy ponttal – a letölthető képen is.
- **A Minimalist téma megszűnt**: öt palettája (Kő, Fjord, Pasztell, Föld, Grafit) a ThinkDefault téma 5–9. palettája lett; a régi Minimalist lap megnyitáskor az alaptémát és a palettája megfelelőjét kapja.

## 2026-12-14 – Átlátszó doboz takarás nélkül, ⌘ a Macen, Android ceruza, Admin-jelvény

- **Az átlátszó vagy áttetsző doboz (WhiteBoard, Liquid Glass) nem takarja el a mögötte futó vonalat**: ami mögötte van, átlátszik rajta – a korábbi takaró maszk megszűnt, a szerkesztő gyorsabb (a lap képe is így készül).
- **Macen a ⌘ (Cmd) veszi át a vásznon a Ctrl szerepét**: ⌘ + húzás vonalat húz, és a szabad helyre kötés, az érintő kijelölés és a vonal kettévágása is ⌘-mal megy (a Ctrl + kattintás a Macen jobb kattintás). A többi rendszeren marad a Ctrl.
- **Android tableten a ceruzával a lézer és a filc folyamatosan rajzol** (eddig az első pont után megszakadt).
- **Az Admin gomb jelvénye a böngésző többi nyitott lapján is frissül**, amikor az Admin oldalt megnyitják.
- **Safariban a más felhasználó kijelölésének kerete pásztázás vagy dobozmozgatás után is teljes** (eddig néha csak a fele látszott).

## 2026-12-14 – Vonalak rétegrendje, konténer-befogás, automatikus közös törzs

- **WhiteBoard és Liquid Glass témában a konténer alatt futó vonal nem látszik át a konténeren** (eddig úgy tűnt, mintha a konténer fölött futna); a lap képe is így készül.
- **A doboz belsejébe (horgonyra vagy szabad helyre) kötött vonal a saját doboza fölött fut**, de a később következő dobozok, konténerek alatt – nem kerül minden doboz fölé.
- **A dobozokra húzott nagyobb doboz befogja őket**: akkor is a tartalma lesznek, ha a konténert húzzuk a dobozra (nem csak a kis dobozt a nagyra), és a nagyobb dobozban még nincs semmi.
- **MCP: az AI által egymásra tett dobozok egymásba kerülnek** – a nagyobb dobozra tett kisebb doboz annak tartalma lesz, és a meglévő dobozok fölé tett nagyobb doboz is befogja őket (a válasz `contained` mezője jelzi).
- **A közös törzs magától bekapcsol, ha egy dobozból 10-nél több vonal indul**, a lap méretétől függetlenül (eddig csak 200 vonalnál nagyobb lapon).

## 2026-12-14 – Circuit vonal szűk résben hurok nélkül

- **Egymással szemben álló dobozok szűk résében a Circuit vonal nem vet hurkot** és nem kerül a doboz mellett: egyenes, vagy ha a két doboz közepe kissé eltér, egy kis Z-ugrással megy át. A már tárolt hurkos vonal a doboz megmozdításakor vagy a `/újravezetés` paranccsal javul.

## 2026-12-14 – Admin oldal fülekre bontva, Profilom, automatikus Google-profilkép, vonalrétegek

- **Az Admin (Beállítások) oldal fülekre bontva**: Teendők, Felhasználók, Hozzáférések, Projekt engedélyek, Törölt projektek; egyszerre egy látszik, a füleken jelvény mutatja a teendőket. A régi címek (pl. `/admin#project-permissions`) a megfelelő fület nyitják, a választott fül újratöltés és mentés után is marad.
- **Admin: Felhasználók** – soronként a jelenlét is (jelen van-e és hol, projekten kívül mióta, mikor volt utoljára; élőben frissül), a külön Jelenlévők szekció megszűnt. A Google-profilkép keret nélkül, az ikonokkal egyező méretben látszik.
- **Admin: Hozzáférések** – a megtekintés és belépés beállítása, az AI-hozzáférés (MCP) és a hozzáférési kérelmek egy fülön.
- **Admin: Projekt engedélyek** – a szerveres raszterezés és a .web oldalak JavaScript-jóváhagyása egy helyen: projektenként egy sor a Raszterezés gombbal, alatta a jóváhagyásra váró oldalak soronként. Az Admin piros jelvénye az oldal megnyitásakor olvasott lesz; csak az azóta érkezett kérelmek számítanak.
- **Admin: a „Mappa- és fájlnevek ASCII-ra” szekció megszűnt**: minden új vagy átnevezett név magától ASCII.
- **A Google-fiókhoz kötött felhasználó avatarja magától a Google-profilképe** (új felhasználó, összekötés, belépés – akkor is, ha korábban ikont kapott); csak az marad ikonnal, aki a kép helyett ikont választott.
- **Fiókom: „Profilom”** – az avatar és szín, a megjeleníthető név és a Google-fiók egy gombbal nyíló ablakban. **Az olvasatlan Log-bejegyzés, a „neked szól” és az olvasatlan említés számlálója gomb**: megnyomva a csoport minden projektben olvasott lesz.
- **A többiek mutatója mellett az avatar a nyíl alá került** (pár képponttal balra).
- **Sötét módban a kiemelt gombok felirata sötét**, jól olvasható.
- **A doboz belsejébe, rögzített helyre mutató (horgonyos) vonal saját rétegben fut**, minden nem Kiemelt doboz és a többi vonal fölött (a vászonról induló is; a szerveres kép ugyanígy).
- **A csomópont a vonalai fölött, a dobozok alatt áll**, és a belé futó vonal helyett mindig a csomópont fogható meg (távoli nézetben is legalább 14 képpontos területen).
- **A Circuit vonal túl közeli dobozok között egyenes**, nem vet hurkot.

## 2026-12-14 – Közös szerkesztés: kijelölő téglalap a többieknél, rövidebb foglalási üzenetek

- **A kijelölő téglalap a többieknél is látszik** a felhasználó színével, ugyanúgy, mint a saját szerkesztőben (érintő módban szaggatott), ha a mutatómegosztás be van kapcsolva.
- **A csak vonalakból álló többes kijelölés húzása** is élőben látszik a többieknél (eddig csak egy vonalnál vagy dobozzal együtt).
- **A foglalási üzenetek** („… már kijelölte ezt a dobozt”, „… átvette a dobozt”) kiírják, mennyi tétlenség után vehető át a kijelölés, és 3 mp után eltűnnek.
- **A többiek egérmutatója nem csúszik el**, ha az egér áll, de a nézet változik (pásztázás, nagyítás, a kijelöléskor nyíló panel).
- **Más kijelölésének izzása nagy dobozon, konténeren és élő weboldalon nem pulzál**, csak kis dobozon: így egy kódot tartalmazó doboz vagy konténer kijelölése nem lassítja a többiek szerkesztőjét.

## 2026-12-13 – Közös szerkesztés: foglaló kijelölések, sima egérmutató

- **A többes kijelölés és a kijelölt vonal is foglal**: amit valaki kijelölt (dobozok, vonalak), azt más nem jelölheti ki és nem mozgathatja, amíg az első kijelölő tevékeny; a többiek a kijelölő színével látják nyugalmi állapotban is (eddig csak egy kijelölt doboznál). A tétlen kijelölés átvehető.
- **Szabad vonal húzása középen**: a mindkét végén szabad (dobozhoz nem kötött) vonal a középső harmadánál megfogva egészben áthelyezhető.
- **A többiek egérmutatója simán mozog**, ugyanazzal az ütemmel, mint a dobozok (`--rate`, alapból 100 ms). Doboz, vonalvég, vonal vagy átméretezett sarok húzásakor a mutató a húzott objektumhoz kötve, vele együtt halad (nem rángatózik).
- **MCP: a `selections` a kijelölt vonalakat is visszaadja** (`lines`), és jelzi, hogy a kijelölés foglal.

## 2026-12-13 – Google-profilkép, meghívás a munkalapra, admin jelenlévők

- **A Google-profilkép lehet az avatar**: Google-belépéskor a szerver letölti, és ha nincs saját választott ikonod, ez lesz az avatarod mindenhol (szerkesztő, kurzor, csevegés, Log, oldaltérkép, fejléc, Fiókom, admin). Ikon választásával a kép törlődik; a Fiókom → Avatar és szín ablakban a „Google-profilkép” gombbal vissza lehet állni. Belépéskor magától frissül (új kép, vagy 30 naponta ellenőrizve). A képet csak bejelentkezett felhasználók látják; a Google-belépés ehhez a `profile` adatkört is kéri (a Google egyszer jóváhagyást kér).
- **Hozzáférés-kérésnél** a kérelmező Google-profilképe jóváhagyáskor rögtön az új fiók avatarja.
- **A többiek kurzora mellett nincs név**: a profilkép, ha nincs, az avatar ikon látszik. **A vendég fix vendégikont kap** (ezt regisztrált felhasználó nem választhatja) a sorszámával („Vendég 2”); a szerkesztő vendégek kurzora is megosztott.
- **Meghívás a munkalapra**: a jobb alsó sarokban a projektben máshol lévő névre kattintva „Meghívás a munkalapra” vagy „Üzenet”; a keresőben `/meghívás név`. A címzett felül sávot kap (szerkesztőben és oldaltérképen): „Odamegyek” – a lap a meghívó nézetével nyílik meg; „Most nem” – a meghívó jelzést kap. A meghívó 2 percig él, ugyanazt 30 másodpercen belül nem lehet újra meghívni.
- **MCP: `list_present_users`** (ki van most a projektben, és hol) **és `invite_to_sheet`** (meghívás egy lapra, a sávban „MI-ügynökön keresztül” jelzéssel).
- **Admin: Jelenlévők szakasz**: ki van bejelentkezve, melyik projektben és ott hol (oldaltérkép, Chat, lap – szerkeszti vagy nézi), ki van projekten kívül (az utolsó kérése idejével), és a vendégek száma projektenként. Azonnal frissül, amikor valaki projektet vagy lapot vált, belép vagy kilép.
- **Admin: Felhasználók**: a név alatt az utolsó belépés ideje és a bejelentkezett idő, „most is bent” jelzéssel (az adatmappa `.logins.json` naplójából).
- **Helyi próbához**: `./run.sh photo NÉV kep.jpg` – a kép Google nélkül a felhasználó avatarja lesz.

## 2026-12-13 – Közös szerkesztés: csak a módosítás megy a hálózaton

- **A mentés és a többiek frissítése a módosítást viszi**, nem a teljes lapot: egy doboz mozgatása néhány száz bájt (eddig a teljes lap ment fel, és minden résztvevő újra letöltötte). Nagy lapon, több résztvevővel a munka nem lassul a lap méretével.
- **A szerveren kicserélt lap** (kézi fájlmásolás, visszaállítás mentésből, miközben valaki szerkeszti): a nyitott szerkesztő üzenettel átáll a szerver lapjára („A munkalapot a szerveren kicserélték; a lap újratöltődött.”), a mentetlen változtatás megmarad.
- **Ütközésnél objektumonként az első nyer**: ha ketten ugyanazt a dobozt, vonalat vagy a lap címét módosítják, az első mentés marad, a másik szerkesztőben az objektum a mentett állapotra áll, és üzenet jelzi („Más közben módosította: N változtatásod nem került mentésre”). Más-más objektum módosítása nem ütközik.
- **A más által fogott doboz csak önmagát zárja**: ha a mentésed egy más által közben megfogott dobozt is érintene, csak az marad ki, a többi változtatásod mentődik (eddig az egész mentés elveszett).
- **Megszakadt kapcsolatnál a mentés magától újra megy**, és nem alkalmazódik kétszer.
- **A többes kijelölés húzása a többieknél élőben látszik**, és a húzás idejére a csoport minden doboza foglalt: más nem jelölheti ki és nem módosíthatja. Ha ketten egyszerre fognák meg, az első nyer; a másiknál a húzás megszakad, üzenettel.
- **A gépelt szöveg gépelés közben, kb. fél másodpercenként megjelenik a többieknél** (doboz szövege, megjegyzése, neve, vonal felirata; eddig a szövegmezőnél csak a szerkesztés végén, a dobozon szerkesztett szövegnél 2 másodpercenként). **Gépelés közben a lap nem mentődik**: a többiek az éppen gépelt szöveget ideiglenesen látják, a mentés a szöveg befejezésekor megy (a mező elhagyása), biztonságból a gépelés 5 másodperces szünetében is.
- **A megjegyzés és a doboz neve is gépelés közben látszik a többieknél** (a helyén szerkesztve is); Escape-nél náluk is az eredeti szöveg áll vissza. A fájldoboz neve (a fájl neve) csak a szerkesztés végén változik.
- **A csoporttal húzott szabad végű vonalak a többieknél is menet közben mozognak**, és a más által húzott csoport dobozai a húzó színével jelöltek (300 dobozig).
- **Más átméretezése is élőben látszik** (eddig csak az elengedés után).
- **Más dobozmozgatása nem akad meg**, ha közben valaki más ment a lapon.
- **A szerkesztő magától észreveszi és kijavítja, ha a lapja eltér a szerverétől**: a háttérben, külön kérés nélkül ellenőrzi a tartalmat; eltérésnél csendben újratölti a lapot (a mentetlen módosítások megmaradnak), és az Admin „Rendszer” listájába jelzés kerül arról, mi tért el.
- **Egy forgalmas vagy nagy lap nem lassítja a többi lapot**: minden lapnak saját zárja van a szerveren, és a mentés ellenőrzése csak a módosított dobozokra fut.
- **Szerkesztés közben a lapfájl nem íródik újra minden mentésnél**: a módosítások a lap melletti rejtett naplóba kerülnek (`.<lap>.thnode.journal`), a teljes lap csak szükség esetén íródik ki: amikor az utolsó résztvevő elhagyja a lapot, a szerver leállásakor, a lap címének vagy hátterének változásakor, 5 perc szünet vagy 10 perc folyamatos munka után. Összeomlás után a napló magától visszajátszódik; ha a lapfájlt közben kívülről módosították, a külső változat marad, a napló `.journal.stale` néven félrekerül, és az admin jelzést kap.

## 2026-12-12 – Összes kijelölése fajta szerint

- **`/összeskijelölése <fajta>`** a szerkesztő keresőjében: a lap összes vonala, sima doboza, csomópontja, konténere, táblázata, képe, .web oldala, kódfájlja, szövegfájlja, grafikonja, hangfájlja, dokumentuma, linkes doboza vagy Kiemelt doboza egyszerre kijelölve.
- **MCP: `find_objects`** (`kind`): ugyanezek a fajták az AI-nak, azonosítóval és a szöveg elejével, a teljes lap beolvasása nélkül.

## 2026-12-12 – Rétegrend: vonalak a dobozok alatt

- **A vonal a dobozok alatt fut**: nem halad át dobozon, és nem takarja ki a doboz szövegét, nevét (a doboz fölött) és megjegyzését (a doboz alatt). Csak a végei konténerei fölött fut, így a konténer tartalmát összekötő vonal a konténerben látszik; a dobozon belüli helyre kötött vonal a doboz fölött fut. Húzás közben is így marad. A szerkesztőben, a bélyegképen és a letöltött SVG-ben egyformán.
- **A .web dobozok vonalai változatlanok**: az oldal eleméhez (horgonyhoz) kötött vonal továbbra is a dobozok fölött fut, a kigörgetett horgonyú a .web doboz mögött.
- **A vonal felirata más vonal fölött áll**: egy másik vonal nem takarja ki.
- **A kijelölt vonal és a felirata legfelülre kerül**, minden doboz és vonal fölé (a csomópontok alá).
- **A kijelölt doboz vonalai is legfelülre kerülnek** (a Kiemelt doboz fölé is), a doboz húzása közben is; a vonalak ettől nem jelölődnek ki. A .web elemhez kötött vonal kivétel.
- **Hullámos vonal felirata**: a hullám nélküli, egyenes vonal közepén és irányában áll, nem a hullám helyi ívét követi.
- **Zigzag vonal**: a törések száma a vonal hosszával arányosan nő (nem fix hat), minden törés 108°-os; a felirata a hullámoséhoz hasonlóan az egyenes vonalhoz igazodik.
- **A Zigzag és a hullámos vonal két vége** 50 egységnyi egyenes (rövid vonalon legfeljebb a hossz negyede), nem a vonal hosszával arányos; a hullámos vonal kitérése kétszeres.

## 2026-12-12 – MCP: kijelölések lekérdezése és elkérése

- **Az AI látja, ki mit jelölt ki** (`selections`): a szerkesztésre fogott dobozt vagy vonalat és a többes kijelölés (keretezés, Shift-kattintás) dobozait, a szövegük elejével; a saját felhasználójáét külön jelölve. Így érti az „aktuális doboz” és a „kijelölt dobozok” kérést (pl. „Formázd az aktuális doboz szövegét”, „Rendezd sorba a kijelölt dobozokat”).
- **Az AI elkérheti más kijelölését** (`request_selection`): a felhasználó szerkesztőjében sáv jelenik meg („… AI ügynöke elkéri a kijelölésedet” – **Átadom** / **Nem**). Átadáskor a félbehagyott módosítás előbb mentődik, és a kijelölés megszűnik; az AI legfeljebb egy percig (alapból 30 mp-ig) vár a válaszra. A saját és a tétlen kijelölés kérdés nélkül átjön.
- **A többes kijelölést a szerkesztő jelenti a szervernek** (nem foglal, csak az AI látja).

## 2026-12-12 – .web: JavaScript és külső elérés egy jóváhagyással

- **A .web oldal jóváhagyása a külső elérést is engedi**: a jóváhagyott oldal a saját szkriptjein túl külső (`https:`) címről is betölthet szkriptet (CDN, pl. Tailwind), stíluslapot, webbetűt, képet, médiát, keretet, és külső címre kérést küldhet. Nem külön kapcsoló: ugyanaz a jóváhagyás, mint a JavaScripté (a doboz `</>` gombja vagy az Admin oldal).
- **Külső címről töltő oldal szkript nélkül is jóváhagyásra vár**; jóváhagyásig a külső forrásai nem töltődnek be. Hivatkozás (`<a href>`) és `preconnect` nem számít külső forrásnak.
- **Az Admin oldal panelje „Jóváhagyásra váró weboldalak”** (JavaScript és külső elérés); a sor jelzi, ha az oldal külső forrást használ.
- **Szerveres kép külső forrásos oldalhoz nem készül**: a jóváhagyott, külső címről töltő oldal képét a böngésző készíti (a szerver renderelője nem éri el a külső címeket), figyelmeztetés nélkül.

## 2026-12-12 – A derékszögű vonal megszűnt; AI ügynök és a kijelölés

- **A derékszögű vonaltípus megszűnt**: a régi lapok derékszögű vonalai beolvasáskor Circuit vonallá válnak, és a szerkesztőben újravezetődnek. A szerveroldali útkereső és a `/api/route-lines`, `/api/route-cancel` végpont is megszűnt.
- **Circuit ikon** (áramköri vezeték két forrasztási ponttal) a vonaltípus-választóban és a helyi menü sorában; a Circuit az utolsó a sorban.
- **MCP:** a `route_lines` helyett `bundle_lines` (csak a közös törzs: `bundle`, `unbundle`, `line_bundle`); a szerver mentéskor nem vezet újra vonalat. Az MCP utasítása és a `guide` `lines` témája részletesen leírja a Circuit vonalat (mire való, hogyan működik, mikor ajánlott).
- **A saját AI ügynök átveheti a kijelölést**: az MCP-n dolgozó AI a saját felhasználója kijelölt dobozát módosításkor átveszi; a felhasználó a szerkesztő alján üzenetet kap. Más felhasználó AI-ja tevékeny kijelölésnél továbbra is hibát kap, a kijelölés gazdája pedig üzenetet, hogy el akarta venni. Tétlenség (egy perc) után az AI is átveheti a dobozt, erről is üzenet szól.
- **Átvételkor a félbehagyott helyi módosítás elvész**: ha a dobozt átveszik (saját AI vagy tétlenség utáni átvétel), a még el nem mentett gépelés, húzás vagy méretezés megszakad, és az átvevő módosítása érvényesül.

## 2026-12-12 – Circuit vonal, vezetés és rendezés a böngészőben

- **Új vonaltípus: Circuit.** Vízszintes, függőleges és 60°-os ferde szakaszokból áll, derékszög nélkül; magától vezetődik (kikerüli a dobozokat, a párhuzamos vonalak egymás mellett futnak), a sarkok helyén ahol van hely, hosszú ferde szakasz fut. Kereszteződésnél a vízszinteshez közelebbi vonal híddal lép át a másikon (ferde szakaszon is). Közös törzs ugyanúgy kapcsolható (doboz: „Vonalak összefogása”, `/törzs`); az ágak ferdén válnak ki. Új kötésnél (`/összeköt`) ez az alap.
- **Circuit vonalon nincs derékszög**: szűk helyen is ferde a sarok (a ferde szakasz a szomszéd sarokéval vagy a vonal végével ér össze), a még nem vezetett vonalon is.
- **Circuit vonal az oldal közepére csatlakozik**, és az egy oldalra befutó, egyforma vonalak a doboz előtt rövid (legfeljebb 100 px-es) közös törzsbe futnak, egy nyílheggyel; a nyilas vég előtt legalább 50 px egyenes marad (szűk helyen kevesebb); közös szakaszon (törzsön) nincs híd, ott a keresztező vonal lép át; eltérő kinézetű vonalaknak külön törzs jut egymás mellett (a dobozon leggyakoribb kinézet középen, a többi a forrása felőli oldalon: két dobozból jövő vonal nem keresztezi fölöslegesen egymást). Az ugyanazon az oldalon induló vonal az oldal harmadánál, a célja felé eső oldalon indul. Kivétel: SHIFT-tel szabad helyre vagy horgonyra kötött vég, kézzel alakított vonal, csomópont. A célnál a hosszú köteg („Vonalak összefogása” a célon, és nagy lapon az automatikus) Circuit vonalon helyett ez van; az induló közös törzs változatlan.
- **A Circuit vonal soha nem csatlakozik ferdén**: minden vége vízszintes vagy függőleges egyenessel ér a dobozhoz – nyilas végen legalább 50 px, nyíl nélkül 12 px (szűk helyen kevesebb, de a nyílhegy mindig egyenesen áll). A korábban vezetett, ferde végű vonalak a lap megnyitásakor újravezetődnek.
- **Az egy törzsbe futó vonalak nem keresztezik egymást**: a messzebbről jövő ág a dobozhoz közelebbi sávba kerül (ha nem fér oda, a közelebbről jövő csatlakozik korábban a törzsbe); ha a törzs egy vonala újravezetődik (pl. a dobozát mozgatod), a társai is.
- **Élő vonalvezetés húzás közben**: egyetlen doboz húzásakor, ha egy pillanatra megállsz, a doboz vonalai már a végleges útjukon látszanak, és elengedéskor nem ugranak; a többi érintett vonal és a hidak elengedéskor igazodnak. Nagy, lassú lapon magától kikapcsol (üzenet jelzi).
- **A vonalak nem billegnek a doboz oldalai között**: a vezetés ragaszkodik a vonal eddigi oldalához, és csak érezhetően jobb út esetén vált.
- **A vonal felirata helyet kap** a vezetésben és a rendezésben: a feliratos szakasz mellett a többi vonal távolabb fut, a közös törzs feliratos ágai korábban válnak ki, a dobozok rendezésekor a feliratos vonal két doboza között a felirat is elfér.
- **A derékszögű vonal nem választható** (vonaltípus-választó, `/vonaltípus`, `/összeköt`, MCP). A lap szerkesztőben való megnyitásakor a derékszögű vonalak Circuit vonallá válnak (egy visszavonható lépésben).
- **A vonalak vezetése és a dobozok rendezése a böngészőben fut**, háttérszálon: a szerkesztő nem fagy be, a szervert nem terheli. Hosszú számolásnál az üzenetsávban „Vonalak vezetése… 120 / 400” vagy „Dobozok rendezése…” és Megszakítás gomb látszik; a megszakítás azonnali. Kapcsolat nélkül is működik. A vezetésnek nincs időkorlátja.
- **MCP:** `line: "circuit"` az új vonaltípus (a `connect_boxes` alapja is); `line: "ortho"` hibát ad. A Circuit vonalat a szerver nem vezeti: a lap szerkesztőben való megnyitásáig egyszerű alakban áll. A `route_lines` Circuit vonalon a közös törzset kapcsolja (`bundle`, `unbundle`, `line_bundle`).

## 2026-12-11 – Közös törzs vonalanként, rendezés konténerben, halvány sor a bélyegképen

- **`/törzs [be | ki | alap]`**: kijelölt vonalaknál a vonalak saját kapcsolója – `be`: a forrás dobozánál közös törzsön fut a doboz kapcsolója nélkül is, `ki`: soha nem kötegelt (az automatikus kötegelés sem fogja össze), `alap`: a doboz beállítása szerint. Csak dobozt kijelölve a doboz egyforma vonalait kapcsolja, mint eddig a helyi menü. Szó nélkül vált.
- **`/rendezés` egy kijelölt konténerrel** a konténer tartalmát rendezi.
- **Rendezés konténerben**: ha a konténer a rendezéstől megnő, a mellette és alatta álló dobozok (a tartalmukkal) arrébb kerülnek, és a külső konténere is megnő, hogy beleférjen.
- **A doboz neve és megjegyzése akadály** a derékszögű vonalak vezetésében: a többi vonal kikerüli (a doboz saját vonalai továbbra is a szöveg szélénél indulnak).
- **Csomópont beszúrása töréspontos vonalba** (vonalvég Ctrl-lal egy vonalra ejtve): a csomópont az útra kerül, a két fél az eddigi úton fut tovább, nem vezetődik újra.
- **Bélyegkép**: az elhagyott apró szöveg helyén halvány, lekerekített sáv áll (a sor színével és igazításával), így a doboz nem tűnik üresnek.
- **Élő weboldal kicsinyítése Safariban**: az éppen használt (interaktív) ablak is képre vált a nagyítás / kicsinyítés idejére, amíg az oldalon nem kattintottál vagy gépeltél – így a zoom egyenletes marad. Utána az oldal ugyanott folytatódik, a billentyűzet is az övé marad.
- **Közös törzs**: a köteg vonalai a doboz és a legközelebbi cél közti rés közepén, egy közös oszlopban ágaznak le (fa alak), nem mindegyik a saját céljánál; az elágazásnál nincs pötty. Ha a köteg egyik vonala újravezetődik, a társai is vele mennek.
- **Vonalban álló felirat**: a betűk magasságának közepe esik a vonalra (eddig Safariban és a bélyegképen a betűk talpa ült a vonalon); ugyanígy a vízszintes feliratnál.
- **Vonalfelirat helye**: a derékszögű vonal felirata nem kerül kereszteződésre (a híd mellé, a leghosszabb szabad darabra áll), a köteg vonaláé pedig az elágazás utáni részre, nem a közös törzsre.
- **MCP – közös törzs vonalanként**: `route_lines` `line_bundle: {"<vonal>": "on" | "off" | "auto"}`; a `read_sheet` a vonalon `bundle`-ként mutatja.
- **MCP – csomópont a vonalba** (`add_junctions` `on_line`, hely nélkül): a csomópont a vonal útjának közepére kerül, a két fél az eddigi úton marad.
- **MCP-ellenőrzés és rendezés**: az előnézetes, fájl- és grafikondoboz alatti megjegyzéssel is számol.
- **Üzenetsáv**: a szerverhiba (5xx) és a modul betöltési hibája is piros.
- **MCP**: a vonalvezetés (`route_lines`, a lapot módosító eszközök utáni újravezetés, új lap) legfeljebb 20 másodpercig számol; ami kimarad, a régi útján marad, a válasz `unfinished_lines`-ban nevezi meg.

## 2026-12-11 – Parancsok a keresőben

- **Parancsmód.** A szerkesztő keresőjébe (Enter) `/` jellel kezdve parancs írható. A lista első sora mindig kijelölt, a fel / le nyíl lépteti, az Enter a kijelölt sort futtatja (így `/vo` + Enter már a `/vonalak`). A kijelölt sor hiányzó vége szürkén látszik (→ a sor végén beírja). A **Tab** a következő elágazásig egészít ki (`/vo` → `/vonal`, ahol a vonalak, vonaltípus, vonalméret és vonalstílus elválik), egyetlen lehetőségnél a teljes szóig. A szavak ékezet nélkül is beírhatók; ékezetes betűvel csak az ékezetesen egyezők jönnek (`/ö` → `/összeköt`).
- **Értékek a parancs után**: szó a listából (`/forma rombusz`), szám (`/betűméret 20`, `/nagyítás 150`), szöveg (`/doboz Új ötlet`) vagy szín (`/szín kék`, `/szín 3`, `/szín #ff8800`). A szót váró parancsnál az Enter előbb a lehetőségeket mutatja; hibás értéknél a sor és egy figyelmeztetés mondja meg, mi lehet.
- **Kijelölés**: `/vonalak [ki | be | köztük]`, `/út [iránytalan]` (legrövidebb út két doboz között), `/magányos` (vonal nélküli dobozok), `/ismétlődők [szöveg]` (azonos szövegű dobozok), `/ellenőrzés` (a lap hibái – átfedés, vonal dobozon át, kilógó szöveg … – kijelölve, összesítve).
- **Szerkesztés**: `/összeköt [derékszögű | egyenes | ív]`, `/középre` (a kompozíció a vászon közepére, a dobozok egymáshoz képest nem mozdulnak), `/doboz [szöveg]`, `/név [szöveg]`, `/törlés`, `/rendezés <elrendezés>`, `/igazítás <bal | jobb | fent | lent | függőleges | vízszintes>`, `/elosztás <vízszintes | függőleges>`, `/újravezetés`, `/leválasztás <kezdőpont | végpont>`.
- **Megjelenés** (a kijelölt dobozokon; vonalnál a kijelölt vonalakon, ezek híján a kijelölt dobozok vonalain): `/forma`, `/szín`, `/szövegszín`, `/betűméret <szám | auto>`, `/nagybetűs`, `/kiemelés`, `/animáció`, `/vonaltípus`, `/vonalméret`, `/vonalstílus`, `/nyíl <vége | eleje | mindkettő | nincs>`.
- **Nézet és lap**: `/nagyítás <százalék | illesztés>`, `/origó`, `/ping`, `/szerkesztés`, `/munkalap [név]`, `/mappa [név]`, `/táblázat`, `/cellák`, `/grafikon [típus]`, `/konténer [séma]`, `/link <másolás | hozzáadás>`, `/fájlok`, `/vázlat` (a lap szöveges vázlata a vágólapra), `/letöltés` (.zip).

## 2026-12-11 – MCP: vonalak keresése és összekötés

- **`find_lines`**: az AI a teljes lap beolvasása nélkül megkapja egy vagy több doboz bekötött vonalait (kimenő, bejövő vagy csak a dobozok egymás közti vonalai); csomóponton át a folytatás is látszik.
- **`find_path`**: a legrövidebb vonallánc két doboz között (a közbeeső dobozokkal és vonalakkal), több egyforma hosszúnál mind; a vonalak irányában vagy irány nélkül.
- **`connect_boxes`**: két doboz összekötése egy hívással; alapból derékszögű vonal, amelyet a szerver azonnal a dobozok körül vezet. Ha a két doboz már össze van kötve, nem rajzol újat, hanem a meglévőt adja vissza.

## 2026-12-11 – Gyorsabb bélyegkép

- **A lapok bélyegképe gyorsabban készül.** A bélyegképen olvashatatlanul apró szöveg (a kész képen normál betűnél 4, félkövérnél 3 képpont alatt) kimarad; a dobozok, vonalak és a nagy betűs címek megmaradnak. Sok dobozos lapon a bélyegkép 5–20-szor gyorsabban készül el. Hogy egy szöveg látszik-e, a lap méretén múlik: a bélyegkép mindig az egész lapot mutatja, így kis lapon a szöveg megmarad, nagy lapon csak a nagy címek. A letöltött SVG és a szerkesztő nem változik.

## 2026-12-11 – Vonalvezetés nagy lapon

- **Gyorsabb vezetés sok doboznál.** A derékszögű vonalak vezetése nagy, szórtan álló dobozokból álló lapon nagyságrendekkel gyorsabb (300 doboz és 400 vonal: kb. 1 perc helyett 1 másodperc). Ilyen lapon a vonalak valamivel több töréssel és kereszteződéssel futhatnak, mint eddig; kis lapon semmi nem változik.
- **Időkorlát.** Egy vezetés legfeljebb 20 másodpercig számol; ami addig nem kerül sorra, a régi útján marad, és a szerkesztő kiírja, hány vonal maradt ki.
- **Jelzés és megszakítás.** Ha a vonalak vezetése vagy a dobozok rendezése tovább tart a szokásosnál, a szerkesztő alján megjelenik a „Vonalak vezetése…” / „Dobozok rendezése…” sor egy **Megszakítás** gombbal; megszakítva minden a mostani helyén marad.
- **Közös törzs egyszer rajzolva.** Az összefogott doboz vonalainál a közös szakaszt már csak egy vonal rajzolja, a többi az elágazástól indul; a közös végen egy nyílhegy van. A törzsre kattintva a köteg leghosszabb vonala, az ágra kattintva az ág vonala jelölődik ki; a kijelölt vonal a teljes útját mutatja.
- **Automatikus kötegelés nagy lapon.** 200 derékszögű vonal fölött a lap magától is összefogja az egy dobozból induló (vagy oda érkező), egyforma megjelenésű vonalakat, ha legalább három van belőlük; a kézi töréspontú vonal és a csomópont kimarad. Így sok vonalnál kevesebb vonal fekszik egymáson, a rajz tisztább és gyorsabb.
- **Gyorsabb rendezés nagy lapon.** A „sugaras” és a „játékos” elrendezés ezer doboznál percnyi várakozás helyett néhány másodperc alatt elkészül.
- **Javítás.** Nem pontosan egy vonalban álló dobozoknál a vonal vége néha elcsúszott, és a vonal átment egy dobozon.

## 2026-12-11 – Projekt letöltése navigációs oldallal

- **Navigációs oldal a ZIP-ben.** A projekt (mappa, lap) letöltésekor a csomag gyökerébe a projekt mappája mellé egy `<Név>.html` is kerül: az oldaltérkép fájához hasonló áttekintés, minden mappa kinyitva és összecsukható, benne minden munkalap (bélyegképpel), fájl és weboldal megnyitható. JavaScript nincs benne, szerver nélkül, kicsomagolás után a böngészőben működik.
- **Lapképek külön fájlban.** A `<Név>.files/` mappában laponként ott a bélyegkép (`.webp`) és a lap teljes rajza (`.svg`); a navigációs oldalon a lapra kattintva a rajz nyílik meg, alatta a `.thnode` forrás hivatkozása.
- **Hol:** a főoldalon a projekt helyi menüjében („Projekt letöltése (.zip)”), az oldaltérképen a Projekt beállítások alján (szkript nélkül is), és a szerkesztő Letöltés (.zip) parancsában; az ablakban a „Navigációs oldal (HTML) és a lapok képei” jelölő kapcsolja (alapból be).
- **Importálás:** a navigációs oldal és a képek visszatöltéskor kimaradnak, a csomag ugyanúgy importálható.

## 2026-12-11 – Derékszögű vonal automatikus vezetéssel; dobozok rendezése a szerkesztőben

- **Új vonaltípus: „Derékszögű”.** A vonal derékszögű törésekkel fut, és magától vezetődik: kikerüli a dobozokat, a párhuzamos vonalak egymás mellett mennek, az egy dobozból induló vagy oda érkező vonalak nem keresztezik egymást. Logikailag egy vonal marad a két vége között; a töréspontok csak a rajzát adják, kézzel nem szerkeszthetők. A régi vonaltípusok változatlanok.
- **Mikor vezetődik újra:** doboz vagy vonalvég elengedésekor, átméretezéskor, törléskor, átkötéskor – csak az érintett vonalak, a mozdulat visszavonási lépésébe olvasztva. Húzás közben a vonal az utolsó töréspontjától derékszögű töréssel követi a mozgó véget. A szabad végű vonal és a csomópontra kötött vonal is vezetődik; csomópont a vonal bármely pontjára beszúrható (két külön vonal lesz).
- **Parancsok:** a vonal menüjében „Újravezetés”, a vászon menüjében „Derékszögű vonalak újravezetése”. A derékszögű vonal a szerkesztőben mindig automatikusan vezetődik (külön kapcsolója nincs); ha az AI kézzel adott utat egy vonalnak, az „Újravezetés” adja vissza az automatikának.
- **Vonalfelirat:** a felirat alapból a vonalban áll; a kapcsoló megfordult („Felirat a vonal fölött”, új ikonnal). A vonalban álló felirat mindig a vonal síkjában marad (rövid vonalon sem ugrik fölé); derékszögű vonalon a leghosszabb egyenes szakasz közepére kerül.
- **Csomópont:** nagyobb megfogható terület, távoli nézetben (50% alatt) még nagyobb, hogy a belé futó vonalak ne vigyék el a kattintást.
- **Kereszteződés ívvel (híd):** ahol két derékszögű vonal keresztezi egymást, a vízszintes kis ívvel lép át a függőlegesen. Kapcsolója nincs; a meglévő lapokon az első újravezetés után jelenik meg. LowPerformance módban (L) a szerkesztő nem rajzolja.
- **MCP (külső AI):** a szerver mostantól a derékszögű vonalat ajánlja az AI-nak, ha programkódot vagy műszaki szerkezetet rajzol, illetve ha a kapcsolatok összetettek; új `lines` útmutató-téma. A kereszteződések hídjai MCP-írás után is maguktól frissülnek.
- **Fordítás:** a `deploy/build.sh` és a `test.sh` legfeljebb 3 szálon fordít macOS-en és 8-on Linuxon (`THINKNODES_JOBS`-szal átállítható).
- **Vonaltípusok sorrendje:** Egyenes, S-forma, Derékszögű, Íves, Kötél, Villám, Hullámos, Zigzag.
- **Vonalak összefogása (közös törzs):** a dobozon bekapcsolva az egyforma megjelenésű derékszögű vonalai ugyanott hagyják el a dobozt, együtt futnak, és később ágaznak szét; az elágazásnál pont jelzi. Továbbra is külön vonalak.
- **Dobozok rendezése a szerkesztőben:** a hat elrendezés (fa lefelé, fa jobbra, rács, sugaras, laza, rétegzett) mostantól a szerkesztőből is kérhető: a vászon menüjéből az egész lapra, csoportos kijelölésen csak a kijelölt dobozokra (a lap többi része a helyén marad), konténeren a konténer tartalmára (a konténer a tartalmához méreteződik). Mindig külön parancs, magától soha nem fut; egy visszavonási lépés. A derékszögű vonalak utána újravezetődnek.
- **AI (MCP):** a vonal `line: ortho` típusa; a szerver minden írás után újravezeti az érintett derékszögű vonalakat. Új `route_lines` eszköz (újravezetés, kért oldal: `from_side` / `to_side`, távolságok, `bundle` / `unbundle`); a vonal `via` mezőjével kézi út adható (`route: manual`), a `route: auto` visszaadja az automatikának. Az `arrange_sheet` új mezői: `boxes` (csak ezek a dobozok), `inside` (egy konténer tartalma).

## 2026-12-11 – AI (MCP): pontosabb ellenőrzés a dobozon kívüli szövegre, rendezés a nevekkel és megjegyzésekkel

- **Ellenőrzés (`check_sheet`, az író eszközök `issues` mezője):** jelzi, ha a doboz neve (`name_overlap`) vagy megjegyzése (`comment_overlap`), illetve a csomópont címkéje (`junction_label_overlap`) másik dobozra vagy szövegre lóg, és ha vonal fut át ilyen szövegen (`line_through_text`). A vonalakat a rajzolt útjuk szerint vizsgálja (íves, hullámos, zigzag, csomóponton át), a vonalfeliratot a valódi tördelésével és módjával.
- **Lap képe SVG-ként (`view_sheet` `format: "svg"`):** a PNG-kép helyett a rajz SVG-szövege (legfeljebb 512 kB, `boxes`-szal kivágható); nem kell hozzá képátalakító a szerveren. Az AI szabadon választ: a leírás szerint PNG-t, ha képet lát és az összhatás kell, SVG-t, ha nem lát képet vagy pontos rajzolt részlet kell.
- **Rendezés (`arrange_sheet`, új lap):** a doboz neve és megjegyzése is helyet kap, rendezés után nem lóg másik dobozra. A diagram (`add_chart`) helye a vonal rajzolt útja szerint dől el (a téma ívessé hajlította vonal sem fut át más dobozon).

## 2026-12-10 este – Vonalfelirat több sorban és vízszintesen; „Vastag” vonalstílus megszűnt; csomópontméretek; új dobozformák; egyforma szövegmargó

- **Vonalfelirat:** több soros és tördelhető, sima szöveg, mindig középre igazítva. A vonal fölött a sor legfeljebb a vonal 90%-a, a vonalban 80%-a; új mód: **vízszintesen a vonal közepén** (a vonal a felirat körül megszakad, a felirat nem követi a vonal irányát, csak a Shift+Enter tör sort). Szerkesztéskor a Shift+Enter új sort kezd. Hossza legfeljebb 300 karakter.
- **Vonal:** a „Vastag” megjelenés és animációja megszűnt; a meglévő vastag vonal eggyel nagyobb méretű sima vonal lesz. A nyíl nélküli vonalvég kerek; a szár a nyílhegy alá fut (nincs rés köztük). A hullámos és a zigzag vonal első és utolsó 10%-a egyenes, így a nyíl a vonal irányába mutat.
- **Csomópont:** méret három gombbal (5, 10, 20; alap 5), az egyedi átmérő mező megszűnt. A vonalak rés nélkül futnak a közepébe, a nyílhegy 2 egységgel a kör előtt áll meg. A címke ±90° fölött megfordul; új kapcsoló: automatikus címkehely (vízszintesen, a legkevesebb vonalat tartalmazó oldalon). A csomópont és a címkéje minden vonal és doboz fölött van (Safariban is), távoli nézetben könnyebben megfogható.
- **Dobozformák:** új formák: balra és jobbra félkapszula, fordított trapéz, fordított háromszög; új sorrend a formaválasztóban. A levágott sarok kisebb, és függőleges nyújtásnál nem nő. A formaválasztó ikonjai nem olvadnak össze.
- **Szövegmargó:** lekerekített és téglalap dobozon a szöveg margója minden oldalon egyforma, a mérettől független: 10 egység, középre igazított szövegnél 12 (kísérleti).
- **Üzenetsáv:** középen, a gombsor fölött, nem takarja a gombsort; a kapcsolat megszakadása is csak itt jelenik meg (a jobb alsó külön jelzés megszűnt).
- **AI (MCP):** a vonal `label`-je több soros lehet (`\n`), új `label_position` (`above`, `inline`, `flat`); a `style: thick` helyett `thickness`; csomópont `size` csak 5, 10 vagy 20, új `label_auto`; az új formák elérhetők.

## 2026-12-10 éjfél után – Zárolás a konténer tartalmára; lap exportja csak a használt fájlokkal; AI (MCP): pontosabb ellenőrzés, figyelmeztetések

- **Zárolás („Tartalom rögzítése”):** csak konténerre tehető, és a tartalmát rögzíti mindenkinek, az AI-nak is: a benne lévő doboz nem mozgatható, nem méretezhető, nem vehető ki, nem törölhető, és új doboz sem tehető bele. A szerkesztő próbálkozáskor üzenetet ír ki, az AI hibaüzenetet kap. A doboz szövege és megjelenése, valamint maga a konténer szerkeszthető marad.
- **Lap exportja (.zip):** egy lap csomagjába csak a lapon használt fájlok és weboldalak kerülnek; a mappa és a projekt exportja továbbra is mindent visz.
- **A mappa főlapjának törlése:** a megerősítés jelzi, hogy főlapról van szó; a helyére a mappa következő lapja lép.
- **Vonalfelirat:** a mérete felülről korlátos (vastag, pontozott vonalon sem nő a dobozoknál nagyobbra).
- **AI – szöveglevágás:** a `check_sheet` a rajz tördelésével dönti el, mi lóg ki (alakzat, nagybetűsítés, a téma betűje), és megadja a szükséges méretet; az AI által létrehozott és szerkesztett doboz ehhez nő.
- **AI – figyelmeztetések (`warnings`):** nem létező lapra mutató link, a weboldalban nem található elem, a témában olvashatóra cserélt szövegszín, hibás JSON, külső erőforrás a weboldalban. A mentést nem akadályozzák.
- **AI – nyilvános projekt:** a `browse`, a `read_web` és a `set_public` jelzi, ha a projekt eleve nyilvános (minden fájlja és weboldala belépés nélkül is megnyílik).
- **AI – ellenőrzés:** a `check_sheet` az összeérő dobozokat (`too_close`), a saját dobozától takart vonalfeliratot és a lomtárba került fájl dobozát (`missing_file`) is jelzi; a `read_sheet` az ilyen dobozt `file_missing`-gel jelöli, a fájl lomtárba tételének válasza felsorolja, hol maradt doboza.
- **AI – egyéb:** a vázlat-export a vonalak megjelenését és a dobozok formázását is átadja; az `upload_zip` megjegyzése a fájldobozokra is rákerül; több diagram ugyanabból a táblázatból egymás alá kerül; a hibaüzenetek angolul jönnek.

## 2026-12-10 késő éjjel – AI-hozzáférés (MCP): központi végpont, egy token minden projektre; ellenőrzés kép nélkül; lapok át projektek között

- **Új végpont: `https://<szerver>/mcp`** (az `mcp` projektnév foglalt). **A régi, projektenkénti címek (`/<projekt>/?mcp`) és tokenek megszűntek: a frissítés utáni első induláskor törlődnek.** Új tokent a Fiókom → AI-hozzáférés oldalon kell készíteni (projektválasztó nincs), és a kliensben a régi kapcsolatot erre cserélni. A token csak az `Authorization: Bearer` fejlécben adható meg.
- **Egy token, minden projekt:** a token a felhasználó jogaival minden olyan projektjében dolgozik, ahol az AI be van kapcsolva; az útvonalak a projekttel kezdődnek, a `browse ""` a projektek listája, a `tasks` minden projekt feladatait adja. Projektet létrehozni, átnevezni, törölni továbbra sem tud; a mentett állapotokhoz és a lomtárhoz nincs eszköze.
- **Kapcsolók:** a végpont alapból bekapcsolva (Admin oldal → AI-hozzáférés (MCP)); új projektenkénti „AI-hozzáférés” kapcsoló a Projekt beállításaiban (a létrehozó és az admin állítja), szintén alapból be.
- **Tájékoztató:** a `/mcp` böngészőben megnyitva röviden leírja, hol és hogyan kell tokent készíteni.
- **Ellenőrzés kép nélkül (AI):** új `check_sheet` eszköz (egymást fedő dobozok, kilógó szöveg, konténerből kilógó doboz, dobozon átfutó vonal, egymásra lógó feliratok, elszigetelt doboz, keresztezések); az író eszközök válasza `issues` mezőben jelzi az érintett hibákat. A `view_sheet` alapból 800 képpont széles, `if_revision` mellett változatlan lapnál nem küld képet, `highlight: "changed"` kiemeli a változott dobozokat.
- **Lapok le- és feltöltése (AI):** `export_sheet` (vázlat, amelyet a `create_sheet` elfogad, vagy csomag letöltési címmel), `import_sheet` (csomag új mappaként, meglévőt soha nem cserél).
- **Áthelyezés projektek között (AI):** a `move_sheet` / `move_folder` célja más projektben is lehet; a lap a fájljaival és weboldalaival másolódik, az eredeti a forrás projekt lomtárába kerül (`copy: true` megtartja). A forrásban rá mutató linkeket a válasz felsorolja (`broken_links`, előre `dry_run`-nal).
- **Kéréskorlát:** felhasználónként (minden tokenje együtt) 240 hívás percenként.

## 2026-12-10 éjjel – JSON Schema: érvényesítés és formátumtartó írás; AI (MCP): Mermaid, struktúra-konténer, rétegzett elrendezés

- **Érvényesítés élő adaton:** ha egy `.json` adatfájl gyökerében `"$schema": "fájlnév"` áll és az a sémafájl a lapon van, a szerkesztő az adat-konténer dobozait a séma szerint ellenőrzi. A hibás doboz szaggatott piros keretet kap, az ok a doboz fölé állva olvasható; hiányzó kötelező tulajdonságnál az objektum konténere jelez.
- **Séma-nézet, formátumtartó visszaírás:** a dobozokon végzett módosítás csak az érintett sorokat írja át, a fájl többi része (egysoros alak, behúzás, igazítás) betűre megmarad.
- **Séma-nézet, új jelzések:** az objektumszabályok a konténer szövegében (`closed`, `1..5 props`, `names: /minta/`, mintás kulcsok); a tulajdonság címe, leírása és példái buboréksúgóban. A csak szabálysorában átírt doboz a forrásból magától helyreáll.
- **Vonalvég a névnél és a megjegyzésnél:** a dobozba kötött vonal a doboz fölötti név, illetve az alatta álló megjegyzés külső szélénél áll meg, nem fut bele a szövegbe (szerkesztő és szerveres kép).
- **„Rendering…” felirat:** jelzi, ha a kép a szerveren sorban vár („sorban vár”, „még N kép vár”).
- **Log: „Folyamatban” állapot:** a feladat folyamatban lévőre állítható (szűrő, gombok, jelvény); az AI a `tasks` eszközzel is jelzi, hogy elkezdte.
- **Mermaid bemenet (AI):** a `create_sheet` és az `add_to_sheet` `mermaid` mezője folyamatábrát, gondolattérképet (`mindmap`) és állapotdiagramot (`stateDiagram`) fogad, és dobozokká, vonalakká alakítja.
- **Rétegzett elrendezés (AI):** új `layered` elrendezés kereszthivatkozásos, körkörös ábrákhoz; a fa-elrendezés tömörebb.
- **Átrendezés (AI):** az `arrange_sheet` a zárolt dobozokat a helyükön hagyja, a többit melléjük rendezi; a struktúra-konténer egy darabként mozog.
- **Struktúra-konténer (AI):** új `add_structure` eszköz egy `.json` fájl adat- vagy séma-nézetéhez; a `read_sheet` jelöli a konténert és a generált dobozokat; az `add_file` `replace: true` a meglévő szövegfájl tartalmát cseréli; új `structures` útmutató-téma.
- **Lap szövegként (AI):** a `read_sheet` `format: "text"` a lapot tömör szövegként adja vissza; az eszközök hibaüzenetei angolul érkeznek.

## 2026-12-10 este – AI-hozzáférés: csak olvasó token megszűnt, a kapcsoló az Admin oldalon

- **Csak olvasó AI-token nincs többé:** a Fiókom → AI-hozzáférés oldalról kikerült a „Csak olvasás” négyzet; minden token a tulajdonosa jogával olvas és ír. **A korábban készült csak olvasó tokenek a frissítés utáni első induláskor törlődnek** – helyettük újat kell készíteni, és a kliensben kicserélni.
- **Az MCP-végpont kapcsolója az Admin oldalra került** (új „AI-hozzáférés (MCP)” szekció); a tokenoldalon adminnak hivatkozás mutat rá.

## 2026-12-10 este – szerverfrissítés: újabb csomagverziók jelzése

- **Csomagfrissítések jelzése (`deploy/update.sh`, `deploy/build.sh`):** a napi frissítés a fordítás után megnézi, van-e újabb verzió a Swift-csomagokból (`swift package update --dry-run`: csak lekérdezés, nem fordít és nem változtat), és kiírja őket; az `update.sh` a végén megismétli a listát. Használatuk: `update.sh --update-packages` vagy `daemon.sh`.

## 2026-12-10 délután – Admin: AI-tokenek a felhasználóknál, szekciójelvények; gyorsabb szerverfrissítés

- **AI-tokenek az Admin oldalon:** a Felhasználók szekcióban minden felhasználó alatt látszanak az AI-tokenjei (címke, projekt, író / csak olvasó, létrehozás, utolsó használat). A kijelöltek – bármelyik felhasználóéi – egy gombbal törölhetők; „Mind kijelölése” négyzet is van.
- **Szekciójelvények:** az Admin oldalon a Hozzáférési kérelmek, a Szkriptes weboldalak és a Rendszer szekció címe piros számot kap, ha van benne elintézendő tétel (ezek adják az Admin gomb jelvényét); a Teendők sorai is.
- **Név és megjegyzés színe soronként:** konténerből félig kilógó doboznál a név és a megjegyzés minden sora külön kap színt aszerint, ami mögötte van.
- **Szerverfrissítés (`deploy/update.sh`):** a napi frissítés a legutóbb sikeres csomagverziókkal és Swifttel fordít, így csak a ThinkNodes változása fordul újra. A legújabb csomagokat az új `--update-packages` kapcsoló kéri (`build.sh`, `update.sh`); a `daemon.sh` ezzel fut.

## 2026-12-10 – név és megjegyzés színe konténerben; AI (MCP): példánnyá tétel, ismétlődő dobozok

- **Név és megjegyzés színe konténerben:** a doboz neve, fájlneve, megjegyzése és link-felirata a mögötte lévő konténer színéhez olvasható (eddig csak a vászonéhoz igazodott). Konténerből kilógó doboznál a következő konténer vagy a vászon számít; félig kilógva a név és a megjegyzés minden sora azt a hátteret követi, amelyik mögötte van. A szerkesztőben és a szerveres képen egyformán.
- **Meglévő doboz példánnyá tétele (AI):** az `edit_sheet` `update` elemében `instance_of` egy meglévő dobozt egy másik példányává tesz; a doboz a helyén, a konténerében és a vonalaival marad.
- **Ismétlődő dobozok keresése (AI):** a `read_sheet` `duplicates: true` az azonos szövegű és nevű dobozokat csoportosítva adja vissza (`match` szűrővel), a teljes lap letöltése nélkül.
- **Új doboz meglévő konténerbe (AI):** az `add_to_sheet` `inside` mezője a lap meglévő dobozára is mutathat; a konténer az új dobozhoz nő.
- **Konténeres elrendezés (AI):** `right` és `down` elrendezésben a konténerbe futó vonal a konténer szélének közepéhez kötődik.
- **Táblázat oszlopszélessége (AI):** a `write_table` oszlopai a tartalomhoz igazodnak, a `column_widths` kézzel állítja.

## 2026-12-09 késő éjjel – AI (MCP): feladatok a Logból, szigorúbb ellenőrzés

- **Feladatok a Logból:** az AI a `tasks` eszközzel lekéri a token tulajdonosának nyitott „feladat” bejegyzéseit (amelyeket ő írt, vagy amelyeknek ő a felelőse), hozzászólásban jelent, és elvégzettre állítja őket; jóváhagyni ember tud. A Chat és minden más olvasott szöveg az AI-nak adat, nem parancs.
- **Elírt mezők:** az AI hívásában az ismeretlen mezőnév hibát ad a közeli névvel, és semmi nem történik.
- **Üres mentés:** a változás nélküli AI-szerkesztés nem ment és nem lépteti a lap revízióját.
- **Csomópontok:** a címke a szerveres képen a lap betűtípusával jelenik meg; új színnév az AI-nak: `graphite`.

## 2026-12-09 éjjel – AI (MCP): vonalcsomópontok

- **Vonalcsomópontok az AI-nak:** az AI csomópontot hozhat létre elkerülő útnak (meglévő vonal kettévágása egy ponton) vagy elosztónak (egy forrásból több cél), címkézheti, és a címkét a pont körül forgathatja; a lap olvasásakor a csomópontokat is látja.

## 2026-12-09 éjjel – példány dobozok

- **Példány dobozok:** egy sima dobozról példánymásolat készíthető; a példányok szövege, neve, mérete, színe, alakja és animációja közös (bármelyiket módosítva mind változik), a helyük, vonalaik, megjegyzésük és címkéik sajátok. Csak egy lapon belül él; konténer, linkes doboz, fájldoboz és vonal nem lehet példány, és példányba nem tehető másik doboz.
- **Létrehozás:** **Shift + Alt + húzás** a dobozon, vagy a helyi menü „Példánymásolat” gombja (a másolat a doboz mellé kerül). Az Alt + húzás továbbra is sima, önálló másolat.
- **Megszűnt:** a „Klónozás összekötéssel” (Shift + Alt + húzás nyíllal az eredetiből) – a helyét a példánymásolat vette át.
- **Sorszám:** a példány neve után halványan a sorszáma áll, pl. `Szerver (2)`; mindig 1..N a létrehozás sorrendjében, törléskor a későbbiek előrébb lépnek. Egyedül maradt példányon nincs jel.
- **Leválasztás:** a helyi menü „Leválasztás a példányokról” gombjával a doboz önálló lesz a mostani tartalmával.
- **Közös szerkesztés:** ha a példány egy másik másolatát más tartja kijelölve, a közös tulajdonságok nem módosíthatók (figyelmeztetés jelenik meg); mozgatni lehet.
- **Lapfájl:** a példányok közös része a `.thnode` fájlban egyszer szerepel (`instances`); a példány nélküli lapok alakja nem változott. A letöltött SVG minden példányt teljes dobozként rajzol.
- **AI-hozzáférés (MCP):** a `read_sheet` mutatja a példányokat (`instance`, `instance_no`), az `add_to_sheet` `instance_of` mezője példányt készít, az `edit_sheet` `detach: true` leválaszt.

## 2026-12-09 késő este – megjegyzés a sima doboz alatt

- **Megjegyzés a sima doboz alatt:** a helyi menü „Megjegyzés szerkesztése” gombjával a sima doboz is kaphat megjegyzést a doboz alatt, ugyanúgy, mint a fájldoboz (sima szöveg, helyben szerkeszthető; Enter ment, Shift + Enter új sor, Esc elvet). A letöltött SVG-n és az előnézeten is látszik. Linkes (előnézetes) dobozon nem jelenik meg.
- **AI-hozzáférés (MCP):** a `read_sheet` mutatja, az `edit_sheet` írja a sima doboz megjegyzését (`comment`).

## 2026-12-09 este – AI-hozzáférés (MCP), új dobozalakok, hullámos vonal

- **AI-hozzáférés (MCP):** külső AI (Claude Code, Codex) egy projekten belül lapokat olvashat, hozhat létre és szerkeszthet a `/<projekt>/?mcp` végponton. Az Admin a Fiókom → AI-hozzáférés oldalon kapcsolja be; ugyanott készíthető és vonható vissza projektenkénti token (író vagy csak olvasó), másolható Claude Code és Codex paranccsal. Leírás: `server/docs/mcp.md`.
- **Amit az AI tud:** lap vázlatból öt elrendezéssel, dobozok és vonalak teljes megjelenése, témák és paletták, fájlok és ZIP feltöltése, weboldal (.web) írása és doboza, vonal a weboldal elemére, táblázat és grafikon, mappák és fájlok kezelése, Chat és Log, a lap képének megnézése.
- **Védelem:** az AI nem hozhat létre, nem nevezhet át és nem törölhet projektet; a törlés a lomtárba megy; a feltöltött weboldal JavaScriptje mindig adminisztrátori jóváhagyásra vár; az ember által kijelölt vagy más által közben módosított dobozt az AI nem írhatja felül.
- **„AI” jelzés:** az AI által írt Chat-üzenet és Log-bejegyzés a szerző neve mellett „AI” jelzést kap (Chat, Log, oldaltérkép).
- **Új dobozalakok:** letört sarkú (mind a négy sarok 45°-ban), levágott sarkú (a jobb alsó sarok), trapéz, kapszula.
- **Új vonaltípus:** hullámos; a hullámok száma a vonal hosszával nő.
- **Táblázat letöltése:** a CSV-export címe tartományt is fogad (`&range=A1:D50`).

## 2026-12-09 – Szerveres raszterezés a .web képekhez, üzenetsáv

- **Szerveres raszterezés (Admin → Szerveres raszterezés):** bekapcsolva a .web dobozok képét (pillanatkép, passzív kép, bélyegkép) a szerveren futó fej nélküli Chrome készíti – csak az Admin által engedélyezett projektekben. Ha a szerver nem tud képet adni, a szerkesztő kiírja az okot, és a böngésző készíti el. A szerveren a `deploy/install.sh` telepíti a renderelőt.
- **Korlátok:** az Admin panelen állítható, hogy összesen hány Chrome-folyamat futhat egyszerre (1–8), és projektenként hány kép várhat a sorban (1–50).
- **LowPerformance mód (L):** a kijelölt (vagy interaktív) élő .web doboz ilyenkor is fut, a többi áll.
- **Passzív .web doboz:** a vászon nagyítása közben a látható rész képe skálázódik, a valódi szeletek a mozdulat végén jönnek vissza (Safariban jóval simább); kicsinyítve fél felbontású szeletek töltődnek. Kijelölt passzív doboz fölött a görgő mindig a képet görgeti, a vásznat nem nagyítja.
- **Élő .web doboz:** átméretezés után a pillanatkép magától újrakészül; a horgonyra kötött, szabad végű vonal a doboz fölött marad, amíg a horgonya látszik; a jobb kattintás nem vált képre.
- **Üzenetsáv:** a szerkesztő minden üzenete alul középen, a gombsor fölött jelenik meg (legfeljebb a vászon fele széles, több sorba tördelve): sima üzenet, sárga figyelmeztetés, piros hiba (megszakadt kapcsolat, szerver).
- **Csak olvasható lap:** doboz vagy vonal húzására / dupla kattintására sárga figyelmeztetés jelzi, hogy a lap nem szerkeszthető (pl. nincs bejelentkezve).
- **Helyi menü:** a Live / Passive módváltó megnyomásakor azonnal bezárul.
- **Szöveg- és kódfájl doboz:** kijelöléskor a betűtípus, a sormagasság és a sortörés ugyanaz marad, mint kijelölés nélkül.

## 2026-12-08 – Villanásmentes élő frissítés

- **Oldaltérkép és főoldal:** élő frissítéskor csak az változik, ami tényleg más – egy lap szerkesztése után csak annak a kártyája, új üzenetnél csak az új csevegés-kártya, új ticketnél csak az új Log-sor; a többi kártya nem villan. A lenyitott mappák, a nyitott menü, a félig megírt üzenet és a csevegés görgetése megmarad.
- **Log oldal:** élő frissítéskor a sorok nem villannak.

## 2026-12-08 késő éjjel – Kártyacím, sötét mód, helyi menü az oldaltérképen

- **Kártyacím:** a lapkártya fölé víve a teljes cím kiemelt címkében látszik, a bélyegképpel együtt.
- **Sötét mód:** a lapok betöltéskor nem villannak fel világosan; a bélyegképek betöltés után nem töltődnek le újra.
- **Helyi menü:** a fájlok és mappák „⋯” gombja helyett jobb kattintásra, érintésre hosszú nyomásra nyílik a menü az egér / ujj helyén (billentyűvel: helyi menü gomb, Shift+F10). Szkript nélkül a gomb marad.

## 2026-12-08 éjjel – Oldaltérkép, Admin, Log és Chat

- **Oldaltérkép gombsora:** a Files gomb balra, a Feltöltés mellett.
- **Becsukható fájllisták:** a vászon alatt és a fa minden mappájában „Files (n)” blokk, alapból csukva; a Weboldalak alapból csukva, a Mappák nyitva. A nyitott / csukott állapot élő frissítés után is megmarad.
- **Bélyegképek:** élő frissítéskor nem villannak, a változatlan képek helyben maradnak; változott képnél a régi látszik az új betöltéséig.
- **Lábléc:** a verziószámos lábléc minden lapon az ablak alján van.
- **Csevegés:** az üzenetkártyák váltakozó háttérrel.
- **Admin, Felhasználók:** táblázatszerű lista (soronként egy felhasználó, oszlopfejléc, ikonos Törlés); az egymás melletti panelek egyforma magasak.
- **Log és Chat:** a Vissza gomb mindig a projekt oldaltérképére visz (a Fiókom oldalról nyitva is).

## 2026-12-08 este – JSON Schema részben kétirányú szerkesztése

- **Séma-konténer szerkeszthető:** a tulajdonság neve, típusa (`string`, `[integer]`, `string | null`, `$defs`-név = `$ref`), a `?` (elhagyható), az alapérték (`integer = 18`) és a konstans (`= "x"`) visszaíródik a `.json` sémába; új, törölt és áthúzott doboz is (a nem látható kulcsok – leírás, szabályok – vele költöznek), az enum-konténerben az értékek is. Változás nélkül a fájl betűre ugyanaz marad.
- **Biztonságos írás:** ha egy doboz nem írható vissza (elgépelt típus, átírt szabálysor), semmi sem íródik; a hiba a doboz nevével az „Újragenerálás” gombon látszik. Csak olvasható marad: a szabálysor, a `$defs` elemeinek neve, a `oneOf` / `anyOf` / `allOf` változatai.
- **Összefüggés-nyilak:** a `dependentRequired`, `dependentSchemas` és `if / then / else` szaggatott, feliratos nyíl a feltétel tulajdonságától az érintetthez (pl. `card → billing: requires`).
- **Szabálysor:** csak a típusra érvényes szabályt mutatja, a hatástalanokat `+N` jelzi.
- **Elrendezés a konténer aránya szerint:** álló séma-konténerben a tulajdonságok egymás alatt, a `$defs` jobbra; fekvőre húzottban egymás mellett, a `$defs` alattuk (lehetőleg a rá hivatkozó tulajdonság alatt). Egy belső doboz átméretezése csak a saját tartalmát rendezi újra.

## 2026-12-08 – Táblázat margó nélkül, álló vonalak kis nagyításon

- **Táblázat és CSV:** a táblázat bal és felső széle a doboz saját kerete (nincs belső margó). A doboz nem húzható nagyobbra a táblázatnál; kisebbre véve a táblázatot levágja, és görgetősáv jelenik meg. Az „Automatikus méret” egyszer, pontosan a táblázat méretére állítja a dobozt (a bal felső sarok helyben marad).
- **Kis CSV:** a 300 sornál rövidebb CSV nyugalomban is a szerkesztő rácsát mutatja, így kijelöléskor és szerkesztéskor nem ugrik.
- **Safari:** a táblázat, a CSV és a szöveg-, kód- és .md fájl a böngésző minimális betűméret-beállításától függetlenül ugyanúgy néz ki nyugalomban, kijelölve és szerkesztve.
- **Vonalak:** 15% alatti nagyításon a vonalak animációja áll.
- **Kis nagyítás:** 50% alatt a nem kijelölt dobozok tartalma nem görgethető, a görgő ott is a vásznat nagyítja (a görgetési helyzet megmarad). Safariban a nagyítás így nagy lapon is folyamatos.
- **Táblázat betűmérete:** a táblázat gyors eszközei között is van betűméret-választó (mint a CSV-nél).
- **Betűméret mindenhol egyformán:** legalább 10, a léptető 10-esével lép (13 → 20), kézzel bármilyen egész (pl. 12) beírható – doboznál, szöveg-, kód- és CSV-fájlnál, táblázatnál.
- **Táblázat zsugorodik:** ha a tábla kisebb lesz (sor / oszlop törlése, kisebb betű), a doboz magától követi; a „Tartalom a dobozhoz” kikapcsolásakor a doboz a táblázat saját mérete lesz.
- **Nincs böngészőmenü:** a szerkesztőben a jobb kattintás sehol nem hozza elő a böngésző saját helyi menüjét (a táblázatszerkesztőben ez beragadt pásztázáshoz vezetett).
- **„Tartalom a dobozhoz” táblázat:** átméretezéskor a doboz a táblázat arányát tartja, így a táblázat mindig teljesen kitölti (üres sáv nélkül, torzítás nélkül). A kapcsoló bekapcsolásakor a doboz a táblázat arányát veszi fel, az „Automatikus méret” a táblázat saját méretére állítja.

## 2026-12-07 este – A kijelölt doboz HTML-je külön rétegben

- **Szerkesztő:** a kijelölt vagy szerkesztett doboz tartalma (táblázat, szöveg- és kódfájl, grafikon, szerkesztőmezők) a vászon fölötti külön rétegben van, beágyazott SVG-HTML (`foreignObject`) nélkül; a dupla kattintás a kattintott cellát nyitja meg.
- **Safari:** a tartalomdobozok görgetősávja a böngésző saját sávja, és megfogva húzható (a korábbi saját rajzolású sáv megszűnt).

## 2026-12-07 délután – Séma-nézet, színezett .md ablak, átnevezés projektek között

- **JSON Schema séma-nézete:** a séma fájl dobozán „Séma-konténer létrehozása”, a konténeren „Séma-nézet” kapcsoló (csak olvasás): típus és szabálysor (`0..150`, `email`), a kötelező mező kitöltött, az elhagyható csak keret; enum-konténer, `$ref` nyíl a `$defs` konténeréhez.
- **.md külön ablak:** ugyanabban a lapfülben nyílik (visszatérés után a doboz nem marad zárolva); a forrás színezve szerkeszthető; a sima doboz szövege is szerkeszthető így („Szerkesztés teljes oldalon”).
- **Átnevezés:** mappa, lap vagy projekt átnevezésekor a többi projekt abszolút laplinkjei és a szerverre mutató webcímek is követik.
- **Kódszínezés:** JS-ben objektumkulcsok, JSX (`.jsx` is), `)` utáni reguláris kifejezés; Swiftben a `/…/` kifejezés; HTML-ben a `style` és az eseménykezelők tartalma is színes.
- **Gyors eszközök:** típusonkénti elrendezés (a kép mérete és kerete külön sorban, szövegfájlnál szín és háttér, a CSV-letöltés az utolsó sorban).
- **Safari:** a YouTube közös lejátszása a másik gép parancsára is elindul (némítva), a videó a dobozban marad; az aktív .web jobb klikkje után a szerkesztő visszakapja a fókuszt.
- **Szerkesztő:** a nyugalmi képes doboz görgetősávja egy mozdulattal kijelöl és görget; az új vonal visszavonható; a fájl átnevezése és publikus jele a többi nyitott lapon azonnal frissül.
- **Jelenlét:** a bezárt lapfül azonnal kilép, a vendég egyszer számít, az oldaltérképet szkript nélkül nézők is látszanak.
- **Oldaltérkép:** a más projektből webcímmel használt fájl nem kap „nincs lapon” jelet; a nagy oldaltérkép kisebb (a célmappa-lista egyszer kerül az oldalra).
- **Export:** a passzív .web kép minden látható szelete megjelenik; csak olvasó nézőnél a passzív .web is képet mutat.
- **Gyorsabb betöltés:** a statikus fájlok előre tömörítve (brotli / gzip) mennek ki.

## 2026-12-07 – .md külön ablakban, gyorsabb nagy lapok, struktúra-konténer

- **.md fájl külön ablakban (`?md=<doboz>`):** GitHub-nézet tartalomjegyzékkel, megosztható címmel olvasóknak is; a szerkesztő mellette a forrást látja élő előnézettel és összehangolt görgetéssel (mentés gombbal, Ctrl/Cmd+S-sel és magától). 1000 sor fölött a szerkesztő Szöveg panelje ezt ajánlja. A 100 KB-nál nagyobb .md doboz kijelölve sem ad többé hibát.
- **Struktúra-konténer:** a dobozok mérete a megjelenő tördeléshez igazodik (nincs kilógó szöveg, nincs üres sor); a 4096-os méretkorlát közelében tömörebb az elrendezés, fölötte a legnagyobb belső konténerek maguktól összecsukódnak (a kézzel kibontott nyitva marad). A forrás változását csak a változtató szerkesztő menti vissza.
- **Tartalmas dobozok nyugalomban:** a szöveg-, kód-, táblázat- és CSV-dobozok nyugalomban a szerver képét mutatják (gyorsabb nagy lapon); a nagy CSV csak a látható sorokat rajzolja ki.
- **Csoport és konténer húzása:** a sok dobozos kijelölés és a konténer a tartalmával akadás nélkül mozog.
- **Gyorsabb főoldal, oldaltérkép és export:** a szerver kérések között gyorsítótáraz; a letöltött SVG és az előnézet ismételt elkészítése kb. kétszer gyorsabb.
- **Élő .web ablak:** a megnyitott aloldal és a görgetés a projektben mentődik, mindenki ugyanott nyitja meg.
- **Átnevezés és lomtár:** lap vagy mappa átnevezésekor / áthelyezésekor a Log `@/…` hivatkozásai is követik; lomtárból visszaállított fájlnál a többi lap érintett dobozai is visszaállnak.
- **Vendég:** belépés nélkül nincs lézer- és filcgomb.
- **Témák:** egyik témában sincs háttéranimáció (a Liquid Glass aurorája álló).

## 2026-12-06 – Nagy kép és hang mentése a szerkesztőben

- **Nagy kép és hang a vásznon:** a szerkesztőbe húzott 12 MiB fölötti kép és hang doboza most mentődik is (eddig újratöltés után eltűnt). Ha a mappában már van ilyen nevű fájl, az új sorszámot kap („név 2.png”), mint a kisebb médiánál; a többi fájltípus foglalt névre továbbra sem töltődik fel.

## 2026-12-06 – Esti kör: Chat és Log, nagy fájlok, oldaltérkép, szerkesztő

- **Chat oldal:** visszafelé lapozható (1000 üzenetes lapok), a saját (adminnak bármely) üzenet törölhető, és a kijelölt üzenetek a Logba küldhetők (új ticket vagy hozzászólás), mint a szerkesztő csevegőjéből.
- **Nagy fájl a szerkesztőbe húzva:** 12 MiB fölött (legfeljebb 4 GiB) streamelve kerül a lap mappájába; a kép és a hang médiadoboz lesz, a többi dokumentumdoboz.
- **Új mappa a vászonról:** a szerkesztő vászonmenüjéből almappa hozható létre, és a mappa fájljai a vászonra tehetők. A mappa fájljait a főlap saját zárolása mellett is kezelheti a szerkesztő; a zárolás felirata „Projekt zárolása” a főlapon, máshol „Lap zárolása”.
- **Áthelyezett / átnevezett lap:** a nyitott szerkesztő értesítést kap, és az új címre vált.
- **.web átnevezése:** ha valaki kijelölve tartja a dobozt egy másik lapon, ott a link nem frissül – a szerkesztő és az oldaltérkép megnevezi ezeket a lapokat.
- **Oldaltérkép és főoldal:** gyorsabb nagy projekten; a főoldal is ritkítva frissül élőben (3 mp csend, legfeljebb 10 mp); az oldaltérkép a mélyebb mappaszintek változására is frissül; a csak olvasó tagok és a vendégek is látják a projekt állapotát; a résztvevők listájában a megjeleníthető név látszik.
- **Markdown:** a .md GitHub-nézetében a csak képekből álló bekezdés képe mindenhol (szerkesztő, előnézet, letöltött SVG) ugyanakkora, 16:9-es helyen áll; füzetlapon a táblázat és a kép a sorközhöz igazodik; forrásnézetben a ki nem férő szöveg utolsó sora „…” jellel végződik.
- **Kódszerkesztés:** nagy kódfájlban is gyors a gépelés; Shift+Tab csökkenti a behúzást, több kijelölt sor együtt húzható be / ki; a közös könyvtár kódfájljai is színezve látszanak.
- **Konténer:** az objektum-konténerbe húzott név nélküli doboz automatikus kulcsot kap („mező 1”); konténeren belül a dobozok olvasható szövegszíne a konténer színéhez igazodik.
- **YouTube:** a link kezdési ideje (`t=`, `start=`) és lejátszási listája (`list=`) a lejátszónak is átmegy.
- **Előadás:** az előadó Enter-lenyomása egysoros mezőben a követőknél is elküldi az űrlapot.
- **Letöltött SVG és előnézet:** kisebb fájl (a kép és a letöltési link csak egyszer ágyazódik be); az előnézetben a közös könyvtár képei és a külső link tárolt előnézeti képe is látszik, és frissül, amikor utólag letöltődik.
- **Log és Fiókom:** a meghívott tag postafiókjába a projekt már a meghíváskor bekerül; nyilvános projektnél a nem tag olvasók postafiókja is frissül; az admin a Fiókomban minden projekt postafiókját látja.
- **Bejelentkezés:** a Google-fiók a Google saját azonosítójához is kötődik (e-mail-cím-változás után is felismeri, más fiókhoz kötött azonosítót elutasít).
- **Üzemeltetés:** új `--trust-proxy` kapcsoló (fordított proxy mögött a jelszópróba-korlát a kliens címével számol); a szerkesztő, a külön ablakos szövegszerkesztő és a Log is jelzi a szerver újraindulását.

## 2026-12-06 – Megbeszélt döntések: fájlok áthelyezése, közös YouTube, GitHub-nézet a dobozon, webbetűk

- **Fájl és mappa áthelyezése:** az oldaltérképen a fájl és a teljes mappa áthelyezhető egy másik mappába a projekten belül (szkript nélkül is); a hivatkozások és jogok követik.
- **YouTube közös lejátszás:** az egyik szerkesztő indítása, megállítása és tekerése a többieknél is megtörténik.
- **GitHub-nézet a doboz szövegére:** a Szöveg panelen (és a gyors eszközök között) kapcsolható; füzetlapon a GitHub-nézet a füzet soraihoz igazodik.
- **Külső webbetűk:** .web importnál a Google Fonts / Bunny Fonts / Fontshare betűk a .web `_betuk/` mappájába másolódnak, így hálózat nélkül és CORS-korlát nélkül is betöltődnek.
- **Táblázat és CSV szerverképe:** a letöltött SVG és az előnézet sormagassága és görgetése a szerkesztőével egyezik; a CSV és a táblázat sorkorlátja nagyobb, „Tartalom a dobozhoz” illesztésnél minden sor látszik, skálázott szerkesztésnél a fejlécsávok nem zsugorodnak.
- **Szerkesztő:** 35% alatti nagyításnál a doboz megfogása elsőbbséget kap a vonalvég fogójával szemben; a linkes doboz neve is látszik; az S / G / L eszközváltás rövid visszajelzést ad; a képernyőn kívüli dobozok animációja szünetel; az új doboz színe az utoljára létrehozotté; a háttér nélküli gombok halvány hátteret kapnak; a Minimalist téma „Kiemelés” árnyéka halványabb.
- **Rajzeszközök:** a filcrajz megmarad a később belépőnek is; Esc-re a lézer nyoma mindenkinél azonnal eltűnik.
- **Konténer:** újragenerálás után a megnőtt konténer eltolja a szomszédait, a struct elemei kitöltik a szélességet, ráhúzáskor a kint lévő csomópontokat is befogja.
- **Fiók és jelenlét:** a Fiókomban megjeleníthető név állítható és a saját Google-fiók összeköthető / leválasztható; a kurzormegosztás fiókonként tárolódik; a jelenlévő felugró ablaka koppintásra is nyílik; főoldalra csak a létrehozó és az admin rögzíthet; csoport átnevezésekor a régi Log-jegyek is az új nevet kapják.
- **Szkript nélkül:** a Log csak olvasható listaként, a projekt ZIP-importja sima űrlappal is működik.
- **.web az oldaltérképen:** átnevezhető, lomtárba tehető, nyilvánossá tehető; a bélyegkép a `preview.png` cseréjekor is frissül. Az élő oldalon az Alt + jobb klikk a böngésző menüjét adja, az élő oldal csak lenyomásra / mozdulatra áll meg.
- **Fájlok:** a közvetlen címen megnyitott PDF letöltésként jön; a kártyák és linkdobozok előnézete .webp; új kódnyelv: XML / SVG.
- **Üzemeltetés:** a `daemon.sh` csere előtt próbaindítja az új változatot; az admin oldal jelzi a kevés lemezterületet és a sikertelen mentést.

## 2026-12-06 – Doboz szerkesztése a megjelenés szerint

- **Szerkesztésbe lépve nem mozdul:** a szöveg végi üres sor nem emeli fel a szöveget, a sor végi szóköz nem tolja el a középre / jobbra igazított sort.
- **Safari:** a sorkizárt szöveg szerkesztés közben is sorkizárt.
- **Kerek betű Keret nélküli illesztett dobozban:** az „O”, „Ő”, „S” alja nem lóg ki a dobozból, szerkesztéskor nem vágódik le.

## 2026-12-06 – Keret nélküli illesztett doboz szerkesztése

- **Nagy betű írása:** Keret nélküli, a dobozhoz illesztett (AutoSize) dobozban szerkesztéskor a betű a helyén marad, nem csúszik fel és nem vágódik le; üres dobozban a kurzor a doboz magasságú.
- **Safari:** gépeléskor a nézet nem ugrik el (ha a doboz alja a képen kívül van), és utána a pásztázás és a rács sem csúszik el.

## 2026-12-05 – Szövegfájl keret nélkül gomb nélkül; teljes megjegyzés; felirat a vonalban

- **Szövegfájl doboz** (.txt, .md, .json stb.): a gyors eszközökből kikerült a keret ki/be gomb; a régi „keret kikapcsolva” beállítás nem hat, a doboz kerettel jelenik meg.
- **Fájlnév szerkesztése:** a gomb ikonja ugyanaz, mint a doboz Név szerkesztése gombjáé.
- **Új vonal:** húzással létrehozva a felirat alapból a vonalban áll.
- **Megjegyzés a doboz alatt:** minden sora látszik – nincs sorkorlát („…”), nincs megjegyzés-buboréksúgó és elhalványítás. Buboréksúgó csak a doboz saját szövegéhez nyílik, ha az nem fér el.

## 2026-12-05 – Doboz: betűméret 20, gyors eszközök egy sorban, Keret nélkül kis margóval

- **Nincs összecsukás:** a doboz „Összecsukás (csak az első sor)” gombja megszűnt; ha a szöveg nem fér el, a doboz magától rövidít („…”).
- **Egy sorban:** a gyors eszközökben a link, a tag, a log és a törlés gombja egy sorban áll.
- **Betűméret:** új doboz betűmérete 20; a Betűméret mező léptetője 10-zel lép, kézzel bármilyen méret beírható.
- **Keret nélkül:** a szöveg oldalanként 1 egységnyi margóval tölti ki a dobozt.
- **Keret nélkül, Szöveg a dobozhoz:** a betűk látható része tölti ki a dobozt (nem a sormagasság), egy nagy betű a doboz széléig ér.
- **Buboréksúgó:** háttere a doboz látott színe (Keret nélkül a vászoné), a szöveg ahhoz olvasható színű.

## 2026-12-05 – Szerkesztés a megjelenés szerint; Keret nélkül; olvasható nevek

- **Keret nélkül:** a doboz háttérmódjai (Üres, Áttetsző, Kitöltött) kikerültek a helyi menüből, egyetlen kapcsoló maradt: „Keret nélkül” – se keret, se háttér, a szöveg szabadon a vásznon. A régi üres / áttetsző doboz kitöltöttként jelenik meg. Ilyen dobozon a Kiemelés nem rajzol árnyékot, csak legfelülre hozza a doboz szövegét és nevét.
- **Olvasható név és megjegyzés:** a doboz neve, a fájlnév, a megjegyzés és a doboz alatti szövegek színe automatikus – világos vásznon sötét, sötéten világos.
- **Szerkesztés a megjelenés szerint:** a doboz szövege és a Markdown-fájl a megjelenítés betűjével, méretével, sorközével és sorigazításával szerkeszthető (címsor nagyobb, kód egyenközű); a „Markdown forrásnézetben” beállítás továbbra is egyenközű forrást mutat. A .md fájldoboz formázott nézete is követi a beállított betűméretet.
- **Új doboz első sora:** írás közben a doboz jobbra nő az első betűtől (legalább 64 képpont), a bal széle helyben marad.
- **Írás közben nincs gyorsbillentyű:** szöveg, megjegyzés, név vagy felirat írásakor a globális gyorsbillentyűk nem élnek (csak a Ctrl+S ment).
- **Dupla / tripla kattintás:** a dupla kattintás a kattintás helyére teszi a kurzort, a gyors harmadik kattintás a doboz teljes szövegét kijelöli.
- **Betűméret:** legalább 10; kis méreten a tördelt szöveg nem lóg ki a dobozból.
- **Több szóköz:** a doboz szövegében és nevében a szavak közti több szóköz megjelenítéskor is megmarad, mint szerkesztéskor.

## 2026-12-05 – Új doboz: rögtön írható, háttérmező nélkül

- **Azonnal írható:** új doboz vagy objektum létrehozásakor a szöveg / megjegyzés rögtön írható, a vászonra tett kitöltött hátterű mező nélkül. Sima doboznál (és másolatnál) a szöveg a dobozon íródik; fájl-, táblázat-, kép-, grafikon-, link- és .web doboznál a megjegyzés a doboz alatt, a saját helyén (Enter ment, Shift + Enter új sor, Esc elvet). A „Megjegyzés szerkesztése” gomb is így nyitja. (Az előző, „Nem nyílik meg a megjegyzés” viselkedés helyett.)
- **Csomópont és vonal:** új csomópont felirata és új vonal címkéje is rögtön írható, háttér nélküli mezőben a helyén.
- **Doboz szövegének írása a dobozon:** követi a doboz igazítását (balra / középre / jobbra); az Enter befejezi és elfogadja az írást, a Shift + Enter új sort kezd.

## 2026-12-05 – Tartalmas doboz létrehozása

- **Nem nyílik meg a megjegyzés:** új fájl-, táblázat-, grafikon-, link- vagy .web doboz létrehozásakor (feltöltés, beillesztés, húzás) a megjegyzés nem kerül magától szerkesztésre, a doboz kijelölve marad; csak új sima dobozon írható rögtön a szöveg. A megjegyzés a gyors eszközök „Megjegyzés szerkesztése” gombjával nyitható.

## 2026-12-05 – Vonalhúzás egyezően minden felhasználónál; görgethető dobozba kötött vonal

- **Vonalvég áthelyezése:** a többieknél maga a vonal mozog (nem egy másolat); új vonalnál mindenki ugyanazt az előnézetet látja. A szabad vég simítva halad (a mozgás központi ütemével, `--rate`); kikapcsolható: `tnPerf.wireLerp: false`. Elengedés után nem marad ott a régi vonal.
- **Vonal kettéválasztása** (Ctrl + húzás a vonalon, új csomópont) a többieknél is látszik, húzás közben is.
- **Görgethető tartalmú doboz** (szövegfájl, kód, Markdown, CSV, táblázat, passzív .web): a Ctrl-lal belülre kötött vonalvég a tartalom helyéhez kötődik – követi a görgetést, kigörgetve a vonal a doboz mögé kerül.

## 2026-12-04 – Közös vonalhúzás

- **Látszik a húzott vonal:** amíg valaki vonalat húz (új vonalat vagy egy vonal végét helyezi át, bármely dobozok között), a többi szerkesztő a húzó színével látja; elengedéskor vagy megszakításkor eltűnik.
- **Élő .web dobozon belül:** az oldal elemére kötött vonal a többieknél is az elemnél áll (eddig a doboz szélére esett), húzás közben is.

## 2026-12-04 – Simított távoli görgetés

- **Simított görgetés:** aki egy dobozt fog (vagy előadáskor az előadó) görget, a többieknél a tartalom egyenletesen halad, nem ugrál – szövegfájl, CSV, táblázat, passzív és élő .web dobozon. Kikapcsolható: `tnPerf.scrollLerp: false`.
- **Egységes ütem:** a görgetés jelzése a mozgás központi ütemével megy (`--rate`, alapból 100 ms; eddig fájlnál 50, élő oldalnál 200 ms).

## 2026-12-04 – .web doboz: helyi menü, kijelölés, görgetősáv

- **Helyi menü:** a háttér mód, a keret ki/be és vastagsága, valamint a megjegyzés elrejtése kikerült; a Megjegyzés szerkesztése mellett az igazítás és a NAGYBETŰS gomb; elöl egy **Újratöltés** gomb (a böngészők ikonjával; az oldal a kezdőlapjáról töltődik újra) a korábbi Újratöltés és Kezdőlap helyett; a Weboldal neve (ceruza) a sor végén.
- **Kijelölés kerete:** a .web doboz kijelölése a tartalom fölött látszik (jobb klikk és helyi menü mellett is, nem csak interaktív állapotban).
- **Görgetősáv:** a megfogása kijelöli a dobozt; a sávval görgetett hely a többi szerkesztőnél is azonnal látszik. Safariban a passzív doboz saját görgetősávja a doboz szélén áll és látszik.
- **Jobb klikk** az élő oldalon nem kijelölt dobozon is a szerkesztő menüjét nyitja.
- **Kijelölés kinézete:** a .web doboz kijelölése a sima dobozéval egyezik (a téma kijelölt kerete, fényudvara; a többieké az ő színükkel pulzáló glow).
- **„Rendering…” mindenkinél:** élőből passzívba váltáskor a többi szerkesztőnél is elhalványul az élő ablak, középen a felirattal.
- **Egy kijelölt állapot:** az élő doboz interaktív állapotának külön kék körvonala megszűnt – kijelölve egyetlen keret látszik, színe és vastagsága a sima dobozé (a doboz színéből).
- **Élő görgetés szinkron:** aki a .web dobozt fogja (kijelölte), annak élő oldalán az aloldal és a görgetés a többi szerkesztőnél is ugyanígy látszik – nem csak előadáskor.

## 2026-12-04 – .web doboz: aktív és passzív mód, görgethető teljes oldalas kép (`webplain` ág, kísérlet)

- **Két mód:** a .web doboz aktív (élő weboldal) vagy passzív (az oldal görgethető képe); egy gomb vált köztük, amely a cél módot mutatja (élő dobozon kép ikon, passzív dobozon lejátszás ikon – „Live módra váltás”); a doboz neve előtt a mód ikonja. Képkészítés közben az oldal elhalványul, „Rendering…” felirattal. A régi „előnézet” mód és a Megjelenés kapcsoló megszűnt; a kép nélküli passzív doboz képe magától elkészül.
- **Teljes oldalas kép:** a passzív doboz a teljes oldal képét mutatja, görgethetően (a széles oldalnál vízszintesen is); a vonalak a képen lévő elemekhez köthetők és követik a görgetést. A kép nyugalmi állapotról készül: a görgetésre megjelenő elemek látszanak, a rögzített rétegek nem terülnek szét.
- **Szeletek:** a hosszú vagy széles oldal képe 4096 × 4096 képpontos szeletekben, élesen mentődik; a szeletek a `_kepek/.slices` rejtett mappába kerülnek, az oldaltérképen nem látszanak.
- **Tartalékkép:** a feltöltés gombja kikerült a doboz eszközei közül (a meglévő tartalékképek továbbra is látszanak).

## 2026-12-04 – .web doboz: mindig látható oldal, automatikus kép, előadás-szinkron

- **Nincs képcsere:** a lap megnyitásakor minden élő weboldal-doboz betöltődik; a kijelölésből kikerült oldal megállítva, de láthatóan marad a dobozán – visszaváltáskor nem villan, nem változik a betű, nem tűnik el kép. Kép csak akkor látszik, ha a memóriakeret betelt.
- **Automatikus kép:** ha egy weboldal-doboznak nincs képe (vagy törölték), az első betöltés után magától elkészül – nincs üres doboz és üres bélyegkép. A böngészőben tartott saját előnézet megszűnt.
- **A kép helye:** dobozonként a weboldal mappájában (`oldal.web/_kepek/<lap>~<doboz>.webp`): kívülről linkelhető, az oldaltérképen látszik és lomtárba tehető. A „Pillanatkép törlése” gomb megszűnt, a fényképezőgép mindig új képet készít.
- **Tartalékkép:** a doboz eszközei között feltölthető egy kép (pl. képernyőfotó), amely akkor látszik, ha az oldal nem tölthető be, vagy nincs készített kép.
- **Megbízhatóbb képkészítés:** megvárja az oldal képeit, újrapróbálja az átmeneti hibát, Safariban ellenőrzi, hogy a beágyazott képek megjelentek.
- **Beemelés:** a beemelt weboldal-doboz rögtön élő, és nem nyílik meg rajta a megjegyzés szerkesztése.
- **Kigörgetett horgony:** az oldal egy elemére kötött vonal a doboz mögé kerül, ha az elem a görgetés miatt nem látszik (a dobozon kívül továbbra is látszik).
- **Előadás:** a követők a weboldalon ugyanazt látják, mint az előadó – a görgetés elemhez kötve megy át, a kattintások és a mezőkbe írt értékek lejátszódnak; új **Weboldalak újraszinkronizálása** gomb az előadónál.

## 2026-12-04 – Hosszú .web doboz; Mappák szekció és számok az oldaltérképen

- **Hosszú, keskeny weboldal:** a .web doboz hosszabb oldala legfeljebb 16 000, a területe legfeljebb 4096² (pl. 1000 × 16 000); eddig 4096 × 4096 volt. A pillanatkép élessége a mérethez igazodik. A többi doboz korlátja nem változott.
- **Mappák szekció:** becsukható, mint a Weboldalak; a lomtárba tett mappa újratöltés nélkül eltűnik.
- **Számok zárójelben** az oldaltérképen: Mappák (3), Weboldalak (2), Lomtár (1), a mappa sorában `(2 lap, 3 fájl)`, a Tickets sorában is.

## 2026-12-04 – Oldaltérkép: gombsor, Szerkesztők, sávos listák, Weboldalak szekció

- **Gombsor a fejléc alatt:** az Új munkalap, Új mappa és Feltöltés egy sorban a jobbra igazított Projekt beállítások, Files és Lomtár gombokkal.
- **Szerkesztők:** a Felhasználók helyett. A felirat gomb, a Projekt beállítások Szerkesztők kezelését nyitja; alatta a projekt tagjai – aki most a projektben van, gomb, a többi sima, kattintható név (megemlítés a csevegésben).
- **Sávos listák:** a fájl- és weboldallisták sorai váltakozó háttérrel, rámutatva az egész sor kiemelődik; a weboldalak külön, becsukható **Weboldalak** szekcióban.
- A kijelölt (fő) lap kártyáján nincs többé kék keret.

## 2026-12-03 – Weboldal frissítése, .web mappa az oldaltérképen, önálló .html

- **Weboldal frissítése** (feltöltés ikon a .web doboz eszközei között): a meglévő weboldal ZIP-pel vagy mappával teljesen cserélhető (a régi változat a projekt lomtárába kerül), fájlokkal összefésülhető (az azonos nevű fájl cserélődik, az új bekerül, a többi marad). A doboz, a link, a név, a publikus jog és a vonalak maradnak; a nyitott szerkesztőkben az oldal újratöltődik.
- **Önálló .html:** a vászonra vagy az oldaltérképre feltöltött `.html` / `.htm` saját `.web` mappát kap (a fájl az eredeti nevén), a vásznon webdoboz lesz.
- **A .web mappa az oldaltérképen:** a fában a weboldal mappaként lenyitható (almappák, fájlok). Kezelési joggal minden elem „⋯” menüjéből: **Feltöltés ide**, **Új mappa**, fájlon **Csere…** (a régi nevén), **Átnevezés**, **Lomtárba**; fájl a weboldalra vagy egy mappájára ejtve is feltölthető. A lomtárba tett elem a projekt lomtárából visszaállítható.
- **Nem kell `.web` a névbe:** a weboldalt a tartalma alapján ismeri fel a rendszer; az `oldal.web.zip`-ből `oldal.web` lesz. Az oldaltérképre feltöltött weboldalas ZIP is .web lesz, nem sima fájl.

## 2026-12-03 – .web közös képek, oldaltérkép frissülése

- **Megbízható .web képek:** a projektmappából (`../`) hivatkozott, több oldal közös képei nem villannak és nem maradnak ki. Hiányos képet (átmenetileg le nem tölthető kép vagy stílusfájl) a böngésző nem tárol el, később újra elkészíti; a pillanatkép ilyenkor nem mentődik, hibaüzenet jön. A doboz képe újra készül, ha a .web mappa bármely fájlja vagy a használt közös projektfájl változik.
- **Szerverfrissítés után is:** a nyitott szerkesztő .web oldalai a szerver újraindítása után is betöltik a képeiket; a .web fájlok a böngésző gyorsítótárából jönnek (változás esetén frissen).
- **Oldaltérkép:** új vagy törölt pillanatkép után a lap bélyegképe néhány másodpercen belül frissül, akkor is, ha valaki éppen a lapon dolgozik.

## 2026-12-03 – Szkriptes .web jóváhagyás, .web doboz eszközei

- **JavaScript csak adminisztrátori jóváhagyással:** a .web oldal saját szkriptje (`<script>`, `.js`, `onclick=`, `eval`) csak akkor fut, ha egy adminisztrátor jóváhagyta; addig az oldal szkript nélkül látszik. A jóváhagyás a mappa tartalmához kötött: bármilyen változás után újra jóváhagyásra vár. Jóváhagyva is csak a .web mappa saját szkriptjei futnak, a `../` hivatkozással elért fájloké nem. Adminisztrátor feltöltése (ZIP, projektcsomag) eleve jóváhagyott; a meglévő szkriptes oldalak az első indításkor egyszer jóváhagyódnak.
- **Jelzés és jóváhagyás:** a szkriptes .web doboz link-neve előtt `</>` ikon áll (narancs: jóváhagyásra vár). Jóváhagyni a doboz **JavaScript** gombjával vagy az adminoldal **Szkriptes weboldalak** paneljéről lehet; a várakozók száma az Admin gomb jelvényén látszik.
- **.web doboz eszközei:** a Megnyitás íves nyilat kapott; az „Előnézet generálása” kapcsoló és a ✕ linktörlés megszűnt. A **Törlés** (kuka) megkérdezi, hogy csak a doboz (link) törlődjön, vagy a weboldal mappája is a lomtárba kerüljön. A **Publikus** (pillangó) a kuka mellé került (fájldobozon is); a Pillanatkép törlése áthúzott fényképezőgép.

## 2026-12-03 – Jelenlét, oldaltérkép, Chat oldal, előadás

- **Chat oldal:** `/<projekt>/?chat` – a projekt teljes csevegése (legutóbbi 1000 üzenet) nagy képernyőn, napokra bontva, kereséssel, élő frissítéssel és küldéssel. Az oldaltérkép csevegés-szekciójának fejléce a **Chat** gomb, amely ide visz.
- **Oldaltérkép:** a Projekt beállítások, Files és Lomtár gombok a fejléc alatt, a lapok fölött; a mappák és fájlok „⋯” gombja a név bal oldalán; a Log fejléce a **Tickets** gomb, utána az olvasatlan és kitűzött bejegyzések száma.
- **Jelenlévők:** a saját név nem látszik (a szerkesztő jobb alsó sarkában és az oldaltérkép Felhasználók listájában sem). A gomb fölé állva felugró ablak mutatja, hol van a felhasználó (lap, szerkeszti / nézi, oldaltérkép, Chat oldal), és ha a gomb szürke, miért (a lapja nincs előtérben).
- **Kurzormegosztás:** egyetlen megjelenés (nyíl + avatar + név), alapból bekapcsolva; a választható módok (csak avatar, avatar + nyíl) és a kurzorgomb menüje megszűnt.
- **Előadás:** ha az előadó lapot vált (fejléc-léptető vagy link), a csatlakozott követők is átlépnek, és az előadás az új lapon folytatódik. Az előadás sávja a fejléc alá került.
- **.web doboz:** a görgő csak a kijelölt és aktív (interaktív) oldalt görgeti; üres vászonra vagy másik dobozra kattintás és Esc után azonnal nem görget, a vásznat nagyítja (kijelölt, nem aktív dobozon is). Az Esc a kijelölést is megszünteti; jobb klikk az aktív oldalon a szerkesztő helyi menüjét nyitja. **Javítva:** a görgetősávon a jobb klikk a böngésző menüjét nyitotta, és a vászon húzó állapotban maradt – most a szerkesztő menüje nyílik.
- **Jelenlévők a szerkesztőben:** a projekt máshol (másik lapon, oldaltérképen, Chat oldalon) lévő bejelentkezett jelenlévői is látszanak, szürkén; a felugró ablak mondja meg, hol vannak. A jelenlévő-sor és az alsó eszköztár nem görget: szűk helyen csak az avatarok látszanak.
- **Csomópont:** létrehozáskor nem nyílik meg a címke / megjegyzés írása.
- **.web biztonság (Safari):** a .web oldal Safariban sem ér el külső címet (Google Fonts, CDN, külső kép vagy adatküldés) – eddig a Safari a homokozóban ezt átengedte. A ThinkNodes saját lapjai nem ágyazhatók be iframe-be, csak a .web.
- **Javítva (Safari):** aktív .web oldal elengedése után a billentyűk az oldalnál ragadtak; a .web doboz képén más betű látszott, mint élőben.
- **Javítva:** Safariban a .web dobozon két görgetősáv látszott (az oldal natív sávja a szerkesztő saját sávja mellett), és a jobb felső sarokban egy kis csúszka ott maradt.

## 2026-12-03 – Mozgásküldés üteme

- **`--rate:MS` alapértéke 100 ms** (eddig 50): a húzás közbeni előnézet legfeljebb 10-szer megy ki másodpercenként.

## 2026-12-03 – Új címrendszer

- **A lapot a query adja:** az útvonalban csak mappa (`/projekt/sub/`), fájl és `.web` áll. Kérdés nélkül a mappa főlapja nyílik a szerkesztőben, a többi lap `?page=<lap>`, az oldaltérkép `?map` (`&page=<lap>`: a lap kártyája kijelölve). Lap nélküli mappa címe az oldaltérkép.
- **Log és fájllista:** `/<projekt>/?log` és `/<projekt>/?file` (a `log` és a `files` név felszabadult, lapnak és mappának is adható).
- **Rövid kulcsok:** `dl` (letöltés), `txt` (szövegfájl ablaka), `tab` (`set`, `pw`, `ava`, `chat`), `bin`, `team`, `err`, `ok`.
- **Laplinkek** a `/open?path=<útvonal>` címen át nyílnak: a szerver a mappa vagy a lap címére irányít.
- **A főoldal és a Fiókom oldal projektkártyája** az oldaltérképre visz; az oldaltérkép lapkártyája a lap szerkesztőjét nyitja.
- **A régi címek megszűntek, átirányítás nélkül (404):** `/edit/…`, `/projekt/lapnév`, `?sheet=`, `?list`, `?viewer=`, `?download`, `/projekt/log`, `/projekt/files`, valamint az átnevezett lapok, mappák és az ASCII-névátállítás előtti nevek régi címe.
- **Javítva:** az oldaltérképen a mappára vagy a Fel gombra kattintva az oldal újratöltött a helyben lapozás helyett.
- **Közösségi előnézet a lap címén is:** a publikus lap szerkesztőre mutató linkje megosztva a lap címét és képét mutatja (eddig csak az oldaltérkép).

## 2026-12-03 – Megtekintő megszűnt, oldaltérkép csak bélyegképekkel

- **A megtekintő mód megszűnt:** a lap címe mindig a szerkesztőt nyitja (aki csak olvashatja, annak olvasható módban); a régi `?viewer=live` / `?viewer=static` címek a szerkesztőbe visznek. JavaScript nélkül a szerkesztő a mappa oldaltérképére irányít.
- **Oldaltérkép nagy vászon nélkül:** csak a lapok bélyegképei; a kártyára kattintva a lap szerkesztője nyílik meg (a kijelölés és a `?sheet=` nézet megszűnt).
- **Letöltés a kártya helyi menüjéből:** Letöltés: SVG / ThinkNodes / Text – mindenkinek, aki a lapot olvashatja.
- **Bélyegkép csak üres lapnál frissül:** amíg valaki bent van a lapon, a bélyegkép a régi marad; az utolsó kilépésekor azonnal elkészül.
- **Javítva:** sötét módban az áthelyezett vagy frissen szerkesztett lap bélyegképe üres maradhatott (a kép címe csak a világos változatot követte).
- **Szkript nélkül** a lap műveletei (átnevezés, főlap, rejtés, zárolás, lomtárba) már nem érhetők el az oldaltérképen.
- **Élő weboldal csak a kijelölt dobozon** (próbaképp): élő ablakot csak a kijelölt és az interaktív .web doboz kap, a többi a képét mutatja (`tnPerf.webAll: true`: a régi működés).
- **Több .web ablak marad a memóriában:** a kijelölésből kikerült élő ablak megállítva és rejtve megmarad (újra kijelölve azonnal folytatja); a korábbi 3-as korlát helyett memóriakeret szab határt (`tnPerf.webBudget`, MB). Öt perc háttérben töltött idő után az ablakok kiürülnek.
- **A .web doboz előnézete saját kép:** minden böngésző magának készíti és helyben tárolja (újranyitáskor azonnal megvan); a szerverre nem kerül fel, más felhasználó képét senki nem látja. Megosztott kép csak a **pillanatkép** (új ikon: fényképezőgép) – ezt látja mindenki, és ez kerül az exportba és az oldaltérképre.
- A lapoldal letöltés gombja már nem frissít előnézetet a letöltés előtt; pillanatkép nélküli .web doboz az exportban a mappa saját képét vagy a helyettesítő kártyát mutatja.
- **Javítva:** előadás követésekor a vezető .web dobozának görgetése és aloldala a követőknél is beáll (a doboz náluk felébred).
- Megszűnt a `tnPerf.webAll`, `webRest`, `webFreeze` és `webLimit` kapcsoló (a régi, több élő ablakos működés).
- **Javítva:** az alvó .web dobozba később behúzott, belső elemre kötött vonalak eltűntek (a doboz szélére estek); a .web előnézete most a hiányzó elemhelyekkel újra elkészül.
- **Belső elemre kötött vonalak mindig látszanak:** interaktív .web dobozon is az oldal fölött rajzolódnak.
- **Görgetés megmarad elalváskor:** a kijelölésből kikerülő .web doboz a görgetett (vagy aloldali) állapot képét mutatja, nem ugrik a lap tetejére; újra kijelölve ott folytatódik. A kép csak az adott böngészőben él.
- **Javítva:** .web doboz húzásakor a görgetősáv a vásznon maradt.
- **Más felhasználó mozgatása simán látszik:** a mozgatott doboz az üzenetek között egyenletesen halad, nem ugrál (`--rate:100` mellett is).
- **.web doboz három állapota:** a kijelölt doboz él; a kijelölésből kikerült a memóriában marad megállítva (nem töltődik újra, a görgetés és az aloldal megmarad; legfeljebb 3 ilyen); a többi a képét mutatja. A három állapot képe egyezik.
- **Javítva:** a .web doboz képe más elrendezést mutatott, mint az élő oldal (elcsúszott tartalom, más háttér).
- **Javítva:** görgethető élő .web doboz a jobb oldali sarkainál nem volt átméretezhető (a görgetősáv letakarta a fogót).
- **Javítva:** ha egy másik felhasználó mozgatott egy dobozt, a többieknél a doboz húzás közben csak félig vagy egyáltalán nem látszott.
- **`--rate:MS` alapértéke 50 ms** (eddig 33): a húzás közbeni előnézet legfeljebb 20-szor megy ki másodpercenként.

## 2026-12-02 – Oldaltérkép: fájlok a fában, egy Feltöltés gomb, lomtár és projekt törlése, .web képek a vásznon

- **Fájlok a mappájuk alatt:** a letölthető fájlok a lapkártyák után állnak (a vászon alatt a megnyitott mappáé, a Mappák fájában mappánként); a külön Fájlok szekció megszűnt. A mappa neve mellett a lapok és a fájlok száma: `(3) [7]`.
- **Egy Feltöltés gomb** az Új munkalap / Új mappa mellett: a `.thnode` új lap lesz, a ThinkNodes-csomag (ZIP) importálható, minden más fájl a mappába kerül (a „Lap feltöltése” és a „Mappa feltöltése” gomb megszűnt). A fa mappáinak „⋯” menüjében: **Feltöltés a mappába**.
- **Ráejtés:** fájl és egész mappa a vászon alatti részre (a megnyitott mappa) vagy a fában egy mappára ejthető; a célpont húzás közben azonnal kiemelődik, máshová ejtve nem történik semmi.
- **Felugró menük:** egyszerre egy van nyitva; kívülre kattintva vagy Esc-re bezárulnak, és ha alul nem férnek el, a gomb fölött nyílnak.
- **Projekt gombjai:** Projekt beállítások mellett **Files** (a projekt összes letölthető fájlja) és **Lomtár**; a lomtárban **Végleges törlés** is van. A Projekt beállításokban a **projekt törölhető** (lomtárba kerül).
- **.web képek a vásznon:** az oldaltérkép vásznán és a lapkártyák bélyegképén is látszik a .web dobozok képe (a pillanatkép vagy a .web előnézete; a nagy képek kicsinyítve).
- **Új projekt / mappa / lap nevének gépelésekor** nem villog az ellenőrzés felirata.
- **Telepítés:** a szerver nem használ böngészőt; a fej nélküli Chromiumot az `install.sh` már nem telepíti, a `THINKNODES_CHROMIUM*` változók megszűntek.

## 2026-12-02 – Kíméletes frissítés (`update.sh`)

- **Frissítés munka közben:** leállításkor a szerver szól a nyitott szerkesztőknek, azok azonnal mentenek (a szerver legfeljebb 5 mp-et vár), és az újraindulásig „A szerver frissítés miatt újraindul…” üzenetet mutatnak; senkit nem léptet ki.
- **Automatikus újratöltés új változatnál:** újraindulás után, ha új szerverváltozat fut, minden nyitott lap magától újratölt (a szerkesztő csak mentés után, szerkesztésen kívül); sima újraindításnál nincs újratöltés.
- **`update.sh`:** a böngészős fájlok másolata a binárissal együtt kerül a helyére (`server/thinknodes.public`), a szerver ezt szolgálja ki – a fordítás alatt a régi szerver nem ad ki új JS-t. A szerveren a `Public/common` kézi változása így csak a következő `update.sh` után látszik.

## 2026-12-02 – Főlap áthúzása, lap klónozása, nyílkötés finomítása (`javitasok-1.13` ág)

- **Oldaltérkép: a főlap is áthúzható** másik mappába (és a helyi menü „Áthelyezés…” pontjával áthelyezhető). A célmappában nem lesz főlap; a régi mappa főlapja a következő legrégebbi lap. Ha a mappában nem marad lap, a címe a mappa oldaltérképe: a fájlok a szokott olvasási joggal listázódnak, szerkesztő azon a címen nem nyílik.
- **Oldaltérkép: lap klónozása Alt-tal** – áthúzáskor Alt-tal (a mutató a másoló kurzor) a lap másolata kerül a célmappába, a saját mappájába is; a Visszavonás a másolatot a lomtárba teszi.
- **Oldaltérkép: a célmappa kiemelése azonnal megjelenik** lap áthúzásakor (eddig késett, főleg Safariban).
- **Nyílkötés:** kis oldalelemen (gomb, link, mező) a nyílvég az elem közepére kötődik; a Ctrl felengedése / újbóli lenyomása húzás közben, álló egérrel is azonnal átvált a doboz széle és a dobozon belüli hely között; a húzott nyíl élő ablakos lapon is a dobozok fölött látszik. Élő weboldal fölött a kiemelt elemet a szerkesztő rajzolja, és a nyílvég nem ragad a már elhagyott elemre (Safariban gyorsabb).

## 2026-12-02 – Élő weboldal egy kattintásra, Ctrl-os nyílkötés, görgő és görgetősáv (`javitasok-1.13` ág)

- **Élő weboldal egy kattintásra:** a kijelölt élő webdobozra kattintva interaktív lesz (a dupla kattintás és az „Élő – Esc” felirat megszűnt); a húzás továbbra is a dobozt mozgatja. Interaktív dobozt a keretéről lehet húzni, a sarkairól méretezni; Esc: vissza a kijelölt állapotba.
- **Nyílkötés Ctrl-lal (a SHIFT helyett):** a Ctrl a húzás végéig nyomva a dobozon belüli pontra, élő webdobozon az oldal elemére köt; húzás közben felengedve a doboz szélére. Nagy oldalelemen (kártya, kép, blokk) a nyílvég az elemen belül, a mutató helyén marad; gombon, linken, mezőn az elem szélén.
- **Nyíl egy másik vonalra:** Ctrl-lal egy másik vonal fölé ejtve a vonalon csomópont lesz, és az új nyíl abba fut.
- **A húzott nyíl minden fölött látszik,** az élő weboldalak fölött is; az elemre kötés nagy oldalakon sem torlódik fel.
- **Görgő:** a tartalmat (szöveg, CSV, kód, Markdown, élő weboldal) csak kijelölt doboz fölött görgeti, máshol nagyít; Ctrl + görgő mindig nagyít.
- **Görgetősáv mindig látszik,** ha a tartalom nem fér ki – kijelöletlen dobozon is (tartalomdobozok, élő weboldal; a kijelöletlen élő doboz sávját megfogva kijelöli és görgeti).

## 2026-12-02 – Visszajelzések: nyilak, élő weboldal, oldaltérkép, feltöltés (`javitasok-1.13` ág)

- **Nyíl a doboz egy pontjára (SHIFT):** vonal húzásakor vagy vonalvég áthúzásakor SHIFT-tel a vég a dobozon belüli szabad helyhez kötődik (százalékos pont), élő webdobozon pedig a mutató alatti oldalelemhez – elem híján, vagy raszterképes webdobozon szintén szabad helyhez. SHIFT nélkül a doboz széle; **az Alt ehhez már nem kell**. Egy dobozpár között több vonal is lehet, ha más pontra futnak. A vonal paneljén a rögzített pont látszik és leválasztható.
- **Élő weboldal: csak a kijelölt és az interaktív ablak fut,** a többi áll (animáció, videó, hang szünetel). A kijelölt csak a vászon görgetése és a dobozok mozgatása alatt áll meg, vonalhúzás közben fut. Kikapcsolható: `?tnPerf={"webRest":false}`.
- **Saját görgetősáv a kijelölt élő dobozon** (jobb szélen / alul, nagyítástól független vastagsággal): húzva vagy kattintva görgeti az oldalt, a doboz nem mozdul.
- **Mappa feltöltése:** az oldaltérképre vagy a vászonra ejtve, illetve a „Mappa feltöltése” gombbal; weboldalas mappánál választható, hogy weboldalként (`.web`) vagy fájlokként (lap nélküli almappa a szerkezettel) kerül fel.
- **Oldaltérkép:** a lap kártyája áthúzható másik mappába, vagy a helyi menü „Áthelyezés…” pontjával; visszavonható, a linkek követik. Lapok feltöltése a fa nézetben („Lap feltöltése” gomb vagy ráejtés). A lap menüje „Tulajdonságok” néven a vászon alá, jobbra került.
- **A .web oldalak címe a lemezen lévő útvonal lett** (`/projekt/mappa/név.web/`, eddig `/projekt/mappa/web/név/`); a régi címek nem működnek tovább. A `web` szó mappa- és lapnévként is szabad.
- **.web előnézet saját kép híján:** a preview* / screen* nevű képet a képmappákban is keresi, az ikonok, logók és apró képek kimaradnak.
- **Szerkesztő:** a szabad végű nyíl a dobozok mögé került; tovább lehet kizoomolni (a lap a képernyő negyedéig, kis lapon 25%-ig); erősen kizoomolva a fogók és a vonalak találati sávja kisebb, a dobozhoz kötött vonalvég csak kijelölt vonalon fogható.
- **Fejléc:** balról jobbra Admin, a felhasználó, a Kijelentkezés a jobb szélen.
- **Alsó gombsorok** minden témában egyformán 6 px-re a szélektől; az előadás gombjai vetítővászon ikont kaptak.

## 2026-12-01 – Pásztázás: háttérrács, élő weboldal, rács nélküli előnézetek

- **Az élő weboldal megáll, amíg a szerkesztőben dolgozol:** pásztázás, nagyítás, dobozhúzás, lenyomott egérgomb, gépelés és a vászon fölött mozgó egér alatt az élő .web dobozok animációi szünetelnek, fél másodperc nyugalom után onnan folytatódnak. Az éppen használt (interaktív) ablak nem áll meg. Safariban egy animált oldal eddig a pásztázást is akasztotta. Kikapcsolható: `?tnPerf={"webFreeze":false}`.
- **Az előnézeti képek rács nélkül készülnek** (bélyegkép, oldaltérkép, főoldali és lapelőnézet); a letöltött SVG-ben a téma rácsa megmarad. A meglévő előnézetek a szerver újraindítása után frissülnek.
- **A régi rajzoló megszűnt:** a `?tnPerf={"renderer":"svg"}` címparaméter és a hozzá tartozó kapcsolók (`overscan`, `rest`, `layer`, `sharp`) már nem hatnak; a szerkesztő mindig az új rajzolóval fut.
- **A háttérrács nem lassítja a pásztázást:** mozdulat közben a rács képe a nézettel együtt mozog, nem rajzolódik újra (új kapcsoló: `gridPad`); kikapcsolt rácsnál – textúra nélküli témában – a rács rétege nem is készül el.
- **Szkript nélkül is látszik, miért nem sikerült egy fájlművelet** az oldaltérkép Fájlok szekciójában (foglalt vagy érvénytelen név, nem változtatható kiterjesztés, nem támogatott fájltípus, túl nagy fájl, hiányzó jog, közben eltűnt fájl).
- **A grafikon súgója** (az oszlop, pont vagy cikk értéke) a szerkesztő buboréksúgójában jelenik meg, a doboz színeivel – nem a böngésző apró súgójaként.
- **Megszűnt a régi megjegyzésoldal** (`?note=<doboz>`) és a lap statikus, képes oldala: ezek a címek a lap szerkesztőjébe visznek (olvasónak csak olvasható módban).
- **Címkék a dobozon saját ablakban:** a doboz címkéi chipként látszanak, a lap többi címkéje javaslatként; a hibás címkét az ablak jelzi. A sima dobozon is elérhető a Címkék és a Logba gomb (jobb kattintás).
- **Javaslatlista a Logban:** új bejegyzés, hozzászólás és szerkesztés közben `@` gépelésére a tagok és csoportok, `#`-re a Log címkéi, `@/`-re a projekt lapjai és mappái jelennek meg (↑ / ↓, Enter vagy Tab: beillesztés, Esc: bezárás).
- **Gyorsabb pillanatkép az élő weboldalról:** a kép készítése a kisebb sorosított oldal miatt kb. kétszer gyorsabb.
- **JavaScript nélkül a lap megtekintője nyílik:** ha a böngészőben ki van kapcsolva a JavaScript, a szerkesztő címe azonnal a lap megtekintőjére (`?viewer=live`) visz.

## 2026-12-01 – Azonnali dobozhúzás, új rajzoló

- **A doboz megfogáskor azonnal mozdul és kijelöltnek látszik:** eddig a húzás és a kijelölés megvárta a szerver válaszát (lassabb hálózaton érezhető késéssel). Ha a dobozt közben más fogta meg, a doboz visszaugrik a helyére.
- **Az új rajzoló az alapértelmezett** a szerkesztőben (nagy lapon többszörös sebesség pásztázásnál, nagyításnál, húzásnál). A régi a `?tnPerf={"renderer":"svg"}` címparaméterrel még elérhető.

## 2026-12-01 – Élő weboldal a vásznon (`web-live` ág)

- **A .web oldal belső oldal lett:** csak a saját szerver erőforrásait éri el. A külső forrásból (CDN: Tailwind, Google Fonts stb.) töltött szkript, stílus, betű és kép **nem töltődik be többé** – ezeket a .web mappába kell másolni. Felugró ablakot sem nyithat.
- **Élő weboldal a dobozban:** a .web doboz jobb kattintásos eszközeiben a **Megjelenés** gombbal a dobozban maga az oldal fut. Dupla kattintás vagy Enter a kijelölt dobozon: az oldal kattintható, görgethető; Esc vagy kattintás kívül: kilépés. Egyszerre legfeljebb három fut, a látható területről kiesett ablak 10 mp után elalszik. Új gombok: Oldalnagyítás (25–200%), Újratöltés, Kezdőlap.
- **Nyíl az oldal egy elemére:** új vonal húzásakor (Ctrl + húzás) vagy vonalvég áthúzásakor az élő doboz fölött kiemelődik a mutató alatti elem, és a vonal ahhoz kötődik (görgetéskor követi); Alt-tal a doboz egészéhez. A vonal eszközei között a horgony leválasztható.
- **Pillanatkép:** az élő ablak látott állapota (aloldal, görgetés) a doboz saját képe lehet – ez látszik alvó állapotban és a letöltött SVG-ben is; törölhető.
- **Előnézet a böngészőből:** a .web doboz előnézeti képét a szerkesztő készíti és tölti fel; a szerver nem indít böngészőt. A korábbi Chromium-előnézet ki van kapcsolva (`THINKNODES_CHROMIUM_PREVIEW=1` kapcsolja vissza). A lapoldal letöltés gombja a letöltés előtt frissíti az elavult előnézeteket.
- **Előadáskor** a követők élő ablakai a vezető aloldalát és görgetését mutatják.

## 2026-12-01 – Frissítés az update.sh-val

- Élesítés a szerveren: `update.sh` (rootként): `git pull`, release build, és ha a szolgáltatás fut, leállítja, kicseréli a binárist és újraindítja; ha a fordítás nem sikerül, a futó szerver érintetlen marad. A `daemon.sh` a telepítésre és a teljes frissítésre (csomagok, Swift, szolgáltatásfájl) való, a végén ő is az `update.sh`-t hívja.
- Az `update.sh` új kapcsolói: `--no-pull`, `--no-build` (csak a pull), `--start`.

## 2026-12-01 – Szerverfrissítés `--dir` nélkül

- A `daemon.sh` a telepített checkoutból futtatva (pl. `/opt/thinknodes/server/deploy/daemon.sh`) `--dir` nélkül is azt a telepítést frissíti; eddig ilyenkor az alapértelmezett `/opt/ThinkNodes` mappába próbált klónozni, és „dubious ownership” hibával leállt.

## 2026-12-01 – Gyorsabb főoldal sok projekttel

- A még el nem készült bélyegképek helyén szürke helyettesítő jelenik meg, a kép a háttérben készül, és elkészülte után a kártya magától frissül; eddig a sok egyszerre készülő kép a többi oldalt is lelassította.
- A főoldal sok projektnél és lapnál gyorsabban készül el (a lapszámokhoz nem olvassa be a lapokat).

## 2026-12-01 – Rejtés, zárolás és almappák szkript nélkül; a rejtett lap a kezelőnek látszik

- JavaScript nélkül is: a lap elrejtése / megjelenítése és a szerkesztés zárolása / feloldása (az oldaltérképen a lap „⋯” menüje), valamint az almappa átnevezése és lomtárba helyezése (a Mappák szekcióban a mappa „⋯” menüje).
- A rejtett lap a kezelőjének (szerkesztő, admin) az oldaltérképen „rejtett” jelöléssel látszik, így vissza tudja kapcsolni; másnak továbbra is rejtett.

## 2026-12-01 – Szkript nélküli űrlapok

- JavaScript nélkül is működik: Új projekt, Új munkalap és Új mappa (lenyíló kis űrlap a névvel), a mutatott lap átnevezése, főlappá tétele és lomtárba helyezése (az oldaltérképen a lap címe melletti „⋯” menü), valamint a projekt letöltése ZIP-ként (a Projekt beállításokban, ugyanazokkal a lehetőségekkel). JavaScripttel a megszokott ablakok nyílnak.
- A „Projekt importálása (.zip)” kártya JavaScript nélkül nem jelenik meg (az importáláshoz szkript kell).

## 2026-12-01 – Régi címek átirányítása, visszaállítás a lomtárból

- Lap, mappa vagy projekt átnevezése után a régi cím (könyvjelző, külső link, a Log `@/lap#doboz` hivatkozásai) az új címre visz, amíg a régi néven nem jön létre új elem.
- A lomtárból visszaállított lap újra főlap lesz, ha az volt (és közben nem lett más főlap), és visszakapja a laponkénti beállításait (létrehozás ideje, rejtés, zárolás).
- Admin oldal, Törölt projektek: a projekt új néven is visszaállítható (például ha az eredeti név közben foglalt lett); a projekt saját laplinkjei az új névre íródnak.

## 2026-12-01 – Fájlkezelés az oldaltérképen, érthető hibaüzenet jogosulatlan feltöltésnél

- **Fájlok az oldaltérképen**: a Fájlok szekcióban feltöltés (gombbal vagy a fájlokat az oldalra húzva; JavaScript nélkül is, fájlonként 12 MiB-ig) és fájlonként egy „⋯” menü: átnevezés, publikussá tétel / visszavonás, lomtárba (megerősítéssel). A „Fájlok a vászonra” a lapkártyák helyi menüjében.
- A régi mappalista megszűnt: a `?list` cím a mappa oldaltérképének Fájlok szekciójára, a régi lapoldal (`?viewer=static`) a szerkesztőre visz. A „Mappa kezelése” gomb megszűnt.
- Akinek nincs joga feltölteni (belépés nélkül, vendégfiókkal, nem tagként, zárolt lapon), és mégis ráhúz egy fájlt a szerkesztő vásznára vagy az oldaltérképre, üzenetben megkapja az okát és a teendőt; a böngésző nem nyitja meg magát a fájlt. A szerver elutasító hibaüzenetei is megmondják az okot.

## 2026-12-01 – A fejléc jelvénye az említéseket is számolja

- A fejléc felhasználó-gombjának piros jelvénye az olvasatlan Log-bejegyzések mellett az olvasatlan csevegés-említéseket (@név) is számolja, minden projektből, élőben; a súgóban külön-külön látszik a kettő.

## 2026-12-01 – Csak olvasható szerkesztő

- **A vendég publikus projektben csak olvas**: nem szerkeszthet, nem tölthet fel fájlt és nem hozhat létre lapot (eddig mindezt megtehette). Szerkeszteni az admin és a projekt tagjai tudnak.
- A szerkesztő mindenkinek megnyílik, aki a lapot olvashatja; aki nem szerkesztheti (vendég, zárolt lapnál a nem tulajdonos tag), **csak olvasható módban** kapja: pásztázás, nagyítás, kijelölés, keresés, linkek, előadás követése és csevegés, módosítás nélkül. A fejlécben „Csak olvasható” jelzés áll. Eddig ilyenkor az oldaltérkép nyílt meg.

## 2026-12-01 – Átnevezés: laplinkek és említések

- Munkalap átnevezésekor a rá mutató laplinkek (dobozok linkje) az új nevet kapják, mint a mappa átnevezésénél.
- A Projekt beállítások ablakában átnevezett projekt abszolút laplinkjei is frissülnek, és a csevegés olvasatlan említései az új projektnévvel is megmaradnak.

## 2026-12-01 – Projektszintű csevegés, egységes bélyegkép, Projekt beállítások ablak, Fájlok oldal

- **Csevegés projektenként**: egy közös csevegés a projekt minden lapjához (a régi, laponkénti csevegések megszűntek). Az oldaltérképen saját Csevegés szekció (JavaScript nélkül is, élő frissítéssel; Enter: küldés), fölötte a **Felhasználók**: a projekt lapjain és oldaltérképén jelenlévők avatarral (rájuk kattintva @névvel megemlíthetők), a vendégek csak számként.
- **Fiókom**: felül profil-kártya (avatar, név, szerepkör, olvasatlanok), az „Avatar és szín” és a „Jelszó módosítása” felugró ablakban; alatta a projektek (saját / szerkesztőként) a főlap kártyájával, legfeljebb 3 olvasatlan Log-bejegyzéssel és 3 csevegés-említéssel. A fejléc felhasználó-gombján piros jelvény mutatja az olvasatlan Log-bejegyzések számát.
- **Bélyegkép**: laponként egyetlen, fix méretű (16 : 10) kép minden kártyán (főoldal, oldaltérkép, Fiókom, mappalista) és a laplinkes előnézet-dobozban; szerkesztés után 30 mp csend után frissül, és ha mindenki elhagyta a projektet, azonnal. A laponkénti előnézeti kép beállítása megszűnt; helyette a **projekt saját képe** választható a projekt mappájának képeiből.
- **Projekt beállítások** felugró ablakban (csak bejelentkezett szerkesztőknek; JavaScript nélkül a `?panel=settings` címen): fölül összesítő (lapok, mappák, fájlok, létrehozás, utolsó szerkesztés), benne a projekt átnevezése és a projekt képe.
- **Letölthető fájlok** külön oldalon (`/<projekt>/files`), mappánként; az oldaltérképen a mutatott lap mappájának fájljai és a **lomtár** Visszaállítás gombokkal. A `files` foglalt allapnév lett.
- Oldaltérkép új elrendezése: balra a megtekintő, alatta a mappa lapkártyái, a Fájlok és a Mappák; jobbra a Felhasználók, a Csevegés és a Log. A megtekintő keret állandóan 16 : 10-es.
- Minden oldalon (a szerkesztő kivételével) a főoldal kék fejléce; a fejléc jobb szélén Admin, Kijelentkezés (felirattal), a felhasználó gombja és a megjelenés. A szerkesztőben a Vissza gomb nem jelenik meg, ha a lapot a mappája oldaltérképéről nyitották; a Fel a szülőmappába visz.
- A főlap jele ⦿; a lapkártyák mindenhol egyforma, fix szélességűek. A főoldalon a projekt neve után a munkalapok száma, a Log-jelvény a kép jobb alsó sarkában.
- Szerkesztő: a csevegés gombja a jobb alsó sarokban, előtte a jelenlévők; a betöltés üzenete a közös üzenetsávban.

## 2026-11-30 – Javítások a hibalista átnézése után

- A lap nélküli mappa fájljai is betöltődnek a rájuk hivatkozó dobozokban (eddig kiürültek, ha a mappa utolsó lapját törölték).
- Az értelmezhetetlen cím (kódolatlan `{`, `"`, szóköz) „Hibás cím” oldalt ad (400) a főoldal helyett.
- A főoldali projektkártya a projekt nevét mutatja (átnevezés után eddig a főlap címét).
- A törlés megerősítése megmondja, mi kerül a lomtárba: az egész projekt, vagy csak a munkalap (a mappa és a fájlok maradnak).
- Oldaltérkép: a letölthető fájlok két része (a mutatott lap mappája és a többi mappa) egy rácsban, egy vonalba eső oszlopokkal; mappaváltás után keskeny ablakban a fejléc azonnal tömörödik.

## 2026-11-30 – Verziószám a láblécben, újratöltés nélküli űrlapok, rejtett projekt a létrehozónak, Log-kártya

- A lapok láblécében a ThinkNodes verziószáma (a szerkesztőben nincs lábléc).
- Oldaltérkép, Projekt beállítások: a gombok (láthatóság, jelszó, zárolás, elrejtés, rögzítés) JavaScript nélkül is működnek; a jelszó beállítása egy lenyíló kis űrlap.
- Újratöltés nélkül (JavaScripttel; nélküle változatlanul): a Projekt beállítások és a Szerkesztők kezelése, az admin oldal és a Fiókom űrlapjai csak az érintett részt frissítik; a kártyák helyi menüjének műveletei után az oldal helyben frissül.
- Főoldal: a rejtett projektet az admin és a létrehozója is látja („Rejtett” jelvénnyel).
- Oldaltérkép: a fában nincs fájllista; a jobb oldali letölthető fájlok közül az egyik lapon sem szereplő fájl „nincs lapon” jelet kap.
- Log: a megnyitott bejegyzés kártyáján felül a cím, alatta a tartalom, alul balra az adatok (szerző, idő, határidő), jobbra a reakciók; a külön Reakciók szekció megszűnt.

## 2026-11-30 – Fiókom oldal, felhasználónevek, szerkesztők kezelése, rögzítés a főoldalon, Log-szűrők, admin oldal

- **Fiókom** (`/account`; a fejlécben az avatar és a név): a felhasználó maga állítja az avatarját, a színét és a jelszavát (a jelenlegi jelszóval; Google-fiókhoz kötött fióknál elhagyható). Jelszócsere után a többi eszközön újra be kell lépni.
- Felhasználónév: nagybetű is lehet; új név legfeljebb 12 karakter (ékezet nélküli betű, szám, kötőjel), és kis- és nagybetűtől függetlenül egyedi. A bejelentkezésnél a kis- és nagybetű nem számít. A korábbi, hosszabb nevek érvényesek maradnak. Az `account` foglalt projektnév.
- Főoldal: a projekt **elöl rögzíthető** (kártyamenü: Rögzítés elöl / Rögzítés feloldása, és az oldaltérkép Projekt beállításaiban), tű ikonnal, mint a Logban. A rögzítés közös: mindenki ugyanazt a sorrendet látja.
- Oldaltérkép, **Szerkesztők kezelése**: a Projekt beállítások lenyitható panelje (JavaScript nélkül is működik); hozzáadás / eltávolítás után nyitva marad, egymás után több fiók kezelhető. Mellette a létrehozó és a szerkesztők neve. A főoldali kártyamenü is ide visz.
- Oldaltérkép, Projekt beállítások: a gombok mellett nincs külön címke (a gomb és az állapot, pl. „[Elrejtés] Látható a főoldalon”); a Projekt letöltése (.zip) a szekció alján.
- Oldaltérkép: a letölthető fájlok soraiban elöl a fájlnév, utána a dátum, a méret és a végén az útvonal. A lapváltás eltérő szerkezetű lapok között sem tölti újra az oldalt.
- Fejléc: az útvonal aktuális mappa- / lapgombja a szerkesztőből, a Logból és a régi lapoldalakról a mappa oldaltérképére visz (mint a szerkesztő bezárás gombja). A szerkesztőben a projekt főlapján nincs „Fel” gomb.
- Log: a megnyitott bejegyzés gombjai a kártya alatti szekcióban; a szöveg nagyobb térközt és legkisebb magasságot kapott. A fontos (csillagos) bejegyzések halványsárga hátterűek. Az Állapot és a Rendezés választói ikonos gombsorok (a „Határidő szerint” óra ikonnal).
- Letöltött SVG és előnézet: a laplinkes előnézet-doboz a céllap bélyegképét tartalmazza (a doboz arányára vágva, a hosszabb oldala 512 képpont, WebP 75%), a céllap teljes rajza helyett; a kép gyorsítótárból jön, és csak a céllap változásakor készül újra.
- Admin oldal: széles képernyőn két sáv (Törölt projektek és Felhasználók egymás mellett); a felhasználó sorában a Törlés a név mellett, a saját fióknál letiltva a helyén, így a sorok nem csúsznak el.

## 2026-11-30 – Csak ASCII mappa- és fájlnevek, megjelenített név, névadó ablak (sitemap ág)

- Új projekt, mappa és munkalap fizikai neve (a könyvtár, illetve a `.thnode` fájl neve, így a címe is) csak ASCII: kisbetű, számjegy, `-`, `_`; az ékezetes betű ékezet nélkül, a szóköz `_` (pl. „Heti Áttekintés 2026” → `heti_attekintes_2026`). A címekben így nincs százalékos kódolás. Foglalt névnél sorszámot kap (`tervek-2`).
- A megadott név (ékezettel, nagybetűvel, szóközzel) a megjelenített név: a mappáé és a projekté a mappa beállításfájljában (`title`), a lapé a lap címe. Az oldaltérkép fája és címsora, valamint a fejléc útvonala ezt mutatja.
- Átnevezés (projekt, mappa, munkalap): a megjelenített és a fizikai név is változik.
- Új névadó ablak létrehozáshoz és átnevezéshez: gépelés közben mutatja a keletkező mappa- / fájlnevet, és még a jóváhagyás előtt jelzi, ha foglalt – átnevezésnél foglalt névvel nem hagyható jóvá, létrehozásnál kiírja a sorszámos nevet.
- A meglévő (ékezetes, nagybetűs, szóközös) projektek, mappák és lapok egyszerre átállíthatók: **Admin → Mappa- és fájlnevek ASCII-ra** (a panel csak akkor látszik, ha van ilyen név). A régi név a megjelenített név marad, a laplinkek az új címre mutatnak, és a régi címek (az oldalé és a szerkesztőé is) átirányítanak az újra. Ismételhető; a nyitott szerkesztők kapcsolata lezárul. A mappák fájljainak (képek, dokumentumok) neve nem változik.

## 2026-11-30 – Egységes fejléc, Projekt beállítások, rendezett Log oldal (sitemap ág)

- A fejléc minden oldalon egységes: balra a ThinkNodes, az útvonal és a Vissza / Fel gomb, jobbra a műveletek és a fiók, a jobb szélén az Admin és a világos / sötét mód. A Log gombja kikerült a fejlécből (a Log az oldaltérképről érhető el).
- Log oldal: a Vissza gomb a fejlécben; a lap szélessége legfeljebb 4096 képpont (eddig 980, két sávos nézetben 1680). A fejsávban a „Mind olvasott” a számláló mellett, jobbra a Csoportok és a Súgó, legszélén az Új bejegyzés; telefonon az Új bejegyzés kitölti a sort, a két eszköz ikonként mellette. A bejegyzés gombjai csoportokban: állapot, jelölés, és jobbra a kezelés (szerkesztés, lomtárba – piros).
- Oldaltérkép: a megtekintő alatt balra a Szerkesztés, jobbra a letöltések; a bal sáv legfeljebb 4096, a Log-kártyák legfeljebb 2048 képpont szélesek; telefonon a sorrend: Log, előnézet, beállítások, oldaltérkép, fájlok.
- Oldaltérkép, **Projekt beállítások**: a láthatóság (nyilvános / belső), a jelszó, a szerkesztés zárolása és a főoldali megjelenés állapota, a projekt oldalán a kezelőnek gombokkal is; elöl a Szerkesztők kezelése (ikonnal) és a Letöltés (.zip). Almappán az állapot és egy link a projekt beállításaira.
- Oldaltérkép: a megtekintő legfeljebb a böngésző látható magasságáig nő, így a nagyon magas rajz is egészében látszik görgetés nélkül (JavaScript nélkül is).
- A szélességkorlátok a betűmérethez kötöttek (`rem`): az oldaltérkép bal sávja legfeljebb 256, a Log-kártyák 128, a Log oldala 256 betűméretnyi (alapbetűnél 4096 / 2048 / 4096 CSS-képpont); a böngésző nagyításával arányosan nőnek.
- Oldaltérkép: a mappák között (a fa mappái, a fájlok útvonala, a fejléc útvonala és Fel gombja) újratöltés nélkül lehet váltani; JavaScript nélkül ugyanezek sima linkek. A Fel gomb a közös fejlécbe került; a címsorban nincs útvonal-kiírás. A fában a mappák fájljai fölött „Letölthető fájlok (N)”, a mappa neve alatt nagyobb térköz.
- Log: a bejegyzés reakciói saját szekcióban, a hozzászólások fölött; a lista fölött „N látható · összesen M bejegyzés”; a sorszám `#` nélkül, ponttal (`4.`). Kattintáskor a lista nem villan fel (a sorok megmaradnak).
- Szerkesztő: Ctrl + bal egér húzás egy **szabad** (sem dobozhoz, sem csomóponthoz nem kötött) vonalvégen új vonalat indít onnan, a meglévő vonal vége pedig csomóponttá válik – a két vonal abban találkozik. Kötött végnél a Ctrl-os húzás marad a vég leválasztása.
- Szerkesztő: a fejléc közepén lapléptető nyilak – a mappa előző / következő lapja ábécérendben, körbe (két lapnál csak a jobbra nyíl); a súgóban a lap címe.
- Szerkesztő: új csomópont címkéjének gépelése közben a szöveg látszik (eddig csak az Enter után).
- Oldaltérkép: a letölthető fájlok soraiban balra az útvonal, utána a név, majd a méret és a dátum, oszlopba rendezve; a fában a mappák fájljai is megjelennek (csak a nevük).
- Oldaltérkép: a Mappa kezelése, az Új munkalap és az Új mappa gomb a fában van, a mappa lapjai alatt, az almappák fölött. A fájllistában nincs külön letöltés gomb; a fájl neve rámutatáskor aláhúzott.

## 2026-11-30 – Névadás szóközzel, egységes kártyák, favicon, oldaltérkép-elrendezés (sitemap ág)

- Új projekt, mappa és munkalap neve bármi lehet (szóközzel, nagybetűvel, írásjellel): ez lesz a lap címe. A mappa- és fájlnév ebből képződik (lásd fent: csak ASCII). Ha már van ilyen nevű lap vagy mappa, sorszámot kap (`nev-2`, `nev-3` …).
- A kártyák (főoldali projektkártya, „Új projekt” / importálás, a munkalapok kártyái, a Log bejegyzései) egységes, minimális árnyékot kapnak; rámutatáskor kicsit kiemelkednek, a keretük a kiemelő szín. Sötét módban az árnyék a fele.
- A Log bejegyzéseinek bal oszlopában egymás alatt: a sorszám, majd a rögzítés, a fontos és az olvasatlan jele – egyforma méretű ikonok, súgóval.
- Favicon minden oldalon (és ikon a telefon kezdőképernyőjére mentéshez).
- Közösségi előnézet (Facebook, LinkedIn, X stb.): a főoldal megosztásakor fix kép (a ThinkNodes jele és neve); egy **publikus** projekt mappájának megosztásakor a mappa fő munkalapjának képe, címe és leírása. Zárt (vagy jelszavas) projekt oldalán nincs előnézet, és a képe sem kérhető le.
- Oldaltérkép: a jobb oszlop (megtekintő, beállítások, letölthető fájlok) nincs korlátozva; a megtekintő a lap rajzának méretarányát veszi fel. A legfelső Log-bejegyzés és a megtekintő teteje egy vonalban. A beállítások a jobb oszlopba kerültek, a letölthető fájlok fölé. A kártyákon nincs fájlnév. A Log fejlécében: hány bejegyzés látható, és hány van összesen.

## 2026-11-30 – Oldaltérkép: a mappa címe navigációs oldal, a lap címe a szerkesztő (sitemap ág)

- Minden mappa címe (`/projekt/mappa/almappa`) a mappa oldaltérképe; JavaScript nélkül is használható. Eddig a mappa címe a főlap oldalára irányított, a lap nélküli mappáé a mappalista volt.
- Az oldaltérkép részei: a Log olvasatlan és kitűzött bejegyzései (a link a Logban azt a bejegyzést nyitja meg), a fa (almappák rekurzívan, összecsukhatóan, a lapok kártyáival), jobb oldalon az aktuális munkalap megtekintő módban, alul a részfa összes letölthető fájlja (útvonallal) és a beállítások.
- A jobb oldalon mutatott lap: a mappa főlapja, vagy a fában **egy kattintással** kijelölt lap (az almappák lapjai is). A kijelölt lapra újra kattintva, illetve bármelyik lapra duplán kattintva a szerkesztő nyílik meg. Cím szerint: `?sheet=Lapnev`, `?sheet=almappa/Lapnev`. A kép a lap mentésekor magától frissül, JavaScript nélkül is.
- A letölthető fájlok a megtekintő alatt: fölül a mutatott lap mappájának fájljai, vonal alatt a részfa többi fájlja az útvonalával.
- A Log bejegyzései az oldaltérképen ugyanúgy néznek ki, mint a Log oldalán.
- Szerkesztő, fejléc: az útvonal gombjai a mappák oldaltérképére visznek; új **Vissza** gomb (az előző oldal), a **Fel** a szülő munkalapot nyitja a szerkesztőben, a bezárás (×) a mappa oldaltérképére visz.
- Szerkesztő, linktallózó: a mappa lapjai is választhatók (nem csak a mappa főlapja), és minden almappába be lehet lépni (a beállításfájl nélkülibe is).
- A lap közvetlen címe (`/mappa/Lapnev`) a szerkesztőt nyitja meg, nem a lap oldalát. Aki a lapot olvashatja, de nem szerkesztheti, a mappa oldaltérképére kerül a lappal.
- A régi nézetek címparaméterrel elérhetők: mappalista `?list`, lapoldal `?viewer=static`, élő megtekintő `?viewer=live`.

## 2026-11-29 – Naprakész szerver: mindig a legújabb Swift és csomagok a Fedorán

- A `daemon.sh` minden frissítéskor lefuttatja az `install.sh`-t is: a ThinkNodes-hoz kellő Fedora-csomagok a legújabb verzióra frissülnek, és a swift.org legújabb Swift-kiadása települ (`server/deploy/swift.env`: `SWIFT_LINUX=latest`; rögzített verzió továbbra is megadható). Ha az új Swift nem használható, a korábbi marad.
- A Swift toolchain hiányzó rendszerkönyvtárai maguktól települnek (Fedora 45: `libxml2_2.13`).
- A szerveren a Swift-csomagok (Vapor és társai) fordításkor a legújabb kompatibilis verzióra frissülnek; ha így nem fordul, a legutóbbi működő verziókkal készül el. Új kapcsoló: `build.sh --pinned` (a gitben rögzített verziók).
- A fejlesztőgépen (macOS) minden a régi: rögzített Swift és csomagverziók.
- A `daemon.sh` végén kiírt frissítési parancs tartalmazza a `--dir:` kapcsolót.

## 2026-11-29 – Gyorsabb SVG-letöltés; kísérleti rajzolási kapcsolók (render-v2 ág)

- A munkalap **SVG-letöltése** nagy, sok képet tartalmazó lapon sokszor gyorsabb (1000 dobozos próbalap 16 képpel: 18 mp helyett 3 mp).
- Új végpont: `/api/box-svg/<lap>?id=<doboz>` – egy doboz önálló rajza (SVG) a doboz területén, a lap olvasási jogával.
- Kísérleti kapcsolók a szerkesztő címében (`/edit/<lap>?tnPerf=<JSON>`, leírás: `PERF.md`): `"renderer":"dom"` – az új rajzoló (dobozonként külön elem; nagy lapon sokkal gyorsabb pásztázás, nagyítás, húzás); `"contentRest":"img"` – a táblázat-, szöveg- és kódfájl-dobozok, grafikonok nyugalomban a szerver képét mutatják; `"overlay":"svg"` – az egérmutatók és a kijelölő téglalap a régi módon. Alapból minden a megszokott módon működik.
- A vonalon futó pötty animációja a szerkesztőben más technikával készül (a látvány ugyanaz, a gép terhelése kisebb).

## 2026-11-29 – A lap oldala statikus előnézettel (render-v2 ág)

- A lap oldala (`/mappa/Lapnev`) a vászon helyén átmenetileg a szerver **statikus előnézetét** mutatja képként; a kép a lap mentésekor magától frissül. Nincs rajta jelenlét, lézer, csevegés, buborék, hanglejátszó és kattintható doboz. A kártyák, a letöltések, a **Mappa** gomb, a teljes képernyő és a lap helyi menüje megmaradt; dupla kattintás a képen a szerkesztőt nyitja.
- A régi, élő megtekintő a `?viewer=live` címparaméterrel továbbra is elérhető.
- Az előnézet `drawing=1` paraméterrel (`/api/preview/<lap>?drawing=1`) mindig a lap rajzát adja, akkor is, ha a lapnak beállított előnézeti képe van.
- A szerkesztő teljesítmény-kapcsolói címből is megadhatók: `/edit/<lap>?tnPerf=<JSON>` (felülírja a `localStorage.tnPerf` értékeit; `PERF.md`).

## 2026-11-29 – Több munkalap egy mappában, főlap

- Egy mappában több munkalap is lehet: a `Lapnev.thnode` címe `/mappa/Lapnev`. A lap címe állandó, a főlapé is (`/mappa/Lapnev`); a mappa címe (`/mappa`) a főlapra irányít. A megtekintő **Új munkalap** kártyája és a szerkesztő **Új munkalap** parancsa az aktuális mappába tesz új lapot; almappát az **Új mappa** kártya hoz létre.
- A mappa címe a **főlapot** nyitja meg: a megtekintőben a kártya vagy a vászon helyi menüjének **Főlap beállítása** parancsával jelölhető ki (a projekt beállításában tárolódik); ennek hiányában a mappa legrégebbi, nem rejtett lapja.
- Minden lap, a főlap is átnevezhető, a mappa neve nem változik; a projekt nevét a **Projekt átnevezése** változtatja (a projekt főlapján a **Lap átnevezése** a lapot nevezi át). A lap törlése csak a lapot teszi lomtárba (mentett állapotaival, csevegésével együtt), a mappát nem.
- A lapkártyák (mappalista, További munkalapok) **Törlés** parancsa csak a lapot teszi lomtárba; a projektet a főoldali kártya vagy a projekt főlapjának saját menüje törli. A megtekintő fel nyila a szülőmappába visz.
- A **Szerkesztés zárolása** laponként szól; a projektkártyán és a projekt főlapján az egész projektet zárolja.
- A mappába tett fájl nem kerül magától dobozként a vászonra. A fájldoboz törlésekor alapból csak a doboz törlődik, a fájl a mappában marad; a lomtárba tétel külön választás.
- A mentett állapotok és a csevegés laponként tárolódnak (`.version/<lap>/`, `.<lap>.chat.jsonl`). A régi projektekhez nincs átállítás.
- A relatív laplink a lap mappájához viszonyul.
- A ZIP-csomag egy mappa minden lapját és a főlap-jelölést is viszi.
- **Közvetlen fájlcím:** a mappa fájlja a `/projekt/mappa/fajlnev` címen akkor is elérhető, ha egyik lap vásznán sincs. Joga annak van, aki a projektet olvashatja (publikus projektben bárkinek; a külön publikussá tett fájl belépés nélkül is). A kép, hang, videó, PDF és szövegfájl a böngészőben nyílik meg (a HTML is szövegként), a többi letöltésként jön; `?download`: mindig letöltés.
- **Mappalista:** a lap nélküli mappa címe a mappa tartalmát mutatja (lapok, almappák, prezentációk, fájlok mérettel és dátummal); lapos mappánál a `?list` cím, a megtekintőben a **Mappa** gomb nyitja meg.
- A mappalistában a szerkesztő fájlt tölthet fel (**Feltöltés** gomb vagy ráhúzás; 12 MiB fölött streamelve, legfeljebb 4 GiB), a fájl helyi menüjéből átnevezheti (a rá hivatkozó dobozok követik), publikussá teheti és lomtárba teheti; az almappa átnevezhető és lomtárba tehető. A lapkártya helyi menüjében a **Fájlok a vászonra** a mappa azon fájljait teszi dobozként a lapra, amelyek még nincsenek rajta.
- A lap nélküli projekt (csak fájlok, almappák) mappakártyaként jelenik meg a főoldalon, és a mappalistát nyitja. A megtekintőben az almappa kártyájának helyi menüjében **Mappa átnevezése** és **Mappa lomtárba**.
- Mappa vagy projekt átnevezésekor a projekt lapjain a rá mutató laplinkek (relatív és abszolút) az új helyre mutatnak.
- A ZIP-csomag a lap nélküli almappákat (csak fájlok) is viszi.

## 2026-11-29 – Markdown: egységes GitHub-motor

- A markdown mindenhol a GitHub motorjával (cmark-gfm) jelenik meg; a régi, egyszerű formázó megszűnt. A doboz szövege a vásznon is ezzel készül: áthúzás, feladatlista (☐ / ☑), a táblázat sorai egyszerű szövegsorként.
- A lap leírása a megtekintőben GitHub-nézetben jelenik meg; a szerkesztő Munkalap paneljén formázva látszik, kattintásra a helyén szerkeszthető (színezett forrásnézet), kilépéskor újra formázott.
- A dobozok megjegyzése (fájl-, előnézetes, grafikondoboz) sima szöveg, nem markdown; a csevegés is sima szöveg.
- A buboréksúgó és a megtekintő dobozjegyzete GitHub-nézetben; több egymás utáni üres sor egyként látszik (mint a GitHubon).

## 2026-11-29 – NeonGlow törölve, Blueprint csak esti

- A **NeonGlow** téma megszűnt; az ezt használó munkalapok az alaptémával nyílnak meg.
- A **Blueprint** egymódú lett: mindig az esti (sötét tervrajz) színekkel jelenik meg, nappali módban is, a letöltött SVG-ben is.
- Egymódú témánál (Blueprint, NCurses) a szerkesztő felülete (fejléc, panelek, gombok) is a téma módját követi, nem az oldal világos / sötét beállítását.

## 2026-11-28 – NCurses: Modern paletta

- Az NCurses téma új, ötödik palettája a **Modern**: mai terminálszínek a régi CGA-színek helyett (éjkék asztal és panel, narancs keret, menta kiemelés, kék kurzorsáv, levendula, türkiz, korall, mustár). A tulajdonságpanel Megjelenés csoportjában választható.

## 2026-11-28 – Log használati útmutató, README: frissítés a gitből

- **Log útmutató** (`server/Public/log-utmutato.html`): tömör, magyar nyelvű használati útmutató (bejegyzés írása, jelölések, állapotok és gombok, a lista, hozzászólás és reakció, csevegésből a Logba, jogok); a Log oldal fejlécének „Súgó” gombja nyitja új lapon. A meglévő Útmutató stílusát használja (`guide.css`), sötét és mobil nézetben is; valódi Chrome-ban megnézve.
- **README:** „Frissítés a gitből” rész: melyik szkript húz a gitből (`daemon.sh`, `update.sh`, `run.sh --update`; a `build.sh` nem), az `update.sh` viselkedése helyi változásnál, és az élesítés parancsa a Fedora-szerveren.

## 2026-11-28 – Fordítási figyelmeztetések (Swift 6.3, Fedora)

- A Fedorán (Swift 6.3.3) jelzett öt figyelmeztetés megszűnt, a macOS-es 6.0.3-mal is figyelmeztetés nélkül fordul: `String(cString:)` helyett hossz / lezáró nulla szerinti dekódolás (`Rendering.swift` `number`, `LinkPreview.swift`), `let displayedRadius`, a `changeCurrentDirectoryPath` eredménye kifejezetten eldobva (`Launch.swift`), a `chatResponse` fájlszintű függvény (`Server.swift`; helyi `@Sendable` függvényként a generikus típus elfogása figyelmeztetett). A működés nem változott; 187 Swift-teszt sikeres (az időzítésfüggő `idleHoldsCanBeTakenAndDisconnectedPeersLeave` egyszer bukott, újrafuttatva átment). Fedorán nincs újra lefordítva.

## 2026-11-28

- A Log listájában a bejegyzés kivonata markdown-jelek nélküli sima szöveg, legfeljebb két sorban.
- A Log bejegyzései és hozzászólásai GitHub-nézetben jelennek meg (táblázat, áthúzás, feladatlista, színezett kódblokk; a sortörés új sor), a szövegmezők helyén színezett, egyenközű markdown-szerkesztő van.
- A letöltött SVG, a munkalap előnézete és a főoldali kártya a .md fájldobozt is GitHub-nézetben rajzolja (táblázat, feladatlista, idézet, színezett kódblokk, lábjegyzet), a szerkesztővel egyezően.
- A .md fájldoboz GitHub-nézetben jelenik meg a szerkesztőben és a megtekintőben: táblázat, áthúzás, feladatlista, automatikus link, lábjegyzet, színezett kódblokkok, GitHub-szerű stílus. A sima sortörés a GitHubhoz hasonlóan szóköz (új sorhoz üres sor vagy két szóköz a sor végén kell).
- A doboz szövegének formázott megjelenítése 6000 helyett az első 10 000 karaktert dolgozza fel; a korlátot a README jelzi.
- Új kapcsoló a „Rács és megjelenítés” csoportban: „Markdown forrásnézetben”. Bekapcsolva a saját szerkesztődben a dobozok szövege és a .md fájlok színezett, egyenközű nyers szövegként látszanak; a beállítás a fiókodhoz mentődik. A megtekintő, az előnézet és a letöltött SVG mindig formázott marad.
- A doboz szövege és a .md fájl szerkesztéskor forrásnézetben látszik: egyenközű betű, egyforma méret, balra zárva, a markdown-jelek és a kiemelt részek színezve (az ismert nyelvű kódblokk a nyelv színeivel).
- Húzás közben a konténerrel együtt mozgatott vonalak a dobozok fölött maradnak (eddig alájuk kerültek).
- CSV közös görgetése: aki a CSV-t szerkesztés közben görgeti, annál a többiek – a megtekintőben is – ugyanazt a sort látják.
- Sötét módban a jelenlévők sötét színű neve is olvasható (világosabb árnyalatban).
- A szerver újraindításkor nem vár a nyitott kapcsolatokra, gyorsabban leáll.
