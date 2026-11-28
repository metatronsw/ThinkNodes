# Biztonsági átvizsgálás

## Log (ThinkTrack) – 2026-11-28

Hatókör: `Sources/ThinkTrack` (modul), `Sources/ThinkCore/TrackAccess.swift` (jogok), `Sources/ThinkNodes/TrackRoutes.swift`
(oldal, API, WebSocket), `Public/log.js`, `Public/log-badge.js`. Módszer: kódátnézés támadási felületek szerint (hozzáférés,
CSRF, beszúrás, fájlrendszer, erőforrás, adatkiszivárgás), és tesztek az állításokra (lent). Nincs benne: TLS, a munkamenet-
és bejelentkezés-kezelés (közös a szerverrel), a fizikai hozzáférés.

### Összegzés

Magas kockázatú hibát nem találtam. Minden művelet a szerveren ellenőrzi a jogot és a CSRF-tokent, a felület nem
rajzol nyers HTML-t, a fájlnevek ellenőrzöttek, a méretek korlátozottak. A legfontosabb javítandók: a tagok nevének
kiszivárgása nyilvános projektnél (K1), a kérés-korlátozás hiánya (K2) és a nagy ticketek teljes újraírása (K3).

| Jel | Súlyosság | Röviden |
|---|---|---|
| K1 | közepes | Nyilvános projektnél bárki (névtelenül is) látja a tagok és **minden admin** felhasználónevét |
| K2 | közepes | Nincs kérés-korlátozás: írás, reakció, WebSocket-feliratkozás tetszőleges ütemben |
| K3 | közepes | Minden változás a teljes ticketfájlt újraírja (akár ~20 MB): írás-erősítés |
| K4 | közepes | A nyitott WebSocket kijelentkezés / jogvesztés után is kapja a számlálókat |
| A1 | alacsony | A Log JSON-válaszaiból hiányzik az `X-Content-Type-Options: nosniff` |
| A2 | alacsony | A `.log` almappái és a `.log-inbox` nincsenek szimbolikuslink-ellenőrizve |
| A3 | alacsony | Csoportnév és később létrehozott felhasználónév ütközhet |
| A4 | alacsony | Az `@név` bármely névre „neked szól”-nak számít (nem csak tagra) |
| A5 | alacsony | A címkenézet minden kérésnél a projekt összes lapját beolvassa |
| A6 | alacsony | A régi napló végpontjai (`/_naplo`, `/api/log`) még élnek |
| A7 | alacsony | A ticket lekérése a többiek függő (nem végleges) változásait is kiküldi |
| I1 | funkcionális | A láthatatlan karakterek szűrése az összetett emojikat is szétszedi |
| I2 | info | A Log nem kerül a projektcsomagba (export / import) |
| I3 | info | Proxy mögött a WebSocket Origin–Host egyezése elbukhat |

### Részletek és javaslatok

**K1 – Tagok és adminok neve nyilvános projektnél.** A `GET /api/track/<projekt>` a `members` listát (tulajdonos,
szerkesztők és a rendszer összes adminja) és a `people` térképet mindenkinek elküldi, aki a projektet olvashatja –
nyilvános projektnél névtelen látogatónak is. Az adminfiókok neve így felderíthető (jelszópróbálgatás célpontja).
*Javaslat:* a `members` és a csoporttagok csak írási joggal menjenek ki; a `people` csak a ticketekben ténylegesen
szereplő nevekre; adminok csak akkor kerüljenek a címzettlistába, ha a projekt tagjai.

**K2 – Kérés-korlátozás.** Egy szerkesztő tetszőleges ütemben hozhat létre ticketet (100 000-es plafonig), írhat
hozzászólást (ticketenként 2000), válthat reakciót; a változásnapló szándékosan nem rövidül, így két összejátszó
felhasználó korlátlanul növelheti. A WebSocketen minden üzenet újrafeliratkozás, egyenként legfeljebb 200 projekt
jogellenőrzésével (fájlolvasás). *Javaslat:* felhasználónkénti token-vödör a `POST /api/track`-en (pl. 30 írás / perc,
löket 10), a WebSocketen legfeljebb 1 feliratkozás / mp és 50 projekt; túllépéskor 429, illetve a kapcsolat zárása.

**K3 – Írás-erősítés.** A ticket egyetlen JSON-fájl; minden változás (reakció is) a teljes fájlt atomikusan újraírja.
A legrosszabb eset ~20 MB hozzászólás + napló ticketenként, változásonként. *Javaslat:* ticketenkénti összméret-korlát
(pl. 1 MB, utána csak új ticket), vagy a hozzászólások és a napló külön, hozzáfűzős (`.jsonl`) fájlban.

