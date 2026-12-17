# Parancsok a szerkesztő keresőjében

A szerkesztő keresője (Enter) `/` jellel kezdve parancsot vár. Cél: amit az AI az MCP-n át megtehet, és az embernek
is értelmes, az a szerkesztőben is kiadható legyen billentyűzetről, magyar névvel; és ide kerüljenek a helyi menük
(vászon, doboz, vonal) és a gyors eszközök műveletei is, értékkel együtt (`/betűméret 20`).

## Kezelés

- A lista első sora mindig kijelölt; a fel / le nyíl lépteti; az **Enter** a kijelölt sort futtatja (`/vo` + Enter = `/vonalak`).
- A **szürke szöveg** a kijelölt sor hiányzó vége; a → a sor végén beírja.
- A **Tab** a következő elágazásig egészít ki a parancsszavak fájában: `/vo` → `/vonal` (itt válik el a vonalak,
  vonaltípus, vonalméret, vonalstílus), `/na` → `/nagy`; egyetlen lehetőségnél a teljes szóig (parancsszó után
  szóközzel). Ha nincs mit hozzátenni, nem ír semmit. Nyilakkal választott sornál a Tab a sor szövegét írja be.
- Ékezet nélkül is beírható (`/ut` = `/út`); ékezetes betűvel csak az ékezetesen egyezők jönnek (`/ö` → `/összeköt`,
  az `/origó` nem).
- **Érték a parancs után**: szó a listából, szám, szöveg vagy szín (palettanév, sorszám, `#rrggbb`). A szót váró
  parancs (*kötelező*) puszta során az Enter kiegészít, és a lehetőségek listája nyílik. Hibás értéknél a sor
  narancssárgán írja, mi lehet, és az Enter csak figyelmeztet.
- Módosító parancs egy visszavonási lépés; olvasóként és kapcsolat nélkül nem fut.
- A megjelenés parancsai a kijelölt objektumokon dolgoznak; a vonalas parancsok (vonaltípus, vonalméret,
  vonalstílus, nyíl, újravezetés) kijelölt vonal híján a kijelölt dobozok vonalain.

## Megoldás

- `Public/commands.js`: a parancsok leírása (`commands`), az értelmezés (`parseCommand`), a sorok (`commandRows`), a
  szürke vég (`commandGhost`), a Tab (`completeCommand`), és az állapot nélküli számítások (vonalgráf – a
  `LineGraph.swift` párja –, ismétlődő és magányos dobozok, középre tolás).
- A „fa” a parancsnevek közös előtagja: a beírt szóval kezdődő parancsok közös eleje a következő elágazás. Negyven
  szónál a lineáris szűrés mikroszekundumos, külön fa-adatszerkezet nem kell.
- `Public/editor.js` `runCommand`: a végrehajtás a meglévő függvényekkel (arrangeLayout, arrangeBoxes, rerouteWires,
  addNode, deleteSelection, startNameEdit …), így a parancs pontosan azt teszi, amit a megfelelő gomb.
- `/api/inspect` (Server.swift, `SheetInspection` a McpCheck.swift-ben): az `/ellenőrzés` (check_sheet jelentése) és
  a `/vázlat` (a lap szöveges vázlata) a lap pillanatnyi állapotából, mint a rendezés (`/api/arrange`).

## Szabály: MCP-eszköz → parancs

Minden MCP-eszköz, amely az ember számára is értelmesen használható, parancs is (a parancs `mcp` mezője nevezi meg).
Amelyik nem, az a `mcpSkipped` listába kerül az indokával. A `Tests/Editor/commands.mjs` a `Mcp.swift`
eszközlistájából ellenőrzi, hogy minden eszköz az egyikben szerepel (és csak létező eszköz szerepel); a `test.sh` a
`Mcp.swift` változásakor ezt is futtatja. Az MCP-eszközök neve és leírása angol (az AI így használja a
legbiztosabban); a felhasználóval az AI a felhasználó nyelvén beszél.

## A parancsok

