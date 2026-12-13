# Módosításalapú szinkron – mérési napló

A `server/docs/szinkron-modositasok-plan.md` fázisainak mérései, fázisonként (commitonként) ugyanazzal a készlettel,
hogy a későbbi optimalizálásnál legyen mihez viszonyítani. Új fázis: új szakasz a végére, a fázis commitjában.

## A méréskészlet

`node Tests/Perf/sync-measure.mjs "CÍMKE"` (a szerver tesztmódban a 8888-on: `run.sh --debug --http --port:8888 --test`).
Három futás, böngésző nélkül, virtuális résztvevőkkel (`Tests/Perf/virtual-client.mjs`); a próbalapok futás előtt
visszaállnak (`projects/test/perf` → `projects/test/szinkron`), a véletlen magja rögzített (`--seed=1`):

- **A:** `doboz-300` (301 doboz, 330 vonal, 106 KB), 5 résztvevő, 15 mp.
- **B:** ugyanaz „rossz hálózaton” (`net-proxy.mjs`): 80 ± 40 ms késés, megakadás átlag 4 mp-enként legfeljebb 2 mp-ig,
  WebSocket-bontás átlag 3 mp-enként; 20 mp.
- **C:** `doboz-1000` (kb. 1000 doboz, 360 KB), 10 résztvevő, 15 mp.

Minden résztvevő véletlen szabad dobozt fog meg (kijelölés), három lépésben húzza (WebSocket), leteszi (mentés), majd
elengedi; két mozdulat között átlag 400 ms szünet. A végén a szerver lapja frissen letöltve, és minden résztvevő
lapjának egyeznie kell vele (konvergencia).

Hogyan olvasd:

- **A forgalom és a darabszám a mérvadó** (bájt, kérés, ütközés): ezek a buildtől függetlenek.
- **Az időadatok tájékoztatók:** debug build, a résztvevők és a szerver ugyanazon a gépen. Hiteles időméréshez release
  build és nyugodt gép kell (előtte szólni; TODO.md).
- A „mentett mozdulat” futásonként más (a résztvevők annyit mozgatnak, amennyi az időbe belefér): az összevetéshez a
  **mozdulatonkénti forgalom** való. Ha a szerver gyorsabban végez, több mozdulat fér bele.
- Az élő mozgás kereteinek működési ellenőrzése futó szerveren (nem mérés): `node Tests/Perf/live-frames-check.mjs`.
- A régi út futtatható az új szerveren is: `--full` (teljes lap fel és le), `--upload-full` (csak a feltöltés teljes).

## Összefoglaló (összes forgalom egy mentett mozdulatra, KB)

| | A | B | C |
|---|---|---|---|
| Kiindulás (main 1.77) | 845 | 875 | 6082 |
| 2. fázis | 367 | 462 | 3033 |
| 3. fázis | 26 | 28 | 135 |
| 3b fázis | 15 | 19 | 118 |
| 4. fázis | 13 | 16 | 49 |
| 5. fázis | 13 | 16 | 51 |
| 6. fázis | 13 | 16 | 51 |
| 7. fázis | – | – | – |
| böngészős próba javításai | – | – | – |
| 8. fázis | 13 | 15 | 54 |
| laponkénti zár, olcsóbb mentés | 13 | 18 | 35 |

## Mérések

### Kiindulás: main 1.77 (8152eea) (a kliens teljes letöltéssel)

| | A: 5 résztvevő, 300 doboz | B: ugyanaz rossz hálózaton | C: 10 résztvevő, 1000 doboz |
|---|---|---|---|
| mentett mozdulat | 30 | 34 | 17 |
| összes forgalom / mozdulat (KB) | 845.4 | 874.9 | 6082.2 |
| összes forgalom fel / le (KB) | 9216 / 16146 | 11811 / 17935 | 41248 / 62149 |
| teljes lap letöltése (db, KB) | 124 db, 12395 | 137 db, 13694 | 162 db, 54420 |
| mentés (db, KB fel + le) | 92 db, 12176 | 118 db, 15170 | 123 db, 46908 |
| különbség a WebSocketen (db, KB) | 0 db, 0 | 0 db, 0 | 0 db, 0 |
| pótlás a naplóból (db, KB) | 0 db, 0 | 0 db, 0 | 0 db, 0 |
| jelenléti kérés (db, KB) | 456 db, 757 | 493 db, 854 | 643 db, 1966 |
| sorszám-ütközés (412) | 62 | 84 | 106 |
| elutasított / feladott mentés | 0 / 2 | 0 / 2 | 0 / 13 |
| kijelölés körútja: átlag / 95% (ms) | 189 / 281.5 | 245 / 721.7 | 321 / 745.6 |
| mentés körútja: átlag / 95% (ms) | 359.2 / 527.3 | 390.5 / 1217.1 | 781.6 / 1050.2 |
| konvergencia | rendben | rendben | rendben |

A kliens a régi úton (`--full`), a main ág szerverén (külön munkafában fordítva).

Megfigyelés: a forgalom fele a teljes lap letöltése (minden mentés után mindenki), a másik fele a teljes lap
feltöltése és a válasza. A mentések kétharmada sorszám-ütközés (412), ami után a teljes lap újra megy; a nagy lapon
123 mentési kérésből 17 sikerült, 13 mozdulatot a résztvevő öt próba után feladott.

### 2. fázis (43a43ae): más mentése különbségként érkezik

| | A: 5 résztvevő, 300 doboz | B: ugyanaz rossz hálózaton | C: 10 résztvevő, 1000 doboz |
|---|---|---|---|
| mentett mozdulat | 58 | 33 | 19 |
| összes forgalom / mozdulat (KB) | 367.2 | 462.3 | 3033.3 |
| összes forgalom fel / le (KB) | 13918 / 7382 | 10707 / 4548 | 45931 / 11701 |
| teljes lap letöltése (db, KB) | 5 db, 500 | 5 db, 500 | 10 db, 3359 |
| mentés (db, KB fel + le) | 139 db, 19662 | 107 db, 13972 | 137 db, 52269 |
| különbség a WebSocketen (db, KB) | 232 db, 54 | 125 db, 28 | 171 db, 39 |
| pótlás a naplóból (db, KB) | 82 db, 21 | 76 db, 19 | 118 db, 31 |
| jelenléti kérés (db, KB) | 602 db, 997 | 401 db, 694 | 586 db, 1794 |
| sorszám-ütközés (412) | 81 | 74 | 118 |
| elutasított / feladott mentés | 0 / 0 | 0 / 2 | 0 / 16 |
| kijelölés körútja: átlag / 95% (ms) | 67.7 / 127.8 | 274.1 / 953.6 | 289.7 / 586.5 |
| mentés körútja: átlag / 95% (ms) | 187.3 / 243.9 | 390.5 / 640.5 | 750.2 / 993.6 |
| konvergencia | rendben | rendben | rendben |

A kliens: különbségek fogadása, teljes lap feltöltése (`--upload-full`).

Megfigyelés: a teljes letöltés megszűnt (csak megnyitáskor), a különbség kb. 230 bájt. A feltöltés és a
sorszám-ütközések változatlanok (ezt a 3. fázis kezeli). Egységtesztek: `./test.sh --swift worksheet access collab`
81 teszt rendben; `gestures.mjs` 38 szakasz rendben.

### 3. fázis (615f124): a mentés különbségként megy fel

| | A: 5 résztvevő, 300 doboz | B: ugyanaz rossz hálózaton | C: 10 résztvevő, 1000 doboz |
|---|---|---|---|
| mentett mozdulat | 64 | 42 | 34 |
| összes forgalom / mozdulat (KB) | 26.0 | 28.3 | 134.7 |
| összes forgalom fel / le (KB) | 78 / 1586 | 46 / 1141 | 43 / 4536 |
| teljes lap letöltése (db, KB) | 5 db, 500 | 5 db, 500 | 10 db, 3359 |
| mentés (db, KB fel + le) | 64 db, 44 | 42 db, 33 | 34 db, 43 |
| különbség a WebSocketen (db, KB) | 256 db, 62 | 157 db, 37 | 306 db, 75 |
| pótlás a naplóból (db, KB) | 2 db, 1 | 4 db, 2 | 13 db, 14 |
| jelenléti kérés (db, KB) | 601 db, 989 | 335 db, 572 | 332 db, 990 |
| sorszám-ütközés (412) | 0 | 0 | 0 |
| elutasított / feladott mentés | 0 / 0 | 0 / 0 | 0 / 0 |
| kijelölés körútja: átlag / 95% (ms) | 137.3 / 340 | 454.5 / 1801.6 | 1074.5 / 2184.9 |
| mentés körútja: átlag / 95% (ms) | 202.4 / 391.2 | 818 / 2069 | 1805.6 / 3854.6 |
| konvergencia | rendben | rendben | rendben |

