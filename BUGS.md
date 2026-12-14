Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### Rétegrend, befogás, közös törzs (2026-12-14)
+ Safariban a más felhasználó kijelölésének kerete pásztázás / egy másik doboz mozgatása után csak félig rajzolódott ki: a mozdulat végén a szűrő újraszámolódik (WebKit-gyorsítótár) – a gépi képernyőkép újrarajzol, valódi képernyőfelvétel nincs engedélyezve, ezért szemmel kipróbálandó. Ha más felhasználó mozgat dobozt a keret mellett, arra nincs frissítés.
+ Android tableten ceruzával a lézer és a filc: a rajz-canvas `touch-action: none`-t kapott (a böngésző görgetésnek vette a toll mozdulatát, és az első pont után megszakította) – valódi tableten kipróbálandó.
+ Macen a ⌘ + húzás vonalat húz, a Ctrl + kattintás a rendszer jobb kattintása (Chrome-ban automatikusan ellenőrizve) – Safariban, valódi trackpaddel is kipróbálandó (⌘ + húzás vonal, ⌘ + Alt-os mozdulatok, ⌘ + téglalap érintő kijelölés).
- Az Admin-jelvény csak ugyanabban a böngészőben frissül a többi lapon (BroadcastChannel); másik böngészőben vagy gépen továbbra is újratöltéskor.
- Textúrás vásznon a vászonszínű doboz alatt a szerkesztő kivágja a rácsot, a szerveres képen a rács átlátszik (a vászonmásolat megszűnt) – apró eltérés.
- Az MCP-befoglalás a befoglaló téglalapokkal számol (a szerkesztő az alakzattal): ellipszis vagy sokszög konténernél határesetben eltérhet.
- A ráhúzásos befogás és az MCP-befoglalás nem vesz ki dobozt a konténeréből, ha az AI kimozgatja (csak a kisebb, benne álló dobozba helyezi át); a szerkesztőben a kihúzás kiveszi.
* Az automatikus közös törzs (10-nél több kimenő vonal) a meglévő lapokon a megnyitáskor magától megjelenik ott, ahol eddig nem volt (kis lapokon is) – szemmel érdemes megnézni egy-két valódi lapon.

### Fiókom, avatar, Admin Projekt engedélyek (2026-12-14)
- Böngészőben nincs megnézve (a fejléc kivételével, az Chrome-ban rendben): a Profilom ablak (három rész alcímmel, hosszú tartalomnál görgethető), a számlálógombok (tiltott állapot nullánál), a megosztott mutató avatarjának új helye, és a keret nélküli Google-fotó a felhasználók sorában (valódi fotóval; az Admin oldal elrendezése Chrome-ban rendben).

### Időzítésre érzékeny Swift-tesztek a teljes körben (2026-12-13)
- A teljes `./test.sh --swift` körben, terhelt gépen a `shutdownReleasesLongPolls` (1 mp-es korlát) egyszer 1,65 mp-et mért, a `idleHoldsCanBeTakenAndDisconnectedPeersLeave` pedig a tartalékok növelése előtt többször elcsúszott; külön futtatva mindkettő rendben. A korlátok terheléstől függetlenné teendők.
- Összeomlás a teljes lapírás közben a lap mellett hagyhat egy `.<lap>.thnode.write-…` ideiglenes fájlt (rejtett, a lapot nem érinti); a napló helyreállításánál takarítandó.

### Időzítésfüggő tesztek terhelés alatt (2026-12-12)
- A `shutdownReleasesLongPolls` (1 mp-es korlát) és az `idleHoldsCanBeTakenAndDisconnectedPeersLeave` (1,5 mp-es foglalási idő) a teljes készlet párhuzamos futásakor néha elbukik (a lépések között több idő telik el, mint a korlát), önállóan átmegy. Bővebb időkeret vagy közvetlenül indított szál kell (mint az `agentSeesAndRequestsSelections`-ben).

### MCP: kijelölés átvétele az AI ügynöktől (2026-12-12)
- Böngészőben nincs kipróbálva: a három üzenet a szerkesztő alján (saját AI átvette; más AI-ja el akarta venni – 10 mp-ig; tétlenség utáni átvétel AI-tól), és hogy átvételkor a fogás, a szövegszerkesztés és a kijelölés rendben megszűnik, a félbehagyott gépelés pedig elvész (szövegdobozon és szövegfájl-dobozon is). Szerveroldalon egységteszt ellenőrzi.

