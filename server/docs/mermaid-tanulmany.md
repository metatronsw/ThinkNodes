# Tanulmány: Mermaid import / export (2026-11-28)

Állapot: **elvetve (2026-11-28).** A Mermaid-támogatás (ábra, export, import) nem készül el; a tanulmány háttérként marad.

## 1. Cél és keret

- A munkalap elsődleges formátuma a JSON (`.thnode`) marad; a Mermaid csak **ki- és bemeneti nézet**.
- Kérdés: mekkora átfedés biztosítható a Mermaid szabvánnyal, mi kell hozzá, mi hiányzik, és mi az előnye.

Röviden: **megvalósítható.** A vászon és a Mermaid **flowchart** típusa szerkezetben közel áll egymáshoz (dobozok,
alakzatok, színek, csoportok, irányított, címkés vonalak). A fő különbség: **a Mermaidben nincs koordináta**, a helyet
mindig az automatikus elrendezés adja. Ezért:

- exportnál a hely, a méret és a fájltípusú dobozok tartalma kimarad a szabványos részből; ezek `%%` megjegyzéssorokba
  tehetők (a Mermaid figyelmen kívül hagyja, a ThinkNodes pontosan visszaolvassa);
- importnál elrendező motor kell, ami ma hiányzik a rendszerből.

## 2. Leképezés: doboz (`Idea`, `Sources/ThinkCore/Model.swift`)

| ThinkNodes mező | Mermaid megfelelő | Átvihető? |
|---|---|---|
| `id` (`k-1`) | csomópont-azonosító | ✅ (`k_1`-re cserélve biztonságosabb, a `-` a nyilakkal ütközhet) |
| `text` (markdown) | ``"`**félkövér** _dőlt_`"`` markdown-szöveg | 🟡 félkövér, dőlt, sortörés igen; lista, címsor, kód nem |
| `shape`: rounded / rectangle / diamond / hexagon / parallelogram | `( )` / `[ ]` / `{ }` / `{{ }}` / `[/ /]` | ✅ |
| `shape`: ellipse / triangle / pentagon | `(( ))` kör / `@{shape: tri}` / nincs (`notch-pent` csak közelítés) | 🟡 |
| `fill`, `textCol`, keret | `style` / `classDef` (`fill`, `color`, `stroke`) | ✅ (a téma palettáját hexára kell feloldani) |
| `bold`, `italic`, `fontSz` | `style … font-weight, font-size` | 🟡 |
| `link`: url / sheet / web | `click k_1 "URL" _blank` | ✅ (laplink abszolút ThinkNodes-címként) |
| `parent` / konténer | `subgraph … end` (egymásba ágyazható, vonal köthető rá) | ✅ (a konténer szövegéből csak cím lesz) |
| `junction` | `@{shape: f-circ}` (a Mermaidben is „junction”) | ✅ (címke nélkül) |
| `image` | `@{img: "URL", w, h}` (Mermaid 11.3+) | 🟡 publikus URL kell |
| `tags` | `class k_1 tagnev` | ✅ |
| `pos`, `w`, `h`, `angle` | nincs | ❌ csak meta-sorban |
| `boxName`, `animation`, `hideText`, `backgroundMode`, `elevated` … | nincs | ❌ csak meta-sorban |
| text / code / csv / table / audio / document / chart / preview | nincs | ❌ sima doboz fájlnévvel és linkkel |

## 3. Leképezés: kapcsolat (`Connection`, `Sources/ThinkCore/Model.swift`)

