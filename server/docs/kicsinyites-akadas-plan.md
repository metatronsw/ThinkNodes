# Kicsinyítés és a nagyítás utáni pásztázás akadása – okok és megoldási javaslatok (terv, 2026-12-14)

**Állapot (2026-12-14):** az 1. és a 2. javaslat elkészült (`editor.js applyLod`, app.css `[data-lod]`, kapcsoló
`tnPerf.lod`); mérés: PERF.md „Kicsinyítés: részletességi szintek és képszintek – 2026-12-14”. A p1000-en Safariban a
vonalréteg a fő költség (lent, „Új eredmény”).

A felhasználó jelzése (2026-12-14): a kicsinyítés (zoomOut) képek nélküli lapon is akadozik, és a nagyítás utáni első
pásztázások is, pedig nincs kijelölés és animáció. A fő ok tehát nem a képekben van (a képek méretszintjei –
`kepvaltozatok-plan.md` – csak a képes lapok részét javítják).

## Hogyan rajzol most a szerkesztő (a „dom” rajzoló)

- A lap egyetlen nagy világrétegben áll (`.world` → `.world-shift`), HTML- és SVG-elemekből (doboz: SVG-alak + HTML-szöveg,
  vonal: SVG-útvonal, jelölők, feliratok).
- **Mozdulat közben** (pásztázás, nagyítás) a böngésző a már lefestett réteget csak eltolja / nagyítja a GPU-n
  (`.world-shift` mátrixa) – ez olcsó, amíg nem kell új képpontot festeni.
- **A nézet rögzítésekor** (nyugalomban, `commitView`; görgőnél 400 ms szünet után) a világ az új léptéken újrarajzolódik:
  a látható terület minden eleme újra lefestődik. Ennek ára a látható elemek számával és festési árával arányos.
- **Safariban kicsinyítés közben** is van rögzítés: ha a mozdulat a rögzített lépték felére kicsinyít
  (`tnPerf.recommit`, alap 0,5), a világ új léptékre rögzül (PERF.md 2026-12-08: enélkül minden további lépés 110–250 ms
  volt). 500%-ról 20%-ra kicsinyítve ez kb. négy teljes újrarajzolás a mozdulat közben – **ezek a kicsinyítés akadásai**.
- **A nagyítás utáni első pásztázás:** a rögzítés előtt a réteg még a régi (nagyobb) léptéken van lefestve; a pásztázás
  feltáruló részeit Safari ezen a nagyobb léptéken festi le, aztán kicsinyíti – kicsinyítés után ez a szükségesnél
  sokszor több képpont. Ha a pásztázás után jön a rögzítés, az még egy teljes újrarajzolás.

## Mi drága a festésben (eddigi kizárásos mérések, Dark lap, Safari)

| Ami látszik | A kicsinyítés első lépése | Rögzítés nyugalomban |
|---|---|---|
| Minden | 243–259 ms | 161–163 ms |
| Képek nélkül | 62 | 32 |
| A dobozok HTML-tartalma (szöveg) nélkül | 57 | 27 |
| Csak dobozok (vonal nélkül) | 253 | 171 |
| Csak vonalak | ≤ 47 | – |
| Üres világ | ≤ 24 | – |

Vagyis a dobozok tartalma (szöveg, kép) a legdrágább; a vonalak és a keretek olcsók. Kis nagyításon a szöveg úgysem
olvasható – ott rajzolni pazarlás.

## Javaslatok (a várható haszon / munka sorrendjében)

### 1. Részletességi szintek (LOD) – egyszerűsített rajz kis nagyításon *(javasolt első lépés)*

Ahol a szöveg a képernyőn olvashatatlanul kicsi (pl. a betű kisebb 4–5 képpontnál), ott ne rajzolódjon: a doboz tartalma
helyett szürke „sorcsíkok” vagy semmi; árnyék, szűrő, üveghatás, vonalfelirat, nyílhegy egyszerűsítve vagy elhagyva; a
kép helyén a kis szint vagy az átlagszín (már kész).

- Megvalósítás: a világ egy jelzőt kap (`data-lod="far"` / `"mid"`), a stíluslap ennek alapján rejti a részleteket
  (`content-visibility: hidden` a szövegen: nem festi, nem rendezi). A jelző csak a nézet rögzítésekor vált, a
  szinthatáron ingadozásgátlóval.
- Várható hatás: a kizárásos mérés szerint a szöveg nélküli festés a teljes ár ~¼-e – a kicsinyítés közbeni
  újrarögzítések és a rögzítés is ennyivel olcsóbb. Képek nélküli lapon is.
