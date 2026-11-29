# Rajzolási terv (2026-11-28)

Állapot (2026-11-29): **a `render-v2` ág beolvasztva a `main`-be (az ág törölve); a munka a `main`-en folytatódik.** Előkészítés kész (`render-baseline` címke a `main`-en); a 0. fázis
mérőkészlete kész, **az alapmérés részleges** (Chrome: `p300`, `p1000`; a többi és a Safari a felhasználó döntésére elhalasztva –
`PERF.md` „Új rajzolás – alapmérés”); az 1. fázis kész (egérmutatók és kijelölő téglalap canvason, `tnPerf.overlay`); **a 2. fázis
fő része kész** kapcsoló mögött (`tnPerf.renderer = "dom"`: 2/1, 2/2, 2/3, 2/5; a 2/4, 2/6 és a Safari-ellenőrzés nyitott –
`PERF.md` „Az új („dom”) rajzoló”); a 3. fázis kész kapcsoló mögött (`contentRest`), a 4. fázisból az export gyorsítása kész, az
5. fázis elhalasztva, a 6. fázis (`ThinkRender` modul) kész; a 7. fázisból **rövid Chrome-mérés megvolt** (`PERF.md`), a teljes
mérés és a döntés hátravan (a parancsok a 7. fázisnál). A felhasználó utasítása (2026-11-29): a fázisok megállás és kérdés nélkül követik egymást; a hiteles mérés előtt szólni kell. Mérés előtt szólni kell, hogy a felhasználó leállíthassa a többi folyamatot.
Lépések és parancsok: **11. pont**. Mérések: `PERF.md`; WebGL / natív felmérés: `FUTURE.md`.

**Módosítás (2026-11-29, a felhasználó döntése): a megtekintő rendszer most teljesen kimarad.** A lap oldala (`/mappa/Lapnev`)
átmenetileg a szerver statikus előnézetét mutatja képként (`<img src="/api/preview/<lap>?drawing=1&v=<revízió>">`, `sheet-view.js`):
nincs jelenlét, lézer, csevegés, buborék, kattintható doboz. A régi megtekintő nem törlődött (`?viewer=live`, `viewer.js`). Az
5. fázis (új, JS nélküli megtekintő) és a megtekintő mérései ezért elhalasztva; a 7. pont terve megmarad későbbre.

## 1. Döntések

1. **A szerver soha nem futtat JavaScriptet** (QuickJS, Node, fej nélküli Chromium-rajzolás sem). JS csak a kliensen.
2. **Az SVG a szerveren készül, önállóan** (Swift), kliens nélkül is: letöltés, előnézet, kártya, ZIP, később az
   iOS-kliens kérései.
3. **A mostani megtekintő félretéve** (nem törlődik, de a tervezésben nem szempont). Helyette új, **JS nélküli
   megtekintő** (7. pont).
4. **Pixelpontosság nem kötelező** a szerkesztő és az export között, ha az ára jelentős gyorsulás. A cél: ugyanaz a
   kép, apró eltérés (betűszélesség, élsimítás) megengedett.
5. **Később iOS-kliens** csatlakozik a szerverhez (Swift, natív rajz).

Következmény: két rajzoló marad – **Swift** (szerver, később iOS) és **JS** (webszerkesztő). A Swift a *referencia*, a
JS az ikerpár; az egyezést közös tesztkészletek őrzik (`Tests/Fixtures`), nem képpontos összevetés.

## 2. Hogyan rajzol a böngésző

| Lépés | Mit csinál | Ár |
|---|---|---|
| Stílus | minden elem színe, vastagsága | sok elemnél drága (Alt/Ctrl ma ~30 ms) |
| Elrendezés | HTML: mi hol van (tördelés, táblázat) | HTML-nél drága, SVG-nél alig |
| Festés | a rajz képpontokká alakítása, csempékre | **a legdrágább**, a festett területtel arányos |
| Kompozitálás | a kész rétegeket a GPU egymásra rakja, eltolja | **szinte ingyen** |

- Saját rétegben lévő elem mozgatása csak kompozitálás (nincs festés). Réteg ára: memória (200 × 100-as doboz Retinán
  ~320 KB; 1000 doboz külön rétegben ~320 MB) → csak a mozgó elem kapjon réteget.
- **Egy `<svg>`-n belül nincs külön réteg:** az egész SVG egy festési egység; ha benne egy doboz mozdul, a régi és az új
  helyén minden (alatta, fölötte) újrafestődik.

## 3. Mai működés és gondjai

- Egy nagy SVG (3 × 3 képernyőnyi réteg), benne minden doboz és vonal, akkor is, ha nem látszik (`p1000` ~20 ezer elem).
- Pásztázás / nagyítás: a réteget a GPU tolja (gyors); a nézet rögzítésekor a teljes réteg újrafestődik (80–190 ms).
- Doboz húzása: képkockánként a régi + új hely és a kötött vonalak sávja festődik. Drága témában (Liquid Glass) ez lassú;
  nagy csoportra ezért van külön SVG-réteg (`DragLayerSvg`: 55 fps, de 266 / 400 ms indulás / elengedés).
- HTML-tartalom (táblázat, szöveg-, kód-, md-fájl, hang, YouTube, szerkesztők) foreignObject-ben: 26 Safari-kerülőút,
  táblázatszerkesztés ~50 fps.
- Ideiglenes rajz (egérmutatók, téglalapos kijelölés) a vászon-SVG-ben.
- Ikerkód: `editor.js` / `geometry.js` / `app.css` ↔ `Rendering.swift` / `StaticBoxes.swift` (+ `sketch`, `highlight`,
  `table`). A doboz markdown-blokkjait 2026-11-29 óta a szerver adja (cmark-gfm, `POST /api/text/canvas`); a
  `canvas-markdown.js` és a `commonmark.js` megszűnt.

## 4. Webszerkesztő: dobozonként külön elem

```
világkonténer (div, CSS-transzform = nézet)
├─ adatvonalak       (SVG)
├─ dobozok           (div-ek a rétegsorrend szerint; mindegyikben a doboz kis SVG-je + HTML-tartalom)
├─ vonalak           (SVG)
├─ kiemelt dobozok   (div-ek)
├─ fogantyúk         (SVG)
└─ ideiglenes rajz   (canvas: lézer, egérmutatók, téglalapos kijelölés)
```

- A rétegszabály ma is csak három vonalszint (`wireLayers`, `containers.js layerOrder`): leképezhető.
- **Doboz** = `div` (`position: absolute; transform: translate()`), `contain: layout paint`, `content-visibility: auto`
  (a képernyőn kívüli doboz nem festődik). Benne: alak, keret, árnyék, szöveg sorai kis inline SVG-ben (a mai
  `renderNode`-kimenet); a közös `<defs>` (glow, liquid, üveg, textúra) egy rejtett SVG-ben.
- **Húzás:** a húzott doboz / csoport a mozdulat idejére saját réteget kap (`will-change: transform`) – minden húzásnál,
  nem csak drága témában; `DragLayerSvg` megszűnik.
- **Vonalak:** áthúzáskor, átkötéskor csak a vonalréteg érintett része festődik; vonalon nincs szűrő.
- **HTML-tartalom** közvetlenül a `div`-ben, foreignObject nélkül: a Safari-kerülőutak, `scrollbar-drag.js`, a megnövelt
  keretek, a `htmlBusy`-kivétel megszűnnek.
