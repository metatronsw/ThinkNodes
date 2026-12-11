Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### Derékszögű vonal, vonalvezetés, dobozrendezés (2026-12-11, `route` ág)
+ Híd a kereszteződésnél: szemmel nincs megnézve a szerkesztőben (ív alakja vastag / animált / szaggatott vonalon, LowPerformance váltás, visszavonás).
+ Szemmel nincs megnézve a szerkesztőben: derékszögű vonal rajzolása és típusváltás, újravezetés doboz / vonalvég elengedésekor, húzás közbeni ideiglenes alak, visszavonás egy lépésben, „Újravezetés”, „Automatikus vezetés”.
+ Szemmel nincs megnézve: „Dobozok rendezése” a vászon menüjéből, csoportos kijelölésen és konténeren (új ikonok a gyors eszközökben), „Vonalak összefogása” és az elágazási pont.
+ Szemmel nincs megnézve: a fordított feliratkapcsoló és az új ikon, a vonalban álló felirat helye (rövid és derékszögű vonalon), a csomópont megfoghatósága távoli nézetben, a vonaltípusok új sorrendje.
- Böngészőben nincs kipróbálva a `/api/route-lines` és a `/api/arrange` végpont a szerkesztőből (csak egységtesztek és a szerkesztő Node-tesztjei futottak).
- Nincs mérve: a húzás indulási késése és a pásztázás a változások után (`chrome-dragdelay.mjs`); az útkereső ideje release buildben.

### Szerkesztő: üzenetsáv, csomópont, formák (2026-12-10)
+ Szemmel nincs megnézve: az üzenetsáv helye (középen, a gombsor fölött a gombok és a vászon széle közti réssel; kis és összehúzott ablakban is), és hogy a kapcsolat megszakadása csak itt jelenik meg.
+ Szemmel nincs megnézve: csomópont 5 / 10 / 20 méretben (a vonal rés nélkül fut be, a nyílhegy 2 egységre áll meg), a ±90° fölött megforduló és az automatikus címke, a címke a vonalak és dobozok fölött.
+ Szemmel nincs megnézve: a formaválasztó (új sorrend, négy új forma, választás után nem olvad össze a két ikon), a kisebb levágott sarok, az egyforma szövegmargó.
+ Szemmel nincs megnézve: Safariban a csomópont és a címkéje most a vonalak és dobozok fölött van-e (szerkesztőben és szerveres képen).
+ Szemmel nincs megnézve: a vonalfelirat három módja (fölötte, a vonalban, vízszintesen), a többsoros tördelés, a Shift+Enter a felirat szerkesztésekor, a szerkesztőmező helye többsoros feliratnál.
+ Szemmel nincs megnézve: a nyíl és a szár közti rés eltűnt-e (Safari, Chrome), a kerek vonalvég, a hullámos / zigzag vonal egyenes vége, az új szövegmargó (10 / 12).
- A csomópont fogója távoli nézetben nagyobb lett (CSS); hogy a gyakorlatban a vonalvég helyett valóban a csomópontot fogja-e meg, böngészős próba nem volt.

### MCP: ellenőrzés és rendezés a dobozon kívüli szöveggel (2026-12-11)
- Az előnézetes (linkes) doboz alatti megjegyzés (`text_is: comment`) helyét a rajzoló `outsideTextBoxes` csak sima dobozra adja: ha a rajzon az előnézetes doboz alatt is van szöveg, az ellenőrzés és a rendezés még nem számol vele.
- A konténer saját neve a rendezésben helyet kap, de a konténer fejlécének szövegével együtt valódi AI-menetben nem próbáltuk ki (`test/` alatti próbalapon).

### MCP: másik menet hibalistája (2026-12-10, `test/mcp-proba-2`)
+ A rögzített tartalmú konténer üzenete (húzás és méretezés közben) szemmel nincs megnézve a szerkesztőben.
+ A vonalfelirat új mérete (felső korlát: 22 px, vastag vonalon 40 px; a pontozott vonal nem duplázza) szemmel nincs megnézve a szerkesztőben.

### Szöveg- és kódfájl doboz: kijelöléskor ugrik a szöveg (2026-12-09)
- `test/gorgetes` lap, `teszt.json` / `.css` / `.txt` doboz: szerkesztő módba lépéskor (kijelölés) a szöveg még mindig kb. 1 képpontot ugrik a nyugalmi (szerveres) képhez képest. A betűtípus, a sormagasság és a sortörés már egyezik (lásd DONE.md); a maradék eltérés oka nincs meg, a vizsgálat félbemaradt (a három doboztípus végigmérése Safariban és Chrome-ban nem készült el).

