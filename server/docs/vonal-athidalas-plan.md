# Vonalak áthidalása kereszteződésnél (jump lines) – terv

> **2026-12-12:** a derékszögű (`ortho`) vonaltípus, a szerveroldali útkereső (`LineRouting.swift`) és a
> `/api/route-lines` végpont megszűnt; a vezetés a böngészőben fut, csak Circuit vonalra (`docs/kliens-vezetes-circuit-plan.md`).
> Ez a dokumentum történeti.

Állapot: a döntések megvannak (2026-12-11), megvalósításra vár. Előzmény: `docs/vonalvezetes-plan.md` (derékszögű vonal, útkereső).

## Cél

Ahol két vonal keresztezi egymást, az egyik kis ívvel („híddal”) lépjen át a másikon, hogy látsszon: a vonal egyenesen
megy tovább, nem kanyarodik el és nem ágazik le. A minta (dbdiagram közösségi kérés képei): a vízszintes vonal a
kereszteződésnél fél körívvel emelkedik át a függőleges fölött; a másik ismert változat az ív helyett rövid rés.

Ami nem változhat: a pásztázás, a kijelölés és a mozgatás teljesítménye; a vonal logikailag egy vonal marad; a
szerveren nem fut JS.

## Javaslat röviden

- A híd **csak rajz**: a vonal adata, a végei és a töréspontjai nem változnak, az AI (MCP) továbbra is egy vonalat lát.
- Első körben **csak derékszögű vonalak egymás közti kereszteződésére** (ott a szakaszok vízszintesek és függőlegesek,
  a kereszteződés mindig merőleges és egyértelmű).
- **Mindig a vízszintes szakasz hidal át a függőlegesen** (a képen is így van): nem függ a rajzolási sorrendtől, két
  vonal közül pontosan az egyik kap ívet, és nem kell hozzá rétegsorrend.
- A hidak helyét **a szerver útkeresője számolja ki** az útvonalakkal együtt, és a vonalon tárolja (mint a
  töréspontokat). A két rajzoló csak kirajzolja őket – nem keres kereszteződést.
- **Nincs kapcsoló:** a derékszögű vonalak kereszteződése mindig ívet kap; rés-változat nincs.

## Miért tárolt pontok, és nem rajzoláskor keresett kereszteződés

| | Tárolt hídpontok (javasolt) | Rajzoláskor keresve |
|---|---|---|
| Teljesítmény a szerkesztőben | nulla többletmunka pásztázásnál és húzásnál; a vonal a saját adatából rajzolódik | minden derékszögű vonal rajza az összes többitől függ: egy vonal változása sok másik újrarajzolását váltja ki |
| A két rajzoló egyezése | egyszerű: ugyanazokat a pontokat rajzolják | a kereszteződéskeresést két nyelven kell pontosan egyformán megírni |
| Elavulás | ha egy vonal az útkereső nélkül változik, a híd a következő vezetésig rossz helyen maradhat | mindig friss |
| Adat | vonalanként néhány szám a fájlban | nincs |

Az elavulás ellen: a hidakat **minden vezetéskor az egész lapra** újraszámoljuk (olcsó: csak tengelyirányú szakaszok
metszése), nem csak az érintett vonalakra; és a szerkesztő minden olyan módosítás után kér vezetést, amely derékszögű
vonal alakját érinti (ez már így van: típusváltás, törlés, átkötés, dobozmozgatás).

## Adatmodell

- A vonalon új, nem kötelező mező: `hops` – a hidak középpontjai a lap koordinátáiban: `[[x, y], …]` (legfeljebb 64),
  csak `ortho` típuson. A `viaAt` szabálya rá is érvényes: ha a vonal mindkét vége ugyanannyival mozdult, a rajzoló a
  hidakat is eltolja.
- Más típusra váltva a `hops` a `via`-val együtt törlődik. Az MCP olvasáskor nem mutatja (az AI-nak nincs vele dolga).

## Számítás (LineRouting.swift)

A vezetés végén, a sávkiosztás után:

1. Minden derékszögű vonal végleges útja szakaszokra bontva (a kézi útvonalúak és a most nem újraszámoltak is).
2. Vízszintes × függőleges szakaszpárok metszése (rendezve, söprő vonallal: nagy lapon is gyors).
3. Híd a vízszintes vonalra kerül, **kivéve**:
   - a metszéspont bármelyik szakasz végétől (saroktól, vonalvégtől) kevesebb mint ív-sugár + sarok-lekerekítés
     távolságra van (ott T-csatlakozás vagy kanyar van, nem átmenő kereszteződés);
   - a két vonal ugyanannak a közös törzsnek (kötegnek) a tagja;
   - a pont a vonal nyílhegyének vagy feliratának helyére esne.
4. Egymáshoz túl közeli hidak (a párhuzamos vonalak 12 egységre futnak): a sugár úgy van megválasztva, hogy elférjenek
   egymás mellett (sugár = 5, a vonalvastagsággal nő, de legfeljebb a sávtávolság fele mínusz 1); ha mégsem férnek el,
   egy szélesebb, közös ív lesz belőlük.

Az eredmény a `/api/route-lines` válaszában új `hops` mezőként jön (vonal → pontok; az egész lapra), az MCP-nél a
mentés előtti újravezetés írja be.

