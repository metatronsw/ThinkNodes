# MCP: központi végpont (`/mcp`), egy token, bővített hatáskör

Terv, 2026-12-10, a felhasználó döntései szerint átírva. Állapot: **minden kérdés eldöntve** (8. fejezet); az 1–3.
lépés **elkészült** (2026-12-10, 7. fejezet), a „később” sor nyitott.

Kapcsolódó: [mcp-plan.md](mcp-plan.md) (a mai megvalósítás), [mcp.md](mcp.md) (használati útmutató),
[mcp-mas-programok-plan.md](mcp-mas-programok-plan.md) (más programok MCP-je).

## 0. Döntések (2026-12-10)

| Kérdés | Döntés |
|---|---|
| Cím | **először `https://szerver.com/mcp`**; az `mcp` foglalt projektnév lesz. Az `mcp.szerver.com` később (7. fejezet) |
| Proxy | **nincs Caddy**: amit kell, a Vapor oldja meg (TLS, címfelismerés) |
| Token | a felhasználóé, az ő jogaival; **egy token az összes projektjére** (a projekt az útvonal első tagja). Egy felhasználónak több tokenje is lehet, az admin elveheti – ez marad |
| AI-fiók | nincs külön fiók: az AI a token tulajdonosának jogaival dolgozik |
| A címben adott token (`?mcp=tn_…`) | **megszűnik**: token csak a fejlécben (`Authorization: Bearer`) |
| Régi (projekt-) tokenek | **azonnal megszűnnek** (betöltéskor törlődnek), a régi `/<projekt>/?mcp` cím is |
| Globális kapcsoló | marad (Admin), **alapból be** |
| Projektenkénti kapcsoló | új: a projekt beállításaiban „AI (MCP) hozzáférés”, **alapból be**; az admin és a projekt létrehozója állíthatja (nem felhasználónként) |
| Mentett állapotok | **az AI nem kezelhet mentett állapotot**: nincs eszköze menteni, visszaállítani, törölni – ez az ember biztonsági hálója, ha valaki elront valamit vagy jogtalanul beleír (2.4) |
| Tájékoztatás | az AI mindent az `initialize` válaszából (`instructions`) és a `guide`-ból tud; a `GET /mcp` weboldal csak röviden: belépés után hol és hogyan kell tokent készíteni |
| Projekt létrehozása / törlése | továbbra sem lehet MCP-n |
| Webes kliensek | most csak a tokent fejlécben küldő AI-alkalmazások (Claude Code, Codex, Cursor…); a webes kliensek OAuth-tal, később |
| Mozgatás projektek között | másolás, az eredeti a forrás projekt lomtárába kerül |
| Sablonok | később (6.3) |

## 1. A mai állapot röviden

- Végpont projektenként: `POST /<projekt>/?mcp`, token a fejlécben vagy a címben. A `McpAccess.Token` egy
  felhasználóé és egy projekté (`project`); fejenként legfeljebb 20; az admin bárkiét visszavonhatja.
- Az útvonalak a projekthez viszonyítva értendők (`mappa/lap`).
- A globális kapcsoló a `.mcp.json` `enabled` mezője, alapból ki.
- Az AI első módosítása előtt a szerver laponként (legfeljebb félóránként) mentett állapotot készít
  (`McpServer` `protect` → `store.saveVersion`); ezt ember állítja vissza a szerkesztő „Mentett állapotok” listájából.
  Az AI-nak ma sincs a mentett állapotokra eszköze.
- A foglalt első szegmensek: `WorksheetPath.reserved` (`ThinkRender/DrawingModel.swift`): `account`, `admin`, `api`,
  `common`, `export`, `login`, `logout`, `health`, `open`, `vendor`.

## 2. Az első lépés: `https://szerver.com/mcp`

### 2.1 Útvonalak

| Cím | Mit csinál |
|---|---|
| `POST /mcp` | a központi MCP-végpont (JSON-RPC, Streamable HTTP, mint ma); token csak az `Authorization: Bearer tn_…` fejlécben |
| `GET /mcp` | rövid weboldal (2.6) |
| `POST /api/mcp-upload/<jegy>`, `GET /api/mcp-download/<jegy>` | változatlan (egyszer használható fel- és letöltési címek) |
| `POST /<projekt>/?mcp`, `?mcp=tn_…` | **megszűnik** (404, kivétel nélkül) |

