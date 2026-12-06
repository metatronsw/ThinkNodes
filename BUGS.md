Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### Döntések megvalósítása – kézi ellenőrzés (2026-12-06)
+ Fiókomban a saját Google-fiók összekötése / leválasztása valódi Google-fiókkal.
+ Filcrajz tárolása: két gépen a később belépő is lássa a korábbi rajzot.
+ A jelenlévő felugró ablaka érintőképernyős eszközön koppintásra.
+ Projekt ZIP-importja kikapcsolt JavaScripttel valódi böngészőben (űrlap, méretkorlát, hibaüzenet).
+ Safariban szemmel: táblázat „Tartalom a dobozhoz” illesztése skálázott szerkesztésnél (fejlécsávok, képletsor).
+ YouTube közös lejátszás két gépen (indítás, megállítás, tekerés; a böngésző automatikus lejátszási tilalma miatt az első indításhoz kattintás kellhet).
+ GitHub-nézet a dobozon és füzetlapon szemmel (szerkesztő és letöltött SVG / .webp kártya egyezése).
+ Webbetűk tükrözése valódi Google Fonts-os weboldal importjával (a `_betuk` mappa, offline betöltés).

### Görgetősáv megfogása kijelöl (2026-12-06)
+ Safariban (saját görgetősáv, `scrollbar-drag.js` → `tn-sb-press`) kézzel: a kijelöletlen szöveg- / kód- / CSV- / táblázat- és passzív .web doboz sávját megfogva a doboz kijelölődik, és a görgetés Safari → Chrome és Chrome → Safari irányban is átmegy (`test/gorgetes/weblap`, teszt.json). Chrome-ban géppel ellenőrizve (két böngésző).

### .web doboz (2026-12-04)
+ Két géppel, Chrome és Safari: a .web doboz kijelölése (saját és a másiké) élő és passzív dobozon, LiquidGlass és keret nélküli témában is olyan-e, mint a sima dobozé; a „Rendering…” a másik gépen; élő dobozon a fogó görgetése / aloldala a másik gépen (géppel: Chrome–Chrome és Chrome→Safari rendben).
+ Safariban valódi egérrel: aktív .web oldal elhagyása (üres vászon, másik doboz), utána jobb klikk a dobozon – megnyílik-e a menü; a görgetősáv megfogása kijelöli-e a dobozt (élő és passzív). Géppel a WebDriver nem küld `contextmenu` eseményt, ezért szintetikusan ellenőrizve (2026-12-04).
- Safari: az aktív oldalon nyitott jobb klikk után (a hídon át) a szerkesztő dokumentuma nem kap fókuszt (`document.hasFocus()` hamis), a billentyűk (Delete) a régi oldalhoz mehetnek; az Esc működik.
- Az előadó műveleteinek lejátszása szintetikus esemény: a böngésző alapműveletei közül a link követése és a gombnyomás megtörténik, de pl. a szövegbe gépelés billentyűnként nem (helyette a mező értéke megy át), és az Enter nem küld el űrlapot.


### Weboldal frissítése, önálló .html (2026-12-03)
+ Kézzel (Chrome és Safari): a .web doboz **Weboldal frissítése** gombja – a kérdőablak, a ZIP-, mappa- és fájlválasztó, a mégse ág; csere után a doboz élő ablaka és képe frissül, egy másik böngészőben nyitott szerkesztőben is; a régi változat a lomtárból visszaállítható.
+ Éles szerveren: a frissítés (a lomtárba helyezés és a csere) a `/var/lib/thinknodes/Projects` alatt működik (jogosultságok, egy kötet).
+ Kézzel (Chrome és Safari): az oldaltérképen a .web lenyitása, a „⋯” menük (Feltöltés ide, Csere…, Új mappa, Átnevezés, Lomtárba), fájl ráejtése a .web egy mappájára; a lomtárból visszaállított elem a helyén van.

### .web közös képek és oldaltérkép (2026-12-03)
+ Éles szerveren (frissítés után): a projektmappa közös képére hivatkozó .web oldalak képe passzív és élő állapotban is stabilan látszik (nincs villanás, hiányzó kép); egy nyitott szerkesztő a szerver frissítése után is betölti a .web oldalak képeit; új pillanatkép után az oldaltérkép kártyája néhány másodpercen belül frissül, miközben a lapon dolgoznak.

