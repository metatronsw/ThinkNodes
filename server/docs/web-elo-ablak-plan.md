# Élő weboldal a vásznon: megvalósítási terv (2026-12-01)

> **Megjegyzés (2026-12-03):** ez a terv az első megvalósítást írja le. Azóta megváltozott: a futó ablakok kiosztása
> (aktív / felfüggesztett / passzív) és az előnézet (saját kép a böngészőben, nincs feltöltés, `/api/web-preview` és
> `/api/web-stale` megszűnt, a próbaszkriptek: `web-states-probe.mjs`, `safari-web-states.py`) – lásd
> `web-alvo-allapot-plan.md`.

A 2026-11-26-i tanulmány átdolgozása az új („dom”) rajzoló után. A döntéseket a felhasználó 2026-12-01-én hozta meg
(lásd 2. pont). Állapot: a terv 1–12. fázisa elkészült a `web-live` ágon (8. és 8/b. pont); nyitott a 6. fázis döntése (az új rajzoló alapértelmezése).

## 0. Parancs az új munkamenetnek

Az alábbi szöveg egy az egyben bemásolható egy új munkamenet első üzenetébe:

> Valósítsd meg az élő weboldal-ablakot a `server/docs/web-elo-ablak-plan.md` alapján. A tervet és a döntéseit a
> felhasználó jóváhagyta, a módosítás engedélyezett. Ne kérdezz vissza, kivéve ha a terv és a kód ellentmond egymásnak,
> vagy ha a terv „Megállás” pontjához érsz.
>
> Előkészítés:
> 1. Olvasd el teljesen ezt a tervet, az `AGENTS.md`-t és a `PERF.md`-t (rendszert mélyen érintő változás, animáció,
>    kompozitor-rétegek).
> 2. Más fejlesztés is futhat ebben a mappában. Ne nyúlj a más által módosított, commitolatlan fájlokhoz. Dolgozz külön
>    git worktree-ben, a `main` aktuális állapotából indított `web-live` ágon.
> 3. Ellenőrizd, hogy a 4. pontban felsorolt kódhelyek még így vannak-e. Ha valami elmozdult, előbb a terv szövegét
>    igazítsd a kódhoz.
>
> Végrehajtás:
> - A 7. pont fázisainak sorrendjében haladj. Minden fázis után futtasd a `server/test.sh`-t az érintett témákra
>   (`web`, `render`, `editor`, `collab`); a következő fázis csak zöld tesztekkel indulhat.
> - Az **1. fázis (prototípus) után állj meg**: írd be az eredményét a terv 8. pontjába, és mutasd meg a felhasználónak.
>   A többi fázis csak a jóváhagyása után indul.
> - Szerver: mindig a 8888-as porton, egyszerre csak egy. Ha már fut szerver, ne állítsd le: szólj, és addig Swift- és
>   JS-tesztekkel ellenőrizz. Swift-változás után a futó szervert release builddel (`server/deploy/build.sh`) kell
>   újraindítani, és szólni kell róla. Böngészős ellenőrzéshez: `server/run.sh --port:8888 --test`.
> - Böngészős ellenőrzés: valódi Chrome (`Tests/Perf/chrome.mjs`) és Safari WebDriver. A beépített böngészőpanel és a
>   fej nélküli Chromium nem hiteles. **Hiteles mérés előtt állj meg, és szólj**, hogy a felhasználó leállíthassa a többi
>   folyamatot. A mérések legyenek rövidek és célzottak, az időtartamuk előre jelezve.
> - Fájl törléséhez (a helyi próbaadatokon kívül) engedély kell. A 10. fázis kódtörlése (Chromium) jóváhagyott;
>   a régi rajzoló kódja nem törölhető.
>
> Lezárás:
> - Commit csak akkor, ha a felhasználó azt mondja: „elfogadva”. Push soha.
> - A végén rövid összefoglaló magyarul: mi készült el, mi maradt, mely tesztek futottak. A megoldatlan hibák a
>   `BUGS.md`-be, a félretett tételek a `TODO.md`-be, a kész tételek a `DONE.md`-be kerülnek (egy rövid mondat, dátummal).
>   Elfogadás után: `CHANGES.md` (csak felhasználói változás) és `README.md`.

## 1. Cél

- A .web mappára mutató linkes doboz (`link.kind == "web"`) **élő weboldalt** mutathat: olyan, mintha a dobozban egy
  önálló böngészőablak futna. A doboz mérete a böngészőablak mérete; a vászon nagyítása csak nagyítja a képet.
- **Prezentáció működő weboldallal:** az oldal kattintható, görgethető, navigálható. Előadáskor a követők a vezető
  aloldalát és görgetését látják.
- **Csak belső:** az oldal kizárólag a saját szerver erőforrásait éri el, a világhálót nem.
- **Nyilazható, rajzolható, kommentelhető:** az élő oldal a vászon része. Más doboz, vonal, jegyzet takarhatja, a filctoll
  és a lézer rárajzol. A nyíl **az oldal egy elemére** (gomb, link, `div`) is köthető.
- **A szerver nem futtat JS-t:** a fej nélküli Chromium-előnézet megszűnik. Az előnézeti képet a kliens készíti el a .web
  alapján, és feltölti.

## 2. Döntések (2026-12-01)

| Kérdés | Döntés |
|---|---|
| Internet a .web oldalban | **Szigorú, kivétel nélkül.** A .web CSP-jéből kikerül minden `https:` forrás és a popup (`allow-popups`, `allow-popups-to-escape-sandbox`), közvetlen megnyitáskor is. A CDN-t használó oldalak eltörnek; ezt a felhasználó elfogadta. |
| Rajzoló | **Csak az új („dom”) rajzoló.** A régi rajzolón a doboz továbbra is az előnézeti képet mutatja. Előfeltétel, hogy az új rajzoló legyen az alap; erről a felhasználó a mérés után dönt (6. fázis). Addig az élő mód a `?tnPerf={"renderer":"dom"}` kapcsolóval érhető el. |
| Letöltés (export) előnézete | **Mindhárom út együtt.** (a) A szerver az utolsó feltöltött képet és horgonyokat használja. (b) A lapoldal letöltés gombja szkripttel előbb frissíti az elavult előnézeteket. (c) Ha nincs kép, Swiftben rajzolt helyettesítő kártya. |
| Chromium | **Kivezetés** a kliensoldali előnézet elkészülte után, ugyanebben a munkában (10. fázis). |
| Aktiválás | 2026-12-02 óta **egy kattintás** a dobozon (mozdulat és módosító nélkül; az első kattintás nem jut az oldalra), vagy **Enter** a kijelölt élő dobozon: interaktív állapot. A húzás a dobozt mozgatja. Interaktívan a doboz kerete (6 px-es sáv, sarkok) a vászoné: húzás, méretezés, Ctrl: vonal. **Kilépés:** Esc vagy kattintás az oldalon kívül. Korábban dupla kattintás kellett. |
| Korlát | Egyszerre legfeljebb **3 élő ablak**. A látható területről kiesett ablak **10 mp után elalszik**; az állapota elvész, és az előnézeti kép látszik. |
| Átméretezés | **Élőben, képkockánként**: az oldal a húzás alatt folyamatosan újrarendeződik. |
| Kiegészítők | **Oldalnagyítás** (`webScale`) és **Pillanatkép** gomb ebben a munkában. **Előadás-szinkron** az utolsó, önálló fázis (11.); ha idő vagy kockázat miatt elmarad, a `TODO.md`-be kerül. |

## 3. Működés a felhasználó szemével

**Panel** (a kijelölt .web dobozon, a mai „Előnézet generálása” és „Publikus” mellett):
- **Megjelenés:** Előnézet / Élő. Közös a lap minden szerkesztőjének; a modellben tárolódik.
- **Oldalnagyítás:** 25–200%, alapból 100%. Élő módban és az előnézetben is érvényes.
- **Újratöltés**, **Kezdőlap**: csak élő módban.
- **Pillanatkép:** csak élő módban. Az élő állapot (aloldal, görgetés) lesz a doboz saját előnézete és az export képe.
  Mellette **Pillanatkép törlése**.
