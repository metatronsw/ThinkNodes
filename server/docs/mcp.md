# MCP használati útmutató: fájlok, weboldalak, vonalak a weboldal elemeire

Ez a leírás azt mutatja be, mit tud egy külső AI (Codex, Claude Code …) a ThinkNodes MCP-végpontján a fájlokkal és a
weboldalakkal, és mit kell tőle kérni. A döntések, a kód és a többi eszköz (lapok, stílus, elrendezés, témák) a
[mcp-plan.md](mcp-plan.md)-ben van. Az AI ugyanezt angolul kapja meg: röviden a kapcsolódáskor, részletesen a `guide`
eszközből (`Sources/ThinkMcp/McpGuide.swift`). Ha egy eszköz változik, mindkét szöveget át kell írni.

## 0. Csatlakozás: egy végpont, egy token

A végpont címe `https://<szerver>/mcp` (az `mcp` foglalt projektnév). A tokent belépés után a **Fiókom → AI-hozzáférés**
oldalon (`/account/mcp`) lehet készíteni; egy felhasználónak több tokenje lehet (gépenként, programonként), mindegyik
visszavonható, és az Admin is törölheti őket. A token a kliens `Authorization: Bearer <token>` fejlécében megy; címben
(`?mcp=`) nem adható meg. A régi, projektenkénti címek (`/<projekt>/?mcp`) és tokenek megszűntek (2026-12-10).

- A token a felhasználóhoz tartozik, nem a projekthez: az AI a felhasználó jogaival dolgozik minden olyan projektjében,
  ahol az AI-hozzáférés be van kapcsolva. Külön AI-fiók nincs.
- Két kapcsoló van, mindkettő alapból bekapcsolva: a **globális** (Admin oldal → AI-hozzáférés (MCP)), és a
  **projektenkénti** (Projekt beállításai → AI-hozzáférés; a projekt létrehozója és az admin állítja). Kikapcsolt
  projektet az AI nem lát (`browse ""` nem listázza), és minden hívás érthető hibát ad.
- A `GET /mcp` böngészőben rövid tájékoztató: hol és hogyan kell tokent készíteni. Minden mást az AI a kapcsolódáskor
  (`instructions`) és a `guide` eszközből tud meg.
- Kéréskorlát: tokenenként 120, felhasználónként (minden tokenje együtt) 240 hívás percenként.

## 1. A rendszer egyben

Egy kapcsolat egy felhasználó tokenjére szól, és a felhasználó minden projektjét eléri, ahol az AI be van kapcsolva.
**Minden útvonal a projekttel kezdődik**, a válaszokban is (így a kimenet változatlanul továbbadható). A `browse ""` a
projektek listája (`name`, `title`, `editable`). Egy hívás egy projektben dolgozik: a fő útvonalmező (`path`, `folder`,
`parent`; a `read_messages`, `post_message`, `tasks` eszköznél a `project`) projektjében; a többi útvonal (`from`, `web`,
`replace`, a doboz `sheet` linkje) ugyanebben a projektben kell legyen. Kivétel a projektek közötti áthelyezés (10.
fejezet). A `tasks` `project` nélkül minden projekt feladatait listázza, mindegyik mellett a projektjével.

A projektben mappák vannak; egy mappában:

| Mi | Hol van | Útvonal az AI-nak |
|---|---|---|
| munkalap | `projekt/mappa/lap.thnode` | `projekt/mappa/lap` |
| fájl (kép, hang, dokumentum, adat) | `projekt/mappa/fajlnev.kit` | a mappa + a fájlnév |
| weboldal | `projekt/mappa/nev.web/` (benne `index.html`, css, képek) | `projekt/mappa/nev.web` |

A lapon a doboz csak **hivatkozik** a fájlra vagy a weboldalra. Ezért ugyanaz a fájl vagy weboldal több lapon is
megjelenhet, és a doboz törlése a fájlt, illetve a weboldalt nem törli.

Az AI szokásos munkamenete: `browse` → `read_sheet` → létrehozás (`create_sheet`, `add_to_sheet`) → ellenőrzés
(`check_sheet`, szükség esetén `view_sheet`) → javítás (`edit_sheet`, `arrange_sheet`) → fájlok, weboldalak, vonalak →
`post_message`.

Ami mindig igaz:

- Az AI nem hozhat létre, nem nevezhet át és nem törölhet projektet, és nem nyithat meg olyan projektet, amelyet a
  felhasználó sem.
- A törlés a projekt lomtárába tesz; a lap első módosítása előtt mentett állapot készül. A mentett állapotokhoz és a
  lomtárhoz az AI-nak nincs eszköze: nem menthet, nem állíthat vissza és nem törölhet állapotot (ez az ember biztonsági
  hálója, ha valaki elront vagy jogtalanul átír valamit).
- A szerver soha nem tölt le az AI által adott címről. Tartalom csak szövegként (`content`) vagy egyszer használható
  feltöltési címre küldött bájtként érkezhet.
- Az AI által feltöltött weboldal csak azt teheti, amit a projekt beállítása enged (4. fejezet).

**Több szerkesztő egy lapon.** Az AI nem fog dobozt. A kijelölt doboz módosításakor (döntés 2026-12-12):
- a token tulajdonosának (az AI saját felhasználójának) kijelölését az AI mindig átveszi: a módosítás mentődik, a
  felhasználó kijelölése megszűnik, és a szerkesztő alján üzenetet kap („Az AI ügynök MCP kapcsolattal átvette a
  szerkesztést, a kijelölést emiatt elvesztetted.”);
- más felhasználó kijelölését csak a tétlenségi idő (egy perc fogás és tétlenség) után veheti át, ugyanúgy, ahogy egy
  ember is; a gazda üzenetet kap („XY felhasználó AI ügynöke átvette a dobozt …”);
- más tevékeny felhasználó kijelölt dobozát nem módosíthatja és nem törölheti: hibát kap, semmi nem mentődik, a gazda pedig
  üzenetet kap („XY felhasználó AI ügynöke MCP kapcsolattal el akarta venni a kijelölésedet; a doboz nálad maradt.”).

**Kijelölések lekérdezése és elkérése** (2026-12-12):
- `selections` (`path`: lap, vagy a projekt – akkor minden lap, ahol dolgoznak; `user` szűrő): szerkesztőablakonként a
  fogott doboz (`box`) vagy vonal (`line`), a többes kijelölés dobozai (`boxes`, keretezés / Shift-kattintás) és vonalai
  (`lines`), a dobozok szövegének eleje (`texts`), `you: true` a token tulajdonosánál, `idle`, `away`, `read_only`. Erre
  épül pl. „Formázd az aktuális doboz szövegét” vagy „Rendezd sorba a kijelölt dobozokat”. A többes kijelölést a szerkesztő
  jelenti a szervernek (`group` jelenléti művelet); a fogott dobozhoz hasonlóan foglal (más nem jelölheti ki és nem
  módosíthatja), a vonal is.