- Az `mcp` bekerül a `WorksheetPath.reserved` listába: ilyen nevű projekt nem hozható létre, és átnevezéssel sem lesz
  ilyen. Az éles szerveren nincs `mcp` nevű projekt (2026-12-10), átnevezni nem kell.
- Az `Origin`-ellenőrzés (DNS-átkötés ellen) és a korlátok (hibás tokennel 10 próba / perc címenként, tokenenként
  120 hívás / perc) maradnak; mellé felhasználónkénti összkorlát (pl. 240 / perc), mert egy felhasználó több tokent is
  használhat egyszerre.

### 2.2 Tokenek

- `McpAccess.Token.project` megszűnik. A `.mcp.json` betöltésekor minden `project` mezős (régi) token törlődik –
  ugyanúgy, ahogy a csak olvasó tokenek törlődtek.
- Fejenként legfeljebb 20 token marad (gépenként / kliensenként egy-egy, külön visszavonható), a megnevezéssel és az
  „utoljára használva” idővel. Az admin a Felhasználók oldalon ugyanúgy elveheti bármelyiket.
- A Fiók → AI-hozzáférés oldal (`/account/mcp`): nincs projektválasztó; „Új token” + megnevezés. A kész token egyszer
  látszik, mellette a bekötés: a végpont címe (`https://szerver.com/mcp`) és a Claude Code / Codex parancs fejléccel.
- A token a fiókkal él: törölt fiók tokenje érvénytelen; a jelszócsere nem vonja vissza (mint ma).

### 2.3 Hatókör: a projekt az útvonalban

- Minden útvonal első tagja a projekt: `projekt/mappa/lap`. A `browse ""` a hozzáférhető projekteket listázza: név,
  megjelenített cím, szerkesztheti-e, AI-hozzáférés engedélyezett-e. Projektet létrehozni, átnevezni, törölni nem lehet.
- A jog **minden hívásnál újra** számolódik: a felhasználó joga a projektben (mint a szerkesztőben) ∧ a globális
  kapcsoló ∧ a projekt AI-kapcsolója. Ha a projektben a kapcsoló ki van kapcsolva, a projekt a `browse ""`-ban sem
  látszik, és minden rá mutató hívás hibát ad („AI access is switched off for this project”).
- Ahol két útvonal van egy hívásban (`move_sheet`, `move_folder`, `place_file` `from`), mindkét projektre külön
  ellenőrzés.
- Belső változások: `McpServer.Caller.project` helyett az útvonalból kiolvasott projekt; a laphoz kötött belső kulcsok
  (`seenKey`, a mentett állapot kulcsa, `operation_id`) már most tokenhez + teljes laphoz kötöttek, maradnak.

### 2.4 Mentett állapotok: az AI nem nyúlhat hozzájuk

- Az AI-nak nincs és nem is lesz eszköze mentett állapot készítésére, visszaállítására vagy törlésére, és a lomtárból
  sem állíthat vissza. Ezek az ember eszközei: ha az AI (vagy jogtalanul valaki a tokenjével) elront valamit, a
  projekt visszaállítható.
- **A szerver automatikus mentése marad:** az AI első módosítása előtt a lapról mentett állapot készül (laponként
  legfeljebb félóránként). Ezt nem az AI kéri, és nem tudja megakadályozni (megerősítve 2026-12-10).
- Ami eddig is így volt, és így marad: a törlés lomtárba tesz, végleges törlés nincs; projektek közötti mozgatásnál az
  eredeti a forrás lomtárába kerül (4.3).
- A mentett állapotok száma nincs korlátozva (`saveVersion` nem töröl régit), ezért az AI sűrű írása sem szoríthat ki
  régi állapotot.

### 2.5 Kapcsolók

- **Globális** (Admin → AI-hozzáférés): marad, de **alapból be**. A tárolás megfordul: `enabled: Bool?` helyett
  `disabled: Bool?` (nil = be). Következmény: ahol eddig ki volt kapcsolva, a frissítés után bekapcsol – mivel minden
  régi token megszűnik, ez csak akkor nyit hozzáférést, ha valaki új tokent készít.
- **Projektenkénti**: a projekt beállításában (`DocumentPolicy`, projektszint) `mcpDisabled: Bool?` (nil = be). A
  projekt beállításai párbeszédablakban egy jelölőnégyzet; csak az admin és a projekt létrehozója látja és állíthatja
  (ugyanaz a szabály, mint a szerkesztők kezelésénél). Az AI nem láthatja és nem állíthatja.
