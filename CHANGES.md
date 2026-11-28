# Változások

## 2026-11-28 – Rendszeraudit 3–4. csomag: az audit minden tétele kész

- **B7:** a csomag- és a webarchívum-feltöltés törzse folyamként érkezik; a munkamenet, a CSRF és a jog a beolvasás előtt dől el.
- **B8:** jelszópróba-korlát (`PasswordAttempts`) a bejelentkezésen és a lap-, prezentáció- és csomagfeloldáson: csak a sikertelen próba fogy (címenként 10 / perc, célonként 20 / perc), utána 429, a jelszó meg sem vizsgálódik.
- **B9:** linkelőnézet: elérhetetlen oldalnál nincs lemezbejegyzés, a tár legfeljebb 5000 bejegyzés (30 napnál régebbiek törlődnek), új cím kérőnként 30 / perc.
- **B10:** kijelentkezéskor a munkamenet résztvevői minden szobából kiesnek (WebSocket bezárul, csevegés sem jut el hozzájuk).
- **B11:** az előkészített export letöltésekor a lejárat (1 óra) és a projektjog is ellenőrződik.
- **F1:** rajzeszköz-üzenetek kerete a szerveren (20 / mp résztvevőnként); a kliens küldőnként legfeljebb 64 vonást tart, a pont nélkül félbemaradt vonás törlődik.
- **F2:** kijelentkezéskor a keresési előzmény törlődik a böngészőből.
- **Indítás:** új `--secure-cookies` (HTTPS-t lezáró proxy mögött); a `--test` alapból csak 127.0.0.1-en figyel, nyitott címen figyelmeztet.
- **Működési hibák:** a szövegfájl-mentések laponként sorban futnak; a csomagimport befejezése ismételhető; a chat olvasottsága fiókonként; az adminűrlap kitöltés közben nem cserélődik le.
- **Teljesítmény:** változatlan lapnál a mappa bejárása kimarad; átfedésvizsgálat rácsindexszel (2,55 → 0,44 ms); Markdown-sorközök bináris kereséssel; a megtekintő az azonos grafikonforrást egyszer tölti le; a chatelőzmény a fájl végéről; a kódelőnézet csak a fájl elejét olvassa; az SVG-beágyazás mérethatára beolvasás előtt.
- **Tesztek:** `AuditFixTests` bővítve, `ProjectPackageTests` (ismételt befejezés); az ingadozó `idleHoldsCanBeTakenAndDisconnectedPeersLeave` bő időtartalékkal. `test.sh --all` kétszer zöld (Swift 182). Valódi Chrome-ban füstpróba (szerkesztő, megtekintő grafikonokkal, admin); a kézzel nézendők a BUGS-ban. Szkriptverziók: editor.js v=117, viewer.js v=36, chat.js v=3, laser.js v=2, header-fit.js v=3, admin-avatars.js v=2. CODEX.md (csak a lezárás maradt), README (kapcsolók), run.sh súgó, BUGS, DONE frissítve.

## 2026-11-28 – Rendszeraudit 2. csomag (B4, B5): az előnézetek hálózati kijáratai

- **B4 – linkelőnézet:** a `checkPublic` visszaadja az ellenőrzött címet, és minden kérés (átirányítási lépés) saját kliensen fut, a gépnév erre a címre rögzítve (`dnsOverride`); egy közben belső címet adó névszerver (DNS-rebinding) sem viheti a kérést belső gépre. A tanúsítványt a kliens a gépnévre ellenőrzi.
- **B5 – képernyőkép-Chromium:** hálózat nélkül fut (`WebScreenshot.offlineArguments`: nem létező proxy, loopback-kivétel nélkül, névfeloldás nincs, WebRTC csak proxyn át); a feltöltött oldal nem érheti el a szervergépről elérhető szolgáltatásokat. A .web mappa saját fájljai betöltődnek; a CDN-ről töltött szkript, stílus és betű a bélyegképen nem jelenik meg.
- **CODEX.md:** a kész, ellenőrzött tételek (B1–B6) kikerültek; csak a nyitottak állnak benne.
- Tesztek: `AuditFixTests.linkPreviewConnectsToTheCheckedAddress` (helyi szerver sosem feloldható `.invalid` néven, a rögzített címen), `screenshotBrowserRunsOffline`; kézzel helyi Chromiummal és figyelő szerverrel (kapcsolók nélkül 3 kérés célba ért, velük egy sem). `test.sh --all` zöld (Swift 172). Élesben (Linux, systemd) nincs kipróbálva. BUGS, DONE frissítve.

## 2026-11-28 – Rendszeraudit 1. csomag (B1, B2, B3, B6), hibatűrő JS-tesztek, gestures.mjs a gyors eszközökön

- **Audit** (`CODEX.md`, új): internetbiztonsági és működési átvizsgálás; ebből javítva:
  - **B1:** a „Megtekintéshez is szükséges bejelentkezni” kapcsoló központilag az `accessLocked`-ben; névtelen látogató a publikus projektben sem tehet fájlt publikussá és nem tehet lomtárba (`setFilePublic`, `trashTarget`, `/api/release`). A publikus fájl és a publikussá tett .web továbbra is belépés nélkül olvasható.
  - **B2:** a jelszavas projekt .web prezentációját publikussá tenni / lomtárba tenni csak feloldás után lehet (`canManage(unlocks:)`).
  - **B3:** kijelentkezés után egy közben futó kérés (pl. jelenlét long-poll) nem hozza létre újra a munkamenetet (`FileSessions.updateSession`).
  - **B6:** táblázatban a `ROUND` jegyszáma ±308-ra korlátozva, a dátumformátum 0001.01.01. … 9999.12.31. között, különben #NUM! – a Swift `Int(…)` eddig leállíthatta a szervert (Swift és JS motor egyezően).
  - A többi tétel (B4–B5, B7–B11, F1–F2, működési hibák, teljesítmény) nyitott (BUGS).
- **Hibatűrő JS-tesztek:** `Tests/Editor/soft-assert.mjs` – a sikertelen ellenőrzés feljegyződik és a teszt fut tovább, a végén összesítés és 1-es kilépési kód; `step()` szakaszok kivétel és időtúllépés után is továbblépnek. Minden assert-es JS-teszt erre áll át.
- **`gestures.mjs`:** 33 szakaszra bontva, a megszűnt tulajdonságpanel helyett a gyors eszközökön (jobb kattintás) és a vásznon szerkesztő mezőkön; a hamis DOM bővítve (`hasAttribute`, `contains`, típusonként több ablakfigyelő); a csak a panelhez vagy régen megszűnt gombokhoz tartozó ellenőrzések törölve.
- **`test.sh`:** a több témához tartozó teszt csak egyszer fut (eddig négy JS-teszt kétszer, ugyanabba a naplóba); az AuditFixTests, ExportTests, StaticBoxesTests és YouTubeTests témát kapott.
- Tesztek: `AuditFixTests.swift` (új), `TableFixtures` szélsőértékek; `test.sh --all` zöld (Swift 170; az időzítésfüggő `idleHoldsCanBeTakenAndDisconnectedPeersLeave` egyszer bukott, újrafuttatva átment). Böngészőben nincs kipróbálva. README, BUGS, DONE frissítve.

## 2026-11-28 – Log: biztonsági javítások, Log a projektcsomagban, Chat → Log, a régi napló megszűnt

- **Biztonsági javítások** (`server/docs/AUDIT.md`, mind elkészült): K1 a tagok / adminok neve és a csoportok tagsága csak írási joggal megy ki; K2 kérés-korlátozás (`TrackRateLimiter`: írás 30 / perc 10-es löket, saját állapot 120 / perc, 429; WebSocket legfeljebb 1 feliratkozás / mp késleltetve, 50 projekt); K3 1 MB / ticket; K4 jog- és fiókváltozáskor (`Collaboration.onAccessChange`) bomlanak az élő Log-kapcsolatok, kijelentkezéskor a munkamenetéi; A1 `nosniff`; A2 a `.log` almappái és a `.log-inbox` sem lehetnek hivatkozások; A3 új fiók neve nem egyezhet Log-csoport nevével; A4 említés csak ismert névre; A5 címkeindex a lapfájlok módosítási ideje szerint (`TagIndex`); A7 csak a saját függő változás megy ki; I1 az összetett emojik megmaradnak (csak az irányváltók és a láthatatlan szóközök esnek ki); I3 `THINKNODES_PUBLIC_ORIGIN`.
- **Projektcsomag (I2):** az export viszi a Logot (ticketek, lomtár, csoportok; index és olvasottság nem); új projektként importálva ellenőrzött beolvasással kerül át (csak érvényes ticketek és csoportok).
- **A régi napló megszűnt (A6):** `ProjectLog.swift`, `naplo.js`, `/_naplo`, `/api/log`, a régi CSS és teszt törölve; a `.naplo.json` adatfájlok a projektekben maradtak.
- **Csevegésből a Logba:** a csevegő „Logba” gombja / az üzenet „→ Log” művelete kijelölő módba vált (több üzenet is), majd kis ablak: új ticket (típus, szerkeszthető cím) vagy hozzászólás egy meglévő tickethez; a szövegbe idézetként kerülnek az üzenetek az eredeti szerzővel és időponttal.
- Tesztek: `TrackSecurityTests` (javítások a szerveren, beállított eredet), `TrackTests` (korlát, méret, symlink-almappa, említés, emojik, függő változások), `ProjectPackageTests.packageCarriesTheProjectLog`; 167 Swift-teszt sikeres (az időzítésfüggő `idleHoldsCanBeTakenAndDisconnectedPeersLeave` egyszer bukott, újrafuttatva átment). Valódi Chrome-ban a Chat → Log és a Log oldal kipróbálva; a K1 olvasói nézet, a 429-es üzenet és a K4 újracsatlakozás böngészőben nincs megnézve (BUGS). THINKTRACK.md, AUDIT.md, README, TODO, BUGS frissítve.

