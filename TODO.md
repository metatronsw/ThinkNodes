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
+ Mappa feltöltése: Safariban a ráejtett mappa (`webkitGetAsEntry`) kézi próbája (WebDriverrel rendszerfájl nem ejthető rá).
+ Oldaltérkép (2026-12-02): Safariban szemmel – fájl és mappa ráejtése a vászon alatti részre és a fa egy mappájára (a kiemelés azonnal), a Feltöltés gomb fájlválasztója, a „⋯” menü „Feltöltés a mappába” pontja, a felugró menük zárása (kívülre kattintás, Esc) és felfelé nyílása, Lomtár → Végleges törlés, Projekt törlése.
+ Görgő: kijelölt doboz fölött görget, máshol nagyít – Safariban és trackpaddel szemmel (vízszintes görgetés, Markdown széles táblázata, kód- és szövegdoboz, kijelölt élő webdoboz); a Chrome-próba csak egérgörgővel, élő és CSV-dobozon ment.
+ Görgetősáv: a szöveg-, CSV-, kód- és Markdown-doboz sávja kijelöletlenül is látszik (Chrome: a macOS rejtett sávja helyett állandó sáv, Safari: saját sáv); szemmel, világos / sötét módban. Élő webdobozon kijelöletlenül is, alvó dobozon az utolsó ismert méretből – a vonal alatt (rétegben) a sáv nem fogható.
+ Elemre kötés sebessége Safariban: a .web dobozba húzott vonal (2026-12-02, első kör után a felhasználó szerint látványosan jobb, de még bizonytalan és lassú; második kör: a kiemelést a szerkesztő rajzolja, az oldal DOM-ját a választás nem írja, a vég nem ragad az elhagyott elemre) – szemmel újra.
+ Oldaltérkép, lap áthúzása Safariban: a célmappa kiemelése azonnal megjelenik-e; Alt-tal a másoló kurzor és a másolat (Chrome-ban géppel ellenőrizve).
+ Élő weboldal egy kattintásra: Safariban szemmel (kattintás / húzás szétválasztása, a keret 6 px-es sávja és a sarkok fogása interaktív dobozon, véletlen belépés zavar-e); Safari-próbaszkript nincs (a régiek 2026-12-03-án törölve).
+ Fejléc új sorrendje (Admin · felhasználó · Kijelentkezés): valódi, bejelentkezett adminnal szemmel, széles és mobil (két soros) nézetben is – mobilon az Admin marad az első sor jobb szélén.
+ Ctrl-os vonalvég: valódi lapokon, Chrome-ban és Safariban szemmel – a Ctrl a húzás végéig nyomva: élő webdobozon az elem kiemelése (a szerkesztő rajzolja) és kötése, szabad pont sima és raszterképes dobozon, másik vonal fölött csomópont; a Ctrl-t húzás közben felengedve a doboz széle. A Ctrl felengedése / újbóli lenyomása álló egérrel azonnal átvált-e (mutató ↔ szél). Nagy elemen (kártya, kép) a vég az elemen belül a mutató helyén, gombon / linken az elem közepén – valódi oldalakon jó-e a 80×40 képpontos határ. Húzás közben a vonal minden doboz fölött látszik-e. A panel „Rögzített pont” sora, leválasztás. macOS-en a Ctrl + kattintás jobb kattintásnak számít – zavarja-e a helyi menü.
+ Futási szabály: a kijelölt élő doboz pásztázás és dobozmozgatás alatt áll, vonalhúzás közben fut – Safariban szemmel; a „görgetés” itt a vászon pásztázása / nagyítása, nem az oldal görgetése.

# Oldaltérkép
+ Az éles szerveren a névátállítás (Admin → Mappa- és fájlnevek ASCII-ra) a frissítés után futtatandó; előtte mentés az adatmappáról.
- 4. lépés: a kész oldal gyorsítótára (mappa + jogkör + változásszám), a fa lapozása nagy projektnél, a főoldal (`/`) összehangolása az oldaltérképpel. Terv: `server/docs/szerver-gyorsitotar-plan.md`.

