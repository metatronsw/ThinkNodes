# Google-profilkép mint avatar, név nélküli kurzor, meghívás a munkalapra, admin jelenlévők – terv

2026-12-13

## Cél

Aki Google-fiókkal lép be (vagy a fiókjához Google-fiókot kötött), a 32 beépített avatarikon helyett a Google-profilképét
is választhassa avatarnak. Mindenki más számára minden marad a régiben.

## Kiinduló helyzet

- **Google-belépés** (`Sources/ThinkNodes/GoogleSignIn.swift`): OpenID Connect, a hatókör `openid email`. Az ID tokenből
  csak az `email`, az `email_verified` és a `sub` mező kerül ki (`verifiedIdentity`). A tokencserét a tesztek az
  `exchange` lezárással cserélik le.
- **Belépési utak** (`Server.swift`, `login/google/callback`):
  - belépés meglévő fiókba;
  - saját Google-fiók összekötése (`google-link`, Fiókom);
  - hozzáférés-kérés ismeretlen címmel (`/login/request` → `requestAccess`, az admin `approveAccess`-szel hagyja jóvá).
- **Avatar** = egy szám, 1–`avatarCount` (32). Helye: `UserPreferences.avatar` a `.settings.json` fájlban. A felület
  rajzolja ki a `/icons/avatar-N.svg#a` alakzatot a felhasználó színével (`fill`).
- **Ahol avatar látszik:**
  - szerver: `avatarSymbol` (ThinkRender/Rendering.swift), Fiókom, admin felhasználólista, Track sorai,
    oldaltérkép-chat, a résztvevők gombjai;
  - élő szerkesztés: a `Collaboration.swift` résztvevői (`Participant`, `RosterEntry`, `Visitor`, ping, előadó,
    `Cursor`) mind `avatar: Int`-et visznek;
  - kliens: `presence.js` → `avatarSymbol` (ezt használja a `chat.js` és a `ping.js`). Az `editor.js` két helyen maga
    rajzol `<svg><use>`-t. A `mouse.js` a kurzorcímkéhez letölti az SVG-t, és `Image`-ként vászonra rajzolja.
- **CSP** (`Pages.swift`): `img-src 'self' blob: data:`. Külső (googleusercontent) képcím **nem töltődne be**, tehát a
  képet a szervernek kell tárolnia és a saját címéről kiszolgálnia. Ez az adatvédelem miatt is így jó: a nézők böngészője
  nem fordul a Google-höz.

## Javasolt megoldás

### 1. A kép címének megszerzése

- A hatókör `openid email profile` lesz. A `profile` nem érzékeny hatókör, Google-ellenőrzés nem kell hozzá. A Google
  hozzájárulási ablakában ettől megjelenik, hogy a név és a profilkép is megosztásra kerül.
- A `verifiedIdentity` a `picture` mezőt is visszaadja (csak `https://` és `*.googleusercontent.com` gazda fogadható el,
  legfeljebb ~1000 bájt). A `name` mezőt nem használjuk.
- A kép címe a fiók mellé kerül: `User.googlePicture: String?` (a `googleSubject`-hez hasonlóan, a `.settings.json`-ban).
  Minden Google-belépéskor és -összekötéskor frissül. A cím tárolása még nem jelenti a kép letöltését.

### 2. Bekapcsolás: automatikus

- A Google-belépéskor és -összekötéskor a szerver magától letölti a képet, és avatarnak állítja, ha a felhasználónak
  még nincs saját választott ikonja (`UserPreferences.avatar == nil`). Ehhez nem kell semmilyen kattintás, és a
  rendszer nem kérdez semmit.
- Aki már választott ikont, annál az ikon marad. Neki a Fiókom „Avatar és szín” ablakában, az ikonrács előtt egy
  **„Google-profilkép”** gomb jelenik meg; ez akkor látszik, ha a fiókhoz van Google-fiók és ismert kép címe.
- Ha a felhasználó a fotó után egy ikont választ, az avatar ikonra áll vissza, és a tárolt kép **törlődik**. Mivel
  ezzel az `avatar` értéket kap, a következő belépés már nem kapcsolja vissza a fotót. Visszaváltani a fenti gombbal
  lehet.
