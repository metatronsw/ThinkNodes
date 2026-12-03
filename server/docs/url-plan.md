# Címrendszer (URL) – terv

2026-12-03. Döntés: „megfordított B” változat, 2–4 betűs query-kulcsokkal. Régi címek feloldása és migráció nincs: a régi
alakok a bevezetéssel megszűnnek (TODO.md, „Címrendszer”).

## Cél

- Egységes, egyszerű, átlátható címek.
- Az útvonal csak azt mondja meg, **hol** vagyunk (mappa, fájl, `.web`); a lapot és a nézetet a **query** dönti el.
- Alapból a szerkesztő jön be; az oldaltérkép, a napló és a fájllista query-re.

## A mai működés röviden (amit felvált)

| Cím | Ma |
|---|---|
| `/projekt/` | Oldaltérkép, főlap kijelölve |
| `/projekt/?sheet=lap` | Oldaltérkép, `lap` kijelölve (a mappához viszonyítva, lehet `sub/lap`) |
| `/projekt/lap` | 302 → `/edit/projekt/lap` (szerkesztő); azonos nevű mappánál a mappa nyer |
| `/edit/projekt/lap` | Szerkesztő |
| `/projekt/log`, `/projekt/files` | Napló, fájllista (a `log` és a `files` második szinten foglalt név) |
| `/projekt/mappa/fajl.pdf?download` | Fájl, letöltés |
| `/projekt/mappa/demo.web/…` | Webes oldal |

Vagyis ma a cím **típusa** dönti el a nézetet (mappa → oldaltérkép, lap → szerkesztő). Az új rendszerben ezt egységesen a
query dönti el.

## Szabályok

1. **Útvonal:** csak mappa, fájl vagy `.web`.
   - Mappa: mindig perjelre végződik (`/projekt/sub/`). Perjel nélkül 301 a perjeles alakra.
   - Fájl és `.web`: a szegmensben pont van (`kep.png`, `demo.web`). A lap- és mappanévben soha nincs pont
     (`WorksheetPath.slug`), ezért nincs ütközés.
   - Lapnév az útvonalban nem érvényes: `/projekt/masodik` 404, ha nincs ilyen mappa vagy fájl.
2. **Lap:** `?page=<név>`, a mappához viszonyítva. Hiányzik vagy üres → a mappa főlapja.
3. **Nézet:** query nélkül szerkesztő. `?map` oldaltérkép, `?log` napló, `?file` fájllista.
4. **Jelzők:** a kulcs megléte számít, az értéke nem (`?map`, `?map=1`, `?map=true` ugyanaz).
5. **A `.web/` alatti query a weboldalé:** a szerver nem értelmezi (kivétel a belső előnézeti kulcsok, lásd lent).
6. **A sorrend mindegy:** `?map&page=x` = `?page=x&map`.

## Query-kulcsok

### Navigáció

| Kulcs | Jelentés | Felváltja |
|---|---|---|
| `page` | Melyik lap (a mappához viszonyítva, lehet `sub/lap`) | `sheet`, a lapnév az útvonalban, `/edit/…` |
| `map` | Oldaltérkép a szerkesztő helyett | a mappacím alapnézete |
| `log` | A projekt naplója | `/projekt/log` |
| `file` | A projekt fájllistája | `/projekt/files`, `list` |
| `dl` | Fájl letöltése megjelenítés helyett | `download` |
| `txt` | Nagy szövegfájl külön ablakos szerkesztője (a doboz azonosítója) | `text` |
| `mode` | Világos / sötét megjelenés (marad) | – |

### Visszajelzések űrlap után

| Kulcs | Értékek | Felváltja |
|---|---|---|
| `err` | `new`, `bin`, `pack`, `set`, `chat`, `file` (+ ok), `up` | `create=error`, `trash=error`, `package=error`, `settings=error`, `chat=error`, `files=<ok>`, `sheetupload=…` |
| `ok` | szabad érték (pl. a szám, a név, `up`) | `saved`, `renamed=N`, `editors=+név`, `sheetupload=…` (siker) |

### Panelek

| Kulcs | Jelentés | Felváltja |
|---|---|---|
| `tab` | Melyik panel legyen nyitva (`set`, `pw`, `ava`, …) | `panel=settings/password/avatar` |
| `bin` | A lomtár nyitva | `trash` |
| `team` | A szerkesztők panelje nyitva | `editors` |

