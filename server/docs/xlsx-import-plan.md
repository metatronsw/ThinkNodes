# Excel-munkafüzet (.xlsx) feltöltése és importja – terv és állapot (2026-12-18)

Kérés: xlsx feltöltésekor a szerkesztő kérdezze meg, hogy **szerkeszthető táblázat** legyen-e belőle, vagy **csak feltöltés**.
Szerkeszthető táblázatnál a sikeres átalakítás után az eredeti fájl nem marad meg. Csak feltöltésnél a táblázat is látszik, de csak
nézhető: görgethető és nagyítható, a cellái nem szerkeszthetők.

Előzmény: `docs/EXCEL.md` 7. fejezet (második kör: `.xlsx`, `.ods`, `.xls`).

## 1. Olvasó: `Sources/ThinkTable/TableXLSX.swift`

- A ZIP-et a ThinkCore bontja ki (`TableFiles.workbook`, a webcsomagokéval azonos `WebArchive.extractSafely`: bejegyzésszám,
  kicsomagolt méret ≤ 300 MiB, útvonalak, szimbolikus link), egy ideiglenes mappába, amely a feldolgozás után törlődik.
  A ThinkTable csak a csomag részeit kapja (`part(útvonal) → Data`), így a teszt ZIP nélkül, kézzel írt XML-ből fut.
- Az XML-t esemény alapú `XMLParser` olvassa (Linuxon `FoundationXML`): a nagy munkalap sem épül fába, és az 1000. sornál,
  illetve 50 000 cellánál a feldolgozás leáll (`truncated`).
- Részek: `xl/workbook.xml` (munkalapok sorrendje, rejtett lap, 1904-es dátumrendszer), `xl/_rels/workbook.xml.rels`
  (munkalap → fájl; a `sharedStrings` és a `styles` helye a kapcsolat típusából), `sharedStrings.xml` (a fonetikus `rPh` nélkül),
  `styles.xml` (`numFmts`, `fonts`, `fills`, `borders`, `cellXfs`; a `cellStyleXfs` és a `dxfs` kimarad), `sheetN.xml`.
- Munkalaponként egy `TableDocument` (a látható lapok, a füzetbeli sorrendben). A táblázat neve egy munkalapnál a fájl neve,
  többnél a munkalap neve.

| Mi | Hogyan |
|---|---|
| Érték | `t="s"` megosztott szöveg, `str`, `inlineStr`, `b`, `e` (hibakód), `d` (ISO dátum → sorszám), szám. Az 1904-es füzetben a dátumformátumú szám +1462. |
| Képlet | A motor által ismert képlet `f` lesz (az `_xlfn.` / `_xlws.` előtag lekerül), a megosztott képlet (`t="shared"`) a mestercellából eltolva (`TableFormula.move`). Nem támogatott (ismeretlen függvény, név, más munkalap `!`, külső hivatkozás `[`, tömbállandó `{`, tömbképlet, pontosvessző): a tárolt eredmény marad, a képlet `fx` megjegyzés. A beolvasás végén a motor újraszámol. |
| Stílus | félkövér, dőlt, aláhúzott, áthúzott, betűszín (RGB; a fekete elmarad), kitöltés (tömör, RGB; a fehér elmarad), vízszintes igazítás, keret (EXCEL.md táblázata szerint). Témaszín és indexelt szín nem jön át. |
| Számformátum | beépített azonosító vagy saját kód → `number` (tizedesjegy, ezres csoport), `percent`, `currency` (`[$€-40E]`, idézett „Ft”, `$`, `€`, `£`; elöl vagy hátul), `date` (`yyyy.MM.dd.`, idővel `HH:mm[:ss]`, csak idő), `fraction`, `text`. Az általános, a tudományos és a könyvelési (44) formátum általános marad. |
| Méret | oszlopszélesség: `width × 7 + 5` px; beállított sormagasság (`customHeight`): pont × 4/3 px. |
| Nem jön át | egyesített cellák, feltételes formázás, megjegyzések, képek, diagramok, rejtett sor/oszlop (látszik), rejtett munkalap (kimarad). |

## 2. Szerver

