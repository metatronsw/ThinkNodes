# ThinkNodes – biztonság

Átvizsgálva: 2026-12-15, a 1.96 utáni, még nem commitolt állapot; a magas súlyosságú hibák javítva: 2026-12-16. A fájlhivatkozások a `server/` mappához képest értendők, a sorszám ehhez az állapothoz tartozik.

> **Figyelem:** a 3. rész javítatlan hibákat ír le, kihasználható részletességgel. Amíg ezek nyitottak, ez a fájl ne kerüljön nyilvános tárolóba.

## 1. Összefoglaló

- **Nem találtunk** olyan utat, amelyen egy vendég, néző vagy szerkesztő közvetlenül olvashatná vagy írhatná egy másik, zárt projekt fájljait. Nincs útvonal-kitörés, jogemelés feltöltött beállítással vagy kódfuttatás a szerveren.
- **Mind az öt magas súlyosságú hiba javítva** (H1–H5, 2026-12-16; 4. rész). Négy a szerver fiók nélküli túlterhelése volt, az ötödiken egy szerkesztő egy nagyobb jogú kolléga böngészőjén át más projekt képeit szerezhette meg.
- **Nyitva van 10 közepes és 18 alacsony** súlyosságú tétel (3. rész).
- Az új `.web`-engedélyekben a vizsgálat két további hibát talált; mindkettő javítva (4. rész). Egy korlát megmaradt: a „belső” szint nem teljes zárás (K10).
- Az éles szervert **nem vizsgáltuk** (beállítás, tűzfal, csomagverziók): erről a 7. rész ellenőrzőlistája szól.

## 2. Mit jelent pontosan: „külső elérést csak megbízható szerkesztők projektjének adj”

Az eredeti mondat így szólt: *„az oldal szkriptje a néző jogával olvassa a projekt fájljait, és ki is viheti őket.”* Az irány helyes, de a mondat két ponton pontatlan volt. A pontos állapot:

### 2.1 Ki kicsoda

| Szereplő | Mit tesz |
| --- | --- |
| **Szerkesztő** | a projektbe `.web` oldalt tölt fel, vagy a meglévőt átírja; ehhez nem kell az Admin |
| **Az oldal szkriptje** | a szerkesztő kódja, de **a néző böngészőjében** fut, amikor a néző megnyitja a lapot |
| **Néző** | bárki, aki a lapot megnyitja: vendég, másik szerkesztő vagy az Admin |
| **Admin** | egyszer dönt az egész projektről; a döntés a **később** feltöltött és átírt oldalakra is érvényes |

Az engedély tehát nem egy konkrét oldalnak szól, hanem mindenkinek, aki a projektet most vagy később szerkesztheti – és minden olyan forrásnak, amelyből kódot emel be (sablon ZIP-ben, AI által írt oldal, külső CDN).

### 2.2 Mihez fér hozzá a szkript

Az oldal **elkülönítve** fut (homokozó, átlátszatlan `null` origin; `Sources/ThinkCore/WebPresentation.swift:272`).

| Mi | Elérheti? | Megjegyzés |
| --- | --- | --- |
| A néző ThinkNodes-munkamenete, sütije | **Nem** | a böngésző nem adja át; Chrome-ban és Safariban is kipróbálva |
| A szerkesztő felülete, a néző nevében végzett művelet | **Nem** | `SecurityError` mindkét böngészőben |
| A `.web` mappa saját fájljai | **Igen, a tartalmuk is** | zárt projektben, HTTPS-en csak a betű és a JS töltődik így; az adatfájl `fetch`-csel nem |
| A projekt többi fájlja (`../`) | **Csak megjelenítheti** | kép, stílus, videó; a tartalmát a szkript nem kapja meg. HTML, `.thnode`, rejtett fájl egyáltalán nem érhető el |
| Más projekt fájljai | **Nem** | a képkészítőn át korábban igen (H5, javítva) |
| Amit a néző az oldalon csinál és beír | **Igen** | kattintás, gépelés, űrlapmező |
| A néző IP-címe, böngészője, a megnyitás ideje | **A külső kiszolgáló látja**, ha bármi külső címről töltődik | elég hozzá egy külső kép vagy betű |

**1. pontosítás:** a szkript ma már nem „a projekt fájljait” olvassa, hanem a saját `.web` mappáját. A projekt többi fájljának kiolvasását a 4. rész javítása zárta le.

### 2.3 Hogyan jut ki adat