### Szkriptes .web csak adminisztrátori jóváhagyással (2026-12-03)
+ Éles szerveren az első indítás után: a meglévő szkriptes .web oldalak futnak (egyszeri átállás, `/var/lib/thinknodes/Projects/.web-approvals.json` létrejött); egy szerkesztő által feltöltött új szkriptes oldal a dobozon narancs `</>` ikont kap, nem fut, az Admin gombon jelvény látszik; az adminoldali jóváhagyás után fut.

### Jelenlét, oldaltérkép, Chat oldal, előadás lapváltása (2026-12-03)
+ Safariban valódi egérrel és billentyűzettel: aktív .web oldalból másik doboz kijelölése, Esc, üres vászonra kattintás után a billentyűk (Delete, Ctrl+Z, Esc) a szerkesztőhöz mennek, nem a régi oldalhoz; jobb klikk az aktív oldalon a szerkesztő menüjét nyitja. (WebDriverrel ellenőrizve, de ott a billentyűk mindig a felső dokumentumhoz mennek, így a beragadt fókusz géppel nem mérhető hitelesen.)
+ Safariban és két valódi géppel szemmel: a jelenlévő gombjának felugró ablaka (szerkesztő és oldaltérkép, szürke gomb magyarázata), az oldaltérkép új elrendezése (projekt gombjai felül, „⋯” a bal oldalon, Tickets / Chat gomb), a Chat oldal, és az előadás követése lapváltáskor (Chrome-ban géppel ellenőrizve).

### Más felhasználó dobozmozgatása (2026-12-03)
+ Két valódi kliensen szemmel (Safariban is): a másik felhasználó által húzott doboz – sima, konténer a tartalmával, .web – végig teljesen látszik, és elengedéskor nem ugrik (Chrome-ban géppel ellenőrizve: sima doboz és .web, konténer nem).

### Oldaltérkép (2026-12-02)
- Áthelyezett lap nyitott szerkesztője (2026-12-03): ha a lapot más áthelyezi (oldaltérkép, áthúzás), a nyitott szerkesztő a régi címen marad, értesítés nélkül. A szerkesztő kapjon jelzést (új cím, átirányítás vagy figyelmeztetés).

