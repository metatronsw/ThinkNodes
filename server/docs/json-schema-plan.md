# JSON Schema megjelenítése és szerkesztése dobozokkal (tanulmány)

Állapot: tanulmány, 2026-12-03 (szűkítve: csak `.json`). Kód nem változott.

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

## Összefoglalás

| Kérdés | Válasz |
| --- | --- |
| Kód → rajz | Megy, kevés munkával: egy új elemző kell, a többi (párosítás, elrendezés, szín, nyilak, szerveroldali rajz) megvan. |
| Oda-vissza | Megy, de nem a fájl teljes újraírásával, hanem célzott módosítással. |
| Konténer nélküli gráf | Megvalósítható második nézetként; a legnagyobb munka, a húzás teljesítményét érinti. |
| Enum | A mai tömb-konténer változtatás nélkül megfelel, mindkét irányban. |
| Validáció | A doboz szövegének második sora, gépelhető rövid jelöléssel; a kötelezőséget a kitöltés mutatja. |

Alapelv: **a dobozban a séma saját szavai állnak** (`string`, `integer`, `email`), nincs átfordítás más nyelvre. Amit a
felhasználó lát, az van a fájlban, ezért a visszaírás egyszerű.

---

## 1. Egy irány: kód → rajz

### Amire épít

A struktúra-konténer (`Public/structure-boxes.js`) forrásformátumai bővíthetők: ha egy formátum `tree(source)`
függvényt ad, a meglévő kód abból dobozokat készít. A faelem mezői: név, szöveg, jel a név előtt (`note`), gyermekek,
tömb / objektum (`list`), hivatkozások (`refs` → kezelt nyíl). Megvan továbbá: típusszín, „csak keret” megjelenés,
összecsukás, 600 dobozos határ, a hibás forrás kezelése.

### Leképezés

| Séma | Doboz |
| --- | --- |
| objektum (`properties`) | konténer `{}`; neve a kulcs vagy a `title` |
| tulajdonság | doboz: név = kulcs, szöveg = `type` (`string`, `integer`, `number`, `boolean`), a típus színével |
| nincs a `required`-ben | `string?`, a doboz csak keret |
| `type: ["string", "null"]` | `string \| null` |
| tömb, egyszerű elemmel | `[string]` egy dobozban |
| tömb, objektum elemmel | konténer `[]`, benne az elem konténere |
| `enum` | tömb-konténer az értékekkel (4. fejezet) |
| `const` / `default` | `= "x"` / `integer = 18` |
| `$ref` | doboz a hivatkozott név szövegével + nyíl a `$defs` megfelelő konténeréhez |
| `$defs` | a gyökérben egymás melletti konténerek |
| `oneOf` / `anyOf` / `allOf` | konténer a változatokkal; a kulcsszó a név előtti jel |
| `description`, `title` | buboréksúgó |
| nem ábrázolt kulcsok | `+3` a név előtt: látszik, hogy a rajz nem teljes |

### Mi kell a fejlesztéshez

1. **Elemző** (`schemaTree`) új modulban (`Public/schema-boxes.js`), kb. 250–350 sor, DOM nélkül, Node-ból tesztelhető.
2. **Felismerés.** A séma is `.json`, a kiterjesztés nem dönt. Sémának számít, ha a gyökérben van `$schema`, vagy a fájl
   neve `*.schema.json`. Ilyenkor a fájl dobozán két menüpont: „Doboz-konténer” (nyers JSON, mint ma) és
   „Séma-konténer”. A választás a konténeren tárolódik (`structure.kind`).
3. **Modell.** A `structure.kind` mezőt a szerver modelljébe is fel kell venni (`StructureSettings`), különben mentéskor
   elveszik. Más szerveroldali változás nincs.
4. **Típusszínek.** A séma típusnevei a `structure-types.json`-ba (`string`, `integer`, `number`, `boolean`).
5. **Hivatkozások.** Csak fájlon belüli `$ref`; a rekurzió nem gond (nyíl, nem beágyazás). Külső hivatkozás nem töltődik
   le, jelölt doboz lesz.
6. **Változatok.** Olvasás: draft-07 és 2020-12 (`definitions` / `$defs`, `items` / `prefixItems`).
7. **Méret.** 200 elem fölött a `$defs` konténerei összecsukva jönnek létre.
8. **Tesztek.** `Tests/Editor/schema-boxes.mjs`, minta-sémákkal.

