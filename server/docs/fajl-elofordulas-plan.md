# Fájlok előfordulása a fájlböngészőben – tanulmány

Cél: a fájlböngészőben minden fájl és `.web` weboldal mellett, **a sor bal szélén** látszódjon:

- hányszor szerepel **ezen a munkalapon** (a kép mostantól több példányban is lehet, 2026-12-18),
- és hogy szerepel-e **más lapo(ko)n**, ha igen, hány lapon, és melyeken (rámutatásra).

A jelzés egy kéréssel, a megnyitáskor azonnal álljon elő, és a böngésző minden használatánál ugyanígy működjön: beszúrás, tallózás, táblázat forrása, csere, MCP `browse`.

## Döntés és megvalósítás (2026-12-18)

A felhasználó döntései a tanulmány után – ezek felülírják a lenti javaslat eltérő részeit:

- Forma: a sor **végén** `Fájlnév … [3]`, külön oszlop nélkül; ha sehol sem szerepel: `⌀` zárójel nélkül (a korábbi ☒ helyett);
  egy lapnál nincs jel, csak 2-től.
- Csak a projekt lapjain belül számol, a **rejtett lapokkal együtt**; csak a **lapok száma** van nyilvántartva és kiírva.
- **Inkrementális index mentéskor**; **abszolút mentés**, amikor minden szerkesztő elhagyta a lapot; **felülvizsgálat**
  (teljes újraépítés), amikor mindenki elhagyta a projektet.

Megvalósítás:

- `ThinkCore/UsageIndex.swift` (`UsageBook`): projektenként lap → elemkulcsok (`f:<tulajdonos mappa>/<név>`,
  `w:<.web hivatkozás>`), és ebből elem → lapszám. Lemezen: `<projekt>/.usage.json` (rejtett, a listákban nem látszik).
- Mentés: `WorksheetStore.update` végén `noteSheetSaved` (a zár után; ha a lap nyers hivatkozásai nem változtak, nincs
  újraszámolás). Első kérdéskor a lemezről töltődik, ha nincs, teljes bejárás.
- `Collaboration.roomClosed`: `usageSheetLeft` (a lemezre írás), és ha a projektnek nincs több szobája,
  `usageProjectReview` (teljes bejárás).
- `GET /api/browse/<mappa>?sheet=<lap>`: a fájl- és .web-bejegyzések `sheets` mezője a lapszám a kérő lap nélkül; a kliens
  (`file-browser.js`) a megnyitott lapot élőben adja hozzá (`placed`). A közös könyvtár nem kap számot; más projekt fájljánál
  a szám a saját projektjének lapjait mutatja.

## Mi van már meg

| Elem | Hol | Mire jó |
|---|---|---|
| `usageIndexLocked(project)` | `ThinkCore/Model.swift` | A projekt **összes** közös eleméről (fájl a tulajdonos lap mappájában, `.web`) megmondja, melyik lap melyik dobozai használják. Egyszerre készül el az egész projektre, és a `ProjectMemo` megjegyzi (érvényes, amíg a projekt mappáinak ideje nem változik, legfeljebb 30 mp-ig). |
| `SharedTarget.file(owner:name:)` / `.web(reference:)` | ugyanott | Egységes kulcs: a fájl a tulajdonos lap URL-jével és a **valódi fájlnévvel** (a `mediaFiles` belső azonosítója már feloldva). Így a belső azonosítóval és a névvel hivatkozó dobozok ugyanoda számítanak. |
| `fileUsage(asset:at:)`, `/api/usage` | Model.swift, Server.swift | Ugyanebből az indexből egy elem használata. Ma a törlés kérdése (`chooseRemoval`: „Még N további lapon…”) használja. |
| `linkedFiles(project:)` | Model.swift | Az oldaltérkép „nincs lapon” jelzése. Külön bejárás, de ugyanabban a memóban. Ez a más projektből abszolút linkkel mutatott fájlokat is számolja. |
| `placed(entry, source, place)` | `editor.js` → `file-browser.js` | Ma csak a ☒ („nincs ezen a lapon”) jelzés a sor végén, a betöltött lapból (`placedFile`) számolva, kliens oldalon. |

A „melyik lap használja” kérdésre tehát van gyors, megjegyzett szerveroldali válasz. Hiányzik, hogy a böngésző **listázása** egyszerre adja vissza, és hogy a felület megjelenítse.

## Javasolt megoldás

### 1. Szerver: a listázás hozza a használatot (egy kérés, nincs fájlonkénti lekérdezés)

- `BrowseListing.Entry` új, elhagyható mezője: `uses: [{sheet, title, count}]`. Ez a többi lap, ahol az elem szerepel, és ott hány doboza van. Ha nincs ilyen lap, a mező hiányzik, így a válasz nem nő.
- `browse(_:)`:
  1. Egyszer lekéri a `usageIndexLocked(project)`-et (memóból általában azonnal jön).
  2. A mappa minden fájljához és `.web`-jéhez felépíti a `SharedTarget`-et: tulajdonos lap = a listázott mappa, név = a fájl neve. Ez szótárkeresés, O(1).
  3. A kérésben átadott saját lapot (`?sheet=`) kihagyja, mert azt a kliens számolja élőben (lásd 2.).
- Ugyanez megy az MCP `browse` eszközbe is (`uses` mező, angol leírással). Ez nem új eszköz, csak bővítés: a `/` parancslistához nem kell új tétel, de a `commands.mjs` ellenőrzését futtatni kell.
- Költség:
  - Első híváskor a projekt lapjainak egyszeri beolvasása. Ez ma is megtörténik az első törlésnél vagy az oldaltérképnél.
  - Utána a memó miatt a listázás csak szótárkeresés.
  - A megjegyzett mappaidő-lista (`memoFolders`) már ma is olcsó, mert csak a megváltozott mappák listázódnak újra.

