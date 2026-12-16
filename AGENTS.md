# Csak akkor módosíts ha engedélyt adtam rá, vagy külön utasítottam az első parancsban.

# Script futtatása tesztelés céljából mindig engedélyezett helyi mappákat érintő feladatban

# Vapor szerver indítása helyben: mindig a 8888-as porton történjen: `run.sh --port:8888`

# Vaport mindig csak egy szerver fusson egyszerre!

# Mindig szólj ha a vapor szerver kódja változott, indítsd ujra ha van futó szerver!

# A helyi fejlesztés és az éles működés külön kezelendő. A helyi `projects` mappa nem azonos az éles szerver adatkönyvtárával (jelenleg `/var/lib/thinknodes/Projects`). 

# Ha teszteléshez (pl. szerkesztő böngészős ellenőrzése) szükséges, a szerver tesztmódban indítható: `server/run.sh --port:8888 --test` 

# Minden munkamenet végén ír be a `BUGS.md` -be a nyitott hibákkat amik nem lettek megoldva vagy félre lettek rakva. Javított híbákat a `DONE.md` -be kell rakni, tételenként egy rövid mondatban (dátummal).

# Félretett feladatokat a `TODO.md` -be rakjad, témák szerint csoportosítva. Ha készen van, vagy már nincs rá szükség, töröld onnan, és egy rövid mondat menjen róla a `DONE.md` -be.

# A `TODO.md` és a `BUGS.md` minden tétele jellel kezdődik (a szabály mindkét fájl elején is áll):
#   `+` csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi Google-fiók, éles szerver, Safariban szemmel)
#   `-` AI által megoldható vagy ellenőrizhető
#   `*` mindenképpen megbeszélendő (döntés, igény, terv)

# Rendszert mélyen érintő változások előtt vagy animációk esetén olvasd el a `PERF.md` 

# A `FUTURE.md` nekem szól, ne olvasd és ne módosítsd! 

# Minden MCP-eszköznek, amely az ember számára is értelmesen használható, a szerkesztő keresőjében is meg kell jelennie `/` parancsként, magyar névvel (`server/Public/commands.js`, a parancs `mcp` mezője). Ami nem kerül be, az indokával a `mcpSkipped` listába megy; a `server/Tests/Editor/commands.mjs` ezt ellenőrzi. Új vagy bővített MCP-eszköznél ezt is el kell készíteni (és a helyi menük új műveleteinél is mérlegelni kell a parancsot). A részletek: `server/docs/kereso-parancsok-plan.md`.

# Menükben (helyi menü, gyors eszközök, lenyíló csoport) egy sorban legfeljebb 6 gomb állhat; ami nem fér ki, új sorba kerül (`editor.js` `menuRows`).

# Minden terv vagy tanulmány amit készítesz a `server/docs` alatt legyen ás kapjon `-plan.md` utótagot.


# Mappaszerkezet: a gyökérben csak `server/` (minden kód, szkript, teszt, dokumentáció) és `projects/` (helyi adat) van. Gyökér mappában a nagy betűs .md fileok neked szólnak, szerkeszthetes és olvashatod őket. 

# Feladatok végeztével ha én azt mondom el van fogadva, akkor csinálj Git commitot, és mond el milyen commentet irtál hozzá. Írd be a `CHANGES.md` -be és ha a dokumentációt is kell változtatni, ird át a `README.md` -t. A `CHANGES.md` -be csak az kerül, ami a rendszer használatában valódi változás (új vagy megváltozott funkció, kapcsoló, viselkedés); belső javítás, refaktor, teszt, verzióléptetés nem.

# Git commit sose tartalmazzon `push` -t, azt manuálisan kell, neked nincs rá jogod, csak lezárt feladatoknál kell vagy külön kisérleti branch létrehozása előtt! 

# Ha azt mondom „RELEASE!” (csak a main ág): 1. `server/deploy/version.sh` lépteti a verziót (1.4 → 1.5; a fő verziót csak én változtatom: `--major N`), 2. commit a verzióváltással („Verzió 1.5”), 3. `git push`. Helyi release build nem kell hozzá (a szerver a saját frissítésekor fordít). A verziószám a `server/VERSION` fájlban és a `server/Sources/ThinkCore/Version.swift`-ben van, a lapok láblécében látszik (a szerkesztőben nem). A verzióléptetés nem kerül a `CHANGES.md` -be.

# Külső szerverre csak külön utasításra, engedéllyel csatlakozhatsz. 

# File törlése minden esetben engedély köteles.

# Minden teszt- és próbalap a Test projekt (`projects/test`) alatt legyen, témánként külön mappában (pl. `test/gorgetes`, `test/web-live`, `test/szerkesztes`). A főoldalra új próbaprojektet ne hozz létre. A Test generált lapjait ne módosítsd; a témamappák a Test újragenerálása (`make-demo.py`) után is megmaradnak.

# Projectek szabadon törölhetőek és módosíthatóak, minden csak teszt jelleggel van a lokális gépen. Szerveren SSH kapcsolatnál minden engedély köteles!




