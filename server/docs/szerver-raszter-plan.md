# .web képek szerveres raszterezése HeadlessChrome-mal – terv (2026-12-09)

A .web dobozok képeit (élő pillanatkép, passzív kép szeletei) ma a szerkesztő böngészője rajzolja újra a híd által
sorosított oldalból (`web-snapshot.js`, SVG `foreignObject` → canvas). Ez nem képpontpontos: az elmosás
(`backdrop-filter`), a szűrők és egyes betűk elvesznek („egyszerűsített” kép, PERF.md 2026-12-09). Valódi képet csak egy
böngésző adhat: ezt a szerveren futó fej nélküli Chrome készítené el, kapcsolhatóan.

**A JS-szabály kivétele (döntés: 2026-12-09):** a szerver nem futtat JS-t – egyetlen kivétel ez a funkció, és csak
bekapcsolva, Admin jóváhagyással, projektenként engedélyezve. A lap rajza / exportja továbbra is Swiftben készül.

## Cél

- Bekapcsolva a .web dobozok **közös képét** (élő mód: `webSnapshot`; passzív mód: `webPlain` és szeletei) a szerver
  készíti HeadlessChrome-mal; ebből lesz a bélyegkép, a passzív nézet, a lap rajza és az export is (ezek ma is ezt a közös
  képet használják, változtatás nélkül jobbak lesznek).
- A kliens oldali rajzolás és feltöltés ilyenkor **kimarad**; a szerkesztő csak kéri a képet és megvárja.
- Kikapcsolva (vagy ha a szerveres kép éppen nem készülhet el): **a mai működés**, a kliens oldali módszer a tartalék.
- A szerkesztőben **látszólag azonos** működés: élőből passzívba váltáskor a dobozon a „Rendering…” felirat (ma is
  megvan: `plainRendering`) addig marad, amíg minden szelet el nem készül és a látható szeletek be nem töltődtek.

## Kapcsolók és jogok

1. **Szerver szint (Admin):** „Szerveres oldalkép (HeadlessChrome)” be / ki. Az Admin panel mutatja az állapotot is:
   megtalált Chrome és változata, fut-e, a sor hossza, az utolsó hiba (idővel), a mai képek száma és átlagideje.
   Ha a szerveren nincs Chrome, a kapcsoló nem kapcsolható be, mellette az ok („Nincs telepítve: …”).
2. **Projekt szint (csak Admin):** projektenként engedélyezve – az Admin panel listájában (projekt → be / ki), és a
   projekt beállításainál csak megjelenítve („Szerveres oldalkép: engedélyezve / nincs engedélyezve – az Admin kapcsolja”).
   Tárolás: a projekt `.settings.json`-jában (`serverRaster: true`), de csak Admin írhatja.
3. Kikapcsolt szerver szinten a projektek engedélye megmarad (visszakapcsoláskor érvényes), de nem hat.

## Működés

### Mikor kér a szerkesztő szerveres képet

| Esemény | Ma (kliens) | Bekapcsolva (szerver) |
|---|---|---|
| Élő → passzív váltás, kép újrakészítése (`makePlain`) | teljes oldal, szeletek feltöltése | `POST /api/web-render` `kind: plain`; „Rendering…” a válaszig |
| Élő doboz első / elveszett képe (`autoSnapshot`), fényképezőgép gomb (`takeSnapshot`) | a doboz látható része | `kind: shot`, a doboz mérete és az ablak állapota (aloldal, görgetés) |
| Kicsinyítéskori kép (`captureLocalView`, Safari) | helyi kép, nem megy fel | marad helyi (azonnal kell, és a saját nézet állapota) |
| Kézi tartalékkép (`webManual`) | feltöltött fájl | változatlan |

### A kérés

`POST /api/web-render/<lap>?id=<doboz>` – törzs: `kind` (`shot` / `plain`), a .web oldal útvonala (aloldal), görgetés
(`shot`-nál), a kért horgonyok (a vonalak elemei, legfeljebb 64), a doboz mérete. A szerver ellenőrzi a jogot (mint ma a
`storeWebSnapshot`), sorba teszi, és a kész képet **ugyanoda és ugyanúgy** menti, mint a kliens feltöltése
(`_kepek/<lap>~<doboz>…`, kísérő JSON: horgonyok, szeletek, `span`). Válasz: a változat (`version`) és a kép adatai –
a szerkesztő onnantól ugyanazt teszi, mint ma (mező a dobozon, `plainInfo`, előtöltés, mentés). Ha a szerver nem tudja
elkészíteni: hibakód és **ok** (lásd lent) → a szerkesztő azonnal a kliens oldali módszerre vált, és kiírja az okot.

