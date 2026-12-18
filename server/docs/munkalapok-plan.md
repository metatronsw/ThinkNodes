# Munkafüzet munkalapokkal (`.table`) – terv (2026-12-18)

Cél: egy táblázatdoboz több munkalapot tartalmazhat, a doboz alján fülekkel váltható (Excel, Numbers mintájára).
Ezzel a munkalapok közötti képletek megmaradnak, az xlsx import / export 1:1, és megszűnik a „munkalaponként külön doboz” kényszer.
Előzmény: `docs/EXCEL.md` (táblázat), `docs/xlsx-import-plan.md` (xlsx-olvasó, csak nézhető `xlsx` doboz).

## 0. Döntések (2026-12-18)

1. **Új formátum, új kiterjesztés: `.table`.** A régi `.tntable` nem támogatott: nincs olvasó, nincs átalakító.
   Következmény: a meglévő `.tntable` dobozok (helyben ~60 fájl a `projects` alatt, az éles szerveren is lehetnek) nem lesznek
   olvashatók – ez elfogadott. A tesztadat-generátorok (`tools/demo/*.py`, `Tests/Perf/make-*.py`, `make-data.mjs`) az új formátumot írják.
2. **Fülsor a doboz alján;** ha csak egy munkalap van, nem jelenik meg.
3. **A doboz mérete közös** (nem munkalaponként változik). Az ebből adódó kérdések: 5. fejezet.
4. **Importnál választható a szétszedés:** egy doboz fülekkel (alapértelmezés), vagy munkalaponként külön doboz (külön `.table` fájlok,
   mindegyikben egy munkalap).

## 1. Fájlformátum (`.table`, JSON)

```json
{
  "format": "thinknodes-table", "version": 2, "id": "tbl-…", "name": "Költségvetés",
  "styles": [{}, {"b": 1}],
  "sheets": [
    {"id": "sh-1a2b", "name": "Munka1", "size": {"rows": 10, "cols": 5},
     "cols": {"A": {"w": 120}}, "rows": {"1": {"h": 30}}, "header": {"rows": 1}, "grid": true,
     "cells": {"A1": {"v": "Név", "s": 1}, "B2": {"f": "Munka2!A1*2", "v": 84}}}
  ]
}
```

