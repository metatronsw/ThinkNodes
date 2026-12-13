# Módosításalapú szinkron a közös szerkesztésben – terv (2026-12-13)

Állapot (2026-12-13, `server` ág): a 0., az 1., a 2., a 3., a 3b, a 4. (a laponkénti zárral, amely utólag készült el), az 5., a 6., a 7. és a 8. fázis megvalósítva, egységtesztekkel és virtuális
résztvevős próbával (helyben, rossz hálózat proxyn át is); böngészőben és valódi hálózaton még nincs kipróbálva.
Minden fázis külön commit; a mérések fázisonként: `server/docs/szinkron-meresek-plan.md`. A döntéseket a felhasználó 2026-12-13-án hozta meg (2. szakasz).

Eltérések a tervtől a megvalósításban:

- A patch nem `null` értékű szótár, hanem lista: `nodes` / `edges` (új és módosított, teljes alakkal, az újak ebben a
  sorrendben kerülnek a végére), `removedNodes` / `removedEdges` (azonosítók), `nodeOrder` / `edgeOrder` (csak ha a
  sorrend nem a magától adódó). A lap saját mezői együtt egy egység: `sheet` (cím, szöveg, megjelenés, háttér, rács).
- 2. fázis: a mentő kliens nem kapja meg a saját különbségét a WebSocketen (a mentés válaszából tudja). A mentés a
  jelenlét változatát (`version`) nem lépteti, ha a foglalások nem változtak; a WebSocket nélküli résztvevő hosszú
  lekérdezése ilyenkor is visszatér, és a naplóból pótol.
- 1 MiB-nál nagyobb különbségnél nincs keret: a napló megszakad, mindenki a teljes lapot tölti le (a `reset` jelzés
  helyett a meglévő út).
- A kérések időkorlátja a 3. fázisba került (az ismétlésvédelemmel együtt van értelme).
- 3. fázis, a válasz formája: nincs külön `adjusted`, és a `rejected` nem viszi az objektumok állapotát. A válasz a
  kliens `base` sorszámától a mostaniig vezető **különbségek lánca** (`patches`, a kérés saját különbségével a végén,
  ha mentett: `saved: true`), vagy ha a lánc nem adható, a teljes lap (`sheet`); a `rejected` csak azonosítókat és
  jelzőket visz (`nodes`, `edges`, `sheet`, `nodeOrder`, `edgeOrder`). A kliens a lánccal a szerver lapjára áll, és a
  meglévő összefésüléssel (`rebaseWorksheet(elküldött, mostani, mentett)`) az elutasított objektum magától a szerver
  állapotát kapja; a szerver igazításai (példányok, téma) is így érnek vissza.
- 3. fázis, hibakódok: a naplónál régebbi `base`, illetve a közben történt változásokkal érvénytelenné váló összevonás
  (pl. ugyanaz a vonal kétszer, törölt dobozra mutató vonal) **412** (nem 409): a kliens pótol, a saját összefésülése
  rendezi, és új különbséget küld. A szerver nem javít hivatkozásokat.
- 3. fázis: ugyanarra az eredményre jutó változtatás (más már megtette) nem elutasítás. A más által fogott doboz
  módosítása csak azt az egy dobozt hagyja ki (a teljes mentés 423-mal mindent eldobott).
- 3. fázis: időkorlát (20 mp) a mentésen; a jelenlét kérései a 3b fázisban kaptak (10 mp, a hosszú lekérdezés 30 mp).
- 3b fázis: a foglalás változása `{"hold": résztvevő, "seq": n, "node", "edge", "viewing"}` keret; a szoba változata nem
  lép. A jelenléti állapot a foglalások sorszámát is hozza (`holds`): a kliens a nála régebbi állapot foglalásait nem
  veszi át. Csatlakozáskor (és újracsatlakozáskor) a WebSocket megkapja mindenki mostani foglalását. Átvétel, tétlenség,
  belépés és kilépés továbbra is a teljes állapottal megy (ritka).- 4. fázis, ahogy elkészült (a 6. szakasz tervéhez képest):
  - Az élő lap és a napló a **tárolóban** van (`WorksheetStore` „Élő lap és napló”), nem a szobában: a tároló minden
    olvasója (`read`) az élő lapot kapja, ezért a megjelenítés, az MCP és a többi belső író változatlan.
  - **A tároló minden más művelete előtt teljes írás történik** (`StoreLock.withLock`): a fájlokkal dolgozó műveletek
    (másolás, áthelyezés, export, mentett állapot, bélyegkép) mindig a mostani állapotot találják a lemezen. Csak a
    közös szerkesztés forró útjai tartják meg az élő lapot (`keepingLive`: betöltés, jogosultság, mentés a naplóba). Ha
    egy gyakori művelet kimaradt a forró utak közül, az csak teljesítményt ront (több teljes írás), adatot nem.
  - A hibakereséshez `THINKNODES_LIVE_LOG=1`: az élő lap eseményei (rögzítés, teljes írás és az azt kiváltó
    tárolóművelet, eldobás, helyreállítás) a szerver hibakimenetén.
  - Teljes írás csak szükség esetén (2026-12-13, a felhasználó kérésére ritkítva): a szoba bezárásakor, leálláskor,
    visszaállításnál, a lap saját mezőinek (cím, háttér, téma) változásakor, 500 napló-sornál vagy 1 MB-nál, a
    szerkesztés **5 perces szünetében** (eredetileg 10 mp volt) és folyamatos szerkesztésnél legkésőbb **10 perc** után
    (eredetileg 2 perc). Laponként egy időzítő figyeli a szünetet. A kiírt lap a gyorsítótárban marad. A teljes írás
    nehéz része (kódolás, a fájl megírása ideiglenes néven: `.<lap>.thnode.write-…`) a tároló zárján kívül fut
    (`flushOutside`), a zár alatt csak a helyére kerül, ha közben az élő lap és a lapfájl nem változott.
  - Napló csak nyitott szobánál készül; szoba nélküli írás (MCP, fájlművelet) azonnal a fájlba megy.
  - Helyreállítás az első olvasáskor: ha a napló arra a fájlállapotra épül (méret, idő, sorszám), ami a lemezen van, a
    sorai a fájlra kerülnek; a csonka utolsó sor kimarad. Más fájlállapotnál a napló `.journal.stale` néven félrekerül,
    és az admin rendszerjelzést kap (a mentési hibák között).
  - **A laponkénti zár** a 4. fázisnál kimaradt (úgy tűnt, a napló után a közös zár már csak rövid ideig foglalt); a
    mérés megcáfolta, 2026-12-13-án elkészült: minden szobának saját zárja van (`RoomBox`, `withRoom`), a szobák
    jegyzékét és a jelenlévők kivonatát (`roster`) rövid levél-zár védi; zársorrend: szobazár → tárolózár, szobazár →
    jegyzékzár, két szobazár egyszerre soha. A mentés nehéz része (példányok, ellenőrzés, összevetés) a tároló közös
    zárja nélkül, a lap zárja alatt fut, különbség-mentésnél csak az érintett objektumokra (`validate(changedOnly:)`,
    `between(_:_:among:)`); a napló sorának fájlírása szintén a közös záron kívül. Mérések:
    `szinkron-meresek-plan.md`, „Laponkénti zár és olcsóbb mentés”.
