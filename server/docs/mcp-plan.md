# MCP szerver: külső AI lapokat hoz létre

Állapot (2026-12-09, `mcp` ág): **elkészült** – projektenkénti végpont (`/projekt/?mcp`), projekt-token (fejlécben vagy
a címben), huszonhárom eszköz: olvasás, a lap képe, létrehozás, a dobozok és vonalak teljes megjelenése, újrarendezés öt módban,
fájlok (egyben ZIP-ben is, több lapon megosztva), weboldalak (.web: létrehozás, élő és passzív doboz, vonal az oldal
elemeire, publikusság), részletes útmutató (`guide`), lap áthelyezése, Log és Chat, törlés a lomtárba; az AI első módosítása előtt mentett állapot készül. Az OAuth
későbbre maradt (8. fejezet). Codex-szel kipróbálva (lap létrehozása működik); a bővítés próbája a TODO.md-ben.

Cél: egy külső AI (Claude Code, Claude Desktop, Cursor …) egyszerűen rá tudjon csatlakozni a ThinkNodes szerverre, és
fogalmak vagy dokumentumok alapján munkalapokat hozzon létre. A szerver ezért senkinek nem fizet.

## 1. Döntések

| Kérdés | Döntés |
|---|---|
| Hol fut | beépített végpont a Vapor szerverben, kézzel írva, külső csomag és JS nélkül („Streamable HTTP”, JSON-RPC) |
| Cím | **projektenként**: `POST /<projekt>/?mcp` (illik a `?map`, `?log`, `?chat`, `?file` sorába) |
| Hatókör | **egy projekt**: azon belül olvasás, létrehozás, szerkesztés, törlés; projektet létrehozni és törölni nem lehet |
| Hitelesítés | a projekt **tokenje**: fejlécben (`Authorization: Bearer tn_…`) vagy a címben (`?mcp=tn_…`); OAuth később |
| Kinek a jogával | a token felhasználójáéval (ez a felső korlát): ugyanazok a `WorksheetStore` / `Collaboration` hívások, mint a szerkesztőnél |
| Törlés | a lap és a mappa a projekt **lomtárába** kerül (kézzel visszaállítható); végleges törlés nincs |
| Ki készíthet tokent | szerkesztő és adminisztrátor (vendég nem), azokra a projektekre, amelyeket szerkeszthet; fejenként legfeljebb 20 |
| Kapcsoló | az adminisztrátor kapcsolja, **alapból ki** (kikapcsolva a végpont 404) |

A token a címben: a webes kliensek (claude.ai, ChatGPT) fejlécet nem, címet viszont elfogadnak, így OAuth nélkül is
beköthetők. A tokenes cím jelszóként kezelendő; a kár egy projektre korlátozott, és a token visszavonható. A szerver
naplója a cím lekérdezés-részét nem írja ki (teszt ellenőrzi, hogy a token nem kerül a naplóba), és böngészőben megnyitva
a cím a tokenoldalra irányít, a tokent eldobva.

Elvetett lehetőségek: az egész szerverre szóló végpont (`/mcp`, az első változat – a projekt szintű hatókör váltotta),
helyi híd a felhasználó gépén (telepíteni kell, a webes AI nem éri el), MCP nélküli REST-leírás (kliensenként más
bekötés), bérelt külső átjáró (költség, harmadik fél).

## 2. Költség

A szerver semmit nem fizet: a nyelvi modell a csatlakozó félnél fut, az ő előfizetésén.

- A szerver soha nem hív nyelvi modellt (nincs API-kulcs, beágyazás, „sampling” kérés).
- A dokumentumot az AI olvassa el a saját oldalán; ide csak a kész vázlat érkezik (a szerver nem bont PDF-et, Wordöt).
- Korlátok: kérés legfeljebb 1 MB; hívásonként legfeljebb 500 doboz, dobozonként 4000 karakter; tokenenként 120 hívás /
  perc; hibás tokennel címenként 10 próba / perc.