- A `styles` a munkafüzeté (közös, mint az xlsx-ben); a cellák `s` indexe erre mutat.
- Munkalaponként: azonosító (`id`, a dobozok és grafikonok erre hivatkoznak, átnevezés és sorrendcsere után is érvényes), név
  (egyedi, kis- és nagybetű nélkül; tiltott: `! ' [ ] : * ? / \`, legfeljebb 31 karakter, mint az Excelben), méret, oszlop- és
  sorméretek, fejléc, alaprács, cellák – a mostani `TableDocument` mezői.
- Korlátok: munkalaponként 1000 sor × 100 oszlop (mint most), legfeljebb 50 munkalap, összesen 200 000 cella,
  a fájl legfeljebb 10 MiB.
- A `name` a munkafüzet neve (a táblázatközi hivatkozáshoz, EXCEL.md 9. fejezet).

## 2. Képletek és motor (Swift és JS, azonos viselkedéssel)

- Hivatkozás másik munkalapra: `Munka2!A1`, `'Bevétel 2024'!A1:B5`, `Munka2!B:B`. A lexer a `'…'!` és a `Név!` előtagot már
  ismeri (`FormulaRef.table`); ez munkafüzeten belül munkalapnévként oldódik fel. A munkafüzeten kívüli hivatkozás (9. fejezet) külön.
- Újraszámolás munkafüzet-szinten: a függőségi gráf kulcsa (munkalap, cella); körhivatkozás munkalapokon át is `#CIRC!`.
- Munkalap átnevezése átírja a rá mutató hivatkozásokat (mint az Excel); törlésnél ezek `#REF!`-re váltanak (visszavonható).
- Sor / oszlop beszúrása és törlése a többi munkalap rá mutató hivatkozásait is eltolja (`TableFormula.shift` munkalap-szűrővel).
- Közös tesztesetek (`Tests/TableFixtures`): munkalapközi hivatkozás, átnevezés, törlés, kör, eltolás – mindkét motorban.

## 3. Szerkesztő

- **Fülsor** a doboz alján, a rács alatt, a dobozon belül (a rács területe ennyivel kisebb); egy munkalapnál nincs.
  - Kattintás: munkalapváltás. A választott munkalap a dobozon tárolódik (`file.sheet` = munkalap-azonosító), így mindenki ugyanazt
    látja, és a nyugalmi kép is azt mutatja. Csak olvasható nézetben a váltás helyi (nem mentődik).
  - `+` gomb: új munkalap (Munka2, Munka3 …). Dupla kattintás: átnevezés. Helyi menü: átnevezés, másolat, törlés, mozgatás balra / jobbra.
    Később: húzással sorrend.
  - Sok fülnél a fülsor vízszintesen görgethető, a végén nyilak.
- **Cellaszerkesztés** az aktív munkalapon; kijelölés, vágólap, visszavonás munkalaponként, a munkalapműveletek (új, törlés,
  átnevezés, sorrend) is visszavonhatók.
- Képlet írásakor másik fülre kattintva a hivatkozás `Munka2!A1` alakban kerül a képletbe (Excel-szerűen) – második lépés.
- Görgetés: munkalaponként külön megjegyezve (a dobozon, mint most a `scroll`).
- A csak nézhető `xlsx` doboz ugyanezt a fülsort kapja (a panel mostani munkalapválasztója helyett); ott nincs `+`, átnevezés, törlés.

## 4. Import és export

- **xlsx import**, feltöltéskor a kérdés (`askWorkbook`) három választással:
  1. Szerkeszthető táblázat – egy doboz, fülekkel (alapértelmezés). A munkalapközi képletek megmaradnak.
  2. Szerkeszthető táblázat – munkalaponként külön doboz. A munkalapközi képletek rögzített értékként (`fx`) jönnek.
  3. Csak feltöltés (nézhető, fülekkel).
  Az új táblázat párbeszédnél és a meglévő „Szerkeszthető táblázat készítése” gombnál ugyanez a választás.
- **CSV / TSV import:** egymunkalapos munkafüzet.
- **Tartalom cseréje fájlból:** az aktív munkalapé (CSV vagy egy xlsx munkalap), vagy a teljes munkafüzeté (xlsx: munkalapok név
  szerint párosítva, az új munkalapok hozzáadva) – választható.
- **Export:** xlsx (a teljes munkafüzet: munkalapok, képletek, stílusok, oszlopszélesség) – `TableExportXLSX`; CSV: az aktív munkalap.
- A beillesztett táblázat (TSV / HTML) új, egymunkalapos munkafüzet, vagy szerkesztés közben az aktív munkalapra kerül (mint most).

## 5. Közös dobozméret – kérdések és javaslatok

| Kérdés | Javaslat |
|---|---|
| „Méret a tartalomhoz” gomb | Az aktív munkalap rácsához igazít (a fülsorral együtt). |
| Automatikus igazítás kijelöléskor (`followGrid`) | Munkalapváltáskor nem méretez át: a doboz mérete csak a felhasználó kérésére változik. |
| „Tartalom a dobozhoz” (arányos nagyítás) | Az aktív munkalap a dobozra nagyítva; munkalaponként más nagyítás adódhat (a fülsor nem nagyít). |
| Kisebb munkalap nagy dobozban | Üres terület marad a rács mellett (mint most egy kis táblázatnál). |
| Nagyobb munkalap kis dobozban | Görgethető (mint most). |
| Új dobozméret importkor | A legnagyobb munkalaphoz (a mostani 760 × 520 korláttal). |

## 6. Érintett részek

- **Swift `ThinkTable`:** munkafüzet-modell (`TableDocument` helyett / mellett munkalap-szerkezet), `TableEngine` munkafüzet-szintű
  újraszámolás, `TableFormula` munkalap-hivatkozás átírása, `TableCSV` (munkalaponként), `TableHTML`, `TableMerge`, `TableXLSX`
  (egy munkafüzetbe), új `TableExportXLSX`.
- **ThinkCore:** `TableFiles` (`.table` felismerés, mentéskori ellenőrzés és újraszámolás, import végpont `split=1`, export `format=xlsx`).
- **ThinkRender:** `StaticBoxes` (az aktív munkalap és a fülsor a nyugalmi képen), `NodeTypes` (`table`: `.table` kiterjesztés).
- **ThinkMcp:** `read_table` / `write_table` `sheet` paraméter, munkalap-műveletek (új, átnevezés, törlés) – a hozzájuk tartozó
  `/` parancsokkal (`commands.js`, AGENTS.md); `McpGuide`.
- **JS `Public/table/`:** dokumentum, motor, formula, szerkesztővezérlő (munkalapváltás, munkalapműveletek, visszavonás), nézet
  (fülsor), fájlműveletek, párbeszédek.
- **Szerkesztő (`editor.js`):** fülsor kirajzolása és eseményei, aktív munkalap, görgetés munkalaponként, a résztvevők cellajelölése
  munkalap szerint, panel, helyi menü (legfeljebb 6 gomb soronként).
- **Grafikon:** a bekötött táblázat munkalapja (`chart` dobozon `sheet`; alapból a táblázat aktív munkalapja a bekötéskor).
- **Tesztek, adatok:** közös tesztesetek, Swift- és JS-tesztek, tesztadat-generátorok, `projects/test/munkalapok` próbalap.

## 7. Ütemezés (fázisonként commit, teszt)

1. **Modell és motor:** `.table` formátum Swiftben és JS-ben, munkalapközi hivatkozás, munkafüzet-szintű újraszámolás, átnevezés /
   törlés / eltolás, közös tesztesetek. A `.tntable` kód kikerül, a generátorok az új formátumot írják.
2. **Szerkesztő:** fülsor (egy munkalapnál rejtve), váltás, munkalapműveletek, visszavonás, görgetés munkalaponként, közös méret szabályai.
3. **Nyugalmi kép, grafikon, MCP, parancsok.**
4. **Import:** xlsx egy dobozba / külön dobozokba / csak nézhető fülekkel; CSV; tartalom cseréje.
5. **Export:** xlsx (teljes munkafüzet), CSV (aktív munkalap); oda-vissza teszt (export → import → ugyanaz).

## 8. Eldöntve (2026-12-18)

- A korlátok: 50 munkalap, összesen 200 000 cella, a fájl legfeljebb 10 MiB.
- Az aktív munkalap közös: a dobozon tárolódik, mindenki ugyanazt látja (csak olvasható nézetben a váltás helyi).
- Átalakító nincs: a meglévő `.tntable` fájlok (helyben és az éles szerveren is) elvesznek.
- A többi javaslat (5. fejezet táblázata, import három választással, fülsor viselkedése) elfogadva.
- Sorrend: az xlsx-import (`docs/xlsx-import-plan.md`) beolvasztása után kezdődik.

## 9. Állapot

- **1–3. fázis kész (2026-12-18, `munkalapok` ág):**
  - modell és motor mindkét nyelven, közös tesztesetek (`Tests/TableFixtures/workbook.json`, `rewrite.json`);
  - munkalap-műveletek: JS `Public/table/table-workbook.js`, Swift `Sources/ThinkTable/TableSheets.swift`; a munkafüzet-szintű
    visszavonás a `TableEditor`-ban;
  - fülsor a szerkesztőben (váltás, `+`, átnevezés dupla kattintással, helyi menü: átnevezés, másolat, balra, jobbra, új, törlés);
  - „Új munkalap” a cellás menüben és a doboz menüjében (egy munkalapnál nincs fülsor);
  - görgetés munkalaponként (helyben megjegyezve, nem a dobozon);
  - a nyugalmi képen a fülsor (`StaticBoxes.swift sheetTabsSVG`);
  - a grafikon saját munkalapja (`chart.sheet`; a bekötéskor a táblázat mutatott munkalapja, panelen választható);
  - MCP: `table_sheets` (add, rename, duplicate, delete, move, show), `add_chart` `sheet`; `/táblázatlap` parancs;
  - a csak nézhető xlsx doboz is fülsort kapott (a panel munkalapválasztója kikerült).
- **4–5. fázis kész (2026-12-18):**
  - xlsx feltöltés / konvertálás / lapról beemelés: egy doboz fülekkel, külön dobozok munkalaponként vagy (feltöltéskor)
    csak nézhető doboz (`askWorkbook`);
  - tartalom cseréje fájlból: a mutatott munkalap vagy a teljes munkafüzet (`scope=book`: a munkalapok név szerint
    párosítva, `TableMerge`-dzsel; az újak a végére kerülnek; `TableFiles.reimportWorkbook`);
  - xlsx export: `Sources/ThinkTable/TableExportXLSX.swift` (munkalapok, képletek értékkel, `_xlfn.` előtag, stílusok,
    számformátum, szélesség, magasság, rács), tömörítetlen ZIP-ben (`Sources/ThinkCore/StoredZip.swift`, az MCP
    weboldal-ZIP-je is ezt használja); `GET /api/table-export/…&format=xlsx`, a panelen letöltés gomb, MCP `read_table`
    `format: "xlsx"` (egyszer használható cím);
  - oda-vissza teszt: `XLSXTests.xlsxExportRoundTrip`, `TableImportTests.workbookExportsAsReadableXLSX`.
- **Eltérés a tervtől:**
  - Illesztett („Tartalom a dobozhoz”) táblázatnál a fülsor a táblával együtt nagyítódik: a doboz = (tábla + fülsor) × nagyítás.
    Így a nagyítás, az arányzár és a nyugalmi kép számítása változatlan maradhatott.
  - A „/munkalap” parancs a vászon lapja maradt. A táblázat lapjai: `/táblázatlap új | másolat | törlés | balra | jobbra | átnevezés`.
- **Hátra van:**
  - az export valódi Excelben / Numbersben megnyitva (kézi ellenőrzés);
  - képlet írásakor fülre kattintva hivatkozás;
  - fülsor húzással rendezése;
  - nyilak sok fülnél (most kerékkel görgethető);
  - a résztvevők cellajelölése munkalap szerint;
  - `projects/test/munkalapok` próbalap.