| ThinkNodes mező | Mermaid megfelelő | Átvihető? |
|---|---|---|
| `source` és `target` dobozra | `A --> B` | ✅ |
| szabad végpont (`srcPt`, `target.point`) | nincs | ❌ (láthatatlan segédpont vagy kihagyás) |
| `startArrow` / `endArrow` | `---`, `-->`, `<-->`; csak kezdő nyílnál fordított irány | ✅ |
| `appearance`: thick / dotted | `==>` / `-.->` | ✅ |
| `appearance`: dashed | `linkStyle … stroke-dasharray` | 🟡 |
| `label` | `-->\|címke\|` | ✅ (`labelInLine` elvész) |
| `color`, `size` | `linkStyle N stroke:#…,stroke-width:…` | ✅ (sorszám alapú, törékeny) |
| `type`: straight / sCurve / arc | `curve: linear / basis / natural` | 🟡 élenként csak az újabb 11.x Mermaidben |
| `type`: zigzag / lightning / rope | `step` közelítés vagy semmi | ❌ |
| `animated` | `e1@{ animate: true }` (11.x) | ✅ |

## 4. Becsült átfedés

Becslés, nem mért érték:

- **Tipikus folyamatábra- vagy adatmodell-lapon** (csak dobozok és vonalak, mint a FlexPont): a jelentés (mi mivel áll
  kapcsolatban, szöveg, alak, szín, csoportosítás) kb. 85–90%-a átvihető; a geometria 0%-a.
- **A teljes JSON-mezőkészletre** vetítve kb. 40–50%.
- **Fájltípusú dobozoknál** (táblázat, kód, hang, grafikon) gyakorlatilag 0%.
- **Meta-sorokkal** a ThinkNodes → Mermaid → ThinkNodes kör 100%-os, a fájl érvényes Mermaid marad.

Példa export:

```
---
title: FlexPont
---
flowchart TD
  k_1("Stand")
  k_2("`**Félkész termék**`")
  k_1 --> k_2
  classDef c1 fill:#02a7f0,color:#333333
  class k_2 c1
%% thinknodes k_1 {"pos":[606.5,92],"w":145,"h":42}
%% thinknodes k_2 {"pos":[606.5,170],"w":145,"h":42}
```

## 5. Mi kell hozzá, mi hiányzik

1. **Export** (kis–közepes munka): új `Sources/ThinkCore/Mermaid.swift`, új menüpont a megtekintő meglévő exportjai
   (SVG, ThinkNodes, Text) mellé (`Sources/ThinkNodes/Server.swift`, az export `switch` és a menülista). Feladatai:
   azonosítók átalakítása; különleges karakterek escape-elése (`"`, `[]{}()`, `#35;` entitások); markdown átalakítása a
   Mermaid markdown-szövegére (a `CanvasMarkdown.swift` elemzője erre jó); a téma színeinek hexára oldása; meta-sorok.
2. **Mermaid-elemző** (közepes munka, hiányzik): saját, a flowchart-részhalmazra korlátozott JS-modul a
   `Public/structure-boxes.js` mintájára (tiszta, DOM nélküli, saját teszttel). A hivatalos `mermaid` csomag több MB-os,
   és nem ad stabil elemző API-t. Nehezebb részek: láncolás (`A --> B & C --> D`), csomópont-definíció a vonalon belül,
   `:::osztály`, frontmatter, `@{…}` blokkok.
3. **Automatikus elrendezés** (a legnagyobb hiány; ma csak a struktúra-konténer rácsos elrendezése van). Lehetőségek:
   - **dagre** a `Public/vendor/` alá: kicsi, MIT-licences, a Mermaid is ezt használja, kezeli az egymásba ágyazott
     csoportokat;
   - saját, egyszerű rétegzett elrendezés (néhány száz sor), fákra és körmentes gráfokra elég.

   Az irányt (`TD`, `LR`, `BT`, `RL`) követni kell. A dobozméretet a meglévő `textWidth` és `labelLayout` adja
   (`Public/geometry.js`).
4. **Belépési pontok**: beillesztés (`Public/editor.js` `pasteText`: a `looksTabular` mellé egy `looksMermaid` ág),
   `.mmd` fájl ráhúzása a vászonra, helyi menüpont.
