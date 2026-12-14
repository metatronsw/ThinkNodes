Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### Fiókom, avatar, Admin Projekt engedélyek (2026-12-14)
+ Valódi Google-fiókkal nincs kipróbálva: az összekötés és a belépés után a profilkép magától lesz az avatar (új felhasználónál is); jelszavas belépésnél a tárolt képcímmel frissül.
- Böngészőben nincs megnézve (a fejléc kivételével, az Chrome-ban rendben): a Profilom ablak (három rész alcímmel, hosszú tartalomnál görgethető), a számlálógombok (tiltott állapot nullánál), a megosztott mutató avatarjának új helye, és a keret nélküli Google-fotó a felhasználók sorában (valódi fotóval; az Admin oldal elrendezése Chrome-ban rendben).
- A fejléc jelvénye a többi nyitott lapon csak újratöltéskor frissül az Admin oldal megnyitása után (élő frissítés nincs).

### Közös munka a távoli szerveren belassul, beakad (2026-12-12)
+ Több felhasználónál az éles szerveren a kijelölés és a helyi menü nem reagál, a munkamenet megbízhatatlan; egyedül, helyben nem jön elő. Nincs reprodukálva és nincs mérve.
- Gyanú (kódolvasás alapján): zárlánc. A `Collaboration.lock` minden szobára egy; a `presence` / `update` alatta tölti, illetve írja a lapot a `store.lock` alatt, a WebSocket-üzenetek (kurzor, mozgás, lézer) pedig ugyanezt a zárat a NIO eseményszálon veszik fel, így egy lassú mentés vagy mappabejárás minden kapcsolatot megállíthat.
- Gyanú: a kliensen a kijelölés (`selectNode`) és a mentés egy sorban vár (`enqueue`), a `fetch`-nek nincs időkorlátja. Egyetlen elakadt kérés minden későbbi kijelölést és a dobozon nyíló helyi menüt (`openQuickTools` → `selectNode`) is megállítja.
- Gyanú: minden szobaváltozás (`room.changed`) minden résztvevő hosszú lekérdezését felébreszti, és mindegyik újra betölti és összeveti a teljes lapot. A szálkészlet a Vapor alapértéke (magszám), kis VPS-en ez kevés.
* A javítás iránya a módosításalapú szinkron (`server/docs/szinkron-modositasok-plan.md`; a 4. fázis óta a mentés nem ír teljes fájlt a közös zár alatt, a zár maga még egy). A hiba oka ettől még nincs bizonyítva: helyi terheléses reprodukció (0. fázis) vagy szerveres lassúságnapló kell hozzá.
- 2026-12-13: a `server` ágon elkészült a módosításalapú szinkron, a laponkénti zár és a gépelés élő kerete (helyben mérve: egy terhelt lap már nem lassítja a többit); az éles szerveren még nincs kipróbálva (Fedora-próba később, engedéllyel).
- 2026-12-13: a másodlagos Fedora szerveren (thinknodes.nete.hu, 1.78) virtuális résztvevőkkel valódi hálózaton lefutott: 10 résztvevő az 1000 dobozos lapon, kijelölés átlag 73–96 ms, mentés 105–133 ms, minden futás konvergált, 412 és elutasítás nélkül (`server/docs/szinkron-meresek-plan.md`). Valódi böngészőkkel, több emberrel még nincs megerősítve (TODO.md `+`).
- 2026-12-13 (`server` ág, nincs kitelepítve): a próbában látott kiugró zárvárakozás (638 ms) a helyi újrajátszás szerint a lapok újraindulás utáni első beolvasása a közös zár alatt (nem egy doboz mozgatása); javítva: a beolvasás a záron kívül megy, a szerver indulás után előmelegíti a lapokat, `THINKNODES_LOCK_LOG=<ms>` naplózza a hosszú zártartást. A Fedorán az új kóddal még igazolandó.
- 2026-12-13 (Fedora, 1.80, zárnapló): a beolvasás már nem tartja a zárat (1,8 ms), a mentés legnagyobb ideje 998 → 346–386 ms. A megmaradt kiugrások oka az előnézet készítése (`previewStep`) a közös zár alatt: 268 és 502 ms, közben minden kérés vár (legfeljebb 455 ms-ot). Javítva (1.81): a rajzolás a záron kívül fut; a Fedorán zárnaplóval igazolva (`previewStep` eltűnt a naplóból, a leghosszabb várakozás 455 → 153 ms). Maradt: a résztvevők egyidejű kilépésekor 50–153 ms-os várakozások. Oka (helyben kivizsgálva): kérésenként a mappák listázása a zár alatt, és kilépéskor a hosszú lekérdezések ébredési hulláma; a listázás javítva (tartós mappalisták), a Fedorán még nincs kint.

