# ThinkNodes

Közös ötletvászon Swift 6.0.3 és Vapor szerverrel, Vue 3 szerkesztővel és D3 Zoom nagyítással. A lapokat a szerkesztő nyitja meg; a mappák oldaltérképe szerveroldali HTML, a lapok bélyegképét a szerver rajzolja.

**Oldaltérkép (2026-11-30, `sitemap` ág):** minden mappának van **oldaltérképe** (`/projekt/mappa/?map`), amely JavaScript nélkül is használható: bal oldalon a Log olvasatlan és kitűzött bejegyzései (kattintásra a Log nyílik meg azon a bejegyzésen) és a fa (az almappák rekurzívan, összecsukhatóan, a lapok kártyáival), jobb oldalon a mappa lapkártyái (bélyegképpel; a kártyára kattintva a lap szerkesztője nyílik meg, a helyi menüben a lap letöltése SVG, ThinkNodes vagy szöveg formában is) és letölthető fájljai, a Mappák fájában mappánként ugyanígy (a mappa neve mellett zárójelben a lapok és a fájlok száma: `(3 lap, 7 fájl)`; az oldaltérképen minden szám zárójelben áll, pl. Mappák (3), Weboldalak (2), Lomtár (1); a Mappák és a Weboldalak szekció becsukható), a projekt gombjai: **Projekt beállítások**, **Files** (a projekt összes letölthető fájlja) és **Lomtár** (visszaállítás vagy végleges törlés) – 2026-12-03 óta a fejléc alatt, a lapok fölött; a mappák és fájlok „⋯” menüje a név bal oldalán, a Log szekció fejléce a **Tickets**, a csevegésé a **Chat** gomb (a projekt Chat oldalára visz). A szerkesztő a vászon alatti **Feltöltés** gombbal (vagy a fa mappáinak „⋯” menüjében: **Feltöltés a mappába**) tölthet fel: a `.thnode` új lap lesz, a ThinkNodes-csomag (ZIP) importálható, minden más fájl a mappa fájljai közé kerül. Fájl és egész mappa ráejthető a vászon alatti részre (a megnyitott mappa) vagy a fában egy mappára; a célpont húzás közben kiemelődik. A felugró menük kívülre kattintva vagy Esc-re bezárulnak, egyszerre egy van nyitva, és ha alul nem férnek el, a gomb fölött nyílnak. A Projekt beállításokban a projekt törölhető (lomtárba kerül). A szerkesztő fejlécében az útvonal gombjai a mappák oldaltérképére visznek, a **Vissza** az előző oldalra, a **Fel** a szülő munkalapra, a bezárás (×) a mappa oldaltérképére. A linktallózó a mappa lapjait is felsorolja, és minden almappába be lehet lépni. **A lap bélyegképe csak akkor frissül, ha a lapon már senki nincs bent:** az utolsó szerkesztő kilépésekor azonnal elkészül (szerkesztés közben a régi kép marad). **A mappa címe (`/mappa/`) és a lap címe (`/mappa/?page=Lapnev`) a szerkesztőt nyitja meg** (aki csak olvashatja, annak olvasható módban; a címek leírása: **Címek**). **A megtekintő mód megszűnt (2026-12-03):** az alábbi leírás megtekintőre vonatkozó részei már nem érvényesek.

## Mappaszerkezet

| Mappa | Tartalom |
| --- | --- |
| `server/` | A szerver és a kliens forrása (`Sources/`, `Public/`, `Tests/`, `docs/`, `Patches/`), a `run.sh` és a `deploy/` szkriptek; build után itt a `thinknodes` bináris |
| `projects/` | Helyi projektadatok (Git-követésen kívül); élesben `/var/lib/thinknodes/Projects` |

## Belső tesztelés: a Test és a ThinkDemo projekt

A belső teszteléshez, a funkciók kipróbálásához, a bemutatókhoz és a teljesítményméréshez a helyi **Test** (`projects/test`) és **ThinkDemo** (`projects/thinkdemo`) projektet kell használni:

- **Test:** funkciónként egy próbalap (kapcsolatok, csomópontok, nyíltípusok, animációk, YouTube, táblázat, élő .web oldal, média, programozás, konténerek, szöveg és formák), a `perf` mappában a mérőlapok (`doboz-1000`, `doboz-300`, `animalt-300`).
- **ThinkDemo:** bemutató főlap, a `Themes` mappa (minden témának saját lap) és a `Manual` mappa (a felületek kommentált képe, gyorsbillentyűk).

**A két projektet módosítani nem szabad**, hogy minden teszt és mérés ugyanabból a projektből induljon, és az eredmények összevethetők legyenek. A szerkesztőben se kézzel, se próbaszkripttel ne maradjon bennük változás; ami mégis módosítja őket (pl. a mérés `drag` forgatókönyve, kézi próba), utána a projekteket újra kell generálni. Változtatni csak a generátorban (`server/tools/demo`) lehet, és utána mindkét projektet újragenerálni; a generálás determinisztikus, így ugyanabból a generátorból mindig ugyanaz a projekt lesz. A generálás menete: `server/docs/demo-projektek.md` (röviden, a `server/` mappából: leállított szerverrel `python3 tools/demo/make-demo.py`, majd tesztmódú szerverrel `node tools/demo/warm-pages.mjs`). Próbához új lap vagy projekt kell, nem e kettő átírása.

## Szkriptek

Mindegyik önállóan futtatható, és a `--help` kiírja a kapcsolóit.

| Szkript | Feladat |
| --- | --- |
| `server/deploy/install.sh` | Ellenőrzi és telepíti a fejlesztéshez és futtatáshoz szükséges környezetet (Swift – a verzió a `server/deploy/swift.env`-ben; Linuxon a swift.org hivatalos csomagja a `/opt/swift-<verzió>` mappában, aláírás-ellenőrzéssel és C++-fejléc-próbával –, rendszerkönyvtárak, Node.js, Python, rsvg-convert és cwebp, Vapor-csomagok). Csak a hiányzót telepíti; `--force`: mindent újra. |
| `server/deploy/update.sh` | A mindennapi frissítés: `git pull` (csak fast-forward; ha nem megy, vagy a követett fájlokban helyi változás van, felajánlja a GitHub-ág pontos másolatára állítást), release build, és ha a `thinknodes` szolgáltatás ebből a checkoutból fut és fut: leállítja, az új binárist a `server/thinknodes`, a böngészős fájlok (`Public/`) másolatát a `server/thinknodes.public` helyére teszi, újraindítja (a szerver ezt a másolatot szolgálja ki, így a fordítás alatt a régi szerver nem ad ki új JS-t). Ha a fordítás nem sikerül, a futó szolgáltatás érintetlen marad. Ha maga az `update.sh` változott a pull-lal, az új változattal folytatja. Linuxon root-ként a pull és a fordítás a checkout tulajdonosa nevében fut (`runuser`), a csere root-ként. `--no-pull`, `--no-build` (csak a pull), `--start` (akkor is indít, ha nem futott). |
| `server/deploy/build.sh` | Csak fordít, a helyi fájlokból (macOS, Fedora). A bináris a build mappában marad: `server/.build/release/thinknodes` (`--debug`: `.build/debug/thinknodes`). Linuxon root-ként indítva törli a SwiftPM régi `/tmp`-beli zárfájljait, és ha a checkout nem a rooté (szerveren: `thinknodes`), a tulajdonos nevében fordít (`runuser`). |
| `server/deploy/daemon.sh` | Fedorán telepítés: `thinknodes` felhasználó, adatmappák, beállításfájl, checkout a `/opt/ThinkNodes` alá (vagy a már telepített checkout, amelyből fut), a rendszercsomagok és a Swift frissítése (`install.sh`), a szolgáltatásfájl; a pullt, a fordítást és a cserét az `update.sh` végzi. Újrafuttatva a csomagokat, a Swiftet és a szolgáltatásfájlt is frissíti. Végül kiírja a teendőket. `--no-pull`: frissítés nélkül. |
| `server/run.sh` | A szerver indítása (helyben és élesben). Alapból a `.build/release/thinknodes` binárist indítja; `--debug`: a debug bináris; `--binary:PATH`: megadott bináris (a systemd szolgáltatás így indítja a `server/thinknodes`-t); `--update`: előtte `deploy/update.sh` és `deploy/build.sh`. A többi kapcsoló a `thinknodes` binárisé. Indítás előtt kiírja a gépen már futó ThinkNodes-szervereket (bármely felhasználóét, a systemd-szolgáltatást is), és nem indul, ha a port foglalt, vagy egy másik példány ugyanazt az adatmappát használja. A szolgáltatás mellett tesztszerver más porton és más adatmappával futtatható (pl. `--port:8888 --project:DIR`). |
| `server/deploy/version.sh` | A verziószám léptetése: `server/VERSION` (fő.al; kapcsoló nélkül az alszám nő, `--major N`: új fő verzió, `--set X.Y`, `--show`), és ugyanez a `server/Sources/ThinkCore/Version.swift` állandójába. A szám fordításkor kerül a binárisba, és a lapok láblécében látszik (a szerkesztőben nem). Push előtt fut (lásd az AGENTS.md „push” szabályát); a szerveren a következő frissítés fordítja be. |
| `server/test.sh` | Témakörönkénti tesztfuttatás: téma nélkül a commitolatlan módosításokból választja ki az érintett Swift- és JS-teszteket. `--all`: minden teszt; `--list`: csak kiírja, mit futtatna; témák (pl. `table`, `render`, `editor`): `--help`. Mindig debug buildet használ. A JS-tesztek egy sikertelen ellenőrzés után is végigfutnak (`Tests/Editor/soft-assert.mjs`), a végén az összes hibát kiírják. |

