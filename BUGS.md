Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### Élő weboldal a vásznon és az új rajzoló (2026-12-01, `web-live` ág; az új rajzoló az alap)
- Élő weboldal megállítása (2026-12-01): nyugalomban az animált oldal Safariban továbbra is terheli a szerkesztő szálát (a `panteszt/weblap` lapon ~186% processzor mozdulat nélkül) – amíg az egér nem mozog a vászon fölött, a szerkesztő képkockái lassúak (pl. más résztvevő mozgásának követése); az elengedés utáni első képkocka ~130 ms. JS-időzítővel (`setInterval`) hajtott animációt és videót a megállítás nem érint; az oldalba ágyazott al-keretek animációit sem.
+ Az élő weboldal megállítása szemmel nézendő Safariban és Chrome-ban: zavaró-e, hogy az oldal animációja megáll, amíg az egér a vászon fölött mozog (kikapcsolható: `tnPerf.webFreeze`); interaktív módban (dupla kattintás) az oldal végig fut-e, és kilépés után nem marad-e megállítva.
* Az élő weboldal megállításának mértéke: most a vászon fölötti egérmozgás is megállít (a lenyomás így nem várja ki az oldal képkockáját); ha zavaró, csak a lenyomás / mozdulat állítson meg.
- A rács kivágásai (átlátszó vászonszínű doboz textúrás vásznon: `cutGridHoles`) és a vászontextúra csoporthúzás közben továbbra is képkockánként újrarajzolják a rács vászonelemét; Safariban ez ugyanazt a lemaradást okozhatja, mint a rács okozta pásztázásnál (PERF.md „A háttérrács pásztázás közben”) – textúrás témán (WhiteBoard) nincs kipróbálva. Géppel (2026-12-01, Safari, `pan-whiteboard` és `pan-glass` próbalap, pásztázás): 60, illetve 56 fps – a képkockaidő rendben, a lemaradást szemmel kell megnézni; a Liquid Glass lapon 29 képkocka 25 ms fölött (az animációk üresjárata 59%).
- A `safari-pan.py` / `chrome-pan.mjs` képkockaidőt mér (rAF): a kép egér mögötti lemaradását (a grafikus folyamat késését) nem látja – a rács hibáját 60 fps-nek mutatta. Olyan mérés kellene, amely a megjelenített képet veti össze az egér helyével (pl. képernyőfelvételből).
+ Az éles szerveren (Safari, publikus felhasználó) a következő élesítés után megnézendő, hogy a pásztázás ott is rendben van-e (helyben, a `panteszt/p100` lapon a felhasználó szerint tökéletes).
- A húzás indulása a `p1000` lapon még ~100 ms (p300: ~40 ms): a maradék fő tétele a húzott doboz saját rétegének létrehozása (újrarétegezés, ~37 ms). Lehetőség: a réteg „előmelegítése” a lenyomás után (PERF.md „A húzás indulása”).
- A `chrome-drag.mjs` / `chrome-hitch.mjs` „doboz húzása” forgatókönyve nem ellenőrzi, hogy a doboz tényleg elmozdult-e (a `p1000` első dobozai rögzített konténerben vannak): a korábbi `drag.box` számok megvizsgálandók.
+ A megtagadott foglalás utáni visszaugrás (optimista húzás) böngészőben, két résztvevővel nincs kipróbálva; a logikáját a `Tests/Editor/gestures.mjs` „Azonnali húzás a foglalás előtt” szakasza ellenőrzi (visszatartott és megtagadott foglalással).
* Chrome-ban a .web oldal webbetűje a homokozóban nem töltődik be (CORS; a felhasználó döntése: marad CORS nélkül), Safariban igen. A pillanatkép és az előnézet viszont beágyazza a betűt, így Chrome-ban a kép betűje eltér az élő oldalétól.
* A Chromium-előnézet ki van kapcsolva, de a kódja és a telepítése (`install.sh` `chromium-headless`, `daemon.sh` `THINKNODES_CHROMIUM`) megmaradt; ha végleg nem kell, külön engedéllyel törölhető.
- A lapoldal élő megtekintőjében (`?viewer=live`) a horgonyos vonal a doboz széléhez fut (az exportban és a lap előnézeti képén a tárolt horgony-helyekhez).
- Ugyanarra a .web-re mutató, eltérő méretű dobozok közös előnézeti képe a legutóbb generált méretű (egy kép van); a másik doboz vágva mutatja.
- A pillanatkép és a generált előnézet nem kerül a ZIP-csomagba (rejtett fájlok): importálás után a szerkesztő újra elkészíti az előnézetet, a pillanatkép elvész.
- A sorosított oldal nagy (elemenként a teljes számított stílus): sok elemű oldalnál a kép készítése lassú lehet; az alapértékektől eltérő tulajdonságokra szűkíthető.
- Az új rajzolón a 2026-12-01-i mérésben rosszabb lett: a lassú / gyors nagyítás végének leghosszabb képkockája (34 → 100 ms, 33 → 50 ms) és a kijelölt csoport húzásának indulása (79 → 96 ms) a `p1000` lapon – egy futás, megismétlendő (PERF.md).
- Élő ablak átméretezése képkockánként újrarendezi az oldalt; a terv szerinti mérés (átméretezés képkockaideje reszponzív oldallal) nem készült el.
+ Az élő ablak Safariban szemmel: kattintás és görgetés nagyított / kicsinyített vásznon (géppel csak 100%-on ellenőrizve), horgonyválasztás húzás közben.
+ Előadás-szinkron két böngészővel: a követő ablaka követi-e a vezető aloldalát és görgetését (géppel csak a keretek ellenőrzése és a híd üzenetei vannak tesztelve).
+ A lapoldal letöltés gombja valódi fiókkal: frissíti-e az elavult előnézeteket a letöltés előtt (tesztmódban géppel ellenőrizve a lista és a feltöltés).

