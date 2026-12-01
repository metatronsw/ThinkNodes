Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi Google-fiók, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető
* mindenképpen megbeszélendő (döntés, igény, terv)

# Oldaltérkép
+ Az éles szerveren a névátállítás (Admin → Mappa- és fájlnevek ASCII-ra) a frissítés után futtatandó; előtte mentés az adatmappáról.
- 3. lépés (2026-12-01, kész): a fájlkezelés és a feltöltés az oldaltérkép Fájlok szekciójában, a `?list` és a `?viewer=static` átirányít, a régi mappalista kódja törölve. Maradék: a `passivePage` statikus ága és a `sheet-view.js` addig marad, amíg a megjegyzés oldala (`?note=`) használja – a megjegyzésoldal átírása után törölhető (engedéllyel).
- 4. lépés: a kész oldal gyorsítótára (mappa + jogkör + változásszám), a fa lapozása nagy projektnél, a főoldal (`/`) összehangolása az oldaltérképpel.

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
- Jelszópróba-korlát fordított proxy mögött: kapcsoló (alapból ki), amellyel a szerver az `X-Forwarded-For` fejlécet csak a helyi (127.0.0.1 / ::1) proxytól fogadja el, és abból számolja a korlátot (döntés: 2026-12-01; az, hogy élesben lesz-e proxy, még nyitott).
* A Mac (macOS 13, Swift 6.0.3) nem fordítja Linuxra: a csak Linuxon előjövő hibák (pl. hiányzó `FoundationXML` import, újabb Swift / Vapor panaszai) csak a szerveren derülnek ki. Lehetőség: Fedora 45 a Macen (podman / UTM), vagy a Mac frissítése.
* A `daemon.sh` csere előtt indítsa-e el az új binárist egy másik porton, és csak válasz esetén cserélje az élőt (a fordítás sikere nem jelenti, hogy működik is).
* A szerver nem futtathat JS-t, de az `install.sh` még telepíti a `chromium-headless`-t, a `daemon.sh` beállítja a `THINKNODES_CHROMIUM`-ot, a `WebPresentation.swift` Chromium-kódja pedig megmaradt. A `web-live` ágon (2026-12-01) a szerver már nem indít böngészőt (az előnézetet a kliens készíti; `THINKNODES_CHROMIUM_PREVIEW=1` kapcsolja vissza); a kód és a telepítés törlése külön döntés.

# project migráció
+ A darabolt feltöltés kipróbálása valódi, több GB-os csomaggal és megszakított hálózattal (eddig tesztek és kis csomag).
- A `.web` ZIP (100 MiB) és a `.thnode` (12 MiB) feltöltése továbbra is egyben megy; darabolt (folytatható) feltöltésre átállítható, mint a csomagé.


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
- Új rajzoló (2026-12-01 óta az alap): a régi („svg”) rajzoló törlése engedélyezett. A `Tests/Editor/gestures.mjs` már az új rajzolóval fut (2026-12-01). Hátra: a `chrome-parity.mjs` / `safari-dom.py` összevető eszközök sorsának eldöntése (a régi nélkül nincs mivel összevetni), a BUGS.md Safari-eltérésének kivizsgálása, majd a régi rajzoló kódjának és kapcsolóinak (`layer`, `rest`, `shield`, `grid: "separate"` … a PERF.md táblájában) kivezetése.
- Chromium: akkor törölhető (kód + `install.sh` / `daemon.sh`), ha a külső weboldalak (URL-link) előnézeti képe is megoldható a kliensről, mint a .web-é (felhasználói feltétel, 2026-12-01). Megjegyzés: a külső oldal más origin, a böngészőből nem sorosítható úgy, mint a saját .web – ez külön vizsgálat.
- .web élő ablak a dobozban (`server/docs/web-elo-ablak-plan.md`): a `web-live` ágon a terv 1–12. fázisa elkészült (állapot és eltérések: a terv 8/b. pontja); nyitott kérdések a `BUGS.md` „Élő weboldal a vásznon” szakaszában. Hátra: az új rajzoló alapértelmezése (döntés), beolvasztás a `main`-be.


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
- Szerver, nagy adatmappa (`Tests/Perf/make-structure.py`: 61 projekt, 1161 lap, 2610 fájl): tájékoztató próbán (debug build) a főoldal ~7 s, a nagy projekt oldaltérképe ~6,5 s. Hátra: hiteles mérés (release build, előtte szólni), majd a maradék költség felderítése – a projektkártyánkénti `lastEdited` mappabejárás, a jog- és beállításolvasás (`context`) lapozásonként, a főlapok beolvasása, az oldaltérképen a lapokon használt fájlok keresése (minden lap beolvasása); gyorsítótár (mappa + változásszám).
- Kliens: `modulepreload` a modulláncokhoz (oldaltérkép, szerkesztő).
- Mérés: a táblázatszerkesztő görgetése az új fejlécsávokkal (Safari, `perf.py --only table`); a `perf.py` `tabla` lapos futása javítandó (a keresett `n00005` doboz nincs meg).

# Grafikon (Public/chart.js)
- Az „egy grafikon – egy táblázat” szabályt csak a szerkesztő tartja be; a szerver több adatvonalnál az utolsót veszi forrásnak (kézzel írt vagy importált lapnál fordulhat elő).
* További lehetőségek: halmozott oszlop, vízszintes sáv, területdiagram, tengelycím, saját színek, sorok helyett oszlopok mint sorozatok, dátumtengely.
- A grafikon buboréksúgója a böngésző saját `<title>` súgója; a szerkesztő közös buboréksúgójára (tooltip.js) érdemes átállni.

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
* A megtekintő megszűnik: a csak olvasható szerkesztő elkészült (2026-12-01); hiányzik még belőle az exportok menüje, a napló, és a bejelentkezett olvasó kijelölése nem látszik a többieknek. Utána a viewer.js, a passivePage és a megtekintő-specifikus szerveroldali rajzolás törölhető. Megbeszélendő a sorrend és a terjedelem.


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
- Dobozcímkék szerkesztése most `prompt()` ablakban: saját, kényelmesebb mező (javaslatokkal a projekt címkéiből).
- Új bejegyzésnél és hozzászólásnál `@` / `#` / `@/` gépelésekor javaslatlista (tagok, csoportok, címkék, lapok).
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
