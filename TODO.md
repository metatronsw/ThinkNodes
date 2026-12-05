Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi Google-fiók, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető
* mindenképpen megbeszélendő (döntés, igény, terv)

# Szerkesztő – visszajelzések ellenőrzése, finomhangolás (`javitasok-1.13` ág, 2026-12-02)
+ Szabad végű nyíl a dobozok mögött: szemmel ellenőrizni valódi lapokon (konténer belsejébe húzott szabad nyíl: a konténer háttere eltakarja – ha zavaró, a nyíl a tartalmazó konténer fölé kerüljön).
+ Kizoomolás: a legkisebb nagyítás (a lap oldalanként a képernyő negyede, kis lapon 25%) elég-e; ha kevés, nyolcad.
+ Alsó gombsorok: minden témában világos / sötét módban szemmel (6 px a szélektől, a szélső gombok sarka ép); a LiquidGlass jelenlévő-sora most ugyanazt az üvegpanelt kapta, mint az eszköztár – tetszik-e.
+ Előadás gomb: a vetítővászon ikon megfelel-e (eszköztár, előadásválasztó „Felkérés…”, „Vissza az előadáshoz”).
+ Kizoomolt kijelölés: 50% alatt a fogók és a találati sávok zsugorodnak, a dobozhoz kötött vonalvég csak kijelölt vonalon fogható; jó-e a határ (50%) és kényelmes-e kötött véget áthúzni kizoomolva.
+ Oldaltérkép (2026-12-03, nagy vászon nélkül): a lapkártya helyi menüjének Letöltés pontjai (SVG / ThinkNodes / Text) kezelőként és névtelen látogatóként; a bélyegkép csak az utolsó szerkesztő kilépése után frissül – két valódi géppel az éles szerveren.
+ .web oldalak új címe (`/projekt/mappa/név.web/`, a régi `/projekt/web/név/` megszűnt, átirányítás nélkül): az éles szerveren a frissítés után a webdobozok, az élő nézet, az előnézeti képek és az oldaltérkép linkjei; kívül megosztott régi `/web/` linkek nem működnek tovább.
+ Lap feltöltése (oldaltérkép, „Feltöltés” gomb vagy ráejtés): `.thnode` és csomag-zip, kezelőként; több fájl egyszerre, hibás / nem lap fájl üzenete, mobilon a gomb.
+ Lap áthelyezése (oldaltérkép): kártya áthúzása a vászon alatti lapsorra, a Mappák fájára és a fejléc útvonalára, a „Visszavonás” üzenet, a kártya helyi menüjének „Áthelyezés…” ablaka; mobilon / iPaden a húzás helyett a menü; a lapra mutató linkek és a régi cím átirányítása.
+ .web előnézet saját kép nélkül: valódi weboldal-csomagokkal (preview* / screen* név, `assets/` / `images/` mappa, logó és ikon kimarad) jó képet választ-e; próbamappa: `panteszt/elonezet-proba.web`.
+ Élő weboldal görgetősávja és nyugalmi megállítása: kijelölt élő dobozon a jobb szélen / alul saját sáv (húzás, kattintás), csak a kijelölt és az interaktív ablak fut (animáció, videó, hang), a többi áll – Safariban szemmel, valódi oldalakkal; kell-e a sáv kijelöletlen dobozon is.
- Mappa feltöltése: Safariban a ráejtett mappa (`webkitGetAsEntry`) automatikus próbája hiányzik.
+ Oldaltérkép (2026-12-02): Safariban szemmel – fájl és mappa ráejtése a vászon alatti részre és a fa egy mappájára (a kiemelés azonnal), a Feltöltés gomb fájlválasztója, a „⋯” menü „Feltöltés a mappába” pontja, a felugró menük zárása (kívülre kattintás, Esc) és felfelé nyílása, Lomtár → Végleges törlés, Projekt törlése.
- Húzás indulása az élő weboldal új futási szabálya után (`chrome-dragdelay.mjs`, kijelölt, animált élő dobozzal): mérés, előtte szólni.
+ Görgő: kijelölt doboz fölött görget, máshol nagyít – Safariban és trackpaddel szemmel (vízszintes görgetés, Markdown széles táblázata, kód- és szövegdoboz, kijelölt élő webdoboz); a Chrome-próba csak egérgörgővel, élő és CSV-dobozon ment.
+ Görgetősáv: a szöveg-, CSV-, kód- és Markdown-doboz sávja kijelöletlenül is látszik (Chrome: a macOS rejtett sávja helyett állandó sáv, Safari: saját sáv); szemmel, világos / sötét módban. Élő webdobozon kijelöletlenül is, alvó dobozon az utolsó ismert méretből – a vonal alatt (rétegben) a sáv nem fogható.
+ Elemre kötés sebessége Safariban: a .web dobozba húzott vonal (2026-12-02, első kör után a felhasználó szerint látványosan jobb, de még bizonytalan és lassú; második kör: a kiemelést a szerkesztő rajzolja, az oldal DOM-ját a választás nem írja, a vég nem ragad az elhagyott elemre) – szemmel újra.
+ Oldaltérkép, lap áthúzása Safariban: a célmappa kiemelése azonnal megjelenik-e; Alt-tal a másoló kurzor és a másolat (Chrome-ban géppel ellenőrizve).
+ Élő weboldal egy kattintásra: Safariban szemmel (kattintás / húzás szétválasztása, a keret 6 px-es sávja és a sarkok fogása interaktív dobozon, véletlen belépés zavar-e); Safari-próbaszkript nincs (a régiek 2026-12-03-án törölve).
+ Fejléc új sorrendje (Admin · felhasználó · Kijelentkezés): valódi, bejelentkezett adminnal szemmel, széles és mobil (két soros) nézetben is – mobilon az Admin marad az első sor jobb szélén.
+ Ctrl-os vonalvég: valódi lapokon, Chrome-ban és Safariban szemmel – a Ctrl a húzás végéig nyomva: élő webdobozon az elem kiemelése (a szerkesztő rajzolja) és kötése, szabad pont sima és raszterképes dobozon, másik vonal fölött csomópont; a Ctrl-t húzás közben felengedve a doboz széle. A Ctrl felengedése / újbóli lenyomása álló egérrel azonnal átvált-e (mutató ↔ szél). Nagy elemen (kártya, kép) a vég az elemen belül a mutató helyén, gombon / linken az elem közepén – valódi oldalakon jó-e a 80×40 képpontos határ. Húzás közben a vonal minden doboz fölött látszik-e. A panel „Rögzített pont” sora, leválasztás. macOS-en a Ctrl + kattintás jobb kattintásnak számít – zavarja-e a helyi menü.
+ Futási szabály: a kijelölt élő doboz pásztázás és dobozmozgatás alatt áll, vonalhúzás közben fut – Safariban szemmel; a „görgetés” itt a vászon pásztázása / nagyítása, nem az oldal görgetése.