### Szkript nélküli űrlapok (2026-12-01)
- Chrome-ban kikapcsolt JavaScripttel géppel ellenőrizve: Új projekt, Új munkalap, a lap átnevezése / főlap / lomtárba, ZIP-letöltés (a válasz a fájl, rövid jelszónál hibaüzenet); szkripttel a gombok a megszokott ablakokat nyitják. Az Új mappa űrlapja szkript nélkül nincs külön kipróbálva (ugyanaz az út, mint az Új munkalapé).
- Szkript nélkül géppel ellenőrizve (Chrome) a lap rejtése / megjelenítése és zárolása, az almappa átnevezése és lomtárba tétele is. Fájl- és mappaműveletnél a hibaüzenet (szkript nélkül) a Fájlok szekcióban, általános szöveggel jelenik meg.
- Szkript nélkül a lomtárba tétel nem kér megerősítést (az űrlap azonnal megy; a lomtárból visszaállítható).
- A ZIP-letöltés szkript nélkül egyben jön (nem a szerveren előkészített, folytatható letöltés).

### Átnevezési napló, lomtár, projekt visszaállítása (2026-12-01)
- A régi cím (lap, mappa, projekt) csak a lapcímen és a szerkesztőben irányít át; az oldaltérkép `?sheet=<régi lapnév>` paramétere és az `/api/…` végpontok nem követik az átnevezést.
- Az átnevezési napló (`.renames.json`) legfeljebb 2000 bejegyzést tart; a lap lomtárba tételekor a rá mutató bejegyzések megmaradnak (a lap visszaállítása után újra működnek).
- A lomtárból visszaállított lap csak a kifejezett főlap-jelölést és a laponkénti beállításokat kapja vissza; ha közben más lett a kifejezett főlap, az marad. A korábban (2026-12-01 előtt) lomtárba tett lapoknál nincs ilyen adat.
- Az admin oldalon az új néven való visszaállítás foglalt névnél hibaoldalt ad (nem az űrlapot hibával) – Chrome-ban géppel kipróbálva a sikeres eset.

