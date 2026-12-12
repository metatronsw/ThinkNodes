# Tesztek: sebesség, szükségesség, célzott futtatás – felmérés és javaslat

> **2026-12-12:** a derékszögű (`ortho`) vonaltípus, a szerveroldali útkereső (`LineRouting.swift`) és a
> `/api/route-lines` végpont megszűnt; a vezetés a böngészőben fut, csak Circuit vonalra (`docs/kliens-vezetes-circuit-plan.md`).
> Ez a dokumentum történeti.

Állapot: felmérés (2026-12-11, `route` ág, fejlesztőgép: 4 mag, 8 GB). **Az 1. és a 3. pont (a javasolt sorrend 1–2.
lépése) elkészült** – lásd a végén, „Elkészült”. A 2. pont (modulbontás) és a 4. pont (átfedő tesztek listája)
jóváhagyásra vár.

## Mért állapot

| Mit | Idő | Megjegyzés |
|---|---|---|
| Teljes Swift-készlet, párhuzamosan (336 teszt) | 30–35 mp | így fut a `test.sh` |
| Ugyanez sorosan | 100 mp | ez a tesztek valódi összköltsége |
| A tesztmodul fordítása, ha minden tesztfájl változott (3 szál) | 132 mp | csúcsmemória 1,2 GB |
| Egy forrásfájl módosítása utáni fordítás | 15–60 mp | attól függ, hány modul fordul újra |
| Összes JS-teszt (20 fájl) | ~10 mp | ebből `gestures.mjs` 3,8 mp |

Következtetés: **a futás már gyors, a várakozás nagy része fordítás.** A 336 tesztből 219 fut 0,05 mp alatt, 26 tart
1 mp-nél tovább. A témaválasztás (`test.sh`) csak a futtatott tesztek körét szűkíti, a fordítást nem: a build mindig
az egész tesztmodult és minden forrásmodult ellenőrzi.

## 1. Lassú tesztek (soros idő)

| Teszt | Idő | Ok | Javaslat |
|---|---|---|---|
| `trackTicketSizeIsLimited` | 9,3 mp | a valódi méretkorlátig (`TrackLimits.ticketBytes`) tölti a jegyet | a korlát legyen a `TrackStore` paramétere, a teszt kicsivel fusson |
| `trackHistoryRecordsEveryChangeAndIsNeverTrimmed` | 8,1 mp | 510 módosítás egyenként, lemezre írással | kevesebb lépés (a „nem rövidül” 60 lépéssel is igazolható), vagy memóriában |
| `largeSheetRoutesQuickly` | 9,1 mp | teljesítményteszt debug buildben (300 doboz, 400 vonal) | külön „perf” címke: csak az útkereső módosításakor és `--all`-nál fusson; a mindennapi futásban egy kis lap |
| `checkStaysFastOnLargeSheets` | 2,1 mp | ugyanez | ugyanaz a címke |
| `PreviewThumbnailTests` (7 teszt) | 10,1 mp | fix várakozások (1–1,2 mp) a bélyegkép késleltetésére | a késleltetés legyen állítható a tesztből (pl. 50 ms) |
| `CollaborationTests` várakozásai | ~3 mp | 600–1200 ms-os fix várakozások | ugyanígy állítható időzítés |
| Jelszó-hash | becslés: 5–8 mp | 29 helyen alap (12-es) bcrypt-költség; 49 helyen már `cost: 4` | közös `testHash(_:)` segéd `cost: 4`-gyel |

Ezekkel a soros idő becslésem szerint 100 mp-ről 55–60 mp-re, a párhuzamos futás 30 mp-ről ~15–20 mp-re mehet.
A jelszó-hash tételt nem mértem külön, az becslés.

## 2. Fordítás: a tesztmodul szétbontása

