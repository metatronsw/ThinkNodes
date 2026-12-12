# Vezetés és rendezés a böngészőben, Circuit vonaltípus – terv

Állapot: elkészült (2026-12-12). A derékszögű (`ortho`) típus azóta megszűnt, a régi lapokon beolvasáskor Circuit
vonal lesz; a Swift-egyezés (`route-core.json`) és a szerveroldali útkereső törölve. Három rész, ebben a sorrendben készült.

## 1. Amit megbeszéltünk (döntések)

- A vonalak automatikus vezetése és a dobozok rendezése a **böngészőben fut, háttérszálon**; a szerver ezeket a
  szerkesztőnek nem számolja tovább.
- Új vonaltípus: **Circuit**. Szakaszai vízszintesek, függőlegesek vagy 30° többszörösei; derékszögű törés nincs;
  ív most nincs. A sarok egy ferde szakasz, a vízszinteshez 60°-ban (a függőlegeshez 30°-ban).
- A Circuit vonal **hosszan is futhat ferdén**, nem csak a sarkot vágja le.
- A Circuit útkeresője **csak a böngészőben** van (a szerveren nincs párja).
- A **derékszögű vonal nem választható** (választó, parancs, MCP); a kódja marad, a böngészős átírása későbbre
  halasztva. A meglévő derékszögű vonalak a lap szerkesztőben való megnyitásakor **Circuit típusúvá válnak**, és az
  új útkereső vezeti őket.

## 2. Háttérszál (Web Worker)

Új fájlok a `Public` alatt:

- `layout-worker.js` – modul-háttérszál; üzenetek: `{id, kind: "route" | "arrange", request}` → menet közben
  `{id, progress: [kész, összes]}` → a végén `{id, result}` vagy `{id, error}`.
- `route-core.js` – a rácsos útkereső JavaScriptben (a `LineRouting.swift` párja).
- `arrange-core.js` – a dobozrendezés JavaScriptben (a `McpStyle.swift` `arrange` és a `McpOutline.swift` párja).
- `circuit-core.js` – a Circuit ferde szakaszai és kapui (3. pont).

A szerkesztőben (`editor.js`):

- `routeWires` és `arrangeLayout` a `fetch` helyett a háttérszálnak küld; a válasz alkalmazása (visszavonási lépés,
  mentés, szinkron a többi szerkesztővel) változatlan.
- **Jelzés**: az üzenetsávban „Vonalak vezetése… 120 / 400”, illetve „Dobozok rendezése…”, Megszakítás gombbal.
  A mostani 300 ms-os késleltetés marad (gyors számolásnál semmi nem villan).
- **Megszakítás**: a háttérszál leállítása (`terminate`) és új indítása – azonnali, a vonalak a mostani alakjukban
  maradnak.
- A háttérszál az első vezetéskor indul (nem a lap megnyitásakor), a modulok verziózott címmel töltődnek (`?v=`).
- A tartalombiztonsági házirend (`script-src 'self'`) a saját eredetű háttérszálat engedi, nem kell módosítani.

A szerveren:

- `/api/route-lines`, `/api/route-cancel`, `/api/arrange` **megmarad**, de a szerkesztő nem hívja (régi, még nyitva
  lévő szerkesztőlapok és az MCP miatt). Törlésükről később döntünk.
- Az MCP `arrange_sheet` a szerveren számol tovább. Az MCP `route_lines` Circuit vonalat nem vezet (4. pont).

Egyezés a szerverrel: a `Tests/Fixtures/route-core.json` (5 eset) és `arrange-core.json` (16 eset) a Swift-kód
rögzített válaszai; a `Tests/Editor/route-core.mjs` és `arrange-core.mjs` ehhez méri a JavaScript-példányt. A
próbaadatot a `ClientPortFixtures.swift` írja újra (`TN_PORT_FIXTURES`).

**A fagyás oka még nincs megmérve.** A szerkesztőben ma is van jelzés és Megszakítás gomb; hogy nagy lapon miért nem
jelenik meg, azt a háttérszálas változat elkészülte után egy rövid Chrome-méréssel nézem meg (a fő szál hosszú
feladatai vezetés és rendezés közben, 1000 dobozos lapon). Ha a fagyást nem a számolás, hanem az eredmény
kirajzolása okozza, az külön javítás, és szólok.

## 3. Circuit: az út

Két lépés, mindkettő a háttérszálon:

1. **Nyomvonal**: a rácsos útkereső (`route-core.js`) adja a vonal derékszögű vázát – dobozok kikerülése, sávkiosztás,
   közös törzs, közös elágazási oszlop. Téglalap alakú akadályok között minden átjárható rés derékszögű úton is
   átjárható, ezért a váz minden lehetséges utat megtalál.
