# Terv: a belső Markdown-motor fejlesztése (2026-11-28)

Állapot: **az 1. és a 2. lépés kész, a 3. lépésből a .md fájldoboz GitHub-nézete kész (2026-11-28), a többi terv.**

**Döntés (2026-11-28): a Mermaid-támogatás elvetve** – sem Mermaid-ábra a GitHub-nézetben, sem export, sem import. Az alábbi
Mermaid-részek (3. lépés Mermaid-rajzolása, 4. és 7. pont) csak háttérként maradnak; a Mermaid-blokk sima kódblokként jelenik meg. A döntést igénylő kérdések a 8. pontban vannak. Kapcsolódó tanulmány:
[mermaid-tanulmany.md](mermaid-tanulmany.md).

## 1. Cél

A markdown-szöveg kétféle megjelenítése:

- **Forrásnézet** (szerkesztéskor, és kérésre megjelenítéskor is): a formázó karakterek látszanak, mint most, de
  **színezve**; minden karakter egyforma méretű, **monospace** betű, nincs formázott lista, címsorméret vagy
  bekezdéstérköz – csak betűszín.
- **GitHub-nézet**: a GitHubon megszokott megjelenés, **táblázatokkal**, **színezett programkóddal** és **Mermaid-ábrákkal**,
  ingyenes, gyors, lehetőleg C- vagy Swift-alapú könyvtárral.

Sorrend:

1. A színező a szerkesztő módban.
2. Felhasználói szintű kapcsoló: melyik nézetben jelenjenek meg neki a markdown-szövegek.
3. A GitHub-nézet.
4. A kijelölt dobozok, vonalak, objektumok exportja Mermaid formátumba.
5. Később: Mermaid-import.

## 2. Mai állapot (amire építeni lehet)

| Rész | Hol | Mit csinál |
|---|---|---|
| Doboz szövege, megjelenítés | `Public/canvas-markdown.js` (commonmark.js 0.29) és `Sources/ThinkRender/CanvasMarkdown.swift` (cmark-gfm) | blokkokra bontja (body, heading, code, quote; futamok: félkövér, dőlt, kód, link); a rajzolás saját tördeléssel megy (`geometry.js labelLayout`, körbefuttatás a gyermekdobozok körül). Közös tesztkészlet: `Tests/Fixtures/canvas-markdown.json` |
| .md fájldoboz, megjelenítés | `Rendering.swift markdownHTML(exactLines:)` | cmark-gfm HTML, **GFM-kiterjesztések nélkül** (`CMARK_OPT_DEFAULT`), `.md-lines` stílus |
| Szerkesztés a dobozon | `editor.js` `codeEdit`, `renderTextEditor` | egyetlen réteg: a megjelenített `<pre contenteditable="plaintext-only">` maga szerkeszthető; minden bevitelt a `beforeinput` fog el, a szöveget a kód írja át és rajzolja újra. Doboz szövegénél és .md fájlnál ma **nyers, színezetlen** szöveg, a megjelenítés betűjével és tördelésével (a sorok nem mozdulnak) |
| Kódszínezés | `Sources/ThinkHighlight/` és `Public/highlight/` (JSON, CSS, JS, Swift, HTML) | saját, könnyű, nem nyelvtani elemző; `hl-*` CSS-osztályok; Swift és JS pár közös tesztkészlettel (`Tests/Fixtures/highlight.json`). A kódfájl szerkesztése **már most színezett**, ugyanabban az elemben |
| Felhasználói beállítás | `Model.swift UserPreferences` (`snap`, `showGrid`, `theme` …), `editor.js` mentése | fiókhoz kötött, eszközök között közös |
| Többes kijelölés | `editor.js` `selected`, `batch`, téglalapos kijelölés (`marqueeHits`) | – |
| Fej nélküli Chromium | `WebScreenshot` (hálózat nélkül fut) | a .web előnézetekhez |

Fontos: a `swift-cmark` 0.6.0 (a GitHub cmark-gfm forkja) **már tartalmazza** a GFM-kiterjesztéseket (`table`,
`strikethrough`, `autolink`, `tasklist`, `tagfilter`): csak a `cmark-gfm-extensions` terméket kell a `Package.swift`-be
felvenni, új függőség nem kell.

## 3. 1. lépés: színező a szerkesztő módban

**Megoldás:** új színezőnyelv, `markdown`, a meglévő kódszínező mintájára. A szerkesztő `codeEdit` útja a színezett
kódfájloknál már pontosan ezt csinálja (`coloured`), így a doboz szövegére és a .md fájlra csak be kell kapcsolni.
Nincs új réteg a szöveg fölött (egy réteg marad, ahogy most).

Részek:

1. **Nyelv**: `Public/highlight/markdown.js` és `Sources/ThinkHighlight/Markdown.swift`, egy-egy sor a két
   `languages` listában, esetek a `Tests/Fixtures/highlight.json`-ban. A Swift-pár a 2. lépés forrásnézetéhez kell
   (megtekintő, szerveroldali HTML).
2. **Szakaszok** (soralapú, nem teljes CommonMark-elemzés; a tévedés legfeljebb rossz szín):
   - címsor (`#` jel és a sor), félkövér / dőlt / áthúzott jelek és tartalmuk (`**`, `*`, `_`, `~~`);
   - beágyazott kód (`` ` ``), kódblokk kerítése és nyelvjele (```` ```swift ````);
   - link (`[szöveg](cím)`, `<cím>`), kép (`![…](…)`);
   - listajel (`-`, `*`, `1.`, `- [ ]`), idézetjel (`>`), vízszintes vonal, táblázat függőleges vonalai, HTML-címke,
     visszaper-escape.
   - A kódblokk belseje, ha a nyelve ismert (json, swift, js, css, html), **a nyelv saját színezőjével** színeződik.
3. **Új színkategóriák**: a mostani nyolc (`c s n k p t f o`) mellé néhány markdown-specifikus (pl. címsor, kiemelés,
   jel, link). A színek a témából jönnek, mint a kódszíneké.
4. **Betű**: monospace (a kódfájl betűje), egyforma méret, sorköz, nincs blokktérköz és behúzás. Igazítás: balra (lásd
   8. pont).
5. **Korlát**: a meglévő `colouredLimit` (100 000 kódegység); a doboz szövegéből a formázott rajzolás legfeljebb 10 000 karaktert dolgoz fel.
   Gépelésenként a teljes szöveg újraszíneződik (ahogy a kódfájlnál) – ekkora szövegnél ez olcsó.

**Következmény:** monospace betűvel a sorok tördelése szerkesztésbe lépéskor megváltozik (ma a szerkesztés pontosan a
megjelenítés helyén és tördelésével áll). A doboz mérete nem változik; ami nem fér ki, a szerkesztőn belül görgethető.

Teszt: `Tests/Editor/` (színezés, kurzor helye újraszínezés után, IME, visszavonás), Swift `HighlightTests`. Mérés a
PERF.md szerint (gépelés hosszú szövegben, Chrome és Safari).

Méret: **kicsi–közepes.**

**Megvalósítva (2026-11-28):** `Public/highlight/markdown.js` és `Sources/ThinkHighlight/MarkdownLanguage.swift`, 22 rövid
eset és egy mintafájl (`Tests/Fixtures/highlight/sample.md`) a közös tesztkészletben. Eltérések a tervtől:

- Új színkategória nem kellett: a meglévők (`o` jel, `k` címsor, `n` lista- és idézetjel, `f` kiemelés, `s` kód, `p`
  link szövege, `t` cím és HTML-címke, `c` HTML-megjegyzés) minden témában működnek, és a letöltött SVG is ismeri őket.
  Forrásnézetben a megjegyzés sem dőlt (csak a szín jelöl).
- A doboz szövege a megjelenítés helyén marad (`editLabelLayout` `source` módja: egyenközű mérés, nagybetűsítés nélkül),
  a körbefuttatás a gyermekdobozok körül megmarad; a szöveg balra zárt.
- A .md fájl szerkesztéskor a sima szövegfájl betűjét kapja (`node-plain md-source`), füzetlapon a vonalazáshoz igazodik.

## 4. 2. lépés: felhasználói kapcsoló

**Adat**: `UserPreferences.markdownView` (fiókhoz kötött, minden eszközön ugyanaz):

| Érték | Megjelenés |
|---|---|
| `nil` / `formatted` | mai formázott megjelenítés (később: GitHub-nézet, lásd 8. pont) |
| `source` | forrásnézet: színezett, monospace nyers szöveg, mint szerkesztéskor |

**Hol hat**:

- **Szerkesztő**: a doboz szövege és a .md fájldoboz forrásnézetben ugyanazzal az elemmel rajzolódik, mint
  szerkesztéskor, csak nem szerkeszthető (nincs elmozdulás a szerkesztésbe lépéskor).
- **Megtekintő**: a szerver a felhasználó beállítása szerint rajzol (Swift színező).
- **Letöltött SVG, előnézet, főoldali kártya**: közös, nem felhasználónkénti fájlok, ezért **mindig a formázott**
  megjelenítést kapják.

**Felület**: a rács és az illesztés kapcsolója mellett (azok is fiókba mentődnek), a mentés ugyanazon a kérésen megy
(`editor.js` beállításmentés). Ha gyorsbillentyű is kell: `docs/hotkeys.json` és `Public/utmutato.html` frissítése.

**Közös szerkesztés**: a beállítás csak a saját rajzolást változtatja, a lap adatát nem. A doboz mérete közös: a
forrásnézetben (vagy később a GitHub-nézetben) ki nem férő szöveg a dobozon belül görgethető, a doboz nem nő meg.

