Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi Google-fiók, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető
* mindenképpen megbeszélendő (döntés, igény, terv)

# Oldaltérkép
- 4. lépés, hátralévő rész: a kész oldal HTML-gyorsítótára (mappa + jogkör + változásszám), a fa lapozása nagy projektnél, a főoldal (`/`) összehangolása az oldaltérképpel. Terv: `server/docs/szerver-gyorsitotar-plan.md`. (A kérések közötti gyorsítótár és a fájlsorok célmappa-listájának egyszeri küldése kész, 2026-12-07.)

# Görgethető dobozok: szinkron, mentés, Safari-lassulás (felhasználói visszajelzés, 2026-12-05, 1.33 után)
A vonal helye a teszt.json dobozban (`test/gorgetes/weblap`, `2bb3d71719d36fb034086ad7924d34dc`) a két böngészőben már pixelpontosan egyezik – ez rendben van.

# FILE KEZELÉS
Több lap egy mappában, vászontól független fájlok (files ág, minden szakasz kész 2026-11-29):

Közös fájlok / .web / lomtár – hátralévő (2026-11-23):

# Kódszínezés (server/Sources/ThinkHighlight) és dobozon szerkesztés


# Teljesítmény (PERF.md „Betöltés és szerver – 2026-11-25”)

- Nagy adatmappa (`Tests/Perf/make-structure.py`: 61 projekt, 1161 lap, 2610 fájl): a gyorsítótár kész és mérve (2026-12-07, release: főoldal 878 → 110 ms, nagy oldaltérkép 617 → 150 ms). Hátra: a bélyegkép-sor böngészős ellenőrzése nagy adatmappán.

- Jóváhagyott tervek (2026-12-07): mind elkészült (DONE.md), kivéve:
  - a `foreignObject` kiváltásának 3–5. lépése (a kijelölt doboz HTML-je külön rétegben, a Safari-kerülőutak kivétele): `server/docs/foreignobject-kivaltasa-plan.md`;

# Félretéve
- Doboz húzásának elengedésekor és visszavonáskor az egész lap újrarajzolódik (`test/perf/doboz-1000`: kb. 0,8 / 0,95 s, a Vue összevetése 30–50%). Félretéve 2026-12-07; terv: `server/docs/visszavonas-ujrarajzolas-plan.md`.

# Struktúra-konténer (Public/structure-boxes.js)
- Konténer húzása (Safari, `perf.py` `move:container`, `test/kontener/alap`, 2026-12-07 15:5x, release): 53,5 fps (előtte 44,7), de az indulásnál egy 134 ms-os, az elengedésnél egy 80 ms-os képkocka. Az indulás akadása a hátralévő rész; terv: `server/docs/csoport-huzasa-plan.md` (a csoport már a lenyomáskor a rétegbe kerülhet). A Liquid Glass témában nincs újramérve.
* JSON Schema 2. lépése (oda-vissza a konténerben), majd a gráf nézet és az élő adat érvényesítése: `server/docs/json-schema-plan.md` 6. fejezet. Az 1. lépés kész (2026-12-07, a 8. fejezet ajánlott válaszaival).

# Konténer – szöveg körbefuttatása

- Csoport húzása Safariban (`perf.py` `move:batch`, `test/perf/doboz-300`, 16 doboz, 2026-12-07): 55,6 fps (előtte 39), az indulásnál 66 ms-os, az elengedés után 74 ms-os képkocka. Nagy csoport (150+ doboz és 200+ vonal) nincs újramérve: a 2026-12-06-i 14 fps óta a csoport minden témában együtt mozog (`moveGroupLive`); terv: `server/docs/csoport-huzasa-plan.md`.

# GYORS ESZKÖZÖK