### Élő weboldal a vásznon és az új rajzoló (2026-12-01, `web-live` ág; az új rajzoló az alap)
+ Safariban valódi egérrel / érintőpaddal (2026-12-03): az aktív .web oldal görget; üres vászonra, másik dobozra kattintás vagy Esc után azonnal nem görget, a görgő a vásznat nagyítja (lendületes érintőpad-görgetés kifutása alatt is). Géppel nem mérhető: a Safari WebDriver görgője az iframe-ben nem kelt görgő-eseményt (közvetlenül görget), rendszerszintű görgőhöz a Kisegítő hozzáférés engedélye kell. Chrome-ban géppel ellenőrizve.
+ Safariban szemmel (2026-12-03): görgethető .web dobozon aktív állapotban görgetve csak a szerkesztő saját görgetősávja látszik, a jobb felső sarokban nem marad natív csúszka (WebDriverrel ellenőrizve, „Görgetősávok: Mindig” beállítás mellett).
+ Élő ablak csak a kijelölt dobozon (2026-12-03, próbaképp): szemmel – kijelöléskor a kép → élő oldal váltása (betöltési idő, villanás, a görgetés a tetején kezdődik), a vonalak helye képen és élőben, több felhasználóval.
+ A belső vonalak az interaktív oldal fölött, a görgetés megtartása elalváskor és az alvó doboz húzása szemmel Safariban (géppel csak Chrome-ban ellenőrizve).
+ .web három állapota (2026-12-03) szemmel, Safariban is (géppel csak Chrome-ban): aktív ↔ felfüggesztett ↔ passzív váltás villanás nélkül, a kép egyezik; gépelés az interaktív oldal mezőjébe felfüggesztett ablak mellett (a próbában a billentyű kattintás előtt a korábbi ablakhoz ment – az Esc ezért bármelyik ablakból kilép).
+ Távoli mozgás simítása éles szerveren (valódi hálózati késéssel és ingadozással), `--rate:50` és `--rate:100`.
- `margin: auto` a .web képén csak ott marad meg, ahol van `computedStyleMap` (Chrome, újabb Safari); máshol a flex- / rácselem a szélre csúszhat.
- A próba-Chrome (`chrome.mjs`) kikapcsolt CSP-vel fut: az általa készített .web kép eltérhet (külső betűk). A .web képet érintő próbáknál vissza kell kapcsolni (lásd a terv „Buktató” pontját); érdemes a `chrome.mjs`-ben alapból bekapcsolva hagyni.
+ Az éles szerveren a .web mappák mellett maradtak a régi, feltöltött előnézetek (`.név.web.tn-preview.webp` / `.png` / `.json`): a szerver már nem használja őket; törölhetők (fájltörlés, engedéllyel), egyébként a .web átnevezésekor / törlésekor tűnnek el.
* .web külön címről (docs/web-plan.md B változat): ha a .web-et nem megbízható felhasználók is feltölthetik, a homokozó helyett külön hosztnév adja az elkülönítést (DNS, tanúsítvány, CORS) – megbeszélendő, mikor kell.
+ Safariban szemmel (2026-12-03): Google-betűs .web oldal (v1) élőben és képen is a tartalék betűvel jelenik meg, a kijelölés megszűnése után nem változik; az élő .web oldalak a homokozó-váltás (`allow-same-origin` + fejléc-`sandbox`) után is ugyanúgy működnek (kattintás, görgetés, gépelés, aloldal). Géppel: `Tests/Perf/safari-web-sandbox.py`, `chrome-web-sandbox.mjs`, `web-states-probe.mjs`.
+ Felfüggesztett .web ablakok memóriakerettel: szemmel, valódi lapon (sok .web doboz) – kijelölés után visszaváltva azonnal folytat-e, a rejtéskor nincs-e látható váltás a kép és az élő ablak között; Safariban a memória és az üresjárat nincs mérve.
+ Előadás-követés .web dobozzal szemmel, két géppel: a követőnél a vezető doboza felébred és vele görget (Chrome-ban géppel ellenőrizve, Safariban nem).
+ Az élő weboldal megállítása szemmel nézendő Safariban és Chrome-ban: zavaró-e, hogy az oldal animációja megáll, amíg az egér a vászon fölött mozog; interaktív módban (dupla kattintás) az oldal végig fut-e, és kilépés után nem marad-e megállítva.
+ Az éles szerveren (Safari, publikus felhasználó) a következő élesítés után megnézendő, hogy a pásztázás ott is rendben van-e (helyben, a `panteszt/p100` lapon a felhasználó szerint tökéletes).
+ A megtagadott foglalás utáni visszaugrás (optimista húzás) böngészőben, két résztvevővel nincs kipróbálva; a logikáját a `Tests/Editor/gestures.mjs` „Azonnali húzás a foglalás előtt” szakasza ellenőrzi (visszatartott és megtagadott foglalással).
+ Az élő ablak Safariban szemmel: kattintás és görgetés nagyított / kicsinyített vásznon (géppel csak 100%-on ellenőrizve), horgonyválasztás húzás közben.
+ Előadás-szinkron két böngészővel: a követő ablaka követi-e a vezető aloldalát és görgetését (géppel csak a keretek ellenőrzése és a híd üzenetei vannak tesztelve).

### Csak olvasható szerkesztő (2026-12-01)
- Vendégként csak Chrome-ban, géppel ellenőrizve (`picsa`): kijelölés, húzás, dupla kattintás, Delete, jobb klikk, a „Csak olvasható” jelzés, az Előadás gomb hiánya; a revízió nem változott, konzolhiba nem volt. Nincs kipróbálva: táblázat / CSV és szövegfájl görgetése, előnézetes doboz linkjének követése, keresés, előadás követése, lézer.
+ Safariban, érintőképernyőn és valódi vendégként (másik böngészőben, belépés nélkül) szemmel nézendő a csak olvasható szerkesztő.

