Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi Google-fiók, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető
* mindenképpen megbeszélendő (döntés, igény, terv)

# Bevitel: tablet, ceruza, egér (2026-12-14)
- Android tableten ceruzával a lézer és a filc rajzolása nem működik: egy pont után megszakad a rajz (a toll pointer-eseményeinek kezelése – `pointercancel`, `touch-action`, `pointerType: "pen"` – vizsgálandó).
- macOS-en a Ctrl + bal egérgombbal nem lehet vonalat húzni (a Ctrl + kattintás a Macen jobb kattintásnak, helyi menünek számít; más módosító vagy a `contextmenu` kezelése kell).

# Közös munka: kijelölés jelzése (2026-12-14)
- Más felhasználó kijelölésének kerete pásztázáskor vagy egy másik doboz mozgatásakor eltörhet: csak a fele rajzolódik ki.

# Módosításalapú szinkron (`server/docs/szinkron-modositasok-plan.md`, 2026-12-13)
- Hiteles időmérés a rögzített készlettel (`Tests/Perf/sync-measure.mjs`, release build, előtte szólni); a forgalom fázisonként a `server/docs/szinkron-meresek-plan.md` naplóban van, az időadatok ott debug buildből valók.
- A virtuális résztvevő (`virtual-client.mjs`) egy dobozt mozgat vagy gépel (`--type`): csoportos húzás (`grab`), átméretezés, törlés, új doboz, vonal és a lap mezői is kellenek a konvergencia-próbába és a mérésbe.
- A főoldal lapszámlálása 2026-12-13 óta mappánként megjegyzett (a Test projektre debugban 35 → 6 ms); a projekt saját (gyökér-) mappájának lapjai továbbra is minden számlálásnál újraszámolódnak, és az élő szerkesztés naplója a projekt gyökérmappájában (a főlap mellett) minden mentéskor érvényteleníti a `lastEdited` / `usage` / `linked` gyorsítótárat is (`memoFolders`): ha releasben számottevő, a napló írása ne számítson mappaváltozásnak.
- A közös szerkesztés régebbi Chrome-próbái az új úton: `chrome-latency.mjs`, `chrome-undo-peer.mjs` (a `chrome-sync-peer.mjs` és a `chrome-dragdelay.mjs` 2026-12-13-án lefutott, rendben).
+ `tc netem` a másodlagos Fedora szerveren: a konténerben nem megy, a gazdagépen kell betölteni a `sch_netem` kernelmodult (a `tc` már telepítve van); utána megismételhető a próba csomagvesztéssel (a TCP újraküldéseit a Mac-oldali proxy nem hozza elő).
+ Közös munka valódi böngészőkkel, több emberrel a másodlagos Fedora szerveren (1.78): a 2026-12-12-i beakadás előjön-e még (BUGS.md).
- A virtuális résztvevő (`virtual-client.mjs`) tűrje a megszakadt HTTP-kérést (újrapróbálás, mint a szerkesztő): ekkor a `node-collab-load.mjs --drop-any` távoli HTTPS-szerveren is futtatható (most „fetch failed”-del leáll).
* A teljes lapírás időzítése közös szerkesztésnél: most 5 perc szünet vagy 10 perc folyamatos szerkesztés után (és szobazáráskor, leálláskor, címváltozásnál, nagy naplónál); addig a módosítások a lap melletti naplóban vannak. Jó-e így (pl. mentés / külső másolás a lapfájlokról), vagy legyen rövidebb?
- A kilépéskori zárvárakozás javítása (tartós mappalisták) a Fedorán zárnaplóval még igazolandó (kitelepítés után; a tesztmódhoz külön jóváhagyás kell).
- A szerkesztett lap mappája gyakran változik, ezért a megjegyzett mappalista (`DirectoryListings`) ott sokszor érvénytelen (a frissen változott mappát 50 ms-ig, egész másodperces fájlrendszeren 1 mp-ig nem tárolja): a tároló saját írásai (mentés, létrehozás, törlés, átnevezés) helyben frissíthetnék a listát. A symlink-ellenőrzés (`rejectLink`) 2026-12-13 óta ebből a listából dolgozik: a kilépés-visszajátszás zárnaplója egy futásban rendben volt (227 sor, korábban 202–223), egy terhelt futásban több (360); a Fedorán zárnaplóval igazolandó.
- Ingadozó tesztek terhelt gépen (a teljes körben, egyedül átmennek): `gestures.mjs` „Azonnali húzás a foglalás előtt” (egyszer, 2026-12-13); az `agentSeesAndRequestsSelections` tétlenségi idejét 6 mp-re emeltem, figyelni kell (2026-12-13-án egyszer újra elbukott, a teljes körben 27 mp-ig futott). A teljes Swift-körben az `await` folytatása mp-eket késhet: időkorlátot az eseményhurkon mért pillanattal kell vizsgálni (mint a `departuresWakeWaitersOnce`), a `shutdownReleasesLongPolls` korlátját 5 mp-re emeltem.
- Az élő lapot a tároló fájlokkal dolgozó műveletei továbbra is kiírják előbb (`StoreLock.withLock`; a lapnyitás olvasói már nem). Belépett felhasználókkal (nem tesztmódban) `THINKNODES_LIVE_LOG=1` mellett megnézendő, marad-e gyakori kiváltó; összeomlás után a félbemaradt `.<lap>.thnode.write-…` ideiglenes fájl a lap mellett marad (takarítandó a napló helyreállításánál).
- Hiteles (release) mérés a laponkénti zárról és a mentés költségéről (`isolation` jellegű próba: könnyű lap egy terhelt lap mellett; `THINKNODES_SAVE_LOG=1`); előtte szólni kell.
- A mappa főlapja rögzített létrehozási idő nélküli lapoknál a fájl idejétől függ, amit a lap újraírása megváltoztat (a `test/szinkron` próbalapjainál a főlap futás közben váltott); a főlap kiválasztása ne függjön a fájl újraírásától.
- A 4. fázis böngészős próbája: szerkesztés közben a szerver leállítása / megölése, újraindulás után a lap az utolsó mentéssel nyílik (a napló visszajátszása).
- Safari-próba a kétszerkesztős forgatókönyvvel (a `chrome-sync-peer.mjs` csak Chrome-ban futott).
- Élő gépelés: a csomópont felirata és a doboz neve a tulajdonságpanel mezőiből, a név jele (`nameNote`) és a súgószöveg (`hint`) még csak a szerkesztés végén látszik a többieknél; a fájldoboz neve (a fájl neve) és az élő adatkapcsolatú struktúra nevei szándékosan nem élők. A doboznév élő gépelésének nincs gesztustesztje (a megjegyzésé van).
- Más kijelölésének jelzése és a vonalfoglalás (2026-12-13) böngészőben, két felhasználóval még kipróbálandó: nyugalmi többes kijelölés kerete, vonal kijelölése / húzása más fogásánál, szabad vonal húzása középen, a húzott doboz feletti mutató.
- Élő csoportos húzás: 300 tagnál nagyobb húzott csoporton nincs foglalás-jelölés (a rajza drága), csak a mozgás látszik; a küldő oldal vonallistájának (`grab` … `edges`, a csak vonalas kijelölésé is) nincs gesztustesztje; a csak vonalas húzás két felhasználóval böngészőben kipróbálandó.
- Szinkronellenőrzés: az eltérés csak a következő hosszú lekérdezésnél derül ki (legfeljebb kb. 12 mp); saját mentés vagy más különbségének átvétele után hamarabb is mehetne egy ellenőrzés.
- Szinkronellenőrzés: a „régi egyezés nem nyomhatja el a megváltozott kód küldését” esetet csak a böngészős próba őrzi (`chrome-sync-peer.mjs`); a „három sikertelen javítás után kikapcsol” ágnak nincs tesztje – `gestures.mjs` szakasz kell hozzájuk.
- Szinkronellenőrzés: csak a nyugtázott lapot nézi; a helyi (megjelenített) lap és a nyugtázott lap közti hibás összefésülést nem fogja meg.
+ Az Admin „Rendszer” listájában a szinkronjelzés sora és a jelvény szövege szemmel (mesterséges eltéréssel: `?tnPerf={"syncProbe":true}`, majd a konzolban `__syncProbe.corrupt("<doboz>")`).
* Az éles szerver biztonsági mentése hogyan készül, viszi-e a rejtett naplófájlokat (`.<lap>.thnode.journal`)? Szerkesztés közben a lapfájl legfeljebb 5 perccel (folyamatos munkánál 10 perccel) jár a mentések mögött; a különbség a naplóban van, a kettő együtt állítható vissza.
* Kell-e szerveres lassúság- és zárnapló (a beakadás okának bizonyítására), vagy elég a mérőszkript?

