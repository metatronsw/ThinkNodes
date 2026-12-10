# MCP: központi végpont (`mcp.szerver.com`), egy token, bővített hatáskör

Terv és tanulmány, 2026-12-10. Állapot: **javaslat, döntésre vár** (a nyitott kérdések a 10. fejezetben és a `TODO.md`
„MCP: központi végpont” szakaszában). Kód nem változott.

Kapcsolódó: [mcp-plan.md](mcp-plan.md) (a mai megvalósítás és döntései), [mcp.md](mcp.md) (használati útmutató),
[mcp-mas-programok-plan.md](mcp-mas-programok-plan.md) (más programok MCP-je).

## 0. Összefoglalás

| Kérdés | Javaslat |
|---|---|
| Cím | `https://mcp.szerver.com/` – a Fedorán **Caddy** fordított proxy, automatikus Let's Encrypt-tanúsítvánnyal; a ThinkNodes mögötte `127.0.0.1:8080`-on, HTTP-n (2. fejezet, A változat) |
| Token | **felhasználónként egy (vagy néhány) token**, amely a felhasználó összes szerkeszthető projektjére szól; a projektenkénti token megszűnik (3. fejezet) |
| Projekt létrehozása / törlése | továbbra sem lehet; a projekt csak az útvonal első tagja |
| Tájékoztató oldal | az AI-nak **nem kell külön**: a kapcsolódáskor kapott `instructions` és a `guide` eszköz elég. Embernek igen: a `GET https://mcp.szerver.com/` egy rövid bekötési oldal (4. fejezet) |
| Új eszközök | lap letöltése és feltöltése (csomagként), lap és mappa áthelyezése / másolása projektek között (5. fejezet) |
| Gyors ellenőrzés | `check_sheet`: géppel számolt hibalista (átfedés, kilógó szöveg, dobozon átfutó vonal…) kép nélkül; a kép kisebb, kivágott, és csak változáskor (7. fejezet) |
| Egységes ábrák, kódtérképek | **sablonok** (doboz-„fajták” → megjelenés, lapként szerkeszthetők), **rétegzett elrendezés** (függőségi gráfokhoz), **`import_graph`**: kódbázis gráfja több szintű, egymásra linkelő lapokra (8. fejezet) |

Sorrend-javaslat (9. fejezet): 1. domain + proxy → 2. egy token, projekt az útvonalban → 3. `check_sheet` → 4. lap
le-/feltöltés, projektek közötti áthelyezés → 5. sablonok → 6. rétegzett elrendezés → 7. `import_graph`.

## 1. A mai állapot röviden

- Végpont projektenként: `POST /<projekt>/?mcp`, a token a fejlécben vagy a címben (`?mcp=tn_…`).
- `McpAccess` (`.mcp.json`): a token egy felhasználóé **és egy projekté** (`Token.project`); fejenként legfeljebb 20.
  A hitelesítés ellenőrzi, hogy a cím projektje a tokené (`token.project == project`).
- Az eszközök útvonalai a projekthez viszonyítva értendők (`mappa/lap`); a `browse ""` a projekt gyökere.
- `move_sheet`, `move_folder` csak projekten belül működik; projektcsomag (ZIP export/import) van
  (`ThinkCore/ProjectPackage.swift`), de csak egész projektre és csak a szerkesztőből.
- A szerver a Fedorán maga végzi a TLS-t a 443-as porton (`daemon.sh`, saját LAN-CA vagy `--tls-cert`/`--tls-key`).
  Proxy mögötti futáshoz már minden kapcsoló megvan: `--http`, `--port:`, `--host:`, `--secure-cookies`,
  `--trust-proxy`; a `WebAsset.origin` az `X-Forwarded-Proto`-t figyeli.
- Döntések, amelyeket ez a terv tiszteletben tart (TODO.md, 2026-12-10): a csak olvasó token megszűnt; a Mermaid-bemenet
  és a lap szöveges exportja kell; a törlő eszközök kapcsolója, a napi keret és az MCP Apps nem készül (lásd 6.3 – a
  központi, internetről elérhető végpont miatt az első kettőt érdemes újra megbeszélni).

## 2. Domain a Fedora szerveren

### 2.1 Ami mindenképp kell

