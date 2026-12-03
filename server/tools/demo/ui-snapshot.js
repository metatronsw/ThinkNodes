// A látható oldal vektoros másolata (SVG) és a UI-elemek helye – a Manual lapjaihoz (tools/demo/capture-ui.mjs).
// A böngészőben fut (CDP Runtime.evaluate). Egyszerűsített DOM → SVG: háttérrel / kerettel rajzolt dobozok, az ikonok
// (icons.svg szimbólumai), a szövegek soronként, a képek és vásznak beágyazva. A szerkesztő vásznát a szerver SVG-exportja
// adja (`canvasExport`), a nézet nagyításával és eltolásával.
(async function snapshot({canvasExport = null, nodes = null} = {}) {
  const W = innerWidth, H = innerHeight;
  const esc = s => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  const n = v => Math.round(v * 10) / 10;
  const parseColor = c => { const m = c && c.match(/rgba?\(([^)]+)\)/); if (!m) return null; const p = m[1].split(/[ ,/]+/).filter(Boolean).map(Number); return {r: p[0], g: p[1], b: p[2], a: p.length > 3 ? p[3] : 1}; };
  const paint = c => { const p = parseColor(c); if (!p || p.a < 0.02) return null; return {fill: `rgb(${p.r},${p.g},${p.b})`, opacity: p.a}; };
  const items = [], symbols = new Set(), clips = new Map();
  let order = 0;
  const clipCache = new Map();
  const viewport = {l: 0, t: 0, r: W, b: H};
  function clipOf(el) {
    if (!el || el === document.documentElement) return viewport;
    if (clipCache.has(el)) return clipCache.get(el);
    const parent = clipOf(el.parentElement);
    const cs = getComputedStyle(el);
    let result = parent;
    if (cs.position === "fixed") result = viewport;
    if (cs.overflowX !== "visible" || cs.overflowY !== "visible") {
      const r = el.getBoundingClientRect();
      result = {l: Math.max(result.l, r.left), t: Math.max(result.t, r.top), r: Math.min(result.r, r.right), b: Math.min(result.b, r.bottom)};
    }
    clipCache.set(el, result);
    return result;
  }
  const layerCache = new Map();
  function layerOf(el) {
    if (!el || el === document.documentElement) return 0;
    if (layerCache.has(el)) return layerCache.get(el);
    const cs = getComputedStyle(el);
    const z = cs.position !== "static" && cs.zIndex !== "auto" ? Number(cs.zIndex) || 0 : null;
    const own = cs.position === "fixed" || cs.position === "absolute" ? 1 : 0;
    const value = Math.max(layerOf(el.parentElement), z ?? 0) + own * 0.001;
    layerCache.set(el, value);
    return value;
  }
  function clipAttr(c) {
    if (c.l <= 0 && c.t <= 0 && c.r >= W && c.b >= H) return "";
    const key = [c.l, c.t, c.r, c.b].map(Math.round).join("_");
    if (!clips.has(key)) clips.set(key, `<clipPath id="c${clips.size}"><rect x="${n(c.l)}" y="${n(c.t)}" width="${n(Math.max(0, c.r - c.l))}" height="${n(Math.max(0, c.b - c.t))}"/></clipPath>`);
    return ` clip-path="url(#c${[...clips.keys()].indexOf(key)})"`;
  }
  const closedDetails = el => { const d = el.parentElement?.closest("details:not([open])"); return !!d && !d.querySelector(":scope > summary")?.contains(el); };
  const visibleEl = (el, cs) => !closedDetails(el) && cs.display !== "none" && cs.visibility !== "hidden" && Number(cs.opacity) > 0.05;
  function effectiveOpacity(el) { let o = 1; for (let e = el; e && e !== document.documentElement; e = e.parentElement) o *= Number(getComputedStyle(e).opacity); return o; }
  async function dataURL(img) {
    try {
      const c = document.createElement("canvas");
      c.width = Math.min(img.naturalWidth || img.width, 1200); c.height = Math.round(c.width * (img.naturalHeight || img.height) / (img.naturalWidth || img.width));
      const g = c.getContext("2d"); g.fillStyle = "#ffffff"; g.fillRect(0, 0, c.width, c.height); g.drawImage(img, 0, 0, c.width, c.height);
      return c.toDataURL("image/jpeg", 0.85);
    } catch { return null; }
  }
  let canvasRect = null;
  const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT);
  const skip = new Set();
  for (let node = walker.currentNode; node; node = walker.nextNode()) {
    if ([...skip].some(s => s.contains(node))) continue;
    if (node.nodeType === Node.TEXT_NODE) {
      const text = node.textContent;
      if (!text.trim()) continue;
      const el = node.parentElement, cs = getComputedStyle(el);
      if (!visibleEl(el, cs) || el.closest("svg, script, style, noscript, textarea, select, option")) continue;
      const clip = clipOf(el);
      const range = document.createRange();
      // Soronként: a karakterek téglalapjainak teteje szerint csoportosítva.
      const lines = [];
      let current = null;
      for (let i = 0; i < text.length; i++) {
        range.setStart(node, i); range.setEnd(node, i + 1);
        const r = range.getClientRects()[0];
        if (!r || r.width === 0 && /\s/.test(text[i])) { if (current) current.text += text[i]; continue; }
        if (!current || Math.abs(r.top - current.top) > r.height * 0.5) { current = {top: r.top, left: r.left, height: r.height, right: r.right, text: ""}; lines.push(current); }
        current.text += text[i]; current.right = r.right;
      }
      const fs = parseFloat(cs.fontSize), color = paint(cs.color);
      if (!color) continue;
      const op = effectiveOpacity(el) * color.opacity;
      for (const line of lines) {
        const t = line.text.replace(/\s+/g, " ").trim();
        if (!t || line.right < clip.l || line.left > clip.r || line.top > clip.b || line.top + line.height < clip.t) continue;
        const transform = cs.textTransform === "uppercase" ? t.toUpperCase() : t;
        items.push({layer: layerOf(el), order: order++, svg: `<text x="${n(line.left)}" y="${n(line.top + line.height / 2 + fs * 0.35)}" font-size="${n(fs)}" font-weight="${cs.fontWeight}"${cs.fontStyle === "italic" ? ' font-style="italic"' : ""} font-family="${esc(cs.fontFamily)}" fill="${color.fill}"${op < 0.99 ? ` fill-opacity="${n(op)}"` : ""}${clipAttr(clip)} textLength="${n(line.right - line.left)}" lengthAdjust="spacingAndGlyphs">${esc(transform)}</text>`});
      }
      continue;
    }
    const el = node, cs = getComputedStyle(el);
    if (!visibleEl(el, cs)) { skip.add(el); continue; }
    const r = el.getBoundingClientRect();
    if (r.width < 1 || r.height < 1) continue;
    if (r.right < 0 || r.bottom < 0 || r.left > W || r.top > H) { if (cs.position === "fixed") skip.add(el); continue; }
    const clip = clipOf(el.parentElement);
    const layer = layerOf(el), op = effectiveOpacity(el);
    const tag = el.tagName.toLowerCase();
    // A szerkesztő vászna: a szerver SVG-exportja kerül a helyére.
    if (tag === "svg" && canvasExport && r.width * r.height > W * H * 0.3) {
      canvasRect = r; skip.add(el); continue;
    }
    const bg = paint(cs.backgroundColor);
    const bw = parseFloat(cs.borderTopWidth) || 0, bc = paint(cs.borderTopColor);
    const sides = ["Top", "Right", "Bottom", "Left"].map(s => parseFloat(cs["border" + s + "Width"]) || 0);
    const uniform = sides.every(v => v === sides[0]);
    if (bg || (bw > 0 && bc && uniform)) {
      const rx = Math.min(parseFloat(cs.borderTopLeftRadius) || 0, r.width / 2, r.height / 2);
      const stroke = bw > 0 && bc && uniform ? ` stroke="${bc.fill}" stroke-width="${bw}"${bc.opacity < 0.99 ? ` stroke-opacity="${n(bc.opacity * op)}"` : ""}` : "";
      const shadow = cs.boxShadow && cs.boxShadow !== "none" && bg ? ' filter="url(#shadow)"' : "";
      items.push({layer, order: order++, svg: `<rect x="${n(r.left + bw / 2)}" y="${n(r.top + bw / 2)}" width="${n(r.width - bw)}" height="${n(r.height - bw)}" rx="${n(rx)}" fill="${bg ? bg.fill : "none"}"${bg && bg.opacity * op < 0.99 ? ` fill-opacity="${n(bg.opacity * op)}"` : ""}${stroke}${shadow}${clipAttr(clip)}/>`});
    } else if (!uniform && bc) {
      // Csak egyik-másik oldalon keret (elválasztó vonal).
      const lines = [];
      if (sides[0]) lines.push([r.left, r.top + sides[0] / 2, r.right, r.top + sides[0] / 2, sides[0], cs.borderTopColor]);
      if (sides[2]) lines.push([r.left, r.bottom - sides[2] / 2, r.right, r.bottom - sides[2] / 2, sides[2], cs.borderBottomColor]);
      if (sides[1]) lines.push([r.right - sides[1] / 2, r.top, r.right - sides[1] / 2, r.bottom, sides[1], cs.borderRightColor]);
      if (sides[3]) lines.push([r.left + sides[3] / 2, r.top, r.left + sides[3] / 2, r.bottom, sides[3], cs.borderLeftColor]);
      for (const [x1, y1, x2, y2, w, c] of lines) { const p = paint(c); if (p) items.push({layer, order: order++, svg: `<line x1="${n(x1)}" y1="${n(y1)}" x2="${n(x2)}" y2="${n(y2)}" stroke="${p.fill}" stroke-width="${w}"${p.opacity < 0.99 ? ` stroke-opacity="${n(p.opacity)}"` : ""}${clipAttr(clip)}/>`}); }
    }
    if (tag === "img" && el.complete && el.naturalWidth) {
      const url = await dataURL(el);
      if (url) items.push({layer, order: order++, svg: `<image x="${n(r.left)}" y="${n(r.top)}" width="${n(r.width)}" height="${n(r.height)}" href="${url}" preserveAspectRatio="${cs.objectFit === "cover" ? "xMidYMid slice" : "xMidYMid meet"}"${clipAttr(clip)}/>`});
      continue;
    }
    if (tag === "canvas") {
      try { const url = el.toDataURL("image/png"); items.push({layer, order: order++, svg: `<image x="${n(r.left)}" y="${n(r.top)}" width="${n(r.width)}" height="${n(r.height)}" href="${url}"${clipAttr(clip)}/>`}); } catch {}
      skip.add(el); continue;
    }
    if (tag === "iframe") {
      items.push({layer, order: order++, svg: `<rect x="${n(r.left)}" y="${n(r.top)}" width="${n(r.width)}" height="${n(r.height)}" fill="#e6e8ee"${clipAttr(clip)}/>`});
      continue;
    }
    if ((tag === "input" && !["checkbox", "radio", "hidden", "range", "file", "color"].includes(el.type)) || tag === "textarea" || tag === "select") {
      const value = tag === "select" ? el.selectedOptions[0]?.textContent : el.value || el.placeholder;
      const color = paint(el.value || tag === "select" ? cs.color : "rgba(120,124,134,1)");
      if (value && color) {
        const fs = parseFloat(cs.fontSize);
        items.push({layer, order: order++, svg: `<text x="${n(r.left + (parseFloat(cs.paddingLeft) || 4) + bw)}" y="${n(r.top + Math.min(r.height, fs * 2.2) / 2 + fs * 0.35)}" font-size="${n(fs)}" font-family="${esc(cs.fontFamily)}" fill="${color.fill}"${clipAttr({l: r.left, t: r.top, r: r.right, b: r.bottom})}>${esc(value.split("\n")[0])}</text>`});
      }
      if (tag === "select") skip.add(el);
      continue;
    }
    if (tag === "input" && (el.type === "checkbox" || el.type === "radio")) {
      const on = el.checked, acc = paint(cs.accentColor !== "auto" ? cs.accentColor : "rgb(0,144,255)") ?? {fill: "#0090ff"};
      items.push({layer, order: order++, svg: el.type === "radio"
        ? `<circle cx="${n(r.left + r.width / 2)}" cy="${n(r.top + r.height / 2)}" r="${n(Math.min(r.width, r.height) / 2 - 1)}" fill="${on ? acc.fill : "#fff"}" stroke="#8b8d98"/>`
        : `<rect x="${n(r.left + 1)}" y="${n(r.top + 1)}" width="${n(r.width - 2)}" height="${n(r.height - 2)}" rx="3" fill="${on ? acc.fill : "#fff"}" stroke="#8b8d98"/>${on ? `<path d="M${n(r.left + r.width * 0.25)} ${n(r.top + r.height * 0.5)} l${n(r.width * 0.2)} ${n(r.height * 0.22)} l${n(r.width * 0.33)} ${n(-r.height * 0.42)}" stroke="#fff" stroke-width="2" fill="none"/>` : ""}`});
      continue;
    }
    if (tag === "svg") {
      skip.add(el);
      const use = el.querySelector("use");
      const href = use?.getAttribute("href") || use?.getAttribute("xlink:href") || "";
      const color = paint(cs.color)?.fill ?? "#333";
      if (href.includes("#") && el.querySelectorAll("*").length <= 2) {
        const id = href.split("#")[1];
        symbols.add(id);
        items.push({layer, order: order++, svg: `<use href="#i-${esc(id)}" x="${n(r.left)}" y="${n(r.top)}" width="${n(r.width)}" height="${n(r.height)}" color="${color}"${op < 0.99 ? ` opacity="${n(op)}"` : ""}${clipAttr(clip)}/>`});
      } else if (r.width * r.height < 20000) {
        const copy = el.cloneNode(true);
        copy.setAttribute("x", n(r.left)); copy.setAttribute("y", n(r.top)); copy.setAttribute("width", n(r.width)); copy.setAttribute("height", n(r.height));
        if (!copy.getAttribute("viewBox")) copy.setAttribute("viewBox", `0 0 ${n(r.width)} ${n(r.height)}`);
        copy.setAttribute("color", color); copy.removeAttribute("class"); copy.removeAttribute("style");
        copy.querySelectorAll("use").forEach(u => { const h = u.getAttribute("href") || ""; if (h.includes("#")) { const id = h.split("#")[1]; symbols.add(id); u.setAttribute("href", "#i-" + id); } });
        items.push({layer, order: order++, svg: new XMLSerializer().serializeToString(copy).replace(/ xmlns="http:\/\/www.w3.org\/2000\/svg"/, "")});
      }
      continue;
    }
  }
  items.sort((a, b) => a.layer - b.layer || a.order - b.order);
  // Ikonok: az icons.svg szimbólumai.
  let defs = `<filter id="shadow" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="2" stdDeviation="3" flood-color="#000" flood-opacity="0.12"/></filter>` + [...clips.values()].join("");
  if (symbols.size) {
    const sprite = new DOMParser().parseFromString(await (await fetch("/icons.svg")).text(), "image/svg+xml");
    for (const id of symbols) {
      const s = sprite.getElementById(id);
      if (!s) continue;
      const copy = s.cloneNode(true);
      copy.setAttribute("id", "i-" + id);
      defs += new XMLSerializer().serializeToString(copy).replace(/ xmlns="http:\/\/www.w3.org\/2000\/svg"/g, "");
    }
  }
  let canvas = "";
  if (canvasRect && canvasExport && nodes?.length >= 2) {
    // Vászonkoordináta → képernyő: két doboz középpontjából.
    const pts = nodes.map(nd => { const e = document.querySelector('[data-node="' + CSS.escape(nd.id) + '"]'); if (!e) return null;
      const shape = e.querySelector(".node-shape, rect, path") ?? e; const b = shape.getBoundingClientRect(); return {cx: nd.x, cy: nd.y, sx: b.left + b.width / 2, sy: b.top + b.height / 2}; }).filter(Boolean);
    if (pts.length >= 2) {
      const [a, b] = [pts[0], pts.reduce((best, p) => Math.abs(p.cx - pts[0].cx) > Math.abs(best.cx - pts[0].cx) ? p : best, pts[1])];
      const k = (b.sx - a.sx) / (b.cx - a.cx), tx = a.sx - a.cx * k, ty = a.sy - a.cy * k;
      const vx = (canvasRect.left - tx) / k, vy = (canvasRect.top - ty) / k;
      const body = canvasExport.replace(/^[\s\S]*?<svg[^>]*>/, "").replace(/<\/svg>\s*$/, "");
      canvas = `<svg x="${n(canvasRect.left)}" y="${n(canvasRect.top)}" width="${n(canvasRect.width)}" height="${n(canvasRect.height)}" viewBox="${n(vx)} ${n(vy)} ${n(canvasRect.width / k)} ${n(canvasRect.height / k)}" overflow="hidden">${body}</svg>`;
    }
  }
  const pageBg = paint(getComputedStyle(document.body).backgroundColor)?.fill ?? paint(getComputedStyle(document.documentElement).backgroundColor)?.fill ?? "#ffffff";
  // A vászon a legalsó rétegen (a rács és a dobozok), fölötte a felület elemei.
  const lowest = items.filter(i => i.layer < 0.0005), rest = items.filter(i => i.layer >= 0.0005);
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" font-family="-apple-system, 'SF Pro Text', 'Segoe UI', sans-serif"><defs>${defs}</defs><rect width="${W}" height="${H}" fill="${pageBg}"/>${lowest.map(i => i.svg).join("")}${canvas}${rest.map(i => i.svg).join("")}</svg>`;
  return {width: W, height: H, svg};
})