# Rétegrend és vonalak (2026-12-12)
* Konténer saját szövege: a konténer tartalmát összekötő vonal a konténer fölött (a tartalma alatt) fut, így a konténer saját szövegén (és a konténer fölötti nevén) átfuthat. Teljes megoldás a konténer szövegének külön, a vonalak fölötti rétege volna (több elem, minden konténeren) – kell-e?
* A csomópont (2026-12-14 óta a vonalai fölött, a dobozok alatt) kijelöléskor – ha a vonalai a felső rétegbe emelkednek – velük együtt fölülre kerül, a dobozok fölé is, hogy a vonal ne takarja ki. Így maradjon?
* Csoportos (téglalapos, Shift) kijelölésnél a kijelölt vonalak nem kerülnek a felső rétegbe, csak az egyetlen kijelölt vonal (a kijelölt dobozok vonalai igen, legfeljebb 150). Kell-e?
- Az állandó alsó mozgó vonalréteg (`tnPerf.movingLow`) ára pásztázáskor és üresjáratban nincs mérve (üres, rögzítő pontos réteg; Chrome-ban a húzás indulása vele 65 ms, nélküle 74 ms a `test/perf/doboz-1000`-en, tájékoztató futás). Hiteles mérés: `bench-test.mjs` (előtte szólni).
* Horgonyos réteg (2026-12-14): a doboz belsejébe mutató vonal most minden nem Kiemelt doboz fölött fut, idegen dobozok fölött is. Ötlet: vonalanként vágóút (`clipPath`, evenodd: nagy téglalap mínusz a vonal befoglaló dobozába eső, nem bekötött dobozok – a végei dobozai és őseik kivételével), a jelölteket rácsindex adja (mint `structureOverlaps`); csak nyugalomban számolva (a vágóút változása újrarétegez, PERF.md 10.), húzás közben a mozgó réteg vágás nélkül. Olcsóbb, de csak részleges változat: a vonal a saját doboza után a sorrendben (a korábbi `within` szabály). Mérés: `chrome-dragdelay.mjs`.
+ Szemmel (Chrome és Safari): vonal a dobozok alatt, felirat más vonal fölött, kijelölt vonal és a kijelölt doboz vonalai legfelül (a Kiemelt doboz fölött is), húzás közben is, hullámos vonal felirata; konténerben futó vonal; .web doboz horgonyos vonala.

