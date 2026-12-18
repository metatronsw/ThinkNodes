# Táblázatfüggvények: mi van, mit tudnak mások, mit használnak az emberek (felmérés, 2026-12-18)

Cél: eldönteni, mely függvényekkel érdemes bővíteni a táblázatmotort. Kapcsolódó: `docs/EXCEL.md` (4. fejezet),
`docs/wasm-excel-plan.md` (egy motor Swift → WebAssembly).

## 1. Ami ma van a rendszerben

| Függvény | Megjegyzés |
|---|---|
| SUM | |
| AVERAGE | |
| MIN, MAX | |
| COUNT | csak a számokat számolja |
| ROUND | a fél értéket nullától elfelé kerekíti |
| IF | |

Műveleti jelek: `+ - * / ^ %`, szöveg összefűzése (`&`), összehasonlítások (`= <> < > <= >=`). A két motor
(`Sources/ThinkTable/TableEngine.swift` `call`, `Public/table/table-formula.js` `functions` / `aliases`) azonos.
`.xls` importnál ugyanez a 7 függvény jön át. Minden más függvény helyén a fájlban tárolt érték marad, a képlet `fx`
megjegyzésként őrződik meg.

## 2. Mit tudnak más rendszerek

| Rendszer | Függvények száma | Jellege |
|---|---|---|
| Excel, Google Táblázatok, LibreOffice | 400–500+ | teljes készlet |
| Apple Numbers | 250+ | teljes, de válogatott |
| Airtable | 84 | adatbázis-szerű, nincs cellahivatkozás |
| Notion | ~100 (becslés) | szöveg, lista, dátum; nincs cellarács |
| **ThinkNodes** | **7** | |

Az Airtable 84 függvénye jó mérce az „egyszerű rendszerre”:
- **szám (22):** ABS, AVERAGE, CEILING, COUNT, COUNTA, COUNTALL, EVEN, EXP, FLOOR, INT, LOG, MAX, MIN, MOD, ODD, POWER,
  ROUND, ROUNDDOWN, ROUNDUP, SQRT, SUM, VALUE
- **szöveg (16):** ARRAYJOIN, CONCATENATE, ENCODE_URL_COMPONENT, FIND, LEFT, LEN, LOWER, MID, REPLACE, REPT, RIGHT, SEARCH,
  SUBSTITUTE, T, TRIM, UPPER
- **logikai (11):** AND, BLANK, ERROR, FALSE, IF, ISERROR, NOT, OR, SWITCH, TRUE, XOR
- **dátum (27):** TODAY, NOW, YEAR, MONTH, DAY, HOUR, MINUTE, SECOND, WEEKDAY, WEEKNUM, WORKDAY, WORKDAY_DIFF, DATEADD,
  DATETIME_DIFF, DATETIME_FORMAT, DATETIME_PARSE, …
- **egyéb:** reguláris kifejezések (REGEX_MATCH / EXTRACT / REPLACE), listakezelés (ARRAY*), rekord (RECORD_ID).

## 3. Mit használnak valójában az emberek

Három kutatás eredménye:
- **Enron-gyűjtemény (~15 000 céges táblázat), a 15 leggyakoribb sorrendben:** SUM, IF, AVERAGE, VLOOKUP, ROUND,
  SUBTOTAL, OFFSET, CONCATENATE, NOW, DAVERAGE, SUMIF, INDEX, MATCH, LOOKUP, MONTH.
- **EUSES-gyűjtemény:** SUM, IF, ROUND, HYPERLINK, CONCATENATE, AND, COUNTIF, AVERAGE, OR, INDIRECT, MIN, ISNUMBER, MAX,
  VLOOKUP, ISBLANK.
- **65 000 pénzügyi táblázat:** a leggyakoribb a SUM, az IF és a VLOOKUP.

Néhány fontos arány ugyanezekből:
- A függvényt használó táblázatok kb. 70%-ában csak a 15 leggyakoribb függvény fordul elő.
- A képletekben a műveleti jelek a gyakoribbak: az Enronnál 71%. A képletek 35%-a puszta hivatkozás (`=A1`).
- A képletek fele egyetlen függvényt használ (ez a medián), és csak 1,5%-uk használ háromnál többet.
- Kategóriánként: a matematikai függvényeken belül a SUM, a ROUND és a SUBTOTAL adja a használat 95%-át, a logikaiakon
  belül az IF, az AND és az OR 99,8%-ot.

