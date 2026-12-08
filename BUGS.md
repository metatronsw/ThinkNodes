Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi eszköz / hálózat, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető (Chrome / Safari automatizálva, mérés, javítás)
* mindenképpen megbeszélendő (döntés, igény, terv)

## Nyitott

### JSON Schema kétirányú szerkesztése (`json` ág, 2026-12-08)
+ Böngészőben nincs kipróbálva (csak egységtesztekkel és véletlen próbával): doboz átnevezése, típus átírása, `?`, új / törölt / áthúzott doboz, enum-érték, a hibajelzés megjelenése és eltűnése az „Újragenerálás” gombon, a feliratos nyilak olvashatósága.
+ Safariban: a számok forrásbeli alakja (`1.0`, `1e3`) a visszaíráskor a `JSON.parse` forrásszöveg-hozzáférésétől függ (mint a sima JSON-konténernél).
- Két szerkesztő egyszerre: a séma visszaírása ugyanazt a szinkron-utat járja, mint a sima JSON; közös szerkesztésben nincs külön próbálva.
* Egy szinkronon belül átnevezett és áttípusozott doboz törlésnek + új tulajdonságnak számít (a nem ábrázolt kulcsai elvesznek).


### A rajzoló (2026-11-29 – 2026-12-01; a régi rajzoló 2026-12-01-én törölve, egyetlen rajzoló van)

### Fájl- és munkalapkezelés – használati logika és felhasználói élmény (2026-11-29)
Elméleti hibák (a működés logikájából adódnak):

Használati logika, érthetőség:
