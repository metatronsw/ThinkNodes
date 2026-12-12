# Automatikus vonalvezetés és dobozrendezés (terv, 2026-12-11)

> **2026-12-12:** a derékszögű (`ortho`) vonaltípus, a szerveroldali útkereső (`LineRouting.swift`) és a
> `/api/route-lines` végpont megszűnt; a vezetés a böngészőben fut, csak Circuit vonalra (`docs/kliens-vezetes-circuit-plan.md`).
> Ez a dokumentum történeti.

Ág: `route`. Két összefüggő, de külön használható feladat: a „Derékszögű” vonaltípus automatikus vezetése, és a dobozok
rendezése parancsra a szerkesztőből.

## Cél

- A „Derékszögű” vonal nem fut át dobozon, a párhuzamos vonalak egymás mellett mennek, egy doboz saját vonalai a doboznál
  nem keresztezik egymást.
- A vonal logikailag egy vonal marad két objektum között, az MCP is egynek látja. A töréspont csak kiegészítő koordináta.
- A régi hét vonaltípus változatlan.
- A pásztázás, a kijelölés és a húzás sebessége nem romolhat; a húzás indulása sem (`chrome-dragdelay.mjs`).
- A szerveren nem fut JS: az útkereső Swift.

## Rögzített döntések

1. **Töréspont:** `via` pontlista a vonalon, nem önálló objektum.
2. **Új típus:** `ortho` („Derékszögű”); csak ez használ `via`-t.
3. **Csatlakozási pont:** nincs új mező; a vég az első (utolsó) töréspont merőleges vetülete a doboz oldalára.
4. **Útkereső:** saját Swift (ritka derékszögű rács, A\*, sávkiosztás). A libavoid csak tartalék.
5. **Hol fut:** állapot nélküli szervervégpont a szerkesztőnek, `route_lines` eszköz az MCP-nek.
6. **Kézi töréspont a szerkesztőben nincs.** A `via`-t a szerkesztőben csak az útkereső írja.
7. **A vezetés automatikus,** kapcsoló nélkül: doboz vagy vonalvég elengedésekor fut, nem valós időben.
8. **Húzás közben:** a vonal az utolsó töréspontig változatlan, onnan derékszögű törés megy a mozgó végig.
9. **Elengedéskor csak az érintett vonalak** számolódnak újra; a többi a helyén marad akadályként.
10. **Kézi jel:** `route: "manual"` vonalanként. Az MCP állítja be (ha `via`-t ír); a szerkesztőben egy „Automatikus
    vezetés” kapcsoló oldja fel.
11. **Szabad végű vonal** ugyanúgy vezetődik; a szabad pont rögzített vég.
12. **Csomópont** a vonal bármely pontjára beszúrható; két külön vonal keletkezik (a mai `splitWire`).
13. **Szétosztás (közös törzs):** csak látvány, egyforma megjelenésű vonalakra; második kör.
14. **Dobozrendezés:** mindig külön parancs, soha nem automatikus. A meglévő hat elrendezés kerül a szerkesztőbe.

## 1. Adatmodell

`Connection` (`Sources/ThinkRender/DrawingModel.swift`), két új mező:

| Mező | JSON | Tartalom |
|---|---|---|
| `via` | `via` | `[[x, y], …]` lapkoordinátában, a forrástól a cél felé; legfeljebb 64 pont, véges számok. Csak `ortho` típusnál érvényes, máshol beolvasáskor eldobva. |
| `route` | `route` | `"manual"` vagy hiányzik (automatikus). Csak `ortho` típusnál. |

- `ConnectionType` új esete: `ortho`, címkéje „Derékszögű”. A `geometry.js` `lineTypes` listája és a téma `lineScale`
  kulcsai ugyanígy bővülnek.
- Sémaverzió nem változik: a két mező opcionális, a régi lapok érvényesek maradnak.
- `via` nélküli `ortho` vonal érvényes: L vagy Z alakban rajzolódik (lásd 2.).
- A szakaszok nem kötelezően tengelyirányúak az adatban; a rajzoló azt rajzolja, ami a listában van. Az útkereső mindig
  tengelyirányú szakaszokat ad.

## 2. Rajzolás

A két rajzolónak egyeznie kell: `Public/geometry.js` (`route`, `edgeGeometry`) és `Sources/ThinkRender/Rendering.swift`
(`edgeRoute` és a hívója). Útkereső egyikben sincs.