1. **DNS-rekord** a domain szolgáltatójánál:
   - `mcp.szerver.com.  A     <a szerver nyilvános IPv4-címe>` (és ha van: `AAAA` az IPv6-címre), vagy
   - `mcp.szerver.com.  CNAME szerver.com.`, ha a `szerver.com` már a jó címre mutat.
   - Változó otthoni IP-nél: dinamikus DNS (pl. a router DDNS-e), és a `mcp` erre mutató `CNAME`.
2. **Router / tűzfal kívül**: a 443-as (és a tanúsítványhoz a 80-as) port továbbítása a szerverre.
3. **firewalld** a szerveren:

   ```bash
   firewall-cmd --permanent --add-service=http --add-service=https
   ```

   ```bash
   firewall-cmd --reload
   ```

4. **Ellenőrzés kívülről** (pl. mobilnetről): `dig +short mcp.szerver.com`, majd `curl -I https://mcp.szerver.com/`.

Fontos különbség a mai állapothoz képest: a Google-belépéshez elég volt, hogy a név csak belső hálón oldódjon fel
(`GOOGLE.md`). **A webes AI-kliensek (claude.ai, ChatGPT csatlakozói) viszont a saját felhőjükből hívják a végpontot**,
ezért a `mcp.szerver.com`-nak az internetről elérhetőnek kell lennie, valódi (nem saját CA-s) tanúsítvánnyal. A helyi
kliensek (Claude Code, Codex) a felhasználó gépéről hívnak; nekik a belső háló is elég.

### 2.2 Három változat

