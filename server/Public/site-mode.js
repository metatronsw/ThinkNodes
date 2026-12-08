// Megjelenés (világos / sötét / automatikus). Blokkoló szkript a `<head>` elején (nem `defer`): a gyökér `data-display`-e
// és a `tn_display` süti még az első kirajzolás előtt beáll, így sötét módban a lap nem villan fel világosan (nagy lapnál
// a `defer` csak a teljes HTML feldolgozása után futott). A gomb és a linkek igazítása a DOM betöltése után.
(() => {
  const media = window.matchMedia("(prefers-color-scheme: dark)");
  const modes = ["auto", "light", "dark"];
  const names = {auto: "Automatikus", light: "Világos", dark: "Sötét"};
  const settingKey = "thinknodes.siteMode";
  let setting = "auto";
  function current() {
    let saved = null;
    try { saved = localStorage.getItem(settingKey); } catch {}
    setting = modes.includes(saved) ? saved : "auto";
    return setting === "auto" ? (media.matches ? "dark" : "light") : setting;
  }
  function setRoot(mode) {
    document.documentElement.dataset.display = mode;
    document.cookie = "tn_display=" + mode + "; Path=/; SameSite=Lax";
  }
  // A lap képei (bélyegkép, előnézet) ebben a módban készültek: a szerver a sütiből olvassa, amit fent még a képek
  // lekérése előtt beállítunk. A `mode=` paraméter csak váltás után kell (különben minden kép betöltés után újra
  // letöltődne és villanna).
  const loadMode = current();
  setRoot(loadMode);
  function apply() {
    const mode = current();
    setRoot(mode);
    const picker = document.querySelector("[data-site-mode-picker]");
    if (picker) {
      const label = "Megjelenés: " + names[setting];
      picker.dataset.mode = setting;
      picker.setAttribute("aria-label", label);
      picker.title = label;
      picker.querySelector("use")?.setAttribute("href", "/icons.svg#display-" + setting);
    }
    for (const link of document.querySelectorAll('a[href^="/export/svg/"]')) {
      const url = new URL(link.href);
      url.searchParams.set("mode", mode);
      link.setAttribute("href", url.pathname + url.search + url.hash);
    }
    for (const img of document.querySelectorAll('img:is([src^="/api/preview/"], [src^="/api/thumbnail/"])')) {
      const url = new URL(img.src);
      if (!url.searchParams.has("mode") && mode === loadMode) continue;
      url.searchParams.set("mode", mode);
      const source = url.pathname + url.search;
      if (img.getAttribute("src") !== source) img.setAttribute("src", source);
    }
    window.dispatchEvent(new Event("thinknodes-display"));
  }
  document.addEventListener("click", event => {
    if (!event.target.closest?.("[data-site-mode-picker]")) return;
    localStorage.setItem(settingKey, modes[(modes.indexOf(setting) + 1) % modes.length]);
    apply();
  });
  media.addEventListener("change", apply);
  window.addEventListener("storage", apply);
  window.addEventListener("thinknodes-page-updated", apply);
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", apply, {once: true});
  else apply();
})();