**Végpont `ortho` vonalnál**

- Van `via`: a vég a szomszédos töréspont merőleges vetülete a doboz befoglaló téglalapjának legközelebbi oldalára, majd
  a doboz alakjának szélére húzva (a mai `borderPoint` logikával, tengelyirányú sugárral).
- `at` / `srcAt` / `anchor` megadva: az a hely a vég, a vetítés elmarad.
- Csomópont: a közepe felé, a mai `junctionEnd` szerint.
- Dobozon kívüli szöveg (név, megjegyzés): a mai `clearOfText` érvényes.

**Alak**

- A pontsor: forrásvég, `via` pontok, célvég; `L` parancsok, a sarkok a meglévő `roundedCorners` szerint lekerekítve.
- `via` nélkül: ha a két vég egy tengelyen van, egyenes; különben Z alak a nagyobb távolság tengelye mentén felezve
  (a `sCurve` vezérlőpontjaival megegyező két töréspont).
- Felirat, nyílhegy, animáció, ellenirányú pár eltolása: a tört vonalak (`zigzag`, `lightning`) mai útján megy; a
  felirat a leghosszabb szakasz közepére kerül.

**Ideiglenes alak mozgatás közben (csak a szerkesztőben)**

- Egy vég mozog: a pontsor a mozgó vég felőli utolsó töréspontig változatlan. Onnan egy derékszögű törés megy a végig:
  az utolsó megmaradt szakasz irányára merőlegesen indul, a doboz oldalára merőlegesen érkezik. Ha a mozgó doboz
  ráhúzódik töréspontokra, a dobozba eső pontok a rajzból kimaradnak.
- Mindkét vég együtt mozog (csoport, konténer): a teljes pontsor a mozgással együtt tolódik; ez a mai húzási rétegben
  (`liftShift`) magától teljesül.
- A `via` húzás közben nem íródik. Vonalanként állandó számú művelet.
- Kézi (`route: "manual"`) vonalnál elengedés után is ez az alak marad érvényben, és a tolás (mindkét vég mozgott)
  beíródik a `via`-ba.

Tesztek: `Tests/Fixtures/wires.json` és `Tests/Editor/wires.mjs` bővítése `ortho` esetekkel (a JS és a Swift ugyanazt a
`d`-t adja); Swift oldalon a meglévő vonalrajz-tesztek mellé.

## 3. Útkereső

Új fájl: `Sources/ThinkRender/LineRouting.swift` (tiszta geometria, Vapor nélkül; a ThinkMcp és a ThinkNodes is eléri).

**Bemenet**

- Akadályok: a dobozok téglalapjai (a dobozon kívüli szöveggel együtt), szülő-azonosítóval.
- Vonalak: azonosító, két vég (doboz vagy pont, rögzített hely `at` esetén), vastagság, opcionális kilépő / belépő oldal.
- `fixed`: a nem újraszámolt `ortho` vonalak pontsorai (sávfoglalásként számítanak).
- Beállítások: `margin` (távolság a dobozoktól, alap 16), `spacing` (vonaltávolság, alap 12, vastag vonalnál nő),
  a lap rácsa (ha be van kapcsolva, a sávok rácsra kerülnek).

**Kimenet:** vonalanként `via` lista, és azok a vonalak, amelyeknek nem volt szabad út.

**Lépések**

1. **Rács:** vízszintes és függőleges vonalhelyek a dobozok margóval növelt széleiből, a szomszédos dobozok közti
   csatornák közepéből és a végpontok koordinátáiból. A rács csak ezekből a helyekből áll, mérete a dobozok számától
   függ, nem a lap méretétől.
2. **Oldalválasztás:** végenként a megengedett kilépő oldalak (a másik vég iránya szerint rangsorolva); megadott oldal
   esetén csak az.
3. **Útkeresés:** A\* a rácson, vonalanként. Költség: hossz + törésenként büntetés + már levezetett vonal
   keresztezéséért büntetés + azonos sávban futásért kis büntetés. Sorrend: rövidebb vonalak előbb, azonos bemenetre
   mindig ugyanaz az eredmény.
4. **Sávkiosztás:** az egy csatornában párhuzamosan futó szakaszok `spacing` távolsággal egymás mellé kerülnek; a
   sorrendet a szakaszok két végének iránya adja, hogy a sávváltásnál ne keletkezzen fölös kereszteződés.
