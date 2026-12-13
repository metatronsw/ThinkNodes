# Google-bejelentkezés beállítása az éles szerveren

Ez a leírás a Fedora szerverre telepített ThinkNodes szolgáltatásra vonatkozik (`server/deploy/daemon.sh`).
A Google-bejelentkezés nem kötelező: amíg nincs beállítva, a belépőoldalon csak a felhasználónév és a jelszó látszik.

Állapot (2026-12-11): a kód tesztekkel ellenőrzött, de valódi Google OAuth-klienssel még nem futott. Az első éles belépés a tényleges próba; ha nem megy, a „Hibakeresés” fejezet segít.

A parancsok a szerveren root-ként értendők (más felhasználóval `sudo` kell eléjük). A telepítés mappája a példákban `/opt/thinknodes`.

Rövid út, ha a Google-nál már megvan az OAuth-kliens és a letöltött `client_secret_….json`: a 3. fejezet „A letöltött JSON-fájlból” része, majd a 4. és az 5. fejezet.

## Mit ad, és mit nem

- A belépőoldalon megjelenik a „Belépés Google-fiókkal” gomb. A jelszavas belépés változatlanul megmarad.
- A Google csak azonosít: megmondja a szervernek, hogy a böngésző előtt ülő személy melyik e-mail-cím tulajdonosa. Hogy ki mit láthat és szerkeszthet, azt továbbra is a ThinkNodes-fiók szerepköre és a projektek jogosultságai döntik el.
- A Google-től magától nem jön létre új fiók. Belépni csak azzal a Google-fiókkal lehet, amelynek az e-mail-címét az adminisztrátor hozzárendelte egy ThinkNodes-felhasználóhoz. Ha az adminisztrátor bekapcsolja, az ismeretlen Google-fiók hozzáférést kérhet, amelyet az adminisztrátor bírál el (lásd „Hozzáférés-kérés”).
- A szerver a Google-től az e-mail-címet és az alap profilt kéri (`openid email profile`), naptárat, fájlokat nem. A profilból csak a profilkép címét használja (a nevet nem). A Google-fiókról ezt tárolja: az e-mail-címet, a fiók állandó azonosítóját (lásd „A Google-fiók állandó azonosítója”), a profilkép címét és a képet magát (lásd „Profilkép mint avatar”).

## Előfeltételek

1. **Nyilvános domainnév.** A Google visszatérési címnek csak `https://` kezdetű, valódi végződésű (`.hu`, `.com`…) domainnevet fogad el. IP-címet (`https://192.168.0.10/…`) és `.local` nevet nem. A névnek nem kell az internetről elérhetőnek lennie: a Google maga soha nem csatlakozik a szerverhez, csak a felhasználó böngészőjét irányítja vissza, ezért belső hálózati címre mutató DNS-név is megfelel.
2. **HTTPS.** A szolgáltatás alapból HTTPS-en fut a 443-as porton, ez megfelel. A beépített LAN-tanúsítvánnyal is működik (a Google nem ellenőrzi a szerver tanúsítványát), de a böngészőknek ugyanúgy meg kell bízniuk benne, mint eddig.
3. **Google-fiók a Google Cloud Console-hoz** (bármelyik, ingyenes; nem kell fizetős szolgáltatás).
4. **A Google-bejelentkezést tartalmazó ThinkNodes-verzió** a szerveren (lásd „Telepítés”).

## 1. OAuth-kliens létrehozása a Google-nál

A Google időnként átnevezi a menüket; a lényeg a három dolog: hozzájárulási képernyő, „Web application” típusú kliens, visszatérési cím.

