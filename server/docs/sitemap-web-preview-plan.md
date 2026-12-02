# .web képek az oldaltérkép vásznán – terv (2026-12-02, elkészült)

## A hiba oka

Az oldaltérkép vászna a lap rajzát `<img src="/api/preview/…">`-ként mutatja (sitemap.js). Egy képként betöltött SVG
a böngészőben **semmilyen külső erőforrást nem tölt be** (biztonsági szabály, minden böngészőben), csak a fájlba
ágyazott `data:` címeket.

A `/api/preview` rajza ezért a `Model.swift` `embeddedImages` függvényében beágyazza a képeket, de csak ezeket:
- a képdobozok fájljait;
- a YouTube-bélyegképeket;
- a laplinkes előnézet-dobozok bélyegképeit.

A .web dobozok képe kimarad:
- a doboz saját pillanatképe (`/api/web-snapshot/…?id=…`);
- a .web közös előnézete (`<web címe>_tn-preview?w=…&h=…`).

A külső linkek előnézete (`/api/link-preview?url=…`) ugyanígy kimarad.

A letöltött SVG (`/export/svg`, Server.swift `selfContainedSVG`) minden saját címet belső kéréssel tölt le és beágyaz,
ezért abban a kép látszik.

## Javasolt megoldás (A): beágyazás az `embeddedImages`-ben

A meglévő út bővítése, Swiftben, JS nélkül. A szerver nem renderel, csak a kész képfájlt olvassa.

1. **.web pillanatkép.** A `webSnapshotImage(webSnapshotBase(lapfájl, node))` fájl (WebP/PNG) `data:` címként kerül a
   rajzba.
2. **.web közös előnézet.** A `WebScreenshot.find(in: könyvtár, size:)` kész képe kerül be, a doboz méretéhez
   (`webPreviewBoxSize`). Ha még nincs kép, a hivatkozás marad, és a keret üres; ez a mai állapot.
3. **Link-előnézet** (külső URL): a `LinkPreview` gyorsítótárában már meglévő kép kerül be. Ez opcionális, ugyanazzal a
   mintával.
4. **Méretkorlát.** Ugyanaz a keret, ami ma: elemenként legfeljebb 1,5 MB, összesen 6 MB. Ami ezen túl van,
   hivatkozás marad.
5. **Gyorsítótár.** A rajz gyorsítótára ma csak a lapfájl és a laplink-bélyegképek idejét nézi.
   - A pillanatkép cseréje a lapot is menti (`webSnapshot` változat), ezért azt a mai ellenőrzés elkapja.
   - A .web közös előnézete viszont a lap nélkül is frissülhet (új weboldal-változat). Ezért a beágyazott
     képfájlok idejét is bele kell venni a frissességi feltételbe, ahogy a `links.allSatisfy` teszi.
6. **Jogok.** A gyorsítótárazott rajz a lap olvasóinak közös. Csak olyan kép kerülhet bele, amit a lap minden olvasója
   láthat.
   - A .web és a lap egy projektben van, ezért a jog ugyanaz.
   - A zárolt .web-nél (`unlocked ? … : nil`) nincs kép, ma sem.

**Hatás.**
- A kártyák bélyegképe (PreviewRaster) ugyanebből a rajzból készül, így azokon is megjelenik a .web képe.
- A rajz nagyobb lesz (dobozonként jellemzően 50–300 KB WebP), de a 6 MB-os keret véd.

## Elvetett utak

- **B) `<object>` / beágyazott SVG az `<img>` helyett.** A külső képek betöltődnének, de a rajz interaktív
  dokumentum lenne: szkriptek, linkek, saját méretezés. A megtekintő keret egyszerűsége és a teljesítmény elveszne.
- **C) A szerver maga rajzolja raszterbe.** A szerveren nincs böngészős renderelés (no-js szabály), és nem is kell,
  mert a kép már kész fájlként megvan.

## Teszt

WorksheetTests: egy pillanatképes .web doboz `/api/preview` rajzában `data:image/webp;base64` legyen, a
`/api/web-snapshot` cím ne.

## Megvalósítás (2026-12-02)

- `Model.swift`: a `webImagesLocked` gyűjti össze a lap .web dobozainak képét. A pillanatkép a `.tn-web/<lap>~<doboz>.webp|png`, ennek híján a .web előnézete
  (`WebScreenshot.imageFile`: a generált kép, a névvel keresett kép, végül bármely kép).
- A rajzba ágyazást az `embeddedImages` végzi. A 400 KB-nál nagyobb PNG, JPEG és WebP képből kicsinyített WebP-másolat készül
  (`.tn-web/<lap>~<doboz>.embed.webp`, a doboz szélességének kétszerese, legfeljebb 1600 px, `PreviewRaster.shrink`, `cwebp`).
  - A másolat a bélyegképek mintájára a záron kívül készül.
  - Ha nem sikerül, 10 percig nem próbálja újra; addig az 1,5 MB alatti eredeti kerül be.
- A rajz gyorsítótára akkor is újra készül, ha a beágyazott kép újabb nála.
- A `/api/preview` ETag-je továbbra is a lap revíziójához kötött. Ha a .web előnézete a lap mentése nélkül változik, a böngésző a régi rajzot
  mutathatja a következő lapmentésig vagy szerverindulásig.
- Teszt: WebPresentationTests `clientWebPreviewsSnapshotsAndAnchors`.
- Utólag (2026-12-02): a .web képének forrása megjegyezve (`webPreviewSource`): a mappabejárás csak a .web mappa vagy a szülője változásakor fut újra, így a frissesség-ellenőrzés kérésenként csak néhány fájlidő. Kérésenként legfeljebb 8 kicsinyítés (`thumbnailBatch`); a többi a következő kérésekkel készül el.
- A fej nélküli Chromium kódja és telepítése törölve; a kicsinyítéshez csak `cwebp` kell (`libwebp-tools`).
