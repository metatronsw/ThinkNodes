# Tanulmány: élő weboldal-ablak a .web dobozban (2026-11-26)

Állapot: **tanulmány, nincs megvalósítva.** A döntést igénylő kérdések a 9. pontban vannak.

## 1. Cél

- A .web mappára mutató linkes doboz (`link.kind == "web"`) kétféleképp jelenhessen meg: **statikus előnézeti kép** (mai
  működés) vagy **élő weboldal**, mintha a dobozban egy kis, önálló böngészőablak futna.
- Élő mód **csak a szerveren tárolt saját .web oldalakra** érhető el; külső cím (`link.kind == "url"`) és munkalap nem.
- A doboz átméretezése úgy hasson, mintha **a böngészőablakot méreteznénk át**: az oldal nézetablaka (viewport) a doboz
  mérete, a média-lekérdezések (`@media (max-width…)`) és a reszponzív elrendezés erre reagálnak. A vászon nagyítása
  viszont csak a képet nagyítja, az ablakméretet nem.

## 2. Mai állapot (amire építeni lehet)

| Terület | Most | Hol |
|---|---|---|
| Előnézet a dobozban | SVG `<image>` a `_tn-preview?w=&h=` címről, a doboz alakjára vágva | `editor.js` `renderNode` (`webPreviewHref`, `linkPreview`) |
| Előnézet mérete | **a doboz mérete vászonegységben = CSS-pixel**, 8-as lépésekre kerekítve; a Chromium ekkora ablakban fényképez | `WebScreenshot.boxSize`, `render` (`--window-size`) |
| Előnézet frissítése | háttérrenderelés, a kliens `&state=1`-gyel figyel, `&v=` újratölt | `web-preview-refresh.js` |
| Kiszolgálás | homokozó (`CSP sandbox allow-scripts allow-popups…`, átlátszatlan origin), tükrözött `<base>` bérlettel; a `../` a projektig | `WebPresentation.swift`, `serveWebPresentation` |
| Beágyazhatóság | **tiltva:** `X-Frame-Options: DENY`, `frame-ancestors 'none'` | `WebAsset.response` |
| Szerkesztő CSP | `default-src 'none'` → `frame-src` sincs, **iframe nem tölthető be** | `Rendering.swift` `response` |
| Vászonréteg | `.canvas-area > .canvas-layer > svg`; mozdulat közben csak a `.canvas-layer` CSS-transzformja változik, a nézet a mozdulat végén rögzül | `editor.js` `previewView`, `restLayer`, `commitView` |
| Doboz-tulajdonság | `staticPreview` (előnézet generálása ki) | `Model.swift` `Idea` |

A legfontosabb: **az előnézet ma is „ablakméretben” készül.** Ha az élő nézet nézetablaka szintén a doboz mérete
vászonegységben, az élő oldal és az előnézeti kép pontosan ugyanazt az elrendezést mutatja. Így a kép jó helyőrző
(betöltés közben, mozdulatoknál, leállított állapotban).

## 3. Alapelv

Élő módban a dobozban egy **homokozós `<iframe>`** van, amely a .web oldal saját címét tölti be
(`/projekt/…/web/név/`):

- `iframe` CSS-mérete = a doboz kirajzolt mérete vászonegységben (`drawn.width × drawn.height`) → ez a böngészőablak
  mérete. Átméretezéskor ez változik, az oldal újraelrendeződik, mint egy valódi ablaknál.
- A vászon nagyítása (`view.k`) csak transzform (`scale(k)`), az oldal nézetablaka nem változik. 50%-os nagyításnál
  ugyanaz az oldal látszik kisebben, nem a mobil elrendezése.
- Opcionálisan **oldalnagyítás** (`webScale`, pl. 25–200%): kis dobozban is az asztali elrendezés látszik. Ekkor az
  iframe mérete `drawn / webScale`, a transzform `scale(k · webScale)`. (A böngésző „Ctrl −” nagyításának felel meg.)

## 4. Megvalósítási változatok

### A) `foreignObject` a doboz csoportjában

Az iframe a doboz SVG-csoportjában, `<foreignObject>`-ben ül, mint ma a táblázat vagy a szövegfájl.