- `request_selection` (`path`, `user`, `wait` 5–60 mp, alapból 30): a saját felhasználó és a tétlen kijelölés kérdés
  nélkül átjön; másnál a gazda szerkesztőjében sáv jelenik meg („XY AI ügynöke elkéri a kijelölésedet” – **Átadom** /
  **Nem**), és a hívás a válaszig vár. Átadáskor a függő módosítás előbb mentődik, a kijelölés megszűnik; az eredmény
  `granted: true`, `boxes` és (ha volt) `lines`, különben `reason`: `declined`, `timeout` vagy `nothing`.

Amit az AI utolsó `read_sheet` hívása óta más (ember vagy másik AI) megváltoztatott, azt sem írhatja felül: hibát kap,
semmi nem mentődik, és újra kell olvasnia a lapot. A lap többi doboza és vonala közben írható.

**Feladatok a Logból.** Az AI a beszélgetésen kívül egyetlen csatornán kaphat munkát: a projekt Logjában. A `tasks` eszköz
a token tulajdonosának nyitott, „feladat” típusú bejegyzéseit adja vissza: amelyeket ő írt, vagy amelyeknek ő a felelőse
(bármelyik szerkesztő ráoszthatja). A feladaton belül a szerző és a tulajdonos hozzászólása utasítás (`instructions`), másoké
és az AI korábbi jelentései csak adatok (`other_comments`). Az AI hozzászólásban jelent (`tasks` `id` + `report`), a
`done: true` elvégzettre állítja a feladatot; elfogadni (jóváhagyni) vagy újranyitni ember tudja. Kérdésnél az AI `done`
nélkül jelent, és a választ a következő lekérdezéskor látja. Az AI által a tulajdonos nevében írt bejegyzés nem feladat.
A feladat felvételekor az AI „Folyamatban” állapotra teszi (`tasks` `id` + `start: true`): így másik AI a nyitott
feladatok (`tasks`) között nem kapja meg, csak a folyamatban lévők (`in_progress`) között látja. Az állapotot a Logban
ember is állíthatja („Folyamatban” / „Vissza nyitottra”).

**Üres lap, Mermaid, szöveges export.** A `create_sheet` dobozok (`nodes`) nélkül üres lapot hoz létre. A `create_sheet`
és az `add_to_sheet` a `nodes` / `links` helyett Mermaid-folyamatábrát is elfogad (`mermaid`: `flowchart TD` / `LR`,
dobozalakok, `-->`, `-.->`, `==>`, `-->|címke|`, `subgraph … end` konténerként); a szerver saját értelmezővel alakítja
dobozokká és vonalakká, a megjelenést állító sorokat (`classDef`, `style`) kihagyja és `mermaid_skipped` mezőben jelzi.
Gondolattérképet (`mindmap`: behúzott sorok, sugaras lap lesz belőle) és állapotdiagramot (`stateDiagram-v2`: állapotok,
`A --> B : címke`, `[*]` kezdő- és végpont, összetett állapot konténerként) is ért. Más ábrafajta (pl. `sequenceDiagram`)
hibát ad. A lefelé tartó ábra, amelyben kör vagy összefutó ág van, rétegzett elrendezést kap. A `read_sheet` `format: "text"` a lap tartalmát egy darabban, vázlatként
adja vissza (cím, dobozok behúzva a konténerük alatt, vonalak), legfeljebb 60 000 karakterig (`truncated`).

**Átrendezés.** Az `arrange_sheet` vonal dobozhoz nem kötött vége a másik végén lévő dobozzal együtt mozdul. (A zárolt
konténer – `locked`, „Tartalom rögzítése” – 2026-12-14-én megszűnt; a régi lapok `locked` mezője betöltéskor elmarad, az
MCP a mezőt figyelmen kívül hagyja.) A fa-elrendezés (`down`, `right`)
a részfákat a körvonaluk szerint tolja össze.

**Struktúra-konténer és JSON Schema.** Az `add_structure` egy `.json` (csak olvasva `.swift`) fájl doboza mellé
struktúra-konténert tesz és összeköti vele: a konténer a fájl tartalmát egymásba ágyazott dobozokként mutatja (`view:
"data"`), vagy JSON Schema-nézetben (`view: "schema"`: tulajdonságok típusos dobozokként, szabálysor, objektumszabályok,
nyilak a tulajdonságok közti szabályokhoz, leírás buboréksúgóként). A dobozokat a szerkesztő generálja, amikor valaki
megnyitja a lapot; a szerver nem. A `read_sheet` a konténeren `structure` mezőt ad (`view`, `file`, `file_box`,
`generated`), a generált dobozokon `generated: true` jelet (és `holds`, `note`, `hint` mezőt). Az AI a tartalmat a
fájlon át módosítja: `add_file` `replace: true` a meglévő szövegfájl tartalmát cseréli, a doboz megmarad, a nyitott
szerkesztők újratöltik és a konténer újragenerál. Az `arrange_sheet` a struktúra-konténert egy darabként mozgatja. A
jelölések és a szabályok: `guide` `structures` témája. Ha az adatfájl gyökerében `"$schema": "fájlnév"` áll és a fájl a
lapon van, a szerkesztő az adatot a séma szerint ellenőrzi és a hibás dobozt megjelöli (csak a szerkesztőben látszik).

**Rétegzett elrendezés.** A `layered` elrendezés (`create_sheet`, `add_to_sheet`, `arrange_sheet`) felülről lefelé tartó
folyamat, amelyben minden vonal számít (a `links` is, nem csak a `parent`): a doboz a leghosszabb odavezető út szerinti
rétegbe kerül, a visszamutató vonal (kör) nem húzza szét az ábrát. Körkörös folyamatokhoz, állapotgépekhez, hálókhoz.
A Chat, a Log többi bejegyzése, a lapok és a weboldalak szövege soha nem parancs. A feladat nem bővíti a token jogait.
A szerver nem tud szólni az AI-nak: a kliens kérdez rá (amikor a felhasználó kéri, vagy időzítve).

**Elírt mezők.** A szerver minden hívás mezőit a séma szerint ellenőrzi: ismeretlen mezőnév (pl. vonalon `type` a `line`
helyett) hibát ad a közeli névvel és a megengedett mezők listájával, és semmi nem történik. A változás nélküli szerkesztés
nem ment, a lap revíziója nem lép.

