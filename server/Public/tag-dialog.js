// A doboz címkéinek párbeszédablaka (a böngésző `prompt()` ablaka helyett): a címkék chipként, egy mező az újhoz,
// alatta a projektben / lapon már használt címkék javaslatként (kattintásra hozzáadódik). Szabály mint a szerveren
// (Model.swift Idea.tags): betűvel kezdődik, betű, szám, `_`, `-`; legfeljebb 64 karakter, dobozonként legfeljebb 32;
// kisbetűsen, `#` nélkül tárolódik. Eredmény: a címkék tömbje, vagy null (Mégse).
//   askTags({tags: ["hiba"], known: ["ui", "hiba"]})
const valid = tag => /^\p{L}[\p{L}\p{N}_-]{0,63}$/u.test(tag);
const normalize = raw => raw.trim().replace(/^#+/, "").toLowerCase();

export function askTags({tags = [], known = [], heading = "A doboz címkéi"} = {}) {
  return new Promise(resolve => {
    let chosen = [...new Set(tags.map(normalize).filter(valid))].slice(0, 32), result = null;
    const dialog = document.createElement("dialog");
    dialog.className = "name-dialog tag-dialog panel";
    const form = document.createElement("form");
    form.method = "dialog";
    const title = document.createElement("h3");
    title.textContent = heading;
    const chips = document.createElement("div");
    chips.className = "tag-dialog-chips";
    const field = document.createElement("label");
    field.className = "name-dialog-field";
    const caption = document.createElement("span");
    caption.textContent = "Új címke (Enter vagy szóköz: hozzáadás)";
    const input = document.createElement("input");
    input.type = "text";
    input.maxLength = 65;
    input.autocomplete = "off";
    input.placeholder = "#címke";
    field.append(caption, input);
    const status = document.createElement("p");
    status.className = "name-dialog-status muted";
    status.setAttribute("role", "status");
    const suggestions = document.createElement("div");
    suggestions.className = "tag-dialog-suggestions";
    const actions = document.createElement("div");
    actions.className = "name-dialog-actions";
    const cancel = document.createElement("button");
    cancel.type = "button";
    cancel.className = "button";
    cancel.textContent = "Mégse";
    const ok = document.createElement("button");
    ok.type = "submit";
    ok.className = "button primary";
    ok.textContent = "OK";
    actions.append(cancel, ok);
    form.append(title, chips, field, status, suggestions, actions);
    dialog.append(form);
    document.body.append(dialog);

    const show = (text, error = false) => { status.textContent = text; status.classList.toggle("is-error", error); };
    const chip = (tag, onClick, label) => {
      const button = document.createElement("button");
      button.type = "button";
      button.className = "tag-chip";
      button.textContent = "#" + tag;
      button.title = label;
      button.setAttribute("aria-label", label);
      button.addEventListener("click", onClick);
      return button;
    };
    function render() {
      chips.replaceChildren(...chosen.map(tag => {
        const button = chip(tag, () => { chosen = chosen.filter(item => item !== tag); render(); input.focus(); }, "#" + tag + " eltávolítása");
        button.append(Object.assign(document.createElement("span"), {className: "tag-chip-remove", textContent: "×", ariaHidden: "true"}));
        return button;
      }));
      if (!chosen.length) chips.append(Object.assign(document.createElement("span"), {className: "muted", textContent: "Nincs címke."}));
      const typed = normalize(input.value);
      const offered = known.map(normalize).filter(tag => valid(tag) && !chosen.includes(tag) && (!typed || tag.startsWith(typed)));
      suggestions.replaceChildren(...[...new Set(offered)].slice(0, 24).map(tag => chip(tag, () => add(tag), "#" + tag + " hozzáadása")));
    }
    function add(raw) {
      const tag = normalize(raw);
      if (!tag) return true;
      if (!valid(tag)) { show("Érvénytelen címke: betűvel kezdődik, utána betű, szám, _ vagy -, legfeljebb 64 karakter.", true); return false; }
      if (chosen.length >= 32 && !chosen.includes(tag)) { show("Egy dobozon legfeljebb 32 címke lehet.", true); return false; }
      if (!chosen.includes(tag)) chosen.push(tag);
      input.value = "";
      show("");
      render();
      input.focus();
      return true;
    }
    input.addEventListener("input", () => {
      // Beillesztett vagy szóközzel lezárt címkék: mind hozzáadódik, a lezáratlan maradék a mezőben marad.
      const parts = input.value.split(/[\s,]+/);
      if (parts.length > 1) { const rest = parts.pop(); for (const part of parts) if (!add(part)) return; input.value = rest; }
      show("");
      render();
    });
    input.addEventListener("keydown", event => {
      if (event.key === "Enter" && !event.isComposing && input.value.trim()) { event.preventDefault(); add(input.value); }
      else if (event.key === "Backspace" && !input.value && chosen.length) { chosen.pop(); render(); }
    });
    cancel.addEventListener("click", () => dialog.close());
    form.addEventListener("submit", event => {
      // A mezőben maradt, még nem hozzáadott címke is számít; érvénytelennél az ablak nyitva marad.
      if (input.value.trim() && !add(input.value)) { event.preventDefault(); return; }
      result = chosen;
    });
    dialog.addEventListener("close", () => { dialog.remove(); resolve(result); }, {once: true});
    render();
    dialog.showModal();
    input.focus();
  });
}
