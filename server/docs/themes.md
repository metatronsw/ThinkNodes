# ThinkNodes témák

**Új téma:** másold a `Public/themes/ThinkDefault.json` fájlt saját néven ugyanabba a könyvtárba. Adj új integer téma-ID-t, legalább egy palettát és egy vagy két támogatott módot. Az új JSON-t a Vapor induláskor olvassa be. A formátum gépi leírása a [theme.schema.json](theme.schema.json). A futó példák a [témakönyvtárban](../Public/themes) találhatók.

| Mező | Jelentés |
|---|---|
| `version`, `id`, `name` | Formátumverzió (1), stabil témaazonosító, megjelenített név. |
| `modes` | `["light","dark"]`, vagy egyetlen támogatott mód. Az első az export alapértelmezése kliensmód hiányában. Elhagyható: ilyenkor `light`, és ha bármelyik színnek van `dark` változata, `dark` is. Egymódú témánál (pl. Blueprint, NCurses: `["dark"]`) a szerkesztő felülete (fejléc, panelek, gombok) is ezt a módot kapja, az oldal világos / sötét beállításától függetlenül. |
| `canvases[]` | A vászon (munkalap-háttér) választható színei, a palettától külön: ID 0–15, név, `light` és / vagy `dark`. A 0. kötelező, ez az alap. A munkalap `background` mezője az ID-t (vagy `#rrggbb`-t) tárolja. Egy paletta saját `canvases` listát adhat a témáé helyett (pl. NCurses: palettánként más asztal). |
| `palettes[]` | Minden paletta saját integer ID-t, nevet és 12–64 színt kap. Az ID-k a témán belül egyediek. |
| `colors[]` | Egyedi ID 1–63 között, fantázianév és legalább egy hatjegyű `light` vagy `dark` HEX. Egyetlen változat mindkét módban használható. A színválasztó a fájl sorrendjében mutatja őket. |
| `aliases` | A palettából hiányzó szín-ID → a helyette használt szín, pl. `{"13": 16}`. |

A színek felépítésének és sorrendjének irányelve (4 szürke + 20 szín) a [DESIGN.md](../../DESIGN.md)-ben van.

Az 1–7 ID minden palettában kötelező: 1 tinta, 2 alap dobozszín, 3 vonal, 4 kiemelés, 5–7 hangsúlyszínek. A többi szabad, de az ID jelentse minden palettában ugyanazt az árnyalatot. A **0. szín** dobozon a munkalap mostani vászonszínét jelenti, a palettában nem szerepel. Ha egy ID se a palettában, se az `aliases` listában nincs, a mező szerepszíne jelenik meg, az eredeti ID a dokumentumban marad.

## Grafika

A `graphics` opcionális. A `glow` (0–24 px) és a `selection` (0–7 szín-ID) a vászon kijelölését állítja. A `grid` lehet `dots`, `lines` vagy `drafting`. A `drafting` módban minden ötödik vonal erősebb mindkét irányban. A `glass` áttetsző dobozokat és üveghatású szerkesztőpaneleket kapcsol be. A `boxChamfer` pozitív értéke a lekerekített dobozok sarkait 45°-ban letöri (0–24 vászonegység). A `roundedWires` a Villám és a Zigzag vonalainak töréspontjait kerekíti. A `motionSpeed` a dobozanimációk sebességszorzója (0,1–5). A `shadowOpacity` a Kiemelés árnyékának átlátszatlansága kitöltött dobozon (0–1, alap: 0,44). A panelek mérete és stílusa közös, színük az oldal világos vagy sötét módjához igazodik.

Az esti (`dark`) szín bárhol elhagyható. Ilyenkor sötét módban a nappali szín látszik; ha egy palettának egyetlen esti színe sincs, a vászon sötét módban is teljesen nappali marad (a színek és a fényeffektek is).