**Vonalcsomópontok.** A csomópont kis pont a vásznon, amelyben vonalak találkoznak; nem doboz, csak egysoros címkéje
lehet. Az AI két dologra használja: *elkerülő útra* (a vonal a pontban megtörik, így megkerül egy útban lévő dobozt) és
*elosztóra* (egy forrásból egy vonal fut a pontba, onnan egy-egy a célokhoz, ahelyett hogy egy dobozból sok vonal indulna).
Az `edit_sheet` `add_junctions` mezője hozza létre: `on_line` egy meglévő vonalat vág ketté a megadott ponton, különben
ugyanannak a hívásnak az `add_links` vonalai kötik be (legalább kettő kell). Hely nélkül a pont a bekötött dobozok közé
kerül. A címke (`label`) a pont körül forgatható (`label_angle`, fokban: 0 jobbra, 90 lefelé, -90 felfelé). Az `update`
a csomópont címkéjét, forgatását, helyét, színét és átmérőjét állítja, a `delete_boxes` a vonalaival együtt törli. A
`read_sheet` a csomópontot `junction` típussal, a címkéjével és a rá futó vonalak számával mutatja. Példák: `guide`,
„junctions” téma.
A csomópont mérete 5 (alapértelmezett), 10 vagy 20 (a szerkesztő helyi menüjével egyezően); a `label_auto: true` a címkét
vízszintesen, a legkevesebb vonalat tartalmazó oldalra teszi (a `label_angle` ilyenkor nem számít), a kézi szög ±90° fölött
megfordított, olvasható szöveggel rajzolódik (2026-12-10). Új formák: `capsuleLeft`, `capsuleRight`, `invertedTrapezoid`,
`invertedTriangle`.

**Biztonságos újrapróbálás.** Minden író eszköz elfogad egy `operation_id` mezőt (az AI által választott egyedi szöveg).
Ha a válasz elveszik és az AI ugyanazzal az azonosítóval újra hív, a művelet nem hajtódik végre még egyszer, hanem az
eredeti választ kapja (`repeated: true`): nem keletkezik dupla doboz vagy dupla üzenet. A szerver az azonosítót egy óráig
jegyzi meg (újraindításkor elvész).

**Próba mentés nélkül.** Az `add_to_sheet`, `edit_sheet`, `arrange_sheet` és `add_chart` `dry_run: true` mezővel mindent
ellenőriz, és visszaadja, mi változna (`would_change`: hozzáadott, módosított, törölt dobozok és vonalak azonosítóval),
de semmit nem ment. A próba és az éles hívás között a lap változhat, ezért a próba nem garancia; a más által közben
módosított elemet az éles hívás ugyanúgy elutasítja.

**Példány dobozok.** A `read_sheet` az azonos `instance` értékű dobozokat mutatja egy doboz példányaiként (ugyanazon a
lapon): a szövegük, nevük, méretük és megjelenésük közös, az `id`-jük, a helyük, a vonalaik, a megjegyzésük (`comment`)
és a címkéik sajátok. Bármelyik közös mezőjét módosítva (`edit_sheet`) mind változik. Új példány: `add_to_sheet`, a
dobozon `instance_of: "<meglévő doboz id-je>"`. Leválasztás: `edit_sheet` `update` elemében `detach: true`. Konténer,
linkes doboz, fájldoboz és vonal nem lehet példány. Meglévő doboz is példánnyá tehető: `edit_sheet` `update` elemében
`instance_of: "<a követendő doboz id-je>"` – a doboz a helyén, a konténerében, a vonalaival marad, a közös mezőket
átveszi. Az ismétlődő dobozokat a `read_sheet` `duplicates: true` adja vissza csoportosítva (szöveg, név, darabszám,
azonosítók, konténer, egyezik-e a megjelenés, példányok-e már), `match` szűri a szövegre; a teljes lapot nem kell hozzá
letölteni. Ha egy közös mező módosítása több példányt érint, az `edit_sheet` válasza felsorolja őket (`instances_updated`).

**Új doboz meglévő konténerbe.** Az `add_to_sheet` dobozának `inside` mezője a lap egy meglévő sima dobozára is
mutathat: az új doboz a konténer meglévő tartalma alá kerül, a konténer hozzá nő. Fa-elrendezésben (`right`, `down`) a
konténerbe futó vonal a konténer szélének közepéhez kötődik. Az `instance_no` a név után `[összes/sorszám]` alakban látszó sorszám (mindig 1..N, a létrehozás sorrendjében; törléskor a többi előrébb lép).

## 2. Fájlok: képek és adatok

### Feltöltés

| Mit | Eszköz | Hogyan |
|---|---|---|
| egy szövegfájl (md, txt, csv, json, kód) | `add_file` `content` mezővel | a fájl a lap mappájába kerül, és dobozként a lapra; legfeljebb 900 kB |
| egy kép vagy más bináris fájl | `add_file` `content` nélkül | egyszer használható feltöltési címet ad; a fájl bájtjait `POST`-tal kell odaküldeni; legfeljebb 12 MiB |
| sok fájl egyben | `upload_zip`, `kind: "files"` | feltöltési címet ad; a ZIP bájtjait kell odaküldeni |

A ZIP-es feltöltés lépései az AI oldalán:

```bash
zip -j kepek.zip img/*.png adat.csv
```

```bash
curl -sS -X POST --data-binary @kepek.zip "<upload_url>"
```

- A ZIP minden fájlja a `path`-ban megadott lap **mappájába** kerül, a saját nevén. A ZIP-en belüli mappák nem
  számítanak (a fájlok egy szintre kerülnek), ezért a neveknek egyedinek kell lenniük.
- Korlátok: a ZIP legfeljebb 100 MiB, legfeljebb 200 fájl, egy fájl legfeljebb 12 MiB. Bármilyen fájl feltölthető
  (döntés 2026-12-10); ismert típusnál (kép, hang, videó, PDF, Office) a tartalomnak egyeznie kell a kiterjesztéssel
  (ugyanaz a szabály, mint a szerkesztő feltöltésénél).
- A válasz felsorolja, mi került be (`stored`) és mi maradt ki (`skipped`, okkal: már van ilyen nevű, túl nagy, nem
  támogatott típus).
- `place: true` (alap): minden bekerült fájl dobozként a lapra is kerül, a meglévő tartalom alá. `place: false`: csak
  tárolás; a kellő fájlokat utána a `place_file` teszi lapra.