A `tab` értékei: `set`, `pw`, `ava` (fiók és oldaltérkép), `chat` (szerkesztő). A `bin` és a `team` később beolvadhat
a `tab`-ba (`tab=bin`, `tab=team`).

### Változatlan

- `next` (bejelentkezés utáni cél), `from` (visszacím a naplóból / fájllistáról), `path` (`/open`).
- `state`, `code`: a Google bejelentkezés kötött nevei.
- A `.web` belső előnézeti kulcsai: `state`, `w`, `h`, `s`, `live`.
- Az `/api/…` végpontok kulcsai: nem látszanak a címsorban, maradnak.
- A szerkesztő mostani `chat` kulcsa (a csevegés nyitása) beolvad a `tab`-ba: `tab=chat`.
- Mérési kapcsolók (csak a kliens olvassa, nem részei a címrendszernek, nem változnak): `tnPerf`, `bench`, `hold`,
  és a `bench` mellett a `list`. Lásd „Mérési kapcsolók (`tnPerf`)”.

## Példák

Mintaprojekt:

```
projekt/
  elsolap.thnode      ← főlap
  masodik.thnode
  kep.png
  demo.web/  index.html, style.css, img/logo.png
  sub/
    sublap.thnode     ← a sub főlapja
    harmadik.thnode
    adat.csv
    mely/
      negyedik.thnode
  csakfajl/           ← lap nélküli mappa
    leiras.pdf
```

### Szerkesztő (alapeset)

| Cím | Eredmény |
|---|---|
| `/projekt/` | Szerkesztő, a főlap (`elsolap`) |
| `/projekt` | 301 → `/projekt/` |
| `/projekt/?page=elsolap` | Szerkesztő, az `elsolap` (ugyanaz, mint `/projekt/`) |
| `/projekt/?page=masodik` | Szerkesztő, a `masodik` |
| `/projekt/sub/` | Szerkesztő, a `sublap` |
| `/projekt/sub/?page=harmadik` | Szerkesztő, a `harmadik` |
| `/projekt/?page=sub/harmadik` | 301 → `/projekt/sub/?page=harmadik` (szerkesztőben a lap saját mappája a kanonikus) |
| `/projekt/?page=masodik&mode=dark` | Szerkesztő sötét módban |
| `/projekt/?page=masodik&txt=n12` | Az `n12` doboz szövegfájljának külön ablakos szerkesztője |
| `/projekt/?page=masodik&tab=chat` | Szerkesztő, nyitott csevegéssel |
| `/projekt/?page=nincs` | 404 |
| `/projekt/?page=sub` (mappa, nem lap) | 301 → `/projekt/sub/` |
| `/projekt/masodik` | 404 (lapnév az útvonalban nem érvényes) |

Olvasási joggal a szerkesztő csak olvasható (mint ma).

### Oldaltérkép (`map`)

| Cím | Eredmény |
|---|---|
| `/projekt/?map` | A projekt oldaltérképe, a főlap kijelölve |
| `/projekt/?map&page=masodik` | A projekt oldaltérképe, a `masodik` kijelölve |
| `/projekt/sub/?map` | A `sub` oldaltérképe, a `sublap` kijelölve |
| `/projekt/?map&page=sub/harmadik` | A **projekt** oldaltérképe, a fában a `sub/harmadik` kijelölve (itt nincs átirányítás: más nézet) |
| `/projekt/?map&tab=set` | Oldaltérkép, nyitott beállítás-panellel |
| `/projekt/?map&bin&err=bin` | Oldaltérkép, nyitott lomtár, hibaüzenettel |
| `/projekt/?map&team&ok=Anna` | Oldaltérkép, nyitott szerkesztők-panel, értesítéssel |

Kártyára kattintva csak a `page` értéke változik (`pushState`). A kártya megnyitása ugyanez a cím `map` nélkül.

### Ahol nincs mit szerkeszteni

| Cím | Eredmény |
|---|---|
| `/projekt/csakfajl/` | Oldaltérkép ugyanazon a címen (nincs lap) |
| Az olvasó a főlapot nem láthatja, a mappa más lapjait igen | Oldaltérkép ugyanazon a címen |

### Fájl, `.web`, napló, fájllista

