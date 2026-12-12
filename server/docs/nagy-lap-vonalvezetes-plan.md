# Nagy lap: vonalvezetés és rendezés sebessége, jelzés, megszakítás, közös törzs – felmérés és terv

> **2026-12-12:** a derékszögű (`ortho`) vonaltípus, a szerveroldali útkereső (`LineRouting.swift`) és a
> `/api/route-lines` végpont megszűnt; a vezetés a böngészőben fut, csak Circuit vonalra (`docs/kliens-vezetes-circuit-plan.md`).
> Ez a dokumentum történeti.

Állapot: 2026-12-11. Az 1. pont (az útkereső gyorsítása, időkorlát a szerveren) elkészült; a többi javaslat, döntésre vár.

## 1. Miért fagy be – mérés

A befagyás nem a rendezés (`/api/arrange`), hanem az utána magától induló vonalvezetés (`/api/route-lines`). A szerkesztő
közben nem áll (a kérés a háttérben fut), csak semmi nem jelzi, hogy munka van, és a vonalak nem változnak.

Az útkereső rácsa a dobozok széleiből épül: minden doboz tengelyenként 2–5 sávot ad. Ha a dobozok egy vonalban állnak
(a tesztek ilyenek voltak), a sávok egybeesnek és a rács kicsi. Valódi lapon nincs két doboz pontosan egy vonalban,
a rács így a dobozszám négyzetével nő:

| Lap (optimalizált fordítás, fejlesztőgép) | Rács | Régi | Új |
|---|---|---|---|
| 300 doboz, 400 vonal, tökéletes rácsban | 4 661 cella | 0,2 mp | 0,2 mp (bitre ugyanaz) |
| 90 doboz, 110 vonal, szórtan | 173 000 cella | 2,7 mp | **0,2 mp** |
| 300 doboz, 400 vonal, szórtan | 1,8 millió cella | 57–66 mp | **1,1 mp** |
| 1000 doboz, 1500 vonal, szórtan | 15 millió cella | 100 mp alatt nem végzett, 1,2 GB | **5,5 mp** |

A helyi debug szerver ennél 10–20-szor lassabb. A régi változat memóriája is a cellaszámmal nőtt (cellánként ~78 bájt):
1500–2000 szórt doboznál a szerver kifuthatott volna a memóriából.

### Mi változott (kész)

- **Ritkított sávok** (`LineRouter.chooseLanes`): 60 000 cella fölött a keresés csak a legszabadabb sávokon fordulhat
  (egymástól legalább a vonalköznyire, a szűk rések közepe mindig megmarad), plusz a vonal saját sávjain (a végei és a
  kilépési pontjai). A tiltások és a foglaltság a teljes rácson maradnak, így dobozon átmenő vonal nem keletkezhet.
  Ha a ritkított sávokon nincs út, a végek környékén minden sávval újrapróbálja.
- **Enyhén mohó keresés** nagy rácson (a becslés 1,2-szeres súllyal): sok keresztezett vonal között nem próbál végig
  minden kitérőt.
- **A keresés munkaterülete** a keresett ablakkal arányos, nem a teljes ráccsal (cellánként 64 bájt megtakarítás).
- **Időkorlát és megszakítás** (`RouteOptions.deadline`, `cancelled`): a `/api/route-lines` 20 mp után leáll; ami
  addig elkészült, érvényes, a többi vonal a régi útján marad, a válasz `unfinished` mezője felsorolja őket.
- **Javított régi hiba:** szórt dobozoknál a vonal vége néha elcsúszott, és a vonal átment egy dobozon (a 300 dobozos
  mérőlapon a régi változatban 1, az újban a javítás előtt 5 vonal). Ok: az egymáshoz fél képpontnál közelebbi
  rácsvonalak összeolvadnak, a doboz oldalára futó csonk ettől enyhén ferde lett, és a sávkiosztás rossz irányúnak vette.
  A csonk most a rácspont vonalába igazodik.