| Csatorna | letiltva | belső | minden |
| --- | --- | --- | --- |
| `fetch`, WebSocket, beacon külső címre | nem | nem | **igen** |
| Külső kép, betű, stílus címében | nem | nem | **igen** |
| Űrlap küldése külső címre | nem | nem | **igen** |
| Új lap megnyitása adattal a címben | nem | nem | **igen** |
| A szerkesztő keretéből átlépés külső címre | nem | nem | nem |
| **Saját lapon megnyitva** átlépés külső címre (`location.href`) | nem | **igen** | **igen** |

**2. pontosítás:** a „belső” szint **nem teljes zárás**. A munkalapon, a dobozban nézett oldalból a próbában semmi nem jutott ki. Ha viszont a néző az oldalt a saját címén (`/projekt/oldal.web/`) nyitja meg, a szkript átléphet egy külső címre, és az adatot a címben magával viheti. Ezt Chrome-ban és Safariban is igazoltuk; a böngészők ezt a lépést fejléccel nem engedik tiltani.

A „letiltva” oszlop azért tiszta, mert ott szkript nem fut. Egy sima linkre a néző ott is rákattinthat.

### 2.4 Valós helyzetek

1. **Hamis bejelentkezés.** Az oldal a ThinkNodes címén, saját lapon nyílik meg, és jelszót kér. A sütit nem éri el, de a begépelt jelszót igen. Ehhez a „belső” szint is elég.
2. **Beszennyezett külső könyvtár.** Az oldal CDN-ről tölt. Ha a CDN-en lévő fájlt kicserélik, a projekt minden nézőjénél az új kód fut, a szerkesztő tudta nélkül.
3. **Volt szerkesztő.** A jogának elvétele után az általa feltöltött oldal tovább fut, amíg valaki le nem veszi.
4. **Nézők követése.** Egy külső kép megmutatja, ki mikor és honnan nyitotta meg a lapot.

### 2.5 Mit állíts be

| Helyzet | Beállítás |
| --- | --- |
| Statikus oldal, terméklap, dokumentáció | **letiltva** – szkript nélkül is látszik |
| Saját, önálló alkalmazás (kalkulátor, játék, űrlap) | **belső** |
| Csak webbetű vagy külső kép kell | **Részletes beállítás**: csak „Külső betű, stílus, kép, videó” |
| Tailwind vagy más CDN | jobb a fájlt a `.web` mappába tenni, és „belső”-n hagyni |
| API-val dolgozó oldal | **minden**, csak ha minden szerkesztőben megbízol |
| Ismeretlen forrásból kapott ZIP, sok szerkesztős projekt | **letiltva**, vagy külön projekt erre |

Kerülendő: olyan projektnek külső elérést adni, amelyet az Admin is rendszeresen megnyit, de mások szerkesztenek.

## 3. Nyitott hibák

**Igazolás:** *futtatva* – helyi szerveren vagy böngészőben előidézve; *mérve* – a hibás részt külön programban futtattuk; *kódban követve* – a védelem hiánya végigolvasva, de nem idéztük elő.

### Közepes