- Kikapcsolva: a végpont / a projekt hívásai hibát adnak; a tokenek megmaradnak (visszakapcsoláskor újra működnek).

### 2.6 Tájékoztatás: `initialize`, `instructions`, `guide`, weboldal

- **`instructions`** (minden kapcsolódáskor): az új hatókör („This connection works in the projects of <user>; the
  first part of every path is the project; call browse "" to list them; you cannot create, rename or delete projects;
  saved states and the trash are for people only…”), és a mai tartalom (szöveg, elrendezés, példányok, csomópontok…)
  rövidítve, mert a projektlista miatt bővül. A projektek listája nem kerül bele: a `browse ""` adja.
- **`guide`**: új téma `projects` (útvonalak, projektek közötti mozgatás, le- és feltöltés, mi nem megengedett).
- **`GET /mcp` weboldal** (embernek, néhány sor): mi ez a cím; tokent belépés után a Fiók → AI-hozzáférés oldalon
  (`/account/mcp`) lehet készíteni; a token csak egyszer látszik, és a kliensben az `Authorization: Bearer` fejlécbe
  kell tenni. Belépett felhasználónak egy gomb az oldalra. Token, projektlista, szerverállapot nem jelenik meg rajta.
- Az `mcp.md` és az `mcp-plan.md` átírása az új címre, hatókörre és kapcsolókra.

### 2.7 Tesztek

Idegen projekt, kikapcsolt projekt, kikapcsolt globális végpont, megvont szerkesztési jog, régi token (törlődik),
`?mcp=` a címben (elutasítva), `/<projekt>/?mcp` (404), `mcp` projektnév (foglalt), projekt létrehozása / törlése
(lehetetlen), útvonal `..`-tal vagy üres projekttel, két projektet érintő hívás, a token nem kerül a naplóba.

Becslés: 500–700 sor változás (`Mcp.swift`, `McpAccess.swift`, a tokenoldal, a projekt beállításai, `DrawingModel.swift`,
tesztek) + az `instructions`, a `guide` és a két dokumentum.

### 2.8 Ami ezzel elveszik: a webes kliensek

A claude.ai és a ChatGPT csatlakozói nem tudnak egyedi fejlécet küldeni; nekik eddig a címben adott token szolgált.
**A `?mcp=` megszűnésével a webes kliensek nem tudnak csatlakozni**, amíg nincs OAuth (`mcp-plan.md` 8. fejezet). A
helyi kliensek (Claude Code, Codex, Cursor, a Claude Desktop helyi beállítással) fejléccel továbbra is működnek.
Döntés (2026-12-10): ez most elfogadott, a webes kliensek OAuth-tal később jönnek (5. fejezet).

## 3. Gyors ellenőrzés a kliens oldalán

A `view_sheet` ma legfeljebb 1600 képpont széles PNG-t ad (MCP `image` tartalomként). Drága: a modellek a képet a
képpontszám szerint számolják (a formátum mindegy), egy 1200×800-as kép nagyjából 1300 token, és a kis hibákat (pár
képpontos átfedés) a képből az AI nem látja biztosan.

### 3.1 `check_sheet`: hibalista kép nélkül

A szerver a lap geometriájából (ugyanabból, amiből a képet rajzolja, `ThinkRender`) JSON-ban adja vissza:

| Ellenőrzés | Példa |
|---|---|
| egymást fedő dobozok | `{"overlap": ["a1", "b7"], "area": 340}` |
| kilógó / levágott szöveg | `{"text_overflow": "c3", "needed_height": 120}` |
| dobozon átfutó vonal | `{"line_through_box": "e12", "box": "d4"}` |
| vonalkeresztezések száma | `{"crossings": 7}` |
| konténerből kilógó doboz | `{"outside_container": "f2", "container": "k1"}` |
| elszigetelt doboz, lógó vonal | `{"isolated": ["g5"]}` |
| egymásra lógó feliratok | `{"label_overlap": ["e3", "e9"]}` |

Pár száz token, pontos, közvetlenül javítható. Az író eszközök válasza az érintett dobozokra ugyanezt adhatja
(`issues`), így többnyire külön hívás sem kell.

### 3.2 A kép olcsóbban

