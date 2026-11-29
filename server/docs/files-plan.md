# Fájl- és munkalapkezelés: több lap egy mappában (files ág)

Tervezési leírás, 2026-11-29. A döntések a felhasználóval egyeztetve.

## Cél

- Egy mappában bármennyi munkalap (`.thnode`) lehet; a lap neve nem kell, hogy a mappa nevével egyezzen.
- A fájl nem kötelezően dobozként van a vásznon; a mappában a lapoktól függetlenül létezhet.
- Olvasható (pl. publikus) projektben a fájl közvetlen címen is elérhető: `/proj/al/kep.png`.
- Mappa címénél: `index.thnode` → ábécérendben az első (nem rejtett) `.thnode` → mappalista (ha a projekt olvasható).

## Döntések

1. A régi `X/X.thnode` indításkor egyszer `X/index.thnode`-ra nevelődik át (előnézet, verziók, csevegés, laponkénti beállítás kulcsa vele megy).
2. A doboz törlése a fájlt nem viszi lomtárba; a fájl törlése külön, kifejezett parancs.
3. A mappalistát az láthatja, aki a projektet olvashatja (publikus: bárki; belső: tag és admin).
4. A mappába tett fájl nem kerül magától a vászonra; helyette „Fájlok a vászonra” parancs a mappalistában.
5. Nem főlap címe: `/proj/al/Lapnev` (kiterjesztés nélkül). A főlap (`index`) címe a mappa címe.
6. Lap törlése csak a lapfájlt és a saját adatait viszi lomtárba; mappát külön parancs töröl.
7. A mappalista címe: `/proj/al?list`.
8. Az alapértelmezett lap kiválasztásakor a rejtett lapok kimaradnak.

## Címzés

- `WorksheetPath`: `parts` (a mappa útvonala) + `sheet` (a lapfájl neve kiterjesztés nélkül, alapból `index`).
  Kanonikus cím (`url`): `index` → a mappa címe; más lap → `mappa/Lapnev`. Közös szerkesztés, élő frissítés, Log
  mind a kanonikus címet használja, így egy laphoz egy szoba tartozik.
- Feloldás (`WorksheetStore.resolve`): almappa → `<név>.thnode` a szülőben → fájl. Mappánál: `index.thnode`
  → ábécérendben első `.thnode` → mappalista.
- Lap és almappa nem viselhet azonos nevet (létrehozáskor, átnevezéskor ellenőrizve); régi adatban a mappa erősebb.
- Lapnévre ugyanazok a szabályok, mint egy útvonalszegmensre; a projekt gyökerében `log` nem lehet.

## Laponként tárolt adatok

| Régi | Új |
|---|---|
| `X/X.thnode` | `X/index.thnode` (más lap: `X/Lapnev.thnode`) |
| `.version/0001_….thnode` | `.version/<lap>/0001_….thnode` |
| `.chat.jsonl` | `.<lap>.chat.jsonl` |
| `.X.preview*.svg/.webp` | `.<lap>.preview*.svg/.webp` |
| `worksheets["al/al.thnode"]` | `worksheets["al/<lap>.thnode"]` |

A mappán belül közös marad: `mediaFiles`, `publicFiles`, `archivedFiles`, `.youtube/`, a mappa `frozen` jelzése.

## Ütemezés

1. `WorksheetPath` szétválasztása, `resolve` az útvonalakban, átállás `index.thnode`-ra, laponkénti verzió és csevegés.
2. Több lap egy mappában: létrehozás, átnevezés, törlés laponként; mappa `.settings.json` nélkül; alapértelmezett lap.
3. Vászon és fájl leválasztása (`reconcile` nem vesz fel dobozt, `update` nem visz lomtárba); kifejezett fájltörlés.
4. Közvetlen fájlcím (inline csak biztonságos típusoknál, CSP sandbox, nosniff; HTML soha nem fut); mappalista oldal.
5. Felület: Új munkalap (az aktuális mappába), Új mappa, További munkalapok, főoldal, Mappa tartalma.
6. ZIP export / import (`index.thnode` és régi `X/X.thnode` is), dokumentáció.

## Állapot

- [x] 1. szakasz (2026-11-29): `WorksheetPath(folder:sheet:)`, `sheetPath` feloldó minden útvonalon, `SheetLayout.swift`
  átállítás, laponkénti verzió és csevegés, `linkBase` / `data-folder` a relatív linkekhez, csomag `index.thnode`-dal.
  Nem főlap átnevezése és törlése még 400-at ad (2. szakasz).
- [ ] 2. szakasz
- [ ] 3. szakasz
- [ ] 4. szakasz
- [ ] 5. szakasz
- [ ] 6. szakasz