## 2026-11-28 – NCurses téma (DOS / ncurses szöveges képernyő)

- **Új téma:** `NCurses` (id 8, `Public/themes/NCurses.json`, csak sötét mód), `effects: "terminal"`. Négy paletta: DOS (kék asztal, szürke ablakok, CGA-színek), Commander, Foszfor, Borostyán. Fix szélességű betű, szögletes dobozok, pontrács.
- **Dobozok:** a belső keret egyetlen path, karakterek nélkül: lekerekített doboz egy vonal kerek sarokkal (╭─╮), téglalap dupla vonal (╔═╗), ellipszis és sokszög dupla, befelé tolt kerettel (`insetPolygon`). Kemény, elmosás nélküli árnyék csak a Kiemelésen (tömör; kijelölve kicsit távolabb) és kicsi, 75%-os a saját kijelölésen. A letöltött SVG ugyanígy rajzol (`Rendering.swift terminalFrame`, `elevationShadow`).
- **Kijelölés:** a saját kijelölés a keret színe és a kis árnyék; más felhasználó kijelölése körbefutó szaggatott keret az ő színében (pulzálás helyett, a Kiemelés árnyéka fölött), vonalon a vonal irányába forgatott kerettel (`wireFrame`).
- **Felület:** az egész szerkesztőoldal DOS-stílusú (`:root[data-terminal]`, a paletta színei CSS-változókban): dupla keretes panelek, 75%-os kemény árnyékok, a fejléc csoportjai, az eszköztár és a jelenlévők sora egyforma 44 px-es sáv; a fejléc kerete nem foglal helyet, így a `header-fit.js` nem tördeli.
- **Javítás:** a szerver a csak sötét módú témában a tinta „light” változatát is jelöltnek veszi (olvasható szöveg a világos ablakon, mint a szerkesztőben; `Theme.swift painted`).
- `effects` sémája bővítve, `themes.md` „NCurses” fejezet, `ThemeTests.ncursesThemeDrawsShapeFramesAndHardShadow`; `app.css` v=88, `editor.js` v=115. A teljes készletből csak az `idleHoldsCanBeTakenAndDisconnectedPeersLeave` bukik (témától független).

## 2026-11-28 – Log: biztonsági tesztek és átvizsgálás

- **Átvizsgálás** (`server/docs/AUDIT.md`, „Log (ThinkTrack)”): magas kockázatú hiba nincs; javaslatok súlyosság szerint: K1 tagok és adminok neve nyilvános projektnél, K2 kérés-korlátozás hiánya, K3 írás-erősítés nagy ticketnél, K4 WebSocket jogai kijelentkezés után, A1–A7 alacsony, I1–I3 funkcionális / info; javasolt sorrenddel. A javaslatok a TODO-ban.
- **Tesztek:** `TrackSecurityTests.swift` (új: hozzáférés privát / nyilvános / jelszavas projektnél, vendég, CSRF, útvonal-trükkök, méretkorlát, tárolt HTML, „Vissza” cím, WebSocket-eredet), `TrackTests` (láthatatlan és irányváltó karakterek, felhasználónév- és fájlellenőrzés); `test.sh track` bővítve. 159 Swift-teszt sikeres.
- A WebSocket eredetellenőrzése külön függvényben (`TrackLive.sameOrigin`), a működése nem változott. THINKTRACK.md hivatkozik az átvizsgálásra.

## 2026-11-28 – Log: lomtárba csak a szerző és az admin

- Lomtárba tenni és visszaállítani csak a ticket szerzője és az admin tud (a szerver ellenőrzi; a projekt tulajdonosa sem, ha nem ő írta); másnak a „Lomtárba” / „Visszaállítás” gomb meg sem jelenik (`TrackSnapshot.admin`). A végleges törlés szabálya változatlan (tulajdonos, admin, csak lomtárból).
- Tesztek igazítva (`trackTrashRestoreAndPurge`, `trackHistoryCollapsesUntilTheUserLeaves`); 154 Swift-teszt sikeres. THINKTRACK.md frissítve.

## 2026-11-28 – Log: jóváhagyás, változásnapló, szekciók, reakciók

- **Állapotok:** minden típusra ugyanazok: nyitott → elvégezve → jóváhagyva (csak elvégzettből; a szerző, a tulajdonos vagy az admin), inaktív, bármelyikből újranyitható. Az újranyitott (és most nyitott) ticket rétegzett kártyaként látszik (két lap a jobb oldalon).
- **Változásnapló** (külön szekció a hozzászólások alatt): automatikus, nem törölhető, nem rövidül; minden változás, a hozzászólás írása / szerkesztése / törlése és a reakciók is. Csak a végleges változás kerül bele: a felhasználó változásai a ticket elhagyásakor (másik ticket, lista, lap bezárása) mezőnként összevonva íródnak be, ami közben visszaállt, kimarad (`TrackHistory`, `leave` művelet); ha más módosítja a ticketet, vagy 10 perc eltelik, magától véglegesedik.
- **Reakciók:** 👍 👎 ❤️ 😄 😮 😢 🎉 ❓ ❗; felhasználónként egy, saját ticketre és hozzászólásra nem lehet reagálni.
- **Lista:** két szekció elválasztó vonallal (alul, összecsukhatóan a jóváhagyott és az inaktív ticketek és az olvasott megjegyzések), az állapotszűrő alapértéke „Minden állapot”; típusfelirat helyett a színes csík; bal oszlopban az olvasatlan jele (szem) és a fontos jele (csillag); jobb alul a reakciók és a hozzászólások száma; az olvasott ticket háttere halványabb; a címzettek (csoport 👥 jellel) a ticketen is látszanak.
- **Megnyitott ticket:** a típuscímke jobb fent, minden gomb ikonnal, nagyobb térköz a szöveg körül, a címzettválasztóban külön a csoportok és a felhasználók; új bejegyzésnél a Cím mező kap fókuszt, Enterre a Leírásra ugrik, üres címmel nem lehet közzétenni. A cím legfeljebb 128 karakter (a régi hosszabbak betöltéskor levágódnak).
- **Az elrejtés megszűnt** (modul, tárolás, felület). Az ikonok és az avatarok beágyazva rajzolódnak, így újrarajzoláskor nem villognak.
- `.claude/launch.json`: új `thinknodes-debug` beállítás (debug build, teszt mód nélkül).
- Tesztek: `ThinkTrackTests` bővítve (jóváhagyás, címkorlát, összevonás, lejárat, reakciók, újranyitás); 154 Swift-teszt sikeres (az időzítésfüggő `idleHoldsCanBeTakenAndDisconnectedPeersLeave` egyszer bukott, újrafuttatva átment). Valódi Chrome-ban végigpróbálva. THINKTRACK.md, README, TODO frissítve.

## 2026-11-28 – YouTube-videó linkes dobozban