- Kényes: átlátszó, vászonszínű doboz maszkja (`underMasks`) → CSS `mask` / háttérmásolat; sok kis SVG-gyökér költsége
  Safariban mérendő.
- Nem érdemes: SVG `<symbol>` / `<use>` (nem ad réteget, Safariban lassú).

## 5. Tartalmas dobozok nyugalmi képe a szervertől

A táblázat, szöveg-, kód-, md-fájl, grafikon **nyugalmi képét a szerver rajzolja** (a `StaticBoxes` meglévő kódjával); a
szerkesztő csak elhelyezi. Élő HTML csak szerkesztéskor (dupla kattintás), görgetéskor és a hang / videó vezérlőjén.

- Végpont: `GET /api/box-svg/<lap>?id=…` – a válasz egy önálló SVG-darab; `ETag` = a darab tartalmi kulcsa (doboz
  tulajdonságai a hely nélkül + fájl-revízió + téma + mód). A szerkesztő `<img src>`-ként teszi a dobozba.
- `<img>`-ként a böngésző egyszer dekódolja és képként tartja: a legolcsóbb festés; a lap CSP-je sem érinti.
- \+ Pontos egyezés az exporttal ezekre a dobozokra; nyugalomban nincs HTML a vásznon; a `StaticBoxes` JS-párja nem kell.
  (Az iOS-nek nem kell: ő a közös Swift kódból helyben rajzol, 6. pont.)
- − Tartalomváltozás után új kérés (helyben ~10–50 ms, becslés); görgetés nyugalomban nem a képen, hanem élő HTML-re
  váltással; szöveg kijelölése / linkre kattintás csak élő módban; kapcsolat nélkül a gyorsítótárazott kép marad.
- A sima dobozok szövegét, alakját és a vonalakat továbbra is a kliens rajzolja (gépelés, átméretezés azonnali).

## 6. iOS-kliens

- **Közös Swift rajzmag** (új modul, pl. `ThinkRender`, Vapor nélkül): modell, geometria, szöveg-elrendezés, jelenetleírás
  (rajzelemek: alak, út, szövegsor, kép, réteg). Kimenetei: SVG-író (szerver) és később Core Graphics / Core Animation
  rajzoló (iOS). Ma a `ThinkCore` 12 fájlja a Vaporra épül (`Content`, `Abort`) – a modellt ki kell emelni.
- Az iOS a jelenetet **helyben** rajzolja a közös Swift kódból (nem SVG-t tölt le: iOS-en nincs beépített SVG-rajzoló,
  csak WKWebView). A szerver felé JSON-API (meglévő) + a 5. pont végpontja nem kell neki.
- Az iOS rétegfa (dobozonként `CALayer`, vonalak külön rétegben, mozgatás = rétegeltolás) **ugyanaz a modell, mint a 4.
  pont webes felépítése** – a két kliens viselkedése (rétegsorrend, húzás) egy terv szerint épül.
- Ikerkód ezután: Swift rajzmag (szerver + iOS) ↔ JS (webszerkesztő). Három rajzoló helyett kettő.
- Fordítás: a `Package.swift` `swift-tools-version: 6.0`, a gépen Xcode 15 (Swift 5.9): a közös modulnak 5.9-es manifest
  vagy újabb Xcode kell (`FUTURE.md`).

## 7. Új megtekintő JavaScript nélkül

Cél: a teljes vászon, böngészőben, JS nélkül, időnként frissülve, a lehető legkisebb munkával.

- **Oldal:** fejléc + egy `<iframe>` a vászonnak. Az iframe dokumentuma a szerver SVG-je **az oldalba ágyazva** (a dobozok
  linkjei `target="_top"`-pal kattinthatók). Méret: `viewBox` + `width: 100%` → az egész vászon a képernyőn; „1:1”
  link: természetes méret, natív görgetéssel. Nagyítás a böngésző nagyításával.
- **Frissítés push-szerűen, JS nélkül (hosszú lekérdezés):** az iframe dokumentumában
  `<meta http-equiv="refresh" content="1;url=/view-frame/<lap>?after=<revízió>">`. A szerver ezt a kérést **visszatartja**,
  amíg a revízió nem nő, legfeljebb ~50 mp-ig; változáskor azonnal, egyébként a lejáratkor válaszol. Navigáció közben a
  régi kép látszik (nincs villanás: a böngésző a válaszig a régi dokumentumot mutatja). Nyugalomban 50 mp-enként egy kérés,
  változáskor ~azonnali frissülés.
- **Szerver:** a kész SVG revízió + mód + téma szerint gyorsítótárazva (a mai előnézet-gyorsítótár mintájára); sok néző
  egy rajzolást használ. A képek **nem beágyazva** (nem `selfContainedSVG`), hanem címmel, hosszú cache-sel: a frissítés
  csak a vászon szövegét viszi. Tömörítés megvan.
- Ellenőrizendő: Safari a visszatartott navigáció alatt valóban a régi képet mutatja-e; háttérlapon a `refresh` időzítője
  ritkul (nem baj); kapcsolatonként egy nyitott kérés nézőnként (HTTP/1.1-en a 6-os korlát nem érinti, egy iframe = egy).
- Tartalék: sima `refresh` 10–30 mp-enként `ETag` / `304`-gyel (egyszerűbb, de a néző lapja minden körben újrafeldolgoz).
- Nincs: jelenlét, lézer, csevegés, hanglejátszás, görgetés a dobozokban, súgó.

## 8. Export

- A dobozok SVG-darabjai a 5. pont tartalmi kulcsával gyorsítótárazva; az export ezekből áll össze eltolással, csak a
  változott doboz rajzolódik újra. Nyereség kicsi (a teljes lap ma ~15–20 ms), de ugyanaz a gyorsítótár szolgálja a
  szerkesztőt és a megtekintőt.
- Önálló (beágyazott képek, SMIL) marad (`PERF.md` 3. szabály).

## 9. Megvalósítási terv

### Új szempontok és megoldások (összefoglaló)

| Szempont | Megoldás |
|---|---|
| Szerkesztő: sebesség az első | dobozonként külön elem (`div` + kis SVG), vonalak külön SVG-rétegekben, foreignObject nélkül (4.) |
| Mozgatás, átkötés olcsó legyen | a mozgó elem a mozdulat idejére saját réteget kap; a többi nem festődik újra |
| Csak a látható dolgozzon | `content-visibility` / `contain` dobozonként; ideiglenes rajz canvason |
| Szerver JS nélkül, önállóan rajzol | Swift marad a referencia-rajzoló; később Vapor-független rajzmag (iOS) (6.) |
| Pixelpontosság nem kötelező | közös tesztkészletek őrzik az egyezést; képi összevetés tűréssel |
| Tartalmas dobozok | **két változat, mindkettő kipróbálva:** élő HTML ↔ szerveren rajzolt nyugalmi kép (`<img>`) (5.) |
| Megtekintő | a régi félretéve; új, JS nélküli megtekintő **két frissítési változattal**: hosszú lekérdezés ↔ időzített (7.) |
| Döntés mérés alapján | régi és új rendszer ugyanazzal a mérőkészlettel, a végén összehasonlítás |

