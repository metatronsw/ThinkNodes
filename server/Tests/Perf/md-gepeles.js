// A .md doboz gépelési próbájának lapon belüli része (safari-md-gepeles.py és chrome-md-gepeles.mjs közös).
// `watch()`: képkockánként feljegyzi a blokkok felső szélét, a kurzort, a görgetést és a látszó szöveget; `stop()`: a hibák –
// ide-oda ugró blokk vagy kurzor (A → B → A 400 ms-on belül), a doboznál szélesebb tartalom, eltűnő betű.
window.__md = (() => {
  let log = null;
  const el = () => document.querySelector(".node-code-input.md-live");
  const caret = () => {
    const s = getSelection(), root = el();
    if (!root || !s.rangeCount || !root.contains(s.focusNode)) return null;
    const range = document.createRange(), base = root.getBoundingClientRect(), k = root.offsetHeight / base.height || 1;
    let node = s.focusNode, at = s.focusOffset;
    if (node.nodeType === 1 && node.childNodes[at]?.localName === "br") { const r = node.childNodes[at].getBoundingClientRect(); return {x: Math.round((r.left - base.left) * k), y: Math.round((r.top - base.top) * k), br: true}; }
    range.setStart(node, at); range.setEnd(node, at);
    let r = range.getClientRects()[0];
    if (!r && node.nodeType === 3 && at < node.length && !node.parentElement.closest('.mk')) { range.setEnd(node, at + 1); r = range.getClientRects()[0]; range.setEnd(node, at); }
    if (!r && node.nodeType === 3 && at > 0) { range.setStart(node, at - 1); const all = range.getClientRects(); r = all[all.length - 1]; if (r) r = {left: r.right, top: r.top, height: r.height}; }
    return r ? {x: Math.round((r.left - base.left) * k), y: Math.round((r.top - base.top) * k), h: Math.round(r.height * k)} : {none: true, node: node.nodeName, at};
  };
  const shown = root => { let out = ""; const walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT); let n; while ((n = walk.nextNode())) if (!n.parentElement.closest(".mk")) out += n.data; return out; };
  const state = () => {
    const root = el();
    if (!root) return null;
    const note = root.closest(".node-note"), base = root.getBoundingClientRect(), k = root.offsetHeight / base.height || 1, box = note.getBoundingClientRect();
    return {source: root.textContent.replace(/\n$/, ""), shown: shown(root), caret: caret(), scroll: Math.round(note.scrollTop), wide: [...root.children].some(e => e.getBoundingClientRect().right > box.right + 1),
      tops: [...root.children].map(e => Math.round((e.getBoundingClientRect().top - base.top) * 2 * k) / 2), html: root.innerHTML, spell: root.spellcheck, height: root.offsetHeight};
  };
  const tick = time => { if (!log) return; const s = state(); if (s) { const key = JSON.stringify([s.tops, s.caret, s.scroll, s.shown, s.wide]); if (log.at(-1)?.key !== key) log.push({t: Math.round(time), key, ...s}); } requestAnimationFrame(tick); };
  const bounce = (list, value, name) => {
    const out = [], seen = [];
    for (const entry of list) { const v = value(entry); if (v === undefined) continue; if (seen.at(-1)?.v !== v) seen.push({t: entry.t, v}); }
    for (let i = 2; i < seen.length; i++) if (seen[i].v === seen[i - 2].v && seen[i].t - seen[i - 1].t < 400) out.push(name + ": " + seen[i - 2].v + " → " + seen[i - 1].v + " → " + seen[i].v + " (" + (seen[i].t - seen[i - 1].t) + " ms)");
    return out;
  };
  return {
    state,
    watch() { log = []; requestAnimationFrame(tick); return 1; },
    stop() {
      const list = log ?? []; log = null; window.__mdlog = list.map(e => [e.t, e.scroll, e.height, e.caret?.y, e.shown.length, (e.html.match(/<pre[^]*/)?.[0] ?? '').replace(/\n/g, '⏎')].join(' '));
      const rows = Math.max(0, ...list.map(e => e.tops.length)), faults = [];
      for (let i = 0; i < rows; i++) faults.push(...bounce(list, e => e.tops[i], i + ". blokk teteje"));
      faults.push(...bounce(list, e => e.scroll, "görgetés"), ...bounce(list, e => e.caret?.y, "kurzor sora"), ...bounce(list, e => e.height, "magasság"));
      // A forrásba került betű ugyanabban a képkockában látszik is.
      for (let i = 1; i < list.length; i++) {
        const letters = text => text.replace(/[^\p{L}\p{N}]/gu, "").length;
        if (letters(list[i].source) > letters(list[i - 1].source) && letters(list[i].shown) <= letters(list[i - 1].shown)) faults.push("a betű késve látszik: " + JSON.stringify(list[i].source.slice(-12)));
      }
      if (list.some(e => e.wide)) faults.push("a tartalom szélesebb a doboznál");
      if (list.some(e => !e.caret || e.caret.none)) faults.push("nincs látható kurzor " + list.filter(e => !e.caret || e.caret.none).length + " állapotban");
      return faults;
    },
    // A kattintás helye: a `text` `at`. betűje után (a látszó szövegben), a doboz vászonbeli helyéből számolva (a Safari a
    // foreignObject-en belül hibás képernyőhelyet ad, az elem tetejéhez mért távolság viszont jó).
    place(id, text, at) {
      const root = el(), note = root.closest(".node-note"), frame = note.closest(".node-file"), box = __perf.node(id), base = root.getBoundingClientRect(), scale = base.height / root.offsetHeight || 1;
      const pad = key => (parseFloat(getComputedStyle(note)[key]) || 0) + (parseFloat(getComputedStyle(frame)[key]) || 0);
      const walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT); let n;
      while ((n = walk.nextNode())) {
        const i = n.parentElement.closest(".mk") ? -1 : n.data.indexOf(text);
        if (i < 0) continue;
        const r = document.createRange(); r.setStart(n, i + Math.max(0, at - 1)); r.setEnd(n, i + Math.max(1, at));
        const b = r.getClientRects()[0];
        return {x: box.x - box.w / 2 + pad("paddingLeft") + ((at ? b.right : b.left) - base.left) / scale, y: box.top + pad("paddingTop") + (b.top + b.height / 2 - base.top) / scale - note.scrollTop};
      }
      return null;
    },
  };
})();