- 5. fázis, ahogy elkészült:
  - **Csoportzár:** a többes kijelölés húzásának indulásakor `grab` jelenléti kérés a tagokkal (legfeljebb 2000); a
    szerver a résztvevő `grab` halmazában tartja. Elutasítva (423), ha bármelyik tagot más fogja (kijelölte és nem
    tétlen, vagy a saját csoportjával húzza) – az nyer, aki előbb fogta meg; a húzás a kliensen megszakad, üzenettel.
    A csoport tagját más nem jelölheti ki, a mentése (különbség) azon a dobozon kimarad, a teljes mentés (régi út,
    AI ügynök) elutasítva. A foglalás a `hold` keretben (`grab` lista) és a jelenlét állapotában megy a többieknek.
  - **Elengedés:** a kliens a mozdulat mentése után enged el (üres `grab`), mentés nélkül azonnal; a szerveren a
    kapcsolat bezárásakor, 20 mp tétlenség után (a mozgáskeretek frissítik), visszaállításnál és a kijelölés
    átadásakor is megszűnik. A törölt doboz kikerül a csoportból.
  - **Élő csoportos húzás:** egyetlen közös eltolás megy (`{"grab": true, "revision", "delta"}` → a többieknek
    `{"grab": résztvevő, …}`), a `--rate` ütemében; a fogadó a csoport tagjait a foglalásból ismeri, a simítás a
    meglévő (`"@" + résztvevő` kulccsal). 2000 doboz fölött nincs foglalás és élő látvány.
  - **A mozgáskeret nem a lapsorszámhoz kötött:** a szerver és a fogadó sem dobja el más sorszámnál (mozdulatsorszám
    – `g` – nem kellett hozzá). A mozgás a fogadónál akkor ér véget, amikor a doboz mentése megérkezik (a különbség
    érinti), a foglalás megszűnik, vagy záró keret jön; pótlás (teljes letöltés) után a régebbi sorszámú mozgások
    megszűnnek.
  - Kimaradt: a csoporttal együtt húzott szabad végű vonalak élő látványa (a dobozokhoz kötött vonalak követik a
    dobozokat), és a más által húzott csoport tagjainak külön jelölése (a mozgásuk látszik).
- 6. fázis, ahogy elkészült:
  - A fogott doboz átméretezése közben a mozgáskeret a doboz közepét és méretét viszi (`{"node", "revision", "rect":
    [x, y, szélesség, magasság]}`), a `--rate` ütemében; a szerver csak a küldő által fogott dobozét továbbítja.
  - A fogadó az ideiglenes méretet **a helyi lapra, a nyugtázott lapra és a visszavonás alapjára egyszerre** írja
    (simítva, képkockánként): így nem helyi módosítás (nem mentődik, nem kerül a visszavonásba), és a doboz ugyanazon az
    úton rajzolódik, mint a saját átméretezésnél – a rajzoló kódhoz nem kellett nyúlni. A doboz mentésének megérkezése
    (vagy a lap letöltése) véglegesít; megszakításnál (záró keret), elengedésnél és kapcsolatbontásnál az eredeti méret
    áll vissza. A 8. fázis szinkronellenőrzésének ezt figyelembe kell vennie (a nyugtázott lap az átméretezés alatt
    eltér a szerverétől azon az egy dobozon).
  - Kimaradt: a tartalom átrendeződése (konténer gyerekei, táblázat arányai) csak a mentéssel érkezik.
