# Képváltozatok – előre elkészített, több méretű megjelenítési képek (terv, 2026-12-14; elfogadva, készül)

## Kiindulás

- Safari a vászon képeit **minden újrafestésnél újra kibontja** (nagyítás rögzítése, kicsinyítéskor újonnan láthatóvá váló
  rész), és a kibontás ideje a fájl **képpontszámával** arányos, nem a képernyőn látható méretével (PERF.md „Pásztázás és
  nagyítás emberi mozdulatokkal”). Chrome a kibontott képet a GPU-n tartja, ott ez nem gond.
- Az első változat (`DisplayImage.swift`, `&display=1`, 2026-12-14) csak a progresszív → alap JPEG átalakítást végezte: a
  képpontszám maradt, a javulás 30–40%.
- **A Dark lapon (mért adatok):** 67 kép, együtt 22,4 MP, képenként medián 0,27 MP (hosszabb oldal medián 600, legfeljebb
  1412 képpont); minden képdoboz 140 egység széles. 5K-n (eszköz-képpontarány 2) a szükséges szélesség 280 képpont 100%-on,
  140 képpont 50%-on, 70 képpont 25%-on. A mért akadások a 100% alatti nézetekben vannak.

## Döntések (2026-12-14, a felhasználó elfogadta)

1. **Hét méretszint, kétszeres lépéssel („mipmap”):** 64, 128, 256, 512, 1024, 2048, 4096 képpont (a hosszabbik oldal),
   mindig csak az eredetinél kisebbek. A kiválasztott szint így legfeljebb négyszer annyi képpont, mint ami kell
   (átlagosan kb. kétszer). Tárhely: minden szint negyedannyi képpont, mint a fölötte lévő, az összes kisebb szint együtt
   a legnagyobbnak kb. harmada; a kis szintek 1–5 KB-osak.
2. **Minőség a méret szerint:** 64–256: JPEG 70; 512–1024: 80; 2048–4096: 85. Mind alap (nem progresszív) JPEG,
   szokásos színfelbontással (4:2:0), metaadat nélkül (az EXIF-forgatás már alkalmazva). A kibontás ideje a képpontszámtól
   függ, a minőségtől alig (10–20%) – a minőség főleg a fájlméret és a letöltés kérdése.
3. **Átlátszó kép** (PNG, WebP alfacsatornával): a szintek PNG-k (kicsinyítve). Az **átlátszatlan PNG / WebP / HEIC / TIFF**
   JPEG-szinteket kap. Animált GIF és SVG: nincs változat.
4. **A legtávolabbi nézet:** ahol a kép a képernyőn 24 CSS-képpontnál kisebb, kép helyett a kép **átlagszínével**
   kitöltött felület látszik (nulla kibontás; ilyen méretben alig különböztethető meg). Az átlagszínt a szerkesztő a 64-es
   szint betöltésekor számolja ki (1 × 1-es vászonra kicsinyítve), és megjegyzi.
5. **Feltöltéskor / első kéréskor, a háttérben készül**, a kérés soha nem vár az átalakításra: ha a kért szint még nincs
   kész, a következő kész nagyobb szint, végül az eredeti megy, és az átalakítás sorba áll (egyszerre egy kép).
6. **Az eredeti fájl érintetlen** (letöltés, export, AI, vágólap, EXIF, pontos bájtok); a változatok gyorsítótár.
7. **Eszköz: libvips** (`vipsthumbnail`, `vipsheader`; Fedora: `vips-tools`, MacPorts / Homebrew: `vips`). Ha nincs, macOS-en
   a beépített `sips` (helyi fejlesztéshez), egyébként csak a progresszív JPEG alap változata (`jpegtran`), illetve az
   eredeti.

## Tárolás

- Az adatmappa `.display-images/<kulcs>/` mappája, a kulcs **a tartalom SHA-256-ja** (átnevezett, áthelyezett, másolt kép
  ugyanazt kapja). Benne: `64.jpg` … `4096.jpg` (átlátszónál `.png`), `full.jpg` (progresszív JPEG veszteségmentes alap
  változata), `info.json` (méret, átlátszóság, a kész szintek – ez jelzi, hogy az előkészítés kész).
- Az út + méret + módosítási idő → tartalomkulcs párosítás a memóriában van (a fájl újraolvasása nélkül).
- Ritkítás: 30 nap használat nélkül a kép mappája törlődik (a használatot az `info.json` naponta frissített ideje jelzi).

## Kérés

- `GET /api/attachment/<lap>?inline=1&name=<fájl>&display=<képpont>`: a legkisebb kész szint, amely legalább ekkora;
  ha nincs ilyen (a kép kisebb, vagy nagyobb kell 4096-nál), a `full.jpg` vagy az eredeti. `display=1`: a teljes méret
  (`full.jpg` vagy az eredeti) – az első változattal kompatibilis.
- A válasz `Content-Type`-ja a ténylegesen küldött fájlé (PNG-forrásból JPEG-szint is lehet).

## Szerkesztő

- A szint a nézet **rögzített** nagyításából számol (mozdulat közben nincs csere): a doboz hosszabbik oldala ×
  nagyítás × eszköz-képpontarány, felfelé a következő szintre kerekítve. A nagyítás kettő hatványaira kerekítve
  figyelt, így a képek csak szinthatár átlépésekor kapnak új címet.
- **Ingadozásgátló:** élesebb kép azonnal; kisebb szintre csak akkor lép vissza, ha legalább két szinttel kisebb is elég.
- Kapcsoló a méréshez: `tnPerf.displayImage` – `false`: eredeti; `"full"`: a teljes méretű alap JPEG (az első változat);
  `"nocolor"`: szintek átlagszín nélkül.
- A szerveren rajzolt lapok (`StaticBoxes.swift`) a teljes méretű változatot kérik (`display=1`).

## Fázisok

1. **Szerver:** szintek készítése (libvips → sips → jpegtran), tartalomkulcs, háttérsor, `display=<képpont>`,
   egységtesztek. — *kész (2026-12-14), lásd lent*
2. **Feltöltés:** a szerkesztő feltöltése után sorba áll; minden más (MCP, mappa-feltöltés) az első kéréskor.
3. **Szerkesztő:** szintválasztás, ingadozásgátló, átlagszín, kapcsoló.
4. **Mérés** (a felhasználó jelzésére): `safari-human.py dark/dark` A/B (`displayImage: false` / `"full"` / szintek),
   `chrome-human.mjs`, `chrome-dragdelay.mjs`.
5. **Telepítés:** `install.sh`, `update.sh` (Fedora: `vips-tools`), README, PERF.md.

## Nyitott

- A meglévő képek előkészítése most az első megtekintéskor történik (a lap első megnyitásakor még az eredetiek
  látszanak); egy indításkori, alacsony prioritású bejárás később jöhet, ha kell.
- Ha a szerkesztő kis szintről vált nagyobbra (nagyítás után), egy pillanatig a kisebb kép látszik nagyítva, amíg a nagyobb
  betöltődik.
- Az átlagszínes felület a képdoboz keretét és kijelölését nem változtatja; csak a kép helyén van.
- Gyorsabb formátum: a JPEG-nél gyorsabban kibontható, mindkét böngészőben működő tömörített formátum nincs (WebP hasonló
  vagy lassabb, AVIF lassabb, JPEG XL csak Safariban). A tömörítetlen BMP kibontása szinte csak másolás, a 64–128-as
  szinteken mérhető volna (a fájl 10–50 KB); a valódi ugrást a kibontott kép megtartása adná (vászon + `ImageBitmap`),
  ez a képdobozok rajzolásának átépítése volna.