# Teljesítmény
- Bélyegkép: a megmaradó szöveg fix ára ~0,4 mp (a librsvg minden konvertáláskor betölti a betűkészletet); állandóan futó rajzolóval eltűnne.

# .web képek szerveres raszterezése (HeadlessChrome)
+ A „Rendering…” felirat sorban állása szemmel: ha a projekt képe a szerveren vár, a felirat „(sorban vár)” vagy „(még N kép vár)” kiegészítést kap (új `/api/web-render-queue` útvonal, 2 mp-enként kérdezi). Géppel csak az útvonal válasza volt ellenőrizve; a várakozást több projekt egyidejű képkérésével lehet előidézni.

# .web: JavaScript és külső elérés egy jóváhagyással (2026-12-12)
- Böngészős próba (Chrome): Tailwind CDN-es (`<script src="https://cdn.tailwindcss.com">`) és Google Fonts-os .web oldal jóváhagyás előtt (stílus és betű nélkül, narancs `</>` jel) és után (élő ablakban, a böngészős képben is); egységteszt a CSP-t és a felismerést ellenőrzi.
* Szerveres kép külső forrásos oldalhoz: most kimarad (a böngésző készíti), mert a szerver Chrome-ja csak a saját szerver felé kapcsolódhat. Ha kell, belső hálózatot tiltó (SSRF-biztos) proxy kellene hozzá.
* A már feltöltött, szkript nélküli, de külső címről töltő oldalak most jóváhagyásra várnak (Admin → Jóváhagyásra váró weboldalak). Egyszer automatikusan jóváhagyjuk őket, vagy maradjon a kézi jóváhagyás?

