Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### Design és felhasználók (2026-11-30)
- A Fiókom oldal (`/account`) űrlapjai (avatar, szín, jelszócsere) csak Swift-tesztekkel vannak ellenőrizve; böngészőben csak a tesztmódos (tárolt fiók nélküli) változata látszott. Valódi fiókkal szemmel nézendő, világos és sötét módban.
- A régi, 12 karakternél hosszabb vagy kisbetűs nevek érvényesek maradnak; a csak kis- és nagybetűben eltérő régi nevek (ha volnának) közül a bejelentkezés a pontos egyezést választja, ennek híján az elsőt.
- Az oldaltérkép letölthető fájljainál a „saját mappa” és „a többi mappa” két külön rács: a dátum- és méretoszlopok a két rész között nem feltétlenül esnek egy vonalba.
- A `account` szó mostantól foglalt projektnév (a `/account` oldal miatt); egy ilyen nevű meglévő projekt címe a Fiókom oldalt nyitná (helyben nincs ilyen).
- A Szerkesztők kezelése panel (oldaltérkép) űrlapküldéssel működik: minden hozzáadás / eltávolítás teljes oldalbetöltés (a panelhez görget). A régi `/api/worksheet-users` végpont megmaradt (a kliens már nem használja).
- Laplink bélyegképe: a doboz arányára vágva készül, arány-sávonként (kb. 9%-os lépés) egy változat céllaponként; a sávon belüli kis eltérésnél a kivágás néhány százalékkal eltérhet a szerkesztőétől. Az elavult (a céllapnál régebbi) változatok a következő bélyegkép készítésekor törlődnek, a még friss, de már nem használt arányok képei megmaradnak a céllap következő változásáig.
- Laplink bélyegképe: ha a céllapnak beállított előnézeti képe van, és csak a képfájl cserélődik (a lap nem), a bélyegkép a céllap következő mentéséig a régi marad.
- Laplink bélyegképe: az előnézet gyorsítótára akkor is újraépül, ha egy céllap változott – sűrűn szerkesztett céllapnál a hivatkozó lap képe gyakran készül újra (kérésenként legfeljebb 8 új bélyegkép). Másik projekt (nem nyilvános) céllapjának képe az előnézetbe nem kerül, csak a letöltött SVG-be (a kérő jogával).
- A lapra nem tett fájl jelölése (oldaltérkép) a projekt minden lapját beolvassa (a gyorsítótárból); nagy projektnél a mappaoldal készítési ideje nincs megmérve. A más projektből (abszolút linkkel) használt fájl „nincs lapon” jelet kap; a szöveges laplinkek (`@/…`, URL-ek a dobozok szövegében) nem számítanak használatnak.
- A rejtett projekt a főoldalon az adminnak és a létrehozónak látszik („Rejtett” jelvénnyel); a projekt más tagjainak nem. Az oldaltérkép fájában a rejtés változatlanul mindenkire érvényes; a főoldali Log-jelvény számlálója az adminnak és a létrehozónak a rejtett projektet is számolja.
- Újratöltés nélküli űrlapok (`inplace-forms.js`): a szerver hibája (JSON) szkripttel felugró üzenetként jelenik meg, szkript nélkül a böngésző a nyers hibaszöveget mutatja. Szkript nélkül böngészőben nincs kipróbálva (csak Swift-tesztekkel: az űrlapok és az átirányítások); szkripttel Chrome-ban: oldaltérkép (rögzítés, Szerkesztők kezelése), admin (Hozzáférés mentése), főoldali kártyamenü. A Fiókom oldal űrlapjai szkripttel csak valódi fiókkal próbálhatók (tesztmódban nincs fiók).
- Az oldaltérkép „Jelszó beállítása” lenyíló kis űrlapja és a többi új beállító űrlap böngészőben csak a rögzítésnél van kipróbálva.
- A Log szűrőgombjainak és a fontos ticketek halványsárga hátterének kinézete Chrome-ban világos és sötét módban ellenőrizve; Safariban nem.
- Az oldaltérkép lapváltása eltérő szerkezetnél (megtekintő keret megjelenik / eltűnik, leírás megjelenik / eltűnik) is helyben cserél; böngészőben csak az azonos szerkezetű váltás van kipróbálva.
- Az admin oldal két sávja és a felhasználók új sorelrendezése Chrome-ban 1440 és 375 px-en szemmel ellenőrizve; tesztmódban (a saját fiók nincs a listában), így a letiltott saját Törlés gomb csak Swift-tesztben látszott.