Megfigyelés: a mentés forgalma mozdulatonként 1 KB alá esett, a sorszám-ütközés és a feladott mentés megszűnt (minden
mozdulat elsőre mentődik). A maradék forgalom: a megnyitáskori laptöltés és a jelenléti kérések (minden kijelölés
mindenkit felébreszt: 3b fázis). A körútidők a C futásban nőttek: a szerver most több mentést végez el ugyanannyi idő
alatt (34 a 19 helyett), és minden mentés a teljes lapot ellenőrzi, írja lemezre és veti össze, egyetlen közös zár
alatt, amely mögött a kijelölések is várnak. Debug buildben ez 1000 dobozon mentésenként több száz ms; ezt a 4. fázis
(élő lap a memóriában, szobánkénti zár, hozzáfűzős napló) kezeli, a hiteles számhoz release build kell.
Egységtesztek: `./test.sh --swift collab worksheet access` 85 teszt rendben (új: `patchUploadFirstWinsPerObject`,
`patchUploadSheetEdgesAndHolds`, `patchUploadFeedsLogAndStopsAtReset`, `worksheetPatchEndpoint`); `gestures.mjs` 39
szakasz rendben (új: „A mentés különbségként megy fel”); `sheet-patch.mjs` 16 eset rendben.

### 3b fázis (0d40b6c): foglalások a WebSocketen

| | A: 5 résztvevő, 300 doboz | B: ugyanaz rossz hálózaton | C: 10 résztvevő, 1000 doboz |
|---|---|---|---|
| mentett mozdulat | 64 | 48 | 34 |
| összes forgalom / mozdulat (KB) | 15.3 | 18.9 | 118.3 |
| összes forgalom fel / le (KB) | 39 / 942 | 30 / 878 | 26 / 3995 |
| teljes lap letöltése (db, KB) | 5 db, 500 | 5 db, 500 | 10 db, 3359 |
| mentés (db, KB fel + le) | 64 db, 46 | 48 db, 44 | 34 db, 39 |
| különbség a WebSocketen (db, KB) | 256 db, 62 | 179 db, 42 | 306 db, 75 |
| foglalás a WebSocketen (db, KB) | 554 db, 43 | 406 db, 32 | 675 db, 52 |
| pótlás a naplóból (db, KB) | 0 db, 0 | 6 db, 2 | 9 db, 6 |
| jelenléti kérés (db, KB) | 161 db, 257 | 140 db, 237 | 145 db, 397 |
| sorszám-ütközés (412) | 0 | 0 | 0 |
| elutasított / feladott mentés | 0 / 0 | 0 / 0 | 0 / 0 |
| kijelölés körútja: átlag / 95% (ms) | 133.9 / 400 | 474.9 / 1633 | 1122 / 3385.4 |
| mentés körútja: átlag / 95% (ms) | 215.5 / 500.3 | 635.8 / 1923 | 1695 / 3555.5 |
| konvergencia | rendben | rendben | rendben |

Megfigyelés: a kijelölés és az elengedés kb. 80 bájtos keretként megy a többieknek, a jelenléti kérések száma a
negyedére esett (ami maradt: a résztvevő saját kijelölés-kérései és a 12 mp-enkénti lekérdezés). A forgalom nagy része
már a megnyitáskori laptöltés. A körútidők nem javultak: a kijelölés ugyanazon a közös záron vár, amely alatt a
mentés a teljes lapot ellenőrzi és írja (4. fázis). Egységtesztek: `./test.sh --swift collab worksheet access` 86 teszt
rendben (új: `selectionChangesAnnounceHoldsWithoutNewVersion`), `./test.sh --swift mcp` 44 teszt rendben; `gestures.mjs`
40 szakasz rendben (új: „Más foglalása keretként érkezik”).

### 4. fázis (89f0a84): élő lap a memóriában, napló

| | A: 5 résztvevő, 300 doboz | B: ugyanaz rossz hálózaton | C: 10 résztvevő, 1000 doboz |
|---|---|---|---|
| mentett mozdulat | 90 | 63 | 99 |
| összes forgalom / mozdulat (KB) | 12.8 | 15.8 | 48.6 |
| összes forgalom fel / le (KB) | 53 / 1100 | 39 / 956 | 64 / 4753 |
| teljes lap letöltése (db, KB) | 5 db, 500 | 5 db, 500 | 10 db, 3359 |
| mentés (db, KB fel + le) | 90 db, 54 | 63 db, 48 | 99 db, 95 |
| különbség a WebSocketen (db, KB) | 360 db, 86 | 242 db, 57 | 891 db, 217 |
| foglalás a WebSocketen (db, KB) | 770 db, 60 | 541 db, 43 | 1917 db, 150 |
| pótlás a naplóból (db, KB) | 0 db, 0 | 12 db, 4 | 15 db, 9 |
| jelenléti kérés (db, KB) | 215 db, 346 | 170 db, 290 | 283 db, 817 |
| sorszám-ütközés (412) | 0 | 0 | 0 |
| elutasított / feladott mentés | 0 / 0 | 0 / 0 | 0 / 0 |
| kijelölés körútja: átlag / 95% (ms) | 22.4 / 59.1 | 296.3 / 1545.4 | 225.4 / 671.9 |
| mentés körútja: átlag / 95% (ms) | 62.9 / 101.6 | 312.3 / 816.3 | 404.5 / 902.2 |
| konvergencia | rendben | rendben | rendben |

Megfigyelés: a mentés már nem írja ki a teljes lapot (a különbség egy sor a naplóban), ezért a közös zár rövid ideig
foglalt: a C futásban a kijelölés körútja 1122 → 225 ms, a mentésé 1695 → 405 ms, és ugyanannyi idő alatt háromszor
annyi mozdulat ment át (34 → 99); az A futásban a mentés 216 → 63 ms. A mozdulatonkénti forgalom a C-ben azért esett
(118 → 49 KB), mert a megnyitáskori laptöltés több mozdulatra oszlik. A B futás idejét a proxy rontása adja. A teljes
írásokat a futások alatt a `THINKNODES_LIVE_LOG=1` jegyzetei mutatták: egy 15 mp-es futásra 0–4 jutott (oldalmegnyitás
`trackAccess`, a nyitva hagyott oldaltérkép frissülése `listUncached` / `thumbnailStamp`), a mentések nem váltották ki.

A mérőeszköz hibája, amit ez a fázis hozott elő: a viszonyítási résztvevő a mappa címére átirányított megnyitásnál a
**másik próbalapot** kapta (a `test/szinkron` két lapja közül a főlap a fájl létrehozási ideje szerint dől el, és a
teljes írás ezt megváltoztatja) – a konvergencia hamisan „eltérést” mutatott. A `virtual-client.mjs` most mindig a kért
lap címét használja. A korábbi fázisok mérését ez nem érintette (ott az első mentés már átírta a fájlt).

Egységtesztek: `./test.sh --swift core` 355 teszt rendben (új: `liveSheetIsJournaledAndFlushed`,
`journalIsReplayedAfterCrash`, `externalChangeWinsOverJournal`, `liveSheetFlushTriggers`); `./test.sh --js collab editor`
rendben.

### 5. fázis (2d35f82): csoportzár, élő csoportos húzás

| | A: 5 résztvevő, 300 doboz | B: ugyanaz rossz hálózaton | C: 10 résztvevő, 1000 doboz |
|---|---|---|---|
| mentett mozdulat | 89 | 63 | 96 |
| összes forgalom / mozdulat (KB) | 13.0 | 15.8 | 51.0 |
| összes forgalom fel / le (KB) | 53 / 1102 | 39 / 959 | 62 / 4834 |
| teljes lap letöltése (db, KB) | 5 db, 500 | 5 db, 500 | 10 db, 3359 |
| mentés (db, KB fel + le) | 89 db, 53 | 63 db, 46 | 96 db, 98 |
| különbség a WebSocketen (db, KB) | 356 db, 86 | 246 db, 59 | 864 db, 212 |
| foglalás a WebSocketen (db, KB) | 754 db, 59 | 535 db, 42 | 1845 db, 145 |
| pótlás a naplóból (db, KB) | 0 db, 0 | 14 db, 6 | 10 db, 5 |
| jelenléti kérés (db, KB) | 211 db, 338 | 167 db, 269 | 275 db, 793 |
| sorszám-ütközés (412) | 0 | 0 | 0 |
| elutasított / feladott mentés | 0 / 0 | 0 / 0 | 0 / 0 |
| kijelölés körútja: átlag / 95% (ms) | 28.1 / 87.7 | 268.9 / 960.4 | 245.6 / 782.1 |
| mentés körútja: átlag / 95% (ms) | 68.9 / 123.8 | 348.7 / 1015.6 | 429.5 / 890.4 |
| konvergencia | rendben | rendben | rendben |

Megfigyelés: a számok a 4. fáziséval egyeznek (a szórásukon belül) – a készlet egy dobozt mozgat, csoportos húzás nincs
benne, a fázis a meglévő utakat nem lassította. A csoportzárat és az élő csoportos húzást egységteszt fedi:
`./test.sh --swift collab worksheet access mcp` 136 teszt rendben (új: `groupGrabLocksMembersForTheDrag`,
`groupGrabFollowsTheSheet`); `gestures.mjs` 41 szakasz rendben (új: „Csoportzár és élő csoportos húzás”). A virtuális
résztvevő csoportos húzása (és a mérése) még hiányzik.

