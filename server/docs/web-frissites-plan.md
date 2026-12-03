# .web oldal frissítése, önálló .html, horgonyos vonal elhalványulása (2026-12-03, terv)

## Mai állapot (kódból)

| Feltöltés | Szerkesztő vászna (ráejtés) | Oldaltérkép (Feltöltés gomb / ráejtés) |
|---|---|---|
| ZIP weboldallal (gyökérben `index.html` vagy egyetlen `.html`) | `.web` lesz, a vásznon webdoboz | **sima ZIP-fájl lesz** (csak a ThinkNodes-csomagot ismeri fel) |
| Mappa weboldallal | kérdés: weboldalként / fájlokként | kérdés: weboldalként / fájlokként |
| Önálló `.html` | sima fájl (kóddoboz) | sima fájl |
| Ugyanaz a weboldal újra | új `név-2.web`, a doboz a régire mutat | ugyanígy |

- A felismerés tartalom szerint megy, a `.web` végződés nem kell. Ha mégis ott van, a név elromlik: `oldal.web.zip` →
  `oldal_web.web` (WebArchive.folderName a pontot `_`-ra cseréli).
- Meglévő .web tartalmát a felületről nem lehet cserélni, csak a szerver lemezén.

## Javaslat

### 1. Weboldal frissítése (meglévő .web tartalmának cseréje)
- Belépés: a .web doboz eszközei között **Weboldal frissítése** gomb (feltöltés ikon). Az oldaltérképen a .web ma csak
  link (nincs helyi menüje): ott az 5. pont (mappa megnyitása) hozza el. Fájlválasztó: ZIP, mappa vagy fájl(ok); ráejtés a dobozra nem (ma a ráejtés a vászonra tesz).
- **ZIP vagy mappa → teljes csere**: kicsomagolás rejtett ideiglenes mappába (a mai ellenőrzésekkel: méret, fájlszám,
  `..`, link), utána egy lépésben a régi helyére; a régi változat a projekt lomtárába (visszaállítható).
- **Egy vagy több fájl → összefésülés**: az azonos nevű fájl cserélődik, az új bekerül, a többi marad (pl. csak egy kép
  vagy a CSS cseréje). Cél: a .web gyökere, vagy ha az azonos nevű fájl almappában egyértelműen megvan, oda.
- Marad: a doboz linkje, a név, a publikus jog (`.settings.json`), a rá kötött vonalak (ha a horgony elem eltűnt, a vonal
  a doboz széléhez fut, mint ma).
- JavaScript: adminisztrátor frissítése jóváhagyott marad, másé jóváhagyásra vár (a mai tartalomhoz kötött szabály).
- A nyitott szerkesztőkben a .web élő ablakai újratöltődnek (jelzés a lap élő csatornáján), a képek újra készülnek (az
  oldalváltozat a teljes tartalmat követi – web-kepek-plan.md).
- Jog: aki a lapot szerkesztheti (mint a ZIP-feltöltésnél).

### 2. Önálló .html → saját .web
- A vászonra és az oldaltérképre feltöltött `.html` / `.htm` azonnal `név.web/` mappát kap, benne a fájl az eredeti nevén
  (az egyetlen HTML a kezdőlap; a Weboldal frissítésével az azonos nevű új változat cseréli); a vásznon webdoboz. A
  meglévő HTML-fájldoboz másolása (más projektbe) fájl marad.
- A HTML által hivatkozott képek nincsenek benne: utólag a Weboldal frissítése (fájlok összefésülése) teszi hozzá, vagy
  `../` hivatkozással a projektmappából érhetők el.
- A már feltöltött `.html` fájlok maradnak, ahogy vannak.

### 3. Nincs szükség `.web` végződésre
- Felismerés továbbra is tartalom szerint; a név végéről a `.web` (és `.web.zip`) levágódik: `oldal.web.zip` → `oldal.web`.
- Az oldaltérkép ZIP-feltöltése is felismeri a weboldalt (mint a vászon), nem sima ZIP-fájl lesz belőle.

### 4. Kigörgetett horgony – már így működik, nincs teendő
- Ellenőrizve a kódban: a horgony téglalapja a doboz határaira van szorítva (szerkesztő: `geometry.js anchorBox`,
  export: `Rendering.swift anchorBox`). A kigörgetett elemnél a vonal vége a doboz szélén áll meg, ott, ahol az elem
  kiment (az elem vízszintes / függőleges kiterjedésének a dobozba eső része), részben látszó elemnél a látszó részhez fut.
  Nincs maszk, nincs rétegváltás; görgetéskor csak a vonal útja változik (újrafestés).
- Elvetett változatok: elhalványulás maszkkal (görgetéskor képkockánkénti újrarétegezés, PERF.md 10.); a vonal a doboz
  mögé (két .web doboz közötti vonalnál a látszó véget is eltakarhatja).

### 5. A .web mappa megnyitása (elkészült, 2026-12-03)
- Az oldaltérkép fájában a .web mappaként nyitható (`<details>`, alapból csukva): almappák és fájlok, mappák elöl; a .web
  neve a weboldalt nyitja új lapon, a fájl a .web címén (`/projekt/…/név.web/útvonal`) nyílik. Rejtett elem,
  `.settings.json` és link nem látszik; legfeljebb 600 elem, 8 mélység (`WorksheetStore.webContents`).
- Kezelési joggal (a projekt adminja és szerkesztői, mint a Weboldal frissítésénél) minden elemen „⋯” menü:
  - mappán (a .web gyökerén is): **Feltöltés ide** (szkripttel; az azonos nevű fájlt cseréli) és **Új mappa**;
  - fájlon: **Csere…** (a választott fájl a régi nevén kerül a helyére);
  - minden elemen (a gyökér kivételével): **Átnevezés**, **Lomtárba**.
  - Fájlok ráejtése a .web-re vagy egy mappájára: oda kerülnek (mappát ráejteni nem lehet).
- Szerver: `/api/web-file` `dir` paraméterrel (pontosan abba a mappába, keresés nélkül), `/api/web-form/<mappa>`
  (`mkdir`, `rename`, `trash`; szkript nélkül űrlap, utána vissza az oldaltérképre). Minden változás után ugyanaz
  történik, mint a Weboldal frissítésénél: JavaScript-jóváhagyás a tartalomhoz kötve (adminisztrátoré jóváhagyott),
  `webUpdated` jelzés a nyitott szerkesztőknek, a fa frissül. A lenyitott .web az élő frissítés után is nyitva marad.
- Lomtár: a .web-ből kivett elem `.trash/.versions/<UUID>/…/név.web/…` alá kerül, a .web mappája ott `.tn-web-part`
  jelölést kap (benne a kivett elem útvonala); a lomtár listája így az elemet mutatja (eredeti helyével), nem egész
  weboldalként, és visszaállítható, amíg a .web megvan.
- A .web-en belüli fájlok nem kapnak `mediaFiles` azonosítót (a HTML a nevükre hivatkozik); átnevezéskor a weboldal
  hivatkozásai nem követik.
- Nem készült el: a .web átnevezése / lomtárba tétele / publikussá tétele az oldaltérképről (a doboz eszközeiből megy);
  lap (`.thnode`) a .web-be nem kerülhet.