**K4 – WebSocket jogai.** A feliratkozáskor megállapított jog a kapcsolat végéig érvényes; kijelentkezés, kizárás a
projektből vagy szerepkörváltás után is jönnek a számlálók (csak számok és verzió, tartalom nem). *Javaslat:* a
`live.accountChanged()` és a projektkezelés (`manage`) zárja az érintett kapcsolatokat, vagy értesítéskor a jog
újraellenőrzése (gyorsítótárazva).

**A1 – `nosniff`.** A Log API válaszai `application/json` típusúak, de `X-Content-Type-Options: nosniff` nélkül.
Modern böngészőben nem kihasználható, de a szerver többi válaszával egységesen kellene. *Javaslat:* a `run()`
válaszfejlécébe.

**A2 – Szimbolikus link almappán.** A `.log` maga nem lehet link (ellenőrizve), és a ticketmappában lévő link-fájl
nem töltődik be (teszt), de a `tickets/`, `.trash/`, `reads/` mappa és a `<adatmappa>/.log-inbox` maga lehetne link,
és az írás követné. Csak helyi fájlrendszer-hozzáféréssel lehetséges (a csomagimport a rejtett mappákat kihagyja –
ellenőrizve). *Javaslat:* az `ensureDirectory` és az első olvasás ellenőrizze minden almappára is.

**A3 – Név-ütközés.** A csoport neve nem egyezhet meglévő felhasználóéval, de egy később létrehozott fiók felveheti
egy csoport nevét; ekkor a címzés kétértelmű. *Javaslat:* fiók létrehozásakor ellenőrzés a projektek csoportjaira,
vagy külön jelölés a csoportoknak (pl. `@@csoport`).

**A4 – Említés bárkire.** A szerver minden szintaktikusan érvényes `@név`-et említésnek vesz (a felület csak a
tagokat emeli ki). Nem tag nem látja a projektet, így kár nem keletkezik, de az adminok számlálójába bekerülhet.
*Javaslat:* az említések szűrése a projekt ismert neveire (tagok, csoportok) mentéskor.

**A5 – Címkenézet költsége.** A `GET /api/track/<projekt>/tag/<címke>` a projekt minden olvasható lapját beolvassa a
dobozcímkékért. *Javaslat:* projektenkénti címkeindex, a lapfájlok módosítási ideje szerint érvénytelenítve.

**A6 – Régi napló.** A `/_naplo/<projekt>` és az `/api/log/<projekt>` továbbra is működik (`ProjectLog.swift`):
külön kód, külön jogkezelés, plusz felület. *Javaslat:* törlés (a TODO-ban döntésre vár).

**A7 – Függő változások.** A `Ticket.pending` a ticket lekérésében mindenkinek kimegy (ki, mit változtatott még nem
véglegesen). Nem titkos, a mezők úgyis látszanak. *Javaslat:* csak a kérő saját függő tételeit küldeni.

**I1 – Emojik.** A cím és a szöveg szűrése (`CharacterSet.controlCharacters`: Cc és Cf) kiveszi az irányváltó és a
nulla szélességű karaktereket – ez jó (Trojan-Source jellegű megtévesztés ellen) –, de a nulla szélességű kötőt
(U+200D) is, így az összetett emojik (👨‍👩‍👧, 🏳️‍🌈) részekre esnek. *Javaslat:* csak a bidi vezérlők (U+202A–202E,
U+2066–2069), a U+200B és a többi formázó szűrése; U+200D, U+FE0F megmarad.

**I2 – Csomag.** A projektcsomag (ZIP) a rejtett mappákat kihagyja, így a `.log/` sem kerül bele: exportnál a Log
elvész, importnál nincs. *Javaslat:* választható „Log is” export, importkor ellenőrzött beolvasással (nem fájlmásolással).

**I3 – Proxy.** A WebSocket csak akkor fogad, ha az `Origin` gépneve és portja egyezik a `Host` fejléccel. Ha egy
fordított proxy átírja a `Host`-ot, a Log élő számlálója nem csatlakozik. *Javaslat:* beállítható engedett eredet
(pl. a nyilvános cím környezeti változóból).

### Ellenőrizve, rendben

- **Jogok:** minden művelet a szerveren ellenőriz (olvasás: projektjog, jelszavas projekt 423; írás: szerkesztő,
  vendég nem; cím, szöveg, jóváhagyás: szerző / tulajdonos / admin; lomtár: szerző / admin; végleges törlés és
  csoportok: tulajdonos / admin; saját ticketre nincs reakció).
- **CSRF:** minden `POST` `X-CSRF-Token` fejlécet kér; a WebSocket első üzenete is a munkamenet tokenjét, és más eredetű
  lap nem csatlakozhat.