| Cím | Eredmény |
|---|---|
| `/projekt/kep.png` | A kép (inline) |
| `/projekt/kep.png?dl` | Letöltés |
| `/projekt/sub/adat.csv` | A fájl |
| `/projekt/demo.web/` | A `demo.web/index.html` |
| `/projekt/demo.web` | 301 → `/projekt/demo.web/` |
| `/projekt/demo.web/style.css` | A weboldal saját fájlja |
| `/projekt/demo.web/?page=x&map` | A query a weboldalé |
| `/projekt/?log` | A projekt naplója |
| `/projekt/?file` | A projekt fájllistája |
| `/projekt/sub/?log` | A projekt naplója (a napló projektszintű) |
| `/projekt/sub/?file` | A projekt fájllistája |

### Egyéb oldalak

| Cím | Eredmény |
|---|---|
| `/` | Főoldal; a projektkártya az oldaltérképre visz (`/projekt/?map`) |
| `/?err=new` | Főoldal, a létrehozás hibájával |
| `/account?tab=pw` | Fiók, nyitott jelszó-panellel |
| `/account?ok` | Fiók, „Mentve” értesítéssel |
| `/admin?ok=12` | Admin, „12 név átállítva” |
| `/login?next=/projekt/%3Fpage%3Dmasodik` | Bejelentkezés, utána vissza a laphoz |

## Feloldás a szerveren

Egy kezelő (`app.get("**")`) dönt, ebben a sorrendben:

1. **`.web` szegmens** az útvonalban → webes oldal (mint ma, `WebPresentationRequest`). A query érintetlen.
2. **Fájl** (az utolsó szegmensben pont van, és a mappában ilyen fájl van) → fájl, `dl` esetén letöltés.
3. **Mappa** (az útvonal létező mappa):
   - perjel nélkül → 301 a perjeles alakra (a query megmarad);
   - a nézet: `log` > `file` > `map` > szerkesztő (ha több is szerepel, ez a sorrend);
   - `page` feloldása a mappához képest: lap → az a lap; mappa → 301 a mappára; nincs → 404;
   - szerkesztőnél a `page` perjeles értéke → 301 a lap saját mappájára (`/projekt/sub/?page=harmadik`);
   - nincs olvasható lap (lap nélküli mappa, nem olvasható főlap) → oldaltérkép ugyanazon a címen.
4. Egyébként 404.

A `log` és a `file` projektszintű: almappán (`/projekt/sub/?log`) is a projekt naplója / fájllistája jön.

Átnevezett lap / mappa régi címe nem irányít át: 404 (az átnevezési feloldás a régi címekkel együtt megszűnik).

## Foglalt nevek

- Első szinten marad: `account`, `admin`, `api`, `common`, `export`, `login`, `logout`, `health`, `open`, `vendor`.
- **Felszabadul:** `edit` (első szint), `log` és `files` (második szint) – ezek a nevek lapnak / mappának is adhatók.

## Megvalósítás lépései

1. **Központi címképző (Swift):** egy függvény ad minden lapcímet, pl. `address(_ path: WorksheetPath, view:)`
   (`view`: szerkesztő, `map`, `log`, `file`) a `WorksheetPath`-on vagy mellette. Minden mai `"/edit/" + path.url`,
   `"/" + path.url`, `"?sheet="` és `"/log"` / `"/files"` összerakás ezt hívja (`Server.swift`, `TrackRoutes.swift`,
   `ThinkCore/Pages.swift`, `ThinkRender/Rendering.swift`).
2. **Útvonalak:** a `worksheetOrPresentation` az új feloldási sorrendre; az `app.get("edit", "**")` és az
   `app.get(":web-parent-0", "log" / "files")` kezelők törzse a `**` kezelő nézet-ágaiba kerül, maguk az útvonalak
   törlődnek. A `WorksheetPath.reserved` / `reservedChildren` listából kikerül az `edit`, a `log` és a `files`.
3. **Query-kulcsok átnevezése** a szerveroldali olvasásban és az átirányításokban (`err`, `ok`, `tab`, `bin`, `team`,
   `dl`, `txt`, `page`).
4. **Kliens (JS):** központi címképző a böngészőben is (pl. `Public/address.js`); átírandó helyek:
   - `editor.js`: `sitemapAddress`, a Log-gomb, a szövegfájl ablaka (`?text=`), az új lap utáni `location.assign`;
   - `sitemap.js`: a `pushState` címek (`?map&page=`), a feltöltés utáni ugrás, a `?sheet=` a csevegés-szekció kérésében
     (`/api/chat-section/…?sheet=` – API, a kulcs maradhat);
   - `cards.js`, `log.js`, `inplace-forms.js`, `account.js`, `mention-suggest.js`, `header-fit.js`, `chat.js`;
   - a szerkesztő a lapot ma az útvonalból veszi: ezentúl útvonal + `page`.
