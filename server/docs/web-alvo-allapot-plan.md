# .web doboz: passzív / aktív / felfüggesztett állapot, gyors képkészítés – terv

2026-12-03. Előzmény: `web-elo-ablak-plan.md`. Megvalósítás előtt a `PERF.md` élő ablakos sorait el kell olvasni.

## Cél

- Görgetés vagy átméretezés után nem lehet látható különbség az élő és a nem élő állapot között.
- Kliensenként egy **aktív** .web doboz van: fut az animáció, a gombjai kattinthatók.
- A váltások legyenek gyorsak, villanás nélkül.
- A szerkesztő szála egyik állapotban se akadjon.

## A mai működés röviden

| Név | Mi ez | Ki látja | Feltöltés | Hol használjuk |
|---|---|---|---|---|
| Élő ablak | Homokozós iframe és híd (`web-bridge.js`). Csak a kijelölt és az interaktív doboz kapja meg. | Csak az adott böngésző | – | Szerkesztő vászna |
| Alvó | Az iframe törlődik, a HTML kikerül a memóriából, a doboz képet mutat. | – | – | Szerkesztő vászna |
| .web előnézet | A kezdőlap teteje, a legnagyobb rá mutató doboz méretében, a horgonyok helyével. Egy rejtett iframe-ben készül automatikusan. | Mindenki | Igen: `PUT /api/web-preview`, a szoba értesítést kap | Vászon, szerveroldali bélyegképek, SVG-export, horgonyos vonalak alvó dobozon |
| Pillanatkép | A doboz látott állapota (görgetés, aloldal). Kézzel, gombbal készül, a lappal mentődik (`webSnapshot`). | Mindenki | Igen | Mint az előnézet, és meg is előzi |
| Helyi kép (2026-12-03) | Elalváskor készül, ha a doboz görgetve van vagy aloldalon áll. | Csak az adott böngésző, újratöltésig | Nem | Szerkesztő vászna |

A kép a vásznon ebben a sorrendben dől el: helyi kép → Pillanatkép → .web előnézet.

## Kérdések és válaszok

### Mennyi memóriát foglal egy ilyen oldal?

Mérés, Chrome, a `web-live` lap, 2026-12-03:
- Iframe nélkül a lapfolyamat 448 MB, három élő ablakkal 520 MB, vagyis 72 MB-tal több. A böngészőfolyamat ehhez még 26 MB-ot tesz hozzá.
- Egy egyszerű próbaoldal így **kb. 25–30 MB**.
- Egy valódi, nehéz oldal (nagy képek, videó, sok JS) ennek többszöröse is lehet. Ezt nem mértem, a következő mérés része.
- Safariban nincs mérve.

### Muszáj mindig ki- és betölteni?

Nem. A fő gond az animáció volt, nem a memória. Egy futó animációjú oldal a szerkesztő szálát terheli, mert a homokozós oldal ugyanazon a helyen fut, mint a szerkesztő. Safariban ugyanazon a szálon fut.

A megállítás (`freeze`) már most ezeket tartja vissza:
- a képkocka-kéréseket (`requestAnimationFrame`),
- a `setInterval` és a rövid `setTimeout` időzítőket,
- a CSS-animációkat és -átmeneteket, valamint az `element.animate()` animációkat,
- a videót és a hangot.

Ennyi elég ahhoz, hogy az oldal a memóriában maradjon, csak álljon. Ezt nevezzük **felfüggesztett** állapotnak.

Nem tartja vissza:
- az oldalba ágyazott további iframe-ek animációit,
- a `Worker`-ben futó munkát,
- a hálózati kéréseket.

### Hány állapot kell?

Három:

| Állapot | Memóriában | Animáció | Egér, gombok | Mit mutat |
|---|---|---|---|---|
| **Passzív** | Nem | – | Nem | Képet |
| **Aktív** (kliensenként 1) | Igen | Fut | Igen | Az élő oldalt |
| **Felfüggesztett** | Igen | Áll (`freeze`) | Nem (`pointer-events: none`), a kattintás a szerkesztőé | Az élő oldalt, megállítva |

A felfüggesztett ablak magát mutatja, ezért **nem kell róla kép**: a görgetés, az aloldal és a méret pontosan az marad, ami volt. Ez adja a „nincs látható különbség” célt képkészítés nélkül.

Átmenetek:
- **Kijelölés:** aktív lesz. Az előző aktív felfüggesztett lesz.
- **Kijelölés megszüntetése:** felfüggesztett lesz.
- **A korlát túllépése** (legfeljebb N felfüggesztett, alapból 3, vagy memóriakeret): a legrégebben használt passzív lesz.
  - Előtte a felfüggesztett ablakról kép készül, tétlen időben.
  - Az iframe csak akkor törlődik, amikor a kép már kész. Így nincs villanás és nincs sietség.