### 2. Kliens: „ezen a lapon” élőben, a betöltött lapból

- A saját lap számát a szerkesztő adja, a jelenlegi `placed` visszahívás helyett egy `uses(entry, source, place) → szám` függvénnyel.
- Ugyanazt az azonosítást használja, mint a `placedFile`: azonos mappa, és azonos belső azonosító vagy név.
- Így a még nem mentett változás (épp beszúrt kép, törölt doboz) is azonnal látszik, a szervernek nem kell a friss mentésre várnia.
- A `placedFile` képekre ma `null`-t ad (több példány engedélyezve). Ezért kell egy számoló párja (`placedCount`), ami a képeket is számolja.

### 3. Megjelenés a sorban (bal oldal, egységes oszlop)

```
[ 2 ]  🖼 logo.png            ← 2 doboz ezen a lapon
[ 1 ⧉3 ] 📄 adatok.csv        ← 1 itt, és 3 másik lapon
[ ⧉1 ]  📄 jegyzet.md          ← itt nincs, 1 másik lapon
[ · ]   📄 regi.pdf            ← sehol nincs lapon (a mai ☒ helyett)
```

- **Fix szélességű bal oszlop** (kb. 36–44 px, `tabular-nums`), hogy a nevek egy vonalba essenek.
- Saját lap: kiemelt szám (accent szín).
- Más lapok: halvány „⧉N” (vagy a meglévő ikonkészletből egy „lapok” jel), ahol N a **lapok** száma, nem a dobozoké.
- Rámutatásra (title) a lapok neve és a dobozok száma, pl. „Ezen a lapon: 2 · Másik lapon: Kezdőlap (1), Terv (2)”. A törlés kérdése ugyanezt a szöveget használja (közös formázó).
- Sehol nem használt fájl: halvány pont vagy üres hely. A sor végi ☒ megszűnik, mert ugyanazt jelentené.
- Mappa és munkalap sorában az oszlop üres marad (a mappa a nevek igazítása miatt mégis kapja az üres helyet).
- Később, ha kell: kattintásra a lap megnyitható (a helyi menüből „Megnyitás itt: …”).

### 4. Frissülés

- A böngésző megnyitásakor a listázás friss adatot hoz: a memót a lapok mentése (mappaidő) érvényteleníti.
- Nyitott böngészőnél:
  - beszúrás vagy törlés után a saját lap száma kliens oldalon újraszámolódik (`draw()`);
  - a más lapok száma a következő mappaváltásig vagy újranyitásig marad. Ez elfogadható, mert a böngésző rövid életű ablak.
- Más szerkesztő élő változása: a meglévő lapváltozás-jelzésre (`page-updates`) ráköthető a lista újrakérése, de ez nem első lépés.

## Egységesítés: egy index, három felhasználó

A `usageIndexLocked` legyen a „ki használja” kérdés **egyetlen** forrása:

1. **Fájlböngésző** – `uses` a listázásban (új).
2. **Törlés kérdése** – `/api/usage` (ma is ezt használja).
3. **Oldaltérkép** „nincs lapon” jelzése – ma a `linkedFiles` külön bejárás.
   - Átírható úgy, hogy a saját projektre az indexből számoljon (kulcsok halmaza).
   - Csak a más projektből jövő abszolút linkek és a lap előnézeti képe maradnak külön.
   - Így egy projektbejárás elég kettő helyett.

## Kockázatok, nyitott kérdések

- \* **Mit számoljon a „más lap”:** csak a projekt lapjait (javasolt, ez gyors és a memóban van), vagy a más projektből abszolút linkkel mutatott használatot is?
  - Az utóbbi a `linkedFiles` mintájára minden projekt indexét kérné.
  - Ritka eset, a rámutatásban lehet „és más projektből is”.
- \* **Lapok száma vagy dobozok száma** a „⧉N”-ben? Javaslat: lapok száma, a dobozok száma a rámutatásban.
- \* **Közös könyvtár** (`isCommon`) fájljai: ezek nem a projekt fájljai, a jelzés kimarad. Vagy mutassuk a projektben való használatukat?
- **Nagy projekt:** az első listázás a projekt összes lapját beolvassa.
  - A mai törlés és az oldaltérkép ugyanezt teszi, így új költség nincs, de mérni kell (rövid, előre jelzett mérés).
  - Ha lassú, a következő lépés a mentéskor karbantartott (inkrementális) index: a lap mentésekor csak az ő dobozai cserélődnek az indexben.
- **Rejtett vagy zárolt lap:** a lap neve csak akkor jelenjen meg, ha a felhasználó látja a lapot. Különben csak a szám, pl. „+1 rejtett lap”.

## Lépések

1. `Model.swift`:
   - `BrowseListing.Entry.uses`;
   - `browse(_:sheet:)` az indexből;
   - a láthatósági szűrés (rejtett lap).
2. `Server.swift`: `/api/browse` `?sheet=` paramétere. MCP `browse`: `uses` mező és leírás.
3. `file-browser.js`:
   - bal oszlop, közös `usageText` formázó;
   - a ☒ helyett a jelzés;
   - `placed` → `uses` visszahívás.
4. `editor.js`: `placedCount` (képeket is számol), átadás a böngészőnek.
5. `app.css`: `.file-browser-uses` oszlop.
6. Tesztek:
   - egységteszt az `uses` mezőre (fájl belső azonosítóval és névvel, `.web`, kép több példányban, rejtett lap);
   - `commands.mjs`;
   - böngészős próba a Test projekt egy témamappájában (`projects/test/fajl-elofordulas`).
7. Később: `linkedFiles` átállítása az indexre.