Kockázat: alacsony; új rajzolási képesség nem kell.

---

## 2. Oda-vissza

### A gond

A sima JSON-nál a dobozok a teljes adatot hordozzák, a fájl belőlük újraírható. A sémánál csak egy nézetet mutatnak:
a `description`, `examples`, `$comment`, `if / then / else` nem látszik, így az újraírás törölné őket. Ráadásul egy doboz
több helyet érint (a `?` a szülő `required` listáját módosítja).

### A megoldás: célzott módosítás

Minden doboz a séma egy helyére mutat (JSON Pointer, pl. `/properties/age`). Visszaíráskor:

1. a forrásból újra előáll a fa, és a meglévő párosító a dobozokhoz rendeli;
2. ahol a doboz neve / szövege eltér a generálttól, abból művelet lesz; pár nélküli doboz = új elem, pár nélküli faelem
   = törlés;
3. a műveletek a beolvasott dokumentumon futnak, minden más kulcs érintetlen; a kiírás a forrás behúzásával.

| Változás a vásznon | Művelet a sémán |
| --- | --- |
| név átírása | kulcs átnevezése (a helye marad) + a `required` listában |
| típus átírása | `type` cseréje |
| `?` be / ki | ki / be a szülő `required` listájából |
| szabálysor átírása | a megfelelő kulcsok frissítése; a kitörölt szabály kulcsa törlődik |
| új doboz | új tulajdonság a végén (alapból `string?`) |
| doboz törlése / kihúzása | tulajdonság törlése; hivatkozott `$defs`-elemnél tiltás |
| áthúzás másik konténerbe | áthelyezés, a részséma változatlanul megy át |
| enum-érték doboz | az `enum` tömb módosítása |
| szöveg = egy `$defs`-elem neve | `$ref` beállítása |

Csak a kódszerkesztőben módosítható: `if / then / else`, `not`, `dependentSchemas`, `$id`.

### Feltételek és kockázatok

- **A jelölés kölcsönösen egyértelmű**: amit a generálás kiír, az elemző ugyanarra olvassa vissza (teszt: séma → doboz →
  séma változatlan).
- **Hibás bevitel** (`strng`, `0.150`): nincs visszaírás, a hiba az „Újragenerálás” gombon; a doboz szövege megmarad.
- **Típusváltás**: a nem illő szabályok (pl. `minimum` szövegnél) ne törlődjenek csendben; hibásnak jelölve maradjanak,
  amíg a felhasználó nem dönt.
- **Ütközés**: a mai szabály marad (a forrás nyer; ujjlenyomat a ping-pong ellen).
- Nagyság: közepes (jelölés-elemző kb. 200 sor, műveletek kb. 250 sor); szerveroldali változás nincs.

---

## 3. Elméleti kísérlet: konténer nélküli gráf

Csak dobozok és nyilak; a szülő–gyermek kapcsolatot nyíl mutatja.

**A) Fa** – minden tulajdonság külön doboz:

```
                    name
              ┌──► [ string · 1..    ]
              │     age
   User       ├──► [ integer · 0..150 ]
 [ object ]───┤     email
              ├┄┄► [ string? · email  ]
              │     role
              ├┄┄► [ admin | user | guest ]   ← enum: konténer marad
              │     tags
              └┄┄► [ [string]?        ]
```

**B) Osztálydoboz** – objektumonként egy doboz, a tulajdonságok szövegsorok, nyíl csak objektumok között:

```
┌──────────────────────┐   address   ┌──────────────────┐
│ User                 ├───────────► │ Address          │
│ name: string  1..    │             │ city: string     │
│ age: integer  0..150 │             └──────────────────┘
│ email: string?       │
└──────────────────────┘
```

| Szempont | Konténer (ma) | A) fa | B) osztálydoboz |
| --- | --- | --- | --- |
| Elemszám N tulajdonságnál | N doboz | N doboz + N vonal | kevés |
| Típusszín tulajdonságonként | igen | igen | nem |
| Szerkeszthetőség | jó | jó, a nyíl is adat | gyenge (sor = tulajdonság) |
| Közös típusok, rekurzió | nyilak a konténerek fölött | természetes | természetes |
| Helyigény | kicsi | nagy | kicsi |