- **Passzív doboz kijelölése:** betöltődik, és a mentett görgetés, illetve aloldal visszaáll.
- **Mozdulat** (pásztázás, húzás, átméretezés) alatt az aktív is áll, ahogy ma. Ilyenkor nincs ébresztés, ez a 2026-12-03-i javítás.
- **Újratöltéskor** minden doboz passzívan indul.

### Több fajta kép van? Kell mindegyik?

**.web előnézet (automatikus, közös, feltöltött)**
- Ez kell. Ezt látja mindenki, akinél a doboz nem él: például aki most nyitotta meg a lapot.
- A szerver ebből rajzolja a bélyegképeket és az exportot, mert a szerver nem futtathat böngészőt.
- A tárolt horgonyhelyek nélkül alvó dobozon a belső elemre kötött vonalak nem tudnának hova mutatni.

**Pillanatkép (kézi, közös, feltöltött)**
- Akkor kell, ha a lapon nem a kezdőlap teteje a kívánt kép, hanem egy görgetett rész vagy egy aloldal, például bemutatóhoz, exporthoz vagy bélyegképhez.
- Megmaradhat, de ritkán használt eszköz.

**Helyi kép (automatikus, csak az adott kliensé, nincs feltöltve)**
- Ma kell, mert az alvó doboz kiürül.
- A felfüggesztett állapottal csak a kiszorításkor készül, ezért ritka lesz.

### Van szerverre feltöltés?

Igen, kétféle: az előnézet és a Pillanatkép. A helyi kép nem megy fel.

### Minden kliensnek saját képet kell készítenie átméretezéskor?

Nem.
- **Az előnézet:** átméretezéskor elavul, és egy szerkesztő kliens készíti újra. Ma ez az, amelyik 2–2,6 mp véletlen várakozás után elsőként látja elavultnak. Feltölti, a többiek értesítést kapnak és újratöltik.
- **Javaslat:** az készítse, aki átméretezett. Nála a doboz úgyis él. Ha az élő ablak a kezdőlap tetején áll, a kép közvetlenül az élő ablakból készülhet, rejtett iframe és fix várakozások nélkül.
- **A többi kliensnél** az új kép megérkezéséig a régi kép nyújtva látszik, ahogy ma. A saját felfüggesztett ablakuk átméretezéskor maga rendeződik át.

## Miért lassú ma a képkészítés

Egy kép Chrome-ban kb. 460 ms, végig a szerkesztő fő szálán:

| Lépés | Idő |
|---|---|
| Híd | ~80 ms |
| A DOM sorosítása: a teljes oldal minden elemének kiszámolt stílusa, nem csak a láthatóé | ~340 ms |
| Beágyazás, raszter (SVG `foreignObject` → canvas) és webp-kódolás | ~40 ms |

Az előnézet ezen felül vár:
- a rejtett iframe betöltésére,
- fix 1,5 mp-et,
- előtte 2–2,6 mp késleltetést,
- és 2,5 mp csendet.

Az idő zöme tehát várakozás, nem munka.

## Gyorsítás

1. **Csak a látható rész sorosítása.** A doboz kivágásán kívüli elemek kimaradnak. Ez várhatóan a 340 ms nagy részét elviszi.
2. **Beágyazott erőforrások átmeneti tára .web-enként** (betűk, képek data URL-ként), hogy ne töltődjenek le minden képnél újra.
3. **Tétlen időben, darabolva.** `requestIdleCallback` és egy elemkeret, hogy egy kép se fogja meg egyben a szálat.
4. **Előnézet az élő ablakból**, ha az a kezdőlap tetején áll (lásd fent).
5. **Fix várakozások helyett jelzés.** A híd szóljon, ha az oldal betöltött, és két képkockán át nem változott.

## Lépések

1. **Állapotgép.** Passzív, aktív és felfüggesztett állapot az `editor.js`-ben (`allocateLive`, `liveSlots`).
   - A felfüggesztett ablakon `pointer-events: none` és `freeze`.
   - Korlát és LRU (`tnPerf.webSuspended: N`).
   - A teszteket (`Tests/Editor/web-live.mjs`) át kell írni.