### Circuit vonal, vezetés és rendezés a böngészőben (2026-12-12)
- Feliratos vonal szűk folyosóban (két doboz között): a szomszéd vonalak a felirattal sem kerülnek távolabb (a rögzített nagy lapon a feliratos szakaszok ~⅓-ánál marad túl közeli szomszéd, felirat nélkül ~⅔).
- A szerveres (MCP) rendezés is vegye figyelembe a vonalfelirat helyigényét, mint a böngészős (Döntés 2026-12-14).
- Nincs mérve böngészőben: a háttérszálas vezetés és rendezés ideje nagy lapon, és hogy a fagyás megszűnt-e; a húzás indulási késése a változás után (`chrome-dragdelay.mjs`). Node-ban mérve (2026-12-12, `Tests/Perf/node-circuit.mjs`): 1600 doboz / 2624 Circuit vonal vezetése 0,7 s, ferdítése 0,2 s.
- A vezetés idejének nagyobbik része az A* keresés (`search`, route-core.js); a Swift-egyezés 2026-12-12-én megszűnt, így önállóan gyorsítható.
- Rövid törzs, kétszintű keresztezés: ha két ág a törzs előtti és az azt megelőző szakaszán is egymás mellett fut, és csak a kettő együttes cseréje oldaná fel (nagy lap: e131 és e134), az ágak keresztezik egymást; a csere most szakaszonként, egyesével történik.
- Rövid törzs, L alakú ág: az egyetlen sarkú ág sarka a forrásdobozhoz kötött, ha a 60°-os ferde nem ér el a 100-as törzs elejéig, hosszabb törzzsel fut be (nagy lap: e107, 117 px); az útkereső adhatna neki egy kitérőt.
- Azonos irányba induló ágak közös ferde szakasza: a rövid törzs csoportjában két ág ugyanazon a 60°-os ferdén fut a törzsig (géppel elfogadott, de szemre egy vonalnak tűnhet).
- Rövid törzs: ha a törzs előtti szakasz a dobozok közti folyosóba nem fér úgy, hogy a ferde ág pont az összefutási pontba érjen, az ág egyenesen fut tovább a törzsön (a törzsbe egy másik pontban csatlakozik); kézi vonalnál (manual) és szabad helyre kötött végnél nincs törzs.
- A szerveres rendezés zárolt dobozok kikerülésénél halmazon megy végig (`pinned.first(where:)`, `McpStyle.swift`): két zárolt doboznál futásonként más eredmény lehet; a böngészős változat a legkisebb sorszámút veszi.
- A fájl-, előnézet- és grafikondoboz alatti megjegyzés foglalt magasságát a szerver más szélességméréssel számolja, mint amivel rajzolja (`plainCommentLayout`), néha több helyet hagy.

### Vonalvezetés, dobozrendezés (2026-12-11, `route` ág)
- Nincs mérve: a húzás indulási késése és a pásztázás a változások után (`chrome-dragdelay.mjs`).

### Szerkesztő: üzenetsáv, csomópont, formák (2026-12-10)
- Circuit közeli dobozok között egyenes (2026-12-14): böngészőben nincs kipróbálva (két doboz közelítése húzással, majd eltávolítása – a vonal újra Circuit-vázat kap-e; nyilas vég; csomópontos vonal), és a 40 egységes küszöb megfelelő-e. Egységteszt sincs még rá (`circuit-core.mjs` / `wires.mjs`, Swift `RenderingTests`).
- Circuit szűk rés hurok nélkül (2026-12-14): böngészőben nincs kipróbálva; a már tárolt hurkos vonal a lap megnyitásakor magától nem javul, csak ha a vonal újravezetődik (valamelyik doboza megmozdul, vagy a `/újravezetés` paranccsal). Mellékhatás: ahol egy szemközti vonal most a szűk résen megy át, egy másik vonal a résen túl kerülhet (véletlen lapokon látott, összességében rövidebb utak).
- A csomópont megfogása (2026-12-14, új megoldás): a fogható terület a kijelölő karika, távoli nézetben legalább 14 képpont sugarú kör; a vászon elfogó kezelője (`junctionUnder`) a vonalvég és a vonal előtt a csomópontnak adja a lenyomást, kivéve ha fölötte doboz áll. Böngészős próba még nem volt (közeli és távoli nézet, kijelölt és nem kijelölt csomópont, többes kijelölés húzása, Ctrl-os vonalindítás csomópontból).

### MCP: ellenőrzés és rendezés a dobozon kívüli szöveggel (2026-12-11)
- A konténer saját neve a rendezésben helyet kap, de a konténer fejlécének szövegével együtt valódi AI-menetben nem próbáltuk ki (`test/` alatti próbalapon).

### Szöveg- és kódfájl doboz: kijelöléskor ugrik a szöveg (2026-12-09)
- `test/gorgetes` lap, `teszt.json` / `.css` / `.txt` doboz: szerkesztő módba lépéskor (kijelölés) a szöveg még mindig kb. 1 képpontot ugrik a nyugalmi (szerveres) képhez képest. A betűtípus, a sormagasság és a sortörés már egyezik (lásd DONE.md); a maradék eltérés oka nincs meg, a vizsgálat félbemaradt (a három doboztípus végigmérése Safariban és Chrome-ban nem készült el).

### Szerveres .web-raszterezés (HeadlessChrome, 2026-12-09)
+ A Fedora szerveren nincs kipróbálva: `install.sh` (chromium-headless, betűk), a Chrome homokozója a systemd-szolgáltatásban (NoNewPrivileges); ha nem indul, az Admin panel „Utolsó hibák” sora mutatja az okot (tartalék: `THINKNODES_CHROMIUM_NO_SANDBOX=1`).
- A renderelő hálózati korlátja (csak a saját szerver) helyben, curl-lel nem volt ellenőrizve külső címre mutató oldallal.