- **Felismerés:** a külső linkes doboz, ha a cím YouTube-videó (youtube.com/watch?v=, youtu.be/, /shorts/, /embed/, /live/), a videó bélyegképét és egy lejátszás gombot mutat (`Public/youtube.js`, `Sources/ThinkCore/YouTube.swift`, közös esetek: `Tests/Fixtures/youtube.json`). A vágólapról beillesztett vagy behúzott YouTube-cím 16:9-es (320 × 180) dobozt ad.
- **Lejátszás:** a gombra kattintva a dobozban a YouTube beágyazott lejátszója fut (`youtube-nocookie.com`, automatikus indítással), bezáró gombbal; egyszerre csak egy videó szól (egy másik indítása az előzőt leállítja, a hangdobozokat szünetelteti). CSP: `frame-src https://www.youtube-nocookie.com`.
- **Bélyegkép a lap mappájában** (`.youtube/<azonosító>-<méret>.jpg`, `/api/youtube/<lap>`): csak az első megjelenítéskor töltődik le, átméretezéskor csak akkor újra, ha a doboz nagyobb képet kíván (`mq` 320 × 180 / `max` 1280 × 720). A szerver csak a lapon linkelt videóhoz tölt le (a linkelőnézet biztonságos HTTP-kliensével).
- **Önálló SVG:** a letöltésben és az előnézetben (főoldali kártya is) a bélyegkép beágyazva, rajta lejátszás jel; a külső linkes dobozok a letöltött SVG-ben kattinthatók (új lapon nyílnak). A linkfelirat betűje az önálló SVG-ben a rendszerbetű.
- Tesztek: `YouTubeTests.swift` (felismerés, tárolás, jogosultság, előnézet, letöltés), `youtube.mjs`; 148 Swift-teszt sikeres. Valódi Chrome-ban a `Test/Youtube` lapon: lejátszás, videóváltás, bezárás, beillesztés, letöltött SVG, librsvg-előnézet. node-types.md („YouTube-videó”), README, TODO, BUGS frissítve.

## 2026-11-28 – Log (ThinkTrack): projektenkénti hibakövető és üzenőfal

- **Új modul (`server/Sources/ThinkTrack`, csak Foundation, más rendszerbe is átvihető):** ticketek hat típussal (hiba, figyelmeztetés, ötlet, kérdés, megjegyzés, feladat), fontos és rögzítve jelzővel, határidővel, felelőssel, címzettekkel (felhasználók és projektenkénti csoportok); állapot (nyitott / elvégezve / inaktív, újranyitható), lomtár, végleges törlés csak a tulajdonosnak és az adminnak; egy közös hozzászólás-folyam ticketenként, reakciók, változástörténet; személyes elrejtés, olvasatlanná tétel, „Mind olvasott”.
- **Jelölések a szövegben (Markdown):** `#címke`, `#12` (ticket), `@név` / `@csoport`, `@/lap`, `@/lap#doboz`, `@/lap@x,y[,nagyítás]`; a szerkesztő a dobozra áll, illetve a pontot teszi középre. Dobozcímkék (`Idea.tags`) a gyors eszközökkel („Címkék”, „Log-hivatkozás másolása”); a `#címke` a címkézett ticketeket és dobozokat is mutatja.
- **Tárolás a projekt `.log/` mappájában:** ticketenként egy fájl, memóriabeli index (halasztott írás, betöltéskor egyeztetés, sérülésnél újraépítés), felhasználónkénti olvasottság, különbséggel frissülő számlálók, első kereséskor felépülő keresőszöveg, projektenkénti zár.
- **Felület:** `/<projekt>/log` (a projekt gyökerében a `log` allapnév foglalt); széles képernyőn két sáv (lista és kiválasztott ticket), mobilon külön oldalak; a kártyák bal oldali csíkja a típus színe. Élő számláló (új · neked szól) a fejlécben, a projektkártyákon és a szerkesztőben; WebSocket, csak változáskor küld, nyugalomban nincs forgalom.
- **Postafiók (`TrackInbox`, `projects/.log-inbox/`):** a főoldal felhasználónkénti összesítőből kapja a számlálókat, egyetlen projekt naplóját sem tölti be hozzá; levélküldés később ráköthető (`onChange`).
- Tesztek: `Tests/ThinkTrackTests` (csak a modul) és `TrackRoutesTests` (jogok, CSRF, útvonal, címkék); `test.sh track`. A teljes Swift-készlet zöld (az időzítésfüggő `idleHoldsCanBeTakenAndDisconnectedPeersLeave` egyszer bukott, újrafuttatva átment). Valódi Chrome-ban két felhasználóval végigpróbálva; Safariban és release buildben nem. Dokumentáció: `server/docs/THINKTRACK.md`, README, node-types.md, TODO, BUGS. A régi napló (`/_naplo`) még megvan, törlése döntésre vár.

## 2026-11-28 – Hangdoboz: a hang hossza a letöltött SVG-ben és az előnézetben

- A lejátszó ideje a szerkesztőhöz hasonlóan „0:00 / hossz” (eddig csak „0:00”). A hosszt a szerver a fájl fejlécéből olvassa, dekódolás nélkül (`Sources/ThinkCore/AudioDuration.swift`): WAV (`data` / bájtsebesség), MP3 (Xing / Info / VBRI keretszám, különben CBR bitráta, ID3v2 / ID3v1 átugorva), Ogg Vorbis és Opus (utolsó lap pozíciója), FLAC (STREAMINFO), MP4 / M4A (`mvhd`), nyers AAC (ADTS keretek). A hossz a fájltartalmakkal együtt jut a rajzolóhoz (Model `textContents`).
- Teszt: `audioDurationsComeFromHeaders` – minden formátum egy 2,5 mp-es ffmpeg-mintán (`Tests/Fixtures/audio`, összesen ~60 KB); 129 Swift-teszt sikeres. Valódi Chrome-ban: a Minimalist és a WhiteBoard hangdoboza „0:00 / 0:01” (mint a szerkesztőben).

## 2026-11-28 – Letöltött SVG és előnézet: minden doboz natív SVG-ként

- **Hiba:** az előnézeti képeken (főoldali kártya, munkalap-előnézet) a táblázatok, a szöveg- és kódfájlok, a képek és a grafikonok hiányoztak, a letöltött SVG pedig nem egyezett a szerkesztővel: a fájldobozok és a grafikon `foreignObject`-be ágyazott HTML-ként, stíluslap nélkül kerültek a fájlba (a librsvg ezt nem rajzolja, a böngésző stílus nélkül rajzolta, a grafikon üres volt).
- **Új rajzoló (`Sources/ThinkCore/StaticBoxes.swift`):** az önálló SVG-ben (letöltés, előnézet) minden doboz tiszta SVG. Táblázat és CSV: cellánként `<text>` a szerkesztő oszlopszélességeivel, sormagasságával, rácsával, fejlécével és cellastílusaival, „…”-os rövidítéssel, a cellaszöveg oszloponként levágva, csak a dobozba eső (mentett görgetés szerinti) sorok; „Tartalom a dobozhoz”: ugyanez skálázva. Szöveg- (.md) és kódfájl: soronként, a szerkesztő betűjével, sorközével és tördelésével, a kódszínek kiszámolt (oklab) színként. Grafikon: a `chart.js` Swift-párja (d3 skála és tengelyosztás, magyar számformátum). Kép: `<image>`; hang, dokumentum, fájlnév, link, megjegyzés: SVG-rajz és beágyazott ikon. Betűszélesség: a rendszerbetű (SF Pro Text) Chrome-ban mért táblázata.
- **Előnézet:** a dobozok képei beágyazva (képenként 1,5 MB, összesen 6 MB alatt); a megosztott szövegfájlok is betöltődnek. A beágyazott füzetlap- és kód-CSS megszűnt (nincs rá szükség).
- **Méret:** közös betű- és színattribútumok csoportszinten, rövid számok: a nagy táblázatos lap letöltése 360 → 335 KB; a megtekintő oldal (interaktív) HTML-es marad.
- Tesztek: `StaticBoxesTests.swift` (új), a HTML-es elvárások átírva (RenderingTests, ExportTests, WorksheetTests); 128 Swift-teszt sikeres. Valódi Chrome-ban dobozonként összevetve a szerkesztővel (világos és sötét mód, Minimalist, WhiteBoard, nagy táblázatos lap), librsvg-vel a főoldali kártya. node-types.md („Önálló SVG”), README, TODO, BUGS, DONE frissítve.

## 2026-11-28 – Konténer húzása drága témában: húzási réteg

- **Húzási réteg (`DragLayerSvg`):** drága témában (Liquid Glass, üveg) a húzott konténer a tartalmával a húzás elején egy külön, saját rétegű SVG-be kerül a vászon fölött (ugyanabban a vászonrétegben, ugyanazzal a nézettel); képkockánként csak a réteg CSS-transzformja változik, a GPU tolja, nincs újrafestés. A modell (a konténer helye is) a mozdulat végén íródik; a csoporthoz kötött vonalak a fő jelenetben maradnak. Kapcsoló: `lift` (`"layer"`, `"dom"`, `false`).
- Mérés (valódi Chrome, Liquid Glass, 151 dobozos konténer): húzás közben 744 → 18 ms / képkocka (1 → 55 fps); az indulás (~0,27 s) és az elengedés (~0,4 s) egyszeri akadása nyitott (TODO). Safariban nincs mérve. PERF.md, TODO, BUGS frissítve.

## 2026-11-28 – Struktúra-konténer: összecsukás, rátakarás jelzése, objektum mindig egymás alatt