### 6. fázis (97a81c6): élő átméretezés

| | A: 5 résztvevő, 300 doboz | B: ugyanaz rossz hálózaton | C: 10 résztvevő, 1000 doboz |
|---|---|---|---|
| mentett mozdulat | 91 | 63 | 96 |
| összes forgalom / mozdulat (KB) | 12.8 | 15.8 | 50.9 |
| összes forgalom fel / le (KB) | 54 / 1110 | 38 / 958 | 60 / 4821 |
| teljes lap letöltése (db, KB) | 5 db, 500 | 5 db, 500 | 10 db, 3359 |
| mentés (db, KB fel + le) | 91 db, 55 | 63 db, 48 | 96 db, 101 |
| különbség a WebSocketen (db, KB) | 364 db, 88 | 241 db, 57 | 864 db, 206 |
| foglalás a WebSocketen (db, KB) | 762 db, 60 | 542 db, 42 | 1809 db, 142 |
| pótlás a naplóból (db, KB) | 0 db, 0 | 12 db, 5 | 20 db, 12 |
| jelenléti kérés (db, KB) | 213 db, 341 | 167 db, 268 | 271 db, 782 |
| sorszám-ütközés (412) | 0 | 0 | 0 |
| elutasított / feladott mentés | 0 / 0 | 0 / 0 | 0 / 0 |
| kijelölés körútja: átlag / 95% (ms) | 25.6 / 60.4 | 253.7 / 1126.3 | 223 / 709.9 |
| mentés körútja: átlag / 95% (ms) | 66.1 / 113.9 | 395.3 / 1315.5 | 480.3 / 1048.7 |
| konvergencia | rendben | rendben | rendben |

Megfigyelés: a készletben nincs átméretezés, a számok a 4–5. fáziséval egyeznek. Ez a második futás: az első közvetlenül
egy Swift-fordítás után, terhelt gépen futott, és lassabb időket adott (A mentés 89 ms, C mentés 560 ms, C-ben 80
mozdulat) – a debug buildes időadatok szórása ekkora, hiteles összevetéshez release build és nyugodt gép kell.

Az élő keretek ellenőrzése futó szerveren (`live-frames-check.mjs`, két virtuális résztvevő, 11 ellenőrzés rendben): a
fogott doboz eltolása és mérete átmegy (régebbi lapsorszámmal is), nem fogott dobozé és érvénytelen méret nem; a
csoportzár foglalás-keretként megérkezik, a közös eltolás átmegy, a tagot más nem jelölheti ki és nem foghatja meg, a
kapcsolat bezárása felszabadítja. **Ez az ellenőrzés hibát fogott az 5. fázisban:** a `grab` művelet hiányzott a
jelenlét-végpont engedélyezett műveletei közül (400), így böngészőből a csoportzár nem működött volna; javítva, a
`worksheetPatchEndpoint` teszt már a végponton át is ellenőrzi. Egységtesztek: `./test.sh --swift collab worksheet access
mcp` 136 teszt rendben; `gestures.mjs` 42 szakasz rendben (új: „Más átméretezése élőben látszik”, és az „Átméretezés”
szakasz a küldést is ellenőrzi).

### 7. fázis (9b59e9c): gépelt szöveg fél másodpercenként

A fázis csak a szerkesztőt érinti (a gépelés közbeni mentés felső korlátja 2 mp → 0,5 mp, `tnPerf.typingSave`); a
szerver kódja nem változott, a rögzített készlet (amely nem gépel) számai a 6. fáziséi – nem futott újra.

Helyette a gépelés ára, új forgatókönyvvel (`node-collab-load.mjs --type=N`: a résztvevő megfog egy dobozt, és a
szövegét fél másodpercenként menti). **D: 10 résztvevő mind gépel, 1000 doboz, 15 mp** (`test/szinkron/doboz-1000 10 15
--seed=1 --type=10`, debug build):

| | D: 10 gépelő, 1000 doboz |
|---|---|
| mentés (15 mp alatt) | 116 db (a kért ütem 300 volna) |
| mentés forgalma (fel + le) | 28,5 + 180,9 KB (mentésenként kb. 0,25 KB fel, 1,6 KB le) |
| különbség a WebSocketen | 1044 db, 245 KB (keretenként kb. 0,24 KB) |
| összes forgalom / mentés | 35,3 KB (ebből a megnyitáskori laptöltés 29 KB) |
| mentés körútja: átlag / 95% / legnagyobb | 802 / 1337 / 2423 ms |
| kijelölés körútja: átlag | 204 ms |
| konvergencia | rendben |

Megfigyelés: a gépelt szöveg mentése a hálózaton olcsó (negyed KB fel, a többieknek negyed KB-os keret), de a
**szerver telítődik**: tíz egyszerre gépelő résztvevő másodpercenként 20 mentést kérne, a debug szerver az 1000 dobozos
lapon kb. 8-at bír (mentésenként kb. 130 ms a közös zár alatt: a teljes lap ellenőrzése és összevetése). Ez szélső eset
és debug build, de megmutatja a következő szűk keresztmetszetet: a mentés szerveroldali költsége a lap méretével nő.
Hiteles (release) méréssel kell eldönteni, kell-e célzott ellenőrzés vagy szobánkénti zár.

Egységtesztek: `gestures.mjs` 42 szakasz rendben, `./test.sh --js collab editor` rendben (a szerver kódja nem változott:
a 6. fázis Swift-eredménye érvényes).

### Böngészős próba két Chrome-mal (0c9f0b4)

Az első próba valódi böngészőben (a 2–7. fázisra), új szkripttel: `node Tests/Perf/chrome-sync-peer.mjs` (két Chrome,
tesztmódú debug szerver, saját próbalap: `test/szinkron-chrome/doboz-300`, 300 doboz, 100%-os nagyítás). Működési
próba, nem időmérés. A végső kóddal kétszer futott, mind a 37 ellenőrzés rendben:

| Forgatókönyv | Eredmény |
|---|---|
| Egy doboz húzása | a másiknál a húzás közben mozog (9 mozgáskeret); a mentés 1 különbség, 297 bájt fel; a másik 1 különbséget kap, teljes lapot nem tölt le |
| Ketten egyszerre húznak két dobozt | mindkettő megmarad mindkét oldalon; nincs elutasított kérés (412 / 423), nincs teljes letöltés |
| Három doboz csoportos húzása | a másiknál minden tag mozog a húzás közben (7 csoportkeret); a tagot a húzás alatt nem lehet kijelölni, utána igen; a mentés 1 különbség, 924 bájt |
| Átméretezés | a másiknál menet közben nő (8 méretkeret); megszakítva (Esc) mindkét oldalon visszaáll, mentés nélkül |
| Gépelés a doboz szövegmezőjében (5,4 mp) | a másiknál a szöveg eleje 1,1 mp-cel az első leütés után megjelent (a szó 0,96 mp alatt készült el); 9 mentés, összesen 2261 bájt fel; egy visszavonás az egész gépelést visszaveszi mindkét oldalon |
| Újratöltés (a szerver állapota) | a dobozok helye, mérete, szövege egyezik |
| JS-hiba | nincs egyik oldalon sem |

A próba két hibát fogott, mindkettő javítva ebben a commitban (és a `gestures.mjs` két új szakasza őrzi, összesen 44):

- **Kétszeresen eltolt doboz** (5. fázis óta): ha más mentése előbb érkezett meg a saját mentés válaszában, mint a
  WebSocket-kerete (ketten egyszerre húznak), a keret eldobásakor az élő eltolás megmaradt. Az egyik futásban a másik
  doboza −64, 64 helyett −128, 128-cal látszott eltolva.
- **A doboz szövegmezője nem mentett gépelés közben** (7. fázis): a vásznon álló mező (doboz szövege, vonal felirata)
  csak a szerkesztés végén írt a lapba, így a fél másodperces mentésnek nem volt mit vinnie (0 mentés 6,7 mp gépelés
  alatt). Most a piszkozat fél másodpercenként kerül a lapba és mentődik; a leütés maga nem nyúl a laphoz.

Tájékoztató mérések az 1000 dobozos lapon (`test/szinkron/doboz-1000`, egy Chrome, debug szerver, egy futás):

| | a javítás előtt | a javítással |
|---|---|---|
| gépelés (`chrome-type.mjs`): leütés → képkocka, medián / max | 26,8 / 114,9 ms | 27,5 / 48,4 ms |
| gépelés: képkockák, fps / leghosszabb | 60 / 17,7 ms | 60 / 17,7 ms |
| húzás indulása (`chrome-dragdelay.mjs`): lenyomás → mozduló doboz | – | 67 ms (max 74); 150 ms hálózati késéssel 57 ms (max 66) |

A húzás indulása a PERF.md korábbi p1000-es értékével (68 ms, max 73) egyezik. Egy közbenső változat (a piszkozat
leütésenként a lapba) 50 ms-os képkockát és leütésenként egy szerverkérést adott (`/api/text/canvas`, a szöveg
formázása) – ezért lett ütemezett.