# Oldaltérkép
* Teljes mappa áthelyezése (a mappa főlapjának kártyáját húzva vagy menüből) és lap áthelyezése másik projektbe: a lapáthelyezés ezeket most nem tudja – kell-e.
+ Az éles szerveren a névátállítás (Admin → Mappa- és fájlnevek ASCII-ra) a frissítés után futtatandó; előtte mentés az adatmappáról.
- 4. lépés: a kész oldal gyorsítótára (mappa + jogkör + változásszám), a fa lapozása nagy projektnél, a főoldal (`/`) összehangolása az oldaltérképpel.

# Görgethető dobozok: szinkron, mentés, Safari-lassulás (felhasználói visszajelzés, 2026-12-05, 1.33 után)
A vonal helye a teszt.json dobozban (`mappatorles/weblap`, `2bb3d71719d36fb034086ad7924d34dc`) a két böngészőben már pixelpontosan egyezik – ez rendben van.
- A teszt.json doboz görgetése Safari és Chrome közt a felhasználónál még mindig nem szinkronizálódik, újratöltés után sem. A gépi próba (`js-safari.py` + `js-chrome.mjs`: programozott görgetés és görgőesemény, kijelölt doboz) egyezést mutatott, tehát a valódi használat útja eltér: kideríteni, mi a különbség. Lehetséges okok: a kijelölés / fogás (`held`) nélküli görgetés nem küld; a görgő a vásznat pásztázza a doboz helyett; trackpad / tehetetlenségi görgetés; a fogadó oldal felülírja; régi `text-scroll.js` a gyorsítótárban. Javítás után két valódi böngészővel kézzel is kipróbálni.
- A doboz görgetési helyzete nem mentődik (újratöltés után a doboz az elejére ugrik). Általánosan kell megoldani minden görgethető doboznál (szöveg, kód / .json, Markdown, CSV olvasó és táblázat nézet, táblázat, passzív .web, élő .web): a helyzet mentődjön a dobozzal (a csomópont `scroll` mezője, a szöveg- és kódfájlnál a soralapú közös egységben, hogy böngészőtől független legyen), visszatöltéskor és a többieknél is ebből álljon. Visszavonás ne rögzítse minden görgetést; ritkítva mentsen (pl. a görgetés vége után). A szerver rajzolója (export, előnézet) ugyanezt használja.
- Safari: horgonyzott (`@x,y`, Ctrl-lal a dobozba kötött) vonal mellett a doboz görgetése nagyon lassú – de csak frissen bekötött vonalnál, újratöltés után már nem jelentkezik. Gyanú: a bekötés után a görgetés minden lépésben újramér (`measureNote` / `noteMetrics` reaktív frissítése, `text-scroll.js` `layout` újraszámolása megváltozott kulcs miatt, vagy a vonal újrarajzolása a teljes jelenetet érinti), amit újratöltés után a gyorsítótár elkerül. Safariban mérni (PERF.md szerint, rövid célzott mérés), a hibát megszüntetni, és Chrome-ban is ellenőrizni.

