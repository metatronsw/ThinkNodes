# Példány (instance) dobozok – terv, 2. változat (2026-12-09)

Állapot: megvalósítva (2026-12-09), a felhasználó próbájára vár. Az 1. változatot (projektszintű csoportok, lapok
közötti terjesztés) ez váltotta.

Eltérések a tervtől a megvalósításban:

- A saját mezők listája nem a `node-types.json`-ban áll, hanem két helyen, egymásra hivatkozva: `DrawingModel.swift`
  (`Idea.sharedPart`, `adopting`) és `Public/worksheet-json.js` (`instanceOwnKeys`).
- Az azonnali követés nem figyelővel, hanem a szerkesztő közös változáspontján (`editor.js modified`) fut: a kijelölt
  doboz(ok) közül a példányok közös mezői kerülnek a csoportjukra; mentés előtt egy második egyeztetés a tárolt laphoz
  mérve (visszavonás, csoportos módosítás).
- Létrehozás (2026-12-09, a felhasználó kérésére): **Shift + Alt + húzás** példánymásolatot ad (a korábbi „klónozás
  összekötéssel” megszűnt), az Alt + húzás sima másolat maradt (példányról is önálló doboz). A helyi menü
  „Példánymásolat” gombja a doboz mellé, az első szabad helyre teszi a másolatot. Külön „példány mód” nincs: a forrás
  magától csoportot kap.
- A látszó sorszám számított (lásd `no`): mindig 1..N a létrehozás sorrendjében.
- A tulajdonságpanel „Példány · N db” sora nincs (a panel megszűnt); a jelölés a név utáni sorszám.
- MCP: az `edit_sheet` válasza nem sorolja fel külön a csoport többi tagját (`instances_updated`); a `dry_run`
  `would_change` listája mutatja őket.

## 1. Döntések (2026-12-09)

- **A teljesítmény az elsődleges szempont.**
- **Hatókör: egy lap.** Példányok csak ugyanazon a lapon élnek együtt; lapok között nincs kapcsolat.
- A közös tartalom **külön, egyszer tárolható** a lapfájlban; a megjelenítésben és a szerkesztésben a dobozok
  egyenrangúak: bármelyiket szerkesztve mind változik. Az utolsó példány törlésével a közös tartalom is megszűnik.
- **Saját** (példányonként külön): hely, vonalak, megjegyzés (a doboz alatti szöveg), címkék.
- **Közös:** minden más, a név is. A név után az összes példány száma és a saját sorszám áll: `Szerver [10/9]` (2026-12-16).
- Példány csak sima doboz lehet. **Konténer és vonal nem.**

## 2. A doboz szövegei – mi micsoda

| Elem | Hol látszik | Mező | Példánynál |
|---|---|---|---|
| szöveg | a dobozban (sima szöveg) | `text` | közös |
| név | a doboz fölött | `name` | közös, utána `[összes/sorszám]`: `Név [10/9]` |
| megjegyzés | a doboz alatt, sima szöveg | `comment` | saját |
| címkék | a vásznon nem látszanak; a Log köt velük dobozhoz | `tags` | saját |

A sima doboz megjegyzése elkészült (2026-12-09): a `comment` mező, a doboz alatt, a fájldoboz megjegyzésével azonos
rajzzal, helyben szerkesztéssel és menügombbal (`Idea.commentText`, `editor.js renderBoxComment`). Példánynál ez a
mező saját.

## 3. A megoldás lényege

**A fájlban a közös tartalom egyszer áll; a memóriában minden példány teljes doboz.**

- **Lapfájl:** a közös mezők a lap `instances` listájában, csoportonként egyszer. A példány doboza csak a saját
  mezőit és a csoport azonosítóját tárolja.
- **Betöltéskor** (szerveren és a szerkesztőben is) a példányok teljes dobozzá egészülnek ki; **mentéskor** a közös rész
  újra egyszer íródik ki.
- A rajzoló, az export, az MCP és a szerkesztő minden meglévő kódja továbbra is közönséges, teljes dobozt lát.

Miért így (teljesítmény):

| Szempont | Eredmény |
|---|---|
| rajzolás, pásztázás, nagyítás | változatlan: a doboz a saját mezőit olvassa, nincs közvetett hivatkozás (PERF.md 7. szabály) |
| doboz megfogása, húzása | nulla többletmunka: a hely saját mező, húzáskor nincs mit egyeztetni (PERF.md 11. szabály) |
| példány nélküli lap | egyetlen feltétel a betöltésben és a mentésben (`instances` üres), más út nem változik |
| mentés mérete | a közös szöveg egyszer megy át a hálózaton és egyszer áll a fájlban, nem példányonként |
| egyezés | a fájlban nem tud eltérni két példány (egy helyen áll); nincs változatszám, nincs utólagos igazítás |
| szerver | nincs projektindex, nincs más lap írása, nincs új zárolás |