### Design és felhasználók (2026-11-30)
- Laplink bélyegképe: ha a céllapnak beállított előnézeti képe van, és csak a képfájl cserélődik (a lap nem), a bélyegkép a céllap következő mentéséig a régi marad.
- A lapra nem tett fájl jelölése (oldaltérkép) a projekt minden lapját beolvassa (a gyorsítótárból); nagy projektnél a mappaoldal készítési ideje nincs megmérve. A más projektből (abszolút linkkel) használt fájl „nincs lapon” jelet kap; a szöveges laplinkek (`@/…`, URL-ek a dobozok szövegében) nem számítanak használatnak.
+ A Log szűrőgombjainak és a fontos ticketek halványsárga hátterének kinézete Chrome-ban világos és sötét módban ellenőrizve; Safariban szemmel nézendő.

### Fejléc és Fiókom (2026-11-30)
- A Fiókom csak azokat a projekteket mutatja, ahol a felhasználó létrehozó vagy szerkesztő; az admin (ha nem tag) üres listát lát.
- Az oldaltérkép csevegés-szekciója a projekt legutóbbi 30 üzenetét, a Chat oldal (`/<projekt>/?chat`) a legutóbbi 1000-et mutatja (régebbi lapozás nincs); az üzenetek törlése és a „Logba” küldés csak a szerkesztő csevegőjéből érhető el.
- A Vissza gomb elrejtése a `Referer` fejlécből dönt: ha a böngésző nem küldi (szigorú adatvédelmi beállítás), a Vissza sosem jelenik meg (az X ugyanoda visz).
+ Safariban és valódi mobilon szemmel nézendő: a fejléc új sorrendje, a felhasználó-gomb jelvénye, a Fiókom profil-kártyája és felugró ablakai.

### Oldaltérkép, 1. lépés (2026-11-30, `sitemap` ág)
- A névátállítás a dobozok laplinkjeit frissíti, a Log bejegyzéseinek munkalap-hivatkozásait (`@/lap/allap`) és a mappák fájljainak nevét nem (a régi címek átirányítása miatt a Log hivatkozásai működnek, amíg nincs ütköző új név). A régi címek átirányítása csak akkor lép életbe, ha a régi cím nem létezik – macOS-en (kis- és nagybetűt nem megkülönböztető fájlrendszer) a csak kisbetűsre változott név régi címe átirányítás nélkül is megnyílik, Linuxon átirányít.
+ A közösségi előnézet valódi Facebook / LinkedIn / X megosztással nincs kipróbálva (helyben nem érhetők el a lapok); élesítés után a Facebook „Sharing Debugger”-ével nézendő meg. A kép címe a kérés `Host` fejlécéből és a TLS / `X-Forwarded-Proto` alapján készül: fordított proxy mögött a proxynak ezeket tovább kell adnia.
+ Safariban szemmel nézendő: az oldaltérkép elrendezése (2026-12-03 óta nagy vászon nélkül, csak bélyegképek) és a fa összecsukása.
- Az oldaltérkép változásfigyelése a mappa és a közvetlen almappák lapjaira ébred; a mélyebb szintek tartalmi változása (pl. új kép a kártyán) csak újratöltéskor látszik.
- A „projekt elhagyása” a szobák kiürülésén múlik: bezárt ablaknál a kapcsolat türelmi ideje és a 45 mp-es takarítás után (a következő jelenlét-kéréskor) számít elhagyottnak, ezért az azonnali bélyegkép ilyenkor késhet; ha senki más nincs a szerveren, a 30 mp-es időzítés hozza.
- A Projekt beállítások ablaka csak szerkesztési joggal látszik; a csak olvasó tagok (és a vendégek) már nem látják a projekt állapotát (nyilvános, zárolt stb.) az oldaltérképen.
- A Felhasználók szekcióban az oldaltérképet nézők szkript nélkül nem látszanak; a lapfül bezárása után (ha a kijelentkezés nem ért át) legfeljebb 45 mp-ig még látszanak. Egy vendég, aki egyszerre szerkesztőben és oldaltérképen is van, kétszer számít.
- Az élő frissítés ritkítása (3 mp csend, legfeljebb 10 mp) csak egy-egy húzással van kipróbálva, folyamatos, több perces szerkesztéssel nem; a ritkítás csak az oldaltérképen van, a többi oldal (főoldal) minden változásra azonnal frissül.