Egységtesztek: `gestures.mjs` 44 szakasz rendben, `./test.sh --js collab editor` rendben, `./test.sh --swift collab` 33
teszt rendben (a szerver kódja nem változott, csak a szerkesztő változatszáma).

### 8. fázis (abfbd4b): szinkronellenőrzés

| | A: 5 résztvevő, 300 doboz | B: ugyanaz rossz hálózaton | C: 10 résztvevő, 1000 doboz |
|---|---|---|---|
| mentett mozdulat | 91 | 71 | 91 |
| összes forgalom / mozdulat (KB) | 13.0 | 15.1 | 53.8 |
| összes forgalom fel / le (KB) | 54 / 1131 | 44 / 1028 | 60 / 4832 |
| teljes lap letöltése (db, KB) | 5 db, 500 | 5 db, 500 | 10 db, 3358 |
| mentés (db, KB fel + le) | 91 db, 55 | 71 db, 56 | 91 db, 96 |
| különbség a WebSocketen (db, KB) | 364 db, 87 | 272 db, 65 | 819 db, 199 |
| foglalás a WebSocketen (db, KB) | 762 db, 60 | 591 db, 46 | 1701 db, 133 |
| pótlás a naplóból (db, KB) | 0 db, 0 | 17 db, 8 | 20 db, 11 |
| jelenléti kérés (db, KB) | 219 db, 364 | 186 db, 310 | 269 db, 811 |
| sorszám-ütközés (412) | 0 | 0 | 0 |
| elutasított / feladott mentés | 0 / 0 | 0 / 0 | 0 / 0 |
| kijelölés körútja: átlag / 95% (ms) | 23.1 / 62.6 | 219.9 / 624.5 | 253.4 / 719.2 |
| mentés körútja: átlag / 95% (ms) | 66.1 / 111.4 | 276.6 / 670.1 | 482.9 / 1031.1 |
| konvergencia | rendben | rendben | rendben |
| szinkronellenőrzés (a szerver ítélete) | 5 / 5 egyezik | 5 / 5 egyezik | 10 / 10 egyezik |

Megfigyelés: a forgalom a 6. fáziséval egyezik (A 12,8 → 13,0; B 15,8 → 15,1; C 50,9 → 53,8 KB / mozdulat – a futások
szórásán belül). Az ellenőrzés nem kér külön kérést: a kód a hosszú lekérdezéssel megy (kb. 45 bájt fel, sorszámonként
egyszer), az egyezés a válaszban jön (kb. 45 bájt). Új sor: **a szerver ítélete** a futás végén minden résztvevő
lapkódjáról – a konvergencia eddig csak a próbaszkript saját összevetése volt, most a szerver is megerősíti.

A két kódoló (Swift a szerveren, JS a kliensen) egyezése:

| Ellenőrzés | Eredmény |
|---|---|
| Közös esetek (`Tests/Fixtures/sheet-print.json`: 10 kanonikus alak, 4 FNV-kód, 32 lap) | Swift és JS egyezik (`SheetFingerprintTests`, `sheet-print.mjs`) |
| A helyi adatmappa minden lapja futó szerveren (`sync-check-sheets.mjs`: `test`, `dark`, `thinkdemo`) | 115 lap, 13 176 doboz és vonal: mind egyezik (példányok, táblázat, .web, képek, csoportok is) |

A kód költsége a kliensen (Node, a szerkesztő lapalakján, tájékoztató): teljes újraszámolás a 300 dobozos lapon 4–13 ms,
az 1000 dobozoson 12–17 ms; a megjegyzett objektumkódokból 0,16 / 0,5 ms. Ezért a kódok objektumonként megmaradnak, a
hiányzók rövid szakaszokban a háttérben készülnek, és a lekérdezés csak kész kódot visz.

Mesterséges eltérés (az elfogadási feltétel: „mesterségesen elrontott kliens magától helyreáll”):

| Próba | Eredmény |
|---|---|
| Virtuális résztvevő (`node-collab-load.mjs … --corrupt`, 4 résztvevő, 8 mp) | a szerver ítélete „drift”, a javítás jelentése `{"kind":"drift","nodes":["n00000"]}`; utána 4 / 4 egyezik |
| Két Chrome (`chrome-sync-peer.mjs`, 6. forgatókönyv, `tnPerf.syncProbe`) | az 48 px-lel elrontott doboz 12,2 mp alatt a helyére került (a következő hosszú lekérdezésnél), 1 teljes letöltés, mentés nélkül; a másik szerkesztőt nem érinti; utána a kód újra egyezik |

A böngészős próba teljes köre a végső kóddal: 44 ellenőrzés rendben (a korábbi 37 és a 7 új), nincs JS-hiba. **A próba
hibát fogott a fázis első változatában:** az egyezés jelzése csak a sorszámot hozta, és a szerver minden állapotban
visszaküldte – a régi „egyezik” így elnyomta az ugyanannál a sorszámnál megváltozott kód elküldését (az elrontott lap
40 mp alatt sem állt helyre). Javítva: az egyezés a kóddal együtt jön (`synced: {revision, code}`), és a kliens addig
nem küld újra, amíg a lapja kódja ez.

Tájékoztató mérések az 1000 dobozos lapon (egy Chrome, debug szerver):

| | böngészős próba (0c9f0b4) | 8. fázis |
|---|---|---|
| húzás indulása (`chrome-dragdelay.mjs`): lenyomás → mozduló doboz | 67 ms (max 74); 150 ms késéssel 57 ms (max 66) | 63 ms (max 72); 150 ms késéssel 58 ms (max 64) |
| gépelés (`chrome-type.mjs`): leütés → képkocka, medián / max | 27,5 / 48,4 ms | 26 / 43 és 25,4 / 51,2 ms (két futás); kikapcsolt ellenőrzéssel 27,9 / 53,3 ms |
| gépelés: fps | 60 | 60 |

Az első gépelés-futás 76 ms-os legnagyobb késést adott, a két ismétlés 43 és 51 ms-ot, a kikapcsolt ellenőrzés 53 ms-ot:
a szórás nagyobb, mint a kapcsoló hatása.

Egységtesztek: `./test.sh --swift collab worksheet access mcp` 141 teszt rendben (új: `SheetFingerprintTests` 3 teszt,
`syncCheckComparesFingerprints`, `syncCheckSurvivesRestoreAndFullSaves`); `./test.sh --js collab editor` rendben (új:
`sheet-print.mjs`); `gestures.mjs` 45 szakasz (új: „Szinkronellenőrzés: a lap kódja, eltérésnél csendes újratöltés”);
`live-frames-check.mjs` rendben.

### Laponkénti zár és olcsóbb mentés (8c6aef2)

A felhasználó kérése (2026-12-13): „munkalaponkénti zár kell … maximálisan optimalizálod a szerver terhelést, és csak
szükséges esetben lesz egész oldal mentés”. A 4. fázisnál a laponkénti zár kimaradt, mert úgy tűnt, a napló után a közös
zár már csak rövid ideig foglalt. A mérés megcáfolta: a mentés nehéz része (kétszeri teljes ellenőrzés, teljes
összevetés) a tároló közös zárja alatt futott, így egy forgalmas nagy lap minden más lapot megakasztott.

Ami változott:

- **Laponkénti zár** (`Collaboration`: `RoomBox`, `withRoom`): minden lap szobájának saját zárja van; a szobák jegyzékét
  és a jelenlévők kivonatát rövid, levél-zár védi. Két szobazár egyszerre soha nincs fogva.
- **A mentés nehéz része a tároló közös zárján kívül** (`WorksheetStore.update`, `deferred`): a közös zár alatt előbb
  csak a jog és a sorszám ellenőrzése, a végén a rögzítés fut; a példányok egyeztetése, a lap ellenőrzése és az
  összevetés a lap saját zárja alatt, a közös zár nélkül.
- **Szűkített ellenőrzés és összevetés:** különbségként feltöltött mentésnél az objektumonkénti ellenőrzés és az
  összevetés csak az érintett dobozokra és vonalakra fut (`Worksheet.validate(changedOnly:)`,
  `WorksheetPatch.between(_:_:among:)`); a lap egészét érintő szabályok (egyedi azonosítók, vonalvégek, konténerlánc,
  példánycsoportok) mindig. A tesztekben minden mentésnél a teljes változat is lefut, és az eredmények egyeznek
  (`auditScopedSaves`).
- **A napló sorának fájlírása** és **a teljes lapírás nehéz része** (kódolás, fájl megírása) a közös záron kívül fut; a
  zár alatt a teljes írásból csak az ideiglenes fájl helyére tétele (átnevezés) marad.
- **Teljes lapírás csak szükség esetén:** a szoba bezárásakor, leálláskor, a lap saját mezőinek (cím, háttér)
  változásakor, 500 napló-sornál / 1 MB-nál, 5 perc szünet (eddig 10 mp) vagy 10 perc folyamatos szerkesztés (eddig
  2 perc) után, és a tároló fájlokkal dolgozó műveletei előtt. A lapnyitáskor futó olvasók (jogok, listák,
  bélyegkép-bélyeg, mappalista) már nem váltják ki.