# Görgethető dobozok: szinkron, mentés, Safari-lassulás (felhasználói visszajelzés, 2026-12-05, 1.33 után)
A vonal helye a teszt.json dobozban (`test/gorgetes/weblap`, `2bb3d71719d36fb034086ad7924d34dc`) a két böngészőben már pixelpontosan egyezik – ez rendben van.
* Élő .web ablak (aktív doboz) görgetése újratöltés után: a szöveg-, kód-, Markdown-, CSV-, táblázat- és passzív .web doboz helyzete a dobozzal mentődik (2026-12-06, Chrome-ban két böngészővel ellenőrizve, `test/gorgetes/tipusok`). Az élő ablak aloldala és görgetése csak a memóriában van (`editor.js` `liveScroll`, elalváskor `localViews` + `restoreLocalView`), újratöltés után az ablak a nyitó címen, a tetején indul (2026-12-06, a kód alapján). Döntés: mentődjön-e a doboz `scroll` mezőjébe (és az aloldal is) – ekkor az élő ablak görgetése is mentést és közös frissítést indít, mint a passzív dobozé –, vagy maradjon saját, böngészőnkénti állapot (esetleg `sessionStorage`-ben, a mentés nélkül)?

# Csevegés
+ Az éles szerveren a régi, laponkénti csevegésfájlok (`.<lap>.chat.jsonl`) törlése a frissítés után (döntés: csak törlés, átemelés nélkül), pl. `find /var/lib/thinknodes/Projects -name '.*.chat.jsonl' ! -name '.chat.jsonl' -delete`.

# Fejlesztőgép és szerver
+ Kíméletes frissítés élesben: `update.sh` nyitott szerkesztőkkel (több felhasználó) – megjelenik-e az újraindulás üzenete, átmegy-e a mentés, újratöltenek-e a lapok, és a `server/thinknodes.public` a helyén van-e. Az első frissítés erre a változatra még a régi módon áll le.

# project migráció
+ A darabolt feltöltés kipróbálása valódi, több GB-os csomaggal és megszakított hálózattal (eddig tesztek és kis csomag).

# FILE KEZELÉS
Több lap egy mappában, vászontól független fájlok (files ág, minden szakasz kész 2026-11-29):
- A mappa átnevezésekor a laplinkek frissülnek; a Log `@/lap#doboz` hivatkozásai és más projektek abszolút linkjei nem íródnak át, de a régi cím az átnevezési napló szerint az újra irányít (2026-12-01), amíg ugyanilyen nevű új elem nem jön létre.
+ Safariban és Chrome-ban szemmel: a közvetlen címen megnyitott PDF, kép, videó és szövegfájl.
+ Kipróbálni a főoldalon a lap nélküli projekt mappakártyáját, az oldaltérképen az almappa kártyájának Mappa átnevezése / Mappa lomtárba parancsát, és egy 12 MiB-nál nagyobb fájl feltöltését.
+ Kipróbálni az oldaltérkép Fájlok szekciójában: feltöltés ráhúzással és 12 MiB fölötti fájllal, szkript nélkül (űrlap), mappa átnevezése / lomtárba (kártyamenü), Fájlok a vászonra (lapkártya menüje); Safariban az egész.
+ Kipróbálni a felületen: Főlap beállítása, Lap átnevezése / Projekt átnevezése, Új munkalap / Új mappa, lap törlése és visszaállítása a lomtárból.

Közös fájlok / .web / lomtár – hátralévő (2026-11-23):
- Visszavonás lomtárba tétel után: a fájl visszaáll (2026-11-24), de a többi lapon a törölt / üres dobozzá alakított dobozok nem állnak vissza. Ehhez a lomtárba tételkor fel kellene jegyezni a többi lap érintett dobozait.
- A pillangó ikon és az átnevezett fájlnév a többi lapon a következő betöltéskor frissül (a szerver olvasáskor adja); nyitott szerkesztőben azonnali frissítéshez értesítés kellene a többi lapnak.
- .web doboz két módja (2026-12-04, 1.28): aktív (`webView: "live"`, élő weboldal) és passzív (minden más: az oldal görgethető képe). Safariban géppel ellenőrizve: mód ikonok, élő → passzív váltás „Rendering…” felirattal, szeletek betöltése, a helyi menü lejátszás gombja. Hátra: csak olvasó nézőnél a kép nélküli passzív doboz (tartalékkép látszik).
- Passzív kép szeletekben (2026-12-04, 1.28): Safariban géppel ellenőrizve a függőleges és vízszintes saját sáv (helye, húzása, a doboz a helyén marad, a képelemre kötött vonal követi a görgetést, a szeletek betöltődnek) – a sáv húzása szintetikus mutatóeseménnyel ment, mert a WebDriver kattintásai a fókusz nélküli Safari-ablakban elvesztek. Hátra: export / bélyegkép csak a bal felső szeletet mutatja.
+ Passzív (kép) .web doboz Safariban szemmel: a saját sáv valódi egérrel húzva és kattintva (függőleges és vízszintes, `hosszu` / `szeles` a `mappatorles` lapon), görgő a kijelölt dobozon, Ctrl-os kötés a képre görgetés után.