- `TableFiles.convert` (`Sources/ThinkCore/TableFiles.swift`): `xlsx` → munkalaponként egy táblázat.
- `POST /api/table/<lap>?name=<x.xlsx>` + törzs (a fájl nem tárolódik) vagy `?from=<melléklet>`; új: `&all=1` → munkalaponként
  egy `.tntable` („Fájl – Munkalap.tntable”), a válasz a táblázatok listája. `all` nélkül (és újraimportálásnál) az első munkalap.
- Csak nézhető doboz: `GET /api/attachment/<lap>?name=<x.xlsx>&sheets=1` → `{"sheets": [{name, rows, cols}]}`;
  `&table=<n>` → az n. munkalap táblázat-JSON-ja. Az átalakítás a fájl útvonala, módosítási ideje és mérete szerint
  gyorsítótárban marad (8 munkafüzet), legfeljebb 12 MiB-os fájlra.
- Nyugalmi kép, megtekintő-SVG, grafikon: a `WorksheetStore.textContents` az `xlsx` doboz „szövegeként” a munkalap JSON-ját adja,
  a rajzolás a `table` dobozéval közös (`StaticBoxes.swift`). A `CanvasFile.textKey` a munkalappal bővül.
- MCP `read_table`: az `xlsx` dobozt is olvassa (CSV csak a válaszban, letöltési cím nélkül); `write_table` nem írja.

## 3. Típus

`xlsx` (`Public/node-types.json`, `NodeTypes.swift` tartalék): `base: text` (a betöltés, a görgetés, a rács rajzolása a táblázatéval
közös), `file: binary` (a szövegfájl-mentés nem érinti), képességek: `file`, `comment`, `surface`, `elevation`, `size` (nincs
`table` és `fileText`: nincs cellaszerkesztés, szövegszerkesztés). A fájl mezője: `file.sheet` (0-tól; az első munkalapnál hiányzik).
Az `.xlsx` kikerült a `document` kiterjesztései közül; a tallózóból választott vagy MCP-vel feltett `.xlsx` is `xlsx` doboz.

## 4. Szerkesztő

- Feltöltés (ráejtés, beillesztés, feltöltés gomb; `importFiles`), 12 MiB-ig: `askWorkbook` párbeszéd (`table-files.js`).
  - **Szerkeszthető táblázat:** `tablesFromUpload` (`all=1`) → munkalaponként egy `table` doboz egymás alatt. Az xlsx csak a kérés
    törzsében megy át, nem tárolódik.
  - **Csak feltöltés:** a fájl mellékletként tárolódik, a munkalapok listája után munkalaponként egy `xlsx` doboz (13-as betű).
    Ha a fájl nem olvasható munkafüzet, dokumentumdoboz lesz (letölthető).
  - **Mégse:** a fájl kimarad.
- Az `xlsx` doboz a táblázat olvasó nézetével rajzolódik (görgetés, „Tartalom a dobozhoz” nagyítás, betűméret); dupla kattintásra
  a tulajdonságpanel nyílik, cellaszerkesztés nincs.
- Panel „Excel-munkafüzet”: munkalapválasztó (több munkalapnál), betűméret, méret a tartalomhoz, tartalom a dobozhoz,
  „Szerkeszthető táblázat készítése” (a munkafüzetből munkalaponként táblázat a doboz mellé; a munkafüzet és a doboza marad),
  „Grafikon létrehozása”. A helyi menüben és a gyors eszközök között is ott a „Szerkeszthető táblázat készítése”.
- Az új táblázat párbeszéd és a „Tartalom cseréje fájlból…” xlsx-et is fogad (újraimportálásnál az első munkalap).

## 5. Tesztek

- Swift: `Tests/ThinkTableTests/XLSXTests.swift` (értékek, rejtett lap, megosztott és nem támogatott képletek, stílusok,
  számformátumok, 1904-es dátum, korlátok, hivatkozás nélküli cellák).

## 6. Nyitott

- `.ods` és `.xls` import, xlsx-export (EXCEL.md 7. fejezet).
- Egyesített cellák, témaszínek, indexelt színpaletta.
- Munkalapok közötti hivatkozás (táblázatközi hivatkozás, EXCEL.md 9. fejezet): addig rögzített érték.
