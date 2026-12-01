# Log – ThinkTrack (hibakövető és üzenőfal)

Projektenkénti napló: hibák, figyelmeztetések, ötletek, kérdések, megjegyzések és feladatok, amelyek felhasználókhoz,
csoportokhoz, munkalapokhoz és dobozokhoz kapcsolódhatnak. Fejlesztői hibakövető és üzenőfal egyben: minden ticket alatt
egyetlen közös hozzászólás-folyam van (nincs többszintű válasz), és a felület jelzi, hány bejegyzést nem látott még a
felhasználó, és ebből hány szól neki.

## Felépítés

| Rész | Hol | Mit csinál |
|---|---|---|
| `ThinkTrack` modul | `Sources/ThinkTrack/` | modell, jelölések, tárolás, jogok, olvasottság, számlálók. Csak Foundation, más rendszerbe is átvihető. |
| Illesztés a tárolóhoz | `Sources/ThinkCore/TrackAccess.swift` | a projekt mappája, a kérő jogai (`TrackRights`) és a megszólítható tagok; címkézett dobozok keresése |
| Szerver | `Sources/ThinkNodes/TrackRoutes.swift` | oldal, API, WebSocket-értesítés |
| Felület | `Public/log.js`, `Public/log-badge.js` | Log oldal; élő számláló a fejlécben, a projektkártyákon és a szerkesztőben |
| Tesztek | `Tests/ThinkTrackTests/` (csak a modul), `Tests/ThinkNodesTests/TrackRoutesTests.swift` (illesztés) | `server/test.sh track` |

A befogadó rendszer három dolgot ad a modulnak: a projekt mappáját (`TrackProject`), a kérő jogait (`TrackRights`: olvas,
ír, tulajdonos, admin) és a megszólítható tagok listáját. Minden más (adatformátum, szabályok) a modulban van.

## Ticket

- **Típus:** hiba, figyelmeztetés, ötlet, kérdés, megjegyzés, feladat.
- **Jelzők:** fontos; felülre rögzítve (közös); határidő (`ÉÉÉÉ-HH-NN`); felelős; címzettek (felhasználók és csoportok).
- **Állapot** (minden típusra ugyanígy, egyelőre megkülönböztetés nélkül): nyitott → elvégezve → jóváhagyva; inaktív;
  bármelyikből újranyitható. Jóváhagyni csak elvégzett ticketet lehet, a szerző, a projekt tulajdonosa vagy az admin.
  **Lomtár** külön (lomtárba tenni és visszaállítani a ticket szerzője és az admin tudja); végleges törlés csak lomtárból, a projekt tulajdonosa vagy az admin.
- **Cím:** legfeljebb 128 karakter, kötelező; a hosszabb régi címek betöltéskor levágódnak.
- **Hozzászólások:** egy közös folyam; a saját hozzászólás szerkeszthető és törölhető (törölni a tulajdonos és az admin is tud).
- **Reakciók** a ticketen és a hozzászólásokon: 👍 👎 ❤️ 😄 😮 😢 🎉 ❓ ❗; felhasználónként egy (az új felváltja a régit). A saját
  ticketre és hozzászólásra nem lehet reagálni. A reakció adása, cseréje és visszavonása is a változásnaplóba kerül
  (`reaction` mező, `target`: a hozzászólás).
- **Változásnapló:** minden változás (ki, mikor, mit, miről mire), a hozzászólás írása, szerkesztése és törlése is;
  automatikus, nem törölhető és nem rövidül (csak a ticket végleges törlésével szűnik meg). Külön szekció a
  hozzászólások alatt (a legutóbbi 5, a többi lenyitható).
  - Csak a végleges változás kerül bele: a mezők azonnal változnak, de a felhasználó változásai függőben vannak
    (`Ticket.pending`), amíg ki nem lép a ticketből (másik ticket, a lista, a lap bezárása: `leave` művelet). Ekkor
    mezőnként egy bejegyzéssé olvadnak (kezdeti → végső érték); ami visszaállt, kimarad (pl. elvégezve, majd
    újranyitva; megírt, majd törölt hozzászólás; lomtárba, majd vissza). (`TrackHistory`)
  - Biztonsági háló: ha más módosítja a ticketet, előbb a többiek függő változásai véglegesednek; 10 perc után maguktól
    is (olvasáskor már véglegesként látszanak).