### Élő .web doboz: kicsinyítés, bélyegkép, vonal, mozgatás (2026-12-09)
- Az üzenetek besorolása (piros: kapcsolat- és szerverhiba, 5xx, modul betöltése; sárga: minden más) a szerkesztő üzenetein átnézve (2026-12-11); a szerver `reason` szövegű 5xx válasza szöveg alapján nem ismerhető fel, az sárga marad. Ugyanezt a többi lap (chat, csomag, web-snapshot) üzeneteire még nem néztük át meg.
- A Safari működési próba (scratch `func.py`) közvetlenül a szerver újraindítása után egyszer elakadt az első lépésnél (az élő ablak 30 mp alatt nem lett kész), újrafuttatva 20/20 – ha ismétlődik, vizsgálandó.
- A `chrome-dragdelay.mjs` alap mérőlapja (`p300`) nincs meg a helyi adatok között; a mérés a `test/webteszt/webteszt` lapon futott.
- Böngészőben nincs kipróbálva: a vonal vége nagy oldalelemen a mutató alatt marad-e (élő és kép mód, Safari), és mozgatáskor a kijelölés kerete együtt mozog-e (Safari, Chrome, más felhasználó mozgatásakor is).
- A görgetett / aloldalon álló élő ablakról Safariban tétlen pillanatban helyi kép készül (kicsinyítéshez); nagy oldalon ez a főszálon ~0,5–1 mp – mérendő, nem akaszt-e (`refreshLocalView`).
- Kicsinyítés közben az élő doboz pillanatképe egyszerűsített (elmosás, szűrők, egyes betűk elvesznek): a képkészítés (web-snapshot.js) javítandó, utána mérés (Döntés 2026-12-14).
- Böngészőben nincs ellenőrizve: az oldaltérkép rövidebb (fél mp-es) első frissítése nem okoz-e sok újralekérést mások szerkesztése közben (`Tests/Perf/chrome-sitemap-throttle.mjs`, 75 mp).
- Az interaktív ablak érintés (kattintás, gépelés) vagy görgetés után zoom közben élő marad (nincs róla a látott állapotot mutató kép); ilyenkor továbbra is lassú lehet. Helyi kép csak tétlen pillanatban, a főszálon ~0,5–1 mp-ig készülhetne – ez az interaktív ablaknál látható akadás volna.

### Oldaltérkép és Admin javításai (2026-12-08)
- Böngészőben nincs kipróbálva (csak egységteszt és a HTML ellenőrzése): a Files blokkok, a Szerkesztők gomb igazítása, a lábléc az ablak alján (minden lapon), a „⋯” felugró rétegezése, az Admin Felhasználók táblázata széles és keskeny panelen, a bélyegképek megtartása élő frissítéskor.
- Böngészőben nincs kipróbálva a helyben igazító frissítés (page-updates.js `morph`) a csevegésben, a Log és a Szerkesztők szekcióban: új üzenet / ticket csak a saját kártyáját hozza-e, a félig megírt üzenet és a csevegés görgetése megmarad-e, küldés után kiürül-e a mező, a Chat oldal „Logba” kijelölősávja megmarad-e; a Log oldalon a sorok nem villannak-e élő frissítéskor (széles és keskeny nézetben).
- Böngészőben nincs kipróbálva: a kártyacím rámutatásos címkéje (hosszú cím, sötét mód), a sötét mód villanásmentes betöltése (nagy lap, Safari), a jobb kattintásos helyi menü (elhelyezés a képernyő szélén, billentyűzet, görgetés).
+ Helyi menü érintéssel (hosszú nyomás, kb. fél másodperc): valódi iPaden / iPhone-on és Androidon kipróbálandó – megnyílik-e, nem jön-e elő a böngésző saját link-előugrója, görgetésnél nem nyílik-e meg, és a felengedés nem nyitja-e meg a linket.
- A bélyegkép címébe kerüljön a megjelenítési mód (világos / sötét), és legyen hosszabban tárolható (`max-age`) (Döntés 2026-12-14).

### JSON Schema kétirányú szerkesztése (`json` ág, 2026-12-08)
- Két szerkesztő egyszerre: a séma visszaírása ugyanazt a szinkron-utat járja, mint a sima JSON; közös szerkesztésben nincs külön próbálva.
- JSON Schema: az egy szinkronon belül átnevezett és áttípusozott doboz átnevezésként kezelendő (most törlés + új tulajdonság, a nem ábrázolt kulcsai elvesznek) (Döntés 2026-12-14).


### A rajzoló (2026-11-29 – 2026-12-01; a régi rajzoló 2026-12-01-én törölve, egyetlen rajzoló van)

### Fájl- és munkalapkezelés – használati logika és felhasználói élmény (2026-11-29)
Elméleti hibák (a működés logikájából adódnak):

Használati logika, érthetőség:
- Debug buildben a 300 szórt dobozos / 400 vonalas próbalap (`test/nagy-lap/szort`) teljes újravezetése nem fér bele a 20 mp-es korlátba (107 vonal kimarad); release-ben mérni kell (a mérőprogram szerint ~1 mp) (2026-12-11).
