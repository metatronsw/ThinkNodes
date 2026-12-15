# .web oldalak elkülönítése Safariban – terv

2026-12-03. **Állapot: az A) változat elkészült (2026-12-03), a weboldalak engedélye projektenként egy beállítás (7. rész, 2026-12-15)**, a B) későbbre marad.

Előzmény: a .web doboz képén Safariban más betű látszott, mint élőben. Az ok egy Safari-hiba: a
homokozós iframe-ben a .web oldal CSP-je nem érvényes. Ez a terv a biztonsági következményt és a javítás módjait írja le.

## 1. A hiba

A .web HTML válasz fejléce (`WebAsset.response`, `Sources/ThinkCore/WebPresentation.swift`):

```
sandbox allow-scripts; default-src 'none'; script-src 'self' <origin> 'unsafe-inline' 'unsafe-eval';
style-src 'self' <origin> 'unsafe-inline'; img-src … data: blob:; font-src … data:; media-src … blob:;
connect-src 'self' <origin>; object-src 'none'; base-uri …; form-action 'none'; frame-ancestors <origin>
```

A szerkesztő az oldalt `sandbox="allow-scripts"` iframe-ben mutatja (`Public/web-live.js` `frameAttributes`).

**Mérés (Safari 18.6, macOS 13; helyi próbaszerver, az oldal saját `<link>` / `<img>` kérései, nem WebDriver):**

| változat | felső szinten | `sandbox="allow-scripts"` iframe | `sandbox="allow-scripts allow-same-origin"` iframe |
|---|---|---|---|
| csak fejléc (a mostani) | blokkol | **jelez, de betölti** | blokkol |
| fejléc + `<meta>` CSP | jelez, de betölti | jelez, de betölti | – |
| csak `<meta>` CSP | blokkol | jelez, de betölti | – |

- A Safari a szabálysértést jelzi (`securitypolicyviolation`), de a kérést átengedi, ha az iframe `sandbox` attribútuma
  átlátszatlan originre kényszeríti az oldalt.
- `<meta>` CSP-vel nem javítható. A fejléc mellett a felső szinten is hatástalanná teszi a szabályt, ezért nem került be.
- Chrome-ban mindegyik változat blokkol.

A mérés a WebDriver saját JS-ével **nem hiteles**: a Safari WebDriver JS-e az iframe-ben máshogy viselkedik (lásd a
`safari-webdriver-*` jegyzeteket). Csak az oldal saját kérései (HTML-ben `<link>`, `<img>`, inline szkript) mérvadók.

## 2. Mit tehet ma egy .web oldal Safariban

Ki tölthet fel .web-et: a projekt szerkesztői. Ki nézi: a projekt olvasói, publikus .web-nél bárki.

- **Adatkivitel:** az oldal szkriptje a bérletes címtéren (`_tn-assets/<bérlet>/…`) a néző jogával olvassa a projekt
  fájljait (ez a `../` hivatkozások miatt szándékos), és ezeket **külső szerverre küldheti** (`fetch`, kép, űrlap
  nélküli beacon). Egy szerkesztő így egy nagyobb jogú néző (pl. zárt mappákat feloldott tulajdonos) fájljaihoz is
  hozzáférhet.
- **Követés:** a néző IP-címe és böngészője külső szolgáltatóhoz jut (Google Fonts, analitika, bármilyen kép).
- **Külső szkript:** bányász, reklám, adathalász felület tölthető be az oldalba.
- **Nem érintett:** a szerkesztő munkamenete és DOM-ja (az origin `null` marad), a sütik, a tár, és a felső szintű
  navigáció (a szerkesztő `frame-src`-je és a `sandbox` tiltja).

## 3. Lehetőségek

### A) `allow-same-origin` az iframe-en, a fejléc `sandbox` direktívája marad (gyors)

A fejléc `sandbox allow-scripts` direktívája az oldalt az iframe attribútumától függetlenül átlátszatlan originben tartja.
Az attribútumból viszont kikerül az a feltétel, amelynél a Safari nem blokkol.

**Mérve Safariban és Chrome-ban** (fejléc + `sandbox="allow-scripts allow-same-origin"`):

- `self.origin === "null"`;
- `parent.document`, `document.cookie`, `localStorage`: tiltva;
- a külső betű és kép blokkolva, a szabálysértés jelezve.

