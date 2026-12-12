# Csatlakozás az oldal közepére, rövid közös törzs (terv, 2026-12-12)

Az automatikusan vezetett vonalak (most a Circuit, később minden ilyen típus) csak a doboz négy oldalának közepére
csatlakoznak. Ha egy oldalra több vonal fut, a doboz mellett rövid közös törzsben érkeznek, és egy nyílhegy mutat a
doboz oldalára.

## 1. A szabály (a megbeszélt döntések)

- **Csatlakozás**: az oldal közepe. A négy oldal közül a vezetés választ (a mostani útkereső oldalválasztása marad).
  Kivétel (marad a mostani viselkedés): a szabad helyre kötött vég (Shift), a weboldal-elemre kötött vég (horgony),
  a kézi töréspontos vonal, és a csomópont (oda eleve egy pontba futnak a vonalak).
- **Két külön logika**: az *induló* vonalak közös törzse a mostani (hosszú) törzs marad, a *becsatlakozó* vonalaké
  az új, rövid törzs (döntés 2026-12-12).
- **Rövid közös törzs (becsatlakozó)**: a doboz oldalára mutató vonalak a doboz közvetlen környezetében egy szakaszba futnak össze.
  A törzs az oldalra merőleges, legfeljebb **100 px** hosszú (2026-12-12-ig 50); a végén csatlakoznak az ágak (Circuit vonalnál ferde
  becsatlakozással, derékszög nélkül). A törzset egy vonal rajzolja, egy nyílhegy áll a doboz oldalán; a többi vonal
  az összefutási pontig tart, nyílhegy nélkül. Rövidebb a törzs, ha a dobozhoz közel van egy másik doboz vagy a vonal
  másik vége (legalább a nyílhegy + egy kis egyenes marad).
- **Befutó és induló vonal ugyanazon az oldalon**: két csatlakozás az oldalon – a befutó (nyílhegyes) törzs az oldal
  közepén, az induló mellette (az oldal harmadánál, a befutó felől nézve a szabad oldalon).
- **Eltérő kinézet** (szín, vastagság, stílus): kinézetenként külön törzs; ezek az oldal közepe körül egymás mellett
  (a leggyakoribb kinézet a közepén, a többi tőle `spacing` távolságra felváltva két oldalra).
- **Induló vonalak**: a mostani közös törzs logikája marad – doboz: „Vonalak összefogása”, vonal: `/törzs be | ki |
  alap`, automatikus kötegelés 200 vonal fölött, elágazás a rés közepén (feliratos ágnál a doboz felé tolva). Új csak
  annyi, hogy a vonal az oldal közepéről indul: kötegelés nélkül az egy oldalról induló vonalak a közös pontból
  indulnak, és rögtön szétválnak (ahogy az útkereső vezeti őket).
- **A mostani törzs a célnál** („Köteg a célnál”: összefogott doboz, amelybe a vonalak befutnak): helyette az új rövid
  törzs áll (a becsatlakozás logikája); a doboz kapcsolója a célvégen nem kell, a rövid törzs mindig létrejön.
- A vonal felirata az ágon áll, nem a rövid törzsön.

## 2. Megvalósítás

- **Vezetés** (`route-core.js`, csak a böngészőben): Circuit vonalnál a vég kapuja az oldal közepe (a mostani
  oldalankénti szétosztás helyett). A vezetés után oldalanként (doboz, oldal, irány, kinézet) csoportok; csoportonként
  az összefutási pont az oldal közepétől a törzs hosszára; a csoport vonalai ehhez a ponthoz vezetődnek (a pont a
  vonal utolsó töréspontja lesz), onnan a törzs egyenesen a dobozig. A sávkiosztás a törzset egy helynek veszi.
- **Rajz** (`geometry.js`, `Rendering.swift`, egyformán): a mostani köteg-rajzolás (`bundleShape` / trunk + split)
  mintájára: a csoport gazda vonala rajzolja a törzset a nyílhegyével, a többi az összefutási pontig.
- **Tárolás**: a vonal `via` / `cuts` mezői elegendők (az összefutási pont az utolsó töréspont); a csoporthoz tartozást
  a rajzolók a lapból számolják (doboz + oldal + irány + kinézet + azonos végpont), új mező nem kell.
- **Ferdítés** (`circuit-core.js`): a törzs és az összefutási pont sarka kimarad a levágásból a törzs felől; az ág a
  ponthoz 60°-ban (vagy egyenesen) érkezik.
- **Tesztek**: új esetek a `wires.json`-ban (a két rajzoló egyezése), `circuit-core.mjs` (oldalközép, törzshossz ≤ 100,
  derékszög nincs), próbalap `test/circuit/oldalkozep`.