- **Horgony** (kijelölt vonalon, ha a vége egy elemhez kötött): az elem rövid neve, mellette **Leválasztás**.

**Állapotok** (csak az új rajzolóval, élő módú dobozon):

| Állapot | Mit lát | Egér | Mikor |
|---|---|---|---|
| alvó | előnézeti kép (pillanatkép, ha van) | a vászoné | a 3-as korlát fölött, 10 mp-e a látható területen kívül, a képernyőn 160 px-nél kisebb, „Animációk leállítása” bekapcsolva, a régi rajzoló, vagy zárt (fel nem oldott) .web |
| betöltés | előnézeti kép, majd áttűnés az oldalra | a vászoné | az iframe `ready` üzenetéig, legfeljebb 10 mp-ig; utána is az oldal látszik |
| passzív | 2026-12-02 óta: kijelöletlenül álló oldal (animáció – `element.animate()` is –, képkocka-visszahívás, `setInterval` és 1–100 ms-os `setTimeout`, videó, hang szünetel; a 0 ms-os és hosszabb `setTimeout` fut, így a betöltés befejeződik); kijelölve fut (a vászon mozdulata alatt áll), saját görgetősávval a jobb szélen / alul | a vászoné: kijelölés, húzás, átméretezés, vonal, filctoll; a görgetősáv az oldalé | alapállapot élő módban |
| interaktív | futó oldal, kiemelt (kék) keret; az „Élő – Esc: kilépés” felirat 2026-12-02-én megszűnt | az oldalé: kattintás, görgetés, gépelés; a keret (szél, sarkok) a vászoné | egy kattintás, vagy Enter a kijelölt dobozon |

- Élő módú dobozon a dupla kattintás **nem** nyitja meg a .web-et új lapon. A megnyitás a hivatkozásikonnal marad
  (`hotkeys.json`: „Dobozhivatkozás megnyitása”). Előnézet módban a mai működés marad.
- Interaktív állapotban a szerkesztő gyorsbillentyűi nem működnek (a billentyűket az iframe kapja); ez szándékos.
- Elsőbbség a 3 hely kiosztásánál: az interaktív, a kijelölt, majd a nézet közepéhez legközelebbi doboz.

**Nyíl egy elemre:** új vonal húzásakor (Ctrl + húzás) vagy vonalvég áthúzásakor, ha a mutató egy élő (passzív) doboz
fölött áll, az oldalon kiemelődik az alatta lévő elem (gomb, link, beviteli mező, `id`-s vagy `data-anchor` elem, egyéb
blokkelem). A **Ctrl** a húzás végéig nyomva (2026-12-02 óta, korábban SHIFT) elengedéskor a
vonalvég ehhez az elemhez kötődik – nagy elemen (legalább 80×40 képpont: kártya, kép, blokk) az elemen belül, a mutató
helyén (százalékosan), kisebb elemen (gomb, link, mező) mindig az elem közepén (`at: [0.5, 0.5]`). Ha a mutató alatt nincs
választható elem, vagy a doboz nem élő (statikus raszterkép), a vég a dobozon belüli szabad helyhez kötődik (százalékos
pont). **Ctrl nélkül** (közben felengedve) a doboz széle. A Ctrl váltása húzás közben azonnal újraszámolja a véget az utolsó
mutatóhellyel (`modifiers` → `updatePointer`). Alt ehhez sehol nem kell (2026-12-02, felhasználói döntés).

## 4. Mai állapot (kódhelyek, 2026-12-01)

| Terület | Most | Hol |
|---|---|---|
| Rajzoló-választás | `renderer: "svg"` az alap; `domRenderer` konstans | `Public/editor.js:62`, `:67` |
| Új rajzoló jelenete | `DomScene`: a világkonténerben dobozonként külön SVG (`NodeBox`), a vonalrétegek a dobozok közé szúrva, DOM-sorrend = rétegsorrend | `editor.js` ~6896–7012 (`boxProps`, `NodeBox`, `DomScene`, `DomViewLayer`, `canvasLayer`) |
| Világ-elemek CSS | `.world-svg { position: absolute; overflow: hidden; pointer-events: none }` | `Public/app.css:261` |
| Távoli dobozok | `cullNodes`: `content-visibility: hidden` a 3 × 3 képernyőnyi területen kívül | `editor.js` ~2297 |
| Húzott doboz mozgatása | `steadyTransform` a doboz `.world-svg` elemén (`batchShift`, `liftShift`) | `editor.js` ~75, ~1450, ~3050 |
| Előnézet a dobozban | SVG `<image>`, `webPreviewHref`, `previewRatios` (8-as lépés), `trackWebPreview` | `editor.js` ~6440–6470, ~6358 |
| Előnézet frissítése | `awaitWebPreview`: `&state=1` figyelése, `&v=` újratöltés | `Public/web-preview-refresh.js` |
| Dupla kattintás a dobozon | előnézetes dobozon `followBoxLink` | `editor.js` ~6507 |
| Enter a vásznon | a keresőmezőt fókuszálja | `editor.js` ~4551 |
| YouTube-lejátszó | iframe foreignObject-ben (minta, de nem ezt követjük) | `editor.js` ~6327 `renderVideoControl` |
| .web kiszolgálás | `serveWebPresentation`: bérlet, `<base>` beszúrás, `_tn-preview` és `&state=1` | `Sources/ThinkNodes/Server.swift` ~2261–2330 |
| .web fejlécek | `X-Frame-Options: DENY`, CSP `sandbox allow-scripts allow-popups allow-popups-to-escape-sandbox`, `https:` források, `frame-ancestors 'none'` | `Sources/ThinkCore/WebPresentation.swift` ~197–230 (`WebAsset.response`) |
| Szerkesztő CSP | `frame-src 'self' https://www.youtube-nocookie.com` már van | `Sources/ThinkCore/Pages.swift:74` |
| Chromium-előnézet | `WebScreenshot`: `find`, `schedule`, `render`, `browser`, `offlineArguments` | `WebPresentation.swift` ~450–680 |
| Előnézet keresése, állapota | `webAsset(size:live:)`, `webPreviewState` | `Sources/ThinkCore/Model.swift` ~3330, ~3379 |
| Export: .web előnézet címe | `target(_:)` → `url + "_tn-preview"` | `Sources/ThinkRender/Rendering.swift` ~2095 |
| Vonalgeometria | JS: `edgeEndpoint`, `edgeGeometry`, `borderPoint`; Swift: `borderPoint`, a vonal rajza | `Public/geometry.js` ~156, ~245; `Rendering.swift` ~135, ~1890 |
| Vonal modell | `ConnectionTarget {node, point}`, `Connection.source` / `srcPt` | `Sources/ThinkRender/DrawingModel.swift` ~490–530 |
| Doboz-mezők | `staticPreview`, `webPublic`, `CodingKeys`, dekóder | `DrawingModel.swift` ~328, ~381, ~857 |
| Átmeneti WS-üzenetek | `scroll` keret (doboz görgetése), `present` (előadás kerete) | `Sources/ThinkNodes/Collaboration.swift` ~123, ~605; `Public/collaboration.js` ~125–160 |
| Lapoldal letöltés gombjai | `/export/svg/…` link; `site-mode.js` elfogja | `Server.swift` ~2748, ~3343; `Public/site-mode.js:28` |
| Képek a mappában | YouTube-bélyegkép a lap mappájában, `.youtube/` almappa | `Model.swift` ~1546 |
| ZIP-csomag | a rejtett (`.`) fájlok nem kerülnek bele (a generált előnézet sem) | `Sources/ThinkCore/ProjectPackage.swift` ~410 |
| Telepítés | `install.sh` `chromium-headless`, `daemon.sh` `THINKNODES_CHROMIUM`, `Launch.swift` súgó | `server/deploy/`, `Sources/ThinkNodes/Launch.swift:68` |
| Tesztek | `WebPresentationTests.swift`, `Tests/Editor/*.mjs`, `test.sh` `web` téma | `server/Tests/` |