- Munka: kicsi–közepes (stíluslap + a jelző kezelése), kockázat kicsi.

### 2. Egyszerűsített rajz mozdulat közben, végleges rajz türelmi idő után *(a felhasználó ötlete)*

Kicsinyítő mozdulat alatt a világ mindig az egyszerűsített (LOD) rajzzal fusson, a teljes rajz csak akkor, ha a
mozdulat után türelmi idő telt el (pl. 600 ms, nincs újabb nagyítás vagy pásztázás). Az 1. ponttal együtt: a mozdulat
közbeni újrarögzítések olcsók, a drága teljes rajz egyszer, nyugalomban történik – és elmarad, ha addig új mozdulat jön.
A nagyítás utáni pásztázás is az olcsó rajzzal fut.

- Hátrány: a teljes rajzra váltás nyugalomban egy (rövid) ugrással jár (szöveg megjelenik); ha épp akkor kezd pásztázni,
  az akadás ott lehet – ezért a váltás is halasztódjon minden mozdulatnál (mint most a rögzítés).

### 3. Előre megrajzolt áttekintő kép („cache-elt csempe”) *(a felhasználó ötlete)*

A lap egészéről (vagy 2–3 léptékről, mint a térképek csempepiramisa) előre kész bitkép; kis nagyításon mozdulat közben
csak ez az egy kép nagyul / mozog (GPU-n, ingyen), a DOM-világ rejtve. Nyugalomban vissza a DOM-ra (vagy nagyon kis
nagyításon maradhat a kép).

- Előny: a legsimább kicsinyítés, a lap méretétől függetlenül.
- Hátrányok: a képet minden változásnál frissíteni kell (saját szerkesztés, más felhasználó mozgatása – addig elavult);
  a kijelölés, a mozgó elemek, a futó animációk nem látszanak rajta; elkészítése a szerveren (a bélyegkép rajzolója,
  ~0,4 s + méret) vagy a böngészőben (lásd 4.).
- Munka: közepes–nagy. A 4. pont ugyanezt adja frissítési gond nélkül.

### 4. Vászonrajzoló (canvas, később WebGL) kis nagyításon *(a legerősebb, a legtöbb munka)*

Egy küszöb (pl. 35%) alatt a DOM-világ rejtve, helyette egyetlen `<canvas>`, amely a modellből közvetlenül rajzol:
dobozok kitöltött (lekerekített) téglalapként, vonalak törött vonalként, képek a 64–128-as szintből vagy átlagszínnel,
szöveg csíkként. Ez az OpenGL/Metal-szerű út: minden képkocka teljes újrarajzolás, de pár ezer téglalap néhány ms.

- Előny: a kicsinyítés és a pásztázás kis nagyításon a lap méretétől szinte függetlenül sima (p1000-en is); élő
  (a modellből rajzol, nincs elavulás); a mostani rács és egérmutatók már így mennek.
- Hátrány: második rajzoló, amelynek a küszöbön a DOM-rajzzal „össze kell illenie” (a váltás látszik, áttűnéssel
  enyhíthető); a kattintás, kijelölés, húzás kis nagyításon a modell szerinti találattal (részben megvan).
- Munka: nagy (több fázis).

### 5. Darabolt, fokozatos rögzítés

A világ térbeli darabokra (pl. 2048 × 2048 egységes négyzetekre) bontva, darabonként saját rétegben; a rögzítés nem
egyetlen képkockában festi újra az egészet, hanem darabonként, több képkockán át, a nézet közepétől kifelé – és
megszakad, ha mozdulat indul. Így nincs egy nagy, 100–250 ms-os képkocka, csak több kicsi.

- Előny: minden nagyításon és minden lapon segít, a rajz nem változik.
- Hátrány: több réteg (memória), a darabok határán átnyúló elemek (vonalak) kezelése; Safariban a sok réteg saját ára.
- Munka: közepes–nagy.

### Kisebb, kiegészítő lépések

- A `tnPerf.recommit` arányának hangolása az 1. ponttal együtt (olcsó rajzzal gyakrabban is rögzíthet, kisebb lépésekben).
- A rögzítés halasztása görgő után is minden mozdulatnál (pásztázás indulása) – a lenyomásnál már megvan.
- A drága díszítések (szűrős árnyék, üveghatás, `foreignObject`) mérése témánként (Liquid Glass a legdrágább).

## Javasolt sorrend

1. **Kizárásos mérés** a felhasználó képek nélküli lapján (`safari-human.py`, `TN_CSS`-sel: szöveg rejtve, árnyék / szűrő
   rejtve, keretek rejtve) – kiderül, ott mi a fő költség (kb. 5 perc, a felhasználó jelzésére).
