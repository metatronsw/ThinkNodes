# A `ThinkCore` modul bontása – terv

Állapot: **terv, jóváhagyásra vár** (2026-12-10). Kód nem változott. A cél a fordítási idő csökkentése; a viselkedés
egyik lépésben sem változhat.

## 1. Miért

- Release-ben a Swift egy modult egy menetben (WMO) fordít, gyakorlatilag egy magon. Egy sor változása az egész
  modult újrafordítja, és utána mindent, ami ráépül.
- A `ThinkCore` minden változása a `ThinkNodes` modult is újrafordítja. A TODO mérése szerint (fejlesztőgép, release):
  `ThinkRender` 100 mp, `ThinkCore` 106 mp, `ThinkNodes` 172 mp, egymás után.
- A `ThinkCore` 10 546 sor, ebből a `Model.swift` 4 946 sor.

## 2. Mi van most a `Model.swift`-ben

| Sorok | Tartalom |
|---|---|
| 1–375 | Kis adattípusok: `UserPreferences`, `SiteSettings`, `GoogleAccess`, `AdminMessage`, `AccessRequest`, `Role`, `User`, `DocumentPolicy`, `BrowseListing`, `PageSettings`, `DocumentAccess`, `DocumentAction`, és a névellenőrző függvények |
| 376–4607 | **`WorksheetStore`: egyetlen osztály, kb. 4 200 sor** |
| 4608–4870 | `WorksheetStore` kiterjesztés |
| 4871–4946 | `ProjectMemo` (kérések közötti gyorsítótár) és egy további kiterjesztés |

A `WorksheetStore` osztályon belüli jelölt szakaszok: olvasási menet (433), egyszeri névátállítás (1048), a projekt saját
képe (1669), .web doboz pillanatképe (1925), .web képek beágyazása (2263), mentett állapotok (4011), adminisztrátori
jelzések (4272), hozzáférés-kérés Google-fiókkal (4298), memóriabeli gyorsítótár (4502).

A modul többi fájlja már külön áll: `ProjectPackage.swift` (1 246), `WebPresentation.swift` (778), `FolderFiles.swift`
(753), `ServerRaster.swift` (625), `WebUpdate.swift` (392), `WebScripts.swift` (307), `Chat.swift` (265) és kisebbek.

## 3. A fő akadály

A `WorksheetStore` egyetlen osztály, közös zárral (`lock`) és közös privát állapottal. Egy osztály nem osztható szét
több modul között: a kiterjesztés másik modulból nem éri el a privát tagokat. Ezért **a `Model.swift` fájlokra bontása
önmagában nem gyorsítja a release-fordítást** (ugyanaz a modul, ugyanaz az egy menet), csak a debug-fordítás
(fájlonkénti) és az olvashatóság javul.

Valódi nyereség csak attól várható, ha kód **másik modulba** kerül, és a `ThinkCore` kisebb lesz.

## 4. Lehetőségek

### A) Csak fájlokra bontás (kicsi kockázat, kicsi nyereség)

A `WorksheetStore` szakaszai külön fájlba, `extension WorksheetStore` formában; a privát tagok `fileprivate` helyett
modulon belüli (`internal`) láthatóságot kapnak.

- Nyereség: a debug-fordítás csak az érintett fájlt fordítja; a release nem gyorsul.
- Kockázat: a privát tagok láthatósága tágul (a modulon belül).
- Munka: kb. fél nap, gépies.

### B) Az adattípusok külön modulba: `ThinkModel` (közepes kockázat, közepes nyereség)

Az 1–375. sor típusai és a névellenőrzők új, kicsi modulba kerülnek, a `ThinkCore` alá. Ide tehetők még azok a
fájlok, amelyek a `WorksheetStore`-t nem használják (ezt fájlonként ellenőrizni kell): `WebFonts.swift`,
`WebDependencies.swift`, `SystemAlerts.swift`, `Version.swift`, esetleg `WorksheetFile.swift`.

- Nyereség: ezek változása nem fordítja újra a tárolót; a `ThinkCore` valamivel kisebb. A típusok ritkán változnak,
  ezért a mindennapi nyereség szerény.
