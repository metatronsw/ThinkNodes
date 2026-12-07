// .md fájl külön ablakban (`?md=<doboz>`, docs/md-kulso-szerkeszto-plan.md). Olvasónak a szerver kész GitHub-nézete
// tartalomjegyzékkel (ehhez szkript sem kell; itt csak a tartalomjegyzék kattintása görget simán). Szerkesztőnek
// bal oldalt a forrás, jobb oldalt az élő előnézet (gépelés után 300 ms-mal a szervertől, `/api/text/page`); a két
// oldal görgetése összehangolt, a tartalomjegyzék mindkettőt a címsorhoz viszi. Mentés: gomb, Ctrl/Cmd+S, és gépelés
// után néhány másodperccel magától; a szerver a doboz változásszámlálóját (`rev`) ellenőrzi (mint a text-editor.js).
// Sima doboz szövege (`data-box`, 2026-12-07): a forrás az oldalba ágyazva érkezik, a mentés `/api/box-text`, az ütközést a
// kiinduló szöveg (`base`) jelzi.
import {indentLines} from "./text-indent.js?v=1";
import {sourceEditor} from "./source-editor.js?v=4";
import {onNewBuild, watchPageUpdates} from "./page-updates.js";

const root = document.querySelector("#md-window");
if (root) {
  const {path, node, csrf} = root.dataset;
  const editable = root.dataset.editable === "true", boxText = root.dataset.box === "true";
  let area = root.querySelector(".md-window-source");
  const preview = root.querySelector(".md-preview"), toc = root.querySelector(".md-toc ol");
  const status = root.querySelector(".text-editor-status"), save = root.querySelector("[data-save]");
  const show = (text, problem = false) => { status.textContent = text; status.classList.toggle("error", problem); };
  // Amelyik oldalt a felhasználó görgeti (`source`), az vezet: az előnézet követi. A tartalomjegyzék mindkettőt maga állítja.
  let leader = null;

  // Tartalomjegyzék: a címsorhoz görget (az előnézetben, szerkesztőnél a forrásban is).
  toc.addEventListener("click", event => {
    const link = event.target.closest("a[href^='#']");
    if (!link) return;
    event.preventDefault();
    const heading = preview.querySelector(link.getAttribute("href"));
    if (!heading) return;
    leader = null;
    preview.scrollTo({top: heading.offsetTop - 8});
    if (area) {
      const index = [...preview.querySelectorAll("h1, h2, h3, h4, h5, h6")].indexOf(heading);
      const line = headingLines(area.value)[index];
      if (line != null) area.scrollTop = line * lineHeight() - 8;
    }
    history.replaceState(null, "", link.getAttribute("href"));
  });

  // Szerkesztőnek a forrás színezve (2026-12-07, docs/md-kulso-szerkeszto-plan.md 2. lépés): a szerver szövegmezője helyén
  // a forrásszerkesztő (source-editor.js) soronkénti rajzolással; a szövegmező felületét utánozza (`value`, kijelölés,
  // `input`). Betöltésig nem szerkeszthető.
  const enable = on => {
    area.contentEditable = on ? "plaintext-only" : "false";
    if (on && area.contentEditable !== "plaintext-only") area.contentEditable = "true";
  };
  if (editable && area) {
    const editor = sourceEditor({value: area.value, label: area.getAttribute("aria-label") ?? "", lines: true, rows: 1});
    editor.classList.add("md-window-source");
    editor.spellcheck = false;
    editor.style.minHeight = "";
    area.replaceWith(editor);
    area = editor;
    enable(false);
  }

  if (editable && area) {
    let rev = Number(root.dataset.rev) || 0, saved = "", saving = false, timer = null, blocked = false, crlf = false, rendering = null;
    const lines = text => text.split("\n").length;
    const dirty = () => area.value !== saved;
    const refresh = () => { save.disabled = saving || blocked || !dirty(); };

    async function load() {
      if (boxText) {
        saved = area.value;
        enable(true);
        show(lines(saved).toLocaleString("hu-HU") + " sor");
        refresh();
        return;
      }
      const response = await fetch("/api/box-file/" + path + "?id=" + encodeURIComponent(node), {cache: "no-store"});
      if (!response.ok) throw Error("A fájl nem tölthető be (" + response.status + ").");
      const raw = await response.text();
      // A szövegmező a sorvégeket egységesíti (CRLF → LF); mentéskor az eredeti sorvég áll vissza.
      crlf = /\r\n/.test(raw);
      area.value = raw;
      saved = area.value;
      enable(true);
      show("Betöltve · " + lines(saved).toLocaleString("hu-HU") + " sor");
      refresh();
    }

    // Előnézet: a legutóbbi szöveg GitHub-nézete; a görgetés helye marad.
    async function render() {
      rendering?.abort();
      const controller = rendering = new AbortController();
      try {
        const response = await fetch("/api/text/page", {method: "POST", signal: controller.signal,
          headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({text: area.value})});
        if (!response.ok) throw Error("Az előnézet nem frissült (" + response.status + ").");
        const {html, toc: headings} = await response.json();
        if (controller.signal.aborted) return;
        const top = preview.scrollTop;
        preview.innerHTML = html;
        toc.innerHTML = headings.map(h => '<li class="md-toc-' + h.level + '"><a href="#' + h.id + '">' + h.title + "</a></li>").join("");
        preview.scrollTop = top;
      } catch (error) { if (!controller.signal.aborted) show(error.message, true); }
    }

    async function store() {
      clearTimeout(timer);
      if (saving || blocked || !dirty()) return;
      saving = true;
      refresh();
      const text = area.value;
      show("Mentés…");
      try {
        const response = boxText
          ? await fetch("/api/box-text/" + path, {method: "PUT", headers: {"X-CSRF-Token": csrf, "Content-Type": "application/json"},
            body: JSON.stringify({id: node, text, base: saved})})
          : await fetch("/api/text-file/" + path + "?id=" + encodeURIComponent(node) + "&rev=" + rev, {method: "PUT",
            headers: {"X-CSRF-Token": csrf, "Content-Type": "text/plain; charset=utf-8"}, body: crlf ? text.replace(/\n/g, "\r\n") : text});
        if (response.status === 409) {
          blocked = true;
          show((boxText ? "A doboz szövegét" : "A fájlt") + " közben más is módosította. A mentéshez töltsd újra az oldalt (a mostani szöveged előtte másold ki).", true);
          return;
        }
        if (!response.ok) {
          const detail = await response.json().catch(() => ({}));
          throw Error(detail.reason || "A mentés sikertelen (" + response.status + ").");
        }
        if (!boxText) rev = (await response.json()).rev;
        saved = text;
        show("Mentve · " + lines(text).toLocaleString("hu-HU") + " sor · " + new Date().toLocaleTimeString("hu-HU"));
      } catch (error) {
        show(error.message + " Újrapróbálás a következő módosításkor vagy a Mentés gombbal.", true);
      } finally {
        saving = false;
        refresh();
        if (!blocked && dirty() && !status.classList.contains("error")) timer = setTimeout(store, 2500);
      }
    }

    let previewTimer = null;
    area.addEventListener("input", () => {
      refresh();
      clearTimeout(previewTimer);
      previewTimer = setTimeout(render, 300);
      if (blocked) return;
      show("Módosítva");
      clearTimeout(timer);
      timer = setTimeout(store, 2500);
    });
    save.addEventListener("click", store);
    document.addEventListener("keydown", event => {
      if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === "s") { event.preventDefault(); store(); }
    });
    // Tabulátor: behúzás (több soros kijelölésnél minden sor), Shift + Tab: visszahúzás.
    area.addEventListener("keydown", event => {
      if (event.key !== "Tab" || event.ctrlKey || event.metaKey || event.altKey) return;
      event.preventDefault();
      const change = indentLines(area.value, area.selectionStart, area.selectionEnd, event.shiftKey, "\t");
      if (!change) return;
      area.replaceRange(change.from, change.to, change.insert);
      area.setSelectionRange(change.selection[0], change.selection[1]);
    });

    // Összehangolt görgetés: a forrás felső sora előtti utolsó címsor az előnézetben ugyanott áll (a két címsor közti
    // részen arányosan). Amelyik oldalt a felhasználó görgeti, az vezet; a másik követi.
    for (const type of ["pointerdown", "wheel", "keydown"]) area.addEventListener(type, () => { leader = "source"; }, {passive: true});
    for (const type of ["pointerdown", "wheel"]) preview.addEventListener(type, () => { leader = "preview"; }, {passive: true});
    area.addEventListener("scroll", () => { if (leader === "source") follow(); });
    function follow() {
      const marks = headingLines(area.value), headings = [...preview.querySelectorAll("h1, h2, h3, h4, h5, h6")];
      const line = area.scrollTop / lineHeight();
      const max = area.scrollHeight - area.clientHeight;
      if (max > 0 && area.scrollTop >= max - 2) { preview.scrollTop = preview.scrollHeight; return; }
      let index = -1;
      while (index + 1 < marks.length && marks[index + 1] <= line) index++;
      const from = index < 0 ? 0 : marks[index], to = marks[index + 1] ?? lines(area.value);
      const top = el => el.offsetTop;
      const start = index < 0 ? 0 : top(headings[index] ?? preview), end = headings[index + 1] ? top(headings[index + 1]) : preview.scrollHeight;
      preview.scrollTop = start + (end - start) * Math.min(1, (line - from) / Math.max(1, to - from));
    }

    onNewBuild(async function reloadWhenSaved() {
      if (dirty()) {
        try { await store(); } catch {}
        if (dirty()) { setTimeout(reloadWhenSaved, 1000); return; }
      }
      location.reload();
    });
    watchPageUpdates(async () => {});
    addEventListener("beforeunload", event => { if (dirty()) { event.preventDefault(); event.returnValue = ""; } });
    load().catch(error => show(error.message, true));
  }

  // A forrás sormagassága (a görgetéshez): a számolt stílusból, híján 1,45 em.
  function lineHeight() {
    const style = getComputedStyle(area);
    return parseFloat(style.lineHeight) || parseFloat(style.fontSize) * 1.45 || 18;
  }
}

// A forrás címsorainak sorai (0-tól), a kerítéses kódblokkon kívül: `#` kezdetű sor, illetve aláhúzott (`===`, `---`) cím.
function headingLines(text) {
  const rows = text.split("\n"), result = [];
  let fence = null;
  rows.forEach((row, index) => {
    const marker = /^ {0,3}(`{3,}|~{3,})/.exec(row);
    if (marker) { if (!fence) fence = marker[1][0]; else if (marker[1][0] === fence) fence = null; return; }
    if (fence) return;
    if (/^ {0,3}#{1,6}(\s|$)/.test(row)) result.push(index);
    else if (/^ {0,3}(=+|-+)\s*$/.test(row) && index > 0 && rows[index - 1].trim() && !/^ {0,3}([#>]|[-*+] |\d+[.)] )/.test(rows[index - 1])) result.push(index - 1);
  });
  return result;
}