### A rajzoló (2026-11-29 – 2026-12-01; a régi rajzoló 2026-12-01-én törölve, egyetlen rajzoló van)
+ A konténer szövegének újratördelődése húzás közben javítva (Chrome-ban géppel ellenőrizve); Safariban a felhasználónak szemmel kell megnéznie a `LiquidGlass` lap „Konténer” dobozán, hosszú húzással.
+ Safariban szemmel nézendő: a lézer, a többiek egérmutatója és a kijelölő téglalap (canvas) helye pásztázás és nagyítás közben (a név / avatar címke, a szaggatott keret), a táblázat cellaszerkesztése nagyított vásznon, a konténer hosszú húzása. Ha a mutatókkal baj van: `tnPerf.overlay = "svg"`.
+ Hiteles mérés az egyetlen rajzolóval nincs Safariban (csak tájékoztató próbák és működési ellenőrzés); Chrome-ban a 2026-12-01-i rövid mérés (PERF.md). Mérés előtt szólni kell.
- Még újrarétegez: vonal kijelölése (az áttetsző sáv és a maszk megjelenése), más felhasználó jelölése és a keret nélküli / kép / csomópont saját kijelölése (SVG-szűrő), animált doboz (`node-motion`) kijelölése, szerkesztés és átméretezés kezdete (nagyobb ráhagyás). Nincs mérve, melyik mennyit számít.
- A `LiquidGlass` lap üresjárata a 25%-os elvárás fölött van (~30%).
- A HTML-tartalom (táblázat, fájl, hang, YouTube) még `foreignObject`-ben van a doboz SVG-jében (terv 2/4); a Safari-kerülőutak ezért megmaradtak.
- A Chrome-mérőkészletben nincs forgatókönyv arra, hogy másik résztvevő kurzora mozog, miközben figyelünk (a canvasos mutató fő haszna); a `chrome-drag.mjs` mintájára két böngészővel megírandó.
- Canvas-módban a kurzor avatarja az első megjelenéskor egy pillanattal később rajzolódik ki (az ikon betöltéséig csak a nyíl látszik).
- A `chrome-type.mjs` a szövegfájlba gépelt szöveget visszavonja, de nem ellenőrzi, hogy a fájl tartalma valóban visszaállt-e; a `chrome-drag.mjs` vonalvég-áthúzása után sincs ellenőrzés (csak visszavonás).

### Rajzolási terv, 3–4. fázis – nyugalmi képek, export (2026-11-29, `render-v2` ág)
- Nyugalmi képnél a doboz mentett görgetési helyzete és a kijelöléskori váltás (kép → élő HTML) villanása nincs ellenőrizve; a „Tartalom a dobozhoz” táblázat mindig élő.
- A grafikon nyugalmi képéhez a szerver az adatforrás dobozát is kirajzolja (a képen kívülre esik, de a válaszban benne van); a grafikon képe minden mentés után újra letöltődik (a címe a lap revízióját viszi).
- Az export és az előnézet még nem a darab-gyorsítótárból áll össze; a letöltött SVG-be a képek kétszer kerülnek (megjelenítés + letöltési link: `p300` 18 MB, `p1000` 37 MB).

### Fájl- és munkalapkezelés, files ág – elemzés (2026-11-29)
- A mappaműveletek és a feltöltés joga a mappa főlapjáé: ha a főlap zárolt (laponkénti zárolás), a nem tulajdonos szerkesztő a mappa fájljait sem kezelheti.
- Teljesítmény: a lap feloldása (`sheetPath`, minden API-kérés, a jelenlét lekérdezése is) mappabejárással és fájlonkénti időlekérdezéssel jár; a `projectSheetsLocked` laponként újra bejárja a mappát (használatkeresés, lomtár). Nagy projektnél mérendő, kell-e gyorsítótár.

### Rendszeraudit (2026-11-28)
+ A chat olvasottsági kulcsa projektenkénti lett: frissítés után egyszer olvasatlannak látszhatnak a projekt csevegésének üzenetei – szemmel nézendő, zavaró-e.
- A jelszópróba-korlát a kapcsolat címét használja: fordított proxy mögött minden kérés a proxy címéről jönne (közös keret). A proxy még nem eldöntött; a kapcsolóval megoldható változat a TODO-ban.
+ Élesben (Linux, systemd) egyik audit-javítás sincs kipróbálva.

