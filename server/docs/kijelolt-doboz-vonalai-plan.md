# Kijelölt doboz vonalai: jobb láthatóság (2026-12-12) – megbeszélendő

> **Döntés (2026-12-12):** a felhasználó nem kiemelést kért, hanem rétegrendet: a kijelölt doboz vonalai (kijelölés nélkül) kerüljenek a felső rétegbe, minden doboz – a Kiemelt is – fölé, a lehető legolcsóbban. Megvalósítva a C változat szerint: a `syncUi` `raised` jelzője (célzott, vonalanként), a felső réteg (`RaisedWires`) állandó (`tnPerf.raisedLayer`), a felemelt vonal húzás közben is ott marad (nem költözik a mozgó rétegbe), korlát 150 vonal (`tnPerf.raisedLimit`), a horgonyos (.web) vonal kivétel. Szín- vagy vastagságváltás (A) nincs. Az alábbi elemzés ennek előzménye.

## Kérés

„Kijelölt doboz esetén a vonalak, amelyek kapcsolódnak hozzá, legyenek jobban láthatóak.” A felhasználó külön kérte,
hogy előbb teljesítmény és egyéb szempontok szerint beszéljük meg. Ez a tanulmány nem valósít meg semmit.

## Kiinduló helyzet (a 2026-12-12-i rétegrend után)

- A vonal a dobozok alatt fut (`editor.js wireLayers`), csak a végei konténerei fölött. Egy kijelölt doboz vonalai ezért
  más dobozok alatt eltűnhetnek – ez a kérés egyik oka.
- A saját egyetlen kijelölt **vonal** a felirattal már a kijelöltek rétegébe (`RaisedWires`) kerül, minden doboz fölé.
- A doboz kijelölése célzott: a `syncUi` csak az érintett doboz jelzőit (`nodeUi`) írja; a hozzá kötött vonalak nem
  rajzolódnak újra (a vonal geometriája csak a `nodeShift`-et olvassa). Ez a húzás indulásának egyik feltétele.
- A doboz megfogása (lenyomás) **azonnal kijelöl** (`claimGesture`, optimista indulás). Ami a kijelöléssel jár, az a
  húzás első képkockája előtt fut le – PERF.md 11. szabály: a lenyomás és az első mozduló képkocka között nem lehet a
  lap méretével arányos munka.
- Húzáskor a dobozhoz kötött vonalak úgyis a mozgó rétegbe kerülnek (alsó: dobozok alatt; felső: konténer fölött).

## Lehetőségek

| | Mi történik | Látvány | Költség kijelöléskor | Kockázat |
|---|---|---|---|---|
| A | A kapcsolódó vonalak saját jelzőt kapnak (`related`), és **színt / átlátszóságot** váltanak (pl. a kijelölés színe, vagy teljes fedés a többihez képest) | közepes | csak a kapcsolódó vonalak újrarajzolása (vonalanként ~0,05 ms); a festési egység határa nem változik → nincs újrarétegezés | a szín egymagában gyenge jel (színtévesztés); témánként egyeztetni kell |
| B | Mint A, de **szélesebb, áttetsző sáv** (mint a kijelölt vonal `wire-own-halo`-ja) | erős | a sáv a vonal határán túlnyúlik → Chrome-ban a teljes lap újrarétegezése (p1000: 40–150 ms) minden kijelölésnél, hacsak a vonal határát előre nem rögzítjük (rögzítő pontok vonalanként: több DOM, minden vonalon) | húzás indulása (11. szabály) |
| C | A kapcsolódó vonalak a **kijelöltek rétegébe** kerülnek (minden doboz fölé), mint a kijelölt vonal | erős: a dobozok alatt futó részük is látszik | vonalanként egy komponens le- és felcsatolása; sokvonalas doboznál (csomópont, központi doboz: 100+ vonal) 5–20 ms | a lenyomás képkockájában nem futhat le |
| D | A **többi** vonal halványul (a kapcsolódók kiemelkednek) | nagyon erős | minden vonal stílusa változik, vagy egy közös ősön váltott osztály → teljes lapos stílusszámítás (p1000: ~50 ms) | PERF.md 11. szabály kifejezetten tiltja (közös ős attribútuma) |
| E | Futó **animáció** (pötty / szaggatás) a kapcsolódó vonalakon | erős, mozgó | CSS-animáció vonalanként; nyugalomban is fut | PERF.md 1. szabály (nyugalomban nincs munka); a „saját kijelölés fénye” kivétel csak szűken értelmezhető |
| F | Kiemelés csak **rámutatásra** vagy Alt lenyomására, nem a kijelöléshez kötve | erős, de nem állandó | a lenyomás útján nincs semmi | felfedezhetőség (súgó, útmutató kell) |

