// Az Admin gomb jelvénye a többi nyitott lapon is frissül (2026-12-14): az Admin oldal megnyitásakor a szerver olvasottnak
// veszi a beérkezett kérelmeket (UserPreferences.adminSeen), és az oldal fejlécében már az új szám áll – ezt a szám a
// böngésző többi lapjára BroadcastChannel-en jut el (szerverkapcsolat és időzítő nélkül). Az élő frissítés
// (page-updates.js, `thinknodes-page-updated`) után az Admin oldal újra elküldi.
const channel = "BroadcastChannel" in window ? new BroadcastChannel("thinknodes-admin-badge") : null;
const link = () => document.querySelector(".admin-link");
const countOf = element => {
  const badge = element?.querySelector(".admin-badge");
  if (!badge) return 0;
  const text = [...badge.childNodes].filter(node => node.nodeType === Node.TEXT_NODE).map(node => node.textContent).join("").trim();
  return text === "99+" ? 100 : Number(text) || 0;
};
function paint(count) {
  const element = link();
  if (!element || countOf(element) === count) return;
  element.querySelector(".admin-badge")?.remove();
  element.setAttribute("href", count > 0 ? "/admin#admin-messages" : "/admin");
  if (count <= 0) return;
  const badge = document.createElement("span");
  badge.className = "admin-badge";
  badge.title = count + " elintézendő jelzés";
  const hidden = text => Object.assign(document.createElement("span"), {className: "visually-hidden", textContent: text});
  badge.append(hidden(", "), count > 99 ? "99+" : String(count), hidden(" elintézendő jelzés"));
  element.append(badge);
}
if (channel) {
  channel.addEventListener("message", ({data}) => { if (Number.isFinite(data?.count)) paint(data.count); });
  const announce = () => { if (location.pathname === "/admin" && link()) channel.postMessage({count: countOf(link())}); };
  announce();
  addEventListener("thinknodes-page-updated", announce);
  // Visszatérés a lapra (bfcache): a jelvény addigra régi lehet.
  addEventListener("pageshow", event => { if (event.persisted) announce(); });
}
