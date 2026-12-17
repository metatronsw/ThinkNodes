# Gyors eszközök – elrendezési javaslat a többi típusra (2026-12-06)

Döntés (2026-12-06): javaslat készül, utána megbeszéljük; addig a `Public/quick-tools.json` nem változik.

**Azóta (2026-12-17, megvalósítva):** a Tulajdonságok gomb minden objektumnál a legalsó sor első gombja; a színválasztó a
sora elején áll; az első sor: szerkesztés, megjegyzés, név, fájlnév mutatása. A link, a címkék, a publikus jog, a
link másolása, a Log létrehozása, a letöltés, a betűszín és a keret vastagsága a Tulajdonságok panelre került (`Public/properties-panel.js`).
A lenti táblázatok a korábbi javaslatot őrzik, az érvényes elrendezés a `Public/quick-tools.json`.

## Mi van most

A `quick-tools.json` `layouts` része csak három típusnak ad saját elrendezést: a doboznak (`box`), a .web doboznak (`web`),
a vonalnak (`edge`) és a csoportos kijelölésnek (`batch`). Minden más típus a `"*"` bejegyzést kapja:

- elöl: `edit-name`, `edit-comment`;
- közben: a tulajdonságpanel csoportjai, csoportonként egy sor (automatikus, a panel sorrendjében);
- hátul: `edit-cells`, `new-chart`, `new-structure`, majd `copy-link`, `tags`, `log-link`, `link-public`, `file-public`, `delete`;
- a túloldalon: `ping`.

Az automatikus sorok gondjai:

- A sorok száma és sorrendje a panel felépítésétől függ: a kép, a szövegfájl és a táblázat más-más helyen kínálja ugyanazt (pl. a betűméret, a keret).
- Több gombnak nincs azonosítója (`tool(...)`), ezért a leíróból nem nevezhető meg és nem tehető át. Ilyenek:
  - kép: „Eredeti arány”, „Eredeti méret”, keret ki / be;
  - szövegfájl: „Tartalom a dobozhoz illesztése” (`fitContentButton`), a fájl sorkizárása, „Szerkesztés a dobozon”;
  - grafikon: a forrás választója;
  - csomópont: a címke mezője.
- A ritkán használt gombok (pl. a CSV letöltése) ugyanolyan súllyal állnak, mint a gyakoriak.

## Alapelvek a javaslathoz

1. **Az első sor a tartalomé:** név, megjegyzés, és amit a típus a leggyakrabban kér (szerkesztés, lejátszás, típusváltás).
2. **A második sor a megjelenésé:** méret / illesztés, betű, szín, keret.
3. **Az utolsó sor mindenhol ugyanaz:** `copy-link`, `tags`, `log-link`, publikus jog, `delete`. Így a Törlés mindig ugyanott van.
4. **A túloldalon csak a `ping`** marad, mint most.
5. Legfeljebb négy sor, soronként legfeljebb 7–8 gomb. Ami több, az lenyíló csoportba kerül.

## Javasolt elrendezések

Az új gombazonosítókat *dőlt* betű jelöli. Ezekhez az editor.js-ben `tool(...)` kell.

### Szövegfájl és kódfájl (`text`, `code`)

| sor | gombok |
|---|---|
| 1. tartalom | `edit-name`, `edit-comment`, *`edit-text`* (Szerkesztés a dobozon), *`markdown-view`* (.md: GitHub-nézet / forrás) |
| 2. megjelenés | `font-size`, `uppercase` (kódnál nincs), *`fit-content`*, *`file-justify`* (csak `text`), `text-color`, `fill` |
| 3. | `new-structure` (.json), `copy-link`, `tags`, `log-link`, `file-public`, `delete` |

### Táblázat és CSV (`table`, `csv`)

| sor | gombok |
|---|---|
| 1. tartalom | `edit-name`, `edit-comment`, `edit-cells`, `table-name` (csak `table`), `new-chart` |
| 2. megjelenés | `content-fit`, `font-size`, `text-color`, `fill` |
| 3. | `table-csv` (letöltés CSV-ként), `copy-link`, `tags`, `log-link`, `file-public`, `delete` |

