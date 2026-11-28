# ThinkNodes – internetbiztonsági és működési audit

2026-11-28 · Helyi forrásállapot: `299a9ec`. A vizsgálat a böngészőtől a Vapor-útvonalakon át a fájlrendszerig követi a hozzáférést és az adatkezelést. Az éles proxy, tűzfal és telepített bináris beállításai, valamint a függőségek aktuális CVE-státusza ellenőrizetlen. A kódhelyek a `server/` mappához viszonyítottak.

## Internetbiztonság – server/Public

- **F1 · Közepes · Egy résztvevő mások böngészőjét is lelassíthatja.** A filctoll pontkorlátja mellett a befejezetlen vonások száma korlátlan. A kliens minden frissítéskor bejárja a gyűjteményt. A szerver küldési kvóta nélkül továbbítja az üzeneteket a szoba összes résztvevőjének. `Public/laser.js:49–79,160–186,198–207`, `Sources/ThinkNodes/Collaboration.swift:471–485`.
- **F2 · Alacsony · Keresési előzmény marad a megosztott gépen.** A szerkesztő az utolsó tíz keresést felhasználónévvel együtt tartós böngészőtárban hagyja. Kijelentkezés után ugyanabban a böngészőprofilban visszaolvashatók. `Public/editor.js:1275–1282,7222–7224`.

## Internetbiztonság – server/Sources

| Súly | Megállapítás és következmény | Kódhely a `Sources/` alatt |
|---|---|---|
| **Magas** | **B7 · Memóriafoglalás hitelesítés előtt.** A Vapor a teljes csomagfeltöltést 200 MB-ig, a webarchívumot 100 MB-ig gyűjti memóriába, mielőtt a kezelő jogosultságot vizsgál. Előtétkorlát hiányában párhuzamos névtelen kérések kimeríthetik a memóriát. | `ThinkNodes/Server.swift:1041–1055,1086–1097` |
| **Közepes** | **B8 · Korlátlan jelszópróbák.** A bejelentkezés és a dokumentumfeloldás útvonalain nincs alkalmazásszintű próbálkozási korlát. A jelszótalálgatás mellett a hash-ellenőrzés a szerver processzorát is terheli. | `ThinkNodes/Server.swift:479–490,890–913` |
| **Közepes** | **B9 · Korlátlan előnézeti tárhely.** Minden új URL lemezbejegyzést kap, sikertelen letöltés után is. A hétnapos időkorlát csak a frissítést vezérli. Nyitott webhelyen a gyorsítótár névtelenül növelhető. | `ThinkNodes/LinkPreview.swift:25–76` |
| **Közepes** | **B10 · Chatüzenet kijelentkezés után.** A kijelentkezés bontja a Log kapcsolatát, de a munkalap socketjén a chat a tárolt résztvevőnév alapján továbbít. A résztvevő eltávolításáig új üzenet tartalma is kijuthat. | `ThinkNodes/Server.swift:499–504,699–701`, `ThinkNodes/Collaboration.swift:153–164,612–625` |
| **Közepes** | **B11 · Export letölthető jogvisszavonás után.** Az előkészített ZIP letöltése csak a készítő fióknevét ellenőrzi. A projektjogot és az egyórás lejáratot nem vizsgálja. A fájl a következő takarításig hozzáférhető maradhat. | `ThinkCore/ProjectPackage.swift:291–304,348–367`, `ThinkNodes/Server.swift:986–996` |

## Egységes rendszerszintű értékelés

1. **A hozzáférés visszavonása** (B10–B11). A munkalap-socketeket és az előkészített letöltéseket is érje el a visszavonás.
2. **A szolgáltatás elérhetőségét kis jogosultságú kliens is veszélyeztetheti** (F1, B7–B9). Elsőként a hitelesítés előtti feltöltési memóriafoglalást érdemes megszüntetni.
3. **HTTPS-előtét mögött a backend HTTP-módja gyengíti a védelmet.** Ha a TLS-t a proxy zárja le, a Vapor a saját kapcsolata alapján elhagyja a munkamenetsüti `Secure` jelzőjét. A zárt prezentáció eszközfájljaihoz a kiszivárgott bérleti URL önmagában elegendő lehet akár nyolc óráig, amíg a munkamenet és a jogosultság él. A telepítés tényleges TLS-topológiája helyben nem igazolható. `Sources/ThinkNodes/Server.swift:347–354,1553–1567`, `Sources/ThinkCore/WebPresentation.swift:330–346`.
4. **A hálózaton elérhető tesztmód teljes adminhozzáférést ad.** A `--test` alapból minden IPv4-interfészen figyel. Különösen veszélyes megosztott hálózaton vagy értékes adatmappával. A mellékelt éles unit normál módban indul. `Sources/ThinkNodes/Launch.swift:20–24,101–106`, `Sources/ThinkNodes/Server.swift:33,78,180–188`, `deploy/daemon.sh:122`.

