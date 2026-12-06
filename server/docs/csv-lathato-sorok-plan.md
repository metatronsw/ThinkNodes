# Nagy CSV: csak a látható sorok kirajzolása (terv, 2026-12-06)

## Helyzet

Az 1000 × 60-as CSV (`test/csv-nagy`, Chrome, szerkesztő, 2026-12-06):
- minden cella a DOM-ban van (61 ezer elem);
- betöltés 1,7–1,9 s, ebből 0,9–1,4 s hosszú főszál-feladat;
- a megjelenítő folyamat ~950 MB;
- görgetés 57 fps, egy 100 ms-os akadással.

A CSV a szerkesztőben táblázatként jelenik meg (`editor.js` `csvDocument` / `csvText`, a táblázatmotor nézete). A görgetési helyzet a doboz `scroll` mezőjében él (`csv-scroll.js`).

## Cél

1000+ soros CSV-n a betöltés 200 ms alatt, a memória a tizedére, a görgetés 60 fps akadás nélkül. A kis CSV viselkedése változatlan.

## Megoldás: sor-virtualizálás

- **Rögzített sormagasság:** a CSV-nézet sorai egyforma magasak (egysoros cellák, `white-space: nowrap`, a túllógó szöveg levágva). Ma is így néz ki, de a magasságot a böngésző számolja. Rögzítve a sor helye `index × magasság`, mérés nélkül.
- **Ablak:** a doboz görgetési helyzetéből a látható sorok tartománya, fölötte és alatta 1–1 képernyőnyi tartalékkal. Csak ezek a sorok kerülnek a DOM-ba; a többit két üres kitöltő sor tartja (felül és alul a magasságukkal), így a görgetősáv mérete és helye valódi.
- **Oszlopok:** 60 oszlopnál vízszintesen is érdemes (a látható oszlopok és tartalék); első lépésben csak a sorok.
- **Fejléc:** a rögzített fejlécsor marad (a virtualizálás nem érinti).
- **Szerkesztés:** a cellaszerkesztő a látható sorban nyílik; ha a szerkesztett sor kigörgetődik, a szerkesztés jóváhagyódik (mint a mostani fókuszvesztésnél).
- **Keresés és kijelölés:** a kijelölés (sor / oszlop / tartomány) állapotként él, nem DOM-ként; a kirajzolt sorok ebből kapják a jelölést. A böngésző keresője (Ctrl+F) a nem kirajzolt sorokat nem találja. Ha kell, a szerkesztő saját keresője (a nagy .md fájloknál tervezett külön ablak mintájára).

## Lépések

1. Mérőpróba bővítése: `chrome-table.mjs` vagy új `chrome-csv.mjs` a `test/csv-nagy` lapra (betöltés, memória, görgetési képkockák). Előtte-utána szám.
2. A CSV-nézet sormagasságának rögzítése (CSS) és a sorok tartományának számolása a görgetésből (`csv-scroll.js` mellé).
3. A sorok kirajzolása tartomány szerint; a görgetési esemény képkockánként legfeljebb egyszer frissít (`requestAnimationFrame`).
4. Kijelölés, cellaszerkesztés, másolás (több cella) a nem kirajzolt sorokkal együtt; a táblázatmotor tesztjei (`Tests/Editor/table-*.mjs`) bővítése.
5. Safari: görgetés, nagyítás, a saját görgetősáv (`scrollbar-drag.js`) a kitöltő sorokkal.
6. Nyugalmi kép (szerveres SVG): ott ma is csak a látható rész rajzolódik (`StaticBoxes`), nem kell változtatni.

## Kockázatok

- Nagy görgetésnél (a sáv megfogása) a sorok csak a következő képkockában jelennek meg: rövid üres sáv. A tartalék mérete ezt nagyrészt eltakarja.
- A „méretre igazítás” és a „Tartalom a dobozhoz” a teljes táblázat méretét kéri: ezt a sorok számából és a rögzített magasságból kell adni, nem a DOM-ból.