**Kockázat:** az iframe attribútuma már nem véd, csak a fejléc. Ha az iframe olyan **saját originű** lapra navigál,
amely nem küld `sandbox` CSP-t, az a szerkesztő originjével fut (hozzáfér a szülőhöz és a sütikhez).

A támadó kódja a navigációval megszűnik. A veszély tehát az, ha valamelyik saját lap támadó által vezérelt tartalmat
futtat (tükrözött XSS, HTML-t kiszolgáló útvonal `sandbox` nélkül). Ma a közvetlen fájlcím a HTML-t `text/plain`-ként és
`sandbox`-szal adja, a .web válasz mindig `sandbox`-os.

**Védőkorlátok:**
1. **A szerkesztő figyeli az iframe címét.** `load` eseménykor ellenőrzi, hogy a `frame.contentWindow.location` olvasható-e.
   Olvasható cím azt jelenti, hogy az oldal saját originre jutott; ekkor azonnal visszaállítja az `src`-t a .web címére,
   vagy eltávolítja az iframe-et. A híd `goto` üzenete már most is csak .web-en belüli útvonalat enged.
2. **Minden HTML válaszon CSP.** Az összes nem .web HTML válaszra legalább `frame-ancestors 'none'` kerül, kivéve a
   szerkesztőt, amely nem kerül iframe-be. Így saját lap sem tölthető be az iframe-be, a navigáció üres hibalapra fut.
   - Ez a legerősebb korlát: a `frame-ancestors` fejlécet a Safari is betartja (mérendő).
   - Ma a szerkesztő `frame-src 'self'`; a .web útvonalakon kívül minden saját lapnak tiltania kell a beágyazást.
3. **Próba:** egy .web oldal, amely `location.assign("/")`, `location.assign("/<projekt>/?map")` és `/admin` címre
   lép. Az iframe-ben egyik sem töltődhet be saját originnel (Safari, Chrome).

**Elkészült (2026-12-03):**
- `web-live.js` `frameAttributes.sandbox` → `"allow-scripts allow-same-origin"`; betöltésfigyelő: `escaped(frame)` a
  `liveFrames.attach` `load` eseményében (olvasható, nem üres cím → `about:blank`, az ablak `failed`);
- `FrameGuardMiddleware` (`Server.swift`): minden válasz, amelynek nincs `frame-ancestors` direktívája, külön
  `frame-ancestors 'none'` CSP-fejlécet kap (statikus fájl, hibaoldal is); a .web válasz a saját szabályával marad;
- próbák: `Tests/Perf/safari-web-sandbox.py`, `Tests/Perf/chrome-web-sandbox.mjs` (közös: `web-sandbox.js`,
  `web-sandbox-check.mjs`; próbaoldalak a `web-live` projektben: `sandbox-proba.web`, `sandbox-nav.web`) – mindkét
  böngészőben megfelelt: origin `null`, szülő / süti / tár tiltva, külső betű / kép / fetch tiltva, a `/`, `?map`,
  `/admin`, `/utmutato.html`, `/editor.js`, más .web címre lépve sincs saját origin;
- Swift-teszt (`WebPresentationTests`): a .web válasznak egy CSP-je van, a többi válasz `frame-ancestors 'none'`;
  `Tests/Editor/web-live.mjs`: attribútum és betöltésfigyelő.

### B) Külön cím (origin) a .web tartalomnak (tartós)

A .web oldalak egy második hosztnévről jönnek, például `web.<domain>`, helyben `127.0.0.1:8888` a `localhost:8888`
mellett. Az iframe kaphat `allow-same-origin`-t, mert az origin eleve más, mint a szerkesztőé.

- **Előny:** az elkülönítést nem a `sandbox` adja, hanem az origin. A böngészők legerősebb határa ez, a sütik is
  hosztonként (Domain nélkül) elkülönülnek.
- **Port nem elég:** a sütik portonként nem különülnek el, ezért a `:8889`-es tartalom megkapná a szerkesztő sütijeit.
  Csak külön hosztnév jó.
