# Táblázat doboz (`table`) – terv

Új vászonobjektum-típus: kis, élő táblázat a vásznon. Alapműveleteket (`+ - * /`) és összegzést (SUM) számol,
a cellák formázhatók, és táblázatfájlok importálhatók belőle. Szerkesztéskor azonnal újraszámol.
A típusrendszer szabályai: `docs/node-types.md`. **Állapot: az első kör elkészült (lásd 11. fejezet), a második és harmadik kör hátravan.**

## 0. Döntések (2026-11-24)

1. **A számított értéket a szerver is kiszámolja**, nem csak a böngésző. Ez később fontos lesz: a táblázatok egymásra
   hivatkoznak majd, és a szerver adja a megtekintő, az export és az előnézeti kép értékeit.
2. **Jól elkülönített kód Swiftben és JavaScriptben is.** A táblázat saját modulokba kerül, nem az `editor.js`-be
   vagy a `Rendering.swift`-be (lásd 2. fejezet). Így később könnyen szerkeszthető.
3. **Minden táblázat külön doboz.** Az első változat egyszerű: a képletek csak a saját táblázatukra hivatkoznak.
   A táblázatok közötti hivatkozást a kód már most előkészíti (lásd 9. fejezet), és később a vonallal összekötött táblázatok
   hivatkozhatnak egymásra.
4. **Több munkalapos fájl:** munkalaponként külön `table` doboz.
5. **Ütemezés:** az első körben csak `.csv` / `.tsv` import. Az `.xlsx`, `.xls`, `.ods` a második körben jön.
6. **Csak önálló táblázat; fájllal letöltés és újraimportálás** (2026-11-24, végleges; felülírja a „rákérdezés feltöltéskor”,
   a „forrásfájl figyelése” és a „dokumentumhoz linkelt táblázat” változatot):
   - **A `.csv` önálló szöveges dokumentum.** Feltöltéskor nincs rákérdezés és nincs automatikus import.
   - **A táblázat mindig önálló** (`.table` munkafüzet, munkalapokkal: `docs/munkalapok-plan.md`): saját adat, képletek, formázás. Fájlból (CSV, TSV; később xls) importtal készül,
     utána nincs kapcsolata a fájllal. **Linkelés nincs**, mert a CSV (és a visszaírt xls) nem lehet teljes értékű:
     a formázás, a képletek, az Excel saját funkciói elvesznének, és két szerkesztő írna egy fájlba.
   - **Kifelé:** letöltés (CSV most, xlsx/xls a második körben). **Befelé:** új táblázat fájlból, vagy **„Tartalom cseréje fájlból…”**
     egy meglévő táblázatba, kérdéssel:
     - **Részleges** = teljes adatcsere, a formázás marad: minden érték és képlet az új fájlé; ami ott üres, itt is üres lesz,
       régi érték nem marad; a cellák stílusa, oszlopszélesség, sormagasság, fejléc, rács a régi. Új (eddig formázatlan)
       cellán az importban felismert stílus (pl. Ft, %) érvényes. Az új méreten kívüli cellák elmaradnak.
     - **Teljes** = adat és formázás is az új fájlé.
     - Mindkettőnél a doboz, a helye, a táblázat azonosítója és neve marad (a későbbi táblázatközi hivatkozások miatt).
     - Xls-importnál (második kör) ugyanígy.
   - **Szerkesztés a vásznon:** dupla kattintás a táblázatra (Alt+dupla kattintás: tulajdonságpanel).
7. **Számformátumok már az első körben** (tizedesjegyek, ezreselválasztó, pénznem, százalék, dátum; 3. fejezet).
8. **Táblázatközi hivatkozás:** csak vonallal összekötött táblázatok hivatkozhatnak egymásra, kölcsönösen; a vonal iránya nem számít (9. fejezet).
9. **`.xls`: saját Swift-importer**, egyszerűsített: az alapvető képleteket és a színeket hozza át (7. fejezet). Nincs LibreOffice-függőség.
10. **Rácsvonalak (cellakeretek):** cellánként és oldalanként vastagíthatók és színezhetők, és az import ezeket is megpróbálja átvenni.
11. **Export `.xls`-be is:** a saját táblázat letölthető `.xls`, `.xlsx` és `.csv` formátumban.

## 1. Helye a típusrendszerben

| | |
|---|---|
| `type` | `table` (Táblázat). Nem `sheet`, mert az a munkalapra mutató link fajtája. |
| Regiszter | `"table": {"label": "Táblázat", "file": "table", "extensions": ["table"], "traits": ["file", "table", "comment", "surface", "elevation", "size"]}` |
| Új képesség | `table`: cellák, képletek, formázás, rácsbeállítások (panelelem + szerkesztési mód) |
| Link | Nincs, mert a kattintás cellát jelöl ki. |
| Konténer | Nem lehet konténer, de lehet gyerek. |
| Vonal | A táblázatok összeköthetők vonallal; ez a későbbi táblázatközi hivatkozás alapja (9. fejezet). |

A mostani `csv` altípus (`base: text`) megmarad. A `.csv` / `.tsv` feltöltésekor a felhasználó választ: `table` vagy `csv` (7. fejezet).

## 2. Kódszerkezet

A táblázat önálló modulcsoport. A szerkesztő, a renderelő és a szerver csak a modulok nyilvános felületét hívja.

### Swift: `Sources/ThinkTable/` (önálló SwiftPM target, Vapor nélkül)

| Fájl | Feladat |
|---|---|
| `TableDocument.swift` | Adatmodell (`TableDocument`, `CellAddress`, `CellValue`, `CellStyle`), `Codable`, validálás, korlátok |
| `TableFormula.swift` | Lexer, parser → AST, függvénytár |
| `TableEngine.swift` | Kiértékelés, függőségi gráf, újraszámolás, körfelismerés, hivatkozás-eltolás |
| `TableCSV.swift` | CSV/TSV beolvasás és kiírás (elválasztó-felismerés, BOM, kódolás) |
| `TableHTML.swift` | Táblázat HTML-je a megtekintőhöz és az SVG-exporthoz |
| `TableFormat.swift` | Számformátumok: érték → megjelenített szöveg (magyar alapértelmezés) |
| `TableImport*.swift` | Második kör: `TableImportXLSX`, `TableImportODS`, `TableImportXLS` (`BIFF/` almappa: OLE-tároló, rekordok, képletek) |
| `TableExport*.swift` | `TableExportCSV` (első kör), `TableExportXLSX`, `TableExportXLS` (második kör) |