- **Összecsukás (`collapsed`):** a struktúrán belüli konténer vagy maga a struktúra a gyors eszközökkel összecsukható (`structure-collapse`): csak a neve és egy összegzés látszik („▸ 12 elem”, „mező”, Swift-structnál „tag” és a protokollok), a tartalma nem rajzolódik (szerkesztő: `hiddenNodes`; szerver: `collapsedView`), a rejtett dobozokra mutató vonalak a konténerhez futnak; az adat és a vonalak a modellben változatlanok. Swift-modell: `collapsed` mező.
- **Rátakarás jelzése:** csak az élő adatkapcsolatú struktúra-konténeren (sima dobozon / konténeren nincs): ha más dobozra lóg, a jobb felső sarkában figyelmeztető jel, a súgója a rálógó dobozok neve (csak a szerkesztőben).
- **Elrendezés:** objektum / struct elemei mindig egymás alatt, a kód sorrendjében, akkor is, ha a konténer szélesebb (a fölösleg üres); csak a tömb tölti ki a helyet (közel 1:1 rács, soronként balról jobbra; átméretezve annyi oszlop, amennyi elfér).
- Tesztek: `structure-boxes.mjs` (összecsukás, elrendezés), Swift `RenderingTests` (collapsedView). Valódi Chrome-ban rövid próbával ellenőrizve. node-types.md, TODO, BUGS frissítve.

## 2026-11-27 – Közös szerkesztés: szakadt kapcsolat gyors felismerése, tétlen foglalás átvétele

- **Szakadt kapcsolat:** a bezárult WebSocket után a türelmi idő (10 mp) elteltével, ha a résztvevő nem csatlakozott újra és nem kérdezett le, kiesik, és a foglalt doboza felszabadul (ütemezett ellenőrzés; a többiek hosszú lekérdezése azonnal visszatér). Eddig csak 45 mp csend után (a hirtelen bezárt / összeomlott böngésző „szellem-résztvevőként” foglalva tartotta a dobozt).
- **Tétlen foglalás:** a szerver nyilvántartja a résztvevők utolsó tevékenységét (egér, billentyű, görgetés, érintés – a kliens legfeljebb 10 mp-enként jelzi a WebSocketen –, kijelölés, mentés, mozgatás, cellakijelölés). Aki legalább 1 perce fog egy dobozt és azóta tétlen, annak a doboza kijelöléssel átvehető; a résztvevők listájában `idle`, a szerkesztő nem tekinti foglaltnak. A régi gazda egyszer értesül (`lost`), a fogása, kijelölése és szerkesztése megszűnik.
- Teszt: `idleHoldsCanBeTakenAndDisconnectedPeersLeave` (Swift, rövidített időkkel). Valódi Chrome-ban két böngészővel: összeomlott fül foglalása 20 mp alatt felszabadult; tétlen foglalás ~60–65 mp után átvehető, értesítéssel. README („Közös szerkesztés”), BUGS → DONE frissítve.

## 2026-11-27 – Struktúra-konténer: Swift-forrás, JSON-típusjelek, nil / null, új elrendezés, formázás átméretezéssel

- **Swift-forrás (`.swift`, csak olvasás):** saját elemző (`swiftTree`: kommentek, szövegliterálok interpolációval / többsoros / nyers, zárójelezés). Egyetlen felső szintű struct: maga a konténer a struct (név, protokollok); több: külön konténerek. Beágyazott (és bővítményben megadott) struct a szülője konténerében. Tulajdonság → doboz `let` / `var` jellel, „Típus = alapérték” (típus nélkül a literálból); számított tulajdonság (`ƒ`) és függvény (`func`, az aláírás) szaggatott kerettel; a képletben / törzsben használt tagoktól feléjük, a struct típusú tulajdonságtól a struct konténeréhez halvány, pontozott nyíl (kezelt vonalak, `structureEdgeId`). `static`, `init`, figyelők nem jelennek meg.
- **JSON-típusjelek:** szám → `Int` / `Double`, `true` / `false` → `Bool` (halvány jel a név előtt, típusszín); a számok forrásbeli alakja (39.10, nagy egész) megmarad és úgy íródik vissza (`RawNumber`).
- **Swift-típusváltozatok** a típusszavak közt: `Int8`…`UInt64`, `Float16`/`32`/`64`/`80`, `CGFloat`, `Decimal`, `Character`, `Substring` (a család színével); a `structure-types.json` saját típusai is számítanak.
- **nil / null:** JSON `null`, Swift `= nil` és alapérték nélküli opcionális `var`: üres (csak keretes) doboz, dőlt szöveg.
- **Elrendezés:** objektum / struct egymás alatt, forrássorrendben (túl magasnál újságszerűen több oszlop); tömb közel 1:1 rácsban, soronként balról jobbra; Swift számított tagok és függvények jobb oldalt, a használt tag magasságában. A köztes rombusz alak megszűnt (automatikusan dobozzá válik).
- **Formázás átméretezéssel:** a struktúrán belül átméretezett konténer vagy doboz megtartja a méretét (`layoutWidth`, `layoutHeight`; a felesleges hely marad), és az elrendezés azonnal újraépül hozzá (oszlopszám, tördelés); egyetlen belső konténer kitölti a külsőt. „Automatikus elrendezés” gomb (`structure-auto`): a kézi méretek törlése.
- **Doboz neve:** halvány jel a név előtt (`nameNote`), név nélkül is; szaggatott keret (`computed`). Swift-modell: `nameNote`, `computed`, `layoutWidth`, `layoutHeight` mezők ellenőrzéssel; Rendering.swift: a jel és a szaggatott keret; `.swift` is struktúra-forrás.
- Az ujjlenyomat verziója a generálási szabályokkal nő („structure:8”): a meglévő konténerek betöltéskor újraépülnek. Tesztek: `structure-boxes.mjs` (Swift-elemző, típusjelek, elrendezés, átméretezés), `box-names.mjs` (jellel), Swift `RenderingTests`. Valódi Chrome-ban rövid próbákkal ellenőrizve; Safariban nem. node-types.md, README, CHANGES / BUGS / TODO frissítve.

## 2026-11-27 – Struktúra-konténer kétirányú: doboz neve (kulcs) és szövege (érték), típusszínek, gyorsabb konténerhúzás

- **Doboz neve (`name`, Swiftben `Idea.boxName`):** a doboz fölött, mint a fájlnév; legfeljebb 255 karakter, egy bekezdés, tördelve, a szöveg igazításával (sorkizárás nélkül). SVG-szöveg; a tördelés a szerkesztőben (geometry.js `nameLayout`) és a szerveren (Rendering.swift `nameLayout`) azonos, közös teszt: `Tests/Fixtures/box-names.json`. Szerkesztés: Shift + dupla kattintás vagy a gyors eszközök „Név szerkesztése” gombja; a kereső és az akadálymentes felirat a nevet mutatja. hotkeys.json, útmutató frissítve.
- **Struktúra-konténer kétirányú (`Public/structure-boxes.js` újraírva):** név = kulcs, szöveg = érték; konténer `list` jelzővel: `{}` objektum / `[]` tömb (halvány jel a név után, váltható). Érték: szám, `true` / `false`, `null`, idézőjelben szöveg. Szinkron csak jóváhagyáskor: a forrás felől a kódszerkesztő elhagyásakor (vagy más mentése után), a dobozok felől a szöveg / név jóváhagyásakor, doboz hozzáadásakor / törlésekor; gépelés és húzás közben nem. A dobozokból írt JSON a forrás behúzását követi; `structure: {digest, boxes}` ujjlenyomatok, nincs oda-vissza ping-pong.
- **Párosítás és helyben frissítés:** a meglévő dobozok a szülő és a kulcs (tömbben az elem neve / értéke vagy helye) szerint kapják meg az új tartalmat; az azonosító, a vonalak, a kézi szín és betűbeállítás marad; csak a változott mezők íródnak. A `generated` mező megszűnt.
- **Típusszavak:** Int, Float, Double, Bool, String, Date, URL, UUID, `T?`, `[T]`, `[K: V]` értéknél a doboz az alaptípus színét kapja (`Public/structure-types.json`, szerkeszthető).
- **Mentés .json fájlba:** bármely konténerből új .json fájl, kétirányúan bekötve. A konténer neve a fájlnév; létrehozáskor szabad helyre kerül.
- **A dobozleíró séma (stílusmezőkkel) megszűnt:** a kétirányú kapcsolattal nem írható vissza veszteség nélkül (TODO).
- **Konténer húzása:** legalább 4 tagú csoportnál a tartalom közös eltolással mozog (DOM-transzform, Vue-újrarajzolás nélkül; kapcsoló: `lift`). Chrome, 151 doboz, ThinkDefault: 53 → 59 fps. Liquid Glass témában 1–2 fps marad (GPU-raszterezés; PERF.md „Konténer húzása”, TODO).
- **Tesztek:** `structure-boxes.mjs` újraírva (oda-vissza alakítás, párosítás, típusok, elrendezés a nevekkel, korlátok), új `box-names.mjs` és Swift `boxNamesMatchSharedFixtures`, `structureContainerStoresNamedBoxesAndDrawsADataLink`. Chrome-ban (CDP) végigpróbálva; Safariban nem. Gyorsítótár-verziók: editor.js v108, app.css v76, viewer.js v33. node-types.md („Név”, „Struktúra-konténer”), README, PERF.md, TODO, BUGS frissítve.