A ThinkDefault három palettája 24–24 színű: **Pasztell** (1; halvány és élénk színek), **Fakó pasztell** (11; deszaturált halvány és tompa színek) és **Mély tónusok** (10; élénk és mély színek). Az ID-k mindhárom palettában és a Blueprint 24 színű palettájában ugyanazt az árnyalatot jelölik. Négy vászonszíne: Semleges, Meleg papír, Hűvös kék, Zsálya. Az élénk színek a [Radix Colors](https://www.radix-ui.com/colors/docs/palette-composition/scales) 3.0.0 skáláiból valók, az esti változatok OKLCH-térben, azonos világosságon készültek.

Az `ink` az automatikus betűszín módja kitöltött dobozon: `contrast` (alap) a téma tintájának jobban olvasható változata, `tonal` a doboz színének sötétebb vagy világosabb árnyalata (Blueprint).

## Vonalvastagság

A vonal vastagságát a téma adja: a vonal mérete (vékony 2, közepes 5, vastag 10,5 vászonegység) szorozva a `lineScale` szorzójával. A `lineScale` vonaltípusonként (`straight`, `sCurve`, `zigzag`, `lightning`, `arc`, `rope`) egy számot vagy megjelenésenkénti (`plain`, `thick`, `dashed`, `dotted`) szorzókat tartalmaz, 0,1 és 10 között. A hiányzó érték 1. A vastag megjelenés a szorzó után kétszeres.

```json
"lineScale": {
  "straight": {"plain": 0.9, "thick": 0.7, "dashed": 0.8, "dotted": 0.7},
  "rope": 1.1
}
```

## Dobozkeret

A `frame` a dobozok keretét állítja. A `width` a vastagság (0,5–16, alap: 1,6). A `color: "fill"` esetén a keret a doboz saját színét kapja, kitöltött dobozon is (alap: `auto`, a kitöltésből számolt sötétebb szín). A `fillOpacity` a kitöltött felület átlátszatlansága (áttetsző módban a fele) – alacsony értékkel a doboz színes keretű, halványan színezett belsejű lesz. A `halo` a keret körüli fényudvar átlátszatlansága: háromszoros vastagságú, áttetsző körvonal, szűrő nélkül. A `kind` a keret fajtája és helye: `outline` (alap) körvonal a doboz körül; `none` esetén a kitöltött doboz keret nélkül rajzolódik (a felület elválását a kitöltés és a vászon színkülönbsége adja), csak az üres háttérmódú doboz kap körvonalat, a saját kijelölést pedig vékony kijelölés-körvonal jelzi. Későbbi bővítésre fenntartva: pl. `side` – a doboz oldalának színezése keret helyett. A kép és az előnézet saját keretét nem érinti.

```json
"frame": {"width": 4, "color": "fill", "fillOpacity": 0.14, "halo": 0.28}
```

## Szabadkézi rajz és papír

A `sketch` a dobozokat és a vonalakat szabadkézi (filc) rajzzá alakítja. A sarkos alakok egyetlen folytonos, kissé hajló vonalból állnak, amelynek a vége túlfut a kezdőponton; az ellipszis egyetlen, a bal oldalon pontosan össze nem érő vonal. A vonalak egy második, kissé elcsúsztatott, halványabb húzást kapnak. A `roughness` a remegés mértéke vászonegységben (0–5, alap 1,2), a `passes` a körvonal húzásainak száma (1–3, alap 2). A remegés a doboz azonosítójából számolódik, így minden újrarajzoláskor és az SVG-exportban is ugyanaz. A kattintható terület és a szöveg helye a szabályos alak marad. A keret vastagságát és színét, valamint a kitöltés átlátszatlanságát a `frame` adja. Sötét módban a rajz ugyanilyen, csak a színek mások. A közös algoritmus: `Public/sketch.js` és `Sources/ThinkRender/Sketch.swift`; a kettő egyezését a `Tests/Fixtures/sketch.json` ellenőrzi.

A `paper` papírfelületeket ad. A `grid: "sticky"` a táblázatot és a CSV-t cetlivé teszi (ragasztószalag, felpödrődő sarok, árnyék). A cetli színe a doboz színe fehérrel félig keverve; alapszínnél (2) a paletta 6-os színe. A `text: "notebook"` a szövegfájlt (.md, .txt) füzetlappá teszi (sorvonalak, margóvonal, lyukak); a kódfájl nem füzetlap, hanem a téma szokásos dobozán áll, sorvonalak nélkül. A sorok magassága a betűméret 1,6-szorosa, a szöveg alapvonala 2 képponttal a vonal fölött van (nem ér hozzá), a markdown is a doboz betűméretével íródik; a nagyobb címsorok a sormagasság egész többszörösét foglalják el, és az utolsó vonalukon ülnek, a kódblokk saját, vonal nélküli sávot kap, a vízszintes vonal egy sor; így a vonalak a dokumentum végéig nem csúsznak el. A `sheet` a füzetlap, az `ink` a papíron álló szöveg, a `rule` a sorvonalak, a `margin` a margóvonal színe. A papír mindkét módban világos, ezért rajta a paletta színeinek nappali változata látszik.

```json
"sketch": {"roughness": 1.3, "passes": 1},
"paper": {"grid": "sticky", "text": "notebook", "sheet": "#fbfaf4", "ink": "#25314d", "rule": "#a9c8e8", "margin": "#e58a8f"}
```

## Textúrák

A `textures` ismétlődő raszteres textúrákat ad. Az `images` név → a téma JSON-ja mellett álló képfájl neve (`Public/themes/`, alkönyvtár nélkül; webp, png vagy jpg; legfeljebb 8 kép, képenként 2 MB; ajánlott elnevezés: `<Téma>.<név>.webp`, pl. `WhiteBoard.paper.webp`). A szerkesztő a `/themes/<fájl>` címről tölti (a böngésző gyorsítótárazza), az önálló SVG-be a szerver a betöltéskor beolvasott tartalmat ágyazza be; hiányzó fájl esetén a téma nem töltődik be. a `size` a csempe mérete vászonegységben (alap 256). A képek kontrasztja legyen elég nagy: egy szinte egyszínű (1–2 fokozatnyi szórású) kép a vásznon nem látszik. Rétegek (mindegyik `{"image": név, "opacity": 0–1}`):

- `canvas.light` / `canvas.dark`: a vászon háttere a vászonszín fölött, a rács alatt; a vászonszínű (átlátszó) dobozokon is ez látszik. A tartalommal együtt mozog és nagyul, nagyításkor sem ugrik. Részletességi szintekkel (LOD) rajzolódik, mint a Blender csomópont-szerkesztőjének rácsa vagy a „zoomable texturing”: a csempe vászonbeli mérete `size` · 2^n, és mindig két szomszédos szint látszik egymásba úsztatva, így a szemcse a képernyőn `size` és 2 · `size` képpont között marad. A szerkesztő a rajzolt rácsvásznon (2D canvas) rajzolja, a mozdulat minden képkockájában két mintás kitöltéssel; SVG-minta nincs.
- `paper`: a papírfelületek (füzetlap, cetli) textúrája a lap saját koordinátáiban; a lappal együtt mozog és nagyul, mint egy valódi papír. Módtól független, mert a papír mindig világos.

A szabadkézi doboz nem kap külön textúrát: a felülete halvány tónus, a vászon textúrája átlátszik rajta (dobozonként nincs plusz mintás elem). A mód a vászon színéből adódik (sötét vászon: `dark`). Az önálló SVG-ben a képek data URL-ként, szintek nélkül, `size` vászonegységes csempével állnak. A vezérlősáv „Díszítő háttér kikapcsolása” kapcsolója minden textúrát elrejt (`[data-plain] .tn-texture`, a rácsvásznon nem rajzol), az „Animációk leállítása” a mozgást állítja le. A téma katalógusa (a JSON) minden szerkesztőlapba beágyazva érkezik, ezért a képek nem a JSON-ban, hanem külön fájlban vannak.

```json
"textures": {"size": 192, "images": {"paper": "WhiteBoard.paper.webp", "cardboard": "WhiteBoard.cardboard.webp"},
  "canvas": {"light": {"image": "paper", "opacity": 0.45}, "dark": {"image": "cardboard", "opacity": 0.2}},
  "paper": {"image": "paper", "opacity": 0.4}}
```

## Alsó gombsorok

A képernyő alján két gombsor áll: bal alul a vászon eszköztára, jobb alul a jelenlévők (és a csevegés) gombjai. Mindkettő ugyanazt a szabályt követi, minden témában:

- ugyanaz a gomb: méret (`--tool-button-size`, 32 px), gombköz (`--tool-button-gap`), sarok (`--btn-radius`), felület (tömör, nem átlátszó);
- ugyanaz a távolság a képernyő szélétől: a látható szél (keret nélkül a gomb, kerettel a keret) `--bar-inset` (6 px) a vászon bal / jobb és alsó szélétől;
- ugyanaz a csoportkeret: ha az egyik sor panelt kap (üveges téma, NCurses), a másik is ugyanazt; keret nélküli témában egyik sem.

Keret nélküli csoportnak nincs lekerekítése, és 3 px belső ráhagyása van (`--bar-pad`): a vízszintesen görgethető csoport lekerekítése levágta a szélső gombok sarkát. Kerettel rajzolt csoportnál a téma `--bar-pad: 0px`-et ad, a helyet a keret belső margója adja. A szabályok az `app.css` „Alsó gombsorok” megjegyzésénél vannak; új témánál a két sort csak együtt szabad megváltoztatni.

## Megszűnt téma és paletták

A Minimalist téma (id 7) és a ThinkDefault 2–9. palettája 2026-12-17-én végleg megszűnt; ezek a lapok az alaptéma első palettájával nyílnak meg. Megszűnt téma vagy paletta azonosítója újnak nem adható ki.

A keret nélküli dobozrajz (`frame.kind: "none"`) a témaleírásban megmaradt, de jelenleg egy beépített téma sem használja.

## NCurses

Szöveges képernyő (id 8, `effects: "terminal"`): olyan, mint egy DOS- vagy ncurses-menü (Norton Commander, Turbo Vision, `dialog`). Csak sötét mód (`modes: ["dark"]`). Öt paletta: **DOS** (kék asztal, szürke ablakok, a 16 CGA-szín), **Commander** (fekete képernyő, kék panelek cián szöveggel), **Foszfor** (zöld monokróm terminál), **Borostyán** (borostyán monokróm terminál) és **Modern** (mai terminál: éjkék asztal és panel, narancs keret, menta kiemelés, kék kurzorsáv, tompított levendula, türkiz, korall, mustár; 19 szín, a sötét tinta minden hangsúlyszínen legalább 5,7:1). Szerepek: 0 asztal, 1 szöveg, 2 ablak, 3 vonal, 4 kiemelés (kijelölés), 5 kurzorsáv (rámutatás, bekapcsolt gomb). Az 1-es szín `dark` változata a szöveg, a `light` változata a másik tinta (fekete vagy sötét): a világos ablakon (szürke, cián) ez lesz olvasható (`labelInk` / `boxInk`), és a kerete is ilyen.

A dobozok szögletesek (`box: "rounded"`, `boxRadius: 0`: a lekerekített és a szögletes doboz így megkülönböztethető marad). A sima doboz belső kerete a szöveg színében (üres háttérmódnál a doboz színében) a doboz szélétől beljebb, egyetlen `path` (`.tui-frame`), karakterek és blokkelemek nélkül; a felületnek nincs körvonala. A forma szerint: **lekerekített** doboz: egy vonal kerek sarkokkal (mint a ╭─╮ ╰─╯ rajz), a doboz maga szögletes marad; **téglalap**: dupla vonal (╔═╗); **ellipszis és sokszög**: dupla vonal a forma beljebb tolt másával (a sokszög oldalai párhuzamosan, egyforma távolságra: `insetPolygon`). Kijelöléskor a keret a kijelölés színét kapja (mint az aktív ablak kerete). Kemény, elmosás nélküli árnyék (`.tui-shadow`, szűrő nélkül): a Kiemelés alatt tömör fekete, 14 egységgel eltolva (kijelölve kicsit távolabb, 18); a saját kijelölés kisebbet kap (8 egység, 75%, mint a sávoké; csak a szerkesztőben, az SVG-ben nem). A saját kijelölésen nincs szaggatott keret; más felhasználó kijelölése szaggatott, körbefutó keret az ő színében (17 lépés / mp, pulzálás nélkül; „Animációk leállítása” mellett áll), a doboz rajza fölött, hogy a Kiemelés árnyéka ne takarja ki. Más felhasználó kijelölte vonal körül ugyanilyen keret, a vonal irányába forgatott téglalapként, amely a vonalat és a hajlításait is befoglalja (`wireFrame`). A fájl-, táblázat- és előnézeti doboz a szokásos keretét kapja. A rács a szokásos pontrács, fényudvar nincs (`glow: 0`). A letöltött SVG ugyanezt rajzolja (`Rendering.swift elevationShadow`, `terminalFrame`, `boxSurface`).

Az egész szerkesztőoldal (fejléc, tulajdonságpanel, menük, gyors eszközök, jelenlévők, mezők, gombok) egy fix szélességű betűvel, szögletes sarkokkal, dupla vonalú panelkerettel (`border-style: double`) jelenik meg. A fejléc csoportjai, a vászon eszköztára és a jelenlévők sora egyforma sáv: ablakszín, dupla keret, 32 px-es gombok, 44 px magas, 6 px-es kemény árnyék; a ThinkNodes és a munkalap neve ugyanolyan gomb, mint a többi. A fejlécben a sáv kerete körvonal és kitöltő árnyék (nem foglal helyet), mert a `header-fit.js` a gombok tetejének egyezéséből dönti el, hogy a fejléc egy sorban elfér-e. A fő panelek árnyéka 8 px; minden árnyék 75%-os fekete, az oldal világos / sötét módjától függetlenül; a vászon elemein nincs fókuszkeret; nincs áttetszőség, háttérelmosás és átmenet. Az `editor.js` a gyökérre teszi a `data-terminal` jelzőt és a paletta színeit (`--tui-desk` 0, `--tui-face` 2, `--tui-bar` 5, `--tui-hi` 4, mindegyikhez az olvasható tintát, `--tui-font`); a szabályok az `app.css` „Szöveges képernyő” szakaszában vannak. Témaváltáskor csak ez a néhány változó íródik át. Az első betűtípus a DOS-os bitmap betűket (Px437 IBM VGA, Perfect DOS VGA 437) próbálja, ha telepítve vannak, egyébként Menlo / Consolas.

## Látványcsomag

Az `effects: "liquid"` gazdagabb megjelenést kapcsol be: áttetsző dobozfelület fénylő peremmel és csillogással, puha árnyék, lassan úszó háttérfények a paletta 4., 5. és 7. színéből, valamint rámutatás-, kattintás-, kijelölés- és pingeffektek. A statikus rész (felület, perem, árnyék, háttérfények) az SVG-exportban is megjelenik, a mozgás csak a böngészőben. A `boxRadius` a lekerekített doboz sarkának sugara (0–40, alap: 12). A csomag stílusai az `app.css` `[data-effects="liquid"]` szabályai, a doboz rétegeit az `editor.js` `liquid…` függvényei és a `Rendering.swift` adják. Csomag nélküli témában egyetlen plusz elem vagy szabály sem hat. A panelek és menük háttérelmosásához a `glass: true` is kell.

A dobozok mögötti tartalom valódi elmosása nem lehetséges: a Safari az SVG-n belül (elemen és `foreignObject`-ben is) figyelmen kívül hagyja a `backdrop-filter`-t. Valódi elmosást a HTML-panelek és menük kapnak.

A Liquid Glass téma öt palettája 20 színből és egy vászonszínből áll: 1–3 tinta, üveg, grafit; 4–7 és 11–15 élénk színek; 8 köd; 9–10 és 16–20 halvány felületszínek. A színek OKLCH-térben, azonos világosságon és telítettségen készültek, ezért egymással és a többi palettával is összeillenek.

A `box` a standard dobozalak, a `line` a standard vonaltípus. A támogatott értékek a sémában szerepelnek. Sokszögű dobozhoz a `contour` 3–32 konvex csúcspontot fogad, képernyőkoordináták szerint az óramutató járásával megegyező sorrendben. A középpont legyen a sokszög belsejében. Az x és y egysége a fél szélesség és a fél magasság. Az egyenes vonalhoz a `lineArc` 0 és 0,25 közötti arányt ad meg. A 0,1 érték a végpontok távolságának 10%-ával téríti ki a vonal közepét. A téma saját vonalához a `linePoints` 1–12 köztes töréspontot adhat meg. Az x a kezdőponttól a végpontig mért hányad, az y az arra merőleges eltolás a vonal hosszának arányában. A `junction` lehet ellipse, diamond vagy rectangle. A `junctionSize` az új csomópontok átmérője a vászon egységeiben.

## Téma törlése

A témafájl törlése után a szervert újra kell indítani (a témákat induláskor olvassa be). A törölt témát használó munkalapok az alaptémával (ThinkDefault, ennek híján a katalógus első témája) nyílnak meg; a színek paletta-ID-k, így az új palettán a megfelelő szerepszínt kapják. Ugyanígy a törölt paletta helyett a téma első palettája áll. Ez a betöltéskor, az importban és a mentéskor is érvényes (`Worksheet.repairAppearance`); a következő mentés már az új témát írja ki. A témára név szerint hivatkozó teszteket (`ThemeTests`) kézzel kell eltávolítani.

## Használat és ellenőrzés

A létrehozó a vászon tulajdonságpaneljének **Megjelenés** csoportjában választ témát és palettát. A fejléc ikonja minden oldalon Automatikus → Világos → Sötét sorrendben vált. A beállítás a böngészőben marad meg. Automatikus módban az operációs rendszer beállítása dönt. Az aktuális szerkesztési jogosultsággal rendelkező felhasználók a színnégyzet megnyitása után a kiválasztott palettáról színezhetnek.

A `"appearance":{"theme":3,"palette":1}` adja meg a munkalap témáját és palettáját. Ugyanabban a színmezőben egész paletta-ID vagy hatjegyű HEX-szín szerepelhet, például `"fill":2` vagy `"fill":"#3A587C"`. Az ID az aktuális témához, palettához és megjelenítési módhoz igazodik. A HEX-szín mentéskor és témaváltáskor is megmarad. A tulajdonságpanelen a paletta színei választhatók. Az SVG-export konkrét színeket ír ki. Közvetlen exportnál a `?mode=dark` vagy `?mode=light` megadja az oldal módját.

A demó útvonala `/ThemeDemo`. Az admin nevű létrehozó szerkesztheti a három lap megjelenését. Egy új témát világos és sötét környezetben, másik szerkesztővel, fájldobozon, csatlakozási pontokon és SVG-exportban is ellenőrizz.