5. **Csatlakozási pontok:** egy doboz egy oldalán a vonalak a másik végük helye szerint sorba rendezve, egyenletesen
   elosztva az oldalon (a sarkok lekerekítését kihagyva).
6. **Egyszerűsítés:** egy egyenesbe eső pontok és a nulla hosszú szakaszok törlése.

**Konténer**

- A konténer nem akadály annak a vonalnak, amelynek valamelyik vége a konténerben (vagy annak leszármazottjában) van,
  sem annak, amely magára a konténerre kötődik.
- Minden más vonalnak akadály, a tartalmával együtt egy téglalapként.
- A doboz neve (fölötte) és megjegyzése (alatta) külön akadály (`RouteObstacle.owner`, a szerkesztő is elküldi:
  `routeSnapshot`): a többi vonal kikerüli, a doboz saját vonalai átmehetnek rajta (a rajzoló a szöveg szélénél kezdi).
- Csomópont beszúrásakor (vonalvég egy töréspontos vonalra ejtve) a csomópont az útra kerül, a két fél az eddigi úton
  fut tovább: a töréspontok és a hidak szétosztva (`splitOrthoPath`), az újravezetés egyszer kihagyja őket. MCP-ből
  (`add_junctions` `on_line` hely nélkül) ugyanígy: a csomópont az út közepére kerül (Swift `splitOrthoPath`), és a
  `rerouteOrthoLines` a helyén lévő utat (a `viaAt` a mostani végek közepe) és az ilyen új csomópontot nem vezeti újra.
- A felirat a leghosszabb egyenes darabon áll, ahol a hidak a szakaszt kettévágják (`labelPiece`): a vonalban álló
  felirat kivágása így nem esik kereszteződésre.
- Két, ugyanabban a konténerben lévő doboz vonala a konténeren belül marad, ha ott van szabad út.

**Ha nincs szabad út** (egymásra tolt vagy összeérő dobozok, bezárt cél): a vonal `via` nélkül marad (L / Z alak), és a
válasz megnevezi.

**Érintett vonalak (részleges újraszámolás)**

- A megváltozott dobozokra kötött `ortho` vonalak,
- azok, amelyeknek a tárolt útja a doboz új téglalapján (margóval) átmegy,
- azok, amelyeknek az útja a doboz régi téglalapjának margóval növelt környezetét érintette (hogy a fölösleges
  kerülő megszűnjön).
- A többi automatikus `ortho` vonal `fixed` bemenet. A kézi vonalak mindig `fixed`.

**Tesztek** (`Tests/ThinkNodesTests`): egyetlen akadály kikerülése; párhuzamos vonalak távolsága; egy doboz vonalai a
doboznál nem keresztezik egymást; konténeren belüli és konténerből kilépő vonal; szabad vég; nincs út; azonos bemenet →
azonos kimenet; 300 doboz és 400 vonal futási ideje (cél: 200 ms alatt release buildben).

## 4. Szervervégpont

`POST /api/route-lines/**` (`Sources/ThinkNodes/Server.swift`), a lap szerkesztési jogával.

- Kérés: a dobozok geometriája (azonosító, hely, méret, szülő, alak, kívüli szöveg téglalapja), az `ortho` vonalak
  (végek, vastagság, `via`, `route`), az újraszámolandó vonalak azonosítói, a lap rácsa.
- Válasz: `{"via": {"<vonal>": [[x, y], …]}, "blocked": ["<vonal>", …]}`.
- A lapfájlt nem olvassa és nem írja: a szerkesztő a saját pillanatnyi állapotát küldi, az eredményt ő alkalmazza.
- Korlát: a lap doboz- és vonalkorlátja; azon felül elutasítás.

## 5. Szerkesztő

`Public/editor.js`, `Public/geometry.js`.

- **Típusválasztó:** „Derékszögű” a vonal paneljén és a helyi menüben. Régi típusra váltáskor a `via` és a `route`
  törlődik.
- **Kiváltó események** (mind a művelet végén, egyszer): doboz vagy csoport elengedése, vonalvég elengedése,
  átméretezés vége, doboz létrehozása, törlése, beillesztése, konténerbe kerülés vagy kivétel, típusváltás `ortho`-ra,
  csomópont beszúrása vagy feloldása, dobozrendezés, igazítás.
