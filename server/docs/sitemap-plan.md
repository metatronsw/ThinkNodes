# Oldaltérkép-terv (2026-11-30)

Állapot: **1. lépés megvalósítva a `sitemap` ágon** (mappaoldal, JavaScript nélküli megtekintő keret, új címszabályok). A 2–4.
lépés terv. Nyitott tételek: `BUGS.md` „Oldaltérkép”.

## 1. Cél és döntések (a felhasználó kérése)

- Egy jól átlátható **navigációs oldal**, amely **JavaScript nélkül is használható**, és a szervert a lehető legkevésbé terheli.
- A megtekintő oldal elrendezése megváltozik: a lap képe nem tölti ki az oldalt. Az új oldal **oldaltérkép (fa)**.
- **Minden mappa címe érvényes oldal:** `/<projekt>/<mappa>/<almappa>` – a mappa oldaltérképe.
- **A lap közvetlen címe a szerkesztőt nyitja:** `/<projekt>/<mappa>/<lapnév>` (létező `.thnode`) → `/edit/…`, nem megtekintő.
- **A szerkesztő vendégnek is megnyílik, ha a projekt publikus – módosítás nélkül** (2. lépés; lásd 6. pont).

Az oldal részei, sorrendben:

| Hely | Tartalom |
|---|---|
| Jobb oldal, 50% | Az aktuális munkalap megtekintő módban; **JavaScript nélkül is frissül** |
| Bal oldal, felül | A Log ticketjei: csak az **olvasatlan és a kitűzött** (a Log első szekciója); kattintásra a Log nyílik meg azon a ticketen |
| Bal oldal, alatta | **Fa:** az almappák rekurzívan és a hozzájuk tartozó munkalapok, minimális információval (a kártyák formája marad) |
| Jobb oldal, a megtekintő alatt | **Letölthető fájlok** két részben: fölül a mutatott lap mappájának fájljai, vonal alatt a részfa összes többi fájlja az útvonalával |
| Legalul | Az oldal **beállításai** |

Kattintás a fában (2026-11-30): **egy kattintás** a lapra – az lesz a megtekintett lap (az almappák lapjai is, az oldal
elhagyása nélkül); a **kijelölt lapra újra kattintva**, illetve bármelyikre **duplán kattintva** a szerkesztő nyílik meg. Szkript
nélkül ugyanezt a kártya címe adja: a nem kijelölté `?sheet=<útvonal>`, a kijelölté a lap címe. A lap útvonala a kártya
`data-path`-jában van (a helyi menü – `cards.js` – ezt használja).

A Log sora egyetlen helyen készül: a szerveren (`TrackRoutes.swift` `trackRowHTML`). A Log API a ticketek mellé a kész
sort is odaadja (`rows`), a Log oldala (`log.js` `row`) ezt illeszti be, és csak a lap életében változó részeket teszi rá
(olvasatlan jele, kijelölés, eltelt idő, a nevek színe); az oldaltérkép ugyanezt a HTML-t írja az oldalba. A stílus közös
(`app.css` `.track-…`).

Szerkesztő: a fejléc útvonala a mappák oldaltérképére visz; **Vissza** (az előző oldal), **Fel** (a szülő munkalap a
szerkesztőben), a bezárás (×) a mappa oldaltérképe ezzel a lappal. A linktallózó a mappa lapjait is felsorolja.

## 2. Címek

| Cím | Mit ad |
|---|---|
| `/<mappa…>` (létező könyvtár) | A mappa oldaltérképe; jobb oldalon a mappa főlapja |
| `/<mappa…>?sheet=<lapnév>`, `?sheet=<almappa>/<lapnév>` | Ugyanaz, jobb oldalon a megnevezett lap (a mappa vagy a részfa egy lapja) |
| `/<mappa…>/<lapnév>` (létező lap) | Szerkesztő: átirányítás `/edit/<mappa…>/<lapnév>`-re. Aki nem szerkesztheti, a csak olvasható szerkesztőt kapja (`data-readonly`) |
| `/<mappa…>/<fájl>` | A mappa fájlja (változatlan, `docs/files-plan.md`) |
| `/view-frame/<mappa…>/<lapnév>` | A megtekintő keret dokumentuma (lásd 4. pont) |
| `…?list` | Átirányítás a mappa oldaltérképének Fájlok szekciójára (a régi mappalista megszűnt, 2026-12-01) |
| `…/<lapnév>?viewer=live`, `?viewer=static`, `?note=<doboz>` | A régi megtekintő / lapoldal / megjegyzésoldal (nem törlődött) |

