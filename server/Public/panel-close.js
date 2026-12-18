// Felugró panelek bezáró gombja (DESIGN.md „Felugró panelek: bezárás”): minden panel bal felső sarkában X, a cím előtt.
// A gomb az ikonkészlet `close` jele (icons.svg), az Esc ugyanígy zár.

const svgNS = "http://www.w3.org/2000/svg";

// A gomb DOM-elemként (natív <dialog>, sima DOM-os panelek).
export function closeButton(onClose, {label = "Bezárás", title = "Bezárás (Esc)"} = {}) {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "panel-close";
  button.title = title;
  button.setAttribute("aria-label", label);
  const icon = document.createElementNS(svgNS, "svg");
  icon.setAttribute("class", "ui-icon");
  icon.setAttribute("aria-hidden", "true");
  icon.setAttribute("viewBox", "0 0 24 24");
  const use = document.createElementNS(svgNS, "use");
  use.setAttribute("href", "/icons.svg#close");
  icon.append(use);
  button.append(icon);
  button.addEventListener("click", event => { event.preventDefault(); onClose(); });
  return button;
}

// Natív <dialog> bezárása úgy, mint az Esc: előbb `cancel` esemény (foglalt ablak megtilthatja), aztán close().
export function requestClose(dialog) {
  if (dialog.dispatchEvent(new Event("cancel", {cancelable: true}))) dialog.close();
}

// A panel címéből (az első h2 / h3) fejléc lesz: X a bal felső sarokban, mellette a cím. Alapból a <dialog>-ot zárja.
export function closeHeader(panel, onClose = () => requestClose(panel)) {
  if (typeof panel.showModal === "function") closeOutside(panel, onClose);
  const title = panel.querySelector("h2, h3");
  const head = document.createElement("div");
  head.className = "panel-head";
  if (title) { title.replaceWith(head); head.append(closeButton(onClose), title); }
  else { panel.prepend(head); head.append(closeButton(onClose)); }
  return head;
}

// Kattintás az ablakon kívül (a sötétített háttérre) bezár, mint az X. Csak ha a lenyomás és a felengedés is kívül volt
// (az ablakban kezdett, kívül végződő kijelölés nem zár be).
export function closeOutside(dialog, onClose = () => requestClose(dialog)) {
  const outside = event => {
    const box = dialog.getBoundingClientRect();
    return event.clientX < box.left || event.clientX > box.right || event.clientY < box.top || event.clientY > box.bottom;
  };
  let pressed = false;
  dialog.addEventListener("pointerdown", event => { pressed = event.target === dialog && outside(event); });
  dialog.addEventListener("click", event => {
    if (pressed && event.target === dialog && outside(event)) onClose();
    pressed = false;
  });
}

// Vue-s panelekhez: a gomb tulajdonságai és tartalma (`h("button", closeProps(onClose), closeIcon(h))`).
export const closeProps = (onClose, title = "Bezárás (Esc)") => ({type: "button", class: "panel-close", title, "aria-label": "Bezárás", onClick: onClose});
export const closeIcon = h => h("svg", {class: "ui-icon", "aria-hidden": "true", viewBox: "0 0 24 24"}, [h("use", {href: "/icons.svg#close"})]);