## Rajz (Rendering.swift és geometry.js, egyezniük kell)

- **Ív:** a vonal útjába a hídpontnál félkör kerül (SVG `A` ívparancs): a vonal a pont előtt sugárnyival megáll, fél
  körívvel fölfelé átlép, és sugárnyival utána folytatódik. Az ív mindig fölfelé domborodik, a vonal haladási irányától
  függetlenül.
- Ugyanez az út megy a találati sávba, a kijelölés fényudvarába és az animált pötty pályájába, így azok is követik.
- Szaggatott és pontozott vonalon az ív ugyanúgy rajzolódik.
- **Húzás közben** a mozgó vonalon nincs híd (az ideiglenes alakon úgysem érvényes), elengedéskor az újravezetéssel
  együtt tér vissza. A nem mozgó vonalak hídjai a helyükön maradnak; ha a mozgó vonal alóluk elment, az elengedés
  utáni vezetés tünteti el őket.
- Közös tesztadat: a `Tests/Fixtures/wires.json` új esetei (ív, több híd egy szakaszon, eltolás `viaAt`-tal).

## Szerkesztő és MCP

- A vezetés válaszának `hops` mezője ugyanabban a visszavonási lépésben kerül a vonalakra, mint a töréspontok.
- Beállítás nincs: sem a szerkesztőben, sem az MCP-ben. Az MCP-nél a mentés előtti újravezetés írja be a hidakat; a
  `check_sheet` kereszteződés-számlálása változatlan.

## Lépések

| # | Tartalom | Kész, ha |
|---|---|---|
| 1 | Modell (`hops`), a két rajzoló (ív), közös tesztadat | kézzel beírt `hops` mindkét rajzolóban egyformán látszik; a `wires.mjs` és a Swift-tesztek zöldek |
| 2 | Hídszámítás az útkeresőben, `/api/route-lines` válasz, szerkesztő (alkalmazás, visszavonás), MCP-mentés, dokumentáció | a próbalapon a kereszteződések hidat kapnak, dobozmozgatás után frissülnek; egységtesztek a kivételekre |

## Döntések (2026-12-11)

1. **Melyik vonal hidal:** mindig a vízszintes szakasz.
2. **Hatókör:** csak derékszögű × derékszögű kereszteződés. A ferde vonalak (egyenes, íves, hullámos) kimaradnak.
3. **Kapcsoló:** nincs; a híd mindig rajzolódik (a meglévő lapokon az első újravezetés után jelenik meg).
4. **Forma:** csak ív; rés-változat nincs.
5. **Kézi útvonalú (MCP `via`) vonal:** ugyanúgy kap hidat (az útja adott, a híd csak rajz).

## Megvalósítás (2026-12-11)

Elkészült a fentiek szerint, ezekkel a pontosításokkal:

- **LowPerformance mód:** a szerkesztőben a hidak nem rajzolódnak (a vonal egyenesen megy át); a tárolt `hops` megmarad,
  a mód kikapcsolásakor a hidak azonnal visszajönnek. A szerver képeire (bélyegkép, megosztott lap) nem vonatkozik.
  Sebességben a nyereség csekély: a híd vonalanként néhány útparancs, külön elem és külön számítás nélkül.
- **Sugár:** `max(5, vonalvastagság)` (hopRadius mindkét nyelven).
- **Kivételek a számításnál:** a vízszintes szakasz végétől sugár + 10 (sarok-lekerekítés), a függőleges szakasz végétől
  10 távolságon belül nincs híd – így a kanyar, a csatlakozás és a doboznál lévő vég (nyílhegy) is kimarad; egy köteg
  tagjai között nincs. A felirat helyét a számítás nem nézi (a vonalban álló felirat a saját helyén megszakítja a vonalat).
- **Rajz:** `hopRun` (OrthoLine.swift, geometry.js): csak a ténylegesen rajzolt vízszintes szakaszra eső pont kap ívet;
  két túl közeli pontból az első marad. Húzás közben a megváltozott alakú vonalon az elavult pontok így maguktól kimaradnak.
- **Újraszámolás:** minden vezetéskor az egész lapra (`orthoHops`; `/api/route-lines` válasz `hops`, `Worksheet.writeHops`
  MCP-mentéskor). A szerkesztő akkor is kér vezetést, ha egy derékszögű vonal eltűnt (törlés, típusváltás).

## Kockázatok

- **Sűrű lap:** sok kereszteződésnél az ívek zajossá tehetik a rajzot, és kikapcsolni nem lehet; ezt az útkereső
  kereszteződés-büntetése enyhíti (kevesebb kereszteződés → kevesebb híd). Ha zavaró lesz, utólag kapcsoló tehető rá.
- **Elavult híd:** olyan módosítás, amely nem vált ki vezetést (pl. külső fájlcsere); a következő vezetés javítja, a
  „Derékszögű vonalak újravezetése” parancs azonnal.
- **Távoli nagyítás:** az 5 egység sugarú ív 20% alatt alig látszik; ez elfogadható (a vonal ott is folytonos).
- **Felirat a vonalban:** a felirat kivágása és a híd ne essen egybe – a számítás a felirat helyét kihagyja, de a
  felirat később változhat; a rajzoló a kivágáson belüli hidat nem rajzolja.