### Munkamód

- Külön kísérleti ág (`render-v2`), előtte commit a `main`-en. A régi rendszer a `render-baseline` címkén marad mérhető.
- Átmenetileg kapcsoló választ a régi és az új rajzolás között (`tnPerf.renderer = "svg" | "dom"`), hogy ugyanazon a
  buildön, ugyanazokkal az adatokkal mérjünk; a változatoknál is kapcsoló (`contentRest`, megtekintő `refresh`).
- Minden fázis végén: tesztek (`test.sh`, `Tests/Editor`), mérés, rövid jelentés; commit az elfogadás után.
- **Mérés előtt szólni kell** (alapmérés, fázisok végi mérés, az új változat mérése): a felhasználó leállítja a gépen a többi
  folyamatot, és csak a jelzése után indul a `bench-all`. Az eszközök rövid próbája nem mérés.
- A vesztes változatok és a régi rajzoló kódja csak a végső döntés után törlődik (engedéllyel).

### 0. fázis – mérőkészlet és alapmérés (régi rendszer)

- Egységes, rajzolótól független mérőkészlet: a mérőszkriptek ne DOM-osztályokra (`.canvas-area.__zoom`, `[data-node]`
  az SVG-ben), hanem a szerkesztő mérőfelületére (`window.__perf`: dobozok helye, nézet, mozdulat indítása) épüljenek.
- Egy futtató (`Tests/Perf/bench-all.mjs` Chrome-ra, `bench-all.py` Safarira), eredmény JSON-ban
  (`Tests/Perf/results/<címke>-<böngésző>.json`), összevető szkript táblázattal.
- Forgatókönyvek (`p300`, `p1000`, `tabla`; ThinkDefault és Liquid Glass téma):
  - betöltés: első kép, első kattintható állapot, letöltött adat;
  - üresjárat: CPU a teljes folyamatfán (animációval és „Animációk leállítása” mellett);
  - összetett pásztázás 100%-on, hideg és meleg kör; nagyítás (görgő, gyors, lassú) és **a nagyítás vége**;
  - kijelölés késése; Alt / Ctrl lenyomása; téglalapos kijelölés;
  - egy doboz, csoport, konténer húzása (mindkét témában); vonal átkötése; vonal húzása dobozhoz;
  - táblázat: görgetés, szerkesztés, cellakijelölés, tartomány húzása; gépelés dobozban és szövegfájlban;
  - memória (a lap és a grafikus folyamat), DOM-elemek száma;
  - szerver: export, előnézet, megtekintő oldal ideje.
- Mutatók: fps, képkockák > 25 / 50 ms, leghosszabb képkocka, lenyomás → képkocka, CPU %, MB.
- Módszer (PERF.md): release build, `--test`, mérő-adatmappa, valódi Chrome és Safari, elöl lévő ablak, 3 futás mediánja,
  a gép más terhelés nélkül; a környezet (böngészőverzió, felbontás) a JSON-ban.

### 1. fázis – gyors, független javítás

- Egérmutatók és téglalapos kijelölés canvasra (a lézer mintájára). Mérés.
- Állapot (2026-11-29): kész. A lézer canvasa festőket fogad (`laser.js addPainter`); erre rajzol a `mouse.js` (`paintOn`) és a
  kijelölő téglalap (`editor.js`). Régi út: `tnPerf.overlay = "svg"`; a megtekintő változatlan. Működési próba Chrome-ban kész,
  a mérés és a Safari-ellenőrzés elhalasztva (`PERF.md`, `BUGS.md`).

### 2. fázis – új szerkesztő-vászon (4. pont)

1. Világkonténer, doboz-`div` + kis SVG, közös `<defs>`, rétegszintek (adatvonal / doboz / vonal / kiemelt / fogantyú).
2. Koordináták és találat: `world()`, `getScreenCTM`-használat, rácsra illesztés, ejtés, kábel-előnézet az új rétegeken.
3. Húzás: mozgó elem saját réteggel; a `DragLayerSvg` és a `lift` változatai megszűnnek.
4. HTML-tartalom foreignObject nélkül: fájl-, táblázat-, CSV-, kód-, md-, hang-, YouTube-doboz, helyben szerkesztők, név
   szerkesztése; a Safari-kerülőutak (`scrollbar-drag.js`, megnövelt keretek, `htmlBusy`, táblázat SVG-`scale()`) kivezetése.
5. Láthatósági vágás (`content-visibility`, `contain`); a nyugalmi transzform és az élesítés (`rest`, `sharp`) újramérve.
6. Effektek: átlátszó / vászonszínű dobozok maszkja, kijelölés-glow, Liquid Glass, üveg, szabadkézi, szöveges képernyő;
   animációk (CSS `steps()`, közös ütem) változatlan szabállyal.
7. Ellenőrzés: minden téma, minden dobozfajta képernyőképe régi ↔ új (Chrome és Safari); `Tests/Editor`; mérés.

Állapot (2026-11-29, `tnPerf.renderer = "dom"`): kész az 1. (világkonténer, dobozonként külön SVG a saját helyén, közös `<defs>`,
vonal-, fogantyú- és ideiglenes réteg), a 2. (koordináták az élő nézetből, találat, lézer / egér / ping mátrixa), a 3. (a húzott
doboz, konténer és kijelölt csoport a saját rétegén mozog; a `DragLayerSvg` az új rajzolónál nem fut) és az 5. lépés (távoli
dobozok kihagyása). Eltérés a tervtől: a doboz eleme nem `div`, hanem maga a doboz SVG-je (a rajz kódja így változatlan), és
`content-visibility: auto` helyett saját kihagyás van; a nézetet és a húzott elemet szüneteltetett animáció mozgatja, mert a
Chrome-ban a közvetlenül írt transzform újrarétegez. Nyitott: 4. (HTML-tartalom `foreignObject` nélkül), 6. (vászonszínű doboz
maszkja; a többi effekt a rajz kódjával együtt működik), 7. (minden téma képe, Safari). Részletek és számok: `PERF.md`.

### 3. fázis – tartalmas dobozok nyugalmi képe (5. pont, két változat)

- Swift: `GET /api/box-svg/…` (a `StaticBoxes` rajza), tartalmi kulcs, `ETag`, darab-gyorsítótár.
- Szerkesztő: `contentRest = "html"` (élő HTML) ↔ `"img"` (szerver képe, élő HTML csak szerkesztéskor / görgetéskor).
- Mérés mindkettővel; összevetés az exporttal (képi eltérés tűréssel).
- Állapot (2026-11-29): a végpont (`/api/box-svg`, ETag, darab-gyorsítótár) és a szerkesztő kapcsolója (`contentRest`) kész,
  mindkét rajzolóval működik; képi eltérés mérve (`chrome-visual.mjs`); sebességmérés a 7. fázisban. Részletek: `PERF.md`.

### 4. fázis – export

- A darab-gyorsítótár az exportban és az előnézetben (8.); export- és előnézetidő mérése régi ↔ új.
- Állapot (2026-11-29): az export lassúságának valódi oka a képek beágyazása volt (címenként a teljes szöveg cseréje) –
  egymenetesre átírva `p1000`: 18,3 → 2,7 mp. A darab-gyorsítótár a doboz-rajz végpontot szolgálja; az export és az előnézet
  még nem ebből áll össze (nyitott, a nyereség a terv szerint kicsi).