- 7. fázis, ahogy elkészült: a gépelés közbeni mentés az első leütés után legfeljebb fél másodperccel megy (2 mp
  helyett), a korlát `tnPerf.typingSave` kapcsolóval állítható (PERF.md). A fogadó célzott összefésülése nem készült el
  előtte: minden különbségnél a teljes lap fésülődik össze (lásd lent), és a szerver mentésenkénti költsége is a lap
  méretével nő – a mérés (szinkron-meresek-plan.md, D futás) szerint sok egyszerre gépelő résztvevőnél ez a korlát.
  **Módosítva 2026-12-13-án (a felhasználó kérésére): gépelés közben nincs mentés.** Ha a függő módosítás csak a
  szerkesztett doboz vagy vonal szövege (`text`, `comment`, `boxName`, `nameNote`, `hint`, illetve `label`), a gépelés
  ütemében (`typingSave`, fél másodperc) csak egy `typing` keret megy a WebSocketen: a mező eltérése a MENTETT
  szövegtől (`at`, `cut`, `add` UTF-16 egységekben; `size`, `sum`: a mentett szöveg hossza és FNV-kódja). A szerver
  (`TypingFrame`, legfeljebb 8192 bájt – a motion-WebSocket keretkorlátja ennyire nőtt) a fogót ellenőrzi és
  továbbítja; nem tárol, nincs sorszám. A fogadó (`receiveTyping`, `peerTexts`) csak akkor alkalmazza, ha nála is ez a
  mentett szöveg; az ideiglenes szöveg – mint az élő átméretezésnél – a helyi lapra, a nyugtázott lapra és a
  visszavonás alapjára egyszerre kerül, a mentés megérkezése véglegesít, mentés nélküli elengedésnél a mentett szöveg
  áll vissza. A mentés a szöveg befejezésekor megy (a mező elhagyása: `finishField`); biztonsági mentés a gépelés
  5 mp-es szünetében (`tnPerf.typingIdle`) és a lap háttérbe kerülésekor. (A szünetbeli mentés marad: a felhasználó döntése, 2026-12-13.) Kapcsolat nélkül, más mezőknél (szám, szín,
  választó, link) és példány doboznál marad a gépelés ütemű mentés; `tnPerf.typingLive: false`: mindig az.
- Böngészős próba (2026-12-13, két Chrome, `Tests/Perf/chrome-sync-peer.mjs`; eredmény a mérési naplóban): a 2–7.
  fázis valódi böngészőben működik. Két hibát fogott, javítva: (1) a már átvett különbség WebSocket-kerete nem zárta
  le az élő mozgást (kétszeresen eltolt doboz); (2) a vásznon álló szövegmező csak a szerkesztés végén írt a lapba –
  most a piszkozat a gépelési ütemben (`typingSave`) kerül be és mentődik, a leütés maga nem nyúl a laphoz. Nem élő
  még: a megjegyzés és az egysoros mezők (TODO.md).
- 8. fázis, ahogy elkészült (szinkronellenőrzés):
  - **Ujjlenyomat** (`SheetFingerprint.swift`, `sheet-patch.js` `sheetPrint`): objektumonként a vezetéken utazó
    JSON-alak kanonikus alakjának (rendezett kulcsok, hiányzó mező kihagyva, számok ezredre kerekített egészként,
    feloldott szövegek) FNV-1a kódja, fajta-előtaggal (doboz, vonal, a lap mezői, rajzolási sorrend); a lap kódja ezek
    32 bites összege. A sorszám és a szerver kezelte mezők nem részei.
  - **Szerver:** szobánként a lap ujjlenyomata a mentések különbségeiből frissül (csak a megváltozott objektum kódja
    számolódik), az utolsó 256 sorszám kódja megmarad (a lemaradt kliens a saját sorszámával mérődik). A szobát megkerülő
    változásnál (visszaállítás, külső írás) a következő ellenőrzéskor újraépül.
  - **Kliens:** a hosszú lekérdezés viszi a nyugtázott lap sorszámát és kódját (`check`), amíg a szerver nem igazolta
    (`synced: {revision, code}`); más élő átméretezése alatt és amíg a kódok a háttérben készülnek, nem megy.
    Eltérésnél (`drift`, a válasz nem vár) a szerkesztő csendben újratölti a lapot – a mentetlen helyi módosítások
    megmaradnak –, és a következő kérésben jelenti, mi tért el (`healed`: dobozok, vonalak, lapmezők, sorrend).
  - **Hamis riasztás ellen:** ha a letöltött lap kódja ugyanaz, mint az eltérőnek jelzetté (a két kódoló nem egyezik),
    vagy három egymás utáni javítás után sincs egyezés, az ellenőrzés a munkamenetre kikapcsol; a szerver ugyanarról a
    sorszámról egyszer jelez.
  - **Admin:** az eltérés és a javítás a „Rendszer” lista sorai (a sikertelen mentések mellett), a jelvény
    „szinkronjelzés”-ként nevezi meg.
  - Az eltérés észlelése a hosszú lekérdezés ütemében történik (legfeljebb kb. 12 mp); csak a **nyugtázott** lapot
    nézi, a megjelenítést nem. `tnPerf.syncCheck: false` mellett nincs ellenőrzés.
  - Próbafelület: `tnPerf.syncProbe` (`window.__syncProbe`: állapot, mesterséges eltérés); a két kódoló egyezése a
    valódi lapokon: `Tests/Perf/sync-check-sheets.mjs`.
- Ismert ár: a fogadó minden különbségnél a teljes lapot összefésüli (`rebaseWorksheet`, ezer dobozon kb. 20–30 ms).
  A gépelt szöveg sűrűbb küldése (7. fázis) előtt ezt az érintett objektumokra kell szűkíteni.