Most egyetlen `ThinkNodesTests` modul van (31 fájl, 11 000 sor), amely a szerver moduljától (`ThinkNodes`) függ. Ezért
ha a `Server.swift` vagy bármelyik modul felülete változik, mind a 31 tesztfájl újrafordul, a rajzoló és az útkereső
tesztjei is, amelyeknek a szerverhez semmi közük.

Javaslat: a tesztmodul bontása a forrásmodulok szerint.

| Új tesztmodul | Függ | Fájlok (mai nevükön) |
|---|---|---|
| `ThinkRenderTests` | ThinkRender | LineRoutingTests, RenderingTests\*, ThemeTests\*, StaticBoxesTests\*, SheetLayoutTests\*, YouTube / TextNote / CanvasMarkdown rajzoló részei |
| `ThinkCoreTests` | ThinkCore | WebFontsTests, PreviewThumbnail (tároló-szintű részek), csomag- és fájlkezelés HTTP nélküli részei |
| `ThinkMcpTests` | ThinkMcp | SheetCheckTests, a McpTests HTTP nélküli tesztjei (vázlat, elrendezés, tokenek) |
| `ThinkNodesTests` | ThinkNodes | minden, ami szervert indít (`withApp`, 65 hely) és a HTTPTestSupport |

\* Ezek ma `ThinkCore` / `ThinkNodes` modult is importálnak; fájlonként ellenőrizni kell, valóban kell-e nekik, vagy
csak megszokásból áll ott az import.

Mit ad: a `Server.swift` módosítása után csak a HTTP-tesztek fordulnak újra; a rajzoló tesztjei nem. Mit nem ad:
a SwiftPM a tesztmodulokat egy közös tesztcsomagba linkeli, tehát a build továbbra is minden tesztmodult ellenőriz –
de a változatlanokat nem fordítja újra. Az alsó modul (ThinkRender) felületének változása továbbra is mindent
újrafordít, mert minden arra épül.

Kiegészítés: a `McpTests.swift` (1 800 sor, 57 mp, 1,2 GB) a legdrágább tesztfájl. Kettébontva (HTTP nélküli tesztek /
HTTP-forgatókönyvek) a két fele párhuzamosan fordul, és a memóriacsúcs is feleződik.

## 3. Célzott futtatás (`test.sh`)

Hiányosságok a mai témaválasztásban:

- **11 tesztfájl egyetlen témához sem tartozik**, csak a „core” (minden) futtatja: AccountTests, FolderFilesTests,
  HomePinTests, LineRoutingTests, McpViewTests, PreviewThumbnailTests, ServerRasterTests, SheetCheckTests,
  SheetLayoutTests, StaticCompressionTests, WebFontsTests. Ha valaki csak a `LineRoutingTests.swift`-et módosítja,
  az minden tesztet lefuttat.
- **30 forrásfájl (19 000 sor) „core”**, köztük a `Server.swift`, a `Model.swift`, a `LineRouting.swift` és a
  `DrawingModel.swift`: bármelyik módosítása minden tesztet futtat.
- **A `text-indent.mjs` JS-teszt soha nem fut** (nincs témája).
- A szűrés tesztnevekből épített reguláris kifejezés: működik, de törékeny.

Javaslat: a témák a modulfüggést kövessék, ne egyenként felsorolt fájlokat.

| Mi változott | Mi fusson |
|---|---|
| `Sources/ThinkNodes/*` (szerverréteg) | csak a HTTP-tesztek |
| `Sources/ThinkMcp/*` | MCP-tesztek |
| `Sources/ThinkCore/*` | Core- és HTTP-tesztek |
| `Sources/ThinkRender/*` | minden (erre épül minden), de előbb a Render-tesztek, hogy a hiba hamar látsszon |
| `ThinkTable`, `ThinkHighlight`, `ThinkTrack` | a saját tesztjük + ami használja |
| csak egy tesztfájl | csak az a fájl |
| `Public/*.js` | a JS-tesztek témák szerint, mint ma |