### 5. fázis – új megtekintő JS nélkül (7. pont, két változat) – **elhalasztva (2026-11-29)**

A megtekintő most kimarad; a lap oldala a statikus előnézetet mutatja (lásd az Állapotot). Az alábbi terv későbbre marad.

- Új útvonal a régi megtekintő mellett (az félretéve, nem törlődik).
- `refresh = "hold"` (visszatartott kérés) ↔ `"timer"` (időzített, `304`).
- Mérés: frissülés késése, kérések / perc és szerver-CPU sok (pl. 20) nézőnél, villanás és görgetési hely Chrome-ban és
  Safariban, adatforgalom.

### 6. fázis – Swift rajzmag (iOS előfeltétele)

- Vapor-független modul (`ThinkRender`): modell, geometria, szöveg-elrendezés, jelenetleírás → SVG-író. A `Rendering.swift`
  és a `StaticBoxes.swift` erre épül át; a kimenet a régivel összevetve (meglévő Swift-tesztek, képi összevetés).
- Fordíthatóság a mostani eszközzel (Swift 5.9-es manifest a modulnak) ellenőrizve.
- Állapot (2026-11-29): a `ThinkRender` modul kész és Vapor nélkül fordul (függőségei: `ThinkTable`, `ThinkHighlight`, `ThinkTrack`,
  cmark-gfm): rajzmodell (`DrawingModel.swift`: a `Model.swift`-ből kiemelve, `WorksheetPath`-szal és az érvényesítéssel), témák,
  `Rendering.swift`, `StaticBoxes.swift`, vázlat, markdown, linkek, dobozfajták. A szerver felé híd: `ThinkCore/RenderBridge.swift`
  (`Content`-megfelelés, `RenderError` → HTTP-állapot), az oldalsablonok a `ThinkCore/Pages.swift`-ben maradtak. A rajzoló kimenete
  a régi binárisével bájtra azonos (előnézet, export, doboz-rajz 5 lapon), mind a 199 Swift-teszt átmegy. **Nyitott:** a
  jelenetleírás (rajzelemek) és az SVG-író szétválasztása – a rajzoló ma közvetlenül SVG-szöveget ír –, valamint a Swift 5.9-es
  manifest / Xcode 15 alatti fordítás ellenőrzése (a modul a 6.0.3-as eszközzel fordul).

### 7. fázis – végső mérés és összehasonlítás

- A 0. fázis teljes készlete a `render-baseline` és az új rendszeren, Chrome és Safari; táblázat a `PERF.md`-ben
  („Új rajzolás – 2026-…”): régi, új, változás %-ban, a változatok (`contentRest`, `refresh`) külön sorban.
- Elvárás (javaslat): pásztázásban 0 képkocka > 50 ms; nagyítás vége < 50 ms; doboz- és csoporthúzás ~60 fps mindkét
  témában; kijelölés < 30 ms; táblázatszerkesztés ~60 fps; üresjárat és memória nem rosszabb.
- Döntés a változatokról; a régi rajzoló, a vesztes változatok és a kapcsolók kivezetése; `PERF.md` szabályai, `README`,
  `CHANGES`, `DONE`, `BUGS` frissítése.

**Rövid mérés megvolt (2026-11-29, 1 futás, `p1000` + `LiquidGlass`, Chrome): eredmény a `PERF.md` „Régi ↔ új rajzoló – rövid
mérés” fejezetében.** A nagy lapon az új rajzoló mozdulat közben 2–5-ször gyorsabb; a kijelölés késése romlott (66 → 115 ms) –
ez javítandó a döntés előtt. A teljes mérés (több futás, minden lap, Safari, `contentRest`) és a döntés még hátravan.

**A 7. fázis előkészítve (2026-11-29) – a teljes mérés a felhasználó jelzésére vár.** Mindkét rajzoló és mindkét tartalomváltozat
ugyanabban a buildben van (kapcsolók), ezért a végső összevetés egy builden, egymás után fut; a `render-baseline` címke részleges
alapmérése (`baseline-chrome.json`) viszonyításnak megmarad. Mérés előtt: a gépen más ne fusson, a `thinknodes-perf` szerver
fusson friss mérőadatokkal (`node Tests/Perf/make-data.mjs` leállított szerver mellett), a Safari ablaka legyen látható.

```bash
cd /Users/Metatron/X-Code/ThinkNodes/server && source ~/X-Code/RunTime/NodeJS/env.sh
node Tests/Perf/bench-all.mjs svg                                               # régi rajzoló (alapbeállítás), ~45 perc
node Tests/Perf/bench-all.mjs dom '?tnPerf={"renderer":"dom"}'                  # új rajzoló
node Tests/Perf/bench-all.mjs dom-img '?tnPerf={"renderer":"dom","contentRest":"img"}'   # új rajzoló + nyugalmi képek
python3 -u Tests/Perf/bench-all.py svg
python3 -u Tests/Perf/bench-all.py dom '?tnPerf={"renderer":"dom"}'
node Tests/Perf/compare.mjs svg dom && node Tests/Perf/compare.mjs dom dom-img chrome
node Tests/Perf/chrome-visual.mjs                                               # képi egyezés a két rajzoló között
```

Rövidebben: `TN_RUNS=1` (egy futás), `TN_SHEETS=p1000,LiquidGlass` (kevesebb lap). A mérés után: táblázat a `PERF.md`-be, döntés
(alaprajzoló: `svg` vagy `dom`; `contentRest`: `html` vagy `img`), a vesztes kód és a kapcsolók kivezetése (engedéllyel).

### Becslés

| Fázis | Idő (durva becslés) |
|---|---|
| 0 | 1 hét |
| 1 | 1–2 nap |
| 2 | 3–5 hét |
| 3 | 1–2 hét |
| 4 | 2–3 nap |
| 5 | 1 hét |
| 6 | 2–3 hét |
| 7 | 3–5 nap |

## 10. Nyitott kérdések

1. Az új megtekintő címe (pl. `/view/<lap>`), és ki láthatja (ugyanaz a jogosultság, mint a mostani megtekintőnél?).
2. A 6. fázis (Swift rajzmag) most készüljön, vagy csak az iOS-munka kezdetekor?

## 11. Végrehajtás lépésről lépésre (új munkamenethez)

### Kezdő utasítás az új munkamenetnek

> Olvasd el a `server/docs/render-plan.md`-t (főleg a 9. és a 11. pontot), a `server/docs/PERF.md`-t, a
> `server/docs/files-plan.md`-t és az `AGENTS.md`-t; nézd át a megváltozott szerveroldali fájlkezelés és lapmegjelenítés kódját.
> Kezdd a 11. pont „Előkészítés” lépéseivel a `main` ágról, majd a 0. fázissal. Minden fázis végén állj meg, jelents,
> és várj az elfogadásomra.

### Változott szerveroldali szabályok – kezdés előtt nézd át a kódot

A terv írása közben a szerver fájl- és munkalapkezelése megváltozott; ez a munka lezárult, és a `files` ág beolvadt a
`main`-be (`e8db999`, 2026-11-29). A 0. fázis előtt át kell nézni, mert a mérőlapok címe, az előnézetek helye, az új
végpontok (5. pont `/api/box-svg`, 7. pont új megtekintő) és a mérőeszközök címei erre épülnek.