- Kis lapon (60 000 cella alatt) minden a régi: a meglévő tesztek és a szerkesztő–szerver egyezési tesztek változatlanok.

### Az ára

Nagy, szórt lapon a régi (lassú) eredményhez képest: a vonalak összhossza +0,5%, a törések és a
kereszteződések száma egyaránt +17% (300 doboz, 400 vonal: 1352 → 1583 törés, 4057 → 4740 kereszteződés). A mohó
keresés ebből keveset tesz ki, viszont felezi az időt (`LineRouter.greed`).

### Ami még lassít (nincs megoldva)

- A teljes (finom) rács megmaradt a foglaltsághoz: 1000 szórt doboznál 15 millió cella × 14 bájt = 210 MB, és a keresés
  lépésenként végigjárja a két élő sáv közti finom szakaszokat. A valódi megoldás a ritka gráf (a doboz sávja csak a
  doboz közelében él); ez az útkereső átírása, külön lépés.
- Debug fordításban minden 10–20-szor lassabb: helyben nagy lapot release szerverrel érdemes próbálni.

## 2. Jelzés, megszakítás, automatikus leállás a szerkesztőben (kész)

- **Jelzés:** ha a vezetés vagy a rendezés kérése 300 ms-nál tovább tart, a szerkesztő üzenetsávjában megjelenik:
  „Vonalak vezetése…” / „Dobozok rendezése…”, mellette **Megszakítás** gomb. Gyors kérésnél semmi nem villan.
  (Hiba- vagy figyelmeztető üzenet elé nem áll: azok látszanak, amíg élnek.)
- **Megszakítás:** a gomb bontja a kérést (`AbortController`); a vonalak / dobozok a mostani helyükön maradnak, és a
  megszakított munkát a szerkesztő magától nem kéri újra (a következő módosítás érintett vonalait igen).
  A vezetésnél a szerkesztő külön szól a szervernek (`POST /api/route-cancel {job}`): a kérésben küldött véletlen
  azonosítóra (`job`) a számolás a következő vonalnál leáll (`RouteJobs`, `RouteOptions.cancelled`). Erre azért kell
  külön kérés, mert a Vapor a bontott kapcsolatot a kezelőnek nem jelzi.
- **Automatikus leállás:** a szerver 20 mp-es korlátja. Ha a válaszban van `unfinished`, a szerkesztő kiírja:
  „N vonal vezetése nem fért bele az időbe; a régi útjukon maradtak”, és nem kéri újra magától.
- **Rendezés (`/api/arrange`):** kimérve 1000 dobozon / 1142 vonalon (debug build, `arrangeStaysFastOnLargeSheets`):
  fa lefelé / jobbra, rács, rétegzett: 0,03–0,08 mp; **sugaras és játékos: ~70 mp volt** – a fedések szétcsúsztatása
  (`separated`, McpOutline.swift) körönként minden dobozpárt megnézett, akár 400 körön át. Javítva: tömbök a szótár
  helyett, 200 doboz fölött térbeli rács (csak a közeli párok), és a túl sűrű kiindulás előzetes széthúzása. Utána:
  sugaras 1,5 mp, játékos 3,9 mp (debug; release-ben ennek töredéke). 200 doboz alatt az eredmény bitre ugyanaz.
  Így külön időkorlát és szerveroldali megszakítás a rendezéshez nem készült; a gomb a kérést bontja (a válasz
  eldobódik, a szerver a megkezdett számolást befejezi).
- Nem készült el: Esc a megszakításra; megerősítés a „mindet újra” parancs előtt nagy lapon.

## 3. Közös törzs: egy vonal a leágazásig (kész)

### Mikor fut együtt