## Teljesítmény

1. **Húzás indulása (kiemelten fontos).** A kiemelés nem futhat a lenyomás és az első mozduló képkocka között. Megoldás:
   a kiemelés a kijelölés után késleltetve érvényesül (a felengedéskor, illetve ha 150 ms-ig nincs mozgás), és
   mozdulat közben nem változik. Húzás közben a kapcsolódó vonalak a mozgó rétegben vannak; ott egyszerű
   színváltás elég (a mozgó rétegben a vágás, maszk, sáv úgyis elmarad).
2. **Nagy lap, sokvonalas doboz.** C esetén felső korlát kell (pl. 32 vonal a felső rétegbe, a többi csak A szerint).
   Csomópontnál (sok befutó vonal) ugyanez.
3. **Újrarajzolás.** A jelzőt külön reaktív térképben kell tartani (mint a `edgeMotion`-t), hogy a vonalszeletek ne
   rajzolódjanak újra minden kijelöléskor; a jelző csak a doboz kijelölésének változásakor számolódik (a kapcsolódó
   vonalak listája a vonalak végpontjaiból, dobozonkénti indexszel – nem a lap összes vonalának bejárásával
   kattintásonként).
4. **Újrarétegezés (Chrome).** Csak határon belüli változás (szín, átlátszóság, a vonal vastagsága a rögzített határon
   belül). Mérés: `chrome-trace.mjs … select` (újrarétegezés kattintásonként), `chrome-dragdelay.mjs` (lenyomás → mozduló
   doboz), `chrome-click.mjs` (a kattintás kezelőinek ideje), a Test projekt `test/perf/doboz-300` és `doboz-1000` lapján.
5. **Safari:** a kijelöltek rétege ott állandóan megvan (`movingLayerAlways`), a be- és kikerülése nem festi újra a
   lapot; a C változat ott olcsóbb.

## Egyéb szempontok

- **Csoportos kijelölés** (téglalap, Shift): sok doboz → sok vonal. Javaslat: csak egyetlen kijelölt doboznál, vagy
  korláttal.
- **Más felhasználó kijelölése:** csak a saját kijelölés emeljen ki (a mások színe a dobozon már látszik); különben
  a közös munka a többiek vásznán is folyamatos újrarajzolást okoz.
- **Témák:** a kijelölés színe (`selectionTint`) témánként más; Szabadkézi és NCurses téma külön alakot kér.
  „Animációk leállítása” (`data-still`) mellett E nem futhat.
- **Csak a szerkesztőben:** a letöltött SVG és a bélyegkép nem érintett (nincs kijelölés).
- **Irány:** a ki- és befutó vonalak megkülönböztetése (pl. a befutó halványabb) hasznos lehet, de bonyolítja a jelet.
- **Akadálymentesség:** a szín mellé vastagság- vagy fedésváltás is kell.

## Javaslat

1. lépés (olcsó, biztonságos): **A + C korláttal, késleltetve.** Egyetlen saját kijelölt doboznál a kapcsolódó vonalak
   (legfeljebb 32) a kijelöltek rétegébe kerülnek, így a dobozok alatt futó részük is látszik, és teljes fedéssel,
   a határon belüli vastagabb vonallal rajzolódnak. A kiemelés a felengedéskor (vagy 150 ms nyugalom után) érvényesül,
   húzás közben nem változik; csoportos és más felhasználói kijelölésnél nincs.
2. lépés (ha az 1. nem elég): F – Alt lenyomva tartva a mutató alatti doboz vonalai is kiemelődnek.
3. B és D nem javasolt (újrarétegezés, illetve teljes lapos stílusszámítás); E csak kapcsolóval, ha a felhasználó kéri.

Eldöntendő a felhasználóval: kell-e a dobozok alatt futó rész láthatósága (C), vagy elég a színváltás (A); mekkora
legyen a korlát; csoportos kijelölésnél kell-e; a kiemelés színe a kijelölés színe legyen-e vagy a vonal saját színe.