## 5. Felépítés

### 5.1 Az élő iframe helye: a világkonténerben, `z-index`-szel

- Az élő doboz iframe-je egy `div.web-live` csomagolóban ül, **a `.world` közvetlen gyermekeként**. Ugyanabban a
  koordináta-rendszerben áll, mint a `NodeBox` SVG-k: `left` / `top` a munkalap koordinátáiban
  (`node.position − drawn/2`), a méret `drawn.width × drawn.height`. A pásztázást és a nagyítást a `.world-shift`
  transzformja viszi, külön munka nélkül.
- **Rétegsorrend `z-index`-szel, nem DOM-sorrenddel.** Az iframe a DOM-ban való áthelyezéskor újratöltődik, és a Vue
  átrendezéskor `insertBefore`-ral mozgatja az elemeket. Ezért:
  - a `DomScene` minden gyermeke (doboz-SVG, vonalréteg, fogantyúréteg) `z-index`-et kap a mostani sorrendje szerint
    (`2 × sorszám`);
  - az élő csomagolók a jelenet **végén**, azonosító szerint rendezett, kulcsolt listában állnak, `z-index`-ük
    a dobozuké + 1. Átrendezéskor csak a `z-index` változik, az iframe nem mozog;
  - az `Element.moveBefore()` nem kell (a Safari támogatása bizonytalan).
- A csomagoló: `border-radius: 5px; overflow: hidden` (az előnézetes doboz alakja), `pointer-events: none` (passzív),
  interaktívan `auto`. A doboz kerete és árnyéka az SVG-ben marad. A kijelölés kerete és a fogók a fogantyúrétegben
  vannak, amely a jelenet tetején áll, így az élő oldal fölött is látszanak.
- **Oldalnagyítás:** az iframe CSS-mérete `drawn / webScale`, a csomagolón belül `transform: scale(webScale)`,
  `transform-origin: 0 0`. Ez csak beállításkor változik, mozdulat közben nem.
- **Húzás:** a `batchShift` és a `liftShift` a doboz `.world-svg` eleme mellett a csomagolót is mozgatja
  (`steadyTransform`). Erre egy közös segéd kell (`nodeElements(id)`: a doboz SVG-je és az élő csomagolója).
  Más felhasználó élő mozgatása (`motions`) is a csomagolót követi.
- **Átméretezés:** a csomagoló és az iframe mérete képkockánként követi a `drawn` méretet (élő újrarendeződés). Kockázat:
  a Chrome a méretváltozásnál újrarétegez (PERF.md 10. szabály). Ezt a 12. fázisban mérni kell. Ha nem fér bele, a
  tartalék megoldás: húzás közben csak a csomagoló nő (`object-fit`-szerű nyújtás), az iframe elengedéskor kap új méretet.
- **Távoli dobozok:** a `cullNodes` a csomagolókra is beállítja a `content-visibility`-t. A 10 mp-es elalvást az
  élő-kezelő számolja (5.3).

### 5.2 Iframe-attribútumok és szerver

- `src`: a .web saját címe (`destination.href`, `/projekt/…/név.web/`).
- `sandbox="allow-scripts"`. **Soha nem `allow-same-origin`:** a .web ugyanarról a szerverről jön, így az oldal elérné a
  szerkesztő munkamenetét. Nincs `allow-popups`, `allow-forms` és `allow-top-navigation` sem.
- `allow=""`, `referrerpolicy="no-referrer"`, `loading="eager"` (a betöltést az élő-kezelő ütemezi), `title` = a .web
  neve, `tabindex="-1"` passzívan.
- **.web HTML válasz** (`WebAsset.response`):
  - az `X-Frame-Options` kikerül;
  - `frame-ancestors` = a kiszolgáló kifejezett originje (`Self.origin(of:)`, mint a `script-src`-nél). A homokozó
    átlátszatlan originjére a `'self'` nem mindig illeszkedik;
  - a `sandbox` direktívából kikerül az `allow-popups` és az `allow-popups-to-escape-sandbox`;
  - minden direktívából kikerül a `https:`; marad a saját origin, a `data:` és a `blob:`;
  - a beszúrt `<base>` után egy `<script src="/web-bridge.js?v=…"></script>` (a híd, 5.4). Mindig bekerül, de csak a
    szülő kézfogására indul el.
- **Navigáció az iframe-ben:** a szerkesztő `frame-src`-je (`'self'` + YouTube) minden iframe-navigációra érvényes, így
  az élő oldal külső címre nem navigálhat.
- **Jogosultság:** változatlan. Ha a .web zárt és nincs feloldva, a dobozon nincs `destination.preview`; ilyenkor élő
  mód nincs, a doboz alszik.

### 5.3 Élő-kezelő a szerkesztőben (`Public/web-live.js`)

Új modul, az `editor.js` csak bekötést kap:
- **Bemenet:** az élő módú dobozok, a nézet (a rögzítéskor, mozdulat közben nem), a kijelölés, `motionOff`
  (`[data-still]`), `domRenderer`.
- **Kimenet:** dobozonként az állapot (`sleep` / `loading` / `passive` / `active`) reaktív `Map`-ben. Ezt a `DomScene`
  olvassa a csomagolók kirajzolásához (7. szabály: a doboz csak a saját állapotát olvassa).
- A helyek kiosztása a nézet rögzítésekor (`commitView`) és a kijelölés változásakor fut, mozdulat közben nem.
  Időzítő csak az elalváshoz kell, és csak akkor fut, ha van élő doboz a területen kívül (1. szabály).
- **Interaktív állapot:**
  - belépés: dupla kattintás (`onDblclick` ~6507: élő módú .web dobozon `followBoxLink` helyett), vagy Enter
    (~4551 előtt: egyetlen kijelölt élő doboz esetén);
  - kilépés: `pointerdown` a vásznon a csomagolón kívül, Esc a hídtól (`escape` üzenet), egy másik doboz interaktívvá
    tétele, vagy a doboz törlése / elalvása;
  - interaktívan a görgő az oldalé (a vászon nem nagyít), a kurzor az oldalé.
- **„Animációk leállítása”:** minden élő ablak elalszik; visszakapcsoláskor újra betöltődnek.
- **Kapcsolatvesztés:** az iframe-et nem kell bántani, a betöltött oldal tovább fut (9. szabály).

### 5.4 Híd az oldal és a szerkesztő között (`Public/web-bridge.js`)

A homokozó miatt a szülő nem lát bele az oldalba. A szerver minden .web HTML-be beteszi ezt a kis szkriptet. Ha az
oldal nem iframe-ben fut, vagy nem kap kézfogást, nem csinál semmit.

**Biztonság:**
- A szerkesztő csak a saját élő iframe-jétől fogad üzenetet: `event.source === iframe.contentWindow`. Az origin `"null"`,
  ezért a szülő `"*"` célorigint használ, és **titkot nem küld** (csak koordinátát, választót).
- A híd csak a szülőtől fogad üzenetet: `event.source === window.parent`.
- Minden bejövő üzenetet a szerkesztő alakra és méretre ellenőriz: számok végesek, választó legfeljebb 256 karakter,
  horgonyból legfeljebb 64, pillanatkép-jelölés legfeljebb 20 MB. Az oldal saját szkriptje hamis üzenetet küldhet;
  ez legfeljebb a saját dobozának horgonyait vagy képét ronthatja el, és ez elfogadott.
- A pillanatkép-jelölés a szerkesztőben **csak képként** jelenik meg (SVG mint `<img>`: nem futtat szkriptet, nem tölt
  külső erőforrást).