| Jel | Hiba | Ki | Hol | Javítás | Igazolás |
| --- | --- | --- | --- | --- | --- |
| K1 | **ZIP méretkorlátja kikerülhető:** a fejlécben hamis méretű, illetve DOS-jelű bejegyzést az előzetes ellenőrzés nem számolja. A valódi méret csak kicsomagolás után derül ki, addig a lemez megtelhet. | szerkesztő | `WebPresentation.swift`, `extractSafely` | kicsomagolás kemény bájt- és időkorláttal; értelmezhetetlen sor esetén elutasítás | mérve (macOS `unzip`; a Fedoráé nem) |
| K2 | **Projektcsomag:** a lapot és a beállításfájlt a szerver egészben beolvassa, és csak utána nézi a méretét. | szerkesztő | `ProjectPackage.swift:1117`, `:1134` | méretellenőrzés olvasás előtt | kódban követve |
| K3 | **Titkosított csomag:** a jelszókulcs költségét a feltöltött fájl adja meg, próbánként kb. 2 GB memóriáig. | szerkesztő | `ProjectPackage.swift:145` | csak a saját exportunk paraméterei, egyszerre egy feloldás | kódban követve |
| K4 | **Idegen szöveg az AI-nak utasításként:** a `tasks` MCP-eszköz a más által kiosztott vagy átírt feladatot is „a te embered kérése”-ként adja át. Csomagimportnál a szerző neve is hamisítható. Az AI a token tulajdonosának jogával cselekszik. | szerkesztő → MCP-t használó felhasználó | `Mcp.swift:2194`, `ProjectPackage.swift:1409` | más által írt vagy szerkesztett feladat csak megerősítéssel; importnál idegen szerző jelölése | kódban követve |
| K5 | **Jelszópróba-korlát:** a keret csak a lassú ellenőrzés **után** csökken, így egyszerre indított kérésekkel túlléphető. A `.web` feloldásánál a célonkénti keret kulcsát a kérés adja meg, ezért alútvonalanként újraindul. | hálózat | `PasswordAttempts.swift:48`, `Server.swift:1960` | levonás előre, siker esetén visszaadás; kulcs a projekt neve | kódban követve |
| K6 | **Élő jelzések szerkesztői jog nélkül:** vonalrajz, videó indítása / megállítása, „Rendering…” jelzés az olvasótól is átmegy, darabszámkorlát nélkül. | nyilvános projekt nézője | `Collaboration.swift:1643`, `:1697`, `:1711` | szerkesztői jog ellenőrzése, kapcsolatonkénti keret | kódban követve |
| K7 | **Számításigényes végpontok vendégnek is nyitva:** `/api/arrange`, `/api/inspect`, `/api/text/canvas`. | vendég | `Server.swift:1637`, `:1647`, `:1766` | bejelentkezés vagy olvasható lap, kliensenkénti keret | hozzáférés követve, költség nem mérve |
| K8 | **Korlátlan névtelen munkamenet:** minden süti nélküli kérés 30 napig tárolt bejegyzést hoz létre; a fájl egészben íródik újra. | vendég | `FileSessions.swift:14` | névtelennek rövid élettartam és darabkorlát | kódban követve; a helyi tesztfájl 1,5 MB-ra nőtt |
| K9 | **Lassú leírásfeldolgozás:** sok `[` jel a lap leírásában vagy a Logban (40 000 jel kb. 23 mp). | szerkesztő | `Server.swift:3834`, `DrawingModel.swift:552` | rövidítés a feldolgozás előtt | mérve |
| K10 | **A „belső” szint saját lapon nem zár** (2.3). | szerkesztő → néző | `WebPresentation.swift:272` | az oldal saját címén is keretben nyíljon; addig a felület és a README kimondja | futtatva (Chrome, Safari) |

### Alacsony

| Jel | Hiba | Hol |
| --- | --- | --- |
| A2 | Nyilvános projektben bármely bejelentkezett olvasó indíthat kötelező előadást, és a többieket más lapra viheti; csak az Admin állíthatja le. | `Collaboration.swift:964` |
| A3 | A projekt zárolását bármely szerkesztője feloldhatja, pedig a felület szerint csak a létrehozó és az Admin szerkeszthet. | `Model.swift:2868` |
| A4 | Jog elvétele után a már nyitott kapcsolat a projekt többi lapján becslés szerint 45–90 mp-ig még fogadhat változást (menteni nem tud). | `Collaboration.swift:2199` |
| A5 | Törölt felhasználó MCP-tokenje megmarad, és egy későbbi azonos nevű fiókkal újra él. | `Server.swift:4858` |
| A6 | Az első Admin létrehozása ugyanazon a gépen futó fordított proxy mögül kívülről is elérhető lehet, amíg nincs fiók. | `Server.swift:4657` |
| A7 | A létező felhasználónév a válaszidőből kitalálható (ismeretlen névnél nincs jelszószámítás). Nem mérve. | `Server.swift:788` |
| A8 | Célzott hibás próbákkal egy fiók jelszavas belépése átmenetileg kizárható (percenként 20 próba). | `PasswordAttempts.swift` |
| A9 | Zárt projekt és lap létezése a válaszokból kideríthető (cím, tartalom nem). | `Server.swift:851` |
| A10 | A `.web` GET-űrlapjába írt adat az aloldal címével bekerülhet a közös munkalapba (futtatva: `kuldve.html?nev=a`). Bizalmas adathoz ne használj ilyen űrlapot. | `Public/editor.js` (`webPage`) |
| A11 | Néhány IPv6-tartomány (NAT64, 6to4) hiányzik a linkelőnézet tiltólistájából. | `LinkPreview.swift:257` |
| A12 | A szerveres Chrome a teljes környezetet megkapja, a Google-titkot is. | `ServerRaster.swift:507` |
| A13 | Képformátum-ellenőrzés hiányzik a `bmp`, `tiff`, `heic` fájloknál a libvips előtt; az egyik segédfolyamatnak nincs időkorlátja. | `DisplayImage.swift:136` |
| A14 | Félbehagyott projektimportok száma nem korlátozott, 1 óráig foglalják a lemezt. | `ProjectPackage.swift:992` |
| A15 | Vendég álhibákkal kiszoríthatja a valódi mentési hibákat az Admin listájából. | `Collaboration.swift:1142` |
| A16 | Nincs HSTS-fejléc: az első, `http:`-vel kezdett látogatás eltéríthető. | – |
| A17 | A `.sessions.json` nyersen tartalmazza a munkamenet-azonosítókat (a fájl csak a szolgáltatás felhasználójának olvasható; mentésben érzékeny). | `FileSessions.swift` |
| A18 | A Vue ellenőrzőösszeg nélkül töltődik le fordításkor. | `deploy/build.sh:154` |
| A19 | A projekt AI-kapcsolójának kikapcsolása a már kiadott, legfeljebb 10 percig élő egyszeri címeket nem mind érvényteleníti. | `Mcp.swift:2855` |

