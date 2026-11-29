# Fájl- és munkalapkezelés: több lap egy mappában (files ág)

Tervezési leírás, 2026-11-29. A döntések a felhasználóval egyeztetve.

## Cél

- Egy mappában bármennyi munkalap (`.thnode`) lehet; a lap neve nem kell, hogy a mappa nevével egyezzen.
- A fájl nem kötelezően dobozként van a vásznon; a mappában a lapoktól függetlenül létezhet.
- Olvasható (pl. publikus) projektben a fájl közvetlen címen is elérhető: `/proj/al/kep.png`.
- Mappa címénél a mappa főlapja: amit a projekt beállítása kijelöl (megtekintő, kártya helyi menüje: „Főlap
  beállítása”), ennek hiányában a mappa legrégebbi (nem rejtett) lapja; lap nélküli mappánál mappalista (ha a projekt
  olvasható). A főlap is átnevezhető, a mappa neve nem változik.

## Döntések

1. Nincs `index.thnode`: a főlapot a projekt `.settings.json`-ja adja (`mainSheets`: mappa → lapnév), ennek hiányában
   a legrégebbi lap (`PageSettings.created`; kézzel bemásolt lapnál a fájl ideje, amelyet egy újabb lap létrehozásakor
   rögzít a szerver). A régi projektek törlődnek: átállítás, régi formák kezelése nincs.
2. A doboz törlése a fájlt nem viszi lomtárba; a fájl törlése külön, kifejezett parancs.
3. A mappalistát az láthatja, aki a projektet olvashatja (publikus: bárki; belső: tag és admin).
4. A mappába tett fájl nem kerül magától a vászonra; helyette „Fájlok a vászonra” parancs a mappalistában.
5. Állandó lapcím (2026-11-29, a „mappa címe = főlap” helyett): minden lap címe `/proj/al/Lapnev`, a főlapé is; a mappa
   címe (`/proj/al`) a főlapra irányít (megtekintő, szerkesztő: 303; API: feloldás). A mentés és a visszaállítás csak a
   kifejezett címet fogadja el (`exactSheetPath`, különben 409), így főlapváltás után sem írható felül másik lap.
6. Lap törlése csak a lapfájlt és a saját adatait viszi lomtárba; mappát külön parancs töröl.
7. A mappalista címe: `/proj/al?list`.
8. Az alapértelmezett lap kiválasztásakor a rejtett lapok kimaradnak.

## Címzés

- `WorksheetPath`: `parts` (a mappa útvonala) + `sheet` (a lapfájl neve kiterjesztés nélkül; nil: „a mappa főlapja”,
  a tároló keresi meg) + `isMain`. Kanonikus cím (`url`): mindig `mappa/Lapnev`. Közös szerkesztés, élő frissítés, Log
  mind ezt használja, így egy laphoz egy, a főlapváltástól független szoba tartozik.
- Feloldás (`WorksheetStore.sheetPath`): almappa → `<név>.thnode` a szülőben → (később) fájl. Mappánál a főlap
  (`mainSheetLocked`) → (később) mappalista.
- Lap és almappa nem viselhet azonos nevet (létrehozáskor, átnevezéskor ellenőrizve); ha mégis (kézzel), a mappa erősebb.
- Lapnévre ugyanazok a szabályok, mint egy útvonalszegmensre; a projekt gyökerében `log` nem lehet.

## Laponként tárolt adatok

| Adat | Hely |
|---|---|
| lap | `X/<lap>.thnode` (az új mappa első lapja: `X/X.thnode`) |
| mentett állapotok | `.version/<lap>/0001_….thnode` |
| csevegés | `.<lap>.chat.jsonl` |
| előnézet | `.<lap>.preview*.svg/.webp` |
| laponkénti beállítás | projekt `.settings.json`: `worksheets["al/<lap>.thnode"]` (`hidden`, `frozen`, `created`) |
| főlap | projekt `.settings.json`: `mainSheets["al"] = "<lap>"` |