- **Több lap egy mappában:** `server/docs/files-plan.md` (irányadó): főlap a projekt `.settings.json` `mainSheets`
  mezőjéből, különben a legrégebbi lap; a régi `X/X.thnode` érvényes marad. Kód: `WorksheetPath` és
  `WorksheetStore.sheetPath` / `exactSheetPath` (`Sources/ThinkCore/Model.swift`), `locate` és mappalista
  (`Sources/ThinkCore/FolderFiles.swift`), `Sources/ThinkNodes/Server.swift`, `Sources/ThinkCore/ProjectPackage.swift`.
  A régi `SheetLayout.swift` törölve (`7e9745c`).
- **Címek:** minden lap címe `mappa/Lapnev` (a főlapé is); a mappa címe a főlapra irányít (303), mappalista `?list`, a
  mentés csak a kifejezett lapcímet fogadja el (`exactSheetPath`, különben 409); a relatív laplink a lap mappájához
  viszonyul (`linkBase`, `data-folder`). Az új végpontok és a megtekintő ugyanezt a feloldót használják.
- **Laponként tárolt adatok:** előnézet `.<lap>.preview*.svg/.webp`, verziók `.version/<lap>/`, csevegés
  `.<lap>.chat.jsonl` – a 8. pont darab-gyorsítótára is laponként.
- **Vászon és fájl leválasztva:** a `reconcile` nem vesz fel dobozt, a doboz törlése nem viszi lomtárba a fájlt.
- **Markdown a szerveren:** a doboz szövegének blokkjai `POST /api/text/canvas` (cmark-gfm); a JS-oldali markdown-pár
  megszűnt – az ikerkód listája ennyivel rövidebb. NeonGlow téma törölve.
- **Munkafa:** a `render-baseline` címke és a `render-v2` ág előtt a `git status` legyen tiszta; ha nem az, kérdezz,
  és más feladat változását ne commitold ebben a munkában.
- Ellenőrizd: a `Tests/Perf` szkriptjei (`/edit/<lap>` címek – a főlapnál a 303-as átirányítás –, `make-data.mjs`
  mappaszerkezete) a mostani címzéssel működnek-e.

### Rögzített szabályok (minden fázisra)

- Szerveren nincs JS; az export Swiftben készül. A régi megtekintő nem törlődik.
- Egyszerre egy szerver fut (8888-as kapu). Indítás a `.claude/launch.json` szerint az eszköz `preview_start`
  hívásával (nem Bash-sel): mérésre `thinknodes-perf` (release, `--test`, `server/.build/perf-data`), működési
  ellenőrzésre `thinknodes-debug-test`. Swift-változás után release build, újraindítás, és szólni róla.
- Mérés csak valódi Chrome-ban és Safariban, elöl lévő ablakkal, más böngészős teszt nélkül (PERF.md). A beépített
  böngészőpanel és a fej nélküli Chromium nem hiteles.
- Commit csak az elfogadás után; push soha. Fájltörlés csak engedéllyel.
- Mérés (`bench-all.mjs`, `bench-all.py`) előtt megállni és szólni: a felhasználó leállítja a többi folyamatot, a Safari
  ablaka legyen látható (takarva 0 képkocka). A mérés a jelzése után indul.
- Munkamenet végén: `BUGS.md` (nyitott hibák), `DONE.md` (kész tételek, dátummal), szükség szerint `TODO.md`.

### Előkészítés

```bash
cd /Users/Metatron/X-Code/ThinkNodes
git switch main
git status --short
```

(A `render-plan.md` már commitolva van a `main`-en; ha a `git status` nem tiszta, kérdezz, mielőtt továbblépsz.)

```bash
git tag render-baseline
```

```bash
git switch -c render-v2
```

```bash
server/deploy/build.sh
```

```bash
cd server && node Tests/Perf/make-data.mjs
```

A `LiquidGlass` lap a mérő-adatmappában kézzel van (a `make-data.mjs` nem hozza létre); ha hiányzik:

```bash
cp -R /Users/Metatron/X-Code/ThinkNodes/projects/LiquidGlass /Users/Metatron/X-Code/ThinkNodes/server/.build/perf-data/
```

Szerver: `preview_start {name: "thinknodes-perf"}`. Ellenőrzés: `http://localhost:8888/edit/p1000` betölt.

### 0. fázis – lépések

Állapot (2026-11-29): az 1–6. lépés kész (a megtekintő oldal ideje helyett a statikus lapoldalé mérődik); a 7. lépés (alapmérés)
részleges: Chrome-ban a `p300` és a `p1000` kész, a `p1000-glass` / `LiquidGlass` / `tabla` lap, a szerveridők és a Safari
elhalasztva (pótlandó az új rajzoló mérése előtt, a régi rajzolóval); a 8. lépés (jelentés) a meglévő adatokkal kész. A futtató
alapbeállítása a rövidítés óta 2 futás, 4 lap (`p300` nélkül), 12 húzás. A mérőkészlet szerkezete: minden `chrome-*.mjs` közvetlenül is futtatható, és `run()`
függvénye lapos mutatókat ad (`pan.cold.fps` …), ezeket gyűjti a `bench-all.mjs`; a forgatókönyvek a szerkesztő DOM-ját csak a
`recorder.js` (`window.__perf`) segédein át érik el. Lapok és forgatókönyvek: a `bench-all.mjs` `PLAN` táblája.

1. **Kapcsoló címből:** az `editor.js` `perfOptions` a `localStorage.tnPerf` mellett a `?tnPerf=<JSON>` címparamétert is
   olvassa (a cím felülír). Így a mérőszkriptek a meglévő `[?query]` paraméterrel választanak rajzolót és változatot.
2. **Mérőlapok:** a `Tests/Perf/make-data.mjs` hozzon létre `p1000-glass` lapot is (a `p1000` tartalma, `appearance:
   {theme: 4, palette: 1}` – Liquid Glass).
3. **DOM-szerződés** (a 2. fázisban az új rajzolónak is meg kell tartania, hogy a mérőeszközök változatlanul fussanak):
   `[data-node]`, `[data-edge]`, `[data-type]`, `.own-selected`, `.canvas-area` (d3-zoom gazdája, `__zoom`), a
   `bench-idle.js` osztályai (`.canvas-aurora`, `.node-motion`, `wire-motion-*`, `.canvas-grid-draw`), `recorder.js`
   (`__perf.nodes`, `emptyPoint`, `latencies`, `drive`, `wheel`, `selectedCount`). Leírása a `PERF.md` eszköztáblájába.
4. **Hiányzó forgatókönyvek Chrome-ra** (új szkriptek a meglévők mintájára, `chrome.mjs`-re építve):
   `chrome-zoom.mjs` (görgős, gyors, lassú nagyítás + a nagyítás vége képkocka), `chrome-drag.mjs` (egy doboz, csoport,
   konténer húzása; vonal átkötése), `chrome-table.mjs` (táblázat görgetése, szerkesztése, cellakijelölés, tartomány),
   `chrome-type.mjs` (gépelés dobozban és szövegfájlban), `chrome-load.mjs` (első kép, kattintható állapot, átvitt adat,
   memória, DOM-elemszám).