## 4. Adatmodell

### 4.1 Lapfájl

```json
{
  "instances": [
    {"id": "9f2c…", "name": "Szerver", "text": "nginx", "w": 176, "h": 80, "fill": "…", "shape": "rounded"}
  ],
  "nodes": [
    {"id": "a1", "instance": "9f2c…", "no": 1, "pos": {"x": 100, "y": 80}},
    {"id": "b7", "instance": "9f2c…", "no": 2, "pos": {"x": 420, "y": 80}, "comment": "tartalék", "tags": ["teszt"]}
  ]
}
```

- `instances[]`: a csoport közös mezői doboz alakban (`Idea`), `id` = a csoport azonosítója (véletlen, 32 hexa
  karakter). Nem rajzolódik, vonal nem köthető hozzá, a dobozszám-korlátba nem számít.
- A séma száma marad 3; az `instances` elhagyható.

### 4.2 A doboz új mezői

| Mező (JSON) | Jelentés |
|---|---|
| `instance` | a csoport azonosítója |
| `no` | a létrehozás sorrendje a csoportban: létrehozáskor a legnagyobb + 1, később nem íródik át. A név után **látszó** sorszám ebből számított hely (1..N): törléskor a többi előrébb lép, tárolt adat nem változik (nincs írás a többi dobozra, nincs foglalási ütközés). Egyedül maradt példányon nincs jel. |
| `comment` | a doboz alatti megjegyzés (2. fejezet) |

**Saját mezők:** `id`, `pos`, `parent` (melyik konténerben áll), `locked`, `elevated`, `tags`, `comment`, `instance`,
`no`. **Közös minden más**, a később bevezetett mezők is: a kódban a *saját* mezők listája áll egy helyen
(`Public/node-types.json`, a szerver és a szerkesztő is onnan olvassa).

A méret közös. A szín lehet palettahivatkozás, ez a lapon belül mindenhol ugyanazt adja.

### 4.3 Korlátok (ellenőrzés: `Idea.isValid`, `Worksheet.validate`)

- `instance` csak `type == "box"` dobozon; a csoportnak léteznie kell az `instances` listában.
- Példánynak nincs gyermeke, és nem lehet struktúra-konténer vagy annak tagja (`structure`, `list`). Példányba doboz
  nem ejthető. Példány **állhat** konténerben.
- `no` ≥ 1, csoporton belül egyedi.
- Mentéskor a tag nélküli csoport kimarad a fájlból (így szűnik meg az utolsó törlésével).

## 5. Szabályok

| Művelet | Eredmény |
|---|---|
| **Példány készítése** dobozból | ha a doboz még nem példány: új csoport, a doboz lesz az `(1)`; az új doboz a `(2)`. Vonal, megjegyzés, címke nem másolódik |
| **Példány klónozása** (a mai húzásos másolás) | új példány ugyanabban a csoportban (a cél a könnyű másolás) – lásd 9.2 |
| **Közös mező módosítása** bármelyik példányon | a csoport minden tagja azonnal követi |
| **Saját mező módosítása** | csak az a doboz változik |
| **Törlés** | a doboz és a vonalai törlődnek; a többi tag változatlan; az utolsóval a csoport megszűnik |
| **Leválasztás** | a doboz önálló lesz a mostani tartalmával (`instance`, `no` lekerül; a megjegyzés marad) |
| **Egyetlen megmaradt tag** | példány marad `(n)` jelöléssel; leválasztható |
| **Visszavonás** | a mai laponkénti lista; a közös módosítás visszavonása minden tagra hat |
| **Lap másolása, mentett állapot, projektcsomag** | a csoportok a lappal együtt mennek, teendő nincs |
| **Beillesztés másik lapra** | önálló doboz lesz (lapok között nincs példány) |
| **Foglalás** | ha a csoport egy tagját más tartja kijelölve, a közös mezők nem módosíthatók (a szerver mai szabálya ezt magától adja: a terjedés a foglalt dobozt is megváltoztatná → 423). Mozgatás, vonal, megjegyzés, címke szabad |

## 6. Szerver

1. **Modell** (`DrawingModel.swift`): az új mezők; `Idea.ownFields`; `Idea.adopting(_ shared: Idea) -> Idea`;
   `Idea.displayName` (a név a sorszámmal: `Név (2)`, név nélkül `(2)`) – a név rajza és a kereső ezt használja, így
   a szerkesztő, a letöltött SVG és az AI-nak adott kép (`view_sheet`) egyezik.
2. **Kódolás** (`Worksheet`): olvasáskor a példányok kiegészítése a csoportból; íráskor a példányokból csak a saját
   mezők, a közös rész a csoport első tagjából. Mindkettő csak akkor fut, ha a lapon van példány.
