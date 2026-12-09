# Más programok MCP-használata: folyamatábra- és csapatmunka-eszközök

Tanulmány, 2026-12-09. Kérdés: hogyan adnak MCP-hozzáférést külső AI-nak a rajzoló (folyamatábra, tábla) és a
csapatmunka-programok, és ebből mit érdemes átvenni a ThinkNodes MCP szerverébe (`docs/mcp.md`, `docs/mcp-plan.md`).

Forrás: a gyártók nyilvános dokumentációja és közleményei, egy körben végzett webes keresés alapján (a lista a végén).
Az eszköznevek gyorsan változnak; ahol a források ellentmondtak egymásnak, azt jelzem. Kipróbálva egyik sem lett.

## Összefoglalás

- A nagy gyártók mind **távoli (hosztolt) MCP szervert** adnak, **OAuth** belépéssel, a felhasználó saját jogaival. A
  ThinkNodes projekt-tokenje egyszerűbb, és szűkebb (egy projekt); OAuth nélkül viszont a webes kliensek „csatlakozó”
  listáiba nem kerülhet be.
- A rajzolók többsége **diagramot szövegből** készít: az AI Mermaid-et (vagy saját leíró nyelvet, XML-t, SVG-t) ad, a
  program ebből szerkeszthető ábrát csinál. A ThinkNodes ugyanezt a szerepet a vázlattal (`nodes` + `links` +
  elrendezés) tölti be, de utólag elemenként is szerkeszt, amit a legtöbb hivatalos szerver nem tud.
- A csapatmunka-programok (Linear, Jira, Notion) **feladatot, oldalt, hozzászólást** kezelnek MCP-n. A feladat
  kiosztása AI-nak a Linearben a legkiforrottabb: a feladat az embernél marad, az AI „közreműködő” lesz. A
  ThinkNodes Log-feladatcsatornája (`tasks`) ugyanezt az elvet követi.
- A törlés több helyen **alapból tiltott**, és adminisztrátor kapcsolja be (Atlassian). A ThinkNodes lomtára ennél
  megengedőbb, de visszaállítható.
- Új irány az **MCP Apps**: a szerver a csevegésbe ágyazott, interaktív ábrát ad vissza (draw.io, Excalidraw).

## Rajzoló és táblaprogramok

### Miro

- Hivatalos, hosztolt szerver; csomagonként napi hívási keret, vállalati fiókban adminisztrátori engedély kell.
- Nagyjából 15 hivatalos eszköz. A dokumentáció oldalai ellentmondanak egymásnak: a régebbiek `diagram_create`
  (leíró nyelvből folyamatábra, UML, szekvencia, ER) és `layout_create` (sok elem egy hívásban) eszközt írnak, az
  eszközlista szerint ezeket felváltotta a `canvas_create_from_svg` és a `board_create_format`.
- A nagy elrendezéseket kisebb darabokban kérik a kéréskorlát miatt.
- Közösségi szerver 77–88 eszközzel (Mermaidből diagram, tömeges létrehozás, összekötők): a hivatalos szűk, a
  közösségi az API-t tükrözi.

### Figma / FigJam

- Hivatalos szerver. A `generate_diagram` Mermaid-ből készít szerkeszthető FigJam-ábrát (folyamatábra, szekvencia,
  állapot, Gantt); a `get_figjam` a tábla tartalmát XML-ként és képernyőképekkel adja vissza; a `create_new_file` új
  fájlt hoz létre a felhasználó piszkozatai közé.
- A Figma maga is azt javasolja, hogy a kérésben nevezzük meg az eszközt, különben az AI nem biztos, hogy azt választja.

### Lucid (Lucidchart, Lucidspark)

- Hosztolt végpont, és külön **csak olvasó végpont** (keresés, megtekintés). Minden csomagban elérhető.
- Diagramtípusonként külön eszköz: szervezeti ábra, gondolattérkép, szekvencia, ER, „diagram leírásból”, Mermaid-ből.
- Mellette dokumentumkeresés, megosztás, kép exportálása.

### draw.io

