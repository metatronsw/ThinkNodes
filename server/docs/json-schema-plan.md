# JSON Schema megjelenítése és szerkesztése dobozokkal

Állapot (2026-12-08, `json` ág): a séma-nézet kész (2026-12-07), a **váz kétirányú szerkesztése** és a **tulajdonságok
közti szabályok nyilai** elkészültek. Kód: `Public/schema-boxes.js`; teszt: `Tests/Editor/schema-boxes.mjs`.

Mintapélda:

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "properties": {
    "name":  { "type": "string", "minLength": 1 },
    "age":   { "type": "integer", "minimum": 0, "maximum": 150 },
    "email": { "type": "string", "format": "email" },
    "role":  { "enum": ["admin", "user", "guest"] },
    "tags":  { "type": "array", "items": { "type": "string" } }
  },
  "required": ["name", "age"]
}
```

Alapelv: **a dobozban a séma saját szavai állnak** (`string`, `integer`, `email`), nincs átfordítás más nyelvre.

## 1. Mi kétirányú, mi csak olvasható

| Kétirányú (a séma „váza”) | Csak olvasható (a kódszerkesztőben módosítható) |
| --- | --- |
| tulajdonság neve | a szabálysor (`0..150`, `email`, `/minta/` …) |
| típus (`string`, `[integer]`, `string \| null`, `$defs`-név = `$ref`) | `closed` (`additionalProperties: false`) |
| `?` (kötelező / elhagyható) – levélen | konténer (objektum, enum) kötelezősége |
| `= alapérték`, `= konstans` | a `$defs` elemeinek neve és léte |
| új és törölt tulajdonság | a változatok (`oneOf` …) száma és neve |
| áthelyezés másik objektumba (a `$defs` elemébe is) | tulajdonságok közti szabályok (nyilak) |
| enum-értékek (új, törölt, átírt) | külső `$ref`, `prefixItems` típusa |
| levélből objektum (gyermeket kap), új objektum, új enum | |

A csak olvasható rész a doboz belsejében (pl. a `$defs` elemének tulajdonságai, egy változat típusa) ugyanúgy
szerkeszthető, mint bárhol; csak a felsorolt tulajdonságuk rögzített.

## 2. Leképezés

| Séma | Doboz |
| --- | --- |
| objektum (`properties`) | konténer `{}`; elhagyhatónál `?` a név előtti jelben |
| tulajdonság | doboz: név = kulcs, szöveg = típus, a típus színével |
| nincs a `required`-ben | `string?`, a doboz csak keret (papírszín) |
| `type: ["string", "null"]` | `string \| null` |
| tömb egyszerű elemmel / objektum elemmel | `[string]` egy dobozban / konténer `[]`, benne az elem |
| `enum` | tömb-konténer az értékekkel, jel: `enum` |
| `const` / `default` | `= "x"` / `integer = 18` |
| `$ref` (fájlon belüli) | doboz a névvel + pontozott nyíl a `$defs` konténeréhez |
| `$defs` / `definitions` | a gyökérben, a tulajdonságok után |
| `oneOf` / `anyOf` / `allOf` | konténer a változatokkal (objektumon a tulajdonságok mellett, külön konténerben) |
| szabályok | a szöveg 2. sora kódként; csak a típusra érvényesek |
| tulajdonságok közti szabály | szaggatott, feliratos nyíl (4. fejezet) |
| nem ábrázolt és hatástalan kulcsok | `+N` jel |
| üres séma, `{"type": "object"}` | üres konténer (bővíthető) |

## 3. Visszaírás: célzott módosítás

A sima JSON-konténer a dobozokból újraírja a fájlt. Sémánál ez adatot vesztene (a `description`, a szabályok, az `x-…`
kulcsok nem látszanak), ezért:

1. a forrásból újra előáll a fa, és a dobozokhoz párosodik;
2. csak ahol a doboz eltér a generálttól, abból lesz művelet a beolvasott dokumentumon; minden más kulcs érintetlen;
3. a kiírás a forrás behúzásával, a számok a forrásbeli alakjukkal (`1.0`, `1e3`).

### Megbízhatóság

- **Változás nélkül a fájl betűre ugyanaz marad** (nincs újraformázás, nincs írás).
- **Nincs részleges írás:** ha bármelyik doboz nem írható vissza (ismeretlen típus, átírt szabálysor, törölt `$defs`),
  semmi sem íródik; a hiba a konténer „Újragenerálás” gombján látszik, a doboz megnevezésével.
- **Önellenőrzés minden írás előtt:** a visszaírandó szövegből újra lefut az összevetés a dobozokkal; csak akkor íródik
  ki, ha az már nem kér módosítást. Így hibás művelet nem indíthat oda-vissza írást.
- **A típus csak akkor szerkeszthető, ha a kiírt alak visszaolvasva ugyanazt adja** (különben a doboz típusa zárolt: pl.
  külső hivatkozás, furcsa nevű `$defs`).
- **Összetevőnkénti összevetés:** a típus, a `?`, az alapérték külön változik; ami nem változott, ahhoz nem nyúl.
- **Tesztek:** rögzített esetek + véletlen próba (véletlen séma, véletlen szerkesztések; öt maggal 5 × 3000 körön át):
  csak kezelt hiba keletkezhet, hiba után a fájl változatlan, siker után a fájl érvényes és stabil, átnevezés nem veszít
  kulcsot.

### Párosítás (melyik doboz melyik tulajdonság)

Sorrendben: név szerint → a generálás kulcsa szerint (név nélküli: „mező 1”, ismétlődő: „név (2)”) → átnevezés (azonos
típussor, illetve konténernél hasonló tartalom) → áthelyezés (máshonnan eltűnt, azonos nevű és kinézetű tulajdonság: a
részsémáját a nem ábrázolt kulcsokkal viszi) → különben új tulajdonság, illetve törlés.

### Típusváltás

- A típushoz nem illő szabály a fájlban marad, de nem látszik (hatástalan; a `+N` jel számolja).
- `string` → `[string]`: a leíró kulcsok (`description`, `title` …) a tulajdonságon maradnak, a többi az elemre kerül;
  visszafelé az elem kulcsai jönnek fel, a csak tömbön értelmes kulcsok (`minItems` …) törlődnek.
- Konstansról típusra váltva az alapérték is a doboz szövegéből jön.

### Ismert korlátok

- (Megoldva 2026-12-10: a visszaírás formátumtartó. Ami nem változott, a forrás betűivel marad – egysoros alak, saját
  behúzás, igazító szóközök, `\u`-írásmód –, csak az érintett sorok íródnak újra, a forrásbeli stílusban.)
- Egész szám alakú kulcsok (`"2"`, `"10"`) a böngészőben előre rendeződnek (a sima JSON-konténernél is).
- Egy szinkronon belül átnevezett **és** áttípusozott doboz törlésnek + új tulajdonságnak számít (a rejtett kulcsai
  elvesznek); külön lépésben mindkettő megőrzi őket.
- A gyökér `closed` jele nem látszik (a gyökérkonténer szövege a felhasználóé).
- (Megoldva 2026-12-10: a csak a szabálysorában átírt vagy kiürített doboz a következő szinkronkor a forrásból
  helyreáll, írás nélkül.)

## 4. Validáció: egyirányú jelzés (kód → rajz)

### Ami elkészült

| Jelzés | Mit mutat |
| --- | --- |
| szabálysor a típus alatt, kódként | `0..150`, `>0`, `*5`, `2..64`, `/minta/`, `email`, `unique`; csak a típusra érvényes szabály |
| kitöltött / csak keret | kötelező / elhagyható |
| `+N` jel | ennyi kulcs nincs ábrázolva (vagy a típuson hatástalan) |
| **szaggatott, feliratos nyíl** | összefüggés két tulajdonság között |
| objektumszabályok a konténer szövegében, kódként (2026-12-10) | `closed`, `1..5 props` (`minProperties` / `maxProperties`), `names: /minta/` (`propertyNames`), `/minta/: típus` (`patternProperties`) |
| buboréksúgó (`hint`, 2026-12-10) | a tulajdonság címe, leírása és példái (`title`, `description`, `examples`); a vásznon nem foglal helyet |

A nyíl a feltétel tulajdonságától az érintetthez mutat; a felirat a szabály:

| Séma | Nyíl és felirat |
| --- | --- |
| `dependentRequired: {card: [billing]}` | card → billing: `requires` |
| `dependentSchemas` / `dependencies` (séma) | vat → country: `if set → required`; vat → zip: `if set → 4..` |
| `if: {country: {const: "US"}}`, `then: {required: [state]}` | country → state: `if = "US" → required` |
| `then: {properties: {zip: {pattern}}}` | country → zip: `if = "US" → /^[0-9]{5}$/` |
| `else: {…}` | `if not = "US" → …` |
| `allOf: [{if, then}, …]` | ugyanígy, tagonként; a csak feltételt hordozó tag nem lesz külön doboz |

Ugyanarra a párra több szabály egy nyílon, pontosvesszővel. A nyíl kezelt vonal: a forrásból következik, átnevezéskor
követi a dobozokat, a szabály törlésekor eltűnik.

### További ötletek (nincs megvalósítva)

1. **Mértékegység a tartomány után**, hogy a szám és a hossz ne legyen összetéveszthető: `2..64 kar`, `1..10 elem`.
2. **Szabálydoboz** a több tulajdonságot érintő feltételhez: kis rombusz a feltétellel (`country = "US"`), belőle nyilak
   az érintettekhez. Több elem, de három vagy több tulajdonságnál olvashatóbb, mint a páronkénti nyíl.
3. **A feltételben szereplő doboz jelölése** (jel a név előtt: `if`), hogy nyíl nélkül, összecsukva is látsszon.
4. (Kész 2026-12-10: objektumszintű szabályok a konténer szövegében; a mintás kulcsok nem külön dobozok, hanem a
   szabálysor részei.)
5. (Kész 2026-12-10: leírás buboréksúgóban.)
6. **Színes vonal fajtánként** (hivatkozás, `requires`, `if`), ha a téma palettája engedi.
7. **Érvényesítés élő adaton:** ha egy sima JSON-konténer és egy séma-konténer össze van kötve, az adat dobozai
   ellenőrizhetők, a hibás doboz jelet kap („age: 200 > 150”). Saját, böngészőben futó érvényesítő kell (kb. 300 sor).
8. **A szabálysor visszaírása** (a 3. fejezet technikájával): külön sorelemző; a váz szerkesztését nem érinti.

## 5. Enum

Tömb-konténer, értékenként egy doboz; mindkét irányban működik.

| Eset | Viselkedés |
| --- | --- |
| új / törölt / átírt érték doboz | az `enum` tömb módosul; a nem érintett értékek forrásbeli alakja marad |
| idézőjel nélkül beírt szöveg | szöveg (`admin` = `"admin"`); szám, `true`, `null` a saját típusa |
| ismétlődő érték, üres enum | hiba, nincs írás |
| új tömb-konténer értékekkel | új enum tulajdonság |
| `const` | nem konténer: `= "x"` a tulajdonság dobozában |

## 6. Elméleti kísérlet: konténer nélküli gráf (nincs megvalósítva)

Csak dobozok és nyilak; a szülő–gyermek kapcsolatot nyíl mutatja.

```
                    name
              ┌──► [ string · 1..    ]
   User       ├──► [ integer · 0..150 ]
 [ object ]───┤     email
              ├┄┄► [ string? · email  ]
              ├┄┄► [ admin | user | guest ]   ← enum: konténer marad
              └┄┄► [ [string]?        ]
