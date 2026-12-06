#!/usr/bin/env python3
"""Fájl szerkesztése Safariban (WebDriver, valódi egér- és billentyűesemények): a soronként frissülő szerkesztő
(editor.js renderCodeLines) ellenőrzése és a gépelés késése.

Lépésenként: a szerkesztő DOM-ja egyezik-e a teljes újrarajzolással (ugyanabból a szövegből), a beírt szöveg egyben
van-e, a fel / le nyíl a szomszéd sorba viszi-e a kurzort, az egérrel húzott kijelölés több sort fog-e át, és a
visszavonás (Cmd+Z) után az eredeti szöveg áll-e. A lapot a végén változatlanul hagyja.
Használat: python3 Tests/Perf/safari-code-edit.py [LAP=test/gepeles/gepeles] [DOBOZ=nagy-js] [--base URL]
"""
import json, sys, time
from perf import Safari, editor_url, focus_on, move, pause, DOWN, UP

ENTER, BACKSPACE, UP_KEY, DOWN_KEY, META = "\uE007", "\uE003", "\uE013", "\uE015", "\uE03D"

CHECK = """
  const el = document.activeElement;
  if (!el || !el.matches('[contenteditable]')) return {error: 'nincs szerkesztő'};
  return import('/highlight/index.js?v=3').then(({highlightTokens, tokensHTML}) => {
    const text = el.textContent.slice(0, -1), code = !!el.querySelector('.code-line > code');
    const starts = [0]; for (let i = text.indexOf('\\n'); i >= 0; i = text.indexOf('\\n', i + 1)) starts.push(i + 1);
    const end = i => i + 1 < starts.length ? starts[i + 1] - 1 : text.length;
    const styled = el.classList.contains('md-styled');
    const tokens = highlightTokens(text, styled ? 'md' : arguments[0]) ?? [];
    let fence = false;
    const line = i => {
      const inner = tokensHTML(text, tokens, starts[i], end(i));
      if (!styled) return inner;
      const l = text.slice(starts[i], end(i)), fl = /^ {0,3}(```|~~~)/.test(l);
      if (fl) fence = !fence;
      const level = fence || fl ? 0 : l.match(/^ {0,3}(#{1,6})(?=[ \\t]|$)/)?.[1].length ?? 0;
      return level ? '<span class="md-h md-h' + level + '">' + inner + '</span>' : fence || fl ? '<span class="md-code">' + inner + '</span>' : inner;
    };
    const expected = starts.map((_, i) => '<span class="code-line">' + (code ? '<code>' + line(i) + '\\n</code>' : line(i) + '\\n') + '</span>').join('');
    const html = el.innerHTML;
    let at = 0; while (at < html.length && html[at] === expected[at]) at++;
    // A kurzor helye (karakterpozíció) és sora.
    const sel = getSelection(); let caret = null, caretLine = null, selected = '';
    if (sel.rangeCount && el.contains(sel.focusNode)) {
      const r = document.createRange(); r.selectNodeContents(el); r.setEnd(sel.focusNode, sel.focusOffset);
      caret = r.toString().length; let k = 0; while (k + 1 < starts.length && starts[k + 1] <= caret) k++; caretLine = k;
      selected = sel.toString();
    }
    return {ok: html === expected, lines: starts.length, text, caret, caretLine, selected,
      diff: html === expected ? null : at + ': ' + html.slice(Math.max(0, at - 50), at + 60) + ' ||| ' + expected.slice(Math.max(0, at - 50), at + 60)};
  });
"""

def keys(s, values, gap=60):
    acts = []
    for v in values: acts += [{"type": "keyDown", "value": v}, {"type": "keyUp", "value": v}, {"type": "pause", "duration": gap}]
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": acts}]})

