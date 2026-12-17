// A dobozok tartalmának megfigyelése a lapon belül (chrome-doboz-szoveg.mjs és safari-doboz-szoveg.py közös része).
// `watch(id)`: képkockánként feljegyzi, mi látszik a dobozban (nyugalmi kép, élő tartalom, görgetés, méret, színezés);
// `stop()`: a feljegyzések tömörítve (csak a változások). `state(id)`: a pillanatnyi állapot és a görgetősávok.
window.__box = (() => {
  let log = null, id = null;
  const html = name => document.querySelector('[data-node-part="' + CSS.escape(name) + '"]');
  const scrollers = root => [...[...root.querySelectorAll(".note-bars i")].filter(e => e.getClientRects().length).map(e => ({cls: "own-" + e.className, v: e.offsetWidth, h: e.offsetHeight})), ...root.querySelectorAll("*")].filter(e => e instanceof HTMLElement && e.offsetParent !== null && getComputedStyle(e).scrollbarWidth !== "none").flatMap(e => {
    const border = getComputedStyle(e), w = e.offsetWidth - e.clientWidth - parseFloat(border.borderLeftWidth) - parseFloat(border.borderRightWidth);
    const h = e.offsetHeight - e.clientHeight - parseFloat(border.borderTopWidth) - parseFloat(border.borderBottomWidth);
    return e.clientWidth && (w > 4 || h > 4) ? [{cls: String(e.className).split(" ").slice(0, 2).join("."), v: Math.round(w), h: Math.round(h)}] : []; });
  function state(name) {
    const root = html(name), selected = !!document.querySelector('.own-selected[data-node="' + CSS.escape(name) + '"]'), editing = !!root?.querySelector(".node-code-input, .tn-table-editor");
    if (!root) return {selected, editing, live: false, image: false, bars: []};
    const note = root.querySelector(".node-note"), image = root.querySelector(".node-rest, .node-rest-handover"), body = note?.firstElementChild;
    return {selected, editing, live: !!note, image: !!image && image.complete && image.naturalWidth > 0, both: !!image && !!note && getComputedStyle(note).opacity !== "0", top: note ? Math.round(note.scrollTop) : null, height: body ? Math.round(body.scrollHeight) : null,
      chars: note ? note.textContent.length : null, spans: note ? note.querySelectorAll("span, strong, li").length : null, bars: scrollers(root)};
  }
  const tick = time => { if (!log) return; const now = JSON.stringify(state(id)); if (log.at(-1)?.[1] !== now) log.push([Math.round(time), now]); requestAnimationFrame(tick); };
  return {
    state,
    watch(name) { id = name; log = []; requestAnimationFrame(tick); return 1; },
    stop() { const out = log ?? []; log = null; const t0 = out[0]?.[0] ?? 0; return out.map(([t, s]) => ({t: t - t0, ...JSON.parse(s)})); },
    // A doboz téglalapja a képernyőn (a keret nélküli belseje), képpontban.
    rect(name, inset = 5) { const r = __perf.node(name); if (!r) return null; const left = r.x - r.w / 2;
      return {x: Math.round(left + inset), y: r.top + inset, width: r.w - 2 * inset, height: r.h - 2 * inset, full: {x: r.x, y: r.y, l: Math.round(left), t: r.top}}; },
  };
})();