## 0. Első mérés (2026-12-13, tájékoztató)

`node-collab-load.mjs`, helyi debug szerver, `test/szinkron/doboz-300` (301 doboz, 106 KB), 5 virtuális résztvevő,
15 mp, kb. 45 mentett mozdulat. Az időadatok debug buildből valók (nem hitelesek), a forgalom és a darabszám igen.

| | régi út (`--full`) | 2. fázis |
|---|---|---|
| teljes lap letöltése | 185 db, 18,5 MB | 5 db (csak megnyitáskor), 0,5 MB |
| más mentése különbségként (WebSocket) | – | 176 db, 42 KB (kb. 240 bájt / db) |
| pótlás a szobanaplóból | – | 62 db, 18 KB |
| mentés (teljes lap fel + válasz) | 113 db, 15,8 MB | 105 db, 14,9 MB |
| jelenléti kérés | 517 db, 0,8 MB | 474 db, 0,7 MB |
| összes forgalom / mentett mozdulat | 783 KB | 370 KB |

Rossz hálózaton (80 ± 40 ms késés, megakadás ~4 mp-enként ≤ 2 mp, 10 WebSocket-bontás 20 mp alatt) a végén minden
résztvevő lapja egyezett a szerverével, teljes letöltés nélkül.

Amit a mérés megmutatott:

- A maradék forgalom szinte mind a **feltöltés** (a teljes lap fel és vissza): ezt a 3. fázis szünteti meg.
- **A mentések kb. 60%-a sorszám-ütközésbe fut** (412: öt résztvevőnél 105 mentésből 61), és a teljes lappal újra megy.
  A 3. fázis objektumonkénti sorszáma ezt megszünteti (más-más dobozt mozgatnak).
- **Minden kijelölés mindenkit felébreszt:** 15 mp alatt 474 jelenléti kérés (kb. 1,6 KB válasz mindegyik). A
  foglalások változását is a WebSocketen kellene szétküldeni (új tétel: 3b fázis).

## 1. Cél és kiindulás

**Cél:** a szerver sok felhasználóval és nagy lapokkal is megbízhatóan, kis terheléssel működjön. Egy tevékenység
(kattintás, mozdítás, gépelés) csak a saját módosítását küldje a szervernek, és a szerver is csak ezt küldje tovább.
A teljes lap csak megnyitáskor, újraszinkronizáláskor és visszaállításkor megy át.

**Ami ma történik** (kódolvasás, 2026-12-12 / 13):

- A szerkesztő minden befejezett módosításnál a **teljes lapot** küldi (`PUT /api/worksheet`, `editor.js commit`):
  húzás és gombnyomás után 70 ms-mal, gépelés közben legfeljebb 2 mp-enként.
- A szerver a teljes lapot ellenőrzi, újrakódolja és a `.thnode` fájlt atomi írással cseréli (`Model.swift write`), a
  választ a teljes lappal adja.
- Mentés után minden résztvevő hosszú lekérdezése felébred (`Room.changed`), mindegyik újra lekéri a jelenlétet
  (`presence`: lapbetöltés, teljes lap összevetése a visszaállítási ponttal), majd a **teljes lapot** letölti
  (`editor.js refresh`).
- A `doboz-1000` próbalap 580 KB: öt résztvevőnél egy apró módosítás kb. 3,5 MB forgalom.
- Egyetlen zár véd minden szobát (`Collaboration.lock`); alatta fut a lap beolvasása és írása (`store.lock`), és
  ugyanezt a zárat a WebSocket-üzenetek a NIO eseményszálon veszik fel.
- Ütközéskezelés: lapszintű sorszám (`revision`, `If-Match`); eltérésnél 412, a kliens letölti a lapot, mezőnként
  összefésül (`collaboration.js rebaseWorksheet`), és újra ment. Azonos mezőnél ma az **utolsó** író nyer.
- Foglalás: a megfogott (kijelölt) egy doboz zárolt, a szerver más módosítását rajta elutasítja (423). A többes
  kijelölés nem foglal (`group`: csak tájékoztató).
- Élő mozgás már van: a megfogott doboz eltolása a WebSocketen megy a `--rate` ütemében (alap 100 ms), a fogadó
  lineárisan simítja (`glideMotion`). Ugyanígy megy az új vonal húzása (`wire`). Átméretezés és csoportos húzás nem megy.

## 2. Döntések (2026-12-13)

1. **Lemezírás: hozzáfűzős napló.** Minden elfogadott módosítás azonnal a naplóba kerül; a teljes lapfájl a szoba
   bezárásakor és a szerver leállásakor íródik. Kiegészítés (a tervező javaslata, 6. szakasz): teljes írás készül akkor
   is, ha a napló nagy vagy régi, és minden fájlszintű művelet előtt.
2. **Ütközés nem foglalt objektumon: objektumonként az első nyer.** A később érkező módosítás azon az objektumon
   elvész, a szerver visszaküldi az érvényes állapotot, a szerkesztő üzenetben jelzi. A nem ütköző objektumok
   módosítása megmarad.
3. **Csoportzár a húzás idejére.** Amíg valaki többes kijelölést húz vagy módosít, a csoport minden tagja foglalt;
   elengedéskor felszabadul.