**Üzenetek** (mind `{tn: 1, type, …}` alakú objektum):

| Irány | `type` | Tartalom | Mire |
|---|---|---|---|
| szülő → híd | `hello` | `{channel}` | kézfogás; a híd ettől indul |
| híd → szülő | `ready` | `{path, title}` | betöltve; az aloldal útvonala a .web-en belül |
| szülő → híd | `watch` | `{selectors: [...]}` | ezek helyét kéri folyamatosan |
| híd → szülő | `rects` | `{viewport: [w, h], scroll: [x, y], rects: {választó: [x, y, w, h] \| null}}` | horgonyok helye a nézetablakban, CSS-px. Görgetéskor, átméretezéskor, `ResizeObserver`-/`MutationObserver`-változáskor; legfeljebb képkockánként egyszer, változás nélkül nem |
| szülő → híd | `pick` | `{x, y}` (nézetablak CSS-px) vagy `null` (vége) | elemkeresés vonalhúzás közben; a híd kiemeli az elemet |
| híd → szülő | `picked` | `{selector, label, rect}` vagy `null` | a mutató alatti elem |
| híd → szülő | `escape` | – | Esc az oldalon |
| híd → szülő | `nav` | `{path, scroll: [x, y]}` | aloldal-váltás és görgetés (előadás-szinkronhoz; ritkítva, 200 ms) |
| szülő → híd | `goto` | `{path?, scroll?}` | előadás-szinkron, Kezdőlap |
| szülő → híd | `capture` | `{anchors: [...]}` | pillanatkép kérése |
| híd → szülő | `captured` | `{markup, resources: [url…], size: [w, h], rects}` vagy `{error}` | a sorosított oldal (5.6) |

**Választó** (`picked.selector`), elsőbbségi sorrendben: `#id` → `[data-anchor="…"]` → `tag[name="…"]` →
szerkezeti út (`main > section:nth-of-type(2) > button:nth-of-type(1)`), legfeljebb 8 szint. A `label`: a felirat
(`aria-label`, szöveg, `title`), legfeljebb 40 karakter. Választható elem: `a`, `button`, `input`, `select`,
`textarea`, `[role=button]`, `[id]`, `[data-anchor]`; ha egyik sem, a legközelebbi blokkelem (`div`, `section`,
`article`, `li`, `img`, `figure`), legalább 8 × 8 px-es.

### 5.5 Horgonyos nyilak

- **Modell** (`DrawingModel.swift`, JS normalizálás az `editor.js`-ben):
  - `ConnectionTarget.anchor: String?`, csak `node` mellett érvényes (`isValid`);
  - `Connection.sourceAnchor: String?`, JSON-kulcsa `srcAnchor`;
  - a JS-ben `edgeEndpoint` visszaadja az `anchor`-t is.
- **Hely:**
  - élő dobozon a híd `rects` üzenetéből: `x_doboz = node.x − drawn.width/2 + rx · webScale`, ugyanígy y;
  - egyébként a tárolt horgony-helyekből: pillanatkép (5.7), ha nincs, az előnézet kísérője (5.6). Ezek a
    nézetablakhoz viszonyított arányok (0–1), a doboz méretével szorozva;
  - ha egyik sincs, vagy az elem nem található (`null`): a vonal a doboz széléhez csatlakozik, mint ma.
- **Geometria:** az `edgeGeometry` (JS) és a Swift-pár a horgonyos végnél a doboz helyett egy ál-dobozzal számol: a
  horgony téglalapja, `rectangle` alakkal. A `borderPoint` erre adja a csatlakozási pontot. Ha a horgony téglalapja
  kilóg a dobozból (kigörgetett elem), a dobozra vágott pont lesz a vég. Az oda-vissza pár eltolása horgonyos vonalnál
  nem kell.
- **Mozgás:** a `rects` változásakor csak az érintett vonalak rajzolódnak újra. A vonal `d` változik a festési egység
  határán belül; a mozgó vonalak rétege nem kell (PERF.md 10. szabály).
- **Választás:** új vonal (Ctrl + húzás) és vonalvég-húzás közben, ha a mutató élő, passzív doboz fölött áll, a
  szerkesztő képkockánként egyszer `pick`-et küld; a válasz (`picked`) jelzi a célt. Elengedéskor a vég
  `{node, anchor}` lesz – csak Ctrl-lal (`insideBinding`, a húzás végéig nyomva); nélküle a doboz széle. Az Alt kivétel megszűnt (2026-12-02).
  Egyszerre egy `pick` kérés megy (a válaszig csak a legutolsó hely vár); a híd elemenként egyszer számol választót.
  A kiemelést a szerkesztő rajzolja a saját rétegében (`pickHighlight`, 2026-12-02; korábban a híd az oldalba írt egy
  kiemelő elemet, ami Safariban az oldal újrafestését kérte a szerkesztő szálán). A legutóbbi válasz eleme csak addig
  számít, amíg a mutató az elem téglalapján belül van: a válaszig a vég nem ragad az elhagyott elemre.
- **Szabad pont (Ctrl, 2026-12-02):** Ctrl-lal bármely dobozon (élő webdobozon elem híján, vagy raszterképes
  webdobozon) a vég `{node, at: [x, y]}` lesz, az arányok 0–1 között, a doboz bal felső sarkától, 4 tizedesre kerekítve
  (`placeWithin`). A forrásvégen `Connection.sourceAt`, JSON-kulcsa `srcAt`. Érvényes csak `node` mellett
  (`ConnectionTarget.validAt`); a dekóder az érvénytelent eldobja. Geometria: 0 méretű ál-doboz a ponton
  (`placedBox` a JS-ben, `anchorBox(ratios:)` a Swiftben); a vonal a pontig fut. Ugyanarra a dobozpárra több vonal is
  mehet, ha a horgonyuk vagy a szabad helyük más (szerver `duplicateConnections`, `collaboration.js`, a visszavonás
  `replayChanges`-e). Panel: végenként „Rögzített pont: 30% · 40%” és leválasztás. Markdown: `név › 90% · 10%`.
- **Hely az elemen belül (Ctrl, 2026-12-02):** nagy elemen (a híd `picked` téglalapja legalább 80×40 oldal-képpont) a vég
  `{node, anchor, at}`: az `at` itt az elem téglalapjához mért arány (`placeWithinPicked`); kisebb elemen `at: [0.5, 0.5]`. Rajz: előbb a horgony ál-doboza,
  benne a pontnyi ál-doboz; ha a horgony helye nem ismert (sem élő, sem tárolt), az `at` nem számít (az elem, híján a doboz
  széle). A régi megtekintő (`?viewer=live`) húzáskor az ilyen véget a doboz egészéhez igazítja. Panel: „Horgony: választó,
  75% · 25%”; Markdown: `név › \`választó\` · 75% · 25%`. Húzás közben az előnézet a most jelzett elem téglalapjából rajzol.
- **Vonal fölött (Ctrl, 2026-12-02):** a vonal kettéválik egy csomóponttal, az új vég abba fut (a túlsó végből induló vonal
  nem cél: kettős útvonal lenne). A húzott vonal előnézete (`overlay-layer`) minden élő ablak és doboz fölött
  (`.world > .world-svg.overlay-layer`: a korábbi szabályt a `.world > .upper` z-indexe felülírta, élő ablakos lapon a
  dobozok mögé került).
- **Görgetősáv (2026-12-02):** kijelöletlen élő ablakon is (a doboz rétegében), alvó dobozon az utolsó ismert méretből.
- **Futási szabály (2026-12-02):** a kijelölt élő doboz mindig fut, kivéve a vászon görgetése (pásztázás, kerekes
  nagyítás) és az objektummozgatás alatt (lenyomás a dobozon felengedésig, húzás, csoportos, klónozó és méretező
  mozdulat). Vonalhúzás, téglalapos kijelölés és a görgetősáv húzása közben fut.