Zár-függetlenség (debug szerver; a könnyű lap: 300 doboz, 3 résztvevő, 12 mp – egyedül, majd úgy, hogy mellette az 1000
dobozos lapon 10 résztvevő gépel; átlag / 95% / max, ms):

| | kijelölés körútja | mentés körútja | mentett mozdulat |
|---|---|---|---|
| előtte (csak a laponkénti zárral): egyedül | 17,9 / 55,2 / 98,8 | 62,9 / 93 / 141,9 | 45 |
| előtte: a terhelt lap mellett | **278,1** / 580,7 / 754,3 | **442,6** / 1004,5 / 1152,1 | 21 |
| előtte: a terhelt lap maga | – | 983,6 / 1396,9 / 2105,6 | 136 mentés |
| utána: egyedül | 12,9 / 20 / 36 | 28,6 / 34,7 / 50,8 | 46 |
| utána: a terhelt lap mellett | **17,3** / 28,7 / 99,7 | **32,9** / 40 / 63,7 | 49 |
| utána: a terhelt lap maga | – | 71,9 / 151,1 / 362,6 | 345 mentés |

A laponkénti zár önmagában nem volt elég (az „előtte” sorok már azzal készültek): a tároló közös zárja volt a szűk
keresztmetszet. Megismételt futás terhelt gépen (közben elindult egy böngésző): egyedül 20,6 / 43,3 ms, a terhelt lap
mellett 21,7 / 40,8 ms (kijelölés / mentés átlaga) – a két érték ott is együtt mozog.

Egy mentés költsége az 1000 dobozos lapon (debug, `saveCostProbe`, 20 ismétlés átlaga; `THINKNODES_SAVE_LOG=1`):

| | előtte | utána |
|---|---|---|
| egy különbség-mentés összesen | 137,8 ms | 35,0 ms |
| ebből a tároló közös zárja alatt | kb. 130 ms | kb. 4,7 ms (1,6 jog és sorszám + 3,2 rögzítés) |
| lap ellenőrzése | 36,7 ms, kétszer | 8,8 ms, egyszer (szűkítve) |
| összevetés | 16,9 ms | 5,6 ms (szűkítve) |
| ujjlenyomat frissítése | 5,0 ms | 0,2 ms (a sorrend kódja csak sorrendváltozásnál) |

A rögzített méréskészlet (`sync-measure.mjs`, debug szerver):

| | A: 5 résztvevő, 300 doboz | B: ugyanaz rossz hálózaton | C: 10 résztvevő, 1000 doboz |
|---|---|---|---|
| mentett mozdulat | 95 | 55 | 165 |
| összes forgalom / mozdulat (KB) | 12.7 | 17.5 | 35.2 |
| összes forgalom fel / le (KB) | 57 / 1153 | 35 / 927 | 102 / 5701 |
| teljes lap letöltése (db, KB) | 5 db, 500 | 5 db, 500 | 10 db, 3358 |
| mentés (db, KB fel + le) | 95 db, 55 | 55 db, 41 | 165 db, 121 |
| különbség a WebSocketen (db, KB) | 380 db, 92 | 210 db, 50 | 1485 db, 363 |
| foglalás a WebSocketen (db, KB) | 794 db, 62 | 465 db, 36 | 3087 db, 243 |
| pótlás a naplóból (db, KB) | 0 db, 0 | 10 db, 4 | 6 db, 2 |
| jelenléti kérés (db, KB) | 226 db, 375 | 158 db, 264 | 423 db, 1263 |
| sorszám-ütközés (412) | 0 | 0 | 0 |
| elutasított / feladott mentés | 0 / 0 | 0 / 0 | 0 / 0 |
| kijelölés körútja: átlag / 95% (ms) | 20.5 / 42.2 | 265.1 / 1444.9 | 52.7 / 129.1 |
| mentés körútja: átlag / 95% (ms) | 39.8 / 67.4 | 591.4 / 2131.6 | 93.4 / 194.6 |
| konvergencia | rendben | rendben | rendben |
| szinkronellenőrzés (a szerver ítélete) | 5 / 5 egyezik | 5 / 5 egyezik | 10 / 10 egyezik |

A C forgatókönyvben ugyanannyi idő alatt 91 helyett 165 mozdulat mentődött (a mentés körútja 482,9 / 1031,1 ms-ról
93,4 / 194,6 ms-ra, a kijelölésé 253,4 / 719,2 ms-ról 52,7 / 129,1 ms-ra ment le), ezért az egy mozdulatra jutó
forgalom kisebb (54 → 35 KB: a jelenléti kérések több mozdulatra oszlanak). A B forgatókönyv körútjai a proxy
véletlen akadásaitól függnek (kevesebb mozdulat fért bele, 71 → 55).

Egységtesztek: a teljes `./test.sh --swift` kör 367 teszt rendben (új: `RoomLockTests` 3 teszt – a lapok zárjai
függetlenek, a jelenlévők kivonata, párhuzamos terhelés teljes írásokkal; `scopedDiffAndValidationMatchFull`; a
naplótesztben a lapcím változása azonnali fájlírás); `./test.sh --js collab editor` rendben. Böngészős próba ennél a
commitnál nem futott (a következő, gépelést átalakító fázis végén fut).

### Gépelés élő kerettel, mentés a szöveg végén (c64e24d)

A felhasználó kérése (2026-12-13): „mentés csak szöveg befejezésekor legyen, gépelés közben csak egy sima diff üzenet”.
Gépelés közben a szerkesztő nem ment: fél másodpercenként egy kis `typing` keret megy a WebSocketen (a szövegmező
eltérése a mentett szövegtől: hely, kivágott hossz, beszúrt szöveg, a mentett szöveg hossza és kódja). A szerver csak
a fogót ellenőrzi és továbbítja – nem tárolja, a lap és a sorszáma nem változik. A fogadó ideiglenes szövegként
mutatja; a mentés a mező elhagyásakor jön, egyszer. Biztonsági mentés: a gépelés 5 mp-es szünetében, és ha a lap a
háttérbe kerül. Nyitott WebSocket nélkül, illetve ha nem csak a szerkesztett objektum szövege változott (szám, szín,
link, példány), marad a fél másodpercenkénti mentés.

Tíz gépelő résztvevő az 1000 dobozos lapon, 20 mp (`node-collab-load.mjs … 10 20 --seed=2 --type=10`, debug szerver;
a „régi út” ugyanezen a szerveren: `--type-save`):

| | régi út (mentés fél másodpercenként) | élő keret, mentés a szöveg végén |
|---|---|---|
| mentés (db) | 345 | 40 |
| élő gépelt keret (db, fel KB) | – | 359 db, 37 |
| mentés fel / le (KB) | 87 / 170 | 10 / 23 |
| különbség a WebSocketen (db, KB a tíz fogadónál együtt) | 3105 db, 750 | 360 db, 85 |
| gépelt keret a fogadóknál (db, KB együtt) | – | 3231 db, 330 |
| konvergencia, szinkronellenőrzés | rendben, 10 / 10 | rendben, 10 / 10 |

A szerveren egy gépelési ütem így egy fogó-ellenőrzés és továbbítás (nincs lapolvasás, ellenőrzés, összevetés,
naplóírás); mentés gépelőnként kb. 5 mp-enként egy (a virtuális résztvevő 10 ütemenként „fejezi be” a szöveget).

Két Chrome (`chrome-sync-peer.mjs`, a teljes kör): 45 ellenőrzés rendben, nincs JS-hiba. Az 5. forgatókönyv (43 leütés,
6,0 mp folyamatos gépelés): gépelés közben **0 mentés**; a szöveg eleje a másik böngészőben 1553 ms-mal az első leütés
után megjelent (a szó 960 ms alatt készült el); a teljes szöveg a mentés előtt is látszott; a mező elhagyásakor
**1 mentés, 271 bájt** (a 7. fázisban 9 mentés ment ugyanennyi gépelésre); a másik böngésző semmit nem mentett; egy
visszavonás az egész gépelést visszaveszi mindkét oldalon.

Tájékoztató mérések az 1000 dobozos lapon (egy Chrome, debug szerver; a gépen közben más böngésző is futott):

| | 8. fázis | ez a commit |
|---|---|---|
| húzás indulása (`chrome-dragdelay.mjs`): lenyomás → mozduló doboz | 63 ms (max 72) | 74 ms (max 81) és 65 ms (max 75) (két futás) |
| gépelés (`chrome-type.mjs`): leütés → képkocka, medián / max | 26 / 43 és 25,4 / 51,2 ms | 27,7 / 116,4 és 27,5 / 79,9 ms (két futás) |

A medián változatlan; a legnagyobb érték futásonként szór (a 8. fázis első futása 76 ms volt). A húzás kódja nem
változott.

