# Változások

## 2026-11-29 – Munkalapfájl: index.thnode

- A mappa főlapja mostantól az **index.thnode** (régen a mappával azonos nevű `.thnode`). A szerver a meglévő lapokat indításkor egyszer átnevezi, a mentett állapotokkal, a csevegéssel és az előnézettel együtt.
- Egy mappában több lap is lehet: a `Lapnev.thnode` címe `/mappa/Lapnev`. A mappa címe az `index.thnode`-ot nyitja meg, ennek hiányában ábécérendben az első nem rejtett lapot.
- A relatív laplink a lap mappájához viszonyul.
- A ZIP-export `index.thnode`-dal készül; a régi formájú csomag továbbra is importálható.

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