- Az admin felhasználólistájában a fotó látszik; az admin a mostani módon ikont állíthat be.
- Tárolás: `UserPreferences.photo: Double?`, a letöltés időbélyege. Ez egyben a gyorsítótár-törő érték is. Ha meg van
  adva, a fotó a mérvadó; az `avatar` szám tartalékként megmarad.
- A letöltés a belépést nem késlelteti: a háttérben fut. Ha nem sikerül, az ikon marad, és a következő belépés újra
  megpróbálja.

### 3. Letöltés és tárolás (szerver)

- Forrás: a `googlePicture` cím, a méretet jelölő utótaggal (`=s128-c`, négyzetesre vágva). A szerver így nem
  méretez és nem dekódol képet.
- Kérés `req.client`-tel, 10 s időkorláttal, legfeljebb 256 KB-os válasszal. A tartalomnak a bájtjai alapján JPEG-nek,
  PNG-nek vagy WebP-nek kell lennie; a válasz `Content-Type` fejlécében nem bízunk.
- Hely: `<adatkönyvtár>/.avatars/<felhasználónév>.<ext>`, 0600-as joggal, a `.settings.json` mellett. A tesztekhez a
  letöltő lezárás cserélhető, mint az `exchange`.
- Takarítás:
  - felhasználó törlésekor (`removeUser`), a Google-fiók leválasztásakor és ikonra váltáskor a fájl törlődik, a `photo`
    kikerül;
  - felhasználó átnevezésekor (ha van ilyen út) a fájl is átnevezendő.
- Frissítés: a 7. pont szerint.

### 4. Kiszolgálás

- Végpont: `GET /avatar/<név>?v=<photo>`.
  - Csak bejelentkezett felhasználónak; vendégnek 404 (lásd a döntéseket).
  - Fejlécek: `Cache-Control: private, max-age=31536000, immutable` (a `v` miatt), `X-Content-Type-Options: nosniff`,
    `Content-Security-Policy: sandbox; default-src 'none'`.
- Kerülendő, hogy minden helyen külön ki kelljen számolni a fotó címét. Ehhez egy közös segéd kell, amely egy név és a
  beállítások alapján a `(avatar, photo)` párt adja; a mostani `settings.preferences?[name]?.avatar ?? 1` kifejezések
  ~10 helyen erre cserélődnek.

### 5. Megjelenítés

- **Szerveroldali HTML:** az `avatarSymbol` mellé jön egy `avatarMarkup(avatar:photo:color:classes:)` segéd. Ha van fotó,
  `<img class="… avatar-photo" src="/avatar/…" alt="">` lesz belőle, kerek vágással és a felhasználó színével rajzolt
  vékony kerettel (`box-shadow`/`outline` a `--peer-color`-ral). Különben a mostani SVG. Ugyanabban a méretben jelenik
  meg, mint az ikon, így az elrendezés nem változik.
- **Élő szerkesztés (JSON):** minden résztvevő-adat (Participant, RosterEntry, ping, előadó, Cursor, chatüzenet) kap egy
  `photo` mezőt (a kész cím vagy `null`). Az `avatar` szám marad, így a régi kliens is működik.
- **Vendég:** ahol a válasz címzettenként készül, vendégnek a `photo` mező nem kerül bele. Ahol egy közös üzenet megy a
  szoba minden tagjának, ott a kliens hagyja figyelmen kívül a `photo` mezőt, ha nincs bejelentkezve. A vendégnél így
  mindenhol az ikon marad, és a végpont úgysem adná ki neki a képet.
- **Kliens:**
  - a `presence.js` `avatarSymbol(avatar, color, className, photo)` fotónál `<img>`-et ad;
  - az `editor.js` két saját `<svg><use>` helye erre a segédre áll át;
  - a `mouse.js` `avatarImage` fotónál a saját originről tölti az `Image`-et, ezért a vászon nem lesz „tainted”, és a
    kör alakú vágást a rajzolásnál kapja. A kurzor címkéjéről a 8. pont szól.
- A `Collaboration.swift` most akkor küld frissítést, ha az `avatar` vagy a `display` változik (`room.peers[client]?.avatar
  != user?.avatar`); ez a feltétel a `photo` változására is figyeljen.

### 6. Hozzáférés-kérés (külön, későbbi fázis)