Az újabb Excel-használatban (ez általános tapasztalat, nem mért adat) ezek is gyakoriak: XLOOKUP, IFERROR,
COUNTIF/SUMIF és a többfeltételes változataik, TODAY, TEXT, TRIM, LEFT/RIGHT/MID, UNIQUE/FILTER/SORT.

## 4. Összevetés

A két kutatási lista 6 közös függvényéből (SUM, IF, ROUND, AVERAGE, CONCATENATE, VLOOKUP) nálunk 4 megvan. Hiányzik a
**CONCATENATE**, bár a `&` jel részben pótolja, és a **VLOOKUP**.

Hiányok fontossági sorrendben:

| Szint | Függvények | Mire kell |
|---|---|---|
| **1. Feltételes összegzés** | SUMIF, COUNTIF, AVERAGEIF, COUNTA, SUMIFS, COUNTIFS | költségvetés, kategóriánkénti összeg; ez a leggyakoribb igény a SUM és az IF után |
| **2. Logika és hibakezelés** | AND, OR, NOT, IFERROR, ISBLANK, ISNUMBER | az IF mellé szinte mindig kell |
| **3. Kerekítés és egyszerű matek** | ROUNDUP, ROUNDDOWN, INT, MOD, ABS, SQRT, POWER, SUMPRODUCT | olcsó, gyors bővítés |
| **4. Dátum** | TODAY, NOW, DATE, YEAR, MONTH, DAY, WEEKDAY | a dátumszámolás már megvan (`daysFromCivil`) |
| **5. Szöveg** | CONCAT, TEXTJOIN, LEFT, RIGHT, MID, LEN, TRIM, UPPER, LOWER, SUBSTITUTE, TEXT | importált adatok, nevek, címek |
| **6. Keresés** | VLOOKUP, XLOOKUP, INDEX, MATCH | nagy igény; a tervezett táblák közti hivatkozásnál különösen fontos |

Amit egy egyszerű rendszerben nem érdemes megcsinálni: OFFSET, INDIRECT (felborítják a függőségek követését),
DAVERAGE-féle adatbázis-függvények, pénzügyi és mérnöki függvények, tömbképletek.

## 5. Mit jelent ez a mi rendszerünkben

- **Egyszerre két helyen kell megírni.** Minden új függvény két motorba kerül (Swift és JS), és mindegyikhez közös
  teszteset kell (`Tests/TableFixtures`). Az 1–5. szint kb. 40 függvény. Ez komoly érv a `wasm-excel-plan.md`-ben
  leírt egymotoros megoldás mellett, mielőtt a bővítés elindul.
- **A feltételes függvényekhez külön feltételolvasó kell.** A SUMIF-típusú függvények feltétele szövegként érkezik
  (pl. `">5"`, `"alma*"`). Ezt a beolvasót egyszer kell megírni, és utána mindegyik feltételes függvény használja.
- **Jobb lesz az import.** Minden új függvénnyel kevesebb `.xls`/`.xlsx` képlet marad rögzített értékként; az exportnál
  csak egy újabb Excel-függvénykód (`Ptg`) kell.

## 6. Javaslat

1. Az 1. és 2. szint (kb. 12 függvény), mert a kutatások szerint ezekkel a gyakorlati használat nagy része lefedhető.
2. A 3–4. szint.
3. Az 5. szint.
4. A keresés (6.) a táblák közti hivatkozással együtt.

Előtte érdemes eldönteni, hogy a bővítés még a két motorban történik-e, vagy előbb a WASM-os egy motor jön.

## 7. Az első 32 hiányzó függvény fontossági sorrendben

Sorrend: a kutatásokban mért gyakoriság és a hétköznapi haszon szerint. Nehézség a mi motorunkban:
**könnyű** = a meglévő minta szerint pár sor; **közepes** = új belső képesség kell hozzá; **nehéz** = a motor
adatszerkezetét is bővíteni kell. Minden függvény két motorba (Swift, JS) kerül, közös tesztesettel, `.xls` import /
export kóddal.

