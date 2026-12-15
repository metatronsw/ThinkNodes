# A Test és a ThinkDemo projekt újragenerálása

A két projekt teljes egészében generált. A forrásuk a `server/tools/demo` mappában van, a `projects/` alatti példány csak a
generálás eredménye. **Változtatni mindig a generátorban kell**, a szerkesztőben tett módosítást a következő generálás
felülírja.

**A két projekt a belső tesztelés és a teljesítménymérés közös alapja, ezért módosítani nem szabad őket** (README
„Belső tesztelés”, PERF.md): ami mégis módosítja őket (mérés `drag` forgatókönyve, kézi próba), utána újragenerálás.
A generálás determinisztikus: ugyanabból a generátorból mindig ugyanaz a projekt lesz.

- **Test** (`projects/test`): funkciónként egy próbalap magyarázó dobozokkal és nyilakkal, valamint a `perf` mappa
  teljesítménylapjai (1000 doboz, 300 összekötött doboz, 300 doboz animációkkal).
- **ThinkDemo** (`projects/thinkdemo`): a bemutató főlap, a `Themes` mappa (minden témának saját lap) és a `Manual` mappa
  (a fő felületek képe a gombok és gyorsbillentyűk magyarázatával), valamint bemutató Chat- és Log-tartalom.

## Röviden: teljes újragenerálás

Minden parancs a `server/` mappából indul. Egyszerre csak egy szerver fusson, a 8888-as porton.

1. **Manual-képek** (csak ha a felület változott, lásd lent). Kell hozzá egy futó, tesztmódú szerver, amelyen a két
   projekt már megvan:
   ```bash
   ./run.sh --port:8888 --test
   node tools/demo/capture-ui.mjs
   ```
2. **A szerver leállítása**, majd a projektek megírása:
   ```bash
   python3 tools/demo/make-demo.py
   ```
3. **A szerver újraindítása tesztmódban**, majd az előnézetek és a weboldalképek elkészítése:
   ```bash
   ./run.sh --port:8888 --test
   node tools/demo/warm-pages.mjs
   ```
4. Ha végzett, a szerver mehet vissza normál módba.

A `make-demo.py` a szerver leállított állapotában fut, mert a futó szerver memóriájában maradt lapok
felülírhatnák az újakat. A `make-demo.py` mindkét projektet újraírja – a Test nem generált, témánkénti próbamappái (pl. `test/gorgetes`,
`test/web-live`, a laponkénti beállításaikkal és főlapjukkal együtt) megmaradnak, minden más korábbi tartalom, a szerkesztőben
tett változások, az előnézetek és a pillanatképek elvesznek. Ezért kell utána mindig a `warm-pages.mjs`.

## Mi változott → mit kell futtatni

| Változás | Futtatandó |
| --- | --- |
| Egy lap tartalma, elrendezése, szövege (`test_project.py`, `demo_project.py`) | 2. és 3. lépés |
| Generált képek, hangok, kódfájlok (`assets.py`) | 2. és 3. lépés |
| Bemutató Chat- vagy Log-tartalom (`demo_activity.py`) | 2. lépés (a 3. nem kell) |
| A Manual cetlijeinek szövege, iránya, kivágása (`manual-spec.json`), új Manual-lap | 1., 2. és 3. lépés |
| A program felülete (gombok, menük, ikonok, `Public/ui-names.json`, `docs/hotkeys.json`) | 1., 2. és 3. lépés |
| Új téma vagy paletta, a rajzolás változása (szerver) | 2. és 3. lépés; a Manual-képek csak akkor, ha a felületen is látszik |
| A LiquidGlass lap | a `tools/demo/liquidglass` mappa, utána 2. és 3. lépés |

A Manual-képek nem frissülnek maguktól: ha a felület változik, a Manual lapjai a régi képet mutatják, amíg az 1. lépés
le nem fut.

## A generátor fájljai (`server/tools/demo`)

| Fájl | Szerepe |
| --- | --- |
| `make-demo.py` | Belépési pont: megírja a két projektet, a Chat- és Log-tartalmat, a Test projektben engedélyezi a `.web` oldalak minden lehetőségét. Paraméter: az adatkönyvtár (alapból `../projects`). |
| `lib.py` | Közös segédek: `Project`, mappa, lap, doboz, vonal, csomópont, link, fájl, táblázat; a `.web` oldalak projektengedélye (`allow_webs`) és takarítás. |
| `test_project.py` | A Test projekt lapjai és a `perf` mappa. |
| `demo_project.py` | A ThinkDemo főlap és a `Themes` lapjai. |
| `manual.py` | A `Manual` mappa: a felületek képe, körülötte a cetlik és a gombokra mutató nyilak; a gyorsbillentyűk táblázatai. |
| `manual-spec.json` | A Manual lapjainak szövege: cím, bevezető, és cetlinként a hivatkozott elem (`ref`), a cím, a szöveg, a billentyű, az oldal (`side`). |
| `demo_activity.py` | A ThinkDemo `.chat.jsonl` fájlja és Log-bejegyzései (kitalált szereplők: anna, bence, csilla, dani). |
| `assets.py` | Generált képek, hangok, PDF, kódfájlok. |
| `liquidglass/` | A LiquidGlass lap forrása (a lap, a `media.json` és a fájljai), az egykori `liquidglass` projektből mentve. |
| `capture-ui.mjs`, `ui-snapshot.js` | A felületek vektoros képe Chrome-ból (`.build/manual-capture/<lap>.svg`), és a gombok helye (`.json`). |
| `warm-pages.mjs` | Minden lap megnyitása világos és sötét módban (előnézetek, struktúra-konténerek), a `.web` képek elkészítése. |

