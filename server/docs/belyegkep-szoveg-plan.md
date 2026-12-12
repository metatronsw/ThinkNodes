# Bélyegkép: olvashatatlan szöveg elhagyása (2026-12-11)

## Kérdés

Sok doboznál a lap bélyegképén (400 × 250 képpont, WebP) egy betű sem olvasható, a szöveg rajzolása mégis a készítés
idejének nagy részét viszi el. Hol a méret határa, amely alatt a szöveg már nem olvasható, és mennyit nyerünk, ha az
ennél kisebb szöveget kihagyjuk? A nagy betűs címeknek és szövegeknek meg kell maradniuk.

## A nagyítás számít, nem a betűméret

A bélyegkép mindig az egész lapot mutatja: a 16 : 10-es előnézeti rajzot (`boardSVG`, a dobozok kiterjedése) tölti ki
400 × 250 képpontra. A rajz kicsinyítése tehát lapról lapra más: `max(400 / szélesség, 250 / magasság)`.
A döntés ezért a **kész képen mért** betűméretből születik:

    képpont = betűméret × a rajz kicsinyítése × a csoportok nagyítása (transform: scale / matrix)
              × a beágyazott <svg> kicsinyítése (pl. a táblázat rajza)

| A lap szélessége | A 16-os betű a bélyegképen |
|---|---|
| 1 000 egység (néhány doboz) | 6,4 képpont – olvasható, marad |
| 2 300 egység (Szöveg, formák) | 2,8 képpont – kimarad; a 32-es címsor (5,6) marad |
| 5 800 egység (300 doboz) | 1,1 képpont – kimarad |
| 10 500 egység (1000 doboz) | 0,6 képpont – kimarad |

Ugyanaz a doboz kis lapon megtartja a szövegét, nagy lapon elveszíti (teszt: `thumbnailTextFollowsTheZoomOfTheSheet`).

## Az olvashatóság határa

Próbakép a bélyegkép valódi méretében (librsvg → WebP q75 → vissza), világos és sötét háttéren, 2–10 képpontos
betűkkel, normál és félkövér vastagsággal:

- **normál betű:** 4 képpont alatt a szavak elmosódnak (4-en egy rövid szó még kibetűzhető, 3,5-en már nem);
- **félkövér (címsor, dobozcím, név):** 3 képponton még felismerhető, 2,5-en már nem.

A határ: **normál 4, félkövér (font-weight ≥ 600) 3 képpont** (`PreviewRaster.textLimit`, `boldTextLimit`).

## Mennyit nyer

A rajzolás ideje (librsvg, a bélyegkép mérete; ezen a gépen, 3 futás legjobbja):

| Lap | Szélesség | Eddig | Apró szöveg nélkül |
|---|---|---|---|
| Test / perf / doboz-1000 | 10 527 | 1,19 mp | 0,21 mp |
| Test / perf / doboz-300 | 5 839 | 0,74 mp | 0,09 mp |
| Test / nagy-lap / szórt | 6 641 | 0,55 mp | 0,09 mp |
| ThinkDemo főlap | 9 234 | 0,99 mp | 0,09 mp |
| Test / Programozás | 5 228 | 0,77 mp | 0,04 mp |
| Test / Táblázat | 2 833 | 0,87 mp | 0,04–0,47 mp |
| Test / Szöveg, formák | 2 264 | 0,80 mp | 0,44 mp (a címsorok maradnak) |

Fontos tapasztalat: **az első kirajzolt betű maga ~0,4 mp** (a librsvg ekkor tölti be a betűkészletet; üres rajz:
0,03 mp). Ezért ahol egyetlen olvasható cím is marad, ott a nyereség kisebb; ahol minden szöveg kimarad, ott a
bélyegkép 5–20-szor gyorsabb. A WebP-tömörítés (0,02–0,03 mp) nem számít.

A szűrő maga (Swift, debug build) 1000 dobozos, 1,1 MB-os rajzon 0,14 mp; a bélyegkép így együtt 0,55 mp
(`largeSheetThumbnailSkipsItsText`).

## Hogyan működik

`PreviewRaster.withoutSmallText` (Sources/ThinkCore/PreviewRaster.swift), a `thumbnail(source:to:)` hívja a lap
előnézeti rajzára:

- Egy menetben olvassa a rajzot (XML-elemző nélkül, bájtokon), és követi az öröklött betűméretet, -vastagságot és
  nagyítást.
- **Soronként dönt:** a szöveg sorai a `<text>` felső szintű, saját helyű (`x` és `y`) `<tspan>`-jai (bennük a
  kiemelések beágyazva). Ha minden sor apró, az egész `<text>` kimarad; ha nem, csak az apró saját helyű sorok. Így a
  dobozban a nagy címsor megmarad, a törzsszöveg kimarad. A saját hely nélküli (folytatólagos) sor marad.
- Csak a saját rajzolónk képét bántja (`class="passive-canvas"` a gyökérben); más SVG (feltöltött előnézeti kép)
  változatlan, mert ott a betűméret stíluslapból is jöhet.
- Az előnézeti SVG, a letöltött SVG és a szerkesztő nem változik: csak a bélyegkép.

## Halvány vonal az elhagyott szöveg helyén (kész, 2026-12-11)

Az elhagyott sor helyén lekerekített, halvány sáv áll (`PreviewRaster.withoutSmallText`, `greeking` csoport, 0,4-es
átlátszatlanság), hogy a doboz ne tűnjön üresnek: a sor színével, a szöveg igazítása (`text-anchor`) szerint, a
betűméret 45%-a magasan, hossza a betűszám × méret × 0,52 (félkövérnél 0,58). A forgatott szöveg sávja a forgatással
együtt áll. Ára: 1000 dobozos lapon a szűrő ~0,14 → ~0,22 mp, a teljes bélyegkép ~0,6 → ~0,77 mp (a sávok rajzolása).

## Nyitott

- A megmaradó szöveg fix ára (~0,4 mp betűkészlet-betöltés) csak egy állandóan futó rajzolóval tűnne el (pl. a librsvg
  könyvtárként, nem külön folyamatként) – nagyobb munka.