2. **LOD (1.) + halasztott teljes rajz (2.)** – várhatóan a legnagyobb nyereség a legkevesebb munkával.
3. Mérés (`safari-human.py`, `chrome-human.mjs`); ha kis nagyításon nagy lapon (p1000) még mindig akad: **vászonrajzoló
   (4.)**, vagy ha minden nagyításon: **darabolt rögzítés (5.)**. Az áttekintő kép (3.) helyett a 4.-et javaslom (nincs
   elavulás).

## Új eredmény a mérés után (2026-12-14)

A p1000 lapon Safariban a pásztázás és a kicsinyítés főszálidejét szinte teljesen a vonalréteg adja (rejtve: 971 → 0 ms/s),
de nem a vonalak egy-egy része és nem a találatvizsgálat.

**Megoldva (2026-12-14):** az ok a vonalanimáció – minden lépése a vonal befoglaló téglalapját festette újra a teljes
tartalommal. Az animált részek külön, legfelső rétegbe kerültek (`tnPerf.animLayer`, Safariban alapból „auto”: legfeljebb
10% animált vonalnál); mérés: PERF.md „Safari: a vonalanimáció a teljes lapot festette”. Döntés (2026-12-14, felhasználó): így marad alapnak (Safari „auto”, Chrome ki). Az alábbi lépésekre egyelőre nincs
szükség (a darabolás nem kell; a sample megvolt):

1. `sample` a Safari tartalomfolyamatán pásztázás közben: mit csinál a festés a vonalrétegen.
2. **A vonalréteg térbeli darabolása** (pl. 4096 egységes négyzetek, darabonként külön SVG): egy új csempe festésekor csak a
   darab vonalait kell bejárni. Kockázat: a darabhatáron átnyúló vonalak (a vonal abba a darabba kerül, ahol a közepe van,
   a darab rétege túlnyúlhat); Chrome-ban több réteg – a húzás indulását mérni kell (`chrome-dragdelay.mjs`).
3. Kis nagyításon (LOD 2) egyszerűbb vonalrajz: egyenes szakaszok a görbék helyett, nyílhegy nélkül.

**A dobozmozgatás és a 3–5. javaslat:** a 3. (áttekintő kép) és a 4. (vászonrajzoló) csak egy nagyítási küszöb alatt él,
a szokásos nagyításon a húzást nem érinti; kis nagyításon viszont a húzáshoz vissza kell váltani a DOM-rajzra (egy
újrafestés a lenyomáskor – késleltetné az indulást), vagy a vásznon kell megvalósítani a húzást. Az 5. (darabolt rétegek)
minden nagyításon él: a húzott doboz rétegének keletkezése Chrome-ban a rétegek számával drágul (PERF.md: p1000 ~37 ms) –
mérés nélkül nem vezethető be.

## Elvetve (2026-12-14, a felhasználó döntése)

A 3. (előre megrajzolt áttekintő kép / szintenkénti csempék – a kerek nagyítási szintekkel előre megfestve is), a 4.
(vászonrajzoló), az 5. (darabolt, fokozatos rögzítés) javaslat és a vonalréteg térbeli darabolása nem készül el. Indok: a
mért fő akadásokat az 1–2. javaslat, a képszintek és az animációs réteg megszüntette; a csempék minden szerkesztésnél
elavulnak, a kijelölés és az animáció nem látszik rajtuk; a vásznas rajzoló második rajzoló, és kis nagyításon a dobozhúzás
indulását késleltetné; a darabolás oka (a vonalréteg költsége) az animációból jött, a több réteg pedig Chrome-ban a húzás
indulását lassítaná.

## Szöveg helyett vonalak (2026-12-15, `tnPerf.textLines`, alap: `"commit"`)

A felhasználó kérése: kicsinyítés közben csak a dobozok rajzolódjanak, a szöveg helyén soronként egy vonal, a szöveg csak
nyugalomban; bizonyos távolságból nyugalomban is csak a vonal, mint a bélyegképen.

- Dobozonként egyetlen útvonal (`Public/text-lines.js`), a bélyegkép-rajzoló sávjaival egyező alakban; a `data-lod` mutatja.
- `"start"` (`true`): a kicsinyítés 3%-ánál egyszer rögzít, egy olcsó újrafestéssel; `"commit"`: csak a Safari mozdulat
  közbeni újrarögzítésekor vált, külön festés nélkül.