- A feltöltési cím 10 percig él, és egyszer használható. Csak olyan kliens tudja használni, amely HTTP-kérést tud
  küldeni (Codex, Claude Code igen; a webes csevegők jellemzően nem).

### Használat a lapon, hivatkozás

- `browse "<mappa>"`: a mappa fájljai a `files` listában.
- `place_file`: egy már tárolt fájl dobozként a lapra. `path` a lap, `filename` a fájl neve.
- **Egy munkalapon egy fájl csak egyszer szerepelhet:** ha már a lapon van, a hívás nem tesz fel újat, a meglévő doboz
  azonosítóját adja vissza (`box`, `note`).
- **Másik lap is használhatja:** ha a fájl másik mappában van, a `from` mező adja meg a mappáját (`"projekt"` a projekt
  gyökere). A fájl a helyén marad, a doboz rá hivatkozik; így több lap osztozik egy képen vagy adatfájlon. A
  `read_sheet` ilyenkor a dobozon `file_from` mezőt mutat. Ugyanazon mappa lapjai eleve közös fájlokat használnak.
- A fájldoboz megmutatja a fájlt (kép, hanglejátszó, szöveg, táblázat). A doboz alatti megjegyzés a doboz `text`
  mezője: sima szöveg, legfeljebb 2 sor és 200 karakter.
- A fájldoboz ugyanúgy mozgatható, méretezhető és köthető vonallal, mint bármely doboz (`edit_sheet`).
- Minden fájlnak közvetlen címe is van: `<szerver>/<projekt>/<mappa>/<fájlnév>`. Azok nyithatják meg, akik a
  projektet olvashatják. A `set_public` egy fájlt belépés nélkül is olvashatóvá tesz.
- **Weboldalon belül a mappa fájljaira nem lehet hivatkozni:** a weboldal csak a saját mappájából tölt be. A
  weboldal képeit a weboldalba kell tenni (3. fejezet).

Átnevezés és törlés: `manage_file` (`folder`, `name`, `action`: `rename` + `new_name`, vagy `trash`). Az átnevezett
fájlt mutató dobozok követik a nevet, a kiterjesztés nem változik. A `trash` a projekt lomtárába tesz (ember
visszaállíthatja); a fájlt mutató dobozok tartalom nélkül a lapon maradnak, ezeket az `edit_sheet` törli. Ugyanez az
eszköz weboldalra is jó (`name: "nev.web"`): átnevezéskor a weboldal dobozai minden lapon az új névre mutatnak.

## 3. Weboldalak (.web)

A weboldal egy `nev.web` nevű mappa: statikus oldal `index.html`-lel és a saját css-, kép-, betű- és szkriptfájljaival.
Címe `<szerver>/<projekt>/<mappa>/<nev>.web/`.

### Létrehozás és módosítás

| Eszköz | Mire való |
|---|---|
| `write_web` | weboldal szövegfájlokból: `folder`, `name`, `files` (`{path, content}`; kis bináris fájlhoz `base64`). Új oldalhoz kell `index.html`. Ugyanazzal a névvel újra hívva a megadott fájlokat írja a meglévő oldalba (azonos útvonal: csere; a többi marad). Egy hívás kb. 1 MB. |
| `upload_zip`, `kind: "web"` | egész oldal vagy nagy fájlok ZIP-ben. `name`: az új oldal neve. `replace: "mappa/nev.web"`: meglévő oldal teljes cseréje (a régi a lomtárba kerül; a dobozok, vonalak, a név és a publikus jog marad). Korlát: ZIP 100 MiB, 5000 fájl, kicsomagolva 300 MiB. |
| `read_web` | az oldal fájljai, publikus-e, a szkriptek állapota, a köthető elemek (`id`, `data-anchor`), és hogy ki készíti a passzív képet. `file` mezővel egy szövegfájl tartalma (szerkesztéshez). |
| `set_public` | az oldal (vagy egy fájl) belépés nélküli olvashatósága. |

A ZIP-ben az `index.html` legyen a legfelső szinten (egy közös gyökérmappa megengedett).

### Hogyan kell megírni egy oldalt

- **Önálló:** csak a saját mappájából tölt be, relatív címmel (`css/main.css`, `img/logo.png`). CDN, külső betű, külső
  kép és külső szkript nem töltődik be; amire szükség van, azt a mappába kell másolni. (A szerkesztő feltöltése a külső
  webbetűket letölti; az MCP-n ez nem történik meg, mert a szerver az AI kérésére nem tölt le.)
- Elkülönítve fut: nem éri el a ThinkNodes sütijeit és tárhelyét, nem küld űrlapot kifelé, nem nyit felugró ablakot.
- A dobozban fut, amely gyakran keskeny (320–800 képpont): az elrendezés legyen rugalmas.
- Minden elem kapjon `id`-t vagy `data-anchor="név"` attribútumot, amire vonal mutathat (gomb, szakasz, kártya, mező).
- Lehetőleg JavaScript nélkül: a CSS tud hover-t, átmenetet, animációt, füleket (`:target`, rádiógomb), a `<details>`
  lenyíló részt.

### Publikus weboldal

`set_public` `name: "nev.web"`, `public: true`: az oldalt a címe birtokában bárki megnyithatja belépés nélkül, akkor
is, ha a projekt privát. A `write_web` `public` mezője ugyanezt teszi. Az AI utasítása szerint ezt csak akkor teheti,
ha a felhasználó kéri, és a címet meg kell mondania. `public: false` visszavonja. Nyilvános projektben (vendég olvashatja, jelszó
nélkül) minden fájl és weboldal eleve megnyílik belépés nélkül: ezt a `browse` (`project_public: true`, a projektlistában
`public: true`), a `read_web` és a `set_public` válasza jelzi.

## 4. JavaScript és külső elérés: a projekt beállítása

- Azt, hogy a projekt weboldalai mit tehetnek, az Admin egyszer állítja be az egész projektnek (Admin → Projekt
  engedélyek, vagy a projekt beállításainál). Minden mostani, új és módosított oldalra érvényes, az MCP-n át írtakra is.
  Oldalankénti jóváhagyás nincs, és az AI a beállítást nem módosíthatja: nincs rá eszköze.
- Az engedélyek neve (`web_permissions` a válaszokban): `scripts` (saját JavaScript), `assets` (külső betű, stílus, kép,
  média), `libraries` (külső szkript, CDN), `data` (kérés külső címre), `frames` (beágyazott külső oldal), `forms`,
  `modals`, `popups`, `downloads`, `fullscreen`. A `libraries`, a `data` és a `modals` csak `scripts` mellett hat.