- **Előny:** helyes rétegsorrend (más dobozok, vonalak, fogantyúk takarhatják), a nagyítást az SVG-transzform intézi.
- **Hátrány – Safari:**
  - transzformált réteg alatt a `foreignObject` minden változása a teljes réteget újrafesti (PERF.md „Mit találtunk” 4.).
    Egy animált vagy görgetett oldal ezt **képkockánként** okozhatja. A kerülőút a nyugalmi transzform kikapcsolása,
    mint táblázatszerkesztéskor, de akkor a pásztázás indulása akad;
  - a saját réteget kapó elem `foreignObject`-ben nagyított vásznon nem kattintható (PERF.md 7.). Az iframe ilyen elem,
    tehát az interaktív mód Safariban valószínűleg hibás lenne.
- **Hátrány – újratöltés:** az iframe a DOM-ban való **áthelyezéskor újratöltődik** (elveszik az állapota). A Vue a kulcsolt
  dobozlistát rétegsorrend-változáskor (előre hozás, konténerbe tétel) `insertBefore`-ral rendezi át. Ez az iframe-et
  vagy a szomszédait mozgathatja. Állapottartó áthelyezés (`moveBefore`) csak az újabb Chrome-ban van, Safariban nincs.

### B) HTML fedőréteg a vászonrétegben (**javasolt**)

A `.canvas-layer` kap egy második gyereket az SVG fölött: `<div class="web-live-layer">`, benne az élő iframe-ek abszolút
pozícióval, a jelenet koordinátáiban.

- **Ingyen mozog:** mozdulat közben a `.canvas-layer` transzformja az SVG-vel együtt viszi (PERF.md 5. szabály: csak a
  réteg transzformja változik). A helyeket csak a nézet rögzítésekor kell újraszámolni (kevés iframe, olcsó).
- **Nincs `foreignObject`:** a Safari-féle teljes rétegújrafestés és a kattinthatósági hiba (A változat) nem érinti. Az
  iframe saját kompozit réteg, a tartalma csak azt festi újra.
- **Stabil DOM:** a fedőréteg listája azonosító szerint rendezett, a rétegsorrend `z-index`. Átrendezéskor nem mozog a
  DOM, az iframe nem töltődik újra.
- **Hátrány – rétegsorrend:** az élő ablak **minden SVG-tartalom fölött** van. A rá lógó doboz, vonal vagy a saját
  fogantyúi alatta maradnak. Ez valódi ablakként érthető („az élő ablak mindig felül”), de eltér a vászon többi elemétől.
  Enyhítések:
  - passzív állapotban `pointer-events: none`: a kattintás az alatta lévő SVG-dobozra megy (kijelölés, húzás, fogantyú
    működik, csak takarva van);
  - a kijelölt élő doboz fogantyúi és kerete a fedőréteg fölötti vékony SVG-ben is kirajzolhatók (csak a kijelöltnek);
  - ha egy másik elem rálóg az élő dobozra, az élő ablak helyett az előnézeti kép látszik (egyszerű, de meglepő lehet).
- A szerkesztés egyrétegű marad: a dobozon nincs szövegszerkesztés (`editsOnBox` a .web-re ma is hamis).

### C) Csak kattintásra élő („kattints az élő nézethez”)

Mint B, de az iframe csak akkor töltődik be, amikor a felhasználó aktiválja (dupla kattintás). Kilépéskor vagy
pásztázáskor újra az előnézeti kép látszik.

- **Előny:** nyugalomban nulla munka (PERF.md 1. szabály betartva), egyszerre legfeljebb egy élő oldal.
- **Hátrány:** a vásznon nem „fut” az oldal, csak használatkor. Nem egészen az, amit a kérés leír; **B állapotaként**
  viszont hasznos (lásd 5.3).

### D) Elvetve

- **Szerveroldali sűrű képernyőkép („ál-élő”)**: másodpercenként Chromium-kép. Drága a szerveren, nem interaktív.
- **Kliensoldali rajzolás vászonra** (iframe → `<canvas>`): homokozós, átlátszatlan origin miatt nem olvasható ki.
- **`allow-same-origin` a homokozóban**: **tilos.** A .web ugyanarról a szerverről jön, így az oldal szkriptje elérné a
  szerkesztő munkamenetét és API-ját (teljes fiókátvétel).