## 4. Javított hibák

### Magas súlyosságúak (2026-12-16)

| Jel | Mi volt a hiba | Javítás | Ellenőrzés |
| --- | --- | --- | --- |
| H1 | **Képekből álló bekezdés:** a mintaillesztés ideje képenként többszöröződött, így néhány száz bájttal, fiók nélkül megakasztható volt a szerver. | Egyértelmű, visszalépés nélküli minta (`Rendering.swift`, `imageParagraph`). | Teszt 5000 képpel; futó szerveren 1500 kép + szöveg: 0,01 mp (korábban 24 kép: 24 mp). |
| H2 | **Kódblokk-jelölő:** a szövegbe karakterkóddal beírt jelölő minden előfordulása a teljes kódblokkot kapta (elfogyasztható memória), és sok kis blokknál a csere ideje négyzetesen nőtt. | Hívásonként véletlen jelölő, egy menetes csere; dokumentumonként legfeljebb 1 MB kód színeződik, a többi színtelen. | Teszt; futó szerveren 500 hamis jelölő után is egy példány van. |
| A1 | Ugyanezzel a jelölővel idegen attribútum (`onmouseover`) került a link HTML-jébe; a lefutását a CSP akadályozta meg. | A H2 javítása zárja. | Ugyanaz a teszt. |
| H3 | **Kódszínező:** a le nem zárt JSX-címkék belsejét újra és újra elolvasta. A javítás közben kiderült, hogy a JavaScript-, Swift- és Markdown-színező más le nem zárt jeleknél is sokszor olvasott újra. | Közös lépéskeret a szerveren és a böngészőben (`CodeScanner.steps`, `scanner.js`): ha elfogy, a próbák sikertelenek, a kód kevesebb színnel jelenik meg. | 18 közös „áradat”-teszt a két oldalon; a böngészős változaton minden nyelvre 7500 ismétlődő minta kipróbálva, egyik sem akad meg. |
| H4 | **Linkelőnézet:** egy rosszindulatú oldal fejléce számítás szerint órákra leköthette a közös feldolgozót. | Egyszer végigmenő címkeolvasó, a közös feldolgozón kívül (`LinkPreview.swift`, `head`). | Teszt 400 KB-os hibás fejlécekkel; valódi külső oldallal nem próbáltuk. |
| H5 | **Képkészítő:** az oldal hivatkozhatott más projekt képére; a néző böngészője a saját jogával letöltötte, és a közös dobozba töltötte fel. | Csak a doboz projektjének `.web`-címei tölthetők le, a projekt nevét a szerkesztő adja, nem az oldal; átirányítást nem követ (`web-snapshot.js`, `ownURL`). | Teszt 14 tiltott címmel; Chrome-ban a másik projekt képe már nem kérődik le, a saját és a `../` kép megmarad. |

### Az új `.web`-engedélyekben (2026-12-15)

Ezek még ki nem adott kódban voltak.

1. **A projekt más fájljai kiolvashatók voltak.** A saját betűk és modulok miatt bevezetett CORS-fejléc a `../` úton elért projektfájlokra is kiment. Most csak a `.web` mappa saját fájljaira megy ki. Teszt: `presentationParentReferencesStayInsideProject`; Chrome-ban és Safariban is kipróbálva.
2. **A letöltés nem működött:** a saját fájlra mutató `download` link letöltés helyett megnyitotta a fájlt. Most letöltődik, ha a projekt engedi, különben nem történik semmi.

## 5. Ellenőrzött védelmek