# Közös szerkesztés hálózaton (mozdulatok szinkronja, 2026-12-03)
- Helyi mérés késleltető proxyval (pl. 80 ms ± 40 ms a 8888 előtt) és két Chrome-mal: a mozdulatok érkezési közei, a doboz ugrásai és visszaugrásai (alap: 100 ms / `--rate:MS`, a fogadó interpoláció nélkül állít, revízióeltérésnél eldob).
* Több felhasználós próba külső szerveren: a Fedorán külön, tesztmódú példány saját porton és adatmappával (SSH, engedéllyel) – a felhasználó szerint most nem (2026-12-03).

# Csevegés
+ Az éles szerveren a régi, laponkénti csevegésfájlok (`.<lap>.chat.jsonl`) törlése a frissítés után (döntés: csak törlés, átemelés nélkül), pl. `find /var/lib/thinknodes/Projects -name '.*.chat.jsonl' ! -name '.chat.jsonl' -delete`.

# Felhasználók
* E-mail-cím tárolása a fiókhoz (jelszó-visszaállítás, értesítések) – GDPR-kérdések (adatkezelési tájékoztató, törlés, export), vagy helyette csak a Google-fiók (ma az admin köti a fiókhoz, a cím tárolódik). Megbeszélendő.
- A Fiókom oldalról a saját fiók Google-összekötése / leválasztása (most csak az admin teheti).
* Laplink bélyegképe: kell-e a szerkesztőben / megtekintőben is a bélyegkép (most ott a céllap teljes SVG-je töltődik)? Elég-e az 512 px nagy dobozokhoz?
* Főoldali rögzítés: ki rögzíthet – a projekt tagjai (most), vagy csak a létrehozó és az admin?
* A felhasználónév megváltoztatása (most nincs: a név a projektek tulajdonos- és szerkesztőlistájának, a lapok létrehozójának, a Log bejegyzéseinek, a csevegésnek és a beállításoknak a kulcsa). Javaslat (2026-11-30, egyelőre elhalasztva): a belépési név marad azonosító, mellé saját megjelenített név a Fiókom oldalon.

# Szkript nélküli működés (felmérés: 2026-11-30)
Ezek ma csak JavaScripttel működnek (nincs szkript nélküli útjuk), ezért újratöltés nélküli változatuk sem készült:
* A Log oldal egésze (szkriptből rajzolódik); szkript nélküli, csak olvasható listanézet kellene-e?
* Projekt importálása (.zip) szkript nélkül: most csak szkripttel (darabolt, folytatható feltöltés); szkript nélkül a kártyája rejtve. Kell-e űrlapos változat méretkorláttal (a nagy csomag egyben nem küldhető biztonságosan)?

# Fejlesztőgép és szerver
+ Kíméletes frissítés élesben: `update.sh` nyitott szerkesztőkkel (több felhasználó) – megjelenik-e az újraindulás üzenete, átmegy-e a mentés, újratöltenek-e a lapok, és a `server/thinknodes.public` a helyén van-e. Az első frissítés erre a változatra még a régi módon áll le.
- Kíméletes frissítés: a külön ablakos szövegszerkesztő (`text-editor.js`) és a LOG (ThinkTrack) oldalai nem kapják meg az újraindulás jelzését / az új változat miatti újratöltést – ellenőrizni, kell-e.
* A szerveren a `Public/common` (közös könyvtár) kézi változása mostantól csak a következő `update.sh` után látszik (a szerver a telepített másolatot szolgálja ki) – megfelel-e így.
- Jelszópróba-korlát fordított proxy mögött: kapcsoló (alapból ki), amellyel a szerver az `X-Forwarded-For` fejlécet csak a helyi (127.0.0.1 / ::1) proxytól fogadja el, és abból számolja a korlátot (döntés: 2026-12-01; az, hogy élesben lesz-e proxy, még nyitott).
* A Mac (macOS 13, Swift 6.0.3) nem fordítja Linuxra: a csak Linuxon előjövő hibák (pl. hiányzó `FoundationXML` import, újabb Swift / Vapor panaszai) csak a szerveren derülnek ki. Lehetőség: Fedora 45 a Macen (podman / UTM), vagy a Mac frissítése.
* A `daemon.sh` csere előtt indítsa-e el az új binárist egy másik porton, és csak válasz esetén cserélje az élőt (a fordítás sikere nem jelenti, hogy működik is).

# project migráció
+ A darabolt feltöltés kipróbálása valódi, több GB-os csomaggal és megszakított hálózattal (eddig tesztek és kis csomag).
- A `.web` ZIP (100 MiB) és a `.thnode` (12 MiB) feltöltése továbbra is egyben megy; darabolt (folytatható) feltöltésre átállítható, mint a csomagé. Későbbre téve (a felhasználó döntése, 2026-12-01).


