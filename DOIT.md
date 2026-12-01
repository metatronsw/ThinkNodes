# DOIT – átadás egy új munkamenetnek (2026-12-01, este frissítve)

Ez a fájl a 2026-12-01-i munkamenet végén készült: mi az állapot, mire figyelj, és mi van hátra, fontossági sorrendben.
Ha egy tétel elkészült, vedd ki innen (és a TODO.md-ből), és egy rövid mondat menjen a DONE.md-be. Ha minden kész,
a fájl törölhető (engedéllyel).

## Állapot

- Ág: `main`. Az utolsó push az **1.6** verzió (`22c3cea`, 2026-12-01 este): benne az élő weboldal a vásznon, az
  azonnali dobozhúzás és az új rajzoló mint alap. Azóta helyi commit vár élesítésre (nincs push). Élesítés csak a
  felhasználó „push” szavára: `server/deploy/version.sh` → `server/deploy/build.sh` → „Verzió X.Y” commit → `git push`.
- Tesztek: `server/test.sh --all` – 231 Swift-teszt és a JS-készlet, mind zöld (a gesztusteszt 34 szakasza már az
  új rajzolóval fut).
- A 2026-12-01 esti munkamenetben kész (részletek: CHANGES.md, DONE.md, PERF.md, `server/docs/web-elo-ablak-plan.md`
  8/b. pont): élő weboldal a .web dobozban (3-as korlát, elalvás, interaktív állapot), nyíl az oldal egy elemére,
  kliensoldali előnézet és pillanatkép, a Chromium-előnézet kikapcsolva (nem törölve), előadás-szinkron; az új („dom”)
  rajzoló az alapértelmezett; azonnali (optimista) dobozhúzás – a felhasználó szerint az első mozgatás az éles
  szerveren már hibátlan.
- Ebben a munkamenetben kész (részletek: CHANGES.md, DONE.md): Swift-átnézés és holtkód-takarítás; csak olvasható
  szerkesztő (publikus projektben a vendég csak olvas); a fejléc jelvénye a csevegés-említéseket is számolja;
  oldaltérkép 3. lépés (fájlkezelés és feltöltés az oldaltérképen, a régi mappalista törölve, érthető ok jogosulatlan
  feltöltésnél); átnevezési napló (régi cím → új cím), főlap a lomtárból, törölt projekt új néven; szkript nélküli
  űrlapok (új projekt / lap / mappa, lapműveletek, rejtés, zárolás, almappák, ZIP-letöltés); teljesítmény 1. kör
  (bélyegképek háttérsorban, azonnali `HEAD /`, lapszám beolvasás nélkül); a `server/docs` takarítása (a `PERF.md` a
  gyökérben, az elavult tervek törölve, a hivatkozásaik is).

## Szabályok és buktatók (olvasd el az AGENTS.md-t is)

- Válasz mindig magyarul. Commit csak a felhasználó elfogadása után; push soha magadtól. Fájl törlése engedélyköteles.
- Eszközök: Swift `~/X-Code/RunTime/Swift/6.0.3/usr/bin/swift` (a PATH-on lévő 5.9 nem jó), Node
  `~/X-Code/RunTime/NodeJS/current/bin/node`. A teszt: `server/test.sh --all` (bash 4 kell, magától keresi).
- Helyben egy debug szerver fut: `.claude/launch.json` „thinknodes-debug” (8888). Swift-változás után újra kell
  indítani (preview_stop / preview_start), és szólni a felhasználónak.
- A beépített böngészőpanel helyett valódi Chrome-ot használj: `server/Tests/Perf/chrome.mjs` (`launch`, `input`,
  `js`; JS nélküli próba: `Emulation.setScriptExecutionDisabled`). Bejelentkezett próbához ideiglenes adatmappa és
  tesztfiókok kellenek (`htpasswd -bnBC 4 x JELSZÓ` → `.settings.json` `users`), ideiglenes launch-bejegyzéssel
  (`--project:<mappa>`), amit a végén vissza kell állítani.
- A böngészőpanel indításkor megnyitja a `/` címet és másodpercenként `HEAD /`-et küld: nagy adatmappán ez terheli a
  szervert (a `HEAD /` már olcsó, de a főoldal bélyegképei elindulnak). Mérésnél a panel fülét azonnal a `/health`
  címre kell navigálni.
- **Hiteles mérés előtt állj meg és szólj** (a felhasználó leállítja a többi folyamatot); a mérés legyen rövid, a
  várható időt előre mondd meg. Tájékoztató próba mehet, de a számait nem szabad eredményként közölni.