### Oldaltérkép, 1. lépés (2026-11-30, `sitemap` ág)
- A névátállítás a dobozok laplinkjeit frissíti, a Log bejegyzéseinek munkalap-hivatkozásait (`@/lap/allap`) és a mappák fájljainak nevét nem (a régi címek átirányítása miatt a Log hivatkozásai működnek, amíg nincs ütköző új név). A régi címek átirányítása csak akkor lép életbe, ha a régi cím nem létezik – macOS-en (kis- és nagybetűt nem megkülönböztető fájlrendszer) a csak kisbetűsre változott név régi címe átirányítás nélkül is megnyílik, Linuxon átirányít.
- A főoldali Log-postafiók (`.log-inbox`) a régi projektnévvel tárolt számlálókat a következő csatlakozáskor dobja el; addig a régi név jelvénye nem látszik.
- A régi mappalista (`?list`) „Új mappanév” átnevezése még egyszerű kérdéssel megy (névellenőrzés nélkül; a szerver ott is ASCII nevet képez, foglaltnál hibát ad).
- A lap átnevezése a lap címét is átírja (új revízióval); ha közben valaki szerkeszti, a közös szerkesztés a műveletkor lezárja a kapcsolatát (eddig is így volt az átnevezésnél).
- A főoldali projektkártya a projekt főlapjának címét mutatja, nem a projekt megjelenített nevét (`title`); a kettő létrehozáskor azonos, átnevezés után eltérhet.
- Az oldaltérkép újratöltés nélküli mappaváltásánál a fejléc elemei cserélődnek; a fejléc tördelése (`header-fit.js`, keskeny ablakban rövidített útvonal) az új fejlécre csak a következő ablakméretezéskor fut le – keskeny ablakban szemmel nézendő.
- A csomópont címkéjének javítása és a lapléptető csak JS-tesztekkel és Chrome-ban géppel (a lapléptető) van ellenőrizve; a címke gépelését böngészőben kézzel nem próbáltam.
- A Projekt beállítások gombjai (nyilvános / belső mód, jelszó, zárolás, elrejtés) a kártyamenü meglévő műveleteit hívják; böngészőben csak a megjelenésük van ellenőrizve, a kattintásuk nem (a műveletek maguk a régi menüből működtek).
- A Log gombja a fejlécből kikerült, így a szerkesztőből és a régi lapoldalról a Log közvetlenül nem érhető el (csak az oldaltérképről, a főoldali kártya jelvényéről és a címből). A főoldal élő Log-összesítője (`data-log-total`) is megszűnt; a projektkártyák jelvénye marad.
- A Log oldal részletnézetében keskeny jobb sávnál a „Kezelés” csoport (Szerkesztés, Lomtárba) új sorba törik.
- A főoldal új kártyaárnyéka világos és sötét módban csak a stílusban van ellenőrizve: a próbaszkript a főoldal megnyitásánál elakadt (a főoldal maga válaszol, 200), képernyőkép nem készült. Az oldaltérképen a Log-kártya árnyéka és kiemelése géppel ellenőrizve.
- A megtekintő keret méretaránya szkript nélkül a lap előnézet-gyorsítótárából jön (ha még nincs, 16 : 10, amíg az előnézet el nem készül); a nagyon keskeny / magas rajzok aránya 1 : 3 és 3 : 1 közé van szorítva, hogy a keret ne legyen extrém magas.
- A régi `/api/sheet` és `/api/subworksheet` végpont megmaradt (régi kliensek, tesztek): ezek nem tisztítják a nevet. Az átnevezés (lap, mappa, projekt) sem tisztít.
+ A közösségi előnézet valódi Facebook / LinkedIn / X megosztással nincs kipróbálva (helyben nem érhetők el a lapok); élesítés után a Facebook „Sharing Debugger”-ével nézendő meg. A kép címe a kérés `Host` fejlécéből és a TLS / `X-Forwarded-Proto` alapján készül: fordított proxy mögött a proxynak ezeket tovább kell adnia.
- A közösségi kép (`.<lap>.social.png`) az első kéréskor készül (`rsvg-convert`, néhány száz ms); a librsvg a dobozok HTML-tartalmát (táblázat, szövegfájl) nem rajzolja ki. A főoldal fix képének felirata a gép betűjével készült (`Public/social.svg` → `social.png`).
- A `favicon.ico` valójában PNG (a böngészők elfogadják); valódi ICO-hoz nincs eszköz a gépen.
+ Safariban szemmel nézendő: az oldaltérkép elrendezése, a fa összecsukása, és kikapcsolt JavaScripttel a megtekintő keret – a visszatartott frissítés alatt látszik-e a kép villanás nélkül, és mutat-e a lapfül közben betöltésjelzőt (Chrome-ban géppel ellenőrizve: a kép 6 mp-nél is látszik; a betöltésjelző nincs ellenőrizve). Ha zavaró: időzített frissítés (30 mp) a terv 4. pontja szerint.
- Vendégként (belépés nélkül, publikus és zárt projekten) az oldaltérkép csak tesztekkel van ellenőrizve, böngészőben nem (a helyi próba tesztmódban futott, ahol mindenki admin).
- A lap rajzának `ETag`-je a lap revíziójából, a módból és a szerver indulásából áll: ha a rajz a revízió változása nélkül változik (pl. egy fájl cseréje a mappában, amelyet a lap mutat), a böngésző a régi képet tartja a szerver újraindításáig vagy a lap következő mentéséig.
- Az oldaltérkép változásfigyelése a mappa és a közvetlen almappák lapjaira ébred; a mélyebb szintek tartalmi változása (pl. új kép a kártyán) csak újratöltéskor látszik.
- A változásfigyelő csatornák (`PageUpdates` `feeds`) soha nem ürülnek: minden megnyitott cím (mappa, lap, keret) egy bejegyzést hagy a szerver memóriájában az újraindításig (régi viselkedés, a keret új címei növelik).
- A Log oldalán a sorok ideje (`<time>`) és a nevek színe szkriptből frissül; az oldaltérképen az eltelt idő az oldal készítésekori érték (változáskor az oldal amúgy is frissül). A Log oldalán a csoportok tagjainak listája a sor súgójában a lista letöltésekori állapot.
- A Logban a ticket megnyitása (`#sorszám`) JavaScriptet igényel (a Log oldala maga is).
- A szerkesztő „Vissza” gombja a böngésző előzményeit használja: ha a szerkesztőt közvetlenül (új lapon, könyvjelzőből) nyitották, az oldaltérképre visz. A fejléc gombjainak ikonja („Vissza”: `left`) szemmel nézendő.
- Az oldaltérkép kártyáinak helyi menüje (átnevezés, főlap stb.) és a mutatott lap helyben váltása csak Chrome-ban, kézi próba nélkül van ellenőrizve (a kattintások géppel, a menü nem).
- A régi lapoldal (`?viewer=static`) kártyái és „Vissza a munkalaphoz” linkje a lap címére mutatnak, ami most a szerkesztőt nyitja.
- Nagy projekten (több száz lap) az oldal készítési ideje nincs megnézve; a korlát 400 lap / 150 mappa / 600 fájl.

### Beolvasztás után (2026-11-29)
+ A `render-v2` ág beolvadt a `main`-be (helyben; push nem volt). Az alábbi tételek „`render-v2` ág” megjelölése a keletkezésük helye, mind a `main`-re érvényes. Élesítés előtt: Safariban szemmel a lent `+` jellel jelölt tételek, és próbafordítás az éles szerverrel azonos Linuxon.

### Konténer szövege – javítás után szemmel nézendő (2026-11-29)
+ A konténer szövegének újratördelődése húzás közben javítva (Chrome-ban géppel ellenőrizve, mindkét rajzolóval); Safariban a felhasználónak szemmel kell megnéznie a `LiquidGlass` lap „Konténer” dobozán, hosszú húzással.

### Rajzolási terv, 7. fázis – végső mérés (2026-11-29, `render-v2` ág)
+ Csak rövid mérés volt (1 futás, `p1000` + `LiquidGlass`, Chrome; `PERF.md` „Régi ↔ új rajzoló – rövid mérés”). Nincs mérve: Safari, a többi lap, több futás mediánja, a nyugalmi kép (`contentRest`). Mérés előtt szólni kell; a parancsok a `server/docs/render-plan.md` 7. fázisánál. Addig az új rajzoló és a nyugalmi kép kapcsoló mögött marad.
+ Az új rajzoló kijelölési késése javítva (az ok nem a ráhagyás volt, hanem hogy minden kattintás minden dobozt újrarajzolt); csak tájékoztató próbával ellenőrizve (`chrome-hitch.mjs p1000`: az új rajzoló késése már nem nagyobb a réginél). Hiteles mérés a felhasználó jelzésére (`PERF.md` „Régi ↔ új rajzoló” táblájának két kijelölési sora frissítendő).
- Kijelöléskor a `p1000` lapon a **régi** rajzolónál kattintásonként 2–3 újrarétegezés fut (egyenként ~40 ms); az új rajzolónál megszűnt (az ok: a doboz festési egységének határa változott, illetve kitöltött sima téglalap jelent meg – `PERF.md` 10. szabály). A régi rajzolón a javítás nincs meg (döntésig nem változik).
- Az új rajzolóban még újrarétegez: vonal kijelölése (az áttetsző sáv és a maszk megjelenése), más felhasználó jelölése és a keret nélküli / kép / csomópont saját kijelölése (SVG-szűrő), animált doboz (`node-motion`) kijelölése, szerkesztés és átméretezés kezdete (nagyobb ráhagyás). Nincs mérve, melyik mennyit számít.
- A festési határ rögzítése után a kompozitor-rétegek száma kicsit nőtt (`p300` 51 → 54, `p1000` 32 → 41, `LiquidGlass` 59); a rögzítő pontok távolságától nem függ, az ok nincs felderítve.
- Nagyon kicsinyítve (kb. 17% alatt) a kijelölt doboz sarokfogójának fogható területe a doboz 80 képpontos ráhagyásánál levágódik (az új rajzolóban; korábban a kijelölt doboz ráhagyása megnőtt).
- A mozdulatok vége (elengedés) a `p1000` lapon a régi rajzolónál 200–260 ms. Az új rajzolónál a kijelölés javítása ezt is gyorsította (tájékoztató próba: doboz / csoport / konténer elengedése ~135–150 ms, indulása 20–75 ms); a maradék a kezelő (~25 ms), egy újrarétegezés (~45 ms) és a teljes vonalréteg újrafestése (~40 ms: az 1434 vonal egy festési egység – vonalvég áthúzásánál és új vonalnál ezért még 200–230 ms). Irány: a vonalréteg felosztása több festési egységre.
- A `LiquidGlass` lap üresjárata mindkét rajzolónál a 25%-os elvárás fölött van (régi 34,5%, új 29,6%).
* A mérés után döntendő: melyik rajzoló legyen az alap, kell-e a nyugalmi kép, és törölhető-e a vesztes változat kódja (engedélyköteles).

### Az új rajzoló találati méretei és a Safari-ellenőrzés (2026-11-29, `render-v2` ág)
* Erősen kicsinyített nézetben (kb. 35% alatt) a 10 képpont sugarú vonalvég-fogantyú lefedi az apró dobozok közepét: a kattintás a vonalvéget fogja meg, nem a dobozt jelöli ki. Chrome-ban mindkét rajzolónál így van; Safariban a régi rajzolónál nem (ott a Safari a fogantyút a nagyítással arányosan kisebbnek találja – `p300`, 21%: 2 képpont), az újnál igen. Döntendő: maradjon állandó a fogantyú, vagy kis nagyításon zsugorodjon / kapcsoljon ki (mindkét rajzolónál, mindkét böngészőben egyformán).
- Az új rajzolóban a húzott vonal előnézetének fehér szegélye (`non-scaling-stroke`, a vonal vastagsága + 3) a nagyítással együtt skálázódik (a régi rajzolónál állandó); csak látvány, húzás közben.
- A szerver a munkamenet közben egyszer leállt (a 8888-as kapun semmi nem válaszolt; összeomlási jelentés nincs, a leállás oka ismeretlen – valószínűleg az előző munkamenet indítója zárta le). Újraindítva hibátlanul futott; ha megismétlődik, a naplóból keresendő az ok.
+ Beolvasztás előtt Safariban szemmel nézendő (géppel nem sikerült: a képernyő zárolva volt / rendszerablak takarta a Safarit): az alapból élő változások – a többiek egérmutatója és a kijelölő téglalap (canvas), a statikus lapoldal, a konténer húzása hosszan; az új rajzoló (`?tnPerf={"renderer":"dom"}`) a legutóbbi kijelölési javítás óta Safariban nem futott.
- A `safari-dom.py` csak akkor fut végig, ha a vezérelt Safari-ablak végig látszik (kb. 8 perc a 9 lapra); takarásnál megáll („0 képkocka”).

- A mérőkészlet futásai tesztmódban „Tester” felhasználókat hagynak a szerveren, ha a böngésző nem szabályosan zárul (a szerver újraindításáig).
- A szerver ebben a munkamenetben kétszer állt le észrevétlenül (másodszor a gép túlterhelésekor); az ok nincs meg (összeomlási jelentés nincs).

### Rajzolási terv, 6. fázis – Swift rajzmag (2026-11-29, `render-v2` ág)
- A `ThinkRender` rajzolója közvetlenül SVG-szöveget ír: a jelenetleírás (rajzelemek) és az SVG-író nincs szétválasztva, natív (Core Graphics) rajzoló így még nem építhető rá.
- A modul fordítása Swift 5.9-es manifesttel / Xcode 15 alatt nincs ellenőrizve (a 6.0.3-as eszközzel fordul); a `Public` mappa helyét a natív kliensnek a `RenderResources.publicDirectory`-n át kell megadnia.
- A rajzmodell hibái mostantól `RenderError` típusúak (a szerver `AbortError`-ként kezeli: 422 / 404 / 413); a típus szerinti hibakezelés a szerverben `any AbortError`-ra általánosítva – a 199 teszt átmegy, de éles használatban nem volt kipróbálva.

### Rajzolási terv, 3–4. fázis – nyugalmi képek, export (2026-11-29, `render-v2` ág)
* A szerver képe a táblázatoknál láthatóan eltér az élő HTML-től (sormagasság, tördelés; a táblázatos képrészek 20–32%-a más): elfogadható-e nyugalmi képként, a felhasználó dönt (`contentRest`, alapból ki).
- Nyugalmi képnél a doboz mentett görgetési helyzete és a kijelöléskori váltás (kép → élő HTML) villanása nincs ellenőrizve; a „Tartalom a dobozhoz” táblázat mindig élő.
- A grafikon nyugalmi képéhez a szerver az adatforrás dobozát is kirajzolja (a képen kívülre esik, de a válaszban benne van); a grafikon képe minden mentés után újra letöltődik (a címe a lap revízióját viszi).
- Az export és az előnézet még nem a darab-gyorsítótárból áll össze; a letöltött SVG-be a képek kétszer kerülnek (megjelenítés + letöltési link: `p300` 18 MB, `p1000` 37 MB).