1. Nyisd meg: <https://console.cloud.google.com/>, és hozz létre egy projektet (pl. „ThinkNodes”), vagy válassz egy meglévőt.
2. **Hozzájárulási képernyő** („APIs & Services → OAuth consent screen”, újabb felületen „Google Auth Platform → Branding / Audience”):
   - Alkalmazásnév (ezt látják a felhasználók a Google oldalán, pl. „ThinkNodes”) és egy kapcsolattartó e-mail-cím.
   - Felhasználói kör: **External** (bármilyen Google-fiók), vagy **Internal**, ha Google Workspace-szervezeted van, és csak a szervezet tagjai lépnek be.
   - Hatókörök (scopes): `openid`, `email` és `profile` (a profilkép miatt). Ezek nem érzékeny hatókörök, a Google ellenőrzési eljárása nem kell hozzájuk. A Google az első belépéskor egyszer hozzájárulást kér; a `profile` hatókör miatt a korábban már belépett felhasználóktól is egyszer újra.
   - External esetén a közzétételi állapot kezdetben **Testing**: ekkor csak a „Test users” listára felvett Google-fiókok tudnak belépni (legfeljebb 100). Ha ennél többen lesznek, vagy nem akarod a listát karbantartani, állítsd **In production** állapotra.
3. **Kliens** („APIs & Services → Credentials → Create credentials → OAuth client ID”, újabb felületen „Clients → Create client”):
   - Application type: **Web application**.
   - **Authorized redirect URIs**: pontosan az a cím, amelyen a felhasználók a szervert elérik, a `/login/google/callback` útvonallal:

     ```
     https://thinknodes.pelda.hu/login/google/callback
     ```

     Karakterre egyeznie kell: `https`, ugyanaz a gazdanév, a végén nincs `/`. Ha a szerver nem a 443-as porton fut, a port is része (`https://thinknodes.pelda.hu:8443/login/google/callback`). Ha több címen is elérhető a szerver, mindegyiket fel kell venni.
   - Az „Authorized JavaScript origins” mezőt hagyd üresen, nincs rá szükség.
4. A létrehozás után a Google megmutatja a **Client ID**-t (`…apps.googleusercontent.com` végű) és a **Client secret**-et, és letölthető egy `client_secret_….json` fájl, amelyben mindkettő benne van. A titkot újabban csak létrehozáskor lehet teljes egészében kimásolni vagy letölteni; ha elveszett, új titkot kell készíteni a kliens oldalán.

## 2. Telepítés a szerveren

Két dolog kell a szerveren: a szolgáltatásban a beállítófájl beolvasása (`EnvironmentFile`) és maga a beállítófájl. Mindkettőt a `daemon.sh` készíti el. Ellenőrzés:

```sh
systemctl cat thinknodes | grep EnvironmentFile
ls -l /var/lib/thinknodes/thinknodes.env
```

Ha mindkettő megvan, ez a lépés kész. Ha valamelyik hiányzik, futtasd újra a `daemon.sh`-t. Ez biztonságos: a meglévő adatokhoz, fiókokhoz és a már kitöltött beállítófájlhoz nem nyúl, de a rendszercsomagokat és a Swiftet is frissíti, ezért tovább tart, mint a szokásos frissítés.

```sh
/opt/thinknodes/server/deploy/daemon.sh
```

A `daemon.sh` a végén kiírja a Google-bejelentkezés állapotát (`Google sign-in: off` vagy `on`).

A szokásos frissítés (`server/deploy/update.sh`) a kódot frissíti, de a szolgáltatás fájlját és a beállítófájlt nem hozza létre.

Figyelem: a `daemon.sh` minden futáskor újraírja a `/etc/systemd/system/thinknodes.service` fájlt. Ha abban kézzel módosítottál valamit (pl. saját tanúsítvány: `--tls-cert:`, `--tls-key:`), azt a futtatás után újra be kell írni.

## 3. A kliensadatok megadása

A beállítófájl: `/var/lib/thinknodes/thinknodes.env`. A `daemon.sh` hozza létre, csak a `thinknodes` felhasználó (és a root) olvashatja.

### A letöltött JSON-fájlból

Ha megvan a Google-tól letöltött `client_secret_….json`, ez a parancs kiolvassa belőle a két értéket, és a beállítófájl végére írja (a fájl nevét igazítsd a sajátodhoz):

```sh
python3 -c 'import json,sys; w=json.load(open(sys.argv[1]))["web"]; print("THINKNODES_GOOGLE_CLIENT_ID="+w["client_id"]); print("THINKNODES_GOOGLE_CLIENT_SECRET="+w["client_secret"])' client_secret_think-nodes.json >> /var/lib/thinknodes/thinknodes.env
```