4. **Élő látvány bővítése:** átméretezés, csoportos húzás, és a gépelt szöveg sűrűbben (kb. fél másodpercenként).
5. **Frissítés eseményre:** kattintás / mozdulat vége azonnal megy; mozgás közben szakaszosan, a `--rate` ütemében
   (alap 100 ms), a fogadónál interpolálva (ez megvan, marad).

A tervező saját döntései (nem kérdés, de felülbírálható):

- A módosítás **feltöltése HTTP-n** megy (megvan hozzá a munkamenet, a CSRF-védelem és a válasz), a **szétküldés a
  meglévő WebSocketen**. WebSocket nélkül a hosszú lekérdezés a tartalék (4.4).
- A szerver az elfogadott állapotot továbbra is a meglévő teljes-lap ellenőrzésen viszi át (`store.update` szabályai:
  érvényesség, példányok, fájlnevek). A módosítás **szállítási forma**, nem új szabályrendszer.
- A régi út (teljes `PUT`) megmarad a szerver belső hívóinak és a mérők összevetéseihez (`node-collab-load.mjs
  --full`); a szerkesztőben a kapcsolója (`tnPerf.sync`) a 9. fázissal megszűnt (2026-12-13).

## 3. A módosítás (patch) formája

Objektumszintű: egy megváltozott doboz vagy vonal a **teljes** új alakjával megy (egy doboz jellemzően 0,3–1 KB).
Mezőszintű küldés csak később, ha a nagy szövegű dobozok gépelése indokolja (8. fázis).

```json
{
  "id": "kliens által adott egyedi azonosító",
  "base": 41,
  "nodes": {"n12": {"id": "n12", "…": "a doboz teljes alakja"}, "n40": null},
  "edges": {"e7": null},
  "fields": {"title": "Új cím", "background": null},
  "order": ["n3", "n12", "…"]
}
```

- `null`: törlés (objektum), illetve a mező törlése (`fields`).
- `base`: a lapsorszám, amelyre a küldő építette.
- `order`: csak akkor, ha a dobozok vagy vonalak sorrendje megváltozott (a tömbsorrend a rajzolási sorrend). Új
  objektum a végére kerül, ehhez nem kell.
- `id`: az ismételt küldés felismeréséhez (időtúllépés utáni újraküldés nem alkalmazódhat kétszer).

A szerver szétküldött kerete ugyanez, `from` → `rev` lánccal: `{"patch": {"from": 41, "rev": 42, "nodes": …}, "by": …}`.
A szétküldött tartalom mindig a szerver saját különbsége (régi lap → elfogadott lap), nem a kliens kérése: így a
szerver által igazított mezők (példányok, fájlnevek, téma javítása) is benne vannak.

Közös mag két nyelven, közös tesztesetekkel (mint a vonalaknál és a táblázatnál):

- Swift: `Sources/ThinkRender/WorksheetPatch.swift` – `diff(régi, új)`, `apply(lap, patch)`.
- JS: `Public/sheet-patch.js` – `diffSheet(alap, mostani)`, `applyPatch(lap, patch)`.
- `Tests/Fixtures/sheet-patch.json`: lap + patch → eredmény; lap A + lap B → patch.

## 4. Működés

### 4.1 Kliens → szerver

- A szerkesztő mentéskor a `baseline` (utolsó nyugtázott lap) és a `board` (mostani) különbségét számolja. A
  szerkesztő műveleteit nem kell egyenként átírni; a visszavonás és a helyi logika változatlan.
- `POST /api/worksheet-patch/<lap>` a meglévő fejlécekkel (CSRF, `X-Worksheet-Client`).
- A mentések továbbra is sorban mennek (`enqueue`), de minden kérés **időkorlátot** kap (10 mp), hogy egy elakadt kérés
  ne állítsa meg a kijelölést és a helyi menüt. Időtúllépés után ugyanaz a patch megy újra, ugyanazzal az `id`-val.

### 4.2 Szerver: elfogadás

1. Jog és foglalás ellenőrzése (mint ma): más által fogott doboz módosítása → az az objektum elutasítva.
2. **Objektumonkénti sorszám:** a szoba számon tartja, melyik objektum melyik lapsorszámnál változott utoljára
   (`touched`, a szoba naplójának kezdetéig visszamenőleg). Ha a patch egy objektuma a `base` óta mástól változott:
   elutasítva (az első nyer).
3. **Hivatkozások:** ha egy vonal közben törölt dobozra mutatna, vagy egy doboz közben törölt konténerbe kerülne, az
   az objektum elutasítva (a szerkesztő meglévő javítása – `rebaseWorksheet` – rendezi, és újra küldi).
4. A maradék alkalmazva a mostani lapra → a meglévő teljes-lap szabályok (`store.update`) → új lap, `rev = előző + 1`.
5. Napló (6. szakasz), szobanapló (az utolsó 500 patch a memóriában), szétküldés.
6. Válasz: `{"rev": 42, "from": 41, "adjusted": {…}, "rejected": {"nodes": {"n9": {…érvényes állapot…}}, …}}`.
   - `adjusted`: amit a szerver másképp mentett, mint ahogy a kliens küldte.
   - `rejected`: az elutasított objektumok érvényes állapota; a szerkesztő ezeken visszaáll (a meglévő `forfeit` út),
     és üzenetet ír.
7. Ha a `base` régebbi, mint a szobanapló kezdete: 409, a kliens teljes lapot kér, a meglévő összefésüléssel
   újraépíti a módosítását, és újra küldi (ez a mai 412-es út, ritka esetre).

### 4.3 Szerver → kliensek