## 2026-11-27 – Struktúra-konténer: doboz-konténer .json fájlból

- **Új modul (`Public/structure-boxes.js`):** a vonallal bekötött forrásfájlból valódi dobozok generálódnak a konténerben, a táblázat–grafikon párosítás mintájára. Felépítés: forrásformátum (`formats`, ma `.json`; később Swift struct) → köztes fa → elrendezés → dobozok. Bemenet: saját dobozleíró séma (`text | title, fill, textColor, shape, width, height, fontSize, bold, italic, align, layout, id, children`) vagy bármilyen JSON (objektum / tömb → konténer, egyszerű érték → doboz). Korlátok: 400 doboz, 8 szint, 600 karakter elemenként.
- **Stabil azonosítók és megőrzés:** a doboz azonosítója a konténerből és a JSON-beli útvonalból képzett hash (tömbben az elem neve, ha egyedi), így beszúrás / átrendezés után is megmarad a rá kötött vonal. Változatlan elemen (`generated` ujjlenyomat) a kézi szín, megjelenés és a szövegbe írt megjegyzés marad; változott elemen a kézi szín marad, a tartalom az új.
- **Szerkesztő:** „Doboz-konténer létrehozása” a .json doboz gyors eszközeiben és helyi menüjében (a konténer előre kiszámolt méretével szabad helyre kerül); gépelés közben (150 ms késleltetéssel, húzás közben nem) újragenerál, hibás forrásnál a dobozok maradnak; a konténeren Újragenerálás és Leválasztás. Egy konténerbe egy forrás köthető; a kapcsolat adatvonal (félkorong). A konténer fejléce a címketerület arányához igazodik, hogy a cím ne csússzon a gyermekek alá. Új ikon: `structure`.
- **Szerver:** `Idea.structure` (`{digest}`, csak `box`) és `Idea.generated` mező, ellenőrzéssel; `isDataLink` a .json forrás és a struktúra-konténer közti vonalat is felismeri (`isStructureSource`). `geometry.js` v37.
- **Tesztek:** `Tests/Editor/structure-boxes.mjs` (új `structure` téma a `test.sh`-ban), Swift `structureContainerStoresGeneratedBoxesAndDrawsADataLink`. Valódi Chrome-ban (CDP) végigpróbálva; Safariban nem. Dokumentáció: `docs/node-types.md` „Struktúra-konténer”, README; TODO / BUGS frissítve.

## 2026-11-27 – Telepítő szkriptek szétválasztva: update.sh frissít, build.sh csak fordít, daemon.sh cserél

- **update.sh (új):** csak `git pull` (fast-forward), a visszaállítás-ajánlattal; a régi build.sh-ból. A `daemon.sh` és a `run.sh --update` hívja.
- **build.sh:** csak fordít, a helyi fájlokból; a bináris a `.build/release/thinknodes`-ben (`--debug`: `.build/debug/thinknodes`) marad. A `--no-pull` megszűnt.
- **daemon.sh:** telepítés és frissítés: `update.sh`, `build.sh`, és csak sikeres build után a szolgáltatás leállítása, az új bináris áthelyezése a `server/thinknodes` helyre, indítás; sikertelen buildnél a futó szolgáltatás érintetlen. Ha a frissítéssel maga is változott, az új változattal folytatja. Új kapcsoló: `--no-pull`. A saját Swift-keresése és zárfájl-törlése kikerült (a build.sh-ban van).
- **as-owner.sh (új):** a root → checkout-tulajdonos átadás (runuser) egy helyen; az `update.sh` és a `build.sh` használja.
- **run.sh:** helyben a `.build/release/thinknodes`-t indítja; `--binary:PATH` kapcsoló (a systemd-unit így indítja a `server/thinknodes`-t); `--update`: `update.sh` + `build.sh`.
- `test.sh` a `--no-pull` nélkül hívja a build.sh-t; README, PERF.md, BUGS frissítve. macOS-en kipróbálva; Linuxon (root, systemd-csere) még nem.

## 2026-11-27 – build.sh root-ként: zárfájlok törlése, fordítás a checkout tulajdonosaként

- **build.sh:** Linuxon root-ként indítva törli a SwiftPM `/tmp`-beli zárfájljait (`…_.build*.lock`; a `thinknodes` felhasználó által hagyottakat a Fedora `fs.protected_regular` védelme miatt a root nem nyithatja meg: „invalid access to /tmp/_opt_ThinkNodes_server_.build.lock”). Ha a checkout nem a rooté, a tulajdonosnak adja vissza a fájlokat, és `runuser`-rel a tulajdonos nevében fut tovább (frissítés és fordítás), így a `.build`-be nem kerül root tulajdonú fájl. README frissítve.

## 2026-11-27 – A jobb oldali tulajdonságpanel megszűnt; tömör gombok; ikonos vászonmenü (`right-mouse-pan` ág)

- **Tulajdonságpanel:** a panel és a jobb felső nyitó / záró gombja törölve; minden funkciója a gyors eszközökben (jobb kattintás). A csak a panelen lévő mezők mezőgombok lettek (`FieldButton`: a gombon az érték / ikon, kattintásra lebegő réteg a mezővel; mentés a mező elhagyásakor, választásnál azonnal): betűméret, kép keretvastagsága, csomópont elforgatása és átmérője, grafikon típusa / kategóriái / értékoszlopai (+ fejlécsor kapcsoló), link célja, weboldal neve, táblázat neve; a táblázat CSV-letöltése gomb. A „Szerkesztés” művelet törölve; dupla kattintás: szerkesztés a vásznon. Chrome-ban típusonként összevetve: a régi panel minden kezelőeleme elérhető. `quick-tools.json` frissítve.
- **Tömör gombok:** a fejléc, az eszköztár, a lenyíló listák, a gyors eszközök, a vászonmenü és a lebegő mezők gombjai minden témában és állapotban tömörek (letiltva csak a tartalom halványul).
- **Vászonmenü:** csak ikonok (súgó és akadálymentes név a felirat); a Középre állítás és az Új munkalap saját ikont kapott.
- Útmutató és `docs/hotkeys.json` frissítve. A `Tests/Editor/gestures.mjs` panelre épülő részei még nincsenek hozzáigazítva (BUGS.md).

## 2026-11-27 – Érintőképernyő: csípés előnézettel, első ujj visszatartása, kevesebb réteg; H / Ctrl+H (`right-mouse-pan` ág)

- **Csípés (két ujj):** mozdulat közben csak a réteg CSS-transzformja változik (mint a görgetésnél), a nézet 400 ms nyugalom után rögzül; az ujjak helye a vászon nem mozgó tárolójához (`.canvas-area`) mérve (a mozgó jelenethez mérve kettős kép, megforduló irány volt). Csípési küszöb: a nagyítás a kezdeti távolság 15%-ánál (legalább 30 px) nagyobb változásra indul, ugrás nélkül.
- **Egy ujj** már nem pásztáz. Az első ujj lenyomása legfeljebb 150 ms-ig visszatartva: második ujjra elvész (nincs kijelölés, panelváltás), elmozdulásra, lejáratra vagy koppintásra lefut.
- **Rétegek mobil GPU-n:** érintőképernyőn csak a kijelölt doboz jegyzete görgethető; a húzáspajzs és az üres lézercanvas nyugalomban nem fest (a tableten 49 → 40 réteg, a végtelen méretű réteg megszűnt).
- **Billentyűk:** H teljes vászon, Ctrl+H 100% (a Shift+1 és a Z helyett).
- Honor tableten (Android 14, Chrome 157) mérve (csípés: 40 mozdulatra 42 → 3 újrarajzolás, 41 → 56 fps; pásztázás 0 px eltérés), a felhasználó kézzel is jóváhagyta. Útmutató, `docs/hotkeys.json`, tesztek frissítve.

## 2026-11-27 – Filctoll, rajzmód, egyszeri eszköz (D), eszköztár-csoportok, LowPerformance mód (`right-mouse-pan` ág)