- A kérelem eltárolja a kép **címét** (`AccessRequest.picture`), magát a képet nem.
- Jóváhagyáskor a cím átkerül az új fiók `googlePicture` mezőjébe, így a felhasználó az első belépés után egy kattintással
  bekapcsolhatja a fotót.
- Az admin kérelemlistájában nem jelenik meg kép: a kérelmező még nem egyezett bele, és ehhez a kérelem idején kellene
  letölteni.

### 7. Mikor és hogyan frissül a fotó

**Korlát:** a Google a kép *címét* csak belépéskor, az ID tokenben adja meg. Frissítő tokent (offline hozzáférést) nem
kérünk, ezért a szerver magától nem tudhatja meg, ha valaki új profilképet állított be. A régi cím a Google-nél
általában tovább él, és a régi képet adja vissza.

**Döntés: csak belépéskor, automatikusan. Kézi gomb és háttérben futó, időzített lekérdezés nincs.**

- **Minden Google-belépéskor és -összekötéskor:**
  - ha a `picture` cím változott, a szerver a háttérben letölti az új képet;
  - ha a cím ugyanaz, de a kép 30 napnál régebbi, a szerver újra letölti, és összeveti a tárolt kép kivonatával
    (SHA-256). Csak eltérésnél ír új fájlt és új `photo` időbélyeget;
  - egyik eset sem késlelteti a belépést; ha a letöltés nem sikerül, a régi kép marad.
- Aki ritkán lép be Google-lal (hosszan élő munkamenet), annál az új kép a következő Google-belépéskor jelenik meg.
- **Minden kliensnél:** az új `photo` időbélyeg miatt a kép címe (`?v=`) megváltozik. Az élő szerkesztés résztvevői a
  mostani `accountChanged` és `avatar`/`display` változásjelzésen keresztül kapják meg, újratöltés nélkül.
- **Admin:** az admin felhasználólistájában látszik a fotó utolsó frissítésének ideje.

### 8. A megosztott egérkurzor címkéje: név nélkül

- A többiek kurzora mellett **nem jelenik meg a név**. Ha a felhasználónak Google-fotója van, csak a fotó látszik
  (kerek, a felhasználó színével keretezve). Ha nincs, csak a színezett ikon (mint most, fehér szegéllyel).
- **Vendég:** most nála csak a „Vendég” név látszik. Helyette egy külön **vendégikon** jelenik meg a vendég színével, és
  mellette (vagy rajta, kis jelvényként) a **vendég száma**: 1, 2, 3…
  - A számot a szerver adja a szobában, érkezési sorrendben: a legkisebb szabad szám. Amíg a vendég a lapon van, a
    száma nem változik; ha kilép, a szám felszabadul. Ugyanannak a munkamenetnek (sütinek) a fülei ugyanazt a számot
    kapják.
  - A szám a résztvevők adataiban új mezőként megy (`guest: Int?`). A jobb alsó sarok listájában és a ping nyilán is
    ugyanez látszik: „Vendég 2”.
  - Új ikonfájl: `Public/icons/guest-avatar.svg`. Ez nincs a választható 32 ikon között (más a neve, hogy az `avatar-N.svg` készlet ne változzon).
- Mindkét rajzolási mód érintett a `mouse.js`-ben: a vászonra rajzolt (`paint`, a szerkesztő alapja) és az SVG-jelölős
  (`label`). A címke („pill”) és a szövegszélesség mérése kikerül, ami a kurzorrajzolást még olcsóbbá is teszi.
- Hogy ki kicsoda, azt a jobb alsó sarok résztvevőlistája mutatja (ugyanaz a fotó vagy ikon, mellette a név).
- Ez a fotótól függetlenül is elkészíthető (ikonnal már most), ezért a 2. fázissal együtt is mehet.

### 9. Meghívás a munkalapra

**Cél:** a projektben jelen lévő, bejelentkezett felhasználót egy kattintással meghívhatjuk arra a lapra, ahol mi
vagyunk.

**Felület (küldő):**
- A jobb alsó sarokban most a névre kattintva a csevegés nyílik meg. Helyette egy kis menü nyílik:
  - **„Meghívás a munkalapra”**;
  - „Üzenet” (a mostani viselkedés: a csevegés a nevét megemlítve).
