import {avatarSymbol} from "./presence.js";
import {playPingSound} from "./ping.js?v=4";

// A projekt csevegése (csak bejelentkezve; a projekt minden lapján ugyanaz). Az előzmények a szerverről jönnek
// (`/api/chat/<projekt>`), az új és törölt üzenetek a WebSocketen (`{chat: …}`). `path`: a lap címe, ennek első szegmense
// a projekt. Eszköztár gomb olvasatlan-számlálóval; a panel a vászon jobb alsó részén.
// Enter: küldés, Shift+Enter: új sor. Aki megemlít (@név), annál az üzenet kiemelt, és hangjelzés szól.
// Logba küldés (docs/THINKTRACK.md, „Csevegésből”): meglévő üzenetek kijelölése (fejléc „Logba” gombja vagy az üzenet
// „→ Log” művelete), majd egy kis ablakban új ticket (típus, szerkeszthető cím) vagy hozzászólás egy meglévő tickethez.
// A szövegbe az eredeti szerzők és időpontok kerülnek, idézetként.
// `account`: a bejelentkezett fiók neve – az olvasottság fiókonként tárolódik (közös böngészőprofilban az egyik fiók
// olvasása ne tüntesse el a másik olvasatlan jelzéseit).
export function sharedChat({path, csrf, me, account = "", admin = () => false}) {
  // A szerver újraindulása után új CSRF-token jár (setToken), újratöltés nélkül.
  let token = csrf;
  let button, badge, panel, list, input, area, listeners;
  let messages = [], loaded = false, stale = true, open = false, unread = 0;
  const key = path.split("/")[0], project = decodeURIComponent(key);
  const kinds = {note: "Megjegyzés", bug: "Hiba", warning: "Figyelmeztetés", idea: "Ötlet", question: "Kérdés", task: "Feladat"};
  // Logba küldés: kijelölő mód, a kijelölt üzenetek és a kis ablak állapota (null = még a kijelölésnél tart).
  let selecting = false, logState = null, logBar = null, form = null;
  const selected = new Set();
  const readKey = "thinknodes:chat-read:" + (account ? account + ":" : "") + key;
  const lastRead = () => { try { return localStorage.getItem(readKey) ?? ""; } catch { return ""; } };
  // Az olvasottság a szervernek is megy (a Fiókom oldal olvasatlan említéseihez), üzenetenként egyszer.
  let reported = "";
  const markRead = () => {
    const last = messages.at(-1);
    if (last) try { localStorage.setItem(readKey, last.time); } catch {}
    if (last && last.time > reported) {
      reported = last.time;
      fetch("/api/chat-read/" + key, {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": token},
        body: JSON.stringify({time: last.time})}).catch(() => { reported = ""; });
    }
    unread = 0;
    showBadge();
  };
  const mentions = message => {
    const name = me();
    return !!name && message.author !== name && message.text.toLocaleLowerCase("hu").includes("@" + name.toLocaleLowerCase("hu"));
  };
  function showBadge() {
    if (!badge) return;
    badge.textContent = unread > 99 ? "99+" : String(unread);
    badge.hidden = unread === 0;
    button?.setAttribute("aria-label", "Csevegés" + (unread ? ", " + unread + " olvasatlan" : ""));
  }
  function time(value) {
    const date = new Date(value), now = new Date();
    const clock = date.toLocaleTimeString("hu-HU", {hour: "2-digit", minute: "2-digit"});
    return date.toDateString() === now.toDateString() ? clock : date.toLocaleDateString("hu-HU", {month: "short", day: "numeric"}) + " " + clock;
  }
  function row(message) {
    const item = document.createElement("li");
    item.className = "chat-message";
    item.dataset.id = message.id;
    if (selecting) {
      item.classList.add("is-selectable");
      item.setAttribute("aria-selected", String(selected.has(message.id)));
      item.addEventListener("click", () => {
        if (logState) return;
        if (selected.has(message.id)) selected.delete(message.id); else selected.add(message.id);
        renderLogBar();
        render();
      });
    }
    if (message.author === me()) item.dataset.own = "";
    if (mentions(message)) item.dataset.mention = "";
    const head = document.createElement("div");
    head.className = "chat-head";
    head.append(avatarSymbol(message.avatar || 1, message.color));
    const name = document.createElement("strong");
    name.textContent = message.author;
    if (message.color) name.style.color = message.color;
    const when = document.createElement("time");
    when.dateTime = message.time;
    when.textContent = time(message.time);
    head.append(name, when);
    if (!selecting) {
      const toLog = document.createElement("button");
      toLog.type = "button";
      toLog.className = "chat-to-log";
      toLog.title = "Üzenet a Logba (több is kijelölhető)";
      toLog.setAttribute("aria-label", toLog.title);
      toLog.textContent = "→ Log";
      toLog.addEventListener("click", () => startSelect(message.id));
      head.append(toLog);
    }
    if (!selecting && (message.author === me() || admin())) {
      const remove = document.createElement("button");
      remove.type = "button";
      remove.className = "chat-delete";
      remove.title = "Üzenet törlése";
      remove.setAttribute("aria-label", remove.title);
      remove.textContent = "×";
      remove.addEventListener("click", () => send({delete: message.id}).catch(error => alert(error.message)));
      head.append(remove);
    }
    const text = document.createElement("div");
    text.className = "chat-text";
    text.textContent = message.text;
    item.append(head, text);
    return item;
  }
  function render() {
    if (!list) return;
    const atBottom = list.scrollHeight - list.scrollTop - list.clientHeight < 40;
    list.replaceChildren(...messages.map(row));
    if (!messages.length) {
      const empty = document.createElement("li");
      empty.className = "chat-empty";
      empty.textContent = "Még nincs üzenet a projektben.";
      list.append(empty);
    }
    if (atBottom || open) list.scrollTop = list.scrollHeight;
  }
  async function load() {
    const response = await fetch("/api/chat/" + key, {headers: {Accept: "application/json"}});
    if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason || "A csevegés nem érhető el.");
    messages = await response.json();
    loaded = true;
    stale = false;
    const seen = lastRead();
    unread = open ? 0 : messages.filter(m => m.time > seen && m.author !== me()).length;
    if (open) markRead();
    showBadge();
    render();
  }
  async function send(body) {
    const response = await fetch("/api/chat/" + key, {method: "POST",
      headers: {"Content-Type": "application/json", "X-CSRF-Token": token}, body: JSON.stringify(body)});
    if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason || "Az üzenet nem ment el.");
    return response.json();
  }
  // WebSocket-üzenet: új vagy törölt üzenet; `null` = a kapcsolat megszakadt (újracsatlakozáskor újratölt).
  function receive(message) {
    if (!message) { stale = true; return; }
    if (message.deleted) {
      messages = messages.filter(m => m.id !== message.id);
      render();
      return;
    }
    if (messages.some(m => m.id === message.id)) return;
    messages = [...messages, message];
    if (open) markRead();
    else if (message.author !== me()) { unread++; showBadge(); }
    if (mentions(message)) playPingSound();
    render();
  }
  // MARK: Logba küldés
  const element = (tag, props = {}, children = []) => {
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
  };
  const fullTime = value => new Date(value).toLocaleString("hu-HU", {year: "numeric", month: "short", day: "numeric", hour: "2-digit", minute: "2-digit"});
  const picked = () => messages.filter(message => selected.has(message.id));
  function startSelect(id) {
    selecting = true;
    logState = null;
    if (id) selected.add(id);
    renderLogBar();
    render();
  }
  function stopSelect() {
    selecting = false;
    logState = null;
    selected.clear();
    renderLogBar();
    render();
    input?.focus();
  }
  async function track(body) {
    const response = await fetch("/api/track/" + encodeURIComponent(project), body ? {method: "POST",
      headers: {"Content-Type": "application/json", "X-CSRF-Token": token}, body: JSON.stringify(body)} : {cache: "no-store"});
    if (!response.ok) throw Error((await response.json().catch(() => ({}))).reason || "A Log nem érhető el (" + response.status + ").");
    return response.json();
  }
  async function openDialog() {
    const first = picked()[0];
    const line = (first?.text.split(/\r?\n/).find(row => row.trim()) ?? "").trim().slice(0, 128);
    logState = {mode: "new", kind: "note", title: line, ticket: "", tickets: null, error: "", busy: false, done: null};
    renderLogBar();
    try {
      const listing = await track();
      if (!listing.snapshot.writable) throw Error("A Logba csak a projekt szerkesztői írhatnak.");
      logState.tickets = listing.snapshot.tickets.filter(ticket => !ticket.trashed).sort((a, b) => b.number - a.number);
    } catch (error) { if (logState) logState.error = error.message; }
    renderLogBar();
  }
  function quote() {
    return picked().map(message => "**" + message.author + "** · " + fullTime(message.time) + "\n"
      + message.text.split("\n").map(row => "> " + row).join("\n")).join("\n\n");
  }
  async function sendToLog() {
    if (!logState || logState.busy) return;
    if (logState.mode === "new" && !logState.title.trim()) { logState.error = "Adj címet a ticketnek."; renderLogBar(); return; }
    if (logState.mode === "comment" && !logState.ticket) { logState.error = "Válaszd ki a ticketet."; renderLogBar(); return; }
    logState.busy = true;
    logState.error = "";
    renderLogBar();
    try {
      const result = await track(logState.mode === "new"
        ? {action: "create", kind: logState.kind, title: logState.title.trim(), text: quote()}
        : {action: "comment", id: logState.ticket, comment: quote()});
      logState.done = result.ticket?.number ?? null;
    } catch (error) { logState.error = error.message; }
    if (logState) logState.busy = false;
    renderLogBar();
  }
  function renderLogBar() {
    if (!logBar) return;
    logBar.hidden = !selecting;
    if (form) form.hidden = selecting;
    if (!selecting) { logBar.replaceChildren(); return; }
    const count = selected.size;
    if (!logState) {
      logBar.replaceChildren(
        element("span", {class: "chat-log-hint", text: count ? count + " üzenet kijelölve" : "Jelöld ki az üzeneteket"}),
        element("button", {type: "button", class: "button", text: "Mégse", onclick: stopSelect}),
        element("button", {type: "button", class: "button primary", text: "Tovább", disabled: !count, onclick: openDialog}));
      return;
    }
    if (logState.done != null) {
      logBar.replaceChildren(
        element("span", {class: "chat-log-hint"}, ["A Logba került: ",
          element("a", {href: "/" + encodeURIComponent(project) + "/log#" + logState.done, target: "_blank", rel: "noopener", text: "#" + logState.done})]),
        element("button", {type: "button", class: "button primary", text: "Kész", onclick: stopSelect}));
      return;
    }
    const radio = (mode, label) => {
      const box = element("input", {type: "radio", name: "chat-log-mode", value: mode});
      box.checked = logState.mode === mode;
      box.addEventListener("change", () => { logState.mode = mode; logState.error = ""; renderLogBar(); });
      return element("label", {class: "chat-log-choice"}, [box, " " + label]);
    };
    let fields;
    if (logState.mode === "new") {
      const kind = element("select", {"aria-label": "Típus"}, Object.entries(kinds).map(([value, text]) => {
        const option = element("option", {value, text});
        option.selected = logState.kind === value;
        return option;
      }));
      kind.addEventListener("change", () => { logState.kind = kind.value; });
      const title = element("input", {maxlength: "128", placeholder: "Cím", "aria-label": "Cím", value: logState.title});
      title.addEventListener("input", () => { logState.title = title.value; });
      title.addEventListener("keydown", event => { event.stopPropagation(); if (event.key === "Enter") { event.preventDefault(); sendToLog(); } });
      fields = element("div", {class: "chat-log-fields"}, [kind, title]);
    } else {
      const ticket = element("select", {"aria-label": "Ticket"}, [element("option", {value: "", text: logState.tickets ? "Válassz ticketet…" : "Betöltés…"}),
        ...(logState.tickets ?? []).map(item => {
          const option = element("option", {value: item.id, text: "#" + item.number + " " + item.title});
          option.selected = logState.ticket === item.id;
          return option;
        })]);
      ticket.addEventListener("change", () => { logState.ticket = ticket.value; });
      fields = element("div", {class: "chat-log-fields"}, [ticket]);
    }
    logBar.replaceChildren(element("div", {class: "chat-log-dialog", role: "group", "aria-label": "Logba küldés"}, [
      element("strong", {text: count + " üzenet a Logba"}),
      element("div", {class: "chat-log-modes"}, [radio("new", "Új ticket"), radio("comment", "Hozzászólás")]),
      fields,
      logState.error ? element("p", {class: "chat-log-error", role: "alert", text: logState.error}) : null,
      element("div", {class: "chat-log-actions"}, [
        element("button", {type: "button", class: "button", text: "Vissza", onclick: () => { logState = null; renderLogBar(); render(); }}),
        element("button", {type: "button", class: "button primary", text: logState.busy ? "Küldés…" : "Küldés",
          disabled: logState.busy || !logState.tickets, onclick: sendToLog}),
      ]),
    ]));
  }

  function toggle(force, mention) {
    open = force ?? !open;
    panel.hidden = !open;
    button?.setAttribute("aria-pressed", String(open));
    if (open) {
      if (stale || !loaded) load().catch(error => { messages = []; render(); input.placeholder = error.message; });
      else { markRead(); render(); }
      if (mention) {
        const prefix = input.value && !input.value.endsWith(" ") ? " " : "";
        if (!input.value.includes("@" + mention)) input.value += prefix + "@" + mention + " ";
      }
      input.focus();
      input.setSelectionRange(input.value.length, input.value.length);
    }
  }
  async function submit() {
    const text = input.value.trim();
    if (!text) return;
    input.disabled = true;
    try {
      receive(await send({text}));
      input.value = "";
    } catch (error) { alert(error.message); }
    finally { input.disabled = false; input.focus(); }
  }
  // `area`: a panel ide kerül (a vászon tárolója); `controls`: az eszköztár (a gomb ide).
  function bind(host, controls, before = null) {
    listeners?.abort();
    listeners = new AbortController();
    const options = {signal: listeners.signal};
    area = host;
    button = document.createElement("button");
    button.type = "button";
    button.className = "button chat-tool";
    button.title = "Csevegés (a projekt)";
    button.setAttribute("aria-pressed", "false");
    button.innerHTML = '<svg class="ui-icon" aria-hidden="true" viewBox="0 0 24 24"><use href="/icons.svg#comment"/></svg>';
    badge = document.createElement("span");
    badge.className = "chat-badge";
    badge.hidden = true;
    button.append(badge);
    controls?.insertBefore(button, before);
    button.addEventListener("click", () => toggle(), options);
    panel?.remove();
    panel = document.createElement("section");
    panel.className = "chat-panel panel";
    panel.hidden = !open;
    panel.setAttribute("aria-label", "Csevegés");
    const head = document.createElement("header");
    const title = document.createElement("strong");
    title.textContent = "Csevegés";
    const logButton = document.createElement("button");
    logButton.type = "button";
    logButton.className = "chat-log-start";
    logButton.title = "Üzenetek a Logba (kijelölés)";
    logButton.textContent = "Logba";
    logButton.addEventListener("click", () => (selecting ? stopSelect() : startSelect()), options);
    const close = document.createElement("button");
    close.type = "button";
    close.className = "chat-close";
    close.title = "Bezárás";
    close.setAttribute("aria-label", "Bezárás");
    close.textContent = "×";
    close.addEventListener("click", () => toggle(false), options);
    head.append(title, logButton, close);
    list = document.createElement("ol");
    list.className = "chat-list";
    form = document.createElement("form");
    form.className = "chat-form";
    logBar = document.createElement("div");
    logBar.className = "chat-log-bar";
    logBar.hidden = true;
    input = document.createElement("textarea");
    input.rows = 2;
    input.maxLength = 2000;
    input.placeholder = "Üzenet… (Enter: küldés, Shift+Enter: új sor)";
    input.setAttribute("aria-label", "Üzenet");
    const sendButton = document.createElement("button");
    sendButton.type = "submit";
    sendButton.className = "button";
    sendButton.textContent = "Küldés";
    form.append(input, sendButton);
    form.addEventListener("submit", event => { event.preventDefault(); submit(); }, options);
    input.addEventListener("keydown", event => {
      event.stopPropagation();
      if (event.key === "Enter" && !event.shiftKey && !event.isComposing) { event.preventDefault(); submit(); }
      if (event.key === "Escape") toggle(false);
    }, options);
    for (const type of ["pointerdown", "wheel", "dblclick", "click", "contextmenu"]) panel.addEventListener(type, event => event.stopPropagation(), options);
    panel.append(head, list, logBar, form);
    renderLogBar();
    area.append(panel);
    render();
    if (!loaded) load().catch(() => {});
  }
  return {bind, receive, open: mention => toggle(true, mention), setToken: value => { token = value; },
    stop() { listeners?.abort(); panel?.remove(); button?.remove(); }};
}