# FILE KEZELÉS
Több lap egy mappában, vászontól független fájlok (files ág, minden szakasz kész 2026-11-29):
- A mappa átnevezésekor a laplinkek frissülnek; a Log `@/lap#doboz` hivatkozásai és más projektek abszolút linkjei nem íródnak át, de a régi cím az átnevezési napló szerint az újra irányít (2026-12-01), amíg ugyanilyen nevű új elem nem jön létre.
- A streamelt feltöltés (12 MiB fölött) nem folytatható megszakadás után; a félbemaradt `.upload-*` ideiglenes fájl csak hibánál törlődik (szerverösszeomlásnál a mappában marad, rejtetten).
+ Safariban és Chrome-ban szemmel: a közvetlen címen megnyitott PDF, kép, videó és szövegfájl.
+ Kipróbálni a főoldalon a lap nélküli projekt mappakártyáját, az oldaltérképen az almappa kártyájának Mappa átnevezése / Mappa lomtárba parancsát, és egy 12 MiB-nál nagyobb fájl feltöltését.
+ Kipróbálni az oldaltérkép Fájlok szekciójában: feltöltés ráhúzással és 12 MiB fölötti fájllal, szkript nélkül (űrlap), mappa átnevezése / lomtárba (kártyamenü), Fájlok a vászonra (lapkártya menüje); Safariban az egész.
+ Kipróbálni a felületen: Főlap beállítása, Lap átnevezése / Projekt átnevezése, Új munkalap / Új mappa, lap törlése és visszaállítása a lomtárból.

Közös fájlok / .web / lomtár – hátralévő (2026-11-23):
- Kipróbálni két szerkesztővel: törlés („lomtárba, a többi doboz törlődik / üres lesz”) és .web átnevezés, miközben a másik lapot valaki szerkeszti (kijelölt dobozt kihagy, és szól).
- Visszavonás lomtárba tétel után: a fájl visszaáll (2026-11-24), de a többi lapon a törölt / üres dobozzá alakított dobozok nem állnak vissza. Ehhez a lomtárba tételkor fel kellene jegyezni a többi lap érintett dobozait.
- A pillangó ikon és az átnevezett fájlnév a többi lapon a következő betöltéskor frissül (a szerver olvasáskor adja); nyitott szerkesztőben azonnali frissítéshez értesítés kellene a többi lapnak.
- A régi („svg”) rajzoló törölve (2026-12-01); a `safari-dom.py` működési ellenőrzés lett (összevetés nélkül). Hátra: a `bench-idle.js` régi változatainak átnézése.
- .web élő ablak a dobozban (`server/docs/web-elo-ablak-plan.md`): a `web-live` ágon a terv 1–12. fázisa elkészült (állapot és eltérések: a terv 8/b. pontja); nyitott kérdések a `BUGS.md` „Élő weboldal a vásznon” szakaszában.
- .web doboz „kép mód” – kísérlet a `webplain` ágon (2026-12-04), nincs commitolva: (1) kliens oldali teljes oldalas raszterkép kész (`webView: "plain"`, `_kepek/<lap>~<doboz>~teljes.*`, görgethető, a vonal a képen lévő elemre köthető; a fényképezőgép gomb kapcsoló élő ↔ kép mód között, kép módban festmény ikon, a külön kézi pillanatkép gomb megszűnt; Chrome-ban kipróbálva); hátra: (2) SVG változat, (3) szerver oldali raszter.
- Kép mód, még nem próbálva: Safari; több felhasználó (a másik szerkesztő megkapja-e az új képet és a görgetést); exportban (SVG / előnézet) a kép teteje látszik, a görgetés nem; 16 000 képpontnál hosszabb oldal levágódik.
- .web doboz két módja (2026-12-04, 1.28): aktív (`webView: "live"`, élő weboldal) és passzív (minden más: az oldal görgethető képe). Safariban géppel ellenőrizve: mód ikonok, élő → passzív váltás „Rendering…” felirattal, szeletek betöltése, a helyi menü lejátszás gombja. Hátra: csak olvasó nézőnél a kép nélküli passzív doboz (tartalékkép látszik).
- Passzív kép szeletekben (2026-12-04, 1.28): Safariban géppel ellenőrizve a függőleges és vízszintes saját sáv (helye, húzása, a doboz a helyén marad, a képelemre kötött vonal követi a görgetést, a szeletek betöltődnek) – a sáv húzása szintetikus mutatóeseménnyel ment, mert a WebDriver kattintásai a fókusz nélküli Safari-ablakban elvesztek. Hátra: export / bélyegkép csak a bal felső szeletet mutatja.
+ Passzív (kép) .web doboz Safariban szemmel: a saját sáv valódi egérrel húzva és kattintva (függőleges és vízszintes, `hosszu` / `szeles` a `mappatorles` lapon), görgő a kijelölt dobozon, Ctrl-os kötés a képre görgetés után.
- .web tartalékkép (`webManual`) feltöltése: a doboz eszközei közül kikerült (2026-12-04), az oldaltérképre kell tenni; addig új tartalékkép nem tölthető fel (a meglévők látszanak). A README és a CHANGES tartalékkép-leírását commitkor igazítani.
* Kép mód, 3. lépés (szerver oldali raszter, fej nélküli Chrome): ütközik a „szerveren nincs JS / nincs Chromium” szabállyal, és Chromium kell a Fedora szerverre – a kísérlet előtt megbeszélendő.


# Kódszínezés (server/Sources/ThinkHighlight) és dobozon szerkesztés