- **Panel:** a kijelölt vonalon „Horgony: ‹felirat›” és Leválasztás. A felirat a legutóbbi `picked.label`; nem
  tárolódik, a választóból áll elő.
- **Export, statikus kép:** a Swift-rajzoló a tárolt horgony-helyekkel rajzolja a vonalat (5.6, 5.7).
- **Markdown-export** (`Rendering.swift` ~2252 `endpoint`): a doboz neve után `› választó`.

### 5.6 Előnézet a kliensen (a Chromium helyett)

**A kép készítése** (`Public/web-snapshot.js`, közös a szerkesztőnek és a `site-mode.js`-nek):
1. Rejtett iframe a 5.2 attribútumaival, a doboz mérete / `webScale` CSS-pixelben. A csomagoló a látható területen belül
   áll, a vászon alatt (`z-index: -1`, `opacity: 0`, `pointer-events: none`); hogy a böngésző ne fojtsa le, a
   prototípus dönti el (1. fázis).
2. `ready` után `document.fonts.ready` és 1,5 mp várakozás (a híd jelzi), majd `capture`.
3. A híd klónozza a DOM-ot, a számított stílusokat beírja az elemekbe, a `canvas` elemeket `toDataURL`-lel képpé
   cseréli (ha szennyezett, üres hely). A képek, háttérképek és betűk **címét** gyűjti, és küldi: `captured`.
4. A szerkesztő (azonos origin, sütivel; 2026-12-16 óta csak a doboz projektjének `.web`-címeiről, `ownURL`) letölti az erőforrásokat, `data:` URL-re cseréli őket (legfeljebb 200 db és
   20 MB), majd SVG `foreignObject`-be csomagolja, `<img>`-be tölti (`blob:`), canvasra rajzolja a 2× sűrűséggel
   (legfeljebb 4096 px; a mai `plan` szabálya), és WebP-t készít (`toBlob`, tartalék PNG).
5. **Tartalék, ha a canvas szennyezett** (Safari és `foreignObject`): a szerkesztő a letöltött erőforrásokat `data:`
   URL-ként visszaküldi a hídnak, és a híd egy beszállított DOM-raszterizálóval (html2canvas-szerű, `Public/vendor/`)
   rajzol az iframe-ben. Ez csak akkor kell, ha az 1. fázis szerint a főút Safariban nem megy.

**Feltöltés:** `PUT {.web cím}_tn-preview?w=&h=` (CSRF-fejléc, `image/webp` vagy `image/png`, legfeljebb 8 MB), mellette
a horgonyok `X-ThinkNodes-Anchors` fejlécben JSON-ként, vagy `multipart`-ban (a megvalósító választ).
- **Jog:** aki a lapot szerkesztheti, és a .web-et olvashatja (projekttag vagy admin, feloldott jelszóval). Vendég és
  csak olvasó nem tölt fel.
- **Ellenőrzés:** `WebScreenshot.pixelSize` szerint érvényes kép, a mérete ±2 px-re egyezik a `plan(size)`-zal.
- **Írás:** atomi (ideiglenes fájl, majd csere) a `.név.web.tn-preview.webp` helyére (egy kép marad, mint ma), mellé a
  kísérő `.név.web.tn-preview.json`: `{width, height, anchors: {választó: [x, y, w, h] arányokban}}`.

**Elavulás és ütemezés:**
- A `webPreviewState` válasza: `{pending: false, stale: Bool, version}`. Elavult, ha nincs generált kép, más a mérete,
  vagy az oldal (index fájl, .web mappa) újabb nála (a mai `fresh` szabálya).
- A `find` nem ütemez többé; a meglévő (akár elavult) képet adja, ennek híján a mai keresési sorrendet.
- A szerkesztő (szerkesztési joggal) dobozonként kéri az állapotot, mint ma a `trackWebPreview`. Elavult képnél sorba
  teszi a generálást: egyszerre egy, `requestIdleCallback`-kel, átméretezés után 2 mp csend után, mozdulat közben soha.
- Feltöltés után a kliens átmeneti WS-üzenetet küld (`{webPreview: hivatkozás, version}`, a `scroll` keret mintájára,
  `Collaboration.swift`-ben ellenőrizve és továbbítva). A szobában lévők újratöltik a képet (`&v=`).
- A ZIP-csomag továbbra sem viszi a generált képet; importálás után a kliens újra elkészíti.

### 5.7 Pillanatkép (dobozonként)

- A panel gombja az élő iframe-ből készít képet, ugyanazzal a menettel (5.6, 2–4. lépés), de a **látott** állapotból:
  aloldal, görgetés, kitöltött űrlap. A doboz méretében.
- **Tárolás:** a lap mappájában, a YouTube-bélyegképek mintájára: `.tn-web/<doboz-azonosító>.webp` és `.json`
  (horgonyok). A dobozon `webSnapshot: "<változat>"` mező (közös szerkesztésen át mentve); ettől töltik újra a többiek.
- **Végpont:** `PUT /api/web-snapshot/<lap>?id=<doboz>`; `GET` ugyanitt `&v=` változattal; `DELETE` a törléshez. Jog:
  a lap szerkesztése.
- **Elsőbbség:** alvó állapotban és exportban a pillanatkép > a .web közös előnézete > helyettesítő kártya. A horgonyok
  ugyanígy.
- **Takarítás:** ha a doboz törlődik, vagy a `webSnapshot` mező kikerül, a szerver a lap mentésekor törli a hozzá
  tartozó fájlokat. Ehhez a lap mentése összeveti a régi és az új dobozlistát. Visszavonáskor a kép nem jön vissza; a
  doboz előnézetre esik vissza. Ez elfogadott, a `node-types.md`-be beírandó.

### 5.8 Letöltés (export)

- **(a) Szerver:** az önálló SVG (`selfContainedSVG`) és a lapoldal előnézete a pillanatképet, ennek híján a közös
  előnézetet ágyazza be a doboz méretére vágva (mint ma). A horgonyos vonalak a tárolt helyekkel rajzolódnak.
- **(b) Frissítés letöltés előtt:** a `site-mode.js` elfogja a `/export/svg/…` kattintást (ezt ma is teszi). Ha a
  felhasználó szerkesztheti a lapot:
  1. `GET /api/web-stale/<lap>` a lap elavult .web dobozairól (hivatkozás, méret, `webScale`);
  2. a `web-snapshot.js` sorban elkészíti a képeket, „Előnézetek frissítése (2/5)…” jelzéssel, dobozonként legfeljebb
     15 mp-cel;
  3. a letöltés indul. Hiba vagy időtúllépés esetén a letöltés a meglévő képpel megy, és rövid jelzés látszik.
- **(c) Szkript nélkül** (ZIP-űrlap, szkript nélküli oldal) és kép híján: a Swift egy helyettesítő kártyát rajzol (a
  `serveWebPresentation`-ben lévő „Nincs elérhető előnézet” SVG mintájára: ikon, a .web neve, „Élő weboldal”), és ezt
  ágyazza be.

### 5.9 Előadás-szinkron (11. fázis)

- Előadáskor a vezető élő dobozainak hídja `nav` üzenetet küld (aloldal, görgetés, 200 ms-onként legfeljebb egyszer).
- A szerkesztő átmeneti WS-üzenetként továbbítja: `{webNav: doboz, path, scroll}`. Csak a vezetőtől fogadja el
  (`Collaboration.swift`: `room.presentation?.client == client`).
- A követőnél (`following`) az élő doboz `goto`-t kap. Ha alszik, felébred (az előadás kerete a látható terület). Az
  útvonal csak a .web-en belüli relatív út lehet (ellenőrizve), görgetés 0–100 000.
- Kényszerített követésnél (`forcedFollow`) a követő nem léphet interaktív állapotba.

## 6. Teljesítmény (PERF.md szabályai)

