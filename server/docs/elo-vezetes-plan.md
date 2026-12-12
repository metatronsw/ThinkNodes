# Élő vezetés húzás közben

2026-12-12-én kísérleti ágon készült, kipróbálás után a main ágba került. Kapcsoló: `perfOptions.liveRoute`
(`?tnPerf={"liveRoute":false}` kikapcsolja).

## Cél
Ha csak egy doboz mozog, a hozzá kötött Circuit vonalak teljes útja már húzás közben a végleges legyen, és
elengedéskor ne ugorjon semmi.

## Működés (`editor.js`: `runLiveRoute`, `showLiveRoutes`, `routeRequest`)
- Feltétel: „move” mozdulat, a csoport egyetlen doboz (gyerek nélkül), a közös eltolás (`liftShift`) él, a dobozhoz
  derékszögű / Circuit vonal kötött, nem zárolt, nem foglalt.
- **Megálláskor számol** (1.): minden mozdulat újraindítja a 120 ms-os nyugalmi időzítőt; a háttérszál (layout-worker)
  pontosan azt a kérést kapja, amelyet elengedéskor a `routeWires` küldene (`routeSnapshot(moved)` a doboz eltolt
  helyével). Egyszerre egy kérés fut.
- **Csak a doboz saját vonalai** (3.): a válaszból húzás közben csak ezek útja látszik (`liveRoutes`, a rajzban
  `displayedEdge` felülírja a `via` / `viaAt` / `cuts` mezőt); a társak, az útban lévő vonalak és a **kapuk**
  elengedéskor kerülnek a helyükre.
- **Elengedés**: ha a kérés szövege egyezik az utolsó élő kérésével, a `routeWires` a kész választ alkalmazza
  (számolás nélkül); ha éppen fut, megvárja. A válasz a modellbe ugyanúgy kerül, mint eddig (egy visszavonási lépés).
- **Ragaszkodás az előző oldalhoz** (2., `route-core.js` `previousSides`, `stickCost`): Circuit vonalnál a vég
  előző oldala (az előző töréspontokból, a doboz akkori helyéhez mérve) olcsóbb; a többi oldal kilépése a két doboz
  távolságának ötödével (legalább 40) drágább. Minden vezetésnél érvényes, nem csak húzás közben (`stick: false` a
  kérésben kikapcsolja). Mérés (Node, egy doboz lépésenkénti mozgatása három lapon): oldalváltás 36 → 5, 39 → 7, 44 → 28.
- **Önmérés**: ha a kérés összeállítása > 12 ms, vagy a háttérszál válasza > 250 ms két egymás utáni megállásnál (az
  összeállítás 36 ms fölött azonnal), az élő vezetés arra a lapra kikapcsol, egy üzenettel.

## Mérések (2026-12-12, Chrome, `Tests/Perf/chrome-elo-vezetes.mjs`)
- `test/circuit/oldalkozep`, `test/vizualis/csillag`, `test/vizualis/nagy`: a doboz minden vonala a megállás alatt
  már a végleges, elengedés után azonnal kész; húzás alatt a leghosszabb képkocka 18–31 ms.
- Húzás indulása (`chrome-dragdelay.mjs`, nagy lap): 30 ms élő vezetéssel, 29 ms nélküle.

## Nyitott
- Lásd `TODO.md` „Élő vezetés húzás közben”.