- Ismert egyszerűsítések: JS-ben a `)` / `]` / `}` utáni `/` mindig osztás, az objektumkulcsok és a JSX nem kapnak külön színt; Swiftben a `/…/` reguláris kifejezés nincs felismerve; HTML-ben a `style="…"` attribútum és az eseménykezelők tartalma sima szöveg.
* További nyelvek igény szerint (most: JS, JSON, CSS, HTML, Swift; kérdés: `.ts`, `.py`, `.xml` / `.svg` – az utóbbi a HTML elemzővel).
- Szerkesztés közben minden leütés a teljes szöveget újraszínezi és újraépíti a doboz tartalmát; nagyobb (100 KB körüli) fájlnál mérendő, kell-e csak az érintett sorokat frissíteni.
- A kódszerkesztőben nincs Shift+Tab (behúzás csökkentése) és több sor együttes behúzása (a Tab két szóközt szúr be).
- A közös könyvtár (`@common`) kódfájljai a szerkesztőben színezetlenek (statikus címről töltődnek); a megtekintőben színesek.
- Dobozon szerkesztés kiterjesztése a megjegyzésre (most a vásznon megjelenő mezőben szerkeszthető; a doboz saját szövege már a dobozon); a külön ablakos nagyfájl-szerkesztő (text-editor.js) színezés nélküli.
+ Szemmel nézendő Safariban: a szövegmező háttere és betűje szerkesztés közben, a kurzor és a görgetés nagyított vásznon, mentetlen szöveg rövid színezetlen állapota bezárás után.

# Google-bejelentkezés

+ Kipróbálás valódi Google OAuth-klienssel (Cloud Console: kliens létrehozása, visszatérési cím felvétele), helyben `http://localhost:8888`-on és élesben.
* Lehetőség: további adminisztrátori jelzések (AdminMessage.Kind, most csak a hozzáférés-kérelmek), pl. lemezhely, hibás mentés.
- A Google `sub` azonosítójának rögzítése az e-mail-cím mellé (most csak az e-mail-cím köti a fiókot).

# Teljesítmény (PERF.md „Betöltés és szerver – 2026-11-25”)

* Szerver: HTTP/2 élesben, előre tömörített statikus fájlok, `usageLocked` ritkítása. (A `reconcile` változatlan lapnál már kimarad: 2026-11-28.)
- Szerver, nagy adatmappa (`Tests/Perf/make-structure.py`: 61 projekt, 1161 lap, 2610 fájl), release builddel mérve 2026-12-01: a főoldal 3,9 → 1,0 s, a nagy oldaltérkép 3,2 → 0,7 s (olvasási menet, PERF.md „Szerver, 2. kör”). Hátra: tartós gyorsítótár (mappa + változásszám), ha a maradék (projektkártyánként lapszámlálás és `lastEdited` bejárás, laponként a jogok összeállítása) még sok; a bélyegkép-sor böngészős ellenőrzése nagy adatmappán.
- Kliens: `modulepreload` a modulláncokhoz (oldaltérkép, szerkesztő).
- Mérés: a táblázatszerkesztő görgetése az új fejlécsávokkal (Safari, `perf.py --only table`); a `perf.py` `tabla` lapos futása javítandó (a keresett `n00005` doboz nincs meg).

# Grafikon (Public/chart.js)
- Az „egy grafikon – egy táblázat” szabályt csak a szerkesztő tartja be; a szerver több adatvonalnál az utolsót veszi forrásnak (kézzel írt vagy importált lapnál fordulhat elő).
* További lehetőségek: halmozott oszlop, vízszintes sáv, területdiagram, tengelycím, saját színek, sorok helyett oszlopok mint sorozatok, dátumtengely.

# Struktúra-konténer (Public/structure-boxes.js)
- Konténer húzása drága témában (húzási réteg, 2026-11-28): az indulás (~0,27 s) és az elengedés (~0,4 s) egyszeri akadása 150 dobozos konténernél; Safariban mérni. Lehetőség: a csoport már a lenyomáskor (a mozgás előtt) átkerülhet a rétegbe.
* Swift-forrás (kész, csak olvasás): kell-e kétirányú (célzott sorcserés) visszaírás; class / enum / protocol megjelenítése; generikus típus-paraméterek színezése; `Array<T>` / `Optional<T>` alak típusszíne.
* A dobozleíró séma (text / title / fill / children …, egyirányú, stílusokkal) a kétirányú változatban megszűnt (a stílus nem írható vissza veszteség nélkül). Ha mégis kell: külön, egyirányú forrásfajtaként.
- Újragenerálás visszavonása: visszavonás után a forrás és a dobozok ujjlenyomata eltérhet, a szinkron ilyenkor a forrásból újraépít / visszaír.
- Két szerkesztő egyszerre szinkronizálhat (azonos eredménnyel); lehetőség: csak a forrást vagy a dobozt szerkesztő kliens szinkronizáljon.
- A dobozméret becsült szövegszélességből számol (nem a szerkesztő mérőjéből): szélsőséges betűtípusnál a szöveg kilóghat vagy sok hely marad.
* Újragenerálás után a megnőtt konténer rátakarhat a mellette / alatta lévő dobozokra (a bal felső sarka marad, jobbra-lefelé nő). Összecsukás és jelzés kész (2026-11-27). Kérdés: kell-e a szomszédok eltolása.
- A konténer 4096 képpontos legnagyobb méretén túl a tartalom kilóg (nagy forrásnál); lehetőség: kisebb betű / tömörebb elrendezés.
- Objektum-konténerbe húzott, név nélküli doboz kulcsa üres szöveg ("") lesz; lehetőség: automatikus név („mező 1”).
* A doboz neve előnézetes (linkes) dobozon nem látszik (ott a link felirata áll a doboz fölött).
* JSON Schema megjelenítése és kétirányú szerkesztése (tanulmány, 2026-12-03: `server/docs/json-schema-plan.md`): a 8. fejezet kérdéseit el kell dönteni, utána indulhat az 1. lépés (séma → konténer, csak olvasás).