### Oldaltérkép 3. lépés: fájlkezelés (2026-12-01)
- Chrome-ban géppel, szerkesztőként ellenőrizve: feltöltés a fájlválasztóval, átnevezés, publikussá tétel, lomtárba (megerősítéssel), mind újratöltés nélkül; a `?list` gomb eltűnt. Nincs kipróbálva böngészőben: ráhúzásos és 12 MiB fölötti (streamelt) feltöltés, szkript nélküli feltöltés (csak Swift-tesztben), „Fájlok a vászonra” az oldaltérkép kártyamenüjéből.
- A fájlkezelés csak a mutatott lap mappájának fájljaira van (a Fájlok szekcióban); a többi mappa fájljai a `/<projekt>/files` oldalon csak letölthetők, ott nincs kezelés.
- Hibánál (foglalt / érvénytelen név, túl nagy fájl) szkript nélkül csak általános hibaüzenet jelenik meg („A fájlművelet nem sikerült…”), az ok nem.
- Jogosulatlan feltöltés: a ráhúzott (szerkesztőben a beillesztett) fájlnál az ok megjelenik (szerkesztő: üzenetsáv 8 mp-ig; oldaltérkép: piros sáv a Fájlok szekcióban 10 mp-ig). Chrome-ban géppel csak vendégként (belépés nélkül) ellenőrizve; a többi ok (vendégfiók, nem tag, zárolt lap) Swift-tesztben. A szerkesztőben a vásznon kívülre (pl. a fejlécre) ejtett fájlt a böngésző továbbra is megnyitja.
- A régi `?note=<doboz>` megjegyzésoldal még a régi, statikus lapoldalt (`passivePage`, `sheet-view.js`) használja.

### Csak olvasható szerkesztő (2026-12-01)
- Vendégként csak Chrome-ban, géppel ellenőrizve (`picsa`): kijelölés, húzás, dupla kattintás, Delete, jobb klikk, a „Csak olvasható” jelzés, az Előadás gomb hiánya; a revízió nem változott, konzolhiba nem volt. Nincs kipróbálva: táblázat / CSV és szövegfájl görgetése, előnézetes doboz linkjének követése, keresés, előadás követése, lézer.
+ Safariban, érintőképernyőn és valódi vendégként (másik böngészőben, belépés nélkül) szemmel nézendő a csak olvasható szerkesztő.
- Zárolt lapot (Szerkesztés zárolása) a nem tulajdonos tag is a csak olvasható szerkesztőben kapja (eddig az oldaltérképre került); bejelentkezett olvasóként a „view-select” (más szemében látszó kijelölés) nem megy ki, a kijelölés csak helyi.
- Olvasóként az üres vászonra adott dupla kattintás a böngésző szövegkijelölését teheti a közeli feliratra (pl. a jobb alsó „Vendég” gombra); csak látvány.

### Swift-átnézés (2026-12-01)
- A főoldal minden projektkártyájához a `lastEdited` a projekt teljes mappafáját bejárja (zár nélkül, fájlonként időlekérdezéssel); sok projektnél és nagy projektnél a főoldal készítési ideje nincs megmérve, gyorsítótár kellhet.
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
- Az oldaltérkép csevegés-szekciója a projekt legutóbbi 30 üzenetét mutatja; az üzenetek törlése és a „Logba” küldés csak a szerkesztő csevegőjéből érhető el.
- A Vissza gomb elrejtése a `Referer` fejlécből dönt: ha a böngésző nem küldi (szigorú adatvédelmi beállítás), a Vissza sosem jelenik meg (az X ugyanoda visz).
+ Safariban és valódi mobilon szemmel nézendő: a fejléc új sorrendje, a felhasználó-gomb jelvénye, a Fiókom profil-kártyája és felugró ablakai.
- A `previewRasterIsAFixedSizeWebP` teszt egyszer elbukott közvetlenül egy fordítás után (a külső `rsvg-convert` / `cwebp` a gép terhelésekor); külön és újra a teljes készlettel zöld. Ha megismétlődik: a 20 mp-es időkorlát vagy a párhuzamos futás az ok.