- Ha a parancs `KeyError: 'web'` hibával áll meg, a kliens nem „Web application” típusú; ilyet kell létrehozni (1. fejezet).
- A Google-nál felvett visszatérési címeket ez mutatja meg (ezek nem titkosak): `python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["web"].get("redirect_uris"))' client_secret_think-nodes.json`. Szerepelnie kell köztük a `https://DOMAIN/login/google/callback` címnek, különben a Google-nál pótolni kell.
- A parancsot egyszer futtasd. Ha a fájlban egy változó többször szerepel, az utolsó érvényes.
- Utána a JSON-fájlt töröld a szerverről, vagy tedd csak a root számára olvashatóvá (`chmod 600`): ugyanazt a titkot tartalmazza.

### Kézzel

```sh
nano /var/lib/thinknodes/thinknodes.env
```

Vedd ki a `#` jelet a két sor elől, és írd be az értékeket:

```
THINKNODES_GOOGLE_CLIENT_ID=1234567890-abcdefg.apps.googleusercontent.com
THINKNODES_GOOGLE_CLIENT_SECRET=GOCSPX-…
```

Szabályok: soronként egy `NÉV=érték`, idézőjel és az `=` körüli szóköz nélkül. Mindkét érték kell; ha bármelyik hiányzik vagy üres, a Google-bejelentkezés kikapcsolva marad.

### Újraindítás

```sh
systemctl restart thinknodes
journalctl -u thinknodes -n 30 --no-pager | grep -i google
```

Ha be van kapcsolva, a naplóban ez áll: `Google sign-in: enabled (callback path /login/google/callback)`.

Az újraindítás minden bejelentkezett felhasználót kiléptet (a munkamenetek a szerver memóriájában vannak), a nem mentett szerkesztések miatt érdemes csendes időpontban végezni.

### Ha a szerver proxy mögött van

A szerver a visszatérési címet abból a gazdanévből képezi, amelyet a böngésző kérése tartalmaz (`https://GAZDANÉV/login/google/callback`). Ha a felhasználók más címet látnak, mint a szerver (fordított proxy, porttovábbítás más portra), add meg kézzel a beállítófájlban, pontosan úgy, ahogy a Google-nál szerepel:

```
THINKNODES_GOOGLE_REDIRECT=https://thinknodes.pelda.hu/login/google/callback
```

## 4. Google-fiókok hozzárendelése a felhasználókhoz

Kétféleképpen kerülhet Google-fiók egy felhasználóhoz.

**A felhasználó maga köti össze (Fiókom).** Jelszóval belépve a Fiókom oldalon (`/account`) a „Google-fiók” gomb, majd „Google-fiók összekötése”. A Google-nál kiválasztja a fiókját, és visszatérve a fiókja össze van kötve; az e-mail-cím a Google-től jön, elírni nem lehet. Leválasztani ugyanitt tudja, a jelenlegi jelszavával. Az első adminisztrátornak is ez a legegyszerűbb út.

**Az adminisztrátor rendeli hozzá.**

1. Lépj be adminisztrátorként (jelszóval), és nyisd meg a Beállítások oldalt: `/admin`.
2. A „Felhasználók” résznél minden sorban megjelent a **Google-fiók** mező. Írd be a felhasználó Google-fiókjának e-mail-címét, és mentsd.
3. Új felhasználónál a jelszó elhagyható, ha Google-fiókot adsz meg. Az ilyen fiókba csak Google-lal lehet belépni, amíg később jelszót nem kap.

Tudnivalók:

- Egy e-mail-cím csak egy felhasználóhoz tartozhat. A cím kis- és nagybetűi nem számítanak.
- A cím a Google-fiók elsődleges címe legyen (amit a Google a fiókválasztóban mutat), nem egy alias.
- A mező kiürítése és mentése leválasztja a Google-fiókot. Az ezzel a fiókkal bejelentkezett munkamenetek azonnal megszűnnek; a jelszavas belépés megmarad.
- A Google-fiók mező csak akkor látszik az adminoldalon, ha a Google-bejelentkezés be van kapcsolva.
- A hozzárendelés a projektadatok között, a `/var/lib/thinknodes/Projects/.settings.json` fájlban tárolódik (a felhasználó `google` és `googleSub` mezője), így a mentésekkel együtt mozog.

