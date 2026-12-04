// .web oldal képe a kliensen (docs/web-elo-ablak-plan.md 5.6): a híd (web-bridge.js) által sorosított oldalból kép.
// A híd a DOM-ot a számított stílusokkal küldi; az erőforrások (kép, háttér, betű) címét itt töltjük le (azonos origin,
// sütivel), `data:` URL-re cseréljük, SVG `foreignObject`-be csomagoljuk, képként betöltjük és canvasra rajzoljuk.
// Az SVG képként nem futtat szkriptet, és nem tölt külső erőforrást.

import {boxLimits} from "./web-live.js";

// A kép: a hosszabb oldala legfeljebb 16 000, a területe legfeljebb 4096² képpont (mint a .web doboz, web-live.js boxLimits;
// a szerver is ennyit fogad el: Model.swift storeWebSnapshot).
const limits = {resources: 200, bytes: 20 << 20, side: boxLimits.webSide, area: boxLimits.webArea};
// Safari: az SVG-képbe ágyazott képek és betűk a betöltés jelzése után, késve készülnek el (rasterize `settle`).
const settleTime = typeof navigator !== "undefined" && /\bSafari\//.test(navigator.userAgent ?? "") && !/\bChrom(e|ium)\//.test(navigator.userAgent ?? "") ? 600 : 0;