# Tesztek (`server/docs/teszt-optimalizalas-plan.md`)
* A tesztmodul bontása modulonként (rajzoló, mag, MCP, HTTP-szerver), hogy a szerverréteg módosítása után csak a HTTP-tesztek forduljanak újra – jóváhagyásra vár.
* Átfedő tesztek listája fájlonként (a nagy forgatókönyv-tesztek és a kisebb, célzott tesztek között), döntésre.
- A bélyegkép- és a közös szerkesztés tesztek fix várakozásai (1–1,2 mp) állítható időzítéssel kiválthatók volnának; az éles időzítési logikát érinti.

# Nagy lap: vonalvezetés (`server/docs/nagy-lap-vonalvezetes-plan.md`)
* Automatikus kötegelés: a 200 vonalas küszöb átlépésekor (fel és le) a kötegbe kerülő vonalak újravezetődnek; kell-e hiszterézis vagy lapszintű kapcsoló (be / ki / automatikus)?
* Megszakítás Esc-re, és megerősítés a „mindet újra” vezetés előtt nagy lapon – kell-e?
* Közös törzs: a törzsre kattintva most a gazda vonal (amely a törzset rajzolja) jelölődik ki. Legyen inkább a köteg összes vonala (vagy dupla kattintásra)? A törzsre eső hidat a gazda rajzolja, a többi tagé ugyanott van, így ez nem hiba.
+ A kereső parancsmódja Safariban: a szürke kiegészítés pontosan a kurzor után áll-e a Safari keresőmezőjében. Chrome-ban géppel ellenőrizve (2026-12-11, `test/parancsok/parancsok`).
- A bővített parancskészlet böngészős próbája (Chrome): `/ellenőrzés`, `/vázlat` (vágólap), `/rendezés`, `/szín` palettanévvel, `/nagyítás`, `/munkalap név`; a többit a gestures.mjs lefedi.
+ Az új MCP-eszközök (`find_lines`, `find_path`, `connect_boxes`) próbája valódi klienssel (Claude Code / Codex) nagy lapon.
- Útkereső: ritka gráf a teljes finom rács helyett (1000 szórt doboznál a rács 210 MB), utána kötegelt párhuzamos keresés több szálon.

# Circuit vonal (`server/docs/kliens-vezetes-circuit-plan.md`)
- Félretett mérés (2026-12-12, zárolt képernyő miatt): nagy lapon (1000 doboz) a háttérszálas vezetés és rendezés ideje, megszűnt-e a fagyás; a húzás indulási késése (`chrome-dragdelay.mjs`). Előtte szólni kell, a képernyő legyen feloldva és ébren.
- Új tesztek a Circuit vonalra a 2026-12-12-én törölt derékszögű tesztek helyett: a váz rajza (végek, alakzatok, csomópont, szabad vég, hidak, eltolás – a régi `wires.json` esetek), kötegek nagy lapon (automatikus köteg), vezetés rögzített lapokon (csak 0° / 60° / 90° / 120°, derékszög nincs), feliratos vonal mellett kevesebb túl közeli szomszéd, az MCP `via` / `route` kezelése, Node-os mérés rögzített lapokon.
* Ferde (30°-os, lapos) szakasz ott, ahol a 60°-os nem fér el; íves sarkok később.

# Élő vezetés húzás közben (`server/docs/elo-vezetes-plan.md`)
- Automatikus mérő, amely nagy, lassú lapon kikapcsolja: az első változat kész (ha a kérés összeállítása 12 ms-nál vagy a háttérszál válasza 250 ms-nál tovább tart két egymás utáni megállásnál, az élő vezetés arra a lapra kikapcsol, egy üzenettel). Hátra van: a küszöbök beállítása mérés alapján nagy lapon (1000 doboz), a húzás képkockaidejének figyelése is (nem csak a háttérszálé), és hogy a lap újranyitásáig vagy csak egy ideig maradjon-e kikapcsolva.
* A társak (közös törzs, útban lévő vonalak) most csak elengedéskor igazodnak – ha zavaró a lépés, élőben is mutathatók (több újrarajzolás).
* MCP-ből felvett Circuit vonal: a szerver nem vezeti (a lap megnyitásáig egyszerű alakban áll); a Swift útkereső 2026-12-12-én megszűnt. Kell-e szerveroldali vezetés (JS nélkül csak új Swift-port lehetne)?
* Kézi alakítás (szakasz elhúzása) Circuit vonalon: most a vázon működik; kell-e a ferde szakaszok fogása?
* A szerveres `/api/arrange` végpontot a szerkesztő már nem hívja (a rendezés a böngészőben fut); törölhető-e? (A `/api/route-lines` és `/api/route-cancel` 2026-12-12-én törölve.)