### A Google-fiók állandó azonosítója

Az első sikeres belépéskor (vagy a Fiókom oldali összekötéskor) a szerver a cím mellé rögzíti a Google-fiók állandó azonosítóját (`sub`). Ettől kezdve a fiók ehhez a Google-fiókhoz tartozik, nem pusztán a címhez:

- Ha a címet később egy másik Google-fiók kapja meg, azzal nem lehet belépni.
- Ha a Google-fiók e-mail-címe megváltozik, a ThinkNodes-fiók a következő belépéskor átveszi az új címet.
- Ha az adminisztrátor másik címet ír a felhasználóhoz, az azonosító törlődik, és az új fiók első belépése rögzíti újra.

## Profilkép mint avatar

- Google-belépéskor a szerver letölti a felhasználó Google-profilképét (128×128 képpont, legfeljebb 256 KiB, JPEG / PNG / WebP), és ha a felhasználó nem választott saját avatar ikont, ez lesz az avatarja. Ikon választásával a kép törlődik; a Fiókom → Avatar és szín ablakban a „Google-profilkép” gombbal vissza lehet állni.
- Csak `*.googleusercontent.com` HTTPS-cím fogadható el. A kép a projektadatok között, a `/var/lib/thinknodes/Projects/.avatars/<felhasználó>.img` fájlban tárolódik (a felhasználó `googlePicture` mezője a címe); a böngésző a szerver saját címéről (`/avatar/<felhasználó>`) kapja, a Google-hoz nem fordul.
- Frissítés csak belépéskor, automatikusan: ha a Google más képcímet ad, vagy a tárolt kép 30 napnál régebben volt ellenőrizve, a szerver újra letölti (azonos képnél csak az ellenőrzés ideje változik).
- A képet csak bejelentkezett felhasználók látják; a vendégek az avatar ikonokat.
- A Google-fiók leválasztásakor, a cím cseréjekor és a felhasználó törlésekor a kép törlődik.
- Hozzáférés-kérésnél a kérelem megőrzi a képcímet; jóváhagyáskor a kép rögtön az új fiók avatarja lesz.

## Hozzáférés-kérés

Alapból ki van kapcsolva: az ismeretlen Google-fiók csak elutasító üzenetet kap. Bekapcsolva a felhasználó maga kérhet fiókot, de belépni csak adminisztrátori jóváhagyás után tud.

**Bekapcsolás:** `/admin` → „Hozzáférés” → „Ismeretlen Google-fiókkal lehet hozzáférést kérni”. Alatta megadható, mely e-mail-domainekről fogad a szerver kérelmet (pl. `ceg.hu, masik.com`); üresen hagyva bármelyik Google-fiók kérhet.

**A felhasználó oldaláról:**

1. A belépőoldalon a „Belépés Google-fiókkal” gombbal azonosítja magát a Google-nál.
2. Mivel a címéhez nincs fiók, a „Hozzáférés kérése” oldalra jut. Itt megad egy kért felhasználónevet (betű, szám, kötőjel; a szerver az e-mail-címből javasol egyet), és elküldi.
3. Ha később újra a Google-gombbal próbál belépni, azt látja, hogy a kérelme elbírálásra vár, vagy hogy elutasították. Jóváhagyás után ugyanezzel a gombbal belép. Értesítést nem kap (a szerver nem küld e-mailt), ezért érdemes szólni neki.

**Az adminisztrátor oldaláról:**