# Kódszínezés (server/Sources/ThinkHighlight) és dobozon szerkesztés

- Ismert egyszerűsítések: JS-ben a `)` / `]` / `}` utáni `/` mindig osztás, az objektumkulcsok és a JSX nem kapnak külön színt; Swiftben a `/…/` reguláris kifejezés nincs felismerve; HTML-ben a `style="…"` attribútum és az eseménykezelők tartalma sima szöveg.
+ Szemmel nézendő Safariban: a szövegmező háttere és betűje szerkesztés közben, a kurzor és a görgetés nagyított vásznon, mentetlen szöveg rövid színezetlen állapota bezárás után.

# Google-bejelentkezés

+ Kipróbálás valódi Google OAuth-klienssel (Cloud Console: kliens létrehozása, visszatérési cím felvétele), helyben `http://localhost:8888`-on és élesben.

# Teljesítmény (PERF.md „Betöltés és szerver – 2026-11-25”)

* Szerver: HTTP/2 élesben, előre tömörített statikus fájlok, `usageLocked` ritkítása. (A `reconcile` változatlan lapnál már kimarad: 2026-11-28.)
- Szerver, nagy adatmappa (`Tests/Perf/make-structure.py`: 61 projekt, 1161 lap, 2610 fájl), release, 2026-12-06: főoldal 1,27 s (~75%-a a projektkártyák lapszámlálása, `childSheetCount`), nagy oldaltérkép 0,97 s (~25%-a a „nincs lapon” jelölés), lap JSON 8,7 ms (a lapfeloldáshoz nem kell gyorsítótár). 2026-12-06 este: az útvonalépítés fájlrendszer-hívásai javítva (minden oldalt gyorsít), release-ben újramérendő (`server-pages.py`). Hátra: tartós gyorsítótár (mappa + változásszám) a lapszámláláshoz és a használatkereséshez (`server/docs/szerver-gyorsitotar-plan.md`); a bélyegkép-sor böngészős ellenőrzése nagy adatmappán.

* Tervek (2026-12-06), jóváhagyás után indulhatnak (a hiba leírása a BUGS-ban):
  - A HTML-tartalom kiváltása a `foreignObject`-ből (nyugalmi kép alapból, a kijelölt doboz HTML-je külön rétegben): `server/docs/foreignobject-kivaltasa-plan.md`.
  - Export és előnézet a darab-gyorsítótárból: `server/docs/export-darabokbol-plan.md`.
  - Nagy CSV: csak a látható sorok kirajzolása: `server/docs/csv-lathato-sorok-plan.md`.
  - Liquid Glass üresjárata 25% alá (aurora ritkítása / kisebb felbontás): `server/docs/liquidglass-uresjarat-plan.md`.

# Grafikon (Public/chart.js)
* További lehetőségek: halmozott oszlop, vízszintes sáv, területdiagram, tengelycím, saját színek, sorok helyett oszlopok mint sorozatok, dátumtengely.