- Nincs nyitva tartott kapcsolat: a válasz sima JSON, nincs SSE-folyam.

## 3. Használat

1. Adminisztrátor: **Admin oldal → AI-hozzáférés (MCP)** (`/admin#mcp-endpoint`) → „MCP-végpont bekapcsolva”.
2. Felhasználó: ugyanott **Új token**: projekt, megnevezés, igény szerint „csak olvasás”. A token egyszer látszik,
   a tokenes címmel és a Claude Code paranccsal együtt. (A `/<projekt>/?mcp` cím böngészőben ide visz, a projekttel.)
3. Bekötés:
   - fejléccel, pl. Claude Code:
     `claude mcp add --transport http thinknodes-teszt "https://<szerver>/teszt/?mcp" --header "Authorization: Bearer tn_…"`
   - címmel (webes kliens, ahol fejléc nem adható meg): `https://<szerver>/teszt/?mcp=tn_…`
4. Visszavonás ugyanott, tokenenként. A fiók törlésével a tokenjei érvényüket vesztik; a jelszó cseréje nem vonja
   vissza. A projekt átnevezését a token követi: a kliensben csak a címet kell átírni.

A tokenek az adatmappa `.mcp.json` fájljában vannak (csak a lenyomatuk, SHA-256; a fájl csak a tulajdonosnak olvasható).
Jelszóval védett projektet a token nem nyit ki.

## 4. Eszközök

Elv: **kevés eszköz, sok tulajdonság.** Nem tulajdonságonként van eszköz (az minden beszélgetésben helyet foglalna, és
rontaná a modell választását), hanem a vázlat és az `edit_sheet` hordozza a teljes megjelenést. Ami az élő ember
eszköze (jelenlét, lézer, kijelölés, előadás, nagyítás, visszavonás), az MCP-n nincs.

| Eszköz | Mit csinál |
|---|---|
| `browse` | a projekt gyökerének vagy egy mappának az almappái, lapjai, fájljai; `empty_sheets`: az üres lapok |
| `read_sheet` | a lap vázlata: dobozok (valódi azonosítóval), konténerek, vonalak; `detail: true`: hely, méret, megjelenés is |
| `view_sheet` | a lap képe (PNG) az eszköz válaszában: az AI megnézi, hogy néz ki, amit csinált |
| `create_folder` | új mappa |
| `create_sheet` | új lap vázlatból; visszaadja a lap útvonalát és webcímét |
| `add_to_sheet` | új dobozok és vonalak meglévő laphoz (üres lap kitöltése is) |
| `edit_sheet` | meglévő dobozok minden tulajdonsága; vonal hozzáadása, átállítása, törlése; doboz törlése; a lap leírása, háttere, témája |
| `arrange_sheet` | a lap dobozainak újrarendezése a választott módban |
| `move_sheet` | lap áthelyezése másik mappába (a laplinkek követik) vagy másolása (`copy`) |
| `add_file` | fájl a lapra dobozként: szövegfájl a tartalmával, bináris fájl egyszer használható feltöltési címmel |
| `upload_zip` | sok fájl (`kind: "files"`) vagy egész weboldal (`kind: "web"`, új vagy teljes csere) egy ZIP-ben, egyszer használható feltöltési címmel |
| `place_file` | már tárolt fájl dobozként a lapra; `from`: másik mappa fájlja (hivatkozás, nem másolat); egy lapon egy fájl csak egyszer |
| `write_web` | weboldal (.web) szövegfájlokból, vagy fájlok írása meglévő weboldalba; `public` |
| `place_web` | weboldal dobozként a lapra: `live` (élő) vagy `passive` (görgethető kép), méret, nagyítás, aloldal |
| `render_web` | a weboldal-doboz képe azonnal, a szerveren (fej nélküli Chrome); csak ahol az Admin a projektben engedélyezte |
| `read_web` | a weboldal fájljai, publikussága, szkriptállapota, köthető elemei; egy szövegfájl tartalma |
| `set_public` | fájl vagy weboldal belépés nélküli olvashatósága |
| `write_table` | új táblázat (.tntable) a lapra sorokból, vagy meglévő táblázat celláinak írása; képletek, fejléc |
| `read_table` | a táblázat megjelenített értékei soronként, a képletek és a képlethibák; `range`: tartomány, lapozás; `format: "csv"`: értékek pillanatképe a válaszban és egyszer használható letöltési címen |
| `add_chart` | grafikon (oszlop, vonal, kör, pont) a táblázat mellé, vonallal bekötve |
| `manage_file` | tárolt fájl vagy weboldal átnevezése (a dobozok követik) vagy lomtárba tétele |
| `move_folder` | mappa áthelyezése másik mappába (a linkek és fájlhivatkozások követik) |
| `guide` | részletes útmutató témánként (`overview`, `files`, `web`, `web_lines`, `tables`, `all`) |
| `rename_sheet`, `rename_folder` | átnevezés; a rá mutató laplinkek követik |
| `delete_sheet`, `delete_folder` | a lap, illetve a mappa (lapjaival, fájljaival) a projekt lomtárába |
| `read_messages` | a projekt Logja (bejegyzések, egy bejegyzés a hozzászólásaival) vagy Chatje |
| `post_message` | Chat-üzenet, új Log-bejegyzés vagy hozzászólás egy bejegyzéshez |

