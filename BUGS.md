Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### MCP: az élő próba nyitott észrevételei (2026-12-09, helyi szerver, Test / `mcp-proba`)
* `add_chart`: csak egész oszlop adható meg, sortartomány nem (a grafikon modelljében sincs), így a táblázat összesítő sora is megjelenik. Az eszköz leírása most figyelmeztet rá; kell-e sortartomány a grafikonba (szerkesztőt és rajzolót is érint)?
* `create_sheet` üres lapot nem tud létrehozni (`nodes` kötelező): kell-e?
- Elrendezés konténerekkel (`right`, `down`): a gyökérből a konténerekbe futó vonalak a konténer közepe felé tartanak, ezért más konténereken mennek át (`mcp-proba/mcp_bemutato` első változata); kézzel `to_at`-tal a konténer szélére kellett kötni őket.
- `write_table`: az oszlopszélesség nem állítható és nem igazodik a tartalomhoz, a hosszabb cellák levágva látszanak (`mcp-proba/mcp_mas_programokban`).
- Példány-doboz sorszáma (`(2)`) a doboz fölött van, a felülről érkező vonal nyílhegye rárajzolódik (`mcp-proba/rendeles_folyamata`, „Értesítés” második példánya).
- Az AI-nak menő hibák közül a közös kódból jövő magyar szövegek csak részben vannak lefordítva (`McpServer.english`): amelyik nincs a listában, magyarul megy.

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
- Az `utmutato.html` nem naprakész a sablonhoz képest (`site-mode.js` sora; `tools/generate-guide.py --check` hibát ad, `guide.mjs`), nem ettől a munkától.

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