### Rajzolási terv, 2. fázis – az új („dom”) rajzoló (2026-11-29, `render-v2` ág, kapcsoló: `?tnPerf={"renderer":"dom"}`)
- Safariban az új rajzoló géppel két lapon ellenőrizve (`safari-dom.py`: `tema-4`, `p300` – kirajzolás, találatok, kijelölés, pásztázás, nagyítás, doboz- és konténerhúzás, szövegfájl rendben). Hátravan a teljes kör (a többi `tema-*`, `LiquidGlass`, `tabla`; a táblázat szerkesztése még egy lapon sem futott le): kétszer megszakadt, mert a képernyő zárolva volt. Feloldott képernyővel, a Safari-ablakot elöl hagyva futtatandó (~8 perc).
+ Safariban szemmel nézendő az új rajzolóval: a lézer és a többiek egérmutatójának helye pásztázás / nagyítás közben, és a táblázat cellaszerkesztése nagyított vásznon.
+ Hiteles mérés nincs (csak tájékoztató, egyfutásos próbák a `PERF.md`-ben); a 7. fázis mérése előtt szólni kell.
- A HTML-tartalom (táblázat, fájl, hang, YouTube) még `foreignObject`-ben van a doboz SVG-jében (terv 2/4); a Safari-kerülőutak ezért megmaradtak.
- Az átlátszó, vászonszínű doboz alatti elemek maszkolása (`underMasks`) az új rajzolóban nincs meg: az ilyen doboz alatt látszanak az alatta lévő dobozok és vonalak (terv 2/6).
- Húzás közben a dobozhoz kötött vonal felirata és fogantyúi nem látszanak, a vonal a dobozok fölé kerül, a kijelölt vonal áttetsző sávja eltűnik; a mozdulat végén visszaáll. Elfogadható-e, a felhasználó dönt (a Chrome-ban ezek képkockánként újrarétegeznének).
- A mozdulatok eleje és vége a `p1000` lapon 90–340 ms (egy újrarétegezés és a modell átírása); a téglalapos kijelölés ott 24 fps (a találatok keresése képkockánként minden dobozra és vonalra fut).
- A „ring” (forgató) dobozanimáció a Chrome-ban lépésenként a teljes lapot újrarétegezi (mindkét rajzolónál); átírandó forgatás nélkülire, vagy saját rétegre.
- Más felhasználó élő dobozmozgatása (`motions`) a doboz csoportjának transzformját írja át képkockánként (újrarétegezés); a saját húzás már rétegmozgatás.
- A dobozok ráhagyása állandó 80 képpont (szerkesztés és átméretezés közben 240): az ennél messzebb kilógó rajz (pl. nagyon nagy árnyék, hosszú csomópontfelirat becsült szélessége) le van vágva.
- Sorozatos kijelölésnél egyszer 416 ms-os képkocka volt a `LiquidGlass` lapon (egyszeri, ok ismeretlen).
- A `p300` mérőlapon két korábbi próbafelhasználó (Tester11, Tester12) jelenléte megmaradt a szerver újraindításáig (a megszakított mérésekből).

### Rajzolási terv, 1. fázis (2026-11-29, `render-v2` ág)
+ Az egérmutatók és a kijelölő téglalap canvasos rajza Safariban nincs kipróbálva (a vezérelt Safari-ablak takarva volt): szemmel nézendő a mutató helye pásztázás és nagyítás közben, a név / avatar címke és a szaggatott keret. Ha baj van: `tnPerf.overlay = "svg"`.
+ Az 1. fázis mérése elmaradt (a felhasználó döntésére): `bench-all.mjs f1` ↔ `'?tnPerf={"overlay":"svg"}'`, mérés előtt szólni kell.
- A Chrome-mérőkészletben nincs forgatókönyv arra, hogy másik résztvevő kurzora mozog, miközben figyelünk (a canvasos mutató fő haszna); a `chrome-drag.mjs` mintájára két böngészővel megírandó.
- Canvas-módban a kurzor avatarja az első megjelenéskor egy pillanattal később rajzolódik ki (az ikon betöltéséig csak a nyíl látszik).

### Rajzolási terv, 0. fázis (2026-11-29, `render-v2` ág)
+ Az alapmérés részleges (a felhasználó döntésére félbehagyva): Chrome-ban kész a `p300` és a `p1000`; hiányzik a `p1000-glass` (csak betöltés és üresjárat van), a `LiquidGlass`, a `tabla`, a szerveridők és a teljes Safari-mérés. Az új rajzoló mérése előtt a régi rajzolóval pótolandó (`PERF.md` „Új rajzolás – alapmérés”); mérés előtt a többi folyamatot le kell állítani, a Safari ablakának látszania kell.
- A `p1000` lap Chrome-ban a régi rajzolóval nyugalomban 158% CPU-t visz, és minden mozdulat ~10–17 fps (alapmérés); a 2. fázis célja, addig nyitott.
- Az alapmérés „Animációk leállítása” melletti üresjárati értékei nem hitelesek (a mérő az újratöltés közben mért); a `chrome-idle.mjs` javítva, a mérés megismétlendő.
- Az SVG-export nagy lapon nagyon lassú és nagy: a `p1000` (16 kép) exportja ~18 mp és 37 MB (eszközpróba közben mért, nem hiteles érték); a képek beágyazása (`selfContainedSVG`) címenként a teljes szöveget cseréli. A 4. fázis (export) előtt mérendő és javítandó.
- Az előnézet (`.preview.svg`) a beágyazott képekkel nagy (`p300`: 8 MB, `p1000`: 9 MB), és a lap oldala minden megnyitáskor újra letölti (`Cache-Control: no-store`); a revízióval címzett kép gyorsítótárazható lenne.
- A statikus lapoldalon a dobozok hivatkozásai, a buborékok és a hanglejátszó nem működnek (kép); a megjegyzés oldala (`?note=`) és a lap leírása megmaradt. Ez a döntés következménye, a megtekintő visszatéréséig így marad.
+ A statikus lapoldal Safariban szemmel nézendő (a kép aránya, teljes képernyő, sötét mód váltása).
- A `chrome-type.mjs` a szövegfájlba gépelt szöveget visszavonja, de nem ellenőrzi, hogy a fájl tartalma valóban visszaállt-e; a `chrome-drag.mjs` vonalvég-áthúzása után sincs ellenőrzés (csak visszavonás).
- A Safari-futtató (`bench-all.py`) csak a `perf.py` régi forgatókönyveit futtatja: betöltés, gépelés, vonal átkötése és memória Safarira nincs.
- Ingadozó teszt: `idleHoldsCanBeTakenAndDisconnectedPeersLeave` (CollaborationTests, 250 ms-os várakozásokra épül) a teljes Swift-futásban időnként elbukik, külön futtatva átmegy; a rajzolási munka nem érinti.
- Nyers kapcsos zárójelet tartalmazó címre (`/edit/<lap>?tnPerf={…}` kódolás nélkül) a szerver a szerkesztő helyett a főoldalt adja 200-zal; a mérőeszközök ezért kódolva küldik. A hibás cím kezelése (400 vagy a lap) tisztázandó.
- A kétböngészős próbák két Chrome-példánya a futás után bennragadt, és 3 órán át kb. 90% CPU-t fogyasztott (a próbaszkript hibás lezárása; a mérőkészlet `chrome.mjs close`-a nem érintett, de a `bench-all` indulásakor érdemes ellenőrizni, fut-e `tn-chrome-` folyamat).