# Konténer – szöveg körbefuttatása

- A sor a doboz mellett a legszélesebb szabad szakaszt használja; egy rövid sorvég így a doboz túloldalára kerülhet. Lehetőség: a megkezdett bekezdés maradjon ugyanazon az oldalon.
- Csak a közvetlen gyermekeket kerüli ki, a befoglaló téglalapjuk szerint (nem téglalap alakú gyermeknél is).
- A szövegszerkesztő mező a vásznon (gépelés közben) nem követi a körbefuttatást.
+ A régi `autoLayout` kulcs olvasása (`DrawingModel.swift` `FormerKey`): élesben ellenőrizni (`grep -rl autoLayout /var/lib/thinknodes/Projects`); ha nincs találat, törölhető (döntés: 2026-12-01).
- Sebesség, további lehetőségek (2026-11-25):
  - csak az érintett bekezdések újratördelése és külön `<text>` bekezdésenként (kisebb csere);
  - a `dx` lista rövidítése (az utolsó szóköz utáni nullák elhagyása).
- Keskeny konténerben a doboz melletti szűk helyre (40 képponttól) is kerül szöveg, szavanként egy sorban; lehetőség: nagyobb legkisebb szélesség, alatta a szöveg a doboz alatt folytatódjon.
* Nyilak konténerben: a konténerből a saját belső dobozára húzott (beágyazott) vonal a konténer szélétől a dobozig tart; ha a doboz a szél közelében van, a vonal nagyon rövid. Lehetőség: más kiindulópont (pl. a konténer címsora vagy közepe felől).
- Nagy csoport (150+ doboz és 200+ vonal) húzása lassú (Safari: 14 képkocka/mp): olcsó témában minden kijelölt doboz és vonal képkockánként újrarajzolódik, a végpontfogantyúkkal együtt (drága témában már a húzási rétegben megy). Lehetőség: a csoport együtt mozgatása egy közös transzformációval minden témában; mérni.
* Konténer ráhúzása kint lévő csomópontra: a konténer a dobozokat befogja, a csomópontokat nem – így maradjon?
- Modulverziók (`?v=`) kézi léptetése (szerkesztő, megtekintő és a modulimportok): automatizálható (a szerver adja a verziót).
- A `gestures.mjs`-ből kimaradt a „csomópont tartalmas konténerre ejtve a tartalma lesz” eset (Safariban kézi szkripttel ellenőrizve); pótolandó.


# HÁTTEREK ÉS MEGJELENÍTÉS

- Könyvtárra bontott témák: `Public/themes/<Név>/theme.json`, mellette a téma képei és hangjai (most a képek `Public/themes/<Téma>.<név>.webp` néven a JSON mellett állnak). Utána témánkénti hang (pl. `sounds.ping`). Érinti: betöltő (Theme.swift `Themes.catalog`), editor.js `textureURL`, a témák áthelyezése, tesztek (gestures.mjs, test.sh), themes.md / séma.
- A megtekintő megszűnésével (2026-12-03) a lap interaktív rajza (`Rendering.swift`, `noteBase`-es ág: jegyzetek, laplinkek, `data-web-presentation`, görgetési helyzet) holt kód lett – eltávolítható; a `Tests/Perf/chrome-offline.mjs` „megtekintő” böngészője most a szerkesztőt nyitja.
* JS nélküli böngésző: a szerkesztő `<noscript>`-je a mappa oldaltérképére visz (a megtekintő megszűnt, 2026-12-03); kell-e a „van JS, de a szerkesztő nem indul” esetre időzített átirányítás.


# ÚJ DOBOZ SZÍNE

* Az új doboz színe az utoljára létrehozott doboz színe legyen (most mindig a 2-es szín, így alapértelmezett konténerben csak a keretéről látszik). Az automatikus eltérő szín elvetve (2026-11-26).


# GYORS ESZKÖZÖK

* A többi típus (fájldobozok, kép, csomópont) saját elrendezése a `quick-tools.json`-ban (most saját elrendezése csak a doboznak, a vonalnak és a csoportos kijelölésnek van; a többit a „*” automatikus sorai adják): melyik gomb hova kerüljön.


