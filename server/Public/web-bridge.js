// Híd a .web oldal és a szerkesztő között (docs/web-elo-ablak-plan.md 5.4). A szerver minden .web HTML-be beszúrja
// (WebPresentation.swift WebAsset.response). Ha az oldal nem iframe-ben fut, vagy nem kap kézfogást (`hello`), semmit
// nem csinál. A homokozó miatt a szülő nem lát bele az oldalba: minden üzenet `{tn: 1, type, …}` alakú, és csak a
// szülő ablaktól fogadjuk el. Az oldal originje átlátszatlan ("null"), ezért a célorigin "*"; titok nem megy át.
// Kivétel a szerveres renderelő (ServerRaster.swift, docs/szerver-raszter-plan.md): ott az oldal a legfelső ablak, és a
// renderelő előre beállítja a `__tnRenderer` jelet – ekkor üzenet nem megy és nem jön, csak a `__tnRender` segédfüggvényei élnek.
(() => {
  "use strict";
  const renderer = window.parent === window && window.__tnRenderer === true;
  // Saját fájl letöltése (`<a href="adat.csv" download>`): az elkülönített oldalnak a saját szerver is idegen cím, ezért a
  // böngésző a `download` jelet figyelmen kívül hagyja, és az ablakban megnyitná a fájlt. A kattintás idejére a cím
  // `_tn-download` jelet kap (a kért fájlnévvel): a szerver mellékletként küldi (WebPresentation.swift). Engedély nélkül a
  // homokozó a letöltést megállítja.
  const ownDownload = link => {
    if (!link.hasAttribute("download") || typeof link.href !== "string") return;
    let url;
    try { url = new URL(link.href); } catch { return; }
    if (url.origin !== new URL(document.baseURI).origin || !url.pathname.includes("/_tn-assets/") || url.searchParams.has("_tn-download")) return;
    const before = link.getAttribute("href");
    url.searchParams.set("_tn-download", link.getAttribute("download") || "");
    link.href = url.href;
    setTimeout(() => link.setAttribute("href", before), 0);
  };
  if (!renderer) window.addEventListener("click", event => {
    if (event.defaultPrevented) return;
    const link = event.composedPath().find(one => one instanceof HTMLAnchorElement);
    if (link) ownDownload(link);
  });
  if (window.parent === window && !renderer) return;
  const parent = window.parent;
  let started = false;
  const send = (type, body = {}) => parent.postMessage({tn: 1, type, ...body}, "*");
  // Az aloldal útvonala a .web-en belül: a `<base>` a tükrözött címtérre mutat, a lap saját címe a valódi.
  const path = () => location.pathname + location.search;

  // Az oldal natív görgetősávja rejtve (a szerkesztő a sajátját rajzolja, lásd `trackMetrics`). Safariban (18.6) csak a
  // `::-webkit-scrollbar` megbízható, és csak akkor, ha a sáv létrejötte ELŐTT érvényes: a később beszúrt szabály a már
  // meglévő sávot nem veszi le, a `scrollbar-width: none` pedig egy beragadt csúszkát hagy az oldal jobb felső sarkában
  // (az élő doboz sávja mellett duplán látszott). Ezért a szerkesztő iframe-je nevet kap (web-live.js frameName), és a
  // híd már betöltéskor, a kézfogás előtt beszúrja a szabályt. A `scrollbar-width` csak Firefoxnak (ott nincs pszeudoelem).
  let scrollbarsHidden = false;
  function hideScrollbars() {
    if (scrollbarsHidden) return;
    scrollbarsHidden = true;
    const style = document.createElement("style");
    style.textContent = "html::-webkit-scrollbar,body::-webkit-scrollbar{display:none;width:0;height:0}" +
      "@supports (-moz-appearance:none){html{scrollbar-width:none}}";
    (document.head ?? document.documentElement).appendChild(style);
  }
  if (window.name === "tn-live") hideScrollbars();

  // Görgő csak interaktívan (a szerkesztő `interactive` üzenete): addig az oldal nem görget, a görgő a szerkesztőé – a hely
  // (nézetablakban) és az elmozdulás átmegy, a vászon nagyít vagy görget. Safariban a nem interaktív iframe a csomagoló
  // `pointer-events: none`-ja ellenére is megkapta a görgőt (a rejtett, felfüggesztett is), és görgette az oldalt.
  // A figyelő végig fent van (nem passzív), csak a zár állapota vált: a Safari a menet közben fel- és levett figyelőről
  // késve értesül (a görgetőszál addig figyelő nélkül görget), így a kilépés után az első görgetések még az oldalt vitték.
  let wheelLocked = false;
  function lockedWheel(event) {
    if (!wheelLocked) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    send("wheel", {point: [event.clientX, event.clientY], delta: [event.deltaX, event.deltaY], mode: event.deltaMode,
      ctrl: event.ctrlKey, meta: event.metaKey, shift: event.shiftKey});
  }
  let wheelListening = false;
  function lockWheel(lock) {
    wheelLocked = lock;
    if (wheelListening) return;
    wheelListening = true;
    window.addEventListener("wheel", lockedWheel, {capture: true, passive: false});
  }
  if (window.name === "tn-live") lockWheel(true);
  // Az interaktív oldal első érintése (kattintás, billentyű, mező értéke) óta a szerkesztő képe már nem a látott állapot:
  // egyszer jelezzük (`touched`; editor.js livePictured). Az interaktívvá válás nullázza.
  let interactive = false, touched = false;
  const touch = event => { if (!interactive || touched || !event.isTrusted) return; touched = true; send("touched"); };
  for (const type of ["pointerdown", "keydown", "input"]) window.addEventListener(type, touch, true);
  // Munka az oldalon: a szerkesztő ablaka az iframe eseményeit nem kapja meg, ezért a híd jelzi (legfeljebb 250 ms-onként).
  // Nélküle a szerkesztő tétlennek látná a felhasználót, és a használat közben kezdene képet készíteni.
  let activeSent = -Infinity;
  const tellActive = event => {
    if (!started || !event.isTrusted || performance.now() - activeSent < 250) return;
    activeSent = performance.now();
    send("active");
  };
  for (const type of ["pointerdown", "keydown", "wheel", "input"]) window.addEventListener(type, tellActive, {capture: true, passive: true});

  function start() {
    if (started) { send("ready", {path: path(), title: document.title.slice(0, 200), outside: outside()}); lastMetrics = ""; queueMetrics(); return; }
    started = true;
    lockWheel(true);   // a szerkesztő az interaktív ablaknak külön szól (`interactive`)
    // Esc: kilépés az interaktív állapotból. Delete / Backspace szerkeszthető elemen kívül (mező, szövegterület,
    // contenteditable): a kijelölt doboz törlése a szerkesztőben – egy kattintás után a fókusz már az oldalé, a billentyű
    // különben az oldalnál maradna, és a doboz nem lenne törölhető.
    const editable = element => !!element?.closest?.("input, textarea, select, [contenteditable]:not([contenteditable=false])");
    // Az Esc mindig a szerkesztőé (kilépés és a kijelölés feloldása), akkor is, ha az oldal saját kezelője elnyelné:
    // ezért a legkorábbi (capture) fázisban, az oldal kezelői előtt.
    window.addEventListener("keydown", event => { if (event.isTrusted && event.key === "Escape" && !event.isComposing) send("escape"); }, true);
    // Az egér helye (a szerkesztő közös kurzorához): az oldal fölött a szerkesztő nem kap egéreseményt. 50 ms-onként.
    let pointerTimer = 0, pointerAt = null;
    window.addEventListener("pointermove", event => {
      if (event.pointerType === "touch") return;
      pointerAt = [event.clientX, event.clientY];
      if (!pointerTimer) pointerTimer = nativeTimeout(() => { pointerTimer = 0; send("pointer", {point: pointerAt}); }, 50);
    }, {capture: true, passive: true});
    // Jobb klikk: a böngésző saját menüje helyett a szerkesztő helyi menüje nyílik (a hely a nézetablakban). Alt + jobb
    // klikk: a böngésző saját menüje (szöveg másolása, link új lapon).
    window.addEventListener("contextmenu", event => {
      if (event.altKey) return;
      event.preventDefault();
      event.stopImmediatePropagation();
      send("contextmenu", {point: [event.clientX, event.clientY]});
    }, true);
    window.addEventListener("keydown", event => {
      // Lejátszott (nem megbízható) billentyű nem törölhet dobozt a követőnél.
      if (!event.isTrusted || event.defaultPrevented || event.key === "Escape") return;
      if ((event.key === "Delete" || event.key === "Backspace") && !event.altKey && !event.metaKey && !event.repeat && !editable(document.activeElement)) {
        event.preventDefault();
        send("delete", {ctrl: event.ctrlKey});
      }
    });
    window.addEventListener("scroll", tellNav, {capture: true, passive: true});
    trackMetrics();
    const ready = () => { send("ready", {path: path(), title: document.title.slice(0, 200), outside: outside()}); tellNav(); queueMetrics(); };
    if (document.readyState === "complete") ready(); else window.addEventListener("load", ready, {once: true});
  }

  // --- Horgonyok (5.4, 5.5): a szerkesztő választókat figyeltet, a híd a helyüket küldi a nézetablakban (CSS-képpont).
  // Csak változáskor és képkockánként legfeljebb egyszer; figyelt választó nélkül semmi nem fut.
  let watched = [], lastRects = "", scheduled = false, observers = null;
  const find = selector => { try { return document.querySelector(selector); } catch { return null; } };
  const rectOf = element => { const box = element.getBoundingClientRect(); return [box.left, box.top, box.width, box.height].map(value => Math.round(value * 10) / 10); };
  function report() {
    scheduled = false;
    if (!watched.length) return;
    const rects = {};
    for (const selector of watched) { const element = find(selector); rects[selector] = element ? rectOf(element) : null; }
    const body = {viewport: [window.innerWidth, window.innerHeight], scroll: [window.scrollX, window.scrollY], rects};
    const key = JSON.stringify(body);
    if (key === lastRects) return;
    lastRects = key;
    send("rects", body);
  }
  // A híd saját képkockája (nativeFrame): felfüggesztett oldalon is mér – a lap rAF-jét a felfüggesztés visszatartja, és
  // akkor a többi szerkesztőnél a dobozon belülre kötött vonal a doboz szélére esne, görgetéskor sem követné az elemet.
  const schedule = () => { if (!scheduled && watched.length) { scheduled = true; nativeFrame(report); } };
  function watch(selectors) {
    watched = selectors;
    lastRects = "";
    if (watched.length && !observers) {
      const resize = new ResizeObserver(schedule), mutation = new MutationObserver(schedule);
      resize.observe(document.documentElement);
      if (document.body) resize.observe(document.body);
      mutation.observe(document.documentElement, {subtree: true, childList: true, attributes: true, characterData: true});
      window.addEventListener("scroll", schedule, {capture: true, passive: true});
      window.addEventListener("resize", schedule);
      observers = () => { resize.disconnect(); mutation.disconnect(); window.removeEventListener("scroll", schedule, {capture: true}); window.removeEventListener("resize", schedule); };
    } else if (!watched.length && observers) { observers(); observers = null; }
    schedule();
  }

  // --- Elemválasztás vonalhúzás közben: a mutató alatti választható elem, kiemelve.
  const choosable = "a, button, input, select, textarea, [role=button], [id], [data-anchor]";
  const blocks = "div, section, article, li, img, figure";
  const large = element => { const box = element.getBoundingClientRect(); return box.width >= 8 && box.height >= 8; };
  const escapeCSS = value => window.CSS?.escape ? CSS.escape(value) : value.replace(/[^\w-]/g, character => "\\" + character);
  const unique = selector => { try { return document.querySelectorAll(selector).length === 1; } catch { return false; } };
  function selectorOf(element) {
    if (element.id && unique("#" + escapeCSS(element.id))) return "#" + escapeCSS(element.id);
    const anchor = element.getAttribute("data-anchor");
    if (anchor && unique('[data-anchor="' + anchor.replace(/["\\]/g, "\\$&") + '"]')) return '[data-anchor="' + anchor.replace(/["\\]/g, "\\$&") + '"]';
    const name = element.getAttribute("name");
    if (name && unique(element.localName + '[name="' + name.replace(/["\\]/g, "\\$&") + '"]')) return element.localName + '[name="' + name.replace(/["\\]/g, "\\$&") + '"]';
    // Szerkezeti út, legfeljebb 8 szint; azonosítós ősnél megáll.
    const parts = [];
    for (let current = element; current && current !== document.documentElement && parts.length < 8; current = current.parentElement) {
      if (current !== element && current.id && unique("#" + escapeCSS(current.id))) { parts.unshift("#" + escapeCSS(current.id)); break; }
      if (current === document.body) { parts.unshift("body"); break; }
      let index = 1;
      for (let sibling = current.previousElementSibling; sibling; sibling = sibling.previousElementSibling) if (sibling.localName === current.localName) index++;
      parts.unshift(current.localName + ":nth-of-type(" + index + ")");
    }
    const selector = parts.join(" > ");
    return selector.length <= 256 && find(selector) === element ? selector : null;
  }
  const labelOf = element => (element.getAttribute("aria-label") || element.innerText || element.value || element.getAttribute("title") || element.getAttribute("alt") || element.localName)
    .replace(/\s+/g, " ").trim().slice(0, 40);
  // Az oldal DOM-ját a választás nem írja: a kiemelést a szerkesztő rajzolja a saját rétegében (editor.js pickHighlight) –
  // az oldalba írt kiemelő elem az oldal újrafestését kérte (Safariban a szerkesztő szálán).
  // Ugyanazon az elemen a választó és a felirat nem számolódik újra (a `unique` próbái nagy oldalon drágák), és ha a helye
  // sem változott, válasz sem megy – a szerkesztő ilyenkor a korábbit használja (editor.js pickAnchor: egyszerre egy kérés).
  let lastElement = null, lastPick = null, lastRect = "";
  function pick(point) {
    if (!point) { lastElement = null; lastPick = null; lastRect = ""; return; }
    const hit = document.elementFromPoint(point.x, point.y);
    const element = hit ? [hit.closest(choosable), hit.closest(blocks)].find(candidate => candidate && candidate !== document.documentElement && candidate !== document.body && large(candidate)) : null;
    if (element !== lastElement) {
      lastElement = element;
      const selector = element ? selectorOf(element) : null;
      lastPick = selector ? {selector, label: labelOf(element)} : null;
      lastRect = "";
    }
    if (!lastPick) { send("picked", {target: null}); return; }
    const rect = rectOf(element), key = rect.join();
    send("picked", {target: {...lastPick, rect}, same: key === lastRect});
    lastRect = key;
  }

  // --- Navigáció jelzése és vezérlése (előadás-szinkron, Kezdőlap): ritkítva, 200 ms.
  // `at`: a nézetablak tetején álló elem (választó + a teteje a nézetablakhoz mérve): a követő ehhez az elemhez görget,
  // így eltérő tördelésnél (más dobozméret, betű) is ugyanaz a rész látszik; a képpont a tartalék. Az elem választója
  // csak akkor számolódik újra, ha más elem került a tetejére.
  let navTimer = 0, navElement = null, navSelector = null;
  // Rögzített elem (fixed / sticky, vagy ilyenben lévő): a helye nem függ a görgetéstől, igazodási pontnak nem jó.
  function pinned(element) {
    for (let el = element; el && el !== document.body && el !== document.documentElement; el = el.parentElement) {
      const position = getComputedStyle(el).position;
      if (position === "fixed" || position === "sticky") return true;
    }
    return false;
  }
  function navAnchor() {
    if (window.scrollY < 1) return undefined;
    const hit = document.elementsFromPoint(Math.max(1, window.innerWidth / 2), 4).find(el => el !== document.documentElement && el !== document.body && !pinned(el));
    if (!hit) return undefined;
    if (hit !== navElement) { navElement = hit; navSelector = selectorOf(hit); }
    return navSelector ? {selector: navSelector, offset: Math.round(hit.getBoundingClientRect().top * 10) / 10} : undefined;
  }
  // A görgetés jelzése: a vezetőnél / a fogott doboz oldalán a szerkesztő mozgásütemében (`pace`, a `lead` / `anchor`
  // üzenetből; alapból 100 ms), egyébként 200 ms-onként. Szünet után az első azonnal megy.
  let navSent = -Infinity, navPace = 100;
  const tellNav = () => {
    if (navTimer) return;
    const pace = leading || anchoring ? navPace : 200;
    navTimer = setTimeout(() => { navTimer = 0; navSent = performance.now(); send("nav", {path: path(), scroll: [window.scrollX, window.scrollY], at: leading || anchoring ? navAnchor() : undefined}); },
      Math.max(0, navSent + pace - performance.now()));
  };
  // Simított görgetés (a szerkesztő `goto` üzenetének `glide` ideje alatt, lineárisan): a távoli vezető / fogó görgetése
  // nem lépcsőzetes. A böngésző saját képkockájával (felfüggesztett oldalon is); új cél az éppen látott helyről indul.
  let glide = null;
  function glideTo(x, y, ms) {
    const fromX = window.scrollX, fromY = window.scrollY, start = performance.now(), token = glide = {};
    const step = now => {
      if (glide !== token) return;
      const t = Math.min(1, Math.max(0, (now - start) / ms));
      window.scrollTo({left: fromX + (x - fromX) * t, top: fromY + (y - fromY) * t, behavior: "instant"});
      if (t < 1) nativeFrame(step); else glide = null;
    };
    nativeFrame(step);
  }

  // --- Állapot-szinkron (docs/web-kovetes-prezentacio-nelkul-plan.md). A vezető oldalán (`lead`: az előadó, illetve a
  // dobozt fogó szerkesztő) a kattintások, a mezők értéke és a nem szövegbe írt billentyűk a szerkesztőnek mennek (`act`),
  // a többiek oldalán ugyanazon az elemen lejátszódnak (`replay`). A jelszó-, fájl- és kártyaadat-mező, az egyszer
  // használatos kód és a `data-tn-private` jelű elem tartalma nem megy át. A lejátszott esemény nem megbízható
  // (`isTrusted` hamis), így a követő oldala nem küldi tovább.
  // `strict`: a külső szkriptet használó oldal művelete nem megy át (a lejátszása a követőknél a külső szolgáltatást is
  // hívná); az aloldal és a görgetés igen. Előadásban, és ha a dobozon be van kapcsolva a Közös használat, nem érvényes.
  let leading = false, strict = false;
  function outside() {
    const foreign = address => { try { const url = new URL(address, document.baseURI); return /^(https?|wss?):$/.test(url.protocol) && url.host !== location.host; } catch { return false; } };
    return [...document.scripts].some(script => script.src && foreign(script.src)) ||
      performance.getEntriesByType("resource").some(entry => entry.initiatorType === "script" && foreign(entry.name));
  }
  // A szerkesztőben fogott (kijelölt) doboz oldala: a görgetés jelzése a tetején álló elemmel is (élő görgetés szinkron).
  let anchoring = false;
  const typed = element => element instanceof HTMLTextAreaElement || element?.isContentEditable ||
    (element instanceof HTMLInputElement && !["checkbox", "radio", "button", "submit", "reset", "range", "color", "file"].includes(element.type));
  function actTarget(target) {
    for (let at = target instanceof Element ? target : null; at && at !== document.documentElement; at = at.parentElement) {
      const selector = selectorOf(at);
      if (selector) return {element: at, selector};
    }
    return null;
  }
  const secret = element => !!element?.closest?.("[data-tn-private]") || (element instanceof HTMLInputElement && (element.type === "password" || element.type === "file")) ||
    /(^|\s)(cc-|one-time-code|current-password|new-password)/i.test(element?.getAttribute?.("autocomplete") ?? "");
  const sendAct = body => { if (!strict || !outside()) send("act", {path: path(), ...body}); };
  // Gépelés: mezőnként legfeljebb 100 ms-onként a legutolsó érték; más művelet előtt a függő érték előbb elmegy.
  let typing = null, typingTimer = 0, typingSent = -Infinity;
  function flushTyping() {
    nativeClearTimeout(typingTimer);
    typingTimer = 0;
    const element = typing;
    typing = null;
    if (!element) return;
    const selector = selectorOf(element);
    typingSent = performance.now();
    if (selector) sendAct({kind: "input", selector, value: String(element.value).slice(0, 1000), checked: element.checked === true});
  }
  // Belső görgethető elem (lista, kód, szövegmező): csak a felhasználó görgetése megy át (a magától lépkedő körhinta nem),
  // elemenként legfeljebb 100 ms-onként, mindig az utolsó hellyel.
  let scrolling = null, scrollTimer = 0, scrollSent = -Infinity, scrollUser = -Infinity;
  function flushScroll() {
    nativeClearTimeout(scrollTimer);
    scrollTimer = 0;
    const element = scrolling;
    scrolling = null;
    if (!element?.isConnected) return;
    const selector = selectorOf(element), at = value => Math.min(100000, Math.max(0, Math.round(value)));
    scrollSent = performance.now();
    if (selector) sendAct({kind: "scroll", selector, to: [at(element.scrollLeft), at(element.scrollTop)]});
  }
  function flushPending() { flushTyping(); flushScroll(); }
  for (const type of ["wheel", "pointerdown", "pointermove", "touchmove", "keydown"]) window.addEventListener(type, event => {
    if (leading && event.isTrusted && (type !== "pointermove" || event.buttons)) scrollUser = performance.now();
  }, {capture: true, passive: true});
  window.addEventListener("scroll", event => {
    const element = event.target;
    if (!leading || !(element instanceof Element) || element === document.documentElement || element === document.body) return;
    if (performance.now() - scrollUser > 1000 || secret(element)) return;
    if (scrolling !== element) flushScroll();
    scrolling = element;
    if (!scrollTimer) scrollTimer = nativeTimeout(flushScroll, Math.max(0, scrollSent + 100 - performance.now()));
  }, {capture: true, passive: true});
  let enterAt = -Infinity, labelled = null;
  window.addEventListener("click", event => {
    if (!leading || !event.isTrusted || secret(event.target)) return;
    // Enter egysoros mezőben: a böngésző a küldőgombra is kattint; a követőnél ezt az Enter lejátszása adja (implicitSubmit).
    if (event.detail === 0 && performance.now() - enterAt < 50) return;
    // Felirat (`label`): a böngésző a mezőjére is kattint; a követőnél ezt a felirat kattintása váltja ki.
    if (labelled && labelled.control === event.target && performance.now() - labelled.at < 50) { labelled = null; return; }
    const label = event.target.closest?.("label");
    labelled = label?.control && label.control !== event.target ? {control: label.control, at: performance.now()} : null;
    const found = actTarget(event.target);
    if (!found) return;
    flushPending();
    const box = found.element.getBoundingClientRect(), ratio = (value, from, length) => length > 0 ? Math.min(1, Math.max(0, (value - from) / length)) : .5;
    const act = {kind: "click", selector: found.selector, point: event.detail === 0 ? [.5, .5]
      : [ratio(event.clientX, box.left, box.width), ratio(event.clientY, box.top, box.height)].map(value => Math.round(value * 1e4) / 1e4)};
    // Másik oldalra vivő link: az oldalváltást a `nav` viszi át, a kattintás lejátszása kétszer töltené be. Csak akkor
    // megy át, ha az oldal maga kezelte (preventDefault) – ez a kezelők lefutása után derül ki.
    const link = event.target.closest?.("a[href]");
    if (!link || (link.pathname === location.pathname && link.search === location.search && link.host === location.host)) { sendAct(act); return; }
    nativeTimeout(() => { if (event.defaultPrevented) sendAct(act); }, 0);
  }, true);
  window.addEventListener("input", event => {
    const element = event.target;
    if (!leading || !event.isTrusted || !(element instanceof HTMLInputElement || element instanceof HTMLTextAreaElement || element instanceof HTMLSelectElement)) return;
    // A jelölőnégyzetet és a választógombot a kattintása viszi át.
    if (secret(element) || element.type === "checkbox" || element.type === "radio") return;
    if (typing !== element) flushTyping();
    typing = element;
    if (!typingTimer) typingTimer = nativeTimeout(flushTyping, Math.max(0, typingSent + 100 - performance.now()));
  }, true);
  window.addEventListener("keydown", event => {
    // Szövegmezőben a billentyűk nem mennek át (a mező értéke `input`-tal megy), csak az Enter: a követőnél az elküldi
    // az űrlapot (replay, implicitSubmit), és az Esc: az az oldal menüjét vagy felugró ablakát zárja (dismiss).
    const escape = event.key === "Escape";
    if (!leading || !event.isTrusted || event.isComposing || (typed(event.target) && event.key !== "Enter" && !escape)
      || ["Shift", "Control", "Alt", "Meta"].includes(event.key)) return;
    if (secret(event.target)) { if (escape) { flushPending(); sendAct({kind: "key", key: "Escape", code: "Escape", mods: [false, false, false, false]}); } return; }
    if (event.key === "Enter" && typed(event.target)) enterAt = performance.now();
    const found = event.target === document.body ? null : actTarget(event.target);
    flushPending();
    sendAct({kind: "key", selector: found?.selector, key: event.key.slice(0, 32), code: event.code.slice(0, 32),
      mods: [event.shiftKey, event.ctrlKey, event.altKey, event.metaKey]});
  }, true);
  // Lejátszás a követőnél, sorban, műveletenként külön feladatban (az oldal a következő előtt újrarajzolhat). Ha az elem
  // még nincs meg (az oldal most építi fel), legfeljebb 1 mp-ig várja; utána a művelet kimarad.
  const replays = [];
  let replaying = false, replayPaused = false, replayTries = 0, replayedAt = -Infinity, thawTimer = 0;
  function queueReplay(message) {
    replays.push(message);
    resumeReplay();
  }
  function resumeReplay() { if (!replaying && !replayPaused && replays.length) { replaying = true; nativeTimeout(nextReplay, 0); } }
  function nextReplay() {
    const message = replays[0];
    if (!message || replayPaused) { replaying = false; return; }
    thaw();
    if (typeof message.selector === "string" && !find(message.selector) && replayTries++ < 10) { nativeTimeout(nextReplay, 100); return; }
    replayTries = 0;
    replays.shift();
    replayedAt = performance.now();
    try { replay(message); } catch { /* az oldal eseménykezelőjének hibája */ }
    nativeTimeout(nextReplay, 0);
  }
  // A megállított (nem kijelölt) oldal a lejátszás után rövid időre elindul, hogy a hatása (menü, áttűnés) végigfusson.
  function thaw() {
    if (!frozen && !thawTimer) return;
    nativeClearTimeout(thawTimer);
    freeze(false);
    thawTimer = nativeTimeout(() => { thawTimer = 0; freeze(true); }, 1500);
  }
  // A lejátszott művelet nem küldhet adatot: a kérést a vezető oldala már elküldte, a követőké megismételné (pl. egy
  // űrlap annyiszor menne el, ahányan nézik). A lejátszás után 3 mp-ig az író kérés függőben marad (a válasza nem jön
  // meg), a WebSocket- és `sendBeacon`-üzenet elmarad; az olvasó kérések (GET, HEAD) mennek.
  const muted = method => performance.now() - replayedAt < 3000 && !/^(get|head|options)$/i.test(method || "GET");
  const nativeFetch = window.fetch;
  if (nativeFetch) window.fetch = function (input, options) {
    return muted(options?.method ?? (input instanceof Request ? input.method : "GET")) ? new Promise(() => {}) : nativeFetch.call(window, input, options);
  };
  const methods = new WeakMap(), nativeOpen = XMLHttpRequest.prototype.open, nativeSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function (method, ...rest) { methods.set(this, String(method)); return nativeOpen.call(this, method, ...rest); };
  XMLHttpRequest.prototype.send = function (body) { if (!muted(methods.get(this))) return nativeSend.call(this, body); };
  const nativeBeacon = navigator.sendBeacon?.bind(navigator);
  if (nativeBeacon) navigator.sendBeacon = (...parameters) => muted("POST") || nativeBeacon(...parameters);
  const nativeSocketSend = window.WebSocket?.prototype.send;
  if (nativeSocketSend) WebSocket.prototype.send = function (data) { if (!muted("POST")) return nativeSocketSend.call(this, data); };
  // A lejátszás nem viheti el a fókuszt a szerkesztőtől (a követő közben máshol gépelhet): ha az ablak nincs fókuszban,
  // a `focus()` csak az eseményeit adja, és az elem megjegyezve marad (a billentyűk lejátszásához).
  let virtualFocus = null, changed = null;
  const recent = () => performance.now() - replayedAt < 3000;
  for (const Kind of [window.HTMLElement, window.SVGElement]) {
    const nativeFocus = Kind?.prototype.focus;
    if (nativeFocus) Kind.prototype.focus = function (...parameters) {
      if (!recent() || document.hasFocus()) return nativeFocus.apply(this, parameters);
      if (virtualFocus === this) return;
      virtualFocus = this;
      this.dispatchEvent(new FocusEvent("focus"));
      this.dispatchEvent(new FocusEvent("focusin", {bubbles: true}));
    };
  }
  // Szövegmező `change` eseménye: mint a böngészőben, csak a szerkesztés végén (más elem művelete, Enter).
  function settleChange(next) {
    const field = changed;
    if (!field || field === next) return;
    changed = null;
    field.dispatchEvent(new Event("change", {bubbles: true}));
  }
  // Az érték a böngésző saját beállítójával: a React és társai a példányon figyelik az írást, és a változást elnyelnék.
  function setValue(element, value) {
    const native = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(element), "value")?.set;
    if (native) native.call(element, value); else element.value = value;
  }
  // Felugró ablak (`showModal`): a böngésző az első mezőjébe teszi a fókuszt; a lejátszáskor ezt az `inert` akadályozza meg.
  const nativeModal = window.HTMLDialogElement?.prototype.showModal;
  let modals = [];   // a megnyitott felugró ablakok, nyitási sorrendben (dismiss)
  if (nativeModal) HTMLDialogElement.prototype.showModal = function () {
    modals = [...modals.filter(one => one !== this && one.open), this];
    if (!recent() || document.hasFocus() || this.inert) return nativeModal.call(this);
    this.inert = true;
    try { return nativeModal.call(this); } finally { this.inert = false; }
  };
  // Párbeszédablak, új lap, letöltés és űrlap (ha a projekt engedi): a lejátszás nálunk nem nyithat, nem tölthet le és nem
  // küldhet semmit, csak a vezetőnél. A `confirm` válasza nálunk „nem”, a `prompt`-é üres: ha az oldal ettől mást mutat, az
  // Újratöltés hozza egyformára.
  for (const [name, answer] of [["alert", undefined], ["confirm", false], ["prompt", null], ["open", null], ["print", undefined]]) {
    const native = window[name];
    if (typeof native === "function") window[name] = function (...parameters) { return recent() ? answer : native.apply(window, parameters); };
  }
  const leaves = link => link.hasAttribute("download") || /^_blank$/i.test(link.target);
  const nativeClick = HTMLElement.prototype.click;
  HTMLElement.prototype.click = function () {
    // A dokumentumba be nem tett link (a szokásos letöltési fogás) eseménye nem ér el az ablakig.
    if (recent() && this instanceof HTMLAnchorElement && !this.isConnected && leaves(this)) return;
    if (this instanceof HTMLAnchorElement && !this.isConnected) ownDownload(this);
    return nativeClick.call(this);
  };
  window.addEventListener("click", event => {
    const link = event.isTrusted || !recent() ? null : event.composedPath().find(one => one instanceof HTMLAnchorElement);
    if (link && leaves(link)) event.preventDefault();
  });
  window.addEventListener("submit", event => { if (recent()) event.preventDefault(); });
  const nativeSubmit = HTMLFormElement.prototype.submit;
  HTMLFormElement.prototype.submit = function () { if (!recent()) return nativeSubmit.call(this); };
  // Belső elem görgetése a követőnél: a két jelzés közti idő alatt simítva; nagy ugrás azonnal.
  const scrollGlides = new WeakMap();
  function scrollInner(element, [x, y]) {
    const fromX = element.scrollLeft, fromY = element.scrollTop, start = performance.now(), token = {};
    scrollGlides.set(element, token);
    const set = t => element.scrollTo({left: fromX + (x - fromX) * t, top: fromY + (y - fromY) * t, behavior: "instant"});
    if (document.hidden || Math.abs(y - fromY) > 2 * element.clientHeight || Math.abs(x - fromX) > 2 * element.clientWidth) { set(1); return; }
    const step = now => {
      if (scrollGlides.get(element) !== token) return;
      const t = Math.min(1, Math.max(0, (now - start) / 100));
      set(t);
      if (t < 1) nativeFrame(step); else scrollGlides.delete(element);
    };
    nativeFrame(step);
  }
  // Saját művelet: innentől az oldal a felhasználóé, a kérései mennek.
  for (const type of ["pointerdown", "keydown"]) window.addEventListener(type, event => { if (event.isTrusted) replayedAt = -Infinity; }, {capture: true, passive: true});
  function replay(message) {
    const element = typeof message.selector === "string" ? find(message.selector) : null;
    if (message.kind === "scroll") {
      if (element && Array.isArray(message.to) && message.to.length === 2 && message.to.every(Number.isFinite) && !secret(element)) scrollInner(element, message.to);
      return;
    }
    settleChange(message.kind === "key" && message.key === "Enter" ? null : element);
    if (message.kind === "click" && element && Array.isArray(message.point)) {
      const box = element.getBoundingClientRect(), x = box.left + box.width * message.point[0], y = box.top + box.height * message.point[1];
      const hit = document.elementFromPoint(x, y), target = hit && element.contains(hit) ? hit : element;
      target.closest?.("a, button, input, select, textarea, [tabindex]")?.focus?.({preventScroll: true});
      for (const type of ["pointerdown", "mousedown", "pointerup", "mouseup", "click"]) {
        const Kind = type.startsWith("pointer") && window.PointerEvent ? PointerEvent : MouseEvent;
        target.dispatchEvent(new Kind(type, {bubbles: true, cancelable: true, composed: true, view: window, clientX: x, clientY: y, button: 0, detail: 1}));
      }
    } else if (message.kind === "input" && element && typeof message.value === "string" && !secret(element)) {
      if (element.type === "checkbox" || element.type === "radio") element.checked = message.checked === true; else setValue(element, message.value);
      element.dispatchEvent(new Event("input", {bubbles: true}));
      if (typed(element)) changed = element; else element.dispatchEvent(new Event("change", {bubbles: true}));
    } else if (message.kind === "key" && typeof message.key === "string") {
      const target = element ?? (virtualFocus?.isConnected ? virtualFocus : document.activeElement) ?? document.body, mods = Array.isArray(message.mods) ? message.mods : [];
      let prevented = false;
      for (const type of ["keydown", "keyup"]) {
        const event = new KeyboardEvent(type, {bubbles: true, cancelable: true, composed: true, view: window,
          key: message.key, code: typeof message.code === "string" ? message.code : "", shiftKey: mods[0] === true, ctrlKey: mods[1] === true, altKey: mods[2] === true, metaKey: mods[3] === true});
        if (!target.dispatchEvent(event) && type === "keydown") prevented = true;
      }
      // A szintetikus billentyű alapművelete nem fut le: az Enter egysoros mezőben – mint a böngészőben – elküldi az
      // űrlapot (implicit beküldés: van küldőgombja, vagy egyetlen szövegmezője van), ha az oldal nem állította meg.
      if (!prevented && message.key === "Enter" && !mods.some(Boolean)) implicitSubmit(target);
      if (!prevented && message.key === "Escape") dismiss();
    }
  }
  // Az Esc alapművelete: a legfelső magától záródó buborék (`popover`), különben a legutóbb nyitott felugró ablak bezárása.
  // Az ablak előbb `cancel` eseményt kap: ha az oldal megállítja, nyitva marad (mint a böngészőben).
  function dismiss() {
    try {
      const bubble = [...document.querySelectorAll("[popover]:popover-open")].filter(one => one.popover !== "manual").at(-1);
      if (bubble) { bubble.hidePopover(); return; }
    } catch { /* a böngésző nem ismeri a popovert */ }
    const dialog = modals.filter(one => one.open && one.isConnected).at(-1);
    if (dialog && dialog.dispatchEvent(new Event("cancel", {cancelable: true}))) dialog.close();
  }
  const textInputs = new Set(["text", "search", "email", "url", "tel", "password", "number", "date", "datetime-local", "month", "week", "time"]);
  function implicitSubmit(field) {
    const form = field?.form;
    if (!form || field.tagName !== "INPUT" || !textInputs.has(field.type) || field.disabled || field.readOnly) return;
    const submit = [...form.elements].find(item => item.type === "submit" && !item.disabled && (item.tagName === "BUTTON" || item.tagName === "INPUT"));
    const fields = [...form.elements].filter(item => item.tagName === "INPUT" && textInputs.has(item.type));
    if (!submit && fields.length !== 1) return;
    try { if (submit) submit.click(); else form.requestSubmit?.(); } catch { /* érvénytelen küldőgomb */ }
  }

  // --- Görgetősáv a szerkesztőben (editor.js LiveFrame: saját sáv a doboz szélén, nagyítástól független vastagsággal).
  // A vászon átméretezett elemében a natív sáv nem mindenhol húzható (Safari), és passzív dobozon az egér a vászoné –
  // ezért az oldal saját sávja rejtve van, a görgetés helye és a teljes méret változáskor (képkockánként legfeljebb
  // egyszer) megy a szerkesztőnek (`metrics`), a saját sáv húzása `scroll` üzenettel jön vissza. Csak a dokumentum
  // görgetése; az oldal belső görgethető elemei a sajátjukat tartják.
  let lastMetrics = "", metricsQueued = false;
  // Az oldal háttérszíne (a törzsé, annak híján a gyökéré): a szerkesztő ezt mutatja, amikor az ablakot nem rajzolja és nincs képe.
  function pageColor() {
    for (const element of [document.body, document.documentElement]) {
      const color = element ? getComputedStyle(element).backgroundColor : "";
      if (/^rgb\(/.test(color)) return color;
    }
    return "rgb(255, 255, 255)";
  }
  function tellMetrics() {
    metricsQueued = false;
    const root = document.scrollingElement ?? document.documentElement;
    // `elements`: az oldal elemszáma (kerekítve, hogy ne küldjön minden apró változásra) – a szerkesztő ebből becsüli az ablak memóriáját.
    const body = {scroll: [window.scrollX, window.scrollY], size: [root.scrollWidth, root.scrollHeight], viewport: [window.innerWidth, window.innerHeight],
      elements: Math.ceil(document.getElementsByTagName("*").length / 250) * 250, color: pageColor()};
    const key = JSON.stringify(body);
    if (key === lastMetrics) return;
    lastMetrics = key;
    send("metrics", body);
  }
  // A saját képkocka-kérés (nem a megállításkor visszatartott `requestAnimationFrame`): megállított oldalon is jár.
  function queueMetrics() { if (!metricsQueued) { metricsQueued = true; nativeFrame(tellMetrics); } }
  function trackMetrics() {
    hideScrollbars();
    window.addEventListener("scroll", queueMetrics, {passive: true});
    window.addEventListener("resize", queueMetrics);
    const resize = new ResizeObserver(queueMetrics);
    resize.observe(document.documentElement);
    if (document.body) resize.observe(document.body);
  }

  // --- Pillanatkép: a DOM sorosítása a számított stílusokkal (5.6). Az erőforrások (kép, háttér, betű) címét a szülő
  // tölti le és ágyazza be: innen (átlátszatlan origin) a letöltött bájtok nem olvashatók.
  const skipped = new Set(["SCRIPT", "NOSCRIPT", "TEMPLATE", "LINK", "META", "BASE", "TITLE", "HEAD", "STYLE", "IFRAME", "OBJECT", "EMBED"]);
  const xhtml = "http://www.w3.org/1999/xhtml";
  // A számított stílus sorosítása, szűkítve (BUGS.md „A sorosított oldal nagy”): egy tulajdonság kimarad, ha az értéke a
  // tag alapértéke (`baseline`: ugyanilyen elem egy árnyék-gyökérben, ahová az oldal stíluslapjai nem érnek el, a gazdáján
  // `all: initial`) ÉS a szülő értéke is ugyanez. Így a pillanatképben öröklődve és alapértékként is ugyanaz jön ki, akár
  // öröklődő a tulajdonság, akár nem. A gyökérelem (és az SVG) mindent visz: azt a vászon környezete venné körül.
  let baselineHost = null;
  const baselines = new Map();
  function baseline(element, pseudo) {
    const key = element.localName + "|" + (pseudo ?? "");
    if (baselines.has(key)) return baselines.get(key);
    let values = null;
    try {
      if (!baselineHost) {
        baselineHost = document.createElement("div");
        baselineHost.setAttribute("data-tn-baseline", "");
        baselineHost.style.cssText = "all:initial;position:absolute;left:-10000px;top:0;width:0;height:0;overflow:hidden;visibility:hidden;";
        baselineHost.attachShadow({mode: "open"});
        document.documentElement.appendChild(baselineHost);
      }
      const sample = document.createElementNS(xhtml, element.localName === "html" || element.localName === "body" ? "div" : element.localName);
      baselineHost.shadowRoot.replaceChildren(sample);
      const computed = getComputedStyle(sample, pseudo);
      values = new Map();
      for (let index = 0; index < computed.length; index++) values.set(computed[index], computed.getPropertyValue(computed[index]));
    } catch { values = null; }
    baselines.set(key, values);
    return values;
  }
  // A vonalvastagság (keret, körvonal, hasábvonal) kiszámolt alapértéke 0, mert a stílusa `none` – a valódi kezdőértéke
  // viszont `medium` (3 px). Ha az elemnek van vonalstílusa (pl. `* {border: 0 solid}`), a 0 sem hagyható el: a képen 3 px-es
  // keret jelenne meg, ami a feliratokat is áttördelné.
  const lineWidth = /^(?:border-(?!image).+|outline|column-rule)-width$/;
  const drawnWidth = (computed, name) => lineWidth.test(name) && computed.getPropertyValue(name.replace(/width$/, "style")) !== "none";
  function styleText(element, pseudo, parentStyle) {
    const computed = getComputedStyle(element, pseudo);
    const defaults = parentStyle && element.namespaceURI === xhtml ? baseline(element, pseudo) : null;
    let text = "";
    for (let index = 0; index < computed.length; index++) {
      const name = computed[index], value = computed.getPropertyValue(name);
      if (!value) continue;
      if (defaults && defaults.get(name) === value && parentStyle.getPropertyValue(name) === value && !drawnWidth(computed, name)) continue;
      text += name + ":" + value + ";";
    }
    return text;
  }
  // A látható rész (docs/web-alvo-allapot-plan.md „Gyorsítás”): a képen csak a nézetablak látszik, a sorosítás ideje
  // viszont az elemek számával arányos (elemenként a teljes kiszámolt stílus). A nézetablakot (ráhagyással) nem érintő
  // részfák tartalma ezért kimarad: a blokkszintű, képpontban ismert méretű elem üres dobozként megy át (a saját
  // stílusával: a helye és a mérete megmarad, így a látható rész nem csúszik el). Sorközi elem tartalma megmarad (a
  // kihagyása áttördelné a látható szöveget). `visible`: a nézetablakot érintő elemek és az őseik.
  const prunable = new Set(["block", "flex", "grid", "flow-root", "list-item"]);
  function visibleElements(margin = 64) {
    const visible = new WeakSet(), width = window.innerWidth, height = window.innerHeight;
    for (const element of document.documentElement.getElementsByTagName("*")) {
      const rect = element.getBoundingClientRect();
      if (!(rect.width || rect.height) || rect.bottom < -margin || rect.top > height + margin || rect.right < -margin || rect.left > width + margin) continue;
      for (let at = element; at && !visible.has(at); at = at.parentElement) visible.add(at);
    }
    return visible;
  }
  // Automatikus margó (`margin: auto` – középre igazítás): a kiszámolt stílus flex- és rácselemen 0-t ad rá (a böngésző
  // a szabad helyet az elrendezéskor osztja ki), a képen a doboz a szélre csúszna. A megadott érték a
  // `computedStyleMap`-ből olvasható (ahol van): az `auto` oldalak a stílus végére kerülnek.
  // `computedStyleMap` nélkül (Firefox, régebbi Safari) a tartalék: a stíluslapok `auto` margójú szabályai (és a saját
  // `style` attribútum), az elemre illő szelektorral; a kaszkád felülírását és a specificitást nem nézi, a médiafeltételt igen.
  const sides = ["left", "right", "top", "bottom"];
  let autoRules = null, autoRulesAt = 0;
  function collectAutoRules() {
    const now = performance.now();
    if (autoRules && now - autoRulesAt < 1000) return autoRules;
    autoRules = [];
    autoRulesAt = now;
    const visit = (rules, media) => {
      for (const rule of rules ?? []) {
        if (rule.cssRules && rule.media) { visit(rule.cssRules, rule.media.mediaText ? [...media, rule.media.mediaText] : media); continue; }
        if (rule.cssRules && !rule.selectorText) { visit(rule.cssRules, media); continue; }
        if (!rule.selectorText || !rule.style) continue;
        const auto = sides.filter(side => rule.style.getPropertyValue("margin-" + side).trim() === "auto");
        if (auto.length) autoRules.push({selector: rule.selectorText, media, auto});
      }
    };
    for (const sheet of document.styleSheets) {
      try { visit(sheet.cssRules, sheet.media?.mediaText ? [sheet.media.mediaText] : []); } catch { /* idegen eredetű stíluslap */ }
    }
    return autoRules;
  }
  function autoMargins(element) {
    const map = element.computedStyleMap?.();
    let text = "";
    if (map) {
      for (const side of sides) {
        try { if (String(map.get("margin-" + side)) === "auto") text += "margin-" + side + ":auto;"; } catch {}
      }
      return text;
    }
    const found = new Set(sides.filter(side => element.style?.getPropertyValue("margin-" + side).trim() === "auto"));
    for (const rule of collectAutoRules()) {
      if (rule.auto.every(side => found.has(side))) continue;
      try {
        if (rule.media.every(query => matchMedia(query).matches) && element.matches(rule.selector)) rule.auto.forEach(side => found.add(side));
      } catch { /* érvénytelen szelektor ebben a böngészőben */ }
    }
    for (const side of sides) if (found.has(side)) text += "margin-" + side + ":auto;";
    return text;
  }
  // Teljes oldalas kép (kép mód): a képen nincs görgetés, a „képernyő” maga a teljes oldal. A képernyőhöz rögzített elem
  // (`position: fixed`) ezért az oldalhoz rögzül (`absolute`, a legközelebbi helyzetes őséhez mérve): a teljes képernyőt
  // fedő réteg (pl. halványító ál-elem) az ősét fedi, az alsó sáv az oldal aljára, a többi a kezdőhelyére kerül.
  let resting = false;
  function unpinned(style) {
    if (style.position !== "fixed") return "";
    const px = name => parseFloat(style.getPropertyValue(name)) || 0;
    const wide = window.innerWidth, tall = window.innerHeight;
    let text = "position:absolute;";
    if (Math.abs(px("left")) < 1 && Math.abs(px("right")) < 1 && Math.abs(px("width") - wide) < 2) text += "width:auto;";
    if (Math.abs(px("top")) < 1 && Math.abs(px("bottom")) < 1 && Math.abs(px("height") - tall) < 2) text += "height:auto;";
    else if (px("top") + px("height") / 2 > tall / 2) text += "top:auto;";
    else text += "bottom:auto;";
    return text;
  }
  // Nyugalmi állapot a teljes oldalas képhez: a véges, időalapú animációk a végükre ugranak; a görgetéshez kötöttek
  // (`animation-timeline: view()` / `scroll()`) azt az állapotot veszik fel, amelyben az elem a képernyő közepén állna
  // (a belépő animáció kész, a kilépő még nem indult el) – görgetés nélkül a kezdőállapotukban (pl. átlátszón)
  // maradnának. Az animáció ettől leválik a görgetésről: a kép után az élő ablak megszűnik (kép mód) vagy újratöltődik.
  // A már nyugalmi állapotba tett (időtengelyre átírt, megállított) görgetéses animációk: az ismételt hívás nem nyúl
  // hozzájuk (különben időalapúnak látszanának, és a végükre ugranának).
  const rested = new WeakSet();
  function rest() {
    const edge = (range, fallback) => {
      if (!range || typeof range !== "object") return fallback;
      const offset = typeof range.offset?.value === "number" ? range.offset.value / 100 : fallback;
      // A tartomány helye a teljes áthaladáson (cover 0–1), közelítve: belépés az első, kilépés az utolsó harmad.
      switch (range.rangeName) {
        case "entry": case "entry-crossing": return offset / 3;
        case "exit": case "exit-crossing": return 2 / 3 + offset / 3;
        case "contain": return 1 / 3 + offset / 3;
        default: return offset;
      }
    };
    for (const animation of document.getAnimations?.() ?? []) {
      if (rested.has(animation)) continue;
      try {
        const timing = animation.effect?.getComputedTiming?.();
        if (!animation.timeline || animation.timeline instanceof DocumentTimeline) {
          if (timing && Number.isFinite(timing.endTime) && animation.playState !== "finished") animation.finish();
          continue;
        }
        const start = edge(animation.rangeStart, 0), end = edge(animation.rangeEnd, 1);
        const progress = end <= .5 ? 1 : start >= .5 ? 0 : (.5 - start) / (end - start);
        animation.effect.updateTiming({duration: 1000, delay: 0, endDelay: 0, iterations: 1, fill: "both"});
        animation.timeline = document.timeline;
        animation.pause();
        animation.currentTime = progress * 1000;
        rested.add(animation);
      } catch { /* nem támogatott böngésző vagy animációfajta: marad, ahogy van */ }
    }
  }
  function copy(element, output, rules, counter, parentStyle = null, visible = null) {
    if (skipped.has(element.tagName) || element === baselineHost) return null;
    let clone;
    if (element instanceof HTMLCanvasElement) {
      clone = output.createElementNS(xhtml, "img");
      try { clone.setAttribute("src", element.toDataURL()); } catch { /* szennyezett vászon: üres hely marad */ }
    } else if (element instanceof HTMLVideoElement) {
      clone = output.createElementNS(xhtml, "div");
    } else if (element.namespaceURI === xhtml) {
      // A html és a body helyett div: a rajz egy foreignObject belsejébe kerül.
      const tag = element === document.documentElement || element === document.body ? "div" : element.localName;
      clone = output.createElementNS(xhtml, tag);
      for (const name of ["src", "alt", "type", "value", "placeholder", "rows", "cols", "colspan", "rowspan", "width", "height", "checked", "selected", "disabled"]) {
        if (element.hasAttribute(name)) clone.setAttribute(name, element.getAttribute(name));
      }
      if (element instanceof HTMLImageElement && element.currentSrc) clone.setAttribute("src", element.currentSrc);
      if (element instanceof HTMLInputElement) { clone.setAttribute("value", element.value); if (element.checked) clone.setAttribute("checked", ""); }
    } else {
      // SVG és más névtér: a szerkezet és az attribútumok változatlanul.
      clone = output.createElementNS(element.namespaceURI, element.localName);
      for (const attribute of element.attributes) {
        if (!/^on/i.test(attribute.name)) try { clone.setAttribute(attribute.name, attribute.value); } catch { /* érvénytelen név */ }
      }
    }
    const ownStyle = getComputedStyle(element);
    clone.setAttribute("style", styleText(element, null, parentStyle) + autoMargins(element) + (resting ? unpinned(ownStyle) : ""));
    if (visible && !visible.has(element) && element.namespaceURI === xhtml && element !== document.body && element !== document.documentElement &&
        prunable.has(ownStyle.display) && ownStyle.height.endsWith("px") && ownStyle.width.endsWith("px")) { counter.pruned++; return clone; }
    // Az ál-elemek (::before, ::after) tartalma osztályszabályként megy át: inline stílusban nem adható meg.
    for (const pseudo of ["::before", "::after"]) {
      const content = getComputedStyle(element, pseudo).content;
      if (!content || content === "none" || content === "normal") continue;
      const name = "tn-p" + counter.next++;
      clone.setAttribute("class", ((clone.getAttribute("class") ?? "") + " " + name).trim());
      rules.push("." + name + pseudo + "{" + styleText(element, pseudo, ownStyle) + (resting ? unpinned(getComputedStyle(element, pseudo)) : "") + "}");
    }
    if (element instanceof HTMLTextAreaElement) { clone.textContent = element.value; return clone; }
    for (const child of element.childNodes) {
      if (child.nodeType === Node.TEXT_NODE) clone.appendChild(output.createTextNode(child.nodeValue));
      else if (child.nodeType === Node.ELEMENT_NODE) { const made = copy(child, output, rules, counter, ownStyle, visible); if (made) clone.appendChild(made); }
    }
    return clone;
  }
  // Más originű stíluslap betűi (pl. Google Fonts) a képhez. A szerkesztő csak a saját szerver címeit tölti le, a más
  // originű lap szövegét nem is olvashatja – a képen tartalék betű lett volna. Safari (18.6) a homokozós iframe-ben a
  // CSP ellenére betölti ezeket (élőben a valódi betű látszik), Chrome nem (ott a letöltés itt is elbukik, a kép a
  // tartalékkal egyezik az élővel). Csak az oldalon ténylegesen betöltött változatok (család, stílus, vastagság,
  // karaktertartomány) jönnek, `data:` címmel; a letöltés lapéletre megmarad.
  const fontData = new Map();   // cím → Promise<data: cím | null>
  const fontLimits = {sheets: 16, files: 32, bytes: 8 << 20};
  const fontKey = (family, style, weight, range) => [family.replace(/^["']|["']$/g, "").trim().toLowerCase(), (style || "normal").trim().toLowerCase(),
    String(weight || "400").trim().toLowerCase().replace(/^normal$/, "400").replace(/^bold$/, "700"), unicodeRanges(range)];
  // Karaktertartomány egységes alakban (`U+0-FF` és `U+0000-00FF`, `U+4??` egyezzen): kezdet–vég számpárok.
  const unicodeRanges = range => (range || "U+0-10FFFF").split(",").map(part => {
    const [from, to] = part.trim().replace(/^U\+/i, "").split("-");
    const start = parseInt(from.replace(/\?/g, "0"), 16), end = to ? parseInt(to, 16) : parseInt(from.replace(/\?/g, "F"), 16);
    return start.toString(16) + "-" + end.toString(16);
  }).join(",");
  const asData = blob => new Promise(resolve => { const reader = new FileReader(); reader.onload = () => resolve(reader.result); reader.onerror = () => resolve(null); reader.readAsDataURL(blob); });
  async function foreignFonts() {
    const used = new Set();
    for (const face of document.fonts ?? []) if (face.status === "loaded") used.add(fontKey(face.family, face.style, face.weight, face.unicodeRange).join("|"));
    if (!used.size) return "";
    const sheets = [...document.styleSheets].map(sheet => sheet.href).filter(href => { try { return href && new URL(href).origin !== location.origin; } catch { return false; } });
    const faces = [];
    let files = 0, bytes = 0;
    for (const href of [...new Set(sheets)].slice(0, fontLimits.sheets)) {
      let css = "";
      try { const response = await fetch(href, {mode: "cors", credentials: "omit"}); if (response.ok) css = await response.text(); } catch { continue; }
      for (const [rule] of css.matchAll(/@font-face\s*\{[^}]*\}/g)) {
        const value = name => rule.match(new RegExp("(?:^|[;{\\s])" + name + "\\s*:\\s*([^;}]*)", "i"))?.[1] ?? "";
        if (!used.has(fontKey(value("font-family"), value("font-style"), value("font-weight"), value("unicode-range")).join("|"))) continue;
        const source = rule.match(/url\(\s*["']?([^"')\s]+)["']?\s*\)/)?.[1];
        if (!source || files >= fontLimits.files) continue;
        let address;
        try { address = new URL(source, href).href; } catch { continue; }
        files++;
        if (!fontData.has(address)) fontData.set(address, (async () => {
          try { const response = await fetch(address, {mode: "cors", credentials: "omit"}); return response.ok ? await asData(await response.blob()) : null; } catch { return null; }
        })());
        const data = await fontData.get(address);
        if (!data || (bytes += data.length) > fontLimits.bytes) continue;
        faces.push(rule.replace(/src\s*:[^;}]*/i, 'src:url("' + data + '")'));
      }
    }
    return faces.join("\n");
  }
  // `full` (kép mód): a teljes oldal, a tetejétől – nem a nézetablak. A köthető elemek helye (`targets`: választó →
  // téglalap a dokumentumban) is megy, hogy a képen is lehessen elemre vonalat kötni.
  function capture(anchors = [], full = false) {
    const began = performance.now();
    // A kért horgonyok helye a nézetablakban (a kép kísérő adataihoz).
    const rects = {};
    for (const selector of anchors) { const element = find(selector); rects[selector] = element ? rectOf(element) : null; }
    const output = document.implementation.createDocument(xhtml, "div", null), rules = [];
    const counter = {next: 0, pruned: 0};
    resting = full;
    let root;
    try { root = copy(document.documentElement, output, rules, counter, null, full ? null : visibleElements()); } finally { resting = false; }
    baselineHost?.remove();
    baselineHost = null;
    const page = document.scrollingElement ?? document.documentElement;
    // Kép mód: a doboznál (nézetablaknál) szélesebb tartalom is rajta van a képen (vízszintesen görgethető oldal); a
    // néhány képpontos túllógás nem számít annak.
    const width = full && page.scrollWidth > window.innerWidth + 4 ? Math.min(16000, page.scrollWidth) : window.innerWidth, height = full ? Math.min(40000, Math.max(window.innerHeight, page.scrollHeight)) : window.innerHeight;
    let targets;
    if (full) {
      targets = {};
      let count = 0;
      for (const element of document.querySelectorAll(choosable)) {
        if (count >= 400) break;
        const box = element.getBoundingClientRect();
        if (box.width < 8 || box.height < 8 || box.top + window.scrollY > height) continue;
        const selector = selectorOf(element);
        if (!selector || selector in targets) continue;
        targets[selector] = [box.left + window.scrollX, box.top + window.scrollY, box.width, box.height].map(value => Math.round(value * 10) / 10);
        count++;
      }
      for (const selector of anchors) { const element = find(selector); if (element && !(selector in targets)) { const box = element.getBoundingClientRect();
        targets[selector] = [box.left + window.scrollX, box.top + window.scrollY, box.width, box.height].map(value => Math.round(value * 10) / 10); } }
    }
    // A látott állapot: a nézetablak mérete, a görgetés eltolásával.
    const frame = output.documentElement;
    // A vászon háttere: a böngésző a gyökérelem (ennek híján a body) hátterét a teljes nézetablakra kiterjeszti, a
    // másolatban ez elveszne – a nézetablaknál rövidebb oldal alatt üres sáv maradna. Háttér nélkül fehér.
    const painted = element => { const style = element && getComputedStyle(element);
      return style && (style.backgroundImage !== "none" || !/^(transparent|rgba\(0, 0, 0, 0\))$/.test(style.backgroundColor)) ? style.background : null; };
    const canvas = (painted(document.documentElement) ?? painted(document.body) ?? "#fff").replace(/"/g, "'");
    frame.setAttribute("style", "width:" + width + "px;height:" + height + "px;overflow:hidden;position:relative;margin:0;background:" + canvas + ";");
    const shift = output.createElementNS(xhtml, "div");
    shift.setAttribute("style", "position:absolute;left:" + -window.scrollX + "px;top:" + -window.scrollY + "px;width:" +
      document.documentElement.scrollWidth + "px;");
    shift.appendChild(root);
    frame.appendChild(shift);
    // A betűk (@font-face) a lapok stíluslapjaiban vannak: innen nem olvashatók (más origin), a szülő tölti le őket.
    const sheets = [], inline = [];
    for (const sheet of document.styleSheets) {
      if (sheet.href) sheets.push(sheet.href); else if (sheet.ownerNode?.textContent) inline.push(sheet.ownerNode.textContent);
    }
    return {markup: new XMLSerializer().serializeToString(frame), rules: rules.join("\n"), sheets, inline, base: document.baseURI, targets,
      size: [width, height], view: window.innerWidth, scroll: [window.scrollX, window.scrollY], rects, elements: document.getElementsByTagName("*").length, pruned: counter.pruned,
      ms: Math.round(performance.now() - began)};
  }

  // --- Megállítás (`freeze`): a passzív (nem interaktív) élő ablak áll, csak az interaktív fut (editor.js); régebben
  // csak a szerkesztő mozdulatai alatt állt. Safariban az oldal a szerkesztővel közös szálon fut, egy
  // folyamatosan animált oldal (pl. elmosott, mozgó SVG-háttér) a pásztázást és a húzást is akasztja. Megállítva az
  // időalapú animációk szünetelnek (a görgetéshez kötöttek nem: azok maguktól állnak), a képkocka-visszahívások várnak;
  // elengedéskor onnan folytatódnak. A visszahívások csomagolása a híd betöltésekor történik (az oldal szkriptjei előtt),
  // megállítás nélkül csak továbbad.
  const nativeFrame = window.requestAnimationFrame.bind(window), nativeCancel = window.cancelAnimationFrame.bind(window);
  let frozen = false, heldID = 0;
  const held = new Map(), paused = new Set();
  window.requestAnimationFrame = callback => { if (!frozen) return nativeFrame(callback); held.set(--heldID, callback); return heldID; };
  window.cancelAnimationFrame = id => { if (id < 0) held.delete(id); else nativeCancel(id); };
  // Időzítők: a megállított oldalon az ismétlődő időzítő (`setInterval`: óra, számláló, körhinta) és a rövid, 1–100 ms-os
  // `setTimeout` (időzítős animációs ciklus) visszahívása vár, elengedéskor egyszer lefut (az ismétlődő a közben kimaradt
  // ütemek helyett egyszer). A 0 ms-os és a hosszabb `setTimeout` (indulás, hálózat, újrapróbálás) fut tovább: az oldal
  // betöltése megállítva is befejeződik. Az azonosítók a böngészőéi maradnak (a törlés ugyanúgy működik).
  const nativeTimeout = window.setTimeout.bind(window), nativeClearTimeout = window.clearTimeout.bind(window);
  const nativeInterval = window.setInterval.bind(window), nativeClearInterval = window.clearInterval.bind(window);
  const heldTimers = new Map();
  window.setTimeout = function (callback, delay, ...rest) {
    if (typeof callback !== "function") return nativeTimeout(callback, delay, ...rest);
    const short = Number(delay) >= 1 && Number(delay) <= 100;
    const id = nativeTimeout(() => { if (frozen && short) heldTimers.set(id, () => callback(...rest)); else callback(...rest); }, delay);
    return id;
  };
  window.setInterval = function (callback, delay, ...rest) {
    if (typeof callback !== "function") return nativeInterval(callback, delay, ...rest);
    const id = nativeInterval(() => { if (frozen) heldTimers.set(id, () => callback(...rest)); else callback(...rest); }, delay);
    return id;
  };
  window.clearTimeout = id => { heldTimers.delete(id); nativeClearTimeout(id); };
  window.clearInterval = id => { heldTimers.delete(id); nativeClearInterval(id); };
  // A megállított oldalon induló animáció (CSS-animáció, átmenet, `element.animate()`) és lejátszás (videó, hang) is
  // azonnal megáll.
  const nativeAnimate = Element.prototype.animate;
  if (nativeAnimate) Element.prototype.animate = function (...parameters) {
    const animation = nativeAnimate.apply(this, parameters);
    if (frozen) { try { animation.pause(); paused.add(animation); } catch {} }
    return animation;
  };
  const pausedMedia = new Set();
  // Felfüggesztéskor a végtelen animáció megáll; a véges (pl. betöltéskor beúsztató, `both` kitöltésű) a végállapotába
  // ugrik – megállítva a kezdő, láthatatlan állapotában maradna (pl. a hero kép), és a felfüggesztett oldal üres lenne.
  function holdAnimations() {
    for (const animation of document.getAnimations?.() ?? []) {
      if (animation.playState !== "running" || (animation.timeline && !(animation.timeline instanceof DocumentTimeline))) continue;
      try {
        if (Number.isFinite(animation.effect?.getComputedTiming?.().endTime)) animation.finish();
        else { animation.pause(); paused.add(animation); }
      } catch {}
    }
  }
  function holdMedia(media) { if (!media.paused) { media.pause(); pausedMedia.add(media); } }
  for (const type of ["animationstart", "transitionrun"]) window.addEventListener(type, () => { if (frozen) holdAnimations(); }, true);
  window.addEventListener("play", event => { if (frozen && event.target instanceof HTMLMediaElement) holdMedia(event.target); }, true);
  function freeze(on) {
    if (on === frozen) return;
    frozen = on;
    if (on) {
      holdAnimations();
      for (const media of document.querySelectorAll("video, audio")) holdMedia(media);
      return;
    }
    for (const animation of paused) { try { if (animation.playState === "paused") animation.play(); } catch {} }
    paused.clear();
    for (const media of pausedMedia) media.play?.().catch?.(() => {});
    pausedMedia.clear();
    const waiting = [...held.values()];
    held.clear();
    for (const callback of waiting) nativeFrame(callback);
    const timers = [...heldTimers.values()];
    heldTimers.clear();
    for (const callback of timers) nativeTimeout(callback, 0);
  }

  // --- Effektek szüneteltetése (`effects`): a vászon nagyítása közben az oldal elmosásai, szűrői és saját rétegei kikapcsolnak
  // (Safari ezeket minden léptékváltáskor a szerkesztő szálán rajzolja újra; editor.js suspendLive). Visszakapcsoláskor az
  // oldal `transition: all` szabálya ne animálja vissza az elmosást: az áttűnések a csere idejére tiltva.
  const suspendedRule = "backdrop-filter: none !important; -webkit-backdrop-filter: none !important; filter: none !important; will-change: auto !important;";
  let effectSheet = null;
  function effects(on) {
    if (on === !effectSheet) return;
    const apply = body => effectSheet.replaceSync("*, *::before, *::after { " + body + " transition: none !important; }");
    const flush = () => { if (document.body) getComputedStyle(document.body).transitionProperty; document.getAnimations?.(); };
    try {
      if (!on) {
        effectSheet = new CSSStyleSheet();
        apply(suspendedRule);
        document.adoptedStyleSheets = [...document.adoptedStyleSheets, effectSheet];
        return;
      }
      const sheet = effectSheet;
      apply("");
      flush();
      effectSheet = null;
      document.adoptedStyleSheets = document.adoptedStyleSheets.filter(other => other !== sheet);
    } catch { effectSheet = null; }
  }

  window.addEventListener("message", event => {
    if (renderer || event.source !== parent) return;
    const message = event.data;
    if (!message || message.tn !== 1 || typeof message.type !== "string") return;
    if (message.type === "hello") { start(); return; }
    if (!started) return;
    if (message.type === "interactive") { interactive = message.on === true; touched = false; lockWheel(!interactive); return; }
    if (message.type === "watch" && Array.isArray(message.selectors)) {
      watch(message.selectors.filter(selector => typeof selector === "string" && selector.length <= 256).slice(0, 64));
      return;
    }
    if (message.type === "pick") {
      const point = message.point;
      pick(point && Number.isFinite(point.x) && Number.isFinite(point.y) ? point : null);
      return;
    }
    // `pause`: a szerkesztő mozdulata alatt a lejátszás is vár.
    if (message.type === "freeze") { nativeClearTimeout(thawTimer); thawTimer = 0; freeze(message.on === true); replayPaused = message.pause === true; resumeReplay(); return; }
    if (message.type === "effects") { effects(message.on !== false); return; }
    if (message.type === "scroll") {
      if (Array.isArray(message.to) && message.to.length === 2 && message.to.every(Number.isFinite)) window.scrollTo({left: message.to[0], top: message.to[1], behavior: "instant"});
      return;
    }
    if (message.type === "reload") { location.reload(); return; }
    if (message.type === "goto") {
      // Aloldal: csak ugyanezen a szerveren, a .web-en belüli útvonal (a szülő is ellenőrzi); utána a görgetés.
      if (typeof message.path === "string" && message.path.startsWith("/") && !message.path.startsWith("//") && message.path !== path()) { location.assign(message.path); return; }
      if (!Array.isArray(message.scroll) || !message.scroll.every(Number.isFinite)) return;
      // Elemhez kötött görgetés: a vezető tetején álló elem ugyanoda kerül (a cél ebből számolva); ha nincs meg, a képpont.
      const found = message.at && typeof message.at.selector === "string" && Number.isFinite(message.at.offset) ? find(message.at.selector) : null;
      const at = message.at, anchor = found && !pinned(found) ? found : null;
      const x = message.scroll[0], y = anchor ? window.scrollY + anchor.getBoundingClientRect().top - at.offset : message.scroll[1];
      const ms = Number(message.glide);
      // Simítás, ha nem nagy ugrás (két képernyőnyinél kisebb; felfüggesztett oldalon is: a híd saját képkockájával);
      // egyébként azonnal.
      if (ms > 0 && ms <= 2000 && Math.abs(y - window.scrollY) < 2 * window.innerHeight && Math.abs(x - window.scrollX) < 2 * window.innerWidth) { glideTo(x, y, ms); return; }
      glide = null;
      window.scrollTo({left: x, top: y, behavior: "instant"});
      return;
    }
    if (message.type === "lead") { if (message.on !== true) flushPending(); leading = message.on === true; strict = message.strict === true; if (Number(message.pace) >= 16) navPace = Math.min(1000, Number(message.pace)); return; }
    if (message.type === "anchor") { anchoring = message.on === true; if (Number(message.pace) >= 16) navPace = Math.min(1000, Number(message.pace)); return; }
    if (message.type === "replay") { queueReplay(message); return; }
    if (message.type === "capture") {
      effects(true);
      const anchors = Array.isArray(message.anchors) ? message.anchors.filter(selector => typeof selector === "string" && selector.length <= 256).slice(0, 64) : [];
      // A kép a pillanatnyi állapotról (görgetés, elrendezés); a betűk utána jönnek (első alkalommal letöltés).
      const done = async () => {
        try { const body = capture(anchors, full); body.fonts = await foreignFonts().catch(() => ""); send("captured", body); }
        catch (error) { send("captured", {error: String(error).slice(0, 200)}); }
      };
      // `settle` (a .web saját előnézete, rejtett ablakban): a kép a nyugalmi állapotról készül – a véges (belépő)
      // animációk és áttűnések a végállapotukra ugranak, különben a kép az animáció közepét rögzítené (más háttér,
      // elcsúszott szöveg, mint az élő oldalon). A végtelen és a görgetéshez kötött animációk maradnak. Utána két képkocka
      // (a végállapot stílusa és elrendezése érvényre jut), legfeljebb 500 ms várakozással (rejtett lapon nincs képkocka).
      const settled = () => {
        if (message.full === true) {
          try { rest(); } catch {}
          let fired = false;
          const once = () => { if (!fired) { fired = true; done(); } };
          nativeFrame(() => nativeFrame(once));
          nativeTimeout(once, 500);
          return;
        }
        if (message.settle !== true) return done();
        try {
          for (const animation of document.getAnimations?.() ?? []) {
            if (animation.timeline && !(animation.timeline instanceof DocumentTimeline)) continue;
            const timing = animation.effect?.getComputedTiming?.();
            if (timing && Number.isFinite(timing.endTime) && animation.playState !== "finished") { try { animation.finish(); } catch {} }
          }
        } catch {}
        let fired = false;
        const once = () => { if (!fired) { fired = true; done(); } };
        nativeFrame(() => nativeFrame(once));
        nativeTimeout(once, 500);
      };
      // Kép mód: a teljes oldal a tetejétől (a ragadós elemek a kezdőhelyükön), a késleltetett képek is betöltve.
      const full = message.full === true;
      if (full) {
        window.scrollTo({left: 0, top: 0, behavior: "instant"});
        for (const image of document.images) if (image.loading === "lazy") image.loading = "eager";
      }
      // A látható képek betöltését és dekódolását megvárja (legfeljebb 3 mp): félig betöltött oldalról a kép hiányos lenne.
      const pictures = [...document.images].filter(image => { const box = image.getBoundingClientRect();
        return box.width > 0 && box.height > 0 && (full || (box.bottom > -64 && box.top < window.innerHeight + 64)) && (image.currentSrc || image.src); }).slice(0, 200);
      const loaded = Promise.race([new Promise(resolve => nativeTimeout(resolve, 3000)), Promise.all(pictures.map(image => image.complete
        ? (image.naturalWidth ? image.decode?.().catch(() => {}) : null)
        : new Promise(resolve => { image.addEventListener("load", resolve, {once: true}); image.addEventListener("error", resolve, {once: true}); })))]);
      Promise.all([loaded, document.fonts?.ready]).then(settled, settled);
    }
  });

  // --- Szerveres renderelő (ServerRaster.swift): a kép a valódi böngésző rajzáról készül, ugyanabból az állapotból, mint
  // a kliens `capture`-je – nyugalmi állapot, betöltött képek és betűk; a horgonyok és a köthető elemek arányokban.
  if (renderer) {
    const round = value => Math.round(value * 1e5) / 1e5;
    const frames = () => new Promise(resolve => { let fired = false; const once = () => { if (!fired) { fired = true; resolve(); } };
      nativeFrame(() => nativeFrame(once)); nativeTimeout(once, 500); });
    // A képek (legfeljebb `limit` ms) és a betűk megvárása; `all`: a nézetablakon kívüliek is.
    const pictures = (all, limit) => {
      const images = [...document.images].filter(image => { const box = image.getBoundingClientRect();
        return box.width > 0 && box.height > 0 && (all || (box.bottom > -64 && box.top < window.innerHeight + 64)) && (image.currentSrc || image.src); }).slice(0, 400);
      const loaded = Promise.all(images.map(image => image.complete ? (image.naturalWidth ? image.decode?.().catch(() => {}) : null)
        : new Promise(resolve => { image.addEventListener("load", resolve, {once: true}); image.addEventListener("error", resolve, {once: true}); })));
      return Promise.race([new Promise(resolve => nativeTimeout(resolve, limit)), Promise.all([loaded, document.fonts?.ready])]);
    };
    const settleTimed = () => {
      for (const animation of document.getAnimations?.() ?? []) {
        if (rested.has(animation) || (animation.timeline && !(animation.timeline instanceof DocumentTimeline))) continue;
        try { const timing = animation.effect?.getComputedTiming?.(); if (timing && Number.isFinite(timing.endTime) && animation.playState !== "finished") animation.finish(); } catch {}
      }
    };
    const box = element => { const rect = element.getBoundingClientRect(); return [rect.left + window.scrollX, rect.top + window.scrollY, rect.width, rect.height]; };
    let heights = null;
    const sizeOf = () => {
      const page = document.scrollingElement ?? document.documentElement;
      return {width: page.scrollWidth > window.innerWidth + 4 ? Math.min(16000, page.scrollWidth) : window.innerWidth,
        height: Math.min(40000, Math.max(window.innerHeight, page.scrollHeight))};
    };
    window.__tnRender = {
      // Pillanatkép: a megadott görgetés, a látható képek, a véges animációk vége. Teljes kép: a tetejétől, minden kép
      // betöltve, a görgetéshez kötött animációk nyugalmi állapotban; az elemek magassága feljegyezve (`pin`).
      async prepare({anchors = [], scroll = [0, 0], full = false} = {}) {
        anchors = Array.isArray(anchors) ? anchors.filter(selector => typeof selector === "string" && selector.length <= 256).slice(0, 64) : [];
        if (full) {
          window.scrollTo({left: 0, top: 0, behavior: "instant"});
          for (const image of document.images) if (image.loading === "lazy") image.loading = "eager";
          await pictures(true, 6000);
          for (let round = 0; round < 3; round++) { try { rest(); } catch {} await frames(); }
          heights = new Map();
          let count = 0;
          for (const element of document.documentElement.getElementsByTagName("*")) {
            if (++count > 20000) break;
            heights.set(element, element.getBoundingClientRect().height);
          }
          heights.set(document.documentElement, document.documentElement.getBoundingClientRect().height);
          const size = sizeOf();
          return {width: size.width, height: size.height, view: window.innerWidth};
        }
        window.scrollTo({left: Number(scroll[0]) || 0, top: Number(scroll[1]) || 0, behavior: "instant"});
        await pictures(false, 4000);
        // A megjelenéskor induló áttűnések (pl. láthatósági figyelővel beúsztatott szöveg) a következő képkockákban
        // indulnak: a nyugalmi lépés háromszor.
        // A görgetéshez kötött animációk (pl. `animation-timeline: view()` beúszás) is nyugalmi, kész állapotba kerülnek:
        // menet közbeni állapotban a doboz alján félig halvány, elcsúszott elemek látszanának (és a kép nem egyezne a
        // Safari élő oldalával, ahol ezek készen állnak – a nagyítás közbeni képcsere így látszott csúnyának; 2026-12-09).
        for (let round = 0; round < 3; round++) { try { rest(); } catch {} settleTimed(); await frames(); }
        const width = window.innerWidth, height = window.innerHeight, out = {};
        for (const selector of anchors) {
          const element = find(selector);
          if (element) { const [x, y, w, h] = rectOf(element); out[selector] = [x / width, y / height, w / width, h / height].map(round); }
        }
        return {anchors: out};
      },
      // A teljes oldal egy (magas) nézetablakban: ami a nézetablak magasságától függ (`vh`, `100%`-os html / body), az a
      // doboznyi nézetben mért magasságára áll vissza, a képernyőhöz rögzített elemek az oldalhoz rögzülnek – mint a
      // kliens másolatán (a kiszámolt stílus képpontban). Eredmény: a végső méret és a köthető elemek helye arányokban.
      async pin(anchors = []) {
        for (const [element, before] of heights ?? []) {
          if (!element.isConnected) continue;
          const now = element.getBoundingClientRect().height;
          if (Math.abs(now - before) > 1) for (const name of ["height", "min-height", "max-height"]) element.style.setProperty(name, before + "px", "important");
        }
        for (const element of document.documentElement.getElementsByTagName("*")) {
          const style = getComputedStyle(element);
          if (style.position !== "fixed") continue;
          const text = unpinned(style);
          for (const rule of text.split(";")) { const [name, value] = rule.split(":"); if (name && value) element.style.setProperty(name, value, "important"); }
        }
        window.scrollTo({left: 0, top: 0, behavior: "instant"});
        // A magas nézetablakban minden elem látszik: a láthatóságra induló áttűnések most indulnak, a végükre ugranak.
        for (let round = 0; round < 3; round++) { try { rest(); } catch {} await frames(); }
        const size = sizeOf(), targets = {};
        let count = 0;
        for (const element of document.querySelectorAll(choosable)) {
          if (count >= 400) break;
          const [x, y, w, h] = box(element);
          if (w < 8 || h < 8 || y > size.height) continue;
          const selector = selectorOf(element);
          if (!selector || selector in targets) continue;
          targets[selector] = [x, y, w, h];
          count++;
        }
        for (const selector of Array.isArray(anchors) ? anchors.slice(0, 64) : []) {
          const element = typeof selector === "string" ? find(selector) : null;
          if (element && !(selector in targets)) targets[selector] = box(element);
        }
        for (const selector in targets) { const [x, y, w, h] = targets[selector]; targets[selector] = [x / size.width, y / size.height, w / size.width, h / size.height].map(round); }
        return {width: size.width, height: size.height, view: window.innerWidth, targets};
      }
    };
  }
})();
