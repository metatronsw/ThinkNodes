# .web doboz: élő ablak, kép és memória újragondolása – terv (2026-12-04)

Előzmény: `web-elo-ablak-plan.md`, `web-alvo-allapot-plan.md`, `web-kepek-plan.md`. Ez a terv a felhasználó 2026-12-04-i
visszajelzésére készült; megvalósítás csak jóváhagyás után.

## A panaszok és az okuk

| Tünet | Ok a mai kódban |
|---|---|
| Élő módból visszaváltva a doboz villan, változik a betű és a sorköz, eltűnik a belső kép | A kijelölésből kikerült ablak **felfüggesztve rejtve van** (`.web-live.parked`, `visibility: hidden`), a doboz helyette egy **újrarajzolt képet** mutat (`captureLocalView`: az oldal DOM-ja SVG `foreignObject`-be csomagolva, canvasra rajzolva). Ez nem a böngésző valódi képe: a betűk, sorközök, képek másképp (vagy sehogy) jelennek meg. |
| A pillanatkép / előnézet sokszor nem jelenik meg, vagy hiányzik róla a belső kép | Ugyanez a képkészítés (`web-snapshot.js rasterize`). Minden kép és betű külön letöltve, `data:` címre cserélve kerül az SVG-be; ha bármelyik késik vagy elbukik, hiányos a kép (ilyenkor el sem mentődik). |
| Safariban teljesen megbízhatatlan | A Safari a képként betöltött SVG-ben a beágyazott képeket és betűket késve vagy egyáltalán nem rajzolja ki; erre ma csak egy fix 600 ms várakozás van. |
| Három élő ablak a plafon? | Nem: ma legfeljebb 3 **aktív** (kijelölt) ablak fut, a többi betöltött ablak felfüggesztve a memóriában marad (legfeljebb 24, memóriakerettel). De a felfüggesztett ablak **rejtett**, a helyén kép áll – ezért látszik úgy, mintha passzív lenne. 5 perc háttérben töltött idő után minden ablak kiürül. |

A közös gyökér: **a saját kliensen is képre cserélődik az oldal, pedig az ablak ott van a memóriában.**

## Javaslat

### 1. A felfüggesztett ablak látható marad (nincs képcsere)

- A kijelölésből kikerült ablak megáll (`freeze`: animációk, rAF), egeret nem kap, de **látszik** – ugyanaz a valódi
  böngészőkép, mint élőben. Nincs villanás, nincs betű- és sorközváltás, nem tűnik el kép. Safariban is.
- Egyszerre **1 aktív** (az interaktív / kijelölt), a többi felfüggesztett. Passzív (kép) csak akkor lesz egy doboz, ha
  a memóriakeret betelt (a legrégebben használt), vagy „Animációk leállítása” mellett.
- Megszűnik: a helyi kép (`captureLocalView`, `localViews`, `liveParting`), az 5 perces kiürítés (`webAwayAfter`).
- **Kockázat (mérni kell, PERF.md):** a látható ablak kompozitor-réteg. Chrome-ban 3 futó ablakkal a pásztázás 60 fps
  volt; 8–12 látható, megállított ablakkal még nincs mérve. Safariban az oldal a szerkesztővel közös szálon fut: a
  megállítás (`freeze`) a mozdulatok alatt ma is megvan. Ha a mérés rossz, tartalék: mozdulat alatt a nem látható
  (nézeten kívüli) ablakok rejtése.

### 2. Megnyitáskor az oldalak betöltődnek

- A lap megnyitásakor az élő dobozok ablakai sorban (egyszerre egy, tétlen pillanatban) betöltődnek és felfüggesztve
  látszanak, a nézethez legközelebbiek előbb, a memóriakeretig. Addig a doboz a megosztott képet mutatja.
- Így a saját kliensen a kép csak átmeneti (betöltésig) vagy tartalék (nincs memória).

### 3. Egy megosztott kép dobozonként, a .web mappában

- **Tárolás:** a kép a .web mappa `_kepek` almappájába kerül (`oldal.web/_kepek/<lap>~<doboz>.webp` + a horgonyhelyek
  `.json` kísérője), a mai `.tn-web/` helyett. Az oldaltérképen a .web lenyitva mutatja, a „⋯” menüből lomtárba tehető.
  A mappa a weboldal fájljai között nem szolgálódik ki oldalként, és a weboldal frissítése (csere) nem törli.
- **Készítés:** a fényképezőgép gomb mindig új képet készít (felülírja az előzőt). A **Pillanatkép törlése** gomb
  megszűnt (2026-12-04, kész).