# Vonalfelirat (MCP)
* Az AI (MCP) által létrehozott vonal felirata alapból továbbra is a vonal fölött áll (`label_position: above`); legyen ott is a vonalban az alap?

# Oldaltérkép

# Görgethető dobozok: szinkron, mentés, Safari-lassulás (felhasználói visszajelzés, 2026-12-05, 1.33 után)
A vonal helye a teszt.json dobozban (`test/gorgetes/weblap`, `2bb3d71719d36fb034086ad7924d34dc`) a két böngészőben már pixelpontosan egyezik – ez rendben van.

# FILE KEZELÉS
Több lap egy mappában, vászontól független fájlok (files ág, minden szakasz kész 2026-11-29):

Közös fájlok / .web / lomtár – hátralévő (2026-11-23):

# Kódszínezés (server/Sources/ThinkHighlight) és dobozon szerkesztés


# Teljesítmény (PERF.md „Betöltés és szerver – 2026-11-25”)




# Struktúra-konténer (Public/structure-boxes.js)
* JSON Schema (`json` ág, `server/docs/json-schema-plan.md`): a 8. fejezet kérdései (mértékegység a szabálysorban, a nyilak feliratának nyelve, konténer kötelezőségének szerkesztése, a gyökér `closed` jele, szabálydoboz).
+ JSON Schema, érvényesítés élő adaton szemmel: a szaggatott piros keret olvashatósága világos / sötét témában és színes dobozon, a buboréksúgó szövege, Safari. Chrome-ban géppel ellenőrizve (`node Tests/Perf/chrome-schema-validate.mjs`, lap: `test/json-schema/ervenyesites`).
* JSON Schema, érvényesítés: a séma most az adatfájl gyökerének `"$schema": "fájlnév"` kulcsából jön (a lapon lévő fájl). Kell-e más bekötés is (pl. vonal a sémafájl és az adat-konténer között), és jelenjen-e meg a hiba a szerveres képen / a `read_sheet` válaszában is?
+ JSON Schema szemmel a szerkesztőben: a formátumtartó visszaírás valódi fájlon (igazított, tabulátoros, egysoros), az átírt szabálysor helyreállása szerkesztés után, az objektumszabályok sora a konténerben, a buboréksúgó (Chrome, Safari). Géppel csak a modul tesztje futott (`node Tests/Editor/schema-boxes.mjs`).
+ MCP struktúra-konténer valódi klienssel: `add_structure` után a lap megnyitásakor legenerálódnak-e a dobozok, `add_file` `replace` után frissülnek-e; a `read_sheet` jelölései.

# Konténer – szöveg körbefuttatása


# GYORS ESZKÖZÖK

# Fordítási idő: modulok szétszedése (2026-12-10)
* A `ThinkCore` bontási terve (`server/docs/thinkcore-bontas-plan.md`): döntés 2026-12-10: egyik lépés sem készül most; ha a fordítási idő újra gond, innen folytatható.
* A `ThinkNodes` modul további szétszedése (`Server.swift`, `Collaboration.swift`): döntés 2026-12-10: előbb csak az MCP modul válik le, a többiről a mért nyereség után döntünk.
Release-ben a Swift egy modult egyetlen menetben (WMO) fordít, gyakorlatilag egy magon, és egy sor változása az egész modult és a ráépülőket is újrafordítja; a 32 magos szerveren a magok nagy része eközben áll.
* Az MCP szerver külön modulba (`ThinkMCP`): döntés 2026-12-10: most nem válik le (a `Collaboration`-t használja, ami a `ThinkNodes`-ban van; lehetőségek: a `Collaboration` is külön modul, vagy protokoll).
Mérés 2026-12-10, fejlesztőgép (i5, 4 mag, Swift 6.0.3), release-fordítás modulonként: ThinkRender 100 mp, ThinkCore 106 mp, ThinkNodes 172 mp (egymás után futnak, kb. 6,5 perc). A ThinkNodes-ban a típusellenőrzés csak kb. 16 mp, a többi optimalizálás és kódgenerálás: ott a modulok szétszedése segít. (A lassú kifejezések javítva, lásd `DONE.md`.)

