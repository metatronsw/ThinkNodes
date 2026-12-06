// Csevegés-üzenetek a Logba („Csevegésből”): a kijelölt üzenetekből új ticket (típus, szerkeszthető cím) vagy hozzászólás
// egy meglévő tickethez. A szövegbe az eredeti szerzők és időpontok kerülnek, idézetként. A szerkesztő csevegője
// (chat.js) és a Chat oldal (sitemap.js) közös ablaka.
// `messages`: a kijelölt üzenetek ({author, time, text}); `token()`: az aktuális CSRF-token; `changed()`: újrarajzolás
// kérése (a hívó a `render()` eredményét teszi a helyére); `back()`: vissza a kijelöléshez; `finish()`: kész / bezárás.

export const logKinds = {note: "Megjegyzés", bug: "Hiba", warning: "Figyelmeztetés", idea: "Ötlet", question: "Kérdés", task: "Feladat"};

export function element(tag, props = {}, children = []) {
  const el = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (key === "class") el.className = value;
    else if (key.startsWith("on")) el.addEventListener(key.slice(2), value);
    else if (key === "text") el.textContent = value;
    else if (key === "value") el.value = value;
    else if (value === true) el.setAttribute(key, "");
    else if (value !== false && value != null) el.setAttribute(key, value);
  }
  el.append(...children.filter(Boolean));
  return el;
}

const fullTime = value => new Date(value).toLocaleString("hu-HU", {year: "numeric", month: "short", day: "numeric", hour: "2-digit", minute: "2-digit"});

export function chatQuote(messages) {
  return messages.map(message => "**" + message.author + "** · " + fullTime(message.time) + "\n"
    + message.text.split("\n").map(row => "> " + row).join("\n")).join("\n\n");
}

export function chatLogDialog({project, messages, token, changed, back, finish}) {
  const line = (messages[0]?.text.split(/\r?\n/).find(row => row.trim()) ?? "").trim().slice(0, 128);
  const state = {mode: "new", kind: "note", title: line, ticket: "", tickets: null, error: "", busy: false, done: null};
  let closed = false;
  async function track(body) {
    const response = await fetch("/api/track/" + encodeURIComponent(project), body ? {method: "POST",
      headers: {"Content-Type": "application/json", "X-CSRF-Token": token()}, body: JSON.stringify(body)} : {cache: "no-store"});
    if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason || "A Log nem érhető el (" + response.status + ").");
    return response.json();
  }
  (async () => {
    try {
      const listing = await track();
      if (!listing.snapshot.writable) throw Error("A Logba csak a projekt szerkesztői írhatnak.");
      state.tickets = listing.snapshot.tickets.filter(ticket => !ticket.trashed).sort((a, b) => b.number - a.number);
    } catch (error) { state.error = error.message; }
    if (!closed) changed();
  })();
  async function send() {
    if (state.busy) return;
    if (state.mode === "new" && !state.title.trim()) { state.error = "Adj címet a ticketnek."; changed(); return; }
    if (state.mode === "comment" && !state.ticket) { state.error = "Válaszd ki a ticketet."; changed(); return; }
    state.busy = true;
    state.error = "";
    changed();
    try {
      const result = await track(state.mode === "new"
        ? {action: "create", kind: state.kind, title: state.title.trim(), text: chatQuote(messages)}
        : {action: "comment", id: state.ticket, comment: chatQuote(messages)});
      state.done = result.ticket?.number ?? null;
    } catch (error) { state.error = error.message; }
    state.busy = false;
    if (!closed) changed();
  }
  function render() {
    if (state.done != null) {
      return element("div", {class: "chat-log-done"}, [
        element("span", {class: "chat-log-hint"}, ["A Logba került: ",
          element("a", {href: "/" + encodeURIComponent(project) + "/?log#" + state.done, target: "_blank", rel: "noopener", text: "#" + state.done})]),
        element("button", {type: "button", class: "button primary", text: "Kész", onclick: finish})]);
    }
    const radio = (mode, label) => {
      const box = element("input", {type: "radio", name: "chat-log-mode", value: mode});
      box.checked = state.mode === mode;
      box.addEventListener("change", () => { state.mode = mode; state.error = ""; changed(); });
      return element("label", {class: "chat-log-choice"}, [box, " " + label]);
    };
    let fields;
    if (state.mode === "new") {
      const kind = element("select", {"aria-label": "Típus"}, Object.entries(logKinds).map(([value, text]) => {
        const option = element("option", {value, text});
        option.selected = state.kind === value;
        return option;
      }));
      kind.addEventListener("change", () => { state.kind = kind.value; });
      const title = element("input", {maxlength: "128", placeholder: "Cím", "aria-label": "Cím", value: state.title});
      title.addEventListener("input", () => { state.title = title.value; });
      title.addEventListener("keydown", event => { event.stopPropagation(); if (event.key === "Enter") { event.preventDefault(); send(); } });
      fields = element("div", {class: "chat-log-fields"}, [kind, title]);
    } else {
      const ticket = element("select", {"aria-label": "Ticket"}, [element("option", {value: "", text: state.tickets ? "Válassz ticketet…" : "Betöltés…"}),
        ...(state.tickets ?? []).map(item => {
          const option = element("option", {value: item.id, text: "#" + item.number + " " + item.title});
          option.selected = state.ticket === item.id;
          return option;
        })]);
      ticket.addEventListener("change", () => { state.ticket = ticket.value; });
      fields = element("div", {class: "chat-log-fields"}, [ticket]);
    }
    return element("div", {class: "chat-log-dialog", role: "group", "aria-label": "Logba küldés"}, [
      element("strong", {text: messages.length + " üzenet a Logba"}),
      element("div", {class: "chat-log-modes"}, [radio("new", "Új ticket"), radio("comment", "Hozzászólás")]),
      fields,
      state.error ? element("p", {class: "chat-log-error", role: "alert", text: state.error}) : null,
      element("div", {class: "chat-log-actions"}, [
        element("button", {type: "button", class: "button", text: "Vissza", onclick: back}),
        element("button", {type: "button", class: "button primary", text: state.busy ? "Küldés…" : "Küldés",
          disabled: state.busy || !state.tickets, onclick: send}),
      ]),
    ]);
  }
  return {render, close() { closed = true; }};
}