```

| Szempont | Konténer (ma) | Fa (minden tulajdonság doboz) | Osztálydoboz (tulajdonság = szövegsor) |
| --- | --- | --- | --- |
| Elemszám N tulajdonságnál | N doboz | N doboz + N vonal | kevés |
| Típusszín tulajdonságonként | igen | igen | nem |
| Szerkeszthetőség | jó | jó, a nyíl is adat | gyenge |
| Helyigény | kicsi | nagy | kicsi |

Javaslat: a fa, második nézetként ugyanarra a modellre. Megoldandó: a hovatartozás konténer nélkül (szerkezeti él a
vonalon – modellváltozás), fa-elrendező, a kézi helyek megtartása, a részfa húzása (PERF.md, a húzás indulásának mérése).
A visszaírás technikája (3. fejezet) változatlanul használható: csak a szülő jelölése más.

## 7. Eldöntve

- 2026-12-03: a `?` a típus után csak a `required` hiányát jelenti; a `null` külön jelölés (`| null`).
- 2026-12-08: JTD elvetve. A validáció csak olvasható; a váz kétirányú.

## 8. Eldöntendő

* A szabálysorban legyen-e mértékegység (`2..64 kar`), vagy marad a típusból adódó jelentés?
* A nyilak felirata angol kulcsszavakkal (`requires`, `if … → required`) jó-e, vagy magyarul?
* Konténer (objektum, enum) kötelezősége szerkeszthető legyen-e, és hol (a név előtti jel ma nem szerkeszthető)?
* A gyökér `closed` jele hol látsszon?
* Kell-e a szabálydoboz (4. fejezet 2. ötlet) a sok tulajdonságot érintő feltételekhez?

## Érvényesítés élő adaton (kész 2026-12-10)

Az adat-konténer forrásának gyökerében álló `"$schema": "fájlnév"` a lap egy sémafájljára mutat. A szerkesztő a saját,
böngészőben futó érvényesítőjével (`Public/schema-validate.js`) ellenőrzi az adatot; ami nem felel meg, az a dobozán
szaggatott piros keretet kap, az ok a buboréksúgóban áll (hiányzó kötelező tulajdonság: az objektum konténerén). Csak
nézet: a lapba nem íródik be, a szerveres képen és a `read_sheet` válaszában nem látszik. Nem ellenőrzött: `format`,
más fájlra mutató `$ref`, `unevaluatedProperties`. Próba: `node Tests/Editor/schema-boxes.mjs`,
`node Tests/Perf/chrome-schema-validate.mjs`.