| # | Függvény | Mire való | Nehézség |
|---|---|---|---|
| 1 | SUMIF | összeg, ahol a feltétel teljesül (pl. kategóriánként) | közepes – feltételolvasó kell (`">5"`, `"alma*"`) |
| 2 | COUNTIF | darabszám feltétellel | könnyű a SUMIF után |
| 3 | IFERROR | hiba helyett más érték (`#DIV/0!` → 0) | könnyű |
| 4 | AND | minden feltétel igaz-e | könnyű |
| 5 | OR | valamelyik feltétel igaz-e | könnyű |
| 6 | VLOOKUP | érték keresése egy táblázat első oszlopában, a sor másik oszlopát adja | nehéz – a tartomány ma lapos lista, sor / oszlop alak kell |
| 7 | CONCATENATE | szövegek összefűzése | könnyű – a `&` szabályai szerint |
| 8 | COUNTA | nem üres cellák száma | könnyű |
| 9 | SUMIFS | összeg több feltétellel | könnyű a SUMIF után |
| 10 | COUNTIFS | darabszám több feltétellel | könnyű a SUMIF után |
| 11 | INDEX | a tartomány adott sorának / oszlopának cellája | közepes – a tartomány alakja kell (lásd 6.) |
| 12 | MATCH | hányadik helyen van egy érték a tartományban | közepes – pontos és közelítő keresés |
| 13 | TODAY | mai dátum | közepes – változó érték: minden megnyitáskor újra kell számolni, a szerver és a böngésző dátuma eltérhet |
| 14 | ROUNDUP | kerekítés felfelé (nullától el) | könnyű |
| 15 | ROUNDDOWN | kerekítés lefelé (nulla felé) | könnyű |
| 16 | AVERAGEIF | átlag feltétellel | könnyű a SUMIF után |
| 17 | NOT | logikai tagadás | könnyű |
| 18 | ISBLANK | üres-e a cella | könnyű |
| 19 | ISNUMBER | szám-e az érték | könnyű |
| 20 | XLOOKUP | a VLOOKUP modern, rugalmasabb változata (bármely irányba, hiányzó érték esetén megadott érték) | közepes a VLOOKUP után |
| 21 | MONTH | a dátum hónapja | könnyű – a dátumszámolás megvan |
| 22 | YEAR | a dátum éve | könnyű |
| 23 | DAY | a dátum napja | könnyű |
| 24 | DATE | dátum évből, hónapból, napból (a túlcsorduló hónapot / napot átviszi) | könnyű |
| 25 | LEFT | a szöveg első N karaktere | könnyű – a két motor karakterszámolása egyezzen (ékezet, emoji) |
| 26 | RIGHT | a szöveg utolsó N karaktere | könnyű |
| 27 | MID | szövegrész adott helytől | könnyű |
| 28 | LEN | a szöveg hossza | könnyű |
| 29 | TRIM | felesleges szóközök törlése (a belsők is egyre) | könnyű |
| 30 | SUBTOTAL | részösszeg választható művelettel; a benne lévő részösszegeket nem számolja kétszer | közepes |
| 31 | ABS | abszolút érték | könnyű |
| 32 | NOW | mostani dátum és idő | közepes – mint a TODAY |

Összesen: 24 könnyű, 7 közepes, 1 nehéz; a nehézségek négy közös építőelemen múlnak:
- **feltételolvasó** (1, 2, 9, 10, 16; később a MATCH / VLOOKUP helyettesítő karakterei is): egyszer kell megírni;
- **tartomány alakja** (6, 11, 12, 20): a függvény a tartományt sorokra és oszlopokra bontva kapja meg;
- **változó érték** (13, 32): újraszámolás megnyitáskor, a nyugalmi képen a mentés pillanatának dátuma látszik;
- **szöveg karakterenként** (25–29): a Swift és a JS ugyanúgy számolja a karaktereket.

A következő körre maradó jelöltek: INT, MOD, SUMPRODUCT, TEXTJOIN, UPPER, LOWER, SUBSTITUTE, AVERAGEIFS, IFS, MEDIAN,
WEEKDAY, COUNTBLANK, SQRT, POWER, VALUE, TEXT (ez utóbbi nehéz: saját számformátum-nyelv).

## Források

- Enron versus EUSES: A Comparison of Two Spreadsheet Corpora – https://arxiv.org/abs/1503.04055
- Spreadsheets in Financial Departments (65 000 táblázat) – https://arxiv.org/abs/1111.6866
- Fuse spreadsheet corpus (MSR15) – https://jssmith1.github.io/assets/pdf/MSR15_FUSE.pdf
- Airtable formula field reference – https://support.airtable.com/docs/formula-field-reference
- Notion Formulas 2.0 – https://www.notion.com/help/guides/new-formulas-whats-changed
- Apple Numbers függvények – https://www.apple.com/mac/numbers/compatibility/functions.html