- A meghívás azoknál jelenik meg, akik a projektben vannak, de nem ezen a lapon (a szürke, „elsewhere” gombok: másik
  lap vagy az oldaltérkép).
- Elküldés után rövid visszajelzés: „Meghívó elküldve: Anna”. A gomb 30 másodpercig nem küld újra ugyanannak.
- Keresőparancs (AGENTS.md szabály): `/meghivas` (magyar névvel), amely a jelenlévők közül választtat. A parancs `mcp`
  mezője az alábbi MCP-eszközre mutat.

**MCP-eszköz:** `invite_to_sheet` (`Sources/ThinkMcp/McpLive.swift`, a `ping` mellé).
- Bemenet: a lap címe (útja) és a címzett felhasználóneve.
- A küldő a token gazdája. A címzett sávjában ez látszik: „Anna meghív (MI-ügynökön keresztül) a(z) „Lap neve” lapra.”
- Az ellenőrzés ugyanaz, mint a felületről: a token gazdája olvashatja a lapot, a címzett jelen van a projektben és
  olvashatja a lapot, és él az ismétlési korlát.
- Visszatérési érték: „elküldve”, vagy a hiba oka. A címzett válaszát az eszköz nem várja meg.
- Az ügynöknek nincs nézete a lapon, ezért az „Odamegyek” itt a címzett saját nézetével nyitja meg a lapot.
- Mellé kell egy lekérdezés is: ki van éppen jelen a projektben. Ha a meglévő MCP-eszközök ezt nem adják meg, a
  `list_present_users` is elkészül (és ennek is lesz keresőparancsa, vagy indokkal az `mcpSkipped`-be kerül).

**Felület (címzett):**
- A címzett szerkesztőjében (vagy oldaltérképén) felül, a mostani átadási sáv (`handoverBar`) mintájára egy sáv jelenik
  meg: *[fotó vagy ikon] Anna meghív a(z) „Lap neve” lapra.* **[Odamegyek] [Most nem]**.
- „Odamegyek”: a lap megnyílik ugyanabban a fülön, és a nézet **a meghívó nézetére** áll: ugyanaz a középpont és
  nagyítás, amit a meghívó a küldés pillanatában látott. Ezt a meghívó maga küldi a meghívóval (mint az előadásnál a
  `rect`). A címzett ezután szabadon mozoghat, nem követi a meghívót.
- „Most nem”: a küldő rövid jelzést kap: „Anna most nem tud jönni.”
- Ha a címzett több fülön is a projektben van, mindegyikben megjelenik a sáv; ha az egyikben válaszol, a többiben
  eltűnik.
- A meghívó 2 perc után magától eltűnik. Nem tárolódik, a szerver újraindulásával elvész.

**Szerver:**
- Új művelet az élő szobában (WebSocket), mint a `ping` vagy a `present-goto`: `invite`, a címzett nevével.
- Ellenőrzés:
  - a küldő be van jelentkezve, és a lapon van;
  - a címzett éppen jelen van a projektben (`peopleLocked`);
  - a címzett olvashatja a lapot. Ha nem, a küldő hibaüzenetet kap: „Anna nem láthatja ezt a lapot.”
- Kézbesítés a címzett minden helyére:
  - a projekt szobáiban a WebSocketjén (mint a `broadcastPeople`), azonnal;
  - az oldaltérképen a következő jelenléti válaszban (`/api/sitemap-presence`, 20 másodpercenként), tehát legfeljebb
    20 s késéssel.
- A válasz (`invite-answer`: elfogad / most nem) ugyanezen az úton megy vissza a küldőhöz, és lezárja a címzett többi
  fülén is a sávot.
- Korlát: küldőnként és címzettenként 30 másodpercenként egy meghívó.

**Tesztek:**
- egységteszt: jogosultság, nem jelenlévő címzett, olvasási jog hiánya, ismétlési korlát, lejárat;
- Chrome-próba két tesztfelhasználóval (`test/meghivas`): az egyik a lapon, a másik egy másik lapon, illetve az
  oldaltérképen.

### 10. Admin: ki van bejelentkezve, és hol jár

**Cél:** az admin oldalon élőben látszik, ki van éppen a szerveren, és merre jár.