5. **Közösségi előnézet:** ma csak az oldaltérkép és a főoldal ad `og:` címkéket; a szerkesztő oldala is kapja meg
   (a megosztott laplink most a szerkesztőre mutat).
6. **Régi címfeloldások törlése** (migráció és átirányítás nélkül): `/edit/…`, `?sheet=`, `?list`, `?viewer=`,
   `?download`, `?chat`, `/projekt/log`, `/projekt/files`, az ASCII-névátállítás előtti cím (`migratedAddress`) és az
   átnevezett lap / mappa régi címe (`renamedAddress`, a hozzá tartozó átnevezési napló is).
7. **Tesztek:** a címfeloldás egységtesztje a fenti példatáblákra (mintaprojekttel), a régi alakokra 404. A mérőszkriptek
   (`Tests/Perf/*`) `/edit/<lap>` címei az új alakra (`/<mappa>/?page=<lap>`), a `PERF.md` példacímei is.
8. **Dokumentáció:** `README.md` címek szakasza, `CHANGES.md` (felhasználói változás: új címek, a régi linkek megszűnnek).

## Ellenőrzés

- Egységtesztek a feloldásra és a címképzőre (Swift).
- Böngészőben (Chrome CDP): főoldal → projekt → oldaltérkép → kártya → szerkesztő → vissza; Log, fájllista, letöltés,
  `.web`, bejelentkezés `next`-tel; vissza / előre gomb az oldaltérképen.
- Húzás indulása nem érintett (a szerkesztő kódja csak címet kap), `chrome-dragdelay.mjs` csak akkor, ha a
  szerkesztő betöltése változik.

## Döntések (2026-12-03)

1. **Főoldal kártyái:** a projektkártya az oldaltérképre visz (`/projekt/?map`).
2. **Átnevezett lap / mappa régi címe:** megszűnik a többi régi címmel együtt (404).
3. **`log` / `file` almappán:** a projekt naplója / fájllistája.
4. **Lap nélküli mappa:** oldaltérkép ugyanazon a címen, átirányítás nélkül.
5. **`chat` kulcs:** beolvad a `tab`-ba (`tab=chat`).

## Megvalósítás (2026-12-03): eltérések a tervtől, nyitott pontok

- **Átirányítások:** csak a cím alakjának javítása (a mappa és a `.web` perjeles alakja) 301; a többi (a `page` mappát
  nevez meg, a lap más mappában van, `/open`, űrlapok utáni vissza) 303, hogy a böngésző ne jegyezze meg.
- **Laplinkek:** a tárolt laplink (`NodeLink` `sheet`) célja a lemez nélkül nem dönthető el (mappa vagy lap), ezért a
  href `/open?path=<út>`; a szerver a mappa (`/projekt/sub/`) vagy a lap (`/projekt/sub/?page=lap`) címére irányít, a
  többi kulcsot (pl. a Log `node`, `x`, `y`, `k`) továbbadja. Így mutat a szövegdoboz-cím (`#object-…`) és a Log
  laplinkje is.
- **`team`:** az értéke a szerkesztők panelje után a visszajelzés (`+név` hozzáadva, `-név` eltávolítva, `!név` hiba);
  értéke nélkül csak nyitja a panelt.
- **`err` további értékei:** `sheet` (a lap műveletei), `up` és `up-part` (lapfeltöltés), `file-<ok>` (fájlművelet,
  pl. `file-invalid`; ismeretlen oknál az általános üzenet).
- **Oldaltérkép kártyái:** a kártya a lap szerkesztőjét nyitja (`href` = a lap címe); a kártya oldaltérkép-címe a
  `data-map` attribútumban; a `page`-dzsel kijelölt kártya `aria-current` (keret).
- **Fiókom oldal:** a projektkártya és az említés az oldaltérképre visz (`/projekt/?map`, a csevegésnél `#sitemap-chat`).
- **API-k:** változatlanok (útvonalban a lap, pl. `/api/worksheet/projekt/sub/lap`; a `/api/chat-section/…?sheet=` is).
  Az új lapot adó válaszok (`/api/create`, `/api/sheet`, csomag) a címet is adják (`address`), a `/api/document` az
  oldaltérkép címét (`map`).