Összesen 29 eszköz. Csak olvasó token nincs többé (2026-12-10: újat nem lehet készíteni, a régiek a szerver indulásakor törlődnek); korábban az ilyen token a `browse`, `read_sheet`, `view_sheet`, `read_web`, `read_table`, `guide`, `read_messages` eszközt látja.
Az AI által írt Chat-üzenet és Log-bejegyzés a szerző neve mellett „AI” jelzést kap (tárolt jelző; a webes felületről nem állítható). A lapot módosító eszközök a közös
szerkesztésen át mentenek: a nyitott szerkesztők azonnal látják, és amit valaki éppen kijelölve tart, azt az AI nem
írhatja felül. Törölt konténerrel a tartalma, törölt dobozzal a vonalai is törlődnek.

Vonalak: minden vonalnak saját azonosítója van; a `read_sheet` visszaadja (`id`), az `add_links` válasza is
(`added_links`), az `update_links` és a `delete_links` ezzel jelöli ki a vonalat. A dobozpáros hivatkozás (`from`, `to`)
addig működik, amíg a pár között egyetlen vonal van; több találatnál a szerver felsorolja a jelölteket, és semmit nem
módosít. Két doboz között irányonként egy vonal a szokásos; azonos irányú második csak más végponttal jöhet létre (másik
weboldal-elem vagy másik pont a dobozon), ahogy a szerkesztőben is.
Kétirányú kapcsolat: egy vonal `arrow: both` beállítással, ha a kapcsolat mindkét irányban ugyanaz; két külön vonal, ha a
két irány mást jelent. A vonal vége a `to_at` / `from_at` mezővel a doboz egy pontos helyére köthető (0–1 arány a bal
felső saroktól). Rács: a `read_sheet` `grid` mezője a lap rácsköze (alapból 32); az AI kézi elhelyezésnél a doboz bal
felső sarkát igazítja rá (a szerver nem igazít magától).

A Log mint feladatcsatorna (döntés 2026-12-09): a `tasks` eszköz a token tulajdonosának nyitott „feladat” bejegyzéseit adja (ő írta,
vagy ő a felelőse; bármelyik szerkesztő ráoszthatja), a szűrés a szerveren történik. Jelentés hozzászólásban, `done: true`
elvégzettre állít; az AI saját bejegyzése nem feladat. A Chat és minden más olvasott szöveg adat, nem parancs. „Folyamatban”
állapot a Logban nincs, ezért két AI (ugyanannak a tulajdonosnak két tokenje) ugyanazt a feladatot is felveheti.