2. **Kiszorítás képpel, villanás nélkül.** Kép a felfüggesztett ablakról, az iframe törlése csak utána. Ezzel a mai „helyi kép elalváskor” út ide költözik.
3. **Gyors képkészítés:** a gyorsítás 1–3. pontja.
4. **Előnézet** az átméretező kliensétől, az élő ablakból, jelzéssel: a gyorsítás 4–5. pontja.
5. **Mérés** (előre jelezve, röviden):
   - Chrome és Safari: processzorterhelés N felfüggesztett, animált ablakkal nyugalomban és pásztázás közben.
   - Memória valódi, nehéz oldallal.
   - A húzás indulásának késése (`chrome-dragdelay.mjs`).

## Megbeszélendő

- `*` A felfüggesztett ablakok száma vagy memóriakerete (javaslat: 3).
- `*` Kijelölés = aktív? Ma az első kattintás kijelöl és interaktívvá is tesz (BUGS). A javaslat: kijelöléskor aktív, kattintható is.
- `*` A Pillanatkép maradjon-e külön, vagy elég az előnézet és az aktív / felfüggesztett állapot.
- `*` Safariban a felfüggesztett, animált oldal valóban nem terheli-e a szálat. A BUGS korábbi, 186%-os mérése a mai időzítő- és médiamegállítás előtt készült, újra kell mérni.

## Előnézet: saját kép (döntés: 2026-12-03, „C + D”)

A felhasználó döntése: ne lássa senki más kliens feltöltött képét.

- **Saját kép (C):** minden kliens (a csak olvasó is) maga készíti el a .web doboz képét – a betöltött élő ablakból, ha az a
  kezdőlap tetején áll, különben rejtett ablakban –, és a böngészőjében tartja (IndexedDB `thinknodes-web-previews`,
  `web-snapshot.js storedPreview / storePreview`). Kulcs: cím | szélesség | magasság | nagyítás | az oldal változata (a
  szerver `_tn-preview?…&state=1` válasza: `{"page": …}`). Legfeljebb 80 kép, 30 nap; tár nélkül (privát ablak) a
  munkamenetre marad meg. A horgonyhelyek a kép mellett tárolódnak (passzív doboz horgonyos vonalai).
- **Megosztott kép csak szándékosan (D):** a pillanatkép (fényképezőgép gomb, `webSnapshot`) – ezt látja mindenki, ebből
  dolgozik az export, az oldaltérkép és a szkript nélküli lap.
- **A doboz képének sorrendje:** látott állapot helyi képe (munkamenet) → pillanatkép → saját előnézet → a szerver képe
  (a .web mappa saját `preview.*` képe vagy a helyettesítő kártya).
- **Megszűnt:** `PUT /api/web-preview`, `/api/web-stale`, a `webPreview` szobaértesítés, a letöltés előtti frissítés
  (`web-refresh.js` már nincs bekötve), a „legnagyobb doboz készíti” szabály; a szerver a régi `.név.web.tn-preview.*`
  fájlokat nem szolgálja ki (törlésük engedélyköteles, BUGS.md).

## Felfüggesztés memóriakerettel (2026-12-03)

A felhasználó kérdése: ha van memória, és a felfüggesztett ablak nem fogyaszt processzort / GPU-t, miért csak 3?
Tájékoztató mérés (Chrome, `web-sok` próbalap, 12 .web doboz): 8–12 felfüggesztett ablakkal az üresjárat ~0% CPU, a
pásztázás 60 fps, ablakonként kb. 20–30 MB. A 3-as korlát indokolatlan volt.

- **Rejtett felfüggesztés:** a kijelölésből kikerült ablak megáll (`freeze`), tétlen pillanatban kép készül az
  állapotáról (helyi kép), utána a csomagolója `visibility: hidden` (`.web-live.parked`, `liveHidden`): nem réteg, nem
  rajzolódik, a doboz a képet mutatja. Újra kijelölve azonnal látszik; a következő felfüggesztéskor új kép készül.
  A már képre vett ablak kiszorítása azonnali (nem kell újabb kép).
- **Memóriakeret:** `liveSlots` `budget` / `cost`: a betöltött ablakok becsült memóriája (web-live.js `pageCost`: 25 MB +
  20 MB / 1000 elem, a híd `metrics` üzenetének `elements` mezőjéből) legfeljebb `webBudget` MB (alapból
  `navigator.deviceMemory` × 100, 200–800; ahol nincs ilyen adat – Safari –, 400). Darabszám-plafon: `webSuspended` (24).
- **Kiszorítás:** a keret fölött a legrégebben használt; 5 perc háttérben töltött idő (`webAwayAfter`) után minden
  felfüggesztett. A képkockaszám-esésre figyelő szabály kimaradt: a rejtett ablak nem vesz részt a rajzolásban, a
  mozgatás sebességét nem befolyásolja (mérve), így nem lenne mihez kötni.
