# WhiteBoard: egylapos, egyszerűsített projekt

## Parancs az új munkamenetnek

Az alábbi szöveg egy az egyben bemásolható egy új munkamenet első üzenetébe:

> Valósítsd meg a WhiteBoard projekttípust a `server/docs/whiteboard-plan.md` alapján. A tervet és a döntéseit a
> felhasználó jóváhagyta, a módosítás engedélyezett; ne kérdezz vissza, csak ha a terv és a kód ellentmond egymásnak,
> vagy olyan döntés kell, ami a tervben nincs benne.
>
> Előkészítés:
> 1. Olvasd el teljesen a `server/docs/whiteboard-plan.md`-t, az `AGENTS.md`-t és a `PERF.md`-t (mélyen
>    érintő változás), valamint a `server/docs/files-plan.md`-t és a `server/docs/sitemap-plan.md`-t a háttérhez.
> 2. Párhuzamosan más fejlesztés is fut ebben a mappában: ne nyúlj a más által módosított, commitolatlan fájlokhoz.
>    Dolgozz külön git worktree-ben, a `main` aktuális állapotából indított `whiteboard` ágon.
> 3. Ellenőrizd, hogy a terv „Állapot és előfeltételek” részében felsorolt kódhelyek még így vannak-e; ha valami
>    elmozdult, a terv szövegét igazítsd a kódhoz, mielőtt nekikezdesz.
>
> Végrehajtás:
> - A „Megvalósítás lépései” sorrendjében haladj (1. adatmappa → 8. tesztek). Minden lépés után futtasd a
>   `server/test.sh`-t az érintett témákra; a következő lépés csak zöld tesztekkel indulhat. Az 1. lépés után
>   (két adatgyökér) a teljes tesztkészletet is (`server/test.sh --all`), mert ez érinti a legtöbb meglévő kódot.
> - A WhiteBoard szabályai kerüljenek egy helyre (`server/Sources/ThinkCore/Whiteboard.swift`); a meglévő fájlokba csak
>   rövid ellenőrző hívások. A fájltakarítás hivatkozásgyűjtése egyetlen függvény legyen, minden doboztípusra teszttel.
> - Szerver: mindig a 8888-as porton, egyszerre csak egy. Ha már fut szerver (másik munkamenet), ne állítsd le: szólj,
>   és addig a Swift- és JS-tesztekkel ellenőrizz. Swift-változás után a futó szervert release builddel
>   (`server/deploy/build.sh`) kell újraindítani, és szólni kell róla. Böngészős ellenőrzéshez tesztmód:
>   `server/run.sh --port:8888 --test --whiteboards:../whiteboards` (a helyi `projects/` és `whiteboards/` mappával).
> - Az éles adatmappához (`/var/lib/thinknodes/...`) és külső szerverhez ne nyúlj. Fájl törléséhez (a helyi
>   próbaadatokon kívül) engedély kell.
>
> Lezárás:
> - Commit csak akkor, ha a felhasználó azt mondja: „elfogadva”; push soha.
> - A végén rövid összefoglaló magyarul: mi készült el, mi maradt, mely tesztek futottak. A megoldatlan hibák a
>   `BUGS.md`-be, a félretett tételek a `TODO.md`-be, a kész tételek a `DONE.md`-be (egy rövid mondat, dátummal).
>   Elfogadás után: `CHANGES.md` (csak felhasználói változás), `README.md` (WhiteBoard, `--whiteboards` kapcsoló),
>   `AGENTS.md` mappaszerkezet-sora (`whiteboards/`).
> - A terv „Nyitott kérdések” részét a megvalósítás közben a javaslatok szerint döntsd el, és írd be a tervbe, mit
>   választottál.

## Állapot és előfeltételek

Tervezési leírás, 2026-12-01. A döntések a felhasználóval egyeztetve (2026-12-01). Csak terv: a megvalósítás nem
kezdődött el.

- **Az előfeltétel teljesült:** az átnevezési napló (`Renames.swift`, `.renames.json`) a `0c5bed7` commitban beolvadt
  a `main`-be. A WhiteBoard ugyanazokat a fájlokat érinti (`Model.swift`, `Server.swift`, `FolderFiles.swift`), ezért
  a munka a `main` aktuális állapotából induljon.
- **Újrahasznosítható:** a törölt projekt visszaállítása új néven (`restoreProject(as:)`, 0c5bed7) a törölt WhiteBoard
  visszaállításához; a szkript nélküli űrlapok (a8ee96b, 7c048c3: új projekt / munkalap / mappa, lapműveletek) mintája
  az „Új WhiteBoard” és a kártyamenü műveleteihez, hogy szkript nélkül is működjenek.