**Megjelenés:** új szakasz az admin oldalon, **„Jelenlévők”**, a „Felhasználók” fölött, teljes szélességben. Soronként
egy felhasználó:
- **[fotó vagy ikon] Név** (megjeleníthető névvel, ha van). Szürke, ha minden helyén háttérben van (`away`).
- **Projekt** (link a projekt oldaltérképére), és azon belül a hely:
  - „Oldaltérkép” (és a mappa, ha nem a gyökérben van), vagy „Chat”;
  - „Lap: Mappa/Lap – szerkeszti” vagy „– nézi”, linkkel a lapra.
- Ha valaki több helyen is jelen van (több fül vagy projekt), egy sorban, a helyek felsorolva (mint a jelenlévők
  felugró ablakában).
- Akik be vannak jelentkezve, de egyik projektben sincsenek (főoldal, Fiókom, admin): „Projekten kívül”, a legutóbbi
  aktivitás idejével („2 perce”).
- A szakasz alján a vendégek száma projektenként: „Vendégek: Demo 3, Teszt 1”.

**Adatok:**
- A projekteken belüli helyek már megvannak: a `Collaboration` szobái és az oldaltérkép látogatói (`peopleLocked`,
  `ProjectPlace`: lap, mappa, chat, szerkeszti, háttérben). Új egy szerverszintű összesítő: `serverPeople()`, amely
  minden projektkulcsra lefuttatja ugyanezt, és felhasználónként egyesíti.
- A „Projekten kívül” sorhoz könnyű, csak memóriában élő nyilvántartás kell: a bejelentkezett kérések
  (`session(req, …)`) felhasználónként feljegyzik a legutóbbi időpontot. Ez nem írja a lemezt. 15 perc csend után a
  felhasználó kikerül a listából.

**Frissítés:**
- A jelenlét sűrűn változik, ezért nem az egész admin oldal frissül (`live.pages.subscribe(.admin)`), hanem csak ez a
  szakasz: egy kis végpont (`GET /admin/presence`, csak adminnak) HTML-részletet ad, a lap 10 másodpercenként és a
  látható fülön kéri le (rejtett fülön szünetel).
- A szkript nélküli admin oldalon a szakasz az oldal betöltésekor érvényes állapotot mutatja.

**Jogosultság és adatvédelem:** csak admin látja. Semmi nem tárolódik a lemezen, és nincs előzmény: mindig csak a
pillanatnyi állapot látszik.

**Kapcsolódás:** a sor nevére kattintva az admin innen is küldhet meghívót (9. pont), ha éppen egy lapon van. Ez a 9. pont
után, külön lépésben jöhet.

**MCP:** a `list_present_users` eszköz (9. pont) a token projektjének jelenlévőit adja (adminnak sem a többi
projektét: az MCP-token egy projekthez kötött); a szerver egészét az admin oldal mutatja.

**Tesztek:** egységteszt az összesítőre (két projekt, egy felhasználó több helyen, vendégek, lejárat), és az admin
végpont jogosultságára (nem admin: 403).

## Fázisok

1. **Szerver (fotó):** `profile` hatókör, a `picture` ellenőrzése, a `googlePicture` tárolása, letöltés, tárolás és
   frissítés (7. pont), a `/avatar/<név>` végpont, takarítás. Egységtesztek: ID token `picture`-rel vagy anélkül,
   idegen gazdájú cím elutasítása, letöltés hamis lezárással (túl nagy, nem kép, hiba), változatlan kép (a kivonat
   egyezik, nincs új időbélyeg), törlés és leválasztás utáni takarítás, a végpont jogosultsága.
2. **Meghívás a munkalapra** (9. pont) és a **név nélküli kurzorcímke** (8. pont, egyelőre ikonnal).
3. **Admin: jelenlévők** (10. pont), egyelőre ikonnal; a fotó a 4. fázistól jelenik meg itt is.
4. **Fiókom és admin:** a választó gomb és a fiók képe (`account-big-avatar`), az admin lista (a fotó frissítésének
   idejével); a szerveroldali `avatarMarkup` mindenhol (Track, chat, oldaltérkép, résztvevők, admin jelenlévők).