Várakozás: a kérés legfeljebb ~30 mp-ig tart nyitva (egy kép jellemzően 2–6 mp); a sor állását a válasz fejléce vagy a
WebSocket jelzi („Rendering… (2. a sorban)”).

### A renderelő (szerver)

- **Chrome-folyamat:** `chrome-headless-shell` (vagy `--headless=new`), CDP-n vezérelve **csővel**
  (`--remote-debugging-pipe`: nincs nyitott port, nincs WebSocket-kliens). Igény szerint indul, ~5 perc tétlenség után
  leáll; egyszerre egy kép készül (sor), egy példány.
- **Oldal betöltése:** a saját szerverről, HTTP-n (a .web saját CSP-je, betűi, képei ugyanúgy érvényesek, mint a
  szerkesztőben), egy belső, rövid életű bérlettel (mint a szerkesztő `_tn-assets` bérlete) – a renderelő csak az adott
  .web-et olvashatja.
- **Hálózat:** a Chrome csak a saját szerver címét érheti el (`--proxy-server=socks5://127.0.0.1:9`,
  `--proxy-bypass-list=<a saját cím>`, névfeloldás tiltva, WebRTC tiltva) – a régi kódban már bevált módszer.
- **Kép:** nézetablak = a doboz mérete, 2× sűrűség; `shot`: a megadott aloldal és görgetés; `plain`: teljes oldal
  `Page.captureScreenshot` `clip`-pel szeletenként (≤ 4096 × 4096), a mai korlátokkal (hosszabb oldal ≤ 16 000, terület
  ≤ 4096²). Formátum: WebP (cwebp), mint ma.
- **Nyugalmi állapot:** betöltés után megvárja a betűket (`document.fonts.ready`), a képek dekódolását, a véges
  animációk végét (a híd mai `settle` logikája), legfeljebb ~5 mp-ig.
- **Horgonyok:** az elemek helye `Runtime.evaluate`-tel (a híd mai `capture` horgony-számítása, a kivétel része).
- **Elkülönítés:** a szolgáltatás felhasználójaként (`thinknodes`), ideiglenes profillal, időkorláttal (betöltés 15 mp,
  egész kép 30 mp), memóriakorláttal (systemd `MemoryMax` a Chrome-ra külön szeletben, vagy `ulimit`).

### Telepítés (deploy)

- `install.sh` (Fedora): `chromium-headless` csomag (→ `/usr/lib64/chromium-browser/headless_shell`) és betűkészletek
  (`google-noto-sans-fonts`, `google-noto-serif-fonts`, `liberation-fonts`, `dejavu-sans-fonts`, emoji: `google-noto-emoji-fonts`).
  macOS (fejlesztés): `~/X-Code/RunTime/Chromium/chrome-headless-shell-mac-*` (már megvan).
- `daemon.sh`: a bináris felderítése (`THINKNODES_CHROMIUM=…`), a systemd egységben a Chrome-nak kellő engedmények
  (`ProtectSystem=strict` mellett írható ideiglenes profil – `PrivateTmp` megvan; `MemoryMax`).
- A régi kódból visszahozható: a bináris keresése (`browser`), az offline / proxy kapcsolók, a folyamatindítás időkorláttal
  (`git show 0ed14ee^:server/Sources/ThinkCore/WebPresentation.swift`).

## Limitációk – megbeszélendő

Mindegyiknél: a szerkesztő a kliens oldali módszerre vált, és **kiírja az okot** (a dobozon / a hibasávban: „Szerveres
kép nem készült: … – a kép a böngészőből készült”); az Admin panel az utolsó hibákat listázza.

| # | Ok | Kiírás a szerkesztőben | Admin |
|---|---|---|---|
| 1 | Kikapcsolva (szerver) | nincs kiírás (mai működés) | – |
| 2 | A projektben nincs engedélyezve | nincs kiírás; a projekt beállításainál látszik | – |
| 3 | Nincs Chrome a szerveren | „a szerveren nincs telepítve a renderelő” | kapcsoló szürke, telepítési útmutató |
| 4 | A Chrome nem indul / összeomlott | „a renderelő nem indult el” | hiba szövege, idő |
| 5 | Sor tele / várakozás túl hosszú (pl. > 20 mp) | „a szerver most foglalt (N kép a sorban)” | sorhossz |
| 6 | Az oldal nem töltődött be időben | „az oldal 15 mp alatt nem töltődött be” | lap, doboz |
| 7 | Memóriakorlát | „az oldal túl nagy a szerveres képhez” | – |
| 8 | Az oldal mérete a korlát fölött | mint ma („túl nagy”) | – |
| 9 | A szerver újraindul / leáll | „a szerver újraindul” | – |
| 10 | Nem a mentett állapot látszik (pl. az interaktív ablakban kitöltött űrlap, bejelentkezés, a felhasználó saját állapota az oldalon) | nincs hiba – **erre kérdés kell** | – |

