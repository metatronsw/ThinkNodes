# Export és előnézet a darab-gyorsítótárból (terv, 2026-12-06)

## Helyzet

- **Letöltött SVG** (`/export/svg/…`, `Server.swift`): minden kérésnél a teljes lap rajza (`boardSVG`), utána a laplinkes bélyegképek cseréje és az önállósítás (`selfContainedSVG`: a képek, hangok, ikonok beágyazása). 2026-12-06 óta fele akkora (`p300` 9,5 MB, `p1000` 19,5 MB), de a rajzolás ideje lapmérettel nő.
- **Előnézet** (`previewStep`, `.<lap>.preview.svg`): ugyanígy a teljes lap, utána `embeddedImages`. Ebből készül a bélyegkép (`PreviewRaster`).
- **Darab-gyorsítótár** (`WorksheetStore.boxDrawing`): dobozonként tiszta SVG, tartalmi kulcs szerint (SHA-256 a dobozról, a vonalairól, a fájlszövegekről, a módról és a `renderEpoch`-ról), legfeljebb 256 rajz. Ma csak a szerkesztő nyugalmi képei használják.

## Cél

Az export és az előnézet a változatlan dobozok kész darabjait használja fel; csak a változott dobozok rajzolódnak újra. Ez jó a nagy lapok exportjának, és a szerkesztés utáni előnézet-frissítésnek is.

## Akadályok

1. **A darab nem önálló SVG-töredék:** a `boxDrawing` kerettel (`frame`) és a doboz saját koordinátáival rajzol egy teljes `<svg>`-t. Az exportba `<g>`-ként, a lap koordinátáiban kell.
2. **Közös definíciók:** a `boardSVG` a lap elején egyszer írja ki a témát, a szűrőket, a mintákat és a jelölőket (`<defs>`). A darabok ezeket ismételnék, vagy egyedi azonosítókkal ütköznének.
3. **Vonalak:** a vonal két dobozhoz tartozik, és a doboz helyétől függ; dobozonként nem tárolható. A vonalak (és a horgonyos végek) mindig újra rajzolódnak; ez olcsó (szöveg nincs bennük).
4. **Sorrend és takarás:** a `boardSVG` rétegei (konténerek, vonalak, dobozok, címkék) sorrendje kötött. A darabok összerakásakor ugyanazt a sorrendet kell tartani.
5. **Nyugalmi kép ≠ export:** a nyugalmi képen görgetősáv van (`StaticRest.$scrollbars`), az exporton nincs. A kulcsba bele kell venni a változatot.

## Lépések

1. **Darab-API szétválasztása** (`ThinkRender`): `boxFragment(node, context) -> String` (csak a doboz `<g>`-je, a lap koordinátáiban, `defs` nélkül) és `boardDefs(board)` (a közös definíciók). A `boardSVG` ezekből álljon össze; kimenete változatlan maradjon (egységteszt: `RenderingTests`, `ExportTests` byte-azonos kimenettel a mintalapokon).
2. **Darab-gyorsítótár változatokkal:** kulcs = doboz + fájlszöveg + mód + `renderEpoch` + változat (export / nyugalmi kép / előnézet). A tárolás memóriában marad, LRU, a mérete méret szerint korlátozva (pl. 64 MB), nem darabszám szerint.
3. **Export a darabokból:** `boardDefs` + konténerek + vonalak (mindig friss) + a dobozok darabjai a gyorsítótárból + címkék. Mérés: `p1000` export ideje első és második kérésre.
4. **Előnézet a darabokból:** a `previewStep` ugyanígy; a bélyegkép-készítés (librsvg) változatlan.
5. **Nyugalmi kép:** a szerkesztő `/api/box-drawing`-ja a változat kulcsával ugyanabból a tárból.

## Mérés / elfogadás

- `ExportTests`: a darabokból összerakott SVG azonos a régi egy darabban rajzolttal (`p300`, `test/tablazat`, `test/media`).
- Idő (release): `p1000` export első / ismételt kérés, előnézet szerkesztés után; cél: ismételt kérésnél a rajzolási idő legalább a felére.
- A `server-pages.py` nem romolhat.

## Megvalósítva (2026-12-07)

A terv 1. lépése (a darab-API szétválasztása) nem kellett. A `renderWorksheetCanvas` dobozonkénti rajza (`render`) már eddig is a lap koordinátáiban, `defs` nélkül készült, a közös definíciók és a vonalak külön. Így a gyorsítótár közvetlenül ezt tárolja:

- **`FragmentCache`** (`Rendering.swift`, folyamatonként egy, zárral):
  - **elrendezés** (`ideaDrawing`: a szöveg tördelése): a doboz, a téma, a körbefuttatás akadályai és a forrásnézet szerint;
  - **kész rajz** (`render`): ezeken felül a fájlszöveg, a grafikon forrása és szövege, a konténerség, és a környezet (`siteHost`, `assetBase`, `linkBase`, sötét lap, `StaticRest.scrollbars` / `contentOnly`).
- **Találat csak teljes egyezésnél:** a tárolt doboz `==` az újjal, és minden bemenet egyezik. Elavult rajz így nem kerülhet ki, nincs érvénytelenítés.
- **Méretkorlát:** 64 MB a rajzok összhossza szerint; fölötte a legrégebben használtak mennek ki.
- **Mindig frissen készül:** a vonalak, a sorrend, a keret és a definíciók.
- **Közös gyorsítótár:** a letöltött SVG, az előnézet (`previewStep`) és a nyugalmi kép (`boxDrawing`) ugyanezt használja. Változatonként külön kulcsot kapnak (a környezet része).
- **Teszt:** `StaticBoxesTests.fragmentCacheMatchesFreshDrawing`. A gyorsítótárból összerakott lap bájtra azonos a frissen rajzolttal: kiinduláskor, és a doboz szövegének, a fájlszövegnek, a grafikon forrásának, a körbefuttatott gyermek helyének, a témának, a nyugalmi kép változatának és a címek alapjának változása után is. Az első változatban a körbefuttatás akadályai kimaradtak a rajz kulcsából; ezt a teszt fogta meg.

**Mérés (debug build, `curl /export/svg/…`, első / ismételt kérés):**

| Lap | Első kérés | Ismételt kérés |
|---|---|---|
| `test/perf/doboz-1000` | 1,12 s | 0,48–0,61 s |
| `test/perf/doboz-300` | 0,37 s | 0,13 s |
| `test/media` | 0,21 s | 0,18–0,23 s |

- A kimenet mindhárom lapon bájtra azonos (`cmp`).
- A maradék idő a vonalak rajza, a keret és az önállósítás (`selfContainedSVG`: képek, ikonok beágyazása).
- Release-mérés a záró méréssel.
