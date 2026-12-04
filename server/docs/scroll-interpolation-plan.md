# Távoli görgetés simítása (lineáris interpoláció) – terv (2026-12-04)

**Állapot (2026-12-04): megvalósítva** – 1. és 2. fázis; a görgetés üteme a mozgás központi üteme (`rate`, alapból 100 ms), a fájlgörgetésé (eddig 50 ms) és az élő oldal jelzéséé (eddig 200 ms) is.

## Cél

Ha valaki egy dobozt fog (kijelölte) és görgeti, vagy előadás közben az előadó görget, a többi szerkesztőnél a doboz
tartalma ne ugráljon üzenetről üzenetre, hanem folyamatosan, egyenletesen haladjon – úgy, mint a más felhasználó által
húzott doboz (`editor.js glideMotion`, `stepMotions`).

**Válasz a kérdésre: igen, megoldható**, a dobozmozgatás meglévő simításának mintájára. Az ára egy ütemnyi késés: a
fogadó az előző és a legutóbbi helyzet között halad, ezért a mozgás egy üzenetközzel (50–100 ms) a forrás mögött jár.

## Mostani állapot

| Tartalom | Üzenet | Ütem a küldőnél | Fogadó |
|---|---|---|---|
| Szövegfájl, CSV, táblázat, passzív .web kép (`.node-note`, `.web-plain`, táblázatszerkesztő) | `{scroll, node, x, y}` | legfeljebb 50 ms-onként (`collaboration.js scroll`) | `receiveScroll`: azonnal beállítja a `scrollLeft` / `scrollTop` értéket |
| Élő .web oldal (fogó vagy előadó) | `{webNav, path, scroll, at}` | a híd 200 ms-onként (`web-bridge.js tellNav`) | `applyWebNav` → `goto`: a híd `scrollTo(..., "instant")`, majd elemhez igazítás |

Az élő oldal 200 ms-os ütemén a fogadónál a görgetés láthatóan lépcsős; az 50 ms-os fájlgörgetés kevésbé, de gyors
görgetésnél ott is ugrál (és az üzenetek hálózati egyenetlensége is látszik).

## Megoldás

### 1. Közös simító a fogadónál (fájl, CSV, táblázat, passzív .web)

- `receiveScroll` nem állítja be azonnal a helyet: célként jegyzi (`scrollGlides`: doboz → {from, to, start, duration,
  last}), a `from` a most látott hely (`scrollLeft`, `scrollTop` – CSV-nél az olvasói térben, `csvToReader` után).
- Az időtartam a két utolsó üzenet távolsága, mint a dobozmozgásnál: hosszú szünet után (vagy az első üzenetnél) egy
  ütem (50 ms); felső korlát kétszeres ütem, hogy elakadó hálózatnál se lassuljon le nagyon.
- Képkocka-ciklus (`requestAnimationFrame`) **csak úton lévő görgetés alatt fut** (PERF.md 1. szabály), és a célba
  éréskor leáll. Képkockánként csak `scrollLeft` / `scrollTop` írás: natív görgetés, nem rétegez újra (PERF.md 10.).
- Közös ciklus a dobozmozgással nem kell, de ugyanaz a minta; egy ciklus az összes úton lévő dobozra.
- Azonnali ugrás (simítás nélkül): rejtett lap (`document.hidden`), `tnPerf.scrollLerp: false`, nagyon nagy távolság
  (pl. egy képernyőnél több egyetlen üzenetben – ugrás jellegű görgetés, pl. sávra kattintás), a fogás vége (a mentett
  `node.scroll` megérkezése, `applyScroll`).
- Megszakítás: ha a fogadó maga kezd görgetni (görgő / sáv) – a doboz úgyis nem az övé, de a futó simítás ne írjon
  felül egy már elkezdett saját mozdulatot; a doboz eltűnése; a fogó elengedése.

### 2. Élő .web oldal: simítás a hídban

- A szerkesztő nem éri el közvetlenül az iframe görgetését (külön dokumentum, `postMessage`), ezért a simítás a hídban
  fut: a `goto` üzenet új mezője `glide: ms` (az időtartam, a szerkesztő számolja az üzenetközökből, mint fent).
- `web-bridge.js`: `goto` + `glide` esetén a jelenlegi `window.scrollX/Y`-ból a célig rAF-ciklussal halad
  (`scrollTo(..., "instant")` képkockánként), a végén az elemhez igazítás (`at`) – az elemhez kötött javítás csak a
  végén, hogy közben ne rángasson.
- Felfüggesztett (fagyasztott, `freeze`) ablakban a hídban nincs rAF: ott marad az azonnali ugrás. (A fogó dobozát a
  fogadó futtatja – `peerLed` –, így ez csak ritka eset.)
- A küldő ütemét a fogó / előadó oldalán 200 ms-ról ~66–100 ms-ra kell venni (`tellNav`, csak `leading` / `anchoring`
  mellett; egyébként maradhat 200), különben a simítás is lassú, nagy lépésekből áll. Az üzenetek száma így
  másodpercenként 10–15 görgetés közben – a szerver számára elhanyagolható.
- Aloldalváltás (`path`) mindig azonnali (nincs mit simítani).

### 3. Ellenőrzés és mérés

- Két Chrome-felhasználóval (`Tests/Perf` mintájára): a fogadó oldalán rAF-ből mintavételezett görgetési hely
  monoton, lépésköze egyenletes (nincs 50/200 ms-os lépcső); a végén pontosan a forrás helyén áll.
- CPU / képkocka: görgetés közben a fogadónál nincs újrarétegezés (`chrome-trace.mjs`), nyugalomban nincs futó rAF.
- Safari fogadóval is (WebDriver).

## Fázisok

1. Fájl / CSV / táblázat / passzív .web simítása a szerkesztőben (`receiveScroll`), kapcsolóval (`tnPerf.scrollLerp`).
2. A híd `glide` mezője és a sűrűbb `tellNav` a fogónál / előadónál.
3. Próbák (Chrome két felhasználóval, Safari fogadóval), mérés, README.

Becslés: 1. fázis kicsi (egy függvény + képkocka-ciklus), 2. fázis közepes (a híd és az üzenet bővítése).