**Javaslat: A)**, mert a doboz ugyanaz, mint a konténerben; a két nézet között váltani lehet, csak a szülő jelölése
(beágyazás vagy nyíl) és az elrendező más.

### Amit meg kell oldani

1. **Hovatartozás.** Ma a tag az, ami a konténer leszármazottja. Konténer nélkül: *szerkezeti él* (a vonalon új jelző; tag
   az, ami a gyökérből ilyen éleken elérhető). Olcsóbb kerülőút a láthatatlan keret, de az valójában konténer marad.
2. **A nyíl mint adat.** Nyíl húzása objektumból szabad dobozba = új tulajdonság; törlése = a tulajdonság törlése;
   átkötése = áthelyezés; nyíl `$defs`-elemre = `$ref`.
3. **A nyíl megjelenése:** folytonos = kötelező, szaggatott = elhagyható, pontozott = hivatkozás. Ez következmény; az
   igazság a szövegben lévő `?`.
4. **Elrendező.** Balról jobbra növő fa (kb. 150–200 sor, könyvtár nélkül); a `$ref` nyilak nem részei a fának.
   Vonalkerülő útvonaltervezés nincs: a hivatkozások dobozon mehetnek át.
5. **Kézi helyek.** A felhasználó húzni fog: elrendezés csak létrehozáskor és gombra; szinkronkor a meglévő dobozok
   helye marad.
6. **Húzás.** A szülő a részfájával mozogjon (a konténer közös eltolásos technikájával). Kétszer annyi elem: a húzás
   indulását mérni kell (`chrome-dragdelay.mjs`), megvalósítás előtt PERF.md.

Tanulság: a gráf nem leváltja a konténert, hanem ugyanannak a modellnek másik megjelenítője. Ott erős, ahol sok a közös
típus és a hivatkozás; mélyen beágyazott, hivatkozás nélküli sémánál a konténer tömörebb.

---

## 4. Enum

Az `enum` értéklistája pontosan az, amit a tömb-konténer ma mutat: rács, értékenként egy doboz, típusszínnel.

| Eset | Ábrázolás |
| --- | --- |
| egyszerű enum | tömb-konténer, jel a név előtt: `enum` |
| vegyes típus (`[1, "auto", null]`) | értékenként saját szín; a `null` csak keret (megvan) |
| címkézett enum (`oneOf` + `const` + `title`) | az értékdoboz neve a `title`, szövege a `const` |
| közös enum (`$defs`) | egy konténer, a hivatkozóktól nyíl |
| nagy enum | összecsukva; az összegzés: „▸ admin \| user \| guest”, hosszúnál „▸ 249 érték” |
| `const` | nem konténer: `= "x"` a tulajdonság dobozában |

**Oda-vissza:** doboz hozzáadása / törlése / átírása = az `enum` tömb módosítása; a sorrend és a párosítás a mai. Új
ellenőrzés: ismétlődő érték és üres enum hibajelzés.

**Megkülönböztetés a tömbtől:** az `enum` jel, és javaslatként eltérő konténer-kitöltés (értékkészlet, nem szerkezet).

**Gráf nézetben** maradjon konténer, a gráf egy leveleként: az értékek halmazt alkotnak, értékenként egy nyíl csak zaj
lenne. Tömör alakja az összecsukott állapot, külön „egydobozos” változat nem kell.

---

## 5. Validációs szabályok jelzése

Szempontok: visszaolvasható (gépelhető), a doboz saját tartalma (egy réteg), modellváltozás nélkül, a leggyakoribb
szabály ránézésre látsszon.

### Csatornák

| Csatorna | Mire | Visszaírható | Költség |
| --- | --- | --- | --- |
| szöveg 1. sora | típus (`string?`, `[integer]`) | igen | nincs |
| szöveg 2. sora | **szabálysor** | igen | nincs |
| kitöltés színe | típus | következmény | nincs |
| kitöltött / csak keret | **kötelező / elhagyható** | következmény (`?`) | nincs |
| jel a név előtt (≤ 24 karakter) | fajta és jelzők: `enum`, `oneOf`, `+3`, `deprecated` | nem | nincs |
| alak | `oneOf` / `anyOf` elágazás: rombusz | nem | nincs |
| buboréksúgó | `description`, `examples` | – | kicsi |
| külön szabálydoboz pontozott vonallal | több tulajdonságot érintő szabály | nem | közepes, sok elem |
| új jelvény-mező a dobozon | szabályonként egy címke | panelről | nagy (szerkesztő + szerver rajza) |

