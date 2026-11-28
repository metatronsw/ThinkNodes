Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### Rendszeraudit (2026-11-28)
- Böngészőben nincs kipróbálva: a filctoll vonásszám-korlátja (64 / küldő) és a félbemaradt vonások törlése, a keresési előzmény törlése kijelentkezéskor, az adminűrlap védelme másik admin változtatásakor, a chat olvasottsága fiókonként, a 429-es üzenet a bejelentkezésnél (Chrome-ban csak füstpróba volt).
+ A chat régi, fiók nélküli olvasottsági kulcsa elveszik: frissítés után egyszer olvasatlannak látszhatnak a régi üzenetek – szemmel nézendő, zavaró-e.
* A .web prezentáció képernyőképén a CDN-ről töltött szkript, stílus és betű nem jelenik meg (a Chromium hálózat nélkül fut, B5): elfogadható-e, vagy kell engedett-cím lista.
* A jelszópróba-korlát a kapcsolat címét használja: fordított proxy mögött minden kérés a proxy címéről jönne (közös keret). Lesz-e proxy élesben? Ha igen: ott korlátozni, vagy megbízható `X-Forwarded-For` kezelés.
+ Élesben (Linux, systemd) egyik audit-javítás sincs kipróbálva.

### JS-tesztek (2026-11-28)
- A `gestures.mjs` a doboz szövegének átírását nem próbálja (a dobozon szerkesztő – `renderTextEditor` – a hamis DOM-ban nem vezérelhető); valódi Chrome-ban (CDP) pótolható.

### Log / ThinkTrack (2026-11-28)
- Chrome-ban nincs megnézve: a Log oldal nyilvános projekt olvasójaként (K1), a 429-es hibaüzenet megjelenése, a WebSocket újracsatlakozása fiókváltozás és kijelentkezés után (K4).
- Az `@név` említést a szerver minden érvényes névre elfogadja (a „neked szól” számlálóba beszámít), a felület viszont csak a projekt tagjait és a csoportokat emeli ki; nem tag említése így kiemelés nélkül számít.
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
- A megtekintőben és az exportban az összecsukás csak Swift-tesztben ellenőrizve; böngészőben is megnézendő.
- A kézi méretét tartó nagyobb konténer és az egyetlen belső konténer kitöltése csak egységtesztben ellenőrizve, böngészőben nem.
- JSON-számok forrásbeli alakja (39.10, nagy egész) a `JSON.parse` forrásszöveg-hozzáférésével marad meg: Chrome-ban és Node-ban igen, Safariban nincs kipróbálva (ha nincs, 39.10 → 39.1).
- Húzás közben a csoporthoz kötött vonalak a csoport dobozai alatt futnak.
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
- Nem volt a mérőlapon: linkes doboz, munkalaplink, egyéb (ZIP) fájl, weboldal gyors eszközei; csoportos kijelölésnél a betűméret mezőgomb.
- Ahol egy feliratos gombnak nincs saját ikonja (pl. táblázat egyes gombjai), az alapértelmezett fájl-ikon látszik, több gomb egyforma lehet.
* Háttér nélküli gombok tarka tartalom fölött nehezebben olvashatók.
+ A lenyíló lista zárása (kívül kattintás, Esc) Safariban kézzel nézendő.

### Fejléc- és eszköztárgombok (2026-11-27)
+ A tömör gombok szemmel nézendők a többi témában (Blueprint, NeonGlow, WhiteBoard, Minimalist), világos és sötét módban.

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
- A megtekintőben (passive-frame) a filc és a lézer rajzolása nincs kipróbálva (rajzmódban a passive-frame saját kattintásai nem érhetők el).
- A lézer fogadó oldali (ütemezett) csóvája két böngészővel nincs kipróbálva; Safariban nincs mérve.
- A jelenlévők egérmutatói ([data-mouse-layer]) még a vászon-SVG-ben vannak, ugyanazzal a festési költséggel (a lézer már canvason).
+ Zoom és lézer / megosztott egérmutató Safariban valódi görgővel és trackpaddel, két böngészővel (a fogadó oldalon a mutató helye).
* A többieknél a lézer halványuló vonala Esc-re nem törlődik azonnal, hanem 2,2 mp alatt elfogy.
* A filc vonalképe a lézertől eltér (lágy szegély + mag, lekerekített végek); ha azonos kell, a `tools.marker.layers` / `taper` állítandó.
* Bekapcsolt lézerrel a dobozok rámutatási kurzora (pointer, copy stb.) helyett is a pálca látszik.

### Szerver Fedora 45-ön (2026-11-27)
* A szerver Swift 6.3.3-mal fut, a fejlesztőgép 6.0.3-mal: a két fordító eltérhet. Átálljon-e a Mac is 6.3.3-ra?
+ Az új Fedora-telepítés teljes folyamata (`git clone` → `install.sh` → `daemon.sh`) tiszta gépen nincs végigpróbálva.
- Újraindításkor `Could not stop HTTP server: Abort.500: Server stop took too long` (a leállás ~10 mp-ig vár, valószínűleg a nyitott hosszú lekérdezések miatt): leálláskor a hosszú lekérdezéseket le lehetne zárni.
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