- **Személyes:** újra olvasatlanná tétel, „Mind olvasott”. (Az elrejtés megszűnt; a régi olvasottság-fájlok `hidden`
  mezője olvasáskor kimarad.)

### Jelölések a szövegben (Markdown, nyers HTML nélkül)

Megjelenítés: GitHub-nézet (2026-11-28; `Rendering.swift githubMarkdownHTML`, kötegben a `POST /api/text/github` adja,
`breaks: true`): táblázat, áthúzás, feladatlista, automatikus link, lábjegyzet, színezett kódblokk, GitHub-szerű stílus
(app.css `.md-github`); a GitHub hozzászólásaihoz hasonlóan a sima sortörés új sor. Amíg a HTML nem érkezik meg (vagy ha
a kérés nem sikerül), a böngésző CommonMark-elemzője rajzol. Szerkesztés (új bejegyzés, leírás, hozzászólás): markdown
forrásszerkesztő (`Public/source-editor.js`) – egyetlen réteg, egyenközű betű, a jelek színezve, saját visszavonással.
A lista kivonata (`TicketSummary.excerpt`, legfeljebb 240 karakter, a listában legfeljebb 2 sor „…”-tal) markdown-jelek nélküli
sima szöveg: a szerver a bejegyzés létrehozásakor és szerkesztésekor egyszer készíti el (`TrackText.plainText`, soronkénti
egyszerű szűrő, nem markdown-elemző). Ha a szabály változik (`TrackLimits.excerptRule`, az indexben `excerpts`), a régi
bejegyzések kivonata a következő betöltéskor egyszer újraépül.

| Jelölés | Jelentés |
|---|---|
| `#címke` | betűvel kezdődik; betű, szám, `_`, `-`; kis- és nagybetű nem számít. A ticket címkéje a címből és a szövegből; a dobozok címkéivel közös. |
| `#12` | hivatkozás a 12-es ticketre |
| `@név`, `@csoport` | említés: a ticket neki / a csoport tagjainak is szól |
| `@/lap/allap` | munkalap a projektben (`@/` a gyökérlap); a szóközös nevek százalékkódolva (`@/Új%20lap`) |
| `@/lap#doboz` | doboz a lapon (a szerkesztő kijelöli és középre teszi) |
| `@/lap@x,y` vagy `@/lap@x,y,nagyítás` | vászonpont a lapon (a nézet közepe) |

Kódrészletben nincs jelölés, és szó, cím vagy e-mail-cím belsejében sem (`a@b.hu`, `lap#x`).

A szerkesztőben a doboz gyorseszközei: **Címkék** (a doboz `tags` mezője, a vásznon nem látszik) és **Log-hivatkozás
másolása** (`@/lap#doboz`). A Logban a `#címke` a címkét viselő ticketeket és dobozokat mutatja.

## Jogok

| Művelet | Ki |
|---|---|
| olvasás | aki a projektet látja |
| új ticket, hozzászólás, reakció, állapot, jelzők, címzettek | a projekt szerkesztői (vendég nem) |
| lomtárba tétel és visszaállítás | a ticket szerzője és az admin (másnak a gomb meg sem jelenik) |
| cím és szöveg módosítása | a szerző, a projekt tulajdonosa, az admin |
| végleges törlés, csoportok kezelése | a projekt tulajdonosa, az admin |
| jóváhagyás (csak elvégzett ticketé) | a szerző, a projekt tulajdonosa, az admin |
| saját állapot (látta, olvasatlan) | minden bejelentkezett olvasó |

Csoport projektenként; tagja csak a projekt tagja lehet, a neve nem egyezhet felhasználónévvel. A csoport átnevezése a
régi ticketek címzettjeit és említéseit nem írja át.