- Távolról (36% alatt, 24-es betűtől 18% alatt) nyugalomban is sáv. Eddig ott a szöveg helye üres volt.
- A doboznév, a megjegyzés és a képfelirat is sávot kap. A vonalfelirat és a fájlnév sáv nélkül tűnik el, mozdulat közben
  az árnyék és a fény is. A táblázat, a GitHub-címke és a saját kijelölésű doboz rajza nem változik.

Mérés (a felhasználó jelzése után): `TN_FRONT=1 python3 -u Tests/Perf/safari-human.py` a Dark munkalapon, három változat:
`{}`, `{"textLines":"start"}`, `{"textLines":"commit"}`. Amit nézni kell: zoomStep, zoomOut, panAfter és rest; a `"start"`
kockázata a kicsinyítés elején fizetett külön újrafestés.

**Eredmény (2026-12-15, Safari, `dark/dark`, 2 kör, 1-es mag, változatonként két futás oda-vissza sorrendben; a két futás
átlaga):**

| Szakasz | mutató | ki | `"start"` | `"commit"` |
|---|---|---|---|---|
| zoomStep (lépcsős kicsinyítés) | akadás ms/s | 330 | 411 | 326 |
| | főszál ms/s | 443 | 558 | 431 |
| zoomOut (nagy kicsinyítés) | akadás ms/s | 177 | 155 | 171 |
| | 50 ms fölötti képkocka | 7,5 | 2,5 | 7 |
| panBack | főszál ms/s | 49 | 65 | 59 |
| rest (nyugalom, a szöveg visszajön) | akadás ms/s | 63 | 74 | 68 |
| | főszál ms/s | 90 | 114 | 110 |

A pásztázás, a `pan500` és a `panAfter` nem változott. A `"start"` a nagy kicsinyítést simítja, de a lépcsősnél a külön
újrafestés többe kerül, mint amennyit a szöveg elhagyása megtakarít. A `"commit"` gyorsulást nem hoz, nyugalomban kicsit
drágább. A távoli szöveget a részletességi szintek (`lod`) már eddig sem rajzolták ki, ezért kicsi a nyereség. A Dark lapon
kevés a szöveg (2 szöveges doboz, 129 név és felirat); szöveges lapon (p1000) nincs mérve.

**Döntés (2026-12-15, a felhasználó):** a `"commit"` az alap, a látvány miatt. A méréshez képest szűkült: mozdulat közben is a
részletességi szintek küszöbei érvényesek (60 / 30%), így csak a távoli nézetben látszik sáv – a mért változat Safariban az
újrarögzítéskor bármely nagyításon váltott. A `"start"` kapcsolóval érhető el.

**A húzás indulása a sávokkal (2026-12-15, `chrome-dragdelay.mjs`, fej nélküli Chrome valódi GPU-val, 2× képpontsűrűség;
teljes nézet, változatonként 4 futás × 8 húzás, váltott sorrendben; lenyomás → mozduló doboz, futásonkénti mediánok):**

| Lap | sávokkal | sávok nélkül |
|---|---|---|
| p1000-alap (990 látható sáv) | 61 · 61 · 63 · 65 ms | 59 · 60 · 62 · 62 ms |
| dark-alap | 29 · 30 · 30 · 30 ms | 30 · 30 · 30 · 30 ms |

Dark: nincs különbség. p1000: átlagosan ~2 ms, kevesebb mint egy képkocka (17 ms), a futások szórásán belül. Egy-egy kiugró
húzás (119, illetve 63 ms) mindkét lapon az első, sávos futásban volt, a későbbiekben nem ismétlődött.

**Ugyanez Safariban** (p1000-alap teljes nézet, változatonként 4 futás × 4 húzás, váltott sorrendben; lenyomás → a második
képkocka): medián 25 ms sávokkal, 24,5 ms nélkülük; átlag 29 és 27 ms. Egy képkockával késett (41–46 ms) 16-ból 4 húzás
sávokkal, 2 nélkülük – ennyi mérésből ez nem különbség. Húzás közben mindkettő 60 fps.

## Korábbi léptékváltás kicsinyítéskor, Safari (2026-12-15, `tnPerf.recommit` 0,5 ↔ 0,7)

`safari-human.py dark/dark`, 2 kör, 1-es mag, változatonként két futás (0,5 · 0,7 · 0,7 · 0,5), a két futás átlaga:

| Szakasz | mutató | 0,5 (alap) | 0,7 |
|---|---|---:|---:|
| zoomStep | leghosszabb képkocka | 138 ms | 92 ms |
| | akadás ms/s | 321 | 294 |
| zoomOut | leghosszabb képkocka | 89 ms | 51 ms |
| | akadás ms/s | 190 | 105 |
| | 50 ms fölötti képkocka | 7,5 | 0,5 |
| panBack (kicsinyítés utáni pásztázás) | leghosszabb képkocka | 71 ms | 30 ms |
| | akadás ms/s | 42 | 12 |
| panOut, panSlow, pan500 | akadás ms/s | 25 · 21 · 9 | 27 · 23 · 8 |
| rest (nyugalom) | leghosszabb képkocka | 114 ms | 127 ms |
| | akadás ms/s | 60 | 75 |