### Fájl- és munkalapkezelés, files ág – elemzés (2026-11-29)
- A lap nélküli mappa fájlja a többi lapon dobozként nem töltődik be: a `contents()` (GET `/api/attachment/<mappa>`) még lapot kér a tulajdonos mappában. Ha egy mappa utolsó lapját törlik, a máshonnan rá hivatkozó dobozok (kép, fájl) üresek lesznek. Javítás: a `contents()`-ből a lap beolvasása kimarad (a jogot a mappa adja).
- Fájl átnevezése után a régi néven nem tölthető fel új fájl a dobozos (12 MiB alatti) úton: a `mediaFiles[régi név] = új név` megfeleltetés ütközésnek számít; a streamelt úton viszont igen, és akkor a régi névre hivatkozó dobozok az átnevezett fájlt mutatják.
- Lap átnevezésekor a rá mutató laplinkek (`mappa/lapnév`) nem frissülnek, eltörnek (a mappa átnevezésénél frissülnek); a régi cím nem irányít az újra.
- A Log címkekeresése (`TrackAccess` `visit`) csak a mappák főlapjait nézi, a többi lap dobozainak `#címke`-it nem.
- Lap nélküli projekt ZIP-exportja elkészül, de nem importálható (a gyökérben lap kell); a mappakártya „Elrejtés” parancsa hatástalan.
- A mappaműveletek és a feltöltés joga a mappa főlapjáé: ha a főlap zárolt (laponkénti zárolás), a nem tulajdonos szerkesztő a mappa fájljait sem kezelheti.
- Teljesítmény: a lap feloldása (`sheetPath`, minden API-kérés, a jelenlét lekérdezése is) mappabejárással és fájlonkénti időlekérdezéssel jár; a `projectSheetsLocked` laponként újra bejárja a mappát (használatkeresés, lomtár). Nagy projektnél mérendő, kell-e gyorsítótár.
* Biztonság: publikus projektben a vendég (belépés nélkül is) szerkeszthet, így a streamelt feltöltéssel 4 GiB-os fájlokat is feltölthet, darabszám-korlát nélkül. Kell-e a nagy feltöltést tagokra / adminra szűkíteni, vagy kvóta?
* A közvetlen címen a PDF elkülönítés (sandbox CSP) nélkül nyílik meg, mert különben a böngésző nem mutatja; a PDF-be ágyazott szkript a böngésző PDF-nézőjében fut, nem a webcímen. Elfogadható-e?
- A lap nélküli gyökérmappában (publikus projekt) belépés nélküli vendég is létrehozhat lapot (a `/api/subworksheet` az első lapot hozza létre); korábban projektet csak belépve lehetett.

### Rendszeraudit (2026-11-28)
+ A chat régi, fiók nélküli olvasottsági kulcsa elveszik: frissítés után egyszer olvasatlannak látszhatnak a régi üzenetek – szemmel nézendő, zavaró-e.
* A .web prezentáció képernyőképén a CDN-ről töltött szkript, stílus és betű nem jelenik meg (a Chromium hálózat nélkül fut, B5): elfogadható-e, vagy kell engedett-cím lista.
* A jelszópróba-korlát a kapcsolat címét használja: fordított proxy mögött minden kérés a proxy címéről jönne (közös keret). Lesz-e proxy élesben? Ha igen: ott korlátozni, vagy megbízható `X-Forwarded-For` kezelés.
+ Élesben (Linux, systemd) egyik audit-javítás sincs kipróbálva.

### Fájl- és munkalapkezelés – használati logika és felhasználói élmény (2026-11-29)
Elméleti hibák (a működés logikájából adódnak):
- A lap címe állandó (`mappa/lapnév`), de a régebbi, mappára mutató laplinkek és Log-hivatkozások (`@/al#doboz`) továbbra is a mindenkori főlapra visznek; főlapváltáskor ezek más lapot nyitnak, a `#doboz` eltörik. A Tallózó „Link erre a lapra” is a mappát adja, nem egy lapot: a link-választóban a lapok is legyenek választhatók.
- A lomtárból visszaállított régi főlap nem lesz újra főlap (a jelölés törléskor megszűnt), és a létrehozási ideje is elveszett (a fájl ideje számít).
- A rejtett lap a mappalistában sem látszik, a kezelőnek sem; visszakapcsolni csak a közvetlen címéről lehet.
- A mappa átnevezése frissíti a rá mutató linkeket, a lap átnevezése nem: ugyanaz a felhasználói szándék kétféle eredményt ad.
- A lap nélkül maradt almappa (az utolsó lapja törölve) eltűnik a megtekintő „További munkalapok” részéből (az csak almappa-főlapot mutat); csak a mappalistából érhető el.
- Lap vagy fájl mappák közötti áthelyezése nincs (csak a mappán belüli átnevezés); átrendezni csak ZIP-pel lehet.

Használati logika, érthetőség:
- Két név él egymás mellett: a lap **címe** (a kártyán ez látszik) és a **lapnév** (fájlnév, a címben ez van). Az „Átnevezés” a lapnevet változtatja, a kártyán ezért semmi sem változik, csak a cím. A prompt nincs előtöltve, és a lapnév nem tartalmazhat szóközt / ékezetes írásjelet, ami az „Új munkalap” névnél is meglepő („Első terv” hibát ad). Javaslat: a felhasználó címet adjon, a lapnév ebből képződjön; átnevezéskor a cím is változzon, ha a régi névvel egyezett.
- A „További munkalapok” kártyái egyformák: nem látszik, melyik testvérlap ebben a mappában és melyik egy almappa főlapja. Javaslat: két csoport („Ebben a mappában”, „Almappák”) vagy mappajel az almappa kártyáján.
- A megtekintőben nem látszik, hogy az aktuális lap a mappa főlapja-e (a mappalistában igen: „(főlap)”).
- A „Törlés” megerősítése („Lomtárba helyezed?”) nem mondja meg, mi törlődik (lap, mappa vagy az egész projekt), holott a projektkártyán az egész projektet viszi.
- A „Szerkesztés zárolása” felirat ugyanaz lapnál és projektnél, de a projekt főlapján az egész projektet zárolja.
- A szerkesztő „Új munkalap” parancsa most testvérlapot hoz létre; almappát a szerkesztőből nem lehet (csak a megtekintőből / mappalistából).
- A mappába feltöltött fájl egyik lapra sem kerül fel; a „Fájlok a vászonra” csak a mappalista lapkártyájának helyi menüjében van, nehezen található. A szerkesztőből nem érhető el.
- A tervben szereplő „nem használt fájl” jelölés a mappalistában hiányzik: a doboz törlése után megmaradó fájlok gyűlnek, nem látszik, melyik árva.
- Eltérő méretkorlát: a mappalistában 4 GiB (stream), a szerkesztőbe húzva 12 MiB.
- A megtekintő „Mappa tartalma” listája letöltésre visz (`/api/attachment`), a mappalista ugyanazt a fájlt a böngészőben nyitja meg: ugyanaz a fájl kétféleképp viselkedik.
- Publikus projektben a mappába tett minden fájl a közvetlen címen nyilvános, akkor is, ha egyik lapon sincs; a mappalista erre nem figyelmeztet.
- A mappalista és a megtekintő „További munkalapok” része két külön felület ugyanarra (lapok, Új munkalap, Új mappa); a kettő közti váltás a „Mappa” gombbal és a „Mappa tartalma” címmel nem egyértelmű.
* Döntendő: kell-e lap és fájl áthelyezése mappák között (húzással a mappalistában).