- Kockázat: a `package` láthatóság miatt a hívók nem változnak, csak az `import` sorok.
- Munka: kb. 1 nap.

### C) Önálló alrendszerek külön modulba a tároló **fölé** (nagyobb munka, a legnagyobb nyereség)

Azok a részek, amelyek a tárolót csak használják, de a tároló nem használja őket, a `ThinkCore` fölé, saját modulba
kerülhetnek, a `ThinkNodes` mellé:

| Jelölt | Mérete | Feltétel |
|---|---|---|
| Projektcsomag (`ProjectPackage.swift`) | 1 246 sor | a tároló ne hívja vissza; ha hívja, a hívás a `ThinkNodes`-ba kerül |
| Szerveres raszterezés (`ServerRaster.swift`, `PreviewRaster.swift`) | 841 sor | a tároló csak egy protokollon át érje el |
| Weboldal-megjelenítés és frissítés (`WebPresentation.swift`, `WebUpdate.swift`, `WebScripts.swift`) | 1 477 sor | a `.web` képek beágyazása (Model 2263–) ma a tárolóban van, ezt előbb szét kell választani |
| Oldalsablonok (`Pages.swift`, `PageUpdates.swift`) | 369 sor | a `ThinkNodes` is használja; külön `ThinkPages` modul |

- Nyereség: a `ThinkCore` akár a felére csökkenhet, és ezek a modulok **egymással párhuzamosan** fordulnak (a 32 magos
  szerveren ez számít). Egy weboldalas változás nem fordítja újra a tárolót.
- Kockázat: a visszahívásokat (a tároló hívja az alrendszert) protokollal vagy lezárással kell megfordítani; ez
  tervezési munka, és hibalehetőség.
- Munka: alrendszerenként 1–2 nap, egyenként, tesztekkel.

### D) A `WorksheetStore` felosztása több osztályra (nagy kockázat)

Külön tároló a felhasználóknak és beállításoknak, külön a lapoknak, külön a mentett állapotoknak. A közös zár és a
közös gyorsítótár miatt ez a működést is érinti (zárolási sorrend, versenyhelyzetek).

- Nem javaslom most; csak akkor, ha a C) után is a `ThinkCore` a szűk keresztmetszet.

## 5. Javasolt sorrend

1. **Mérés** (előtte–utána összevetéshez): tiszta release-fordítás modulonként, és egy egysoros `Model.swift`-változás
   utáni újrafordítás ideje, a szerveren is.
2. **B)** – a kis adattípusok `ThinkModel` modulba. Kicsi, jól ellenőrizhető első lépés.
3. **C)** – alrendszerenként, a legfüggetlenebbel kezdve (várhatóan a projektcsomag), minden lépés után teljes
   tesztkészlet és mérés. Ha egy lépés nem hoz mérhető nyereséget, a sor megáll.
4. **A)** – a megmaradt `WorksheetStore` fájlokra bontása, ha az olvashatóság miatt kell.

Minden lépés külön commit, viselkedésváltozás nélkül; a `CHANGES.md`-be nem kerül.

## 6. Eldöntendő kérdések

- Melyik lehetőség(ek) készüljenek el (javaslat: B, majd C lépésenként)?
- A `package` láthatóság marad-e a modulhatárokon (javaslat: igen, így a hívók nem változnak)?
- Hol fusson a mérés: csak a fejlesztőgépen, vagy az éles szerveren is (ott SSH-engedély kell)?
- Az MCP modul leválasztása (külön TODO-tétel) előbb vagy utóbb legyen? Az MCP-fájlok a közös szerkesztést
  (`Collaboration`) használják, ami a `ThinkNodes`-ban van, ezért az MCP csak akkor válhat le, ha a `Collaboration`
  is külön modulba kerül, vagy az MCP egy protokollon át éri el.

## 7. Amit ez a terv nem érint

- A `ThinkRender` (100 mp) és a `ThinkNodes` (172 mp) bontása: külön tételek a TODO-ban.
- A lassan típusellenőrzött kifejezések átírása: folyamatban, külön tétel.
