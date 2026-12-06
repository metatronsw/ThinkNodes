# Nagy .md fájlok külön ablakos szerkesztője (terv, 2026-12-06; TODO „Markdown-motor”)

## Helyzet

- A .md fájldobozt a vásznon lehet szerkeszteni (színezett forrásnézet, soronkénti blokkok: `editor.js` `renderCodeLines`).
- 2026-12-06 óta a gépelés nagy fájlban is 27–28 ms (Chrome és Safari).
- A dobozon szerkesztés kényelmetlen, ha a fájl hosszú: a doboz kicsi, nincs tartalomjegyzék, és a GitHub-nézet és a forrás nem látszik egyszerre.
- A külön ablakos szövegszerkesztő (`?txt`, „Szűkített d3-csomag, külön ablakos szerkesztő”) sima szövegre van, színezés nélkül.

## Cél

- Nagy .md fájlhoz külön ablak: bal oldalt a színezett forrás (ugyanaz a motor, mint a dobozon), jobb oldalt a GitHub-nézet. A görgetésük összehangolt.
- Felül a címsorokból tartalomjegyzék.
- A mentés ugyanúgy megy, mint a dobozon (a fájl tartalma, revízióval); a vásznon nyitott doboz élőben frissül.

## Lépések

1. **Megnyitás:** a .md doboz helyi menüjében „Szerkesztés külön ablakban”; a cím `/<lap>?md=<fájl>` (a `?txt` mintájára). Szkript nélkül a sima forrás jelenik meg, olvasásra.
2. **Forrásszerkesztő:** a `source-editor.js` (a lap leírásánál már használt, egy rétegű szerkesztő) kapja meg a soronkénti színezést (`renderCodeLines`) önálló modulként. Ehhez a `renderCodeLines` és a `codeEdit` állapot kiemelése kell az `editor.js`-ből (`code-lines.js`).
3. **Előnézet:** a GitHub-nézet a szerver `/api/text` végpontjáról, a gépelés után 300 ms-mal (mint a dobozon), görgetési horgonyokkal: a címsorok a forrás soraihoz kötve.
4. **Tartalomjegyzék:** a forrás címsoraiból (`#`), kattintásra a forrás és az előnézet is odagörget.
5. **Közös szerkesztés:** a fájl tartalmának mentése a mostani útvonalon (a doboz fájlja). Ha közben más is szerkeszti a dobozon, a revízióeltérés a szokott módon jelez. Élő, karakterenkénti közös szerkesztés nincs, és nem is cél.
6. **Safari:** a forrásszerkesztő kurzora, kijelölése, ékezetes bevitele (`safari-code-edit.py` bővítése a külön ablakra).

## Nyitott kérdések (a felhasználóval megbeszélendő)

- Kell-e a forrás nélküli (csak GitHub-nézetes) olvasó ablak megosztható címmel?
- Mekkora fájltól ajánlja fel a szerkesztő a külön ablakot (pl. 300 sor)?