### Oldaltérkép, 1. lépés (2026-11-30, `sitemap` ág)
- A névátállítás a dobozok laplinkjeit frissíti, a Log bejegyzéseinek munkalap-hivatkozásait (`@/lap/allap`) és a mappák fájljainak nevét nem (a régi címek átirányítása miatt a Log hivatkozásai működnek, amíg nincs ütköző új név). A régi címek átirányítása csak akkor lép életbe, ha a régi cím nem létezik – macOS-en (kis- és nagybetűt nem megkülönböztető fájlrendszer) a csak kisbetűsre változott név régi címe átirányítás nélkül is megnyílik, Linuxon átirányít.
- A csomópont címkéjének javítása és a lapléptető csak JS-tesztekkel és Chrome-ban géppel (a lapléptető) van ellenőrizve; a címke gépelését böngészőben kézzel nem próbáltam.
- A Log gombja a fejlécből kikerült, így a szerkesztőből és a régi lapoldalról a Log közvetlenül nem érhető el (csak az oldaltérképről, a főoldali kártya jelvényéről és a címből). A főoldal élő Log-összesítője (`data-log-total`) is megszűnt; a projektkártyák jelvénye marad.
- A régi `/api/sheet` és `/api/subworksheet` végpont megmaradt (régi kliensek, tesztek): ezek nem tisztítják a nevet. Az átnevezés (lap, mappa, projekt) sem tisztít.
+ A közösségi előnézet valódi Facebook / LinkedIn / X megosztással nincs kipróbálva (helyben nem érhetők el a lapok); élesítés után a Facebook „Sharing Debugger”-ével nézendő meg. A kép címe a kérés `Host` fejlécéből és a TLS / `X-Forwarded-Proto` alapján készül: fordított proxy mögött a proxynak ezeket tovább kell adnia.
+ Safariban szemmel nézendő: az oldaltérkép elrendezése, a fa összecsukása, és kikapcsolt JavaScripttel a megtekintő keret – a visszatartott frissítés alatt látszik-e a kép villanás nélkül, és mutat-e a lapfül közben betöltésjelzőt (Chrome-ban géppel ellenőrizve: a kép 6 mp-nél is látszik; a betöltésjelző nincs ellenőrizve). Ha zavaró: időzített frissítés (30 mp) a terv 4. pontja szerint.
- Vendégként (belépés nélkül, publikus és zárt projekten) az oldaltérkép csak tesztekkel van ellenőrizve, böngészőben nem (a helyi próba tesztmódban futott, ahol mindenki admin).
- A lap rajzának `ETag`-je a lap revíziójából, a módból és a szerver indulásából áll: ha a rajz a revízió változása nélkül változik (pl. egy fájl cseréje a mappában, amelyet a lap mutat), a böngésző a régi képet tartja a szerver újraindításáig vagy a lap következő mentéséig.
- Az oldaltérkép változásfigyelése a mappa és a közvetlen almappák lapjaira ébred; a mélyebb szintek tartalmi változása (pl. új kép a kártyán) csak újratöltéskor látszik.
- Az oldaltérkép kártyáinak helyi menüje (átnevezés, főlap stb.) és a mutatott lap helyben váltása csak Chrome-ban, kézi próba nélkül van ellenőrizve (a kattintások géppel, a menü nem).
- Nagy projekten (több száz lap) az oldal készítési ideje nincs megnézve; a korlát 400 lap / 150 mappa / 600 fájl.
- A szerkesztő laplinkes előnézet-dobozai most a bélyegképet (WebP) mutatják az SVG helyett: böngészőben nincs megnézve (csak a szerveroldali beágyazás van tesztelve).
- A „projekt elhagyása” a szobák kiürülésén múlik: bezárt ablaknál a kapcsolat türelmi ideje és a 45 mp-es takarítás után (a következő jelenlét-kéréskor) számít elhagyottnak, ezért az azonnali bélyegkép ilyenkor késhet; ha senki más nincs a szerveren, a 30 mp-es időzítés hozza.
+ Éles szerveren ellenőrizendő: a `files` most foglalt allapnév (a fájlok oldala, `/<projekt>/files`): ha valamelyik projektben van `files` nevű almappa, az a címén nem érhető el.
- A Projekt beállítások ablaka csak szerkesztési joggal látszik; a csak olvasó tagok (és a vendégek) már nem látják a projekt állapotát (nyilvános, zárolt stb.) az oldaltérképen.
- A Felhasználók szekcióban az oldaltérképet nézők szkript nélkül nem látszanak; a lapfül bezárása után (ha a kijelentkezés nem ért át) legfeljebb 45 mp-ig még látszanak. Egy vendég, aki egyszerre szerkesztőben és oldaltérképen is van, kétszer számít.
- A projekt saját képének választója csak a projekt gyökérmappájának képeit (PNG, JPEG, GIF, SVG) kínálja, feltöltés nincs; az állapot csak „Saját kép”, a forrás neve nem tárolódik.
- Az `editedSheetThumbnailIsMadeAfterThePause` teszt egyszer elbukott teljes tesztterhelésnél (az időzített bélyegkép 20 mp alatt sem készült el); utána négy teljes futás hibátlan – figyelendő.
- A `Tests/Perf/main-page.py` a régi főoldali kártyát (`.project-card img.project-background`, `?previews=svg`) méri: elavult.
- Az élő frissítés ritkítása (3 mp csend, legfeljebb 10 mp) csak egy-egy húzással van kipróbálva, folyamatos, több perces szerkesztéssel nem; a ritkítás csak az oldaltérképen van, a többi oldal (főoldal, megtekintő) minden változásra azonnal frissül.

### Beolvasztás után (2026-11-29)
+ A `render-v2` ág beolvadt a `main`-be (helyben; push nem volt). Az alábbi tételek „`render-v2` ág” megjelölése a keletkezésük helye, mind a `main`-re érvényes. Élesítés előtt: Safariban szemmel a lent `+` jellel jelölt tételek, és próbafordítás az éles szerverrel azonos Linuxon.

### Konténer szövege – javítás után szemmel nézendő (2026-11-29)
+ A konténer szövegének újratördelődése húzás közben javítva (Chrome-ban géppel ellenőrizve, mindkét rajzolóval); Safariban a felhasználónak szemmel kell megnéznie a `LiquidGlass` lap „Konténer” dobozán, hosszú húzással.

### Rajzolási terv, 7. fázis – végső mérés (2026-11-29, `render-v2` ág)
+ Csak rövid mérés volt (1 futás, `p1000` + `LiquidGlass`, Chrome; `PERF.md` „Régi ↔ új rajzoló – rövid mérés”). Nincs mérve: Safari, a többi lap, több futás mediánja, a nyugalmi kép (`contentRest`). Mérés előtt szólni kell. Addig az új rajzoló és a nyugalmi kép kapcsoló mögött marad.
+ Az új rajzoló kijelölési késése javítva (az ok nem a ráhagyás volt, hanem hogy minden kattintás minden dobozt újrarajzolt); csak tájékoztató próbával ellenőrizve (`chrome-hitch.mjs p1000`: az új rajzoló késése már nem nagyobb a réginél). Hiteles mérés a felhasználó jelzésére (`PERF.md` „Régi ↔ új rajzoló” táblájának két kijelölési sora frissítendő).
- Kijelöléskor a `p1000` lapon a **régi** rajzolónál kattintásonként 2–3 újrarétegezés fut (egyenként ~40 ms); az új rajzolónál megszűnt (az ok: a doboz festési egységének határa változott, illetve kitöltött sima téglalap jelent meg – `PERF.md` 10. szabály). A régi rajzolón a javítás nincs meg (döntésig nem változik).
- Az új rajzolóban még újrarétegez: vonal kijelölése (az áttetsző sáv és a maszk megjelenése), más felhasználó jelölése és a keret nélküli / kép / csomópont saját kijelölése (SVG-szűrő), animált doboz (`node-motion`) kijelölése, szerkesztés és átméretezés kezdete (nagyobb ráhagyás). Nincs mérve, melyik mennyit számít.
- A festési határ rögzítése után a kompozitor-rétegek száma kicsit nőtt (`p300` 51 → 54, `p1000` 32 → 41, `LiquidGlass` 59); a rögzítő pontok távolságától nem függ, az ok nincs felderítve.
- Nagyon kicsinyítve (kb. 17% alatt) a kijelölt doboz sarokfogójának fogható területe a doboz 80 képpontos ráhagyásánál levágódik (az új rajzolóban; korábban a kijelölt doboz ráhagyása megnőtt).
- A mozdulatok vége (elengedés) a `p1000` lapon a régi rajzolónál 200–260 ms. Az új rajzolónál a kijelölés javítása ezt is gyorsította (tájékoztató próba: doboz / csoport / konténer elengedése ~135–150 ms, indulása 20–75 ms); a maradék a kezelő (~25 ms), egy újrarétegezés (~45 ms) és a teljes vonalréteg újrafestése (~40 ms: az 1434 vonal egy festési egység – vonalvég áthúzásánál és új vonalnál ezért még 200–230 ms). Irány: a vonalréteg felosztása több festési egységre.
- A `LiquidGlass` lap üresjárata mindkét rajzolónál a 25%-os elvárás fölött van (régi 34,5%, új 29,6%).
* A mérés után döntendő: melyik rajzoló legyen az alap, kell-e a nyugalmi kép, és törölhető-e a vesztes változat kódja (engedélyköteles).