### Üresjárati terhelés és akadások (2026-11-26; server/docs/PERF.md „Üresjárat”)
* A Liquid Glass lapon 9 futó animációval Chrome ~17–21%, Safari ~25% + 5% WindowServer: ha sok, kevesebb lépés/mp vagy csak a látható animációk.
- Egy mérésnél (Chrome, meleg kör) 1,4 és 1,6 mp-es fagyás volt, nem reprodukálható: megfigyelendő.
+ Firefox nincs a gépen: a CSS-animációk (offset-path a futó pöttyön) ott nincsenek kipróbálva.
+ Szemmel nézendő Chrome-ban és Safariban: a LowPerformance mód, a dobozanimációk látványa a letöltött SVG-hez mérten, a kúpos vastag vonal lüktetése.
* A mérőeszközök a `Public/`-ban is hagytak fájlt (`bench-idle.js`, `bench-anim.svg`, `bench-dot.html`), élesben is kiszolgálódnak: törlés / áthelyezés.

### Megtekintő (megszűnik; 2026-11-26)
* A megtekintőben az animációk SMIL-esek (Safariban ~44–48% üresjáratban), és minden betöltéskor ~122 CSP-hiba („Applying inline style violates…”): a megtekintő megszüntetésével (TODO) megoldódik; addig javítsuk-e.
- A Safaris saját görgetősáv (`attachScrollbars`) a megtekintőben nincs kipróbálva.
* Előadás: a megtekintő oldal (nincs nagyítás) nem követ.

### Főoldali .webp előnézetek (2026-11-26)
+ A rámutatás-effekt világos módban és érintőképernyőn; Safariban, hogy a többi kártya nem villan fel.
- A sötét módú, megerősített kiemelkedés-árnyék képernyőképen nincs megnézve.
* Ötlet: a „További munkalapok” kártyái és a linkes dobozok képe is kaphatna `.webp` változatot (most a teljes SVG-t töltik).

### Táblázat- és CSV-szerkesztés (2026-11-24 – 2026-11-26)
+ Skálázott táblázatban valódi egérrel: kattintás, húzásos kijelölés, oszlopszélesség húzása, sor / oszlop kijelölése, nagyított vásznon is (Safari).
+ CSV illesztve (táblázatnézettel) Safariban: kattintás, dupla kattintásos szerkesztés skálázva; a CSV cellaszerkesztése, a „méretre igazítás” gomb, a 800%-os nagyítás, a zoom-kijelző helye Safariban.
+ A kurzorcsoport hosszú nyomása és jobb kattintása valódi egérrel; érintőképernyőn a hosszú nyomás.
* Skálázott szerkesztésnél a fejlécsávok és a képletsor is kicsinyül, és a doboz belső margóján állnak; nagy kicsinyítésnél a képletsor nehezen olvasható.
* „Tartalom a dobozhoz”: 200 sornál hosszabb táblázatnál és CSV-nél az olvasó nézet az első 200 sort skálázza, a szerkesztő az összeset.
- A táblázatszerkesztő fejlécsávjai Chromiumban, CSV-szerkesztésnél, egyedi sormagasságnál és a „méretre igazítás” gombbal még nézendők; a görgetés sebessége az új szerkezettel nincs mérve.
- Ha a megnyitott cella a rács legfelső sorába esne, a fejlécsáv alá kerülhet.
- Közös görgetés: cellaszerkesztés közben a rács görgetési értéke változatlanul megy át az olvasó nézetekbe; a fejlécsor és a belső térköz miatt a többieknél néhány képponttal (CSV-nél többel) máshol állhat a tartalom.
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
- A sötét palettaszínek (pl. `#027864`, `#6550b9`) neve sötét módban a jelenlévők között halványabban olvasható.

### Olvasható szövegszín a dobozon (2026-11-26)
+ Safariban, a többi témában és palettán szemmel nézendő.
- A felületet a kitöltés és a vászon színéből számolja: konténerbe tett, átlátszó kitöltésű dobozon (Liquid Glass, áttetsző mód) a konténer színe nem számít, és a vászon textúrája / háttérfényei sem.
* Csak a sima doboz szövegére hat; az üres és szabad háttérmódú doboz, a fájldobozok, a vonalcímkék és a megjegyzés szövege változatlan.

### Teljesítmény: nagyítás, éles kirajzolás (2026-11-24)
- A nagyítás végén 80–190 ms-os képkocka és a táblázatszerkesztés görgetése (~50 fps) nem javult eleget (server/docs/PERF.md „Ami nem javult vagy nyitva maradt”); a `contain: strict` Safariban a foreignObject kattinthatóságát rontotta.
- 100% fölött a nyugalmi réteg megszűnik (`restLayer`): Safariban mérendő a pásztázás / nagyítás indulásakor a megakadás (40–70 ms lehet).
+ 100% fölött a táblázat / CSV / szövegfájl élessége Safariban szemmel.

### Szűkített d3-csomag, külön ablakos szerkesztő (2026-11-25)
+ A pásztázás, az érintéses nagyítás és a „Mind” gomb szemmel nézendő (az automatizált húzás egyik d3-csomaggal sem mozdította a nézetet a vezérelt Safariban).
+ A külön ablakos szövegszerkesztő és a csomag-párbeszéd (folyamatjelző, „Folytatás” gomb) kinézete szemmel nézendő.