- **A böngészőben tartott saját előnézet megszűnik** (IndexedDB `thinknodes-web-previews`, rejtett ablakos
  képkészítés): az 1–2. pont után nincs rá szükség. Kevesebb kód, kevesebb hibaforrás.
- **Kép nélkül:** a .web mappa saját `preview.*` képe vagy a helyettesítő kártya (mint ma).

### 4. A megosztott kép megbízhatósága

A szerver nem futtathat böngészőt (szabály), a böngésző pedig nem ad valódi képernyőképet egy iframe-ről engedélykérés
nélkül. A kép ezért továbbra is újrarajzolás – de már csak a megosztott képhez kell (más felhasználó első pillantása,
export, oldaltérkép), nem a saját munkához.

- **Belső és közös képek:** a képkészítés előtt a híd megvárja, hogy az oldal minden képe betöltődjön
  (`img.decode()`), és a képek a már betöltött elemből kerülnek a képbe (canvasra rajzolva, azonos originről), nem
  külön letöltéssel – így nem függ a hálózattól és a bérlettől.
- **Safari:** a fix 600 ms helyett ellenőrzött rajzolás: a kész kép néhány pontját visszaolvasva látszik, kirajzolódtak-e
  a beágyazott képek; ha nem, újrapróbálás (legfeljebb 3×). Ha így sem megy, a gomb jelzi, hogy a kép hiányos.
- **Tartalék (megbeszélendő):** a gomb fogadjon el kézzel feltöltött képet is (képernyőfotó) – ez mindig pontos.

### 5. Már elkészült (2026-12-04)

- Beemeléskor a weboldal-doboz rögtön élő, és nem nyílik meg a megjegyzés szerkesztése.
- A Pillanatkép törlése gomb megszűnt.
- Kigörgetett horgony: ha a vonal oldalbeli eleme a doboz látható részén kívül van, a vonal a doboz mögé kerül
  (szerkesztő: `sunkEdges`; export: `Rendering.swift`).

## Lépések

1. Látható felfüggesztés + 1 aktív (`web-live.js liveSlots`, `editor.js allocateLive`, `LiveFrame`), a helyi kép törlése.
   Próba: `web-states-probe.mjs`, `safari-web-states.py` átírva.
2. Betöltés megnyitáskor, sorban.
3. **Mérés** (előre jelezve): Chrome + Safari, 8–12 látható felfüggesztett ablak – üresjárat, pásztázás, húzás indulása.
4. Kép a .web mappa `_kepek` almappájába (szerver: tárolás, kiszolgálás, költöztetés a `.tn-web/`-ből, oldaltérkép).
5. A saját előnézet (IndexedDB, rejtett ablak) kivezetése.
6. Képkészítés javítása (képek megvárása, Safari-ellenőrzés).

## Döntések (2026-12-04, a felhasználó jóváhagyta a tervet)

- **Kép dobozonként**, a .web mappán belül, látható fájlként: kívülről is linkelhető (a .web címén át elérhető) és az
  oldaltérképen törölhető.
- **Megnyitáskor minden élő doboz betöltődik.** Üres doboz sosem látszhat: se a szerkesztőben, se az oldaltérkép
  bélyegképén – a betöltésig a doboz képe áll ott; ha nincs kép, az első betöltés után automatikusan készül egy.
- **Kézzel feltöltött kép:** tartalék – akkor látszik, ha az oldalt nem sikerült betölteni (és ha nincs készített kép).

## Előadás: állapot-szinkron (döntés: 2026-12-04)

Csak prezentációs módban; közös szerkesztésnél mindenkinek a saját állapota marad.

- Az előadó élő ablakának aloldala és görgetése megy át (ma is: `webNav`), a görgetés **elemhez kötve** (a doboz tetején
  álló elem választója + eltolás), hogy eltérő tördelésnél is ugyanaz a rész látsszon; tartalék a képpont.
- Az előadó kattintásai és billentyűi a követő ablakában ugyanazon az elemen lejátszódnak (híd: `replay`).
- **Újraszinkronizálás** az előadónál: minden követő újratölti az oldalt, és az előadó helyére áll.

## Állás

- [x] **1. Látható felfüggesztés, 1 aktív** (2026-12-04): `web-live.js liveSlots` `loadAll`, `editor.js allocateLive`
  (`limit: 1`); a felfüggesztett ablakról nem készül kép és nem rejtődik el; az 5 perces kiürítés megszűnt. A helyi kép
  (`captureLocalView`) csak a memóriakeretből kiszoruló ablaknál maradt.
- [x] **2. Betöltés megnyitáskor** (2026-12-04): minden élő doboz ablakot kap a keretig, egyszerre legfeljebb kettő tölt.
  Chrome-próba (4 doboz ugyanarra az oldalra): megnyitás után mind `ready`, kijelölés / visszaváltás után nincs
  újratöltés (`loads: 1`), mind látható.