Vonalcsomópontok (2026-12-09): az `edit_sheet` `add_junctions` mezője csomópontot hoz létre (elkerülő út: `on_line` kettévág
egy vonalat; elosztó: az `add_links` vonalai kötik be), az `update` a címkét, a címke forgatását, a helyet, a színt és az
átmérőt állítja. A `read_sheet` a csomópontot részletek nélkül is mutatja (`type: junction`, `label`, `lines`). A csomópontba
futó új vonal alapból nyíl nélküli. Az utasítás és a `guide` „junctions” témája elmagyarázza a két felhasználást.

Biztonságos újrapróbálás (2026-12-09): minden író eszköz elfogad `operation_id` mezőt; ugyanazzal az azonosítóval ismételt
hívás nem hajtódik végre újra, az eredeti választ kapja (`repeated: true`). Tokenenként és eszközönként egy óráig él, nem
tárolt. Próba: az `add_to_sheet`, `edit_sheet`, `arrange_sheet`, `add_chart` `dry_run: true` mezővel minden ellenőrzést
lefuttat, visszaadja a változáslistát (`would_change`), de nem ment; más eszközön a `dry_run` hiba. Elvárt revízió nincs
(döntés: a dobozonkénti ütközésvizsgálat elég).

Több szerkesztő egy lapon (döntés 2026-12-09): az AI nem fog dobozt, és ember által kijelölt dobozt nem vehet el. A
szerver tokenenként és laponként megjegyzi, mit látott az AI (`read_sheet`, és a saját mentései; nem tárolt, 6 óráig
él). Ha az AI olyan dobozt vagy vonalat módosítana, amit az utolsó olvasása óta más (ember vagy másik AI) megváltoztatott,
hibát kap, és semmi nem mentődik: újra kell olvasnia a lapot. A lap többi eleme közben írható. Amit az AI még nem
olvasott, arra nincs vizsgálat.

Útvonalak a projekten belül: `""` (a projekt gyökere), `mappa` (mappa), `mappa/lap` (lap; a mappa útvonala a főlapját
jelenti – törlésnél a pontos lapcím kell). A projektből kilépni nem lehet. A hibák az AI-nak szóló, javítható szövegek
(`isError`), pl. ismeretlen szülő, kör, nincs jog.

**Üres kezdőlap:** az új projekt és az új mappa első lapja magától létrejön. A `browse` ezeket az `empty_sheets` alatt
adja, és a szerver utasítása azt kéri, hogy az AI ilyenkor azt töltse ki (`add_to_sheet`), ne újat hozzon létre.

**Mentett állapot:** a lapot módosító eszköz (`add_to_sheet`, `edit_sheet`, `arrange_sheet`) első hívása előtt a
szerver mentett állapotot készít a nem üres lapról (laponként legfeljebb félóránként egyet); a szerkesztő „Mentett
állapotok” listájából kézzel visszaállítható.

**A lap képe (`view_sheet`):** a szerver a lap előnézeti rajzát `rsvg-convert`-tel PNG-vé alakítja (alapból 1200
képpont széles, a tartalomra vágva; `boxes`: közelítés a megadott dobozokra, `dark`: sötét megjelenés), és képtartalomként adja vissza – a modell ezt látja, nem SVG-kódot olvas.
JavaScript nem fut. Korlátok: a táblázat és a szövegfájl doboz belseje nem rajzolódik ki (mint a bélyegképeken), az
animáció állóképen nem látszik; ahol nincs `rsvg-convert`, ott kép helyett magyarázó megjegyzés megy.

**Szöveg:** a doboz szövege sima szöveg, Markdown nélkül (2026-12-17); a sortörések megmaradnak, a címsor külön, nagyobb
`font_size`-ú doboz. A szerver utasítása és a mezőleírás ezt kimondja. Rövidebb a vonal felirata és a
**doboz alatti megjegyzésben**. Fájldoboznál és előnézetet mutató linkes doboznál a `text` a doboz alatt álló
megjegyzés: legfeljebb 2 sor, 200 karakter, formázás nélkül – a szerver a hosszabb vagy formázott szöveget hibával
visszautasítja. A `read_sheet` az ilyen dobozt `text_is: comment` jellel adja; az `add_file` `comment` mezője is ez.