- **Kódhelyek (2026-12-01):** az adatgyökér (`root.appendingPathComponent`) közvetlen használata: `Model.swift` 10,
  `ProjectPackage.swift` 3, `Chat.swift` 2, `Renames.swift` 1, `LinkPreview.swift` 1 helyen; a projektlista
  `FolderFiles.swift:423` és `TrackAccess.swift:61`. A projektcím feloldása: `Server.swift`
  `worksheetOrPresentation`; a szerkesztő bezárása: `editor.js` `sitemapAddress`; a doboztörlés párbeszédablaka:
  `editor.js` `deleteObjects`; fájl lomtárba tétele: `Model.swift` `trashTarget`; csomagexport:
  `ProjectPackage.swift` `PackageExportRequest`.
- **Névütközés:** már létezik **WhiteBoard nevű téma** (`server/Public/themes/WhiteBoard.json`, papír- és
  kartontextúrával), és a `TODO.md`-ben egy füzetlap-tétel is „WhiteBoard” néven hivatkozik rá. A felületen a
  projekttípus és a téma neve összetéveszthető (lásd „Nyitott kérdések”).

## Cél

Olyan projekttípus, amely a felhasználónak egyszerűbb: egy projekt = egy munkalap, megnyitáskor azonnal a szerkesztő,
nincs oldaltérkép és mappaszerkezet. A `.thnode` belső szerkezete nem változik, mindkét módban ugyanaz; a különbséget
a tárolás helye és a szerver, illetve a szerkesztő korlátozása adja.

- A WhiteBoardok **külön fizikai mappában** vannak (lásd „Tárolás”); a főoldalon külön szekcióban jelennek meg.
- Egy WhiteBoard pontosan egy munkalapot tartalmaz, almappa nélkül.
- Minden fájl a vásznon van; ami nincs a vásznon, az törlődik. Nincs (látható) lomtár a fájloknak.
- Nincs belső laplink, mert nincs másik lap; más projektre vagy WhiteBoardra mutató link megengedett.
- Módosításkor nincs projektszintű ellenőrzés (ki használja még a fájlt), mert csak egy `.thnode` van.

Lehetőségek:

- Meglévő projekt munkalapjának exportja önálló WhiteBoardként.
- WhiteBoard átalakítása projektté (és fordítva, ha a projekt megfelel a feltételeknek).

## Döntések

1. **Külön adatmappa.** A WhiteBoardok saját adatmappában vannak, a projektektől fizikailag elválasztva. A mód forrása a
   hely: ami a whiteboards-mappában van, az WhiteBoard. Külön `kind` jelző nem kell.
2. **Kapcsoló:** `--whiteboards:DIR` (a `--project:DIR` mintájára). Helyben az alapértelmezés a gyökérben lévő
   `whiteboards/` (a szerver mappájához képest `../whiteboards`), élesben `/var/lib/thinknodes/Whiteboards`.
3. **Közös névtér.** A WhiteBoard címe ugyanolyan, mint a projekté: `/<név>`. A névnek a két mappán át egyedinek kell
   lennie (létrehozáskor, átnevezéskor, importkor, átalakításkor ellenőrizve).
4. **Fájltörlés a munkamenet végén.** A vászonról lekerült fájl a közös szerkesztési munkamenet végéig megmarad (a
   Ctrl+Z, a kivágás-beillesztés és a Resign addig működik), és akkor törlődik, amikor az utolsó szerkesztő kilép,
   vagy a kapcsolata lejár.
5. **Ismeretlen fájl törlődik.** A WhiteBoard mappájában lévő, vásznon nem szereplő felhasználói fájl (kézzel
   bemásolt, félbemaradt művelet maradéka) is törlődik. A kézzel bemásolt fájl tehát elvész; ez tudomásul vett
   következmény.
6. **`.web` prezentáció engedélyezett**, és a doboz eltávolításakor a `.web` mappa is törlődik, ugyanúgy, mint a
   fájlok.
7. **Más projektre vagy WhiteBoardra mutató link megengedett;** csak a projekten belüli laplink tiltott (WhiteBoardon
   nincs is másik lap).
8. **Mentett állapotok maradnak, jelzéssel.** A `.version/` megmarad; régebbi állapot visszaállításakor a már törölt
   fájlra hivatkozó doboz „hiányzó fájl” állapotú lesz, és a szerver jelzi, mely fájlok hiányoznak.
9. **Beállítások két helyről.** A WhiteBoard beállításai (láthatóság, jelszó, szerkesztők kezelése, rögzítés) ugyanazon
   a panelen érhetők el a szerkesztőből és a főoldali kártya menüjéből is.