**Javaslat:** az első négy sor. Jelvény-mező csak akkor, ha a szöveges sor kevésnek bizonyul.

### Szabálysor

A típus adja a jelentést: a tartomány szövegnél hossz, számnál érték, tömbnél elemszám, objektumnál tulajdonságszám.

| Séma | Jelölés |
| --- | --- |
| `minimum: 0, maximum: 150` | `0..150` |
| `minimum: 0` / `maximum: 150` | `0..` / `..150` |
| `exclusiveMinimum: 0` / `exclusiveMaximum: 150` | `>0` / `<150` |
| `multipleOf: 5` | `*5` |
| `minLength: 2, maxLength: 64` | `2..64` |
| `pattern` | `/^[a-z]+$/` |
| `format: email` | `email` (csupasz szó = formátum) |
| `minItems`, `maxItems` | `1..10` |
| `uniqueItems` | `unique` |
| `additionalProperties: false` | `closed` (a konténer saját szövegében) |

Több szabály vesszővel: `2..64, /^\S+$/, email`. A sor kód-formázású, így elválik a típustól, és az elemzőnek
egyértelmű határ.

A mintapélda:

| Név | Szöveg | Megjelenés |
| --- | --- | --- |
| name | `string` ⏎ `1..` | kitöltött |
| age | `integer` ⏎ `0..150` | kitöltött |
| email | `string?` ⏎ `email` | csak keret |
| role | enum-konténer | jel: `enum` |
| tags | `[string]?` | csak keret |

### Kötelező / elhagyható

**Kitöltött = kötelező, csak keret = elhagyható**, a típus után `?`. A „csak keret” megjelenés megvan (ma a `null`
értéké; sémában nincs érték, a csatorna szabad). Gráf nézetben a nyíl (folytonos / szaggatott) ugyanezt mondja.
Elvetett változatok: `*` a név után (a név a kulcs, le kellene választani), UML-számosság (`[0..1]`: harmadik jelölés
ugyanarra).

### Összetett szabályok

`if / then / else`, `dependentRequired`, `not`: első körben csak a `+N` jel és a buboréksúgó; a vásznon nem
szerkeszthetők. Később szabálydoboz.

### Kitekintés: érvényesítés élő adaton

Ha egy sima JSON-konténer és egy séma-konténer össze van kötve, az adat dobozai ellenőrizhetők, a hibás doboz jelet kap
(„age: 200 > 150”). Saját, böngészőben futó érvényesítő kell (kb. 300 sor); a séma megjelenítésétől független lépés.

---

## 6. Lépések

| # | Lépés | Nagyság | Függ |
| --- | --- | --- | --- |
| 1 | Séma → konténer, csak olvasás (enum, szabálysor, kitöltött / keret) | kicsi–közepes | – |
| 2 | Oda-vissza a konténerben | közepes | 1 |
| 3 | Gráf nézet (A alak), csak olvasás: elrendező, szerkezeti él, részfa húzása | nagy | 1 |
| 4 | Gráf oda-vissza: a nyíl mint adat | közepes | 2, 3 |
| 5 | Érvényesítés élő adaton | közepes | 1 |

Az 1–2. lépés önmagában teljes értékű. Az osztálydoboz (B alak) nem szerepel: csak akkor érdemes, ha a nagy sémák
áttekinthetősége a gyakorlatban gondot okoz.

## 7. Eldöntve

- 2026-12-03: a `?` a típus után csak a `required` hiányát jelenti (`string?`); a `null` külön jelölés (`| null`).

## 8. Eldöntendő

* Felismerés: két menüpont (javaslat), vagy a `$schema` kulcs automatikusan séma-nézetet ad?
* Kötelező / elhagyható: kitöltött / csak keret (javaslat)?
* Szabálysor jelölése: `0..150` (javaslat), vagy kulcsszavas (`min 0 max 150`)?
* Gráf: szerkezeti él (javaslat, modellváltozás) vagy láthatatlan keret?
* Gráf: a kézi helyek megmaradjanak szinkronkor (javaslat: igen)?