### Időzítésre érzékeny Swift-tesztek a teljes körben (2026-12-13)
- A teljes `./test.sh --swift` körben, terhelt gépen a `shutdownReleasesLongPolls` (1 mp-es korlát) egyszer 1,65 mp-et mért, a `idleHoldsCanBeTakenAndDisconnectedPeersLeave` pedig a tartalékok növelése előtt többször elcsúszott; külön futtatva mindkettő rendben. A korlátok terheléstől függetlenné teendők.
- Összeomlás a teljes lapírás közben a lap mellett hagyhat egy `.<lap>.thnode.write-…` ideiglenes fájlt (rejtett, a lapot nem érinti); a napló helyreállításánál takarítandó.

### Időzítésfüggő tesztek terhelés alatt (2026-12-12)
- A `shutdownReleasesLongPolls` (1 mp-es korlát) és az `idleHoldsCanBeTakenAndDisconnectedPeersLeave` (1,5 mp-es foglalási idő) a teljes készlet párhuzamos futásakor néha elbukik (a lépések között több idő telik el, mint a korlát), önállóan átmegy. Bővebb időkeret vagy közvetlenül indított szál kell (mint az `agentSeesAndRequestsSelections`-ben).

### MCP: kijelölés átvétele az AI ügynöktől (2026-12-12)
- Böngészőben nincs kipróbálva: a három üzenet a szerkesztő alján (saját AI átvette; más AI-ja el akarta venni – 10 mp-ig; tétlenség utáni átvétel AI-tól), és hogy átvételkor a fogás, a szövegszerkesztés és a kijelölés rendben megszűnik, a félbehagyott gépelés pedig elvész (szövegdobozon és szövegfájl-dobozon is). Szerveroldalon egységteszt ellenőrzi.

### Circuit vonal, vezetés és rendezés a böngészőben (2026-12-12)
+ A Circuit vonal szemmel (Chrome, Safari): ferdítés, kapuk, közös törzs, húzás közbeni alak, visszavonás; az új Circuit ikon a vonaltípus-sor végén. Géppel ellenőrizve (2026-12-12, Chrome, `test/circuit/atvaltas`, `test/circuit/torzs`): megnyitáskor a derékszögű vonalak Circuit-té válnak és újravezetődnek, csak 0° / 60° / 90° / 120°-os szakaszok, 30° és 60°-os fordulások (derékszög nincs), a `cuts` mentődik, nincs hiba; a szerveres rajz egyezése a közös fixture-rel (wires.json).
- Feliratos vonal szűk folyosóban (két doboz között): a szomszéd vonalak a felirattal sem kerülnek távolabb (a rögzített nagy lapon a feliratos szakaszok ~⅓-ánál marad túl közeli szomszéd, felirat nélkül ~⅔).
* A szerveres (MCP) rendezés a vonalfeliratot nem veszi figyelembe (csak a böngészős); kell-e a Swift-oldalon is?
- Nincs mérve böngészőben: a háttérszálas vezetés és rendezés ideje nagy lapon, és hogy a fagyás megszűnt-e; a húzás indulási késése a változás után (`chrome-dragdelay.mjs`). Node-ban mérve (2026-12-12, `Tests/Perf/node-circuit.mjs`): 1600 doboz / 2624 Circuit vonal vezetése 0,7 s, ferdítése 0,2 s.
- A vezetés idejének nagyobbik része az A* keresés (`search`, route-core.js); a Swift-egyezés 2026-12-12-én megszűnt, így önállóan gyorsítható.
+ Oldalközép és rövid törzs szemmel (`test/circuit/oldalkozep`, nagy lapon is): géppel ellenőrizve Chrome-ban (egy pontban futnak be az ágak, egy nyíl, derékszög nincs, hiba nincs).
+ Vizuális lapok szemmel (`test/vizualis`, 9 lap): a `chrome-vizualis.mjs` géppel hibátlannak találja (2026-12-12); a sűrű nagy lap és a konténerek közti vonalak olvashatóságát csak szemmel lehet megítélni.
- Rövid törzs, kétszintű keresztezés: ha két ág a törzs előtti és az azt megelőző szakaszán is egymás mellett fut, és csak a kettő együttes cseréje oldaná fel (nagy lap: e131 és e134), az ágak keresztezik egymást; a csere most szakaszonként, egyesével történik.
- Rövid törzs, L alakú ág: az egyetlen sarkú ág sarka a forrásdobozhoz kötött, ha a 60°-os ferde nem ér el a 100-as törzs elejéig, hosszabb törzzsel fut be (nagy lap: e107, 117 px); az útkereső adhatna neki egy kitérőt.
- Azonos irányba induló ágak közös ferde szakasza: a rövid törzs csoportjában két ág ugyanazon a 60°-os ferdén fut a törzsig (géppel elfogadott, de szemre egy vonalnak tűnhet).
- Rövid törzs: ha a törzs előtti szakasz a dobozok közti folyosóba nem fér úgy, hogy a ferde ág pont az összefutási pontba érjen, az ág egyenesen fut tovább a törzsön (a törzsbe egy másik pontban csatlakozik); kézi vonalnál (manual) és szabad helyre kötött végnél nincs törzs.
+ Safariban nincs kipróbálva a háttérszál (modul-Worker) és a Circuit rajz.
- A szerveres rendezés zárolt dobozok kikerülésénél halmazon megy végig (`pinned.first(where:)`, `McpStyle.swift`): két zárolt doboznál futásonként más eredmény lehet; a böngészős változat a legkisebb sorszámút veszi.
- A fájl-, előnézet- és grafikondoboz alatti megjegyzés foglalt magasságát a szerver más szélességméréssel számolja, mint amivel rajzolja (`plainCommentLayout`), néha több helyet hagy.

