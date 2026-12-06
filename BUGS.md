Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### Doboz szövegének szerkesztése: eltérés a megjelenítéstől (2026-12-06, próbalap: `mappatorles/parity`)
* Nyers markdown a szerkesztőben: illesztett dobozban a címsor `# ` jele is beleszámít a méretbe (a próbán 84 → 61-es betű, a `# ` külön sorba törik), a sor eleji szóközök szerkesztéskor látszanak, megjelenítéskor nem (14 px eltolás). A „szerkesztés a megjelenés szerint” elvvel ütközik – döntés kell, kell-e rajta változtatni.

- Görgethető dobozba kötött vonalvég (`@x,y`): szöveg- és kódfájlnál és CSV-nél a függőleges hely forrássorokhoz kötött (böngészőtől független), de egy hosszú, tördelt soron belül arányos, így a doboz átméretezése után a soron belül kissé elcsúszhat; Markdown, táblázat és passzív .web képpontban tárol. A szerver rajzolója (export, előnézet) a közös egységet csak közelítőleg képpontnak veszi. CSV-nél az olvasó nézet és a táblázatnézet sormagassága eltér.

### .web doboz (2026-12-04)
+ Két géppel, Chrome és Safari: a .web doboz kijelölése (saját és a másiké) élő és passzív dobozon, LiquidGlass és keret nélküli témában is olyan-e, mint a sima dobozé; a „Rendering…” a másik gépen; élő dobozon a fogó görgetése / aloldala a másik gépen (géppel: Chrome–Chrome és Chrome→Safari rendben).
+ Safariban valódi egérrel: aktív .web oldal elhagyása (üres vászon, másik doboz), utána jobb klikk a dobozon – megnyílik-e a menü; a görgetősáv megfogása kijelöli-e a dobozt (élő és passzív). Géppel a WebDriver nem küld `contextmenu` eseményt, ezért szintetikusan ellenőrizve (2026-12-04).
- Safari: az aktív oldalon nyitott jobb klikk után (a hídon át) a szerkesztő dokumentuma nem kap fókuszt (`document.hasFocus()` hamis), a billentyűk (Delete) a régi oldalhoz mehetnek; az Esc működik.
- Az előadó műveleteinek lejátszása szintetikus esemény: a böngésző alapműveletei közül a link követése és a gombnyomás megtörténik, de pl. a szövegbe gépelés billentyűnként nem (helyette a mező értéke megy át), és az Enter nem küld el űrlapot.

- `editedSheetThumbnailIsMadeAfterThePause` (PreviewThumbnailTests) a teljes `test.sh` futásban egyszer elbukott (a bélyegkép 20 mp alatt nem készült el), önmagában és a következő teljes futásban átment: terhelésfüggő időzítés (2026-12-04).

### Weboldal frissítése, önálló .html (2026-12-03)
+ Kézzel (Chrome és Safari): a .web doboz **Weboldal frissítése** gombja – a kérdőablak, a ZIP-, mappa- és fájlválasztó, a mégse ág; csere után a doboz élő ablaka és képe frissül, egy másik böngészőben nyitott szerkesztőben is; a régi változat a lomtárból visszaállítható.
+ Éles szerveren: a frissítés (a lomtárba helyezés és a csere) a `/var/lib/thinknodes/Projects` alatt működik (jogosultságok, egy kötet).
+ Kézzel (Chrome és Safari): az oldaltérképen a .web lenyitása, a „⋯” menük (Feltöltés ide, Csere…, Új mappa, Átnevezés, Lomtárba), fájl ráejtése a .web egy mappájára; a lomtárból visszaállított elem a helyén van.

### .web közös képek és oldaltérkép (2026-12-03)
+ Éles szerveren (frissítés után): a projektmappa közös képére hivatkozó .web oldalak képe passzív és élő állapotban is stabilan látszik (nincs villanás, hiányzó kép); egy nyitott szerkesztő a szerver frissítése után is betölti a .web oldalak képeit; új pillanatkép után az oldaltérkép kártyája néhány másodpercen belül frissül, miközben a lapon dolgoznak.

### Szkriptes .web csak adminisztrátori jóváhagyással (2026-12-03)
+ Éles szerveren az első indítás után: a meglévő szkriptes .web oldalak futnak (egyszeri átállás, `/var/lib/thinknodes/Projects/.web-approvals.json` létrejött); egy szerkesztő által feltöltött új szkriptes oldal a dobozon narancs `</>` ikont kap, nem fut, az Admin gombon jelvény látszik; az adminoldali jóváhagyás után fut.
- `Tests/Perf/web-states-probe.mjs` 3. szakasza (előadás-követés: a követő doboza felébred, együtt görget) egyszer elbukott, újrafuttatva megfelelt – ingadozó, okát megnézni.

### Jelenlét, oldaltérkép, Chat oldal, előadás lapváltása (2026-12-03)
+ Safariban valódi egérrel és billentyűzettel: aktív .web oldalból másik doboz kijelölése, Esc, üres vászonra kattintás után a billentyűk (Delete, Ctrl+Z, Esc) a szerkesztőhöz mennek, nem a régi oldalhoz; jobb klikk az aktív oldalon a szerkesztő menüjét nyitja. (WebDriverrel ellenőrizve, de ott a billentyűk mindig a felső dokumentumhoz mennek, így a beragadt fókusz géppel nem mérhető hitelesen.)
* Jobb klikk az aktív .web oldalon mindig a szerkesztő helyi menüjét nyitja: az oldal böngészős menüje (szöveg másolása, link új lapon) nem érhető el. Ha kell, pl. Alt + jobb klikk adhatná a böngészőét.
- A projekt többi jelenlévője (a szerkesztőben szürkén) WebSocketen frissül; WebSocket nélküli kapcsolatnál csak a következő állapotlekéréskor.
+ Safariban és két valódi géppel szemmel: a jelenlévő gombjának felugró ablaka (szerkesztő és oldaltérkép, szürke gomb magyarázata), az oldaltérkép új elrendezése (projekt gombjai felül, „⋯” a bal oldalon, Tickets / Chat gomb), a Chat oldal, és az előadás követése lapváltáskor (Chrome-ban géppel ellenőrizve).
- Előadás lapváltáskor a követő csak akkor vált lapot, ha éppen él a kapcsolata (WebSocket); aki közben bontott, az a régi lapon marad. Az előadó az új lapon 30 mp-en belül automatikusan folytatja, ha közben más nem indított előadást.
* A jelenlévő felugró ablaka rámutatásra és billentyűs fókuszra nyílik; érintőképernyőn nincs rámutatás, ott az adat nem látszik.

### Más felhasználó dobozmozgatása (2026-12-03)
+ Két valódi kliensen szemmel (Safariban is): a másik felhasználó által húzott doboz – sima, konténer a tartalmával, .web – végig teljesen látszik, és elengedéskor nem ugrik (Chrome-ban géppel ellenőrizve: sima doboz és .web, konténer nem).

### Oldaltérkép (2026-12-02)
- Áthelyezett lap nyitott szerkesztője (2026-12-03): ha a lapot más áthelyezi (oldaltérkép, áthúzás), a nyitott szerkesztő a régi címen marad, értesítés nélkül. A szerkesztő kapjon jelzést (új cím, átirányítás vagy figyelmeztetés).
* A felhasználó jelentése (2026-12-02): a fából a vászon alá (főmappába) áthúzott lap „megmaradt az alkönyvtárban is, és üres bélyegképként jelent meg”. Helyben (Chrome, valódi húzás) az áthelyezés rendben; az üres kép valószínű oka a csak világos változat szerinti bélyegkép-időbélyeg volt (sötét módban a várakozó kép címe nem változott) – javítva. Az almappa főlapjának áthelyezése után a mappa üresen megmarad (szándékos), és névütközésnél a lap sorszámot kap (`al-2`): ha a jelentés erre vonatkozott, megbeszélendő, mi legyen az üres mappával.
- A szkript nélküli lap-űrlapok (`/api/sheet-form`: átnevezés, főlap, rejtés, zárolás, lomtárba) a megtekintővel együtt lekerültek az oldaltérképről (2026-12-03); az API megmaradt, oldal nem használja. Szkript nélkül a lap műveletei most nem érhetők el.

