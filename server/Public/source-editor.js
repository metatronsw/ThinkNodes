// Szövegszerkesztő HTML-oldalakra (a Log bejegyzései és hozzászólásai; a .md fájl külön ablaka): egyetlen réteg – maga a
// szöveg szerkeszthető (`contenteditable`), nincs fölötte szövegmező. `markdown`: egyenközű betű, a markdown-jelek színezve
// (Public/highlight/markdown.js; csak a .md fájlnál), nélküle sima szöveg.
//
// A szöveg egy helyen él: a böngésző a DOM-ot nem módosítja, minden bevitelt a `beforeinput` fog el, a szöveget mi írjuk
// át, újraszínezzük, és a kurzort karakterpozíció szerint visszatesszük. Kivétel az összetett bevitel (holt billentyű,
// IME): az a DOM-ba ír, a végén onnan olvassuk vissza. A visszavonás saját (a tartalom cseréje a böngészőé törli).
//
// A visszaadott elem a szövegmező felületét utánozza (`value`, `selectionStart`, `selectionEnd`, `setSelectionRange`,
// `input` esemény), így a hívó ugyanúgy kezelheti, mint egy `<textarea>`-t.
// `lines`: soronként rajzol (`<span class="code-line">`), és gépeléskor csak a megváltozott sorokat cseréli – nagy fájlhoz
// (a .md külön ablaka, md-window.js), ahol a teljes tartalom újraírása leütésenként lassú volna.
import {highlightTokens, tokensHTML} from "./highlight/index.js?v=5";

// Visszavonási lista szerkesztőnként (`key`): a Log minden frissítéskor újraépíti az elemeket, a lista így megmarad.
const histories = new Map();