- **Menet:** a szerkesztő kigyűjti az érintett vonalakat (3. szakasz szabálya), aszinkron kérést küld, és a választ
  csak akkor alkalmazza, ha a küldött geometria azóta nem változott. Ha változott, a válasz eldobva (a következő
  elengedés újra kér). Egyszerre egy kérés fut; az újabb a futót érvényteleníti.
- **Visszavonás:** a `via` változása a kiváltó művelet lépésébe olvad (`editor-history.js`), nem külön lépés.
  Visszavonásnál a tárolt `via` áll vissza, kérés nincs.
- **Közös szerkesztés:** csak a műveletet végző kliens kér; a `via` a szokásos módosításként megy a többiekhez.
- **Hiba vagy kapcsolat nélkül:** a vonal az ideiglenes alakjában marad, a `via` a megmaradt pontokra rövidül.
- **„Automatikus vezetés” kapcsoló** a vonal paneljén, csak `ortho` típusnál: kikapcsolva `route: "manual"`,
  bekapcsolva a jel törlődik és a vonal újraszámolódik.
- **Parancs:** „Vonalak újravezetése” a helyi menüben, a kijelölt vagy az összes `ortho` vonalra; a kézi jelet a
  kijelölt vonalakon feloldja.
- **Csomópont beszúrása:** a mai `splitWire`; a `via` a beszúrás helyén kettéosztódik a két új vonal között, majd
  mindkettő újraszámolódik.
- **Töréspont-fogantyú nincs.** Kijelöléskor a vonal a mai módon emelődik ki.

Teljesítmény: a `via` ugyanabban az egy `<path>`-ban több pont; új DOM-elem nincs. Ellenőrzés a végén:
`chrome-dragdelay.mjs`, `chrome-drag.mjs`, `chrome-pan.mjs`, `chrome-wire-release.mjs` (mérés előtt szólok).

## 6. MCP

`Sources/ThinkMcp`.

- **Vonal típusa:** a `links` `type` mezője elfogadja az `ortho`-t (`create_sheet`, `add_to_sheet`, `edit_sheet`).
- **Automatika:** minden író eszköz után a szerver újraszámolja az érintett automatikus `ortho` vonalakat ugyanazzal
  az útkeresővel, még a mentés előtt. Az `arrange_sheet` után az összeset.
- **Kézi vezérlés:** `edit_sheet` vonalon `via: [[x, y], …]` → a vonal `route: "manual"` lesz. `via: null` vagy
  `route: "auto"` → visszaáll automatikusra és újraszámolódik.
- **`route_lines` eszköz:** `lines` (azonosítók; híján az összes `ortho`), `from_side` / `to_side` vonalanként
  (`top`, `right`, `bottom`, `left`), `margin`, `spacing`, `keep_manual` (alapból a megnevezett kézi vonalakat is
  újraszámolja és feloldja). Visszaadja a vonalankénti töréspontok számát és az elakadt vonalakat. `dry_run` támogatva.
- **Olvasás:** a lap leírásában a vonal egy tétel marad; a `via` csak kérésre (`details`) jelenik meg, a `route`
  csak ha kézi.
- **`check_sheet`:** az `ortho` vonalat a rajzolt útján ellenőrzi (a mai „rajzolt vonalút” ellenőrzés bővítése).
- **Útmutató** (`McpGuide.swift`, `Mcp.swift` leírás): mikor érdemes `ortho`-t választani (folyamatábra, architektúra,
  sok vonal sűrű lapon), és hogy a töréspontokat alapból nem kell megadni.
- **Mermaid:** a `flowchart` átalakítás marad a mai típusokon; `ortho` csak kérésre.

## 7. Dobozrendezés a szerkesztőben

Külön parancs, soha nem fut magától. A motor a meglévő `Outline` (`McpOutline.swift`) és a `Worksheet.arrange`
(`McpStyle.swift`); a ThinkNodes eléri a ThinkMcp modult, ezért a kód a helyén marad.

- **Végpont:** `POST /api/arrange/**`: kérés a dobozok és vonalak geometriája, az elrendezés neve, a rendezendő dobozok
  azonosítói (híján mind); válasz a dobozok új helye és a konténerek új mérete. Állapot nélküli, mint a 4. pont.
