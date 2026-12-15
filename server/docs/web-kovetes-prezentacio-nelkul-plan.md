# Élő `.web` doboz követése prezentációs mód nélkül (terv, 2026-12-15)

**Állapot:** az 1–3. fázis megírva (2026-12-15); a 4. fázis (eltérés jelzése) a próbák után döntendő el, a `TODO.md`-ben. Egységtesztek: `Tests/Editor/web-bridge.mjs`,
`web-live.mjs`, `CollaborationTests.liveWebActsFollowTheHolder`. Valódi böngészőben kipróbálva (2026-12-15): két
felhasználó Chrome-ban, vendég követő, Safari vezetőként és követőként (`projects/test/web-kovetes`). A követő húzása / pásztázása közbeni terhelés nincs megmérve.

**Döntések:** alapból közös; **a vendégek a begépelt szöveget is látják** (felhasználói döntés); külső szkriptű oldalnál
előadás nélkül csak az aloldal és a görgetés megy át.

**Ami a tervhez képest más:**

- A követőnél a lejátszás után 3 mp-ig az író kérések (POST stb., `sendBeacon`, WebSocket-üzenet) nem mennek ki. Ok: a lenti
  feltevés, hogy csak külső szkriptű oldal küldhet kifelé, téves; minden jóváhagyott oldal küldhet kérést `https:` címre.
- A lejátszás nem viszi el a fókuszt: a követő közben máshol gépelhet. A `showModal()` ablakot lejátszáskor átmeneti `inert` tartja
  vissza (Chrome-ban és Safariban ellenőrizve). Az Esc is átmegy, és a követőnél bezárja a felugró ablakot: a szintetikus
  billentyűre a böngésző ezt magától nem teszi.
- A lejátszott Backspace / Delete korábban prezentációban a követőnél a dobozt törölhette volna; javítva.
- Az oldal a saját újratöltődését okozó művelet (pl. „Új játék”) után nem játszódik elölről, különben körbe-körbe töltene.
- Az elengedés előtti utolsó gépelt érték 1 mp-ig még átmegy, ha a dobozt más nem fogta meg.
- Betelt naplónál a későn érkező az oldalt és a görgetést kapja, a műveleteket nem; a dobozán „Nem teljes állapot” áll.
- A kapcsoló mezője `webShared`: `true`, `false`, vagy hiányzik (automatikus: közös, külső szkriptű oldalnál saját). MCP:
  `web_sharing` (`on` / `off` / `auto`), parancs: `/közöshasználat`. Átváltáskor a korábbi műveletek a szerverről is törlődnek.
  Saját állapotnál az aloldal és az oldal görgetése tovább követ. Előadásban a kapcsoló nem számít.
- Belső görgethető elemnél csak a felhasználó görgetése megy át (görgő, érintés, húzott sáv, billentyű), az oldal magától
  mozgó része nem.

**Cél:** ha valaki egy kijelölt `.web` dobozban dolgozik (kattint, gépel, menüt nyit), a többi szerkesztőnél ugyanaz a
doboz ugyanazt mutassa, külön prezentáció indítása nélkül.

**Korábbi döntés, amelyet ez módosít:** 2026-12-04-én az volt a döntés, hogy a belső műveletek csak prezentációs módban
mennek át, közös szerkesztésnél mindenkinek a saját állapota marad (`web-kep-ujragondolas-plan.md` „Előadás”).

## Mi van ma?

| | Prezentáció | Közös szerkesztés |
|---|---|---|
| Aloldal, görgetés (`webNav`) | átmegy | átmegy a dobozt fogó felhasználótól |
| Kattintás, mező értéke, billentyű (`webAct`) | átmegy, a követő oldalán lejátszódik (`replay`) | **nem megy át** |
| A követő ablaka | fut | betöltve, de megállítva (`freeze`) |
| Szerver | az előadótól mindent továbbít | csak `webNav`-ot továbbít, csak a doboz fogójától |

Az építőkockák tehát megvannak. Négy dolog hiányzik: a fogó oldala nem küld műveletet, a szerver nem engedi át, a
többiek szerkesztője eldobja, és a megállított ablakban a lejátszott művelet hatása részben nem látszana (a
képkocka-visszahívások, az 1–100 ms-os és az ismétlődő időzítők várnak).