## Olvasottság és számlálók

- **Új** egy ticket, ha az utolsó érdemi változása (új ticket, cím, szöveg, típus, állapot, fontos, határidő, felelős,
  címzettek, új / szerkesztett hozzászólás) óta a felhasználó nem nyitotta meg, és nem ő végezte. A reakció, a rögzítés,
  a lomtár és a hozzászólás törlése nem tesz újjá.
- **Neki szól**, ha címzett, felelős, említett, vagy ilyen csoport tagja.
- A számláló a nem lomtárban lévő, új ticketeket mutatja: `új · ebből neki szól`.
- Felhasználónként egy „eddig mindent láttam” verzió és a kivételek tárolódnak; ha minden olvasott, a kivétellista kiürül.

## Tárolás

A projekt gyökérmappájában (a projekttel együtt mozog, a projektlista nem látja):

```
.log/
  index.json            ticketenként egy rövid sor (a lista ebből jön)
  tickets/<id>.json     egy ticket teljes adata (hozzászólások, reakciók, történet)
  .trash/<id>.json      lomtárban lévő ticketek
  groups.json           csoportok
  reads/<név>.json      olvasottság felhasználónként
```

- Futás közben az index a memóriában a mérvadó; projektenként lustán töltődik be. Változáskor csak az érintett ticket
  fájlja íródik (atomikusan); az index és az olvasottság 2 mp csend után és leállításkor kerül lemezre.
- Betöltéskor az index egyeztetődik a ticketfájlokkal: ami újabb vagy hiányzik, beolvasódik; ami eltűnt, kikerül. Ha az
  index hiányzik vagy sérült, a fájlokból épül újra (összeomlás után is).
- A számlálók felhasználónként gyorsítótárazva; egy ticket változása csak a különbséggel frissíti őket (nem számol újra
  mindent). A keresés szövege az első kereséskor épül fel, utána a változásokkal frissül.
- Projektenként külön zár. A `.log` mappa nem lehet szimbolikus link; ha a mappa kicserélődik (törlés, másik projekt a
  helyén), az állapot újratöltődik.
- Korlátok (`TrackLimits`): cím 128, szöveg 20 000, hozzászólás 10 000 karakter; ticketenként 2000 hozzászólás, 100
  címzett; projektenként 100 000 ticket, 200 csoport.

## API

| Kérés | Válasz |
|---|---|
| `GET /<projekt>/log?from=…` | a Log oldal (`from`: a „Vissza” célja, csak a projekt saját lapja). A `log` ezért foglalt allapnév: a projekt gyökerében nem lehet ilyen nevű allap (`WorksheetPath.reservedChildren`); projekt és mélyebb allap lehet `log` nevű |
| `GET /api/track/<projekt>` (`?since=<verzió>`) | `{snapshot, members, people}`: a lista (vagy a verzió óta változott ticketek és a törölt azonosítók), olvasatlanok, számlálók, csoportok, jogok |
| `GET /api/track/<projekt>/ticket/<id>` | a ticket teljes adata |
| `GET /api/track/<projekt>/search?q=…` (`&trash=true`) | a találatok azonosítói (cím, szöveg, hozzászólás; ékezet és kis-nagybetű nem számít; `#12` a sorszámra) |
| `GET /api/track/<projekt>/tag/<címke>` | `{tag, tickets, boxes}` |
| `POST /api/track/<projekt>` (`X-CSRF-Token`) | művelet (`TrackRequest`): `create`, `update`, `comment`, `editComment`, `deleteComment`, `react`, `trash`, `restore`, `purge`, `leave`, `seen`, `unread`, `readAll`, `groupSave`, `groupDelete` → `{rev, ticket, counts}` |
| `WS /api/track-live` | első üzenet `{csrf, projects}` és / vagy `{csrf, inbox: true}`; utána projektenként `{project, rev, unseen, direct}`, illetve a postafiókból `{inbox: {projekt: {unseen, direct}}, full}`, mellette az olvasatlan csevegés-említések száma `{mentions: N}` (a fejléc jelvényéhez), csak változáskor |