### Frissítés a gitből

A git-frissítést (`git pull`) csak az `update.sh` végzi; a `build.sh` nem nyúl a githez, azt fordítja, ami a mappában van.

| Szkript | Frissít a gitből? | Mit csinál |
| --- | --- | --- |
| `sudo server/deploy/update.sh` | igen (`--no-pull`: nem) | `git pull`, release build, és ha fut: a szolgáltatás leállítása, az új bináris és böngészős fájlok, újraindítás (`--no-build`: csak a pull) |
| `sudo server/deploy/daemon.sh` | igen (`--no-pull`: nem) | telepítés / teljes frissítés: csomagok, Swift, szolgáltatásfájl, majd `update.sh` |
| `server/run.sh --update` | igen | `update.sh --no-build` + `build.sh`, majd indítás |
| `server/deploy/build.sh` | nem | csak fordít a helyi fájlokból |

Az `update.sh` az aktuális ágat húzza le a GitHubról, csak előre léptet (fast-forward); ha a szerveren helyi módosítás vagy a GitHubon nem lévő helyi commit van, megáll és kiírja őket, magától nem írja felül (a GitHub-ág pontos másolatára állítást felajánlja). Élesítés a Fedora-szerveren (a frissen pusholt commitokat lehúzza, lefordítja és újraindítja a szolgáltatást; a telepítési mappa a szerveren `/opt/thinknodes`):

~~~sh
sudo /opt/ThinkNodes/server/deploy/update.sh
~~~

A rendszercsomagok, a Swift és a szolgáltatásfájl frissítéséhez a `daemon.sh` kell (ez a végén az `update.sh`-t is lefuttatja).

Frissítés munka közben: leállításkor a szerver szól a nyitott szerkesztőknek, azok azonnal elküldik a mentetlen változásaikat (a szerver legfeljebb 5 mp-et vár rájuk), és az újraindulásig „A szerver frissítés miatt újraindul…” üzenetet mutatnak. Újraindulás után a lapok visszacsatlakoznak; ha új szerverváltozat fut (más bináris vagy böngészős fájlok), minden nyitott lap magától újratölt – a szerkesztő csak akkor, ha minden mentve van, és éppen nem szerkesztenek benne. A szerveren a `Public/` (pl. a `Public/common` közös könyvtár) kézi változása csak a következő `update.sh` után látszik.

Fejlesztés közben a debug build sokkal gyorsabb: egy Swift-fájl módosítása után kb. 10 s, a release build ehhez képest 25–65 s. Helyben ezért elég a `server/test.sh` (ez elkészíti a debug binárist is) és a `server/run.sh --debug --port:8888`; release build csak élesítés előtt kell.

A Swift-kód fő moduljai (`server/Sources/`; mellettük a `ThinkHighlight` kódszínező és a `ThinkTrack` naplómodul):

| Modul | Tartalom |
| --- | --- |
| `ThinkTable` | Táblázatmotor, Vapor nélkül |
| `ThinkRender` | Rajzmag, Vapor nélkül: a rajzmodell (munkalap, doboz, vonal, útvonal), témák, geometria, szöveg-elrendezés, SVG-rajzoló – a szerver és később a natív kliens közös kódja |
| `ThinkCore` | Tároló és jogosultság, oldalsablonok, prezentációk, csomagok; a `ThinkRender`-t továbbadja (`@_exported import`) |
| `ThinkNodes` | A futtatható szerver: útvonalak, közös szerkesztés, linkelőnézet, indítás, LAN-tanúsítvány |

A `ThinkRender` és a `ThinkCore` deklarációi, amelyeket más modul használ, `package` láthatóságúak; új, a szerverből is használt típus, függvény vagy tag is így kell. A struktúrák szintetizált memberwise inicializálója modulhatáron túl nem látszik, ezért ilyenkor explicit `package init` kell. A szerverréteg módosítása után a release build kb. 25 s, a `ThinkCore` módosítása után kb. 65 s.

## Indítás

~~~sh
server/deploy/install.sh
server/deploy/build.sh               # release build a helyi fájlokból (.build/release/thinknodes)
server/run.sh --http --port:8888 --test
~~~

A `thinknodes` bináris kapcsolói (a `server/run.sh` ugyanezeket adja tovább; teljes lista: `server/.build/release/thinknodes --help`):

| Kapcsoló | Jelentés |
| --- | --- |
| `--http` | HTTP HTTPS helyett |
| `--port:N` | Port; alapból 443, `--http` mellett 80 |
| `--host:CÍM` | Kötési cím; alapból `0.0.0.0` (`--test` mellett `127.0.0.1`), IPv4 és IPv6 együtt: `::` |
| `--rate:MS` | A húzás közbeni előnézet két küldése közötti minimális idő (alapból 100 ms) |
| `--test` | Minden csatlakozó adminjogot kap (Tester1, Tester2…). Élesben tilos. Alapból csak a helyi gépről érhető el; más eszközről a `--host:::` kapcsolóval (indításkor figyelmeztet). |
| `--secure-cookies` | `--http` mellett is `Secure` jelzős sütik: HTTPS-t lezáró fordított proxy mögött kell |
| `--project:MAPPA` | Projektadatok mappája; alapból `../projects` a `server/` mappához képest |
| `--tls-dir:MAPPA` | A beépített LAN-tanúsítvány mappája (alapból `server/.thinknodes-tls`) |
| `--tls-cert:FÁJL`, `--tls-key:FÁJL` | Saját tanúsítvány és kulcs (PEM) |
| `--` | A többi argumentum változtatás nélkül a Vapor `serve` parancsához kerül |

HTTPS-nél a bináris maga készíti el a LAN-tanúsítványt: a `ca.crt` gyökértanúsítványt a klienseszközökön megbízhatóként kell telepíteni (a szerver indításkor kiírja az útvonalát). Adminfiók parancssorból: `server/run.sh user admin admin` (jelszót kér). Nyisd meg az `/admin` oldalt; az első helyi megnyitáskor itt is létrehozható az adminfiók.

### Google-bejelentkezés