### Fájl- és munkalapkezelés – használati logika és felhasználói élmény (2026-11-29)
Elméleti hibák (a működés logikájából adódnak):

Használati logika, érthetőség:
- A „Szerkesztés zárolása” felirat ugyanaz lapnál és projektnél, de a projekt főlapján az egész projektet zárolja.
- A szerkesztő „Új munkalap” parancsa most testvérlapot hoz létre; almappát a szerkesztőből nem lehet (csak az oldaltérképről).
- A mappába feltöltött fájl egyik lapra sem kerül fel; a „Fájlok a vászonra” csak az oldaltérkép lapkártyáinak helyi menüjében van (jobb klikk), nehezen található. A szerkesztőből nem érhető el.
- Eltérő méretkorlát: az oldaltérképen szkripttel 4 GiB (stream), szkript nélkül (űrlap) fájlonként 12 MiB, a szerkesztőbe húzva 12 MiB.

### Log / ThinkTrack (2026-11-28)
+ Safariban és release buildben (élesben) nincs kipróbálva.

### YouTube-doboz (2026-11-28)
+ Safariban nincs megnézve (foreignObject-be tett iframe: a nagyítás / görgetés közbeni helye kérdéses).

### Önálló SVG natív rajza (2026-11-28)
+ Safariban, Firefoxban, Inkscape-ben nincs megnézve (Chrome-ban és librsvg-vel dobozonként összevetve).

### Struktúra-konténer (2026-11-27)
+ Safariban nincs kipróbálva: összecsukás, Swift-forrás, elrendezés, átméretezés, kétirányú szerkesztés.

### Telepítő szkriptek (2026-11-27)
+ Linuxon (root, runuser, systemd-csere) a szétválasztott `update.sh` / `build.sh` / `daemon.sh` nincs kipróbálva (macOS-en igen).

### Jobb gombos pásztázás és helyi menü (2026-11-27)
+ Safariban nincs kipróbálva; valódi Windows-böngészőben sem (a `contextmenu` felengedés utáni sorrendje csak egységtesztben).
+ Trackpaden a kétujjas kattintás + húzás pásztázása kézzel nézendő.

### Gyors eszközök (a tulajdonságpanel helyett, 2026-11-27)
+ A lenyíló lista zárása (kívül kattintás, Esc) Safariban kézzel nézendő.

### Fejléc- és eszköztárgombok (2026-11-27)
+ A tömör gombok szemmel nézendők a többi témában (Blueprint, WhiteBoard, Minimalist), világos és sötét módban.

### Érintőképernyő, mobil GPU (2026-11-27)
+ A vászonréteg a tableten 7680 × 3984 eszközpixel; mobilon kisebb overscan megfontolandó (tableten mérni).
+ iPaden / Safariban nincs kipróbálva.

### Eszköztár: „Rács és megjelenítés”, „Mind” csoport (2026-11-27)
+ Safariban és keskeny (mobil) eszköztárnál a lista helye kézzel nézendő.

### Filctoll, lézer, egyszeri eszköz (2026-11-27)
+ A gomb hosszú nyomása (0,45 mp) valódi egérrel és érintéssel; Safariban az egész.
- A lézer és a filc Safariban nincs mérve (Chrome-ban két böngészővel rendben, a megtekintőből is).
- A jelenlévők egérmutatói ([data-mouse-layer]) még a vászon-SVG-ben vannak, ugyanazzal a festési költséggel (a lézer már canvason).
+ Zoom és lézer / megosztott egérmutató Safariban valódi görgővel és trackpaddel, két böngészővel (a fogadó oldalon a mutató helye).

