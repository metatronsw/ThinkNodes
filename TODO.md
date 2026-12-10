Jelölés – minden tétel ezzel kezdődik:
+ csak kézzel, a felhasználó tudja ellenőrizni (pl. valódi Google-fiók, éles szerver, Safariban szemmel)
- AI által megoldható vagy ellenőrizhető
* mindenképpen megbeszélendő (döntés, igény, terv)

# Teljesítmény

# .web képek szerveres raszterezése (HeadlessChrome)
- A „Rendering…” felirat mutassa, ha a kép a szerveren sorban vár (3. döntés: a negyedik projekt vár); most csak a felirat látszik a válaszig (`server/docs/szerver-raszter-plan.md`).

# Oldaltérkép

# Görgethető dobozok: szinkron, mentés, Safari-lassulás (felhasználói visszajelzés, 2026-12-05, 1.33 után)
A vonal helye a teszt.json dobozban (`test/gorgetes/weblap`, `2bb3d71719d36fb034086ad7924d34dc`) a két böngészőben már pixelpontosan egyezik – ez rendben van.

# FILE KEZELÉS
Több lap egy mappában, vászontól független fájlok (files ág, minden szakasz kész 2026-11-29):

Közös fájlok / .web / lomtár – hátralévő (2026-11-23):

# Kódszínezés (server/Sources/ThinkHighlight) és dobozon szerkesztés


# Teljesítmény (PERF.md „Betöltés és szerver – 2026-11-25”)




# Struktúra-konténer (Public/structure-boxes.js)
* JSON Schema (`json` ág, `server/docs/json-schema-plan.md`): a 8. fejezet kérdései (mértékegység a szabálysorban, a nyilak feliratának nyelve, konténer kötelezőségének szerkesztése, a gyökér `closed` jele, szabálydoboz).
- JSON Schema: az első visszaíráskor a fájl egységes behúzásra formázódik; lehetőség: formátumtartó, szövegszintű módosítás (csak az érintett sorok cseréje).
- JSON Schema: a csak szabálysorában átírt / kiürített doboz szövege a következő generálásig úgy marad; lehetőség: a doboz szövegének helyreállítása írás nélkül is.
- JSON Schema: további validációs jelzések (a terv 4. fejezetének ötletei): szabálydoboz, `minProperties` / `propertyNames` / `patternProperties`, leírás buboréksúgóban, érvényesítés élő adaton.

# Konténer – szöveg körbefuttatása


# GYORS ESZKÖZÖK

# Fordítási idő: modulok szétszedése (2026-12-10)
- Terv a `ThinkCore` `Model.swift` (4900 sor) bontásáról / részben külön modulba tételéről (`server/docs`, `-plan.md`); a bontás csak a terv jóváhagyása után (döntés 2026-12-10).
* A `ThinkNodes` modul további szétszedése (`Server.swift`, `Collaboration.swift`): döntés 2026-12-10: előbb csak az MCP modul válik le, a többiről a mért nyereség után döntünk.
Release-ben a Swift egy modult egyetlen menetben (WMO) fordít, gyakorlatilag egy magon, és egy sor változása az egész modult és a ráépülőket is újrafordítja; a 32 magos szerveren a magok nagy része eközben áll.
- Az MCP szerver külön modulba (pl. `ThinkMCP`): `Mcp.swift`, `McpAccess.swift`, `McpGuide.swift`, `McpOutline.swift`, `McpStyle.swift`, `McpTable.swift`, `McpWeb.swift` (kb. 4400 sor) – így az MCP és a szerverréteg külön, egymással párhuzamosan fordul, és az egyik változása nem fordítja újra a másikat. Előtte felmérni, mit használ a `Server.swift`-ből (útvonalak, hozzáférés, közös szerkesztés), és ezeket `package` láthatóságú felületen elérhetővé tenni.
Mérés 2026-12-10, fejlesztőgép (i5, 4 mag, Swift 6.0.3), release-fordítás modulonként: ThinkRender 100 mp, ThinkCore 106 mp, ThinkNodes 172 mp (egymás után futnak, kb. 6,5 perc). A ThinkNodes-ban a típusellenőrzés csak kb. 16 mp, a többi optimalizálás és kódgenerálás: ott a modulok szétszedése segít. (A lassú kifejezések javítva, lásd `DONE.md`.)
- Következő lassabb kifejezések (egyenként 0,4–0,9 mp típusellenőrzés): `StaticBoxes.swift` `chartRows`, `Rendering.swift` `borderPoint`; javítás: kiírt típus, részkifejezések külön `let`-be.

