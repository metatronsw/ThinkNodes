import {avatarIcon, avatarSymbol, cursorSharing, photoAddress, setCursorSharing} from "./presence.js?v=3";
import {screenMatrix} from "./screen-matrix.js";

// The layer's coordinate system is the worksheet, including the editor's pan and zoom. The markers keep their
// screen size (counter-scaled by the zoom), so the avatar beside them stays readable at any zoom level.
// A többiek kurzora egyféle: nyíl, mellette csak az avatar – a Google-profilkép (kerek, a felhasználó színével
// keretezve), vagy ha nincs, a színezett ikon; név nem (ki kicsoda: a jobb alsó sarok jelenlévői). A vendégnél a
// vendégikon és a sorszáma (színes címkében).
// Két rajzolási mód: SVG-jelölők a munkalap rétegében (megtekintő; a szerkesztőben `tnPerf.overlay = "svg"`), vagy
// `paintOn(host)` után a vászon fölötti canvasra (laser.js `addPainter`). A szerkesztő vászon-SVG-jében minden
// kurzormozdulat (másodpercenként ~20 üzenet résztvevőnként) az egész vászon festését és rétegezését váltotta ki; a
// canvasra rajzolt mutató nem ér a vászonhoz.
// Ütem (`pace`, ms): a szerver `--rate` értéke (alapból 100), mint a dobozmozgásé, a vonalhúzásé és a görgetésé. A saját
// mutató ennyi időnként megy; a többiek mutatója két üzenet között simítva (lineárisan) úszik át, mint a más által
// mozgatott doboz (editor.js `glideMotion`).
//
// Húzás közben a mutató nem megy külön (`anchor`): a küldő megmondja, mihez kötött (`follow`: "box" – a húzott doboz,
// csoport; "source" / "target" – a húzott vonal vége; "corner" – az átméretezett doboz sarka, `corner` irányában), és a
// fogás eltolását (`grip`: a mutató és a vég / sarok különbsége). A többieknél a mutató a szerkesztő által simítva
// megjelenített dobozzal / véggel / sarokkal együtt rajzolódik (`follow(küldő, pont, horgony)`); felengedéskor
// (`release`) a végső hely azonnal megy.
// A mozgás közbeni keret tömör (`cursor`, `point`, horgony): a megjelenítés adatai (szín, avatar, fotó, vendégszám) csak a
// mutató megjelenésekor jönnek; addig a legutóbbi marad, ennek hiányában a `who(azonosító)` adja (a jelenlét sora).
export function sharedMouse(send, {pace = 100, follow = null, who = null} = {}) {
  const ns = "http://www.w3.org/2000/svg";
  // SVG-módban a jelölő elemek, canvas-módban {point, peer} leírók, küldőnként.
  const cursors = new Map();
  let layer, root, enabled = cursorSharing(), pending, timer, listeners, host = null, matrixSource = null;
  let anchored = null, lastClient = null, inside = false, sent = null;
  // A saját kijelölő téglalap kezdőpontja (`mark`): a mutatókerettel együtt megy [x, y] (érintő módban [x, y, 1]).
  let marquee = null, sentMarquee = null;
  // A megjelenített pont: a húzáshoz kötött (`anchor`) mutatónál a szerkesztő számolja; ha (még) nem tudja, a legutóbb
  // megjelenített hely marad.
  function shownPoint(id, entry) {
    if (!entry.anchor) return entry.point;
    const point = follow?.(id, entry.point, entry.anchor);
    if (point) entry.last = point;
    return entry.last ?? entry.point;
  }
  const anchorOf = frame => frame.follow ? {follow: frame.follow, ...(frame.grip ? {grip: frame.grip} : {}), ...(frame.corner ? {corner: frame.corner} : {})} : null;
  // A címke helye a nyíl hegyéhez képest (képernyőpontban): az avatar, vendégnél utána a sorszám. Az avatar a nyíl alatt
  // (2026-12-14: 4 ponttal balra, x 11 → 7): a közepe közelebb a nyíl tengelyéhez, a nyíl farka (4,18 – 8,12) még a kör
  // előtt ér véget.
  const AVATAR = {x: 7, y: 13, size: 20}, PILL = {x: 29, y: 16, height: 17};
  // --- Canvas-mód ---
  const ARROW = typeof Path2D === "function" ? new Path2D("M0 0L4 18L8 12L15 10Z") : null;
  // Avatar képként: az ikonkészlet szimbóluma önálló SVG-ként, a felhasználó színével és fehér szegéllyel (blob: a CSP engedi).
  const avatars = new Map();
  function avatarImage(avatar, color) {
    const tint = /^[#\w(),.% -]+$/.test(color ?? "") ? color : "#4168e9", key = (avatar || 1) + "|" + tint;
    // A fotó a szerver saját címéről (a vászon nem lesz „tainted”); kerekre vágva rajzolódik.
    let entry = avatars.get(key);
    if (entry) return entry.ready ? entry.image : null;
    avatars.set(key, entry = {image: new Image(), ready: false});
    fetch(avatarIcon(avatar)).then(response => response.ok ? response.text() : Promise.reject()).then(text => {
      const inner = text.slice(text.indexOf(">", text.indexOf("<svg")) + 1, text.lastIndexOf("</svg>"));
      const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="72" height="72" fill="' + tint +
        '" stroke="white" stroke-width="3" paint-order="stroke" stroke-linejoin="round">' + inner + "</svg>";
      entry.image.onload = () => { entry.ready = true; host?.invalidate(); };
      entry.image.src = URL.createObjectURL(new Blob([svg], {type: "image/svg+xml"}));
    }).catch(() => {});
    return null;
  }
  const photoImages = new Map();
  function photoImage(address) {
    let entry = photoImages.get(address);
    if (entry) return entry.ready ? entry.image : null;
    photoImages.set(address, entry = {image: new Image(), ready: false});
    entry.image.decoding = "async";
    entry.image.onload = () => { entry.ready = true; host?.invalidate(); };
    entry.image.src = address;
    return null;
  }
  // A többiek kijelölő téglalapja: a kezdőpont és a megjelenített (simított) mutató között, a küldő színével, úgy, mint
  // a saját téglalap (halvány kitöltés, 1 px keret; érintő módban – balra / felfelé húzva vagy kérésre – szaggatott).
  function paintMarquee(context, entry, point, {matrix, ratio, left, top}) {
    const [sx, sy, forced] = entry.marquee;
    const screen = (x, y) => [matrix.a * x + matrix.c * y + matrix.e - left, matrix.b * x + matrix.d * y + matrix.f - top];
    const [ax, ay] = screen(sx, sy), [bx, by] = screen(point.x, point.y);
    const x = Math.min(ax, bx), y = Math.min(ay, by), width = Math.abs(ax - bx), height = Math.abs(ay - by);
    context.setTransform(ratio, 0, 0, ratio, 0, 0);
    context.save();
    context.fillStyle = entry.peer.color;
    context.globalAlpha = .13;
    context.fillRect(x, y, width, height);
    context.globalAlpha = 1;
    context.strokeStyle = entry.peer.color;
    context.lineWidth = 1;
    context.setLineDash(forced || point.x < sx || point.y < sy ? [6, 4] : []);
    context.strokeRect(x, y, width, height);
    context.restore();
  }
  function paint(context, {matrix, ratio, left, top}) {
    for (const [id, entry] of cursors) if (entry.marquee && !entry.anchor) paintMarquee(context, entry, shownPoint(id, entry), {matrix, ratio, left, top});
    for (const [id, entry] of cursors) {
      const point = shownPoint(id, entry), peer = entry.peer;
      // A mutató a képernyőn állandó méretű: a hegye a munkalap pontjának képernyőhelyén van.
      const x = matrix.a * point.x + matrix.c * point.y + matrix.e - left, y = matrix.b * point.x + matrix.d * point.y + matrix.f - top;
      context.setTransform(ratio, 0, 0, ratio, ratio * x, ratio * y);
      if (ARROW) {
        context.fillStyle = peer.color; context.fill(ARROW);
        context.strokeStyle = "white"; context.lineWidth = 1; context.stroke(ARROW);
      }
      const photo = peer.photo ? photoImage(peer.photo) : null;
      if (photo) {
        // Kerek fotó a felhasználó színével keretezve (fehér szegéllyel, mint az ikon).
        const r = AVATAR.size / 2, cx = AVATAR.x + r, cy = AVATAR.y + r;
        context.beginPath(); context.arc(cx, cy, r + 1.5, 0, Math.PI * 2); context.fillStyle = "white"; context.fill();
        context.beginPath(); context.arc(cx, cy, r, 0, Math.PI * 2); context.fillStyle = peer.color; context.fill();
        context.save();
        context.beginPath(); context.arc(cx, cy, r - 1.5, 0, Math.PI * 2); context.clip();
        context.drawImage(photo, AVATAR.x + 1.5, AVATAR.y + 1.5, AVATAR.size - 3, AVATAR.size - 3);
        context.restore();
      } else {
        const image = peer.avatar ? avatarImage(peer.avatar, peer.color) : null;
        if (image) context.drawImage(image, AVATAR.x, AVATAR.y, AVATAR.size, AVATAR.size);
      }
      if (peer.guest) {
        // A vendég sorszáma az ikon mellett.
        const text = String(peer.guest);
        context.font = "650 11px system-ui, sans-serif";
        const width = Math.ceil(context.measureText(text).width) + 10;
        context.fillStyle = peer.color;
        context.beginPath();
        if (context.roundRect) context.roundRect(PILL.x, PILL.y, width, PILL.height, 4); else context.rect(PILL.x, PILL.y, width, PILL.height);
        context.fill();
        context.fillStyle = "white";
        context.fillText(text, PILL.x + 5, PILL.y + 12);
      }
    }
    return false;
  }
  // A mutatók ezentúl a `host` canvasára rajzolódnak (laser.js `addPainter`); a kötés (bind) előtt hívandó.
  // Simítás küldőnként: {fromX, fromY, toX, toY, start, duration, last}. Az átúszás ideje a két utolsó üzenet távolsága
  // (legfeljebb a kétszeres ütem); hosszú szünet után az ütem. Rejtett lapon nincs simítás.
  const glides = new Map();
  let glideFrame = null;
  function glideTo(id, shown, target) {
    const now = performance.now(), known = glides.get(id);
    if (!shown || document.hidden || typeof requestAnimationFrame !== "function") { glides.delete(id); return target; }
    const gap = known ? now - known.last : Infinity;
    const duration = gap > 3 * pace ? pace : Math.min(2 * pace, Math.max(16, gap));
    glides.set(id, {fromX: shown.x, fromY: shown.y, toX: target.x, toY: target.y, start: now, duration, last: now});
    if (glideFrame == null) glideFrame = requestAnimationFrame(stepGlides);
    return {x: shown.x, y: shown.y};
  }
  function stepGlides(now) {
    glideFrame = null;
    let running = false;
    const scale = host ? 1 : screenScale();
    for (const [id, glide] of glides) {
      const entry = cursors.get(id);
      if (!entry) { glides.delete(id); continue; }
      const t = Math.min(1, Math.max(0, (now - glide.start) / glide.duration));
      entry.point = {x: glide.fromX + (glide.toX - glide.fromX) * t, y: glide.fromY + (glide.toY - glide.fromY) * t};
      if (!host) place(entry, scale);
      if (t < 1) running = true;
    }
    if (host) host.invalidate();
    if (running) glideFrame = requestAnimationFrame(stepGlides);
  }
  function paintOn(target) {
    host = target;
    host.addPainter({active: () => cursors.size > 0, paint});
  }
  function hide() {
    anchored = null;
    inside = false;
    clearTimeout(timer);
    timer = undefined;
    if (pending || sent) send(null);
    pending = null;
    sent = null;
    sentMarquee = null;
  }
  function screenScale() {
    // A jelölők a vászonnal együtt skálázódnak; a képernyő-lépték a Safari-biztos leképezésből (screen-matrix.js).
    const matrix = matrixSource ? matrixSource() : screenMatrix(layer, root);
    return matrix?.a ? 1 / matrix.a : 1;
  }
  function place(marker, scale = screenScale()) {
    const {x, y} = shownPoint(marker.cursorId, marker);
    marker.setAttribute("transform", "translate(" + x + " " + y + ") scale(" + scale + ")");
  }
  // A kurzor melletti címke: a fotó (kerek, a felhasználó színével keretezve) vagy az avatar ikon (a felhasználó
  // színével, fehér szegéllyel); vendégnél mellette a sorszám színes címkében. Név nincs.
  function label(marker) {
    const {avatar, color, photo, guest} = marker.peer;
    marker.querySelector(".peer-cursor-label")?.remove();
    const group = document.createElementNS(ns, "g");
    group.setAttribute("class", "peer-cursor-label");
    if (photo) {
      const r = AVATAR.size / 2, ring = document.createElementNS(ns, "circle"), image = document.createElementNS(ns, "image");
      for (const [key, value] of Object.entries({cx: AVATAR.x + r, cy: AVATAR.y + r, r, fill: color, stroke: "white", "stroke-width": 1.5})) ring.setAttribute(key, value);
      const clip = "peer-photo-" + Math.random().toString(36).slice(2), path = document.createElementNS(ns, "clipPath"), circle = document.createElementNS(ns, "circle");
      path.setAttribute("id", clip);
      for (const [key, value] of Object.entries({cx: AVATAR.x + r, cy: AVATAR.y + r, r: r - 1.5})) circle.setAttribute(key, value);
      path.append(circle);
      for (const [key, value] of Object.entries({href: photo, x: AVATAR.x, y: AVATAR.y, width: AVATAR.size, height: AVATAR.size,
        "clip-path": "url(#" + clip + ")", preserveAspectRatio: "xMidYMid slice"})) image.setAttribute(key, value);
      group.append(path, ring, image);
    } else if (avatar) {
      const icon = avatarSymbol(avatar, color, "peer-cursor-avatar");
      for (const [key, value] of Object.entries({x: AVATAR.x, y: AVATAR.y, width: AVATAR.size, height: AVATAR.size,
        stroke: "white", "stroke-width": 3, "paint-order": "stroke", "stroke-linejoin": "round"})) icon.setAttribute(key, value);
      group.append(icon);
    }
    marker.append(group);
    if (!guest) return;
    const pill = document.createElementNS(ns, "rect");
    const text = document.createElementNS(ns, "text");
    text.textContent = String(guest);
    for (const [key, value] of Object.entries({x: PILL.x + 5, y: PILL.y + 12, "font-size": 11, "font-weight": 650, fill: "white"})) text.setAttribute(key, value);
    for (const [key, value] of Object.entries({x: PILL.x, y: PILL.y, height: PILL.height, rx: 4, fill: color})) pill.setAttribute(key, value);
    group.append(pill, text);
    pill.setAttribute("width", String(guest).length * 6.4 + 10);
  }
  // A szerver kerete → a megjelenítés adatai (vendégnél a vendégikon és a sorszám; a fotó csak bejelentkezett nézőnek).
  const looks = new Map();   // küldő → a legutóbbi teljes keret megjelenítési adatai
  function peerOf(frame) {
    let source = frame;
    if (!frame.color) source = looks.get(frame.cursor) ?? who?.(frame.cursor);
    else looks.set(frame.cursor, {color: frame.color, avatar: frame.avatar, photo: frame.photo, guest: frame.guest});
    if (!source) return null;
    return source.guest
      ? {avatar: "guest", guest: source.guest, photo: null, color: source.color || "#4168e9"}
      : {avatar: source.avatar, guest: null, photo: photoAddress(source.photo), color: source.color || "#4168e9"};
  }
  const validMarquee = value => Array.isArray(value) && value.length >= 2 && value.slice(0, 2).every(Number.isFinite) ? value : null;
  function receive(frame) {
    if (!frame) { glides.clear(); looks.clear(); }
    else if (!frame.point) glides.delete(frame.cursor);
    const anchor = frame?.point ? anchorOf(frame) : null;
    if (anchor) glides.delete(frame.cursor);
    if (host) {
      if (!frame) cursors.clear();
      else if (!frame.point) cursors.delete(frame.cursor);
      else {
        // Húzáshoz kötött mutató: nincs saját simítás (a simított doboz / vég / sarok viszi); utána a megjelenített
        // helyről úszik tovább.
        const known = cursors.get(frame.cursor), shown = known && shownPoint(frame.cursor, known);
        const peer = peerOf(frame) ?? known?.peer;
        if (!peer) { host.invalidate(); return; }
        cursors.set(frame.cursor, anchor ? {point: frame.point, peer, anchor, last: shown}
          : {point: glideTo(frame.cursor, shown, frame.point), peer, marquee: validMarquee(frame.marquee)});
      }
      host.invalidate();
      return;
    }
    if (!frame) {
      cursors.clear();
      layer?.replaceChildren();
      return;
    }
    let marker = cursors.get(frame.cursor);
    if (!frame.point) {
      marker?.remove();
      cursors.delete(frame.cursor);
      return;
    }
    const peer = peerOf(frame) ?? marker?.peer, shown = marker && shownPoint(frame.cursor, marker);
    if (!peer) return;
    if (!marker) {
      marker = document.createElementNS(ns, "g");
      marker.setAttribute("class", "peer-cursor");
      const arrow = document.createElementNS(ns, "path");
      arrow.setAttribute("d", "M0 0L4 18L8 12L15 10Z");
      arrow.setAttribute("stroke", "white");
      marker.append(arrow);
      marker.cursorId = frame.cursor;
      cursors.set(frame.cursor, marker);
      layer?.append(marker);
    }
    marker.anchor = anchor;
    marker.last = anchor ? shown : undefined;
    marker.point = anchor ? frame.point : glideTo(frame.cursor, shown, frame.point);
    if (JSON.stringify(marker.peer) !== JSON.stringify(peer)) {
      marker.peer = peer;
      marker.firstChild.setAttribute("fill", peer.color);
      label(marker);
    }
    place(marker);
  }
  // A nézet (nagyítás) változásakor a kurzorok mérete a képernyőn változatlan marad.
  function rescale() {
    if (host) { host.invalidate(); return; }
    const scale = screenScale();
    for (const marker of cursors.values()) place(marker, scale);
  }
  const arrowIcon = '<path fill="currentColor" d="M4 2l4 19 4-7 8-3z"/>';
  // `matrix`: a munkalap → képernyő mátrix forrása (a szerkesztő "dom" rajzolója adja); enélkül a réteg SVG-mátrixa.
  function bind(svg, parent, controls, before = null, matrix = null) {
    listeners?.abort();
    hide();
    listeners = new AbortController();
    const options = {signal: listeners.signal};
    root = svg;
    matrixSource = matrix;
    layer?.remove();
    layer = document.createElementNS(ns, "g");
    layer.setAttribute("data-editor-only", "");
    layer.setAttribute("pointer-events", "none");
    layer.setAttribute("aria-hidden", "true");
    parent?.append(layer);
    // Canvas-módban a réteg csak a saját mutató helyének átszámításához kell (képernyő → munkalap).
    if (!host) {
      layer.append(...cursors.values());
      for (const marker of cursors.values()) label(marker);
    }
    rescale();
    if (!controls) return;
    // Egyetlen kapcsoló (nincs megjelenési csoport): be / ki; alapból be, a kikapcsolást a böngésző megjegyzi.
    const button = document.createElement("button");
    button.type = "button";
    button.className = "button mouse-share";
    button.title = "Saját egérmutató megosztása a többiekkel (be / ki)";
    button.setAttribute("aria-label", "Saját egérmutató megosztása");
    button.setAttribute("aria-pressed", String(enabled));
    button.innerHTML = '<svg class="ui-icon" aria-hidden="true" viewBox="0 0 24 24">' + arrowIcon + '</svg>';
    controls.insertBefore(button, before);
    button.addEventListener("click", () => {
      enabled = !enabled;
      setCursorSharing(enabled);
      button.setAttribute("aria-pressed", String(enabled));
      if (!enabled) hide();
    }, options);
    // A vászon tárolóját figyeljük: rajzmódban (lézer / filc) a rajz canvasa fogja el az egeret (laser.js), az is a vászon.
    const area = svg.closest(".canvas-area") ?? svg;
    const overCanvas = event => svg.contains(event.target) || !!event.target?.classList?.contains?.("laser-overlay");
    area.addEventListener("pointermove", event => {
      // Nem aktív ablak fölött is jön pointermove (macOS): ilyenkor a kurzor nem látszik a többieknél.
      if (event.pointerType === "touch") return;
      if (!overCanvas(event)) { hide(); return; }
      track(event.clientX, event.clientY);
    }, options);
    area.addEventListener("pointerleave", hide, options);
    window.addEventListener("blur", hide, options);
    document.addEventListener("visibilitychange", () => { if (document.hidden) hide(); }, options);
    window.addEventListener("pagehide", hide, options);
  }
  // A mutató képernyőhelye (a vászon fölött): a munkalap pontjaként megy a többieknek, legfeljebb `pace` ms-onként. Az élő
  // weboldal fölött a vászon nem kap egéreseményt – onnan a szerkesztő hívja (editor.js onPointer, a híd jelzéséből).
  function worldPoint(clientX, clientY) {
    const matrix = matrixSource ? matrixSource() : screenMatrix(layer, root);
    if (!matrix) return null;
    const {x, y} = new DOMPoint(clientX, clientY).matrixTransform(matrix.inverse());
    return {x, y};
  }
  // A munkalappont a küldés pillanatában számolódik az utolsó képernyőhelyből: ha közben a nézet változott (pásztázás,
  // nagyítás, a kijelöléskor nyíló panel miatt átméreteződő vászon), a többiek már a mostani pontot kapják.
  function flush() {
    timer = undefined;
    if (anchored || !inside || !lastClient || !enabled || !layer || document.hidden) return;
    const point = worldPoint(...lastClient);
    if (!point) return;
    if (sent && Math.abs(sent.x - point.x) < .05 && Math.abs(sent.y - point.y) < .05 && sentMarquee === marquee) return;
    pending = sent = point;
    sentMarquee = marquee;
    send(point, null, marquee);
  }
  // A kijelölő téglalap kezdete / vége (`start`: munkalappont, `touching`: érintő mód kérésre); a következő mutatókeret viszi.
  function mark(start, touching = false) {
    const next = start ? [start.x, start.y, ...(touching ? [1] : [])] : null;
    if (JSON.stringify(next) === JSON.stringify(marquee)) return;
    marquee = next;
    if (inside && !anchored && !timer) timer = setTimeout(flush, start ? pace : 0);
  }
  function track(clientX, clientY) {
    lastClient = [clientX, clientY];
    if (anchored || !enabled || !layer || document.hidden || !document.hasFocus()) return;
    inside = true;
    if (!timer) timer = setTimeout(flush, pace);
  }
  // A nézet változott, az egér áll: a mutató munkalappontja más lett. Korábban csak a következő egérmozdulat javította,
  // addig a többieknél a mutató a régi (valótlan) helyen állt.
  function retrack() {
    if (inside && !anchored && !timer && lastClient) timer = setTimeout(flush, pace);
  }
  // Húzás kezdete (vagy a horgony változása): a pont (a lenyomás helye) és a horgony megy; a húzás végéig nincs több
  // üzenet, csak ha a horgony változik (pl. a húzott vonalvég dobozra kerül, majd onnan le).
  function anchor(point, how = {follow: "box"}) {
    if (!enabled || !layer || document.hidden || !point) return;
    const key = JSON.stringify(how);
    if (anchored === key) return;
    clearTimeout(timer);
    timer = undefined;
    anchored = key;
    pending = point;
    sent = null;
    send(point, how);
  }
  // A húzás vége: a mutató mostani helye azonnal megy (a többieknél innen folytatódik).
  function release() {
    if (!anchored) return;
    anchored = null;
    const point = lastClient && enabled && layer && !document.hidden ? worldPoint(...lastClient) : null;
    if (point) { pending = sent = point; send(point); }
  }
  // A húzott doboz megjelenített eltolása változott: a hozzá kötött mutatók újrarajzolása.
  function refresh() {
    if (host) { if ([...cursors.values()].some(entry => entry.anchor)) host.invalidate(); return; }
    let scale;
    for (const marker of cursors.values()) if (marker.anchor) place(marker, scale ??= screenScale());
  }
  // Canvas-módban a jelenlévők avatarja előre betöltődik (a jelenléti listából), így az első kurzormozdulatnál már kész:
  // korábban az első megjelenéskor az ikon betöltéséig csak a nyíl látszott.
  function preload(people) {
    if (!host) return;
    for (const person of people ?? []) if (person?.avatar && !person.mine) avatarImage(person.avatar, person.color);
  }
  return {bind, receive, rescale, retrack, mark, paintOn, track, preload, anchor, release, refresh, stop() { hide(); listeners?.abort(); receive(null); }};
}