- Két hivatalos változat. Az eredeti a diagramot (XML, CSV vagy Mermaid) tömörítve a szerkesztő címébe teszi, és
  megnyitja; a szerveren semmi nem tárolódik.
- Az újabb „MCP App” szerver a diagramot a csevegésben rajzolja ki interaktívan (`create_diagram`), és van
  alakzatkereső (`search_shapes`). Ahol a kliens nem tud beágyazott alkalmazást, az XML szövegként megy vissza.

### Excalidraw

- A hivatalos megoldás csevegésbe ágyazott ábra egyetlen kérésből. A közösségi szerverek élő vásznat adnak:
  elemenkénti létrehozás, módosítás, törlés, lekérdezés, kötegelt létrehozás, WebSocket-szinkron a nyitott böngészőkkel.
- Az egyik ilyen a vásznat csak memóriában tartja: újraindításkor elvész.

## Csapatmunka-programok

### Linear

- Hivatalos szerver a feladatok életciklusára (keresés, létrehozás, állapot, felelős).
- **Delegálás AI-nak:** a feladatot az AI-ra „osztod”, de te maradsz az elsődleges felelős, az AI közreműködőként
  dolgozik a nevedben. Az AI csak azokat a csapatokat látja, amelyekhez hozzáadták; szabály automatikusan is delegálhat.
- Fordított irány is van: a Linear saját AI-ja MCP-n át más eszközökhöz csatlakozik.

### Atlassian (Jira, Confluence)

- Hosztolt szerver, OAuth 2.1 (alap) vagy API-token (felügyelet nélküli futáshoz). Minden a felhasználó meglévő
  jogaival történik.
- Eszközönként külön jogosultsági kör (pl. olvasás Jira, olvasás Confluence). A **törlő eszközök alapból ki vannak
  kapcsolva**, adminisztrátor engedélyezi őket; az adminisztrátor a szerver egészét is korlátozhatja.

### Notion

- Hosztolt szerver OAuth-tal, helyi beállítás nélkül; mellette nyílt forrású helyi szerver integrációs tokennel.
- Eszközök: keresés, lekérés, oldalak létrehozása, módosítása, áthelyezése, másolása, hozzászólás írása és olvasása
  (lezárt szálakkal együtt).
- Az író eszközöket nem az API-ból tükrözték, hanem **az AI beszélgetéséhez tervezték újra**.
- Felhasználói panasz: az OAuth-belépés túl gyakran jár le.

## Közös minták

| Minta | Hol látszik | ThinkNodes ma |
|---|---|---|
| Távoli szerver, OAuth, a felhasználó jogai | Miro, Figma, Lucid, Atlassian, Notion | Távoli szerver, projekt-token, a tulajdonos jogai |
| Csak olvasó mód | Lucid (külön végpont) | Csak olvasó token |
| Diagram szöveges leírásból | Figma, Lucid, draw.io, Miro | Vázlat (`nodes`, `links`) öt elrendezéssel |
| Mermaid mint közös nyelv | Figma, draw.io, Lucid, közösségi Miro | Nincs |
| Elemenkénti szerkesztés | Közösségi szerverek (Miro, Excalidraw) | Van (`edit_sheet`) |
| Kép a vászonról az AI-nak | Figma (`get_figjam`), Lucid (export) | Van (`view_sheet`) |
| Kevés, AI-ra tervezett eszköz | Notion, hivatalos Miro | 30 eszköz, „kevés eszköz, sok tulajdonság” |
| Törlés alapból tiltva | Atlassian | Lomtárba megy, visszaállítható |
| Feladat kiosztása AI-nak | Linear | Log-feladatok (`tasks`) |
| Napi keret, kéréskorlát | Miro | Percenkénti korlát tokenenként |
| Ábra a csevegésben (MCP Apps) | draw.io, Excalidraw | Nincs |

## Amiben a ThinkNodes többet ad

- **Próba és újrapróbálás:** `dry_run` változáslistával és `operation_id`; a vizsgált szerverek leírásában ilyet nem találtam.
- **Ütközéskezelés élő szerkesztés mellett:** az AI nem írja felül, amit ember fog, vagy amit közben más módosított.
- **Szkript jóváhagyása:** az AI által feltöltött weboldal JavaScriptje adminisztrátorra vár.
- **Elírt mező jelzése** a közeli névvel.
- **Egy projektre szűkített token**, projektet az AI nem hozhat létre és nem törölhet.

