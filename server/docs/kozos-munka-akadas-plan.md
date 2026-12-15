# Beakadások közös munkánál – okok és javaslatok (tanulmány, 2026-12-15)

**Állapot:** az 1., 2., 3. és 5. javaslat elkészült (2026-12-15), böngészőben két felhasználóval még nincs kipróbálva; a többi
nyitott. Az alábbi leírás a javítás előtti állapotot mutatja. A felhasználó jelzése: közös munkánál beakad a szerkesztő; konténerből
`.json` készítésekor nagyon akadozott (pár soros fájlnál is); `.web` doboz mozgatásakor és belső kattintásakor hosszú
akadások vannak.

**Mennyire biztos?** Minden tétel a kód olvasásából származik, böngészőben nincs mérve. Ahol mérés vagy próba is van,
ott ez szerepel. A „feltevés” szó jelzi, ahol az ok lehetséges, de nem igazolt.

## Rövid válasz: miért nem a háttérben?

Háttérszála ma csak a vonalvezetésnek és a rendezésnek van (`layout-worker.js`, editor.js:2484). A struktúra-konténer
minden lépése (a dobozokból forrás, a forrásból dobozok, elrendezés) a főszálon fut (editor.js:10391–10490). Pár soros
fájlnál azonban maga a számolás kicsi: a fő gyanúsított az, amit utána elindít (1–3. pont). Ezért a háttérszál önmagában
nem szüntetné meg az akadást.

## A) Konténer ↔ .json

1. **Struktúra-konténeres lapon kikapcsol a szinkron gyors útja** (editor.js `adoptScoped`:
   `raw.nodes.some(node => node.structure)` → teljes összefésülés). Egyetlen ilyen konténer miatt a lap **minden**
   mentése és **minden** másoktól érkező változás a teljes lapot másolja és fésüli össze, akkor is, ha máshol történt.
   Korábbi mérés Node-ban, Vue nélkül (szinkron-meresek-plan.md): 1000 doboznál 21 ms a 0,13 helyett, 300-nál 6,3 ms a
   0,06 helyett változásonként; a valódi lapon ennél több. A kizárás oka, hogy a távolról jött forrásváltozatokat
   (`remoteStructureTexts`) csak a teljes út jegyzi fel.
2. **Egy belső módosítás két teljes kör.** Node-próba (időmérés nélkül, 3 dobozos konténer): a `.json` elkészítése nem
   rendez át semmit; az első szövegmódosítás viszont 1 fájlírást, 1 teljes újragenerálást és 2 lapmódosítást ad, és
   **mind a 3 doboz elmozdult** (a kézi elrendezést a generált váltja). A két lapmódosítás két mentés, két visszavonási
   lépés, két vonalvezetés-kérés (`modified()` → … → `regenerateStructure(id, true) || modified()`, editor.js:10468).
   A megnőtt konténer a szomszédait is eltolja (`pushStructureNeighbours`), azok vonalai is újravezetődnek.
3. **A készítés lépései egymásra várnak** (`saveStructureAs`, editor.js:10581): modul betöltése → feltöltés a szerverre →
   doboz és vonal → mentés. Közben a doboz megfogása a mentés mögé kerül a sorban (C/1).
4. **Régi szövegből visszaírás két felhasználónál** (a kódból, nem kipróbálva). Ha a másik kliens már megkapta az új
   dobozokat, de az új fájlszöveg még töltődik, a `chartText` a **régi** szöveget adja (`lastFileTexts`). Ha ilyenkor
   bármit módosít a lapon, a konténert a régi szövegből újragenerálja és elmenti; aztán az új szövegből megint. Ez
   oda-vissza ugrást és fölösleges köröket ad, rövid időre a másik módosítását is visszaállíthatja.

## B) .web doboz

Safariban az oldal a szerkesztővel közös szálon fut (PERF.md): amit az oldal számol, az a szerkesztőt is megállítja.

1. **A „tétlen a felhasználó” figyelő nem látja az oldalon belüli munkát** (editor.js:11135). Csak a szerkesztő ablakának
   egér-, görgő- és billentyűeseményeit nézi; az iframe-ben kattintó, gépelő felhasználó neki tétlen. Ezért 0,6–2,5 mp
   után **éppen a használat közben** indulhat el egy képkészítés a főszálon (`autoSnapshot`, `refreshLocalView`,
   `captureLocalView`; a kód megjegyzése szerint fél másodperctől ~1 mp-ig tart). Belső linkre kattintva az oldal újra
   betöltődik, és ha a doboznak nincs érvényes képe, ez az automatikus képkészítést is elindítja. A legvalószínűbb ok a
   belső kattintás akadására.
2. **Lenyomáskor és elengedéskor az oldal megáll, majd egyszerre indul újra** (web-bridge.js `freeze`): lenyomáskor
   minden animációt bejár és megállít vagy a végére ugrat (stílus-újraszámolás), elengedéskor minden visszatartott
   időzítőt és képkocka-kérést egyszerre enged el. Animált oldalnál ez a húzás elején és végén akadás.
3. **A megállított oldal sem áll teljesen:** a 100 ms-nál hosszabb és a 0 ms-os időzítők, valamint a hálózati válaszok
   tovább futnak, a húzás alatt is.
4. **Elengedéskor indul a betöltés:** ha a doboz ablaka még nem töltődött be, a kiosztás (`allocateLive`) a húzás végén
   indítja el.
5. **Más felhasználó kattintása nálunk is oldalt tölt** (`receiveWebNav` → `applyWebNav`): ha a másik a fogott `.web`
   dobozban linkre kattint, a mi ablakunk azonnal betölti az új oldalt, akkor is, ha mi éppen húzunk vagy pásztázunk.
   Ugyanez a `.web` frissítésénél (`webContentChanged`): minden érintett ablak egyszerre töltődik újra.