10. **`.thnode` a vásznon: a tartalma beolvad.** A vászonra húzott vagy feltöltött `.thnode` dobozai és vonalai az
    aktuális vászonra kerülnek (új azonosítókkal, a ledobás helyére eltolva), nem jön létre új lap.
11. **Export: a belső laplink abszolút link lesz.** Projektlap WhiteBoarddá exportálásakor a laplinkes doboz az
    eredeti projekt lapjára mutató (külső projekt-) linket kap.
12. **Törölt WhiteBoard lomtárba kerül.** Az egész WhiteBoard törlése ugyanúgy működik, mint a projekté: lomtárba
    kerül, az admin a Beállítások → Törölt projektek részben visszaállíthatja vagy véglegesen törölheti.

## Tárolás

```
ThinkNodes/
  server/
  projects/          ← projektek, fiókok, alkalmazásbeállítások, közös gyorsítótárak
  whiteboards/       ← WhiteBoardok (--whiteboards:DIR), saját .trash/-sel
    tabla/
      .settings.json
      tabla.thnode
      kep.png
      .version/ .chat.jsonl .log/ .preview*.webp …
    .trash/          ← törölt WhiteBoardok (Törölt projektek)
```

- Egy WhiteBoard mappája ugyanolyan szerkezetű, mint egy egylapos projekté, almappák nélkül. Ezért az átalakítás a
  két adatmappa közti áthelyezés (azonos fájlrendszeren átnevezés, különben másolás, majd a forrás törlése).
- Az alkalmazás szintű adatok (fiókok és jelszóhashek a `projects/.settings.json`-ban, `.sessions.json`,
  `.mentions/`, `.log-inbox/`, `.link-previews/`, `.package-staging/`, `.renames.json`) a projektek adatmappájában
  maradnak, közösen. A `.renames.json` (átnevezési napló) mindkét mappa címeit kezeli, mert a névtér közös.
- `run.sh`: a `--whiteboards` az abszolút útvonallá alakított kapcsolók közé kerül (mint a `--project`).
  `Launch.swift`: új kapcsoló és súgósor. `deploy/daemon.sh`: létrehozza a `$data_dir/Whiteboards` mappát, és átadja
  a `--whiteboards:` kapcsolót.
- `.gitignore`: `/whiteboards/`. Az AGENTS.md mappaszerkezet-szabálya („a gyökérben csak `server/` és `projects/`”)
  a `whiteboards/` mappával bővül; a helyi és az éles adat itt is külön kezelendő.
- A `WorksheetStore` ma egy adatgyökérrel (`root`) dolgozik; a projektmappát kb. 15 helyen közvetlenül ebből számolja
  (`Model.swift`, `ProjectPackage.swift`, `Chat.swift`, `Renames.swift`, `LinkPreview.swift`), a projektlistát két
  helyen (`FolderFiles.swift`, `TrackAccess.swift`). Ezeket egy közös feloldóra kell cserélni:
  `projectURL(név)` (melyik gyökérben van) és `allProjects()` (mindkét gyökér, típussal).

## Eltérések a mostani rendszertől

| Terület | Projekt (ma) | WhiteBoard |
|---|---|---|
| Tárolás | `--project` mappa | `--whiteboards` mappa |
| `/név` cím | oldaltérkép | átirányítás: `/edit/név/<lap>` |
| Szerkesztő bezárása | oldaltérkép (`sitemapAddress`) | főoldal |
| Új munkalap, új mappa | van | szerveren tiltva, felületen rejtve |
| `.thnode` vászonra húzása | almappa + laplink | a tartalma beolvad a vászonra |
| Belső laplink | van | nincs (mentéskor elutasítva) |
| Más projektre / WhiteBoardra mutató link | van | van |
| Doboz törlése | a fájl marad (files-plan 2. döntés) | a fájl a munkamenet végén törlődik |
| Vásznon nem szereplő fájl | megengedett | a munkamenet végén törlődik |
| Törlési párbeszédablak (`deleteObjects`, `/api/usage`) | van | nincs |
| `.web` prezentáció | van, törléskor a mappa marad | van, törléskor a mappa is törlődik |
| Beállítások | oldaltérkép „Projekt beállítások” | szerkesztő panel és kártyamenü |
| Átnevezés | projekt és lap külön | a WhiteBoard és az egyetlen lap neve együtt változik |
| Törlés egészben | lomtárba | lomtárba (a whiteboards-mappa `.trash/`-ébe) |
| Közvetlen fájlcím (`/név/fajl`) | van | marad |
| Log, csevegés | van | marad |

## A fájlok életciklusa