2. **Ferdítés** (`circuit-core.js`): a váz minden sarkán a vonal a lehető leghosszabb ferde szakaszra vált.
   - A levágás a vízszintes szárból `a`, a függőlegesből `a·√3` (60°).
   - A levágás addig nő, amíg a ferde szakasz a dobozoktól és a többi vonaltól megtartja a távolságot, és új
     kereszteződést nem okoz.
   - Z alakú váznál (vízszintes – függőleges – vízszintes) a két sarok ferde szakasza összeér: a vonal
     **vízszintes – hosszú ferde – vízszintes** lesz, a függőleges szár eltűnik. Ez adja a nyomtatott áramkörre
     hasonlító képet.
   - U alakú váznál a két ferde szakasz nem érhet össze (hegyes csúcs lenne): rövid egyenes szár marad köztük.
   - Szűk helyen a levágás kicsi (legalább kb. 6 képpont), de derékszög ott sem marad.

Ez nem a rácstól független, szabadon ferdén kereső útkereső (az többszörös munka, és a kötegek, sávok hangolását újra
kellene kezdeni), de az eredménye ugyanaz: a vonal ott fut hosszan ferdén, ahol van rá hely. **Ha ennél többet
vártál a „valódi ferde útkeresőtől”, ezt a pontot beszéljük meg.**

Csak a 60°-os ferde szakasz készül most (ezt választottad). A 30°-os (lapos) szakasz a szabály szerint megengedett,
és később hozzáadható ott, ahol a 60°-os nem fér el.

### Tárolás

A vonal a derékszögű vázát tárolja, ahogy a derékszögű vonal (`via`, `viaAt`, `route`), mellé sarkonként a levágás
méretét:

- `cuts`: számok tömbje, a váz sarkainak sorrendjében (hiányzó érték: alap kis levágás).
- `hops`: a kapuk pontjai (ferde szakaszon is lehetnek).

Így a meglévő gépezet marad: a töréspontok eltolása doboz mozgatásakor, a kötegek, a felirat helye, a vonal
kettévágása csomóponttal.

### Rajz (szerkesztő és szerver, egyformán)

- `geometry.js` és `OrthoLine.swift` / `Rendering.swift`: új közös függvény a vázból és a `cuts`-ból a rajzolt
  töréspontokra; a levágás a szárak hosszához igazodik (ha a doboz elmozdult, és a szár rövidebb lett).
- A sarkok élesek (lekerekítés nincs).
- **Kapu**: a keresztező vonalon átlépő félkör, bármilyen irányú szakaszon. Mindig a vízszinteshez közelebbi vonal
  lép át a másikon.
- **Közös törzs**: a törzs egyszer rajzolódik, az ágak ferdén válnak ki belőle; pötty nincs. A kapcsolók ugyanazok
  (doboz: „Vonalak összefogása”, `/törzs`, vonalanként `/törzs be|ki|alap`), az automatikus szabály is (200 vonal
  fölött).
- A dobozba a vonal merőlegesen érkezik.
- Húzás közben a vonal ideiglenes, egyszerű alakot kap (kis levágásokkal), elengedéskor vezetődik újra – ahogy a
  derékszögű vonalnál.
- Kézi alakítás (szakasz elhúzása) az első változatban a vázon működik; ha a ferde szakaszokkal zavaró, szólok, és
  külön tétel lesz.

## 4. Circuit: a többi hely

- **Modell**: `ConnectionType.circuit`, `Connection.cuts` (Swift és `worksheet-json.js`, séma).
- **Szerkesztő**: típusválasztó (ikon, „Circuit” név), új vonal alaptípusa a kereső `/összeköt` parancsában Circuit;
  „Újravezetés” gomb és parancs; a derékszögű típus kikerül a választóból.
- **Megnyitáskor**: a lap `ortho` vonalai `circuit` típust kapnak, és egy teljes vezetés indul (szerkesztési joggal;
  csak olvasható lapon a régi rajz marad).
- **Parancsok** (`commands.js`): `/vonaltípus circuit`, `/összeköt` alapja; a `derékszögű` szó kikerül.
- **MCP**: `line: "circuit"` létrehozáskor és átállításkor; `line: "ortho"` hibát ad („jelenleg nem elérhető”).
  A `route_lines` Circuit vonalra nem számol utat: a vonal egyszerű alakban áll, amíg a lapot valaki a szerkesztőben
  meg nem nyitja – ezt a válasz és az útmutató kimondja. `line_bundle`, `bundle`, `on_line` Circuit vonalon is
  működik. `read_sheet` mutatja a típust.
- **Szerveres rajz** (bélyegkép, statikus lap, export): a Circuit a tárolt vázból és `cuts`-ból rajzolódik, kapukkal
  és közös törzzsel.

## 5. Tesztek

- JavaScript: `route-core.mjs`, `arrange-core.mjs` (egyezés a szerverrel), új `circuit.mjs` (nincs derékszög; minden
  szakasz 0° / 60° / 90° / 120°; a ferde szakasz nem metsz dobozt; Z váz egy hosszú ferde szakaszt ad; kapuk ferde
  szakaszon; köteg), `wires.mjs` és `gestures.mjs` bővítése, `commands.mjs`.