- alapból kisebb (pl. 800 képpont széles áttekintő), részletekhez a meglévő `boxes` kivágás;
- `if_revision`: ha a lap nem változott az utolsó kép óta, a válasz „unchanged”, kép nélkül;
- `highlight: "changed"`: az utolsó kép óta változott dobozok kiemelve;
- nagy lapnál áttekintő + a `check_sheet` által jelzett helyek kivágása.

Becslés: 3.1–3.2 együtt 1–2 nap.

## 4. Lapok le- és feltöltése, áthelyezés projektek között

### 4.1 `export_sheet`

| Forma | Mire | Hogyan |
|---|---|---|
| `format: "outline"` | az AI olvassa, átírja, máshová viszi | a válaszban: vázlat vagy Markdown (a TODO-ban már eldöntött „lap exportja szövegként”) |
| `format: "package"` | mentés, áttétel, verziókezelés a kliens gépén | egyszer használható letöltési cím (`/api/mcp-download/<jegy>`); a `.thnode`, a lap fájljai és `.web`-jei, a projektcsomag formátumában (`ProjectPackage`), egy lapra / mappára szűkítve. Mentett állapotok nincsenek benne |

### 4.2 `import_sheet`

- Egyszer használható feltöltési cím; a ZIP egy 4.1-es csomag. Cél: `projekt/mappa` és név; névütközésnél új név
  (`lap-2`), soha nem csere.
- Ugyanaz az ellenőrzés, mint a projektimportnál: mezők, méret, fájltípus; a `.web` szkriptjei nem jóváhagyottak;
  jelszó, jogosultság, mentett állapot nem jön át.
- A csomagon belüli laplinkek átíródnak; a kifelé mutatók megmaradnak, a válasz felsorolja őket (`external_links`).

### 4.3 Áthelyezés és másolás projektek között

A `move_sheet` / `move_folder` célja más projekt is lehet (`copy: true` másol).

- Mindkét projektben szerkesztési jog és bekapcsolt AI-hozzáférés kell.
- **Mozgatás = másolás + az eredeti a forrás projekt lomtárába** (visszaállítható; az AI a lomtárból nem állíthat
  vissza). Projekten belül marad a mai, helyben mozgatás.
- Fájlok: amire a lap hivatkozik (a mappa fájljai, `.web`-ek, a `file_from` fájlok), másolódik; a forrásban, ha más
  lap is használja, megmarad.
- A forrásban a lapra mutató laplinkek nem követik (más projekt): a válasz felsorolja őket (`broken_links`), a
  `dry_run: true` előre is.
- Publikus jog, `.web`-jóváhagyás, mentett állapotok nem jönnek át; a cél projekt beállításai érvényesek.

Becslés: 4.1–4.3 együtt 2–3 nap; a csomag írása / olvasása a `ProjectPackage`-ből újrahasznosítható.

## 5. További irányok (későbbre)

| Irány | Lényege | Becslés |
|---|---|---|
| **OAuth 2.1** | a webes kliensek (claude.ai, ChatGPT) csatlakozása a `?mcp=` nélkül (2.8); rövid életű tokenek | 3–4 nap |
| **Rétegzett elrendezés** | függőségi gráfokhoz, folyamatokhoz (Sugiyama: rétegek, keresztezések csökkentése), konténerekkel; derékszögű vonalvezetés a csomópontokkal mint töréspontokkal; tömörebb fa és a zárolt dobozok megtartása (mindkettő már a TODO-ban) | 3–5 nap |
| **`import_graph`, kódtérkép** | a kódot a kliens oldali AI elemzi, a szerverre gráf érkezik (`key`, `kind`, `parent`, élek); több szintű, laplinkkel összekötött lapok (áttekintő → modul → típus), stabil kulcsokkal frissíthető (az ember által elrendezett dobozok maradnak); a `guide` `code_maps` témája nyelvenkénti recepttel. A sablonokig a `kind` beépített alapmegjelenést kap | 2–3 nap |
| **Mermaid-bemenet** | már eldöntött (TODO) | – |
| **Sablonok** | később (6.3) | – |

## 6. Később

### 6.1 Veszélyek, előnyök – mi változott a döntésekkel

