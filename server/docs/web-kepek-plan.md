# .web képek megbízhatósága és az oldaltérkép frissülése (2026-12-03)

Panasz: a .web oldalak a projektmappában lévő (`../` hivatkozással elért, több oldal közös) képeit bizonytalanul
mutatták (villanás, hiányzó kép), és az oldaltérképen nem jelent meg azonnal a változás.

## Okok (kódból)

1. A képkészítés (`web-snapshot.js selfContained`) a le nem tölthető erőforrást szó nélkül kihagyta; a hiányos kép a
   böngésző tárába került (30 nap), az oldal változata (`WebScreenshot.pageVersion`) pedig csak az index fájl és a .web
   mappa módosítási ideje volt: a projektmappa képeinek, a CSS-nek, az almappák fájljainak változása nem látszott benne.
2. A bérletek (`_tn-assets/<bérlet>/…`) csak a memóriában éltek: szerver-újraindítás (minden frissítés) után a nyitott
   szerkesztő ablakai 404-et kaptak, a képkészítés kép nélkül futott le. A meglévő bérletet 8 órás korából is újra kiadta
   (a közel lejárt bérlet perceken belül megszűnt).
3. Minden válasz `no-store`: minden ébresztés és képkészítés újra letöltötte a közös képet.
4. Oldaltérkép: a bélyegképet a szerver rajzolja (a .web dobozban csak a pillanatkép vagy a mappa képe látszik), és amíg
   bárki bent van a lapon, a régi kép marad.

## Javítás

1. **Hiányos kép**: a `selfContained` számolja az átmeneti hibával (hálózati hiba, 5xx, 408, 429, lejárt bérlet:
   `X-ThinkNodes-Lease: expired`) kimaradt erőforrásokat (`missing`). A végleges hiány (404, jogosultság) nem számít.
   - saját előnézet: a hiányos kép látszik, de nem kerül a tárba; legfeljebb háromszor újrapróbálja (30 mp-enként);
   - a látott állapot képe: hiányosan nem készül (a doboz a saját előnézetet mutatja);
   - pillanatkép: hiányosan nem mentődik, hibaüzenet.
2. **Oldalváltozat**: a .web mappa teljes tartalmi ujjlenyomata (`WebScripts`, gyorsítótárazott hash) és a megfigyelt
   külső (`../`) függőségek (`WebDependencies`, `.web-dependencies.json`) mérete / ideje együtt.
3. **Tartós bérlet**: `WebPresentationSessions` fájlba írja a bérleteket (`.web-leases.json`, 0600); a bérlet használatkor
   meghosszabbodik (12 óra tétlenségig él), a süti 30 napos. A lejárt / ismeretlen bérlet 403 +
   `X-ThinkNodes-Lease: expired`.
4. **Gyorsítótár**: a nem HTML erőforrás `Cache-Control: private, no-cache` + `ETag` (méret, idő, inode), `If-None-Match`
   esetén 304. A HTML marad `no-store` (a `<base>` bérletenként más).
5. **Oldaltérkép**: ha a mentés megváltoztatja egy doboz pillanatképét (`webSnapshot`), a bélyegkép 3 mp múlva akkor is
   elkészül, ha valaki bent van a lapon.

## Nem változik

- A szerver továbbra sem kap kliens készítette előnézetet; az oldaltérkép .web dobozán a pillanatkép vagy a mappa képe
  látszik. A mappa `preview.png`-jének változása a lapot nem érinti (a következő lapmentésig a régi bélyegkép marad).
- A 200 erőforrás / 20 MiB korlát marad (a kimaradás itt végleges, újrapróbálás nem segít).