| | A) Caddy proxy előtte (**javasolt**) | B) A ThinkNodes maga, két névre szóló tanúsítvánnyal | C) Nincs aldomain: `https://szerver.com/mcp` |
|---|---|---|---|
| Tanúsítvány | Caddy automatikusan kéri és megújítja (Let's Encrypt) | certbot; megújításkor másolás a `thinknodes` felhasználónak és újraindítás | ami most is van |
| Kódváltozás | kicsi: a `daemon.sh` kapjon proxy-módot (ne írja vissza a 443-at); a ThinkNodes a `Host` alapján ismerje fel az MCP-címet | ugyanaz a `Host`-felismerés + tanúsítvány újratöltése | csak az új útvonal |
| Külön kezelhető az MCP | igen: külön naplózás, korlát, IP-szűrés, akár csak az `mcp.` nyilvános, a szerkesztő marad belső | nem | nem |
| Kockázat | eggyel több szolgáltatás; SELinux-beállítás | a tanúsítvány megújítása törékeny (újraindítás, jogok) | az egész szerkesztő kerül az internetre |

**Miért a Caddy:** a tanúsítványt magától intézi, a Fedora tárolójában benne van, és lehetővé teszi, hogy **csak az
MCP-cím legyen nyilvános**, a szerkesztő (`szerver.com`) maradhat a belső hálón. Ez a legnagyobb biztonsági nyereség.

### 2.3 A változat lépései (Caddy)

1. Telepítés:

   ```bash
   dnf install caddy
   ```

2. A ThinkNodes szolgáltatás indítása proxy mögött (a `daemon.sh` által írt egységfájlban; a `daemon.sh`-nak ehhez új
   kapcsoló kell, különben minden futáskor visszaírja a 443-at – lásd 9. fejezet, 1. lépés):

   ```
   ExecStart=…/run.sh --binary:… --project:/var/lib/thinknodes/Projects --http --host:127.0.0.1 --port:8080 --secure-cookies --trust-proxy
   ```

   (Az `AmbientCapabilities=CAP_NET_BIND_SERVICE` ilyenkor elhagyható.)

3. `/etc/caddy/Caddyfile` (vagy a Fedorán `/etc/caddy/Caddyfile.d/thinknodes.caddyfile`):

   ```
   # Csak az MCP nyilvános.
   mcp.szerver.com {
       # A gyökér (POST /) a központi MCP-végpont; a feltöltési / letöltési jegyek útvonala is itt él.
       @allowed path / /api/mcp-upload/* /api/mcp-download/* /.well-known/*
       handle @allowed {
           reverse_proxy 127.0.0.1:8080
       }
       handle {
           respond 404
       }
       request_body {
           max_size 110MB
       }
       log {
           output file /var/log/caddy/mcp.log
       }
   }

   # A szerkesztő: ha csak belső hálón érhető el, a tanúsítvány DNS-kihívással (vagy a mai LAN-CA-val) készül;
   # ha nyilvános, a Caddy ugyanúgy automatikusan intézi.
   szerver.com {
       reverse_proxy 127.0.0.1:8080
   }
   ```

   A Caddy az `X-Forwarded-For` / `X-Forwarded-Proto` fejlécet magától küldi; a `--trust-proxy` miatt a
   próbálkozás-korlát a valódi kliens címét látja.

4. SELinux: a Caddy (httpd tartomány) csak engedéllyel csatlakozhat a 8080-as helyi portra:

   ```bash
   setsebool -P httpd_can_network_connect 1
   ```

   Ha mégis 502-t ad: `ausearch -m avc -ts recent`.

5. Indítás:

   ```bash
   systemctl enable --now caddy
   ```

   ```bash
   systemctl restart thinknodes
   ```

6. Az élő szerveren minden lépés engedélyköteles (AGENTS.md); ezt a felhasználó futtatja, vagy külön engedéllyel én.

### 2.4 Mit kell ehhez a ThinkNodes-ban változtatni

- **A `Host` felismerése:** ha a kérés `Host`-ja egy beállított MCP-név (pl. `THINKNODES_MCP_HOST=mcp.szerver.com` a
  `thinknodes.env`-ben), akkor a `POST /` a központi végpont, a `GET /` a bekötési oldal, minden más 404. Így nem kell a
  proxyban útvonalat írni, és az MCP-névről nem érhető el a szerkesztő akkor sem, ha a proxy elnézi.
- **A válaszokban adott címek:** ma a `url` mezők a kérés eredetéből készülnek (`origin + path.address`). Az MCP-névről
  jött kérésnél a szerkesztő címe (`THINKNODES_PUBLIC_URL=https://szerver.com`) kell, a feltöltési / letöltési jegyeké
  viszont az MCP-név (ha a szerkesztő belső, a jegyeknek kívülről is elérhetőnek kell lenniük).
- Az `Origin`-ellenőrzés (DNS-átkötés ellen) marad; a böngészőből jövő, idegen eredetű kérés továbbra is 403.

## 3. Egy token, az összes projekt

### 3.1 Javasolt modell

- A token **egy felhasználóé**, az ő jogaival dolgozik (mint ma). A `Token.project` helyett `projects: [String]?`:
  `nil` = minden projekt, amelyet a felhasználó szerkeszthet; lista = csak ezek (ha valaki egy érzékeny projektet ki
  akar zárni). Fejenként legfeljebb néhány token (pl. 5: géphez / klienshez egy-egy, külön visszavonhatóan).
- **Az útvonal első tagja a projekt:** `projekt/mappa/lap`. A `browse ""` a hozzáférhető projekteket listázza
  (név, megjelenített cím, utolsó módosítás); projektet létrehozni, átnevezni, törölni továbbra sem lehet.
  A `create_folder` a projekt gyökerébe is írhat (`parent: "projekt"`), de projektszintre nem.
- Az `instructions` szövege: „This connection gives access to the projects of <user> … the first part of every path is
  the project …”. A projektlista **nem** kerül bele (változhat, és minden beszélgetésben helyet foglalna) – a `browse ""`
  adja.
- Projektenkénti **AI-kapcsoló** (javaslat): a projekt beállításaiban „AI (MCP) hozzáférhet”, alapból be. Az
  adminisztrátor vagy a projekt tulajdonosa kikapcsolhatja – így egy projekt akkor is védett, ha valakinek „minden
  projektre” szóló tokenje van.

### 3.2 Alternatíva: külön „AI-fiók”

Az admin létrehoz egy `AI` felhasználót, és a projektek megosztásával dönti el, mit lát. Előny: a meglévő megosztási
felület szabályozza, a naplóban egyértelmű, ki írt. Hátrány: mindenki ugyanazzal a fiókkal dolgozik, a Log-feladatok
(`tasks`) „a token tulajdonosáé” elve nem működik, és nem látszik, kinek a kérésére dolgozott az AI. **Nem javaslom
alapmegoldásnak**; ha egyetlen közös AI-hozzáférés kell (pl. egy automatikus ügynöknek), a 3.1 modellben egy külön
felhasználó tokenje ugyanezt adja.

### 3.3 Átállás

- Új token csak a központi végpontra készül. A régi projekt-tokenek: **javaslat**, hogy a régi címen
  (`/<projekt>/?mcp`) egy átmeneti ideig (pl. a következő 2–3 verzióig) még működjenek, a tokenoldal jelezze, hogy
  elavultak, utána betöltéskor törlődjenek (mint a csak olvasó tokenek). Egyszerűbb változat: azonnali megszüntetés.
- A Fiók → AI-hozzáférés oldal: egy gomb („Token készítése”), megnevezés, választható projektszűkítés; a kész
  token mellett a bekötési parancsok (Claude Code, Codex, claude.ai-cím).
- Belső változások: `McpAccess.Token` (`projects`), `authenticate` nem vizsgál projektet; `McpServer.Caller.project`
  helyett minden eszközben az útvonalból kiolvasott projekt, és **minden hívásnál újra** ellenőrzött jog (a token
  projektlistája ∩ a felhasználó szerkeszthető projektjei ∩ az AI-kapcsoló). A `seenKey`, a mentett állapot kulcsa és
  az `operation_id` kulcsa már most tokenhez + laphoz kötött, ez marad.
- Tesztek: projekt-hatókör (idegen projekt, kizárt projekt, kikapcsolt AI-kapcsoló, megvont szerkesztési jog),
  projekt létrehozása / törlése továbbra is lehetetlen, a projekt neve nem lehet `..` / üres.

Becslés: 400–600 sor változás (főleg `Mcp.swift`, `McpAccess.swift`, a tokenoldal, tesztek), és az `instructions`,
a `guide` és az `mcp.md` átírása.

## 4. Kell-e külön tájékoztatás a `mcp.szerver.com`-ról?

**Az AI-nak nem.** Az MCP-kliens nem olvas weboldalt: amit a szerverről tud, azt a kapcsolódáskor kapja
(`initialize` → `instructions`), az eszközök leírásából (`tools/list`), és amikor kell, a `guide` eszközből. Ez ma is
így működik, és jól skálázódik: a rövid rész mindig ott van, a részletes csak kérésre kerül a beszélgetésbe. Egy külön
„olvasd el ezt az oldalt” csatorna fölösleges tokenköltség, és nem minden kliens tudja letölteni.

Amit érdemes:

- **Embernek:** `GET https://mcp.szerver.com/` (böngészőből) egy rövid oldal: mi ez, hol lehet tokent kérni (link a
  szerkesztő Fiók oldalára, ha az elérhető), a bekötés parancsai. Token nem kerülhet rá.
- **Gépnek, később:** az MCP-ben készülő „server card” (`/.well-known/mcp…`, a szerver neve, verziója, hitelesítés
  módja) – ha a kliensek ténylegesen használni kezdik; most nem szükséges.
- **Az `instructions` frissítése** a több projektre (3.1) és egy mondat a sablonokról / ellenőrzésről, ha elkészülnek.
- **Új `guide`-témák:** `projects` (útvonalak, áthelyezés projektek között), `templates`, `code_maps`, `checking`.

## 5. Új eszközök: lapok le- és feltöltése, áthelyezés projektek között

### 5.1 Lap letöltése (`export_sheet`)

Két forma, mert két különböző igény van:

| Forma | Mire | Hogyan |
|---|---|---|
| `format: "outline"` (szöveg) | az AI olvassa, átírja, más lapra viszi | a válaszban: a vázlat (dobozok, konténerek, vonalak, `kind`-ok) vagy Markdown – ez a TODO-ban már eldöntött „lap exportja szövegként” |
| `format: "package"` (ZIP) | mentés, áttétel másik szerverre, verziókezelés a kliens gépén | egyszer használható **letöltési cím** (mint a CSV-nél: `/api/mcp-download/<jegy>`), benne a `.thnode`, a lap által használt fájlok és `.web`-ek – ugyanaz a formátum, mint a projektcsomagé, csak egy lapra / mappára szűkítve |

### 5.2 Lap feltöltése (`import_sheet`)

- Egyszer használható **feltöltési cím** (mint az `upload_zip`), a ZIP egy 5.1-es csomag (vagy a szerkesztő
  projektexportjának egy részlete). Cél: `folder` (projekt/mappa) és név; névütközésnél új név (`lap-2`), nem csere.
- A bejövő `.thnode`-ot ugyanaz az ellenőrzés éri, mint a projektimportot (`ProjectPackage`): mezők, méretkorlát,
  fájltípus, a `.web` szkriptjei **nem jóváhagyottak** (4. fejezet a `mcp.md`-ben), jelszó / jogosultság nem jön át.
- Laplinkek: a csomagon belüliek átíródnak; a kifelé mutatók megmaradnak, de a válasz felsorolja őket
  (`external_links`), mert a célhelyen lehet, hogy nem léteznek.

### 5.3 Áthelyezés és másolás projektek között

A mai `move_sheet` / `move_folder` kapjon projektek közötti célt (az útvonal első tagja eltérhet). Szabályok:

- Mindkét projektben szerkesztési jog kell, és mindkettőben engedélyezett az AI (3.1).
- **Mozgatás = másolás + az eredeti a forrás projekt lomtárába.** Így visszaállítható, és a fájlok sem vesznek el. A
  projekten belüli mozgatás marad, ahogy ma (helyben, a laplinkek követik).
- **Fájlok:** a lap mappájának fájljai és `.web`-jei közül azok, amelyekre a lap hivatkozik, másolódnak; a más mappából
  hivatkozott (`file_from`) fájlok is másolódnak, a doboz az új helyre mutat. Amit más lap is használ a forrásban, az
  ott megmarad (másolás, nem mozgatás).
- **Laplinkek:** a forrás projektben a mozgatott lapra mutató linkek nem követhetik (más projekt, más jogosultság):
  a válasz felsorolja őket (`broken_links`), és `dry_run: true`-val előre is látszanak.
- Publikus jog, `.web`-jóváhagyás, mentett állapotok (verziók) **nem** jönnek át; a cél projekt beállításai (téma,
  jelszó) érvényesek.
- A főlapot (a mappa egyetlen / fő lapját) nem lehet elvinni a mappájából; az egész mappát a `move_folder` viszi.

Becslés: 5.1–5.3 együtt 500–800 sor; a csomagírás és -olvasás nagy része a `ProjectPackage`-ből újrahasznosítható.

## 6. Veszélyek és előnyök

### 6.1 Előnyök

- **Egyszerűbb bekötés:** egy cím, egy token, minden kliensben egyszer kell beállítani; nem kell projektenként új
  csatlakozót felvenni (a claude.ai-ban ez ma projektenként egy csatlakozó).
- **Projekteken átívelő munka:** áthelyezés, másolás, összevetés, egy kódbázis térképe több projektbe szétosztva.
- **Tisztább hálózati határ:** külön név, külön proxy-szabály; a szerkesztő maradhat belső, csak az MCP nyilvános.
- **Valódi tanúsítvány:** nem kell a saját CA-t a kliensekre telepíteni; a webes kliensek is elérik.
- Egységes hely a későbbi OAuth-hoz (`/.well-known/oauth-*` az `mcp.` néven).

### 6.2 Veszélyek és ellenszereik

| Veszély | Miért nagyobb, mint ma | Ellenszer |
|---|---|---|
| **Kiszivárgott token** | egy projekt helyett a felhasználó összes projektje sérül | fejléces token előnyben; a címben lévő token (`?mcp=`) csak külön kapcsolóval; projektszűkítés a tokenen; „utoljára használva” + IP a tokenoldalon; azonnali visszavonás; később OAuth (rövid életű tokenek) |
| **Az AI a beszélgetésbe került szövegtől félrevezetve (prompt injection)** ír / töröl | több projekt, és projektek közötti mozgatás | a törlés ma is lomtárba megy; a mozgatás másolás + lomtár; a Log/Chat/lap szövege nem utasítás (marad); **javaslat:** a törlő és mozgató eszközök projektenként kapcsolhatók, és tokenenként napi keret (a 2026-12-10-i döntés ezt elvetette – központi végpontnál újra megbeszélendő) |
| **Internetre kerül a szerver** | a webes klienseknek ez kell | csak az `mcp.` név nyilvános (Caddy `handle`), a `Host`-felismerés a ThinkNodes-ban is; a próbálkozás-korlát a valódi IP-re (`--trust-proxy`); választható IP-szűrés (pl. csak a használt AI-szolgáltató közzétett címtartományai + saját hálózat) |
| **Terhelés** | minden projekt egy tokenen, több kliens | tokenenkénti korlát marad (120/perc), plusz felhasználónkénti összkorlát; a `view_sheet` raszterezése sorban (egyszerre legfeljebb N) |
| **Adatkiszivárgás a válaszban** | egy hívás több projektet érhet | a `browse ""` csak nevet, címet ad; az eszközök csak a kért lapot olvassák; a naplóba a token nem kerül (ma is teszt ellenőrzi) |
| **Rossz cél a mozgatásnál** | más projekt, más jogosultságú olvasók | `dry_run` kötelezően ajánlott a `guide`-ban; a válasz megmondja, kik látják a cél projektet (szerep szerint) |
| **Visszafelé nem kompatibilis** | a régi projektcímek megszűnnek | átmeneti idő (3.3) |
| **Tanúsítvány / proxy hibája** | új összetevő | Caddy automatikus megújítás; a ThinkNodes közvetlen 443-as módja megmarad (visszaállás a `daemon.sh`-val) |

### 6.3 Javaslat a korábban elvetett két elemre

A 2026-12-10-i döntés (nincs törlő-kapcsoló, nincs napi keret) a projektenkénti, jellemzően belső hálón használt
tokenre született. Központi, internetről elérhető végpontnál **a projektenkénti AI-kapcsolót (3.1) mindenképp
javaslom**, a napi keretet és a törlő-kapcsolót pedig érdemes újra mérlegelni. Megbeszélendő, nem része az 1–2. lépésnek.

## 7. Gyors ellenőrzés a kliens oldalán

A mai `view_sheet` egy legfeljebb 1600 képpont széles PNG-t ad (MCP `image` tartalomként). Ez drága: a modellek a képet a
**képpontszám** szerint számolják (nem a fájlméret szerint – PNG, JPEG vagy WebP ugyanannyi), egy 1200×800-as kép
nagyjából 1300 token, és sok hibát (2 doboz 5 képponttal fedi egymást) a kép alapján az AI nem is lát biztosan.

### 7.1 `check_sheet` – hibalista kép nélkül (**ez a fő javaslat**)

A szerver a lap geometriájából (ugyanabból, amiből a képet rajzolja) kiszámolja, és JSON-ban adja vissza:

| Ellenőrzés | Példa a válaszban |
|---|---|
| egymást fedő dobozok | `{"overlap": ["a1", "b7"], "area": 340}` |
| kilógó / levágott szöveg (a doboz kisebb, mint a szöveg) | `{"text_overflow": "c3", "needed_height": 120}` |
| dobozon átfutó vonal | `{"line_through_box": "e12", "box": "d4"}` |
| egymást keresztező vonalak száma | `{"crossings": 7}` |
| konténerből kilógó doboz | `{"outside_container": "f2", "container": "k1"}` |
| vonal nélküli (elszigetelt) doboz, lógó vonal | `{"isolated": ["g5"]}` |
| egymásra lógó feliratok (vonal, név, megjegyzés) | `{"label_overlap": ["e3", "e9"]}` |
| túl hosszú szöveg egy dobozban (javaslat a bontásra) | `{"long_text": "h1", "chars": 1800}` |

- Pár száz token, pontos, és az AI közvetlenül javítani tudja (`edit_sheet`, `arrange_sheet`).
- **Az író eszközök válasza is tartalmazhatja** (`issues`, csak az érintett dobozokra), így legtöbbször külön hívás
  sem kell.
- A szöveg méretének becslése ugyanaz, amit a szerveres kép rajzolója használ (`ThinkRender`), tehát a kép és a lista
  egyezik.

### 7.2 A kép olcsóbban

- **Alapból kisebb** (pl. 800 képpont széles áttekintő), a részletekhez a meglévő `boxes` kivágás.
- **Csak változáskor:** `if_revision`: ha a lap revíziója nem változott az utolsó kép óta, a válasz „unchanged”, kép
  nélkül.
- **Különbségkép:** `highlight: "changed"` – az utolsó `view_sheet` óta változott dobozok kiemelve, a többi halványan.
- **Csempék:** nagy lapnál egy kis áttekintő + a hibás részek kivágása (a `check_sheet` helyeiből).
- A kép ma is MCP `image` tartalomként megy ki (nem a JSON szövegében), ez így marad.

### 7.3 Térkép szövegként (kiegészítő)

A `read_sheet` `detail: true` mellé egy tömör „rács” forma: a dobozok sorrendje soronként és oszloponként, a szomszédok
és a vonalak iránya. Kép nélkül ad térbeli képet az AI-nak (pl. „a b7 a c3 alatt, átfedésben”). Olcsó, de a 7.1 után
csak akkor, ha a gyakorlat szerint kell.

## 8. Egységes gráfok, sablonok, kódbázisok rajza

### 8.1 Sablonok

Cél: ugyanarra a kérésre minden AI (és ugyanaz az AI máskor is) ugyanúgy kinéző ábrát rajzoljon.

- **A sablon maga is egy ThinkNodes-lap** egy „Sablonok” projektben (ember szerkeszti a szerkesztőben): a lap
  jelmagyarázat-dobozai a „fajták”: a doboz neve a fajta neve (`service`, `database`, `queue`, `external`, `ui`…), a
  doboz alakja, színe, betűje a fajta megjelenése; a vonalak ugyanígy (`calls`, `imports`, `data`, `async`). A lap
  témája, háttere és az elrendezés (`layout`) is a sablon része.
- Az AI csak **fajtát** ad: `{"id": "api", "text": "REST API", "kind": "service"}`; a megjelenést a sablon adja. Így
  nem kell színeket és alakokat találgatnia, és ha a sablon változik, az `apply_template` a meglévő lapokat is
  átfestheti.
- Eszközök: `list_templates` (név, leírás, fajták egy sorban), `create_sheet` / `add_to_sheet` `template` mezővel,
  `apply_template` (meglévő lapra). A sablon jelmagyarázata választhatóan a lapra is kerül.
- Kezdő sablonok: rendszerarchitektúra, adatfolyam, modul-függőség, osztály / típus, állapotgép, folyamat (BPMN-szerű),
  ER (adatmodell), szekvencia (idővonal), gondolattérkép.
- A Mermaid-bemenet (TODO, már eldöntött) a sablonnal együtt a legerősebb: a Mermaid adja a szerkezetet, a sablon a
  kinézetet (a Mermaid `classDef` → fajta).

### 8.2 Automatikus elrendezés

A mai öt mód (`down`, `right`, `radial`, `grid`, `playful`) fákra jó; kódhoz és folyamathoz **nem fa** kell:

| Új elem | Mire | Becslés |
|---|---|---|
| **rétegzett elrendezés** (Sugiyama: rétegek, keresztezések csökkentése baricentrummal, koordináták) | függőségi gráf, adatfolyam, folyamat körökkel | 600–900 sor, a legnagyobb nyereség |
| konténerek tisztelete (összetett gráf: a modulok konténerek, bennük a fájlok) | kódtérkép | a rétegzett elrendezés része, +200–300 sor |
| derékszögű vonalvezetés, a meglévő **csomópontokkal** mint töréspontokkal | átlátható nagy ábrák | 300–500 sor |
| tömörebb fa (TODO-ban már szerepel) | nagy fák | 150 sor |
| `arrange_sheet` `keep`: a zárolt / ember által elhelyezett dobozok maradnak (TODO-ban) | vegyes munka | 100 sor |

A `check_sheet` keresztezésszáma (7.1) egyben az elrendezés minőségének mérőszáma: a tesztek ezt figyelhetik.

### 8.3 Kódbázis és program vizuálisan: `import_graph`

**Elv:** a kódot a kliens oldali AI elemzi (neki van hozzáférése a forráshoz és eszközökhöz); a szerver nem futtat
elemzőt és nem hív nyelvi modellt (a `mcp-plan.md` költség-elve). A szerverre egy **gráf** érkezik:

```json
{
  "template": "Sablonok/Modul-függőség",
  "root": "projekt/Kódtérkép",
  "nodes": [
    {"key": "ThinkCore", "kind": "module", "text": "ThinkCore\nmodell, tárolás"},
    {"key": "ThinkCore/Model.swift", "kind": "file", "parent": "ThinkCore", "text": "Model.swift", "lines": 4900}
  ],
  "edges": [
    {"from": "ThinkNodes", "to": "ThinkCore", "kind": "imports"}
  ],
  "max_per_sheet": 60
}
```

- **Szintek, külön lapokon:** áttekintő lap (modulok), modulonként egy lap (fájlok / típusok), igény szerint típusonként
  (metódusok, hívások). A dobozok **laplinkkel** vezetnek egy szinttel lejjebb; a `max_per_sheet` felett a szerver
  magától bont.
- **Stabil kulcsok (`key`)**: újrafuttatáskor nem új lap készül, hanem frissül: a meglévő doboz a helyén marad (amit
  ember elrendezett, megmarad), az új a rétegzett elrendezéssel kerül be, a megszűnt megjelölve vagy lomtárba (válaszható).
  Így a kódtérkép a kóddal együtt karbantartható (pl. minden kiadás után).
- **Méret:** egy hívás legfeljebb 500 doboz (mai korlát); nagyobbhoz több hívás `operation_id`-vel, vagy feltöltési
  címre küldött JSON.
- **A kliensnek recept a `guide` `code_maps` témájában:** mit érdemes kinyerni nyelvenként (Swift: `swift package
  describe --type json` a modulokhoz, `import`-sorok a függőségekhez; JS/TS: `import`-gráf; Python: `import`-ok), és
  mekkora részletesség ad olvasható ábrát (modulonként 10–40 doboz).
- Egyéb nézetek ugyanebből a gráfból: hívási lánc egy belépési ponttól (szekvencia-sablon), adatmodell (ER-sablon),
  állapotgép (a `switch`/`enum` alapján, ha a kliens kinyeri).

Becslés: `import_graph` 500–800 sor (a rétegzett elrendezés nélkül), a sablonok 400–600 sor.

## 9. Ütemezés (javasolt sorrend)

| # | Lépés | Fő munka | Becslés |
|---|---|---|---|
| 1 | Domain + proxy | `daemon.sh` proxy-mód (`--proxy:8080`: HTTP, `127.0.0.1`, `--secure-cookies --trust-proxy`), Caddy-minta a `deploy/` alá, `THINKNODES_MCP_HOST`, `THINKNODES_PUBLIC_URL`, `Host`-felismerés, bekötési oldal; éles beállítás a felhasználóval | 1 nap + éles próba |
| 2 | Egy token, projekt az útvonalban | 3. fejezet; `instructions`, `guide`, `mcp.md` | 2–3 nap |
| 3 | `check_sheet` + kisebb / változáskori kép | 7.1, 7.2 | 1–2 nap |
| 4 | Lap le- és feltöltés, áthelyezés projektek között | 5. fejezet | 2–3 nap |
| 5 | Sablonok (+ a már eldöntött Mermaid-bemenet) | 8.1 | 2–3 nap |
| 6 | Rétegzett elrendezés, konténerekkel | 8.2 | 3–4 nap |
| 7 | `import_graph`, kódtérkép-recept | 8.3 | 2–3 nap |
| – | OAuth 2.1 | `mcp-plan.md` 8. fejezet; a központi végpont után valószínűbben kell (webes csatlakozók, a címben lévő token kiváltása) | 3–4 nap |

Az 1. és a 3. lépés egymástól független; a 4. a 2.-re épül; a 7. az 5.-re és a 6.-ra.

## 10. Döntendő kérdések

1. Domain: **A) Caddy** (javasolt), B) ThinkNodes saját tanúsítvánnyal, vagy C) útvonal a meglévő néven?
2. A szerkesztő (`szerver.com`) maradjon-e belső hálón, és csak az `mcp.` legyen nyilvános?
3. Token: felhasználónként (javasolt, projektszűkítéssel) vagy közös AI-fiók?
4. A régi projekt-tokenek: átmeneti idő, vagy azonnali megszűnés?
5. Projektenkénti AI-kapcsoló: legyen-e (javasolt: igen, alapból be)?
6. A címben adott token (`?mcp=`) a központi végponton: maradjon alapból engedélyezve, vagy admin-kapcsolóval?
7. Napi keret és törlő / mozgató eszközök kapcsolója: újra megnyitjuk-e a 2026-12-10-i döntést (6.3)?
8. Projektek közötti mozgatás: a forrásban lomtárba kerüljön (javasolt), vagy csak másolás legyen?
9. Sablonok helye: egy „Sablonok” projekt a szerveren (javasolt), vagy beépített, kódban tartott sablonok?
10. A kódtérkép frissítésekor a megszűnt elemek: lomtárba, vagy megjelölve a lapon maradjanak?