5. **Egységes futtató:** `Tests/Perf/bench-all.mjs CÍMKE [?query]` – a Chrome-szkripteket sorban futtatja a lapokon
   (`p300`, `p1000`, `p1000-glass`, `LiquidGlass`, `tabla`), 3 futás mediánja, eredmény:
   `server/.build/perf-results/CÍMKE-chrome.json` (böngészőverzió, felbontás, dátum, git-commit is). Safarira
   `bench-all.py CÍMKE [?query]` a `perf.py`, `safari-pan.py`, `safari-idle-wd.py` hívásával →
   `CÍMKE-safari.json`. Összevetés: `node Tests/Perf/compare.mjs RÉGI ÚJ` → Markdown-táblázat (érték, változás %).
6. **Szerveridők:** `bench-all.mjs` részeként `curl` 5× (medián) a `p300`, `p1000`, `p1000-glass` lapra: `/export/svg/<lap>`,
   `/api/preview/<lap>?drawing=1`, a lap oldala (`/<lap>`, statikus előnézettel) és a szerkesztő oldala (`/edit/<lap>`).
7. **Alapmérés** a `render-baseline` állapoton (a 0. fázis mérőkódjával, a rajzoló változatlan):

```bash
cd /Users/Metatron/X-Code/ThinkNodes/server && node Tests/Perf/bench-all.mjs baseline
```

```bash
cd /Users/Metatron/X-Code/ThinkNodes/server && python3 -u Tests/Perf/bench-all.py baseline
```

```bash
cd /Users/Metatron/X-Code/ThinkNodes/server && node Tests/Perf/compare.mjs baseline
```

   (Node: `source ~/X-Code/RunTime/NodeJS/env.sh`. Mért idő alapbeállítással: Chrome ~45 perc (a `p1000` lapok ~13 perc / lap),
   Safari becsülve ~30 perc. Rövid próba:
   `TN_RUNS=1 TN_SHEETS=p300 TN_ONLY=zoom node Tests/Perf/bench-all.mjs proba`.)

8. Jelentés: a két JSON összefoglalója a `PERF.md` új fejezetében („Új rajzolás – alapmérés”). **Állj meg, elfogadás.**

Meglévő eszközök közvetlenül (ellenőrzéshez):

```bash
cd /Users/Metatron/X-Code/ThinkNodes/server && node Tests/Perf/chrome-idle.mjs LiquidGlass 10
```

```bash
cd /Users/Metatron/X-Code/ThinkNodes/server && node Tests/Perf/chrome-pan.mjs p1000 2
```

```bash
cd /Users/Metatron/X-Code/ThinkNodes/server && node Tests/Perf/chrome-hitch.mjs LiquidGlass 2
```

```bash
cd /Users/Metatron/X-Code/ThinkNodes/server && python3 Tests/Perf/perf.py baseline-p1000 --sheet p1000
```

### 1–7. fázis – lépések röviden

| Fázis | Fő fájlok | Ellenőrzés | Mérés | Vége |
|---|---|---|---|---|
| 1 | `mouse.js`, `editor.js` (`ViewLayer`: téglalapos kijelölés) | `server/test.sh editor` | `bench-all.mjs f1` | jelentés, elfogadás |
| 2 | `editor.js` (`renderCanvas`, `CanvasScene`, `NodeView`, `EdgeView`, `HandleLayer`, `DragLayerSvg`, `renderFileBox`, `renderTableFit`, szerkesztők), `app.css`, `table/table-view.js`, `scrollbar-drag.js` | `server/test.sh editor markdown table chart structure`; képernyőképek régi ↔ új minden témában Chrome-ban és Safariban | `bench-all.mjs f2 "?tnPerf={\"renderer\":\"dom\"}"` és ugyanez `svg`-vel | 2/1–2/7 alpontonként rövid jelentés; a végén teljes mérés |
| 3 | `StaticBoxes.swift`, `Server.swift` (új végpont), `editor.js` (`contentRest`) | `server/test.sh render worksheet files` | `bench-all.mjs f3-html` és `f3-img` (`contentRest`) | képi összevetés az exporttal |
| 4 | `Rendering.swift`, `Model.swift` (előnézet-gyorsítótár) | `server/test.sh render` | szerveridők régi ↔ új | – |
| 5 (elhalasztva) | `Server.swift` (új útvonal, visszatartott kérés), új sablon | `server/test.sh worksheet access` | frissülés késése, kérések / perc, CPU 20 nézőnél (`Tests/Perf/viewer-load.mjs`, új) | Safariban szemmel: villanás |
| 6 | új `ThinkRender` modul, `Package.swift`, `Rendering.swift`, `StaticBoxes.swift` | `server/test.sh --swift` | exportidő | kimenet a régivel összevetve |
| 7 | `PERF.md`, `README.md`, `CHANGES.md`, `DONE.md`, `BUGS.md` | `server/test.sh --all` | `bench-all.mjs final` + `.py final`; `compare.mjs baseline final` | összehasonlító táblázat, döntés a változatokról |

## 12. Következő munkamenet (2026-11-29 után) – javítandó hibák és teendők

### Kezdő utasítás az új munkamenetnek

> Olvasd el a `server/docs/render-plan.md` 12. pontját, a `server/docs/PERF.md` irányelveit (főleg a 7. és a 10. szabályt) és az
> „Az új („dom”) rajzoló” fejezetét, a `BUGS.md` elejét és az `AGENTS.md`-t. A `main` ágon dolgozz (a `render-v2` beolvadt). Az 1., a 2. és a 2/b hiba
> javítva van; folytasd a 3. ponttal (a teljes Safari-kör: `safari-dom.py`, feloldott képernyővel, látható Safari-ablakkal),
> majd a 4. pont tételeivel a megadott sorrendben; mindegyik után futtasd a megadott ellenőrzést, és írd be a `DONE.md`-be /
> `BUGS.md`-be.

### Állapot röviden

- Ág: a `render-v2` 2026-11-29-én beolvadt a `main`-be, és törölve lett (a `render-baseline` címke megmaradt). A korábbi commitok: `87d7e36` (0. fázis) … `f35a961` (rövid mérés) + ez.
- Két rajzoló él egy buildben: `svg` (alap, a régi) és `dom` (`/edit/<lap>?tnPerf={"renderer":"dom"}`). Az új rajzoló kódja:
  `editor.js` `canvasLayer`, `DomViewLayer`, `DomScene`, `NodeBox`, `placeWorld`, `steadyTransform`, `cullNodes`, a `moveGroupLive`
  és a `commitLift` `dom` ága, `batchShift`, `renderPosition`, a `renderEdge` `lean` ága; stílus: `app.css` „dom rajzoló”.
- Rövid mérés (Chrome, `p1000`): az új rajzoló mozdulat közben 2–5-ször gyorsabb; a kijelölés lassabb volt (2. hiba, javítva –
  a hiteles mérés megismétlendő).
- Safariban az új rajzoló két lapon gépileg ellenőrizve (`tema-4`, `p300`), a teljes kör hátravan (3. pont).

### 1. hiba – konténer mozgatása közben újratördelődik benne a szöveg – **JAVÍTVA (2026-11-29)**