5. **Élő szerkesztés:** a `photo` mező a `Collaboration.swift` minden adatában, `presence.js`, `editor.js`, `mouse.js`
   (a kurzoron a fotó). Ellenőrzés: a `CollaborationTests` frissítése, és Chrome-próba két felhasználóval (az egyiknek
   fotója van) a Test projekt `test/avatar` mappájában.
6. **Hozzáférés-kérés:** a kép címének átvétele (6. pont).
7. **Dokumentáció:** a `server/deploy/GOOGLE.md` (hatókörök: már `profile` is, és mit tárol a szerver), a `README.md`, a
   `CHANGES.md`, valamint a `server/Public/utmutato.html` avatarról, kurzorról, meghívásról és az admin jelenlévőkről
   szóló része.

Tesztmódban (`--test`) nincs Google-belépés, ezért a helyi böngészős próbához egy tesztfiókra kézzel kell képet tenni
(egy tesztsegéd, amely egy fájlt a `.avatars` alá másol és beállítja a `photo` mezőt). A valódi Google-folyamat kézi
próba (`+`).

## Döntések (2026-12-13)

1. **Bekapcsolás: automatikus.** Az első Google-belépéskor a fotó lesz az avatar, ha a felhasználó még nem választott
   ikont (2. pont).
2. **Csak a Google-profilkép.** Saját kép feltöltése nem lesz, ezért szerveroldali képméretezés sem kell.
3. **Vendégek: ikont látnak.** A fotó csak bejelentkezett felhasználóknak látszik (4. és 5. pont).
4. **Semmi kézi lépés, semmi kérdés.** A ThinkNodes nem kér külön engedélyt, és nincs bekapcsoló lépés: a `profile`
   hatókör mindig benne van a kérésben, a kép magától érkezik. Egyetlen dolog nem a mi kezünkben van: a Google a
   meglévő Google-fiókos felhasználóktól a következő belépéskor **egyszer** a saját ablakában jóváhagyást kér a
   bővebb adatkörre (név, profilkép). Ezt a ThinkNodes nem tudja elhagyni, és utána nem ismétlődik.
5. **Frissítés: csak belépéskor**, automatikusan; kézi gomb nincs (7. pont).
6. **Kurzor: név nélkül.** Fotó, vagy ha nincs, ikon; a vendégnél vendégikon és a vendég száma (8. pont).
7. **Meghívás:** a 2. fázis. „Odamegyek” után a nézet a meghívó nézetére áll (9. pont).
8. **Meghívás MCP-eszközzel is** (`invite_to_sheet`, 9. pont).
9. **Admin: jelenlévők** az admin oldalon, élőben (10. pont).

## Megvalósítás (2026-12-13)

Mind a hét fázis elkészült; a kézi, böngészős ellenőrzés a felhasználóé. Eltérések a tervtől:

- A vendégikon fájlja `Public/icons/guest-avatar.svg` (nem `avatar-guest.svg`), hogy a választható `avatar-N.svg`
  készlet (és a darabszámát ellenőrző teszt) ne változzon.
- A vendégek kurzora eddig egyáltalán nem volt megosztva; most a szerkesztő (színnel rendelkező) vendégé igen, a
  vendégikonnal és a sorszámmal.
- `list_present_users`: projekt-szintű (lásd fent).
- A meghívó nézete a meghívó teljes látható vászonterülete (munkalap-koordinátában); érkezéskor a címzett nézete ezt
  tölti ki (`fitRect`, az előadás követésével közös).
- Az admin „Jelenlévők” a `GET /admin/presence` HTML-darabját 10 mp-enként kéri (`Public/admin-presence.js`, csak
  látható fülön); a „Projekten kívül” sor a bejelentkezett kérések memóriabeli idejéből jön (15 perc).
- A szerveren rajzolt oldalakon (Log, oldaltérkép csevegése és jelenlévői, fejléc, Fiókom, admin) a fotó SVG-be ágyazott
  kép (`avatarMarkup`), mert a CSP a stílus-attribútumot tiltja; a kliens (szerkesztő, Log) `<img>`-et használ.
- Tesztek: `Tests/ThinkNodesTests/UserPhotoTests.swift`, `InviteTests.swift`; a `McpTests` eszközlistája bővült.
