# Táblázatmotor egy kódbázisból: Swift → WebAssembly (feltárás, 2026-12-18)

Cél: a táblázat számolása továbbra is a böngészőben történjen, de a motor csak egyszer, Swiftben legyen megírva; a
böngésző ugyanezt a kódot WebAssemblyként futtassa. Ez csak a feltárás összefoglalója, a részletes terv új munkamenetben készül.

## Miért van most két motor

- 2026-11-24-i döntés (`docs/EXCEL.md`, 0. fejezet): a szerver is számol (nyugalmi kép, nyilvános lap, letöltés, MCP,
  később a táblák közti hivatkozás), a böngésző pedig gépelés közben azonnal. A szerveren nem futhat JavaScript.
- Ezért a motor kétszer van meg: Swift (`Sources/ThinkTable`) és JavaScript (`Public/table/table-formula.js`,
  `table-engine.js`, `table-format.js`, `table-document.js`, `table-csv.js`, ~1100 sor). Az egyezést a közös
  tesztesetek (`Tests/TableFixtures`) és a fuzz-teszt (3544 eset) tartja.
- A szerkesztő felülete (`table-edit.js`, `table-view.js`, vágólap, húzás; ~1500 sor) csak JavaScriptben van, és az is maradna.

## Előnyök és költségek

- Előny: egy függvény / egy javítás egyszer készül és egyszer tesztelődik; a szerver és a böngésző eredménye nem térhet el
  (kerekítés, számkiírás); a motor bővítésénél (új függvények, táblák közti hivatkozás) ez sokat ér.
- Költség: a WASM betöltése (méret, első táblamegnyitás), a JS ↔ WASM felület, a fordítási lánc (helyben és a Fedorán),
  nehezebb hibakeresés a böngészőben. Méretet és betöltési időt nem mértünk.

## Foundation-használat a ThinkTable-ben (Embedded Swiftben nincs Foundation)

| Mire | Hol | Teendő |
|---|---|---|
| JSON-olvasás / -írás (`Codable`, `JSONDecoder` / `JSONEncoder`, `Data`) | `TableDocument.swift` | A `Codable` a közös típusokról egy csak szerveroldali kiegészítésbe költözik; a WASM-motor JSON-t nem olvas (lásd lent) |
| `String(format: "%.Nf")`, `"%02d"` | `TableFormat.swift` (2 hely) | saját kiírás egész aritmetikával (a szám már kerekítve van) |
| `range(of:options: .regularExpression)` | `TableFormat.swift` (4 minta: tört, exponens, ezres tagolás) | kézi ellenőrzés |
| `trimmingCharacters`, `replacingOccurrences` | `TableFormat`, `TableEngine`, `TableCSV` (~15 hely) | két saját segédfüggvény |
| `pow`, `floor`, `log10` (a C-könyvtárból, a Foundation adja tovább) | `TableEngine`, `TableFormat` (8 hely) | saját vagy a wasm libc-ből |
| `UUID` | `TableDocument.newID()` | az azonosítót a hívó adja |
| `String(data:encoding: .windowsCP1250)` | `TableCSV.swift` | csak szerveroldali marad (a böngészőben a CSV-t a JS kezeli) |

A dátumkezelés már most saját kód (`daysFromCivil`). A `TableHTML`, `TableCSV`, `TableMerge` szerveroldali, nem kell a WASM-ba.

## Fordítási próba (Swift 6.3, `-enable-experimental-feature Embedded`, `wasm32-unknown-none-wasm`)

A négy fő fájl `import Foundation` nélkül (csak típusellenőrzésig, a projekt kódja változatlan):

| Fájl | Eredmény |
|---|---|
| `TableFormula.swift` (képletbeolvasó) | lefordul; 10 figyelmeztetés: Embedded módban a `throws` mellé a hibatípus kell (`throws(SyntaxError)`) |
| `TableEngine.swift` (számolás) | 5 hiba: `trimmingCharacters`, `pow`, `floor` |
| `TableFormat.swift` (számformátumok) | 30 hiba: regex, `String(format:)`, `trimmingCharacters`, `log10` |
| `TableDocument.swift` (adatmodell) | 88 hiba, szinte mind a `Codable` (Embedded Swiftben nem elérhető) |

Később jöhet még: Unicode-táblák (`isLetter`, `uppercased()` – méret), a `Double` ↔ szöveg átalakítás korlátai.

## A JSON nem kell a WASM-ba

A `.tntable` JSON-ját a szerver olvassa / írja (mentés és újraszámolás, import / összefésülés, CSV-letöltés, nyugalmi kép,
MCP), a böngészőben a JavaScript (`JSON.parse`). A WASM-motornak a dokumentumot nem kell JSON-ként megkapnia: a JS
cellánként adja át (érték, képlet, formátum), a motor az eredményeket adja vissza. Így a motor két részre vágható:

1. **Közös mag** (Foundation és `Codable` nélkül): adattípusok sima struktúraként, képletbeolvasó, számolás, számformátumok – szerveren és WASM-ban is.
2. **Szerveroldali rész:** `Codable`-kiegészítés (JSON), CSV, HTML, összefésülés.

## Feladatok (a részletes tervhez)

1. A `Codable` leválasztása a közös típusokról (gépies átköltöztetés).
2. A közös mag Foundation-mentesítése (a fenti táblázat), `throws(…)` hibatípussal.
3. A JS ↔ WASM felület megtervezése: a dokumentum első átadása, utána a változások cellánként, az eredmények vissza; a
   visszavonás, a vágólap és a sor / oszlop beszúrás hivatkozás-átírása (`move` / `shift`) melyik oldalon fut.
4. Próba: a mag lefordítva WASM-ra, a közös tesztesetek (`Tests/TableFixtures`) lefuttatva rajta, méret és betöltési idő mérése.
5. Fordítási lánc: Swift 6.3 (helyben megvan, a szerver 6.0.3-at használ), a Fedorás frissítési fordítás.