A mappán belül közös marad: `mediaFiles`, `publicFiles`, `archivedFiles`, `.youtube/`, a mappa `frozen` jelzése.

## Ütemezés

1. `WorksheetPath` szétválasztása, `resolve` az útvonalakban, átállás `index.thnode`-ra, laponkénti verzió és csevegés.
2. Több lap egy mappában: létrehozás, átnevezés, törlés laponként; mappa `.settings.json` nélkül; alapértelmezett lap.
3. Vászon és fájl leválasztása (`reconcile` nem vesz fel dobozt, `update` nem visz lomtárba); kifejezett fájltörlés.
4. Közvetlen fájlcím (inline csak biztonságos típusoknál, CSP sandbox, nosniff; HTML soha nem fut); mappalista oldal.
5. Felület: Új munkalap (az aktuális mappába), Új mappa, További munkalapok, főoldal, Mappa tartalma.
6. ZIP export / import több lappal, lap nélküli almappákkal, dokumentáció.

## Állapot

- [x] 1. szakasz (2026-11-29): `WorksheetPath(folder:sheet:main:)`, `sheetPath` feloldó minden útvonalon,
  laponkénti verzió és csevegés, `linkBase` / `data-folder`.
- [x] 2. szakasz (2026-11-29): főlap a projekt beállításából, különben a legrégebbi; „Főlap beállítása” (kártya és
  vászon helyi menüje), lap átnevezése és törlése a mappa nélkül (kísérő fájlokkal, lomtárból visszaállítható),
  „Projekt átnevezése” / „Lap átnevezése”, új lap az aktuális mappába (`POST /api/sheet/<mappa>`), Új mappa, mappa
  beállításfájl nélkül, testvérlapok a „További munkalapok” között, zárolás laponként (projekt: az egész), ZIP több
  lappal és főlap-jelöléssel.
- [x] 3. szakasz: a `reconcile` nem vesz fel dobozt, az `update` nem visz lomtárba, a törlés párbeszédablaka alapból
  „Csak a doboz”; „Fájlok a vászonra” a mappalistában.
- [x] 4. szakasz (2026-11-29): `locate` (lap / lap nélküli mappa / fájl), közvetlen fájlcím (`directFile`,
  `directFileType`: kép, hang, videó, PDF, szöveg a helyén, a többi letöltés, `?download`; sandbox CSP a PDF
  kivételével, nosniff, a HTML `text/plain`; rejtett, beállítás- és lapfájl nem), mappalista (`folderListing`; lap
  nélküli mappánál magától, egyébként `?list`; a megtekintőben „Mappa” gomb). Kezelés a listából (`POST /api/folder/<mappa>`,
  `folder-view.js`): fájl átnevezése (a doboz követi), publikus jog, lomtárba; almappa átnevezése (a beállításkulcsok
  követik) és lomtárba; feltöltés gombbal vagy ráhúzással (lap nélküli mappába is); a lapkártyán „Fájlok a vászonra”
  (`POST /api/place-files/<lap>`, közös szerkesztésen át mentve).
- [x] 5. szakasz (2026-11-29): főoldali mappakártya a lap nélküli projektnek (`sheetlessProjects`), a megtekintőben az
  almappa kártyáján Mappa átnevezése / Mappa lomtárba, „Mappa tartalma” → mappalista, áthúzott fájldoboz forrása a
  forráslap mappájából (`X-ThinkNodes-Folder`); mappa- és projektátnevezéskor a laplinkek frissülnek
  (`folderLinkUpdates`, közös szerkesztésen át); nagy fájl streamelt feltöltése (`/api/folder-upload`, 4 GiB).
- [x] 6. szakasz (2026-11-29): a ZIP a lap nélküli almappákat is viszi (export és import).
- [x] Állandó lapcím (2026-11-29): `mappa/lapnév` minden lapnak, a mappa címe továbbít; kifejezett címre mentés.