| | |
|---|---|
| Kiszivárgott token | a felhasználó összes projektjét éri el. Ellenszer: csak fejléces token (a cím nem kerül naplóba, előzménybe), több külön visszavonható token, az admin elveheti, projektenkénti kapcsoló, és a mentett állapotokhoz / lomtárhoz az AI nem fér hozzá, így minden visszaállítható |
| Félrevezetett AI (prompt injection) | több projekt érhető el; a törlés lomtárba megy, a mozgatás másolás + lomtár, a szöveg nem utasítás (marad). A napi keret és a törlő-kapcsoló a 2026-12-10-i döntés szerint nem készül |
| Elérhetőség | a `/mcp` a meglévő néven, a meglévő tanúsítvánnyal megy; kívülről csak akkor érhető el, ha a szerver eddig is az volt |
| Webes kliensek | OAuth-ig nem csatlakozhatnak (2.8) |

### 6.2 `mcp.szerver.com` (Vapor, proxy nélkül)

Amikor sorra kerül:

- DNS: `mcp.szerver.com` `A` / `AAAA` rekord vagy `CNAME szerver.com.`; a webes kliensekhez az internetről elérhetőnek
  kell lennie (a felhőjükből hívnak), firewalld-ben a `https` szolgáltatás nyitva, routeren a 443 továbbítva.
- Vapor: ha a kérés `Host`-ja a beállított MCP-név (`THINKNODES_MCP_HOST`), akkor a `POST /` a végpont, a `GET /` a
  tájékoztató, minden más 404; a válaszokban a szerkesztő címe a `THINKNODES_PUBLIC_URL`.
- Tanúsítvány a két névre (vagy helyettesítő karakteres): a mai `--tls-cert:` / `--tls-key:` kapcsolókkal; Let's Encrypthez
  certbot (DNS-kihívással, vagy HTTP-kihívással, ha a Vapor kiszolgálja a `/.well-known/acme-challenge/` címet a
  80-as porton), megújításkor másolás a `thinknodes` felhasználónak és a szolgáltatás újraindítása. Később a Vapor
  maga is újratöltheti a tanúsítványt újraindítás nélkül.

### 6.3 Sablonok

A sablon egy ThinkNodes-lap („Sablonok” projekt), a jelmagyarázat dobozai a fajták (`service`, `database`, `calls`…)
megjelenésével; az AI csak `kind`-ot ad, a kinézetet a sablon adja; `list_templates`, `template` mező,
`apply_template`. A kódtérkép és a Mermaid-bemenet ezzel lesz igazán egységes. Részletek a sorra kerüléskor.

## 7. Sorrend

| # | Lépés | Becslés | Állapot |
|---|---|---|---|
| 1 | `/mcp`, egy token, projekt az útvonalban, kapcsolók, tájékoztatás (2. fejezet) | 2–3 nap | kész |
| 2 | `check_sheet`, olcsóbb kép (3. fejezet) | 1–2 nap | kész |
| 3 | lap le- és feltöltés, áthelyezés projektek között (4. fejezet) | 2–3 nap | kész |
| később | OAuth a webes klienseknek (2.8), `import_graph` (5. fejezet), `mcp.szerver.com` (6.2), sablonok (6.3) | – | nyitott |

Megvalósítási eltérések a tervtől (2026-12-10):
- A projektek közötti **lapmozgatás** saját másolással megy (a lap fájljai és weboldalai a cél lap mappájába, a laplinkek
  abszolúttá válnak); a **mappamozgatás** és az `import_sheet` a projektcsomagon (`ProjectPackage`) át, ezért a csomag
  mindig új mappa lesz a célban. Ami nem másolható (túl nagy fájl, hiányzó weboldal), annak a doboza kimarad
  (`not_copied`, `boxes_left_out`).
- A `check_sheet` a vonalat egyenesként vizsgálja; a görbe vonal és a kézi töréspont ettől eltérhet.
- A rétegzett elrendezést közben egy másik munkamenet elkészítette (1.58).

## 8. Eldöntött kérdések (2026-12-10)

1. **Mentett állapot:** az AI-nak nincs eszköze a mentett állapotokhoz és a lomtárhoz; a szerver automatikus mentése
   az AI első módosítása előtt marad.
2. **Webes kliensek:** most csak a tokent fejlécben küldő AI-alkalmazások; a claude.ai / ChatGPT OAuth-tal, később.
3. **Projektek közötti mozgatás:** másolás + az eredeti a forrás projekt lomtárába.
4. **Éles szerver:** nincs `mcp` nevű projekt.