A lenti javítás bekerült (`flowObstacles`: a szülő közös eltolása is számít, két tizedesre kerekítve). Ellenőrizve Chrome-ban:
`chrome-reflow.mjs` a `LiquidGlass` (`cont`) és a `p300` (`c00000`) konténerével, mindkét rajzolóval „1 tördelés, egyezik a
kezdetivel”; a kiinduló helyre visszaejtve a tördelés azonos. **Hátravan:** szemmel Safariban a felhasználóval. A leírás
tájékoztatásul marad.

**Jelenség:** a `LiquidGlass` lap „Konténer” dobozát (`cont`) nagy területen, sokat mozgatva a benne lévő szöveg húzás közben
folyamatosan újratördelődik. A felhasználó Safariban látta, de **Chrome-ban is előjön, a régi és az új rajzolóval is** – nem
Safari-hiba, és nem az új rajzoló hozta (a régi rajzolóban a húzási réteg bevezetése, 2026-11-28 óta megvan).

**Reprodukálás:** `node Tests/Perf/chrome-reflow.mjs` (a konténert kétszer körbehúzza a látható területen, és a szövegsorokat
figyeli). Mostani kimenet mindkét rajzolóval: „különböző tördelés húzás közben: 8 | egyezik a kezdetivel: false”. Kis
elmozdulásnál (200 képpont) nem jön elő. A gyerekdobozok rajzolt helye a konténerhez képest közben nem változik – csak a szöveg
körbefuttatása számol rossz akadályhelyekkel.

**Ok:** `editor.js` `flowObstacles` (a `const lifted = liftShift.members?.has(child.id) …` sor): a gyerek helyéhez hozzáadódik a
közös eltolás (`liftShift.dx / dy`), a szülő konténeréhez nem. Három húzási út van (`moveGroupLive`):
- kis csoport / olcsó téma, régi rajzoló: a gyökér (a konténer) a modellben mozog, a tagok a `liftShift`-tel → a különbség állandó (jó);
- **húzási réteg** (régi rajzoló, Liquid Glass és üveg téma; `overlay: true`): `members` a teljes csoport, **a gyökérrel együtt**, a
  modell a mozdulat végéig nem változik → a gyerekek a teljes elmozdulással eltolódnak a konténerhez képest (hibás);
- **új rajzoló** (`dom: true`, minden témában): ugyanígy a gyökér is tag (hibás).

**Javítás:** az akadály helye mindkét doboz eltolásával számoljon (mindhárom útnál helyes):

```js
const shift = id => liftShift.members?.has(id) && liftTick.value >= 0 ? liftShift : null;
const own = shift(child.id), outer = shift(parent.id);
found.get(parent.id).push({x: place(child.position.x + (own?.dx ?? 0) - parent.position.x - (outer?.dx ?? 0), coarse),
  y: place(child.position.y + (own?.dy ?? 0) - parent.position.y - (outer?.dy ?? 0), coarse), width: child.width, height: child.height});
```

Érdemes mellé: a különbséget két tizedesre kerekíteni (`Math.round(v * 100) / 100`), hogy a lebegőpontos zaj ne adjon új
akadálylistát (a `knownObstacles` összevetése pontos egyezést néz) – ez a régi, modellben mozgó útnál számít.

**Ellenőrzés:** `node Tests/Perf/chrome-reflow.mjs` → mindkét rajzolónál „különböző tördelés húzás közben: 1 | egyezik a
kezdetivel: true”; `p300` egy konténerével is (`chrome-reflow.mjs p300 c00000`); `server/test.sh --js editor`; utána szemmel
Safariban a felhasználóval. Megjegyzés: az „utána egyezik” a próbában lehet `false` akkor is, ha a hiba javítva van – a konténer
ejtéskor befogadhatja az alatta lévő dobozokat (új gyerekek, jogos újratördelés); a próba a végén visszavon (Ctrl+Z).

### 2. hiba – az új rajzolóval lassabb a kijelölés a nagy lapon – **JAVÍTVA (2026-11-29)**

**Mérés (a javítás előtt):** `p1000`, első kijelölés 66 → 115 ms, sorozatos 38 → 82 ms (`PERF.md` „Régi ↔ új rajzoló – rövid mérés”).

**A valódi ok (nem a feltételezett):** a doboz rajza (`renderNode` → `renderPosition`) a közös `gesture` állapotot olvasta, ezért
minden lenyomás és felengedés mind az 1202 dobozt újrarajzolta (2 × ~35 ms a kezelőben; `chrome-click.mjs`: `EventDispatch`
~75 ms a régi rajzoló ~13 ms-a helyett; a rögzítő számlálója: `node` 1204 / 1202 a 3 / 1 helyett). Javítás: a doboz a saját
`batch` jelzőjét olvassa (`syncUi`), a `PERF.md` 7. szabálya szerint.

**A feltételezés cáfolva:** a doboz ráhagyásának változása (80 → 240) kattintásonként csak egy ~3 ms-os elrendezés; állandó
ráhagyással ugyanannyi újrarétegezés fut (`chrome-trace.mjs p1000 … 6 select`: 37 újrarétegezés 14 kattintásra mindkét esetben,
és a régi rajzolónál is 30 / 15). A ráhagyás így maradt. A kattintásonkénti 2–3 újrarétegezés oka nincs felderítve (`BUGS.md`).

**Ellenőrizve (Chrome, tájékoztató próbák – nem hiteles mérés):** `chrome-hitch.mjs p1000 1`: az új rajzoló kijelölési késése
már nem nagyobb a réginél; `chrome-layers.mjs p300`: 51 réteg; `chrome-visual.mjs p300 tema-4`: 0,4% / 0,7% (változatlan);
a kijelölt csoport húzása mindkét rajzolónál helyes (a tagok az egérrel mozognak, visszavonás után a helyükön);
`server/test.sh --js editor`. **Hátravan:** a hiteles mérés megismétlése a felhasználó jelzésére.

### 2/b hiba – az új rajzolóban a találati méretek a nagyítással változtak – **JAVÍTVA (2026-11-29)**

A Safari-ellenőrzés (3. pont) találta, de Chrome-ban is megvolt: a `vector-effect: non-scaling-stroke` a világ CSS-nagyítását
nem ellensúlyozza, ezért a vonalvég-fogantyú találati sugara 50%-on 5, 200%-on 20 képpont volt (a régi rajzolónál állandó 10);
ugyanígy a vonal találati sávja, a csomópont-fogantyú, a befogadó-jelzés és az előadás kerete. Javítás: `--world-k` változó a
világon (`placeWorld`, csak a nagyítás rögzítésekor változik), a vastagságok ebből számolnak (`app.css` „dom rajzoló”).
Ellenőrizve Chrome-ban 21%–200% között (sáv 7, fogantyú 10 képpont mindkét rajzolónál) és Safariban (`safari-dom.py`).

### 3. Safari – az új rajzoló általános ellenőrzése – **részben kész (2026-11-29)**

**Eszköz:** `python3 -u Tests/Perf/safari-dom.py [LAP ...]` (alapból a `tema-*` lapok, `LiquidGlass`, `p300`, `tabla`; ~8 perc).
Mindkét rajzolóval ugyanazokat a lépéseket járja be valódi egéreseményekkel, és összeveti: dobozhelyek, találat a dobozok és
vonalak közepén, kép (negyed felbontáson), kijelölés (doboz, vonal), pásztázás a jobb gombbal (közben és utána), görgős
nagyítás, találati méretek, doboz- és konténerhúzás (visszavonva), táblázat szerkesztése nagyított vásznon, szövegfájl
megnyitása, a távoli dobozok elrejtése (`content-visibility`). Nem mérés, csak egyezést / eltérést ad.

