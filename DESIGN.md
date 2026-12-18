# ThinkNodes – tervezési irányelvek

A témák és a szerkesztő megjelenésének közös elvei. A témafájl mezőinek leírása: `server/docs/themes.md`.

## Színek

Az irányelv az új témák kiindulópontja; indokolt esetben (pl. monokróm terminál, kötött márkaszínek) egy téma eltérhet tőle.

### Paletta: 4 szürke + 20 szín

- **4 szürke vagy deszaturált szín**, világostól a sötétig.
- **20 fő szín**: a spektrum tíz árnyalata, mindegyik egy **világos** és egy **sötét** változattal.
- **Sorrend** (a témafájlban is ez, a színválasztó a fájl sorrendjét mutatja), hogy az 5 oszlopos rácsban minden oszlop egy árnyalat legyen:

| Sor | 1 | 2–5 |
|---|---|---|
| 1. | vászon vagy automatikus szín (ikon) | a 4 szürke |
| 2. | | a spektrum első fele, világos változat |
| 3. | | ugyanaz az öt árnyalat, sötét változat |
| 4. | | a spektrum második fele, világos változat |
| 5. | | ugyanaz az öt árnyalat, sötét változat |

- A világos és a sötét változat különbsége ránézésre látszik; a „világos” lehet halvány (alatta az élénk) vagy élénk (alatta a mély).
- Kétmódú témában minden színnek van nappali (`light`) és esti (`dark`) értéke. A halvány szín este mély árnyalat, hogy a doboz ne világítson a sötét vásznon; az élénk szín mindkét módban ugyanaz.
- Azonos számú szín minden palettában ugyanazt az árnyalatcsaládot jelenti, így palettaváltáskor a kék doboz kék marad. Megszűnt szín sorszáma az `aliases` listában a legközelebbi színre mutat.

### Vászonszínek: külön paletta

- A munkalap háttere nem a paletta színe: a témának külön vászonszínei vannak (`canvases`).
- Egy vászonszín nappali / esti pár, vagy egyetlen egységes szín, ha a témának nincs külön világos és sötét módja (pl. Blueprint).
- Témánként **legalább egy**; az alaptémában **négy**, a palettával összehangolva: Semleges, Meleg papír, Hűvös kék, Zsálya.
- A vászonszín visszafogott (alig telített), hogy a paletta minden színe elváljon tőle.

### Színválasztó

- Nincs „alapértelmezett szín” kapcsoló. Az új doboz az utoljára létrehozott doboz színét kapja, üres lapon a téma dobozszínét.
- **Doboz:** az első gomb vászon ikon a munkalap mostani vászonszínével; az ilyen doboz a háttér átállításakor is a vászonnal egyezik. A kerete mindig elválik a vászontól.
- **Szabad szöveg, vonal, csomópont:** itt a vászonszín nem látszana, ezért az első gomb az **automatikus szín**, amely a vászonhoz igazodva mindig olvasható.
- **Keret nélkül** egyetlen kapcsoló (se keret, se háttér). Bekapcsolva a színválasztó a szöveg színét állítja; kikapcsolva a háttér a korábbi színével jön vissza.

### Betűszín

- Kitöltött dobozon automatikus, a módját a téma adja (`graphics.ink`):
  - `contrast` (alap): a téma világos vagy sötét tintája, amelyik jobban olvasható;
  - `tonal` (Blueprint): a doboz színével azonos árnyalat, sötétebben vagy világosabban, legalább 6:1 kontraszttal.
- Kézzel felülírható (Tulajdonságok panel, `/szövegszín`, MCP `text_color`); a megadott `#rrggbb` pontosan úgy látszik.
- Automatikus betűszínnél a kontraszt legalább 4,5:1.

## Fájlok a munkalapon

