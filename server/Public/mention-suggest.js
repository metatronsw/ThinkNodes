// Javaslatlista a Log szövegmezőihez (Public/log.js; a forrásszerkesztő: source-editor.js): a kurzor előtti
// `@név`, `#címke` és `@/lap/allap` jelölés gépelésekor a kurzor alatt lista jelenik meg. ↑ / ↓: választás,
// Enter / Tab: beillesztés, Esc: bezárás; egérrel kattintva is. A jelölések szabálya a TrackText.swift-é.
//   attachSuggestions(editor, {people: () => ["anna", "csoport"], tags: () => ["hiba"], sheets: async folder => [{name, folder}]})
// `sheets(folder)`: a projekt egy mappájának (a projekt gyökeréhez mért, `/`-rel elválasztott út; gyökér: "") lapjai és
// almappái; a lista a `@/` után beírt útból választja a mappát.
const token = /(^|[\s(\[])(@\/[^\s#@]*|@[\p{L}\p{N}_.-]*|#[\p{L}\p{N}_-]*)$/u;
const limit = 8;

export function attachSuggestions(editor, {people = () => [], tags = () => [], sheets = async () => []} = {}) {
  let list = null, items = [], active = 0, range = null, turn = 0;
  const close = () => { list?.remove(); list = null; items = []; range = null; };
  function caretRect() {
    const selection = window.getSelection();
    if (!selection?.rangeCount) return editor.getBoundingClientRect();
    const rect = selection.getRangeAt(0).getBoundingClientRect();
    return rect.width || rect.height ? rect : editor.getBoundingClientRect();
  }
  function show(found) {
    items = found.slice(0, limit);
    if (!items.length) { close(); return; }
    active = Math.min(active, items.length - 1);
    if (!list) {
      list = document.createElement("ul");
      list.className = "mention-suggest";
      list.setAttribute("role", "listbox");
      // A lenyomás ne vegye el a fókuszt a szerkesztőtől (a kijelölés így megmarad).
      list.addEventListener("pointerdown", event => event.preventDefault());
      document.body.append(list);
    }
    list.replaceChildren(...items.map((item, index) => {
      const row = document.createElement("li");
      row.setAttribute("role", "option");
      row.setAttribute("aria-selected", String(index === active));
      row.className = index === active ? "is-active" : "";
      row.textContent = item.label;
      if (item.note) row.append(Object.assign(document.createElement("span"), {className: "muted", textContent: " " + item.note}));
      row.addEventListener("click", () => accept(index));
      return row;
    }));
    const rect = caretRect();
    list.style.left = Math.max(8, Math.min(rect.left, innerWidth - 260)) + "px";
    list.style.top = Math.min(rect.bottom + 6, innerHeight - 40) + "px";
  }
  function accept(index) {
    const item = items[index];
    if (!item || !range) return;
    const [start, end] = range;
    close();
    editor.focus();
    if (editor.replaceRange) editor.replaceRange(start, end, item.insert);
    else {
      editor.value = editor.value.slice(0, start) + item.insert + editor.value.slice(end);
      editor.setSelectionRange(start + item.insert.length);
      editor.dispatchEvent(new Event("input", {bubbles: true}));
    }
  }
  async function update() {
    const caret = editor.selectionStart, end = editor.selectionEnd;
    if (caret !== end) { close(); return; }
    const match = token.exec(editor.value.slice(0, caret));
    if (!match) { close(); return; }
    const typed = match[2], start = caret - typed.length, mine = ++turn;
    range = [start, caret];
    const lower = value => value.toLocaleLowerCase("hu");
    let found = [];
    if (typed.startsWith("@/")) {
      // Lapok: a beírt út utolsó `/` előtti része a mappa, a maradék a név eleje. Mappánál a `/` után folytatható.
      const path = typed.slice(2), cut = path.lastIndexOf("/"), folder = cut < 0 ? "" : path.slice(0, cut), prefix = lower(path.slice(cut + 1));
      let entries = [];
      try { entries = await sheets(folder); } catch {}
      if (mine !== turn) return;
      const base = "@/" + (folder ? folder + "/" : "");
      found = entries.filter(entry => lower(entry.name).startsWith(prefix)).map(entry => entry.folder
        ? {label: base + entry.name + "/", note: "mappa", insert: base + entry.name + "/"}
        : {label: base + entry.name, note: "lap", insert: base + entry.name + " "});
    } else if (typed.startsWith("@")) {
      const prefix = lower(typed.slice(1));
      found = [...new Set(people())].filter(name => lower(name).startsWith(prefix) && lower(name) !== prefix)
        .sort((a, b) => a.localeCompare(b, "hu")).map(name => ({label: "@" + name, insert: "@" + name + " "}));
    } else {
      const prefix = lower(typed.slice(1));
      // `#12` ticketszám is lehet: számmal kezdődőnél nincs javaslat.
      if (/^\d/.test(prefix)) { close(); return; }
      found = [...new Set(tags())].filter(tag => lower(tag).startsWith(prefix) && lower(tag) !== prefix)
        .sort((a, b) => a.localeCompare(b, "hu")).map(tag => ({label: "#" + tag, insert: "#" + tag + " "}));
    }
    active = 0;
    show(found);
  }
  editor.addEventListener("input", update);
  editor.addEventListener("keydown", event => {
    if (!list || event.isComposing) return;
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault();
      active = (active + (event.key === "ArrowDown" ? 1 : items.length - 1)) % items.length;
      show(items);
    } else if (event.key === "Enter" || event.key === "Tab") {
      // Ctrl/⌘+Enter a küldésé (log.js), az nem választ.
      if (event.ctrlKey || event.metaKey) { close(); return; }
      event.preventDefault();
      event.stopPropagation();
      accept(active);
    } else if (event.key === "Escape") {
      event.preventDefault();
      event.stopPropagation();
      close();
    }
  }, true);
  editor.addEventListener("blur", () => setTimeout(close, 120));
  return {close};
}