| Parancs | Érték | Mit csinál | MCP |
|---|---|---|---|
| `/vonalak` | ki · be · köztük | A kijelölt dobozok vonalainak kijelölése | find_lines |
| `/vonaltípus` | kötelező: egyenes · s-forma · íves · kötél · villám · … · circuit | A kijelölt vonalak típusa | edit_sheet |
| `/vonalméret` | kötelező: vékony · közepes · vastag · ‹1–3› | A kijelölt vonalak vastagsága (1–3) | edit_sheet |
| `/vonalstílus` | kötelező: sima · szaggatott · pontozott | A kijelölt vonalak megjelenése | edit_sheet |
| `/út` | iránytalan | A legrövidebb út két kijelölt doboz között (dobozok és vonalak) | find_path |
| `/magányos` | – | A vonal nélküli dobozok kijelölése | check_sheet |
| `/ismétlődők` | ‹szöveg, amit tartalmazzon› | Az azonos szövegű és nevű dobozok kijelölése (szűrhető szöveggel) | read_sheet |
| `/ellenőrzés` | – | A lap ellenőrzése (átfedés, vonal dobozon át, kilógó szöveg …): a hibás elemek kijelölése | check_sheet |
| `/összeskijelölése` | kötelező: vonal · doboz · csomópont · konténer · táblázat · kép · web · kód · szövegfájl · grafikon · hang · dokumentum · link · kiemelt | A lap összes adott fajtájú objektumának kijelölése (az összecsukott konténer rejtett tartalma nélkül) | find_objects |
| `/összeköt` | circuit · egyenes · ív | A két kijelölt doboz összekötése (alapból Circuit vonallal) | connect_boxes |
| `/középre` | – | Az egész kompozíció a vászon közepére (a dobozok egymáshoz képest nem mozdulnak) |  |
| `/doboz` | ‹szöveg› | Új doboz a nézet közepén (a megadott szöveggel) | add_to_sheet |
| `/név` | ‹új szöveg› | A kijelölt doboz szövege (vonalnál a címkéje); szöveg nélkül szerkesztés a vásznon | edit_sheet |
| `/törlés` | – | A kijelölt objektumok törlése | edit_sheet |
| `/rendezés` | kötelező: lefelé · jobbra · rács · sugaras · laza · rétegzett | Dobozok rendezése: több kijelölt dobozzal csak azok, kijelölt konténerrel a tartalma, egyébként az egész lap | arrange_sheet |
| `/törzs` | be · ki · alap (szó nélkül vált) | Közös törzs: a kijelölt vonalak saját kapcsolója (`alap`: a doboz szerint), csak dobozzal kijelölve a doboz egyforma vonalai | bundle_lines (bundle, line_bundle) |
| `/igazítás` | kötelező: bal · jobb · fent · lent · függőleges · vízszintes | A kijelölt dobozok igazítása oszlopba vagy sorba | edit_sheet |
| `/elosztás` | kötelező: vízszintes · függőleges | Legalább három kijelölt doboz egyenlő közökkel | edit_sheet |
| `/újravezetés` | – | A Circuit vonalak újravezetése (a kijelöltek, vagy az egész lapé) | – (a szerkesztő vezet) |
| `/leválasztás` | kötelező: kezdőpont · végpont | A kijelölt vonal végének leválasztása a dobozról |  |
| `/forma` | kötelező: lekerekített · letört sarkú · levágott sarkú · téglalap · kapszula · csak bal oldalt kerek · … | A kijelölt dobozok formája | edit_sheet |
| `/szín` | kötelező: ‹palettaszín neve› · ‹paletta neve, sorszáma vagy #rrggbb› | A kijelölt dobozok háttérszíne (Keret nélkül: a szöveg színe), vonalaké a színe | edit_sheet |
| `/szövegszín` | kötelező: auto · ‹palettaszín neve› · ‹paletta neve, sorszáma vagy #rrggbb› | A kijelölt dobozok betűszíne (magától a dobozhoz illő) | edit_sheet |
| `/betűméret` | kötelező: auto · ‹10–10000› | A kijelölt dobozok betűmérete | edit_sheet |
| `/nagybetűs` | be · ki | NAGYBETŰS szöveg a kijelölt dobozokon (be / ki; szó nélkül vált) | edit_sheet |
| `/kiemelés` | be · ki | A kijelölt dobozok kiemelése (be / ki; szó nélkül vált) | edit_sheet |
| `/keretvastagság` | kötelező: alap · ‹0,5–32› | A kijelölt képek és előnézetes dobozok keretének vastagsága | edit_sheet |
| `/fájlnév` | be · ki | A fájlnév a kijelölt fájldobozok fölött (be / ki; szó nélkül vált) | edit_sheet |
| `/animáció` | kötelező: nincs · pulzálás · villogás · ringatózás · ugrálás | A kijelölt dobozok animációja | edit_sheet |
| `/nyíl` | kötelező: vége · eleje · mindkettő · nincs | A kijelölt vonalak nyilai | edit_sheet |
| `/nagyítás` | kötelező: illesztés · ‹százalék, pl. 100› | A nézet nagyítása százalékban, vagy a teljes kompozíció |  |
| `/origó` | – | A nézet a vászon közepére (Középre állítás; a dobozok nem mozdulnak) |  |
| `/ping` | – | Jelzés a többieknek: a kijelölt objektumon, vagy a nézet közepén |  |
| `/szerkesztés` | – | A kijelölt objektum tulajdonságai |  |
| `/tulajdonságok` | – | A kijelölt objektum adatai, címkéi, linkje, hivatkozásai |  |
| `/munkalap` | ‹név› | Új munkalap ebben a mappában (a megadott névvel) | create_sheet |
| `/mappa` | ‹név› | Új mappa ebben a mappában (a megadott névvel) | create_folder |
| `/táblázat` | – | Új táblázat a nézet közepén |  |
| `/cellák` | – | A kijelölt táblázat celláinak szerkesztése | write_table |
| `/grafikon` | oszlop · vonal · kör · pont | Grafikon a kijelölt táblázatból | add_chart |
| `/konténer` | séma | Doboz-konténer a kijelölt .json / .yaml fájlból | add_structure |
| `/link` | kötelező: másolás · hozzáadás | A kijelölt doboz linkje |  |
| `/újfájl` | – | Új szöveges fájl a projekt egy mappájába, a doboza a vászonra | add_file |
| `/fájlok` | – | A mappa lapon még nem szereplő fájljai a vászonra | place_file |
| `/vázlat` | – | A lap szöveges vázlata a vágólapra (dobozok, vonalak, konténerek) | export_sheet |
| `/letöltés` | – | A lap letöltése csomagként (.zip) | export_sheet |