Tesztek: a teljes `./test.sh --swift` kör 368 teszt rendben (új: `typingFrameValidation`); `./test.sh --js collab
editor` rendben; `gestures.mjs` 47 szakasz (új: „Gépelés közben nincs mentés: élő keret megy, a szöveg végén egy
mentés”, „Más gépelt szövege élőben látszik (typing)”); `live-frames-check.mjs` rendben (új: a gépelt keret csak a
fogott doboz szövegmezőjére megy át, 512 bájtnál nagyobb is, a lap sorszáma nem változik).

### Próba a másodlagos Fedora szerveren, valódi hálózaton (2026-12-13, 1.78, `029898c`)

Hol: `thinknodes.nete.hu` (másodlagos szerver; systemd-nspawn konténer osztott gépen: 2 × Xeon Silver 4110, 32 szál,
a konténernek nincs processzor- vagy memóriakorlátja; a gép terhelése a próba alatt 10–18 volt, jórészt más
konténerektől). Release build (a szerver saját fordítása), előtte névalapú fordított proxy (HTTPS). A Mac és a szerver
között a körút kb. 16 ms (ping 9–25 ms). Az éles szolgáltatás a próba idejére (17:19–17:27) tesztmódban futott
(`--test --host:0.0.0.0`, `THINKNODES_SAVE_LOG=1`), utána visszaállt az eredeti indításra. A virtuális résztvevők a
Macről futottak (`TN_BASE=https://thinknodes.nete.hu node Tests/Perf/node-collab-load.mjs …`), a próbalapok futásonként
frissen feltöltve (`test/szinkron`).

| futás | mentett | forgalom / mozdulat | kijelölés: átlag / 95% / max (ms) | mentés: átlag / 95% / max (ms) | pótlás | konvergencia, szinkron |
|---|---|---|---|---|---|---|
| A: 5 résztvevő, 300 doboz, 15 mp | 87 | 13,3 KB | 40,3 / 61,5 / 112 | 53,3 / 75,8 / 114,2 | 0 | rendben, 5 / 5 |
| C: 10 résztvevő, 1000 doboz, 15 mp | 142 | 39,5 KB | 96 / 212 / 923,2 | 132,9 / 233,7 / 998,3 | 1 | rendben, 10 / 10 |
| C megismételve | 154 | 37,9 KB | 72,9 / 144,8 / 373,9 | 105,1 / 211 / 379,6 | 2 | rendben, 10 / 10 |
| T: 10 gépelő, 1000 doboz, 20 mp | 40 mentés, 359 élő keret | – | 141,8 / 253,4 / 253,4 | 131,9 / 251,9 / 269,3 | 0 | rendben, 10 / 10 |
| B: A rontó proxyn át (80 ± 40 ms, megakadás), 20 mp | 58 | 17,2 KB | 316,2 / 920,2 / 1954,9 | 372,1 / 1329 / 1906,1 | 9 | rendben, 5 / 5 |
| C rontó proxyn át, 20 mp | 104 | 51,7 KB | 364,1 / 1297,4 / 1669,3 | 415,5 / 1462 / 1657,1 | 25 | rendben, ítélet nem érkezett (0 / 10, eltérés 0) |
| T rontó proxyn át, 20 mp | 40 mentés | – | 334,6 / 435,8 / 435,8 | 563,9 / 1258,1 / 1289,8 | 0 | rendben, 10 / 10 |

Sorszám-ütközés (412), elutasított vagy feladott mentés egyik futásban sem volt; teljes lap csak megnyitáskor ment
(résztvevőnként egy). A helyi (debug szerver, hálózat nélkül) megfelelő számok: A 95 mozdulat, 12,7 KB; C 165 mozdulat,
35,2 KB, kijelölés 52,7 / 129,1 ms, mentés 93,4 / 194,6 ms.

A szerver saját mentésideje a naplóból (`save:` sorok, a próba minden futása együtt):

| | 300 doboz (145 mentés) átlag / 95% / max | 1000 doboz (520 mentés) átlag / 95% / max |
|---|---|---|
| a teljes különbség-mentés | 22,9 / 37,5 / 81,1 ms | 59,7 / 132,2 / 796,7 ms |
| ebből várakozás a lap zárjára | 1,9 / 11,7 / 50,4 ms | 21,4 / 84,2 / 740,6 ms |
| a tároló mentése | 12,1 / 18,3 / 28,6 ms | 24,0 / 36,0 / 692,5 ms |
| ebből a közös zár alatt (jog, sorszám + rögzítés) | 3,5 + 4,1 ms | 6,0 + 5,0 ms |

A szolgáltatás a próba 7 perc 46 mp-e alatt 2 perc 12 mp processzoridőt használt, a memória csúcsa 269,5 MB.

Megfigyelések:

- **Egy kiugró mentés** a nagy lap első futásának elején (17:19:49): a tároló mentése 692,5 ms, ebből 638,3 ms a közös
  zár megszerzése (jog, sorszám) – valami ennyi ideig fogta a tároló zárját (ekkor készült a lap előnézete /
  bélyegképe: `.doboz-1000.preview-dark.svg`, 1,4 MB). A megismételt futásban nem jött elő. Kivizsgálandó (TODO.md).
- **A lap zárjára várás** tíz egyszerre mentő résztvevőnél átlag 21 ms, 95%-ban 84 ms: a mentések a lapon belül
  sorban mennek, ez a nagy lap felső korlátja.
- **Külső lapcsere nyitott szerkesztő alatt:** a próba közben egy valódi Safari is nyitva tartotta a
  `test/szinkron/doboz-1000` lapot; amikor a futás a lapfájlt frissre cserélte (a sorszám visszaesett), a böngésző
  26 mentésére 412 jött, a pótlására ötször 410 (17:23–17:24). Ez a próba mellékhatása (a fájlt a szerver alatt
  cseréltem), de a szerkesztő viselkedése ilyenkor megnézendő (BUGS.md).
- **`tc netem` nem ment:** a konténerben a `netem` nem tölthető be („Specified qdisc kind is unknown”), a gazdagép
  `sch_netem` kernelmodulja kell hozzá (a `tc` csomag, `iproute-tc`, fel van telepítve). A rontás ezért a Mac-oldali
  proxyval készült (`--lag=80,40 --stall=4000,2000`), amely a TCP újraküldéseit nem hozza elő.
- **A rontó proxy távoli HTTPS-cél előtt:** a szerver előtti fordított proxy a gépnév alapján irányít (porttal írt
  Host fejlécre 404-et ad), ezért a proxy a Mac 443-as portján figyel, és a szerver neve a próba folyamatában a helyi
  gépre oldódik fel. A WebSocket bontása (`--drop`) titkosított forgalomban nem célozható; a `--drop-any` bármelyik
  kapcsolatot bontja, de a virtuális résztvevő a megszakadt HTTP-kérést még nem tűri („fetch failed”) – TODO.md.

### Zárnapló és a lapok előmelegítése (0b15a39)

A Fedora-próba kiugró mentésének (638 ms várakozás a tároló közös zárjára) kivizsgálása. Új kapcsoló:
`THINKNODES_LOCK_LOG=<ms>` – a szerver hibakimenetére kerül, ki tartotta a közös zárat ennél tovább (és ki várt rá).
Helyi újrajátszás (debug szerver, hideg indulás, 10 résztvevő az 1000 dobozos lapon, közben egy böngésző kérései:
mappaoldal, szerkesztő, lap letöltése, oldaltérkép, főoldal):

| ki tartotta a közös zárat (debug) | előtte | előmelegítéssel |
|---|---|---|
| a lap betöltése (`load`: fájl olvasása, JSON, ellenőrzés a zár alatt) | 250 ms | 20 ms alatt (nem jelenik meg) |
| oldaltérkép (`folderListing`) | 86–93 ms | 20 ms alatt |
| lapok listája (`listUncached`) | 65 ms | 20 ms alatt |
| a főoldal lapszámai (`childSheetCountUncached`: mappabejárás, lapolvasás nélkül) | 63–81 ms | 57–73 ms (változatlan) |

Az ok tehát nem egy doboz mozgatása (az egy szokásos, 20–30 ms-os mentés), hanem a lapok első beolvasása a közös zár
alatt: a szolgáltatás 45 mp-cel korábban indult újra (hideg gyorsítótár), és újraindulás után minden nyitott oldal
magától újratölt. Javítás: (1) a lap betöltése a fájlt a zár ELŐTT olvassa és értelmezi (`WorksheetStore.warm`), a zár
alatt csak a jog és az átadás marad; (2) indulás után egy háttérszál minden lapot a gyorsítótárba tesz
(`warmSheets`, legfeljebb 1000 lap; függő naplójú laphoz nem nyúl). A főoldal mappabejárása a zár alatt maradt
(release buildben ennek töredéke; TODO.md). A Fedorán a zárnaplóval ellenőrizendő.

Tesztek: a teljes `./test.sh --swift` kör 369 teszt rendben (új: `warmingSheetsKeepsLoadsCorrect`).

### A fogadó szűkített összefésülése (0183045)