- A fejléc **Admin** gombján piros jelvény mutatja, hány kérelem vár; minden oldalon látszik, és új kérelemnél magától frissül. Az adminoldal tetején a „Teendők” lista a kérelmekhez visz.
- A „Hozzáférési kérelmek” panelen minden kérelemnél látszik az e-mail-cím és a beadás napja. A felhasználónév átírható, a szerepkör választható (alapból Vendég), majd **Jóváhagyás** vagy **Elutasítás**.
- Jóváhagyáskor jelszó nélküli fiók jön létre, amelybe a kérelmező a Google-fiókjával tud belépni. Ha a megadott név egy meglévő, Google-fiók nélküli felhasználóé, új fiók helyett a cím ahhoz a felhasználóhoz kapcsolódik, a szerepköre nem változik.
- Elutasítás után a cím nem tud újra kérni. Az „Elutasított címek” listában a **Feloldás** gombbal ez visszavonható; az is feloldja, ha az adminisztrátor a címet kézzel hozzárendeli egy felhasználóhoz.

**Korlátok:** címenként egy kérelem él (az újabb a régit váltja), egyszerre legfeljebb 50 kérelem várhat, az elbírálatlan kérelem 30 nap után megszűnik. A kérelem önmagában semmilyen hozzáférést nem ad.

## 5. Kipróbálás

1. Jelentkezz ki, nyisd meg a `/login` oldalt: a jelszavas űrlap alatt ott a „Belépés Google-fiókkal” gomb. A szervert azon a címen nyisd meg, amelyet a Google-nál visszatérési címként felvettél.
2. A gomb a Google fiókválasztójára visz. Válaszd azt a fiókot, amelyet az előbb hozzárendeltél.
3. A Google visszairányít, és be vagy lépve; ha egy védett oldalról indultál, oda jutsz vissza.

Érdemes egy nem hozzárendelt Google-fiókkal is megpróbálni: a belépőoldalon ezt kell látni: „A(z) … Google-fiókhoz nem tartozik ThinkNodes-fiók.”

## Hogyan működik

Szabványos OpenID Connect „authorization code” folyamat, PKCE-vel:

1. **Indítás** (`GET /login/google`; a Fiókom oldali összekötésnél `GET /account/google`): a szerver három véletlen értéket készít (state, nonce, PKCE-ellenőrző), eltárolja a böngésző munkamenetében, és átirányít a Google-hoz a kliensazonosítóval és a visszatérési címmel.
2. **Azonosítás a Google-nál**: a felhasználó a Google oldalán választ fiókot és adja meg a jelszavát. A ThinkNodes a Google-jelszót soha nem látja.
3. **Visszatérés** (`GET /login/google/callback`): a Google egy egyszer használható kóddal küldi vissza a böngészőt. A szerver ellenőrzi, hogy a state ugyanaz-e, amit ő adott ki ennek a böngészőnek (így más nem tud idegen belépést ráerőltetni a felhasználóra).
4. **Kódbeváltás**: a szerver közvetlenül, HTTPS-en a Google-hoz fordul (`oauth2.googleapis.com/token`), és a kódot a klienstitokkal és a PKCE-ellenőrzővel egy azonosító tokenre váltja. Ehhez a szervernek ki kell látnia az internetre.
5. **Ellenőrzés**: a tokenben a szerver megnézi, hogy a Google adta-e ki, ennek a kliensnek szól-e, nem járt-e le, a nonce egyezik-e, és hogy a Google igazoltnak jelzi-e az e-mail-címet.
6. **Fiók keresése**: a szerver előbb a Google-fiók állandó azonosítója, aztán az e-mail-cím alapján keres. Ha a fiók hozzá van rendelve egy felhasználóhoz, új munkamenet indul az ő nevében, ugyanolyan, mint jelszavas belépés után. Ha nincs, a belépés elutasítva; bekapcsolt hozzáférés-kérésnél a látogató a kérelem oldalára jut, ahol csak kérelmet adhat be (az igazolt címe a munkamenetében marad, bejelentkezve nincs).

A munkamenet a Google-tól függetlenül él tovább: ha a felhasználó kilép a Google-ból, a ThinkNodes-ban bent marad a szerver újraindításáig vagy a kijelentkezésig. Az összekötésnél (Fiókom) ugyanez a folyamat fut, de a végén nem belépés történik: az igazolt cím a már bejelentkezett felhasználóhoz kötődik. A hozzáférés visszavonása ezért a ThinkNodes adminoldalán történik (Google-fiók leválasztása, szerepkör módosítása vagy a felhasználó törlése), ez azonnal hat.

