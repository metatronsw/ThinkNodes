# Változások

## 2026-11-29 – Naprakész szerver: mindig a legújabb Swift és csomagok a Fedorán

- A `daemon.sh` minden frissítéskor lefuttatja az `install.sh`-t is: a ThinkNodes-hoz kellő Fedora-csomagok a legújabb verzióra frissülnek, és a swift.org legújabb Swift-kiadása települ (`server/deploy/swift.env`: `SWIFT_LINUX=latest`; rögzített verzió továbbra is megadható). Ha az új Swift nem használható, a korábbi marad.
- A Swift toolchain hiányzó rendszerkönyvtárai maguktól települnek (Fedora 45: `libxml2_2.13`).
- A szerveren a Swift-csomagok (Vapor és társai) fordításkor a legújabb kompatibilis verzióra frissülnek; ha így nem fordul, a legutóbbi működő verziókkal készül el. Új kapcsoló: `build.sh --pinned` (a gitben rögzített verziók).
- A fejlesztőgépen (macOS) minden a régi: rögzített Swift és csomagverziók.
- A `daemon.sh` végén kiírt frissítési parancs tartalmazza a `--dir:` kapcsolót.

## 2026-11-29 – Gyorsabb SVG-letöltés; kísérleti rajzolási kapcsolók (render-v2 ág)

- A munkalap **SVG-letöltése** nagy, sok képet tartalmazó lapon sokszor gyorsabb (1000 dobozos próbalap 16 képpel: 18 mp helyett 3 mp).
- Új végpont: `/api/box-svg/<lap>?id=<doboz>` – egy doboz önálló rajza (SVG) a doboz területén, a lap olvasási jogával.
- Kísérleti kapcsolók a szerkesztő címében (`/edit/<lap>?tnPerf=<JSON>`, leírás: `server/docs/PERF.md`): `"renderer":"dom"` – az új rajzoló (dobozonként külön elem; nagy lapon sokkal gyorsabb pásztázás, nagyítás, húzás); `"contentRest":"img"` – a táblázat-, szöveg- és kódfájl-dobozok, grafikonok nyugalomban a szerver képét mutatják; `"overlay":"svg"` – az egérmutatók és a kijelölő téglalap a régi módon. Alapból minden a megszokott módon működik.
- A vonalon futó pötty animációja a szerkesztőben más technikával készül (a látvány ugyanaz, a gép terhelése kisebb).

## 2026-11-29 – A lap oldala statikus előnézettel (render-v2 ág)

- A lap oldala (`/mappa/Lapnev`) a vászon helyén átmenetileg a szerver **statikus előnézetét** mutatja képként; a kép a lap mentésekor magától frissül. Nincs rajta jelenlét, lézer, csevegés, buborék, hanglejátszó és kattintható doboz. A kártyák, a letöltések, a **Mappa** gomb, a teljes képernyő és a lap helyi menüje megmaradt; dupla kattintás a képen a szerkesztőt nyitja.
- A régi, élő megtekintő a `?viewer=live` címparaméterrel továbbra is elérhető.
- Az előnézet `drawing=1` paraméterrel (`/api/preview/<lap>?drawing=1`) mindig a lap rajzát adja, akkor is, ha a lapnak beállított előnézeti képe van.
- A szerkesztő teljesítmény-kapcsolói címből is megadhatók: `/edit/<lap>?tnPerf=<JSON>` (felülírja a `localStorage.tnPerf` értékeit; `server/docs/PERF.md`).

## 2026-11-29 – Több munkalap egy mappában, főlap