- **Munka:**
  - kapcsoló (`--web-origin:https://web.example.com`);
  - a szerver a .web útvonalakat csak ezen a hoszton szolgálja ki, a szerkesztőt és az API-t csak a fő hoszton;
  - TLS-tanúsítvány a második névre (`--tls-dir` saját CA, vagy saját tanúsítvány SAN-nal);
  - DNS-bejegyzés az éles szerveren;
  - a szerkesztő CSP-je: `frame-src` + a tartalom originje;
  - a bérletet ma a .web válasz sütiben adja: a tartalom hosztján is így marad, de a belépés első lépése a fő hoszt
    munkamenetéből jön, ehhez egyszer használatos URL-token kell;
  - a képkészítő (`web-snapshot.js`) a tartalom hosztjáról tölt, ehhez CORS kell (`Access-Control-Allow-Origin: <fő origin>`,
    sütivel);
  - az előnézet, a megtekintő és a letöltés útvonalai átírandók;
  - éles telepítés: `deploy/daemon.sh` kiegészítése.
- **Becslés:** 2–3 nap, plusz éles DNS és tanúsítvány (csak kézzel ellenőrizhető).

### C) Elfogadjuk (nem javasolt)

A Safari-hiba javítására várunk. A külső betű így legalább a képen is megjelenik (2026-12-03 óta a híd beágyazza), de
az adatkivitel nyitva marad.

## 4. Javaslat

1. **Most az A)** a három védőkorláttal. Kicsi, mérhető változás, és a Safari-rést bezárja.
2. **B) később**, ha a .web-et nem megbízható felhasználók is feltölthetik (nyilvános regisztráció, idegen tartalom).
   Ekkor a projekt szerkesztője sem tekinthető megbízhatónak a többi néző felé.

## 5. Mellékhatások, döntések

- **Google Fonts és más külső betű:** a javítás után Safariban sem töltődik be élőben, úgy, mint most Chrome-ban. A
  .web szerzőjének a betűt a .web mappába kell tennie.
  - A híd betűbeágyazása (`foreignFonts`, `web-bridge.js`) ezután nem talál más originű betűt. Ártalmatlan, marad: ha a
    CSP később külső betűt engedne, a kép így is egyezik.
- **Saját betű Chrome-ban** (BUGS.md): a homokozó a .web mappába tett betűt Chrome-ban CORS nélkül nem tölti be, a kép
  viszont beágyazza. Az A) ezen nem változtat, a B) igen (ott a betű ugyanarról az originről jön).
  - A) mellett a megoldás `Access-Control-Allow-Origin: *` a .web betűfájljain (a bérletes címtéren). Döntés kell.
- **Döntés kell:** szabad-e valaha külső forrás (pl. csak `fonts.googleapis.com` / `fonts.gstatic.com`) a .web CSP-jében.
  Ma nem: a néző IP-je külső szolgáltatóhoz jutna.

## 6. Próbák

- **Safari** (WebDriver, csak az oldal saját kéréseivel mérve):
  - külső `<link>`, `<img>`, `fetch` az élő ablakban blokkolva;
  - `self.origin === "null"`;
  - szülő, süti, tár tiltva;
  - navigáció saját lapra (`/`, `?map`, `/admin`) nem tölt be saját originnel.
- **Chrome** (CDP, `Page.setBypassCSP(false)`!): ugyanez.
  - A `chrome.mjs` alapból kikapcsolja a CSP-t (`setBypassCSP: true`), ezért a CSP-próbánál ezt vissza kell állítani.
- A meglévő próbák változatlanul átmennek: `Tests/Perf/web-states-probe.mjs`, `Tests/Editor/web-live.mjs`, Swift
  `WebPresentationTests`.
- Kézzel (`+`): éles szerveren Safariban egy Google-betűs .web oldal élőben és képen is a tartalék betűvel jelenik meg;
  a tulajdonos zárt mappájának fájlja nem jut ki.

## 7. A weboldalak engedélyei: egy projekt, egy beállítás (2026-12-15)

Előzmény: 2026-12-03-tól minden szkriptes .web oldalt külön kellett jóváhagyni, a tartalmához kötve. A felhasználó döntése
(2026-12-15): oldalankénti jóváhagyás nincs; a projektnek egy részletes beállítása van, minden mostani és későbbi oldalra.

**Engedélyek (`WebPermission`, `Sources/ThinkCore/WebScripts.swift`):** `scripts`, `assets`, `libraries`, `data`, `frames`,
`forms`, `modals`, `popups`, `downloads`, `fullscreen`. Gyorsgomb: letiltva (üres), belső (`scripts`, `forms`, `modals`),
minden. Tár: a projekt `.settings.json` `webAllow` mezője; hiánya = még nincs döntés (semmi nem megengedett, és az Admin
listája jelzi, ha volna mit). A korábbi `webScripts: true` = `scripts`, `assets`, `libraries`, `data`, `frames`. Csak az Admin
írhatja; projektcsomaggal nem jön át.

**CSP (`WebAsset.response`, `allowed`):**
- `scripts` nélkül `script-src <origin>/web-bridge.js` – csak a szerkesztő hídja, pontos útvonallal; beágyazott szkript,
  eseménykezelő attribútum, `javascript:` cím, `eval`, saját `.js` nem fut;
- `scripts`: a .web mappa tükrözött címe, `'unsafe-inline' 'unsafe-eval'`; a `../` fájlok szkriptként nem futnak;
- `libraries` → `script-src https:`; `assets` → `style-`, `img-`, `font-`, `media-src https:`; `data` → `connect-src https:
  wss:` és (űrlappal) `form-action https:`; `frames` → `frame-src https:`;
- a `sandbox` mindig marad (átlátszatlan origin); `forms`, `modals`, `popups`, `downloads` a megfelelő `allow-…` jelzőt adja.
  A szerkesztő iframe-jének attribútuma ezeket átengedi, a fejléc a szigorúbb. `allow-top-navigation` soha nincs;
- `fullscreen`: az iframe `allow="fullscreen *"` attribútuma (a szerkesztőlap `data-web-fullscreen` jelzéséből);
- nem HTML válasz (pl. oda navigált SVG) mindig a szigorú változatot kapja; érvénytelen `Host` fejlécnél `script-src 'none'`.

**Saját betű és JS-modul:** a böngésző ezeket az átlátszatlan originből süti nélküli CORS-kéréssel tölti (`Origin: null`). A
.web fájljai erre `Access-Control-Allow-Origin: *` választ kapnak. Védett projektben HTTPS-en a bérlet sütije nem jön meg:
a betű- és JS-fájlok a kitalálhatatlan bérletcímmel süti nélkül is kiszolgálhatók (`WebPresentationSessions.cookieless`), más
fájl (HTML, JSON, kép, a .web-en kívüli) nem, rossz sütivel ezek sem.

**Közös használat:** a követő oldalán lejátszott művelet nem nyit párbeszédablakot vagy új lapot, nem tölt le és nem küld
űrlapot (`web-bridge.js` `recent()`); a `confirm` ott „nem”, a `prompt` üres választ ad, ezért az oldal eltérhet a vezetőétől.

**Felismerés (csak jelzés, a tiltást a CSP adja):** `.js` / `.mjs` / `.cjs` / `.wasm` fájl; HTML / SVG / XML fájlban `<script`,
`on…=`, `javascript:`; külső címről betöltő elem vagy CSS. A szkriptből indított külső kérést, az űrlapot, a letöltést nem
ismeri fel. A doboz `webScripts` mezője: `approved` (minden megengedett), `pending` (valami nem). A váró lista:
`<adatkönyvtár>/.web-pending.json`; a régi `.web-approvals.json` nem számít, a szerver nem nyúl hozzá.

**Próbák:** Swift (`webPagesFollowTheProjectPermission`, `externalWebResourcesFollowTheDetailedPermission`,
`startupScanListsUndecidedWebPages`, `ownFontsAndModulesLoadWithoutTheLeaseCookie`); `Tests/Perf/chrome-web-scripts.mjs`,
`Tests/Perf/safari-web-scripts.py` (közös: `web-scripts.js`; tesztmódú szerver).

**Korlát:** a szkript a .web mappa saját fájljait olvashatja (CORS csak ezekre; a `../` projektfájl megjeleníthető, de nem
olvasható ki), és látja, amit a néző az oldalon beír; külső elérés vagy új lap engedélyével ki is viheti. Saját lapon
megnyitva az oldal „belső” szinten is átléphet külső címre (2026-12-15-én helyben igazolva): a CSP a felső szintű
navigációt nem tiltja. Részletesen: `SECURITY.md`.

**Letöltés:** a saját fájlra mutató `<a download>` az elkülönített oldalon a böngészőnek idegen cím, ezért megnyitná a
fájlt; a híd a kattintás idejére `_tn-download` jelet tesz a címbe, a szerver ekkor mellékletként küldi. Engedély nélkül a
homokozó állítja meg.