export function sourceEditor({value = "", key = "", label = "", placeholder = "", rows = 4, maxLength = Infinity, lines = false, markdown = false} = {}) {
  const el = document.createElement("pre");
  el.className = markdown ? "md-source source-editor" : "source-editor";
  el.contentEditable = "plaintext-only";
  if (el.contentEditable !== "plaintext-only") el.contentEditable = "true";
  el.setAttribute("role", "textbox");
  el.setAttribute("aria-multiline", "true");
  if (label) el.setAttribute("aria-label", label);
  if (placeholder) el.dataset.placeholder = placeholder;
  if (key) el.dataset.focus = key;
  el.spellcheck = true;
  el.style.minHeight = (rows * 1.5 + 1.2) + "em";

  let text = String(value);
  let history = key && histories.get(key);
  if (!history || history.text !== text) history = {undo: [], redo: [], kind: null, stamp: 0, text};
  if (key) histories.set(key, history);
  let composing = false;

  // Soronkénti rajzolás: a legutóbb kirajzolt sorok HTML-je; a közös eleje és vége marad, a köztes sorok cserélődnek. Ha a
  // böngésző írt a tartalomba (összetett bevitel), és a sorok elemei már nem egyeznek, az egész újra.
  // `starts`: a sorok kezdete a szövegben – a kurzor helye így soron belül számolódik (nem az egész dokumentumon át).
  let shown = null, starts = [0];
  const renderLines = () => {
    const tokens = (markdown && highlightTokens(text, "md")) || [], next = [];
    starts = [];
    for (let start = 0; ;) {
      const end = text.indexOf("\n", start), stop = end < 0 ? text.length : end;
      starts.push(start);
      next.push(tokensHTML(text, tokens, start, stop) + "\n");
      if (end < 0) break;
      start = end + 1;
    }
    const nodes = el.childNodes;
    if (!shown || nodes.length !== shown.length || [...nodes].some(node => node.nodeName !== "SPAN")) {
      el.innerHTML = next.map(html => '<span class="code-line">' + html + "</span>").join("");
      shown = next;
      return;
    }
    let front = 0;
    const shorter = Math.min(shown.length, next.length);
    while (front < shorter && shown[front] === next[front]) front++;
    let back = 0;
    while (back < shorter - front && shown[shown.length - 1 - back] === next[next.length - 1 - back]) back++;
    const removed = shown.length - front - back, added = next.slice(front, next.length - back);
    for (let index = 0; index < removed; index++) nodes[front].remove();
    const anchor = nodes[front] ?? null, fragment = document.createDocumentFragment();
    for (const html of added) {
      const line = document.createElement("span");
      line.className = "code-line";
      line.innerHTML = html;
      fragment.append(line);
    }
    el.insertBefore(fragment, anchor);
    shown = next;
  };
  const render = () => {
    if (lines) renderLines(); else el.innerHTML = tokensHTML(text, (markdown && highlightTokens(text, "md")) || []) + "\n";
    if (text) delete el.dataset.empty; else el.dataset.empty = "";
    history.text = text;
  };
  const textNodes = () => {
    const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT), nodes = [];
    let node, total = 0;
    while ((node = walker.nextNode())) { nodes.push([node, total]); total += node.length; }
    return nodes;
  };
  // Soronkénti rajzolásnál a pont sora (`el` közvetlen gyermeke) és a soron belüli hely.
  const lineOf = node => { while (node && node.parentNode !== el) node = node.parentNode; return node; };
  const offsetOf = (container, offset) => {
    const range = document.createRange();
    if (lines && shown && el.childNodes.length === starts.length) {
      if (container === el) return offset >= starts.length ? text.length : starts[offset];
      const line = lineOf(container), index = line ? Array.prototype.indexOf.call(el.childNodes, line) : -1;
      if (index >= 0) {
        range.selectNodeContents(line);
        try { range.setEnd(container, offset); } catch { return text.length; }
        return Math.min(starts[index] + range.toString().length, text.length);
      }
    }
    range.selectNodeContents(el);
    try { range.setEnd(container, offset); } catch { return text.length; }
    return Math.min(range.toString().length, text.length);
  };
  const locate = offset => {
    if (lines && shown && el.childNodes.length === starts.length && starts.length) {
      let low = 0, high = starts.length - 1;
      while (low < high) { const middle = (low + high + 1) >> 1; if (starts[middle] <= offset) low = middle; else high = middle - 1; }
      const walker = document.createTreeWalker(el.childNodes[low], NodeFilter.SHOW_TEXT);
      let node, rest = offset - starts[low], last = null;
      while ((node = walker.nextNode())) { if (rest <= node.length) return [node, rest]; rest -= node.length; last = node; }
      if (last) return [last, last.length];
    }
    const nodes = textNodes();
    if (!nodes.length) return [el, 0];
    let low = 0, high = nodes.length - 1;
    while (low < high) { const middle = (low + high + 1) >> 1; if (nodes[middle][1] <= offset) low = middle; else high = middle - 1; }
    return [nodes[low][0], Math.min(offset - nodes[low][1], nodes[low][0].length)];
  };
  const selection = () => {
    const current = window.getSelection();
    if (!current?.rangeCount || !el.contains(current.anchorNode)) return [text.length, text.length];
    const range = current.getRangeAt(0);
    return [offsetOf(range.startContainer, range.startOffset), offsetOf(range.endContainer, range.endOffset)];
  };
  const select = (anchor, focus = anchor) => {
    const current = window.getSelection();
    if (!current || !el.isConnected) return;
    current.setBaseAndExtent(...locate(anchor), ...locate(focus));
  };
  const changed = () => el.dispatchEvent(new Event("input", {bubbles: true}));

  // A [start, end) rész cseréje; az egymást követő azonos fajtájú (0,7 mp-en belüli) módosítások egy visszavonási lépés.
  function replace(start, end, insert, kind) {
    const room = maxLength - (text.length - (end - start));
    if (insert.length > room) insert = insert.slice(0, Math.max(0, room));
    if (!insert && start === end) return;
    const now = performance.now();
    if (kind !== history.kind || now - history.stamp > 700 || !history.undo.length) {
      history.undo.push({text, start, end});
      if (history.undo.length > 300) history.undo.shift();
    }
    history.kind = kind;
    history.stamp = now;
    history.redo.length = 0;
    text = text.slice(0, start) + insert + text.slice(end);
    render();
    select(start + insert.length);
    changed();
  }
  function step(forward) {
    const from = forward ? history.redo : history.undo, to = forward ? history.undo : history.redo;
    const entry = from.pop();
    if (!entry) return;
    const [start, end] = selection();
    to.push({text, start, end});
    text = entry.text;
    history.kind = null;
    render();
    select(Math.min(entry.start, text.length), Math.min(entry.end, text.length));
    changed();
  }
  // A DOM-ból visszaolvasott szöveg (összetett bevitel vége, vagy el nem fogott bevitel után).
  function resync() {
    const raw = el.textContent.replace(/\r\n?/g, "\n"), next = raw.endsWith("\n") ? raw.slice(0, -1) : raw;
    const [, caret] = selection();
    if (next !== text) {
      history.undo.push({text, start: caret, end: caret});
      history.redo.length = 0;
      history.kind = null;
      text = next.slice(0, maxLength);
    }
    render();
    select(Math.min(caret, text.length));
    changed();
  }

  el.addEventListener("beforeinput", event => {
    const type = event.inputType ?? "";
    if (composing || event.isComposing || type.includes("Composition")) return;
    event.preventDefault();
    if (type.startsWith("format")) return;
    if (type === "historyUndo" || type === "historyRedo") { step(type === "historyRedo"); return; }
    let [start, end] = selection();
    const target = event.getTargetRanges?.()[0];
    if (target) { start = offsetOf(target.startContainer, target.startOffset); end = offsetOf(target.endContainer, target.endOffset); }
    if (type.startsWith("delete")) {
      if (start === end) {
        const pair = index => index >= 0 && index + 1 < text.length && /[\uD800-\uDBFF]/.test(text[index]) && /[\uDC00-\uDFFF]/.test(text[index + 1]);
        if (type.includes("Forward")) end = Math.min(text.length, end + (pair(end) ? 2 : 1));
        else start = Math.max(0, start - (pair(start - 2) ? 2 : 1));
      }
      if (start !== end) replace(start, end, "", "delete");
      return;
    }
    if (type === "insertParagraph" || type === "insertLineBreak") { replace(start, end, "\n", "break"); return; }
    const data = (event.data ?? event.dataTransfer?.getData("text/plain") ?? "").replace(/\r\n?/g, "\n");
    if (data || start !== end) replace(start, end, data, type === "insertText" ? "type" : "insert");
  });
  el.addEventListener("input", event => { if (event.isTrusted && !composing) resync(); });
  el.addEventListener("compositionstart", () => { composing = true; });
  el.addEventListener("compositionend", () => { composing = false; resync(); });
  el.addEventListener("keydown", event => {
    // Néhány böngésző a visszavonást nem `beforeinput`-ként küldi.
    if ((event.metaKey || event.ctrlKey) && !event.altKey && event.key.toLowerCase() === "z") { event.preventDefault(); step(event.shiftKey); }
  });
  el.addEventListener("paste", event => {
    event.preventDefault();
    const [start, end] = selection(), data = (event.clipboardData?.getData("text/plain") ?? "").replace(/\r\n?/g, "\n");
    if (data || start !== end) replace(start, end, data, "insert");
  });

  // A szövegmező felülete.
  Object.defineProperty(el, "value", {get: () => text, set: next => { text = String(next ?? ""); render(); }});
  Object.defineProperty(el, "selectionStart", {get: () => selection()[0]});
  Object.defineProperty(el, "selectionEnd", {get: () => selection()[1]});
  el.setSelectionRange = (start, end = start) => select(Math.min(start ?? 0, text.length), Math.min(end ?? 0, text.length));
  // A [start, end) rész cseréje kívülről (javaslatlista: mention-suggest.js) – visszavonható lépésként, `input` eseménnyel.
  el.replaceRange = (start, end, insert) => replace(Math.max(0, start), Math.min(end, text.length), String(insert), "insert");
  render();
  return el;
}
