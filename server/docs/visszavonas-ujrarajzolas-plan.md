# Elengedés és visszavonás teljes újrarajzolás nélkül (terv, 2026-12-07)

Állapot: kész (2026-12-07). Megvalósítva másképp, mint az alábbi lépések: a valódi okokat a mérés mutatta meg.

## Ami készült (2026-12-07)

1. **A lap nem cserélődik** (`editor.js adoptBoard` → `editor-history.js mergeWorksheet`): a mentés válasza, a távoli
   frissítés és a visszavonás a meglévő lap-, doboz- és vonalobjektumokba írja az új állapotot, csak a változott
   mezőket (`patchEntity`); a dobozok és vonalak listája csak új, törölt elem vagy sorrendváltozás esetén cserélődik.
   Az ok: a `board.value = …` csere minden rajzolót újrafuttatott, amely a lap bármely mezőjét olvassa (háttér, téma),
   a változott doboz új objektuma pedig a dobozlista cseréjével minden konténerben ülő dobozt (`boardNode`).
2. **A vonal nem figyeli a dobozlistát:** a `dataLink` a rajzolás közben a nem reaktív `nodeLookup()`-ot használja a
   `nodeMap.value` helyett (ez minden dobozváltozáskor mind az 1435 vonalat újrarajzolta).
3. **`copy()` a nyers objektumról** (`toRaw`): a reaktív burkon át a lap JSON-másolata kb. kétszer annyi idő volt.
4. A `keepUnchanged` megszűnt; a `watch(board)` a dobozok és vonalak listáját figyeli.

Eredmény (p1000, újrarajzolt elemek / művelet): elengedés 1142 doboz + 1455 vonal → 1 + 1 (a mentés után), visszavonás
2322 + 2870 → 2–3 + 1. Mérések: PERF.md „Elengedés és visszavonás – 2026-12-07”. Egységteszt: `Tests/Editor/history.mjs`
(valódi Vue-reaktivitással). A `historyBase` olcsóbbá tétele és a `replayChanges` másolásai nem kellettek (a
visszavonás 100 ms alatt van).

## Eredeti terv (2026-12-07 reggel)

## A hiba

`test/perf/doboz-1000` lapon (Chrome-profil, nem hiteles mérés, 2026-12-06):

- doboz húzásának elengedésekor mind az 1000 doboz és 1167 vonal újrarajzolódik, kb. 800 ms főszál-munka;
- visszavonáskor kétszer is (2002 doboz, 2260 vonal), kb. 950 ms;
- ennek 30–50%-a a Vue összevetése.

A PERF.md 7. szabálya szerint a változatlan dobozok és vonalak objektumának ugyanannak kell maradnia, hogy a Vue
kihagyhassa őket. Mérés: `node Tests/Perf/chrome-vue.mjs`.

## Ok

1. **Visszavonás (`replay`, editor.js):** `replayChanges(copy(board.value), …)` a teljes lapot JSON-on át másolja,
   majd `board.value = next`. Így minden doboz és vonal új objektum lesz. Utána `historyBase = copy(next)`: ez
   még egy teljes másolat, de nem rajzol.
2. **Elengedés:** a mentési és szinkronizálási ág (`recordChanges` → `copy(board.value)`, illetve a szerver
   visszaigazolása utáni `rebaseWorksheet` / `copy(latest)`) ugyanígy új objektumokat ad. A `keepUnchanged` ezt
   csak néhány helyen állítja vissza (a 1989., 3669. és 5157. sor körül), a `replay`-ben és az 1959. sorban nem.
3. A vonalak a `nodeLookup()`-on és a `sceneEdges`-en át az összes dobozt figyelik. Ha a dobozlista új tömb, akkor a
   változatlan vonal `computed`-ja is újrafut.

## Lépések

1. **`replay`:** `board.value = keepUnchanged(board.value, next)`. A változatlan dobozok és vonalak a régi
   objektumok maradnak. Kockázat: kicsi. A `keepUnchanged` mélyen összevet (`sameValue`), ami 1000 doboznál néhány
   ms.
2. **Közvetlen módosítás másolás helyett:** a `replayChanges` ne a teljes lap másolatán dolgozzon, hanem csak a
   változásokban szereplő azonosítók objektumait cserélje (`entry` → id-lista), a többi tömbelem maradjon.
   Ehhez az editor-history.js-ben kell egy `applyChanges(sheet, entry)` változat, amely új tömböt ad, de a
   változatlan elemeket nem másolja.
3. **`historyBase` olcsóbban:** a teljes `copy` helyett csak a változott elemek másolata kerüljön a bázisba
   (`historyBase` elemenkénti Map, verziószámmal). Ez a gépelés és az elengedés `recordChanges`-ét is gyorsítja.
4. **Elengedés:** a helyi mozgatás eredménye már a reaktív modellben van, a szerver visszaigazolása utáni
   `copy(latest)` (1959. sor) helyett itt is `keepUnchanged` kell. Ellenőrizni, hogy a `rebaseWorksheet` ága mindenhol
   azt kapja-e.
5. **Vonalak függése:** a `wireGeometry` csak a két végpont dobozától függjön (`nodeMap.get` id-ra, nem a teljes
   lista bejárása). A `nestingDirection` már csak szülős végpontoknál nézi a láncot.

## Ellenőrzés

- Egységteszt: `Tests/Editor/history.mjs` – a `replayChanges` után a változatlan elemek azonossága (`===`).
- `chrome-vue.mjs` előtte és utána: a frissített dobozok és vonalak száma elengedéskor 1, illetve a hozzá kötött
  vonalak; visszavonáskor ugyanennyi.
- `chrome-drag.mjs`: az elengedés és a visszavonás ideje a `doboz-1000` lapon (cél: < 100 ms).
- Kétböngészős próba: a visszavonás a másik kliensen is helyes állapotot ad.

## Becslés

Az 1. és a 4. lépés kicsi (fél nap mérésekkel). A 2–3. lépés közepes, mert a visszavonás minden ágát érinti. Az 5.
lépéshez előbb profilmérés kell.