| | A) foreignObject | **B) fedőréteg** | C) kattintásra |
|---|---|---|---|
| Rétegsorrend | helyes | az élő ablak felül | felül, csak használatkor |
| Safari teljes rétegújrafestés | igen (animált oldalnál képkockánként) | nem | nem |
| Safari kattinthatóság nagyítva | valószínűleg hibás | rendben (mérendő) | rendben |
| Újratöltés átrendezéskor | igen | nem | nem |
| Nyugalmi költség | az oldaltól függ | az oldaltól függ, korlátozható | nulla |
| Bonyolultság | kicsi | közepes | kicsi (B része) |

## 5. Javasolt megoldás (B + C mint állapot)

### 5.1 Adatmodell

- Új doboz-tulajdonság: `webView: "live"` (ha hiányzik: előnézet, mint ma). A `.thnode`-ban tárolódik, minden
  szerkesztőnek közös. A `staticPreview` (előnézet generálása ki) független tőle és marad.
- Opcionális: `webScale` (oldalnagyítás, alap 1), később `webStart` (kezdő aloldal a .web-en belül).
- `Model.swift` `Idea`: új mezők a `CodingKeys`-ben és a dekóderben. `docs/node-types.md` „.web mappa”: leírás.

### 5.2 Kirajzolás

- Az SVG-doboz **változatlanul rajzolja az előnézeti képet**. Ez a helyőrző, és ez kerül az SVG-exportba is.
- A fedőréteg az élő dobozokhoz iframe-et tesz pontosan a doboz fölé, a doboz alakjára vágva (`clip-path` /
  `border-radius` a doboz geometriájából). A doboz kerete, árnyéka az SVG-ben marad.
- Iframe-attribútumok:
  - `sandbox="allow-scripts allow-popups allow-popups-to-escape-sandbox"`, **`allow-same-origin` nélkül**;
  - `allow=""` (kamera, mikrofon, helyadat, teljes képernyő ki);
  - `referrerpolicy="no-referrer"`;
  - `loading="lazy"`;
  - `title` = a .web neve.
- Méret: `width = drawn.width / webScale`, `height = drawn.height / webScale` (CSS-px). Transzform:
  `translate(…) scale(view.k · webScale)`, a forráspont a bal felső sarok.

### 5.3 Állapotok és kezelés

| Állapot | Mit lát | Egér | Mikor |
|---|---|---|---|
| alvó | előnézeti kép | a vászoné | nincs bekapcsolva, kívül esik, túl kicsi, túllépi a korlátot, „Animációk leállítása” |
| betöltés | előnézeti kép, majd áttűnés | a vászoné | az iframe `load` eseményéig |
| élő (passzív) | futó oldal | a vászoné (`pointer-events: none`): kijelölés, húzás, átméretezés | alapállapot élő módban |
| interaktív | futó oldal, kiemelt keret + „Élő – kattints a vászonra a kilépéshez” jelzés | az oldalé: kattintás, görgetés, gépelés | dupla kattintás a dobozon vagy Enter a kijelölt dobozon |

- **Kilépés az interaktív állapotból:** kattintás a vásznon az ablakon kívül. Az iframe a billentyűket is elnyeli, ezért a
  szerkesztő gyorsbillentyűi ilyenkor nem működnek, ami kívánatos. Az Esc-et a szülő nem kapja meg. Ha kell, a szerver a
  `<base>` mellé egy apró szkriptet tehet, amely az Esc-et `postMessage`-dzsel jelzi. A szerkesztő csak a saját élő
  iframe-jétől (`event.source`) fogadja el.
- **Görgő:** passzív állapotban a vászon nagyít, interaktívban az oldal görget.
- **Átméretezés = ablakméretezés:** a fogantyú húzásakor az iframe mérete képkockánként egyszer frissül (a mozdulatok ma
  is képkockánként összevontak), az oldal élőben újraelrendeződik. Ha egy oldalnál ez nehéz, választható, hogy a
  nézetablak csak elengedéskor változzon, addig a régi kép nyúlik.
