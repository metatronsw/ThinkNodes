Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi Google-fiók, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető
* mindenképpen megbeszélendő (döntés, igény, terv)

# Teljesítmény

# Oldaltérkép
- 4. lépés, hátralévő rész: a kész oldal HTML-gyorsítótára (mappa + jogkör + változásszám), a fa lapozása nagy projektnél, a főoldal (`/`) összehangolása az oldaltérképpel. Terv: `server/docs/szerver-gyorsitotar-plan.md`. (A kérések közötti gyorsítótár és a fájlsorok célmappa-listájának egyszeri küldése kész, 2026-12-07.)

# Görgethető dobozok: szinkron, mentés, Safari-lassulás (felhasználói visszajelzés, 2026-12-05, 1.33 után)
A vonal helye a teszt.json dobozban (`test/gorgetes/weblap`, `2bb3d71719d36fb034086ad7924d34dc`) a két böngészőben már pixelpontosan egyezik – ez rendben van.

# FILE KEZELÉS
Több lap egy mappában, vászontól független fájlok (files ág, minden szakasz kész 2026-11-29):

Közös fájlok / .web / lomtár – hátralévő (2026-11-23):

# Kódszínezés (server/Sources/ThinkHighlight) és dobozon szerkesztés


# Teljesítmény (PERF.md „Betöltés és szerver – 2026-11-25”)




# Struktúra-konténer (Public/structure-boxes.js)
- Konténer húzása (Safari, `perf.py` `move:container`, `test/kontener/alap`, release): 2026-12-08 délután a belső vonalak a helyükön maradnak (csak eltolást kapnak): 56–57 fps, az indulásnál 49–50 ms-os (reggel 68–71, 12-07-én 134), az elengedésnél 56–59 ms-os képkocka; az indulás képkockájában a JS ~1 ms, a többi a Safari festése. Hátra: az indulás 50 ms alá (a csoport előkészítése a lenyomáskor, `server/docs/csoport-huzasa-plan.md` 2. pont) és a Liquid Glass téma újramérése.
* JSON Schema 2. lépése (oda-vissza a konténerben), majd a gráf nézet és az élő adat érvényesítése: `server/docs/json-schema-plan.md` 6. fejezet. Az 1. lépés kész (2026-12-07, a 8. fejezet ajánlott válaszaival). Döntés (2026-12-08): hozzányúlás előtt a terv tartalmát megbeszéljük.

# Konténer – szöveg körbefuttatása

- Csoport húzása Safariban (`perf.py` `move:batch`, `test/perf/doboz-300`, 16 doboz): 2026-12-08-án 59,4 fps, a legnagyobb képkocka 43 ms (előtte 55,6 fps, 66 ms-os indulás, 74 ms-os elengedés); a `kontener/alap` lapon 59,9–60 fps. Nagy csoport (150+ doboz és 200+ vonal) nincs újramérve: a 2026-12-06-i 14 fps óta a csoport minden témában együtt mozog (`moveGroupLive`); terv: `server/docs/csoport-huzasa-plan.md`.

# GYORS ESZKÖZÖK