Nem kötelező. Ha a szerver környezetében mindkét változó meg van adva, a belépőoldalon megjelenik a „Belépés Google-fiókkal” gomb:

| Változó | Jelentés |
| --- | --- |
| `THINKNODES_GOOGLE_CLIENT_ID` | A Google Cloud Console-ban létrehozott OAuth-kliens („Web application”) azonosítója |
| `THINKNODES_GOOGLE_CLIENT_SECRET` | Az OAuth-kliens titka |
| `THINKNODES_GOOGLE_REDIRECT` | Visszatérési cím, ha eltér attól, amit a böngésző lát (pl. proxy mögött); alapból `https://GAZDANÉV[:PORT]/login/google/callback` |

- A Google-nál az „Authorized redirect URIs” közé pontosan azt a címet kell felvenni, amelyen a felhasználók a szervert elérik, a `/login/google/callback` útvonallal. A Google csak HTTPS-címet és nyilvános domainnevet fogad el (kivétel: `http://localhost`), LAN-IP-címet nem.
- A Google csak azonosít: új fiók nem jön létre. Az adminisztrátor a Beállítások oldalon (`/admin`) rendeli a felhasználóhoz a Google-fiók e-mail-címét; belépni csak hozzárendelt, a Google által igazolt címmel lehet. Egy cím egy felhasználóhoz tartozhat.
- Új felhasználó jelszó nélkül is létrehozható, ha Google-fiókot kap; a jelszavas belépés ilyenkor addig nem használható, amíg az admin jelszót nem ad. A hozzárendelés törlése a Google-lal indult munkameneteket is lezárja.
- Hozzáférés-kérés (alapból kikapcsolva, az adminoldalon kapcsolható, e-mail-domainekre szűkíthető): az ismeretlen Google-fiók kérelmet adhat be, az admin jóváhagyja (felhasználónév, szerepkör) vagy elutasítja. A fejléc Admin gombján jelvény mutatja a függő kérelmek számát.
- Tesztmódban (`--test`) a Google-bejelentkezés ki van kapcsolva.
- Élesben a `daemon.sh` által telepített szolgáltatás a `/var/lib/thinknodes/thinknodes.env` fájlból olvassa a változókat; a fájlt a `daemon.sh` hozza létre. A teljes beállítás lépésről lépésre (Google Cloud Console, hozzárendelés, hibakeresés): `server/deploy/GOOGLE.md`.

Élesben (Fedora), új gépen root-ként: `git clone https://github.com/metatronsw/ThinkNodes.git /opt/ThinkNodes`, majd `/opt/ThinkNodes/server/deploy/install.sh` és `/opt/ThinkNodes/server/deploy/daemon.sh`. Más telepítési mappa (pl. kisbetűs `/opt/thinknodes`) az első telepítéskor a `daemon.sh --dir:/opt/thinknodes` kapcsolóval adható meg; a telepített checkoutból futtatva (`/opt/thinknodes/server/deploy/daemon.sh`) a frissítéshez a `--dir` el is hagyható.

**A szerver mindig naprakész, a fejlesztőgép rögzített.** A Swift-verziókat a `server/deploy/swift.env` adja. Linuxon `SWIFT_LINUX=latest`: az `install.sh` a swift.org kiadáslistájából a legújabb kiadást telepíti a `/opt/swift-<verzió>` mappába (a gép Fedorájához legközelebbi, nem újabb Fedora-építést), aláírás-ellenőrzéssel. A toolchain hiányzó megosztott könyvtáraihoz dnf-fel telepíti a csomagot (Fedora 45: `libxml2.so.2` → `libxml2_2.13`), és kipróbálja, hogy a clangja lefordítja-e a rendszer C++ fejléceit. Ami átmegy, `.thinknodes-ok` jelet kap; ami nem, az törlődik, és a korábbi Swift marad. A legújabb két használható toolchain (és amelyikkel utoljára sikerült a fordítás) marad meg. A rendszercsomagok közül a ThinkNodes-hoz kellők minden futáskor a legújabb verzióra frissülnek (`dnf upgrade`), a gép többi csomagja nem. Rögzített Linuxos verzió: `SWIFT_LINUX=6.3.3` és `SWIFT_LINUX_PLATFORM`. A Fedora `swift-lang` csomagja telepítve maradhat, de nem használja (a 6.3.2 egy függőség fordításakor összeomlott). Más Swift a `THINKNODES_SWIFT` változóval adható meg.

A Swift-csomagok (Vapor és társai) Linuxon a `build.sh`-ban `swift package update`-tel mindig a legújabb kompatibilis verzióra frissülnek. Sikeres fordítás után a verziók és a Swift elmentődnek (`.build/last-good.resolved`, `.build/last-good.swift`); ha a fordítás elbukik, a `build.sh` a legutóbbi jó verziókkal, majd a legutóbbi jó Swifttel is, végül a gitben lévő `Package.resolved`-dal próbálkozik. A `--pinned` kapcsoló Linuxon is a gitben lévő verziókat használja. A macOS 13-as fejlesztőgépen (Swift 6.0.3) az újabb Vapor / swift-nio nem fordul, ezért ott a `Package.swift` 6.1 alatti fordítónál pontos verziókat kér (`#if compiler(>=6.1)`), és a gitben lévő `Package.resolved` érvényes; ezt a fájlt csak a Macen kell frissíteni, a szerveren helyben előállított változat nem kerül gitbe.

Frissítés: újra a `daemon.sh` (root-ként): GitHub-frissítés, `install.sh` (rendszercsomagok, legújabb Swift), build a legújabb csomagokkal, és csak sikeres build után leállítás, a bináris cseréje, indítás.

## Címek

Az útvonalban csak mappa (mindig `/`-re végződik; perjel nélkül 301-gyel kiegészül), fájl és `.web` mappa áll; a lapot és a nézetet a query adja (2026-12-03, terv: `server/docs/url-plan.md`). A régi címek (`/edit/…`, `/mappa/Lapnev`, `?sheet=`, `?list`, `?viewer=`, `/projekt/log`, `/projekt/files`, az átnevezett lapok és mappák régi címe) átirányítás nélkül megszűntek (404).

| Cím | Mit nyit |
|---|---|
| `/projekt/sub/` | A mappa főlapja a szerkesztőben (lap nélküli mappánál az oldaltérkép) |
| `/projekt/sub/?page=lap` | A mappa `lap` nevű lapja a szerkesztőben |
| `/projekt/sub/?map` | A mappa oldaltérképe; `&page=lap`: a lap kártyája kijelölve |
| `/projekt/?log`, `/projekt/?file` | A projekt Logja, illetve összes letölthető fájlja (`&from=<cím>`: a Vissza gomb célja) |
| `/projekt/?chat` | A projekt Chat oldala: a teljes csevegés (legutóbbi 1000 üzenet) napokra bontva, kereséssel (`&from=<cím>`: a Vissza gomb célja) |
| `/projekt/sub/fajl.pdf` | A mappa fájlja (`?dl`: letöltésként) |
| `/projekt/demo.web/` | A `.web` prezentáció |
| `/open?path=projekt/sub/lap` | Útvonal feloldása: a mappa vagy a lap címére irányít (a laplinkek ezt használják) |

Rövid kulcsok: `page`, `map`, `log`, `chat`, `file`, `dl`, `txt` (nagy szövegfájl ablaka: `?txt=<doboz>`), `tab` (megnyitott panel: `set` beállítások, `pw` jelszó, `ava` avatar, `chat` csevegés), `bin` (lomtár), `team` (szerkesztők panelje), `err` és `ok` (visszajelzés űrlap után). A szerkesztő mérési kapcsolói (`tnPerf`, `bench`, `hold`, `list`) változatlanok (`PERF.md`).

## Munkalapok és fájlok