## Választható utak

| | A) Műveletek lejátszása (javasolt) | B) A kész oldal tükrözése | C) Képsorozat |
|---|---|---|---|
| Elv | a követő oldala ugyanazt a kattintást kapja | a fogó oldala a DOM változásait küldi, a követőnél szkript nélküli másolat látszik | a fogó képet küld |
| Pontosság | jó, ha az oldal ugyanarra a műveletre ugyanúgy reagál; véletlen, idő, külső adat esetén eltérhet | pontos (a canvas és a videó külön eset) | pontos |
| Mellékhatás | az oldal kérései **minden követőnél** is elindulnak | nincs | nincs |
| Költség | kicsi forgalom, a követő oldala is dolgozik | nagyobb forgalom, sok új kód | a képkészítés a fogó főszálát fél–egy mp-re megállítja |
| Új kód | kevés, a prezentáció már ezt használja | sok | közepes |

**Javaslat: A.** A B akkor jön szóba, ha a próbák szerint a fontos oldalaknál gyakori az eltérés. A C az akadás miatt kiesik.

## Működés (A út)

1. **Ki vezet?** Mindig a dobozt fogó (kijelölő) szerkesztő. Egy dobozt egyszerre egy ember foghat, ezért két vezető nem
   lehet. Futó prezentációnál a mai szabály érvényes.
2. **Küldés.** A fogott doboz hídja a mai `lead` jelzést kapja, és elengedéskor leáll. A gépelés mezőnként legfeljebb
   100 ms-onként megy, mindig a legutolsó értékkel. Az Enter, a kattintás és az elengedés előtt a függő érték előbb elmegy.
3. **Linkre kattintás nem megy át műveletként.** Az oldalváltást ma is a `webNav` viszi. Ha a kattintás is lejátszódna, a
   követő kétszer töltené be az új oldalt. Ez a prezentációban is javítandó.
4. **Szerver.** A `webAct` ugyanazzal a feltétellel mehet át, mint ma a `webNav`: a küldő nem csak néző, és ő fogja a
   dobozt. Felhasználónként darabkorlát kell (a lézerhez hasonlóan); ma ezeknél a kereteknél nincs.
5. **Fogadás.** A művelet csak akkor játszódik le, ha a doboz nálunk nem fogott, az ablak betöltött, és a követő ugyanazon
   az aloldalon áll. Ehhez a keret az aloldal útvonalát is viszi. Eltérésnél a művelet nem vész el: megvárja az oldalváltást.
6. **A megállított ablak rövid időre elindul.** Minden lejátszott művelet után kb. 1,5 mp-ig fut, aztán újra megáll. Így a
   menü kinyílása végigmegy, de a folyamatosan animált oldal nem terheli tartósan a követő gépét.
7. **Saját mozdulat alatt semmi nem fut.** Húzás, pásztázás, nagyítás közben a műveletek sorba állnak, és a végén,
   sorrendben játszódnak le (a mai javítás `liveBusy` / `releaseHeld` útja bővül). 200 műveletnél hosszabb sornál a követő
   inkább újratölt és a napló szerint áll be.
8. **Később érkező vagy újratöltött ablak.** A szerver dobozonként a memóriában őrzi az aktuális aloldalon végzett
   műveleteket (legfeljebb 200 művelet, 64 KB). A napló oldalváltáskor, `.web` frissítésekor és a szoba kiürülésekor törlődik. Az újonnan
   betöltött ablak ebből áll be. Ha a napló betelt, a követő a kezdő állapotot és egy „Nem teljes állapot” jelzést kap.
9. **Elengedés után** a követőknél az állapot marad, ahogy ma az aloldal és a görgetés is. A következő fogó a saját
   ablakából folytatja.
10. **Újraszinkronizálás** gomb a doboz helyi menüjében: a fogó kéri, a többiek újratöltenek és a napló szerint beállnak.

## Adatvédelem és mellékhatások

- **A mezőbe írt szöveg a lap minden nézőjéhez eljut,** publikus projektben a vendégekhez is. A jelszó- és fájlmező ma sem
  megy át. Ehhez jön a kártyaadat és az egyszer használatos kód (`autocomplete="cc-*"`, `one-time-code`), valamint minden
  olyan elem, amelyet az oldal készítője `data-tn-private` jellel kizár.
