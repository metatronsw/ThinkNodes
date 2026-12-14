# Kijelölés egyszerűsítése és gyorsítása (2026-12-14) – terv

Cél: maximális teljesítmény sok doboznál és vonalnál is. Egyféle kijelölés-jelzés a rendszerben; a saját és a mások
kijelölése csak a színében tér el. Nincs maszk, nincs izzás (SVG-szűrő), nincs vonalankénti átlátszóság-csoport.

## Miért lassú most (tájékoztató próbák, `test/perf/doboz-1000`, 721 doboz + 829 vonal kijelölve)

- A vonal sávja (`renderEdge` `wire-own-halo`) vonalanként egy átlátszóság-csoport és egy maszk: a böngésző mindkettőhöz
  külön ideiglenes képet rajzol. Chrome, 5 mp pásztázás: GPU ~2500 ms, 81 kihagyott képkocka; maszk nélkül ~770 ms / 0;
  maszk és csoport nélkül ~260 ms; sáv nélkül ~230 ms; kijelölés nélkül ~14 ms. Safari 100%-on: 60 → 38 fps.
- A dobozok kerete (a meglévő keret vastagabb és más színű) olcsó: a fenti számokban nem látszik.
- Mások kijelölése SVG-szűrővel izzik, néhol pulzál: a szűrő a legdrágább rajzművelet, Safariban külön javítás kellett
  hozzá (`refreshPeerGlows`).

## Döntések (a felhasználó kérése, 2026-12-14)

1. A vonal kijelölés-rajza **a vonal és a doboz mögött** van, maszk nélkül.
2. A doboz kijelölése **a dobozon marad**: a meglévő keret vastagsága és színe változik (nincs külön felső réteg).
3. Mások kijelölése **ugyanez a jelzés**, az ő színükkel. Az izzó keret megszűnik.
4. Animációk szünetelnek pásztázás és nagyítás közben.

A felső közös kijelölés-réteg ötletét elvetjük: a doboz eleme kijelöléskor amúgy is újrarajzolódik (fogók, osztályok),
a külön réteget pedig húzáskor a dobozokkal együtt kellene mozgatni (a húzás indulása a legfontosabb élmény). A dobozon
maradó keret magától mozog a dobozzal, és nem kér új elemet.

## 1. Vonalak sávja

- A sáv kikerül a vonal eleméből (`renderEdge`). Minden vonalréteg (`WireLayer`) elején egy közös csoport áll:
  `g.wire-bands`, **egyetlen** átlátszósággal (40%), benne a réteg kijelölt vonalainak sávjai tömör színnel (saját: a
  kijelölés színe, másé: az ő színe). Így rétegenként egy ideiglenes kép készül, nem vonalanként kettő; a szár és a
  nyílhegy sávja, illetve az egymást keresztező sávok nem sötétednek egymáson.
- A sáv a vonal **saját rétegében** van (a vonal alatt, a réteg fölötti dobozok alatt), nem a lap legalján: a konténeren
  belüli vonal sávja különben a konténer felülete alá kerülne, és nem látszana.
- A dobozba lógó részt nem maszk vágja le, hanem a doboz takarja. Áttetsző vagy kitöltetlen doboznál a sáv vége pár
  egységnyit belátszik.
- A felső rétegbe emelt vonal (a kijelölt vonal, a kijelölt doboz vonalai – 2026-12-12-i döntés, marad) sávja is a
  vonal eredeti rétegében marad, a dobozok alatt.
- Húzott / mozgó vonalnak mozdulat közben nincs sávja (eddig is így volt).
- Megvalósítás: a `syncUi` egy `edgeBand` térképet ad (vonal → szín; saját `mine` / `local`, másé `peerColor`; mozgó és
  húzott vonal nélkül); a rétegenkénti `WireBands` vonalanként kulcsolt elemet rajzol (`WireBand`: a szár útja
  `lineWidth + 8` vastagon, kerek véggel, és a nyílhegyek kitöltve + 8 vastag kerek körvonallal).
- Megszűnik: a maszk, a vonalankénti `opacity` csoport, a `wire-glow` szűrő, Liquid Glass témában a sáv lélegzése
  (`fx-fade`: folyamatos újrafestés kijelölés alatt).
- NCurses téma (kiegészítés, 2026-12-14): a kijelölés – a saját és a másé is – szaggatott keret a doboz és a vonal
  körül a kijelölő színével (dobozon `selection-dashed`, vonalon `wire-dashed`, sáv és vastagított dobozkeret nélkül;
  `dashedMark`, `terminalDash`); a menetelő animáció (`tui-march`) megszűnt.

## 2. Dobozok és csomópontok

- `shape` / `paperSurface` / `sketchSurface` / `tui-frame` / `frameOutline` `selected` jelzője szín lesz: saját
  kijelölésnél a kijelölés színe (`selectColor`), másénál az ő színe; a vastagság ugyanaz (`selectWidth`: 2×, 4–16).
  Ha a dobozt én is, más is jelöli, a saját szín látszik.
- A vonal-illesztés célpontja (`snap`) ugyanezt a keretet kapja a saját színnel (eddig izzott).
- A csomópont karikája marad (2,5 vastag), a fényudvara (`ownFrame` szűrő) megszűnik; másé az ő színével.
- Megszűnik: `peerFrameOf`, `webPeerFrame`, `calmGlow`, a `.selection-glow` és a pulzálása, a `.web-live-select.peer`
  pulzálása, `refreshPeerGlows` (Safari szűrő-gyorsítótár), a `glow.js` `peer` és `ownFrame` szűrői (a keresésé marad).
- A kijelölő téglalap előjelzése (`selectionStrokes`, fedő-canvas) változatlan marad, csak a csomópont fényudvara
  kerül ki belőle, hogy egyezzen a végleges képpel.