6. **Tétlenségi átvétel** (a kódból): az oldalon belüli gépelés nem jut el a szerverhez tevékenységként
   (collaboration.js `noteActivity` is csak a szerkesztő eseményeit figyeli). Aki 1 percnél tovább csak gépel egy
   `.web` oldalban, attól a doboz elvehető. Az egérmozgás a közös kurzoron át számít, ha az be van kapcsolva.

## C) Több felhasználó – szerkesztő

1. **Egyetlen sor mindenre** (editor.js `enqueue`): a saját mentés, a kijelölés (foglalás), a mások változásainak átvétele
   és a pótló letöltés egymás után fut, és a sor a **hálózati válaszokat is megvárja** (mentés: legfeljebb 20 mp, 4
   próbálkozás). Lassú mentés alatt a többiek változása nem jelenik meg, a frissen megfogott doboz foglalása nem jön meg.
   Az egyszerű húzás ilyenkor is elindul (optimista indulás), de az átméretezés és az elengedés véglegesítése vár. Ez
   „beragadásnak” látszik, miközben a főszál szabad.
2. **Mások mozgása a teljes lapot végignézi** (`syncUi`, editor.js:15582): minden beérkező mozgáskeret (alapból
   10 / mp / húzó felhasználó) az összes dobozt és vonalat bejárja, mert a `motions` is a függősége. Több húzó
   felhasználónál ez összeadódik.
3. **Más átméretezése képkockánként a modellbe ír** (`stepRects` → `applyRect`): minden, a dobozok helyére figyelő
   számítás képkockánként fut.
4. **Új vagy törölt doboz, vonal** mindig a teljes összefésülést futtatja (A/1 költsége), struktúra nélkül is.

## D) Több felhasználó – szerver

Ezek nem fagyasztják a böngészőt, de a C/1 sor miatt várakozásként érződnek.

1. **Közös tárolózár, előtte kiírással** (`StoreLock.withLock`, Model.swift:5664): szinte minden nem forró művelet (például a
   `.web` oldal minden egyes fájljának kiadása, `webAsset`) előbb **minden** szerkesztett lapot teljesen kiír. A nehéz
   rész záron kívül van, de egy közös kapun (`flushGate`) sorba áll. Ha valaki szerkeszt, miközben más sokfájlos `.web`
   oldalt tölt, a kiírás újra és újra megtörténik.
2. **A `.json` mentése a választ késlelteti** (Server.swift:2785, `touchFileUsers`): a fájl után végigkeresi, mely lapok
   használják; a projekt használati jegyzéke a mappa változása után újraépül a közös zár alatt.
3. **Egy hosszú tárolóművelet** (nagy `.web` cseréje, lomtár ürítése) minden lap mentését megállítja, amíg a zárat tartja.

## Javaslatok, sorrendben

| # | Javítás | Mire hat | Kockázat |
|---|---|---|---|
| 1 | Gyors út struktúra-konténeres lapon is: a távoli forrásváltozat feljegyzése a szűkített útba; teljes út csak akkor, ha a változás a konténert vagy a tartalmát érinti | A/1, minden mentés és távoli változás az ilyen lapokon | kicsi |
| 2 | Az iframe-en belüli tevékenység jelzése a hídból (kattintás, billentyű, görgetés; ritkítva): a tétlenségfigyelő és a szerver is megkapja; interaktív ablak mellett nincs képkészítés | B/1, B/6 | kicsi |
| 3 | Más felhasználó oldalváltása és a `.web` frissítése megvárja a saját mozdulat végét; újratöltés egyesével | B/5 | kicsi |
| 4 | Egy módosítás = egy kör: a visszaírás és az újragenerálás egy mentésbe és egy visszavonási lépésbe kerül | A/2 | közepes |
| 5 | Amíg az új fájlszöveg nem töltődött be, a konténer nem szinkronizál (nem a régi szövegből) | A/4 | kicsi |
| 6 | A struktúra számolása a háttérszálra (a modul Node-ban is fut, DOM nélkül), az eredményből csak a megváltozott dobozok íródnak | A, nagy forrásoknál | közepes |
| 7 | `syncUi`: a mások mozgása külön, csak a mozgó dobozokra | C/2 | közepes |
| 8 | A sor bontása: mások változásának átvétele ne várjon a saját mentés hálózati válaszára | C/1 | **nagy** (az ütközéskezelés alapja), külön terv kell |
| 9 | Szerver: a `.web` fájlok kiadása ne írassa ki a lapokat; a `.json` mentés válasza ne várja meg a többi lap frissítését | D/1, D/2 | közepes |
| 10 | Az oldal fokozatos újraindítása elengedéskor (időzítők elosztva) | B/2 | közepes |

Az 1–3. és az 5. pont kicsi, egymástól független, és a jelzett három panasz mindegyikére hat: ezek készültek el elsőként.

## Mit kell mérni (a felhasználó jelzése után)

- Chrome-nyomkövetés (`chrome-trace.mjs`, `chrome-structure-sync.mjs`): `.json` készítése és az első módosítás, kis
  lapon és p1000-en – mennyi a számolás, az összefésülés, a festés.
- Safari: kattintás és linkváltás `.web` dobozban, közben indul-e képkészítés (B/1).
- Két résztvevő (`virtual-client.mjs`): húzás közben a másik oldalt vált a `.web` dobozban (B/5); régi szöveges
  visszaírás (A/4).
- Szerver: `THINKNODES_LOCK_LOG=50`, közben sokfájlos `.web` oldal betöltése (D/1).