- **Többszörös kérés.** Ha az oldal egy gombra adatot küld egy külső szolgáltatásnak, az öt nézőnél hatszor történik meg. Ez
  csak engedélyezett külső szkriptű oldalnál lehetséges (a tartalmi szabály másnál nem enged külső kérést), a natív
  űrlapküldés pedig mindenhol tiltott. Ezért az ilyen oldalon a követés alapból ki legyen kapcsolva.
- **Biztonság.** A lejátszás a homokozóban fut, a szerkesztőhöz és a bejelentkezéshez nem fér hozzá. A keret alakját és
  méretét a kliens és a szerver is ellenőrzi, mint ma. Lejátszott művelet nem indul tovább (`isTrusted` hamis).

## Kapcsoló

Dobozonként egy beállítás a helyi menüben: **„Közös használat”** (mindenki ugyanazt látja) vagy **„Saját állapot”** (a mai
működés). Alap: közös, külső szkriptű oldalnál saját. Keresőparancs és az MCP-eszköz mezője is kell hozzá.

## Ami ebben az útban nem megy át

Egérrel húzás az oldalon belül (kivéve csúszka, mert az mezőérték), rámutatásra nyíló menü, szövegkijelölés, szerkeszthető
szövegblokk (`contenteditable`), videó lejátszása, canvasra rajzolt játék. A belső görgethető elemek görgetése kis
bővítéssel megoldható, ez a 3. fázis része.

## Fázisok

1. **Alap:** küldés a fogott dobozból, szerverszabály és darabkorlát, fogadás, rövid futás a lejátszás után, sor a saját
   mozdulat alatt, linkek kihagyása, a védett mezők köre. Két kliensnél már használható.
2. **Napló:** később érkező és újratöltött ablak beállása, Újraszinkronizálás gomb.
3. **Kiegészítés:** belső görgethető elemek, dobozonkénti kapcsoló, keresőparancs és MCP-mező, útmutató.
4. **Eltérés jelzése (ha kell):** a fogó nyugalomban rövid ujjlenyomatot küld az oldal szövegéről; eltérésnél a követő
   dobozán jelzés és Újraszinkronizálás jelenik meg. Ennek gyakorisága dönti el, kell-e a B út.

A külső szkriptű oldalak alapból kikapcsolt követése már az 1. fázisban benne van, a kapcsoló elkészülte előtt is.

## Érintett helyek

- `Public/web-bridge.js`: `lead`, `act`, `replay`, `freeze`; `webBridgeVersion` léptetése.
- `Public/web-live.js`: `validAct` (aloldal útvonala).
- `Public/editor.js`: `onAct`, `receiveWebAct`, `navHeld`, `syncLiveRun`, `releaseHeld`.
- `Sources/ThinkNodes/Collaboration.swift`: `WebLiveFrame` és a továbbítás feltétele, a napló; `Public/frame-keys.js`.

## Ellenőrzés

- Szerverteszt: nem fogó, csak néző és vendég `webAct` kerete nem megy át; darabkorlát; a napló korlátja és törlése.
- Node-teszt: keret alakja, sorrend saját mozdulat alatt, gépelés utolsó értéke az Enter előtt.
- Két kliens Chrome-ban és Safariban: menü, fülváltás, jelölőnégyzet, gépelés, link, újratöltés, későn érkező.
- Mérés (előtte jelzés): húzás indulása és pásztázás a követőnél, miközben a másik animált oldalban kattint. Safariban a
  legfontosabb, mert ott az oldal a szerkesztővel közös szálon fut.

## Eldöntve (2026-12-15, lásd fent)

1. Mindenkinél legyen alapból közös, vagy dobozonként kelljen bekapcsolni? **Javaslat:** alapból közös, külső szkriptű
   oldalnál kikapcsolva.
2. A vendégek is lássák a mezőkbe gépelt szöveget? **Javaslat:** a kattintásokat igen, a gépelést csak a bejelentkezett
   szerkesztők.
3. Elegendő-e az 1–2. fázis első körben? **Javaslat:** igen, utána próba valódi oldalakkal.