A Vapor oldal (`Sources/ThinkNodes/`) csak összeköt: import végpont, fájlmentés, `fileBox`-ból a `TableHTML` hívása.


### JavaScript: `Public/table/`

| Fájl | Feladat |
|---|---|
| `table-document.js` | Adatmodell, betöltés / mentés, címkezelés (`A1` ↔ sor/oszlop) |
| `table-formula.js` | Lexer, parser, függvénytár (DOM nélkül) |
| `table-engine.js` | Kiértékelés, függőségek, újraszámolás (DOM nélkül) |
| `table-format.js` | Számformátumok (a Swift `TableFormat` párja) |
| `table-view.js` | Vue-komponens: rács kirajzolása, virtualizálás, fejlécek |
| `table-edit.js` | Szerkesztési mód: kijelölés, billentyűzet, képletsor, eszközsor |
| `table-clipboard.js` | Másolás / beillesztés (TSV, HTML) |

Az `editor.js` csak a komponenst illeszti a dobozba, és a panelen a `table` képességet köti be. A `viewer.js` a `table-view.js`-t használja szerkesztés nélkül.

### Közös tesztek: a két motor egyezzen

- `Tests/TableFixtures/*.json`: esetek (cellák + képletek → elvárt értékek és hibák).
- Mindkét oldal ugyanezeket futtatja: Swift `Tests/ThinkTableTests`, JS `Tests/Editor/table-engine.mjs`.
- A számformátumoknak is vannak közös esetei (érték + formátum → elvárt szöveg), mert a szerver és a böngésző ugyanazt kell mutassa.
- Az import és az export mintafájlokkal tesztelendő (`Tests/TableFixtures/import/`). Oda-vissza teszt:
  saját táblázat → `.xls` / `.xlsx` → visszaolvasás → ugyanaz az adat.
- Új függvény csak akkor kerülhet be, ha mindkét oldalon megvan, és a közös tesztek zöldek.

## 3. Adattárolás

A szövegfájlok mintáját követi: **a tartalom egy fájlban van**, nem a munkalap JSON-jában.
- **Fájl:** `<név>.table` (JSON munkafüzet: közös stílusok, munkalapok; 2026-12-18 óta, a régi `.tntable` nem olvasható) a lap mellékletei között. A munkalapon csak a `file` hivatkozás (`asset`, `filename`, `source`, `rev`) van.
- **Mentés:**
  1. A szerkesztő automatikusan menti (PUT, kb. 1 s késleltetéssel).
  2. A szerver mentéskor újraszámolja a képleteket (`TableEngine`), és a saját eredményét írja a fájlba.
  3. Utána `file.rev` nő, és a többi kliens ebből tudja, hogy újra kell töltenie.
- **A böngésző azonnal számol**, hogy gépelés közben is látszódjon az eredmény. A tárolt értéket mindig a szerver írja.
  Ha a kettő eltér, az a közös tesztek hibája.
- **Ütközés nincs**, mert a kijelölés zárol (egy dobozt egyszerre egy ember szerkeszt).
- **Importált táblázat:** a fájlból egyszeri, független másolat; a táblázat nem hivatkozik a fájlra (újraimportálni a panelről lehet).

### Fájlformátum

```json
{
  "format": "thinknodes-table", "version": 1,
  "id": "tbl-7f3a",
  "name": "Bevétel",
  "size": {"rows": 12, "cols": 5},
  "cols": {"A": {"w": 140}, "C": {"w": 60}},
  "rows": {"1": {"h": 28}},
  "header": {"rows": 1, "cols": 0},
  "grid": true,
  "styles": [
    {},
    {"b": 1, "fill": "#fff3c4", "border": {"bottom": {"w": 2, "color": "#333333"}}},
    {"i": 1, "u": 1, "color": "#b00020"},
    {"o": 1, "align": "right", "fmt": {"kind": "currency", "dec": 0, "symbol": "Ft"}, "border": {"top": {"w": 3, "style": "double"}}}
  ],
  "cells": {
    "A1": {"v": "Termék", "s": 1},
    "B2": {"v": 1200},
    "B3": {"v": 850.5},
    "B5": {"f": "SUM(B2:B4)", "v": 2050.5, "s": 3}
  }
}
```

- **Ritka tárolás:** csak a nem üres cellák szerepelnek.
- **`v` (érték):** szám, szöveg, logikai érték vagy hiba (`{"err": "#DIV/0!"}`). Képletes cellánál ez a szerver által számolt eredmény.
- **`f` (képlet):** a `=` jel nélkül tárolva.
- **`s` (stílus):** index a `styles` tömbbe, ahogy az xlsx is csinálja.
- **Stílusmezők:** `b` félkövér, `i` dőlt, `u` aláhúzott, `o` áthúzott (2026-11-24 előtt felülvonás volt; a kulcs maradt, a régi felülvont cellák áthúzva jelennek meg), `color` betűszín, `fill` cellaszín, `align` igazítás (left / center / right),
  `fmt` számformátum, `border` cellakeret.
- **Cellakeret (`border`):** oldalanként (`top`, `right`, `bottom`, `left`) külön: `w` vastagság (1 vékony, 2 közepes, 3 vastag),
  `color` szín, `style` (`solid`, `dashed`, `dotted`, `double`). Ha két szomszédos cella közös oldalán eltér a keret,
  a vastagabb nyer, egyenlőnél a jobb oldali / alsó cella keretét a bal oldali / felső cella felülírja (ahogy az Excel rajzolja).
  A `grid` kapcsoló az alap, halvány rácsot kapcsolja; a cellakeret ettől függetlenül mindig látszik.
- **Számformátum (`fmt`):**

  | `kind` | Mezők | Példa (magyar) |
  |---|---|---|
  | `general` (alap) | – | `1234,5` |
  | `number` | `dec` tizedesjegyek, `group` ezreselválasztó | `1 234,50` |
  | `currency` | `dec`, `symbol`, `before` (a jel elöl) | `1 235 Ft`, `€ 12,00` |
  | `percent` | `dec` | `12,5%` |
  | `date` | `pattern` (`yyyy.MM.dd.`, `yyyy.MM.dd. HH:mm`, `HH:mm`) | `2026.11.24.` |
  | `fraction` | `dec`: a legnagyobb nevező (alap 99, legfeljebb 999) | `3 1/4`, `1/3`, `3 14/99` |
  | `text` | – | a beírt szöveg változatlanul, nem lesz szám |

  - A dátum a cellában számként tárolódik (napok 1899-12-30 óta, mint az Excelben), így számolni is lehet vele, és az import/export is egyszerű.
  - Beíráskor a felismert alak beállítja a formátumot: `12%` → `percent`, `2026.11.24.` → `date`, `1 200 Ft` → `currency`.
  - Az import a forrás formátumkódjából (`0.00`, `#,##0 "Ft"`, `0%`, `yyyy-mm-dd`) a legközelebbi `kind`-ot választja. Amit nem ért, az `general` lesz.