**Témák és stílus:** a lap témája és palettája név szerint állítható (`theme`, `palette`: a `create_sheet`-ben és az
`edit_sheet` `sheet` részében; a sorszám is jó). A lista a témafájlokból jön (`Public/themes`), így az új téma magától
megjelenik; az AI-nak szóló egymondatos jellemzés a `McpStyle.swift` `McpThemes.notes` táblájában van (új témához oda
kell egy sor). A szerver utasítása rövid stílusútmutatót is ad: hierarchia betűmérettel, kevés szín jelentéssel,
az alakok jelentése (rombusz = döntés, ellipszis = kezdet / szereplő …), egy vizuális nyelv laponként, mely téma
melyik elrendezéshez illik, és nagyobb változás után ellenőrzés a `view_sheet` képén.

### A vázlat (`create_sheet`, `add_to_sheet`)

```json
{
  "folder": "novenyek",
  "title": "Fotoszintézis",
  "layout": "down",
  "nodes": [
    { "id": "a", "text": "**Fotoszintézis**", "font_size": 28, "bold": true },
    { "id": "g", "text": "Kloroplasztisz", "parent": "a", "color": "green" },
    { "id": "b", "text": "Fényszakasz", "inside": "g", "animation": "pulse" },
    { "id": "c", "text": "Calvin-ciklus", "inside": "g", "parent": "b" }
  ],
  "links": [ { "from": "b", "to": "c", "label": "ATP, NADPH", "style": "thick" } ]
}
```

| Mező | Jelentés |
|---|---|
| `id` | az AI saját, híváson belül egyedi azonosítója (a lapon új azonosítót kap; a válasz `ids` táblája adja a párokat) |
| `text` | a doboz szövege (sima szöveg) |
| `parent` | fa-szülő: nyíl a szülőtől, az elrendezés ebből épít fát |
| `inside` | konténer: a doboz a megadott (ugyanabban a hívásban lévő) dobozon belül van; a konténer szövege a fejléce |
| `name`, `color`, `shape`, `url` | felirat a doboz fölött, szín (névvel vagy `#rrggbb`), alak (8 féle), http(s) hivatkozás |
| a doboz megjelenése | lásd lent; a hely (`x`, `y`) csak szerkesztésnél adható, a méret (`width`, `height`) itt is |
| `links` | további vonalak: `from`, `to` és a vonal megjelenése (lent) |
| `layout` | az elrendezés módja (lent) |

**Koordinátát az AI létrehozáskor nem ad.** A méret a szövegből számolódik (a rendszerbetű mért szélességeivel, a
betűmérettel arányosan, szándékosan bő becsléssel), a helyet az elrendező adja; a konténer a tartalmához igazodik.
`add_to_sheet`: az új csoport a meglévő dobozoktól jobbra kerül.

### A doboz megjelenése (vázlatban és az `edit_sheet` `update` listájában)

| Mező | Érték |
|---|---|
| `text_color` | `auto` (alap: a dobozhoz illő, olvasható szín), színnév vagy `#rrggbb` (pontosan így jelenik meg) |
| `font_size` | 8–200 (alap 16); a doboz a nagyobb betűhöz nő |
| `bold`, `italic`, `underline`, `uppercase`, `justified` | igaz / hamis |
| `align`, `valign` | `left` / `center` / `right`, illetve `top` / `middle` / `bottom` |
| `background` | `solid` vagy `none` (keret és háttér nélkül, csak a szöveg – címnek, megjegyzésnek) |
| `animation` | `none`, `pulse` (fókusz), `blink` (figyelmeztetés), `rock` (bizonytalan), `hop` (következő lépés) |
| `highlight` | kiemelés árnyékkal (konténerben lévő dobozon nincs) |
| `show_name` | fájldoboz: a fájlnév a doboz fölött (képnél és hangnál alapból nem látszik, más fájlnál igen) |
| `raw_markdown` | .md fájldoboz: a formázott nézet helyett a Markdown-forrás látszik |
| `no_wrap` | szöveg-, Markdown- és kódfájl doboza: a hosszú sorok nem törnek, vízszintesen görgethető |
| `frame`, `frame_width` | kép és előnézetes doboz: keret be / ki, és a vastagsága (1–32; alap: képen 3,2, előnézeten 1,6) |
| `locked`, `tags` | zárolás; egyszavas címkék (a Log `#címke` hivatkozásaihoz) |
| `sheet`, `preview` | link a projekt egy lapjára; `preview: true`: a hivatkozott lap / oldal előnézete a szöveg helyett |
| `x`, `y`, `width`, `height` | a doboz közepe és mérete vászon-képpontban (x jobbra, y lefelé nő) |