Csak akkor, ha a rajz egyértelmű marad: az összevont vonalaknak közös a végük. Két független vonal (A→B és C→D) közös
szakasza félrevezető volna: nem látszana, hogy A-ból B-be vagy D-be megy. A szabály (`Worksheet.lineBundles`,
LineRouting.swift; a szerkesztőben `lineBundles`, geometry.js – a kettő egyezését a `Tests/Fixtures/bundles.json` őrzi):

- **Vonalanként** (`bundle` a vonalon, a szerkesztő `/törzs` parancsa kijelölt vonalakra): `true` – a forrás dobozánál
  kötegel a doboz kapcsolója nélkül is; `false` – sosem kötegelt (sem a doboz kapcsolója, sem az automatikus szabály).
  MCP-ből: `route_lines` `line_bundle: {"<vonal>": "on" | "off" | "auto"}`; a `read_sheet` a vonalon `bundle`-ként mutatja.
- **Kézi:** az összefogott doboz (`bundle` kapcsoló) minden egyforma megjelenésű derékszögű vonala, mint eddig.

**Közös elágazási oszlop** (LineRouting.swift `forkColumn`, `bundleTrunk`): az oszlop a közös doboz kilépési oldala és a
legközelebbi előre eső társ-vég (a köteg többi vonalának másik doboza) közti rés közepén áll (a rácsban ehhez saját
sáv van, `buildGrid`); a köteg első vonala az oszlop kijelölése után ehhez igazodva újra keres. A törzs a kilépési
ponttól az oszlopig és az oszlopon túli egyenes folytatása az első akadályig; ezen a köteg vonala csak `forkBend` (160)
többletköltséggel fordulhat el, így mind egy oszlopban ágazik le (fa alak). Ha nincs előre eső társ-vég, a törzs az
első megtört vonal első egyenes szakasza. Ha a cél ennél jobban
mellette van (pl. a doboz és az oszlop között), a vonal korábban fordul. A köteg egy érintett vonalával a társai is
újravezetődnek (`routeScene`): a közös kilépési pontot és oszlopot csak az együtt vezetett tagok ismerik.
- **Automatikus, nagy lapon:** ha a lapon legalább **200 derékszögű vonal** van, és egy dobozból legalább **3 egyforma
  megjelenésű** vonal indul, vagy ennyi érkezik oda, azok egy köteg.
  - a kimenők és a bejövők külön kötegek (különben a nyíl iránya nem olvasható);
  - azonos megjelenés: szín, vastagság, vonalstílus, nyílhegyek (`bundleLook`);
  - a kézi töréspontú vonal és a csomópont (annak a vonalai már maguk elágazás) kimarad;
  - ha a vonal mindkét végén volna köteg, a nagyobbé lesz (egyenlőnél a forrásé).

Eltérés az eredeti javaslattól: nincs lapszintű kapcsoló, és a LowPerformance mód sem kapcsolja. A kötegnek a szerveren
(letölthető kép, MCP) és minden szerkesztőben ugyanannak kell lennie, a LowPerformance pedig böngészőnkénti beállítás;
a lapszintű kapcsoló új tárolt mező volna – ha kell, külön lépés.

Következmény: a 200. derékszögű vonalnál az addig külön futó, de kötegbe kerülő vonalak a következő vezetésnél közös
sávot kapnak (és 200 alá csökkenve vissza). Ha ez zavaró, a küszöbnek hiszterézis vagy lapszintű kapcsoló kell.

### Hogyan rajzolódik

A köteg szakaszai egyszer rajzolódnak (`orthoTrunks`: OrthoLine.swift és geometry.js; `Rendering.swift` `trunks`,
editor.js `bundleShapeOf` / `renderEdge`):

- a köteg **gazdája** (a leghosszabb rajzolt út; egyenlőnél a lapon előbb álló) a teljes útját rajzolja;
- minden további vonal csak a saját ágát rajzolja, attól a ponttól, ahol elválik a nála hosszabb (már megrajzolt)
  vonalaktól – a leghosszabb közös szakasz végétől – a saját végéig;