- **Filctoll:** a lézerrel közös motoron (`Public/laser.js`, eszközleírások). Nem halványul; 3 mp-en belül kezdett vonás az előző rajzhoz adódik, később az új vonás mindenkinél törli az előzőt. Nem mentődik; a rajzoló kilépésekor a többieknél eltűnik. Pontkorlát: lézer vonásonként 48, filc rajzonként 1500 pont. Saját kurzor (`marker-cursor.svg`). A szerver a `kind` / `clear` mezőt is továbbítja (`Collaboration.swift`).
- **Rajzeszköz csoportgomb:** kattintásra be / ki, jobb kattintásra vagy nyomva tartva lézer / filc választó.
- **Egyszeri eszköz (`Public/one-shot.js`):** globális, billentyűvel élesíthető, egy használat után visszaálló működés. D: egy vonás a választott rajzeszközzel (a gomb csak fényes keretet kap).
- **Rajzmód:** a rajz canvasa fogja el az egeret, a dobozok nem reagálnak (rámutatás, tooltip, kijelölés); a pásztázás, nagyítás, a vászon helyi menüje és a mutatómegosztás működik. p1000-en a váltás stílusszámítása 34–37 → 0,8 ms. Esc rajzmódban vagy vonás közben: a saját rajz törlése mindenkinél.
- **Eszköztár:** „Rács és megjelenítés” csoport (rácsra igazítás S, saját rács G, LowPerformance mód L) és „Mind” csoport (teljes vászon Shift+1, 100% Z – új `zoom-actual` ikon –, teljes képernyő Ctrl+F). Minden csoportgomb jobb kattintásra nyílik (`groupTrigger`), a listák a vászon területére kerülnek (Teleport). A LowPerformance mód az animációk leállítását és a díszítő háttér kikapcsolását vonja össze (a régi külön beállítás egyszer átvándorol; `bench-idle.js` külön kapcsolhatja).
- Útmutató és `docs/hotkeys.json` frissítve; TODO: a később belépő nem látja a meglévő filcrajzot.

## 2026-11-27 – Jobb gombos pásztázás, helyi menü felengedéskor, új lézer pointer (`right-mouse-pan` ág)

- **Pásztázás és helyi menü:** megszűnt a kéz gomb (vászonmozgatás-zár, a `panLocked` beállítás szerveroldalon is), a szóközös és a bal gombos pásztázás. Jobb gomb + húzás pásztáz (objektum fölött is); mozgás nélküli jobb kattintás (küszöb 5 px, `rightClickSlop`) felengedéskor nyitja a helyi menüt, macOS- és Windows-eseménysorrenddel is. Útmutató és `docs/hotkeys.json` frissítve; a Chrome-os mérőszkriptek jobb gombbal pásztáznak.
- **Lézer kurzor:** fekete-fehér varázspálca (`Public/laser-cursor.svg`); a vászon CSS-ből, a mutatott doboz / vonal inline kapja (leszármazott-szabály p1000-en a váltást 50 → 100–200 ms-ra rontotta).
- **Lézer rajz:** hibrid mintavétel (12 px, 40–100 ms, fordulópont-megőrzés 3 px tűréssel), 100 ms-os csomagküldés, centripetális Catmull-Rom görbe, elvékonyodó vég, 2,2 mp élettartam, max. 48 pont. Ugyanazon a húzáson 146 → 89 pont, az üzenetek ~fele.
- **Lézer canvason:** a rajz a látható terület méretű `<canvas>`-on (a vászon-SVG-ben képkockánként festést és rétegezést okozott): p1000-en rajzolás 38 → 60 fps. Részletek: `server/docs/PERF.md`.
- **Safari zoom-hiba:** a Safari `getScreenCTM`-je nem tartalmazza a vászon burkolójának CSS-transzformját (görgős nagyítás / pásztázás előnézete), ezért a lézer elcsúszott, a közben kezdett vonal rossz helyről indult, és a megosztott egérmutató is rossz helyet küldött. Közös javítás: `Public/screen-matrix.js` (a vászon valódi téglalapjából számolt korrekció). A bennragadt rajzot (elveszett felengedés) a lézer lezárja.

## 2026-11-27 – Szerver Fedora 45-ön: swift.org Swift 6.3.3, Swift-verziók a swift.env-ben, Linux-javítások

- **Miért nem a 6.0.3:** a swift.org 6.0.3-as toolchainjének clangja (LLVM 17) a Fedora 45 C++ fejléceit (GCC 16) nem fordítja (a swift-crypto BoringSSL-je C++); a Fedora `swift-lang` 6.3.2 pedig assertionnel épült, és egy függőségen összeomlott. A szerver ezért a swift.org hivatalos 6.3.3-át használja (`fedora41` építés, `/opt/swift-6.3.3`), a fejlesztőgép marad 6.0.3.
- **`server/deploy/swift.env`:** egy helyen a verziók (`SWIFT_LINUX`, `SWIFT_LINUX_PLATFORM`, `SWIFT_MACOS`, `SWIFT_RELEASE_KEY`); az `install.sh`, a `build.sh` és a `daemon.sh` ebből dolgozik.
- **`install.sh`:** a swift.env szerinti toolchain letöltése és aláírás-ellenőrzése, utána **C++-fejléc-próba** a toolchain clangjával (`<memory>`, `<string>`, `<system_error>`): ha nem fordul, kiírja, hogy a `swift.env`-ben újabb verzió kell. A szerveren kipróbálva: 6.0.3 → hiba, 6.3.3 → rendben.
- **Linux-javítások a kódban:** `ProjectPackage.swift` – a szabad hely a fájlrendszerből (`attributesOfFileSystem`, `systemFreeSize`; a `volumeAvailableCapacityForImportantUsage` csak Apple-en van); `LinkPreview.swift` – az `addrinfo` mezőnként (a mezősorrend macOS-en és glibc-n eltér). `run.sh`: a futó szerverek keresése `${…##*/}`-val (a `basename` a `-bash` folyamatnevet kapcsolónak vette).
- **`build.sh`:** a frissítést csak a követett fájlok helyi változása akasztja meg; a nem követett fájlok (pl. a régi mappaszerkezet gyökérben maradt `.build/`-je) nem (`git status --untracked-files=no`), csak ha a fast-forwardot ténylegesen megakasztják.
- A szerveren: Swift 6.3.3 telepítve, build 32 szálon, új systemd unit (`server/run.sh --project:/var/lib/thinknodes/Projects --tls-dir:/var/lib/thinknodes/tls`); a szolgáltatás fut, HTTPS 200.

## 2026-11-27 – Szerver: ugyanaz a Swift (6.0.3), mint a fejlesztőgépen