### Élő weboldal a vásznon és az új rajzoló (2026-12-01, `web-live` ág; az új rajzoló az alap)
+ Safariban valódi egérrel / érintőpaddal (2026-12-03): az aktív .web oldal görget; üres vászonra, másik dobozra kattintás vagy Esc után azonnal nem görget, a görgő a vásznat nagyítja (lendületes érintőpad-görgetés kifutása alatt is). Géppel nem mérhető: a Safari WebDriver görgője az iframe-ben nem kelt görgő-eseményt (közvetlenül görget), rendszerszintű görgőhöz a Kisegítő hozzáférés engedélye kell. Chrome-ban géppel ellenőrizve.
- `Tests/Perf/safari-web-states.py`: a `pick()` még Esc-et nyom aktiválás után (az Esc 2026-12-03 óta a kijelölést is feloldja), a Chrome-próba mintájára átírandó; a görgőellenőrzése a WebDriver görgője miatt Safariban nem hiteles.
+ Safariban szemmel (2026-12-03): görgethető .web dobozon aktív állapotban görgetve csak a szerkesztő saját görgetősávja látszik, a jobb felső sarokban nem marad natív csúszka (WebDriverrel ellenőrizve, „Görgetősávok: Mindig” beállítás mellett).
* A kijelölésből kikerült (felfüggesztett / alvó) .web dobozon a saját görgetősáv csúszkája jelzésként látszik marad (szándékos: mutatja, hogy az oldal görgethető és hol tart); ha zavaró, elrejthető vagy csak rámutatáskor jelenhet meg.
+ Élő ablak csak a kijelölt dobozon (2026-12-03, próbaképp): szemmel – kijelöléskor a kép → élő oldal váltása (betöltési idő, villanás, a görgetés a tetején kezdődik), a vonalak helye képen és élőben, több felhasználóval.
* Az első kattintás a kijelöletlen élő .web dobozt kijelöli és rögtön interaktívvá is teszi (a kijelölés lenyomáskor történik); interaktív állapotban az oldal minden fölött áll, a belső elemre kötött vonalak a doboz szélénél eltűnnek (Esc után visszajönnek). Megbeszélendő: csak a már kijelölt dobozra kattintás tegye interaktívvá?
- Elalváskori helyi kép (2026-12-03): csak az ablak görgetését rögzíti, az oldalon belüli görgethető elemekét nem; a kép csak az adott böngészőben él (újratöltés után a doboz megosztott képe látszik). A képkészítés a szerkesztő szálán ~460 ms (DOM-sorosítás ~340 ms, raszter ~40 ms) – lásd az alvó állapot újratervezését.
+ A belső vonalak az interaktív oldal fölött, a görgetés megtartása elalváskor és az alvó doboz húzása szemmel Safariban (géppel csak Chrome-ban ellenőrizve).
+ .web három állapota (2026-12-03) szemmel, Safariban is (géppel csak Chrome-ban): aktív ↔ felfüggesztett ↔ passzív váltás villanás nélkül, a kép egyezik; gépelés az interaktív oldal mezőjébe felfüggesztett ablak mellett (a próbában a billentyű kattintás előtt a korábbi ablakhoz ment – az Esc ezért bármelyik ablakból kilép).
+ Távoli mozgás simítása éles szerveren (valódi hálózati késéssel és ingadozással), `--rate:50` és `--rate:100`.
* Külső webbetű (pl. Google Fonts) a .web oldalon: a .web biztonsági szabálya (CSP) nem engedi letölteni, az élő oldal és a kép is a tartalék betűt mutatja – egyeznek, de nem az eredeti betűvel. Megbeszélendő: engedjük-e (külső kérés a felhasználó böngészőjéből), vagy az importáló tükrözze a betűket.
- `margin: auto` a .web képén csak ott marad meg, ahol van `computedStyleMap` (Chrome, újabb Safari); máshol a flex- / rácselem a szélre csúszhat.
- A próba-Chrome (`chrome.mjs`) kikapcsolt CSP-vel fut: az általa készített .web kép eltérhet (külső betűk). A .web képet érintő próbáknál vissza kell kapcsolni (lásd a terv „Buktató” pontját); érdemes a `chrome.mjs`-ben alapból bekapcsolva hagyni.
* Csak olvasó / szkript nélküli néző és az export a .web dobozon pillanatkép híján a mappa saját képét vagy a helyettesítő kártyát kapja – ha ez kevés, a szerkesztőnek pillanatképet kell készítenie (legyen-e erre figyelmeztetés a dobozon?).
+ Az éles szerveren a .web mappák mellett maradtak a régi, feltöltött előnézetek (`.név.web.tn-preview.webp` / `.png` / `.json`): a szerver már nem használja őket; törölhetők (fájltörlés, engedéllyel), egyébként a .web átnevezésekor / törlésekor tűnnek el.
* Safariban a passzív .web kép eltér az élő ablaktól (2026-12-03, v1 lap): az árnyék szürke téglalapként, a rejtett menü egy felirata halványan látszik (a betű már egyezik). Chrome-ban a kép egyezik. A Safari képkészítésének korlátja; döntés (2026-12-03): marad a saját kép.
* .web külön címről (docs/web-plan.md B változat): ha a .web-et nem megbízható felhasználók is feltölthetik, a homokozó helyett külön hosztnév adja az elkülönítést (DNS, tanúsítvány, CORS) – megbeszélendő, mikor kell.
+ Safariban szemmel (2026-12-03): Google-betűs .web oldal (v1) élőben és képen is a tartalék betűvel jelenik meg, a kijelölés megszűnése után nem változik; az élő .web oldalak a homokozó-váltás (`allow-same-origin` + fejléc-`sandbox`) után is ugyanúgy működnek (kattintás, görgetés, gépelés, aloldal). Géppel: `Tests/Perf/safari-web-sandbox.py`, `chrome-web-sandbox.mjs`, `web-states-probe.mjs`.
- A v1 próbalap egyik képe Safariban az élő ablakban sem töltődik be (kérdőjeles ikon) – a kép formátuma / címe nézendő meg.
+ Felfüggesztett .web ablakok memóriakerettel: szemmel, valódi lapon (sok .web doboz) – kijelölés után visszaváltva azonnal folytat-e, a rejtéskor nincs-e látható váltás a kép és az élő ablak között; Safariban a memória és az üresjárat nincs mérve.
- Távoli dobozmozgatás Safariban: egy (közben megzavart) futásban 324 px-es ugrás látszott egyetlen képkockában; öt további futásban nem (legfeljebb 4–6 px). A próba mostantól jelzi (`nincs ugrás a mozgásban`); ha visszatér: a fogadó lap revíziója változik-e a húzás alatt (mentés közben a mozgás eldobódik-e).
- `safari-web-states.py`: egy futásban a kiszorítás utáni kattintások elvesztek (a következő két futás hibátlan) – ha visszatér, az eseménynaplóval (pointerdown érkezik-e) újra.
+ Előadás-követés .web dobozzal szemmel, két géppel: a követőnél a vezető doboza felébred és vele görget (Chrome-ban géppel ellenőrizve, Safariban nem).
- Passzív .web doboz horgonyos vonala: ha a doboz képe a vonal behúzása előtt készült (a horgony helye nincs a kép mellett), a vonal a doboz szélére fut, amíg új kép nem készül (fényképezőgép); a szerver rajzaiban (export, oldaltérkép) csak pillanatképes doboznál fut a horgonyhoz.
* A felhasználó jelentése (2026-12-02): „beakad, vonal mögé kerül” – Chrome-ban ő húzta be a vonalat, a másik online résztvevőnél rosszul jelent meg. Nem egyértelmű, mi akad be (a doboz, az oldal animációja vagy a vonal vége) és mi kerül mi mögé; a helyi próbákon (egy résztvevő) a rétegsorrend a lap sorrendjének megfelel. Pontosítás kell, utána két résztvevős Chrome-próba.
* A felhasználó jelentése (2026-12-02): nagyon lassú a live nézet, ha animáció van benne. A `?viewer=live` megtekintő megszűnt (2026-12-03), így az élő webdobozról lehet szó – melyik lapon; utána rövid, előre jelzett Chrome-mérés.
- A felhasználónál Chrome konzolján nagyon sok „Applying inline style violates … style-src 'self'” üzenet (2026-12-02). Helyben nem jön elő: a szerkesztőben a .web betöltése, kattintás, Ctrl-os vonalhúzás, húzás, pillanatkép 0 üzenet, a `?viewer=live` megtekintő betöltéskor ~10 (a szerver rajzának `style` attribútumai), az oldaltérkép 0. A megtekintő 2026-12-03-án megszűnt: ha az üzenetek onnan jöttek, velük együtt eltűntek – újra figyelendő; ha maradnak, kell a forrásuk (a konzol jobb oldalán a fájl:sor) és az oldal címe.
- Safariban a .web dobozba húzott vonal alatt kevés a képkocka, a vég bizonytalanul követ (Chrome-ban nincs ilyen; 2026-12-02): az első kör után a felhasználó szerint látványosan jobb, de még érezhetően lassú. Második kör: a kiemelő keret a szerkesztő rétegében (az oldal DOM-ja nem íródik), a vég nem ragad az elhagyott elemre. Safariban nincs mérve: a választás (`elementFromPoint`, a futó oldal elrendezése) a szerkesztő szálán fut – a mérés (Safari-profil) a gép zavartalan használatát kéri.
- Élő weboldal megállítása (2026-12-01): nyugalomban az animált oldal Safariban továbbra is terheli a szerkesztő szálát (a `panteszt/weblap` lapon ~186% processzor mozdulat nélkül) – amíg az egér nem mozog a vászon fölött, a szerkesztő képkockái lassúak (pl. más résztvevő mozgásának követése); az elengedés utáni első képkocka ~130 ms. JS-időzítővel (`setInterval`) hajtott animációt és videót a megállítás nem érint; az oldalba ágyazott al-keretek animációit sem.
+ Az élő weboldal megállítása szemmel nézendő Safariban és Chrome-ban: zavaró-e, hogy az oldal animációja megáll, amíg az egér a vászon fölött mozog; interaktív módban (dupla kattintás) az oldal végig fut-e, és kilépés után nem marad-e megállítva.
* Az élő weboldal megállításának mértéke: most a vászon fölötti egérmozgás is megállít (a lenyomás így nem várja ki az oldal képkockáját); ha zavaró, csak a lenyomás / mozdulat állítson meg.
- A rács kivágásai (átlátszó vászonszínű doboz textúrás vásznon: `cutGridHoles`) és a vászontextúra csoporthúzás közben továbbra is képkockánként újrarajzolják a rács vászonelemét; Safariban ez ugyanazt a lemaradást okozhatja, mint a rács okozta pásztázásnál (PERF.md „A háttérrács pásztázás közben”) – textúrás témán (WhiteBoard) nincs kipróbálva. Géppel (2026-12-01, Safari, `pan-whiteboard` és `pan-glass` próbalap, pásztázás): 60, illetve 56 fps – a képkockaidő rendben, a lemaradást szemmel kell megnézni; a Liquid Glass lapon 29 képkocka 25 ms fölött (az animációk üresjárata 59%).
- A `safari-pan.py` / `chrome-pan.mjs` képkockaidőt mér (rAF): a kép egér mögötti lemaradását (a grafikus folyamat késését) nem látja – a rács hibáját 60 fps-nek mutatta. Olyan mérés kellene, amely a megjelenített képet veti össze az egér helyével (pl. képernyőfelvételből).
+ Az éles szerveren (Safari, publikus felhasználó) a következő élesítés után megnézendő, hogy a pásztázás ott is rendben van-e (helyben, a `panteszt/p100` lapon a felhasználó szerint tökéletes).
- A húzás indulása a `p1000` lapon még ~100 ms (p300: ~40 ms; 2026-12-01, PERF.md „A húzás indulása nagy lapon, 2. kör”): az első mozdulatnál a húzott dobozhoz kötött vonalak átkerülnek a mozgó vonalak rétegébe, a vonalvég-fogantyúik és a doboz sarokfogója kikerül – mindegyik a teljes lap újrarétegezése. A réteg előmelegítése nem segített.
* A húzás indulásának maradék ~15 ms-a (p1000) csak látható változással nyerhető vissza: a mozgó vonal ne kerüljön külön rétegbe (a felirata és a vágása megmaradna, de képkockánként festene), a fogantyúk és a sarokfogó maradjanak a helyükön. Kell-e?
+ A megtagadott foglalás utáni visszaugrás (optimista húzás) böngészőben, két résztvevővel nincs kipróbálva; a logikáját a `Tests/Editor/gestures.mjs` „Azonnali húzás a foglalás előtt” szakasza ellenőrzi (visszatartott és megtagadott foglalással).
* Chrome-ban a .web oldal webbetűje a homokozóban nem töltődik be (CORS; a felhasználó döntése: marad CORS nélkül), Safariban igen. A pillanatkép és az előnézet viszont beágyazza a betűt, így Chrome-ban a kép betűje eltér az élő oldalétól.
- A pillanatkép nem kerül a ZIP-csomagba (rejtett fájl): importálás után elvész.
- Az új rajzolón a 2026-12-01-i mérésben rosszabb lett: a lassú / gyors nagyítás végének leghosszabb képkockája (34 → 100 ms, 33 → 50 ms) és a kijelölt csoport húzásának indulása (79 → 96 ms) a `p1000` lapon – egy futás, megismétlendő (PERF.md).
- Élő ablak átméretezése (2026-12-01, tájékoztató próba, Chrome, `web-live` lap, három futó ablak): ~45 képkocka/mp, a képkockák ~33 ms-osak (az oldal képkockánként újrarendeződik), 50 ms fölött egy sincs. Safariban nincs mérve (ott az oldal a szerkesztővel közös szálon fut).
+ Az élő ablak Safariban szemmel: kattintás és görgetés nagyított / kicsinyített vásznon (géppel csak 100%-on ellenőrizve), horgonyválasztás húzás közben.
+ Előadás-szinkron két böngészővel: a követő ablaka követi-e a vezető aloldalát és görgetését (géppel csak a keretek ellenőrzése és a híd üzenetei vannak tesztelve).