- a közös végnél egy nyílhegy (a gazdáé), az ágak végén a sajátjuk; az elágazásnál nincs pötty (2026-12-12 óta);
- a vonal felirata a saját ágára kerül; a gazdáé (és minden tagé, amelytől később másik vonal válik el) a legtávolabbi
  elágazási pont utáni részre, nem a közös törzsre (`labelStretch`, OrthoLine.swift és geometry.js);
- horgonyos (élő weboldal elemére kötött) végű vonal a teljes útját rajzolja.

Mérés (egységteszt, 10 vonalas automatikus köteg egy dobozból 12 cél felé): a vonalak teljes úthossza 9062, a
megrajzolt hossz 3170 – a rajz a harmadára rövidül.

**A szerkesztőben:**

- A kijelölt és a mozgó (húzott doboz) vonal a teljes útját rajzolja, hogy látsszon, honnan hová megy.
- A találati sáv is csak az ág: az ágra kattintva az a vonal, a törzsre kattintva a gazda jelölődik ki.
- Teljesítmény (PERF.md 7. és 11. szabály): a vonal rajzoláskor csak a saját kötegének jelét (szöveg) és a kötege
  alakját olvassa, külön számított értékekből; a köteg alakja változatlan utaknál ugyanaz az objektum marad, így a
  tagok nem rajzolódnak újra. A mozgó vonal kimarad a köteg számításából: doboz húzásakor a kötegtársak nem számolódnak
  újra képkockánként (a húzás indulásakor és végén egyszer). A régi megoldás minden kötegelt vonal rajzolásakor a lap
  összes vonalát bejárta.

**Mit nem old meg most:** kézzel rajzolt / tervezett törzs és elágazás (későbbi lépés); nem közös végű vonalak
összevonása (szándékosan nem); a híd (kereszteződés íve) a levágott törzsszakaszon a gazdáé marad.

### Kipróbálva Chrome-ban (2026-12-11, debug szerver, `projects/test/nagy-lap`)

- **Szórt lap** (300 doboz, 400 derékszögű vonal): a jelzés a parancs után 385 ms-mal megjelent, a Megszakítás gomb
  kattintható; megszakítás után a jelzés azonnal eltűnt, a kérés megszakadt, a `/api/route-cancel` 204-et adott, a
  vonalak nem változtak, és a szerkesztő nem kérte újra magától. A teljes vezetés debug buildben elérte a 20 mp-es
  korlátot: „107 vonal vezetése nem fért bele az időbe; a régi útjukon maradtak.”
- **Köteges lap** (6 központ 10 kimenő és 4 bejövő vonallal, 226 derékszögű vonal, automatikus kötegek): a vezetés 1 mp;
  a szerkesztő mind a 226 vonalútja egyezik a szerver SVG-exportjával, az elágazási pöttyök száma is (282).
  A törzsre kattintva a gazda, az ágra kattintva az ág vonala jelölődött ki; a kijelölt ág a teljes útját rajzolta
  (308 → 570 egység), a kijelölés megszűntével újra csak az ágat. Doboz húzása közben a vonala a teljes útját rajzolta,
  a kötegtársa nem változott; elengedés után a rajz ismét egyezett a szerverével.
- A szórt lapon ugyanígy 400 / 400 vonalút és 278 pötty egyezett.
- **A húzás indulása** (`chrome-dragdelay.mjs`, 6 húzás futásonként, lenyomás → mozduló doboz, medián / legnagyobb):
  1000 dobozos mérőlap másolatán régi 57 / 66 ms, új 59 / 63 ms; a köteges lapon (kötegbe tartozó dobozok húzása)
  régi 29 / 31 ms, új 30 / 32 ms. A különbség egy képkockán belüli, a mérés szórásán belül van.

## 4. Több szál