Eddig minden megérkező különbségnél (és a saját mentés válaszánál) a teljes lap fésülődött össze: `rebaseWorksheet` a
visszavonás alapjára és a helyi lap teljes másolatára, majd a nyugtázott lap teljes másolata. Most, ha a különbség csak
meglévő dobozok / vonalak mezőit módosítja (nincs új, törölt, sorrend, lapmező; a doboz szülője és fajtája, a vonal
végei változatlanok), csak az érintett objektumok fésülődnek össze (`collaboration.js scopedChange`, `editor.js
adoptScoped`); minden más esetben a teljes út fut. `tnPerf.scopedRebase: false` kikapcsolja.

Egy megérkező különbség (egy doboz elmozdul) átvétele böngésző nélkül (`node Tests/Perf/node-rebase-bench.mjs`, 200
különbség; a szerkesztő lépései Vue nélkül – a valódi, reaktív lapon a teljes út ennél drágább):

| | teljes út: átlag / 95% / max | szűkített út: átlag / 95% / max |
|---|---|---|
| 1000 doboz | 21,21 / 25,29 / 33,07 ms | 0,13 / 0,27 / 0,46 ms |
| 300 doboz | 6,27 / 7,24 / 8,58 ms | 0,06 / 0,09 / 0,18 ms |

A két út eredménye (helyi lap, nyugtázott lap) a mérő végén egyezik. Tesztek: `sheet-patch.mjs` – 300 véletlen
esetben (helyi mezőmódosítás, új és törölt helyi doboz, átnevezett lap mellett) a szűkített és a teljes összefésülés
ugyanazt adja, a nem szűkíthető hét esetre nullát ad; `gestures.mjs` 47 szakasz rendben (a szűkített út alapból él);
`./test.sh --js collab editor` rendben.

### Élő gépelés a megjegyzésen és a doboz nevén (732a60d)

A megjegyzés helyben szerkesztője (`renderComment`), a vásznon álló megjegyzésmező és a doboznév szerkesztője
(`renderBoxNameEdit`) is a gépelés ütemében írja a piszkozatot a lapba (`draftInline`): a többiek élő keretből látják,
mentés a mező elhagyásakor megy; Escape az eredeti értéket állítja vissza (`cancelInline`), mentés nélkül. A keret
mezőneve a doboz nevénél `name` (a szerver eddig a modell belső nevét, `boxName`-et várta – a szerkesztő ilyet nem
küld). Kimarad: a fájldoboz neve (a fájl neve) és a nevek élő adatkapcsolatú struktúra mellett.

Tesztek: `gestures.mjs` 47 szakasz (a „Fájlfeltöltés” szakaszban: a megjegyzés gépelése közben nincs mentés, az élő
keret a mentett szövegtől való eltérést viszi, a végén egy mentés, Escape után üres eltérés megy és nincs mentés);
`typingFrameValidation` (a `name` érvényes, a `boxName` nem); `live-frames-check.mjs` futó szerveren 21 ellenőrzés
rendben (új: a doboz neve); `./test.sh --js collab editor` rendben.

### Élő csoportos húzás: vonalak és foglalásjelölés (68deb37)

A csoportzár kérése (`grab`) a csoport szabad végű vonalait is viszi (`edges`, legfeljebb 500; nem foglal, csak a
látványhoz): a szerver a foglalás-keretben és a jelenléti állapotban adja tovább (`wires`), a csoportzárral együtt
szűnik meg. A fogadónál ezek a vonalak a csoport közös (simított) eltolásával mozognak (`grabWires`,
`displayedEdge`); a más által húzott csoport tagjai a fogó színével jelöltek és foglaltnak látszanak (300 tagig).
A mozgáskeretek mérete és üteme nem változott (a vonallista egyszer megy, a húzás indulásakor).

Tesztek: `gestures.mjs` 47 szakasz (a „Csoportzár” szakaszban: a szabad végű vonal vége a közös eltolással mozog,
elengedés és mentés után a helyén áll; a tagok jelölése megjelenik és megszűnik); Swift `groupGrab*` 3 teszt rendben
(új: `groupGrabCarriesItsWires` – csak a lapon lévő vonalak, ismétlés nélkül, csoport nélkül nincs lista).

### Kisebb takarékosságok: a kijelölés válasza, szövegformázás (a765013)

- A kijelölés kérése (`select`, `slim: true`) válaszában csak a kérő saját sora jön (`partial`), a projekt
  jelenlévői nélkül; a többiek foglalásait a kliens a `hold` keretekből ismeri, a foglalások sorszámát a szűkített
  válasz nem lépteti (az úton lévő keret ne vesszen el). A válasz mérete így nem nő a résztvevők számával.
- A dobozszövegek formázása (`/api/text/canvas`): egyszerre egy kérés fut, a közben változott szövegek a válasz
  után egy kötegben mennek. Korábban minden változás megszakította a futó kérést és újat indított: N gépelőnél a
  fogadók másodpercenként 2 × (N − 1) kérést indítottak, és ha a válasz lassabb volt, mint a változások köze (lassú
  kapcsolat, sok gépelő), egyik sem ért célba – a formázott szöveg csak a gépelés szünetében frissült.

Tesztek: Swift `slimSelectAnswersWithOwnRowOnly`; `gestures.mjs` 48 szakasz (új: „Szövegformázás: egyszerre egy
kérés…” – visszatartott válasz alatt nem indul új kérés, utána a két közben változott szöveg egy kérésben megy);
`./test.sh --js collab editor` rendben. A méretek a záró futás táblázatában.

### 9. fázis: a szerkesztő régi útja megszűnt (0ed497c)

A szerkesztőből kikerült a teljes lapmentés (`PUT`) és a `tnPerf.sync: "full"` kapcsoló minden ága; a mentés mindig
különbség, más mentése mindig különbségként érkezik. A teljes letöltés (`refresh`) helyreállításra marad (410, kicserélt
lap, szinkroneltérés, 409 / 423). A szerver `PUT` útvonala és a mérők `--full` kapcsolója (virtuális résztvevő)
megmaradt az összevetésekhez. Tesztek: `gestures.mjs` 48 szakasz rendben; a teljes kör a záró futásnál.

### Záró futás a `server` ágon (2026-12-13, 9194576)

Teljes tesztkör (`./test.sh --all`): 371 Swift-teszt és minden JS-teszt rendben; `gestures.mjs` 48 szakasz.

Helyi működési próba virtuális résztvevőkkel (debug szerver, tesztmód – nem hiteles sebességmérés, a konvergenciát és
a forgalmat mutatja):

| futás | mentés | kijelölés átlag / 95% / max | mentés átlag / 95% / max | szinkron | konvergencia |
|---|---|---|---|---|---|
| 5 résztvevő, 300 doboz, 15 mp | 94 | 20,1 / 41,9 / 64,3 ms | 37,5 / 61,2 / 72,5 ms | 5 / 5 | rendben |
| 10 gépelő, 300 doboz, 15 mp | 30 (7,7 KB fel) | – | 60,1 / 151,7 / 184,7 ms | 10 / 10 | rendben |

A kijelölés válaszának mérete (`node Tests/Perf/select-size-check.mjs`, tesztmód, a projekt jelenlévőivel):

| résztvevők | teljes válasz | szűkített (`slim`) |
|---|---|---|
| 5 | 3379 bájt | 428 bájt |
| 10 | 4845 bájt | 429 bájt |

Nem készült: böngészős (Chrome / Safari) próba és hiteles (release) mérés ezen az ágon; a Fedorán az új kód nincs kint.

### Zárnapló a Fedorán az 1.80-zal (2026-12-13, fe15aa1)

Másodlagos Fedora szerver (thinknodes.nete.hu, release, valódi hálózat, a gép terhelése 5–6), a próba idejére tesztmód
és `THINKNODES_LOCK_LOG=50`; utána az eredeti indítás visszaállítva (belépés nélkül a szerkesztő 303). 10 virtuális
résztvevő, 1000 dobozos lap, 20 mp, kétszer; az első futás 10 másodperccel az újraindítás után indult.

| futás | mentés | kijelölés átlag / 95% / max | mentés átlag / 95% / max | szinkron | konvergencia |
|---|---|---|---|---|---|
| 1. (újraindítás után) | 196 | 94,4 / 178,1 / 483 ms | 122,9 / 258,8 / 385,7 ms | 10 / 10 | rendben |
| 2. | 190 | 97,8 / 189,5 / 485,4 ms | 127,1 / 229,8 / 346,2 ms | 10 / 10 | rendben |

A mentés legnagyobb ideje 998 ms-ról (1.78, első futás) 346–386 ms-ra csökkent. A zárnapló 112 sora (100 mp alatt):

| függvény | sor | leghosszabb tartás | leghosszabb várakozás |
|---|---|---|---|
| `previewStep` | 2 | **501,9 ms** (a másik 267,6 ms) | 0 |
| `settings()` | 45 | 1,0 ms | 454,6 ms |
| `sheetPath(_:)` | 44 | 12,7 ms | 231,3 ms |
| `adminMessages(now:)` | 15 | 0,9 ms | 167,6 ms |
| `load(_:user:unlocks:)` | 2 | 1,8 ms | 62,2 ms |
| `warm(_:)`, `flushOutside(only:)` | 4 | 0 ms | 66,7 ms |

