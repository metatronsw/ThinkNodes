// Névadó párbeszédablak új és átnevezett projekthez, mappához, munkalaphoz. A név bármi lehet (ékezettel, szóközzel):
// ez a megjelenített név; alatta gépelés közben látszik a fizikai (mappa- / fájl)név – az ASCII alakja –, és a szerver
// (/api/name-check) még a jóváhagyás előtt jelzi, ha foglalt. Átnevezésnél foglalt névvel az „OK” nem nyomható meg,
// létrehozásnál a név sorszámot kap (ezt is kiírja). Eredmény: a megadott név, vagy null (Mégse).
//   askName({heading, label, initial, kind: "project" | "folder" | "sheet", parent: "projekt/mappa" | "", current, confirm})
export function askName({heading, label = "Név", initial = "", kind, parent = "", current = null, confirm = "OK"}) {
  return new Promise(resolve => {
    const dialog = document.createElement("dialog");
    dialog.className = "name-dialog panel";
    const form = document.createElement("form");
    form.method = "dialog";
    const title = document.createElement("h3");
    title.textContent = heading;
    const field = document.createElement("label");
    field.className = "name-dialog-field";
    const caption = document.createElement("span");
    caption.textContent = label;
    const input = document.createElement("input");
    input.type = "text";
    input.maxLength = 120;
    input.value = initial;
    input.autocomplete = "off";
    field.append(caption, input);
    const status = document.createElement("p");
    status.className = "name-dialog-status muted";
    status.setAttribute("role", "status");
    const actions = document.createElement("div");
    actions.className = "name-dialog-actions";
    const cancel = document.createElement("button");
    cancel.type = "button";
    cancel.className = "button";
    cancel.textContent = "Mégse";
    const ok = document.createElement("button");
    ok.type = "submit";
    ok.className = "button primary";
    ok.textContent = confirm;
    ok.disabled = true;
    actions.append(cancel, ok);
    form.append(title, field, status, actions);
    dialog.append(form);
    document.body.append(dialog);

    const noun = kind === "sheet" ? "Fájlnév" : kind === "project" ? "Projektmappa" : "Mappanév";
    let timer = null, turn = 0, result = null;
    const show = (text, error = false) => { status.textContent = text; status.classList.toggle("is-error", error); };
    async function check() {
      const value = input.value.trim(), mine = ++turn;
      ok.disabled = true;
      if (!value) { show(""); return; }
      if (current !== null && value === initial) { show(""); ok.disabled = false; return; }
      // Az ellenőrzés idejére az előző eredmény marad (a felirat nem villog gépelés közben); az OK addig nem nyomható.
      try {
        const query = new URLSearchParams({kind, name: value, ...(current ? {current} : {})});
        const response = await fetch("/api/name-check" + (parent ? "/" + parent : "") + "?" + query, {cache: "no-store"});
        const answer = await response.json().catch(() => ({}));
        if (mine !== turn) return;
        if (!response.ok) { show(answer.reason || "A név nem ellenőrizhető.", true); return; }
        const physical = answer.name + (kind === "sheet" ? ".thnode" : "");
        if (!answer.available) { show(answer.reason || "Ez a név nem használható.", true); return; }
        show(noun + ": " + physical + (answer.reason ? " – " + answer.reason : ""));
        ok.disabled = false;
      } catch { if (mine === turn) show("A név nem ellenőrizhető (nincs kapcsolat).", true); }
    }
    input.addEventListener("input", () => { clearTimeout(timer); ok.disabled = true; timer = setTimeout(check, 200); });
    cancel.addEventListener("click", () => dialog.close());
    form.addEventListener("submit", event => {
      if (ok.disabled) { event.preventDefault(); return; }
      result = input.value.trim();
    });
    dialog.addEventListener("close", () => { dialog.remove(); resolve(result || null); }, {once: true});
    dialog.showModal();
    input.select();
    if (initial && current === null) check();
  });
}