## 3. Döntések

- 2026-12-12: a mostani (hosszú) közös törzs nem szűnik meg; az induló és a becsatlakozó törzs más logika.
- 2026-12-12, megvalósítva: a rövid törzs csoportja a kötegszámításban (`lineBundles`, `tail: true`, jel „doboz|kinézet|tail”,
  mindkét rajzolóban), így a rajz a meglévő `bundleShape` / `orthoTrunks` (Swift: `Rendering.swift`) útján megy: a törzset
  egy vonal rajzolja a nyílheggyel. Az útkereső nem kötegként kapja (`line.tail`), csak a helyek számolásához. A helyek:
  `route-core.js` `circuitSlots` (a vég szakasza rögzített helyre, a törzs előtti szakasz a törzs hossza + a ferde
  szakasz befutása közé, a folyosón belül). A törzs hossza `tailLength` (≤ 100, a szabad hely fele, de ha
  elfér, ≥ 50; mindenképp ≥ 24; a legközelebbi tag szerint rövidebb). A ferdítő (`circuit-core.js`) az utolsó sarok levágását rögzíti, hogy a ferde szakasz az
  összefutási pontban érjen véget (ha az előző sarokra kevés marad, a kettő egy ferde szakasszá olvad).
- Holtversenyben (egy oldalon két kinézet ugyanannyi vonallal) a dobozra befutó vonalak közt gyakoribb kinézet kerül
  középre. Az induló hely a befutók szétosztásán kívül, a célja felé eső oldalon van.
- 2026-12-12: a rövid törzs legfeljebb 100 px (`tailLength`). A nyilas Circuit vég előtti egyenes legalább 50 px
  (`arrowRun`, route-core.js): az útkereső a nyilas végen ennyire + 18 lép ki a dobozból (szűk helyen drágábban a
  sávköznyire), a ferdítő ennyit hagy egyenesen. Közös szakaszon (amelyen más vonal is fut, pl. a törzsön) nincs híd:
  a keresztező vonal kap hidat, ha mindkettő közös, egyik sem; a rövid törzs tagjai között sincs híd.
- Korlát: az egyetlen sarkú (L alakú) ág sarka a forrásdobozhoz kötött; ha a 60°-os ferde nem ér el a törzs elejéig,
  az ág hosszabb törzzsel fut be (a vizuális próba ezt csak jelzi).
- 2026-12-12: a kinézet-helyek sorrendje a vonalak iránya szerint (`circuitSlots` `from`): kinézetenként átlagolva, honnan
  érkeznek az oldal mentén (a végtől visszafelé az első, az oldal mentén máshol álló töréspont; egyenes vonalnál a másik
  vég). A leggyakoribb kinézet marad a közép, a többi ebben a sorrendben mellé – így két dobozból egy harmadikba futó
  vonalak nem keresztezik egymást (a hely a forrás felőli oldalon). Ugyanez az induló helyekre is. Ha egy kinézet
  vonalai az oldal két irányából is jönnek, a keresztezés elkerülhetetlen.
- 2026-12-12: a Circuit vonal soha nem csatlakozik ferdén (route-core.js `endStraight`): minden vég előtt egyenes, nyilas
  végen legalább 50 (vastag vonalon nyílhegy + 4), nyíl nélkül 12; az útkereső ennyi + 18-ra lép ki (szűk helyen
  drágábban a szűk egyenes + 8-ra), a sávkiosztás a vég előtti szakaszt nem engedi közelebb. Szűk helyen legalább a
  nyílhegy + 4, illetve 6; ha a tárolt út ennyit sem enged, a derékszög tilalma erősebb (a ferde a rajzoló 4-es végéig
  ér), és a szerkesztő megnyitáskor újravezeti a ferde végű vonalat. A nyílhegy hossza a kérésben (`arrows`), híján a
  `heads` és a szélesség szerint.
- 2026-12-12: a rövid törzs ágainak sorrendje (`nudge`, `branch`): a doboz felől érkezők a közelebbről jövővel kezdve a
  doboz felőli sávokba, a túloldalról érkezők a messzebbről jövővel kezdve kívülre; ha egy ág nem fér a helyére, a
  többi kívül kerül tőle (az ablakán túl is: korábban csatlakozik, de nem keresztez). A „nem keresztez” erősebb a
  100-as törzshossznál. Két közeli, párhuzamos vég előtti szakasz helyet cserél, ha így kevesebb a keresztezés (a
  sávköznyi dobozközt megtartva). A törzs egy vonalának újravezetésekor a társai is újravezetődnek.