const dataURL = blob => new Promise((resolve, reject) => {
  const reader = new FileReader();
  reader.onload = () => resolve(reader.result);
  reader.onerror = () => reject(reader.error);
  reader.readAsDataURL(blob);
});
const escapeXML = value => value.replace(/[&<>"]/g, character => ({"&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;"}[character]));

// Csak a saját szerver címei tölthetők le (a .web oldal hamis címet is küldhet).
function ownURL(value, base) {
  try {
    const url = new URL(value, base);
    return url.origin === location.origin ? url.href : null;
  } catch { return null; }
}

// Átmeneti hiba (a kép később betölthető): hálózati hiba, szerverhiba, túlterhelés, lejárt bérlet. A 404 és a
// jogosultság hiánya végleges (az oldal hibája, illetve a néző joga): ezektől a kép nem hiányos (docs/web-kepek-plan.md).
export const transientFailure = response => !response || response.status >= 500 || response.status === 408 || response.status === 429 ||
  response.headers?.get?.("X-ThinkNodes-Lease") === "expired";

// A `captured` üzenetből önálló SVG-szöveg: minden erőforrás beágyazva. `missing`: az átmeneti hibával kimaradt
// erőforrások száma – ilyen képet nem érdemes eltenni (a következő próbálkozás teljes lehet).
// Átmeneti hibánál (hálózat, 5xx, lejárt bérlet) a letöltés `retries` alkalommal újrapróbálkozik: egy pillanatnyi
// kimaradás miatt ne legyen hiányos a kép.
export async function selfContained(captured, {fetcher = fetch, retries = 2, pause = 400} = {}) {
  const loaded = new Map();
  let bytes = 0, missing = 0;
  async function download(url) {
    for (let attempt = 0; ; attempt++) {
      let response = null;
      try { response = await fetcher(url, {credentials: "same-origin", cache: "no-cache"}); } catch { /* hálózati hiba: átmeneti */ }
      if (response?.ok || (response && !transientFailure(response)) || attempt >= retries) return response;
      await new Promise(resolve => setTimeout(resolve, pause * (attempt + 1)));
    }
  }
  async function embed(address, base) {
    const url = address.startsWith("data:") ? null : ownURL(address, base);
    if (!url) return null;
    if (!loaded.has(url)) loaded.set(url, (async () => {
      if (loaded.size > limits.resources) return null;
      try {
        // A szerver ETag-gel válaszol (`no-cache`): a gyorsítótárban lévő kép ellenőrzése 304, nem újratöltés.
        const response = await download(url);
        if (!response?.ok) { if (transientFailure(response)) missing++; return null; }
        const blob = await response.blob();
        bytes += blob.size;
        return bytes > limits.bytes ? null : await dataURL(blob);
      } catch { missing++; return null; }
    })());
    return loaded.get(url);
  }
  // CSS-szöveg `url(…)` hivatkozásainak beágyazása; a nem letölthető hivatkozás üres lesz.
  async function embedCSS(css, base) {
    const found = [...css.matchAll(/url\(\s*(?:"([^"]*)"|'([^']*)'|([^)\s]*))\s*\)/g)];
    const values = await Promise.all(found.map(match => {
      const address = match[1] ?? match[2] ?? match[3] ?? "";
      // A lapon belüli hivatkozás (`url(#átmenet)`: SVG színátmenet, maszk, szűrő) marad – a jelöléssel együtt megy át.
      return address.startsWith("data:") || address.startsWith("#") ? address : embed(address, base);
    }));
    let index = 0;
    return css.replace(/url\(\s*(?:"[^"]*"|'[^']*'|[^)\s]*)\s*\)/g, () => 'url("' + (values[index++] ?? "") + '")');
  }
  // A betűk: a lapok stíluslapjainak @font-face szabályai (a híd a más originű lapot nem olvashatja).
  const faces = [];
  const collect = (css, base) => { for (const match of css.matchAll(/@font-face\s*\{[^}]*\}/g)) faces.push(embedCSS(match[0], base)); };
  await Promise.all(captured.sheets.map(async address => {
    const url = ownURL(address, captured.base);
    if (!url) return;
    try {
      const response = await download(url);
      if (response?.ok) collect(await response.text(), url); else if (transientFailure(response)) missing++;
    } catch { missing++; }
  }));
  captured.inline.forEach(css => collect(css, captured.base));
  // Más originű lapok betűi: a híd már `data:` címmel küldi (web-bridge.js foreignFonts).
  if (typeof captured.fonts === "string" && captured.fonts) collect(captured.fonts, captured.base);
  const fonts = (await Promise.all(faces)).join("\n");

  // A jelölés: `src="…"` attribútumok és a stílusok `url(…)` hivatkozásai. A jelölés XML-ként sorosított, az
  // attribútumokban az idézőjel `&quot;`.
  const document = new DOMParser().parseFromString(captured.markup, "application/xhtml+xml");
  if (document.querySelector("parsererror")) throw new Error("A sorosított oldal nem érvényes XML.");
  const work = [];
  for (const element of document.querySelectorAll("*")) {
    // Szkript és eseménykezelő nem maradhat (a híd sem küld ilyet; az oldal saját szkriptje küldhet hamis üzenetet).
    if (/^(script|iframe|object|embed|link|meta|base)$/i.test(element.localName)) { element.remove(); continue; }
    for (const attribute of [...element.attributes]) if (/^on/i.test(attribute.name)) element.removeAttribute(attribute.name);
    const source = element.getAttribute("src");
    if (source && !source.startsWith("data:")) work.push(embed(source, captured.base).then(value => value ? element.setAttribute("src", value) : element.removeAttribute("src")));
    for (const name of ["href", "xlink:href"]) {
      const value = element.getAttribute(name);
      if (value && !value.startsWith("#") && !value.startsWith("data:")) element.removeAttribute(name);
    }
    const style = element.getAttribute("style");
    if (style?.includes("url(")) work.push(embedCSS(style, captured.base).then(value => element.setAttribute("style", value)));
  }
  await Promise.all(work);
  const rules = await embedCSS(captured.rules, captured.base);
  const [width, height] = captured.size;
  const markup = new XMLSerializer().serializeToString(document.documentElement);
  return {width, height, bytes, missing, resources: loaded.size,
    svg: '<svg xmlns="http://www.w3.org/2000/svg" width="' + width + '" height="' + height + '" viewBox="0 0 ' + width + " " + height + '">' +
      // Az animációk és áttűnések állnak a képen (a számított stílus a pillanatnyi állapotot már tartalmazza); futó animáció
      // a kép betöltését és rajzolását is lassítja.
      "<foreignObject x=\"0\" y=\"0\" width=\"100%\" height=\"100%\"><style xmlns=\"http://www.w3.org/1999/xhtml\">" +
      escapeXML("*,*::before,*::after{animation:none!important;transition:none!important}\n" + fonts + "\n" + rules) + "</style>" +
      markup + "</foreignObject></svg>"};
}

// SVG-szövegből kép (WebP, tartalékként PNG). `density`: képpont / CSS-képpont; ha a kép így túllépné a korlátot (hosszabb
// oldal 16 000, terület 4096²), a sűrűség kisebb – egy hosszú, keskeny oldal képe ~1×-es.
// Eredmény: {blob, type, width, height} vagy {tainted: true}, ha a böngésző a canvast szennyezettnek veszi
// (foreignObject-es SVG: a canvas nem olvasható ki).
export async function rasterize({svg, width, height}, density = 2, settle = 0) {
  const scale = Math.min(density, limits.side / Math.max(width, height), Math.sqrt(limits.area / Math.max(1, width * height)));
  // `data:` cím kell: a `blob:` címről töltött, foreignObject-es SVG-t a Chrome szennyezettnek veszi (a canvas nem
  // olvasható ki), a `data:` címűt nem. A szerkesztő CSP-je ezért engedi a `data:` képet (Pages.swift).
  const address = "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg);
  const times = {}, clock = () => performance.now();
  let from = clock();
  const image = new Image();
  await new Promise((resolve, reject) => { image.onload = resolve; image.onerror = () => reject(new Error("Az SVG nem tölthető be képként.")); image.src = address; });
  times.load = Math.round(clock() - from); from = clock();
  // Safari: az SVG-képbe ágyazott képek és betűk a betöltés jelzése után, késve készülnek el. Ellenőrzött rajzolás: a
  // kép kicsinyítve újra és újra kirajzolódik, amíg két egymást követő rajz meg nem egyezik (a beágyazott képek
  // megjelentek) – legalább `settle` ms, legfeljebb a négyszerese. Ha addig sem áll be, a kép `unsettled` (hiányos lehet).
  let unsettled = false;
  if (settle) {
    const probe = document.createElement("canvas"), context = probe.getContext("2d", {willReadFrequently: true});
    probe.width = probe.height = 48;
    const sample = () => { try { context.clearRect(0, 0, 48, 48); context.drawImage(image, 0, 0, 48, 48); return context.getImageData(0, 0, 48, 48).data.join(); } catch { return null; } };
    const began = clock(), step = Math.max(50, settle / 3);
    let last = sample(), stable = false;
    while (last !== null && clock() - began < settle * 4) {
      await new Promise(resolve => setTimeout(resolve, step));
      const now = sample();
      stable = now === last;
      last = now;
      if (stable && clock() - began >= settle) break;
    }
    // A minta nem olvasható (szennyezett vászon): marad a fix várakozás.
    if (last === null) await new Promise(resolve => setTimeout(resolve, Math.max(0, settle - (clock() - began)))); else unsettled = !stable;
    times.settle = Math.round(clock() - from); from = clock();
  }
  const canvas = document.createElement("canvas");
  canvas.width = Math.max(1, Math.floor(width * scale));
  canvas.height = Math.max(1, Math.floor(height * scale));
  canvas.getContext("2d").drawImage(image, 0, 0, canvas.width, canvas.height);
  times.draw = Math.round(clock() - from); from = clock();
  const encode = type => new Promise((resolve, reject) => { try { canvas.toBlob(resolve, type, .9); } catch (error) { reject(error); } });
  try {
    let blob = await encode("image/webp");
    if (!blob || blob.type !== "image/webp") blob = await encode("image/png");
    times.encode = Math.round(clock() - from);
    return {blob, type: blob.type, width: canvas.width, height: canvas.height, times, unsettled};
  } catch (error) {
    if (error?.name === "SecurityError") return {tainted: true, width: canvas.width, height: canvas.height, times};
    throw error;
  }
}

// A horgonyok helye arányokban (0–1) a nézetablakhoz mérve: a kép kísérő adatai (a Swift-rajzoló és az alvó doboz ezzel
// rajzolja a horgonyos vonalat). A nem található elem kimarad.
export function anchorRatios(captured) {
  const [width, height] = captured.size, out = {};
  for (const [selector, rect] of Object.entries(captured.rects ?? {})) {
    if (rect && width > 0 && height > 0) out[selector] = [rect[0] / width, rect[1] / height, rect[2] / width, rect[3] / height].map(value => Math.round(value * 1e5) / 1e5);
  }
  return out;
}

// Kép egy futó élő ablakból (a látott állapot: aloldal, görgetés). `frames`: a szerkesztő liveFrames kezelője.
// Eredmény: {blob, type, width, height, missing, anchors} vagy {error}.
export async function captureFrame(frames, id, {anchors = [], density = 2} = {}) {
  const captured = await frames.request(id, "capture", "captured", {anchors});
  if (!captured || captured.error) return {error: captured?.error ?? "Az oldal nem válaszolt."};
  const drawing = await selfContained(captured);
  const image = await rasterize(drawing, density, settleTime);
  if (image.tainted || !image.blob) return {error: "A böngésző nem engedi kiolvasni a képet."};
  return {...image, missing: drawing.missing + (image.unsettled ? 1 : 0), anchors: anchorRatios(captured)};
}

// Kézzel feltöltött kép (képernyőfotó) a doboz tartalékképének: WebP-re (tartalékként PNG-re) alakítva, a képkorláton
// belülre kicsinyítve. Eredmény: {blob, type, width, height}.
export async function pictureBlob(file) {
  const address = URL.createObjectURL(file);
  try {
    const image = new Image();
    await new Promise((resolve, reject) => { image.onload = resolve; image.onerror = () => reject(new Error("A fájl nem tölthető be képként.")); image.src = address; });
    const width = image.naturalWidth, height = image.naturalHeight;
    if (!width || !height) throw new Error("A fájl nem tölthető be képként.");
    const scale = Math.min(1, limits.side / Math.max(width, height), Math.sqrt(limits.area / (width * height)));
    const canvas = document.createElement("canvas");
    canvas.width = Math.max(1, Math.floor(width * scale));
    canvas.height = Math.max(1, Math.floor(height * scale));
    canvas.getContext("2d").drawImage(image, 0, 0, canvas.width, canvas.height);
    const encode = type => new Promise(resolve => canvas.toBlob(resolve, type, .9));
    let blob = await encode("image/webp");
    if (!blob || blob.type !== "image/webp") blob = await encode("image/png");
    if (!blob) throw new Error("A kép nem alakítható át.");
    return {blob, type: blob.type, width: canvas.width, height: canvas.height};
  } finally { URL.revokeObjectURL(address); }
}

// A böngészőben tartott saját előnézetek tára (IndexedDB, 2026-12-04-ig) megszűnt: a maradékát töröljük.
export function forgetStoredPreviews() {
  try { indexedDB.deleteDatabase("thinknodes-web-previews"); } catch { /* nincs tár */ }
}