- **Nyitott:**
  - a szerkesztő oldala még nem ad `og:` címkéket (5. lépés);
  - az átnevezési napló (`ThinkCore/Renames.swift`, `recordRenameLocked`, `renamedAddress`) a feloldás nélkül
    feleslegesen íródik: a törlése (fájltörlés) engedélyre vár;
  - `Tests/Perf/web-states-probe.mjs` és `safari-web-states.py` még az `/edit/web-live/web-live` címet használja (a
    másik munkamenet szerkeszti őket): az új alak `/open?path=web-live/web-live&tnPerf=…`.

## Mérési kapcsolók (`tnPerf`)

A `?tnPerf=<JSON>` a szerkesztő teljesítmény-kapcsolóit állítja kísérletezéshez és méréshez (`Public/editor.js`,
`perfOptions`). Ugyanez tartósan: `localStorage.tnPerf = '{…}'` a konzolban, majd újratöltés; a cím felülírja a
localStorage-et. A szerver nem olvassa, a címrendszer nem érinti. Példa: `?tnPerf={"rate":100}` – a közös mozgás
szinkronjának üteme 100 ms (alap: a szerver `motionRate` értéke, ennek hiányában 50 ms; 16–1000 között).

| Kapcsoló | Alap | Mit állít |
|---|---|---|
| `rate` | szerver / 50 | Közös mozgás küldési és lejátszási üteme (ms) |
| `motionLerp` | be | `false`: a másik gép mozdulata ugrik, nem siklik |
| `moving` | `"gesture"` | Mozgásjelző (szűrők, animációk ki): `"none"`, `"gesture"`, `"all"` (pásztázásnál, nagyításnál is) |
| `pause` | `true` | Vonalanimációk (SMIL) szünetelnek mozgás közben |
| `shield` | `true` | Húzás közben takaróréteg a vászon fölött (kurzor, találatkeresés) |
| `coalesce` | `true` | Egérmozgások összevonása képkockánként |
| `lift` | `true` | A húzott doboz `z-index`-szel emelkedik (nincs átrendezés); `optimistic: false`: azonnali foglalás nélkül |
| `grid` | `"draw"` | Háttérrács: `"draw"` (canvas), `"css"`, `"none"`; `gridPad`: a rács túlnyúlása (px, 200) |
| `overlay` | `"canvas"` | Ideiglenes rajz (vonalhúzás) helye: `"canvas"` vagy `"svg"` |
| `contentRest` | `"html"` | Tartalmas doboz nyugalmi képe: `"html"` vagy `"img"` (szerver képe) |
| `cull` | be | `false`: a látómezőn kívüli elemek sem rejtődnek el |
| `gap` | – | `"keep"`: a vonal címke-kivágása mozgás közben is marad |
| `movingLayer` | – | `"always"`: a mozgó vonalak rétege mindig létezik |
| `movingWires` | be | `false`: a húzott dobozhoz kötött vonalak nem kerülnek a mozgó rétegbe |
| `steady` | be | `false`: a transzform stílusként íródik, nem szüneteltetett animációval (Chrome) |
| `wheelCommit`, `panCommit` | 300, 400 | Görgő / pásztázás után a teljes rajz késleltetése (ms) |
| `webLive` | be | `false`: nincs élő .web ablak, csak előnézeti kép |
| `webSuspended` | 24 | A felfüggesztett (megállított, rejtett, memóriában tartott) .web ablakok legnagyobb száma (0–64; 0: azonnal kiürül) |
| `webBudget` | a gép memóriájából | A betöltött .web ablakok memóriakerete MB-ban (alapból `navigator.deviceMemory` × 100, 200–800; Safariban 400) |
| `webProbe` | ki | Mérőfelület a próbaszkripteknek (`window.__webProbe`) |
| `debugNoCursor`, `debugNoZoomLabel` | ki | Hibakereséshez: kurzorváltás / nagyításcímke ki |

Több kapcsoló együtt: `?tnPerf={"grid":"none","moving":"all"}` (a `{`, `"` kódolva is írható; kódolatlanul a
szerver „Hibás cím” oldalt adhat). Rokon mérési kulcsok: `bench=<változat>`, `hold=1`, `list=<név>` (üresjárati
mérés, `Public/bench-idle.js`).