Kérdések:

1. **A 10. pont (a felhasználó saját oldalállapota):** a szerver a .web oldal *mentett* állapotát látja (aloldal,
   görgetés), a szerkesztőben látott, kézzel módosított állapotot (beírt szöveg, lenyitott menü, szkriptes állapot) nem.
   Ilyenkor (a) a szerveres kép így is megy (az oldal alapállapota), vagy (b) a fényképezőgép gomb kérdezzen rá / használja
   a kliens oldali módszert?
2. **Betűk:** a szerver (Fedora) nem ismeri a macOS rendszerbetűit (`-apple-system`, Helvetica, San Francisco). A .web
   saját webbetűi pontosak; a rendszerbetűt használó oldalak a szerver képén Noto / Liberation betűvel jelennek meg (kicsit
   más tördelés). Elfogadható, vagy ilyen oldalnál maradjon a kliens oldali kép?
3. **Sor és terhelés:** egy példány, egyszerre egy kép, a sor legfeljebb 10 kép, ~5 perc tétlenség után leáll – jó
   kiindulás? (Memória futás közben ~200–400 MB.)
4. **Projekt engedélye:** csak az Admin kapcsolja (a projekt kezelője kérheti-e?), és az Admin panel melyik részén legyen
   (külön „Szerveres oldalkép” panel: kapcsoló, állapot, projektlista)?
5. **Automatikus kép a szerveren:** ha egy .web doboznak nincs képe (és senki nem nyitotta meg böngészőben), a szerver
   magától elkészítse-e (pl. a bélyegkép kérésekor)? Ez az „üres doboz sosem látszhat” döntést a kliens nélkül is teljesíti.

## Döntések (2026-12-09, a felhasználó)

1. **Oldalállapot:** a szerveres kép az oldal **alapállapotát** mutatja (mentett aloldal és görgetés); a szerkesztőben kézzel
   módosított állapot (beírt szöveg, lenyitott menü) nem kerül rá – ez nem hiba, nincs rá kiírás.
2. **Betűk:** a szerver betűkészletével (Noto / Liberation) megjelenő rendszerbetűk elfogadhatók.
3. **Terhelés:** **projektenként külön Chrome-folyamat**, egyszerre legfeljebb **3 aktív**; projekten belül egyszerre egy
   kép (sor, legfeljebb 10); ~5 perc tétlenség után a folyamat leáll. Ha 3 projekt folyamata dolgozik, a negyedik vár
   (sorban), és a kiírás ezt mutatja.
4. **Projekt engedélye:** csak az Admin kapcsolja (az Admin panelen); a projekt beállításainál csak látszik.
5. **Automatikus kép:** ha egy .web doboznak nincs képe, a szerver magától elkészíti (pl. a bélyegkép / a lap rajza
   kérésekor), böngésző nélkül is.

## Lépések

1. Renderelő (Swift, ThinkCore): Chrome keresése, indítása csővel, CDP-üzenetek (navigálás, nézetablak, várakozás,
   horgonyok, képszeletek), sor, időkorlátok, leállítás; hibák okkóddal. Egységteszt helyben (a `chrome-headless-shell`-lel).
2. Beállítások: `SiteSettings` (szerver szint), projekt `.settings.json` (`serverRaster`, csak Admin), állapot-végpont.
3. `POST /api/web-render`: jog, sor, mentés a mai tárolóba (`storeWebSnapshot` útja), válasz / hibaok.
4. Szerkesztő: `makePlain`, `autoSnapshot`, `takeSnapshot` – bekapcsolt projektnél a szerveres út, hibánál tartalék és
   kiírás; a „Rendering…” felirat a válaszig (sorhely kiírásával).
5. Admin panel: kapcsoló, állapot, projektlista, utolsó hibák. Projekt beállításai: megjelenítés.
6. Deploy: `install.sh` (chromium-headless, betűk), `daemon.sh` (bináris, korlátok), README.
7. Próbák: Chrome / Safari szerkesztővel a G9 lapon (élő → passzív, pillanatkép, bélyegkép), tartalék kikapcsolt / hiányzó
   Chrome mellett; mérés (képidő, memória) – előre jelezve.

## Állás