3. **Egyeztetés** (`Worksheet.syncInstances(from previous:)`): a tárolt laphoz mérve megkeresi a csoport megváltozott
   tagját, és a közös mezőit a többire másolja. Ha két tag eltérően változott: 422 (a szerkesztő ilyet nem küld).
   Hívja a `WorksheetStore.update` (minden írás ezen megy át: szerkesztő, MCP) és az MCP próbamentése (`dry_run`).
4. **Közös szerkesztés:** nincs változás (a foglalás szabálya az 5. fejezet szerint magától érvényes).

Nem változik: tárolás, zárolás, bélyegkép, lomtár, projektcsomag. A szerveren JavaScript nem fut.

## 7. Szerkesztő

- **Betöltés / mentés** (`decodeWorksheet` / `encodeWorksheet`): ugyanaz a kiegészítés és összevonás, mint a szerveren.
- **Azonnali követés:** forrás csak az a doboz lehet, amelyet a felhasználó kijelölve tart. Ha a kijelölt doboz
  példány, egy figyelő él **arra az egy dobozra**; a közös mező változásakor a csoport többi tagja csak a változott
  mezőt kapja meg (`patchEntity`), így csak ők rajzolódnak újra. Kijelölés nélkül és nem példány kijelölésekor nincs
  figyelő, nincs munka.
- **Húzás:** nincs új kód az útján. Átméretezéskor a többi tag az elengedéskor igazodik, nem képkockánként.
- **Létrehozás:** helyi menü és gyors eszköz: „Példány készítése” (az új doboz a klónozás módján, húzva tehető le).
- **Jelölés:** a név utáni sorszám; a tulajdonságpanelen „Példány · N db” és a „Leválasztás” gomb.
- **Megjegyzés:** a doboz alatt, helyben szerkeszthető, a fájldoboz megjegyzésének meglévő kódjával.
- **Foglalás:** a közös mezők szerkesztése letiltva, ha a csoport egy tagját más tartja (`occupied` a csoportra).

Kötelező mérés a megvalósítás után (előtte szólok): `chrome-dragdelay.mjs` (húzás indulása, példányokkal teli lapon is),
`chrome-type.mjs` (gépelés példány szövegébe, 50 taggal), `chrome-load.mjs` (betöltés), `chrome-undo.mjs`.

## 8. MCP

Az `id` jelentése nem változik: minden példánynak saját `id`-je van; a vonalak és a módosítások ezzel hivatkoznak rá.

| Eszköz | Változás |
|---|---|
| `read_sheet` | a példányon `instance: "<csoport>"` és `instance_no`; a `name` a közös név (sorszám nélkül); `comment`, ha van |
| `add_to_sheet` | új doboznál `instance_of: "<doboz id>"`: az új doboz a csoport tagja; közös mező (szöveg, szín, …) ilyenkor nem adható meg, `comment` és hely igen |
| `edit_sheet` | közös mező módosítása a csoport minden tagjára hat, a válasz felsorolja őket (`instances_updated`); `comment` a saját megjegyzés; új: `update[].detach: true` |
| `dry_run` | a `would_change` a csoport többi tagját is mutatja |
| ütközés | a „más módosította az utolsó olvasásod óta” szabály a csoport tagjaira is érvényes (a meglévő ellenőrzés adja) |

A `guide` (`McpGuide.swift`), a kapcsolódási utasítás és a `docs/mcp.md` együtt frissül.

## 9. Megerősítendő

1. ~~Megjegyzés~~: eldőlt és elkészült, minden sima dobozon van (2. fejezet).
2. **Klónozás:** példány klónja példány (javaslat); független másolat a „Leválasztás” után. Fordítva is lehet.
3. **Sorszám:** az első példány is kap jelölést (`(1)`), és törlés után nincs átszámozás (javaslat).

## 10. Szakaszok

| # | Tartalom | Ellenőrzés |
|---|---|---|
| 1 | Szerver: modell, kódolás, egyeztetés, ellenőrzés, a név rajza a sorszámmal | egységtesztek: oda-vissza kódolás, terjedés, 422, leválasztás, utolsó tag törlése, példány nélküli lap bájtra azonos marad |
| 2 | Szerkesztő: betöltés / mentés, azonnali követés, létrehozás, klónozás, leválasztás, jelölés | próbalap: `projects/test/peldany`; a 7. fejezet mérései |
| 3 | ~~Megjegyzés a doboz alatt~~ – kész (2026-12-09) | – |
| 4 | MCP: olvasás, `instance_of`, `detach`, `comment`, válaszok, útmutatók | MCP-tesztek |
| 5 | README, CHANGES, útmutató | – |