### Szerveres .web-raszterezés (HeadlessChrome, 2026-12-09)
+ Szemmel nincs megnézve: a szerveres kép hűsége a dobozban az élő oldalhoz képest (Safari / Chrome); a próbák (`Tests/Perf/chrome-server-raster.mjs`, `safari-server-raster.py`) csak a működést ellenőrzik.
+ A Fedora szerveren nincs kipróbálva: `install.sh` (chromium-headless, betűk), a Chrome homokozója a systemd-szolgáltatásban (NoNewPrivileges); ha nem indul, az Admin panel „Utolsó hibák” sora mutatja az okot (tartalék: `THINKNODES_CHROMIUM_NO_SANDBOX=1`).
- A renderelő hálózati korlátja (csak a saját szerver) helyben, curl-lel nem volt ellenőrizve külső címre mutató oldallal.

### Élő .web doboz: kicsinyítés, bélyegkép, vonal, mozgatás (2026-12-09)
+ Safariban szemmel: Passive dobozon a zoom közbeni kép (látható rész, JPEG) és a szeletek váltása nem látszik-e ugrásnak; nagy ráközelítésnél a kép a mozdulat végéig életlenebb.
+ Safariban szemmel: élő G9 doboz zoom közben – a szerveres pillanatkép árnyékai rendben vannak-e (a régi, böngészős képet a szerkesztő a lap megnyitása után néhány mp-en belül cseréli; kikapcsolt szerveres raszterezésnél a böngészős kép marad, csúnyább árnyékokkal).
+ Szemmel, minden megjelenési témában (világos, sötét, terminál): az üzenetsáv sárga / piros színe és olvashatósága; géppel csak a sötét téma lett ellenőrizve.
+ Szemmel: kijelölt passzív .web dobozon görgetve előjön-e még a vászon kicsinyítése (a két valószínű ok javítva – ferde görgő, nem a kép a cél –, de a felhasználónál látott eset közvetlenül nem lett reprodukálva), és a passzív zoom lassú-e még valahol (melyik lap, hány doboz).
- Az üzenetek besorolása: piros csak megszakadt kapcsolatnál és szerverhibára utaló szövegnél (minta alapján), minden más hiba sárga – a 70+ üzenet egyenkénti átnézése nem történt meg.
- A Safari működési próba (scratch `func.py`) közvetlenül a szerver újraindítása után egyszer elakadt az első lépésnél (az élő ablak 30 mp alatt nem lett kész), újrafuttatva 20/20 – ha ismétlődik, vizsgálandó.
- A `chrome-dragdelay.mjs` alap mérőlapja (`p300`) nincs meg a helyi adatok között; a mérés a `test/webteszt/webteszt` lapon futott.
+ Safariban szemmel: kicsinyítés / nagyítás közben az élő doboz képre vált – nem villan-e (eltérő görgetés, aloldal, animált oldal), és a mozdulat után azonnal visszajön-e az élő oldal (WebTeszt lap, G9 doboz).
- Böngészőben nincs kipróbálva: a vonal vége nagy oldalelemen a mutató alatt marad-e (élő és kép mód, Safari), és mozgatáskor a kijelölés kerete együtt mozog-e (Safari, Chrome, más felhasználó mozgatásakor is).
- A görgetett / aloldalon álló élő ablakról Safariban tétlen pillanatban helyi kép készül (kicsinyítéshez); nagy oldalon ez a főszálon ~0,5–1 mp – mérendő, nem akaszt-e (`refreshLocalView`).
* Kicsinyítés közben az élő doboz helyén a pillanatkép „egyszerűsített” (a szerkesztő rajzolja újra az oldalt: elmosás, szűrők, egyes betűk elvesznek). Az élő oldal a lassító hatások ideiglenes kikapcsolásával nem lett gyorsabb (PERF.md, 2026-12-09); ha a kép hűsége zavar, a kép készítését (web-snapshot.js) kellene javítani – döntés kell.
- Böngészőben nincs ellenőrizve: az oldaltérkép rövidebb (fél mp-es) első frissítése nem okoz-e sok újralekérést mások szerkesztése közben (`Tests/Perf/chrome-sitemap-throttle.mjs`, 75 mp).
* Kicsinyítéskor az interaktív (éppen használt) élő ablak továbbra is élőben látszik (lassú marad saját rétegű oldalon): képre váltson-e ilyenkor is?

