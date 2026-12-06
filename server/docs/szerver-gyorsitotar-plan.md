# Tartós gyorsítótár a főoldalhoz és az oldaltérképhez (terv, 2026-12-06; TODO „Oldaltérkép” 4. lépés)

## Helyzet

Nagy adatmappa (`Tests/Perf/make-structure.py`: 61 projekt, 1161 lap, 2610 fájl), release, 2026-12-06:
- főoldal 1,27 s, ennek ~75%-a a projektkártyák lapszámlálása (`childSheetCount`) és a `lastEdited` mappabejárás;
- nagy oldaltérkép 0,97 s, ennek ~25%-a a „nincs lapon” jelölés (`linkedFiles`).

Az olvasási menet (`WorksheetStore.scanning`) egy kérésen belül megjegyzi a mappák tartalmát, a lapneveket, a főlapokat és a fájlok dátumát. A kérések között nincs gyorsítótár: a lemez változása a következő kérésben látszik.

2026-12-06-i javítás: az útvonalak `isDirectory` jelzővel épülnek, a `stamp` `lstat`-tal megy, a létezés-vizsgálat a menetben megmarad. A `linkedFiles` debug buildben 337 → 158 ms (400 lap), és ugyanez gyorsítja a főoldalt és minden oldaltérképet. A számok release-ben újramérendők (`server-pages.py`).

## Cél

Ismételt kérésnél (változatlan adatmappa) a főoldal és a nagy oldaltérkép 100 ms alatt. Változás után az első kérés legfeljebb a mostani idő.

## Változásszám

- **Mappánkénti változásszám:** a tároló minden írásnál (lap, beállítás, fájl feltöltése / átnevezése / lomtárba tétele, mappa létrehozása / átnevezése) növeli az érintett mappa és minden őse számát.
  - Egy helyre kell bekötni: a `write(_:to:)` mellé a fájlműveletek közös pontjaira (`moveItem`, `removeItem`, `createDirectory` a tárolóban).
  - A projekt gyökerének száma így minden változást jelez.
- **Külső változás** (kézi másolás, `rsync`, a helyi fejlesztés szkriptjei): a szám nem tudja. Biztonsági háló:
  - minden gyorsítótár-bejegyzés legfeljebb N másodpercig él (pl. 30 s);
  - mellette a projekt gyökérmappájának és közvetlen almappáinak `mtime`-ja is a kulcs része (olcsó, egy `stat` mappánként).
  - Az éles szerveren a változások mind a tárolón át mennek.

## Mit tárolunk

1. **Projektkártya-adatok** (`childSheetCount`, `lastEdited`, projektkép dátuma) projektenként, a projekt változásszámával. A főoldal jogosultság szerinti szűrése (`accessLocked`) maradhat kérésenkénti, mert olcsó.
2. **Fájlhasználat** (`linkedFiles`, és a `usageLocked` / `webUsage` alapja): projektenként egy index `lap → [(mappa, fájlnév vagy azonosító)]` és `.web hivatkozás → [lap, doboz]`. Változáskor csak a megváltozott lap sora számolódik újra (a lap `stamp`-je szerint). Ezzel a `usageLocked` ritkítása (TODO „Teljesítmény”) is megoldódik.
3. **Kész oldaltérkép-HTML részei:** a fa és a kártyák HTML-je mappánként, kulcs: mappa + jogkör (admin / tag / vendég / jelszóval feloldott) + változásszám. A csevegés, a jelenlévők és a Log-jelvény nem kerül bele (azok élők).

## Lépések

1. **Mérés release-ben** a 2026-12-06-i javítás után (`server-pages.py --runs 7`); ha a főoldal 0,5 s alá ment, a 3. pont ráér.
2. **Változásszám** a tárolóban, egységtesztekkel: minden író művelet után nő; a menet (`Scan`) eldobása ugyanott.
3. **Fájlhasználati index** (2. pont): a `linkedFiles` és a `usageLocked` erre áll át; teszt: átnevezés, lomtár, új doboz, másik projektből használt fájl.
4. **Projektkártya-adatok** (1. pont).
5. **Oldaltérkép HTML-darabjai** (3. pont), utoljára. Ez a legkockázatosabb, mert a jogkör szerinti változatok kulcsa könnyen hiányos.
6. **A fa lapozása nagy projektnél** (sok almappa): külön lépés, a fa lenyitásakor kérés (`/api/folder-tree/…`), szkript nélkül a mostani teljes fa.

## Kockázatok

- **Elavult adat jogváltozás után:** a jogkör a kulcs része legyen. A projekt jogainak változása (`onProjectAccess`) a projekt teljes gyorsítótárát dobja.
- **Memória:** 1000+ lapnál az index kicsi (laponként néhány fájlnév); a HTML-darabok mérete korlátozandó.