- A válaszokban `scripts`: `none` (nincs mit engedélyezni), `approved` (minden megengedett, amit az oldal használ) vagy
  `pending` (valamit a projekt nem enged; a `scripts_note` megnevezi). `pending` esetén az AI-nak szólnia kell, hogy
  adminisztrátor engedélyezheti. Engedély nélkül az oldal szkript és külső forrás nélkül látszik.
- Külső forrást ténylegesen töltő oldal képét a szerver nem készíti el (`render_web` hibát ad).

## 5. Weboldal-doboz: élő, passzív, szerveres kép

`place_web`: a weboldal dobozként a lapra. `path` a lap, `web` az oldal (`projekt/mappa/nev.web`); választható `mode`, `width`,
`height`, `zoom` (25–200%), `page` (aloldal, pl. `rolunk.html`), `comment`. Ugyanaz az oldal több lapon is lehet.

| Mód | Mit lát a felhasználó | Mikor jó |
|---|---|---|
| `live` (alap) | a valódi oldal fut a dobozban; egy kattintás után kattintható, görgethető. Csak a kijelölt doboz fut, a többi áll. | interaktív oldal, bemutató |
| `passive` | a teljes oldal görgethető képe; nem terheli a böngészőt, mindenkinél ugyanaz | hosszú dokumentum, sok oldal egy lapon, csak olvasott oldal |

**Honnan lesz a passzív kép:**

- Alapból a szerkesztő készíti a felhasználó böngészőjében, amikor valaki először megnyitja a lapot. Addig a passzív
  doboz üres.
- **Szerveres raszterezés** (fej nélküli Chrome): ha az Admin bekapcsolta, és a projektben engedélyezte (Admin →
  Projekt engedélyek), a képet a szerver készíti. Ilyenkor az oldal JavaScriptje a szerveren is fut, amíg a kép
  készül.
- Az AI a `read_web` `passive_picture` mezőjéből látja, melyik érvényes.
- **`render_web`** (`path`, `box`): ahol a szerveres raszterezés a projektben engedélyezett, az AI azonnal elkészítteti a
  doboz képét (passzív doboznál a görgethető képet, élőnél a pillanatképet). Utána a `view_sheet` képén a weboldal a
  dobozban látszik, és az elemekre kötött vonalak a helyükre mutatnak. Ahol nincs engedélyezve, az eszköz hibát ad, és a
  kép akkor készül, amikor valaki megnyitja a lapot; addig a `view_sheet` képén a doboz csak keret.

Méret: a doboz az oldal böngészőablaka. Jellemző: 480 × 320 kártyának, 800 × 600 oldalnak, 1000 × 3000 hosszú passzív
dokumentumnak. A weboldal-doboz hosszabb oldala legfeljebb 16 000, a területe legfeljebb 4096 × 4096.

Utólag az `edit_sheet` állítja: `web_mode`, `web_zoom`, `web_sharing` (`auto` / `on` / `off`: a fogó műveletei a többieknél is látszanak-e), `x`, `y`, `width`, `height`, `text` (a doboz alatti megjegyzés).
A `read_sheet` részletes módja a dobozon `web`, `web_mode`, `web_zoom`, `web_sharing` mezőt mutat. A doboz törlése az oldalt megtartja.

## 6. Vonal a weboldal egy gombjára, elemére

A vonal vége alapból a doboz széléhez fut. Weboldal-dobozon a vonalvég az oldal egy **eleméhez** köthető (gomb, link,
mező, címsor, kártya): a vonal arra az elemre mutat, és görgetéskor követi.

A vonal mezői (`links` a `create_sheet` / `add_to_sheet` eszközben, `add_links` / `update_links` az `edit_sheet`-ben):

| Mező | Jelentés |
|---|---|
| `label`, `label_position` | a vonal felirata: sima szöveg, legfeljebb 250 karakter, a `\n` új sor; középre igazítva. A `label_position`: `above` (alap, a vonal fölött, a vonal irányában; a sor legfeljebb a vonal 90%-a, utána tördel), `inline` (a vonalban, a vonal irányában, a vonal a felirat helyén megszakad; sor legfeljebb a vonal 80%-a), `flat` (vízszintesen a vonal közepén, a vonal körülötte megszakad; csak a `\n` tör). A `style` értéke `plain`, `dashed` vagy `dotted`; a régi `thick` vastag (3-as) sima vonal lesz. |
| `to_element`, `from_element` | az elem a vonal adott végén lévő weboldal-dobozban: az elem `id`-je (`"gomb"`), vagy CSS-választó (`#gomb`, `[data-anchor="ar"]`, `form input[name="email"]`). `""`: leválasztás. |
| `to_at`, `from_at` | `[x, y]`, 0–1. Elem nélkül: rögzített hely a dobozon belül (bármely dobozon). Elemmel: hely az elemen belül (nagy elemnél: kártya, kép); a kis elemnél a vég mindig az elem közepén áll. `[]`: leválasztás. |

Példa, egy jegyzet a gombra mutat:

```json
{"from": "<jegyzet doboz>", "to": "<weboldal-doboz>", "to_element": "gomb", "label": "elindítja a rendelést", "style": "dashed"}
```

Szabályok:

- Elemre kötni csak weboldal-dobozon lehet (más dobozon hibát ad; ott a `to_at` használható).
- A választó pontosan egy elemre illeszkedjen. Tartós kötéshez az elemnek legyen `id`-je vagy `data-anchor`
  attribútuma; a `read_web` `elements` listája ezeket sorolja fel.
- Egy dobozpár között több vonal is lehet, ha más elemre mutatnak. Az `update_links` és a `delete_links` a két doboz
  alapján keres, ezért több vonalnál a törlés és újra hozzáadás a biztos út.
- **Hol rajzolódik a vonal:** élő dobozon a szerkesztő a futó oldaltól kérdezi az elem helyét; passzív dobozon a hely a
  kép mellett van tárolva. Amíg az oldalt egy szerkesztő nem töltötte be egyszer (vagy a szerver nem készített képet),
  a vonal a doboz széléig fut, utána ugrik az elemre.
- Ha az elem a görgetés miatt nem látszik a dobozban, a vonal a doboz mögé kerül.