# Struktúra-konténer (Public/structure-boxes.js)
- Konténer húzása drága témában (húzási réteg, 2026-11-28): az indulás (~0,27 s) és az elengedés (~0,4 s) egyszeri akadása 150 dobozos konténernél (Chrome). Safariban (2026-12-06, `perf.py` `container_move`, `test/kontener`): 1. téma 44,7 fps, indulás 33 ms, elengedés 104 ms; Liquid Glass 26,3 fps, 67 / 154 ms. Terv: `server/docs/csoport-huzasa-plan.md` (a csoport már a lenyomáskor a rétegbe kerülhet).
- Két szerkesztő egyszerre szinkronizálhat (azonos eredménnyel); lehetőség: csak a forrást vagy a dobozt szerkesztő kliens szinkronizáljon (terv: `server/docs/struktura-kontener-meretezes-plan.md` 3.).
- A dobozméret becsült szövegszélességből számol (nem a szerkesztő mérőjéből): szélsőséges betűtípusnál a szöveg kilóghat vagy sok hely marad (terv: `server/docs/struktura-kontener-meretezes-plan.md` 1.).
- A konténer 4096 képpontos legnagyobb méretén túl a tartalom kilóg (nagy forrásnál); lehetőség: kisebb betű / tömörebb elrendezés (terv: `server/docs/struktura-kontener-meretezes-plan.md` 2.).
* JSON Schema megjelenítése és kétirányú szerkesztése (tanulmány, 2026-12-03: `server/docs/json-schema-plan.md`): a 8. fejezet kérdéseit el kell dönteni, utána indulhat az 1. lépés (séma → konténer, csak olvasás).

# Konténer – szöveg körbefuttatása

+ A régi `autoLayout` kulcs olvasása (`DrawingModel.swift` `FormerKey`): élesben ellenőrizni (`grep -rl autoLayout /var/lib/thinknodes/Projects`); ha nincs találat, törölhető (döntés: 2026-12-01).
- Nagy csoport (150+ doboz és 200+ vonal) húzása lassú (Safari: 14 képkocka/mp; 2026-12-06 `p300`, 23 doboz: 39 fps, a vonalak újrarajzolása 173 ms; `p1000-glass`: doboz és csoport 36 fps): olcsó témában minden kijelölt doboz és vonal képkockánként újrarajzolódik, a végpontfogantyúkkal együtt (drága témában már a húzási rétegben megy). Lehetőség: a csoport együtt mozgatása egy közös transzformációval minden témában (terv: `server/docs/csoport-huzasa-plan.md`).

# GYORS ESZKÖZÖK
* Megbeszélni a gyors eszközök elrendezési javaslatát (`server/docs/gyors-eszkozok-plan.md`, a végén a nyitott kérdések); addig a `quick-tools.json` nem változik.

# LOG (ThinkTrack)

+ Kipróbálni Safariban és élesben (release build, HTTPS, WebSocket proxy mögött).

# Markdown-motor
+ A letöltött SVG GitHub-nézetét szemmel összevetni a szerkesztővel Safariban és librsvg-vel (főoldali .webp kártya).
+ Safariban szemmel nézendő: a doboz és a .md fájl színezett, egyenközű szerkesztése (kurzor, kijelölés, görgetés).
+ Safariban szemmel nézendő: a markdown forrásnézet a vásznon (SVG-sorok, színek, szóközök megtartása).
+ Safariban szemmel nézendő: a Log forrásszerkesztője (kurzor, kijelölés, magyar ékezetes bevitel, visszavonás).
* Markdown további helyen: a nagy .md fájlok külön ablakos szerkesztője (forrásszerkesztő, színezés). Terv: `server/docs/md-kulso-szerkeszto-plan.md` – a végén két nyitott kérdés.

# .web: élő ablak, kép és memória újragondolása (terv és állás: server/docs/web-kep-ujragondolas-plan.md)
+ Safariban szemmel: visszaváltáskor nincs villanás, betűváltás, eltűnő kép.
+ Előadás élesben, két géppel: a követő ugyanazt látja-e egy valódi weboldal-csomagon (menük, lapozók, űrlapok).

# Hosszú .web doboz (2026-12-04: hosszabb oldal legfeljebb 16 000, terület legfeljebb 4096²)
+ Élesben (iPhone / iPad Safari): a hosszú .web doboz és a képe látszik-e.

# Bemutató és próbaprojektek: Test, ThinkDemo (2026-12-03; generátor: server/tools/demo)
+ A ThinkDemo és a Test lapjai szemmel, világos és sötét módban, Chrome-ban és Safariban: a Manual lapjain a nyilak a jó gombra mutatnak-e, a szövegek és a gyorsbillentyűk pontosak-e.
* További Manual-lapok: a .web oldal nézete, a `?txt` szöveges szerkesztő, a fiókoldal, az Útmutató; a Manual képei sötét módban is (a `capture-ui.mjs` most világos módban fényképez).
* Bemutató-kiegészítések: előadás-forgatókönyv a főlaphoz (sorrend, mit mondjunk), a ThinkDemo ZIP-exportja letölthető mintaként a főoldalon.