### Szerver Fedora 45-ön (2026-11-27)
+ Az új, önfrissítő telepítés (`SWIFT_LINUX=latest`, `libxml2_2.13` magától, `swift package update`, visszaesés a legutóbbi jó verziókra) csak Macen és szintaxisra ellenőrizve; Fedora 45-ön kipróbálandó.
+ Az új Fedora-telepítés teljes folyamata (`git clone` → `install.sh` → `daemon.sh`) tiszta gépen nincs végigpróbálva.
+ Élesben megnézendő, hogy újraindításkor eltűnt-e a `Could not stop HTTP server: Abort.500: Server stop took too long` (2026-11-28 óta leálláskor a hosszú lekérdezések és az élő kapcsolatok azonnal elengednek).
+ A régi `thinknodes.service.d/chromium.conf` drop-in megmaradt a szerveren (ártalmatlan, kézzel törölhető).
+ A Chromium törölve a kódból és a telepítőből (2026-12-02): a szerveren a `chromium-headless` csomag (`dnf remove chromium-headless`) és a szolgáltatásfájl `THINKNODES_CHROMIUM` sora kézzel törölhető (a sor a következő `daemon.sh`-futáskor magától kimarad); ártalmatlan, ha marad.
+ A `librsvg2-tools` és `libwebp-tools` csomag a meglévő szerveren megvan-e (nélkülük a régi SVG-előnézet megy): `dnf install librsvg2-tools libwebp-tools`.
+ A Swift `JSONDecoder` macOS 13-on egyes lebegőpontos literálokat 1 ulp pontatlansággal olvas (`platformJSONDecoderDoublePrecision` figyelmeztet); élesben (Fedora, swift-foundation) ellenőrizni; ha ott is pontatlan, saját számolvasó a `.tntable`-höz (server/docs/EXCEL.md 12. fejezet).

### WhiteBoard (2026-11-25, 2026-11-26)
- A vászontextúra kétszintes kitöltésének költsége mozdulat közben sok dobozos lapon (p300) nincs mérve, főleg Safariban.
+ A textúra sűrűsége és erőssége szemre állítandó (csempe 192 vászonegység; erősség: világos vászon 0,45, sötét karton 0,2, papír 0,4).
+ A füzetvonal helye az alapvonalhoz képest (Chrome ~2 px, Safari 2,5–3,5 px alatta); a Safari 14 px-es legkisebb betűmérete miatt a kicsi címsorok sávja eltérhet.
- A füzetlapon a kép és a táblázat magassága nem a sormagasság többszöröse: utána a sorok elcsúszhatnak.
+ Szemmel nézendő: kijelölt füzetlap / cetli kerete, a kódfájl doboza, szabadkézi doboz kijelölése és átméretezése, zárolt konténer, megtekintő és SVG-export a füzetlappal, a cetli táblázatszerkesztése.

### Kapcsolatvesztés (2026-11-26)
- Safariban a szerver visszatérése utáni viselkedés (nincs újratöltés) nincs megnézve, csak Chrome-ban.
+ Valódi hálózatvesztés (Wi-Fi ki, alvás utáni ébredés) és élesben a fordított proxy (502-es válaszok) mögötti viselkedés.

### Minimalist téma (2026-11-26)
+ Safariban nincs megnézve.

### Üresjárati terhelés és akadások (2026-11-26; PERF.md „Üresjárat”)
+ Firefox nincs a gépen: a CSS-animációk (offset-path a futó pöttyön) ott nincsenek kipróbálva.
+ Szemmel nézendő Chrome-ban és Safariban: a LowPerformance mód, a dobozanimációk látványa a letöltött SVG-hez mérten, a kúpos vastag vonal lüktetése.

### Főoldali .webp előnézetek (2026-11-26)
+ A rámutatás-effekt világos módban és érintőképernyőn; Safariban, hogy a többi kártya nem villan fel; a sötét módú kiemelkedés-árnyék (Chrome-képernyőképen látszik) szemre.

### Táblázat- és CSV-szerkesztés (2026-11-24 – 2026-11-26)
+ Skálázott táblázatban valódi egérrel: kattintás, húzásos kijelölés, oszlopszélesség húzása, sor / oszlop kijelölése, nagyított vásznon is (Safari).
+ CSV illesztve (táblázatnézettel) Safariban: kattintás, dupla kattintásos szerkesztés skálázva; a CSV cellaszerkesztése, a „méretre igazítás” gomb, a 800%-os nagyítás, a zoom-kijelző helye Safariban.
- Nincs mérve: egy 1000 × 60-as CSV kirajzolásának és görgetésének ideje (Safari, megtekintő és szerkesztő).