## 3. Animációk szüneteltetése pásztázás és nagyítás közben

- A mozdulat elején és végén a világ elemén egy jelző vált (`data-view-moving`), amelyre **csak** az animált elemek
  szabálya hivatkozik (`.node-motion`, `.wire-motion-dash`, `.wire-dot`): `animation-play-state: paused`. Így a váltás
  csak az animált elemek stílusát számolja újra, nem a teljes lapét (PERF.md 11. szabály).
- Minden animáció egyszerre áll meg és indul újra, a közös ütem megmarad.
- Mérendő: a pásztázás indulásának késése a jelzővel és nélküle (p1000 / `doboz-1000`, `animalt-300`).

## 4. Átméretezés-keresés gesztus közben

- `resizeTarget`: ha más gesztus fut (pl. Alt + téglalap), nem keres (most egérmozdulatonként minden dobozt bejár, és a
  mutató alatti dobozt újrarajzolja az átméretező jelzéssel).

## Ellenőrzés

- Rövid, tájékoztató próbák ugyanazokkal a szkriptekkel (Chrome: GPU-munka és kihagyott képkockák pásztázás közben nagy
  kijelöléssel, az elengedés képkockája, téglalap húzása; Safari: összetett pásztázás 100%-on kijelöléssel).
- `chrome-trace.mjs … select`: fut-e kattintásonként újrarétegezés; `chrome-dragdelay.mjs`: a húzás indulása.
- Képernyőkép a témákon (alap, WhiteBoard, Liquid Glass, NCurses, Blueprint) saját és más kijelöléssel.
- A hiteles mérés (`bench-all`) és a tesztkészletek (Swift, `gestures.mjs`) külön jelzésre.

## Nyitott kérdés

- Ha a rétegenkénti egyetlen átlátszóság-csoport megjelenése Chrome-ban újrarétegezést vált ki kijelöléskor, a csoport
  állandó lesz (rögzítő pontokkal), vagy a sáv sima körvonal-átlátszóságot kap (akkor a nyílhegy tövénél a két sáv
  átfedése sötétebb).


## Állapot (2026-12-14)

Megvalósítva (commit nélkül): `edgeBand` + `WireBands` / `WireBand` / `renderBand` / `wireParts`, `selectionMark`,
`dashedMark` (NCurses), a `shape` / `frameOutline` `selected` paramétere szín, `resizeTarget` gesztus közben nem keres,
`data-view-moving` a világ elemén (`markMoving`, kapcsoló: `tnPerf.pauseView = false`; a mozdulat végén nincs
`queueMotionAlign`, mert az animációk együtt állnak meg és indulnak); törölve: a vonal maszkja és
csoportjai, `peerFrameOf`, `webPeerFrame`, `calmGlow`, `refreshPeerGlows`, a `glow.js` `peer` / `ownFrame` fajtája, a
`.selection-glow` / `fx-fade` / `fx-peer` / `tui-march` szabályok.

Működési próba (Chrome, két felhasználó; alap, NCurses, Liquid Glass, WhiteBoard): rendben, konzolhiba nélkül; a
vonalrétegben nincs maszk, a világban nincs szűrős elem, a sávcsoport a kijelölés megszűntével eltűnik.

Hátravan: a mérések (az „Ellenőrzés” pont; a felhasználó jelzésére), a nyitott kérdés eldöntése a `select` nyomkövetés
alapján, a tesztek átírása (elhalasztva).

## Módosítás a megtekintés után (2026-12-14 este)

- **A sávok egy rétegben, legalul:** a vonal kijelölése soha nem kerülhet doboz fölé (felhasználói döntés). A rétegenkénti
  `WireBands` helyett egyetlen `BandLayer` áll a jelenet legelején (minden doboz és vonal alatt), állandó csoporttal; a
  dobozba érő véget a doboz takarja. Ára: konténeren belüli vonal sávját a tömör konténer eltakarja. NCurses témán
  ugyanitt a szaggatott vonalkeret.
- **Kúpos íves vonal:** a sáv a vonal körvonala kitöltve + 8 vastagon; a pötty, a találati sáv és az előjelzés a látható
  ív középvonalán (`wireDrawing` `center`: tövek között, a csúcsokig egyenessel).
- **Visszamaradó sávdarabok** (jelzés): nem reprodukálható; az állandó réteg és WebKitben a réteg újrafestése a sávok
  eltűnésekor – ellenőrizendő.
- **A sáv vége áttetsző dobozon:** félretéve, megbeszélendő (`TODO.md`).
- Következik (a megtekintés után): a pásztázás / nagyítás négy gyorsítási ötlete méréssel, életszerű forgatókönyvvel
  (`TODO.md` „Teljesítmény”).

## Második kör (2026-12-14 este)

- **Sáv a vonal saját rétegében:** a legalsó vonalréteg sávjai a közös alsó rétegben (`BandLayer`), a konténer fölött futó
  (belső) vonalaké a saját vonalrétegük elején (`LayerBands`) – a konténer fölött, a belső dobozok alatt. A kijelölés
  miatt emelt vonal sávja is a vonal eredeti rétegében marad.
- **Csomópont:** a helyi menü is elsőbbséget kap a vonalakkal szemben (`context` → `junctionUnder`); méretek 10 / 20 / 30;
  szín a gyors eszközök közül (`fill`); MCP: `tags` is.
- **Circuit-kapu:** `hopRadius` a vastagsággal arányos (geometry.js, route-core.js, OrthoLine.swift – egyezniük kell);
  szaggatott vonalon omega-forma (ív + két kifelé induló talp, mellette a minta résnyi szünete), pontozotton ív pont–pont
  között (`hopSplit`, a szerkesztőben és a letölthető SVG-ben is).