5. **Párosítás újraimportáláskor**, mint a struktúra-konténernél: a meglévő dobozok azonosító szerint megmaradnak, a
   helyük és a kézi színük nem változik, csak az új dobozok kapnak helyet.
6. **Biztonság és korlátok**: csomópontszám-korlát (a `generatedLimit = 600` mintájára); `click … callback` tiltása,
   csak `http(s)` és relatív link, `javascript:` nem; a `style` értékeinél csak engedélyezett CSS-tulajdonságok;
   a `%%{init}%%` és a `config` figyelmen kívül hagyása.
7. **Tesztek**: `Tests/Editor/mermaid.mjs` és Swift `MermaidTests`; körúttesztek: `.thnode → .mmd → .thnode` egyezzen,
   `.mmd → .thnode → .mmd` jelentésében egyezzen.
8. **Mermaid-renderelő nem kell**: az import natív dobozokat hoz létre. Élő Mermaid-előnézet ellentmondana az
   „SVG önálló, max. teljesítmény” irányelvnek.

## 6. A többi Mermaid diagramtípus

| Típus | Illeszkedés | Megjegyzés |
|---|---|---|
| `flowchart` / `graph` | ✅ fő cél | lásd fent |
| `mindmap` | ✅ jó | fa: dobozok és vonalak, behúzás alapú, könnyen elemezhető |
| `classDiagram` | ✅ jó | a Swift struct importhoz és a struktúra-konténerhez illik (osztály = konténer, tag = doboz) |
| `erDiagram` | ✅ jó | adatmodell-lapokhoz (pl. FlexPont/Adatmodell); a kardinalitásból vonalcímke lesz |
| `pie`, `xychart-beta` | ✅ jó | `chart` dobozra és CSV-re képezhető |
| `stateDiagram` | 🟡 | lényegében flowchart |
| `block-beta` | 🟡 | rácsos elhelyezést ismer, ez áll legközelebb a vászonhoz |
| `sequence`, `gantt`, `timeline`, `gitGraph`, `sankey` | ❌ | idő- vagy sávalapúak; legfeljebb `.mmd` fájldobozként |

## 7. Előnyök és kockázatok

Előnyök:

- **AI-integráció**: a nyelvi modellek jól írnak Mermaidet; beillesztett válaszból azonnal szerkeszthető vászon lesz.
  Fordítva: a Mermaid tömör, a JSON-nál jóval kevesebb tokenes összefoglaló a lapról.
- **Dokumentáció**: a GitHub, GitLab, Notion, Obsidian és Confluence natívan rendereli; a vászon README-be vihető.
- **Behozatal**: meglévő diagramok emelhetők be dokumentációkból.
- **Verziókezelés**: diffelhető, ember által olvasható szöveg.

Kockázatok:

- Az importált lapok elrendezésének minősége az elrendező motoron múlik.
- A Mermaid szintaxisa gyorsan változik (alakzatok, élazonosítók, élenkénti görbe csak 11.x-től; a GitHub verziója késhet).
- Swift export + JS import esetén két implementáció (van rá előzmény: a `chart.js` szerveroldali párja).

## 8. Javasolt sorrend

1. Flowchart export a megtekintőből, meta-sorokkal.
2. Flowchart import beillesztéssel: meta-sorok esetén pontos visszaállítás, nélkülük automatikus elrendezés.
3. `mindmap` import; `classDiagram` és `erDiagram` a struktúra-konténerrel; `pie` a grafikonnal.
4. Opcionálisan `.mmd` fájldoboz kétirányú kötése, a JSON-os doboz-konténer mintájára.

## 9. Döntésre váró kérdések

- Mermaid célverzió: modern 11.x szintaxis (`@{…}`) vagy a régebbi, szélesebb körben kompatibilis?
- Legyenek-e meta-sorok? Zajosabbá teszik a fájlt, de nélkülük nincs pontos körút.
- Dagre vagy saját elrendező?
- Hol legyen az export: csak a megtekintőben, vagy a szerkesztőben is?