Forrásnézetben a mai különleges tördelések (körbefuttatás a gyermekdobozok körül, sorkizárás, `fitText`) nem
érvényesek; a szöveg balra zárt, monospace.

Méret: **kicsi.**

**Megvalósítva (2026-11-28):** `UserPreferences.markdownView` (`"source"` vagy hiányzik), kapcsoló a szerkesztő
„Rács és megjelenítés” csoportjában (ikon: `code`). **Döntés (2026-11-28):** a beállítás csak az adott felhasználó saját
szerkesztőjében hat; a megtekintő (külső nézet), az előnézet és a letöltött SVG mindig a formázott markdownt mutatja.
A szerkesztő a doboz szövegét `sourceLabelLayout`-tal, a `.md` fájlt a markdown színezővel rajzolja. A szerveroldali pár
(`Rendering.swift sourceLabelLines`, `renderWorksheetCanvas` `markdownSource`) elkészült, de kikapcsolva marad; a közös
tesztkészlet (`Tests/Fixtures/source-layout.json`) továbbra is őrzi az egyezést.

## 5. 3. lépés: GitHub-nézet

### Könyvtárválasztás

| Feladat | Javaslat | Indoklás |
|---|---|---|
| Markdown → HTML | **cmark-gfm** (C, BSD-2) a GFM-kiterjesztésekkel | a GitHub saját motorja, már függőségünk, nagyon gyors. Alternatíva: MD4C (C, MIT) – nem ad előnyt, új függőség lenne. Az Apple `swift-markdown` csak Swift-burok a cmark-gfm fölött |
| Programkód színezése | saját **ThinkHighlight** | már megvan (5 nyelv), Swift és JS pár; új nyelv egy fájl |
| GitHub-stílus | **github-markdown-css** (MIT) mintájára saját stíluslap | a téma változóira igazítva, világos és sötét módban |
| Mermaid | **mermaid.js** (MIT), a szerveren, a meglévő fej nélküli Chromiumban | C- vagy Swift-alapú, teljes Mermaid-renderelő nincs; a mermaid.js az egyetlen teljes, ingyenes megvalósítás |

### Feldolgozás (szerver)

1. `markdownHTML` új módja (`gfm`): a `table`, `strikethrough`, `autolink`, `tasklist`, `tagfilter` kiterjesztés
   bekapcsolva; nyers HTML továbbra sem engedélyezett (`CMARK_OPT_UNSAFE` nélkül).