### Egységes gombok, vonalak, Liquid Glass (2026-11-25, 2026-11-26)
+ Szemmel nézendő: a rámutatás kiemelése érintőképernyőn, a fejléc gombjai mindegyik témában, a megtekintő eszköztára, a kép rámutatása Liquid Glass témán, a csevegőablak világos Liquid Glass módban, a felugró Megjelenés panel kis ablakban.
+ Liquid Glass: a kattintásgyűrű és a rámutatás áttűnései szemre, más felhasználó kijelölésének glow-ja két böngészővel, a gyors eszközök és a helyi menü üveghatása, a többi négy paletta, mobil.
+ Safariban: a futó pötty (szerkesztő, megjelenítő, export), a három vonalméret régi munkalapokon, a fájlnév helyben szerkesztése (ékezetek, Enter, Esc), a gyors eszközök az ablak négy sarkában.

### Igazítás, sarokfogó, vászonszín, színválasztó (2026-11-26)
+ Csoportos húzás közben a rács kivágása és a takarás követése pásztázás / nagyítás közben Safariban szemmel.
+ A sarokfogó érintéssel, ellipszis / rombusz alakú dobozon (a fogó a befoglaló téglalap sarkán áll); a rendszer színválasztójának élő húzása (minden mozdulat ment).

### Szövegszerkesztés a dobozon (.md, doboz szövege, szöveg- és kódfájl; 2026-11-25, 2026-11-26)
+ Kézzel nézendő: holt billentyűs és összetett bevitel (a nyilak után is), húzásos és érintéses kijelölés, jobb gombos menü, Shift+nyíl kijelölés közben a doboz görgetése, nagyított / kicsinyített vászon, körbefuttatott konténerszöveg szerkesztése, füzetlapos (WhiteBoard) .md doboz.

### Közös munka (színek, avatarok, kurzorcímke, ping, előadás; 2026-11-26)
+ Két valódi böngészővel / eszközzel: a kurzorcímke olvashatósága világos és sötét vásznon, a ping nyila az ablak sarkaiban és teljes képernyőn, a nyíl fölötti megállás és a kattintás, a megtekintő oldal görgetett állapotban.
+ Két valódi böngészővel: lézer pointer érintéssel (a d3 érintéses nagyítás lézer közben nincs letiltva), előadás teljes képernyőn azonos és eltérő felbontással, a keret rajzolása / méretezése, csevegés és napló a megtekintő oldalon.
- Előadás: nagyon nagy lapon a folyamatos követés teljesítménye mérendő.

### Olvasható szövegszín a dobozon (2026-11-26)
+ Safariban, a többi témában és palettán szemmel nézendő.
- A felületet a kitöltés és a vászon színéből számolja: konténerbe tett, átlátszó kitöltésű dobozon (Liquid Glass, áttetsző mód) a konténer színe nem számít, és a vászon textúrája / háttérfényei sem.

### Teljesítmény: nagyítás, éles kirajzolás (2026-11-24)
- 100% fölött a nyugalmi réteg megszűnik (`restLayer`): Safariban mérendő a pásztázás / nagyítás indulásakor a megakadás (40–70 ms lehet).
+ 100% fölött a táblázat / CSV / szövegfájl élessége Safariban szemmel.

### Szűkített d3-csomag, külön ablakos szerkesztő (2026-11-25)
+ A pásztázás, az érintéses nagyítás és a „Mind” gomb szemmel nézendő (az automatizált húzás egyik d3-csomaggal sem mozdította a nézetet a vezérelt Safariban).
+ A külön ablakos szövegszerkesztő és a csomag-párbeszéd (folyamatjelző, „Folytatás” gomb) kinézete szemmel nézendő.

### Fedora szerver – a release build figyelmeztetései (2026-12-01)
+ A szerveren (Swift 6.4) újrafordítva megnézni, hogy a `Server.swift` csevegés-kódolásánál a „capture of non-Sendable type 'T.Type' … [#SendableMetatypes]” figyelmeztetés eltűnt-e (2026-12-06: a kódolás a `chatFrame` külön függvénybe került; a helyi 6.0.3 nem jelezte).