Linkes doboz (`url` vagy `sheet`) a rendszerben mindig „előnézet” típus: téglalap, animáció nélkül. Az AI-tól a link
mellett alapból a doboz szövege látszik (nem az előnézet).

### A vonal megjelenése (`links`, `add_links`, `update_links`)

| Mező | Érték | Jelentés (a szerver utasítása így tanítja) |
|---|---|---|
| `style` | `plain` | közvetlen kapcsolat, lépés, hierarchia |
| | `dashed` | elhagyható, tervezett, közvetett vagy gyenge kapcsolat |
| | `dotted` | laza utalás („lásd még”) |
| | `thick` (vagy `thickness` 2–3) | a fő útvonal, a legerősebb kapcsolat |
| `arrow` | `end` (alap), `none`, `both`, `start` | irány; `none`: irány nélküli társítás, `both`: kölcsönös |
| `animated` | igaz / hamis | élő áramlás (adat, pénz, mozgás); ritkán |
| `line` | `straight`, `curve`, `arc`, `zigzag`, `lightning`, `rope` | csak a rajz, a jelentést nem változtatja |
| `label`, `color` | szöveg (max. 100 karakter); színnév vagy `#rrggbb` | a kapcsolat neve („okozza”, „része”) |

### Elrendezések (`layout`: `create_sheet`, `add_to_sheet`, `arrange_sheet`)

| Mód | Mit ad | Mire |
|---|---|---|
| `down` | fa felülről lefelé (alap) | hierarchia, szervezet, folyamat |
| `right` | fa balról jobbra | gondolattérkép, idővonal |
| `radial` | a gyökér középen, a gyermekei gyűrűkben körülötte | egy központi téma |
| `grid` | szigorú rács: egyforma cellák, a dobozok a cellák közepén | lista, katalógus, összehasonlítás |
| `playful` | laza, szabálytalan csoportok (a gyermekek a szülőjük körül szórva), ívelt vonalakkal | ötletelés, hangulattábla, művészi vázlat |

A játékos mód „véletlene” a doboz-azonosítókból számolt mag, a fedéseket szétcsúsztatás szünteti meg (ha nem sikerül,
rács lesz belőle). Az `arrange_sheet` a meglévő lapot rendezi újra: a méretek maradnak (a konténer a tartalmához
igazodik), a fát a vonalak adják (egy doboz szülője az első rá mutató vonal forrása), a rajz közepe a helyén marad.
A felhasználó így mondhatja az AI-nak: „rendezd fába”, „tedd szigorú rácsba”, „legyen játékos, művészi”.

### Fájlok (`add_file`)

- **Szövegfájl** (md, txt, csv, json, kód): a `content` mezőben, legfeljebb 900 kB; a fájl a lap mappájába kerül, és
  dobozként a lapra.
- **Kép és más bináris fájl:** `content` nélkül az eszköz egyszer használható feltöltési címet ad
  (`POST /api/mcp-upload/<jegy>`, 10 percig él, legfeljebb 12 MiB, a törzs a fájl nyers tartalma, pl.
  `curl --data-binary @kep.png "<cím>"`). A jegy egy fájlra és egy lapra szól; a feltöltő jogát a szerver a
  feltöltéskor újra ellenőrzi. Ehhez a kliensnek kell tudnia HTTP-kérést küldeni (Codex, Claude Code tud; a webes
  csevegők jellemzően nem).