- Az elfogadott különbség a szoba minden más résztvevőjének megy a WebSocketen (olvasóknak is).
- A hosszú lekérdezést a mentés **nem** ébreszti fel annál, akinek él a WebSocketje (ma minden mentés N jelenléti kérést
  és N laptöltést indít).
- A kliens a keretet csak akkor alkalmazza, ha `from` egyezik a saját sorszámával. Előbb érkezett keretet várakoztat;
  ha a hiányzó 1 mp-en belül nem jön meg, pótlást kér.
- Alkalmazás: `latest = applyPatch(baseline, patch)`, utána a mai `refresh` útja (`rebaseWorksheet`), hálózati
  letöltés nélkül.
- Nagyon nagy különbség (a lap felénél több) helyett `reset` jelzés megy, és a kliens a teljes lapot tölti le.

### 4.4 Pótlás és tartalék

- `GET /api/worksheet-changes/<lap>?since=41` → a hiányzó patchek a szobanaplóból, vagy `410`, ha már nem ér vissza
  (ekkor teljes lap).
- WebSocket nélkül (tűzfal, proxy): a hosszú lekérdezés válasza hozza a lapsorszámot; ha nagyobb a sajátnál, a kliens a
  fenti pótlást kéri. Ilyenkor a mentés a hosszú lekérdezést is felébreszti.
- Visszaállítás (visszaállítási pont, mentett állapot): `reset`, teljes lap (ma is így megy, `resetRevision`).

### 4.5 Belső írók

A szerver húsznál több helyen ír teljes lapot (`live.update`: MCP, fájlműveletek, .web, áthelyezés). Ezek maradnak;
a szerver a régi és az új lap különbségét számolja, és azt naplózza, illetve küldi szét.

## 5. Zárak és szálak

- **Szobánkénti zár** a mostani egyetlen `Collaboration.lock` helyett; a szobák jegyzékét külön, rövid zár védi.
- **Élő lap a memóriában:** nyitott szobánál a lap mérvadó példánya a tárolóban él (a `sheetCache` „élő” bejegyzése);
  minden olvasó a tárolón át ezt kapja. A jelenléti kérés nem tölt lapot és nem hasonlít teljes lapot (a
  visszaállítási ponthoz mért „változott-e” eredmény lapsorszámonként egyszer számolódik).
- **Az eseményszálon nincs lemezművelet:** a napló írása szobánkénti soros sorban megy, a szobazár csak memóriát véd.
- A szálkészlet mérete (ma a Vapor alapértéke: magszám) a terheléses mérés alapján állítandó.

## 6. Napló (journal)

- Fájl: a lap mellett `.<lap>.thnode.journal` (rejtett). Soronként egy JSON:
  - első sor: `{"sheet": {"rev": 41, "size": …, "modified": …}}` – a lapfájl állapota a napló indulásakor;
  - utána patchenként: `{"rev": 42, "time": …, "user": …, "patch": {…}}`.
- Írás: hozzáfűzés minden elfogadott patch után; lemezre kényszerítés (`fsync`) legfeljebb másodpercenként.
- **Teljes írás** (a napló beolvad a `.thnode` fájlba, a napló törlődik):
  - a szoba bezárásakor (az utolsó résztvevő távozott) és a szerver leállásakor (a felhasználó döntése);
  - ha a napló 1 MB-nál vagy 500 sornál nagyobb, vagy 10 percnél régebbi (a háttérben; így hosszan nyitott lapnál sem
    nő korlátlanul, és a lapfájl legfeljebb 10 percet késik);
  - fájlszintű művelet előtt: átnevezés, áthelyezés, törlés, lomtár, mentett állapot készítése, csomag / ZIP, másolás.
- **Induláskor / első olvasáskor:** ha van napló, visszajátszás (csak a soron következő `rev` alkalmazódik, a lapfájlnál
  nem újabb sorok kimaradnak), majd teljes írás. A csonka utolsó sor (megszakadt írás) eldobódik.
- **Kívülről módosított lapfájl** (az első sorban rögzített méret / idő nem egyezik): a külső változat érvényes, a
  napló félrekerül (`.journal.stale`), és rendszerjelzés készül (`SystemAlerts`). Helyben ez a `make-demo.py`
  újragenerálásánál fontos: régi napló nem éleszthet fel régi lapot.
- Nyitott szoba nélküli írás (pl. MCP üres lapon): közvetlen teljes írás, napló nélkül (mint ma).

## 7. Élő mozgás

- Marad: a megfogott doboz eltolása és a vonalhúzás a `--rate` ütemében, simítva.
- **A mozgáskeret ne a lapsorszámhoz kötődjön.** Ma a szerver és a fogadó is eldobja a keretet, ha a lapsorszám nem
  egyezik; sűrűbb sorszámváltásnál (más gépel) a húzás akadozna. A fogott dobozt csak a fogója módosíthatja, ezért a
  keret mozdulatsorszámot kap (`g`), és a doboz saját állapotához mérődik. A mozdulat vége után az eltolás a patch
  megérkezéséig a helyén tartja a dobozt (nincs visszaugrás; ez ma is így működik).
- **Átméretezés élőben:** `{"node": id, "g": n, "rect": [x, y, szélesség, magasság]}`, ugyanazzal az ütemmel és
  simítással.