A főoldal kártyái projektmappákat nyitnak meg. Egy mappában több munkalap (**.thnode**) is lehet. A mappa címe (`/mappa/`) a főlapját nyitja a szerkesztőben, a többi lapé `/mappa/?page=Lapnev` (a `Lapnev.thnode` fájl); a mappa **oldaltérképe** `/mappa/?map` (részletesen: **Címek**). Új projekt, mappa vagy munkalap neve bármi lehet (ékezettel, szóközzel is): ez a megjelenített név (a mappáé a mappa beállításfájljában, a lapé a lap címe), a mappa- és fájlnév pedig az ASCII alakja – kisbetű, ékezet nélkül, a szóköz `_` –, így a címekben nincs százalékos kódolás; ha már foglalt, sorszámot kap (`nev-2`). Átnevezéskor mindkettő változik; a névadó ablak a jóváhagyás előtt jelzi, ha a név foglalt. A szerkesztő mindig a lap saját címén menti a lapot, így a főlap váltása nem érinti a nyitott szerkesztőket. A főlapot a projekt beállítása adja (az oldaltérképen a kártya helyi menüje: **Főlap beállítása**), ennek hiányában a mappa legrégebbi, nem rejtett lapja. Az oldaltérképen a lap kártyája másik mappába húzható (vagy a helyi menü **Áthelyezés…** pontjával), a főlapé is: ilyenkor elveszti a főlap jellegét (a célmappa főlapja marad), a régi mappa főlapja a következő legrégebbi lap lesz; ha nem marad lapja, a mappa címe a lap nélküli mappa oldaltérképe (a fájlok a szokott olvasási joggal listázódnak), szerkesztő azon a címen nem nyílik. **Alt-tal** húzva (elengedéskor nyomva, a mutató a másoló kurzor) a lap **másolata** kerül a célmappába – a saját mappájába is, sorszámos névvel; a másolatnak nincsenek mentett állapotai és csevegése, a Visszavonás a lomtárba teszi. Minden lap, a főlap is átnevezhető; a mappa neve ettől nem változik (a projekt nevét a **Projekt átnevezése** változtatja). Lap és almappa nem viselhet azonos nevet. A lap törlése csak a lapot (és a mentett állapotait, csevegését) teszi a lomtárba, a mappát és a fájlokat nem. A lap mentett állapotai a `.version/<lap>/`, csevegése a `.<lap>.chat.jsonl` fájlban vannak. Az **Új projekt** projektmappát hoz létre, az **Új munkalap** új lapot az aktuális mappába, az **Új mappa** almappát a saját első lapjával. A mappába tett fájl nem kerül magától a vászonra; a fájldoboz törlése alapból csak a dobozt törli, a fájlt kifejezetten kell lomtárba tenni.

A mappa fájljai közvetlen címen is elérhetők (`/projekt/mappa/fajlnev`), akkor is, ha egyik lap vásznán sincsenek; joga annak van, aki a projektet olvashatja (publikus projektben bárkinek, a publikussá tett fájlhoz belépés sem kell). A kép, hang, videó, PDF és szövegfájl a böngészőben nyílik meg, a többi letöltésként jön (`?dl`: mindig letöltés). A fájl kódja soha nem fut a ThinkNodes címén: a szöveg (a HTML is) `text/plain`, a többi elkülönített (`sandbox`) dokumentum, `nosniff` fejléccel; rejtett fájl, beállításfájl és lapfájl nem szolgálható ki. A lap nélküli mappa címe (`/mappa/`) az oldaltérképét mutatja (lapok, almappák, prezentációk, fájlok). Az oldaltérképen a szerkesztő fájlt tölthet fel (gombbal vagy ráhúzással), a fájlok és almappák helyi menüjéből átnevezhet, publikussá tehet és lomtárba tehet; a lapkártya **Fájlok a vászonra** parancsa a mappa még vásznon nem lévő fájljait teszi dobozként a lapra. Nagy fájl (12 MiB fölött, legfeljebb 4 GiB) streamelve töltődik fel. A mappa (vagy a projekt) átnevezésekor a benne lévő lapok beállításai és a projekt lapjainak rá mutató laplinkjei is követik. A lap nélküli projekt a főoldalon mappakártyaként jelenik meg; a megtekintőben az almappa kártyájának helyi menüje is átnevezi vagy lomtárba teszi a mappát. A ZIP-csomag a lap nélküli almappákat is viszi. A szerkesztőbe feltöltött vagy a vászonra húzott **.thnode** szintén külön almappába kerül, a vásznon pedig rá mutató laplinkes doboz jelenik meg; a vászonra húzott ThinkNodes-csomag (ZIP) importálható allapként. A csomag legfeljebb 4 GiB lehet; a feltöltés darabokban megy, megszakadás után folytatható, a letöltést a böngésző közvetlenül lemezre végzi. **Egész mappa is feltölthető** (az oldaltérképen a vászon alatti részre vagy a fában egy mappára, illetve a szerkesztő vásznára ejtve): weboldalas mappánál választható, hogy weboldalként (`.web`, a vásznon webdoboz) vagy fájlokként kerül fel; fájlokként lap nélküli almappa lesz belőle a szerkezettel együtt, a `.thnode` fájlokból lap, a rejtett fájlok kimaradnak. A tartalomdobozok (szöveg, CSV, táblázat, kód, Markdown) **görgetősávja mindig látszik**, ha a tartalom nem fér ki; a **görgő** csak kijelölt doboz fölött görgeti a tartalmat, máshol nagyít (Ctrl + görgő mindig nagyít). A 256 KB-nál nagyobb szövegfájl az oldalsáv helyett külön ablakban szerkeszthető. A **common** projektnév foglalt (a közös könyvtár címe). A támogatott fájlok előnézetet kapnak, a többiek letölthető fájldobozként jelennek meg.

| Cím | Adatfájl |
|---|---|
| /VisualDemo/ | projects/VisualDemo/VisualDemo.thnode (a mappa főlapja) |
| /VisualDemo/?page=Masodik | projects/VisualDemo/Masodik.thnode |
| /VisualDemo/?map | a `projects/VisualDemo` mappa oldaltérképe |
| /VisualDemo/Jelmagyarazat/ | almappa: a főlapja, vagy ha nincs lapja, az oldaltérképe (a fájlok kezelése is itt) |

A munkalap JSON-formátumban tárolja a vásznat, a címét, a létrehozóját és a mentési revíziót. A projekt **.settings.json** fájljában vannak a tagság és a lapok láthatóságának beállításai. A rejtett lap közvetlen hivatkozással elérhető a jogosultaknak. A projekt főlapján beállított hozzáférést az összes allap örökli. A hozzáadott szerkesztők és az adminisztrátor kezelhetik a projektet. A vendégek a nyilvános projektet csak olvashatják: a szerkesztő nekik (és mindenkinek, aki a lapot olvashatja, de nem szerkesztheti, pl. zárolt lapnál) csak olvasható módban nyílik meg – pásztázás, nagyítás, kijelölés, keresés, linkek, előadás követése, módosítás nélkül.

Helyben a **projects/.settings.json** tartalmazza az alkalmazás beállításait, a fiókokat és a bcrypt-jelszóhasheket. A beállításfájlokat és a munkalapokat a mellékletlista kihagyja. A munkalap saját letöltési gombja **.thnode** fájlt ad.