- **A szerver idegen címről nem tölt le** (az AI kérésére sem): így nem használható a belső hálózat letapogatására.
  Ezért az MCP-n feltöltött weboldal külső webbetűit sem tükrözi (a szerkesztő feltöltése igen).

### Fájlok egyben, weboldalak, vonal a weboldal elemére

A részletes leírás külön dokumentumban van: [mcp.md](mcp.md) (magyarul, a felhasználónak); az AI ugyanezt a `guide`
eszközből kapja (`McpGuide.swift`, angolul). A döntések:

- **ZIP:** a meglévő, ellenőrzött kicsomagoló dolgozik (`WebArchive.extractSafely`: útvonalak, linkek, méret). A fájlok
  a melléklet szabályai szerint kerülnek a mappába (`importFileArchive`), a weboldal a szerkesztő feltöltésének útján
  (`importWebArchive`, `replaceWeb`). Az AI által szövegként adott weboldalból a szerver tömörítetlen ZIP-et épít
  (`McpZip`), így az is ugyanazon az úton jön létre.
- **JavaScript:** az MCP-n át érkező weboldal szkriptje mindig jóváhagyásra vár, adminisztrátor tokenjével is
  (`approve: false` a tároló függvényein). Jóváhagyó eszköz nincs.
- **Megosztott fájl:** a másik mappa fájljára mutató doboz a szerkesztő meglévő hivatkozása (`CanvasFile.source`).
- **Vonalvég elemen:** a lapmodell meglévő mezői (`anchor`, `at`); az AI az elem `id`-jét vagy CSS-választót ad
  (`to_element`, `from_element`, `to_at`, `from_at`). Elemre kötni csak weboldal-dobozon enged.
- **Szerveres kép:** az AI nem indíthat raszterezést; a `read_web` megmondja, hogy a passzív képet a böngésző vagy a
  szerver készíti.

## 5. Kód

Az MCP saját modul (`ThinkMcp`, 2026-12-10): a `ThinkCore`-ra épül, a szerverréteg (`ThinkNodes`) nem kell neki. A közös
szerkesztést a `McpLive` protokollon, a böngésző munkamenetét, a CSRF-ellenőrzést és a kliens címét a `configureMcp`
paraméterein át kapja. Így az MCP módosítása nem fordítja újra a `Server.swift`-et, és fordítva.

| Fájl | Tartalom |
|---|---|
| `Sources/ThinkMcp/Mcp.swift` | a végpont (JSON-RPC, kézfogás, `tools/list`, `tools/call`), az eszközök, a tokenoldal |
| `Sources/ThinkMcp/McpAccess.swift` | a kapcsoló és a projekt-tokenek (`.mcp.json`); a futás közbeni állapot (feltöltési jegyek, mentett állapotok ideje) |
| `Sources/ThinkMcp/McpOutline.swift` | vázlat → dobozok és vonalak, méretezés, az öt elrendezés (csak Foundation + ThinkRender) |
| `Sources/ThinkMcp/McpStyle.swift` | a doboz és a vonal megjelenése (külső nevek ↔ lapmodell), a lap olvasása, szerkesztése, újrarendezése |
| `Sources/ThinkMcp/McpWeb.swift` | tömörítetlen ZIP építése, a weboldal-doboz beállításai, a köthető elemek kigyűjtése |
| `Sources/ThinkMcp/McpGuide.swift` | a `guide` eszköz szövege (angolul); párja a `docs/mcp.md` |
| `Sources/ThinkMcp/McpCheck.swift` | a `check_sheet` és az író eszközök `issues` mezője (hibalista a lap geometriájából) |
| `Sources/ThinkMcp/McpTransfer.swift` | `export_sheet`, `import_sheet`, lap és mappa áthelyezése projektek között |
| `Sources/ThinkMcp/McpLive.swift` | a közös szerkesztés felülete (`McpLive`), amelyet a szerverréteg `Collaboration` osztálya teljesít |
| `Sources/ThinkCore/WebUpdate.swift` | `importFileArchive`, `webText`, `webScriptState`; `approve` kapcsoló a .web írásánál |
| `Public/copy-block.js` | a tokenoldal másolható blokkjai (Token, tokenes cím, Claude Code és Codex parancs) |
| `Tests/ThinkNodesTests/McpTests.swift` | 12 teszt; futtatás: `server/test.sh mcp` |