| MCP-eszköz | Miért nincs parancsa |
|---|---|
| `browse` | a lapok és mappák között a lapok térképe és a fejléc navigál |
| `view_sheet` | a lap képe az AI-nak készül; az ember magát a lapot látja |
| `move_sheet` | lap áthelyezése: a lapok térképén húzással |
| `upload_zip` | ZIP feltöltése: behúzással a vászonra |
| `write_web` | weboldal írása az AI-nak; az ember a .web doboz frissítésével cseréli |
| `place_web` | .web doboz: ZIP behúzásával jön létre |
| `render_web` | a weboldal képe az AI-nak készül |
| `read_web` | a weboldal szövege az AI-nak készül |
| `set_public` | a doboz Tulajdonságok paneljén (Publikus) |
| `read_table` | a táblázat a vásznon olvasható |
| `manage_file` | fájlkezelés (lomtár, visszaállítás) a lapok térképén |
| `move_folder` | mappa áthelyezése: a lapok térképén |
| `rename_sheet` | átnevezés: a lapok térképén |
| `delete_sheet` | törlés megerősítéssel: a lapok térképén |
| `rename_folder` | átnevezés: a lapok térképén |
| `delete_folder` | törlés megerősítéssel: a lapok térképén |
| `import_sheet` | csomag behúzása a lapok térképére |
| `guide` | az AI útmutatója |
| `read_messages` | a Log és a Chat panelen olvasható |
| `post_message` | a Log és a Chat panelen írható |
| `tasks` | az AI feladatlistája |

## Nyitott kérdések

- `/publikus` (set_public): most a Tulajdonságok panel Publikus kapcsolója; kell-e parancs is (TODO.md).
- `/ugrás <lap>`: lap megnyitása név szerint, kiegészítéssel (a browse párja) – ehhez a lapok listája kellene a
  szerkesztőben.