# MCP szerver (`mcp` ág, `server/docs/mcp-plan.md`)
+ A bővített eszközkészlet próbája Codex-szel / Claude Code-dal: doboz stílusa (betűméret, animáció, hely), vonalak jelentése (szaggatott, vastag), az öt elrendezés szemmel (főleg a játékos és a sugaras), kép feltöltése a feltöltési címmel, Log- és Chat-írás.
+ A `view_sheet` képe valódi klienssel: megkapja-e és használja-e az AI az ellenőrzéshez; éles szerveren van-e `rsvg-convert`.
+ Próba webes klienssel (claude.ai / ChatGPT) a tokenes címmel: `/projekt/?mcp=<token>`.
+ Éles szerveren: az MCP bekapcsolása (Fiókom → AI-hozzáférés, admin), elérés HTTPS-en kívülről.
* OAuth 2.1 (a terv 8. fejezete): döntés 2026-12-09: csak akkor készül el, ha egy webes kliens a tokenes címet nem fogadja el (előbb a próba).
+ A témák AI-nak szóló egymondatos jellemzéseinek átnézése (`McpStyle.swift`, `McpThemes.notes`): jól írják-e le a hangulatot; és a stílusútmutató (alakok, színek jelentése) egyezik-e azzal, ahogy te használod.
- Táblázat letöltése CSV-ként a szerkesztő helyi menüjéből (értékek pillanatképe, képletek nélkül): a szerveroldal kész (`GET /api/table-export/<lap>?name=<x.tntable>&format=csv`, választható `&range=`), a menüpont hiányzik.
+ Az új dobozalakok (letört sarkú, levágott jobb alsó sarkú, trapéz, kapszula) és a hullámos vonal szemmel a szerkesztőben: arányok (letörés mérete, hullám sűrűsége és magassága), szövegterület, kijelölés, vázlatos és terminál téma, vastag hullámos vonal.
+ Az új MCP-eszközök próbája valódi klienssel: táblázat és grafikon (`write_table`, `add_chart`), fájl / weboldal átnevezése és lomtára (`manage_file`), `move_folder`; az „AI” jelzés szemmel a Chatben, a Logban és az oldaltérképen; a `render_web` olyan projektben, ahol a szerveres raszterezés engedélyezett (a `view_sheet` képén látszik-e a weboldal; éles szerveren van-e `dwebp`).
+ Fájlok és weboldalak próbája valódi klienssel (`server/docs/mcp.md`): képek ZIP-ben, megosztott fájl másik lapon, weboldal írása és doboza (élő, passzív), nyíl a weboldal gombjára, publikussá tétel; a `guide` szövegének átnézése.
- Az `arrange_sheet` a zárolt dobozokat is elmozdítja, és a szabad végű vonalak a helyükön maradnak: döntés után igazítani.
- Tömörebb fa (a részfák összetolása), rétegzett elrendezés körkörös folyamatokhoz.

# Példány (instance) dobozok (`server/docs/instance-plan.md`)
+ Példány dobozok próbája szemmel (Chrome, Safari). Géppel ellenőrizve (2026-12-09): két Chrome-felhasználó (`node Tests/Perf/chrome-instances.mjs`) és Safari + Chrome (`python3 -u Tests/Perf/safari-instances.py`) a `test/peldany` lapon – Shift + Alt + húzás, Alt + húzás, menügomb, közös szöveg és méret, törlés utáni újraszámozás, visszavonás, más által fogott példány, leválasztás, újratöltés. Szemmel nézendő: a sorszám és a megjegyzés kinézete, a figyelmeztetés szövege.
- Példány dobozok: még nem próbált esetek böngészőben: szín / alak / animáció módosítása a helyi menüből, csoportos Shift + Alt + húzás (több doboz, konténer), példány konténerben.
+ Példány dobozok: teljesítménymérés a próba után (`chrome-dragdelay.mjs`, `chrome-type.mjs` példányokkal teli lapon); előtte szólni kell.

### MCP: félretett fejlesztések és javítások (2026-12-10)
- Üres lap létrehozása MCP-ből: a `create_sheet` dobozok (`nodes`) nélkül is hozza létre a lapot (döntés 2026-12-10: igen).
- „Folyamatban” állapot a Log feladatainál (döntés 2026-12-10: új állapot, ember is állíthatja): az AI a feladat felvételekor beállítja, a többi AI a `tasks` listájában nem kapja meg; a Log felületét is érinti.
- Mermaid bemenet a lap létrehozásához (döntés 2026-12-10: kell): az AI Mermaid-folyamatábrát ad, a szerver saját értelmezővel (JS nélkül) dobozokká és vonalakká alakítja (`server/docs/mcp-mas-programok-plan.md`).
- Lap exportja szövegként az AI-nak (döntés 2026-12-10: kell): a lap tartalma egy darabban, vázlat / Markdown formában.
* A tanulmány többi javaslata nem készül el (döntés 2026-12-10): törlő eszközök kapcsolója és napi keret tokenenként, MCP Apps. Ha később mégis kell, újra megbeszélendő.
+ Éles próba: a `FlexPont/Adatmodell` lap ismétlődő kódjainak példánnyá tétele (`read_sheet` `duplicates`, majd `edit_sheet` `update` `instance_of`, előbb `dry_run`).
+ Szemmel megnézni: a név és a megjegyzés színe sötét / világos konténerben, konténerből kilógó doboznál (szerkesztő és szerveres kép).
- Oldalt kilógó doboz neve / megjegyzése: a sor egy színt kap (a doboz közepe dönt), a kilógó fele rosszul olvasható lehet; megoldás csak szövegkörvonallal volna (rajzolási költség).
+ Húzásindulási mérés (`chrome-dragdelay.mjs`) a soronkénti névszín után.
- Új doboz meglévő konténerbe (`add_to_sheet` `inside`): az elhelyezés egyszerű (a meglévő tartalom alá); élő szerveren nincs kipróbálva.
- Példány-doboz sorszámára rárajzolódik a felülről érkező vonal nyílhegye (`BUGS.md`).

### MCP: Log-feladatok (2026-12-09)
+ Valódi klienssel (Claude Code / Codex) kipróbálni: feladat felvétele a Logból, jelentés, elvégzettre állítás, visszakérdezés.