- Swift: a Circuit rajza megegyezik a szerkesztőével (közös próbaadat), modell oda-vissza, MCP (`circuit` elfogadva,
  `ortho` elutasítva).
- Böngészőben (Chrome, egy példány): háttérszál, haladásjelzés, megszakítás, megnyitáskori átváltás; a húzás
  indulásának késése (`chrome-dragdelay.mjs`), mert a vonalrajzot érinti.
- Próbalap: `projects/test/circuit/`.

## 6. Kockázatok és nyitott pontok

- **Két példány** az útkeresőből és a rendezésből (Swift a szerveren az MCP-nek, JavaScript a szerkesztőnek): minden
  változtatást mindkettőben meg kell tenni; az egyezést a próbaadat őrzi.
- **Sebesség**: a JavaScript-útkereső nagy lapon várhatóan a szerveres release buildhez hasonló vagy lassabb; a
  felület nem fagy, de a vezetés ideje nem lesz rövidebb. Gyorsítás (ritka gráf) külön tétel marad.
- **Időkorlát**: a szerver 20 másodperces korlátja helyett a háttérszálon nincs korlát (megszakítható, halad a
  számláló). Ha kell korlát, mondd meg, mennyi.
- **MCP-ből készült Circuit vonal** a szerkesztő megnyitásáig nem kerüli a dobozokat.
- **Régi, csak olvasható lapok** derékszögű vonalai derékszögűek maradnak, amíg szerkesztési joggal meg nem nyitja
  valaki.
- A kézi (elhúzott) derékszögű vonalak átváltáskor megtartják a kézi vázukat, kis levágásokkal.

## 7. Sorrend

1. Háttérszál + vezetés és rendezés átkötése, jelzés, megszakítás; mérés a fagyásról.
2. Circuit modell és rajz mindkét rajzolóban (kis levágásokkal), választó, parancs, MCP, megnyitáskori átváltás, a
   derékszögű típus kikapcsolása.
3. Ferdítés (`cuts`), kapuk ferde szakaszon, közös törzs ferde ágakkal.
4. Tesztek, próbalap, jegyzetek (`CHANGES.md`, `DONE.md`, `TODO.md`, `README.md`, útmutató).

## 8. Kiegészítés (2026-12-12): derékszög nincs, a felirat helyet kap

**Derékszög nincs** (a felhasználó kérése: „90° tiltott”). A ferdítés (`circuit-core.js`) sarkonként legalább 14-es
levágást ad; ha ekkora sehol nem fér el (dobozok, más vonalak), akkor a dobozokat kerülő legnagyobbat (több
kereszteződéssel, ezekre kapu kerül); ha az sem, a sarok a szár teljes szabad részét kapja: a ferde szakasz a
szomszéd sarokéval vagy a vég melletti rövid egyenessel ér össze, a fordulás így 30° / 60°. A nyílhegy nélküli vég
mellett csak a rajzoló rövid vége (4) marad egyenes, nyílhegynél a nyílhegy hossza; ha a szár ennél alig hosszabb,
a ferde szakasz a nyílhegyig ér. A köteg közös sarkán a tagok legkisebb levágása, de ha az 14 alatti, a szűk hely
legkisebbike. A még nem vezetett Circuit vonal (tárolt levágás nélkül) alap levágása 40 (mindkét rajzolóban).
Teszt: `Tests/Editor/circuit-core.mjs` (a rögzített lapokon nincs derékszögű fordulás, csak 0° / 60° / 90° / 120°).

**A vonal felirata** (a szerkesztő a kérésben küldi: `geometry.js wireLabelExtent` – szélesség, magasság, mód):
- vezetés (`route-core.js`, vonal `label`): a felirat a vonal leghosszabb szakaszára kerül; a sávkiosztásban ez a
  szakasz a felirat fél vastagságával (+4) távolabb áll a szomszédjaitól (ha a folyosó engedi, különben arányosan
  szűkül), és a más sávba került, túl közel futó párhuzamos szakaszokat a folyosójukon belül arrébb tolja;
- közös törzs: feliratos köteg elágazása a közös doboz felé tolódik, hogy az ágakon a felirat elférjen;
- ferdítés: a feliratos vonal leghosszabb szárán a felirat hossza (+16) egyenes marad, ha a derékszög nélkül elfér;
- rendezés (`arrange-core.js`, kérés `labels`: „forrás>cél” → méret): a fa és a rétegzett elrendezés szintjei között,
  a rácsban és a szétcsúsztatásnál a feliratos vonal két doboza között a felirat hossza + 48 hely marad (vízszintes
  felirat függőleges vonalon csak a magasságát kéri).
A Swift-vezetésben és -rendezésben (MCP) nincs párja; a rögzített esetekben nincs felirat, így az egyezés megmarad.
Teszt: `Tests/Editor/layout-labels.mjs`. Korlát: szűk folyosóban (két doboz között) a vonalak a felirattal sem
férnek távolabb egymástól.