- **Csoportos húzás:** a húzás indulásakor `grab` kérés a tagok listájával (legfeljebb 2000) → a szerver a húzás idejére
  lefoglalja őket. A mozgás egyetlen közös eltolás (`delta`), nem dobozonkénti adat. A húzás **nem vár** a válaszra
  (a megfogás késés nélkül indul, mint ma az egy doboznál); elutasításnál a húzás megszakad, üzenettel. Felszabadul:
  elengedéskor (a patch-csel együtt), kapcsolatbontáskor, tétlenségnél.
- **Gépelt szöveg sűrűbben:** a gépelés közbeni mentés felső korlátja 2 mp-ről 0,5 mp-re csökken (a patch csak a
  szerkesztett dobozt viszi).

## 8. Szinkronellenőrzés

- A `from` → `rev` lánc a kimaradt módosítást magától észreveszi (4.3). Az ellenőrzőkód a **tartalmi** eltérést fogja
  meg (hibás alkalmazás, hibás összefésülés).
- **Tartalom-ujjlenyomat:** objektumonkénti kód kanonikus alakból (rendezett kulcsok; a számok ezredre kerekített
  egészként, hogy a Swift és a JS számformázása ne térjen el), a lap kódja ezek összege. Mindkét oldalon csak a
  megváltozott objektum kódja számolódik újra.
- A kliens a kódját a hosszú lekérdezéssel küldi (kb. 12 mp-enként megy, külön kérés nem kell), a saját sorszámával.
  A szerver az adott sorszám kódjával veti össze.
- Eltérésnél: csendes teljes újratöltés, bejegyzés az Admin „Rendszer” listájába. Ha újratöltés után ugyanannál a
  sorszámnál megint eltér (a két kódoló nem egyezik), az ellenőrzés a munkamenetre kikapcsol, és ezt is naplózza:
  hamis riasztás nem okozhat ismétlődő letöltést.
- A két kódoló egyezését közös tesztesetek ellenőrzik.

## 9. Buktatók

1. **Rajzolási sorrend:** a tömbsorrend számít; a patch `order` mezője viszi, ha változik.
2. **Hivatkozási ütközés:** vonal törölt dobozra, doboz törölt konténerbe, árva csomópont (`pruneJunctions`), példányok
   közös mezői (egy tag módosítása a többit is változtatja, akár más által fogottat is) – 4.2 / 3. pont, tesztesetek.
3. **A szerver által igazított mezők** (`adjusted`): példányok, fájlnév, téma.
4. **Válasz és keretek sorrendje:** a saját mentés HTTP-válasza megelőzheti a korábbi sorszámú WebSocket-keretet; a
   kliens csak a soron következőt alkalmazza (4.3).
5. **Ismételt küldés:** időtúllépés után a patch kétszer érkezhet; az `id` alapján a szerver az előző választ adja.
6. **Visszavonás** más által közben módosított vagy fogott objektumon: elutasítás üzenettel (ma is 423), nem felülírás.
7. **Kapcsolat nélküli szerkesztés** utáni visszatérés: a `base` túl régi → teljes újraszinkron a meglévő
   összefésüléssel. Itt (és csak itt) marad a mezőnkénti összefésülés; a szerver ettől még objektumonként dönt.
8. **Szerver újraindulása:** napló visszajátszása; ha a kliens sorszáma mégis nagyobb a szerverénél, teljes újratöltés,
   a helyi módosítások megtartásával.
9. **Külső fájlmódosítás és a napló** (6. szakasz), a Test projekt újragenerálása.
10. **Fájlidőtől függő gyorsítótárak:** a `ProjectMemo` (oldaltérkép: utolsó szerkesztés), a bélyegkép és az előnézet
    frissessége a fájl / mappa idejét nézi; a napló hozzáfűzése ezt nem változtatja. Élő módosításnál kifejezett
    érvénytelenítés kell.
11. **Biztonsági mentés, kézi másolás:** a lapfájl nyitott szobánál legfeljebb 10 percet késik; a napló rejtett fájl,
    a mentésnek vinnie kell. Az éles szerver mentési módját egyeztetni kell.
12. **Több ablak ugyanazzal a felhasználóval** (`ownSelections`), külön ablakos szövegszerkesztő, fájldoboz `file.rev`:
    a foglalási kivételek az új úton is érvényesek.
13. **Nagy patch** (2000 doboz mozgatása, rendezés, beillesztés): mérete a teljes lapé lehet → `reset` (4.3).
14. **Jogváltozás menet közben** (kijelentkezés, jelszó, befagyasztás): a kapcsolat bontása megvan (`endSession`); a
    patch-végpont minden kérésnél újra ellenőriz.
15. **Kliens és szerver alakja eltér** (`encodeWorksheet` / `decodeWorksheet`, alapértékek): a közös tesztesetek és a
    8. szakasz ellenőrzése fogja meg.
16. **Húzás indulási késése** (legfontosabb teljesítménymutató): a `grab` és a patch számítása nem kerülhet a megfogás
    útjába; a különbség számítása nagy lapon mérendő (`chrome-dragdelay.mjs`).
17. **Nagy szövegű doboz gépelése:** a teljes doboz megy fél másodpercenként; ha ez sok, mezőszintű küldés kell.
18. **MCP és a szerkesztő egyszerre:** az MCP teljes lapot ír; a szerver különbséget képez, az objektumonkénti sorszám
    az MCP írásaira is érvényes.

## 10. Fázisok

Minden fázis önállóan működik és mérhető; a régi út a 9. fázisig megmarad.