Ütközés: ha ugyanazon a néven könyvtár és a szülőben `<név>.thnode` is van, a könyvtár nyer (eddig is így volt).

## 3. Az oldal felépítése (szerveren kész HTML, szkript nélkül teljes)

```
fejléc (siteHeader)
útvonal: projekt › mappa › almappa (mindegyik a saját oldaltérképére mutat)
┌──────────── bal ─────────────┬──────────── jobb (50%) ──────────┐
│ Log: olvasatlan + kitűzött   │ az aktuális lap címe, gombok      │
│ Fa: <details> / <ul>         │ megtekintő keret (ragadós)        │
│  • lapok kártyái             │ a lap leírása                     │
│  • almappák (összecsukható)  │                                   │
└──────────────────────────────┴───────────────────────────────────┘
Letölthető fájlok (a részfa összes fájlja, útvonallal)
Beállítások
```

- **Fa:** beágyazott `<details open>` + `<ul>`: a böngésző szkript nélkül csukja-nyitja. Mappánként: a név (link a saját
  oldaltérképére), a lapok kártyái (`.sub-preview.preview-link`: cím, kis kép, alsó sor – a meglévő forma és a meglévő
  `data-` jelzők, így a kártyák helyi menüje – `cards.js` – szkripttel tovább működik), a `.web` prezentációk linkje, majd az
  almappák. A kártya a lap címére mutat (szerkesztő); mellette kis „megtekintés” link (`?sheet=`) a jobb oldali nézethez.
- **Log:** a projekt naplójából (`TrackStore.snapshot`) a nem lomtárban lévő ticketek, amelyek olvasatlanok a kérőnek vagy
  kitűzöttek; kitűzött elöl, utána a frissebb. Link: `/<projekt>/log#<sorszám>` (a Log oldal a `#` szerint nyitja meg).
  Névtelen látogatónak nincs olvasatlan: csak a kitűzöttek. Legfeljebb 12 sor + „Teljes Log”.
- **Fájlok:** a részfa minden mappájának fájljai (a `.thnode` és a rejtett fájlok nélkül), a közvetlen fájlcímmel
  (`/<mappa…>/<fájl>`), mérettel, dátummal; más mappában lévőnél az útvonal a név mellett.
- **Beállítások:** szkript nélkül is olvasható állapot (publikus / zárt, jelszó, befagyasztás, tulajdonos; a szerkesztők neve
  csak annak, aki kezelheti), exportok (SVG, ThinkNodes, Text – sima linkek), „Mappa kezelése” (`?list`). A műveletek
  (szerkesztők kezelése, ZIP, új lap / mappa, a kártyák menüje) szkriptet igényelnek – ezt az oldal `<noscript>` jelzi.

## 4. Megtekintő keret – frissülés JavaScript nélkül

- A jobb oldalon `<noscript>`-ben egy `<iframe src="/view-frame/<lap>">`. A keret dokumentuma néhány száz bájt: a lap képe
  (`<img src="/api/preview/<lap>?drawing=1&v=<revízió>">`, link a szerkesztőre `target="_top"`) és
  `<meta http-equiv="refresh" content="1;url=/view-frame/<lap>?v=<csatorna>&rev=<revízió>">`.
- **Visszatartott kérés:** ha a kérés `v` és `rev` értéke a mostani, a szerver a választ a lap változásáig, legfeljebb
  50 mp-ig visszatartja (`PageUpdates.wait`, szál nem áll: az eseményhurkon vár). Változáskor azonnal, egyébként a lejáratkor
  válaszol. Nyugalomban nézőnként 50 mp-enként egy kérés; a lejáratkor a lap fájlja a gyorsítótárból jön.