## A lépések részletei

### `capture-ui.mjs` (Manual-képek)

- Valódi Chrome-ban nyitja meg a felületeket (főoldal, oldaltérkép, szerkesztő, helyi menü, vászonbeállítások, Log, Chat,
  Fájlok, Admin), és vektoros SVG-be menti őket a `.build/manual-capture` mappába. Egy-egy lap újrafényképezése:
  `node tools/demo/capture-ui.mjs editor,log`.
- A helyi neveket és útvonalakat kitalált nevekre cseréli (a `REPLACE` / `MASK` szabályok a fájl elején). Ha új
  felhasználó vagy projekt jelenik meg a helyi adatokban, ide is fel kell venni.
- A cetlik a `manual-spec.json`-ban az elemre hivatkoznak: szöveg (`text`), CSS-választó (`sel`), vagy kézzel megadott
  pont (`pt`) vagy téglalap (`rect`). Ha egy hivatkozott elem nem található, a cetli kimarad a lapról: a felület
  változása után érdemes megnézni a Manual lapjait.
- A `.build` mappa nincs a gitben: új gépen vagy takarítás után a `make-demo.py` előtt az 1. lépés kell, különben a
  Manual lapjai kép nélkül készülnek.

### `make-demo.py` (projektek)

- Leállított szerverrel fut. A Test projekt beállításában (`.settings.json`, `webAllow`) mindent engedélyez a `.web`
  oldalaknak, mert szkriptes `.web` oldal csak a projekt engedélyével fut.
- A dobozok azonosítója `[a-z0-9-]`, legfeljebb 64 karakter; a doboz mérete 64–4096 × 40–4096; a csomópont 4–128 méretű,
  és legalább két vonal kell hozzá. A doboz `pos` mezője a doboz **közepe**.
- A szabad végű vonal (az egyik vége a vásznon van) minden doboz mögé kerül. Ezért a Manual nyilai a kép fölött egy
  kerethez vagy egy csomóponthoz futnak, nem szabad véggel érnek a képre.

### `warm-pages.mjs` (előnézetek, képek)

- Futó, tesztmódú szervert kér; csak azokat a lapokat nyitja meg, amelyeknek még nincs előnézete. Egy projekt:
  `node tools/demo/warm-pages.mjs test`. Lapváltás utáni várakozás: `TN_WAIT=5000` (ms).
- A szkript nélküli `.web` mappába Chrome-képernyőképet tesz (`preview.png`).
- Az élő `.web` dobozról (Test / LiveWeb) pillanatképet készít: rákattint a dobozra (az élő ablak csak kijelölt dobozon
  indul), visszakapcsolja a CSP-t (a próba-Chrome alapból kikapcsolja, homokozó nélkül az ablak nem töltődik be), és a
  lap bezárása előtt megvárja a mentést. A kimenet utolsó sora mutatja, elkészült-e:
  `pillanatkép: /test/?page=liveweb web-live s…`.

## Ellenőrzés

- Egy lap exportja: `http://localhost:8888/export/svg/test/liveweb?mode=light` (mappában lévő lap:
  `…/export/svg/thinkdemo/manual/szerkeszto`). Képpé alakítva: `rsvg-convert -w 1300 lap.svg -o lap.png`.
- Az oldaltérképen (`/test/?map`, `/thinkdemo/?map`) minden lapnak van bélyegképe; a LiveWeb élő dobozán az oldal képe
  látszik, nem az „Élő weboldal – nincs elérhető előnézet” felirat.

## Hibák és buktatók

- **„Már fut próba-Chrome”**: egy korábbi próba Chrome-ja maradt nyitva, vagy egy másik munkamenet is próbát futtat.
  Ha a sajátunk maradt nyitva, be kell zárni; ha egy másik munkameneté, `TN_MULTI=1`-gyel mellette is indítható
  (egyszerre legfeljebb kettő).
- **Alvó kijelző**: a próbák elakadhatnak; `caffeinate -i node …`.
- **A `make-demo.py` futó szerver mellett**: a szerver memóriájában maradt lapok
  felülírhatják az újakat. Ilyenkor szerver leállítása, és `make-demo.py` újra.
- **Teljesítménymérés** a Test projekt `perf` lapjain: `node Tests/Perf/bench-test.mjs CÍMKE` (PERF.md). A `drag`
  forgatókönyv módosítja a lapot; tiszta állapothoz `make-demo.py` újra.
- Az éles szerverre (`/var/lib/thinknodes/Projects`) a generátor csak külön engedéllyel futtatható; a fenti lépések a
  helyi `projects` mappára vonatkoznak.