### Szkript nélküli űrlapok (2026-12-01)
- Chrome-ban kikapcsolt JavaScripttel géppel ellenőrizve: Új projekt, Új munkalap, a lap átnevezése / főlap / lomtárba, ZIP-letöltés (a válasz a fájl, rövid jelszónál hibaüzenet); szkripttel a gombok a megszokott ablakokat nyitják. Az Új mappa űrlapja szkript nélkül nincs külön kipróbálva (ugyanaz az út, mint az Új munkalapé).
- Szkript nélkül géppel ellenőrizve (Chrome) a lap rejtése / megjelenítése és zárolása, az almappa átnevezése és lomtárba tétele is. Fájl- és mappaműveletnél a hibaüzenet (szkript nélkül) a Fájlok szekcióban az okkal együtt jelenik meg (2026-12-01; Swift-tesztben ellenőrizve, böngészőben JS nélkül nem).
- Szkript nélkül a lomtárba tétel nem kér megerősítést (az űrlap azonnal megy; a lomtárból visszaállítható).
- A ZIP-letöltés szkript nélkül egyben jön (nem a szerveren előkészített, folytatható letöltés).

### Lomtár, projekt visszaállítása (2026-12-01)
- A lomtárból visszaállított lap csak a kifejezett főlap-jelölést és a laponkénti beállításokat kapja vissza; ha közben más lett a kifejezett főlap, az marad. A korábban (2026-12-01 előtt) lomtárba tett lapoknál nincs ilyen adat.
- Az admin oldalon az új néven való visszaállítás foglalt névnél hibaoldalt ad (nem az űrlapot hibával) – Chrome-ban géppel kipróbálva a sikeres eset.

### Oldaltérkép 3. lépés: fájlkezelés (2026-12-01)
- Chrome-ban géppel, szerkesztőként ellenőrizve: feltöltés a fájlválasztóval, átnevezés, publikussá tétel, lomtárba (megerősítéssel), mind újratöltés nélkül; a `?list` gomb eltűnt. Nincs kipróbálva böngészőben: ráhúzásos és 12 MiB fölötti (streamelt) feltöltés, szkript nélküli feltöltés (csak Swift-tesztben), „Fájlok a vászonra” az oldaltérkép kártyamenüjéből.
- A fájlkezelés csak a mutatott lap mappájának fájljaira van (a Fájlok szekcióban); a többi mappa fájljai a `/<projekt>/?file` oldalon csak letölthetők, ott nincs kezelés.
- Jogosulatlan feltöltés: a ráhúzott (szerkesztőben a beillesztett) fájlnál az ok megjelenik (szerkesztő: üzenetsáv 8 mp-ig; oldaltérkép: piros sáv a Fájlok szekcióban 10 mp-ig). Chrome-ban géppel csak vendégként (belépés nélkül) ellenőrizve; a többi ok (vendégfiók, nem tag, zárolt lap) Swift-tesztben. A szerkesztőben a vásznon kívülre (pl. a fejlécre) ejtett fájlt a böngésző továbbra is megnyitja.