## Működési hibák

- **Párhuzamos szövegfájlmentéskor régi tartalom kerülhet vissza.** A fájlcsere és a lap revíziójának mentése külön művelet. Ütközéskor a vesztes kérés visszaírhatja a régi fájlt a sikeresen mentett új változatra. `Sources/ThinkNodes/Server.swift:1271–1288`.
- **Megszakadt válasznál elveszhet a kész import.** Lezáráskor a szerver törli a feltöltés azonosítóját. Ha a sikeres válasz elvész, a kliens ugyanazzal az azonosítóval ismétel, és az elkészült import tokenjét már nem kapja meg. `Public/package.js:280–285`, `Sources/ThinkCore/ProjectPackage.swift:694–701`.
- **Külön fiókok olvasottsága összekeveredik.** A chat az utolsó olvasás idejét csak a lap útvonalához köti. Közös böngészőprofilban az egyik fiók olvasása a másiknál is eltüntethet olvasatlan jelzéseket. `Public/chat.js:20–25`.
- **Adminűrlap frissítésekor elveszhet a be nem küldött módosítás.** Az élő frissítés csak a kitöltött jelszómezőket védi. Egy másik admin változtatásakor a teljes panel cseréje törölheti a készülő e-mail- vagy jogosultságmódosítást. `Public/admin-avatars.js:15–27`, `Public/page-updates.js:10–15`.

## Teljesítmény – javítási sorrend

| Sorrend | Hol jelentkezik a költség? | Javaslat és ellenőrzés |
|---|---|---|
| 1. Közös szerkesztés | A jelenlét lekérdezése a szobák közös zárja alatt tölti a lapot, ellenőrzi a csatolmányokat és ismét lekéri a hozzáférést. A várakozó kérés ébredéskor újra végigmegy ezen. Egy fájlokkal teli lap más szobákat is várakoztathat. `Sources/ThinkNodes/Collaboration.swift:207–218`, `Sources/ThinkNodes/Server.swift:652–657`, `Sources/ThinkCore/Model.swift:1776–1799`. | Változatlan lapnál legyen elegendő a revízió és az aktuális jogosultság lekérése. A fájlegyeztetést változáshoz kell kötni, a kívülről bemásolt fájlokat és a lejáró feltöltéseket is figyelembe véve. Két külön szobában mérendő a záron töltött idő és a válaszidő 95. percentilise. |
| 2. Nagy struktúrák a vásznon | Elengedéskor az átfedésvizsgálat minden adatkapcsolatos konténerhez végignézi a lap dobozait. 50 ilyen konténer és 1000 elem esetén ez egy újraszámoláskor 50 000 jelöltvizsgálat. `Public/editor.js:961–982`. | A jelöltek keresése a közeli dobozokra szűkíthető térbeli indexszel. A költséget az elengedés és a következő kirajzolt képkocka között érdemes mérni, struktúrákat tartalmazó lapon. |
| 3. Hosszú Markdown-szöveg | A pontos sorközök számításakor a kód minden új kezdősornál végigszűri a korábbi végsorokat. A szöveg API-ján ez szinkron kéréskezelőben fut. `Sources/ThinkCore/Rendering.swift:31–50`, `Sources/ThinkNodes/Server.swift:771–776`. | A korábbi végsorok rendezett indexéből kérhető le a legközelebbi kisebb érték. |
| 4. Több grafikon azonos adatforrásból | A megtekintő vászonfrissítéskor grafikononként újra lekéri és feldolgozza a forrást. `Public/viewer.js:76–89,514–516`. | Egy rajzolási körön belül az azonos URL-t egyszer kell lekérni, az azonos típussal és fájlnévvel értelmezett sorokat pedig megosztani. Három ilyen grafikonnál három helyett egy kérés és egy feldolgozás elegendő. |
| 5. Hosszú chatelőzmény | Az utolsó 200 üzenethez a teljes naplófájl dekódolása a tároló közös zárja alatt fut. `Sources/ThinkCore/Chat.swift:44–58`. | Blokkonként a fájl végétől olvasni 200 érvényes üzenetig. Hosszú előzménynél a beolvasott bájtok és a zártartási idő mutatja a nyereséget. |
| 6. Fájlok és export | A kódelőnézet a teljes mellékletet beolvassa a megjelenített elejéhez. Az SVG-export a teljes belső választ összegyűjti a beágyazási mérethatár ellenőrzése előtt. `Sources/ThinkNodes/Server.swift:1380–1385,1713–1719`. | Előnézethez UTF-8 karakterhatáron lezárt előtagot olvasni, exportnál már a stream olvasásakor érvényesíteni a bájtkeretet. Nagy mellékletnél a folyamat csúcsmemóriája a mérőszám. |