- Az élő oldal a felhasználó választása, ezért az 1. szabály („nyugalomban nincs munka”) alól tudatos kivétel. A
  szerkesztő saját munkája nyugalomban viszont nulla marad: nincs időzítő, rAF vagy `pick` élő doboz nélkül, és a `rects`
  csak változáskor jön.
- **Kié a terhelés:** az élő oldal a néző gépén fut. Safariban ugyanazon a szálon, mint a szerkesztő, ezért egy nehéz
  oldal a szerkesztőt is akaszthatja; ezt korlátozza a 3-as plafon és az elalvás. A szerverre csak a fájlkiszolgálás és a
  képfeltöltés jut; a Chromium megszűnésével a szerver terhelése csökken.
- **Mérendő** (12. fázis, rövid, célzott mérések, előtte szólni kell):
  - üresjárat 0, 1 és 3 élő ablakkal, statikus és animált próba-.web oldallal. Elvárás: a szerkesztő saját része
    változatlan, a vászon nem festődik újra az oldal miatt;
  - összetett pásztázás 100%-on 3 élő ablakkal (`p300` + három élő doboz). Elvárás: 0 képkocka 50 ms fölött;
  - kompozitor-rétegek (`chrome-layers.mjs`): a `z-index` és az iframe fölötti átfedő elemek mennyi réteget adnak;
  - újrarétegezés (`chrome-trace.mjs`): kijelölés, húzás, átméretezés élő doboz mellett;
  - átméretezés képkockaideje egy reszponzív próba-oldallal;
  - az eredmények a PERF.md-be (új eszköz esetén az eszköztáblába is).
- Az új mérő-forgatókönyvhöz a `make-data.mjs` kapjon egy `web-live` lapot: három próba-.web (statikus, animált,
  reszponzív, gombokkal) és horgonyos vonalak.

## 7. Megvalósítás fázisai

Minden fázis végén: `server/test.sh` az érintett témákra, és rövid jegyzet a `DONE.md`-be.

### 1. fázis – kockázati prototípus (éles kód előtt) — **Megállás utána**

Próbalap és -szkript a `server/Tests/Perf/` alatt (pl. `web-live-probe.mjs`, `safari-web-live.py`), éles kód nélkül;
a szerkesztőbe legfeljebb egy `tnPerf.webProbe` kapcsoló mögötti kísérlet kerül.
1. Iframe a `.world`-ben `z-index`-szel, az új rajzolóval. Chrome-ban és Safariban: kattintás 50, 100 és 300%-on
   (interaktív); pásztázás, nagyítás; átrendezés (előre hozás) után nincs újratöltés; más doboz és vonal takarja;
   rétegszám és újrarétegezés.
2. Pillanatkép-sorosítás (5.6, 3–4. lépés) egy képes, webbetűs, `canvas`-os próba-.web-en: szennyezett-e a canvas
   Chrome-ban és Safariban, mennyi idő, mennyire hű a kép.
3. A rejtett generáló iframe: lefojtja-e a böngésző (rAF, időzítők), ha `opacity: 0` / a vászon alatt áll.
4. A CSP-változás próbája: a `frame-ancestors` kifejezett originnel engedi a beágyazást, más originből tilt.

Eredmény a 8. pontba. Ha a 2. pont Safariban nem megy, a tartalék (5.6, 5. lépés) kidolgozása előtt a felhasználó dönt.

### 2. fázis – szerver: fejlécek, belső CSP, híd beszúrása

- `WebAsset.response`: 5.2 szerint (`X-Frame-Options` ki, `frame-ancestors` kifejezett origin, `https:` és popup ki,
  `<script src="/web-bridge.js">` a `<base>` után).
- `Public/web-bridge.js` váza: kézfogás, `ready`, `escape` (a többi üzenet a 4. és 5. fázisban).
- Swift-tesztek (`WebPresentationTests.swift`): nincs `X-Frame-Options`; a `frame-ancestors` a kiszolgáló originje;
  nincs `https:` és `allow-popups`; a híd szkriptje a `<base>` után, a doctype után áll; nem HTML válaszban nincs.
- Dokumentáció: `node-types.md` „.web mappa”: belső oldal, nincs CDN, nincs popup.

### 3. fázis – adatmodell

- `Idea` (`DrawingModel.swift`): `webView: String?` (csak `"live"`), `webScale: Double?` (0,25–2; 1 = nincs),
  `webSnapshot: String?`. `CodingKeys`, dekóder, tagonkénti konstruktor; érvénytelen érték eldobva.
- `ConnectionTarget.anchor`, `Connection.sourceAnchor` (`srcAnchor`); `isValid`; a JS-normalizálás és a
  `geometry.js` `edgeEndpoint`.
- Swift-tesztek a kódolásra és az érvényességre (`WorksheetTests.swift`); JS-teszt (`Tests/Editor/wires.mjs`).
- `node-types.md`: az új mezők.

### 4. fázis – élő ablak a szerkesztőben

- `Public/web-live.js` (5.3), bekötés az `editor.js`-be: `DomScene` (z-index, csomagolók), `nodeElements` segéd a
  `batchShift`, `liftShift` és `motions` számára, `cullNodes`, `onDblclick`, Enter, Esc, `pointerdown` kívül.
- Panel: Megjelenés (Előnézet / Élő), Oldalnagyítás, Újratöltés, Kezdőlap. A régi rajzolón a Megjelenés gomb
  letiltva, magyarázattal („Az élő nézethez az új rajzoló kell”).
- `app.css`: `.web-live`, interaktív keret, jelzés; `[data-still]` alatt nincs élő ablak.
- JS-teszt (`Tests/Editor/web-live.mjs`): az állapotgép (helykiosztás, elsőbbség, elalvás, interaktív be / ki) és
  annak ellenőrzése, hogy átrendezéskor a csomagoló DOM-helye nem változik.
- Kézi ellenőrzés Chrome-ban és Safariban a próbalapon.

### 5. fázis – horgonyos nyilak

- Híd: `watch`, `rects`, `pick`, `picked`, kiemelés (a híd saját, `pointer-events: none` kerete az oldalon).
- Szerkesztő: horgony-helyek tárolása dobozonként (csak a látott élő dobozokhoz), a vonalgeometria (5.5), választás
  húzás közben, panel.
- Swift: a horgonyos vég geometriája a tárolt helyekkel (a 7. fázis kísérő JSON-ja, addig a doboz széle). Teszt:
  `RenderingTests.swift` (horgony arányokkal → csatlakozási pont; hiányzó horgony → doboz széle).
- JS-teszt (`wires.mjs`): ál-doboz geometria, kigörgetett elem, szabad pont.

### 6. fázis – az új rajzoló alapértelmezése (döntés)

- A `BUGS.md` „Rajzolási terv” tételei közül azok, amelyek az alapértelmezést akadályozzák. Teljes `safari-dom.py`
  kör (a Safari ablaka végig látsszon).
- **Mérés előtt szólni kell.** Rövid összevetés: `bench-all.mjs svg` ↔ `dom`.
- **Megállás:** a felhasználó dönt arról, hogy a `renderer: "dom"` legyen-e az alap. Ha igen: `perfOptions` alapértéke,
  PERF.md kapcsolótáblája. A régi rajzoló kódja marad (törlése külön engedély).

### 7. fázis – kliensoldali előnézet

- `Public/web-snapshot.js` (5.6), generáló sor a szerkesztőben, WS-értesítés.
- Szerver: `PUT …/_tn-preview` (jog, méret, formátum, atomi írás, kísérő JSON), `webPreviewState` `stale` mezője, a
  `find` ütemezés nélkül, `Collaboration.swift` `webPreview` keret, a Swift-rajzoló horgony-helyei a kísérőből.
- Swift-tesztek: feltöltés joggal / jog nélkül / vendéggel; hibás kép; rossz méret; `stale` a módosított index után;
  a kísérő JSON-ból számolt horgonyos vonal az exportban.

### 8. fázis – Pillanatkép