### Csak olvasható szerkesztő (2026-12-01)
- Vendégként csak Chrome-ban, géppel ellenőrizve (`picsa`): kijelölés, húzás, dupla kattintás, Delete, jobb klikk, a „Csak olvasható” jelzés, az Előadás gomb hiánya; a revízió nem változott, konzolhiba nem volt. Nincs kipróbálva: táblázat / CSV és szövegfájl görgetése, előnézetes doboz linkjének követése, keresés, előadás követése, lézer.
+ Safariban, érintőképernyőn és valódi vendégként (másik böngészőben, belépés nélkül) szemmel nézendő a csak olvasható szerkesztő.
- Zárolt lapot (Szerkesztés zárolása) a nem tulajdonos tag is a csak olvasható szerkesztőben kapja (eddig az oldaltérképre került); bejelentkezett olvasóként a „view-select” (más szemében látszó kijelölés) nem megy ki, a kijelölés csak helyi.
- Olvasóként az üres vászonra adott dupla kattintás a böngésző szövegkijelölését teheti a közeli feliratra (pl. a jobb alsó „Vendég” gombra); csak látvány.

### Swift-átnézés (2026-12-01)
- A főoldal minden projektkártyájához a `lastEdited` és a lapszámlálás külön bejárja a projekt mappafáját; nagy adatmappán (61 projekt, 1161 lap) a főoldal release builddel ~1 s (2026-12-01, korábban 3,9 s; PERF.md „Szerver, 2. kör”).
- Az oldaltérkép-jelenlét (`/api/sitemap-presence`) vendégként belépés és CSRF nélkül is jelentkezhet (publikus projektben); projektenként legfeljebb 200 lapfül számít, így a vendégszám felfújható, de a memória nem.
- A lap- és projekt-átnevezés utáni laplink-frissítés a nyitott szerkesztőkön át megy (`live.update`); ha egy lap éppen zárolt vagy hibás, annak linkjei nem frissülnek (a szerver naplóz, a felhasználó nem kap jelzést).
- A régi változásfigyelő csatornák 30 perc használatlanság után törlődnek (2026-12-01): az ennél tovább alvó lapfül a következő kérésnél 410-et kap, és újratölti a figyelt részt – böngészőben (alvó laptop) nincs kipróbálva.

### Design és felhasználók (2026-11-30)
- A Fiókom oldal (`/account`) űrlapjai (avatar, szín, jelszócsere) csak Swift-tesztekkel vannak ellenőrizve; böngészőben csak a tesztmódos (tárolt fiók nélküli) változata látszott. Valódi fiókkal szemmel nézendő, világos és sötét módban.
- Laplink bélyegképe: ha a céllapnak beállított előnézeti képe van, és csak a képfájl cserélődik (a lap nem), a bélyegkép a céllap következő mentéséig a régi marad.
- A lapra nem tett fájl jelölése (oldaltérkép) a projekt minden lapját beolvassa (a gyorsítótárból); nagy projektnél a mappaoldal készítési ideje nincs megmérve. A más projektből (abszolút linkkel) használt fájl „nincs lapon” jelet kap; a szöveges laplinkek (`@/…`, URL-ek a dobozok szövegében) nem számítanak használatnak.
- Újratöltés nélküli űrlapok (`inplace-forms.js`): a szerver hibája (JSON) szkripttel felugró üzenetként jelenik meg, szkript nélkül a böngésző a nyers hibaszöveget mutatja. Szkript nélkül böngészőben nincs kipróbálva (csak Swift-tesztekkel: az űrlapok és az átirányítások); szkripttel Chrome-ban: oldaltérkép (rögzítés, zárolás, jelszó-űrlap, Szerkesztők kezelése, lapváltás eltérő szerkezetnél), admin (Hozzáférés mentése), főoldali kártyamenü. A Fiókom oldal űrlapjai szkripttel csak valódi fiókkal próbálhatók (tesztmódban nincs fiók).
+ A Log szűrőgombjainak és a fontos ticketek halványsárga hátterének kinézete Chrome-ban világos és sötét módban ellenőrizve; Safariban szemmel nézendő.
- Az admin oldal két sávja és a felhasználók új sorelrendezése Chrome-ban 1440 és 375 px-en szemmel ellenőrizve; tesztmódban (a saját fiók nincs a listában), így a letiltott saját Törlés gomb csak Swift-tesztben látszott.

### Fejléc és Fiókom (2026-11-30)
- A fejléc piros jelvénye (olvasatlan Log-bejegyzések + csevegés-említések) szkripttel jön, szkript nélkül nincs. Chrome-ban géppel ellenőrizve csak említésekkel (élő növekedés, olvasáskor eltűnik); a Log-bejegyzésekkel együtt nem. A Fiókom projektblokkjai szkript nélkül is teljesek; projektenként legfeljebb 3 ticket és 3 említés látszik.
- A Fiókom csak azokat a projekteket mutatja, ahol a felhasználó létrehozó vagy szerkesztő; az admin (ha nem tag) üres listát lát.
- Csevegés-említés: az üzenet elküldésekor kerül a megemlített gyűjteményébe (`.mentions/<név>.json`), a projekt csevegésének megnyitásakor kerül ki. A projektszintű csevegés előtti (laponkénti) említések elvesztek; csoport (`@csoport`) említése nem számít.
- Az oldaltérkép csevegés-szekciója a projekt legutóbbi 30 üzenetét, a Chat oldal (`/<projekt>/?chat`) a legutóbbi 1000-et mutatja (régebbi lapozás nincs); az üzenetek törlése és a „Logba” küldés csak a szerkesztő csevegőjéből érhető el.
- A Vissza gomb elrejtése a `Referer` fejlécből dönt: ha a böngésző nem küldi (szigorú adatvédelmi beállítás), a Vissza sosem jelenik meg (az X ugyanoda visz).
+ Safariban és valódi mobilon szemmel nézendő: a fejléc új sorrendje, a felhasználó-gomb jelvénye, a Fiókom profil-kártyája és felugró ablakai.
- A `previewRasterIsAFixedSizeWebP` teszt egyszer elbukott közvetlenül egy fordítás után (a külső `rsvg-convert` / `cwebp` a gép terhelésekor); külön és újra a teljes készlettel zöld. Ha megismétlődik: a 20 mp-es időkorlát vagy a párhuzamos futás az ok.