- **`id`, `name`:** állandó azonosító és megjelenített név. A későbbi táblázatközi hivatkozás ezekre épül (9. fejezet).
  A `name` alapból a munkalap neve (importkor), illetve a fájlnév.
- **Korlátok (javaslat):** legfeljebb 1000 sor × 100 oszlop, 50 000 nem üres cella, 5 MB. Az import e fölött levág, és szól.

## 4. Képletmotor (Swift és JS, azonos viselkedéssel)

**Nyelv (első változat):**
- Számok, szövegek `"…"`-ben, `+ - * /`, `^`, előjel, zárójelek, `&` (összefűzés).
- Hivatkozások: `A1`, `$A$1`, tartomány `A1:B5`, egész oszlop `B:B`.
- Függvények: `SUM`. Ha belefér, ugyanabban a körben, mert olcsók: `AVERAGE`, `MIN`, `MAX`, `COUNT`, `ROUND`, `IF`.
- További függvények (2026-12-18, `excel` ág; `TableFunctions.swift`, `table-engine.js` `extended`, sorrend és
  értékelés: `docs/numbers-functions.csv`):
  - logikai és információs: `AND`, `OR`, `NOT`, `IFERROR`, `ISBLANK`, `ISNUMBER`, `ISTEXT`, `ISERROR`;
  - számok: `ROUNDUP`, `ROUNDDOWN` (15 értékes jegyen belül egész: `ROUNDUP(0,1+0,2;1)` = 0,3), `ABS`, `INT`, `MOD`;
  - darabszám, összefűzés: `COUNTA`, `CONCATENATE`, `CONCAT` (tartományt is);
  - feltételes összesítés: `COUNTIF`, `SUMIF`, `AVERAGEIF`, `COUNTIFS`, `SUMIFS`, `AVERAGEIFS`, `MAXIFS`, `MINIFS`. A feltétel
    `">5"`, `"<>alma"`, `"al*"` (`*`, `?`, `~`), `""` (üres), `"<>"` (nem üres), szám vagy logikai érték; a szöveg kis- és
    nagybetűtől független; üres feltételcella = 0. Eltérés az Exceltől: a `SUMIF` / `AVERAGEIF` kisebb összegzendő
    tartománya nem nyúlik túl a képletben megadotton (a többi cella üresnek számít), mert a függőségkövetés csak a
    megadott cellákat látja;
  - keresés: `VLOOKUP`, `HLOOKUP`, `INDEX`, `MATCH`, `XLOOKUP` (egy értéket ad vissza; tömb eredmény még nincs). A közelítő
    keresés a rendezett lista szerint áll meg (az első nagyobb értéknél); pontos keresésnél szövegre helyettesítő karakter is jó;
  - szöveg: `LEFT`, `RIGHT`, `MID`, `LEN`, `TRIM`, `UPPER`, `LOWER` (a karaktereket Unicode-kódpontonként számolják, a két
    motorban egyformán);
  - dátum: `YEAR`, `MONTH`, `DAY`.
- 2026-12-19 (`TableFunctions.swift` / `table-engine.js` `more`):
  - dátum és idő: `DATE` (hónap- és napátvitel, 0–1899 év = +1900), `TIME` (24 óránál körbefordul), `TODAY`, `NOW` (a helyi
    idő; csak teljes újraszámoláskor frissül), `WEEKDAY` (1, 2, 3 típus), `DAYS`, `EDATE`, `EOMONTH` (a hónap végére igazít),
    `HOUR`, `MINUTE`, `SECOND` (a legközelebbi másodpercre kerekítve). A dátumot adó képlet formátum nélküli cellában
    magától dátum- / időformátumot kap (table-edit.js setInput);
  - szöveg: `TEXTJOIN`, `SUBSTITUTE` (n-edik előfordulás is), `FIND` (kis- és nagybetű számít), `SEARCH` (`*`, `?`, `~`),
    `VALUE` (a beírt alakok, pl. `12,5`, `1 200 Ft`), `REPLACE`, `REPT`, `EXACT`;
  - számok és statisztika: `SUMPRODUCT` (azonos méretű tartományok), `MEDIAN`, `STDEV` (minta), `PRODUCT`, `COUNTBLANK`,
    `SQRT`, `POWER`, `TRUNC`, `CEILING`, `FLOOR`, `MROUND`, `LARGE`, `SMALL`, `RANK`;
  - logikai: `IFS`, `SWITCH`.
- A függvények csak a nemzetközi (angol) nevükkel működnek (2026-12-18: a magyar nevek kikerültek); az argumentumokat `,` és `;` is elválaszthatja.
  Beíráskor a tizedesvessző és a tizedespont is elfogadott.
- Hibák: `#REF!` (törölt vagy határon kívüli hivatkozás), `#DIV/0!`, `#VALUE!`, `#NAME?` (ismeretlen függvény), `#CIRC!` (körkörös hivatkozás).
- **Előkészítve:** a parser már most felismeri a másik táblázatra mutató hivatkozást (`'Bevétel'!B5`).
  Az első változatban ennek eredménye `#REF!` (9. fejezet).

**Újraszámolás („aktív doboz”):**
1. A képlet beíráskor AST-vé alakul, ebből kigyűjtjük a függőségeit.
2. Fordított függőségi gráf: cella → az őt használó képletek. A csúcsok kulcsa már most `(táblázat-id, cella)`,
   így a gráf később több táblázatra is kiterjeszthető.
3. Cella módosításakor csak a tőle függő cellák számolódnak újra, topologikus sorrendben. Kört a bejárás közben észlelünk,
   a körben lévő cellák `#CIRC!` értéket kapnak.
4. A böngészőben az új értékek azonnal kirajzolódnak. Mentéskor a szerver ugyanígy számol, és az ő eredménye kerül a fájlba.
5. Sor vagy oszlop beszúrásakor és törlésekor a képletek hivatkozásai eltolódnak, ahogy Excelben (a `$` rögzít).
   A törölt cellára mutató hivatkozásból `#REF!` lesz.
6. A motor a cellák értékét egy feloldón (`resolver`) keresztül kéri le. Az első változatban ez csak a saját táblázatot ismeri,
   később a többi táblázatot is.