# MCP szerver (`mcp` ág, `server/docs/mcp-plan.md`)
+ A bővített eszközkészlet próbája Codex-szel / Claude Code-dal: doboz stílusa (betűméret, animáció, hely), vonalak jelentése (szaggatott, vastag), az öt elrendezés szemmel (főleg a játékos és a sugaras), kép feltöltése a feltöltési címmel, Log- és Chat-írás.
+ A `view_sheet` képe valódi klienssel: megkapja-e és használja-e az AI az ellenőrzéshez; éles szerveren van-e `rsvg-convert`.
+ Próba webes klienssel (claude.ai / ChatGPT) a tokenes címmel: `/projekt/?mcp=<token>`.
+ Éles szerveren: az MCP bekapcsolása (Fiókom → AI-hozzáférés, admin), elérés HTTPS-en kívülről.
* OAuth 2.1 (a terv 8. fejezete): döntés 2026-12-09: csak akkor készül el, ha egy webes kliens a tokenes címet nem fogadja el (előbb a próba).
+ A témák AI-nak szóló egymondatos jellemzéseinek átnézése (`McpStyle.swift`, `McpThemes.notes`): jól írják-e le a hangulatot; és a stílusútmutató (alakok, színek jelentése) egyezik-e azzal, ahogy te használod.
+ Az új dobozalakok (letört sarkú, levágott jobb alsó sarkú, trapéz, kapszula) és a hullámos vonal szemmel a szerkesztőben: arányok (letörés mérete, hullám sűrűsége és magassága), szövegterület, kijelölés, vázlatos és terminál téma, vastag hullámos vonal.
+ Az új MCP-eszközök próbája valódi klienssel: táblázat és grafikon (`write_table`, `add_chart`), fájl / weboldal átnevezése és lomtára (`manage_file`), `move_folder`; az „AI” jelzés szemmel a Chatben, a Logban és az oldaltérképen; a `render_web` olyan projektben, ahol a szerveres raszterezés engedélyezett (a `view_sheet` képén látszik-e a weboldal; éles szerveren van-e `dwebp`).
+ Fájlok és weboldalak próbája valódi klienssel (`server/docs/mcp.md`): képek ZIP-ben, megosztott fájl másik lapon, weboldal írása és doboza (élő, passzív), nyíl a weboldal gombjára, publikussá tétel; a `guide` szövegének átnézése.

# Példány (instance) dobozok (`server/docs/instance-plan.md`)
+ Példány dobozok próbája szemmel (Chrome, Safari). Géppel ellenőrizve (2026-12-09): két Chrome-felhasználó (`node Tests/Perf/chrome-instances.mjs`) és Safari + Chrome (`python3 -u Tests/Perf/safari-instances.py`) a `test/peldany` lapon – Shift + Alt + húzás, Alt + húzás, menügomb, közös szöveg és méret, törlés utáni újraszámozás, visszavonás, más által fogott példány, leválasztás, újratöltés. Szemmel nézendő: a sorszám és a megjegyzés kinézete, a figyelmeztetés szövege.
- Példány dobozok: még nem próbált esetek böngészőben: szín / alak / animáció módosítása a helyi menüből, csoportos Shift + Alt + húzás (több doboz, konténer), példány konténerben.
+ Példány dobozok: teljesítménymérés a próba után (`chrome-dragdelay.mjs`, `chrome-type.mjs` példányokkal teli lapon); előtte szólni kell.

### MCP: kijelölések lekérdezése és elkérése (2026-12-12)
- Böngészős próba (Chrome, két felhasználó): a többes kijelölés eljut a szerverhez (`selections` `boxes`), az „Átadom” / „Nem” sáv megjelenik, átadáskor a függő gépelés mentődik és a kijelölés megszűnik, lejáratkor a sáv eltűnik, előadás közben a sáv az előadásé alatt áll; egységteszt a szerveroldalt ellenőrzi.
+ Valódi AI-klienssel (Claude Code / Codex): „Formázd az aktuális doboz szövegét”, „Rendezd sorba a kijelölt dobozokat”, „Kérd el XY-tól és színezd át a dobozokat”.