A zoom és a kicsinyítés utáni pásztázás javult, a többi pásztázás nem változott, a nyugalmi rögzítés kicsit drágább.

**Nagy lapon ront** (`test/kicsinyites/p1000-alap`, ugyanígy mérve):

| Szakasz | akadás ms/s: 0,5 | 0,7 |
|---|---:|---:|
| zoomStep | 554 | 600 |
| zoomOut | 370 | 425 |
| panBack | 97 | 105 |
| panAfter | 169 | 185 |
| rest | 112 | 89 |

Itt minden váltás ~85–115 ms, és 0,7-nél több van belőle. **Az alap 0,5 marad.** Lehetőség: 0,7 csak akkor, ha kevés doboz
látszik (mint a `liftLimit` 150-es határa) – nincs elkészítve.

## Húzás közvetlenül kicsinyítés után – nyitott (2026-12-15, Safari, p1000-alap, `safari-zoomdrag.py`)

Lenyomás → első képkocka, amelyen a doboz elmozdult, medián ms (`recommit` 0,5):

| Megállás | 2 mp nyugalom után | azonnal |
|---|---:|---:|
| 65% | 84 | 148 |
| 45% | 64 | 210 |
| 35% | 73 | 197 |

Azonnali húzásnál a lenyomás körül 100–220 ms-os képkocka van (a kicsinyítés festése még fut). A 0,7-es váltás ezen nem
változtat (140 / 219 / 198 ms). A próbált dobozok harmada egyik esetben sem mozdult el, ezek kimaradtak.

**Az ok (mintavétel és kizárásos próbák, 2026-12-15):** a húzott doboz tévesen kap saját réteget. A `steadyLift` akkor ad
`will-change`-et, ha a `visibleNodes` legfeljebb `liftLimit` (150), ezt viszont csak a nyugalmi rögzítés utómunkája
(`pauseOffscreen`) frissíti. Közvetlenül kicsinyítés után még a 100%-os nézet kevés doboza van benne. Safariban a réteg
keletkezése kis nagyításon a teljes lapot újrafesteti (PERF.md „Safari: a húzott elem rétege a nézettől függ”).

| p1000, 45%, 6 húzás | elmozdulás (medián) | leghosszabb képkocka |
|---|---:|---:|
| azonnal, alap (három futás) | 220 · 217 · 282 ms | 150–183 ms |
| azonnal, `liftLayer: false` (két futás) | 109 · 96 ms | 35–106 ms |
| 2 mp nyugalom, alap | 85 ms | 33–60 ms |
| 2 mp nyugalom, `liftLayer: true` | 187 ms | 135–153 ms |

Nem ok: a lenyomás maga (mozdulat nélkül 0–58 ms), a függő rögzítés, a `pauseView`, a `recommit`.

**Javítva (2026-12-15, `tnPerf.liftLive`, alap be):** a húzás indulásakor a program az élő nézetben is megszámolja a
dobozokat (`visibleNow`), és a rögzített és az élő szám közül a nagyobb dönt. Medián ms, p1000, Safari:

| Húzás | régi | javítva |
|---|---:|---:|
| azonnal kicsinyítés után, 45% | 219 | 96–103 |
| azonnal kicsinyítés után, 65% | 137 | 91 |
| azonnal nagyítás után, 100% | 61 | 63 |

Az első változat csak az élő számot nézte: kicsinyítés után ugyanilyen jó volt, de nagyítás után réteget adott, és az
indulás 63-ról 115 ms-ra romlott – ezért a nagyobbik szám dönt. (A 65%-os sor ezzel az első változattal készült;
kicsinyítésnél a kettő ugyanúgy dönt.)

**A réteg közeli nézetben is lassítja az indulást.** 100%, 2 mp nyugalom után: réteggel (alap) 128 · 124 · 118 ms,
`liftLayer: false` mellett 66 · 84 ms. A réteg a húzás képkockaszámáért van (csomópont / konténer: réteggel 49–54, nélküle
41–43 fps, 2026-12-08). Egyszerű doboznál akkor réteg nélkül is 54 fps volt. Megoldva (2026-12-15): az egyszerű doboz nem kap réteget (`docs/csoport-huzasa-plan.md`).