### Az új rajzoló találati méretei és a Safari-ellenőrzés (2026-11-29, `render-v2` ág)
* Erősen kicsinyített nézetben (kb. 35% alatt) a 10 képpont sugarú vonalvég-fogantyú lefedi az apró dobozok közepét: a kattintás a vonalvéget fogja meg, nem a dobozt jelöli ki. Chrome-ban mindkét rajzolónál így van; Safariban a régi rajzolónál nem (ott a Safari a fogantyút a nagyítással arányosan kisebbnek találja – `p300`, 21%: 2 képpont), az újnál igen. Döntendő: maradjon állandó a fogantyú, vagy kis nagyításon zsugorodjon / kapcsoljon ki (mindkét rajzolónál, mindkét böngészőben egyformán). Ugyanez áll a csomópont 13 képpontos fogható sávjára (`.junction-handle`): kicsinyítve (p300, 21%) a csomóponthoz kötött rövid vonal közepén a csomópont van felül, nem a vonal (2026-12-01: ez volt a `safari-dom.py` „doboz van felül a vonal közepén” eltérése).
- Az új rajzolóban a húzott vonal előnézetének fehér szegélye (`non-scaling-stroke`, a vonal vastagsága + 3) a nagyítással együtt skálázódik (a régi rajzolónál állandó); csak látvány, húzás közben.
+ Beolvasztás előtt Safariban szemmel nézendő (géppel nem sikerült: a képernyő zárolva volt / rendszerablak takarta a Safarit): az alapból élő változások – a többiek egérmutatója és a kijelölő téglalap (canvas), a statikus lapoldal, a konténer húzása hosszan; az új rajzoló (`?tnPerf={"renderer":"dom"}`) a legutóbbi kijelölési javítás óta Safariban nem futott.
- A `safari-dom.py` csak akkor fut végig, ha a vezérelt Safari-ablak végig látszik (kb. 8 perc a 9 lapra); takarásnál megáll („0 képkocka”).

- A mérőkészlet futásai tesztmódban „Tester” felhasználókat hagynak a szerveren, ha a böngésző nem szabályosan zárul (a szerver újraindításáig).

### Rajzolási terv, 6. fázis – Swift rajzmag (2026-11-29, `render-v2` ág)
- A `ThinkRender` rajzolója közvetlenül SVG-szöveget ír: a jelenetleírás (rajzelemek) és az SVG-író nincs szétválasztva, natív (Core Graphics) rajzoló így még nem építhető rá.
- A modul fordítása Swift 5.9-es manifesttel / Xcode 15 alatt nincs ellenőrizve (a 6.0.3-as eszközzel fordul); a `Public` mappa helyét a natív kliensnek a `RenderResources.publicDirectory`-n át kell megadnia.

### Rajzolási terv, 3–4. fázis – nyugalmi képek, export (2026-11-29, `render-v2` ág)
* A szerver képe a táblázatoknál láthatóan eltér az élő HTML-től (sormagasság, tördelés; a táblázatos képrészek 20–32%-a más): elfogadható-e nyugalmi képként, a felhasználó dönt (`contentRest`, alapból ki).
- Nyugalmi képnél a doboz mentett görgetési helyzete és a kijelöléskori váltás (kép → élő HTML) villanása nincs ellenőrizve; a „Tartalom a dobozhoz” táblázat mindig élő.
- A grafikon nyugalmi képéhez a szerver az adatforrás dobozát is kirajzolja (a képen kívülre esik, de a válaszban benne van); a grafikon képe minden mentés után újra letöltődik (a címe a lap revízióját viszi).
- Az export és az előnézet még nem a darab-gyorsítótárból áll össze; a letöltött SVG-be a képek kétszer kerülnek (megjelenítés + letöltési link: `p300` 18 MB, `p1000` 37 MB).