### Takarítás

A takarítás a WhiteBoard mappájának minden olyan felhasználói fájlját (és `.web` mappáját) törli, amelyre a lap egyik
doboza sem hivatkozik. Mikor fut:

- **a közös szerkesztési munkamenet végén** (utolsó szerkesztő kilépése vagy kapcsolatának lejárta,
  `Collaboration.swift`);
- **megnyitáskor, ha nincs futó munkamenet** (az ismeretlen, kézzel bemásolt fájlok miatt, 5. döntés);
- **a szerver indulásakor nem** (a félbemaradt munkamenetek fájljai az első megnyitáskor tisztulnak).

Munkameneten belül a mentés nem töröl semmit.

### Szabályok

1. **Hivatkozás:** a fájl akkor él, ha legalább egy doboz hivatkozik rá (`file.asset` → `mediaFiles`, `.web`-link).
   Több doboz is hivatkozhat ugyanarra a fájlra (duplikálás, másolás).
2. **Kivételek:** soha nem törlődik a rejtett fájl és mappa (`.settings.json`, `.chat.jsonl`, `.preview*`,
   `.youtube/`, `.log/`, `.version/`, `.upload-*` ideiglenes feltöltés) és a lap `.thnode` fájlja. A közös könyvtár
   (`common`) fájljai nem a WhiteBoard mappájában vannak, így nem érintettek.
3. **Feltöltés közbeni verseny:** a befejezett, de még dobozra nem került feltöltés (a fájl már a mappában van, a
   dobozt tartalmazó mentés még nem érkezett meg) türelmi listán van; a takarítás ezt kihagyja. A nagy fájl
   feltöltés közben `.upload-*` rejtett fájl, így az amúgy is kimarad.
4. **Külső fájlhivatkozás:** más projektből vagy WhiteBoardról beillesztett fájldoboznál (`file.source`) a fájl
   bemásolódik a WhiteBoardba; WhiteBoardban nincs más mappára mutató fájlhivatkozás.
5. **Mentett állapot visszaállítása** (8. döntés): a hiányzó fájlra hivatkozó doboz megmarad „hiányzó fájl”
   állapotban; a szerver a visszaállítás válaszában felsorolja a hiányzó fájlokat, a szerkesztő ezt kiírja. A hiányzó
   fájlú doboz a következő takarításkor nem okoz hibát (nincs mit törölni).

### `.thnode` beolvasztása (10. döntés)

- A lap dobozai és vonalai új azonosítókat kapnak, a ledobás helyére tolva, egy visszavonható lépésben.
- A `.thnode` fájlhivatkozásai: ha a fájl nincs mellette (sima `.thnode` feltöltés), a doboz „hiányzó fájl” lesz.
- ZIP-csomag vászonra húzásakor (javaslat): a csomag főlapja olvad be a fájljaival együtt; a többi lap kimarad, erről
  figyelmeztetés jön.
- A beolvasztott belső laplinkek abszolút linkké alakulnak, ha a cél létezik, különben a link törlődik.

## Átalakítások

- **WhiteBoard → projekt:** a WhiteBoard mappája átkerül a projektek adatmappájába. Onnantól a mostani szabályok élnek
  (a doboz törlése nem törli a fájlt, van oldaltérkép, új lap, mappa). A cím (`/név`) nem változik, mert a névtér
  közös.
- **Projektlap → új WhiteBoard (export):** a meglévő csomagexportra épül (`ProjectPackage.swift`,
  `PackageExportRequest`: `scope: "sheet"` csak a lap, `external: "copy"` a máshonnan hivatkozott fájlok bemásolása),
  majd importálás a whiteboards-mappába, új (egyedi) néven. Közben:
  - a belső laplinkes dobozok az eredeti projekt lapjára mutató abszolút linket kapnak (11. döntés);
  - a lap mappájának vásznon nem szereplő fájljai nem kerülnek át;
  - a csevegés és a mentett állapotok nem kerülnek át (javaslat).
- **Projekt → WhiteBoard helyben:** csak egylapos, almappa nélküli projektnél. A vásznon nem szereplő fájlokat az
  átalakítás előtt a felület felsorolja, és figyelmeztet, hogy az első takarításkor törlődnek. Minden más esetben az
  export az út.

## Megvalósítás lépései

1. **Adatmappa:** `--whiteboards:DIR` (`Launch.swift`, `run.sh`, `deploy/daemon.sh`), alapértelmezés `../whiteboards`,
   `.gitignore`. A `WorksheetStore`-ban `projectURL(név)` és `allProjects()` feloldó a közvetlen `root` használatok
   helyett; közös névtér-ellenőrzés létrehozáskor, átnevezéskor, importkor. Az átnevezési napló mindkét mappára.
