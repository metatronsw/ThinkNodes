# Fájlböngésző ablakok egységesítése – terv

2026-12-17. Elfogadva. Az 1. és a 2. lépés elkészült (`Public/file-browser.js`), a 3. lépés külön kör (TODO.md).

## Hol volt fájl- vagy mappaválasztó a terv előtt

### A szerkesztőben

| # | Hol nyílik | Mire való | Kód | Kinézet, működés |
|---|---|---|---|---|
| 1 | Vászonpanel: „Beillesztés – Tallózás” | meglévő fájl vagy .web a vászonra | `file-browser.js` `openFileBrowser` | mappánként lépked; közös könyvtár, lomtár, jobb gombos „Publikus jog”; kattintásra azonnal választ |
| 2 | Új táblázat és „Tartalom cseréje fájlból” → „fájl a projektből” | CSV / TSV kiválasztása | ugyanaz | ugyanaz az ablak, „Beillesztés” címmel; minden fájlt mutat, a rossz típus csak választás után ad hibát |
| 3 | Tulajdonságok panel: link létrehozása | munkalap, .web vagy külső cím | `openFileBrowser(…, {link: true})` | ugyanaz a lista, felül webcím mező |
| 4 | Vászonmenü: „Új fájl létrehozása”, `/újfájl` | célmappa, név, formátum | `file-browser.js` `createFileDialog` | ugyanaz a lista, alul név és formátum, „Új mappa” gomb |

Vagyis a szerkesztőben négy belépési pont van, de csak két ablak. A 2. előtt még egy külön kérdőablak is áll
(`table/table-files.js` `askNewTable`, `askReimport`).

Az operációs rendszer saját fájlválasztója nyílik a feltöltéseknél (fájl, mappa, CSV a gépről, .web frissítése, csomag).
Ezeket a böngésző adja, nem egységesíthetők.

### A szerkesztőn kívül

| # | Hol | Mire való | Kód | Eltérés |
|---|---|---|---|---|
| 5 | Oldaltérkép: lap „Áthelyezés…” | célmappa | `sheet-move.js` `chooseFolder` | lapos lista rádiógombokkal, nincs mappánkénti lépkedés; `/api/move-targets` |
| 6 | Oldaltérkép: fájl áthelyezése | célmappa | `sitemap.js`, `Server.swift` | `<select>` lista a menüben, szkript nélkül is működik |
| 7 | Oldaltérkép: fájlfa | fájlkezelés | `Server.swift`, `sitemap.js` | teljes oldal része, nem ablak |
| 8 | Log: `@/` javaslatok | lap hivatkozása | `log.js` `browseFolder` | gépelés közbeni lista, csak az adatforrás közös (`/api/browse`) |

## Javaslat

Egyetlen ablak (`openFileBrowser`), négy móddal. A keret mindenhol ugyanaz, csak az alsó sáv és a szűrés változik.

| Mód | Választható | Alsó sáv | Kiváltja |
|---|---|---|---|
| `insert` | fájl, .web | Mégse, Beillesztés | 1 |
| `pick` + kiterjesztések | csak a megfelelő fájl, a többi halvány | Mégse, Kiválasztás | 2 |
| `link` | munkalap, mappa, .web | webcím mező, Mégse, Link | 3 |
| `create` | mappa | név, formátum, Mégse, Létrehozás | 4 |
| `folder` (ötödik, később) | mappa | Mégse, Áthelyezés ide | 5 |

### Közös kinézet

- Cím, alatta kattintható útvonal (`projekt / mappa / almappa`) a mostani egysoros szöveg helyett, mellette „Új mappa”.
- Lista: mappák elöl, majd lapok, weboldalak, fájlok; típus szerinti ikon; a publikus jel a sor végén.
- A nem választható elem halványan látszik, nem tűnik el.
- Azonos méret és alsó gombsor: balra az állapot vagy a hiba, jobbra Mégse és a fő művelet.
- A megjelenést a `.file-browser-*` osztályok adják; a `.name-dialog` csak a névadó ablaké marad.

### Közös működés

- Egy kattintás kijelöl, dupla kattintás vagy Enter választ; mappán a kattintás belép.
- Billentyűk: nyilak a listában, Backspace egy szinttel feljebb, Esc bezár.
- Gépelésre szűrés a mostani mappában.
- Ugyanott nyílik, ahol legutóbb bezárult (a lap munkamenetében), egyébként a lap mappájában.
- A publikus jog menüje csak az `insert` módban marad; a lomtár kikerült, az oldaltérképen érhető el.

## Lépések

1. Közös ablakkeret és lista (`file-browser.js`), a négy szerkesztős mód átállítása; az `askNewTable` és az `askReimport`
   a `pick` módot nyitja szűréssel.
2. Útvonalsor, billentyűzet, szűrés, utolsó hely.
3. Az oldaltérkép „Áthelyezés…” ablaka a `folder` móddal (5). A szkript nélküli `<select>` (6) tartaléknak megmarad.

Szerveroldali változás az 1–2. lépéshez nem kell: a `/api/browse`, az `/api/folder` és az `/api/attachment` elég. A 3.
lépésnél ellenőrizni kell, hogy az áthelyezés jogai megegyeznek-e a tallózó `manageable` mezőjével.

## Döntések (elfogadva 2026-12-17, a javaslatok szerint)

- Egy kattintás válasszon azonnal (mint ma), vagy csak kijelöljön, és külön gomb erősítse meg? Javaslat: kijelölés és
  gomb, mert így minden mód egyformán működik, és nincs véletlen beillesztés.
- A lomtár maradjon a tallózóban, vagy csak az oldaltérképen legyen? Javaslat: csak az oldaltérképen.
- Az oldaltérkép ablaka (3. lépés) is része legyen az első körnek? Javaslat: külön kör.