### Oldaltérkép, 1. lépés (2026-11-30, `sitemap` ág)
- A névátállítás a dobozok laplinkjeit frissíti, a Log bejegyzéseinek munkalap-hivatkozásait (`@/lap/allap`) és a mappák fájljainak nevét nem (a régi címek átirányítása miatt a Log hivatkozásai működnek, amíg nincs ütköző új név). A régi címek átirányítása csak akkor lép életbe, ha a régi cím nem létezik – macOS-en (kis- és nagybetűt nem megkülönböztető fájlrendszer) a csak kisbetűsre változott név régi címe átirányítás nélkül is megnyílik, Linuxon átirányít.
- A csomópont címkéjének javítása és a lapléptető csak JS-tesztekkel és Chrome-ban géppel (a lapléptető) van ellenőrizve; a címke gépelését böngészőben kézzel nem próbáltam.
- A Log gombja a fejlécből kikerült, így a szerkesztőből és a régi lapoldalról a Log közvetlenül nem érhető el (csak az oldaltérképről, a főoldali kártya jelvényéről és a címből). A főoldal élő Log-összesítője (`data-log-total`) is megszűnt; a projektkártyák jelvénye marad.
- A régi `/api/sheet` és `/api/subworksheet` végpont megmaradt (régi kliensek, tesztek): ezek nem tisztítják a nevet. Az átnevezés (lap, mappa, projekt) sem tisztít.
+ A közösségi előnézet valódi Facebook / LinkedIn / X megosztással nincs kipróbálva (helyben nem érhetők el a lapok); élesítés után a Facebook „Sharing Debugger”-ével nézendő meg. A kép címe a kérés `Host` fejlécéből és a TLS / `X-Forwarded-Proto` alapján készül: fordított proxy mögött a proxynak ezeket tovább kell adnia.
+ Safariban szemmel nézendő: az oldaltérkép elrendezése (2026-12-03 óta nagy vászon nélkül, csak bélyegképek) és a fa összecsukása.
- Vendégként (belépés nélkül, publikus és zárt projekten) az oldaltérkép csak tesztekkel van ellenőrizve, böngészőben nem (a helyi próba tesztmódban futott, ahol mindenki admin).
- A lap rajzának `ETag`-je a lap revíziójából, a módból és a szerver indulásából áll: ha a rajz a revízió változása nélkül változik (pl. egy fájl cseréje a mappában, amelyet a lap mutat), a böngésző a régi képet tartja a szerver újraindításáig vagy a lap következő mentéséig.
- Az oldaltérkép változásfigyelése a mappa és a közvetlen almappák lapjaira ébred; a mélyebb szintek tartalmi változása (pl. új kép a kártyán) csak újratöltéskor látszik.
- Az oldaltérkép kártyáinak helyi menüje (átnevezés, főlap stb.) és a mutatott lap helyben váltása csak Chrome-ban, kézi próba nélkül van ellenőrizve (a kattintások géppel, a menü nem).
- Nagy projekten (több száz lap) az oldal készítési ideje nincs megnézve; a korlát 400 lap / 150 mappa / 600 fájl.
- A szerkesztő laplinkes előnézet-dobozai most a bélyegképet (WebP) mutatják az SVG helyett: böngészőben nincs megnézve (csak a szerveroldali beágyazás van tesztelve).
- A „projekt elhagyása” a szobák kiürülésén múlik: bezárt ablaknál a kapcsolat türelmi ideje és a 45 mp-es takarítás után (a következő jelenlét-kéréskor) számít elhagyottnak, ezért az azonnali bélyegkép ilyenkor késhet; ha senki más nincs a szerveren, a 30 mp-es időzítés hozza.
- A Projekt beállítások ablaka csak szerkesztési joggal látszik; a csak olvasó tagok (és a vendégek) már nem látják a projekt állapotát (nyilvános, zárolt stb.) az oldaltérképen.
- A Felhasználók szekcióban az oldaltérképet nézők szkript nélkül nem látszanak; a lapfül bezárása után (ha a kijelentkezés nem ért át) legfeljebb 45 mp-ig még látszanak. Egy vendég, aki egyszerre szerkesztőben és oldaltérképen is van, kétszer számít.
- A projekt saját képének választója csak a projekt gyökérmappájának képeit (PNG, JPEG, GIF, SVG) kínálja, feltöltés nincs; az állapot csak „Saját kép”, a forrás neve nem tárolódik.
- Az `editedSheetThumbnailIsMadeAfterThePause` teszt egyszer elbukott teljes tesztterhelésnél (az időzített bélyegkép 20 mp alatt sem készült el); utána négy teljes futás hibátlan – figyelendő.
- Az élő frissítés ritkítása (3 mp csend, legfeljebb 10 mp) csak egy-egy húzással van kipróbálva, folyamatos, több perces szerkesztéssel nem; a ritkítás csak az oldaltérképen van, a többi oldal (főoldal) minden változásra azonnal frissül.

### A rajzoló (2026-11-29 – 2026-12-01; a régi rajzoló 2026-12-01-én törölve, egyetlen rajzoló van)
+ A konténer szövegének újratördelődése húzás közben javítva (Chrome-ban géppel ellenőrizve); Safariban a felhasználónak szemmel kell megnéznie a `LiquidGlass` lap „Konténer” dobozán, hosszú húzással.
+ Safariban szemmel nézendő: a lézer, a többiek egérmutatója és a kijelölő téglalap (canvas) helye pásztázás és nagyítás közben (a név / avatar címke, a szaggatott keret), a táblázat cellaszerkesztése nagyított vásznon, a konténer hosszú húzása. Ha a mutatókkal baj van: `tnPerf.overlay = "svg"`.
+ Hiteles mérés az egyetlen rajzolóval nincs Safariban (csak tájékoztató próbák és működési ellenőrzés); Chrome-ban a 2026-12-01-i rövid mérés (PERF.md). Mérés előtt szólni kell.
- Safariban a működési kör (`safari-dom.py`) csak a `p300` és a `tema-4` lapon futott hiba nélkül (2026-12-01); hátra a többi `tema-*`, a `LiquidGlass` és a `tabla` (a táblázat szerkesztése). A Safari ablakának végig látszania kell (kb. 1 perc laponként), takarásnál megáll („0 képkocka”).
- A `safari-dom.py` konténerhúzás-lépése a `p300` lapon nem talál fogható konténert („kapott None”, figyelmeztetés; a régi rajzolóval is így volt): a `__perf.container()` keresése nézendő.
- Még újrarétegez: vonal kijelölése (az áttetsző sáv és a maszk megjelenése), más felhasználó jelölése és a keret nélküli / kép / csomópont saját kijelölése (SVG-szűrő), animált doboz (`node-motion`) kijelölése, szerkesztés és átméretezés kezdete (nagyobb ráhagyás). Nincs mérve, melyik mennyit számít.
- A mozdulatok vége (elengedés) a `p1000` lapon 130–250 ms (a kezelő ~25 ms, egy újrarétegezés ~40 ms, a teljes vonalréteg újrafestése ~40 ms: az 1434 vonal egy festési egység; vonalvég áthúzásánál és új vonalnál ezért 200–250 ms). Irány: a vonalréteg felosztása több festési egységre. A téglalapos kijelölés a `p1000` lapon ~29 fps (a találatok keresése képkockánként minden dobozra és vonalra fut).
- A festési határ rögzítése után a kompozitor-rétegek száma kicsit nőtt (`p300` 51 → 54, `p1000` 32 → 41, `LiquidGlass` 59); az ok nincs felderítve.
- Nagyon kicsinyítve (kb. 17% alatt) a kijelölt doboz sarokfogójának fogható területe a doboz 80 képpontos ráhagyásánál levágódik. A dobozok ráhagyása állandó 80 képpont (szerkesztés és átméretezés közben 240): az ennél messzebb kilógó rajz (nagyon nagy árnyék, hosszú csomópontfelirat) le van vágva.
- A `LiquidGlass` lap üresjárata a 25%-os elvárás fölött van (~30%).
* Erősen kicsinyített nézetben (kb. 35% alatt) a 10 képpont sugarú vonalvég-fogantyú lefedi az apró dobozok közepét: a kattintás a vonalvéget fogja meg, nem a dobozt jelöli ki (Chrome-ban és Safariban egyformán). Ugyanez a csomópont 13 képpontos fogható sávjára (`.junction-handle`): kicsinyítve a csomóponthoz kötött rövid vonal közepén a csomópont van felül (2026-12-01: ez volt a `safari-dom.py` „doboz van felül a vonal közepén” eltérése). Döntendő: maradjon állandó a fogantyú, vagy kis nagyításon zsugorodjon / kapcsoljon ki.
- A húzott vonal előnézetének fehér szegélye (`non-scaling-stroke`, a vonal vastagsága + 3) a nagyítással együtt skálázódik; csak látvány, húzás közben.
* Húzás közben a dobozhoz kötött vonal felirata és fogantyúi nem látszanak, a vonal a dobozok fölé kerül, a kijelölt vonal áttetsző sávja eltűnik; a mozdulat végén visszaáll (a Chrome-ban ezek képkockánként újrarétegeznének). Elfogadható-e? (Összefügg a húzás indulásának maradékával, lent.)
- A HTML-tartalom (táblázat, fájl, hang, YouTube) még `foreignObject`-ben van a doboz SVG-jében (terv 2/4); a Safari-kerülőutak ezért megmaradtak.
- A „ring” (forgató) dobozanimáció a Chrome-ban lépésenként a teljes lapot újrarétegezi; átírandó forgatás nélkülire, vagy saját rétegre.
- Sorozatos kijelölésnél egyszer 416 ms-os képkocka volt a `LiquidGlass` lapon (egyszeri, ok ismeretlen).
- A Chrome-mérőkészletben nincs forgatókönyv arra, hogy másik résztvevő kurzora mozog, miközben figyelünk (a canvasos mutató fő haszna); a `chrome-drag.mjs` mintájára két böngészővel megírandó.
- Canvas-módban a kurzor avatarja az első megjelenéskor egy pillanattal később rajzolódik ki (az ikon betöltéséig csak a nyíl látszik).
- A `chrome-type.mjs` a szövegfájlba gépelt szöveget visszavonja, de nem ellenőrzi, hogy a fájl tartalma valóban visszaállt-e; a `chrome-drag.mjs` vonalvég-áthúzása után sincs ellenőrzés (csak visszavonás).
- A Safari-futtató (`bench-all.py`) csak a `perf.py` régi forgatókönyveit futtatja: betöltés, gépelés, vonal átkötése és memória Safarira nincs.
- A mérőkészlet futásai tesztmódban „Tester” felhasználókat hagynak a szerveren, ha a böngésző nem szabályosan zárul (a szerver újraindításáig).