- A `server/docs/whiteboard-plan.md` a felhasználó saját, nem követett terve: ne commitold és ne módosítsd kérés
  nélkül (a `web-elo-ablak-plan.md` már követett, a megvalósítás állapotával). A `whiteboard-plan.md` még a már törölt `files-plan.md`-re és
  `sitemap-plan.md`-re hivatkozik (a felhasználó fájlja: szólj neki, ne javítsd magadtól).

## Hátra – fontossági sorrendben

### 1. Pásztázás – megoldva helyben (2026-12-01), élesítés után ellenőrizendő
- Az ok a háttérrács volt (minden egérmozdulatra újrarajzolta a teljes vászonelemet; Safariban a kép lemaradt az egér
  mögött) – nem a hálózat és nem a publikus felhasználó. Javítva: a rácsot mozdulat közben a grafikus kártya mozgatja
  (PERF.md „A háttérrács pásztázás közben”, kapcsoló: `gridPad`). A felhasználó helyben, Safariban ellenőrizte
  (`projects/panteszt`, `p100` lap: tökéletes). Hátra: élesítés után az éles szerveren megnézni; textúrás téma és
  vászonszínű dobozok (BUGS.md).

### 2. KÖVETKEZŐ – pásztázás tartalmas lapon (felhasználói jelentés, 2026-12-01; kezdés előtt rákérdezni)
- Élesben (1.7) a pásztázás jelentősen javult, de **textúrás témán, képekkel, .web dobozzal és átlátszó vászonszínű
  dobozokkal még lassú / utánhúz** (sima lapon helyben tökéletes). A szerver válaszideje a pásztázást nem érinti
  (mozdulat közben nincs kérés); az elején az érkező képek / előnézetek dekódolása számíthat.
- Gyanúk: a rács kivágásai (`cutGridHoles`) és a textúra (`drawTexture`) – a rács vászoneleme ráhagyással mozog, de
  a kivágások csoporthúzáskor képkockánként rajzolnak; az átlátszó dobozok maszkjai (`underMasks`); képek dekódolása a
  kihagyott (`content-visibility`) dobozok előbukkanásakor; élő .web ablakok (Safariban közös szál). Kizárásos keresés
  kapcsolókkal (`grid: "none"`, `webLive: false`, „Díszítő háttér kikapcsolása”), Safariban szemmel a felhasználóval.
- Ugyanitt kis javítás: kikapcsolt rácsnál, textúra és kivágás nélkül a rács vászoneleme el is hagyható (most csak
  a pontok maradnak el).
- Utána: a régi rajzoló törlése (lent, 5. pont), majd a többi.

### 3. Teljesítmény, 2. kör (a főoldal és az oldaltérkép nagy adatnál)
- Mérőeszköz: `python3 server/Tests/Perf/make-structure.py <mappa> <bcrypt-hash>` (61 projekt, 1161 lap, 2610 fájl),
  majd a szerver `--project:<mappa>`-val, és `python3 server/Tests/Perf/server-pages.py <jelszó> [--runs 7]`.
- Tájékoztató próba (debug build, nem hiteles): a főoldal ~13 s → ~7 s lett, a nagy projekt oldaltérképe ~6,5 s.
- Teendő: előbb hiteles mérés **release builddel** (szólj előtte, a release build ~6 perc), utána a maradék költség:
  a projektkártyánkénti `lastEdited` mappabejárás (Model.swift), a `context()` / jogolvasás laponként, a főlapok
  beolvasása (`list(rootsOnly:)`), az oldaltérképen a lapokon használt fájlok keresése (`linkedFiles`: minden lap
  beolvasása), `folderTree`. Irány: gyorsítótár mappa + változásszám szerint (TODO.md „Teljesítmény”); a lap
  feloldása (`sheetPath`) mappabejárással jár – mérni, kell-e gyorsítótár.
- A bélyegkép-sor (Model.swift `thumbnailState` / `queueThumbnail`) új: nagy adatmappán, böngészőben nézd meg, hogy
  a helyettesítő képek után a kártyák tényleg frissülnek-e (élő frissítés, 1,5 mp-es összevonás a Server.swift-ben).