Hibák: 401 (bejelentkezés), 403 (jog), 404, 422 (érvénytelen adat), 413 (túl nagy).

## Felület

- Széles képernyőn (legalább 1100 px) két sáv: balra a lista, jobbra a kiválasztott ticket (vagy az új bejegyzés, a
  címke, a csoportok); a jobb sáv saját görgetésű, élő frissítéskor a helyén marad. Keskeny képernyőn (mobil) ezek külön
  oldalak (`#12`, `#new`, `#tag/x`, `#groups`), a lista a „Lista” gombbal érhető el.
- A kártyák bal oldali színes csíkja a típust jelöli: hiba piros, figyelmeztetés sárga, ötlet zöld, kérdés kék, feladat
  lila, megjegyzés szürke (a listában ezért nincs típusfelirat; a megnyitott ticketen van). A típusszűrő gombjain
  ugyanez a csík. Bal oldalt egy oszlopban az olvasatlan jele (szem) és a fontos jele (csillag). Az olvasott ticket
  háttere halványabb. Az újranyitott (és most nyitott) ticket rétegzett kártyaként látszik: két lap a jobb oldalon
  (`TicketSummary.reopened`).
- A megnyitott ticketen a típuscímke a jobb felső sarokban, minden gombnak ikonja van; a címzettválasztóban külön a
  csoportok és a felhasználók.
- Az ikonok és az avatarok beágyazva rajzolódnak (az `icons.svg` és az avatarok egyszer töltődnek le), így
  újrarajzoláskor nem villognak.
- A ticket jobb alsó sarkában a reakciók a számukkal és a hozzászólások száma (a listában és a megnyitott ticketen is).
- A lista két szekció, elválasztó vonallal: fölül minden, ami még teendő vagy új; alul (összecsukható) a jóváhagyott és
  az inaktív ticketek (minden típus) és az olvasott megjegyzések. Az állapotszűrő alapértéke „Minden állapot”.
- A ticket mutatja a címzetteket; a csoport 👥 jellel (súgóban a tagjai), a nekem vagy a csoportomnak szóló kiemelve.
- Új bejegyzés: a Cím mező kap fókuszt; Enter a címben a Leírásra ugrik, de üres címmel nem, és üres címmel a
  Közzététel nem nyomható.

## Élő értesítés és postafiók

Egy lapon egy WebSocket (`log-badge.js`), két módban:

- **Projektenként** (a Log oldal, a szerkesztő, a munkalapok fejléce): a lap felsorolja a projekteket; a szerver akkor
  küld, ha a projektben változás történt (mindenkinek, aki a projektet figyeli), vagy a felhasználó saját állapota
  változott (csak neki).
- **Postafiókkal** (a főoldal): a felhasználó postafiókja (`TrackInbox`, `<adatmappa>/.log-inbox/<név>.json`) csak azokat
  a projekteket tartja, ahol van új bejegyzés, a számlálóval együtt. A főoldal egyetlen feliratkozással kapja meg, és
  egyetlen projekt naplóját sem kell hozzá betölteni. Projektváltozáskor a szerver a projekt tulajdonosának,
  szerkesztőinek és az adminoknak a postafiókját igazítja (a számlálójuk a gyorsítótárból jön), saját változásnál
  (olvasás) csak a felhasználóét; a főoldalra csak a változott tétel megy ki.
  - Első használatkor a postafiók egyszer felépül a felhasználónak látható projektekből (csak ekkor töltődik be minden
    projekt naplója); a már nem látható projektek küldéskor kikerülnek belőle.
  - Aki csak olvasója egy nyilvános projektnek (nem tag és nem admin), annak a postafiókja ebben a projektben csak a
    saját olvasásakor frissül; a projekt saját Log-gombja mindig pontos.
  - Kiterjeszthető: a `TrackInbox.onChange` minden tényleges változást jelez (felhasználó, projekt, számláló) – ide
    köthető majd a levélben küldött értesítés.