# RAJZESZKÖZÖK (lézer, filctoll – Public/laser.js)
* A később belépő nem látja a már meglévő filcrajzot (a szerver csak továbbít, nem tárol). Ha kell: a szobában a résztvevőnkénti utolsó filcrajz tárolása a pontkorlátig, és átadása belépéskor (mint az előadás kerete).

# Önálló SVG (letöltés, előnézet; StaticBoxes.swift)
- Az előnézetbe (`/api/preview`, főoldali kártya) a dobozok saját képei és a laplinkes doboz céllap-bélyegképe ágyazódik be; a közös könyvtár (`@common`) képei és a külső link / .web előnézet képe hivatkozás marad, ezért az előnézetben üres. A letöltött SVG-ben ezek is beágyazva.
* A betűszélességek a Macen használt SF Pro Text-re mérve: Windowson (Segoe UI) és Linuxon (DejaVu Sans) a „…”-os rövidítés helye és a CSV oszlopszélessége kicsit eltér (a szöveg a cellából nem lóg ki). Kell-e betűcsaládonként külön mérés?
- A megjegyzésben (doboz alatt) a címsorok térköze egyszerűsített (a böngésző h1–h6 margói helyett a bekezdésé).
- Füzetlapon (WhiteBoard) a nagyobb címsor sávja az SVG-ben max(sorköz, 1,2em), nem a sorköz egész többszöröse (app.css .paper-notebook): nagy címsor után a sorok a vonalakhoz képest elcsúszhatnak.


# LOG (ThinkTrack)

* Állapotok típusonként: most minden típus ugyanazokat az állapotgombokat kapja (elvégezve, jóváhagyás, újranyitás, inaktív); később csoportosítani és szabályozni (pl. megjegyzésnek nincs jóváhagyása, feladatnál a felelős jelzi kész).
* Levélben küldött értesítés a postafiókból (`TrackInbox.onChange`): mikor, milyen gyakran (azonnal / napi összesítő), leiratkozás. (Levélküldés még nincs a szerverben.)
- Postafiók: a projektbe újonnan meghívott tag postafiókjába a projekt csak a következő változáskor kerül be; nyilvános projekt nem tag olvasójának postafiókja csak a saját olvasásakor frissül.
* Csoport átnevezésekor a régi ticketek címzettjei és említései nem íródnak át (kérdés: átíródjanak-e).
+ Kipróbálni Safariban és élesben (release build, HTTPS, WebSocket proxy mögött).

# YouTube-doboz
- A lejátszó a vászon nagyításával együtt méreteződik; nagyon kicsi nagyításnál (a doboz pár képpontos) érdemes lehet a lejátszást leállítani.
- Lehetőség: kezdési idő a linkből (`t=`, `start=`) a beágyazott lejátszónak is átadva; lejátszási lista (`list=`) támogatása (most csak a videó azonosítója megy át).


# Markdown-motor
- A .md GitHub-nézetének SVG-je (githubMarkdownSVG): a kép az alt szövegével jelenik meg, a kép maga nincs beágyazva.
+ A letöltött SVG GitHub-nézetét szemmel összevetni a szerkesztővel Safariban és librsvg-vel (főoldali .webp kártya).
* GitHub-nézet a doboz saját szövegére is (most csak a .md fájldoboz); nagyobb munka, mert a doboz szövege SVG-sorokból áll.
* Füzetlap (paper-notebook) papíron a GitHub-nézet térközei nem illeszkednek a vonalazáshoz: maradjon, vagy kell vonalhoz igazított változat?
* A terv 8. pontjának nyitott kérdései (hatókör: a fájldoboz alatti megjegyzés is; ki nem férő tartalom).
- A markdown forrásnézetének mérése a PERF.md szerint (gépelés hosszú dobozszövegben, Chrome és Safari).
+ Safariban szemmel nézendő: a doboz és a .md fájl színezett, egyenközű szerkesztése (kurzor, kijelölés, görgetés).
- Forrásnézetben a ki nem férő dobozszöveg csak lemarad (buboréksúgóban látszik); görgetés vagy „…” jelzés kellene-e.
+ Safariban szemmel nézendő: a markdown forrásnézet a vásznon (SVG-sorok, színek, szóközök megtartása).
+ Safariban szemmel nézendő: a Log forrásszerkesztője (kurzor, kijelölés, magyar ékezetes bevitel, visszavonás).
- Markdown további helyen: a nagy .md fájlok külön ablakos szerkesztője (forrásszerkesztő, színezés).
- A dobozszöveg blokkjai most a szervertől jönnek: nagy lapon (`p300` / `p1000`) mérni a betöltést és a gépelés utáni frissítést (PERF.md).

# .web az oldaltérképen (server/docs/web-frissites-plan.md 5.)
- A `chrome-web-update.mjs` és `chrome-web-folder.mjs` próba saját próbaprojektbe (ma a `test` projektet módosítják, amit a README szerint nem szabad), utána a Test projekt újragenerálása (`tools/demo/make-demo.py`).
* A .web átnevezése, lomtárba tétele és publikussá tétele az oldaltérképről is (ma csak a doboz eszközeiből); kell-e?
- A lomtárból a .web-be visszaállított elem után a nyitott szerkesztők nem kapnak `webUpdated` jelzést (az élő ablak a régi tartalmat mutatja újratöltésig).