- **Nyitott:** a becslés durva (az oldal képei, JS-halma nincs benne); Safariban a memória és az üresjárat nincs mérve.

## Megvalósítás állása (a folytatáshoz)

Szakaszonként halad; minden szakasz végén ide kerül, mi készült el. Commit csak a felhasználó elfogadása után.

- [x] **0. Távoli mozgás simítása** (2026-12-03): `editor.js glideMotion / stepMotions / motionShown` – lineáris interpoláció az
  üzenetek ütemében; `tnPerf.motionLerp: false` kikapcsolja, `tnPerf.rate: MS` felülírja az ütemet (próbához). Próba két
  Chrome-klienssel (120 Hz, 300 px / 2 mp): simítás nélkül a képkockák 33%-án (50 ms) / 17%-án (100 ms) mozdult a doboz,
  simítással 100%-án; a legnagyobb lépés 6–8 px → 1,6–2,4 px. Éles szerveren még nincs kipróbálva.
- [x] **1. Állapotgép** (2026-12-03): `web-live.js liveSlots` `suspend` / `usedAt` (a kijelölésből kikerült, betöltött ablak
  felfüggesztve marad, a legutóbb használtak; alap 3, `tnPerf.webSuspended: N`, 0 = azonnali kiürítés); `editor.js
  allocateLive` (`liveUsed`). A felfüggesztett ablak megállítva áll (`syncLiveRun`), egeret nem kap (`.web-live` alapból
  `pointer-events: none`). Próba (Chrome): a görgetés megmarad, nincs újratöltés; 3 felfüggesztett ablakkal (animált is)
  nyugalomban ~0% processzor. Esc bármelyik élő ablakból kilép; az interaktív ablak betöltéskor fókuszt kap (`focusLive`).
- [x] **2. Kiszorítás képpel** (2026-12-03): a kiszoruló ablakról mindig helyi kép készül (`wantsLocalView`), tétlen
  pillanatban (`idle(600)`), az ablak addig a memóriában marad (`liveParting`).
- [x] **3. Gyors képkészítés** (2026-12-03): `web-bridge.js visibleElements` – a nézetablakot nem érintő blokkszintű részfák
  üres dobozként mennek át. A v1 oldalon (332 elem) a sorosítás 550 → 140 ms, a jelölés 823 → 301 KB.
  Hűség: `autoMargins` (flex- / rácselem `margin: auto` középre igazítása elveszett), `url(#…)` lapon belüli hivatkozás
  megmarad (SVG színátmenet), az előnézet a belépő animációk végállapotáról készül (`settle`; a fix várakozás 1500 → 400 ms).
  Nincs kész: a beágyazott erőforrások átmeneti tára, a darabolt (requestIdleCallback) sorosítás.
- [x] **4. Előnézet az átméretező kliensétől** (2026-12-03): `editor.js trackWebPreview` – ha a doboz ezen a kliensen él
  és a kezdőlap tetején áll, a kép az élő ablakból készül (`captureFrame`), különben rejtett ablakban. Két klienssel
  próbálva: A átméretez, a feltöltés rejtett ablak nélkül megy ki, B-nél megjelenik az új kép.
- [ ] **5. Mérés** – hiteles mérés (Chrome + Safari) hátravan. Safari működési próba kész (`safari-web-states.py`: zöld; a passzív kép Safariban eltér – BUGS.md). Tájékoztató:
  `chrome-dragdelay.mjs p300` 38 / 13 ms.
- [ ] **6. Többfelhasználós hibakeresés, kódtisztítás** – javítva: távoli húzásnál levágott doboz; Esc / fókusz
  felfüggesztett ablak mellett; a görgetősáv letakarta a jobb oldali sarokfogókat (élő dobozon nem lehetett átméretezni).
  Előadás-követés javítva (a `webNav` nem jutott el a követőhöz; a vezető doboza a követőnél aktív: `webLed`).
  Hátravan: éles szerveres próba (a felhasználóval).
  Takarítás kész (2026-12-03): a `webAll` (több élő ablak, `leftAt`, 10 mp-es elalvás) és a `webRest: false` /
  `webFreeze` ág, a `webLimit` kapcsoló és a négy régi mérőszkript törölve; a `liveSlots` csak a kijelölt + felfüggesztett
  kiosztást ismeri.

**Buktató a próbákhoz:** a `Tests/Perf/chrome.mjs` kikapcsolja a CSP-t (`Page.setBypassCSP`) – az élő oldal így külső
betűket is letölt, és az ilyen kliens által feltöltött közös előnézet eltér a valódi böngészőkétől. .web képet érintő
próbánál: `await chrome.send("Page.setBypassCSP", {enabled: false})` a megnyitás előtt.