A szerver csak változáskor küld. Nyugalomban nincs forgalom és nincs időzítő; kapcsolatvesztéskor 1, 2,
4, 5 mp-es szünetekkel próbál újra (PERF.md 9.). Más eredetű lap nem csatlakozhat (Origin), és a CSRF-token is kell.

## Átvitel más rendszerbe

A `Sources/ThinkTrack` mappa önállóan fordul (`swift build --target ThinkTrack`). A befogadó rendszernek kell:
`TrackStore` példány, projektenként `TrackProject` (kulcs + mappa), kérésenként `TrackRights` és a tagok listája;
értesítéshez az `onChange` visszahívás. A modul nem tud a felhasználók tárolásáról, a munkamenetről és a HTTP-ről.

## Csevegésből a Logba

A munkalap csevegőjében meglévő üzenetek küldhetők a projekt Logjába (`Public/chat.js`): a fejléc „Logba” gombja vagy
az üzenet „→ Log” művelete kijelölő módba vált, ahol egy vagy több üzenet jelölhető ki. A „Tovább” után kis ablak:
**új ticket** (típus, szerkeszthető cím – az első üzenet első sora) vagy **hozzászólás** egy meglévő tickethez. A
szövegbe az üzenetek idézetként kerülnek, az eredeti szerzővel és időponttal. Csak a projekt szerkesztői küldhetnek
(a szerver ugyanúgy ellenőrzi, mint a Log oldalon).

## Biztonság

A biztonsági átvizsgálás és a javítások: [AUDIT.md](AUDIT.md) („Log (ThinkTrack)”); a tesztek a
`TrackSecurityTests.swift`-ben, a `TrackTests` „Biztonság” és „Biztonsági javítások” részében és a
`ProjectPackageTests.packageCarriesTheProjectLog`-ban.

- A tagok és az adminok neve, a csoportok tagsága csak írási joggal megy ki (nyilvános projekt olvasója nem látja).
- Kérés-korlátozás felhasználónként: írás 30 / perc (10-es löket), saját állapot (látta, kilépés) 120 / perc; túllépéskor
  429. A WebSocketen legfeljebb másodpercenként egy feliratkozás (a sűrűbb a másodperc leteltével kerül sorra) és 50
  projekt.
- Egy ticket fájlja legfeljebb 1 MB (fölötte új hozzászólás és szöveg nem fér bele; a napló véglegesítése és a reakció
  igen).
- Jog- vagy fiókváltozáskor (projektkezelés, fiókok) minden élő Log-kapcsolat bomlik, kijelentkezéskor a munkamenetéi;
  a lapok újracsatlakoznak, és a szerver újra megállapítja a jogot.
- Az említés csak ismert névre (tag, csoport) számít; új fiók neve nem egyezhet egy Log-csoport nevével.
- A `.log` almappái és a `.log-inbox` sem lehetnek hivatkozások. A címkenézet a lapok címkéit a fájl módosítási ideje
  szerint gyorsítótárazza.
- A ticket lekérése csak a kérő saját függő változásait küldi. A szövegszűrés az irányváltókat és a láthatatlan
  szóközöket veszi ki, az emojikhoz kellő formázókat megtartja.
- Fordított proxy mögött: `THINKNODES_PUBLIC_ORIGIN` (vesszővel elválasztva) – további engedett eredetek a WebSockethez.

## Projektcsomag

A projekt exportja (ZIP) a Logot is viszi: a ticketeket, a lomtárat és a csoportokat (az indexet és az olvasottságot
nem). Új projektként importálva a Log ellenőrzött beolvasással kerül át: csak az érvényes ticketek (azonosító = fájlnév,
olvasható szerkezet, méretkorlát) és csoportok maradnak, az index újraépül. Allapként importálva a Log nem kerül át.

A régi projektnapló (`/_naplo`, `ProjectLog.swift`, `naplo.js`) megszűnt; a régi `.naplo.json` adatfájlok a projektek
mappájában maradtak (nem alakultak át).
