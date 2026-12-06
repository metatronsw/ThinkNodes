# Struktúra-konténer: dobozméret, 4096-os korlát, egy szinkronizáló kliens (terv, 2026-12-06)

A struktúra-konténer (`Public/structure-boxes.js`) a forrásból (JSON, Swift) dobozokat és vonalakat épít, és kétirányúan szinkronizál. Három nyitott tétel (TODO „Struktúra-konténer”).

## 1. Dobozméret becsült szövegszélességből

**Helyzet:**
- `measure` / `fitLeaf` / `textSize` a `textWidth` becsléssel számol (betűnkénti átlagszélesség, a tördelésre 15% tartalék, `* 1.15`).
- Szélsőséges betűtípusnál (keskeny / széles, más téma) a szöveg kilóghat, vagy sok hely marad.

**Javaslat:**
- A böngészőben a valódi mérő: egy rejtett `<canvas>` `measureText` a téma betűjével. A szerkesztő mérője (`geometry.js`) is ezt használja, ha van.
- A szerveren (Swift, a struktúra a szerveren is épülhet) marad a becslés, a `sansLetter` táblával, ugyanazzal, mint a GitHub-nézet SVG-je.
- A dobozméret a kliensen számolódik, és a dobozokkal mentődik. A szerver nem rendez újra, így a két mérő eltérése nem okoz ugrálást.
- A 15% tartalék a valódi mérőnél 3–5%-ra csökkenhet.
- Lépés: a `textWidth` paraméterként kapja a mérőt; teszt (`Tests/Editor/structure-boxes.mjs`) a becsült és a „valódi” (rögzített táblás) mérővel.

## 2. A konténer 4096 képpontos legnagyobb mérete

**Helyzet:**
- `sizeLimits = {width: [64, 4096], height: [40, 4096]}`.
- Nagy forrásnál (sok mező, mély beágyazás) a tartalom kilóg a konténerből.

**Lehetőségek:**
- (a) Tömörebb elrendezés a korlát közelében: kisebb belső margó és rés, többoszlopos lista. Ezt az elrendezés már tudja, csak a küszöb kell.
- (b) Kisebb betű a mélyebb szinteken (a `leafFontSize` szintenként csökken, alsó határ 10 px).
- (c) A konténer automatikus összecsukása a korlát felett: a legnagyobb gyerek-konténerek összecsukva, kattintásra nyílnak. Az összecsukás (`collapsed`) már létezik.
- (d) A korlát emelése (pl. 8192). A rajzolás (`foreignObject`, rácsminta, árnyék) Safariban 4096 fölött lassú vagy hibás lehet; csak méréssel.

**Javaslat:** (a) + (c). A felhasználó lássa, hogy van még tartalom: az összecsukott konténer jelzi a gyerekei számát.

## 3. Két szerkesztő egyszerre szinkronizál

**Helyzet:**
- Ha a forrást vagy a dobozokat ketten nézik, mindkét kliens lefuttatja a szinkront, és mindkettő ment (azonos eredménnyel).
- Az ujjlenyomat (`structure-boxes.js` ~90. sor) megakadályozza a felesleges szinkront, de két kliens egyszerre is elindulhat.

**Javaslat:**
- Csak az a kliens szinkronizál, amelyik a változást okozta: a forrást (a fájldobozt) szerkesztette, vagy a konténer dobozait mozgatta / írta át.
- A többi kliens a mentett eredményt kapja meg a szokott élő frissítéssel.
- Megvalósítás: a szinkron indítója a helyi szerkesztési esemény, nem a modell változása. A távolról érkezett változás (`collaboration.js` `remote`) nem indít szinkront.
- Teszt: két Chrome (`chrome-*.mjs` mintájára), az egyik szerkeszti a forrást, a másik nyitva; a mentések száma és a revízió.