**Eredmény eddig:** `tema-4` – minden lépés egyezik (képi eltérés 0,03%); `p300` – minden egyezik (kép 0,02%, szövegfájl is),
kivéve a kicsinyített nézet fogantyú-eltérését (lásd a `BUGS.md` döntendő tételét: a Safari a régi rajzolónál a fogantyút a
nagyítással arányosan kisebbnek találja; az új rajzoló a Chrome-mal egyezik). A `p300` lapon a konténerhúzás lépése kimaradt
(a próba nem talált megfelelő konténert a látható területen – a próba hiányossága, mindkét rajzolónál).

**Hátravan:** a teljes kör (a többi `tema-*`, `LiquidGlass`, `tabla` – a táblázat szerkesztése eddig egy lapon sem futott le).
Kétszer megszakadt: a képernyő zárolva volt (a lap `visibilityState`-je `hidden`, 0 képkocka – a szkript ilyenkor megáll és
megmondja, mi van elöl). Feloldott képernyővel, a Safari-ablakot elöl hagyva kell futtatni. Nem ellenőrzi: a lézer / egérmutatók
canvasának helyét (`worldScreenMatrix`) – az szemmel nézendő. Mérés (csak a felhasználó jelzésére):
`python3 -u Tests/Perf/bench-all.py dom '?tnPerf={"renderer":"dom"}'` (rövidítve: `TN_RUNS=1 TN_SHEETS=p1000,LiquidGlass`).

### 4. További nyitott tételek (a `BUGS.md` szerint, fontossági sorrendben)

1. A mozdulatok vége (elengedés) a nagy lapon. Az új rajzolónál a 2. hiba javítása ezt is gyorsította (tájékoztató próba:
   ~230 → ~135–150 ms; a régi rajzolónál változatlanul 200–260 ms). Ami maradt (`chrome-click.mjs p1000 '?tnPerf=…' 3 drag`):
   a kezelő ~25 ms, egy újrarétegezés ~45 ms, és a teljes vonalréteg újrafestése ~40 ms (az 1434 vonal egy festési egység;
   vonalvég áthúzásánál és új vonalnál ezért még 200–230 ms). Irány: a vonalréteg felosztása több festési egységre (pl. 100
   vonalanként külön SVG), előtte `chrome-layers.mjs`-sel ellenőrizve, hogy nem nő a rétegszám. Figyelem: a `chrome-click.mjs`
   „utána 400 ms-ig” oszlopában a futó animációk lépései is benne vannak (a `p1000` pöttyei: ~2600 stílusszámítás / mp).
2. Kijelölés újrarétegezése: az új rajzolónál a doboz kijelölése **javítva** (0 újrarétegezés; `PERF.md` 10. szabály és „Az új
   („dom”) rajzoló” táblája). Maradt: vonal kijelölése, más felhasználó jelölése, szűrős kijelölés (kép, csomópont, keret
   nélküli téma), animált doboz; a régi rajzoló változatlan. A rétegszám kis növekedése (`p1000` 32 → 41) felderítendő.
3. A „ring” (forgató, `tn-rock`) dobozanimáció és más felhasználó élő mozgatása (`motions`) képkockánként újrarétegez.
4. A 2/4. lépés: HTML-tartalom `foreignObject` nélkül (a doboz eleme `div` + SVG lenne; a Safari-kerülőutak kivezetése).
5. A felhasználó döntései: a vonalvég-fogantyú mérete kicsinyített nézetben (`BUGS.md`), a húzás közbeni egyszerűsített
   vonalrajz (felirat, fogantyú, sáv nélkül), a nyugalmi kép (`contentRest`) eltérése a táblázatoknál, az alaprajzoló, a
   vesztes kód törlése.
6. Hiteles mérés a javítások után (a kijelölés két sora a `PERF.md`-ben), majd a teljes mérés (több futás, minden lap, Safari,
   `contentRest`) – csak a felhasználó jelzésére.

### Munkaszabályok és buktatók (ebből a munkamenetből)

- **Mérés előtt szólni kell**, és a felhasználó a rövid mérést kéri (1 futás, 2 lap, előre megmondott idő).
- Mérés és próba előtt: `pgrep -fl tn-chrome-` – bennragadt próbaböngésző nem futhat (kétböngészős próbáknál mindkettőt
  `finally`-ben, külön `try`-jal kell lezárni; egyszer két példány 3 órán át 90% CPU-t fogyasztott, és elrontotta a próbák számait).
- Node: `source ~/X-Code/RunTime/NodeJS/env.sh`. Swift-változás után `server/deploy/build.sh` (~5 perc), majd a szerver
  újraindítása a `thinknodes-perf` indítóval (`preview_stop` / `preview_start`), és szólni róla. Statikus JS / CSS azonnal él, de
  az `editor.js` / `app.css` verziószáma a `ThinkCore/Pages.swift`-ben van (`?v=`), a modulimportoké (`laser.js?v=`, `mouse.js?v=`)
  az `editor.js` elején.
- Tesztek: `server/test.sh --js editor` (4 mp), `server/test.sh --swift core` (minden Swift-teszt, ~3–4 perc; a
  `idleHoldsCanBeTakenAndDisconnectedPeersLeave` időzítésfüggő, terhelt gépen elbukhat).
- A Chrome-ra vonatkozó tudás (mi vált ki újrarétegezést, mi nem) a `PERF.md` 10. szabályában és „Az új („dom”) rajzoló” táblájában
  van; új mozgó elemnél előbb `chrome-trace.mjs`, és csak utána a kód.
- A régi rajzoló viselkedését ne változtasd (a `domRenderer` feltétel mögé tedd az újat), amíg a döntés meg nem születik.
- **Mielőtt egy feltételezett okot javítanál, számold meg, mi rajzolódik újra** (a rögzítő számlálói: `__perf.start()` …
  `__perf.stop().counters` – `node`, `edge`, `scene`), és nézd meg a kezelő JS-profilját (`chrome-click.mjs`): a 2. hibánál a
  tervben leírt ok (a ráhagyás változása) nem volt igaz, a valódi (minden doboz újrarajzolása) egy számlálóból látszott.
- **Egyszerre egy böngésző fusson** (a felhasználó kérése): egy parancsban egy próba, a kimenet fájlba (ne `| head`), utána
  `pgrep -f tn-chrome-` legyen 0. A `chrome.mjs` ezt már maga is védi, de ciklusba fűzött indítás ne legyen.
- Böngészős próba előtt: fut-e a szerver (`curl -s -o /dev/null -w '%{http_code}' http://localhost:8888/`), és nincs-e zárolva a
  képernyő (`lsappinfo info -only name "$(lsappinfo front)"` → `loginwindow`). A Safari ilyenkor 0 képkockát ad, a hibalap
  pedig félrevezető hibákat (a rögzítő a hibalapra is betöltődik). A Chrome-próbák zárolt képernyőn is futnak.