**Vonalvezetés.** A vonalak sorban vezetődnek, mert mindegyik költsége függ az előzőektől (közös sáv, kereszteződés).
Lehetőségek:

1. *Kötegelt párhuzamos keresés:* a sorrend szerinti következő K vonal (pl. K = a magok száma) ugyanarra a befagyasztott
   foglaltságra keres párhuzamosan, majd sorban felveszik az eredményt. Az eredmény a szálak számától független
   (K rögzített), de egy kötegen belül a vonalak nem látják egymást: kicsit több kereszteződés. Várható gyorsulás a
   Fedorán (8 mag) 4–6-szoros. **Ezt javaslom**, a ritka gráf után.
2. *Területi bontás:* a lap független részei (egymástól távoli, össze nem kötött csoportok) külön szálon. Pontos, de csak
   széttagolt lapon segít.
3. *A rács építése és a sávkiosztás* párhuzamosítása: kevés a nyereség (az idő 97%-a a keresés).

A szerveren JS nem fut, ez mind Swift (`DispatchQueue.concurrentPerform`), a kérés ma is háttérszálon számol.

**Dobozrendezés.** A rendezők (fa, rács, sugaras, rétegzett) egy menetben futnak; mérés még nincs róluk nagy lapon.
Ha lassú, előbb az algoritmust kell megnézni (ahogy a vezetésnél is az volt a baj), a szálak csak utána.

## 5. Segédfüggvények (MCP, később konzol) – MCP kész (2026-12-11)

Elkészült: `Sources/ThinkRender/LineGraph.swift` (`lines(of:direction:between:)`, `boxEnds(of:)`,
`paths(from:to:directed:maxSteps:limit:)`) és az MCP-eszközök: `find_lines`, `find_path`, `connect_boxes` (leírás:
`docs/mcp.md`). Eltérés a tervtől: külön eszközök (nem egy `thinknodes` eszköz műveletei), mert az MCP-ben minden
művelet saját eszköz; a `connect_boxes` bármelyik irányú meglévő vonalat visszaadja. A szerkesztő helyi menüje és a
konzolparancs még nincs meg.

Közös, állapot nélküli függvények a `ThinkRender`-ben (a lap adataiból számolnak), erre épül az MCP-eszköz és később
a konzolparancs:

| Függvény | Bemenet | Kimenet |
|---|---|---|
| `linesOf(boxes:)` | dobozazonosítók; szűrés: kimenő / bejövő / mindkettő, csak a két doboz köztiek | vonalazonosítók |
| `pathBetween(a, b)` | két doboz; irány figyelembevétele (igen / nem), legfeljebb hány lépés | a legrövidebb út vonalai és csomópontjai sorban; több egyforma hosszú útnál mind |
| `connect(a, b)` | két doboz; vonaltípus (alap: derékszögű), felirat | új vonal, vezetve; ha már van köztük, azt adja vissza |

- Az MCP-ben: a `thinknodes` eszköz új műveletei (`select_lines`, `find_path`, `connect`), a válaszban azonosítókkal;
  a „kijelölés” az MCP-ben az azonosítók listája (a szerkesztőben a kijelölés helyi állapot).
- A szerkesztőben: helyi menü („Bekötött vonalak kijelölése”, „Út kijelölése két doboz között”, „Összekötés”); két
  kijelölt doboznál érhető el. A gráfbejárás a szerkesztőben helyben is megoldható (nincs szükség szerverre), de a
  közös Swift-függvény a szerveroldali és az MCP-használathoz kell.

## Javasolt sorrend

1. (kész) Útkereső gyorsítása, időkorlát.
2. (kész) Jelzés + megszakítás + „nem fért bele” üzenet a szerkesztőben (2. pont).
3. (kész) Közös törzs egyszeri rajzolása és az automatikus szabály (3. pont).
4. Segédfüggvények (5. pont).
5. Ritka gráf az útkeresőben, utána kötegelt párhuzamos keresés (1. és 4. pont).