Megállapítás: a lapok beolvasása már nem tartja a zárat (`load` 1,8 ms; az előmelegítés működik). A megmaradt kiugrások
két lökésben jöttek (19:30:55 és 19:31:23, 40–42 várakozó sor egy másodpercen belül), mindkettő egy-egy
**előnézet-készítés** (`previewStep`) alatt: az a tároló közös zárját 268, illetve 502 ms-ig tartotta, közben minden
kérés (`settings`, `sheetPath`) várt. A korábbi 638 ms-os kiugrásra adott magyarázat (a lapok első beolvasása) tehát
csak az egyik ok volt; a másik, most mért ok az előnézet készítése a közös zár alatt. Javítása: TODO.

### Az előnézet rajzolása a közös záron kívül (3b6f191)

`WorksheetStore.previewStep`: a zár alatt csak a rajz bemenete gyűlik össze (lap, szövegek, horgonyok, bélyegképek
listája), a rajzolás (`boardSVG`) zár nélkül fut, a képek beágyazása és a tárolt előnézet kiírása rövid zár alatt megy
(az élő lapok kiírása nélkül). Ha a lap fájlja a rajzolás alatt megváltozott, a kiírt előnézet ideje a kiolvasott
lapé lesz, így a következő kérés újrarajzolja.

Helyben (debug, `THINKNODES_LOCK_LOG=30`, 1000 dobozos lap): az előnézet első kérése 1,21 mp (rajzolás), közben
**egyetlen zárnapló-sor sincs** (előtte a teljes rajzolás a zár alatt futott); a második kérés a tárolt képből 22 ms.
Teljes Swift-kör: 371 teszt rendben. A Fedorán még nincs kint; a rajzolás alatti lapváltozás ágára nincs külön teszt.

### Zárnapló a Fedorán az 1.81-gyel (2026-12-13, 86e49e9)

Ugyanaz a próba, mint az 1.80-nál (10 virtuális résztvevő, 1000 dobozos lap, 2 × 20 mp, `THINKNODES_LOCK_LOG=50`,
a próba idejére tesztmód; utána visszaállítva, belépés nélkül a szerkesztő 303).

| futás | mentés | kijelölés átlag / 95% / max | mentés átlag / 95% / max | szinkron | konvergencia |
|---|---|---|---|---|---|
| 1. (újraindítás után) | 203 | 84 / 182,6 / 323,2 ms | 112,5 / 188,9 / 277,8 ms | 10 / 10 | rendben |
| 2. | 193 | 92,6 / 205,1 / 534,4 ms | 123,1 / 216,7 / 353,4 ms | 10 / 10 | rendben |

Zárnapló: 88 sor (1.80: 112). `previewStep` **nincs többé a naplóban**; 20 ms-nál tovább senki nem tartotta a zárat
(a leghosszabb naplózott tartás 12,7 ms, `sheetPath`). A leghosszabb várakozás 455 → 153 ms (`sheetPath` 152,9,
`settings` 121,5, `adminMessages` 109,3, `load` 92,9 ms).

Ami maradt: a várakozók most is két lökésben jelentkeznek (19:51:56 és 19:52:24, 36–38 sor egy másodpercen belül),
mindkettő a futás végén, amikor a 10 résztvevő egyszerre lép ki. A naplóban nincs hozzá hosszan tartó zárbirtokos:
vagy sok rövid tartás torlódik, vagy a zárat egy nem naplózott úton tartja valami (gyanú: az élő lap kiírása a szoba
kiürülésekor). Nincs kivizsgálva.

### A kilépéskori zárvárakozás oka; tartós mappalisták, előnézet-egyesítés (ez a commit)

Kivizsgálás (helyben, debug, `THINKNODES_LOCK_LOG=2`, 10 résztvevő, 1000 dobozos lap, 12 mp): nincs nagy zárbirtokos
és nincs naplózatlan zárút (minden zárhasználat a naplózón megy át), hanem sok rövid tartás torlódik. Minden kérés
minden útszintjén a szülőmappa listázódott a zár alatt (`checkName` → `directoryEntries`), a lap mappája a főlap
kikereséséhez is (`sheetNamesLocked`); ezek eddig csak egy olvasási menetre maradtak meg. Kilépéskor minden kilépő
felébreszti a többiek hosszú lekérdezését (10 résztvevőnél kb. 45 ébredés), mindegyik betölti a lapot és feloldja az
útvonalat: ez a lökés.

Javítás:
- `DirectoryListings`: a mappa tartalma, lapnevei és almappái a menetek között is megmaradnak, a mappa idejével (lstat)
  érvényesítve. A `settle`-nél (1 mp) frissebb idejű mappa értéke nem tárolódik (Linuxon a fájlidő durva szemcséjű;
  a git „racy” szabálya). A `checkName` a megjegyzett listából tudja, hogy a név létezik (nem kell `stat`).
- Az élő lap kiírásakor a gyorsítótárból kikerülő régi lap felszabadítása a záron kívül történik (`flushOutside`).
- Egyidejű előnézet-kérések ugyanarra a képre: egy rajzol, a többi megvárja és a tárolt képet kapja (`InFlight`).
- Kipróbálva és visszavéve: a symlink-ellenőrzés a megjegyzett mappalistából. A szerkesztett lap mappája gyakran
  változik, a frissen változott mappát a szabály szerint nem tárolja, így minden ellenőrzés a teljes mappát listázta
  (a zárnapló sorai 202 → 358–383).

| zárnapló (≥ 2 ms), teljes futás | előtte | utána |
|---|---|---|
| sorok | 1981 | 202–223 |
| `sheetPath` összes tartása / leghosszabb | 2492 / 15,1 ms | 153–179 / 7,2–7,7 ms |
| `load` összes tartása | 2082 ms | 35–60 ms |
| `update` (mentés) összes tartása | 770 ms | 13 ms alatt |
| leghosszabb várakozás | 39 ms | 12–13 ms |

Főoldal (Test projekt: 95 lap, 83 mappa; a projekt egy mappája előtte megváltozik): a lapszámlálás zártartása az
első, hideg kérésnél 493 ms volt; utána 41 → 32–34 ms. A maradék nem fájlrendszer-hívás (mintavétel): a debug build
laponkénti útvonal- és jogszámítása; releasben nincs mérve (a felhasználó kérésére release mérés nem készült). A
mappabejárás nem került ki a zár alól: a laponkénti számítás a zár alatti gyorsítótárakat használja.

Tesztek: `directoryListingsFollowFolderTime`, `listingCacheKeepsPathsAndCountsCurrent` (a tárolón át és kívülről
létrehozott / törölt lap és mappa azonnal látszik), `inFlightRunsOneAtATimePerKey`, `concurrentPreviewsAgree`;
teljes kör háromszor egymás után 375 Swift-teszt és minden JS-teszt rendben. Az `agentSeesAndRequestsSelections`
a teljes körben kétszer elbukott (3 mp-es tétlenségi idő terhelt gépen): 6 mp-re emelve, hibánál kiírja az eredményt.
A Fedorán még nincs kint.


### Mappánkénti lapszámlálás, összevont kilépési ébresztés, symlink a mappalistából (ez a commit)

Helyben, debug, a gép közben terhelt volt (más alkalmazások, load ~4), ezért a számok tájékoztatók.

- `DirectoryListings.settle`: nanoszekundumos fájlidőnél 50 ms, egész másodpercesnél (régi fájlrendszer) 1 mp. A
  symlink-ellenőrzés (`rejectLink`) ezzel újra a megjegyzett mappalistából dolgozik.
- Kilépés-visszajátszás (`node-collab-load.mjs test/szinkron/doboz-1000 10 12 --seed=1`, `THINKNODES_LOCK_LOG=2`):
  1. futás 227 sor (előtte 202–223), konvergencia rendben; 2. futás 360 sor, de abban az admin-felület
  lekérdezései is a mérőszerverre jöttek (`adminMessages` 42 sor), így nem összevethető. Fedorán zárnaplóval igazolandó.
- Kilépéskor a többiek várakozó lekérdezése egyszer ébred (150 ms-on belül összevonva), nem kilépőnként; a szoba
  változata azonnal új, így a közben érkező lekérdezés rögtön választ kap (`departuresWakeWaitersOnce`).
- Főoldal (Test projekt, egy mappa előtte megváltozik, ugyanaz a felhasználó): a lapszámlálás zártartása 32–39 → 6–7 ms,
  a válasz 57–71 → 27–30 ms. A gyorsítótár mappánként tárolja a lapszámot (kulcs: a mappa, a felhasználó; bélyeg: a mappa
  ideje és a gyökértől a mappáig minden beállításfájl). A `memoFolders` a megjegyzett almappa-listákon jár, fájlokat
  nem listáz.
- Előnézet: a rajzolás utáni „változott-e közben a lap” ellenőrzés eddig mindig a rajzolás előtti időt látta (az URL
  megjegyzi az erőforrás-értékeit), így a régi kép frissnek számított. Új URL-példánnyal javítva, teszt:
  `previewChangedWhileDrawing`.

Tesztek: teljes kör 391 Swift-teszt és minden JS-teszt rendben.