A fájldoboz alján a csomagikonra duplán kattintva lehet letölteni a fájlt. Új fájloknál a név alapból rejtett. A tulajdonságpanel **Megjelenés** részében kapcsolható be, a **Fájlnév** mezőben pedig a kiterjesztés előtti rész szerkeszthető. A jóváhagyott törlés a projekt **.trash/** mappájába helyezi a fájlt az eredeti projektbeli alkönyvtárral együtt. A törölt projektek a projektmappa gyökerének **.trash/** mappájába kerülnek; az adminisztrátor a **Beállítások** oldal **Törölt projektek** részében visszaállíthatja vagy véglegesen törölheti őket.

A markdown mindenhol a GitHub-nézettel jelenik meg (a GitHub motorja, cmark-gfm): a .md fájldobozban, a lap leírásában (a megtekintőben a vászon alatt; a szerkesztő Munkalap paneljén formázva, kattintásra a helyén szerkeszthető), a Logban és a buboréksúgókban; a dobozok megjegyzése és a csevegés sima szöveg. A doboz szövege a vásznon is ugyanazzal a motorral (cmark-gfm) készül, a vászon SVG-soraihoz igazítva: címsor, lista, idézet, kód, félkövér, dőlt, áthúzás, link; a feladatlista ☐ / ☑ jellel, a táblázat sorai egyszerű szövegsorként (`│` választja el a cellákat). A szerkesztő a blokkokat a szervertől kéri; a böngészőben nincs külön markdown-elemző. A vásznon a formázott megjelenítés a szöveg **első 10 000 karakterét** dolgozza fel (a szerkesztőben, a megtekintőben, az előnézetben és a letöltött SVG-ben is); a többi tárolódik, de nem rajzolódik ki. Szerkesztéskor és a „Markdown forrásnézetben” kapcsolóval a teljes szöveg látszik (a dobozba nem férő rész görgethető, illetve buboréksúgóban látszik).

A **.md** fájldoboz a szerkesztőben és a megtekintőben **GitHub-nézetben** jelenik meg (a GitHub saját motorja, a cmark-gfm, a GFM-kiterjesztésekkel: táblázat, áthúzás, feladatlista, automatikus link, lábjegyzet; a sima sortörés szóköz, mint a GitHubon; nyers HTML nem kerül át). Az ismert nyelvű kódblokk (json, css, js, swift, html, md) a saját kódszínezővel színeződik. A letöltött SVG, a munkalap előnézete és a főoldali kártya ugyanezt a nézetet tiszta SVG-ként rajzolja (`StaticBoxes.swift githubMarkdownSVG`); füzetlap papíron egyelőre a korábbi, vonalazáshoz igazított formázás marad.

A dobozoknak **neve** is lehet (a doboz fölött, mint a fájlnév; Shift + dupla kattintás). A **.json** (kétirányú) és a **.swift** (csak olvasás: structok, tulajdonságok, számított tagok és függvények a függőségeikkel) fájl dobozából **doboz-konténer** hozható létre (jobb kattintás → Doboz-konténer létrehozása), és fordítva, bármely konténerből .json fájl menthető: a kettő kétirányúan össze van kötve. A doboz neve a kulcs, a szövege az érték; az objektum `{}`, a tömb `[]` konténer. A szinkron jóváhagyáskor fut (a kódszerkesztő elhagyásakor, illetve egy doboz szerkesztésének végén), gépelés közben nem. A változatlan elemekre kötött vonalak és a kézzel állított színek megmaradnak; a típusszavak (Int, String, Bool …) és a JSON-számok, logikai értékek típusa színt ad; az elrendezés a konténer átméretezésével formázható. Részletek: [node-types.md](server/docs/node-types.md), „Név” és „Struktúra-konténer”.

A mentés atomi fájlcserét és revízióellenőrzést használ. Egy adatkönyvtárhoz egy futó szerverpéldány tartozik.

### Főoldali előnézeti képek

A főoldal projektkártyáinak háttere fix 320 × 180 képpontos, már elmosott **.webp** kép (`Sources/ThinkCore/PreviewRaster.swift`). Forrása a munkalap előnézete, vagy a szerkesztőben beállított előnézeti kép (PNG, JPG, GIF, WebP, SVG). A szerver az `rsvg-convert` (librsvg) és a `cwebp` (libwebp) programmal készíti el: a forrást 8 képpont túlnyúlással rajzolja és mossa el, majd a közepéből kivágja a 320 × 180-at (egyetlen statikus képkocka, átlátszóság nélkül). A kép a lap mellé kerül `.<lap>.preview.webp` és `.<lap>.preview-dark.webp` néven, és mindig felülírja az előzőt (a lap átnevezésekor a gyorsítótár-fájlok is az új nevet kapják). Ha a lap változott, egyszer még a meglévő kép megy ki, az új a háttérben készül. A két program nélkül (Fedora: `librsvg2-tools libwebp-tools`, a `deploy/install.sh` telepíti) a régi SVG-előnézet marad. Az előnézet minden dobozt tiszta SVG-ként tartalmaz (lásd lent: „Letöltött SVG és előnézet”), így a librsvg is mindent kirajzol; a dobozok képei beágyazva (képenként legfeljebb 1,5 MB, összesen 6 MB).

## Statikus prezentációk

Másold a teljes prezentációt a projektbe egy `NAME.web` mappába. Az alapértelmezett belépő az `index.html`. A prezentáció saját CSS-, JavaScript-, kép-, font- és egyéb fájljai a mappában maradnak. A prezentáció címe a lemezen lévő útvonal (`NAME.web/`), így a `web` szó mappa- és lapnévként is szabadon használható.

| Fájl a projektben | ThinkNodes-útvonal |
|---|---|
| `demoproject/prezi.web/index.html` | `/demoproject/prezi.web/` |
| `demoproject/prezi.web/css/main.css` | `/demoproject/prezi.web/css/main.css` |
| `demoproject/anyagok/masik.web/index.html` | `/demoproject/anyagok/masik.web/` |

**JavaScript csak adminisztrátori jóváhagyással:** a .web oldal saját szkriptje (`<script>`, `.js` fájl, `onclick=`-féle eseménykezelő, `eval`) csak akkor fut, ha egy adminisztrátor jóváhagyta; addig az oldal szkript nélkül látszik (a szerkesztő hídja – kép, görgetés, horgonyok – így is működik). A jóváhagyás a mappa tartalmához kötött: ha bármelyik fájlja változik, újra jóváhagyásra vár. Adminisztrátor feltöltése (ZIP, projektcsomag) eleve jóváhagyott; a funkció bevezetésekor meglévő szkriptes oldalak egyszer automatikusan jóváhagyódtak. Jóváhagyva is csak a .web mappa saját szkriptjei futnak, a `../` hivatkozással elért projektfájlok nem. A szkriptes oldal dobozán a link neve előtt `</>` ikon áll: narancs, ha jóváhagyásra vár, a szöveg színével, ha jóváhagyott. Jóváhagyni a doboz eszközei közül (**JavaScript** gomb) vagy az adminoldal **Szkriptes weboldalak** paneljéről lehet (ott a szkriptfájlok forrása is megnyitható); a várakozó oldalak száma az Admin gomb jelvényén is látszik. A jóváhagyások az adatkönyvtár gyökerében, a `.web-approvals.json` fájlban vannak.

A szerkesztő vásznának helyi menüjében a **Prezentáció beszúrása** parancs hozzáadja a dobozt. A doboz dupla kattintásra vagy a **Megnyitás** gombbal (íves nyíl) új fülön nyitja meg a prezentációt. A .web dobozon nincs külön linktörlés (✕) és előnézet-kapcsoló: a **Törlés** (kuka) megkérdezi, hogy csak a doboz (a link) törlődjön, és a weboldal maradjon, vagy a weboldal mappája is a projekt lomtárába kerüljön (ha más lap is használja, a többi doboza törlődhet, vagy üres doboz lesz). A **Publikus** (pillangó) a gyors eszközökben a kuka mellett áll, a .web és a fájldobozon is.

**Weboldal frissítése** (feltöltés ikon a .web doboz eszközei között; aki a weboldalt kezelheti): a meglévő .web tartalma cserélhető anélkül, hogy a doboz, a link, a név, a publikus jog vagy a rá kötött vonalak elvesznének. **ZIP vagy mappa:** a weboldal teljes tartalma cserélődik (a ZIP közös gyökérmappája elhagyható), a régi változat a projekt lomtárába kerül. **Fájlok:** összefésülés – az azonos nevű fájl cserélődik (a gyökérben, vagy ha ott nincs, abban az almappában, ahol egyértelműen megvan; több találatnál hiba), az új fájl a gyökérbe kerül, a többi marad. A csere egy lépésben történik, közben az oldal nem látszik félkészen. A nyitott szerkesztőkben a weboldal élő ablaka újratöltődik, a képe újra elkészül. JavaScript: adminisztrátor frissítése jóváhagyott marad, másé jóváhagyásra vár (a tartalomhoz kötött szabály szerint).

**A .web mappa az oldaltérképen:** a fában a weboldal mappaként lenyitható – látszanak az almappái és fájljai (a neve a weboldalt nyitja új lapon, egy fájl a weboldal címén nyílik). Aki a weboldalt kezelheti, minden elem „⋯” menüjéből dolgozhat: mappán **Feltöltés ide** (az azonos nevű fájlt cseréli) és **Új mappa**, fájlon **Csere…** (a választott fájl a régi nevén kerül a helyére), továbbá **Átnevezés** és **Lomtárba**; fájlok a weboldalra vagy egy mappájára ejtve is feltölthetők. A lomtárba tett elem a projekt lomtárában az eredeti útvonalával látszik, onnan visszaállítható. Átnevezéskor a weboldal hivatkozásai nem követik a nevet. Minden változás után a nyitott szerkesztők újratöltik az oldalt, a JavaScript-jóváhagyás a fenti szabály szerint alakul.

**Előnézet:** a doboz képét minden böngésző magának készíti el (az oldalt egy rejtett ablakban megnyitja, vagy a már betöltött élő ablakból képet készít), és a saját tárában (IndexedDB) tartja – a szerverre nem tölti fel, más felhasználó képét senki nem látja; a szerver nem futtat böngészőt. Új kép készül, ha még nincs, ha a doboz mérete vagy az oldalnagyítás változott, vagy ha az oldal módosult (a .web mappa bármely fájlja, illetve a `../` hivatkozással használt közös projektfájl, pl. több oldal közös képe); újranyitáskor a tárolt kép azonnal megjelenik. Ha a képkészítéskor egy kép vagy stílusfájl átmenetileg nem tölthető le, a hiányos kép nem kerül a tárba (a böngésző később újra megpróbálja), a pillanatkép pedig ilyenkor nem mentődik. Az élő oldalak fájljai a böngésző gyorsítótárából jönnek (változás esetén frissen), és a szerver frissítése után is betöltődnek a nyitott szerkesztőben. Amíg nincs saját kép, a mappába tett `preview.png` / `screen.png` (vagy az első kép) látszik, ennek híján egy helyettesítő kártya. **Megosztott kép csak a pillanatkép** (fényképezőgép gomb a doboz menüjében): ezt látja mindenki, és ez kerül a letöltött SVG-be, az oldaltérkép vásznára és a lapkártyák bélyegképére; pillanatkép nélkül oda a mappa saját képe vagy a helyettesítő kártya kerül. Új vagy törölt pillanatkép után a lap bélyegképe néhány másodpercen belül frissül, akkor is, ha valaki éppen a lapon dolgozik.

**Élő weboldal a vásznon:** a doboz jobb kattintásos eszközei között a **Megjelenés** gombbal a dobozban maga az oldal fut. A doboz mérete a böngészőablak mérete; az **Oldalnagyítás** (25–200%) kicsinyíti vagy nagyítja az oldalt a dobozban.

- **Egy kattintás** a dobozon (vagy **Enter** a kijelölt dobozon): az oldal interaktív (kattintható, görgethető, gépelhető); az első kattintás még nem jut az oldalra. A **húzás** a dobozt mozgatja. Interaktív állapotban a doboz **keretéről** (a szélén) húzható, a sarkairól méretezhető. **Esc** vagy kattintás az oldalon kívül (üres vászon, másik doboz): azonnali kilépés; az Esc a kijelölést is feloldja. Jobb klikk az interaktív oldalon a szerkesztő helyi menüjét nyitja (nem a böngészőét).
- Egy .web doboz három állapotban lehet. **Aktív:** a kijelölt és az interaktív doboz élő ablaka fut (legfeljebb három kijelölt egyszerre). **Felfüggesztett:** a kijelölésből kikerült ablak a memóriában marad megállítva és rejtve (nem rajzolódik, processzort nem használ; a doboz a látott állapot képét mutatja) – újra kijelölve azonnal folytatja. Nincs darabszám-korlát: annyi ablak marad így, amennyi a memóriakeretbe fér (a gép memóriájából számolva, 200–800 MB; ablakonként kb. 25 MB + az oldal méretétől függő rész); a keret fölött a legrégebben használt, illetve 5 perc háttérben töltött idő után mind passzív lesz. **Passzív:** a doboz képet mutat (a látott állapotét, a pillanatképét vagy a saját előnézetét), a rá kötött vonalak a kép mellé tárolt elemhelyekhez futnak. „Animációk leállítása” mellett nincs élő ablak.
- A görgő csak az interaktív (kijelölt és aktív) élő dobozon görgeti az oldalt; minden más élő dobozon – kijelölten is – a vásznat nagyítja. Nem interaktív dobozon az oldal a saját görgetősávval görgethető.
- Csak a kijelölt és az interaktív élő ablak fut, a többi áll (animáció, videó, hang, ismétlődő és rövid időzítők szünetelnek). A kijelölt is megáll a vászon görgetése (pásztázás, nagyítás) és a dobozok mozgatása (lenyomás, húzás, klónozás, méretezés) alatt; vonalhúzás közben fut. Az élő dobozon saját görgetősáv van a jobb szélen / alul, ha az oldal nem fér ki – kijelöletlenül is (megfogva kijelöli a dobozt és görget); alvó dobozon az utolsó ismert oldalméretből, az oldal tetején.
- **Nyíl az oldal egy elemére:** új vonal húzásakor (Ctrl + húzás) a **Ctrl-t a húzás végéig nyomva tartva** (vonalvég áthúzásakor elengedéskor lenyomva) az élő doboz fölött kiemelődik a mutató alatti elem (gomb, link, mező, `id`-s vagy `data-anchor` elem), és a vonalvég ehhez kötődik; görgetéskor a vonal követi. Nagy elemen (kártya, kép, blokk – legalább 80×40 képpont) a vég az elemen belül, a mutató helyén áll (százalékosan, az elem méretéhez mérve); kis elemen (gomb, link, mező) mindig az elem közepén. Ha a Ctrl-t húzás közben felengeded, a vonalvég a doboz széléhez kötődik; a Ctrl felengedése vagy újbóli lenyomása húzás közben azonnal látszik (a vég a doboz szélére ugrik, illetve visszatér a mutatóhoz).
- **Nyíl a doboz egy pontjára:** Ctrl-lal bármely dobozon (élő dobozon, ha a mutató alatt nincs elem; raszterképes webdobozon is) a vonalvég a dobozon belüli szabad helyhez kötődik, százalékosan – a doboz mozgatásakor és méretezésekor a helyén marad. Egy dobozpár között több vonal is lehet, ha más pontra futnak. A vonal paneljén a **Leválasztás** megszünteti a kötést (elemhez és szabad ponthoz is). Tartós kötéshez adj az elemnek `id`-t vagy `data-anchor` attribútumot.
- **Nyíl egy másik vonalra:** Ctrl-lal egy vonal fölött a csomópont helye kiemelődik; elengedéskor a vonal kettéválik egy csomóponttal, és az új vonal abba fut. Húzás közben a vonal minden doboz és élő ablak fölött látszik.
- **Méret:** a .web doboz hosszú, keskeny oldalhoz tovább nyúlhat, mint a többi doboz (4096 × 4096): a hosszabb oldala legfeljebb 16 000, a területe legfeljebb 4096² (pl. 1000 × 16 000 vagy 1400 × 12 000); húzáskor a területkorlátnál az az oldal áll meg, amelyiket jobban húzod. Más linkre váltva a doboz 4096 × 4096-ra rövidül. A kép (előnézet, pillanatkép) élessége a mérethez igazodik: kis dobozon 2×-es, a legnagyobbon 1×-es.
- **Pillanatkép** (fényképezőgép gomb): az élő ablak látott állapota (aloldal, görgetés) lesz a doboz megosztott képe – ezt látja mindenki passzív állapotban, és ez kerül a letöltött SVG-be is. A **Pillanatkép törlése** (áthúzott fényképezőgép) után mindenki újra a saját előnézetét látja. A más originű webbetűk (pl. Google Fonts) a képbe ágyazva kerülnek, ha az élő oldal betöltötte őket (Safari; Chrome-ban a .web oldal szabálya ezeket élőben is tiltja).
- **Előadáskor** a követők élő ablakai a vezető aloldalát és görgetését mutatják; kényszerített követésnél a követő nem léphet interaktív állapotba.

A megtekintő **Prezentációk** gombjánál projektjogosultsággal szűkíthető az olvasók köre és beállítható a prezentáció jelszava. Minden fájlra külön érvényes a projekt, az útvonalon lévő mappák és a prezentáció szabálya. Egy helyi beállítás csak szűkítheti az örökölt hozzáférést.

A böngésző elkülönített környezetben futtatja a prezentációt. A prezentáció nem fér hozzá a ThinkNodes sütijeihez, böngészőtárhelyéhez és bejelentkezett munkamenetéhez, nem küldhet űrlapot, nem nyithat felugró ablakot, és csak a saját szerver lapjába ágyazható (élő weboldal a vásznon); a ThinkNodes többi oldala sehova nem ágyazható be. **A prezentáció belső oldal:** csak a saját szerver erőforrásait éri el – a mappán belüli relatív CSS-, kép-, média- és klasszikus JavaScript-fájlok betöltődnek, a külső források (például Tailwind CDN, Google Fonts) nem; ezeket a mappába kell másolni. A mappába tett webbetűk (`@font-face`) Chrome-ban nem töltődnek be (az elkülönített környezet miatt), Safariban igen. Ha a mappában nincs `index.html`, de pontosan egy HTML-fájl van (például `code.html`), az lesz a belépő. Feltöltésnél a weboldalt a tartalma alapján ismeri fel a rendszer (ZIP vagy mappa, a vásznon és az oldaltérképen is), a név végére nem kell `.web`; ha mégis ott van (`oldal.web.zip`), nem duplázódik. Egy önálló `.html` / `.htm` fájl feltöltve azonnal saját `.web` mappát kap (benne a fájl az eredeti nevén, ez a kezdőlap), a vásznon webdoboz lesz; a hivatkozott képeit a Weboldal frissítése (fájlok) teszi mellé. A védett prezentációk relatív erőforrásai a megnyitáskor kapott, munkamenethez kötött ideiglenes útvonalon töltődnek be. HTTPS-en ehhez egy prezentációra korlátozott biztonságos süti is szükséges, HTTP-n (`--http`) az útvonal önmagában elég. A modulbetöltés és a ThinkNodes felé irányuló, programból indított hálózati kérések nem támogatottak; a prezentáción kívülre mutató relatív hivatkozások (`../`) 404-et adnak.

## Szerepkörök és meghívás

- Fiók-szerepkört (vendég, szerkesztő, adminisztrátor) csak adminisztrátor adhat, az `/admin` oldalon.
- Projektbe szerkesztőt csak a projekt létrehozója és az adminisztrátor hívhat meg és távolíthat el (az oldaltérkép Projekt beállításaiban: „Szerkesztők kezelése”; sima űrlapokkal, JavaScript nélkül is, a panel a művelet után nyitva marad); a meghívott szerkesztő nem.
- A Projekt beállítások gombjai (láthatóság, jelszó, zárolás, elrejtés, rögzítés), a Szerkesztők kezelése, az admin oldal és a Fiókom űrlapjai JavaScript nélkül is működnek (a szerver visszairányít); szkripttel újratöltés nélkül mennek, és csak az érintett rész frissül (`Public/inplace-forms.js`).
- A rejtett projektet a főoldalon az admin és a létrehozója is látja („Rejtett” jelvénnyel), a projekt többi tagja nem. Meghívni csak szerkesztő szerepkörű fiókot lehet, a meghívás a fiók szerepkörét nem változtatja.
- Felhasználónév: ékezet nélküli kis- és nagybetű, szám, kötőjel; új név legfeljebb 12 karakter, kis- és nagybetűtől függetlenül egyedi (a bejelentkezés sem különbözteti meg őket).
- **Fiókom** (`/account`, a fejlécben az avatar és a név): a felhasználó maga állítja az avatarját, a színét és a jelszavát (a jelenlegi jelszóval; Google-fiókhoz kötött fióknál elhagyható). A szerepkört, a nevet és a Google-fiókot az admin kezeli.
- A projekt a főoldalon elöl rögzíthető (kártyamenü vagy Projekt beállítások; közös, mindenkinek ugyanaz a sorrend); a projekt bármely tagja és az admin rögzítheti.
- Adminisztrátori jelzések (`AdminMessage`, `WorksheetStore.adminMessages()`): az adminokra váró teendők közös listája. A fejléc Admin gombján jelvény mutatja az összesített darabszámot, az adminoldal „Teendők” panelje a tételeket. Most egy fajtája van (függő hozzáférés-kérelmek); új fajtához új `Kind` és egy új ág kell az `adminMessages()` függvényben.

## Log (hibakövető és üzenőfal)

Minden projektnek saját Logja van (`/<projekt>/?log`, az oldaltérkép Log szekciója): hibák, figyelmeztetések, ötletek, kérdések, megjegyzések és feladatok, egy közös hozzászólás-folyammal, reakciókkal, állapotokkal (nyitott → elvégezve → jóváhagyva, inaktív, újranyitható), automatikus változásnaplóval (csak a végleges változások, a ticket elhagyásakor összevonva), címzettekkel (felhasználók és projektenkénti csoportok), határidővel, felelőssel, lomtárral. A szöveg markdown: GitHub-nézetben jelenik meg (táblázat, áthúzás, feladatlista, színezett kódblokk; a sortörés új sor), szerkesztéskor színezett, egyenközű forrásnézetben. A szövegben `#címke`, `#12` (ticket), `@név`, `@/lap#doboz` és `@/lap@x,y` jelölés használható; a dobozok is kaphatnak címkét (gyors eszközök: Címkék, Log-hivatkozás másolása). A fejléc, a projektkártyák és a szerkesztő élő számlálója mutatja, hány bejegyzés új, és ebből hány szól a felhasználónak; a főoldal ezt a felhasználó postafiókjából kapja. Széles képernyőn a lista és a kiválasztott ticket egymás mellett, mobilon külön oldalon látszik; a lista alsó, összecsukható szekciójában a lezárt (jóváhagyott, inaktív) ticketek és az olvasott megjegyzések állnak. A csevegőből meglévő üzenetek küldhetők a Logba (új ticketként vagy hozzászólásként). Az adatok a projekt mappájában, a `.log/` alatt vannak, és a projektcsomag (ZIP) is viszi őket.

## Közös szerkesztés

A jelenlévők névsora a szerkesztőben a vászon jobb alsó sarkában (a projekt máshol – másik lapon, oldaltérképen, Chat oldalon – lévő jelenlévői szürkén; szűk helyen csak az avatarok látszanak, a sor nem görget), az oldaltérképen a Felhasználók között látszik (a saját név egyikben sem). A gomb fölé állva kis ablak mutatja, hol van a felhasználó (melyik lapon, szerkeszti vagy nézi, az oldaltérkép melyik mappájában vagy a Chat oldalon); a szürke gomb azt jelzi, hogy a lapja nincs előtérben (másik ablak vagy fül az aktív). A kurzormegosztás (nyíl, avatar és név) alapból be van kapcsolva; kikapcsolni a vászon egérgombjával lehet, a böngésző megjegyzi. Előadáskor, ha az előadó lapot vált (fejléc-léptető vagy link), a követők vele lépnek, és az előadás az új lapon folytatódik. A kijelölés a szerkesztő böngészőfülhöz tartozik. Másik szerkesztő közben kábelt köthet a dobozhoz és le is választhat róla kábelt. Üres területre kattintás, az Escape vagy másik elem kiválasztása elengedi a kijelölést. Lapváltáskor és a fül bezárásakor is felszabadul a doboz. Ha a böngésző kapcsolata megszakad (összeomlás, hálózat), és nem csatlakozik újra, a résztvevő kb. 10–20 másodperc múlva kiesik, a doboza felszabadul; egyébként 45 másodperc csend után. Akit legalább egy perce fog egy dobozt, és azóta nem csinált semmit a lapon (nem mozdult az egere, nem gépelt, nem görgetett), annak a dobozát más egyszerű kijelöléssel átveheti; a régi gazda értesítést kap, és a szerkesztése lezárul.

A vászon módosításai automatikusan szinkronizálódnak. Húzáskor a saját doboz folyamatosan követi az egeret. A többi résztvevő egy WebSocket-kapcsolaton, alapból 100 milliszekundumonként (`--rate:MS`) kap pozíciót, a két üzenet között a doboz lineáris interpolációval, képkockánként mozog. Az elengedés egy munkalapírást indít, az Escape megszakítja a húzást. A végleges hely WebSocket nélkül is megjelenik a többi résztvevőnél.

Az első szerkesztő csatlakozásakor a szerver visszaállítási pontot készít a munkalapról. A később csatlakozó szerkesztők ugyanezt használják. A **Mentés** és a **Ctrl+S** az aktuális közös állapotot rögzíti új visszaállítási pontként. A **Resign** megerősítés után ebből állítja vissza a vásznat minden résztvevőnél, az aktuális megosztási jogosultságokkal. A munkamenet az utolsó szerkesztő kilépéséig vagy kapcsolatának lejártáig tart. A következő munkamenet a lemezen lévő aktuális munkalapról indul.

## Dobozlinkek és allapok

A doboz **Link** mezőjében a relatív út kiindulópontja a munkalap mappája. A link a `/open?path=<útvonal>` címen át nyílik: ha az útvonal mappa, a mappa címére (`/main/labor/jegyzet/`), ha lap, a lap címére (`/main/labor/?page=jegyzet`) visz. A belső lapot láncszem, a webcímet földgömb jelöli a doboz jobb alsó sarkában. A hivatkozás ugyanabban a böngészőfülben nyílik meg.

| Link a `/main/labor` munkalapon | Cél (útvonal) |
|---|---|
| `jegyzet` vagy `./jegyzet` | `/main/labor/jegyzet` |
| `..` vagy `/..` | `/main` |
| `../tervek` | `/main/tervek` |
| `/archiv/otletek` | `/archiv/otletek` |
| `https://example.com/` | A megadott weboldal |

Az **Új munkalap** a megtekintőből és a vászon helyi menüjéből is elérhető. Az új lap örökli a szülő megjelenését és a projekt hozzáférési szabályait. Megtekintéskor az allapok a vászon alatti **További munkalapok** részben jelennek meg. A cím melletti nyíl a szülőlapra visz.

## Vászon és útmutató

A főoldali **Útmutató** az eszközöket, a gyorsbillentyűket és az egérgesztusokat példákkal mutatja be. Az oldaltérképen a lapkártya helyi menüje a mentett munkalapot rács nélküli SVG-ként, .thnode fájlként vagy szövegként tölti le.

### YouTube-videó a vásznon

A vágólapról beillesztett YouTube-link (vagy egy doboz YouTube-linkje) a dobozon a videó bélyegképét és egy lejátszás gombot mutat; kattintásra a dobozban a YouTube beágyazott lejátszója indul (`youtube-nocookie.com`). Egyszerre csak egy videó szól: egy másik indítása az előzőt leállítja. A bélyegkép a lap mappájában tárolódik (`.youtube/`), csak először, és átméretezéskor csak akkor töltődik le újra, ha nagyobb felbontás kell. Részletek: [server/docs/node-types.md](server/docs/node-types.md) „YouTube-videó”.

### Letöltött SVG és előnézet

A letöltött `.svg`, a munkalap előnézete és a főoldali kártya képe ugyanaz a rajz, és a szerkesztő hű másolata: minden doboz tiszta SVG (`<text>`, `<rect>`, `<image>`), beágyazott HTML (`foreignObject`) és stíluslap nélkül (`server/Sources/ThinkRender/StaticBoxes.swift`). A táblázat és a CSV a szerkesztő oszlopszélességeivel, rácsával és cellastílusaival, „…”-os rövidítéssel, csak a dobozba eső (a mentett görgetés szerinti) sorokkal; a szöveg- és kódfájl a szerkesztő betűjével és kódszíneivel; a grafikon a `chart.js` szerveroldali párjával rajzolódik. A YouTube-videóra mutató linkes doboz bélyegképpel és lejátszás jellel kerül bele, és a videóra linkel. A laplinkes előnézet-doboz a céllap bélyegképét kapja: a doboz arányára vágva (az arány kb. 9%-os sávokra kerekítve), a hosszabb oldala 512 képpont, WebP 75% (`.<lap>.preview[-dark].thumb-<sz>x<m>.webp` a céllap mellett; csak a céllap változásakor készül újra, kérésenként legfeljebb 8). Az előnézetbe csak azonos projektbeli vagy nyilvános céllap képe kerül, a letöltött SVG-be minden, amit a letöltő olvashat. A hangdoboz a hang hosszát is mutatja („0:00 / 1:23”; a szerver a fájl fejlécéből olvassa: WAV, MP3, Ogg, FLAC, M4A, AAC). A letöltés önálló: a képek, ikonok és letölthető fájlok beágyazva. A betűszélességek a Macen használt rendszerbetűre (SF Pro) mérve; más rendszeren a rövidítés helye kicsit eltérhet. A megtekintő oldal a HTML-es dobozokat kapja. Részletek: [server/docs/node-types.md](server/docs/node-types.md) „Önálló SVG”.

A szerkesztő bal alsó eszköztárán az **Animációk leállítása** minden folyamatos animációt megállít a vásznon (minimális terhelés), a **Díszítő háttér kikapcsolása** a téma díszítő háttereit (Liquid Glass fényei, a téma ismétlődő textúrái) rejti el. Mindkettőt a saját böngésző menti, a munkalapot nem érinti. A szerkesztőben a doboz- és vonalanimációk CSS-ből futnak, 20 lépés/mp-re korlátozva; a letölthető SVG önállóan működik, és ugyanezeket SMIL-lel tartalmazza (az időzítés nem kulcskocka-pontos, a látvány egyezik). Mérések és háttér: [PERF.md](PERF.md) „Üresjárat”.

Az útmutató oldal a [server/Public/utmutato.html](server/Public/utmutato.html). Gyorsbillentyű vagy gesztus változásakor ezt kell frissíteni, a [központi táblázattal](server/docs/hotkeys.json) együtt. A példaábrák forrása a [HTML-sablon](server/docs/guide.template.html), az oldal elrendezése a [stíluslapon](server/Public/guide.css) található.

A `Patches/` két apró javítást tartalmaz a `swift-nio` és az `async-http-client` csomaghoz. A `deploy/build.sh` csak macOS-en, 15-nél régebbi SDK esetén teszi rá őket a letöltött csomagokra (Swift 6.0.3 + macOS 14 SDK).

A munkalapok a rövid kulcsú, 2-es verziójú JSON-formátumban készülnek. A **projects/** mappa tartalma helyi adatként a Git-követésen kívül marad.