### Vonalvezetés, dobozrendezés (2026-12-11, `route` ág)
+ Híd a kereszteződésnél: szemmel nincs megnézve a szerkesztőben (ív alakja vastag / animált / szaggatott vonalon, LowPerformance váltás, visszavonás).
+ Szemmel nincs megnézve: „Dobozok rendezése” a vászon menüjéből, csoportos kijelölésen és konténeren (új ikonok a gyors eszközökben), „Vonalak összefogása” és az elágazási pont.
+ Szemmel nincs megnézve: a fordított feliratkapcsoló és az új ikon, a vonalban álló felirat helye (rövid és Circuit vonalon), a csomópont megfoghatósága távoli nézetben, a vonaltípusok új sorrendje.
- Nincs mérve: a húzás indulási késése és a pásztázás a változások után (`chrome-dragdelay.mjs`).

### Szerkesztő: üzenetsáv, csomópont, formák (2026-12-10)
+ Szemmel nincs megnézve: az üzenetsáv helye (középen, a gombsor fölött a gombok és a vászon széle közti réssel; kis és összehúzott ablakban is), és hogy a kapcsolat megszakadása csak itt jelenik meg.
+ Szemmel nincs megnézve: csomópont 5 / 10 / 20 méretben (a vonal rés nélkül fut be, a nyílhegy 2 egységre áll meg), a ±90° fölött megforduló és az automatikus címke, a címke a vonalak és dobozok fölött.
+ Szemmel nincs megnézve: a formaválasztó (új sorrend, négy új forma, választás után nem olvad össze a két ikon), a kisebb levágott sarok, az egyforma szövegmargó.
+ Szemmel nincs megnézve (2026-12-14): a csomópont és a címkéje a vonalai fölött, a dobozok alatt (Chrome, Safari; szerkesztőben és szerveres képen); kijelöléskor a felső rétegbe emelt vonalaival együtt fölül.
+ Szemmel nincs megnézve: a vonalfelirat három módja (fölötte, a vonalban, vízszintesen), a többsoros tördelés, a Shift+Enter a felirat szerkesztésekor, a szerkesztőmező helye többsoros feliratnál.
+ Szemmel nincs megnézve: a nyíl és a szár közti rés eltűnt-e (Safari, Chrome), a kerek vonalvég, a hullámos / zigzag vonal egyenes vége, az új szövegmargó (10 / 12).
+ Admin Felhasználók jelenléte (2026-12-14): szemmel nincs megnézve (széles és keskeny panelen a sor alatti jelenléti sor, a zöld jelzés, a vendégsor, a lap alji projektmappa), és az élő frissítés két böngészővel (belépés, projektváltás, kilépés; 15 perc után „Nincs jelen”).
- Circuit közeli dobozok között egyenes (2026-12-14): böngészőben nincs kipróbálva (két doboz közelítése húzással, majd eltávolítása – a vonal újra Circuit-vázat kap-e; nyilas vég; csomópontos vonal), és a 40 egységes küszöb megfelelő-e. Egységteszt sincs még rá (`circuit-core.mjs` / `wires.mjs`, Swift `RenderingTests`).
- Circuit szűk rés hurok nélkül (2026-12-14): böngészőben nincs kipróbálva; a már tárolt hurkos vonal a lap megnyitásakor magától nem javul, csak ha a vonal újravezetődik (valamelyik doboza megmozdul, vagy a `/újravezetés` paranccsal). Mellékhatás: ahol egy szemközti vonal most a szűk résen megy át, egy másik vonal a résen túl kerülhet (véletlen lapokon látott, összességében rövidebb utak).
- A csomópont megfogása (2026-12-14, új megoldás): a fogható terület a kijelölő karika, távoli nézetben legalább 14 képpont sugarú kör; a vászon elfogó kezelője (`junctionUnder`) a vonalvég és a vonal előtt a csomópontnak adja a lenyomást, kivéve ha fölötte doboz áll. Böngészős próba még nem volt (közeli és távoli nézet, kijelölt és nem kijelölt csomópont, többes kijelölés húzása, Ctrl-os vonalindítás csomópontból).