2. **AST-átírás** a HTML előállítása előtt (nem szövegcsere):
   - kódblokk ismert nyelvvel → ThinkHighlight-színezett HTML;
   - ```` ```mermaid ```` blokk → hivatkozás a gyorsítótárazott SVG-re.
3. **Mermaid-SVG**: a fej nélküli Chromium (hálózat nélkül, mint a `WebScreenshot`) a szerverre telepített mermaid.js-szel
   rajzol, `securityLevel: "strict"`, `htmlLabels: false` (tiszta SVG szöveg, `foreignObject` nélkül: így a letöltött SVG
   és a librsvg is ki tudja rajzolni). Gyorsítótár a lap mappájában (pl. `.mermaid/<tartalom-hash>.svg`, világos és
   sötét változat), mint a `.youtube/` bélyegképeknél. Korlát: forrásméret, ábránkénti időkorlát, laponkénti darabszám.
4. **Gyorsítótár**: a kész HTML tartalom-hash szerint, hogy a szerkesztő kérései olcsók legyenek.

### Megjelenítés

- **Szerkesztő**: a doboz GitHub-nézetben a szervertől kapott HTML-t mutatja (kötegelt kérés, hash szerint; a mai
  `loadCanvasText` tartalékútja ugyanígy működik). Szerkesztéskor forrásnézet (1. lépés), a szerkesztés végén
  frissül a HTML. A ki nem férő tartalom a dobozon belül görgethető (a `scroll` mező már létezik).
- **Megtekintő**: szerveroldali HTML.
- **Letöltött SVG és előnézet**: első körben a formázott (mai) megjelenítés marad; a Mermaid-ábra SVG-ként könnyen
  beágyazható. A táblázat és a kódblokk tiszta SVG-re rajzolása (`StaticBoxes.swift`) külön, későbbi munka.

### Megvalósítva (2026-11-28): GitHub-nézet a .md fájldobozra

`githubMarkdownHTML` (Rendering.swift): cmark-gfm a GFM-kiterjesztésekkel (`cmark-gfm-extensions` termék, új függőség nem
kellett) és lábjegyzettel; a kódblokk tartalma a renderelés előtt jelölőre cserélődik, a kész HTML-ben a helyére a
ThinkHighlight színezett kódja kerül. A szerkesztő a `POST /api/text` `github: true` kéréssel kéri, a megtekintő a
`fileTextHTML`-ben kapja; stílus: app.css `.md-github`. Döntés: a GitHub fájlnézetének szabálya szerint a sima sortörés
szóköz (a korábbi `.md` megjelenítésben új sor volt). A letöltött SVG / előnézet ugyanezt tiszta SVG-ben rajzolja
(StaticBoxes.swift `githubMarkdownSVG`, 2026-11-28). Hátravan: a doboz saját szövege, füzetlap papír (a Mermaid-ábra elvetve).

### Kockázatok

- Sok GitHub-nézetes doboz HTML-je nagy lapon drágább lehet a mai rajzolásnál → mérés a PERF.md szerint
  (`p300` / `p1000`, üresjárat, pásztázás).
- Az első Mermaid-rajzolás a Chromium indítása miatt lassabb (0,5–2 s becslés); utána a gyorsítótárból jön.
- Biztonság: a mermaid.js csak hálózat nélküli, elkülönített Chromiumban fut, a kliensbe nem kerül.

Méret: **nagy** (külön tételek: GFM + kódszínezés; stíluslap; Mermaid-rajzolás és -gyorsítótár; szerkesztőbeli
megjelenítés).

## 6. 4. lépés: kijelölés exportja Mermaid formátumba (elvetve, 2026-11-28)

**Hol**: a kliensen, mert a kijelölés (`selected`, `batch`) a szerkesztőben él. Tiszta, DOM nélküli modul:
`Public/mermaid.js` (most az író, később ugyanide az elemző), teszt: `Tests/Editor/mermaid.mjs`. Ez módosítja a
Mermaid-tanulmány javaslatát (ott a teljes lap exportja Swiftben szerepelt): egy JS-implementáció szolgálhatja a
kijelölést és később a teljes lapot is.

**Mi kerül bele**:

- a kijelölt dobozok, csomópontok (junction), konténerek (`subgraph`);
- a kijelölt vonalak, és azok, amelyeknek mindkét vége kijelölt objektum;
- a leképezés a tanulmány 2–3. pontja szerint (alak, szín `classDef`-fel, címke, nyilak, vastag és pontozott vonal,
  link, címkék `class`-ként);
- a csomópontok sorrendje a helyük szerint (balról jobbra, fentről le), az irány (`TD` / `LR`) a vonalak
  túlnyomó irányából, hogy a Mermaid elrendezése hasonlítson a vászonra.

**Felület**: helyi menü és gyors eszköz: „Másolás Mermaidként” (vágólapra), valamint letöltés `.mmd` fájlként.
Gyorsbillentyű esetén `docs/hotkeys.json` és `Public/utmutato.html` frissítése.

Méret: **kicsi–közepes.**

## 7. Később: Mermaid-import (elvetve, 2026-11-28)

A [Mermaid-tanulmány](mermaid-tanulmany.md) 5. és 8. pontja szerint: saját flowchart-elemző a `Public/mermaid.js`-ben,
automatikus elrendezés (dagre vagy saját), beillesztés és ráhúzás, a meta-sorok visszaolvasása, párosítás
újraimportáláskor.

## 8. Döntésre váró kérdések

1. **Hatókör**: melyik szövegekre vonatkozzon a forrásnézet és a GitHub-nézet – a doboz szövegére, a .md fájldobozra,
   és a fájldoboz alatti megjegyzésre (Text) is?
2. **Szerkesztés monospace betűvel**: elfogadható, hogy szerkesztésbe lépéskor a sorok tördelése megváltozik? Balra
   zárt legyen a szöveg, vagy kövesse a doboz igazítását?
3. **A kapcsoló értékei**: a GitHub-nézet elkészülte után maradjon-e a mai formázott megjelenítés harmadik
   lehetőségként, vagy a GitHub-nézet váltja fel?
4. **Ki nem férő tartalom** forrás- és GitHub-nézetben: görgetés a dobozon belül, levágás, vagy arányos kicsinyítés
   (`fitText`)?
5. **Letöltött SVG és előnézet**: mindig a formázott megjelenítést kapják, vagy a lap tulajdonosa választhasson?
6. **Mermaid-rajzolás helye**: a szerveren (Chromium, gyorsítótár – javasolt) vagy a kliensen (mermaid.js lusta
   betöltéssel, több MB)?
7. **Kijelölés exportja**: a konténer kijelölése a gyermekeit is vigye-e; a kijelölésen kívülre mutató vonalak
   kimaradjanak vagy csonk-csomópontot kapjanak; kellenek-e a ThinkNodes meta-sorok; legyen-e gyorsbillentyű?
8. **Színek**: a markdown-színkategóriák témánként külön színt kapjanak, vagy a kódszínek közül válasszanak?