### Oldaltérkép és Admin javításai (2026-12-08)
- Böngészőben nincs kipróbálva (csak egységteszt és a HTML ellenőrzése): a Files blokkok, a Szerkesztők gomb igazítása, a lábléc az ablak alján (minden lapon), a „⋯” felugró rétegezése, az Admin Felhasználók táblázata széles és keskeny panelen, a bélyegképek megtartása élő frissítéskor.
- Böngészőben nincs kipróbálva a helyben igazító frissítés (page-updates.js `morph`) a csevegésben, a Log és a Szerkesztők szekcióban: új üzenet / ticket csak a saját kártyáját hozza-e, a félig megírt üzenet és a csevegés görgetése megmarad-e, küldés után kiürül-e a mező, a Chat oldal „Logba” kijelölősávja megmarad-e; a Log oldalon a sorok nem villannak-e élő frissítéskor (széles és keskeny nézetben).
- Böngészőben nincs kipróbálva: a kártyacím rámutatásos címkéje (hosszú cím, sötét mód), a sötét mód villanásmentes betöltése (nagy lap, Safari), a jobb kattintásos helyi menü (elhelyezés a képernyő szélén, billentyűzet, görgetés).
+ Helyi menü érintéssel (hosszú nyomás, kb. fél másodperc): valódi iPaden / iPhone-on és Androidon kipróbálandó – megnyílik-e, nem jön-e elő a böngésző saját link-előugrója, görgetésnél nem nyílik-e meg, és a felengedés nem nyitja-e meg a linket.
* A bélyegkép (`/api/thumbnail`) `no-cache`: a címe nem tartalmazza a megjelenítési módot (világos / sötét), ezért nem tárolható hosszabban; ha a mód a címbe kerülne, a kártyák első kirajzolása is gyorsabb lehetne (`max-age`).

### JSON Schema kétirányú szerkesztése (`json` ág, 2026-12-08)
+ Böngészőben nincs kipróbálva (csak egységtesztekkel és véletlen próbával): doboz átnevezése, típus átírása, `?`, új / törölt / áthúzott doboz, enum-érték, a hibajelzés megjelenése és eltűnése az „Újragenerálás” gombon, a feliratos nyilak olvashatósága.
+ Safariban: a számok forrásbeli alakja (`1.0`, `1e3`) a visszaíráskor a `JSON.parse` forrásszöveg-hozzáférésétől függ (mint a sima JSON-konténernél).
- Két szerkesztő egyszerre: a séma visszaírása ugyanazt a szinkron-utat járja, mint a sima JSON; közös szerkesztésben nincs külön próbálva.
* Egy szinkronon belül átnevezett és áttípusozott doboz törlésnek + új tulajdonságnak számít (a nem ábrázolt kulcsai elvesznek).


### A rajzoló (2026-11-29 – 2026-12-01; a régi rajzoló 2026-12-01-én törölve, egyetlen rajzoló van)

### Fájl- és munkalapkezelés – használati logika és felhasználói élmény (2026-11-29)
Elméleti hibák (a működés logikájából adódnak):

Használati logika, érthetőség:
- A `packageNavigationPageAndPictures` teszt (ProjectPackageTests.swift) az 1.62-es main-en elbukik: „Érvénytelen munkalapútvonal.” (2026-12-11; a navigációs ZIP munkamenetéből, nem a vonalvezetésből).
- Az `unreadMentionCountFeedsTheHeaderBadge` teszt (AccountTests.swift) terhelt gépen néha elbukik (1 mp-es várakozási korlát); külön futtatva átmegy (2026-12-11).
+ Böngészőben nincs kipróbálva: a „Dobozok rendezése…” jelzés és megszakítása; Safariban a vezetés jelzése és a közös törzs (Chrome-ban rendben, 2026-12-11).
- Debug buildben a 300 szórt dobozos / 400 vonalas próbalap (`test/nagy-lap/szort`) teljes újravezetése nem fér bele a 20 mp-es korlátba (107 vonal kimarad); release-ben mérni kell (a mérőprogram szerint ~1 mp) (2026-12-11).
- `editedSheetThumbnailIsMadeAfterThePause` (PreviewThumbnailTests.swift:105) a teljes méretű teljesítménytesztekkel együtt futtatva (`test.sh routing render mcp`) elbukik: a háttérben készülő bélyegkép 20 mp alatt nem jut szóhoz; önmagában és a `render` témában átmegy (2026-12-11).