- **Motor bővítése:** a `Worksheet.arrange` kap egy `only: Set<String>?` paramétert.
  - Kijelölés: csak a megnevezett dobozok mozdulnak, a befoglaló téglalapjuk bal felső sarka a helyén marad. A többi
    doboz nem mozdul (átfedés lehet; a parancs jelzi).
  - Konténer kijelölve: a gyerekei rendeződnek belülről kifelé, utána a konténer a tartalmához méreteződik; a konténer
    helye (bal felső sarka) nem változik.
  - Zárolt doboz és struktúra-konténer: a mai szabály (nem mozdul, illetve egy darabként mozog).
- **Szerkesztő:** helyi menü „Rendezés” almenü a hat elrendezéssel (Fa lefelé, Fa jobbra, Rács, Sugaras, Játékos,
  Rétegzett), a kijelölésre vagy az egész lapra. Egy visszavonási lépés; utána az `ortho` vonalak újraszámolódnak
  ugyanabban a lépésben.
- **MCP:** az `arrange_sheet` megkapja az opcionális `boxes` (azonosítók) és `inside` (konténer) mezőt.
- **Később:** a `layered` javítása (kereszteződés-csökkentés, a rétegek közti csatorna a vonalak számához méretezve).

## 8. Szétosztás (közös törzs), második kör

- Az egy dobozból induló (vagy egy dobozba érkező), egyforma színű, vastagságú és megjelenésű `ortho` vonalak az
  útkeresőben egy csoportként indulnak: az elágazásig azonos pontokon futnak, onnan válnak szét.
- Logikailag N külön vonal marad; új objektum nincs.
- Az elágazásnál kis pont rajzolódik (a két rajzoló az azonos kezdőszakaszokból ismeri fel).
- Kapcsoló: `route_lines` `bundle` paramétere és a helyi menü „Vonalak összefogása” parancsa a kijelölt dobozra; a
  beállítás a dobozon tárolódik (`bundle: true`), hogy az automatika megtartsa.
- A nyílhegy és a felirat csak a szétválás utáni szakaszra kerülhet.

## Lépések

| # | Tartalom | Kész, ha |
|---|---|---|
| 1 | Modell (`ortho`, `via`, `route`), a két rajzoló, ideiglenes alak húzás közben, típusválasztó | kézzel beírt `via` mindkét rajzolóban egyformán látszik; `wires.mjs` és a Swift tesztek zöldek |
| 2 | Útkereső (`LineRouting.swift`) egységtesztekkel | a 3. szakasz tesztjei zöldek |
| 3 | Végpont, szerkesztő: kiváltó események, visszavonás, „Újravezetés” parancs, „Automatikus vezetés” kapcsoló | próbalap a `projects/test/vonalvezetes` alatt; húzásmérések nem romlottak |
| 4 | MCP: típus, automatika íráskor, `route_lines`, `check_sheet`, útmutató | MCP-ből épített folyamatábra `check_sheet` szerint dobozon átfutó vonal nélkül |
| 5 | Dobozrendezés a szerkesztőben (végpont, `only`, konténer, menü), `arrange_sheet` bővítés | kijelölés és konténer rendezése egy visszavonási lépés |
| 6 | Szétosztás (közös törzs) | egyforma vonalak közös törzsön, elágazási ponttal |

Minden lépés külön commit a `route` ágon, elfogadás után. A `CHANGES.md` és a `README.md` a 3., 4., 5. és 6. lépésnél
bővül; a `docs/node-types.md` „Vonal” része és a `docs/mcp.md` a megfelelő lépésnél.

## Kockázatok

- **Útminőség sűrű lapon:** a sávkiosztás a legnehezebb rész. Ha a saját megoldás nem elég jó, a tartalék a libavoid
  (LGPL, C++ cél a csomagban); az adatmodell és a végpont ettől nem változik.
- **Ugrálás:** a részleges újraszámolás miatt a távoli vonalak nem mozdulnak, de az érintettek útja egy kis mozgatástól
  is átrendeződhet. Enyhítés: a költségfüggvény kis előnyt ad a vonal előző útjának.
- **A két rajzoló eltérése:** a végpont-vetítés és a lekerekítés közös tesztadatból (`wires.json`) ellenőrizve.
- **Kérés közbeni szerkesztés:** a válasz csak változatlan geometriára alkalmazható; különben eldobva.
- **Alakos dobozok** (rombusz, ellipszis): az akadály a befoglaló téglalap, a vég a tényleges szélig húzódik; a
  rombusz sarkainál a vonal a téglalap mentén fut.