### Rajzolási terv, 2. fázis – az új („dom”) rajzoló (2026-11-29, `render-v2` ág, kapcsoló: `?tnPerf={"renderer":"dom"}`)
- Safariban az új rajzoló géppel két lapon ellenőrizve (`safari-dom.py`: `tema-4`, `p300` – kirajzolás, találatok, kijelölés, pásztázás, nagyítás, doboz- és konténerhúzás, szövegfájl rendben). Hátravan a teljes kör (a többi `tema-*`, `LiquidGlass`, `tabla`; a táblázat szerkesztése még egy lapon sem futott le): kétszer megszakadt, mert a képernyő zárolva volt. Feloldott képernyővel, a Safari-ablakot elöl hagyva futtatandó (~8 perc).
+ Safariban szemmel nézendő az új rajzolóval: a lézer és a többiek egérmutatójának helye pásztázás / nagyítás közben, és a táblázat cellaszerkesztése nagyított vásznon.
+ Hiteles mérés nincs (csak tájékoztató, egyfutásos próbák a `PERF.md`-ben); a 7. fázis mérése előtt szólni kell.
- A HTML-tartalom (táblázat, fájl, hang, YouTube) még `foreignObject`-ben van a doboz SVG-jében (terv 2/4); a Safari-kerülőutak ezért megmaradtak.
- Az átlátszó, vászonszínű doboz alatti elemek maszkolása (`underMasks`) az új rajzolóban nincs meg: az ilyen doboz alatt látszanak az alatta lévő dobozok és vonalak (terv 2/6).
- Húzás közben a dobozhoz kötött vonal felirata és fogantyúi nem látszanak, a vonal a dobozok fölé kerül, a kijelölt vonal áttetsző sávja eltűnik; a mozdulat végén visszaáll. Elfogadható-e, a felhasználó dönt (a Chrome-ban ezek képkockánként újrarétegeznének).
- A mozdulatok eleje és vége a `p1000` lapon 90–340 ms (egy újrarétegezés és a modell átírása); a téglalapos kijelölés ott 24 fps (a találatok keresése képkockánként minden dobozra és vonalra fut).
- A „ring” (forgató) dobozanimáció a Chrome-ban lépésenként a teljes lapot újrarétegezi (mindkét rajzolónál); átírandó forgatás nélkülire, vagy saját rétegre.
- Más felhasználó élő dobozmozgatása (`motions`) a doboz csoportjának transzformját írja át képkockánként (újrarétegezés); a saját húzás már rétegmozgatás.
- A dobozok ráhagyása állandó 80 képpont (szerkesztés és átméretezés közben 240): az ennél messzebb kilógó rajz (pl. nagyon nagy árnyék, hosszú csomópontfelirat becsült szélessége) le van vágva.
- Sorozatos kijelölésnél egyszer 416 ms-os képkocka volt a `LiquidGlass` lapon (egyszeri, ok ismeretlen).

### Rajzolási terv, 1. fázis (2026-11-29, `render-v2` ág)
+ Az egérmutatók és a kijelölő téglalap canvasos rajza Safariban nincs kipróbálva (a vezérelt Safari-ablak takarva volt): szemmel nézendő a mutató helye pásztázás és nagyítás közben, a név / avatar címke és a szaggatott keret. Ha baj van: `tnPerf.overlay = "svg"`.
+ Az 1. fázis mérése elmaradt (a felhasználó döntésére): `bench-all.mjs f1` ↔ `'?tnPerf={"overlay":"svg"}'`, mérés előtt szólni kell.
- A Chrome-mérőkészletben nincs forgatókönyv arra, hogy másik résztvevő kurzora mozog, miközben figyelünk (a canvasos mutató fő haszna); a `chrome-drag.mjs` mintájára két böngészővel megírandó.
- Canvas-módban a kurzor avatarja az első megjelenéskor egy pillanattal később rajzolódik ki (az ikon betöltéséig csak a nyíl látszik).

### Rajzolási terv, 0. fázis (2026-11-29, `render-v2` ág)
+ Az alapmérés részleges (a felhasználó döntésére félbehagyva): Chrome-ban kész a `p300` és a `p1000`; hiányzik a `p1000-glass` (csak betöltés és üresjárat van), a `LiquidGlass`, a `tabla`, a szerveridők és a teljes Safari-mérés. Az új rajzoló mérése előtt a régi rajzolóval pótolandó (`PERF.md` „Új rajzolás – alapmérés”); mérés előtt a többi folyamatot le kell állítani, a Safari ablakának látszania kell.
- A `p1000` lap Chrome-ban a régi rajzolóval nyugalomban 158% CPU-t visz, és minden mozdulat ~10–17 fps (alapmérés); a 2. fázis célja, addig nyitott.
- Az alapmérés „Animációk leállítása” melletti üresjárati értékei nem hitelesek (a mérő az újratöltés közben mért); a `chrome-idle.mjs` javítva, a mérés megismétlendő.
- A statikus lapoldalon a dobozok hivatkozásai, a buborékok és a hanglejátszó nem működnek (kép); a megjegyzés oldala (`?note=`) és a lap leírása megmaradt. Ez a döntés következménye, a megtekintő visszatéréséig így marad.
+ A statikus lapoldal Safariban szemmel nézendő (a kép aránya, teljes képernyő, sötét mód váltása).
- A `chrome-type.mjs` a szövegfájlba gépelt szöveget visszavonja, de nem ellenőrzi, hogy a fájl tartalma valóban visszaállt-e; a `chrome-drag.mjs` vonalvég-áthúzása után sincs ellenőrzés (csak visszavonás).
- A Safari-futtató (`bench-all.py`) csak a `perf.py` régi forgatókönyveit futtatja: betöltés, gépelés, vonal átkötése és memória Safarira nincs.