- **Beszúrás (XSS):** a ticketek listája JSON; a szöveg HTML-jét (2026-11-28 óta) a szerver a cmark-gfm biztonságos
  módjával készíti (`githubMarkdownHTML`: nincs nyers HTML, `javascript:` / `data:` link kiszűrve), a felület egyébként
  `textContent`-tel dolgozik; a CSP szigorú
  (`script-src 'self'`, `img-src 'self' blob:` – külső kép nem töltődik be, követőpixel sem).
- **Fájlrendszer:** ticketazonosító `[a-z0-9-]{1,64}`, felhasználónév `[A-Za-z0-9-]{1,64}`, a `..` útvonalat a
  szerver elutasítja; a `.log` nem lehet link, a link-ticketfájl nem töltődik be; a `.log` munkalap-útvonalként nem
  érhető el (a pont tiltott); atomikus írás; projektenkénti zár.
- **Méret:** kérés legfeljebb 512 KB; cím 128, szöveg 20 000, hozzászólás 10 000 karakter; címzett 100; keresés 500
  karakter, 16 szó.
- **Tartalom:** vezérlő- és irányváltó karakterek szűrve; a „Vissza” cím csak a projekt saját lapja lehet.

### Tesztek (`server/test.sh track`)

- `TrackSecurityTests.trackEndpointsEnforceProjectAccess`: privát projekt névtelenül 401, kívülállónak 403 (oldal, lista,
  ticket, keresés, címke, írás); nyilvános projekt névtelenül olvasható, nem írható; vendég nem ír; jelszavas projekt 423;
  hiányzó / hibás CSRF 403; útvonal-trükkök (`..`, nagybetű, NUL, túl hosszú) elutasítva; 512 KB fölött 413; tárolt
  HTML csak JSON-ban, a Log oldalon nincs, CSP megvan; a „Vissza” cím külső / trükkös értékre a projekt.
- `TrackSecurityTests.trackWebSocketAcceptsOnlySameOrigin`: eredetellenőrzés (port, gépnév, `null`, aldomain-trükk).
- `TrackTests.trackStripsInvisibleAndControlCharacters`, `trackRejectsUnsafeNamesAndForeignFiles`, valamint a meglévők
  (jogok, saját reakció, lomtár, jóváhagyás, link-mappa).

### Javítások – 2026-11-28 (mind elkészült)

| Jel | Javítás |
|---|---|
| K1 | A `members`, a csoportok tagsága és a többi tag `people` adata csak írási joggal megy ki; olvasónak csak a ticketekben szereplő nevek. |
| K2 | `TrackRateLimiter`: írás 30 / perc (10-es löket), saját állapot 120 / perc, 429; WebSocket: legfeljebb 1 feliratkozás / mp (a sűrűbb késleltetve), 50 projekt. |
| K3 | `TrackLimits.ticketBytes` = 1 MB: fölötte új hozzászólás / szöveg nem fér bele (a napló véglegesítése és a reakció igen). |
| K4 | `Collaboration.onAccessChange` (fiókváltozás, projektkezelés) bontja az élő Log-kapcsolatokat; kijelentkezéskor a munkamenet kapcsolatai bomlanak. |
| A1 | `X-Content-Type-Options: nosniff` a Log API válaszain. |
| A2 | A `.log` almappái (`tickets`, `.trash`, `reads`) és a `.log-inbox` sem lehetnek hivatkozások. |
| A3 | Új fiók neve nem egyezhet egy projekt Log-csoportjának nevével (admin általi létrehozás és Google-kérelem jóváhagyása). |
| A4 | Az említés csak a projekt ismert neveire (tagok, csoportok) számít. |
| A5 | Címkeindex a lapfájlok módosítási ideje szerint (`TagIndex`); a lapok joga lapról lapra. |
| A6 | A régi napló kódja és végpontjai törölve. |
| A7 | A ticket lekérése csak a kérő saját függő változásait küldi. |
| I1 | A szűrés csak az irányváltókat és a láthatatlan szóközöket veszi ki; U+200C/D és a címkekarakterek maradnak. |
| I2 | A projektcsomag viszi a Logot (ticketek, lomtár, csoportok); importkor ellenőrzött beolvasás. |
| I3 | `THINKNODES_PUBLIC_ORIGIN`: további engedett eredetek a WebSockethez. |

Tesztek: `TrackSecurityTests.trackAuditFixesOnTheServer`, `trackWebSocketAcceptsConfiguredOrigins`, `TrackTests`
(korlát, méret, symlink-almappa, említés, emojik, függő változások), `ProjectPackageTests.packageCarriesTheProjectLog`.
Nem tesztelt automatikusan: a WebSocket-kapcsolatok bontása (K4) és a feliratkozás késleltetése (K2, WebSocket).