- Egy mappában több munkalap is lehet: a `Lapnev.thnode` címe `/mappa/Lapnev`. A lap címe állandó, a főlapé is (`/mappa/Lapnev`); a mappa címe (`/mappa`) a főlapra irányít. A megtekintő **Új munkalap** kártyája és a szerkesztő **Új munkalap** parancsa az aktuális mappába tesz új lapot; almappát az **Új mappa** kártya hoz létre.
- A mappa címe a **főlapot** nyitja meg: a megtekintőben a kártya vagy a vászon helyi menüjének **Főlap beállítása** parancsával jelölhető ki (a projekt beállításában tárolódik); ennek hiányában a mappa legrégebbi, nem rejtett lapja.
- Minden lap, a főlap is átnevezhető, a mappa neve nem változik; a projekt nevét a **Projekt átnevezése** változtatja (a projekt főlapján a **Lap átnevezése** a lapot nevezi át). A lap törlése csak a lapot teszi lomtárba (mentett állapotaival, csevegésével együtt), a mappát nem.
- A lapkártyák (mappalista, További munkalapok) **Törlés** parancsa csak a lapot teszi lomtárba; a projektet a főoldali kártya vagy a projekt főlapjának saját menüje törli. A megtekintő fel nyila a szülőmappába visz.
- A **Szerkesztés zárolása** laponként szól; a projektkártyán és a projekt főlapján az egész projektet zárolja.
- A mappába tett fájl nem kerül magától dobozként a vászonra. A fájldoboz törlésekor alapból csak a doboz törlődik, a fájl a mappában marad; a lomtárba tétel külön választás.
- A mentett állapotok és a csevegés laponként tárolódnak (`.version/<lap>/`, `.<lap>.chat.jsonl`). A régi projektekhez nincs átállítás.
- A relatív laplink a lap mappájához viszonyul.
- A ZIP-csomag egy mappa minden lapját és a főlap-jelölést is viszi.
- **Közvetlen fájlcím:** a mappa fájlja a `/projekt/mappa/fajlnev` címen akkor is elérhető, ha egyik lap vásznán sincs. Joga annak van, aki a projektet olvashatja (publikus projektben bárkinek; a külön publikussá tett fájl belépés nélkül is). A kép, hang, videó, PDF és szövegfájl a böngészőben nyílik meg (a HTML is szövegként), a többi letöltésként jön; `?download`: mindig letöltés.
- **Mappalista:** a lap nélküli mappa címe a mappa tartalmát mutatja (lapok, almappák, prezentációk, fájlok mérettel és dátummal); lapos mappánál a `?list` cím, a megtekintőben a **Mappa** gomb nyitja meg.
- A mappalistában a szerkesztő fájlt tölthet fel (**Feltöltés** gomb vagy ráhúzás; 12 MiB fölött streamelve, legfeljebb 4 GiB), a fájl helyi menüjéből átnevezheti (a rá hivatkozó dobozok követik), publikussá teheti és lomtárba teheti; az almappa átnevezhető és lomtárba tehető. A lapkártya helyi menüjében a **Fájlok a vászonra** a mappa azon fájljait teszi dobozként a lapra, amelyek még nincsenek rajta.
- A lap nélküli projekt (csak fájlok, almappák) mappakártyaként jelenik meg a főoldalon, és a mappalistát nyitja. A megtekintőben az almappa kártyájának helyi menüjében **Mappa átnevezése** és **Mappa lomtárba**.
- Mappa vagy projekt átnevezésekor a projekt lapjain a rá mutató laplinkek (relatív és abszolút) az új helyre mutatnak.
- A ZIP-csomag a lap nélküli almappákat (csak fájlok) is viszi.

## 2026-11-29 – Markdown: egységes GitHub-motor

- A markdown mindenhol a GitHub motorjával (cmark-gfm) jelenik meg; a régi, egyszerű formázó megszűnt. A doboz szövege a vásznon is ezzel készül: áthúzás, feladatlista (☐ / ☑), a táblázat sorai egyszerű szövegsorként.
- A lap leírása a megtekintőben GitHub-nézetben jelenik meg; a szerkesztő Munkalap paneljén formázva látszik, kattintásra a helyén szerkeszthető (színezett forrásnézet), kilépéskor újra formázott.
- A dobozok megjegyzése (fájl-, előnézetes, grafikondoboz) sima szöveg, nem markdown; a csevegés is sima szöveg.
- A buboréksúgó és a megtekintő dobozjegyzete GitHub-nézetben; több egymás utáni üres sor egyként látszik (mint a GitHubon).

## 2026-11-29 – NeonGlow törölve, Blueprint csak esti

- A **NeonGlow** téma megszűnt; az ezt használó munkalapok az alaptémával nyílnak meg.
- A **Blueprint** egymódú lett: mindig az esti (sötét tervrajz) színekkel jelenik meg, nappali módban is, a letöltött SVG-ben is.
- Egymódú témánál (Blueprint, NCurses) a szerkesztő felülete (fejléc, panelek, gombok) is a téma módját követi, nem az oldal világos / sötét beállítását.

