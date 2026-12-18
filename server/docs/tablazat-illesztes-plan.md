# „Tartalom a dobozhoz” táblázat és a rácsot követő doboz – vizsgálat és javaslat (2026-12-18)

## A két mód ma

- **Normál táblázat:** a doboz egy ablak a rácsra. A sarokfogó az ablakot méretezi (ami nem fér ki, görgethető), a táblázat
  szerkesztése (oszlopszélesség, sormagasság, sor / oszlop fogó) a doboz szélét viszi a rács szélével, húzás közben is
  (`editor.js followTable`, 2026-12-18).
- **Tartalom a dobozhoz (`contentFit`):** a doboz a teljes táblázat egyenletesen nagyított képe, `s = min(dobozW / táblaW,
  dobozH / táblaH)` (`tableFitZoom`). A sarokfogó a nagyítást állítja; a doboz az arányt tartja (`lockedSize`). Ha a tábla
  mérete megváltozik, a doboz **szélessége marad, a magassága igazodik** (döntés: 2026-12-08, `followGrid`).

## Mérés (Chrome, `t-illesztett`, 8 × 5 tábla, 300 × 145-ös doboz; `Tests/Perf/chrome-tablaillesztes.mjs`)

| Lépés | Nagyítás | Doboz ↔ rács | Megjegyzés |
|---|---|---|---|
| Nyugalmi | 0,748 | lent 0,6 px hézag | a mentett doboz (145) nem pontosan a tábla aránya (144,4); kijelöléskor igazodik |
| Sarokfogó kifelé / befelé (kijelölve) | 0,748 → 1,013 → 0,595 | 0 | rendben, folyamatos skálázás |
| Szerkesztő megnyitása | 0,595 | 0 | rendben |
| Utolsó oszlop +80 px | 0,595 → 0,443 | **lent 29 px hézag** | az oszlop széle **nem követi a mutatót** (80 px-re marad tőle): a tábla szélesebb lesz, de az egész kicsinyedik |
| Utolsó sor húzása | – | jobbra 24 px hézag | a mutató a sor helyett a sorfogót érte: a sorszámsáv elcsúszott a rács soraitól |
| Oszlopfogó +170 px, sorfogó +80 px | 0,443 → 0,191 | **jobbra 59 px hézag** | 25 sor, 10 oszlop; a cellák betűje olvashatatlan (~2 px), a fejlécbetűk nagyok |
| Kilépés a szerkesztőből | 0,191 → 0,254 | 0 | a doboz **csak most** veszi fel az új arányt (152,8 magas): ugrás |

Képek: `4-szerkeszto.png`, `5-oszlop.png`, `6-fogok.png` a mérés mappájában.

## A hibák oka

1. Szerkesztés közben a doboz mérete áll (`followTable` illesztett táblánál nem fut), a nagyítás viszont minden változásnál
   újraszámolódik: a táblázat a dobozon belül összemegy, és mellette / alatta hézag marad. Ez a „soha nincs hézag” szabályt sérti.
2. A húzás a táblázat egységében mér, de közben a nagyítás változik: a fogott él elszalad a mutató alól.
3. A fejlécsávok (oszlopbetűk, sorszámok) betűje és mérete visszanagyított (`--tn-inv`), a rács sorai nem: kis nagyításon
   a sorszámok nem a soraik mellett állnak, és a sorszámsáv széle helyett a sorfogót lehet megfogni.
4. Sok új sor / oszlop után a nagyítás korlát nélkül csökken (0,05-ig): a cella olvashatatlan.
5. A doboz csak a szerkesztés végén igazodik: a nyugalmi és a szerkesztett kép mérete eltér, kilépéskor ugrik.

## Vélemény és javaslat

A két mód egy szabállyal összefér: **a táblázat szerkesztése mindig a doboz szélét viszi, a sarokfogó a módtól függ.**

- **Normál mód:** sarokfogó = ablak (görgetés), szerkesztés = a doboz követi a rácsot (kész).
- **Illesztett mód:** sarokfogó = nagyítás (mint most). Szerkesztés közben a **nagyítás rögzül** (a szerkesztő megnyitásakor
  érvényes `s`), és a doboz a rácsot követi: doboz = tábla × `s`, élőben, mint normál módban. Így:
  - a fogott oszlop- / sorél a mutató alatt marad (a mozgás `s`-sel osztva),
  - nincs hézag, nincs ugrás kilépéskor (a nyugalmi kép ugyanaz),
  - a betűméret a szerkesztés alatt nem változik, nem lesz olvashatatlan.
  - Ha a doboz elérné a 4096-os korlátot, ott a nagyítás csökken (`lockedSize` korlátai), csak akkor.
- **Kívülről jött változás** (másik szerkesztő, MCP, visszavonás a lapon): ugyanez a szabály, rögzített nagyítással – ez
  a 2026-12-08-i döntést („a szélesség marad, a magasság igazodik”) módosítja, ezért megbeszélendő.
- **A fejlécsávok** illesztett módban is a rács soraihoz / oszlopaihoz igazodnak (a sorszámsáv sorai a rács sormagassága × `s`
  helyett ma a visszanagyított mérettel állnak) – ezt a választástól függetlenül javítani kell.
- A betöltéskori 0,6 px-es hézag: a mentett méret a tábla arányához kerekítendő (betöltéskor, nem csak kijelöléskor).

## Kockázatok

- A rögzített nagyítással sok sor / oszlop hozzáadása nagy dobozt ad (eddig a doboz maradt, a tábla zsugorodott).
- Közös munkánál a doboz mérete gyakrabban változik a többieknél is (most is így van a normál módban).
- A „Tartalom a dobozhoz” kapcsolgatása: be- és kikapcsoláskor a doboz mérete a mostani szabály szerint marad (nincs változás).
- Safariban a skálázott szerkesztő (foreignObject) kattintási helyeit külön ellenőrizni kell.

## Döntés és megvalósítás (2026-12-18)

A felhasználó a rögzített nagyítást választotta. Elkészült:

- Szerkesztés közben a megnyitáskori nagyítás marad (`tableEdit.fitScale`, `tableFitZoom`), a doboz élőben a tábla × nagyítás
  (`editor.js followFitted`); csak a dobozkorlátnál (`lockedSize`) csökken a nagyítás.
- Kívülről jött változásnál (kilépés utáni mérés, másik szerkesztő, MCP) a nagyítás marad, a doboz a tábla új méretét veszi
  fel (`followGrid`); a szerkesztés közbeni méret a viszonyítási alap, így kilépéskor nincs ugrás.
- A sorszámok betűje illesztett módban legfeljebb 14 egység, margó nélkül: a sorszámsáv a rács soraihoz igazodik.
- A sor / oszlop fogó lépése az új sor / oszlop mérete (nem a magasított utolsó soré).
- Próba: `Tests/Perf/chrome-tablaillesztes.mjs` – hézag 0 húzás közben, az oszlop- és sorél a mutató alatt (≤ 1,5 px),
  a nagyítás állandó, a sávok elcsúszása 0, kilépéskor és nyugalomban ugyanaz a doboz.

- Betöltéskor: ha a mentett doboz legfeljebb 2%-kal tér el a tábla arányától, a tábla a két irányban külön nagyítva a
  dobozra feszül (`editor.js fitStretch`, `StaticBoxes.swift staticFittedTable`); nagyobb eltérésnél marad az egyenletes
  nagyítás. Kijelöléskor a doboz a tábla arányára áll.
- Safari: `Tests/Perf/safari-tablahuzas.py` – az illesztett tábla oszlophúzása állandó nagyítással, az él a mutató alatt.