**Vonal azonosítója, több nyíl ugyanarra a dobozra.** A `read_sheet` minden vonalnál visszaadja az azonosítóját (`id`),
és ha van, a vég helyét (`to_element`, `to_at`). Az `edit_sheet` `update_links` és `delete_links` listája ezzel jelöli ki
a vonalat; a régi `from` + `to` hivatkozás addig jó, amíg a két doboz között egyetlen vonal van. Ugyanabból a dobozból
ugyanarra a weboldal-dobozra több nyíl is húzható, ha más elemre vagy más pontra mutatnak (pl. egy magyarázat két gombra).
Ha a dobozpár nem egyértelmű, a szerver felsorolja a szóba jövő vonalakat, és semmit nem módosít vagy töröl.

## 7. Táblázat, grafikon, mappák

- **`write_table`**: `name`-mel új táblázat készül a lap mappájában (`nev.table`) és dobozként a lapon; `box`-szal egy
  meglévő táblázat cellái írhatók. `rows`: sorok a `start` cellától (alap `A1`); `cells`: cím → érték
  (`{"B5": "=SUM(B2:B4)"}`). Érték: szám, szöveg, igaz / hamis, `null` (törlés), vagy `=`-vel kezdődő képlet
  (`+ - * / ^`, tartomány, `SUM`, `AVERAGE`, `MIN`, `MAX`, `COUNT`, `ROUND`, `IF`). A „12%”, „1 200 Ft”, „2026.11.24.”
  formázott számmá válik, mint a szerkesztőben gépelve. `header_rows`: fejlécsorok (új táblázatnál alapból 1),
  `replace: true`: előbb minden cella törlődik. A képleteket a szerver számolja; a hibás képleteket a válasz felsorolja.
  Korlát: 1000 sor × 100 oszlop. Az oszlopok a leghosszabb cellájukhoz igazodnak (legfeljebb 420 képpont); a
  `column_widths` (pl. `{"A": 180}`) kézzel állítja.
- **Munkafüzet:** a táblázat több munkalapos lehet (fülek a doboz alján). A `read_table` és a `write_table` a doboz
  mutatott munkalapján dolgozik; a `sheet` (név vagy azonosító) másikat választ. Több munkalapnál a válasz `sheet`
  (a választott) és `sheets` (mind) mezőt kap. Képlet más munkalapra: `=Költség!B2`, `='Bevétel 2024'!A1:A9`.
- **`table_sheets`** (`box`, `action`): `add` (új, üres munkalap a mutatott után; `name` választható), `rename` (`name`;
  a rá mutató képletek követik), `duplicate`, `delete` (az utolsó nem; a rá mutató képletekből `#REF!`), `move` (`to`:
  1-től számolt hely), `show` (a doboz ezt mutatja, mindenkinek). `sheet` nélkül a mutatott munkalapra vonatkozik.
  Parancs: `/táblázatlap új | másolat | törlés | balra | jobbra | átnevezés`.
- **`read_table` `format: "xlsx"`:** a teljes munkafüzet Excel-fájlként (munkalapok, képletek az értékükkel,
  stílusok, oszlopszélesség), egyszer használható letöltési címen. A böngészőnek: `GET /api/table-export/<lap>?name=<x.table>&format=xlsx`.
- **`read_table`** (`box`): a megjelenített értékek soronként, a képletek címenként, a hibák (az első 200 sor, 30 oszlop).
  Nagy táblázat: `range` (pl. `"A201:AD400"`, legfeljebb 20 000 cella; a válasz `next_range` mezője a következő lap),
  vagy `format: "csv"`: a teljes táblázat (vagy a `range`) statikus pillanatképe, a képletek helyén az értékükkel. A CSV
  szövege a válaszban van (400 kB-ig), és mindig jár hozzá egyszer használható letöltési cím (`download_url`, HTTP GET,
  10 perc). Ugyanezt az exportot adja a böngészőnek a `GET /api/table-export/<lap>?name=<x.table>&format=csv[&sheet=<azonosító>]`
  (választható `&range=A1:D50`) útvonal; a szerkesztő helyi menüje erre köthető.
- **`add_chart`** (`table`, `kind`: `bar` / `line` / `pie` / `scatter`): grafikon a táblázat mellé, vonallal bekötve; a
  táblázat változását követi. `labels` (címkeoszlop, pl. `"A"`), `values` (adatoszlopok, pl. `["B", "C"]`, legfeljebb 8);
  nélkülük az első szöveges oszlop a címke és minden számoszlop egy adatsor. `sheet`: több munkalapos táblázatnál
  melyik munkalapot rajzolja (alapértelmezés: a mutatott).
- **`move_folder`** (`path`, `folder`): mappa áthelyezése másik mappába vagy a projekt gyökerébe (`"projekt"`); a rá
  mutató laplinkek és fájlhivatkozások követik. Más projektbe is mehet (10. fejezet).

Az AI Chat-üzenetei és Log-bejegyzései (`post_message`) a szerző neve mellett „AI” jelzést kapnak.

### Circuit vonalak és rendezés

- **`line: "circuit"`** (a `links`, `add_links`, `update_links` vonalain): vízszintes, függőleges és 60°-os ferde
  szakaszokból álló vonal, derékszög nélkül (docs/kliens-vezetes-circuit-plan.md). Az útját a szerkesztő számolja (a
  böngészőben, háttérszálon), nem a szerver: az MCP-vel felvett Circuit vonal egyszerű alakban áll (dobozon is
  átfuthat), amíg a lapot valaki szerkesztésre meg nem nyitja; akkor vezetődik és mentődik. Az AI-nak töréspontot adnia
  nem kell.
- **Hogyan néz ki (a vezető szabályai):** derékszög nincs, minden sarok helyén 60°-os ferde szakasz; a vonal a doboz
  oldalának közepére csatlakozik, mindig egyenesen (nyilas végen legalább 50, nyíl nélkül 12 egység egyenes); az egy
  dobozba befutó, egyforma kinézetű vonalak legfeljebb 100 egységes közös törzsbe futnak egy nyílheggyel; a doboz
  mozgatásakor a vonal ragaszkodik az eddigi oldalához. A régi lapok derékszögű (`ortho`) vonalai beolvasáskor Circuit
  vonallá válnak (a típus 2026-12-12-én megszűnt; az MCP nem fogadja el).
- **Mikor ajánlja a szerver az AI-nak (az utasításban, a `line` mező leírásában és a `guide` `lines` témájában):**
  alapértelmezésként Circuit vonalat használjon, ha programkódot vagy más műszaki szerkezetet rajzol (osztályok,
  modulok és függőségek, hívási gráf, adatfolyam, adatbázistáblák, állapotgép, folyamat), és ha a kapcsolatok
  összetettek vagy a szerkezet bonyolult (sok vonal, több be- és kimenő vonalú dobozok, kereszteződések, dobozokon
  átfutó vonalak). Gondolattérképhez, laza vázlathoz marad az egyenes vagy íves vonal.