### Rajzolási terv, 6. fázis – Swift rajzmag (2026-11-29, `render-v2` ág)
- A `ThinkRender` rajzolója közvetlenül SVG-szöveget ír: a jelenetleírás (rajzelemek) és az SVG-író nincs szétválasztva, natív (Core Graphics) rajzoló így még nem építhető rá.
- A modul fordítása Swift 5.9-es manifesttel / Xcode 15 alatt nincs ellenőrizve (a 6.0.3-as eszközzel fordul); a `Public` mappa helyét a natív kliensnek a `RenderResources.publicDirectory`-n át kell megadnia.

### Rajzolási terv, 3–4. fázis – nyugalmi képek, export (2026-11-29, `render-v2` ág)
* A szerver képe a táblázatoknál láthatóan eltér az élő HTML-től (sormagasság, tördelés; a táblázatos képrészek 20–32%-a más): elfogadható-e nyugalmi képként, a felhasználó dönt (`contentRest`, alapból ki).
- Nyugalmi képnél a doboz mentett görgetési helyzete és a kijelöléskori váltás (kép → élő HTML) villanása nincs ellenőrizve; a „Tartalom a dobozhoz” táblázat mindig élő.
- A grafikon nyugalmi képéhez a szerver az adatforrás dobozát is kirajzolja (a képen kívülre esik, de a válaszban benne van); a grafikon képe minden mentés után újra letöltődik (a címe a lap revízióját viszi).
- Az export és az előnézet még nem a darab-gyorsítótárból áll össze; a letöltött SVG-be a képek kétszer kerülnek (megjelenítés + letöltési link: `p300` 18 MB, `p1000` 37 MB).

### Fájl- és munkalapkezelés, files ág – elemzés (2026-11-29)
- Fájl átnevezése után a régi néven nem tölthető fel új fájl a dobozos (12 MiB alatti) úton: a `mediaFiles[régi név] = új név` megfeleltetés ütközésnek számít; a streamelt úton viszont igen, és akkor a régi névre hivatkozó dobozok az átnevezett fájlt mutatják.
- A Log címkekeresése (`TrackAccess` `visit`) csak a mappák főlapjait nézi, a többi lap dobozainak `#címke`-it nem.
- Lap nélküli projekt ZIP-exportja elkészül, de nem importálható (a gyökérben lap kell); a mappakártya „Elrejtés” parancsa hatástalan.
- A mappaműveletek és a feltöltés joga a mappa főlapjáé: ha a főlap zárolt (laponkénti zárolás), a nem tulajdonos szerkesztő a mappa fájljait sem kezelheti.
- Teljesítmény: a lap feloldása (`sheetPath`, minden API-kérés, a jelenlét lekérdezése is) mappabejárással és fájlonkénti időlekérdezéssel jár; a `projectSheetsLocked` laponként újra bejárja a mappát (használatkeresés, lomtár). Nagy projektnél mérendő, kell-e gyorsítótár.
* A közvetlen címen a PDF elkülönítés (sandbox CSP) nélkül nyílik meg, mert különben a böngésző nem mutatja; a PDF-be ágyazott szkript a böngésző PDF-nézőjében fut, nem a webcímen. Elfogadható-e?

### Rendszeraudit (2026-11-28)
+ A chat olvasottsági kulcsa projektenkénti lett: frissítés után egyszer olvasatlannak látszhatnak a projekt csevegésének üzenetei – szemmel nézendő, zavaró-e.
- A jelszópróba-korlát a kapcsolat címét használja: fordított proxy mögött minden kérés a proxy címéről jönne (közös keret). A proxy még nem eldöntött; a kapcsolóval megoldható változat a TODO-ban.
+ Élesben (Linux, systemd) egyik audit-javítás sincs kipróbálva.

### Fájl- és munkalapkezelés – használati logika és felhasználói élmény (2026-11-29)
Elméleti hibák (a működés logikájából adódnak):
- A lap címe állandó (`mappa/lapnév`), de a régebbi, mappára mutató laplinkek és Log-hivatkozások (`@/al#doboz`) továbbra is a mindenkori főlapra visznek; főlapváltáskor ezek más lapot nyitnak, a `#doboz` eltörik. A Tallózó „Link erre a lapra” is a mappát adja, nem egy lapot: a link-választóban a lapok is legyenek választhatók.
- Lap vagy fájl mappák közötti áthelyezése nincs (csak a mappán belüli átnevezés); átrendezni csak ZIP-pel lehet.

Használati logika, érthetőség:
- A „Szerkesztés zárolása” felirat ugyanaz lapnál és projektnél, de a projekt főlapján az egész projektet zárolja.
- A szerkesztő „Új munkalap” parancsa most testvérlapot hoz létre; almappát a szerkesztőből nem lehet (csak az oldaltérképről).
- A mappába feltöltött fájl egyik lapra sem kerül fel; a „Fájlok a vászonra” csak az oldaltérkép lapkártyáinak helyi menüjében van (jobb klikk), nehezen található. A szerkesztőből nem érhető el.
- Eltérő méretkorlát: az oldaltérképen szkripttel 4 GiB (stream), szkript nélkül (űrlap) fájlonként 12 MiB, a szerkesztőbe húzva 12 MiB.
- Publikus projektben a mappába tett minden fájl a közvetlen címen nyilvános, akkor is, ha egyik lapon sincs; az oldaltérkép erre csak a „publikus” és a „nincs lapon” jelöléssel figyelmeztet.
* Döntendő: kell-e lap és fájl áthelyezése mappák között (húzással az oldaltérképen).

### Log / ThinkTrack (2026-11-28)
- Chrome-ban nincs megnézve: a Log oldal nyilvános projekt nem tag olvasójaként (K1) – tesztmódban mindenki admin, ehhez külön (nem tag) fiók kell.
+ Safariban és release buildben (élesben) nincs kipróbálva.

### YouTube-doboz (2026-11-28)
+ Safariban nincs megnézve (foreignObject-be tett iframe: a nagyítás / görgetés közbeni helye kérdéses).
* Lejátszás közben a doboz a lejátszón át nem húzható és nem jelölhető ki (az iframe kapja az egeret); előbb be kell zárni.
* Közös szerkesztésnél a lejátszás csak a saját böngészőben fut (nem szinkronizált).

### Önálló SVG natív rajza (2026-11-28)
+ Safariban, Firefoxban, Inkscape-ben nincs megnézve (Chrome-ban és librsvg-vel dobozonként összevetve).
- A hangdoboz csúszkája és gombja közelítő rajz; nyers AAC-nál a hossz a kódoló bevezető mintáival kicsit hosszabb lehet.
* Az élő szerkesztés közbeni (még el nem mentett) görgetés az SVG-ben nem látszik, csak a mentett.

### Struktúra-konténer (2026-11-27)
+ Safariban nincs kipróbálva: összecsukás, Swift-forrás, elrendezés, átméretezés, kétirányú szerkesztés.
- Az egyetlen belső konténer (pl. `{"tagok": [...]}`) kitöltése a kézzel méretezett külsőben csak egységtesztben ellenőrizve (a kézi méret tartása Chrome-ban rendben).
- JSON-számok forrásbeli alakja (39.10, nagy egész) a `JSON.parse` forrásszöveg-hozzáférésével marad meg: Chrome-ban és Node-ban igen, Safariban nincs kipróbálva (ha nincs, 39.10 → 39.1). A Safari-automatizálás ebben a környezetben nem indul (a `safaridriver` „Operation not permitted”).
- A húzási rétegbe emelt csoport belső vonalai (2026-11-28 óta a rétegben, a dobozok fölött): Safariban nincs mérve; a csoportból kifelé futó vonal a fő jelenetben marad, a csoport dobozainál a réteg alatt.
- Nem teljes Swift-elemző: szokatlan szintaxisnál (makrók, `#if`, több változó egy deklarációban, `let (a, b) = …`, operátor-függvények) kimaradhat vagy rossz lehet egy tag.
* Rejtett (összecsukott) dobozra a kereső találhat; kijelölni / szerkeszteni nem lehet, amíg a konténer össze van csukva – nyíljon-e ki a konténer a találatra.
* Objektum / struct elemei a szélesebbre húzott konténerben is egymás alatt maradnak (a fölösleg üres); csak a tömb tölti ki a helyet.
* A rátakarás jelzése csak az élő adatkapcsolatú struktúra-konténeren látszik (sima dobozon / konténeren nem).
* A számított változó és a függvény is szaggatott keretet kap – maradjon így?
* A konténerből kihúzott doboz a JSON-ból is kikerül (szándékos, kétirányú; visszavonással visszaáll); véletlen kihúzásnál adatvesztésnek tűnhet.