- **Doboz húzása, más felhasználó mozgatása:** a fedőréteg elemének `transform`-ja követi; nincs újratöltés.
- **Navigáció az oldalon belül** megengedett (a .web többi oldala). Panelgombok: „Újratöltés” és „Kezdőlap” (az `src`
  visszaállítása). Mivel az origin átlátszatlan, a szülő nem látja az iframe címét.

### 5.4 Teljesítmény (PERF.md szabályai szerint)

Az élő oldal a felhasználó választása, ezért az 1. szabály („nyugalomban nincs munka”) alól tudatos kivétel. A
szerkesztőnek viszont korlátoznia kell:

- **Darabszám:** egyszerre legfeljebb *N* élő ablak (javaslat: 3). A többi előnézeti képpel alszik. Elsőbbség: az
  interaktív, a kijelölt, majd a nézet közepéhez legközelebbi.
- **Láthatóság:** csak a látható terület (+ a réteg pufferének) dobozai élnek. Ami 10 mp-ig kívül esik, az elalszik
  (`src` törlése, a memória felszabadul). Az oldal állapota ekkor elveszik; ezt a kérdést a 9. pont tárgyalja.
- **Méret a képernyőn:** ha a doboz a képernyőn kisebb, mint kb. 160 px (kis nagyítás), előnézeti kép látszik.
- **„Animációk leállítása” (`[data-still]`):** minden élő ablak elalszik (4. szabály szellemében).
- **Mozdulat közben:** a pásztázás és nagyítás csak a réteg transzformja, az iframe-et nem kell leállítani. Ha a mérés
  Safariban mégis akadást mutat, a mozdulat idejére az iframe `visibility: hidden` lehet (az előnézet látszik). Ez a
  fedőréteg elemein változtat, nem a vászon gyökerén.
- **Élesítés 100% fölött** (`perfOptions.sharp`): a réteg `will-change` váltásakor az iframe is újrarasztereződik. Mérni
  kell, hogy ez nem okoz-e villanást.
- **Kapcsolatvesztés** (9. szabály): az iframe-et nem kell újratölteni; a betöltött oldal működik tovább.

### 5.5 Biztonság és szerver

- **Csak saját .web:** az élő mód csak `link.kind == "web"` dobozon kapcsolható be. A cím a szerkesztőben a
  `webPresentationURL`-ből épül, ezért mindig a saját szerver `/…/web/név/` alakú címe.
- **Beágyazás engedélyezése, csak a saját originnek:** a .web HTML-válaszában `frame-ancestors 'self'` legyen
  (most `'none'`), és az `X-Frame-Options: DENY` kerüljön ki, vagy legyen `SAMEORIGIN`. Más oldal továbbra sem
  ágyazhatja be.
- **Szerkesztő CSP:** `frame-src 'self'` kiegészítés. Csak a szerkesztő oldalán kell, a többi oldal maradhat szigorú.
- **Jogosultság:** változatlan. Az iframe betöltése azonos webhelyű kérés, ezért a munkamenet-süti megy. A szerver a
  zárt .web-hez bérletes `<base>`-t ad, a homokozó erőforráskérései ezzel jogosultak (a mai mechanizmus). A publikus és
  zárt projektek szabályai ugyanazok, mint közvetlen megnyitáskor.
- **Ismert korlát (már ma is):** átlátszatlan originben a `localStorage`, a `sessionStorage` és a sütik nem érhetők el.
  Az ezeket használó oldalak hibát dobhatnak. Ez a homokozó ára, és élő módban is így marad.

### 5.6 Együttműködés, export, megtekintő

- A mód (`webView`) közös, az oldal belső állapota (görgetés, aloldal, űrlap) **mindenkinél helyi**, nem szinkronizált.
- A mások által végzett átméretezés élőben jön, és az iframe mérete követi.
- **SVG-export:** az előnézeti kép, mint ma (élő tartalom nem exportálható).
- **Megtekintő:** megszűnőben, ezért élő módot nem kap; előnézet és kattintásra megnyitás marad. A tervezett csak
  olvasható szerkesztőben az élő mód ugyanúgy működhet (passzív és interaktív állapot, átméretezés nélkül).