- [ ] **3. Mérés** – Chrome kész (2026-12-04, PERF.md „Látható felfüggesztett élő ablakok”: 12 látható ablakkal a
  pásztázás 60 fps, a húzás indulása 31 ms, az üresjárat 1% – nincs mérhető teher). Safari hátravan: a `safaridriver`
  nem indult el.
- [x] **4. Kép a .web mappába** (2026-12-04): `<oldal>.web/_kepek/<lap>~<doboz>.webp|png`, a horgonyhelyek rejtett
  kísérőben (`_kepek/.<lap>~<doboz>.json`); `Model.swift webSnapshotBase` (a régi `.tn-web/` képek az első használatkor
  átköltöznek), `carryWebSnapshots` (lap átnevezése, áthelyezése új névvel, másolása), `WebUpdate.swift replaceWeb` (a
  képek a cserélt oldallal maradnak), `WebScripts.swift walk` (a képek nem számítanak az oldal változatába: nincs
  újratöltés, a szkript-jóváhagyás marad). A beágyazáshoz kicsinyített másolat marad a lap `.tn-web/` tárában.
  Chrome-próba: a kép a `_kepek` mappába került, a címén (`/projekt/oldal.web/_kepek/…`) 200 `image/webp`, az
  oldaltérképen a .web alatt látszik (lomtárba tehető), az élő ablakok nem töltődtek újra.
- [x] **5. Saját előnézet kivezetése, automatikus első kép, kézi kép tartaléknak** (2026-12-04):
  - `editor.js autoSnapshot`: betöltött (`ready`) élő ablakról, ha a doboznak nincs `webSnapshot`-ja vagy a képe a
    szerveren már nincs meg (a horgonyhelyek kérése 404 → `snapshotLost`); tétlen pillanatban, dobozonként legfeljebb
    háromszor, a visszavonás előzménye nélkül (`setPicture` `silent`).
  - A saját előnézet (`trackWebPreview`, `ownPreviews`, `storedAnchors`; `web-snapshot.js capturePage`,
    `storedPreview`, `storePreview`) törölve; a régi IndexedDB-tár az első megnyitáskor törlődik.
  - Tartalékkép: a doboz `webManual` mezője, fájl: `_kepek/<lap>~<doboz>~kezi.webp|png`, cím:
    `/api/web-snapshot/<lap>?id=<doboz>&kind=manual`; a szerkesztőben betöltési hibánál az első, a szerver rajzaiban
    készített kép híján áll.
  - Chrome-próba: három kép nélküli doboz képe megnyitás után ~10 mp-en belül elkészült és a lapba mentődött; a
    mappából törölt kép újranyitás után pótlódott (új változat); a tartalékkép végpontja (PUT / GET) működik.
    Nincs kipróbálva: a feltöltés gomb fájlválasztója, a betöltési hiba utáni megjelenés, Safari.
- [x] **6. Képkészítés javítása** (2026-12-04): a híd a kép előtt megvárja a látható képek betöltését és dekódolását
  (legfeljebb 3 mp); `web-snapshot.js selfContained` az átmeneti hibát kétszer újrapróbálja; `rasterize` Safariban
  ellenőrzött rajzolás (kicsinyített minták, amíg két egymást követő rajz meg nem egyezik; legalább 600 ms, legfeljebb
  2,4 mp – ha nem áll be, a kép hiányosnak számít). A tervezett „kép a betöltött elemből, canvasra rajzolva” nem
  megvalósítható: a homokozós (átlátszatlan originű) oldalban a vászon szennyezett lenne – a képeket továbbra is a
  szerkesztő tölti le. Safari-próba: a törölt kép magától, hiánytalanul elkészült (belső kép, háttérkép, webbetű, vászon).
- [x] **7. Előadás: állapot-szinkron** (2026-12-04): híd `lead` / `act` / `replay`, a `nav` üzenetben `at` (a nézetablak
  tetején álló elem választója + eltolás); szerkesztő `receiveWebAct`, `resyncWeb`; szerver `WebLiveFrame` (`webNav` `at`
  és `resync` mezővel, új `webAct` keret – csak az előadótól). Chrome-próba két klienssel: görgetés, kattintás lejátszása,
  újraszinkronizálás megfelelt.
- [x] A próbák (`web-states-probe.mjs`, `safari-web-states.py`) átírva. Chrome: minden pont megfelelt. Safari: a
  kattintásos pontok nem futottak (az ablak nem volt fókuszban), a többi megfelelt.