## Hibakeresés

A szerver naplója: `journalctl -u thinknodes -f`. A sikertelen Google-belépések `Google sign-in failed: …` sorral szerepelnek benne.

| Jelenség | Ok és teendő |
| --- | --- |
| Nincs „Belépés Google-fiókkal” gomb | A két változó valamelyike hiányzik, üres, vagy a sor elején ott maradt a `#`; a szolgáltatás nem lett újraindítva; vagy a szolgáltatásban nincs `EnvironmentFile` sor (2. fejezet). Ellenőrzés: `systemctl cat thinknodes \| grep EnvironmentFile`. |
| A Google oldalán: `Error 400: redirect_uri_mismatch` | A visszatérési cím nem egyezik karakterre a Google-nál felvettel. A hibaoldal részletei megmutatják, milyen címet küldött a szerver; azt kell felvenni, vagy a `THINKNODES_GOOGLE_REDIRECT` értékét javítani. A Google-nál a módosítás néhány perc alatt lép életbe. |
| A Google oldalán: `Error 401: invalid_client` | Hibás vagy elírt Client ID. |
| A Google oldalán: `Error 403: access_denied`, „az alkalmazás tesztelés alatt áll” | A hozzájárulási képernyő Testing állapotú, és a fiók nincs a tesztfelhasználók között. Vedd fel, vagy állítsd In production állapotra. |
| „A Google-bejelentkezés nem sikerült. Próbáld újra.” | A kódbeváltás vagy a token ellenőrzése hibázott; a pontos ok a naplóban van. `Google token endpoint: HTTP 401` = hibás Client secret; `HTTP 400` = a visszatérési cím vagy a kód nem stimmel; hálózati hiba = a szerver nem éri el a `oauth2.googleapis.com` címet (tűzfal, DNS); `expired` = a szerver órája rossz (`timedatectl`). |
| „A Google-bejelentkezés lejárt vagy megszakadt.” | A belépés indítása és a visszatérés között elveszett a munkamenet: közben újraindult a szerver, a böngésző tiltja a sütiket, vagy a felhasználó más címen indította a belépést, mint ahová a Google visszaküldte (pl. IP-címen nyitotta meg, a visszatérés domainnévre megy). Mindig a Google-nál felvett címen kell megnyitni a szervert. |
| „A(z) … Google-fiókhoz nem tartozik ThinkNodes-fiók.” | A cím nincs hozzárendelve senkihez, vagy elírás van benne; vagy a címhez korábban egy másik Google-fiók állandó azonosítója lett rögzítve (az adminoldalon a cím törlése, mentés, majd újbóli beírása törli az azonosítót). |
| Fiókom: „Ez a Google-fiók már egy másik felhasználóhoz tartozik.” | A kiválasztott Google-fiók címe vagy azonosítója egy másik ThinkNodes-felhasználónál szerepel; ott kell előbb leválasztani. |

## Biztonság

- A klienstitok csak a `thinknodes.env` fájlban legyen (jogosultság `0600`, tulajdonos `thinknodes`); a letöltött `client_secret_….json` ugyanezt a titkot tartalmazza, ne maradjon olvashatóan a szerveren. Ne kerüljön a gitbe, a projektadatok közé vagy mentésbe olvasható formában. Ha kiszivárog, a Google-nál készíts új titkot, és töröld a régit.
- A titok önmagában nem ad hozzáférést a ThinkNodes-adatokhoz: belépni csak hozzárendelt Google-fiókkal lehet, a Google saját azonosítása után.
- Aki hozzáfér egy hozzárendelt Google-fiókhoz, be tud lépni a hozzá tartozó ThinkNodes-fiókba. Adminisztrátori fiókhoz csak kétlépcsős azonosítással védett Google-fiókot érdemes rendelni.
- Kikapcsolás: tedd vissza a `#` jelet a két sor elé, és indítsd újra a szolgáltatást. A hozzárendelt címek megmaradnak, a Google-lal belépett munkamenetek az újraindítással megszűnnek.