## 6. Kockázatok

| Kockázat | Valószínűség | Kezelés |
|---|---|---|
| Safari: transzformált rétegben lévő iframe pontatlan kattintási helye nagyítva | közepes | prototípus elsőként Safariban; ha hibás, interaktív állapotban a fedőréteg iframe-je kikerül a transzformált rétegből (a vászon mozdulatai alatt úgyis passzív) |
| Animált oldal ára a vászon képkockáiban | közepes | darabszám- és láthatósági korlát, mérés (7. pont) |
| Memória élő ablakonként (egy oldal tíz MB-os nagyságrend, mérendő) | biztos | korlát, elalvás láthatatlanul |
| Rétegsorrend-eltérés (B) | biztos | felhasználói döntés (9. pont) |
| Iframe-újratöltés váratlan DOM-áthelyezéstől | kicsi (B-ben) | stabil, azonosító szerinti lista; teszt rá |
| Hang, videó automatikus lejátszása | kicsi | a böngésző szabályai (felhasználói gesztus nélkül nincs hang); szükség esetén `allow="autoplay 'none'"` |

## 7. Prototípus és mérési terv

Az alábbi két első lépés kockázati próba, éles kód előtt:

1. **Kézi próba Safariban és Chrome-ban:** egy élő iframe a `.canvas-layer`-ben, egy animált .web oldallal. Ellenőrizni:
   kattintás 50%, 100%, 300% nagyításon; pásztázás; az élesítés (100% fölött) villanása.
2. **Mérés a PERF.md szerint** (valódi Chrome és Safari, release szerver, `--test`):
   - üresjárat: 0, 1, 3 élő ablak, statikus és animált oldallal. Elvárás: statikus oldalnál ~0–2%; animált oldalnál
     legfeljebb az oldal saját költsége, a vászon ne rajzolódjon újra miatta;
   - összetett pásztázás 100%-on, 3 élő ablakkal. Elvárás: 0 képkocka 50 ms fölött;
   - átméretezés közben képkockaidő egy reszponzív oldallal;
   - az eredmény a PERF.md-be kerül (új eszköz esetén a táblázatba is).
3. Utána a megvalósítás lépései:
   1. a szerver fejlécei és a szerkesztő CSP-je, Swift-teszttel (`frame-ancestors 'self'`, nincs `DENY`, más oldalra
      érvényes marad a tiltás);
   2. az adatmodell és a panel („Megjelenés: Előnézet / Élő”, „Oldalnagyítás”, „Újratöltés”, „Kezdőlap”);
   3. a fedőréteg-komponens és az állapotok;
   4. a korlátok (darabszám, láthatóság, méret, `[data-still]`);
   5. egy JS-teszt (`Tests/Editor`) az állapotgépre és arra, hogy átrendezéskor nincs újratöltés;
   6. dokumentáció: `node-types.md`, útmutató, `hotkeys.json` (dupla kattintás / Enter), README.

## 8. Mit nem old meg

- Külső weboldalak élő beágyazása (a kérés szerint nem cél; a legtöbb oldal úgyis tiltja a beágyazást).
- Az oldal állapotának megosztása a felhasználók között (közös görgetés, közös navigáció).
- Élő tartalom az SVG-exportban.

## 9. Döntést igénylő kérdések

1. **Rétegsorrend:** elfogadható-e, hogy az élő ablak a vászon többi eleme fölött van (B)? Vagy fontosabb a helyes
   sorrend (A), a Safari-kockázatok és az újratöltés árán?
2. **Aktiválás:** dupla kattintás (javaslat) vagy egyetlen kattintás lépjen interaktív állapotba?
3. **Egyszerre hány élő ablak** fusson (javaslat: 3)? Elaludjon-e a kívül eső ablak (memória), vagy őrizze meg az
   állapotát (több munka a háttérben)?
4. **Átméretezés:** élőben kövesse az oldal (javaslat), vagy csak elengedéskor méreteződjön át?
5. Kell-e **oldalnagyítás** (`webScale`), hogy kis dobozban is az asztali elrendezés látsszon?