2. **Modell és tiltások** (új fájl: `ThinkCore/Whiteboard.swift`, a meglévőkben csak rövid ellenőrző hívások):
   „Új WhiteBoard” létrehozása (mappa + egy lap). Szerveroldali tiltások: új lap, új mappa, almappás feltöltés,
   belső laplink mentéskor.
3. **Címzés:** a `worksheetOrPresentation` a WhiteBoard `/név` címét és a régi címeket (`?list`, `?viewer=…`) a
   szerkesztőbe irányítja; a szerkesztő bezárása a főoldalra visz.
4. **Fájlok életciklusa:** takarítás a munkamenet végén és munkamenet nélküli megnyitáskor; kivételek; feltöltési
   türelmi lista; külső fájl bemásolása; `.web` mappa törlése; „hiányzó fájl” állapot és jelzés a mentett állapot
   visszaállításakor.
5. **Szerkesztő:** Új munkalap / Új mappa / belső laplink parancsok elrejtése, a törlési párbeszédablak elhagyása,
   `.thnode` (és ZIP) beolvasztása a vászonra, a beállításpanel.
6. **Főoldal:** külön „WhiteBoardok” szekció, „Új WhiteBoard” gomb, a kártya a szerkesztőt nyitja, kártyamenü:
   beállítások, átnevezés, lomtárba, átalakítás projektté, rögzítés. Projekt lapjának menüjében: „Exportálás
   WhiteBoardként”. Admin: a Törölt projektek lista a törölt WhiteBoardokat is mutatja (típussal).
7. **Átalakítások:** WhiteBoard → projekt, projektlap → WhiteBoard (export), projekt → WhiteBoard helyben.
8. **Tesztek** mindkét módra: tiltások, átirányítás, közös névtér, takarítás (visszavonás a munkameneten belül,
   duplikált doboz, feltöltési verseny, rejtett fájlok, ismeretlen fájl, `.web` mappa), mentett állapot hiányzó
   fájllal, beolvasztás, átalakítások, törlés és visszaállítás. Utána README, CHANGES, AGENTS.md mappaszerkezet.

Becslés: a szerverrész (1–4., 7.) néhány száz sor, ebből az adatmappa szétválasztása (1.) a legkockázatosabb; a
felület (5–6.) a nagyobb munka.

## Kockázatok

- **Végleges adatvesztés:** a munkamenet végén törölt fájl nem állítható vissza, a kézzel bemásolt fájl az első
  megnyitáskor elvész. Tudatos döntés (4–5.), de várható panasz.
- **A takarítás hibája adatot töröl:** egy hiányos hivatkozás-felismerés (új doboztípus, új fájlhivatkozás-mező) élő
  fájlokat törölhet. Ellenszer: a hivatkozott fájlok gyűjtése egy helyen, és teszt minden doboztípusra; új doboztípus
  felvételekor ezt is frissíteni kell.
- **Két adatgyökér:** a `root` közvetlen használata kb. 15 helyen; egy kimaradt hely a WhiteBoardot nem találja, vagy
  rossz mappába ír. Ellenszer: a közvetlen használat megszüntetése, teszt mindkét gyökérrel.
- **Két szabályrendszer:** a „WhiteBoard-e?” ellenőrzés sok helyre kerül; a tesztmátrix megduplázódik. Ellenszer: egy
  helyen (`Whiteboard.swift`) összegyűjtött szabályok.
- **Ütközés a párhuzamos fejlesztéssel:** ugyanazok a fájlok (`Model.swift`, `Server.swift`); külön ágon (worktree)
  kell dolgozni, és beolvasztás előtt a `main` friss állapotára hozni.
- **Áthelyezés eltérő fájlrendszer között** (élesben a két mappa más lemezen lehet): másolás és törlés, nem atomi;
  hiba esetén a forrás marad meg.

## Nyitott kérdések (kisebbek, megvalósításkor eldönthetők)

- ZIP-csomag vászonra húzásakor csak a főlap olvadjon be (javaslat), vagy legyen tiltva?
- Export WhiteBoarddá: a csevegés és a mentett állapotok ne kerüljenek át (javaslat)?
- A WhiteBoardnak lehet-e leírása (a lap leírása), és hol látszik oldaltérkép nélkül?
- Névütközés a WhiteBoard témával: a projekttípus felületi neve maradjon „WhiteBoard” (és a téma kapjon más nevet),
  vagy a típus kapjon más felületi nevet? A belső név (`--whiteboards`, `whiteboards/`, `Whiteboard.swift`) marad.