- **Jogok:** minden olvasás és írás egy közös szabályon megy át, amely kétség esetén tilt (`Model.swift:738`). Az Admin útvonalai külön ellenőrzöttek. Az űrlapok és az állapotot módosító kérések munkamenethez kötött CSRF-jelet várnak.
- **Belépés:** bcrypt; belépéskor új munkamenet-azonosító; jelszócsere a többi munkamenetet kilépteti; `HttpOnly`, `SameSite=Lax`, TLS-sel `Secure` süti. Google: `state`, `nonce`, PKCE, kiállító, címzett, lejárat és igazolt e-mail ellenőrzése.
- **Fájlok:** `..`, rejtett név, visszaper és vezérlőkarakter elutasítva; szimbolikus link sehol nem követett. A `.web` fájljai útvonal-szakaszonként, link követése nélkül nyílnak meg.
- **Feltöltött beállítás** nem érvényesül: importnál a tulajdonos az importáló, a jelszó, a raszterezés és a `.web`-engedély törlődik.
- **Feltöltött HTML, SVG, PDF** nem futtathat szkriptet a ThinkNodes nevében: szövegként, mellékletként vagy homokozóval megy ki.
- **Lapok:** szigorú CSP (beágyazott szkript és `eval` nélkül), `frame-ancestors 'none'`, `nosniff`. A bejelentkezés utáni átirányítás csak saját címre mehet.
- **MCP:** 256 bites token, csak a lenyomata tárolt; projektenkénti kapcsoló és jogellenőrzés minden hívásnál; egyszeri címek 10 percre, egy használatra.
- **Kimenő kérések:** a linkelőnézet csak 80 / 443-as portra, minden feloldott és átirányított címet ellenőrizve, rögzített címmel megy ki.
- **Szerveres Chrome:** csak a saját szervert éri el, saját homokozóval, képenként friss profillal, időkorláttal.
- **Külső programok** parancsértelmező nélkül, kötött argumentumokkal futnak.
- **Üzemeltetés:** külön, bejelentkezésre alkalmatlan felhasználó; `NoNewPrivileges`, `ProtectSystem=strict`, `ProtectHome`, `PrivateTmp`; egyetlen rendszerjog (443-as port). A Swift letöltött csomagja aláírás-ellenőrzött. Titok nincs a git-tárolóban.

## 6. Javasolt sorrend

1. **K1, K2, K3, K5:** a lemez, a memória és a jelszavak védelme.
2. **K4:** mielőtt az MCP-t több felhasználó használja.
3. **K6–K10**, majd az alacsony tételek. A jogi jellegűek (A2, A3) döntést igényelnek: lehet, hogy szándékosak.

## 7. Ellenőrzőlista az éles szerverhez

Ezeket csak a szerveren lehet megnézni:

- [ ] A `/var/lib/thinknodes` mappa joga `0750`, a `tls/` `0700`, a `thinknodes.env` `0600`.
- [ ] A szolgáltatás `--test` nélkül fut. Tesztmódban **mindenki Admin**.
- [ ] Saját TLS nélkül, proxy mögött: `--secure-cookies` és `--trust-proxy` be van kapcsolva, a proxy küld HSTS-fejlécet.
- [ ] Kívülről csak a szükséges portok nyitottak (443, SSH); SSH csak kulccsal.
- [ ] A rendszercsomagok frissek (`chromium-headless`, `unzip`, `libvips`, `librsvg`).
- [ ] A `thinknodes.service` kap memóriakorlátot (`MemoryMax`): a K2, K3 következményét mérsékli.
- [ ] `THINKNODES_CHROMIUM_NO_SANDBOX` nincs beállítva.
- [ ] Van mentés a projektekről, és a mentés helye is védett (K8, A17 miatt a munkamenetek is benne vannak).
- [ ] Admin → Projekt engedélyek: csak annál a projektnél van „minden”, ahol kell.

## 8. Hogyan készült, mi maradt ki

- **Módszer:** a teljes szerver- és böngészőkód célzott átolvasása négy részterületre bontva; a súlyosabb állítások újraellenőrzése a kódban; helyi próbák valódi Chrome-ban és Safariban, a helyi szerveren. Terheléses támadást a szerver ellen nem futtattunk.
- **Nem vizsgáltuk:** az éles szervert; a külső programok és Swift-csomagok ismert sebezhetőségeit; a táblázat képletmotorjának és CSV-importjának terhelhetőségét; nagy nyilvános lapok SVG-exportjának memóriaigényét; a `.web` oldal WebRTC- és DNS-csatornáit; a `sitemap.js` és a vágólapkezelés minden részletét.
- Ez belső átvizsgálás, nem helyettesíti független szakértő behatolási tesztjét.

## 9. Hiba bejelentése

Biztonsági hibát ne nyilvános hibajegyben jelezz, hanem közvetlenül a szerver üzemeltetőjének: mit lehet elérni vele, milyen jogosultság kell hozzá, és hogyan ismételhető meg.