- Végpontok (5.7), `webSnapshot` mező, panelgombok, takarítás a lap mentésekor.
- Swift-tesztek: mentés, elsőbbség az exportban, takarítás doboztörléskor, jog.

### 9. fázis – letöltés

- `GET /api/web-stale/<lap>`, `site-mode.js` frissítő lépése, helyettesítő kártya a Swiftben.
- Swift-teszt: kép nélküli .web dobozzal az export a kártyát ágyazza be; a `web-stale` lista.

### 10. fázis – a Chromium kivezetése

- `WebScreenshot`: `schedule`, `render`, `browser`, `offlineArguments`, `queue`, `pending`, `isPending` törlése; a
  `find` és a `version` marad.
- `Launch.swift` súgójából a `THINKNODES_CHROMIUM`; `deploy/install.sh` (`chromium-headless`), `deploy/daemon.sh`
  (`chromium` keresése, `Environment=`).
- `TODO.md` Chromium-tétele törölve, `DONE.md`-be egy mondat. `README.md`: a Chromium-függőség megszűnt.
- Az éles szerveren a már telepített csomag eltávolítása kézi lépés: `+` tétel a `TODO.md`-be.

### 11. fázis – előadás-szinkron

- 5.9 szerint: híd `nav` / `goto`, `Collaboration.swift` `webNav` keret (csak a vezetőtől), követő oldal.
- Swift-teszt (`CollaborationTests.swift`): nem vezető `webNav`-ja eldobva; érvénytelen útvonal eldobva.

### 12. fázis – mérés és dokumentáció

- A 6. pont mérései (előtte szólni kell), eredmény a PERF.md-be.
- Dokumentáció: `node-types.md`, `docs/hotkeys.json` (dupla kattintás / Enter / Esc élő dobozon; Ctrl: elem vagy szabad pont),
  az útmutató (`docs/guide.template.html` → `utmutato.html`), `README.md`.

## 8. Prototípus eredménye (2026-12-01)

A `web-live` ágon, a felhasználó döntése szerint éles kóddal (nem eldobandó próbával). Chrome 158 és Safari 18.6,
release szerver tesztmódban, a `web-live` próbalapon (`make-data.mjs`: statikus – kép, webbetű, canvas –, animált és
reszponzív, aloldalas .web). Eszközök: `Tests/Perf/web-live-probe.mjs` (Chrome, 22 ellenőrzés), `safari-web-live.py`
(Safari, 9 ellenőrzés); a képek a `.build/perf-results/web-live/` mappában. A számok tájékoztatók, nem hiteles mérés.

**Ami elkészült (a 2. fázis ezzel kész, a 4. és 7. fázis alapja megvan):**
- Szerver: a .web válasz fejlécei az 5.2 szerint (nincs `X-Frame-Options`, `frame-ancestors` a kiszolgáló originje, nincs
  `https:` forrás és popup), a híd beszúrva a `<base>` után; Swift-tesztek igazítva (`test.sh web` zöld).
- `Public/web-bridge.js` (kézfogás, `ready`, `escape`, `capture`), `web-live.js` (az iframe-ek és az üzenetek kezelője,
  alakellenőrzéssel), `web-snapshot.js` (erőforrások beágyazása, SVG `foreignObject`, kép).
- Szerkesztő: `tnPerf.webProbe` kapcsoló mögött (az új rajzolón) minden .web doboz élő; dupla kattintás: interaktív,
  Esc / kattintás kívül: kilépés. `webProbe: "flat"`: z-index nélkül (összevetéshez).

**Eredmények a négy kérdésre:**

| Kérdés | Chrome | Safari |
|---|---|---|
| 1. Iframe a `.world`-ben `z-index`-szel | működik: a csomagoló a dobozon áll 66 / 100 / 300%-on, a kattintás a jó elemet éri, görgő az oldalé, aloldalra navigál (a híd újra jelentkezik), pásztázáskor a világgal mozog, más doboz takarja, kijelölés és dobozhúzás után nincs újratöltés | működik (100%-on ellenőrizve): betöltés, kattintás, aloldal, kilépés, takarás |
| Rétegszám (LayerTree) | 11 (élő nélkül) → 15 (3 iframe) → 17 (z-index-szel): a `z-index` 2 réteget ad, nincs rétegrobbanás | nincs mérve |
| Újrarétegezés pásztázáskor (`chrome-trace.mjs … pan`) | a `PaintArtifactCompositor::Update` nem jelenik meg a főszál vezető tételei között; egy futásban 3 képkocka volt 50 ms fölött (élő nélkül 0) – a 12. fázisban hitelesen mérendő | – |
| 2. Pillanatkép-sorosítás | működik, **de csak `data:` címről**: a `blob:` címről töltött `foreignObject`-es SVG szennyezi a canvast. Ezért a szerkesztő CSP-je `img-src … data:`-t kapott (`Pages.swift`). WebP; a statikus oldal ~0,2–3 mp (a gép terhelésétől függően), 125 KB | működik, **nem szennyez**, de a beágyazott képek és betűk késve készülnek el: 600 ms várakozás kell a rajzolás előtt (enélkül szöveg és kép nélküli a kép). WebP nincs (`toBlob` PNG-t ad). **A tartalék raszterizáló (5.6, 5. lépés) nem kell.** |
| Képi hűség | kép, háttérkép, színátmenet, canvas, `::before`, űrlapmező rendben | ugyanaz (a várakozással) |
| 3. Rejtett generáló iframe | `opacity: 0` + `z-index: -1` a látható területen: fut (rAF és időzítő); `visibility: hidden`: fut; képernyőn kívül és `display: none`: a rAF áll, az időzítő fut | ugyanaz; képernyőn kívül az időzítő is lelassul (1 / mp) |
| 4. CSP | saját originből beágyazható, más originből (`127.0.0.1:8899` → `localhost:8888`) nem; közvetlen megnyitás működik | – (fejléc azonos) |

**Eltérések a tervtől, új megfigyelések:**
- **`data:` kép a szerkesztő CSP-jében** (5.6, 4. lépés): a terv `blob:`-ot írt; Chrome-ban csak `data:` címmel olvasható ki
  a canvas. A 9. fázisban a lapoldal (`site-mode.js`) CSP-je is ezt kéri.
- **Webbetű az élő oldalon:** Chrome-ban a homokozó (átlátszatlan origin) a betűfájlt CORS nélkül nem tölti be, az élő
  oldal a tartalék betűvel jelenik meg (közvetlen megnyitáskor is, ez régi viselkedés); Safariban betölti. A pillanatkép
  viszont beágyazza a betűt, így Chrome-ban a kép eltér az élő oldaltól. **Döntés kell:** a .web erőforrásai kapjanak-e
  `Access-Control-Allow-Origin` fejlécet (a bérletes / publikus címtéren), vagy marad így.
- **Dupla kattintás:** a szerkesztő saját duplakattintás-észlelése (`lastClick`) élő dobozon eddig a panel szövegmezőjét
  nyitotta meg; élő dobozon most az aktiválás fut (a vezérelt Safari nem ad `dblclick` eseményt, ezért itt is kell).
- **A 4. pont kódhelyei** néhány sorral elmozdultak, a szerkezet változatlan (`DomScene` ~6950, `onDblclick` ~6513,
  `cullNodes` 2297, `WebAsset.response` 198).
- A sorosított jelölés nagy (elemenként a teljes számított stílus: 56 elem → 524 KB); a 7. fázisban az alapértékektől
  eltérő tulajdonságokra szűkítendő.

**Ami a prototípusban még nincs (a 4. fázis dolga):** a húzott / átméretezett doboz csomagolója csak a mozdulat végén
követi a dobozt (`nodeElements`); nincs 3-as korlát, elalvás, `cullNodes`; a `[data-still]` csak elrejti az iframe-et;
az Enter nem aktivál; a modellben nincs `webView` (minden .web doboz élő a kapcsolóval).