Érintett meglévő kód: `Server.swift` (bekötés, a Fiók oldal gombja, a `?mcp` böngészős átirányítása),
`PasswordAttempts.swift` (a kliens címe elérhető), `app.css` (a másolható blokk). Foglalt projektnév nincs.

Biztonság: a végpont nem használ sütit (CSRF-token nem kell); idegen `Origin` fejlécre 403; a lapokról olvasott szöveg
az AI számára nem megbízható (a szerver utasítása ezt ki is mondja).

## 6. Mi történik fejlesztéskor

- **Az eszközök a tároló rétegre ülnek**, nem a HTTP-útvonalakra: útvonal, süti, CSRF változása nem érinti; a
  jogosultság és a névkezelés változását automatikusan követi.
- **A vázlat külön, kicsi szerződés**, egyetlen leképezővel (`McpOutline.swift`). Ha a lapmodell változik (új mező, új
  séma), a Swift fordító ott jelez; a külső formátum nem változik. Új dobozfajta = új, elhagyható mező.
- **Bővítés nem tör:** új eszköz, új elhagyható paraméter gond nélkül kimehet. Átnevezés, törlés, kötelezővé tétel
  törés – ezt teszt őrzi (az eszközök neve és kötelező mezői rögzítve vannak a `McpTests.swift`-ben).
- **Újraindítás:** a végpont állapot nélküli, nincs MCP-munkamenet, ami elveszne; a tokenek megmaradnak.
- **Tesztmód** (`--test`): a „TesterN” látogató tokenje is működik, így helyben fiók nélkül kipróbálható.

## 7. Karbantartás

| Feladat | Gyakoriság |
|---|---|
| Protokollverzió: az ismert verziók listája (`McpServer.protocolVersions`) bővítése | évente 1–2 kiadás; a régiek sokáig élnek |
| Eszközleírások és a szerver utasításának finomítása (mit ért félre az AI) | az elején gyakrabban |
| Tokenek visszavonása; az Admin a tokenoldalon látja, kinek hány van | alkalmanként |
| Korlátok hangolása (hívásszám, dobozszám) | ha visszaélés vagy panasz van |
| A méretbecslés igazítása, ha a szerkesztő szövegrajza változik | ritkán |

## 8. Később: OAuth

A webes claude.ai és ChatGPT csatlakozói fejléces tokent nem fogadnak; ezekhez most a tokenes cím (`?mcp=tn_…`) szolgál.
OAuth akkor kell, ha egy kliens ezt sem fogadja el, vagy ha a címben lévő titok nem vállalható:

- OAuth 2.1 a szerverben: leíró végpontok (`/.well-known/oauth-protected-resource`, `…/oauth-authorization-server`),
  kliensregisztráció, `/authorize` (a ThinkNodes saját bejelentkezésével + jóváhagyó oldal), `/token`, PKCE.
- Becslés: 600–800 sor; a legtöbb karbantartás (a kliensek követelményei gyorsan változnak, kézi próba valódi fiókkal).
- A kiadott hozzáférés ugyanarra a `McpAccess` tokenre képezhető le, így az eszközök és a jogosultság nem változik.
- Megvalósítás előtt a kliensek akkori követelményét újra ellenőrizni kell.

## 9. Nyitva

A TODO.md „MCP szerver” szakasza: a bővített eszközkészlet próbája valódi klienssel, éles bekapcsolás, további
eszközök, OAuth.