### Tesztek (2026-11-29)
- `idleHoldsCanBeTakenAndDisconnectedPeersLeave` (CollaborationTests) a teljes futás (`test.sh --all`) terhelése alatt újra ingadozik; egyedül futtatva átmegy.

### Log / ThinkTrack (2026-11-28)
- Chrome-ban nincs megnézve: a Log oldal nyilvános projekt nem tag olvasójaként (K1) – tesztmódban mindenki admin, ehhez külön (nem tag) fiók kell.
+ Safariban és release buildben (élesben) nincs kipróbálva.

### YouTube-doboz (2026-11-28)
+ Safariban nincs megnézve (foreignObject-be tett iframe: a nagyítás / görgetés közbeni helye kérdéses).
* Lejátszás közben a doboz a lejátszón át nem húzható és nem jelölhető ki (az iframe kapja az egeret); előbb be kell zárni.
* Közös szerkesztésnél a lejátszás csak a saját böngészőben fut (nem szinkronizált).

### Önálló SVG natív rajza (2026-11-28)
+ Safariban, Firefoxban, Inkscape-ben nincs megnézve (Chrome-ban és librsvg-vel dobozonként összevetve).
- A hangdoboz csúszkája és gombja közelítő rajz; nyers AAC-nál a hossz a kódoló bevezető mintáival kicsit hosszabb lehet.
* Az élő szerkesztés közbeni (még el nem mentett) görgetés az SVG-ben nem látszik, csak a mentett.

### Struktúra-konténer (2026-11-27)
+ Safariban nincs kipróbálva: összecsukás, Swift-forrás, elrendezés, átméretezés, kétirányú szerkesztés.
- Az egyetlen belső konténer (pl. `{"tagok": [...]}`) kitöltése a kézzel méretezett külsőben csak egységtesztben ellenőrizve (a kézi méret tartása Chrome-ban rendben).
- JSON-számok forrásbeli alakja (39.10, nagy egész) a `JSON.parse` forrásszöveg-hozzáférésével marad meg: Chrome-ban és Node-ban igen, Safariban nincs kipróbálva (ha nincs, 39.10 → 39.1). A Safari-automatizálás ebben a környezetben nem indul (a `safaridriver` „Operation not permitted”).
- A húzási rétegbe emelt csoport belső vonalai (2026-11-28 óta a rétegben, a dobozok fölött): Safariban nincs mérve; a csoportból kifelé futó vonal a fő jelenetben marad, a csoport dobozainál a réteg alatt.
- Nem teljes Swift-elemző: szokatlan szintaxisnál (makrók, `#if`, több változó egy deklarációban, `let (a, b) = …`, operátor-függvények) kimaradhat vagy rossz lehet egy tag.
* Rejtett (összecsukott) dobozra a kereső találhat; kijelölni / szerkeszteni nem lehet, amíg a konténer össze van csukva – nyíljon-e ki a konténer a találatra.
* Objektum / struct elemei a szélesebbre húzott konténerben is egymás alatt maradnak (a fölösleg üres); csak a tömb tölti ki a helyet.
* A rátakarás jelzése csak az élő adatkapcsolatú struktúra-konténeren látszik (sima dobozon / konténeren nem).
* A számított változó és a függvény is szaggatott keretet kap – maradjon így?
* A konténerből kihúzott doboz a JSON-ból is kikerül (szándékos, kétirányú; visszavonással visszaáll); véletlen kihúzásnál adatvesztésnek tűnhet.

### Telepítő szkriptek (2026-11-27)
+ Linuxon (root, runuser, systemd-csere) a szétválasztott `update.sh` / `build.sh` / `daemon.sh` nincs kipróbálva (macOS-en igen).

### Jobb gombos pásztázás és helyi menü (2026-11-27)
+ Safariban nincs kipróbálva; valódi Windows-böngészőben sem (a `contextmenu` felengedés utáni sorrendje csak egységtesztben).
+ Trackpaden a kétujjas kattintás + húzás pásztázása kézzel nézendő.

### Gyors eszközök (a tulajdonságpanel helyett, 2026-11-27)
- A .web prezentáció (weboldal) doboza nem volt a mérőlapokon; a lenyíló csoportok gombjainak ikonja nincs végignézve (a sorokban alapértelmezett fájl-ikonos gomb nem maradt).
* Háttér nélküli gombok tarka tartalom fölött nehezebben olvashatók.
+ A lenyíló lista zárása (kívül kattintás, Esc) Safariban kézzel nézendő.

### Fejléc- és eszköztárgombok (2026-11-27)
+ A tömör gombok szemmel nézendők a többi témában (Blueprint, WhiteBoard, Minimalist), világos és sötét módban.

### Érintőképernyő, mobil GPU (2026-11-27)
* Normál módban a tableten ~40 kompozitált réteg van (LowPerformance módban 11): ha lassú / villog, érintőképernyőn alapból LowPerformance, vagy nem kompozitált animációk.
+ A vászonréteg a tableten 7680 × 3984 eszközpixel; mobilon kisebb overscan megfontolandó (tableten mérni).
+ iPaden / Safariban nincs kipróbálva.

### Eszköztár: „Rács és megjelenítés”, „Mind” csoport (2026-11-27)
* Windowson a Ctrl+F a böngésző keresőjét, a Ctrl+H az előzményeket írja felül (Macen szabad).
* A billentyűk (S, G, L) nem jeleznek vissza látható módon, ha a csoport zárva van.
+ Safariban és keskeny (mobil) eszköztárnál a lista helye kézzel nézendő.

### Filctoll, lézer, egyszeri eszköz (2026-11-27)
+ A gomb hosszú nyomása (0,45 mp) valódi egérrel és érintéssel; Safariban az egész.
- A lézer és a filc Safariban nincs mérve (Chrome-ban két böngészővel rendben, a megtekintőből is).
- A jelenlévők egérmutatói ([data-mouse-layer]) még a vászon-SVG-ben vannak, ugyanazzal a festési költséggel (a lézer már canvason).
+ Zoom és lézer / megosztott egérmutató Safariban valódi görgővel és trackpaddel, két böngészővel (a fogadó oldalon a mutató helye).
* A többieknél a lézer halványuló vonala Esc-re nem törlődik azonnal, hanem 2,2 mp alatt elfogy.
* A filc vonalképe a lézertől eltér (lágy szegély + mag, lekerekített végek); ha azonos kell, a `tools.marker.layers` / `taper` állítandó.
* Bekapcsolt lézerrel a dobozok rámutatási kurzora (pointer, copy stb.) helyett is a pálca látszik.