## 2026-11-28 – NCurses: Modern paletta

- Az NCurses téma új, ötödik palettája a **Modern**: mai terminálszínek a régi CGA-színek helyett (éjkék asztal és panel, narancs keret, menta kiemelés, kék kurzorsáv, levendula, türkiz, korall, mustár). A tulajdonságpanel Megjelenés csoportjában választható.

## 2026-11-28 – Log használati útmutató, README: frissítés a gitből

- **Log útmutató** (`server/Public/log-utmutato.html`): tömör, magyar nyelvű használati útmutató (bejegyzés írása, jelölések, állapotok és gombok, a lista, hozzászólás és reakció, csevegésből a Logba, jogok); a Log oldal fejlécének „Súgó” gombja nyitja új lapon. A meglévő Útmutató stílusát használja (`guide.css`), sötét és mobil nézetben is; valódi Chrome-ban megnézve.
- **README:** „Frissítés a gitből” rész: melyik szkript húz a gitből (`daemon.sh`, `update.sh`, `run.sh --update`; a `build.sh` nem), az `update.sh` viselkedése helyi változásnál, és az élesítés parancsa a Fedora-szerveren.

## 2026-11-28 – Fordítási figyelmeztetések (Swift 6.3, Fedora)

- A Fedorán (Swift 6.3.3) jelzett öt figyelmeztetés megszűnt, a macOS-es 6.0.3-mal is figyelmeztetés nélkül fordul: `String(cString:)` helyett hossz / lezáró nulla szerinti dekódolás (`Rendering.swift` `number`, `LinkPreview.swift`), `let displayedRadius`, a `changeCurrentDirectoryPath` eredménye kifejezetten eldobva (`Launch.swift`), a `chatResponse` fájlszintű függvény (`Server.swift`; helyi `@Sendable` függvényként a generikus típus elfogása figyelmeztetett). A működés nem változott; 187 Swift-teszt sikeres (az időzítésfüggő `idleHoldsCanBeTakenAndDisconnectedPeersLeave` egyszer bukott, újrafuttatva átment). Fedorán nincs újra lefordítva.

## 2026-11-28

- A Log listájában a bejegyzés kivonata markdown-jelek nélküli sima szöveg, legfeljebb két sorban.
- A Log bejegyzései és hozzászólásai GitHub-nézetben jelennek meg (táblázat, áthúzás, feladatlista, színezett kódblokk; a sortörés új sor), a szövegmezők helyén színezett, egyenközű markdown-szerkesztő van.
- A letöltött SVG, a munkalap előnézete és a főoldali kártya a .md fájldobozt is GitHub-nézetben rajzolja (táblázat, feladatlista, idézet, színezett kódblokk, lábjegyzet), a szerkesztővel egyezően.
- A .md fájldoboz GitHub-nézetben jelenik meg a szerkesztőben és a megtekintőben: táblázat, áthúzás, feladatlista, automatikus link, lábjegyzet, színezett kódblokkok, GitHub-szerű stílus. A sima sortörés a GitHubhoz hasonlóan szóköz (új sorhoz üres sor vagy két szóköz a sor végén kell).
- A doboz szövegének formázott megjelenítése 6000 helyett az első 10 000 karaktert dolgozza fel; a korlátot a README jelzi.
- Új kapcsoló a „Rács és megjelenítés” csoportban: „Markdown forrásnézetben”. Bekapcsolva a saját szerkesztődben a dobozok szövege és a .md fájlok színezett, egyenközű nyers szövegként látszanak; a beállítás a fiókodhoz mentődik. A megtekintő, az előnézet és a letöltött SVG mindig formázott marad.
- A doboz szövege és a .md fájl szerkesztéskor forrásnézetben látszik: egyenközű betű, egyforma méret, balra zárva, a markdown-jelek és a kiemelt részek színezve (az ismert nyelvű kódblokk a nyelv színeivel).
- Húzás közben a konténerrel együtt mozgatott vonalak a dobozok fölött maradnak (eddig alájuk kerültek).
- CSV közös görgetése: aki a CSV-t szerkesztés közben görgeti, annál a többiek – a megtekintőben is – ugyanazt a sort látják.
- Sötét módban a jelenlévők sötét színű neve is olvasható (világosabb árnyalatban).
- A szerver újraindításkor nem vár a nyitott kapcsolatokra, gyorsabban leáll.
