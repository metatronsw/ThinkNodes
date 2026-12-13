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
export function sharedMouse(send) {
  const ns = "http://www.w3.org/2000/svg";
  // SVG-módban a jelölő elemek, canvas-módban {point, peer} leírók, küldőnként.
  const cursors = new Map();
  let layer, root, enabled = cursorSharing(), pending, timer, listeners, host = null, matrixSource = null;
  // A címke helye a nyíl hegyéhez képest (képernyőpontban): az avatar, vendégnél utána a sorszám.
  const AVATAR = {x: 11, y: 13, size: 20}, PILL = {x: 33, y: 16, height: 17};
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
  function paint(context, {matrix, ratio, left, top}) {
    for (const {point, peer} of cursors.values()) {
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
  function paintOn(target) {
    host = target;
    host.addPainter({active: () => cursors.size > 0, paint});
  }
  function hide() {
    clearTimeout(timer);
    timer = undefined;
    if (pending) send(null);
    pending = null;
  }
  function screenScale() {
    // A jelölők a vászonnal együtt skálázódnak; a képernyő-lépték a Safari-biztos leképezésből (screen-matrix.js).
    const matrix = matrixSource ? matrixSource() : screenMatrix(layer, root);
    return matrix?.a ? 1 / matrix.a : 1;
  }
  function place(marker, scale = screenScale()) {
    const {x, y} = marker.point;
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
  const peerOf = frame => frame.guest
    ? {avatar: "guest", guest: frame.guest, photo: null, color: frame.color || "#4168e9"}
    : {avatar: frame.avatar, guest: null, photo: photoAddress(frame.photo), color: frame.color || "#4168e9"};
  function receive(frame) {
    if (host) {
      if (!frame) cursors.clear();
      else if (!frame.point) cursors.delete(frame.cursor);
      else cursors.set(frame.cursor, {point: frame.point, peer: peerOf(frame)});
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
    const peer = peerOf(frame);
    if (!marker) {
      marker = document.createElementNS(ns, "g");
      marker.setAttribute("class", "peer-cursor");
      const arrow = document.createElementNS(ns, "path");
      arrow.setAttribute("d", "M0 0L4 18L8 12L15 10Z");
      arrow.setAttribute("stroke", "white");
      marker.append(arrow);
      cursors.set(frame.cursor, marker);
      layer?.append(marker);
    }
    marker.point = frame.point;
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
  // A mutató képernyőhelye (a vászon fölött): a munkalap pontjaként megy a többieknek, legfeljebb 50 ms-onként. Az élő
  // weboldal fölött a vászon nem kap egéreseményt – onnan a szerkesztő hívja (editor.js onPointer, a híd jelzéséből).
  function track(clientX, clientY) {
    if (!enabled || !layer || document.hidden || !document.hasFocus()) return;
    const matrix = matrixSource ? matrixSource() : screenMatrix(layer, root);
    if (!matrix) return;
    const {x, y} = new DOMPoint(clientX, clientY).matrixTransform(matrix.inverse());
    pending = {x, y};
    if (!timer) timer = setTimeout(() => { timer = undefined; send(pending); }, 50);
  }
  // Canvas-módban a jelenlévők avatarja előre betöltődik (a jelenléti listából), így az első kurzormozdulatnál már kész:
  // korábban az első megjelenéskor az ikon betöltéséig csak a nyíl látszott.
  function preload(people) {
    if (!host) return;
    for (const person of people ?? []) if (person?.avatar && !person.mine) avatarImage(person.avatar, person.color);
  }
  return {bind, receive, rescale, paintOn, track, preload, stop() { hide(); listeners?.abort(); receive(null); }};
}