A `table-csv` ritka, ezért az utolsó sor elejére kerül, nem a megjelenés közé.

### Kép (`image`)

| sor | gombok |
|---|---|
| 1. tartalom | `edit-name`, `edit-comment` |
| 2. méret | *`image-ratio`* (Eredeti arány), *`image-size`* (Eredeti méret), `elevation` |
| 3. keret | *`frame`* (ki / be), `frame-width`, `fill` (keret és súgó színe) |
| 4. | `copy-link`, `tags`, `log-link`, `file-public`, `delete` |

A 2. és a 3. sor összevonható egy sorba (6 gomb), ha a négy sor soknak tűnik.

### Hang (`audio`)

| sor | gombok |
|---|---|
| 1. | `edit-name`, `edit-comment`, `fill`, `elevation` |
| 2. | `copy-link`, `tags`, `log-link`, `file-public`, `delete` |

### Dokumentum (`document`: PDF, Office, ZIP …)

Ugyanaz, mint a hangnál. A letöltés a dobozon van, ide nem kell.

### Előnézetes doboz (`preview`: linkelt lap vagy külső cím előnézete)

| sor | gombok |
|---|---|
| 1. link | `edit-name`, `edit-comment`, `link-target`, `link-open`, `link-preview`, `link-remove` |
| 2. keret | *`frame`*, `frame-width`, `fill`, `elevation` |
| 3. | `tags`, `log-link`, `delete` |

### Grafikon (`chart`)

| sor | gombok |
|---|---|
| 1. adatok | `edit-name`, `edit-comment`, `chart-type`, `chart-labels`, `chart-values`, `chart-header`, *`chart-source`* |
| 2. megjelenés | `fill`, `elevation` |
| 3. | `tags`, `log-link`, `delete` |

### Csomópont (`junction`)

| sor | gombok |
|---|---|
| 1. | `edit-name` (címke), `rotation`, `diameter`, `fill` |
| 2. | `tags`, `log-link`, `delete` |

A csomópontnak kevés tulajdonsága van, ezért elég két rövid sor.

## A leíróban így nézne ki (példa: kép)

```json
"image": {
  "rows": [
    ["edit-name", "edit-comment"],
    ["image-ratio", "image-size", "elevation"],
    ["frame", "frame-width", "fill"],
    ["copy-link", "tags", "log-link", "file-public", "delete"]
  ],
  "opposite": [["ping"]]
}
```

A `"*"` bejegyzés tartalékként marad. Az új típus (pl. videó) addig azt kapja, amíg nincs saját elrendezése.

## Teendők, ha elfogadod

1. Azonosító a még névtelen gomboknak:
   - kép: `image-ratio`, `image-size`;
   - keret: `frame`;
   - szövegfájl: `fit-content`, `file-justify`, `edit-text`, `markdown-view`;
   - grafikon: `chart-source`.
2. A `layouts` bővítése a fenti típusokkal. A `text` és a `code`, illetve a `table` és a `csv` ugyanazt a listát kapja: a leíró típusnévvel dolgozik, ezért két bejegyzés kell.
3. A `tools` jegyzék kiegészítése az új azonosítókkal.
4. Próba: a gestures.mjs gyors-eszközös része típusonként megnézi, hogy minden gomb megjelenik-e. A régi panelgombok egyike sem tűnhet el.

## Döntés (2026-12-07)

A javaslat úgy, ahogy le van írva, elfogadva: a kép 2. és 3. sora külön marad, a szövegfájlnál a szín és a háttér a 2. sorban, a `table-csv` az utolsó sorban marad, a csomópontnál nincs címkehely-választó.

## Megbeszélendő (lezárva)

- A kép 2. és 3. sora: külön sor, vagy egy közös?
- Kell-e a szövegfájlnál a háttérszín (`fill`) és a szövegszín az első két sorban, vagy elég lenyíló csoportban?
- A `table-csv` letöltés maradjon a gyors eszközökben, vagy csak a helyi menüben legyen?
- A csomópont címkéje helyben szerkeszthető (`edit-name`). Kell-e mellé a címke helye (fent / lent)?