- **A kép:** `ETag` (revízió + mód), `Cache-Control: private, no-cache`; változatlan lapnál a böngésző `304`-et kap, a több
  megabájtos kép nem megy át újra (eddig `no-store` volt).
- **Szkripttel** (fokozatos javítás, `sitemap.js`): a keret helyett sima `<img>`, az oldal a meglévő változásfigyeléssel
  (`page-updates.js`) cseréli a képet és az oldal részeit – nincs keret, nincs visszatartott navigáció.
- A keret dokumentuma saját fejléccel megy: `frame-ancestors 'self'`; az oldalak `frame-src`-je `'self'`-fel bővül.
- Ellenőrizendő (`BUGS.md`): a visszatartott navigáció alatt a böngésző a régi képet mutatja-e villanás nélkül (Chrome,
  Safari), és mutat-e közben betöltésjelzőt a lapfülön. Tartalék: időzített frissítés (30 mp) `ETag`-gel.

## 5. Szerverterhelés

- Az oldal egy zárolás alatt készül: mappánként egy könyvtárlista, a lapok a meglévő gyorsítótárból (`sheetCache`).
- Korlátok: legfeljebb 400 lap és 600 fájl egy oldalon (fölötte „… és még N” jelzés, a mélyebb mappák a saját oldalukon).
- A kártyaképek `loading="lazy"`: csak a látható kártyák képe töltődik.
- A Log sorai a napló memóriában tartott összefoglalóiból jönnek (nincs ticketenkénti fájlolvasás).
- Későbbi lehetőség (nincs megvalósítva): a kész oldal HTML-jének gyorsítótára mappa + felhasználói jogkör + változásszám
  szerint; `ETag` a mappaoldalra.

## 6. Megvalósítási lépések

1. **Mappaoldal** (kész): `folderTree` a tárolóban, `sitemapPage`, a címek átállítása, a megtekintő keret, a kép `ETag`-je,
   `sitemap.js` (frissítés szkripttel), stílus (`app.css` „Oldaltérkép”), tesztek.
2. **Csak olvasható szerkesztő** (kész, 2026-12-01): korábban a publikus projektet a vendég *szerkeszthette* is (`accessLocked`:
   `editable` = admin, tag, vagy vendég publikus projektben). Az új szabály: vendég publikus projektben **olvas**, nem ír.
   - Szerver: az `editable`-ből kikerül a vendég; a `/edit/…` olvasási joggal is megnyílik (`data-readonly`); a mentés, a
     feltöltés és a többi író végpont már ma is `editable`-t kér. A közös szerkesztés csatornája olvasóként: jelenlét igen,
     módosítás nem.
   - Kliens (`editor.js`): `readOnly` – nincs húzás, átméretezés, szövegszerkesztés, létrehozás, törlés, beillesztés, mentés;
     marad a nézet (pásztázás, nagyítás), a kijelölés, a linkek követése, az export. A panel csak megjelenít.
   - Ez viselkedésváltozás a meglévő publikus projekteknél – a `CHANGES.md`-be kerül.
3. **A régi lapoldal és mappalista kivezetése** (2026-12-01: a fájlkezelés és a feltöltés az oldaltérkép Fájlok
   szekciójában, a `?list` és a `?viewer=static` átirányít; a régi kód törlése engedélyre vár): a `?list`, a `passivePage` statikus ága és a `sheet-view.js` megszűnhet.
4. **Finomítás** (terv): a kész oldal gyorsítótára, a fa lapozása nagy projektnél, a főoldal (`/`) összehangolása.

## 7. Ami változik a meglévő viselkedésben (1. lépés)

- A mappa címe (`/<projekt>`, `/<projekt>/<mappa>`) eddig a főlap oldalára irányított; most a mappa oldaltérképe.
- A lap címe (`/<mappa>/<lapnév>`) eddig a lap oldala volt; most a szerkesztő (aki nem szerkesztheti: az oldaltérkép a lappal).
- A lap nélküli mappa címe eddig a mappalista volt; most az oldaltérkép (a mappalista: `?list`).
- A szerkesztő fejlécének útvonala és a `<noscript>` linkje a mappa oldaltérképére mutat.