def chord(s, mod, key):
    s.call("POST", "/actions", {"actions": [{"type": "key", "id": "kb", "actions": [
        {"type": "keyDown", "value": mod}, {"type": "keyDown", "value": key}, {"type": "keyUp", "value": key}, {"type": "keyUp", "value": mod}]}]})

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    base = sys.argv[sys.argv.index("--base") + 1] if "--base" in sys.argv else "http://localhost:8888"
    sheet = args[0] if args else "test/gepeles/gepeles"
    node = args[1] if len(args) > 1 else "nagy-js"
    ext = "js" if node.endswith("js") else "md"
    s = Safari()
    out = {}
    try:
        s.open(editor_url(base, sheet))
        selector = '[data-node="%s"]' % node
        width = s.js("const g = document.querySelector(arguments[0]); return g ? 1 : 0", selector)
        if not width: print("nincs doboz:", node); return
        focus_on(s, selector, 640)
        b = s.js("const b = document.querySelector(arguments[0] + ' .node-surface, ' + arguments[0]).getBoundingClientRect(); return {x: b.left + b.width / 2, y: b.top + b.height / 2, top: b.top, h: b.height}", selector)
        # A Safari WebDriver nem küld `dblclick` eseményt (két gyors kattintásra a doboz felirata nyílna meg): egy valódi
        # kattintás kijelöl, a dupla kattintás eseménye szkriptből megy a pont alatti elemre (mint a táblázatos próbában).
        s.pointer([move(b["x"], b["y"], 0), DOWN, pause(30), UP])
        time.sleep(.8)
        s.js("const [x, y] = arguments; document.elementFromPoint(x, y).dispatchEvent(new MouseEvent('dblclick', {bubbles: true, clientX: x, clientY: y, detail: 2})); return 1", b["x"], b["y"])
        time.sleep(1.5)
        check = lambda: s.wait(CHECK, ext)
        first = check()
        if first.get("error"): print("HIBA:", first["error"]); return
        original = first["text"]
        print("nyitás", first["ok"], first["lines"], "kurzor sora", first["caretLine"], flush=True)
        def step(name, run):
            run(); time.sleep(.3)
            r = check(); print(name.ljust(26), r["ok"], r["lines"], "sor", r["caretLine"], r["diff"] or "", flush=True)
            out[name] = r["ok"]
            return r
        # Gépelés a késés mérésével.
        s.js("window.__lat = __perf.latencies(['keydown']); return 1")
        r = step("gépelés", lambda: keys(s, list("gyors barna roka ")))
        out["latency"] = s.js("return __perf.stats(window.__lat.stop())")
        out["egyben"] = "gyors barna roka " in r["text"]
        before = step("Enter", lambda: keys(s, [ENTER]))
        step("Backspace", lambda: keys(s, [BACKSPACE]))
        # A fel / le nyíl képernyősoronként lép (a tördelt hosszú sor és a nagyobb címsor is egy sor): minden lépés
        # mozdítsa a kurzort, és három le, majd három fel után ugyanoda érjen vissza (a megjegyzett vízszintes hely szerint).
        # (a szerkesztő tetejéhez mérve: a kis doboz a kurzor után görög)
        caret_top = lambda: s.js("const r = getSelection().getRangeAt(0).getClientRects()[0] ?? getSelection().getRangeAt(0).getBoundingClientRect(); return r.top - document.activeElement.getBoundingClientRect().top")
        start = check()["caret"]
        tops = [caret_top()]
        for _ in range(3): keys(s, [DOWN_KEY]); time.sleep(.15); tops.append(caret_top())
        for _ in range(3): keys(s, [UP_KEY]); time.sleep(.15); tops.append(caret_top())
        r = check()
        out["le nyíl"] = all(b > a for a, b in zip(tops[:4], tops[1:4]))
        out["fel nyíl"] = all(b < a for a, b in zip(tops[3:], tops[4:])) and r["caret"] == start
        print("nyilak:", " ".join("%.0f" % t for t in tops), "vissza a helyére:", r["caret"] == start, r["ok"], flush=True)
        step("gépelés /*" if ext == "js" else "gépelés ```", lambda: keys(s, list("/*" if ext == "js" else "```")))
        step("gépelés */" if ext == "js" else "Enter + ```", lambda: keys(s, list("*/") if ext == "js" else [ENTER] + list("```")))
        if not s.js("return !!document.activeElement?.matches('[contenteditable]')"): print("FIGYELEM: a szerkesztő bezárult, a visszavonás nem fut – a fájlt kézzel kell visszaállítani!", flush=True)
        for _ in range(60):
            chord(s, META, "z"); time.sleep(.08)
            if check()["text"] == original: break
        back = check()
        out["visszavonás"] = back["text"] == original and back["ok"]
        print("visszavonás után:", back["ok"], "eredeti" if back["text"] == original else "ELTÉR", flush=True)
        # Egérrel húzott kijelölés a szerkesztőben (a görgethető keret látható részében): három sornyi lefelé.
        p = s.js("const n = document.activeElement.closest('.node-note') ?? document.activeElement, r = n.getBoundingClientRect(), e = document.activeElement; return {x: r.left + 40, y: r.top + 60, h: parseFloat(getComputedStyle(e).lineHeight) * e.getBoundingClientRect().height / e.offsetHeight}")
        s.pointer([move(p["x"], p["y"], 0), DOWN, pause(60), move(p["x"] + 60, p["y"] + p["h"] * 1.5), move(p["x"] + 120, p["y"] + p["h"] * 3.2), pause(60), UP])
        time.sleep(.3)
        rows = s.js("const s = getSelection(); if (!s.rangeCount || !document.activeElement.contains(s.anchorNode)) return -1; return new Set([...s.getRangeAt(0).getClientRects()].filter(r => r.width > 0).map(r => Math.round(r.top))).size")
        out["egeres kijelölés"] = rows >= 3
        print("kijelölés képernyősorai:", rows, flush=True)
        keys(s, ["\uE00C"]); time.sleep(.8)   # Esc
        print(json.dumps(out, ensure_ascii=False), flush=True)
    finally:
        s.close()

if __name__ == "__main__":
    main()