### Szerver Fedora 45-ön (2026-11-27)
* A szerver a legújabb Swifttel (most 6.4.3) és a legújabb csomagokkal fordul, a fejlesztőgép 6.0.3-mal és rögzített csomagokkal: a Linuxon előjövő fordítási hibák csak a szerveren derülnek ki (TODO.md, Fejlesztőgép és szerver).
- A `build.sh` Linuxon `--build-system native`-val fordít (a Swift 6.4 Swift Buildje a Fedora GNU `ld` verziókimenetét nem tudja JSON-ként olvasni); a SwiftPM szerint a native elavult, későbbi kiadásból kikerül: ha a Swift Build javul, visszaállni az alapértelmezettre (`THINKNODES_BUILD_SYSTEM=swiftbuild`-del kipróbálható).
+ Az új, önfrissítő telepítés (`SWIFT_LINUX=latest`, `libxml2_2.13` magától, `swift package update`, visszaesés a legutóbbi jó verziókra) csak Macen és szintaxisra ellenőrizve; Fedora 45-ön kipróbálandó.
+ Az új Fedora-telepítés teljes folyamata (`git clone` → `install.sh` → `daemon.sh`) tiszta gépen nincs végigpróbálva.
+ Élesben megnézendő, hogy újraindításkor eltűnt-e a `Could not stop HTTP server: Abort.500: Server stop took too long` (2026-11-28 óta leálláskor a hosszú lekérdezések és az élő kapcsolatok azonnal elengednek).
* Indításkor `Failed to set thread priority for worker thread … errno=13` (a szolgáltatás nem rootként fut): ártalmatlannak tűnik.
+ A régi `thinknodes.service.d/chromium.conf` drop-in megmaradt a szerveren (ártalmatlan, kézzel törölhető).
+ A `librsvg2-tools` és `libwebp-tools` csomag a meglévő szerveren megvan-e (nélkülük a régi SVG-előnézet megy): `dnf install librsvg2-tools libwebp-tools`.
+ A Swift `JSONDecoder` macOS 13-on egyes lebegőpontos literálokat 1 ulp pontatlansággal olvas (`platformJSONDecoderDoublePrecision` figyelmeztet); élesben (Fedora, swift-foundation) ellenőrizni; ha ott is pontatlan, saját számolvasó a `.tntable`-höz (server/docs/EXCEL.md 12. fejezet).

### WhiteBoard (2026-11-25, 2026-11-26)
- A vászontextúra kétszintes kitöltésének költsége mozdulat közben sok dobozos lapon (p300) nincs mérve, főleg Safariban.
+ A textúra sűrűsége és erőssége szemre állítandó (csempe 192 vászonegység; erősség: világos vászon 0,45, sötét karton 0,2, papír 0,4).
+ A füzetvonal helye az alapvonalhoz képest (Chrome ~2 px, Safari 2,5–3,5 px alatta); a Safari 14 px-es legkisebb betűmérete miatt a kicsi címsorok sávja eltérhet.
- A füzetlapon a kép és a táblázat magassága nem a sormagasság többszöröse: utána a sorok elcsúszhatnak.
* Füzetlapon a markdown lista elemei között egy üres sor van (a sorvonalak tartása miatt).
+ Szemmel nézendő: kijelölt füzetlap / cetli kerete, a kódfájl doboza, szabadkézi doboz kijelölése és átméretezése, zárolt konténer, megtekintő és SVG-export a füzetlappal, a cetli táblázatszerkesztése.
- Az önálló SVG-export nagy fájlokkal (videó, nagy PDF; elemenként 20 MB, összesen 100 MB beágyazva) nagyra nő; a letöltés ideje nincs mérve.

### Kapcsolatvesztés (2026-11-26)
- Safariban a szerver visszatérése utáni viselkedés (nincs újratöltés) nincs megnézve, csak Chrome-ban.
+ Valódi hálózatvesztés (Wi-Fi ki, alvás utáni ébredés) és élesben a fordított proxy (502-es válaszok) mögötti viselkedés.
* A kapcsolat nélkül még be nem töltött fájltartalmak (szövegfájl, táblázat, kép) offline nem töltődnek be; a már betöltöttek látszanak.

### Minimalist téma (2026-11-26)
+ Safariban nincs megnézve.
* A „Kiemelés” árnyéka a témától független (tömör, eltolt); a Minimalistban halványíthatná / kikapcsolhatná a téma.
* A Pasztell paletta közép-tónusú színei világos módban gyengébben válnak el a vászontól (2,3:1, a többi paletta 3,3–3,6:1).

### Üresjárati terhelés és akadások (2026-11-26; server/docs/PERF.md „Üresjárat”)
* A Liquid Glass lapon 9 futó animációval Chrome ~17–21%, Safari ~25% + 5% WindowServer: ha sok, kevesebb lépés/mp vagy csak a látható animációk.
- Egy mérésnél (Chrome, meleg kör) 1,4 és 1,6 mp-es fagyás volt, nem reprodukálható: megfigyelendő.
+ Firefox nincs a gépen: a CSS-animációk (offset-path a futó pöttyön) ott nincsenek kipróbálva.
+ Szemmel nézendő Chrome-ban és Safariban: a LowPerformance mód, a dobozanimációk látványa a letöltött SVG-hez mérten, a kúpos vastag vonal lüktetése.
* A mérőeszközök a `Public/`-ban is hagytak fájlt (`bench-idle.js`, `bench-anim.svg`, `bench-dot.html`), élesben is kiszolgálódnak: törlés / áthelyezés.

### Megtekintő (megszűnik; 2026-11-26)
* A megtekintőben az animációk SMIL-esek (Safariban ~44–48% üresjáratban), és minden betöltéskor ~122 CSP-hiba („Applying inline style violates…”): a megtekintő megszüntetésével (TODO) megoldódik; addig javítsuk-e.
- A Safaris saját görgetősáv (`attachScrollbars`) a megtekintőben nincs kipróbálva.
* Előadás: a megtekintő oldal (nincs nagyítás) nem követ.

### Főoldali .webp előnézetek (2026-11-26)
+ A rámutatás-effekt világos módban és érintőképernyőn; Safariban, hogy a többi kártya nem villan fel; a sötét módú kiemelkedés-árnyék (Chrome-képernyőképen látszik) szemre.
* Ötlet: a „További munkalapok” kártyái és a linkes dobozok képe is kaphatna `.webp` változatot (most a teljes SVG-t töltik).