### Fájl- és munkalapkezelés, files ág – elemzés (2026-11-29)
- Fájl átnevezése után a régi néven nem tölthető fel új fájl a dobozos (12 MiB alatti) úton: a `mediaFiles[régi név] = új név` megfeleltetés ütközésnek számít; a streamelt úton viszont igen, és akkor a régi névre hivatkozó dobozok az átnevezett fájlt mutatják.
- A Log címkekeresése (`TrackAccess` `visit`) csak a mappák főlapjait nézi, a többi lap dobozainak `#címke`-it nem.
- Lap nélküli projekt ZIP-exportja elkészül, de nem importálható (a gyökérben lap kell); a mappakártya „Elrejtés” parancsa hatástalan.
- A mappaműveletek és a feltöltés joga a mappa főlapjáé: ha a főlap zárolt (laponkénti zárolás), a nem tulajdonos szerkesztő a mappa fájljait sem kezelheti.
- Teljesítmény: a lap feloldása (`sheetPath`, minden API-kérés, a jelenlét lekérdezése is) mappabejárással és fájlonkénti időlekérdezéssel jár; a `projectSheetsLocked` laponként újra bejárja a mappát (használatkeresés, lomtár). Nagy projektnél mérendő, kell-e gyorsítótár.
* A közvetlen címen a PDF elkülönítés (sandbox CSP) nélkül nyílik meg, mert különben a böngésző nem mutatja; a PDF-be ágyazott szkript a böngésző PDF-nézőjében fut, nem a webcímen. Elfogadható-e?

### Rendszeraudit (2026-11-28)
+ A chat olvasottsági kulcsa projektenkénti lett: frissítés után egyszer olvasatlannak látszhatnak a projekt csevegésének üzenetei – szemmel nézendő, zavaró-e.
* A .web prezentáció képernyőképén a CDN-ről töltött szkript, stílus és betű nem jelenik meg (a Chromium hálózat nélkül fut, B5): elfogadható-e, vagy kell engedett-cím lista.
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

### Megtekintő (megszűnik; 2026-11-26)
* A megtekintőben az animációk SMIL-esek (Safariban ~44–48% üresjáratban), és minden betöltéskor ~122 CSP-hiba („Applying inline style violates…”): a megtekintő megszüntetésével (TODO) megoldódik; addig javítsuk-e.
- A Safaris saját görgetősáv (`attachScrollbars`) a megtekintőben nincs kipróbálva.
* Előadás: a megtekintő oldal (nincs nagyítás) nem követ.

### Főoldali .webp előnézetek (2026-11-26)
+ A rámutatás-effekt világos módban és érintőképernyőn; Safariban, hogy a többi kártya nem villan fel; a sötét módú kiemelkedés-árnyék (Chrome-képernyőképen látszik) szemre.
* Ötlet: a „További munkalapok” kártyái és a linkes dobozok képe is kaphatna `.webp` változatot (most a teljes SVG-t töltik).

### Táblázat- és CSV-szerkesztés (2026-11-24 – 2026-11-26)
+ Skálázott táblázatban valódi egérrel: kattintás, húzásos kijelölés, oszlopszélesség húzása, sor / oszlop kijelölése, nagyított vásznon is (Safari).
+ CSV illesztve (táblázatnézettel) Safariban: kattintás, dupla kattintásos szerkesztés skálázva; a CSV cellaszerkesztése, a „méretre igazítás” gomb, a 800%-os nagyítás, a zoom-kijelző helye Safariban.
+ A kurzorcsoport hosszú nyomása és jobb kattintása valódi egérrel; érintőképernyőn a hosszú nyomás.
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
* A kurzorcímke választása böngészőnként tárolódik (localStorage), nem a fiókhoz; ha fiókszintű kell, a `UserPreferences`-be tehető.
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