Új téma: `routing` (LineRouting.swift, OrthoLine.swift, RouteRoutes.swift → LineRoutingTests, `wires.mjs`).
A tesztek Swift Testing címkét kapnak (`.tags(.http)`, `.tags(.perf)`, …), a `test.sh` címkére szűr – ez a 2. pont
modulbontásával együtt a legtisztább, de anélkül is megtehető.

## 4. Szükséges-e minden teszt

Gépi ellenőrzéssel:

- Ellenőrzés nélküli „teszt” egy van: `writeRoutingDemoSheet` – ez próbalap-generátor, nem teszt (csak kérésre fut).
  Jobb helye egy szkript vagy a szerver egy rejtett parancsa volna.
- Feltételes teszt három (eszköz megléte: képkészítő); ezek rendben vannak.
- Kikapcsolt, üres vagy azonos nevű teszt nincs.
- A két teljesítményteszt (lásd 1.) debug buildben nem mond megbízhatót az éles sebességről; a helyük a mérőkészlet.

Amit **nem** csináltam meg: a 336 teszt egyenkénti átolvasása abból a szempontból, hogy melyik fed át egy másikkal.
Gyanús terület, ahol érdemes: a nagy forgatókönyv-tesztek (`worksheetRoundTrip`, a három MCP-forgatókönyv) sok mindent
ellenőriznek, amit kisebb, célzott tesztek is – itt lehetne ritkítani, de ez tesztenkénti döntés, és törléshez
engedély kell. Javasolt menet: fájlonként listát adok a törlésre / összevonásra jelöltekről, indoklással.

## Elkészült (2026-12-11)

Mért eredmény: a teljes készlet párhuzamosan 30–35 mp helyett **21 mp**, sorosan 100 mp helyett **61 mp** (336 teszt,
mind átment).

- Napló: a `TrackStore` méretkorlátja állítható (`ticketBytes`), a teszt 60 KB-os korláttal fut; a „nem rövidül” teszt
  510 helyett 150 lépés.
- Teljesítménytesztek (`largeSheetRoutesQuickly`, `checkStaysFastOnLargeSheets`): alapból kis lapon futnak; teljes
  méretben csak `THINKNODES_PERF_TESTS=1` mellett, amit a `test.sh --all` és a `routing` / `mcp` téma állít be.
- Jelszó-hash: a tesztek mind a 29 helyen `cost: 4`-gyel hashelnek.
- **Kimaradt:** a bélyegkép- és a közös szerkesztés tesztek fix várakozásai. Ezek nem processzoridőt fogyasztanak, így
  a párhuzamos futást alig lassítják; a kiváltásukhoz az éles időzítési logikához kellene nyúlni (a bélyegkép elavulása
  másodperc pontosságú fájlidőkből dől el), ami nagyobb kockázat, mint amekkora a nyereség.
- `test.sh`: mind a 11 kimaradt tesztfájl témát kapott; új `routing` téma; a `text-indent.mjs` a `markdown` és az
  `editor` témában fut; több forrásfájl saját témát kapott a „minden” helyett (FolderFiles, ServerRaster, WebScripts,
  WebUpdate, StaticBoxes, PreviewRaster, WebFonts, LineRouting, OrthoLine, RouteRoutes); egyetlen tesztfájl módosítása
  csak azt a fájlt futtatja.

## Javasolt sorrend

1. Lassú tesztek (1. pont): kis, kockázatmentes változtatások, azonnali nyereség.
2. `test.sh` témák pótlása (3. pont, a modulbontás nélkül is): hiányzó fájlok, `routing` téma, `text-indent.mjs`.
3. Tesztmodul bontása (2. pont): a legnagyobb nyereség fordításban, de a legnagyobb átalakítás is (egyszeri teljes
   újrafordítás, importok rendbetétele).
4. Átfedő tesztek listája fájlonként (4. pont), döntésre.