**Megjelenítés:** a számok a cella formátumát (`fmt`) követik, alapból a magyar alakot (`1 234,5`). A szöveg balra,
a szám jobbra igazodik, ha a cella stílusa mást nem ír elő. A képlet eredménye megkapja a hivatkozott cella formátumát,
ha a saját cellájának nincs (pl. `SUM` pénznemes cellákon pénznem lesz), ahogy Excelben.

## 5. Megjelenés a vásznon

- A felépítés megegyezik a többi fájlos dobozéval: felül a fájlnév (elrejthető), középen a rács, alul a `comment`.
- A rács HTML-táblázat `foreignObject`-ben, mint a mostani CSV-nézet, és a dobozon belül görgethető.
  A meglévő `scrollbarPress` / `stopScroll` viselkedés marad: a rács bárhol megfogható és mozgatható, a görgetés csak a görgetősávokon működik.
- Oszlop- és sorfejléc (A, B, C… / 1, 2, 3…) csak szerkesztési módban látszik. A megtekintőben és az exportban csak az adat jelenik meg.
- A rögzített fejlécsor (`header.rows`) félkövér, és görgetéskor fent marad (`position: sticky`).
- A halvány alaprács a `grid` beállítással kapcsolható ki, a színe a témából jön. A cellakeretek (`border`) a saját vastagságukkal és színükkel
  rajzolódnak, a HTML-ben `border-collapse: collapse` mellett, így a 3. fejezet szabálya szerint nyer a vastagabb keret.
- Szerver: a `TableHTML` (ThinkTable) adja a megtekintő és az SVG-export HTML-jét.
- Nagy táblázatnál a vásznon legfeljebb az első 200 sor jelenik meg („Tartalom a dobozhoz” illesztésnél mind, kicsinyítve). Szerkesztési módban a teljes táblázat görgethető,
  és a láthatatlan sorok nem rajzolódnak ki (virtualizálás).

## 6. Szerkesztés

**Belépés:** Alt+dupla kattintás a dobozon, ugyanaz a mozdulat, ami a szövegszerkesztést indítja. Kilépés: Esc vagy kattintás a dobozon kívül.