### Telepítő szkriptek (2026-11-27)
+ Linuxon (root, runuser, systemd-csere) a szétválasztott `update.sh` / `build.sh` / `daemon.sh` nincs kipróbálva (macOS-en igen).

### Jobb gombos pásztázás és helyi menü (2026-11-27)
+ Safariban nincs kipróbálva; valódi Windows-böngészőben sem (a `contextmenu` felengedés utáni sorrendje csak egységtesztben).
+ Trackpaden a kétujjas kattintás + húzás pásztázása kézzel nézendő.

### Gyors eszközök (a tulajdonságpanel helyett, 2026-11-27)
- A .web prezentáció (weboldal) doboza nem volt a mérőlapokon; a lenyíló csoportok gombjainak ikonja nincs végignézve (a sorokban alapértelmezett fájl-ikonos gomb nem maradt).
* Háttér nélküli gombok tarka tartalom fölött nehezebben olvashatók.
+ A lenyíló lista zárása (kívül kattintás, Esc) Safariban kézzel nézendő.

### Fejléc- és eszköztárgombok (2026-11-27)
+ A tömör gombok szemmel nézendők a többi témában (Blueprint, WhiteBoard, Minimalist), világos és sötét módban.

### Érintőképernyő, mobil GPU (2026-11-27)
* Normál módban a tableten ~40 kompozitált réteg van (LowPerformance módban 11): ha lassú / villog, érintőképernyőn alapból LowPerformance, vagy nem kompozitált animációk.
+ A vászonréteg a tableten 7680 × 3984 eszközpixel; mobilon kisebb overscan megfontolandó (tableten mérni).
+ iPaden / Safariban nincs kipróbálva.

### Eszköztár: „Rács és megjelenítés”, „Mind” csoport (2026-11-27)
* Windowson a Ctrl+F a böngésző keresőjét, a Ctrl+H az előzményeket írja felül (Macen szabad).
* A billentyűk (S, G, L) nem jeleznek vissza látható módon, ha a csoport zárva van.
+ Safariban és keskeny (mobil) eszköztárnál a lista helye kézzel nézendő.

### Filctoll, lézer, egyszeri eszköz (2026-11-27)
+ A gomb hosszú nyomása (0,45 mp) valódi egérrel és érintéssel; Safariban az egész.
- A lézer és a filc Safariban nincs mérve (Chrome-ban két böngészővel rendben, a megtekintőből is).
- A jelenlévők egérmutatói ([data-mouse-layer]) még a vászon-SVG-ben vannak, ugyanazzal a festési költséggel (a lézer már canvason).
+ Zoom és lézer / megosztott egérmutató Safariban valódi görgővel és trackpaddel, két böngészővel (a fogadó oldalon a mutató helye).
* A többieknél a lézer halványuló vonala Esc-re nem törlődik azonnal, hanem 2,2 mp alatt elfogy.
* A filc vonalképe a lézertől eltér (lágy szegély + mag, lekerekített végek); ha azonos kell, a `tools.marker.layers` / `taper` állítandó.
* Bekapcsolt lézerrel a dobozok rámutatási kurzora (pointer, copy stb.) helyett is a pálca látszik.

### Szerver Fedora 45-ön (2026-11-27)
* A szerver a legújabb Swifttel (most 6.4.3) és a legújabb csomagokkal fordul, a fejlesztőgép 6.0.3-mal és rögzített csomagokkal: a Linuxon előjövő fordítási hibák csak a szerveren derülnek ki (TODO.md, Fejlesztőgép és szerver).
- A `build.sh` Linuxon `--build-system native`-val fordít (a Swift 6.4 Swift Buildje a Fedora GNU `ld` verziókimenetét nem tudja JSON-ként olvasni); a SwiftPM szerint a native elavult, későbbi kiadásból kikerül: ha a Swift Build javul, visszaállni az alapértelmezettre (`THINKNODES_BUILD_SYSTEM=swiftbuild`-del kipróbálható).
+ Az új, önfrissítő telepítés (`SWIFT_LINUX=latest`, `libxml2_2.13` magától, `swift package update`, visszaesés a legutóbbi jó verziókra) csak Macen és szintaxisra ellenőrizve; Fedora 45-ön kipróbálandó.
+ Az új Fedora-telepítés teljes folyamata (`git clone` → `install.sh` → `daemon.sh`) tiszta gépen nincs végigpróbálva.
+ Élesben megnézendő, hogy újraindításkor eltűnt-e a `Could not stop HTTP server: Abort.500: Server stop took too long` (2026-11-28 óta leálláskor a hosszú lekérdezések és az élő kapcsolatok azonnal elengednek).
* Indításkor `Failed to set thread priority for worker thread … errno=13` (a szolgáltatás nem rootként fut): ártalmatlannak tűnik.
+ A régi `thinknodes.service.d/chromium.conf` drop-in megmaradt a szerveren (ártalmatlan, kézzel törölhető).
+ A Chromium törölve a kódból és a telepítőből (2026-12-02): a szerveren a `chromium-headless` csomag (`dnf remove chromium-headless`) és a szolgáltatásfájl `THINKNODES_CHROMIUM` sora kézzel törölhető (a sor a következő `daemon.sh`-futáskor magától kimarad); ártalmatlan, ha marad.
+ A `librsvg2-tools` és `libwebp-tools` csomag a meglévő szerveren megvan-e (nélkülük a régi SVG-előnézet megy): `dnf install librsvg2-tools libwebp-tools`.
+ A Swift `JSONDecoder` macOS 13-on egyes lebegőpontos literálokat 1 ulp pontatlansággal olvas (`platformJSONDecoderDoublePrecision` figyelmeztet); élesben (Fedora, swift-foundation) ellenőrizni; ha ott is pontatlan, saját számolvasó a `.tntable`-höz (server/docs/EXCEL.md 12. fejezet).

### WhiteBoard (2026-11-25, 2026-11-26)
- A vászontextúra kétszintes kitöltésének költsége mozdulat közben sok dobozos lapon (p300) nincs mérve, főleg Safariban.
+ A textúra sűrűsége és erőssége szemre állítandó (csempe 192 vászonegység; erősség: világos vászon 0,45, sötét karton 0,2, papír 0,4).
+ A füzetvonal helye az alapvonalhoz képest (Chrome ~2 px, Safari 2,5–3,5 px alatta); a Safari 14 px-es legkisebb betűmérete miatt a kicsi címsorok sávja eltérhet.
- A füzetlapon a kép és a táblázat magassága nem a sormagasság többszöröse: utána a sorok elcsúszhatnak.
* Füzetlapon a markdown lista elemei között egy üres sor van (a sorvonalak tartása miatt).
+ Szemmel nézendő: kijelölt füzetlap / cetli kerete, a kódfájl doboza, szabadkézi doboz kijelölése és átméretezése, zárolt konténer, megtekintő és SVG-export a füzetlappal, a cetli táblázatszerkesztése.
- Az önálló SVG-export nagy fájlokkal (videó, nagy PDF; elemenként 20 MB, összesen 100 MB beágyazva) nagyra nő; a letöltés ideje nincs mérve.

### Kapcsolatvesztés (2026-11-26)
- Safariban a szerver visszatérése utáni viselkedés (nincs újratöltés) nincs megnézve, csak Chrome-ban.
+ Valódi hálózatvesztés (Wi-Fi ki, alvás utáni ébredés) és élesben a fordított proxy (502-es válaszok) mögötti viselkedés.
* A kapcsolat nélkül még be nem töltött fájltartalmak (szövegfájl, táblázat, kép) offline nem töltődnek be; a már betöltöttek látszanak.

### Minimalist téma (2026-11-26)
+ Safariban nincs megnézve.
* A „Kiemelés” árnyéka a témától független (tömör, eltolt); a Minimalistban halványíthatná / kikapcsolhatná a téma.
* A Pasztell paletta közép-tónusú színei világos módban gyengébben válnak el a vászontól (2,3:1, a többi paletta 3,3–3,6:1).