- **Egy munkalapon ugyanaz a fájl csak egyszer szerepelhet.** Minden fájldobozra igaz (szöveg, táblázat, dokumentum, hang): a doboz magát a fájlt mutatja, két doboz ugyanazt szerkesztené.
- Ezért a fájldoboz nem klónozható, nem készül belőle példánymásolat, és nem illeszthető be ugyanarra a lapra. A helyi menüben nincs rá gomb, a billentyűs műveletek rövid üzenetet adnak.
- **Kivétel a kép (bitmap és SVG):** csak megjeleníti a fájlt, ezért több példányban is a lapra tehető (klónozás, beillesztés, beszúrás). Az MCP `place_file` ismételt hívása továbbra is a meglévő dobozt adja vissza.
- Szabad: kivágva áthelyezni, és másik munkalapon is megmutatni.
- Új funkció (beszúrás, importálás, MCP-eszköz) a meglévő dobozt mutassa meg, ne tegyen fel másodikat.
- Nem fájldoboz a grafikon és a `.web` oldal doboza.

## Felugró panelek: bezárás

- **Minden felugró panel bal felső sarkában X bezáró gomb áll**, mellette a panel címe (párbeszédablak, Tulajdonságok, vászonpanel, Megjelenés, Csevegés, Előadás indítása).
- Közös elem: `server/Public/panel-close.js` (`closeHeader` a natív ablakokhoz, `closeProps` / `closeIcon` a Vue-s panelekhez), az ikonkészlet `close` jele, halvány szín, rámutatásra kiemelve.
- Az X ugyanazt teszi, mint az Esc (foglalt ablak, pl. feltöltés közben, nem zárható be); a jobb oldalra, a fejléc végére nem kerül bezáró gomb.
- Ha az X mellett a „Mégse” csak bezárna, elhagyható; a „Mégse” akkor marad, ha a gombsorban a választás része.
- A panel a tartalmához méreteződik, nem nagyobb a szükségesnél.
- A panelen kívülre kattintás is bezárja (mint az X); a háttér egységesen 70%-osan átlátszó sötétítést kap (`dialog::backdrop`).
- Megerősítő ablakban az Enter az első (kiemelt) gombot nyomja meg, a Tab a következő gombra lép; a végleges (törlő) gomb piros.
- A szűrő- és szövegmezőkben az Esc lépcsőzetes: előbb törli a beírt szöveget, üresen leveszi a fókuszt, fókusz nélkül bezárja a panelt.

## Fókuszkeret

- Egységes: legfeljebb 2 px vastag, élénk, világos szín (`--focus-ring`), a keret pontosan az elem méretén belül marad (`outline-offset: -2px`), nem lóg rá más gombra vagy szövegre.

## Fájlböngésző: lapszám

- A fájl és a .web oldal sorának végén `[n]`: hány lapon szerepel a projektben (a rejtett lapokkal együtt); ha csak egyen, nincs jel; ha egyiken sem: `⌀` (zárójel nélkül). Külön oszlop nincs.
- A lapon már szereplő, egy lapra csak egyszer tehető fájl (a képen kívül minden) sora halvány, nem választható („már a lapon van”).
- A munkalapok a `.thnode` kiterjesztéssel látszanak; a Files panelből is beilleszthetők, linkes dobozként.
- A megnyitott lap élőben számít (a még nem mentett változással), kiemelt színnel, ha ezen a lapon is szerepel; a többi lap a szerver indexéből (`UsageIndex.swift`).

## Helyi menük: a sorok rendje

Minden doboz helyi menüje ugyanazt a sorrendet követi (`server/Public/quick-tools.json`); új gomb a jelentése szerinti sorba kerül, az üres sor kimarad.

1. **Ami a dobozon kívül látszik:** megjegyzés, név, ShowName.
2. **A tartalom formázása:** automatikus / kézi méret, betűtípus, sorkizárás, nagybetű, igazítás.
3. **A doboz megjelenése:** mindig a szín az első, utána keret, forma, animáció, kiemelés.
4. **Az adott doboz saját műveletei:** példánymásolat, szerkesztés, nyers nézet, táblázat, grafikon, struktúra.
5. **Utolsó sor:** elöl a Tulajdonságok, a végén a Törlés.

- Egy sorban legfeljebb 6 gomb áll, a többi új sorba kerül.
- Ugyanaz a funkció minden dobozon ugyanazzal az ikonnal és bekapcsolt állapotban ugyanazzal a kiemeléssel jelenik meg.