### MCP: ellenőrzés és rendezés a dobozon kívüli szöveggel (2026-12-11)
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
- Az üzenetek besorolása (piros: kapcsolat- és szerverhiba, 5xx, modul betöltése; sárga: minden más) a szerkesztő üzenetein átnézve (2026-12-11); a szerver `reason` szövegű 5xx válasza szöveg alapján nem ismerhető fel, az sárga marad. Ugyanezt a többi lap (chat, csomag, web-snapshot) üzeneteire még nem néztük át meg.
- A Safari működési próba (scratch `func.py`) közvetlenül a szerver újraindítása után egyszer elakadt az első lépésnél (az élő ablak 30 mp alatt nem lett kész), újrafuttatva 20/20 – ha ismétlődik, vizsgálandó.
- A `chrome-dragdelay.mjs` alap mérőlapja (`p300`) nincs meg a helyi adatok között; a mérés a `test/webteszt/webteszt` lapon futott.
+ Safariban szemmel: kicsinyítés / nagyítás közben az élő doboz képre vált – nem villan-e (eltérő görgetés, aloldal, animált oldal), és a mozdulat után azonnal visszajön-e az élő oldal (WebTeszt lap, G9 doboz).
- Böngészőben nincs kipróbálva: a vonal vége nagy oldalelemen a mutató alatt marad-e (élő és kép mód, Safari), és mozgatáskor a kijelölés kerete együtt mozog-e (Safari, Chrome, más felhasználó mozgatásakor is).
- A görgetett / aloldalon álló élő ablakról Safariban tétlen pillanatban helyi kép készül (kicsinyítéshez); nagy oldalon ez a főszálon ~0,5–1 mp – mérendő, nem akaszt-e (`refreshLocalView`).
* Kicsinyítés közben az élő doboz helyén a pillanatkép „egyszerűsített” (a szerkesztő rajzolja újra az oldalt: elmosás, szűrők, egyes betűk elvesznek). Az élő oldal a lassító hatások ideiglenes kikapcsolásával nem lett gyorsabb (PERF.md, 2026-12-09); ha a kép hűsége zavar, a kép készítését (web-snapshot.js) kellene javítani – döntés kell.
- Böngészőben nincs ellenőrizve: az oldaltérkép rövidebb (fél mp-es) első frissítése nem okoz-e sok újralekérést mások szerkesztése közben (`Tests/Perf/chrome-sitemap-throttle.mjs`, 75 mp).
+ Safariban szemmel: az interaktív (még nem érintett) élő ablak kicsinyítés közben képre vált (2026-12-11, PERF.md) – nem villan-e a váltás, és a zoom után az oldalba írva a billentyűk az oldalhoz mennek-e (`test/webteszt-meres/interaktiv`). Géppel mérve: lassú kicsinyítés 28–54 → 59,5 fps, a fókusz megmarad.
- Az interaktív ablak érintés (kattintás, gépelés) vagy görgetés után zoom közben élő marad (nincs róla a látott állapotot mutató kép); ilyenkor továbbra is lassú lehet. Helyi kép csak tétlen pillanatban, a főszálon ~0,5–1 mp-ig készülhetne – ez az interaktív ablaknál látható akadás volna.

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
+ Böngészőben nincs kipróbálva: a „Dobozok rendezése…” jelzés és megszakítása; Safariban a vezetés jelzése és a közös törzs (Chrome-ban rendben, 2026-12-11).
- Debug buildben a 300 szórt dobozos / 400 vonalas próbalap (`test/nagy-lap/szort`) teljes újravezetése nem fér bele a 20 mp-es korlátba (107 vonal kimarad); release-ben mérni kell (a mérőprogram szerint ~1 mp) (2026-12-11).
