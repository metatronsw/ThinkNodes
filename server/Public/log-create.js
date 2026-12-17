// Új Log-bejegyzés a szerkesztőből (Tulajdonságok panel, „Log létrehozása”): típus, cím, szöveg; a végére az objektum
// hivatkozása kerül (`@/lap#doboz`), így a bejegyzésből a doboz megnyitható. Az ablak a vásznon marad, a Logot nem nyitja meg.
import {element, logKinds} from "./chat-log.js?v=1";

// `project`: a projekt (dekódolva); `reference`: az objektum hivatkozása; `token()`: az aktuális CSRF-token.
// Eredmény: {number, title}, Mégse esetén null.
export function createLogDialog({project, reference, token}) {
  return new Promise(resolve => {
    let made = null, busy = false;
    const kind = element("select", {"aria-label": "Típus"}, Object.entries(logKinds).map(([value, text]) => element("option", {value, text})));
    const title = element("input", {type: "text", maxlength: "128", placeholder: "Cím", "aria-label": "Cím", autocomplete: "off"});
    const text = element("textarea", {rows: "5", maxlength: "20000", placeholder: "Leírás (nem kötelező)", "aria-label": "Leírás"});
    const status = element("p", {class: "name-dialog-status muted", role: "status"});
    const cancel = element("button", {type: "button", class: "button", text: "Mégse"});
    const ok = element("button", {type: "submit", class: "button primary", text: "Létrehozás", disabled: true});
    const form = element("form", {method: "dialog", class: "log-create"}, [element("h3", {text: "Log létrehozása"}),
      element("div", {class: "log-create-head"}, [kind, title]), text, status,
      element("div", {class: "name-dialog-actions"}, [cancel, ok])]);
    const dialog = element("dialog", {class: "name-dialog panel", "aria-label": "Log létrehozása"}, [form]);
    const say = (message, error = false) => { status.textContent = message; status.classList.toggle("is-error", error); };
    const refresh = () => { ok.disabled = busy || !title.value.trim(); cancel.disabled = busy; };
    say("Hivatkozás: " + reference);
    title.addEventListener("input", refresh);
    cancel.addEventListener("click", () => dialog.close());
    // Küldés közben az Esc sem zárja be: a kész bejegyzés visszajelzése elmaradna.
    dialog.addEventListener("cancel", event => { if (busy) event.preventDefault(); });
    form.addEventListener("submit", async event => {
      event.preventDefault();
      if (ok.disabled) return;
      busy = true;
      refresh();
      try {
        const response = await fetch("/api/track/" + encodeURIComponent(project), {method: "POST",
          headers: {"Content-Type": "application/json", "X-CSRF-Token": token()},
          body: JSON.stringify({action: "create", kind: kind.value, title: title.value.trim(), text: [text.value.trim(), reference].filter(Boolean).join("\n\n")})});
        const body = await response.json().catch(() => ({}));
        if (!response.ok) throw Error(body.reason || "A bejegyzés létrehozása sikertelen (" + response.status + ").");
        made = {number: body.ticket?.number, title: title.value.trim()};
        dialog.close();
      } catch (error) { busy = false; refresh(); say(error.message, true); }
    });
    dialog.addEventListener("close", () => { dialog.remove(); resolve(made); }, {once: true});
    document.body.append(dialog);
    dialog.showModal();
    title.focus();
  });
}