**Szerkesztési módban:**
- A doboz tetején képletsor jelenik meg: a cella neve (pl. `B5`) és a nyers tartalma (`=SUM(B2:B4)`).
- Kijelölés: kattintás, Shift+kattintás, húzás (tartomány), kattintás az oszlop- vagy sorfejlécre (egész oszlop vagy sor).
- Mozgás: nyilak, Tab / Shift+Tab, Home / End, Ctrl+nyíl. Enter (vagy F2) a kijelölt cellán szerkesztést indít; szerkesztés közben Enter elfogad, és a cella kijelölve marad (2026-11-24 óta nem lép a következő sorra).
- Beírás: gépeléskor a cella tartalma lecserélődik, F2 vagy dupla kattintás a meglévőt szerkeszti, Delete törli, Esc elveti a változást.
- Képlet írásakor egy cellára kattintva vagy a nyilakkal a hivatkozás beszúródik, és a hivatkozott tartomány színes keretet kap.
  Nyíllal (2026-12-18, `table-edit.js pointByKey`, Excel Beírás / Rámutatás mód): ha a képlet `=`, operátor, nyitó zárójel,
  elválasztó vagy függvénynév után áll, a nyíl az aktív cellától indulva hivatkozást szúr be, a további nyilak léptetik,
  a Shift + nyíl tartományt nyit; a táblázat széle nem bővül. Ha a kurzor nem a szöveg végén van, vagy a cella
  szerkesztésként nyílt (F2, dupla kattintás, képletsor), a nyíl a kurzort mozgatja; F2 vált a kettő között.
  Függvényen kívül, műveletben álló tartomány is összeg lesz elfogadáskor (2026-12-18, `completeFormula` →
  `sumLooseRanges`): `=A1:D4-1000` → `=SUM(A1:D4)-1000` (különben #VALUE!); függvény argumentumában, idézőjelben és más
  táblára mutató hivatkozásban nem.
  Egérrel a kurzor helye dönt (2026-12-18, `pointSpanAt`): ha a kurzor egy hivatkozáson vagy közvetlenül mögötte áll, a
  kijelölés azt cseréli; operátor / nyitó zárójel / elválasztó / függvénynév után új hivatkozás kerül a kurzorhoz; ha
  előtte csak záró zárójel van egy hivatkozás után (a dupla kattintással megnyitott `=SUM(A1:B2)`), az a hivatkozás
  cserélődik – a kijelölés lesz az új adattartomány, a szerkesztés nem zárul le. Máskor a kattintás elfogadja a képletet.
- Képlet kiegészítése elfogadáskor (2026-12-18, `table-formula.js completeFormula`, a táblázatkezelők szokása szerint):
  - csak egy tartományból (`=` után kijelölve vagy beírva: `=A1:B2`, `=B:B`) összeg lesz: `=SUM(A1:B2)` (Numbers);
  - a hiányzó záró zárójelek a végére kerülnek: `=SUM(A1:B2` → `=SUM(A1:B2)` (Excel, LibreOffice);
  - függvénynév után (`=SUM`, `=average`) kijelöléskor a nyitó zárójel magától kerül a hivatkozás elé (`trailingFunction`).
- Formázás: Ctrl+B / I / U. Az áthúzásnak és a színeknek nincs gyorsbillentyűje, ezek a panelen és a lebegő eszközsoron érhetők el.
- Vágólap:
  - **Másolás:** TSV és HTML formában is, így Excelbe és Numbersbe is beilleszthető.
  - **Beillesztés:** TSV vagy HTML-táblázat a kijelölt bal felső cellától. A beillesztett képletek relatív hivatkozásai az új helyhez igazodnak.
- Sor/oszlop: helyi menüből beszúrás, törlés, oszlopszélesség húzással.
- Cellás helyi menü (2026-12-18, `editor.js` `cellMenu`, `table-view.js` `contextMenu` / `copyCells` / `pasteCells`): szerkesztés
  közben jobb kattintás cellán, sor- vagy oszlopfejlécen; a vászon menüjének gombsoraival (`toolsFrame`, soronként ≤ 6).
  Sorok: vágólap + visszavonás; színek + B/I/U/S; igazítás, számformátum, tizedes ±, Σ, MakeSnapshoot; keret (szín, hová,
  vastagság, stílus – `TableEditor.setBorderLine` a kijelölés meglévő keretét is átállítja), formázás törlése; sorok és
  oszlopok. MakeSnapshoot (`TableEditor.snapshot`): a kijelölt képletes cellák a mostani értéküket kapják, a képlet `fx`
  megjegyzésként marad (mint a nem támogatott importált képletnél: „rögzített” jel, a súgóban a képlet); visszavonható. Túloldalt:
  szerkesztés vége. A formázó gombok után nyitva marad, Esc csak a menüt zárja. A kijelölésen belüli jobb kattintás a
  kijelölést megtartja (fejlécen csak a teljes sor / oszlop kijelölését). A menü Beillesztése a rendszer vágólapjáról
  olvas (engedélyt kérhet); a saját másolás képleteit és formázását a legutóbbi másolatból adja vissza. CSV-n csak a
  vágólap, a visszavonás és a sorok / oszlopok. Próba: `Tests/Perf/chrome-tablamenu.mjs`.
- Visszavonás: szerkesztési módban saját visszavonási verem a cellaműveletekhez. Kilépés után a táblázat a munkalap visszavonásában egy lépésnek számít.

**Lebegő eszközsor** (a doboz fölött, szerkesztési módban): B, I, U, áthúzás, betűszín, cellaszín, igazítás (3 gomb),
számformátum (lenyíló + tizedesjegy −/+), keret, Σ (összegzés a kijelölés alá vagy mellé).

**Keret gomb:** lenyíló, mint az Excelben.
- Hová: minden rács, külső keret, csak alul / felül / balra / jobbra, belső vízszintes / függőleges, keret törlése.
- Milyen: vastagság (vékony, közepes, vastag), stílus (folytonos, szaggatott, pontozott, dupla), szín.
- A kijelölt tartományra hat. A „külső keret” csak a tartomány szélein lévő cellák külső oldalát állítja.

**Tulajdonságpanel:** Fájlnév (+ mutatás) → **Táblázat** (név, forrásfájl, fejlécsor rögzítése, alaprács, cellaformázás a kijelölt cellákra:
B / I / U / O, betűszín, cellaszín, igazítás, számformátum, keret; Letöltés: csv, xlsx, xls) → Megjegyzés → Megjelenés (háttér, kiemelés).

## 7. Létrehozás és import

### Új táblázat

Helyi menü → Táblázat létrehozása. A párbeszédben:
- **Üres:** 5 oszlop × 10 sor.
- **Önálló másolat egy projektfájlból / a gépről (CSV, TSV):** független táblázat; a gépről feltöltött fájl nem tárolódik.

CSV-dobozon (helyi menü, panel): „Önálló táblázat (másolat)”.

### Tartalom cseréje fájlból (újraimportálás)

Táblázat panel → „Tartalom cseréje fájlból…”: mód (Részleges / Teljes, lásd 0. fejezet 6. pont), majd fájl a projektből vagy a gépről.
Szerver: `TableMerge.reimport` (`Sources/ThinkTable/TableMerge.swift`), végpont: `POST /api/table/…?from=|name=…&into=<táblázat>&mode=partial|full`.
Utána a doboz `file.rev`-je nő, így a többi szerkesztő újratölti.

### Első kör

| Forrás | Módja |
|---|---|
| `.csv`, `.tsv` (önálló másolat) | Szerver (`TableCSV`): elválasztó felismerése (`,` `;` tab), BOM, Windows-1250 tartalék kódolás. Nincs 200×30-as korlát, csak a 3. fejezet korlátai. A számként értelmezhető mezők (`1 234,5`, `1234.5`, `12%`, `2026.11.24.`) számok lesznek, a formátumuk is beáll. Az `=`-vel kezdődő mező szöveg marad: CSV-ből nem jön képlet. |
| Beillesztés a vászonra | Ha a vágólapon legalább 2×2-es táblázat van (TSV vagy HTML), `table` doboz jön létre. Különben szöveges doboz, ahogy most. HTML-ből a színek, a félkövér/dőlt és a keretek is átjönnek, ha vannak. |
| Export | Letöltés csv-ként (a megjelenített formátum nélkül, nyers értékek; képletnél az eredmény). |

### Második kör: `.xlsx`, `.ods`, `.xls`

**Több munkalapos fájl:** munkalaponként egy `table` doboz, egymás mellé rendezve. A táblázat neve (`name`) a munkalap neve.
Ha a munkalapok egymásra hivatkoznak, a táblázatközi hivatkozás (9. fejezet) elkészültéig ezek a képletek rögzített értékként jönnek át (lásd lent).

| Formátum | Javasolt megoldás |
|---|---|
| `.xlsx` | **Kész (2026-12-18):** saját Swift-olvasó (`TableXLSX`). A ZIP-et a már használt `unzip` bontja ki, a tartalmat `XMLParser` olvassa: `workbook.xml`, `sharedStrings.xml`, `sheetN.xml`, `styles.xml`. Átjön az érték, a képlet, a tárolt eredmény, a félkövér, dőlt, aláhúzott, a betű- és kitöltőszín, a keret (`<border>`: oldalanként stílus és szín), a számformátum, az oszlopszélesség. Feltöltéskor választható a csak nézhető `xlsx` doboz is. Részletek: `docs/xlsx-import-plan.md`. |
| `.ods` | Ugyanígy: ZIP + XML (`content.xml`, `styles.xml`). A keret a `fo:border-*` tulajdonságokból jön. |
| `.xls` | Saját Swift BIFF8-olvasó (`TableImportXLS`), lásd lent. |

Közös az importereknél: az eredmény egy köztes `TableDocument` munkalaponként, így a felismerés, a korlátok, a formátum-leképezés
és a dobozok elrendezése egy helyen van, a formátumonkénti kód csak az olvasást végzi.

**Keretek importja (mindhárom formátumnál):**

| Forrás | `w` | `style` |
|---|---|---|
| hairline, thin | 1 | `solid` |
| medium | 2 | `solid` |
| thick | 3 | `solid` |
| dashed, mediumDashed, dashDot… | 1 / 2 | `dashed` |
| dotted | 1 | `dotted` |
| double | 3 | `double` |

A keret színe az indexelt színpalettából vagy RGB-ből jön, az automatikus szín fekete. Az átlós keret nem jön át.

**Nem támogatott függvény:** a cella megtartja a fájlban tárolt eredményt, a képlet megjegyzésként megmarad (`"fx": "VLOOKUP(…)"`),
a cella sarkában pedig jelölés mutatja, hogy itt az érték rögzített. Ha később támogatjuk a függvényt, újra képlet lehet belőle.

### `.xls` import: saját Swift BIFF8-olvasó (döntés)

Egyszerűsített olvasó, külső program és C-könyvtár nélkül. Csak az Excel 97–2003 (BIFF8) formátum; a régebbi (BIFF5 és korábbi) fájlra hibaüzenet jön.

**Felépítés (`Sources/ThinkTable/BIFF/`):**
- `CompoundFile.swift`: az OLE-tároló (CFB) olvasása, a `Workbook` (régen `Book`) adatfolyam kiemelése. FAT- és miniFAT-lánc, korlátokkal és körfigyeléssel, mert sérült fájlnál végtelen ciklus is lehet.
- `BIFFReader.swift`: rekordok olvasása (`CONTINUE` rekordok összefűzése, különösen az `SST`-nél).
- `BIFFFormula.swift`: képletek visszafejtése (`Ptg` tokenek → képletszöveg).
- `TableImportXLS.swift`: összerakja a `TableDocument`-eket.

**Beolvasott rekordok:**

| Terület | Rekordok |
|---|---|
| Munkafüzet | `BOF`, `EOF`, `BOUNDSHEET8` (munkalapnevek), `SST` + `CONTINUE` (közös szövegek), `PALETTE` (egyéni színek), `DATEMODE` (1900 / 1904) |
| Stílus | `FONT` (félkövér, dőlt, aláhúzott, szín), `XF` (kitöltés, igazítás, keretek oldalanként stílussal és színnel, formátum), `FORMAT` (számformátum-kódok) |
| Cellák | `LABELSST`, `LABEL`, `NUMBER`, `RK`, `MULRK`, `BOOLERR`, `BLANK`, `MULBLANK` |
| Képlet | `FORMULA` (tárolt eredmény + `Ptg`), `STRING` (szöveges eredmény), `SHRFMLA` (megosztott képlet: a felső cella képlete eltolva) |
| Méret | `COLINFO` (oszlopszélesség), `ROW` (sormagasság) |

**Képletek (egyszerűsített):** csak a mi motorunk által ismert részhalmaz fejtődik vissza.
- Számok, szövegek, logikai értékek; műveletek `+ - * / ^ &`, összehasonlítás, előjel, zárójel.
- Cella- és tartományhivatkozás (`PtgRef`, `PtgArea`, a `$` jelzőkkel), megosztott képletnél a relatív eltolás.
- Függvények (`PtgFunc`, `PtgFuncVar`, `PtgAttr` SUM): `SUM`, `AVERAGE`, `MIN`, `MAX`, `COUNT`, `ROUND`, `IF`.
- Minden más (másik munkalapra mutató hivatkozás, név, tömbképlet, ismeretlen függvény): a cella a tárolt eredményt kapja, az `fx` megjegyzés pedig jelzi, hogy itt eredetileg képlet volt.
  Ha a forrásban másik munkalapra mutató hivatkozás volt, a táblázatközi hivatkozás (9. fejezet) elkészülte után újraimportálva képlet lehet belőle.

**Nem jön át:** egyesített cellák (csak a bal felső érték), feltételes formázás, megjegyzések, képek, diagramok, védelem, rejtett sorok és oszlopok.
Ezek egy összesítő üzenetben jelennek meg az import után („3 cellában a képlet rögzített értékként jött át…”).

**Titkosított `.xls`** (`FILEPASS` rekord): hibaüzenet, nem olvassuk be.

**Biztonság:** a rekordhosszakat, az indexeket és a láncokat mindig ellenőrizni kell, mert idegen bináris fájlt olvasunk.
A sérült vagy hamisított fájl hibát adhat, de nem okozhat összeomlást vagy túl nagy memóriafoglalást.
Ehhez kell egy fuzz-szerű teszt is: megcsonkított és véletlenszerűen elrontott mintafájlok.

### Export

| Formátum | Módja |
|---|---|
| `.csv` | Első kör (lásd fent). |
| `.xlsx` | Második kör, `TableExportXLSX`: `sharedStrings`, `styles` (betű, kitöltés, keret, számformátum), képletek és tárolt eredmények. A meglévő `ZipWriter` tömörítetlen ZIP-je érvényes xlsx-hez, ezt az Excel elfogadja. |
| `.xls` | Második kör, `TableExportXLS`: BIFF8-író (OLE-tároló + `Workbook` adatfolyam). A képletek `Ptg` tokenekké fordulnak; a motor minden függvénye kiírható, mert mindegyiknek van Excel-megfelelője. Színek: a BIFF8 56 színű palettát használ, ezért a saját színek a `PALETTE` rekordba kerülnek; ha 56-nál több kell, a legközelebbi színre kerekít. Keretek, számformátumok, oszlopszélesség is kiíródik. Felülvonás nincs az xls/xlsx-ben, ez elvész. |

Több munkalapos export: a vonallal összekötött táblázatok (9. fejezet) később egy munkafüzetbe exportálhatók, munkalaponként egy táblázattal,
és a táblázatközi hivatkozásból munkalapok közötti hivatkozás lesz.

## 8. Ütemezés

**Első kör**
1. **ThinkTable alapok:** adatmodell, képletmotor és számformátumok Swiftben és JS-ben, közös tesztesetek (elemzés, kiértékelés, függőségek, körök, hivatkozás-eltolás, formázott kiírás).
2. **Típus és megjelenítés:** regiszter, Swift modell és validálás, a mentéskori szerveres újraszámolás, `TableHTML`, `table-view.js` (cellakeretekkel), megtekintő.
3. **Szerkesztési mód:** kijelölés, billentyűzet, képletsor, formázás, számformátum, keret, eszközsor, panel, vágólap, automatikus mentés.
4. **Létrehozás és CSV:** új doboz párbeszéd (üres / önálló másolat), CSV/TSV import, újraimportálás (részleges / teljes), csv-export, Swift-tesztek mintafájlokkal.

**Második kör**
5. Közös köztes import-réteg, `.xlsx` és `.ods` import (keretekkel, számformátumokkal), több munkalap → több doboz.
6. `.xls` import (saját BIFF8-olvasó), sérült fájlos tesztekkel.
7. Export: `.xlsx`, majd `.xls` (BIFF8-író), oda-vissza tesztekkel.

**Harmadik kör**
8. Táblázatközi hivatkozás (9. fejezet), több táblázat exportja egy munkafüzetbe.
9. Később: további függvények, diagram a táblázatból, egyesített cellák.

## 9. Táblázatközi hivatkozás (előkészítés)

**Cél:** az egyik táblázat képlete a másik táblázat celláját használja (`'Bevétel'!B5`). Ha a forrás változik, a hivatkozó
táblázat is újraszámolódik, akár egy másik felhasználónál is.

**Működés (az összekötés elfogadva, a többi javaslat):**
- **Összekötés:** csak a vonallal összekötött táblázatok hivatkozhatnak egymásra. A függőség így a vásznon is látszik, és nem lesz rejtett kapcsolat.
- **Irány (döntés):** a vonal iránya nem számít, az összekötött táblázatok kölcsönösen hivatkozhatnak egymásra.
  Ha a hivatkozások kört alkotnak (A → B → A), a körben lévő cellák `#CIRC!` értéket kapnak.
- **Csak közvetlen kapcsolat:** a hivatkozott táblázatnak közvetlenül össze kell lennie kötve a hivatkozóval, egy vonallal vagy csomópontokon át.
  Ha A–B és B–C össze van kötve, attól A még nem hivatkozhat C-re.
- **Hivatkozás tárolása:** a képletben a táblázat állandó `id`-je áll (`{tbl-7f3a}!B5`), a felületen a neve (`'Bevétel'!B5`).
  Átnevezéskor így nem törik el. A forrás törlésekor vagy a vonal törlésekor `#REF!` lesz.
- **Hatókör:** először ugyanazon a munkalapon belül.
- **Újraszámolás a szerveren:** a munkalap betöltésekor és egy táblázat mentésekor a szerver felépíti a lap függőségi gráfját
  (csúcs: `(táblázat-id, cella)`). A megváltozott táblázattól függő táblázatokat újraszámolja és menti, a `file.rev`-jüket növeli.
  A többi kliens ebből frissül. Táblázatok közötti kört (A → B → A) is felismer, ilyenkor `#CIRC!`.
- **A böngésző** a látható függő táblázatokat azonnal újraszámolja, hogy gépelés közben is lássuk a hatást. A tárolt eredmény itt is a szerveré.
- **Zárolás:** a függő táblázat értéke akkor is frissül, ha valaki más éppen szerkeszti. Ilyenkor csak a `v` értékek változnak,
  a képletek nem, így a szerkesztését ez nem zavarja.

**Ami már az első körben elkészül, hogy később ne kelljen átírni:**
- `id` és `name` a fájlformátumban.
- A parser ismeri a `Név!A1` / `{id}!A1` formát; az első körben `#REF!` az eredménye.
- A függőségi gráf kulcsa `(táblázat-id, cella)`.
- A motor a cellákat feloldón (`resolver`) keresztül olvassa.
- A szerveren az újraszámolás a `ThinkTable` modulban van, nem a mentési végpontban, így később laponként is hívható.

## 10. Nyitott kérdések

Jelenleg nincs. A legutóbb lezártak (2026-11-24):
1. **A vonal iránya nem számít:** az összekötött táblázatok kölcsönösen hivatkozhatnak egymásra. A körkörös hivatkozás `#CIRC!` lesz (9. fejezet).
2. ~~A forrásfájl változását a program figyeli~~ – visszavonva; linkelés sincs: letöltés és újraimportálás (0. fejezet, 6. pont).

## 11. Megvalósítás állapota

### Első kör – kész (2026-11-24)

| Terület | Hol |
|---|---|
| Adatmodell, képletek, újraszámolás, számformátumok, CSV, HTML (Swift) | `Sources/ThinkTable/` (önálló target: `TableDocument`, `TableFormula`, `TableEngine`, `TableFormat`, `TableCSV`, `TableHTML`) |
| Ugyanez JavaScriptben | `Public/table/table-document.js`, `table-formula.js`, `table-engine.js`, `table-format.js` |
| Szerkesztési mód, vágólap, nézet, eszközsor | `Public/table/table-edit.js` (DOM nélküli vezérlő), `table-clipboard.js`, `table-view.js` |
| Fájlműveletek, párbeszédablakok | `Public/table/table-files.js` |
| Szerver | `Sources/ThinkNodes/TableFiles.swift`: mentéskor ellenőrzés + újraszámolás (`WorksheetStore.storeAttachment`), végpontok: `POST /api/table/…?from=` (mellékletből) vagy `?name=` + törzs (feltöltésből, a fájl nem tárolódik), `&into=…&mode=partial|full` (újraimportálás, `TableMerge`), `GET /api/table-export/…?format=csv`; a megtekintő és az SVG a `TableHTML`-t rajzolja (`Rendering.swift` `fileTextHTML`) |
| Szerkesztő bekötése | `Public/editor.js`: olvasó nézet, Alt+dupla kattintás → cellaszerkesztés, dupla kattintás → cellaszerkesztés, helyi menü („Táblázat létrehozása”, „Cellák szerkesztése”, CSV-dobozon „Önálló táblázat (másolat)”), táblázatos szöveg beillesztése → táblázat doboz, Táblázat panel (név, fejlécsor, alaprács, eszközsor, „Tartalom cseréje fájlból…”, CSV-letöltés). CSV-elválasztó a böngészőben: `Public/table/table-csv.js` |
| Típusregiszter | `Public/node-types.json`: `table` (`base: text`, `.table`) |
| Stílus | `Public/app.css` `.tn-*` |
| Tesztek | közös esetek: `Tests/TableFixtures/*.json`; Swift: `Tests/ThinkTableTests` (`swift test --filter ThinkTableTests`); JS: `node Tests/Editor/table-engine.mjs` (közös esetek + szerkesztésvezérlő) |

**Eltérések, döntések menet közben:**
- A `table` a `text` alkategóriája lett, így a betöltés, az automatikus mentés és a `file.rev` alapú újratöltés a szövegfájlokéval közös.
- A `.table` neve a lapon azonosító (`file-…`); a szerver a tényleges fájlnévből ismeri fel a táblázatot.
- CSV-exportban az `=`, `+`, `-`, `@` kezdetű szöveg elé `'` kerül (CSV-befecskendezés ellen).
- Egy cellára mutató hivatkozás függvényargumentumként tartományként viselkedik (Excel: `AVERAGE(A3)` szöveges cellánál `#DIV/0!`).
- A `ROUND` / számformátum kerekítése a feleket nullától elfelé viszi, saját kiírással (a printf és a JS `toFixed` az egzakt feleknél eltér).
- Önálló másolat a projekt másik lapjáról vagy a közös könyvtárból: a fájl tartalmából készül, a fájl nem másolódik.
- A CSV-elválasztó felismerése determinisztikus (`,` `;` tab sorrendben), és a CSV-szövegnézet is ezt használja.
- Az utolsó sor/oszlop alá lépve (Enter, nyíl) a táblázat bővül.

**Böngészőben ellenőrizve (2026-11-24, `MassTest/TablaTeszt`, helyi adat):** olvasó nézet, cellaszerkesztés (beírás, képlet,
hivatkozás-kiemelés, Enter), azonnali újraszámolás, sorbeszúrás, Shift+kattintásos tartomány, félkövér, pénznem, vastag külső keret,
mentés és szerveres újraszámolás, megtekintő, üres táblázat létrehozása a helyi menüből.
**Újraimportálás (2026-11-24):** részleges `curl`-lel (értékek cserélve, a régi Ft-formátum és keret maradt, az új oszlopok az import
fejlécstílusát kapták, az azonosító maradt), teljes a böngészőből (párbeszéd → projektfájl → formázás is cserélve, `file.rev` nőtt, a doboz frissült).
**Még nem ellenőrzött:** oszlopszélesség húzása, vágólap Excellel oda-vissza, a párbeszédek „a gépről” ága (fájlválasztó kell).

**A tesztelés közben javítva:**
- A gépelés egy rejtett beviteli mezőn keresztül érkezik (IME, érintőbillentyűzet, szövegbeszúrás is cellaszerkesztést indít).
- A vászon capture-fázisú `pointerdown` figyelője átengedi a szerkesztett táblázaton belüli kattintásokat (Shift+kattintás nem a doboz kijelölését váltja).
- A dobozon belüli eszközsor kikerült (kis dobozban eltakarta a rácsot); a formázás a panelen és gyorsbillentyűkkel érhető el.
- Sötét témában is olvasható fejléc és képletsor.

**Apróság későbbre:** a már nem használt stílusok a `styles` tömbben maradnak (mentéskor tömöríthető).

## 12. Audit: tizedesjegyek és törtek (2026-11-24)

**Módszer:**
1. A kockázatos esetek reprodukálása (`node` próbaszkript).
2. A javítás azonos algoritmussal a Swiftben és a JS-ben.
3. Közös tesztesetek a hibákra (`Tests/TableFixtures/formulas.json`, `formats.json`, `inputs.json`).
4. Differenciális fuzz-teszt, rögzített kezdőértékkel, 3544 esettel (kiírás, kerekítés, beolvasás, tört, képlet).
   - A generátor: `Tests/Editor/table-fuzz.mjs`. A JS az eredményeit a `Tests/TableFixtures/numbers-fuzz.json`-be írja, a Swift `sharedFuzzFixtures` pontos egyezést vár.
   - Futtatás: `node Tests/Editor/table-fuzz.mjs` (ellenőrzi, hogy a fixture naprakész), illetve `--write` (újragenerálja).

**Eredmény:** a javítások után a 3544 esetből mind egyezik a Swift és a JS között, a hatványozás is.

| # | Lelet | Súlyosság | Javítás |
|---|---|---|---|
| 1 | `ROUND(1,005;2)` = 1, `ROUND(0,285;2)` = 0,28 (Excel: 1,01 és 0,29). A 1,005 binárisan 1,00499…; a kiírt formátum is így kerekített (`1,005` → „1,00”). | magas | `roundHalfAway`: a szorzat ~4 ulp-vel feljebb kerül (`1 + 2^-50`), így a tizedes fél felfelé kerekedik. 2^52 fölött nincs kerekítés. |
| 2 | Szerkesztés közben adatvesztés: F2+Enter után 1/3 értéke 0,3333333333 lett (10 jegyes kiírás), a 850,5 Ft-ból 0 tizedessel 851 lett. | magas | A szerkesztő nyers értéke 15 értékes jegyű (`precise`, mint az Excel képletsora), a % / pénznem jelével. Változatlan vázlat (F2, majd Enter) nem írja felül a cellát. |
| 3 | `=0,1+0,2=0,3` → HAMIS (Excel: IGAZ). | közepes | Az összehasonlítás 15 értékes jegyig pontos (relatív 1e-15), mint az Excelben. |
| 4 | `=1,5*2` → `#NAME?`, ha a képletben nincs pontosvessző. | közepes | Függvényhíváson kívül a számjegyek közötti vessző tizedesvessző (`=1,5*2` = 3). Függvényen belül pontosvessző nélkül továbbra is elválasztó (`SUM(1,5)` = 6), pontosvesszővel mindig tizedesvessző. |
| 5 | 10^21 fölött a számformátum hibás („2e +21 Ft”), 10^15 körül a bináris zaj látszott („…999,88”). | alacsony | `fixed`: 10^15-től általános (exponenciális) alak; legfeljebb 15 értékes jegy, a többi helyen nulla. |
| 6 | „1,5e3” szöveg maradt. | alacsony | Exponenses számban a tizedesvessző is elfogadott. |
| 7 | Törtek: „1/2”, „3 1/4” szöveg maradt; tört formátum nem volt. | funkció | Tört bevitel (`3/4`, `1 1/2`, `-2 3/8`) és `fraction` formátum (legjobb p/q, nevező ≤ 99 vagy `dec` szerint ≤ 999). Az Excel a „1/2”-t dátumnak venné, itt szám. A „1/0”, „12/B” szöveg marad. A tizedes −/+ gomb tört formátumot nem módosít. |
| 8 | Pontosvesszős (magyar) CSV-ben az „1.234” 1,234 lett. | közepes | Pontosvesszős CSV importjakor a pontosan ezres csoportokból álló szám („1.234”, „12.345.678”) ezreselválasztós. A „12.5” és a vesszős CSV változatlan. |
| 9 | A `-0` eredmény `-0`-ként kerülhetett a fájlba. | alacsony | Az eredmény `-0` helyett 0. |
| 10 | **A macOS 13 Foundation `JSONDecoder`-e** egyes lebegőpontos literálokat 1 ulp pontatlansággal olvas (pl. `0.0020293361140076467`). A táblázat beolvasásakor a szerveren egy érték az utolsó bináris jegyben elcsúszhat. A kiírt 15 jegyre nincs hatása, a képleteket a szerver úgyis újraszámolja. | alacsony | **Nyitott** (BUGS.md). A `platformJSONDecoderDoublePrecision` teszt figyelmeztet. Élesben (Fedora, swift-foundation) ellenőrizni kell; ha ott is pontatlan, saját számolvasó kell a `.tntable`-höz. |

**Ellenőrzött, rendben lévő területek:**
- Feleknél nullától elfelé kerekít, negatív számnál is.
- Negatív tizedesjegyre kerekít (`ROUND(…;-2)`).
- Az általános alak 10 értékes jegyű, 10^11 fölött és 10^-9 alatt exponenciális.
- A dátum törtrésze (idő) és a százalék tizedesjegyei helyesek.
- A pénznem negatív előjele (`-€ 12,00`) helyes.
- Számkiírás → beolvasás oda-vissza (600 fuzz-eset).
- Az összes képletművelet tizedes literálokkal (600 fuzz-eset).
