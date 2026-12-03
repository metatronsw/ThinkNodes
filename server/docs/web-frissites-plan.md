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

### 5. A .web mappa megnyitása (későbbi terv, most nem készül el)
- Cél: a .web mappa úgy viselkedjen az oldaltérképen és a tallózóban, mint egy projektmappa: belelépve látszik a tartalma
  (almappák, fájlok), minden fájl külön feltölthető, cserélhető, átnevezhető, lomtárba tehető, almappa létrehozható.
- Ma a mappaműveletek a `.web` szegmenst tartalmazó útvonalat elutasítják (`createSubfolder`, lap áthelyezése), a
  mappalista a .web-et prezentációként mutatja. Megnyitáshoz:
  - a mappalista (`FolderFiles`) .web mappán belül is működjön, de lap (`.thnode`), `.settings.json` és rejtett fájl
    továbbra se kerülhessen bele / ne legyen kiszolgálható;
  - a .web-en belüli fájlok nem kapnak `mediaFiles` azonosítót (a .web fájljait a nevük azonosítja, a HTML a nevükre
    hivatkozik): a feltöltés, csere, átnevezés közvetlenül a fájlnéven dolgozik;
  - minden változás után ugyanaz történik, mint a Weboldal frissítésénél: JavaScript-jóváhagyás a tartalomhoz kötve, az
    élő ablakok újratöltése (`webUpdated` jelzés), új oldalváltozat;
  - jog: a .web szerkesztési joga (aki a lapot / mappát szerkesztheti).
- A 1. pont fájl-összefésülése ennek az első lépése (ugyanaz a szerveroldali írás: `WorksheetStore.writeWebFile`, WebUpdate.swift).