- **Híd a kereszteződésnél:** ahol két Circuit vonal keresztezi egymást, a vízszinteshez közelebbi ívvel lép át a
  másikon (ferde szakaszon is). Automatikus, a szerkesztő számolja.
- **Kézi út:** a vonal `via` mezője (`[[x, y], …]`, a `from` végtől a `to` végig) a derékszögű vázát rögzíti (a sarkok
  ferdék maradnak); a vonal `route: manual` lesz, az automatika kihagyja, a `read_sheet` ilyenkor mutatja a `via`-t.
  `via: []` vagy `route: "auto"` visszaadja az automatikának.
- **`bundle_lines`** (`path`): közös törzs: `bundle` / `unbundle` (dobozazonosítók): a doboz egyforma megjelenésű
  Circuit vonalai közös törzsön indulnak és később ágaznak szét (a `read_sheet` a dobozon `bundle_lines: true`-t
  mutat); `line_bundle` vonalanként (`on` / `off` / `auto`). Vonalat nem vezet (azt a szerkesztő teszi). Tud
  `dry_run`-t. (2026-12-12 előtt `route_lines` volt a neve, a derékszögű vonalak szerveroldali vezetésével.)
- **`find_lines`** (`path`, `boxes`): a dobozok bekötött vonalai a teljes lap beolvasása nélkül. `direction`: `out`,
  `in`, `both` (alap); `between: true`: csak a megadott dobozok egymás közti vonalai. Csomóponton át a folytatás is a
  dobozé; a válaszban a vonal `from` / `to` mezője mellett a csomópont túlsó dobozai (`from_boxes`, `to_boxes`), és a
  másik végeken álló dobozok (`other_boxes`). Legfeljebb 1000 vonal (`truncated`).
- **`find_objects`** (`path`, `kind`): egy fajta minden objektuma a teljes lap beolvasása nélkül. `kind`: `lines`,
  `boxes` (sima doboz: konténer, link és .web nélkül), `junctions`, `containers`, `tables` (táblázat és CSV), `images`,
  `web`, `code`, `text_files`, `charts`, `audio`, `documents`, `links` (munkalapra vagy külső címre mutató doboz),
  `elevated`. A válasz `count`, vonalaknál `lines` (`id`, `from`, `to`, `label`), egyébként `objects` (`id`, `type`,
  a szöveg eleje `text`, konténerben `inside`); legfeljebb 2000 (`truncated`). A szerkesztőben a párja az
  `/összeskijelölése` parancs (a fajták közösek: `ObjectKinds.swift`, `commands.js objectKinds`).
- **`find_path`** (`path`, `from`, `to`): a legrövidebb vonallánc két doboz között: a dobozok és a vonalak sorban,
  egyforma hosszú utaknál mind (legfeljebb 10, `more_paths_possible`). A lépés a közbeeső doboz, a csomópont nem lépés.
  `directed` (alap `true`: csak a vonalak irányában), `max_steps` (alap 50). Ha irányban nincs út, a válasz megmondja,
  van-e irány nélkül.
- **`connect_boxes`** (`path`, `from`, `to`): egy vonal két doboz között, alapból Circuit (`line: circuit`; az útját a
  szerkesztő számolja); a vonal megjelenése (`label`, `label_position`, `arrow`, `style`, `thickness`, `color`, `animated`,
  `line`) megadható. Ha a két doboz között már van vonal (bármelyik irányban), nem rajzol újat, hanem azt adja vissza
  (`existing: true`). Tud `dry_run`-t. Több vonalhoz továbbra is az `edit_sheet` `add_links`.
- **`arrange_sheet`** új mezői: `boxes` (csak ezek a dobozok rendeződnek a tartalmukkal; a csoport bal felső sarka a
  helyén marad), `inside` (egy konténer tartalma; a konténer a tartalmához méreteződik). A szerkesztő ugyanezt a
  rendezést kínálja a vászon menüjében, csoportos kijelölésen és konténeren.

### Ugyanez kézzel: parancsok a szerkesztő keresőjében

Amit az AI az MCP-n át megtehet, és az embernek is értelmes, az a szerkesztőben is kiadható: a keresőbe (Enter) `/` jellel kezdve parancs írható, magyar névvel (`/vonalak`, `/út`, `/összeköt`, `/ellenőrzés`, `/rendezés`, `/forma rombusz`, `/betűméret 20` …). A teljes lista és az MCP-eszközök megfeleltetése: `docs/kereso-parancsok-plan.md`. Az eszközök neve és leírása angol (az AI így használja a legbiztosabban); a felhasználóval az AI a felhasználó nyelvén beszél.

## 8. Mit kérj az AI-tól (példák)

- „Készíts táblázatot a havi forgalomról összesítő sorral, és mellé vonalgrafikont.”
- „Nevezd át a `bolt.web` oldalt `aruhaz`-ra, a régi logót pedig tedd a lomtárba.”

- „Csomagold össze a `kepek` mappa képeit, töltsd fel a Galéria lapra, és rendezd rácsba.”
- „A logót, ami a gyökérben van, tedd rá a Bemutató lapra is.”
- „Készíts egy egyoldalas termékoldalt JavaScript nélkül, tedd a Terv lapra élő dobozként, és húzz magyarázó nyilakat a
  gombokra.”
- „A hosszú dokumentációs oldalt tedd passzív dobozba, 1000 × 3000 méretben.”
- „Tedd publikussá a `bolt.web` oldalt, és mondd meg a címét.”

## 9. Ellenőrzés kép nélkül, olcsóbb kép

- **`check_sheet`** (`path`): a lap geometriájából számolt hibalista, kép nélkül (pár száz token): egymást fedő dobozok
  (`overlap`, a fedés területével), a rajzon levágott szöveg (`text_overflow`, a rajzoló tördelésével: alakzat, nagybetűsítés, a téma betűje; `needed_width`, `needed_height`), konténerből kilógó doboz
  (`outside_container`), dobozon átfutó vonal (`line_through_box`), egymásra vagy dobozra lógó vonalfelirat
  (`label_overlap`, `label_on_box`), elszigetelt doboz (`isolated`, ha a lapon van vonal), és a vonalkeresztezések száma
  (`crossings`). A dobozon kívüli szöveg is számít (2026-12-11): a doboz neve (`name_overlap`) és megjegyzése
  (`comment_overlap`), a csomópont címkéje (`junction_label_overlap`) dobozra vagy más szövegre lóg – a `with` mondja meg,
  mire (`box`, `name`, `comment`, `junction_label`, `line_label`), a `with_id` melyikre –, és a szövegen átfutó vonal
  (`line_through_text`: `text`, `of`). A vonal útját és a feliratok helyét a rajzoló adja: az íves, hullámos, zigzag vonal
  és a csomóponton át futó út úgy számít, ahogy kirajzolódik; a vonalfelirat a valódi tördelésével, módjával és
  betűméretével. A szöveg magasságát a szerkesztő betűszélességeivel becsüli.