- A Fedora `swift-lang` 6.3.2 (6.3.2-7.fc45) fordítója a tiszta buildben a `swift-service-context` függőségen összeomlott (LLVM-ellenőrzés: `createUniquePath: Model must contain at least one '%'`, IRGen; egyszálú fordítással is).
- **`server/deploy/install.sh`:** Linuxon a swift.org hivatalos Swift 6.0.3 csomagját (fedora39 / fedora39-aarch64 építés) telepíti a `/opt/swift-6.0.3` mappába, a swift.org kulcsaival ellenőrzött aláírással (`gnupg2` a rendszercsomagok között); a dnf `swift-lang` nem kell, telepítve maradhat. macOS-en továbbra is swiftly.
- **`server/deploy/build.sh`, `daemon.sh`:** magától csak a Swift 6.0.3-at veszik fel (`~/X-Code/RunTime/Swift/6.0.3`, `/opt/swift-6.0.3`, swiftly, PATH); más a `THINKNODES_SWIFT`-tel adható meg. A `build.sh` megjegyzi, melyik fordító építette a `.build`-et (`.build/.swift-version`), és váltáskor a lefordított részeket törli (a letöltött csomagforrások maradnak).
- macOS + Swift 6.0.3 alatt kipróbálva (első futáskor teljes újrafordítás a jelző miatt); Fedorán a szerveren ellenőrizendő (BUGS.md).
- Javítás (a szerveren az `install.sh` szó nélkül megállt): a swift.org kulcsainak importja a régi, lejárt kulcsok miatt hibakóddal térhet vissza, és a kimenete el volt nyelve, így a `set -e` üzenet nélkül kilépett. Most az import hibakódja nem állítja meg (a döntő az aláírás ellenőrzése, hiba esetén a `gpg` kimenete kiíródik), és a szkript minden váratlan kilépésnél kiírja a sort és a parancsot (`set -E`, `trap … ERR`). A rendszercsomag-ellenőrzés a helyettesítő csomagokat is elfogadja (`rpm -q --whatprovides`, pl. `zlib-devel` → `zlib-ng-compat-devel`).
- Az aláírás-ellenőrzés a Swift 6.x release kulcsának rögzített ujjlenyomatával (`52BB7E3DE28A71BE22EC05FFEF80A866B47A981F`, https://swift.org/keys/active/): a `swift.org/keys/all-keys.asc` cím már nem kulcsot ad. A kulcs a swift.org `release-key-swift-6.x.asc` fájljából, ha onnan nem jön meg, a keyserver.ubuntu.com-ról; csak az ezzel az ujjlenyomattal érvényesen aláírt csomag települ.

## 2026-11-27 – daemon.sh: elárvult SwiftPM zárfájl

- A root-ként futtatott `install.sh` a `/tmp`-ben hagyta a SwiftPM zárfájljait (`/tmp/_opt_ThinkNodes_server_.build*.lock`: a build, a `Package.resolved`, a munkaterület-állapot és a manifest-gyorsítótár zárja), a `thinknodes` felhasználóként futó build ezért „invalid access” hibával leállt (a `Package.resolved`-ot „corrupted”-nek jelezte). A `server/deploy/daemon.sh` a fordítás előtt mindet törli, az `install.sh` root-ként futtatva maga után is (az előtag a `.build` útvonalából képezve).

## 2026-11-26 – Szerverfrissítés Fedorán Swift 6.3.2-vel: csomagfeloldás a build előtt

- **Ok:** az async-http-client 1.33.1 a Swift 6.2+ alatt más csomagleírást használ, és a `swift-configuration` csomagot is kéri; a 6.0.3-mal készült `server/Package.resolved`-ban ez nincs, a build pedig tiltotta a feloldást („out-of-date resolved file”). Egy korábbi feloldás a szerveren helyben módosította a `Package.resolved`-ot, ami a `git pull`-t is megakasztotta.
- **`server/deploy/build.sh`:** a fordítás előtt `swift package resolve` (a rögzített verziók maradnak, a hiányzók bekerülnek), pull előtt a `Package.resolved` helyi változása kérdés nélkül elvetve (generált fájl). **`server/deploy/install.sh`:** a csomagok előzetes feloldása is engedi a hiányzó csomagokat.
- macOS + Swift 6.0.3 alatt kipróbálva (a fájl nem változik); Fedora + Swift 6.3.2 a szerveren ellenőrizendő (BUGS.md).

## 2026-11-26 – WhiteBoard: textúrák külön fájlban, nagyításkor nem ugranak; füzetvonalak Safariban; önálló SVG-export

- **Textúrák külön fájlban:** a képek kikerültek a téma JSON-jából (base64 helyett): `Public/themes/WhiteBoard.paper.webp`, `WhiteBoard.cardboard.webp`, a JSON-ban csak a fájlnév (`graphics.textures.images`). A szerkesztő a `/themes/…` címről tölti (gyorsítótárazható), a szerver a betöltéskor beolvassa őket az SVG-exporthoz; hiányzó fájlnál a téma nem töltődik be. A képek kontrasztja meg lett emelve (az eredetiek szinte egyszínűek voltak).
- **Nagyításkor nincs ugrás:** a vászon textúrája vászonegységben áll, a tartalommal együtt mozog és nagyul; részletességi szintekkel (2^n, két szomszédos szint áttűnve, mint a Blender rácsa), így a szemcse a képernyőn 192–384 px között marad. A rajzolt rácsvásznon két mintás kitöltés, SVG-minta nélkül. A szabadkézi doboz nem kap külön textúrát (a vászoné átlátszik), a papír a lap saját koordinátáiban. Halványabb: világos 0,45, sötét karton 0,2, papír 0,4.
- **Füzetvonalak Safariban:** a Safari „legkisebb betűméret” beállítása a 13 px-es betűt 14-re emelte, és a px-es sormagasságot arányosan növelte, a vonalak és margók nem; a sorok fokozatosan elcsúsztak. Most egység nélküli sormagasság (1.6) és a tényleges betűméretből számolt sorköz (`--pitch`); a szöveg alapvonala kb. 2 px-lel a vonal fölött (Chrome és Safari 18.6, mérve). A tábla filcnyomai (háttérfények) megszűntek.
- **Önálló SVG-export** (`/export/svg`): a képek, a hang, a fájldobozok letöltése (`download` névvel), a használt ikonok és a textúrák a fájlba ágyazva, belső kéréssel a letöltő munkamenetével (Server.swift `selfContainedSVG`; elemenként 20 MB, összesen 100 MB). Teszt: `svgExportIsSelfContained`. PERF.md 3. szabály kiegészítve.
- Megjegyzés: a `9fb0caa` commit már tartalmazta a nagyításkori ugrás javítását, a Safari-vonalakat és a filcnyomok megszüntetését, de az üzenete egy korábbi állapotot ír le; ez a bejegyzés pótolja. Dokumentáció: server/docs/themes.md „Textúrák”, theme.schema.json; nyitott tételek: BUGS.md, a könyvtárra bontott témák: TODO.md.

## 2026-11-26 – .web oldal: `../` hivatkozás a projektmappán belül

- A .web oldal eddig csak a saját mappájából tölthetett be fájlt (a `../kepek/x.png` 404 lett); a közös könyvtár abszolút címmel (`/common/...`) eddig is működött.
- Minden kiszolgált HTML oldal tükrözött `<base>`-t kap: `{.web cím}_tn-assets/{bérlet | public}/{mappa}/{név}.web/…`. A jelölő utáni rész a projekt gyökeréhez képesti útvonal, így a böngésző által feloldott `../` a projekten belül a lemez szerinti fájlra mutat; a projekt gyökere fölé lépő cím 404 (`WebPresentationRequest.candidates`, `outside`).
- Jog: a projekt fájljaira a projekt olvasási joga és jelszava vonatkozik (publikus .web zárt projektben a vendég csak a .web saját fájljait látja). Rejtett (`.`), `.thnode`, HTML fájl, mappa és szimbolikus link nem szolgálható ki. Bejelentkezett nézőnek publikus .web-nél is bérlet jár, hogy a homokozóból elérje a projekt fájljait.
- Teszt: `presentationParentReferencesStayInsideProject`; valódi Chrome-ban (CDP, homokozóval) ellenőrizve. Próbalap: `projects/test-container/parent-proba.web`. Leírás: server/docs/node-types.md „.web mappa”.

## 2026-11-26 – WhiteBoard: pontos füzetvonalak, ismétlődő textúrák; VectorStudio téma törölve

- **Füzetvonalak:** a címsor sávja a sormagasság egész többszöröse, az alapvonala a vonalra esik; a markdown kódblokk térköze csak oldalt, a vízszintes vonal egy sor, így az utánuk következő sorok sem csúsznak el (Chrome-ban mérve: az alapvonal kb. 2 px-lel a vonal fölött a dokumentum végéig). A füzetlap markdownja a doboz betűméretével íródik; a kódfájl (`type: "code"`) már nem füzetlap.
- **Textúrák:** a téma ismétlődő webp textúrákat adhat a vászonnak és a dobozoknak (`graphics.textures`; csempe 256 képernyőképpont, a nagyítástól független); a „Díszítő háttér kikapcsolása” ezeket is elrejti. A tábla filcnyomai megszűntek. Részletek: server/docs/themes.md „Textúrák”, séma: server/docs/theme.schema.json.
- A **VectorStudio** téma törölve; a tesztek a LiquidGlass témát használják. Nyitott, kézzel nézendő tételek: BUGS.md.

## 2026-11-26 – Kapcsolatvesztés: nincs villogás, nincs újratöltés; tartós munkamenetek

- **Ok:** a munkamenetek memóriában voltak, ezért a szerver újraindulása után új CSRF-token (tesztmódban új „TesterN” név) járt, és a nyitott szerkesztő és megtekintő a visszatéréskor teljesen újratöltötte magát (villanás, újraépülés); többszöri leállás–indulásnál ez villogásként látszott. Kapcsolat nélkül a megtekintő másodpercenként újraírta a „Kapcsolat megszakadt” jelzést, és mindkét lap másodpercenként próbálkozott.
- **Tartós munkamenetek** (`Sources/ThinkNodes/FileSessions.swift`): az adatmappa `.sessions.json` fájljában (0600), összevont írással, a 30 napja nem használtak törlésével. Újraindítás után senki nem lép ki, a token sem változik. Teszt: `sessionsSurviveServerRestart`.
- **Újratöltés helyett tokenátvétel:** ha mégis új a token, de a felhasználó és a jogosultság ugyanaz, a szerkesztő és a megtekintő átveszi (`live.setToken`, `chat.setToken`); újratöltés csak jogosultság-változáskor.
- **Fokozatos újrapróbálkozás** kapcsolat nélkül (1, 2, 4, 5 mp; `collaboration.js`, `page-updates.js`); a megtekintő a jelzést csak egyszer írja ki.
- Ellenőrzés (Chrome, szerver leállítva, majd újraindítva): kapcsolat nélkül a lapok állnak és működnek; visszatéréskor nincs újratöltés, képbetöltés vagy vászoncsere, a lapok újracsatlakoznak. Mérőeszköz: `Tests/Perf/chrome-offline.mjs`, `safari-offline.py`. PERF.md: 9. szabály.

## 2026-11-26 – Minimalist téma; keret nélküli dobozok a témából

- **Új téma: Minimalist** (`Public/themes/Minimalist.json`, id 7): a leggyorsabb – nincs effekt, üveg, szabadkézi rajz, fényudvar, dobozkeret; egyenes vonalak, kis sarokkerekítés. Öt paletta (Kő, Fjord, Pasztell, Föld, Grafit) 21–21 színnel, OKLCH-ban; a világos és a sötét mód fényereje, kontrasztja hasonló (szöveg kb. 9,3 / 10:1).
- **`graphics.frame.kind`** (`outline` alap, `none`): a téma elhagyhatja a kitöltött dobozok keretét (editor.js `shape`, Rendering.swift `boxSurface`); az üres doboz és a zárolt konténer körvonala marad, a saját kijelölést ilyenkor a vékony kijelölés-körvonal jelzi. Későbbi bővítésre fenntartva (pl. `side`: az oldal színezése).
- **`glow: 0`**: nem készül fényudvar-szűrő (eddig üres szűrő jött létre).
- Teszt: `minimalistThemeDrawsNoFrame`. Mérés (Chrome, a Liquid Glass lap tartalma, 9 tartalom-animációval): üresjárat Minimalist 18%, Liquid Glass 21%; animációk nélkül mindkettő ~0%. Próbalap: `projects/Minimalist`.

## 2026-11-26 – Szerver: napló-zaj megszüntetése a hosszú lekérdezéseknél

- A jelenlét (`/api/presence`) és a lapváltozás (`/api/page-changes`) hosszú lekérdezése a várt „lejárt” esetben (a kliens elhagyta a lapot, a csatorna lejárt) csendes 410-es választ ad dobás nélkül; korábban minden lapbezárás egy „Abort.410: Gone” figyelmeztetést írt a naplóba. A kliens viselkedése nem változott (jelenlét: újracsatlakozás, lapváltozás: az oldal újratöltése).
- A PERF.md elejére kötelező irányelvek kerültek (szabályok, mérési módszer, mérőeszközök és elavulásuk).

## 2026-11-26 – Szerkesztő: üresjárati terhelés és akadások javítva; „Animációk leállítása”, „Díszítő háttér kikapcsolása”

- **Animációk a szerkesztőben CSS-ből** (app.css „Tartalom-animációk”): doboz (pulzálás, villogás, ringás, ugrálás) és vonal (szaggatott minta, vastag lüktetés, kúpos vastag vonal, futó pötty `offset-path`-szal, lüktető nyílhegy). 20 lépés/mp (`steps()`, minden szakasz 50 ms többszöröse), a közös idővonal nullpontjához igazítva (`editor.js queueMotionAlign`). A téma sebességszorzóját a szerkesztő nem alkalmazza (az eltérő ütem kétszer annyi képkockát kért).
- **Letölthető SVG:** SMIL marad (önállóan működik), ugyanazokkal a mértékekkel; a kúpos vastag vonal a szerkesztővel azonosan a kitöltés köré rajzolt, vastagodó körvonallal lüktet (a `d`-animáció kikerült).
- **Háttérfények állók** (Liquid Glass): a végtelen animáció Chrome-ban üresjáratban ~17% CPU-t vitt, a mozgás nem is látszott.
- **Ping hangja:** előre generált `Public/ping.wav` `<audio>` elemmel (a Web Audio-környezet létrehozása az első lenyomáskor 250–290 ms-ig blokkolt).
- **Pásztázás vége:** a nézet 400 ms nyugalom után rögzül (`perfOptions.panCommit`), egymás utáni húzások között nincs teljes újrarajzolás.
- **Vezérlősáv:** „Animációk leállítása” (`data-still`) és „Díszítő háttér kikapcsolása” (`data-plain`; fények, filcnyomok, később textúrák); localStorage `tnMotionOff`, `tnPlainBackground`. Útmutató, hotkeys.json, README frissítve.
- **Mérőeszközök** (Tests/Perf): valódi Chrome (CDP) és Safari (WebDriver) üresjárati, pásztázási és első-kattintás mérések; leírás: server/docs/PERF.md „Üresjárat”.
- Eredmény (Liquid Glass, üresjárat): Chrome 94–98% → 17–21%, Safari 71% → 25% WebContent. Minden teszt átmegy; release build; a helyi tesztszerver (8888) az új builddel fut.

## 2026-11-26 – „Tartalom a dobozhoz” CSV-dobozon is

- A CSV panelén (és a gyors eszközökben) is ott a „Tartalom a dobozhoz” kapcsoló: a teljes táblázat arányosan, torzítás nélkül a doboz méretéhez skálázódik, mint a táblázatdoboznál. Illesztve a CSV a szerkesztés táblázatnézetével jelenik meg (a szerkesztő ugyanazt a dokumentumot használja, így szerkesztésbe lépve semmi nem ugrik); dupla kattintással a skálázott rétegben szerkeszthető.
- Szerver: `Rendering.swift csvGridDocument` (az `editor.js csvDocument` párja: szöveges cellák, alaprács, egy fejlécsor, az oszlopszélesség az első 300 sor leghosszabb mezője) és `csvEditorRows` (a `table-csv.js parseCSVRows` pontos párja; a TableCSV.rows a záró üres sorokat elhagyja, ami más skálát adna). Szerkesztő: `fitDocument`, `fittedTable` (CSV-re is).
- A táblázat korlátainál (1000 sor × 100 oszlop) nagyobb CSV a sima olvasó nézetben marad. Teszt: `contentFitCSVUsesTheEditorTable`. Verzió: `editor.js?v=103`.

## 2026-11-26 – Olvasható szövegszín a dobozon, nagyobb CSV-nézet, régi gyorsítótár-fájlok törölve

- **Szövegszín:** ha a doboz szövegének kontrasztja a felülettel 3 alatt van (WCAG-arány), kirajzoláskor a téma tintájának jobban olvasható (nappali vagy esti) változatát kapja. A felület a kitöltés a vászon fölött, a téma átlátszatlanságával (Liquid Glass 64 / 40 %, üveg 66 %, áttetsző 75 %, szabadkézi téma halvány tónusa); a tárolt szövegszín nem változik. Szerver: `Rendering.swift labelInk` (`Idea.labelInk`, nem tárolt mező; `Worksheet.painted` tölti), szerkesztő: `editor.js boxInk`; csak a sima doboz szövegére (kitöltött, áttetsző és vászonszínű háttérnél). Teszt: `unreadableBoxTextGetsThemeInk`.
- **CSV olvasó nézet:** legfeljebb 1000 sor × 60 oszlop (eddig 200 × 30), a szerveren és a szerkesztőben egyformán (`csvPreviewRows`, `csvPreviewColumns`).
- **Takarítás (engedéllyel):** a 12 régi `.preview-v12*.svg` és az üres `projects/a/.chat.jsonl` törölve.
- Ellenőrzés: minden Swift- és JS-teszt átmegy; release build (`deploy/build.sh --no-pull`), a szerkesztő és a megtekintő szövegszíne fej nélküli Chromiumban egyezik (világos és sötét mód); a helyi `a` lap CSV-je 417 sort mutat. Verzió: `editor.js?v=102`; a helyi tesztszerver (8888) az új builddel fut.

## 2026-11-26 – BUGS.md átnézése: előnézet átnevezéskor, gyors eszközök lenyíló listája és Szerkesztés gombja

- **Lap átnevezése:** az előnézet gyorsítótára (`.<lap>.preview[-dark].svg` / `.webp`) az új névvel megy tovább, a régi nevű nem marad a mappában; a módosítás ideje megmarad, így érvényes marad (`Model.swift moveDocument`). Teszt: `uploadedWorksheetsUseTheirOwnFolder`.
- **Gyors eszközök, lenyíló lista:** a listán kívüli kattintás és az Esc bezárja (az Esc ilyenkor csak a listát zárja, a gyors eszközöket nem).
- **Gyors eszközök, Szerkesztés:** új `properties` gomb (tulajdonságpanel ikon) dobozon, csomóponton és vonalon, a Törlés előtt; megnyitja és ki is nyitja a tulajdonságpanelt (`quick-tools.json`, `editor.js renderQuickTools`).
- Döntések: csökkentett mozgásnál a ping animációja marad; az új doboz nem kap automatikusan eltérő színt (ötlet a TODO.md-ben).
- Ellenőrzés: minden érintett Swift- és JS-teszt átmegy; a gyors eszközök fej nélküli Chromiumban kipróbálva (Safariban a távoli automatizálás ki volt kapcsolva). Verzió: `editor.js?v=101`. Helyesbítés: a szerver a release binárist futtatja, ez akkor nem készült újra, így az átnevezés javítása csak a következő buildben (lásd fent) került a futó szerverre.