## Javaslatok

Fontossági sorrendben; mind döntést igényel.

1. **Mermaid bemenet a `create_sheet`-hez és az `add_to_sheet`-hez.** Ez a rajzoló programok közös nyelve, az AI-k
   jól írják. A szerver a Mermaid folyamatábrát (csomópontok, élek, alcsoportok, címkék) a meglévő vázlatra fordítaná;
   a szerveren JavaScript nem fut, ezért saját, szűk értelmező kell (folyamatábra és gondolattérkép elég elsőre).
2. **OAuth a token mellé.** A webes kliensek (claude.ai, ChatGPT) csatlakozói ezt várják; a token maradna a
   parancssoros kliensekhez. Nagy munka (engedélyező oldal, token-csere, lejárat), az éles szerver HTTPS-címét érinti.
3. **Delegálás a Linear mintájára.** A Log-feladaton látszódjon, hogy AI dolgozik rajta („folyamatban”, kinek a
   tokenjével), a felelős ember maradjon. Ez megoldja a több AI egy feladaton gondot is.
4. **Törlő eszközök kapcsolója.** Adminisztrátor (vagy a token létrehozója) tilthassa a `delete_*` eszközöket és a
   `manage_file` lomtárba tevését egy tokenre; alapból maradhat engedélyezve, mert van lomtár.
5. **Napi keret tokenenként** a percenkénti korlát mellé, az Admin oldalon állíthatóan.
6. **Lap exportja az AI-nak szövegként** (Mermaid vagy egyszerű vázlat), hogy más programba átvihesse.
7. **MCP Apps:** a `view_sheet` képe helyett (vagy mellett) beágyazott, nagyítható nézet a csevegésben. Csak akkor
   érdemes, ha a kliensek széles körben támogatják; a szerver oldalán statikus SVG-vel megoldható, JavaScript nélkül.

Amit nem vennék át: az API teljes tükrözése sok tucat eszközzel (a közösségi szerverek mintája). A hivatalos
szerverek éppen ettől távolodnak, az AI kevés, jól leírt eszközzel dolgozik megbízhatóbban.

## Források

- Miro: <https://developers.miro.com/docs/miro-mcp-tools>, <https://developers.miro.com/docs/mcp-intro>,
  <https://developers.miro.com/changelog/new-miro-mcp-server-tools-create-items-boards-code-widgets-read-comments-and-more>,
  <https://help.miro.com/hc/en-us/articles/31624028247058>, közösségi: <https://github.com/olgasafonova/miro-mcp-server>
- Figma: <https://developers.figma.com/docs/figma-mcp-server/tools-and-prompts>,
  <https://www.figma.com/blog/figjam-your-coding-agents-whiteboard/>
- Lucid: <https://lucid.co/platform/mcp-server>,
  <https://help.lucid.co/hc/en-us/articles/42578801807508-Integrate-Lucid-with-AI-tools-using-the-Lucid-MCP-server>
- draw.io: <https://github.com/jgraph/drawio-mcp>, <https://www.drawio.com/docs/manual/generate/drawio-mcp-server/>
- Excalidraw (közösségi): <https://github.com/yctimlin/mcp_excalidraw>, <https://pypi.org/project/excalidraw-mcp>
- Linear: <https://linear.app/docs/assigning-issues>, <https://linear.app/changelog/2026-04-23-linear-agent-mcp-support>
- Atlassian: <https://developer.atlassian.com/cloud/rovo-mcp/guides/supported-tools/>,
  <https://support.atlassian.com/security-and-access-policies/docs/configure-atlassian-mcp-server-permissions/>,
  <https://support.atlassian.com/atlassian-rovo-mcp-server/docs/configuring-oauth-2-1>
- Notion: <https://developers.notion.com/docs/mcp-supported-tools.md>,
  <https://www.notion.com/blog/notions-hosted-mcp-server-an-inside-look>