| # | Fázis | Tartalom | Kész, ha |
|---|-------|----------|----------|
| 0 | Mérőszkript | `Tests/Perf/node-collab-load.mjs`: N virtuális résztvevő (böngésző nélkül): kurzor, kijelölés, mentés; forgalom és körútidő (átlag, 95%, legnagyobb), a késleltető proxyn át is | megvan a mai állapot száma `doboz-300` és `doboz-1000` lapon, 2 / 5 / 10 résztvevővel |
| 1 | Közös patch-mag | `WorksheetPatch.swift`, `sheet-patch.js`, közös tesztesetek; viselkedés nem változik | Swift- és JS-tesztek zöldek ugyanazon az eseteken |
| 2 | Kiküldés különbségként | szobanapló, `patch` keret a WebSocketen, pótlás-végpont, a kliens hálózat nélkül alkalmaz; a mentés nem ébreszt hosszú lekérdezést; kérések időkorlátja | a többieknél nincs teljes letöltés; konvergencia-teszt zöld |
| 3 | Feltöltés különbségként | `POST /api/worksheet-patch`, objektumonként az első nyer (a szobanapló szerint), válasz: különbséglánc + `rejected`, ismétlésvédelem (`id`), időkorlát és újraküldés | a mentés forgalma KB-os; ütközéstesztek zöldek |
| 3b | Jelenlét a WebSocketen | a foglalás / elengedés kis keretként megy a többieknek; a kijelölés nem ébreszti fel mindenki hosszú lekérdezését | a jelenléti kérések száma nem nő a résztvevők számával |
| 4 | Élő lap, szobazár, napló | memóriában élő lap, szobánkénti zár, napló és teljes írás, visszajátszás, külső módosítás kezelése | a jelenléti kérés nem olvas lemezt; összeomlás-teszt (megszakított szerver) adatvesztés nélkül |
| 5 | Csoportzár és élő csoportos húzás | `grab`, közös eltolás, a mozgáskeret leválasztása a lapsorszámról | két kliensnél a csoport élőben mozog, más nem módosíthatja |
| 6 | Élő átméretezés | `rect` keret, simítás | a többieknél húzás közben látszik |
| 7 | Gépelt szöveg sűrűbben | 0,5 mp-es korlát | a többieknél fél másodpercen belül látszik |
| 8 | Szinkronellenőrzés | tartalom-ujjlenyomat két nyelven, öngyógyítás, Admin-napló | mesterségesen elrontott kliens magától helyreáll |
| 9 | Takarítás (kész, 2026-12-13) | a szerkesztő régi útja (teljes `PUT`, minden változásnál teljes letöltés) megszűnt, a `tnPerf.sync` kapcsoló törölve. A teljes letöltés (`refresh`) csak helyreállításra marad: a napló nem ér vissza (410), a lapot kicserélték, szinkroneltérés, 409 / 423. A szerver `PUT` útvonala marad (belső hívók, mérők). | a kapcsoló törölve |

A 4. fázis hat leginkább a 2026-12-12-én jelentett beakadásra (BUGS.md); a 2. és 3. a forgalmat csökkenti.

## 11. Tesztek és mérés

- **Egységtesztek (Swift):** `diff` / `apply` körút, ütközés (az első nyer), hivatkozási ütközés, példányok, ismételt
  küldés, napló visszajátszása, csonka sor, külső módosítás, teljes írás a szoba bezárásakor.
- **Egységtesztek (JS, `Tests/Editor`):** `diffSheet` / `applyPatch` a közös eseteken, sorrendváltozás, várakoztatott
  keretek.
- **Konvergencia-teszt (Node, böngésző nélkül):** több virtuális kliens véletlen műveletsort küld; a végén a szerver
  lapja és minden kliens lapja megegyezik. Ez a legfontosabb biztosíték.
- **Rossz hálózat helyben:** a `chrome-latency.mjs` késleltető proxyja önálló eszközzé bővül (0. fázis): késés és
  szórás mellett véletlen 1–3 mp-es megakadás, sávszélesség-korlát, a WebSocket időnkénti bontása. A konvergencia-teszt
  és a valódi böngészők is ezen át futtathatók.
- **Valódi hálózat (Fedora szerver, csak engedéllyel):** ugyanaz a virtuális résztvevős szkript a Macről a távoli
  szerver egy próbaprojektjén; második nézőpontnak mobilnetes megosztás. Mesterséges rontás a szerveren `tc netem`-mel
  (késés, szórás, csomagvesztés a csatolón): ez a TCP újraküldéseit is előhozza, amit a helyi proxy nem tud.
- **Böngészős próbák** (csak kérésre): `chrome-latency.mjs`, `chrome-undo-peer.mjs`, `chrome-draw-peer.mjs`, és minden
  érintő változás után `chrome-dragdelay.mjs`.
- **Mérőszámok fázisonként:** forgalom módosításonként (bájt), a kijelölés körútideje, a mentés körútideje, a szerver
  processzorideje módosításonként, 2 / 5 / 10 résztvevőnél.

## 12. Nyitott kérdések

- Az éles szerver biztonsági mentése hogyan készül (fájlmásolás?), viszi-e a rejtett naplófájlokat.
- A szobanapló hossza (500 patch) és a napló korlátai (1 MB, 10 perc) mérés után véglegesítendők.
- Kell-e a szerveres lassúság- és zárnapló (a 2026-12-12-i javaslat) a 4. fázis előtt, hogy a beakadás oka
  bizonyítva legyen, vagy elég a 0. fázis mérőszkriptje.