### 4. Google-bejelentkezés – a felhasználó döntése (2026-12-01): most kimarad
- A Google-fiók `sub` azonosítójának rögzítése az e-mail-cím mellé (most csak az e-mail köti a fiókot).
- A Fiókom oldalon a saját fiók Google-összekötése / leválasztása (most csak az admin teheti).
- Valódi Google-fiókkal csak a felhasználó tudja kipróbálni: a kódot tesztekkel fedd le, a próbát kérd tőle.

### 5. Kisebb, önállóan megoldható tételek (TODO.md / BUGS.md `-` jelűek közül a hasznosabbak)
- A régi („svg”) rajzoló törlése (engedélyezve; TODO.md „Új rajzoló”): a Safari-eltérés tisztázva (2026-12-01: nem rajzolási hiba), a pásztázás
  javítva; a régi rajzoló most az egyetlen összevetési alap (`?tnPerf={"renderer":"svg"}`); utána a `chrome-parity.mjs` / `safari-dom.py` sorsa.
- A húzás indulása nagy lapon (p1000: ~100 ms): a húzott doboz rétegének „előmelegítése” mérve (PERF.md „A húzás
  indulása”); a `chrome-drag.mjs` / `chrome-hitch.mjs` ellenőrizze, hogy a doboz tényleg elmozdult.
- Élő weboldal: az átméretezés képkockaidejének mérése; a sorosított oldal méretének csökkentése (BUGS.md).
- A `.web` ZIP (100 MiB) és a `.thnode` (12 MiB) darabolt, folytatható feltöltése (mint a projektcsomagé).
- Log: dobozcímkék saját mezője a `prompt()` helyett; `@` / `#` / `@/` javaslatlista új bejegyzésnél.
- A grafikon súgója a közös súgóra (tooltip.js) a böngésző `<title>`-je helyett.
- `server/Tests/Perf/main-page.py` elavult (a régi főoldali kártyát méri).
- Szkript nélkül a fájl- és mappaműveletek hibaüzenete általános: a hiba okát is megmutatni.
- A régi `?note=<doboz>` megjegyzésoldal még a régi statikus lapoldalt (`passivePage`, `sheet-view.js`) használja;
  átírása után a statikus ág és a `sheet-view.js` törölhető (engedéllyel).

### 6. Félretéve (a felhasználó döntése alapján később)
- Jelszópróba-korlát fordított proxy mögött: kapcsoló (alapból ki), `X-Forwarded-For` csak a helyi proxytól.

## Döntésre vár (kérdés-panelen kérdezd meg; a felhasználó ezt kérte az eldöntendőkhöz)
- .web webbetűk Chrome-ban (CORS): a felhasználó még nem döntött („még nem értem”) – röviden: CORS fejléc nélkül a .web
  saját betűfájljai Chrome-ban nem töltődnek be (tartalék betű látszik), Safariban igen; fejléccel betöltődnének, de a
  fájlokat más weboldal szkriptje is kiolvashatná. Ugyanígy a CDN-kérdés: a .web csak a saját szerverről tölthet, a
  külső címről (Tailwind CDN, Google Fonts) hivatkozott részek nem jelennek meg – a fájlokat a mappába kell másolni.
- Chromium törlése: a felhasználó feltétele, hogy előbb a külső weboldalak (URL-link) előnézete is megoldható legyen
  böngésző nélkül (TODO.md).
- Melyik rajzoló legyen az alap (`renderer` "svg" / "dom"), kell-e a nyugalmi kép – előbb mérés (PERF.md).
- A régi megtekintő (viewer.js) megszüntetésének sorrendje (a csak olvasható szerkesztőből hiányzik: exportok menü,
  napló, a bejelentkezett olvasó kijelölése a többieknek).
- E-mail-cím tárolása a fiókhoz (GDPR) vagy csak Google-fiók; ki rögzíthet projektet a főoldalon; felhasználónév-váltás
  (javaslat: megjelenített név a belépési név mellett).
- Projektimport (.zip) szkript nélkül, méretkorláttal – kell-e.
- A TODO.md és a BUGS.md `*` jelű tételei (struktúra-konténer, YouTube, témák, Log-állapotok, levélküldés stb.).

## A felhasználó kezében (`+` jelű tételek)
- Élesítés: „push” (verzióléptetés + release build); utána az éles szerveren: az ASCII-névátállítás (Admin), a régi
  laponkénti csevegésfájlok törlése, `grep -rl autoLayout /var/lib/thinknodes/Projects`, a `librsvg2-tools` és
  `libwebp-tools` csomag megléte.
- Safari / valódi mobil / érintőképernyő szemrevételezés (BUGS.md `+` tételei), valódi Google OAuth-próba.