### MCP: központi végpont, egy token (`server/docs/mcp-kozponti-vegpont-plan.md`, 2026-12-10)
+ Éles próba a frissítés után: token a Fiókom → AI-hozzáférés oldalon, Claude Code / Codex a `https://<szerver>/mcp` címmel; `browse ""`, egy lap áthelyezése két saját projekt között, a projekt AI-kapcsolója a Projekt beállításaiban. A régi (`?mcp=`) kapcsolatokat a kliensekben törölni kell.
- Később: OAuth a webes klienseknek (claude.ai, ChatGPT), `import_graph`, `mcp.szerver.com` a Vaporban (proxy nélkül), sablonok.

### MCP: félretett fejlesztések és javítások (2026-12-10)
* A tanulmány többi javaslata nem készül el (döntés 2026-12-10): törlő eszközök kapcsolója és napi keret tokenenként, MCP Apps. Ha később mégis kell, újra megbeszélendő.
+ Éles próba: a `FlexPont/Adatmodell` lap ismétlődő kódjainak példánnyá tétele (`read_sheet` `duplicates`, majd `edit_sheet` `update` `instance_of`, előbb `dry_run`).
+ Szemmel megnézni: a név és a megjegyzés színe sötét / világos konténerben, konténerből kilógó doboznál (szerkesztő és szerveres kép).
* Oldalt kilógó doboz neve / megjegyzése: a sor egy színt kap (a doboz közepe dönt), a kilógó fele rosszul olvasható lehet; megoldás csak szövegkörvonallal volna, annak rajzolási költsége van – döntés kell, megéri-e.
+ Húzásindulási mérés (`chrome-dragdelay.mjs`) a soronkénti névszín után.
- Új doboz meglévő konténerbe (`add_to_sheet` `inside`): az elhelyezés egyszerű (a meglévő tartalom alá); élő szerveren nincs kipróbálva.
+ Szemmel és méréssel: a bekötött vonal a doboz fölötti név / alatti megjegyzés külső szélénél áll meg (szerkesztő és szerveres kép egyezése, ferde és íves vonal, konténer tetejére kötött vonal); utána húzásindulási mérés (`chrome-dragdelay.mjs`), előtte szólni kell.

### MCP: Log-feladatok (2026-12-09)
+ Valódi klienssel (Claude Code / Codex) kipróbálni: feladat felvétele a Logból, jelentés, elvégzettre állítás, visszakérdezés.
+ A Log „Folyamatban” állapota szemmel: szűrő, a két gomb („Folyamatban”, „Vissza nyitottra”), a jelvény színe világos / sötét témában.
+ Mermaid bemenet valódi klienssel: az AI által írt ábrák (folyamatábra subgraphokkal, gondolattérkép, állapotdiagram) elrendezése szemmel; mely Mermaid-elemek hiányoznak a gyakorlatban. A rétegzett (`layered`) elrendezés szemmel: kereszteződések, a visszamutató vonalak útja, széles rétegek.

# Google-bejelentkezés (`server/deploy/GOOGLE.md`)
+ Google-profilkép, meghívás, admin Jelenlévők (`server/docs/google-avatar-plan.md`): böngészős átnézés helyben – két felhasználó (egyiknek `./run.sh photo NÉV kep.jpg` képpel), meghívás szerkesztőből és oldaltérképre, vendég kurzora sorszámmal, Fiókom „Google-profilkép” gombja, admin Jelenlévők frissülése.
- Google-profilkép: Chrome-próba két felhasználóval a `projects/test/avatar` mappában (kérésre; a terv 5. fázisa).
+ Google-profilkép: a valódi Google-folyamat kézi próbája (első belépés után a fotó lesz az avatar, a Google egyszeri hozzájárulási ablaka a meglévő fiókoknál).
+ Éles beállítás és első próba valódi Google OAuth-klienssel: a `client_secret_….json` két értéke a `/var/lib/thinknodes/thinknodes.env` fájlba, újraindítás, Google-fiók összekötése (Fiókom vagy adminoldal), belépés a Google-gombbal.
