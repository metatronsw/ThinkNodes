# Liquid Glass üresjárata (terv, 2026-12-06)

## Helyzet

A `LiquidGlass` lap üresjárata (Chrome 158, 2026-12-06) **41%** CPU, az elvárás 25%:
- aurora-háttér nélkül 21%;
- minden animáció szünetel: 1%.

A fele tehát az aurora (`app.css` `.canvas-aurora > i`: három nagy, elmosott, animált folt, 34–41 s-os ciklus), a többi a téma animációi (futó pötty, lüktetés, kijelölés glow-ja).

Az aurora drága, mert a foltok nagyok (a vászon 74%-a), elmosottak, és fölöttük üvegpanelek vannak (`backdrop-filter`). Minden képkockában a foltok és az összes üvegpanel újrafestődik.

## Cél

Üresjárat 25% alatt a látvány lényegi változása nélkül („animációnál csak a látvány egyezzen”).

## Lehetőségek (olcsótól a drágáig)

1. **Ritkább frissítés:** az aurora lassú (34–41 s egy ciklus), szemmel 10–15 fps is folyamatos.
   - A CSS-animáció helyett `steps()` időzítés: például 600 lépés egy ciklusra, ~15 fps.
   - Vagy JS-ből negyedmásodpercenkénti `transform`-állítás.
   - Várható: az aurora költségének ~¼-e.
2. **Kisebb festett terület:** a foltok egy kicsinyített rétegen (pl. a képernyő ¼ felbontásán) rajzolódnak, és felnagyítva jelennek meg. Elmosott háttérnél ez nem látszik. A réteg `will-change: transform` saját kompozitor-rétegen.
3. **Üvegpanelek leválasztása:** az üvegpanelek (`backdrop-filter`) mögötti tartalom változik minden képkockában, ezért ezek is újrafestődnek. Ha az aurora ritkábban frissül (1.), ez is ritkul. Ha nem elég: az üvegpanel mögé egy kimerevített, elmosott pillanatkép (a panel helyén), az aurora a panel mögött nem mozog.
4. **Előre kiszámolt mozgókép:** az aurora egy rövid, hurkolt videó (WebM/AV1, alacsony felbontás) vagy `<canvas>` képsor. A videódekódolás hardveres és olcsó, de méret- és minőségkérdés. Utolsó lehetőség.
5. **Láthatóság:** ha a lap nincs előtérben, vagy a felhasználó 1 percig nem mozdul, az aurora megáll (a LowPerformance mód mintájára). Ma a rejtett lapon a böngésző már megállítja.

## Lépések

1. Mérés a `bench-idle.js` változataival (már megvannak: `aurora_torol`, `aurora_all`, `csak_smil`), plusz egy új `aurora_steps` (1.) és `aurora_kicsi` (2.). Rövid mérések előre jelzett idővel; mérés előtt szólni.
2. A legjobb arányú (látvány / költség) változat beépítése a témába (`app.css`, a téma beállításai).
3. Safariban is mérni (`perf.py` üresjárat), és szemmel összevetni a régivel (a felhasználó dönt a látványról).
