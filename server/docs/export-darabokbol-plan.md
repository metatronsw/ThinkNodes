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