### Táblázat- és CSV-szerkesztés (2026-11-24 – 2026-11-26)
+ Skálázott táblázatban valódi egérrel: kattintás, húzásos kijelölés, oszlopszélesség húzása, sor / oszlop kijelölése, nagyított vásznon is (Safari).
+ CSV illesztve (táblázatnézettel) Safariban: kattintás, dupla kattintásos szerkesztés skálázva; a CSV cellaszerkesztése, a „méretre igazítás” gomb, a 800%-os nagyítás, a zoom-kijelző helye Safariban.
+ A kurzorcsoport hosszú nyomása és jobb kattintása valódi egérrel; érintőképernyőn a hosszú nyomás.
* Skálázott szerkesztésnél a fejlécsávok és a képletsor is kicsinyül, és a doboz belső margóján állnak; nagy kicsinyítésnél a képletsor nehezen olvasható.
* „Tartalom a dobozhoz”: 200 sornál hosszabb táblázatnál és CSV-nél az olvasó nézet az első 200 sort skálázza, a szerkesztő az összeset.
- A táblázatszerkesztő fejlécsávjai egyedi sormagasságnál és a „méretre igazítás” gombbal még nézendők; a görgetés sebessége az új szerkezettel nincs mérve.
* A CSV olvasó nézet legfeljebb 1000 sort / 60 oszlopot és a fájl első 200 000 karakterét mutatja; az ezen kívüli cellára eső társ-kijelölés nem jelenik meg.
- Nincs mérve: egy 1000 × 60-as CSV kirajzolásának és görgetésének ideje (Safari, megtekintő és szerkesztő).

### Egységes gombok, vonalak, Liquid Glass (2026-11-25, 2026-11-26)
+ Szemmel nézendő: a rámutatás kiemelése érintőképernyőn, a fejléc gombjai mindegyik témában, a megtekintő eszköztára, a kép rámutatása Liquid Glass témán, a csevegőablak világos Liquid Glass módban, a felugró Megjelenés panel kis ablakban.
+ Liquid Glass: a kattintásgyűrű és a rámutatás áttűnései szemre, más felhasználó kijelölésének glow-ja két böngészővel, a gyors eszközök és a helyi menü üveghatása, a többi négy paletta, mobil.
* A vonal animációja minden húzás alatt szünetel (a nem érintett vonalaké is); nagy lapon a húzás elején és végén az animált vonalak újrarajzolódnak.
* A fejléc gombjai nem kapnak üveghatást (a szerkesztő munkaterületén kívül vannak).
+ Safariban: a futó pötty (szerkesztő, megjelenítő, export), a három vonalméret régi munkalapokon, a fájlnév helyben szerkesztése (ékezetek, Enter, Esc), a gyors eszközök az ablak négy sarkában.

### Igazítás, sarokfogó, vászonszín, színválasztó (2026-11-26)
- Vászonszínű doboz textúrás vásznon (maszkolt takarás): Safariban nincs mérve sok vászonszínű / sok átfedő elem költsége, és a fájldoboz maszk alatt.
* A takarás a doboz szabályos alakját követi, a WhiteBoard szabadkézi körvonalát nem; vászonszínű fájl- és grafikondoboz textúrás vásznon a vászon színét kapja (nem a textúrát).
+ Csoportos húzás közben a rács kivágása és a takarás követése pásztázás / nagyítás közben Safariban szemmel.
+ A sarokfogó érintéssel, ellipszis / rombusz alakú dobozon (a fogó a befoglaló téglalap sarkán áll); a rendszer színválasztójának élő húzása (minden mozdulat ment).

### Szövegszerkesztés a dobozon (.md, doboz szövege, szöveg- és kódfájl; 2026-11-25, 2026-11-26)
+ Kézzel nézendő: holt billentyűs és összetett bevitel (a nyilak után is), húzásos és érintéses kijelölés, jobb gombos menü, Shift+nyíl kijelölés közben a doboz görgetése, nagyított / kicsinyített vászon, körbefuttatott konténerszöveg szerkesztése, füzetlapos (WhiteBoard) .md doboz.
* Szerkesztés közben a markdown jelölés nyersen látszik (a címsor nem nagyobb, ezért a címsor alatti sorok feljebb kerülnek, formázott szövegnél a tördelés eltér); a sorkizárt szöveg balra zárt; AutoSize doboznál a záró üres sor is helyet kér.

### Közös munka (színek, avatarok, kurzorcímke, ping, előadás; 2026-11-26)
+ Két valódi böngészővel / eszközzel: a kurzorcímke olvashatósága világos és sötét vásznon, a ping nyila az ablak sarkaiban és teljes képernyőn, a nyíl fölötti megállás és a kattintás, a megtekintő oldal görgetett állapotban.
+ Két valódi böngészővel: lézer pointer érintéssel (a d3 érintéses nagyítás lézer közben nincs letiltva), előadás teljes képernyőn azonos és eltérő felbontással, a keret rajzolása / méretezése, csevegés és napló a megtekintő oldalon.
* A kurzorcímke választása böngészőnként tárolódik (localStorage), nem a fiókhoz; ha fiókszintű kell, a `UserPreferences`-be tehető.
* A ping hangjához nincs némító kapcsoló.
- Előadás: nagyon nagy lapon a folyamatos követés teljesítménye mérendő.

### Olvasható szövegszín a dobozon (2026-11-26)
+ Safariban, a többi témában és palettán szemmel nézendő.
- A felületet a kitöltés és a vászon színéből számolja: konténerbe tett, átlátszó kitöltésű dobozon (Liquid Glass, áttetsző mód) a konténer színe nem számít, és a vászon textúrája / háttérfényei sem.
* Csak a sima doboz szövegére hat; az üres és szabad háttérmódú doboz, a fájldobozok, a vonalcímkék és a megjegyzés szövege változatlan.

### Teljesítmény: nagyítás, éles kirajzolás (2026-11-24)
- A nagyítás végén 80–190 ms-os képkocka és a táblázatszerkesztés görgetése (~50 fps) nem javult eleget (server/docs/PERF.md „Ami nem javult vagy nyitva maradt”); a `contain: strict` Safariban a foreignObject kattinthatóságát rontotta.
- 100% fölött a nyugalmi réteg megszűnik (`restLayer`): Safariban mérendő a pásztázás / nagyítás indulásakor a megakadás (40–70 ms lehet).
+ 100% fölött a táblázat / CSV / szövegfájl élessége Safariban szemmel.

### Szűkített d3-csomag, külön ablakos szerkesztő (2026-11-25)
+ A pásztázás, az érintéses nagyítás és a „Mind” gomb szemmel nézendő (az automatizált húzás egyik d3-csomaggal sem mozdította a nézetet a vezérelt Safariban).
+ A külön ablakos szövegszerkesztő és a csomag-párbeszéd (folyamatjelző, „Folytatás” gomb) kinézete szemmel nézendő.