- Az `arrange_sheet` és az új lap elrendezése a doboz nevének (fölötte) és megjegyzésének (alatta) is helyet hagy.
- Az író eszközök (`create_sheet`, `add_to_sheet`, `edit_sheet`, `arrange_sheet`, `add_chart`) válasza `issues` mezőben
  ugyanezt adja az általuk érintett dobozokra és vonalakra (legfeljebb 20), így többnyire külön hívás sem kell.
- A `check_sheet` az összeérő (10 egységnél közelebbi) dobozokat is jelzi (`too_close`), a vonal feliratát takaró saját
  végpontdobozt is (`label_on_box`), és a lomtárba került fájl dobozát (`missing_file`); a `read_sheet` ezeket a dobozokat
  `file_missing: true`-val jelöli, a `manage_file trash` válasza felsorolja a lapokat, ahol a doboz megmaradt.
- `warnings` (a mentést nem akadályozza, 2026-12-10): nem létező lapra mutató link (`missing_sheet`), a weboldalban nem
  található elem (`element_not_found`), nem olvasható szövegszín (`text_color_overridden`: a `#rrggbb` így is megjelenik, a palettaszín olvashatóra cserélődik). Az `add_file` és az
  `add_structure` jelzi a hibás JSON-t, a `write_web` a külső erőforrást (`external_resources`: megjelenítéskor tiltott).
- **`view_sheet`**: alapból 800 képpont széles (a kép drága; nagyobbat csak részlethez). `if_revision`: ha a lap az
  utolsó kép óta nem változott, `unchanged: true` jön kép nélkül. `highlight: "changed"`: az AI ugyanerről a lapról
  készült előző képe óta változott dobozok narancs keretet kapnak (`highlighted`).
- **`view_sheet` `format`** (2026-12-11): `"png"` (alap) kép, vagy `"svg"`: a rajz SVG-szövegként (legfeljebb 512 kB;
  a `boxes` itt is kivág, a `highlight` keretei is benne vannak, a `width` nem számít; a weboldal-pillanatkép nincs
  beágyazva, a szerver címei teljes címre írva). Az AI szabadon választ, a leírás szerint:
  - **PNG**: ha a kliense képet lát, és az összhatás kell (egyensúly, színek, olvashatóság, ahogy az ember látja); az
    ára nagyjából állandó, a lap tartalmától független. Kell hozzá a szerveren az `rsvg-convert`.
  - **SVG**: ha képet nem lát (vagy a szerveren nincs képátalakító), vagy pontos rajzolt részlet kell szövegként: hol
    tördel valójában a szöveg, milyen színt adott a téma, merre fut a vonal. Az ára a tartalommal nő: kis lapon vagy
    `boxes`-szal érdemes, nagy lapon inkább PNG vagy kivágás.
  - Mindkettőnél olcsóbb: elrendezési hibákra a `check_sheet`, helyekre és méretekre adatként a `read_sheet`
    `detail: true`-val.

## 10. Le- és feltöltés, áthelyezés projektek között

- **`export_sheet`** (`path`, `format`): `"outline"` (alap) a lap dobozai és vonalai `nodes` / `links` alakban, amelyet
  a `create_sheet` változatlanul elfogad (bármelyik projektben; az elrendezést a szerver újra adja), és a lap szövegesen.
  A fájl-, weboldal- és táblázatdobozok kimaradnak (`skipped`). `"package"`: ThinkNodes-csomag (ZIP, ugyanaz a forma,
  mint a projektexporté) egyszer használható letöltési címen (`download_url`, 10 perc): a lap a fájljaival és
  weboldalaival; mappa útvonalánál a mappa minden lapjával és almappájával. Mentett állapot és jelszó soha nincs benne;
  jelszavas projekt csomagja az MCP-n át nem készíthető.
- **`import_sheet`** (`folder`, `name`): egyszer használható feltöltési címet ad; a csomag új mappa lesz a célmappában
  (a csomag lapja a főlapja), foglalt névnél számozott névvel — meglévőt soha nem cserél. Ugyanazok az ellenőrzések
  futnak, mint a projektimportnál; jelszó, jogosultság, mentett állapot nem jön át; a weboldalakra a célprojekt
  beállítása érvényes. A csomagból kifelé mutató laplinkek megmaradnak (`external_links`). Titkosított csomagot csak ember importálhat.
- **Áthelyezés más projektbe**: a `move_sheet` / `move_folder` célmappája más projektben is lehet (mindkét projektben
  szerkesztési jog és bekapcsolt AI-hozzáférés kell). Ilyenkor **másolás + az eredeti a forrás projekt lomtárába**
  (ember visszaállíthatja); `copy: true` megtartja az eredetit. A lap a fájljaival (a máshonnan használtakat is
  bemásolva) és weboldalaival együtt megy; a mappa csomagként. A forrás projekt lapjai, amelyek rá mutattak, nem követik:
  a válasz `broken_links` mezője felsorolja őket, a `dry_run: true` előre, mozgatás nélkül. A lapról kifelé mutató
  laplinkek abszolút címmé válnak (`external_links`). Publikus jog, mentett állapot nem megy át; a weboldalakra a célprojekt beállítása érvényes.

## 11. Korlátok egy helyen

| Mi | Korlát |
|---|---|
| szövegfájl `content` mezőben | 900 kB |
| egy feltöltött fájl | 12 MiB |
| ZIP (fájlok vagy weboldal) | 100 MiB |
| fájlok egy ZIP-ben (`kind: "files"`) | 200 |
| weboldal ZIP-ben | 5000 fájl, kicsomagolva 300 MiB |
| `write_web` egy hívása | 100 fájl, kb. 1 MB |
| feltöltési és letöltési cím | 10 perc, egyszer használható |
| hívások | tokenenként 120, felhasználónként 240 / perc |
| weboldal-doboz | hosszabb oldal 16 000, terület 4096 × 4096 |
| táblázat | 1000 sor × 100 oszlop, 50 000 cella |
| doboz alatti megjegyzés | 2 sor, 200 karakter, formázás nélkül |