# .web: élő ablak, kép és memória újragondolása (terv és állás: server/docs/web-kep-ujragondolas-plan.md)
- Mérés Safariban (előre jelezve): 12 látható felfüggesztett ablak a `web-live/meres` lapon – üresjárat, pásztázás, húzás indulása. Chrome-ban 2026-12-04-én megmérve (PERF.md: nincs mérhető teher); Safariban a `safaridriver` nem indult el („Operation not permitted”).
- A régi `.tn-web/` képek átköltözése csak egységteszt nélkül, kódból ellenőrizve (éles adaton kipróbálandó).
- Tartalékkép (kézi feltöltés): a gomb fájlválasztója és a betöltési hiba utáni megjelenés böngészőben nincs kipróbálva (a végpont és a tárolás igen); a tartalékkép törlésére nincs gomb (az oldaltérképen lomtárba tehető, de a doboz `webManual` mezője megmarad).
- Automatikus kép több egyszerre megnyitó szerkesztőnél: mindegyik készíthet egyet (az utolsó marad) – két klienssel kipróbálandó.
* A `Tests/Perf/hidden-frame-probe.mjs` a megszűnt rejtett ablakos képkészítést méri (`capturePage`): törölhető?
- Beemelés próbája böngészőben (rögtön élő, nincs megjegyzés-szerkesztés): csak kódból ellenőrizve.
+ Safariban szemmel: visszaváltáskor nincs villanás, betűváltás, eltűnő kép.
- Safari-próba (`safari-web-states.py`) kattintásos pontjai (kijelölés, interaktív mód) 2026-12-04-én nem futottak le: a Safari ablaka nem volt fókuszban (nyitott rendszerablak); a betöltés, a láthatóság, az automatikus kép és a görgetés megmaradása megfelelt. Újrafuttatandó.
- Előadás-szinkron: a mezőérték és a billentyű lejátszása csak kódból ellenőrizve (a kattintás, a görgetés és az újraszinkronizálás Chrome-ban két klienssel megfelelt); eltérő dobozméretű követővel az elemhez kötött görgetés kipróbálandó.
+ Előadás élesben, két géppel: a követő ugyanazt látja-e egy valódi weboldal-csomagon (menük, lapozók, űrlapok).

# Hosszú .web doboz (2026-12-04: hosszabb oldal legfeljebb 16 000, terület legfeljebb 4096²)
- Safari: 1000 × 16 000-es élő .web ablak és a pillanatképe (PNG, mérete a 32 MB-os feltöltési korláton belül marad-e).
- Rövid mérés (PERF.md): élő ablak 1000 × 16 000-es dobozban – pásztázás, kijelölés, üresjárat; a pillanatkép ideje a főszálon.
+ Élesben (iPhone / iPad Safari): a hosszú .web doboz és a képe látszik-e.

# .web biztonság (2026-12-03)
* Publikus .web nem publikus projektben: a vendég / nem tag néző a `../` hivatkozott közös projektfájlokat (képek) nem kapja meg (sem élőben, sem a képen) – kell-e ilyenkor a .web által ténylegesen használt közös fájlokat is kiadni (pl. a megfigyelt függőségek listája alapján, `.web-dependencies.json`)?
* Az oldaltérkép bélyegképe nem frissül, ha csak a .web mappa saját képe (`preview.png`) változik (a lapfájl nem változik); pillanatkép nélküli .web dobozoknál kell-e ezt is figyelni?
* Szkriptes .web jóváhagyásának visszavonása (pl. „Visszavonás” gomb az adminoldalon): 2026-12-03-án döntés szerint most nem kell; ma csak a tartalom módosítása állítja vissza a várakozást (docs/web-plan.md 7. rész).

# Bemutató és próbaprojektek: Test, ThinkDemo (2026-12-03; generátor: server/tools/demo)
+ A ThinkDemo és a Test lapjai szemmel, világos és sötét módban, Chrome-ban és Safariban: a Manual lapjain a nyilak a jó gombra mutatnak-e, a szövegek és a gyorsbillentyűk pontosak-e.
* További Manual-lapok: a .web oldal nézete, a `?txt` szöveges szerkesztő, a fiókoldal, az Útmutató; a Manual képei sötét módban is (a `capture-ui.mjs` most világos módban fényképez).
* Bemutató-kiegészítések: előadás-forgatókönyv a főlaphoz (sorrend, mit mondjunk), a ThinkDemo ZIP-exportja letölthető mintaként a főoldalon.
- A Manual képei a felület változásakor elavulnak: a felület nagyobb változásai után teljes újragenerálás (server/docs/demo-projektek.md).
- A Test projekt teljesítménylapjainak (`test/perf/doboz-1000`, `doboz-300`, `animalt-300`) hiteles mérése release builddel: `node Tests/Perf/bench-test.mjs CÍMKE` – előtte szólni.