### Üresjárati terhelés és akadások (2026-11-26; PERF.md „Üresjárat”)
* A Liquid Glass lapon 9 futó animációval Chrome ~17–21%, Safari ~25% + 5% WindowServer: ha sok, kevesebb lépés/mp vagy csak a látható animációk.
+ Firefox nincs a gépen: a CSS-animációk (offset-path a futó pöttyön) ott nincsenek kipróbálva.
+ Szemmel nézendő Chrome-ban és Safariban: a LowPerformance mód, a dobozanimációk látványa a letöltött SVG-hez mérten, a kúpos vastag vonal lüktetése.

### Főoldali .webp előnézetek (2026-11-26)
+ A rámutatás-effekt világos módban és érintőképernyőn; Safariban, hogy a többi kártya nem villan fel; a sötét módú kiemelkedés-árnyék (Chrome-képernyőképen látszik) szemre.
* Ötlet: a „További munkalapok” kártyái és a linkes dobozok képe is kaphatna `.webp` változatot (most a teljes SVG-t töltik).

### Táblázat- és CSV-szerkesztés (2026-11-24 – 2026-11-26)
+ Skálázott táblázatban valódi egérrel: kattintás, húzásos kijelölés, oszlopszélesség húzása, sor / oszlop kijelölése, nagyított vásznon is (Safari).
+ CSV illesztve (táblázatnézettel) Safariban: kattintás, dupla kattintásos szerkesztés skálázva; a CSV cellaszerkesztése, a „méretre igazítás” gomb, a 800%-os nagyítás, a zoom-kijelző helye Safariban.
* Skálázott szerkesztésnél a fejlécsávok és a képletsor is kicsinyül, és a doboz belső margóján állnak; nagy kicsinyítésnél a képletsor nehezen olvasható.
* „Tartalom a dobozhoz”: 200 sornál hosszabb táblázatnál és CSV-nél az olvasó nézet az első 200 sort skálázza, a szerkesztő az összeset.
- A táblázatszerkesztő fejlécsávjai egyedi sormagasságnál és a „méretre igazítás” gombbal még nézendők; a görgetés sebessége az új szerkezettel nincs mérve.
* A CSV olvasó nézet legfeljebb 1000 sort / 60 oszlopot és a fájl első 200 000 karakterét mutatja; az ezen kívüli cellára eső társ-kijelölés nem jelenik meg.
- Nincs mérve: egy 1000 × 60-as CSV kirajzolásának és görgetésének ideje (Safari, megtekintő és szerkesztő).

### Egységes gombok, vonalak, Liquid Glass (2026-11-25, 2026-11-26)
+ Szemmel nézendő: a rámutatás kiemelése érintőképernyőn, a fejléc gombjai mindegyik témában, a megtekintő eszköztára, a kép rámutatása Liquid Glass témán, a csevegőablak világos Liquid Glass módban, a felugró Megjelenés panel kis ablakban.
+ Liquid Glass: a kattintásgyűrű és a rámutatás áttűnései szemre, más felhasználó kijelölésének glow-ja két böngészővel, a gyors eszközök és a helyi menü üveghatása, a többi négy paletta, mobil.
* A vonal animációja minden húzás alatt szünetel (a nem érintett vonalaké is); nagy lapon a húzás elején és végén az animált vonalak újrarajzolódnak.
* A fejléc gombjai nem kapnak üveghatást (a szerkesztő munkaterületén kívül vannak).
+ Safariban: a futó pötty (szerkesztő, megjelenítő, export), a három vonalméret régi munkalapokon, a fájlnév helyben szerkesztése (ékezetek, Enter, Esc), a gyors eszközök az ablak négy sarkában.

### Igazítás, sarokfogó, vászonszín, színválasztó (2026-11-26)
- Vászonszínű doboz textúrás vásznon (maszkolt takarás): Safariban nincs mérve sok vászonszínű / sok átfedő elem költsége, és a fájldoboz maszk alatt.
* A takarás a doboz szabályos alakját követi, a WhiteBoard szabadkézi körvonalát nem; vászonszínű fájl- és grafikondoboz textúrás vásznon a vászon színét kapja (nem a textúrát).
+ Csoportos húzás közben a rács kivágása és a takarás követése pásztázás / nagyítás közben Safariban szemmel.
+ A sarokfogó érintéssel, ellipszis / rombusz alakú dobozon (a fogó a befoglaló téglalap sarkán áll); a rendszer színválasztójának élő húzása (minden mozdulat ment).

### Szövegszerkesztés a dobozon (.md, doboz szövege, szöveg- és kódfájl; 2026-11-25, 2026-11-26)
+ Kézzel nézendő: holt billentyűs és összetett bevitel (a nyilak után is), húzásos és érintéses kijelölés, jobb gombos menü, Shift+nyíl kijelölés közben a doboz görgetése, nagyított / kicsinyített vászon, körbefuttatott konténerszöveg szerkesztése, füzetlapos (WhiteBoard) .md doboz.
* Szerkesztés közben a markdown jelölés nyersen látszik (a címsor nem nagyobb, ezért a címsor alatti sorok feljebb kerülnek, formázott szövegnél a tördelés eltér); a sorkizárt szöveg balra zárt; AutoSize doboznál a záró üres sor is helyet kér.

### Közös munka (színek, avatarok, kurzorcímke, ping, előadás; 2026-11-26)
+ Két valódi böngészővel / eszközzel: a kurzorcímke olvashatósága világos és sötét vásznon, a ping nyila az ablak sarkaiban és teljes képernyőn, a nyíl fölötti megállás és a kattintás, a megtekintő oldal görgetett állapotban.
+ Két valódi böngészővel: lézer pointer érintéssel (a d3 érintéses nagyítás lézer közben nincs letiltva), előadás teljes képernyőn azonos és eltérő felbontással, a keret rajzolása / méretezése, csevegés és napló a megtekintő oldalon.
* A kurzormegosztás be- / kikapcsolása böngészőnként tárolódik (localStorage), nem a fiókhoz; ha fiókszintű kell, a `UserPreferences`-be tehető.
* A ping hangjához nincs némító kapcsoló.
- Előadás: nagyon nagy lapon a folyamatos követés teljesítménye mérendő.

### Olvasható szövegszín a dobozon (2026-11-26)
+ Safariban, a többi témában és palettán szemmel nézendő.
- A felületet a kitöltés és a vászon színéből számolja: konténerbe tett, átlátszó kitöltésű dobozon (Liquid Glass, áttetsző mód) a konténer színe nem számít, és a vászon textúrája / háttérfényei sem.
* Csak a sima doboz szövegére hat; az üres és szabad háttérmódú doboz, a fájldobozok, a vonalcímkék és a megjegyzés szövege változatlan.

### Teljesítmény: nagyítás, éles kirajzolás (2026-11-24)
- A nagyítás végén 80–190 ms-os képkocka és a táblázatszerkesztés görgetése (~50 fps) nem javult eleget (PERF.md „Ami nem javult vagy nyitva maradt”); a `contain: strict` Safariban a foreignObject kattinthatóságát rontotta.
- 100% fölött a nyugalmi réteg megszűnik (`restLayer`): Safariban mérendő a pásztázás / nagyítás indulásakor a megakadás (40–70 ms lehet).
+ 100% fölött a táblázat / CSV / szövegfájl élessége Safariban szemmel.

### Szűkített d3-csomag, külön ablakos szerkesztő (2026-11-25)
+ A pásztázás, az érintéses nagyítás és a „Mind” gomb szemmel nézendő (az automatizált húzás egyik d3-csomaggal sem mozdította a nézetet a vezérelt Safariban).
+ A külön ablakos szövegszerkesztő és a csomag-párbeszéd (folyamatjelző, „Folytatás” gomb) kinézete szemmel nézendő.

### Fedora szerver – a release build figyelmeztetései (2026-12-01)
- `Server.swift:808` (`live.broadcastChat(… try encoder.encode(["chat": chat]) …)`): „capture of non-Sendable type 'T.Type' in an isolated local function [#SendableMetatypes]” – csak a szerver újabb Swiftjével (6.4) jön elő, a fejlesztőgép 6.0.3-as fordítója nem jelzi; a kódolás kiemelendő az izolált helyi függvényből (vagy a generikus típus `Sendable` megkötést kap), és a szerveren kell újrafordítani az ellenőrzéshez.
- A build végén: „'--build-system native' has been deprecated and will be removed in a future release” – a `build.sh` Linuxon szándékosan `native`-val fordít (lásd „Szerver Fedora 45-ön”); mielőtt a SwiftPM kivezeti, ki kell próbálni az alapértelmezett build rendszert (`THINKNODES_BUILD_SYSTEM=swiftbuild`).