## 8/b. A megvalósítás állapota és az eltérések a tervtől (2026-12-01)

A felhasználó a prototípus után jóváhagyta a folytatást (CORS nélkül), majd azt kérte, hogy a terv kérdés nélkül menjen
végig, a Chromium ne törlődjön, csak legyen kikapcsolva, és a mérés egyszer fusson.

| Fázis | Állapot |
|---|---|
| 1–2. prototípus, szerver | kész (8. pont) |
| 3. adatmodell | kész: `webView`, `webScale`, `webSnapshot`; `target.anchor`, `srcAnchor` (Swift, JS, tesztek) |
| 4. élő ablak a szerkesztőben | kész: helykiosztás (3-as korlát, elsőbbség, 10 mp-es elalvás), interaktív állapot (dupla kattintás, Enter, Esc, kattintás kívül), húzás követése, panel (Megjelenés, Oldalnagyítás, Újratöltés, Kezdőlap) |
| 5. horgonyos nyilak | kész: híd (`watch`, `rects`, `pick`, `picked`), geometria (JS és Swift, közös tesztesetek), választás húzás közben (Ctrl-lal elem vagy szabad pont, nélküle a doboz széle; 2026-12-02), panel (Leválasztás), Markdown-export |
| 6. az új rajzoló alapértelmezése | **mérve, a döntés a felhasználóé** (PERF.md „Régi ↔ új rajzoló – 2026-12-01”); az alap változatlanul `svg` |
| 7. kliensoldali előnézet | kész: rejtett iframe → kép → feltöltés, kísérő JSON a horgonyokkal, `stale` állapot, értesítés a szobának |
| 8. Pillanatkép | kész: panelgombok, tárolás a lap mappájában, elsőbbség, takarítás mentéskor |
| 9. letöltés | kész: `GET /api/web-stale/<lap>`, a lapoldal letöltés gombja előbb frissít (`web-refresh.js`), helyettesítő kártya |
| 10. Chromium | **kikapcsolva, nem törölve** (felhasználói döntés): a szerver nem indít böngészőt; `THINKNODES_CHROMIUM_PREVIEW=1` visszakapcsolja. A telepítő (`install.sh`, `daemon.sh`) változatlan. |
| 11. előadás-szinkron | kész: híd `nav` / `goto`, `webNav` keret (csak az előadótól), a követő ablaka követi az aloldalt és a görgetést; kényszerített követésnél nincs interaktív állapot |
| 12. mérés, dokumentáció | PERF.md, `node-types.md`, `hotkeys.json`, útmutató, README |

**Eltérések a terv szövegétől:**
- **Feltöltés címe:** `PUT /api/web-preview?target=<.web cím>&w=&h=&s=` (nem `PUT {.web cím}_tn-preview`): a .web címtér
  útvonala csak olvasásra van bekötve; a horgonyok az `X-ThinkNodes-Anchors` fejlécben mennek (URL-kódolt JSON).
- **Oldalnagyítás és elavulás:** a kísérő JSON a nagyítást is tárolja; más nagyítás = elavult kép (`&s=`).
- **Betöltés:** ha a híd 10 mp alatt nem jelentkezik (zárt .web feloldó lapja, hibaoldal), az ablak nem látszik – a doboz
  az előnézeti képet mutatja (`failed`), újratöltésig. A terv szerint az oldal látszott volna; így nincs üres fehér doboz.
- **Interaktív állapot rétege:** interaktívan az ablak minden fölé kerül (`z-index`), különben a rajta átfutó vonalak
  és a fölötte álló dobozok elfognák az egeret. Kilépéskor visszakerül a helyére.
- **Dupla előnézet-generálás elleni védelem:** ugyanarra a .web-re mutató, eltérő méretű dobozok egymás képét
  elavultnak látnák (egy kép van); a szerkesztő ezért forrásonként (cím + méret) és oldalváltozatonként munkamenetenként
  egyszer generál.
- **Pillanatkép fájlneve:** `.tn-web/<lap>~<doboz>.webp|png` (egy mappában több lap is lehet).
- **Régi égtáj-horgonyok:** a 2026 eleji kísérleti formátum `anchor: "n" / "sw" …` értékei olvasáskor eldobódnak.
- **Újratöltés / Kezdőlap:** az Újratöltés a hídon át az aktuális aloldalt tölti újra, a Kezdőlap az iframe címét állítja
  vissza; a híd `goto` üzenete csak az előadás-szinkronhoz kell.
- **Előnézet-generálás ütemezése:** a kép készítése a főszálon fut (mérve: akár 0,6 mp-es képkocka), ezért csak tétlen
  szerkesztőnél indul (nincs mozdulat, 2,5 mp-e nincs bemenet); azonos .web-re mutató dobozok közül a legnagyobb készít
  képet (kliens: `previewOwner`, szerver: `staleWebPreviews`).
- **Összefésülés (rebase):** az ugyanarra a dobozra menő, de más elemhez kötött vonal nem ismétlődő útvonal
  (`collaboration.js rebaseWorksheet`, `Worksheet.duplicateConnections`).
- **Panel:** a gombok a gyors eszközökben (jobb kattintás) jelennek meg (`quick-tools.json`: `web-live`, `web-scale`,
  `web-reload`, `web-snapshot`, `web-home`, `web-snapshot-remove`; vonalon `anchor-source`, `anchor-target`). A horgony
  felirata a választó (nem az elem szövege).
- **Kapcsolók:** `tnPerf.webLive: false` (nincs élő ablak), `tnPerf.webLimit` (a futók száma, méréshez).
- **Ellenőrzés:** `web-live-probe.mjs` (Chrome, 36 lépés) és `safari-web-live.py` (Safari, 13 lépés) zöld; `test.sh --all`
  zöld (231 Swift-teszt és a JS-készlet). Mérés: PERF.md „Régi ↔ új rajzoló – 2026-12-01” és „Élő weboldal a vásznon”.
  Géppel nem ellenőrzött: előadás-szinkron két böngészővel, a lapoldal letöltés gombjának frissítő lépése böngészőben,
  átméretezés képkockaideje.
- **Lapoldal (`?viewer=live`):** a horgonyos vonalak ott a doboz széléhez futnak (a megtekintő félre van téve); az
  exportban és a lap előnézeti képén a tárolt horgony-helyekkel.

## 9. Kockázatok

| Kockázat | Kezelés |
|---|---|
| A `z-index` sok kompozitor-réteget vagy újrarétegezést ad Chrome-ban | 1. fázisban mérve; ha igen: `z-index` csak az élő doboz fölötti elemeknek, vagy élő ablak csak a legfelső rétegsávban |
| Safariban a `foreignObject` szennyezi a canvast | tartalék raszterizáló az iframe-ben (5.6, 5. lépés), felhasználói döntéssel |
| A rejtett generáló iframe-et a böngésző lefojtja | 1. fázisban vizsgálva; tartalék: a generálás a látható élő dobozból, vagy rövid időre látható, a vászon alatti helyen |
| Nehéz .web oldal akasztja a szerkesztőt (Safari: közös szál) | 3-as korlát, elalvás, „Animációk leállítása” |
| Átméretezés képkockánként újrarétegez | mérés; tartalék: az iframe mérete elengedéskor (5.1) |
| A szerkezeti-út választó az oldal módosítása után rossz elemre mutat | `id` / `data-anchor` elsőbbsége; az útmutató javasolja őket; nem található elemnél a doboz széle |
| A szigorú CSP eltöri a meglévő, CDN-t használó .web oldalakat | elfogadott döntés; `CHANGES.md`-ben jelezni |

## 10. Mit nem old meg

- Külső weboldalak élő beágyazása.
- Az oldal belső állapotának megosztása előadáson kívül (közös űrlap, közös görgetés szerkesztés közben).
- Élő tartalom az exportban (a kép statikus).
- Élő mód a régi rajzolón és a megtekintőben.