- [x] A terv megbeszélése (2026-12-09, döntések fent).
- [x] Renderelő (`Sources/ThinkCore/ServerRaster.swift`): Chrome csővel (`--remote-debugging-pipe`), projektenként külön
      folyamat, alapból legfeljebb 3 él (a legrégebben tétlen leáll, ha kell a hely), projektenként sor (alapból legfeljebb 10;
      mindkét korlát az Admin panelen állítható: 1–8 folyamat, 1–50 várakozó kép – `SiteSettings.rasterProcesses` / `rasterQueue`), 5 perc
      tétlenség után leállás, időkorlátok (betöltés 15 mp, nyugalom 8 mp, kép a sorral együtt 45 mp); hibák okkal
      (`missing`, `busy`, `launch`, `load`, `crashed`, `page`, `size`, `stopping`). Hálózat: csak a saját szerver
      (proxy + névfeloldás-tiltás, kivétel a saját cím).
- [x] Jogosultság: a Chrome kérései `X-ThinkNodes-Render` jelet visznek (képenként, a kép idejére, a projektre szólva), a
      .web kiszolgálás (`serveWebPresentation`) ezt a kérő szerkesztő jogaként fogadja el. A .web oldal átlátszatlan
      eredetű (sandbox): a betűk CORS-kérésként mennek – a renderelő fejlécét kérő előkérés (OPTIONS) választ kap, a
      tényleges válasz csak érvényes jellel kap `Access-Control-Allow-Origin`-t (`RasterCORS`). (A Chrome CORS-
      ellenőrzésének kikapcsolását elvetettük.)
- [x] Híd (`web-bridge.js`, változat 8): a renderelőben (`__tnRenderer`, legfelső ablak) üzenet nélkül, csak a
      `__tnRender.prepare / pin` segédfüggvények: pillanatkép a mentett görgetéssel, nyugalmi állapot háromszor (a
      megjelenéskor induló áttűnések is); teljes kép: egy magas nézetablakban, a nézetablaktól függő magasságok (`vh`,
      `100%`) a doboznyi nézet szerintire visszaállítva, a rögzített elemek az oldalhoz kötve, a görgetéses animációk
      nyugalmi állapotban (az ismételt hívás nem ugratja a végükre őket – `rested`).
- [x] Képsűrűség a klienssel egyező: pillanatkép 2× a képkorláton belül, passzív kép `tileScale` (4096-os szeletek, ≤ 64).
- [x] Beállítások: `SiteSettings.serverRaster` (Admin panel), projekt `.settings.json` `serverRaster` (csak Admin:
      Admin panel projektlistája vagy a projekt beállításai; másnak csak látszik). Admin panel: renderelő helye és
      változata, folyamatok, elkészült képek és átlagidő, utolsó 20 hiba.
- [x] `POST /api/web-render/<lap>` (id, kind, page, scroll, width / height, boxWidth / boxHeight, anchors) → a mai
      tárolóba (`storeWebSnapshot`, szeletekkel), válasz: változat, horgonyok, rács; hiba: 503 `{code, reason}`.
- [x] Szerkesztő: `takeSnapshot` / `autoSnapshot` és `makePlain` – bekapcsolt projektnél (`data-server-raster`) a szerver,
      hibánál a böngészős út, az üzenetsávban az okkal; a „Rendering…” felirat a válaszig. Kikapcsolt funkció / engedély
      / renderelő hiányában a munkamenetben nem próbálja újra.
- [x] Automatikus kép (5. döntés): a lap rajzának kérésekor a kép nélküli .web doboz a háttérben szerveres pillanatképet
      kap (a projekt tulajdonosának jogával; dobozonként 10 percenként legfeljebb egyszer), a dobozra írva (élő frissítés).
- [x] Deploy: `install.sh` (Fedora: chromium-headless, Noto / Liberation / DejaVu; hiba csak figyelmeztet), `daemon.sh`
      (`THINKNODES_CHROMIUM` a talált bináris; `THINKNODES_CHROMIUM_NO_SANDBOX=1` szükség esetén az env-fájlban).
      `MemoryMax` nincs: a szolgáltatás közös korlátja a szervert is leállíthatná.
- [x] Mérés helyben (G9, 1362 × 1865 doboz): pillanatkép 2,9 mp (Chrome-indítással), passzív kép 2724 × 15600, 4 szelet
      6–14 mp.
- [ ] Nyitott: a sorhely kiírása a „Rendering…” feliraton (3. döntés), böngészős próba Chrome / Safari szerkesztővel,
      próba a Fedora szerveren (homokozó a systemd-szolgáltatásban).
