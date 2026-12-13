import {approveWebScripts, openPresentation, setWebPublic, webPresentationURL} from "./web-presentations.js";
import {fetchPage, onNewBuild, updateSection, watchPageUpdates} from "./page-updates.js";
import {bindAudioPlayers} from "./audio-player.js";
import {assetURL, attachmentURL, checkText, fileSheet, fileURL, isCommonFile, sharedFileBox, fileName, fileNameParts, importFile, nodeName, objectURL, plainFirstLine, pngForClipboard, validImageStem, writeText} from "./canvas-files.js";
import {hasTrait, rootType, traits, typeLabel} from "./node-types.js";
import {chooseRemoval, openFileBrowser} from "./file-browser.js";
import {askName} from "./name-dialog.js";
import {askTags} from "./tag-dialog.js";
import {chooseZip, exportPackage, importPackage, isPackageZip} from "./package.js";
import {decodeWorksheet, encodeWorksheet, sharedPart, instanceOwnKeys} from "./worksheet-json.js?v=4";
import {applyPatch, carryPrints, decodePatch, diffSheet, emptyPatch, encodePatch, forgetPrint, printDifference, printHash, sameContent, sheetPrint, touchedEdges as patchEdges, touchedNodes as patchNodes, warmPrints} from "./sheet-patch.js?v=2";
import {sharedMouse} from "./mouse.js?v=14";
import {avatarIcon, cursorSharing, guestName, photoAddress, useAccountCursorSharing, usePhotos} from "./presence.js?v=3";
import {sharedLaser} from "./laser.js?v=6";
import {csvFromReader, csvToReader, csvTopRow} from "./csv-scroll.js";
import {clientRect, fontZoom} from "./font-zoom.js";
import {textFromReader, textToReader} from "./text-scroll.js";
import {sharedChat} from "./chat.js?v=8";
import {worksheetChanges, replayChanges, mergeWorksheet, patchEntity, sameValue} from "./editor-history.js?v=5";
import {flashNode, flashPoint, pingOffscreen, playPingSound, visibleBounds} from "./ping.js?v=6";
import {sketchSeed, sketchOutline, sketchPaths, sketchShift, stickyColor} from "./sketch.js?v=3";
import {showTooltip, hideTooltip} from "./tooltip.js";
import "./peer-popup.js?v=3";
import {justifyRows, justifyShifts} from "./justify.js?v=7";
import {forfeitNodes, liveConnection, rebaseEntity, rebaseWorksheet, scopedChange} from "./collaboration.js?v=21";
import {worksheetLink, linkIcons, openExternalLink} from "./links.js";
import {indentLines} from "./text-indent.js?v=1";
import {centeringShift, commandGhost, commandRows as listCommandRows, completeCommand, duplicateGroups, isolatedBoxes, linesOf, objectKinds, objectsOfKind, parseCommand, shiftSheet, shortestPaths} from "./commands.js?v=7";
import {youtubeCommand, youtubeEmbedURL, youtubeID, youtubeListen, youtubeOrigin, youtubeThumbURL} from "./youtube.js?v=4";
import {isRoutedType, orthoRoute, orthoBox, circuitRoute, splitOrthoPath, lineBundles as bundlesOf, bundleShape, displayShape, useWorksheetGeometry, visibleComment, outsideTextBoxes, commentText, automaticBorder, automaticGridColor, defaultGridSpacing, anchorBox, anchoredBox, placedBox, edgeEndpoint, edgeGeometry, wireHeads, reverseWidth, wireRoutes, edgeInRectangle, edgePaint, labelLayout, editLabelLayout, sourceLabelLayout, limit, linkCaption, nameLayout, nameStyle, previewNameLift, fitCaption, textWidth, isMonospaceFont, lineAppearances, lineTypes, maximumLineWidth, isDataLink, isGridType, isStructureFileNode, plugPath, plugTransform, polygonVertices, selectionOutline, shapeDistance, shapeGeometry, shapeLabelRatios, labelArea, capsuleVertices, junctionLabelPlacement, freeLabelPadding, shapes, taperedArc, lineSize, wireLabelLayout, wireLabelExtent, bundleLook, arrowLength} from "./geometry.js?v=70";

import {ancestors, layerOrder, overlapFraction} from "./containers.js?v=27";
import {glowFilter, glowId, glowMargin, glowReach, glowVNode} from "./glow.js?v=2";
import {boxLimits, fitBoxSize, frameAttributes, liveFrames, liveSlots, pageCost, validAct, validSelector} from "./web-live.js?v=3";
import {captureFrame, forgetStoredPreviews, rasterize, selfContained} from "./web-snapshot.js?v=2";
import {cellName, columnName, decodeTable, encodeTable, limits as tableLimits} from "./table/table-document.js";
import {TableEditor} from "./table/table-edit.js";
import {peerMark, previewRows, renderTable, renderTableEditor, revealActive, tableHeight, tableToolbar, tableWidth} from "./table/table-view.js";
import {askNewTable, askReimport, createEmptyTable, createTableFromTSV, exportURL, extensionOf, importableExtensions, tableBoxProperties, tableFromSource, tableFromUpload} from "./table/table-files.js";
import {looksTabular} from "./table/table-clipboard.js";
import {detectSeparator, parseCSVRows, writeCSVRows} from "./table/table-csv.js";
import {colouredLimit, highlightHTML, highlightTokens, supportsHighlight, tokensHTML} from "./highlight/index.js?v=4";
import {sourceEditor} from "./source-editor.js?v=4";
import {droppedItems, pickFolder, readFolder, uploadFolder} from "./folder-upload.js";
import {updateWeb} from "./web-update.js";

const mount = document.querySelector("#editor");
const {path, user, motionRate, role: pageRole} = mount.dataset;
// A Google-profilképek csak bejelentkezett nézőnek látszanak (a vendég az ikonokat látja).
usePhotos(!!user);
// Csak olvasható szerkesztő: aki a lapot olvashatja, de nem szerkesztheti (vendég publikus
// projektben, zárolt lap). Marad a nézet (pásztázás, nagyítás), a kijelölés, a linkek követése, a keresés, az előadás
// követése és a csevegés; nincs húzás, átméretezés, szövegszerkesztés, létrehozás, törlés, beillesztés, mentés. A
// szerver az író kéréseket ettől függetlenül elutasítja.
const readOnly = mount.dataset.readonly === "true";
// Miért csak olvasható (a szerver adja: belépés nélkül, vendégfiók, nem tag, zárolt lap) – a ráhúzott / beillesztett fájl
// elutasításakor ezt látja a felhasználó.
const readOnlyReason = mount.dataset.readonlyReason || "Ezt a lapot csak olvashatod.";
// A lap mappájának címe (a mappa főlapjánál azonos a lapéval): ehhez viszonyulnak a relatív laplinkek és a saját fájlok.
const folder = mount.dataset.folder ?? path;
// A lap mappája a projekten belül (a tallózó és a fájldobozok `source`-a; a gyökérmappa "").
const ownSource = folder.split("/").slice(1).map(decodeURIComponent).join("/");
// A lap címe (server/docs/url-plan.md): a mappa címe és a `?page=<lapnév>` (főlapnál is kifejezetten), és a mappa
// oldaltérképe ezzel a lappal kijelölve – ide visz a bezárás.
const pageAddress = "/" + folder + "/" + (path.length > folder.length ? "?page=" + path.slice(folder.length + 1) : "");
const sitemapAddress = "/" + folder + "/?map" + (path.length > folder.length ? "&page=" + path.slice(folder.length + 1) : "");
// A szerver újraindulása után új token jár (oldalfrissítés: watchPageUpdates); a kérések mindig az aktuálisat viszik.
let {csrf} = mount.dataset;
const d3 = window.d3;
// Mérés (Tests/Perf): a mérőszkript által betöltött rögzítő számolja, melyik komponens hányszor rajzolódott újra.
const tally = name => window.__perf?.count(name);
const timed = (name, run) => window.__perf ? window.__perf.time(name, run) : run();
// Teljesítmény-kapcsolók kísérletezéshez (PERF.md): localStorage.tnPerf = '{"grid":"none","moving":"all",…}', majd újratöltés.
// Alapértékek: a mérések szerint legjobb beállítás; a kapcsolókkal a korábbi viselkedés visszaállítható és összemérhető.
// Teszt ág: üresjárati mérés Safariban (Public/bench-idle.js, Tests/Perf/safari-idle.py).
if (new URLSearchParams(location.search).has("bench")) import("./bench-idle.js");
// A `?tnPerf=<JSON>` címparaméter felülírja a localStorage értékeit (a mérőszkriptek így választanak változatot).
// `liveRoute`: egyetlen doboz húzása közben (megálláskor) a hozzá kötött vonalak teljes útja újravezetődik.
const perfOptions = {liveRoute: true, moving: "gesture", shield: true, grid: "draw", coalesce: true, pause: true, lift: true, overlay: "canvas", contentRest: "img",
  ...(() => { try { return JSON.parse(localStorage.getItem("tnPerf") || "{}"); } catch { return {}; } })(),
  ...(() => { try { return JSON.parse(new URLSearchParams(location.search).get("tnPerf") || "{}"); } catch { return {}; } })()};
// A rajzoló: világkonténer, dobozonként külön SVG-elem a saját helyén, a vonalak külön SVG-rétegekben (PERF.md
// „Az új („dom”) rajzoló”). A régi, egy nagy vászon-SVG-s rajzoló 2026-12-01-én megszűnt.
// Élő weboldal a vásznon (docs/web-elo-ablak-plan.md). `tnPerf.webProbe`: mérőfelület a
// próbaszkripteknek (`window.__webProbe`: állapotok, pillanatkép).
const webProbe = !!perfOptions.webProbe;
// `tnPerf.webLive: false`: nincs élő ablak (minden .web doboz az előnézeti képet mutatja).
const webLiveEnabled = perfOptions.webLive !== false;
// Élő ablakot csak a kijelölt és az interaktív doboz kap; a kijelölésből kikerült felfüggesztve marad (lásd lent), a többi
// a képét mutatja. A felfüggesztett ablak oldala áll: animáció, képkocka-visszahívás, időzítő, videó és hang szünetel
// (web-bridge.js `freeze`). A kijelölt fut (a saját görgetősávval görgethető is); a vászon görgetése (pásztázás, nagyítás)
// és az objektumok mozgatása (dobozra nyomástól felengedésig) alatt a kijelölt is áll, az interaktív nem.
// Felfüggesztett élő ablakok (docs/web-alvo-allapot-plan.md „Felfüggesztés memóriakerettel”): a kijelölésből kikerült
// ablak a memóriában marad megállítva és **láthatóan** (nincs újratöltés, nincs képcsere; a görgetés és az aloldal
// megmarad); újra kijelölve azonnal fut. Megnyitáskor minden élő doboz betöltődik. Korlát a betöltött ablakok becsült
// memóriája (`webBudget` MB, alapból a gép memóriájából; ablakonként web-live.js pageCost az oldal elemszámából) – efölött
// a legrégebben használt passzív lesz (kép). docs/web-kep-ujragondolas-plan.md.
// `tnPerf.webSuspended`: a felfüggesztettek legnagyobb száma (alapból 24; 0 – a kijelölésből kikerült azonnal kiürül).
const webSuspended = Number.isInteger(perfOptions.webSuspended) && perfOptions.webSuspended >= 0 && perfOptions.webSuspended <= 64 ? perfOptions.webSuspended : 24;
const webBudget = Number(perfOptions.webBudget) > 0 ? Number(perfOptions.webBudget)
  : Math.min(800, Math.max(200, (typeof navigator !== "undefined" && Number(navigator.deviceMemory) || 4) * 100));
// Réteg transzformja újrarétegezés nélkül. A Chrome-ban a JS-ből írt `transform` – saját rétegen (will-change) is – a teljes
// lap újrarétegezését váltja ki (PaintArtifactCompositor::Update: a lap minden rajzelemét újra bejárja; p300-on 25–50 ms
// képkockánként, PERF.md). Kivétel, ha az elemen transzform-animáció van: ezért a transzformot egy szüneteltetett
// animáció hordozza, amelynek a kulcskockáit cseréljük (nyugalomban nem fut, nem kerül semmibe). Más motorban (Safari) a
// stílus közvetlen írása olcsó, ott az marad. Kapcsoló: tnPerf.steady = false (mindenhol stílus).
const steadyAnimations = new WeakMap();
const chromeEngine = typeof navigator !== "undefined" && /\bChrome\//.test(navigator.userAgent ?? "");
// Safari: nagyítás / kicsinyítés közben az élő ablak helyett a doboz képe látszik (zoomLivePictures; PERF.md „Élő weboldal
// kicsinyítés közben”). Kapcsoló: tnPerf.webZoomPicture (true / false); alapból csak Safariban (Chrome-ban nem lassú).
const webZoomPicture = typeof perfOptions.webZoomPicture === "boolean" ? perfOptions.webZoomPicture : !chromeEngine;
// Az interaktív (éppen használt) ablak is képre vált (2026-12-11; tnPerf.webZoomActive), amíg a felhasználó nem érintette
// meg (kattintás, billentyű, mező): addig a kép a látott állapot (Safari, G9, lassú kicsinyítés: 37 → 59 fps).
const webZoomActive = perfOptions.webZoomActive !== false;
const steadyEngine = perfOptions.steady !== false && chromeEngine;
// A húzott elem saját rétege (will-change) és a mozgó vonalak rétegének állandósága motoronként. Chrome: a húzott elem
// saját rétegen mozog (nincs újrafestés), a mozgó vonalak rétege csak a mozdulat alatt létezik. Safari: egy réteg
// keletkezése és megszűnése a lap közepén (a húzott doboz will-change-e), és a teljes lap méretű, sarokpontos mozgó
// vonalréteg be- és kikerülése is a teljes lapot festeti újra (p1000, teljes nézet: ~85–220 ms; PERF.md „Safari: a
// doboz elengedése”). Ott a húzott elem a festésben mozog (csak a régi és az új helye festődik újra), a mozgó vonalak
// rétege pedig állandóan megvan. Kapcsolók: tnPerf.liftLayer (true / false), tnPerf.movingLayer ("always" / "gesture").
// Safariban a réteg keletkezésének ára a látható lap méretével nő: ráközelített nézetben (kevés látható doboz) olcsó, és
// a csomópont / konténer húzása réteggel 49–54 fps, nélküle 41–43 (p1000, 2026-12-08). Ezért ott a húzott elem akkor kap
// saját réteget, ha a nézetben legfeljebb `liftLimit` doboz látszik (pauseOffscreen számolja). Kapcsoló: tnPerf.liftLimit.
const liftLayer = typeof perfOptions.liftLayer === "boolean" ? perfOptions.liftLayer : chromeEngine;
const liftAdaptive = typeof perfOptions.liftLayer !== "boolean" && !chromeEngine;
const liftLimit = Number(perfOptions.liftLimit ?? 150);
let visibleNodes = Infinity;
const movingLayerAlways = perfOptions.movingLayer ? perfOptions.movingLayer === "always" : !chromeEngine;
// A dobozok alatti mozgó vonalak rétege (editor.js MovingWires `low`) alapból állandó; kapcsoló: tnPerf.movingLow ("always" / "gesture").
const lowLayerAlways = (perfOptions.movingLow ?? "always") === "always";
// A felső vonalréteg (kijelölt vonal, kijelölt doboz vonalai: editor.js RaisedWires) alapból állandó: a keletkezése nem a
// doboz lenyomásának képkockájában fut. Kapcsoló: tnPerf.raisedLayer ("always" / "selection").
const raisedLayerAlways = (perfOptions.raisedLayer ?? "always") === "always";
// Legfeljebb ennyi, kijelölt dobozhoz kötött vonal kerül a felső rétegbe (nagy csoportos kijelölésnél a többi a helyén marad).
const raisedLimit = Number(perfOptions.raisedLimit ?? 150);
// A csoporton belüli vonalak a mozdulat alatt a helyükön maradnak, csak eltolást kapnak (syncUi `moving`); alapból Safariban.
const interiorStill = !!perfOptions.lift && (typeof perfOptions.interiorStill === "boolean" ? perfOptions.interiorStill : !chromeEngine);
function steadyTransform(element, value) {
  if (!steadyEngine || typeof element.animate !== "function") { element.style.transform = value; return; }
  const frames = [{transform: value}, {transform: value}];
  const animation = steadyAnimations.get(element);
  if (animation) { animation.effect.setKeyframes(frames); return; }
  const created = element.animate(frames, {duration: 1e9, fill: "both"});
  created.pause();
  steadyAnimations.set(element, created);
}
// A hordozó animáció megszüntetése (a transzform a stílus szerinti lesz); a réteggé emelés (will-change) is lekerül.
function steadyRelease(element) {
  steadyAnimations.get(element)?.cancel();
  steadyAnimations.delete(element);
  if (element.style) { element.style.transform = ""; element.style.willChange = ""; }
  element.removeAttribute?.("data-moving");
  element.removeAttribute?.("data-lifted");
}
// A mozgatott elem megjelölése (új rajzoló): saját réteg a grafikus kártyán, és a „mozgás” jelző magán az elemen – a
// drága szűrők / áttűnések csak a mozgó dobozon kapcsolnak ki (app.css `.world-svg[data-moving]`). A jelző a munkaterület
// gyökerén a lap minden dobozfelületének és vonalának stílusát újraszámoltatta a húzás indulásakor és végén (p1000:
// 2594 elem, ~50 ms a lenyomás és az első mozduló képkocka között; PERF.md „A húzás indulása”).
// `data-lifted`: a húzott doboz a többi (nem kiemelt) doboz fölé kerül `z-index`-szel (app.css) – a DOM átrendezése
// nélkül (lásd orderedNodes).
function steadyLift(element) {
  if (liftLayer || liftAdaptive && visibleNodes <= liftLimit) element.style.willChange = "transform";
  element.setAttribute("data-moving", "");
  element.setAttribute("data-lifted", "");
}
const {cloneVNode, mergeProps, createApp, computed, getCurrentInstance, h, markRaw, nextTick, onMounted, onUnmounted, onUpdated, reactive, ref, shallowReactive, shallowRef, toRaw, watch, watchEffect} = window.Vue;

const endpoint = "/api/worksheet/" + path;

const escapeHTML = text => String(text).replace(/[&<>"']/g, ch => ({"&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;"})[ch]);

// .web JavaScript / külső elérés jelzése (a link neve előtt): jóváhagyásra várva figyelmeztető szín (a szerver: WebScripts).
const webScriptsPending = "#d9822b";
function webScriptsTitle(state) {
  return state === "pending" ? "JavaScript és külső elérés – adminisztrátori jóváhagyásra vár, addig nem működik"
    : "JavaScript és külső elérés – jóváhagyva";
}

function icon(name) {
  return h("svg", {class: "ui-icon", "aria-hidden": "true", viewBox: "0 0 24 24"}, [
    h("use", {href: "/icons.svg#" + name}),
  ]);
}

function button(label, onClick, props = {}) {
  const {symbol = "file", ...attributes} = props;
  return h("button", {type: "button", class: "button", onClick, ...attributes}, [icon(symbol), label]);
}

// Csak ikonos gomb: a felirat súgó (title) és akadálymentes név (aria-label).
function iconButton(title, onClick, props = {}) {
  return button("", onClick, {title, "aria-label": title, ...props, class: ["button option-icon", props.class]});
}

const headerButtonClass = "button header-button";
function headerButton(onClick, {class: modifiers, ...props}) {
  return button("", onClick, {...props, class: [headerButtonClass, modifiers]});
}

const themes = JSON.parse(mount.dataset.themes || "[]");
const currentBoard = ref(null);
const appearance = computed(() => currentBoard.value?.appearance ?? {theme: 1, palette: 1});
const activeTheme = computed(() => themes.find(t => t.id === appearance.value.theme) ?? themes[0]);
const activePalette = computed(() => activeTheme.value?.palettes.find(p => p.id === appearance.value.palette) ?? activeTheme.value?.palettes[0]);
const siteDisplay = ref(document.documentElement?.dataset?.display || "light");
window.addEventListener("thinknodes-display", () => { siteDisplay.value = document.documentElement.dataset.display; syncDisplay(); });
// A vászon módja: az oldal módja, ha a téma támogatja; esti színek nélküli palettánál sötét módban is nappali
// (a színek és a fényeffektek egyaránt; Theme.swift paintResolver).
const mode = computed(() => {
  const wanted = siteDisplay.value;
  const chosen = activeTheme.value?.modes.includes(wanted) ? wanted : activeTheme.value?.modes[0] ?? "light";
  return chosen === "dark" && !activePalette.value?.colors.some(c => c.dark) ? "light" : chosen;
});
// Egymódú témánál (pl. Blueprint, NCurses: `modes: ["dark"]`) a szerkesztő felülete (fejléc, panelek, gombok:
// app.css `:root[data-display]`) is a vászon módját kapja, nem az oldal beállítását. Az oldal beállítása a siteDisplay-ben
// marad (site-mode.js minden váltáskor újraírja a gyökeret, utána ez állítja vissza).
function syncDisplay() {
  const root = document.documentElement;
  const wanted = activeTheme.value?.modes.length === 1 ? mode.value : siteDisplay.value;
  if (root.dataset.display !== wanted) root.dataset.display = wanted;
}
watchEffect(syncDisplay);
const graphics = computed(() => activeTheme.value?.graphics ?? {});
// A téma három betűtípusa (Theme.swift fontFamily): 1 = alap, 2 és 3 jól eltérő.
const defaultFonts = ["system-ui, sans-serif", "Georgia, 'Times New Roman', serif", "'Chalkboard SE', 'Comic Sans MS', cursive"];
function fontFamily(index) {
  const list = graphics.value.fonts ?? defaultFonts;
  return list[Math.min(Math.max((index ?? 1) - 1, 0), list.length - 1)];
}
useWorksheetGeometry(() => graphics.value);
const fallbackColors = ["#f5f8fc","#182335","#dce9ff","#526982","#304ccc","#478666","#f3ae49","#e95c59"];
// `forced`: a színváltozat a megjelenítési módtól függetlenül (a papír mindkét módban világos: paperColor, paperInk).
function paint(value, role, forced) {
  if (typeof value === "string") return value;
  const colors = activePalette.value?.colors ?? [];
  const color = colors.find(c => c.id === value) ?? colors.find(c => c.id === role);
  return color?.[forced ?? mode.value] ?? color?.light ?? color?.dark ?? fallbackColors[role];
}

const ColorPicker = {
  props: {label: String, color: [String, Number], role: Number, disabled: Boolean, compact: Boolean, transparent: Boolean, clear: Function,
    // floating: a színlista rögzített helyzetű rétegként nyílik (nem tolja el a többi gombot); gyors eszközök.
    floating: Boolean},
  emits: ["update"],
  setup(props, {emit}) {
    const expanded = ref(false);
    const tile = value => h("span", {class: "palette-tile", style: {backgroundColor: paint(value, props.role)}});
    const paletteOrder = () => { const colors = activePalette.value?.colors ?? []; return [...colors.filter(c => c.id === 0), ...colors.filter(c => c.id !== 0)]; };
    const hexValue = () => { const value = paint(props.color, props.role); return /^#[0-9a-f]{6}$/i.test(value) ? value.toLowerCase() : "#000000"; };
    // #abc, abc, #aabbcc vagy aabbcc → #aabbcc; más bevitelnél a mező visszaáll.
    function acceptHex(field) {
      const match = /^#?([0-9a-f]{3}|[0-9a-f]{6})$/i.exec(field.value.trim());
      if (!match) { field.value = hexValue(); return; }
      const digits = match[1].length === 3 ? [...match[1]].map(d => d + d).join("") : match[1];
      field.value = "#" + digits.toLowerCase();
      // Változatlan érték (a megjelenített szín kódja) nem ment: a palettaszín palettaszín marad.
      if (field.value !== hexValue()) emit("update", field.value);
    }
    return () => h("div", {class: ["color-field", {"compact-color": props.compact}]}, [
      props.compact ? null : h("span", props.label),
      h("button", {type: "button", class: "color-sample", "aria-label": props.label + " színválasztó",
        disabled: props.disabled, "aria-expanded": expanded.value,
        onClick: () => { expanded.value = !expanded.value; }}, [
          props.transparent ? h("span", {class: "palette-tile transparent-swatch"}) : tile(props.color),
        ]),
      expanded.value && !props.disabled ? h("div", {class: ["color-tools color-presets", {floating: props.floating}],
        onVnodeMounted: props.floating ? ({el}) => placePopup(el, el.parentNode?.querySelector?.(".color-sample"), quickDirection(el)) : undefined}, [
        h("button", {type: "button", ...controlName(props.clear ? "Háttér törlése" : "Alapértelmezett szín"),
          onClick: () => props.clear ? props.clear() : emit("update", props.role)}, [icon("clear-color")]),
        // A 0. szín (a téma vászonszíne) mindig elöl: dobozháttérként vászonszínű felület (canvasSurface).
        ...paletteOrder().map(c => h("button", {type: "button", key: c.id, title: c.id === 0 ? c.name + " – vászonszín" : c.name,
          "aria-label": c.name, "aria-pressed": !props.transparent && c.id === props.color,
          class: c.id === 0 ? "canvas-swatch" : undefined,
          onClick: () => { emit("update", c.id); }}, [tile(c.id)])),
        // Közvetlen szín: a rendszer színválasztója és a #hex mező. A közvetlen szín (#rrggbb) témaváltáskor is megmarad.
        h("div", {class: "color-direct", key: "custom"}, [
          h("input", {type: "color", ...controlName("Egyéni szín (rendszer színválasztó)"), value: hexValue(),
            onInput: event => emit("update", event.target.value.toLowerCase()), onChange: event => emit("update", event.target.value.toLowerCase())}),
          h("input", {type: "text", class: "color-hex", ...controlName("Szín #hex kódja"), value: props.transparent ? "" : hexValue(),
            placeholder: "#rrggbb", maxlength: 7, spellcheck: false, autocomplete: "off",
            onKeydown: event => {
              event.stopPropagation();
              if (event.key === "Enter") { event.preventDefault(); acceptHex(event.target); }
              if (event.key === "Escape") { event.target.value = hexValue(); event.target.blur(); }
            },
            onChange: event => acceptHex(event.target)}),
        ]),
      ]) : null,
    ]);
  },
};

function colorPicker(label, value, change, key, disabled = false, compact = false, role = 2, options = {}) {
  return h(ColorPicker, {key, label, role, color: value, disabled, compact, onUpdate: change, ...options});
}

function controlName(label) {
  return {title: label, "aria-label": label};
}

function iconToggle(title, pressed, onClick, symbol, disabled = false) {
  return h("button", {type: "button", class: "button option-icon", ...controlName(title),
    "aria-pressed": pressed, onClick, disabled}, [symbol]);
}

// Gyors eszközök leírója (Public/quick-tools.json, kézzel szerkeszthető): melyik gomb melyik lenyíló csoportba tartozik
// (`groups`), a csoport hogyan nyílik (sor / oszlop / rács), és típusonként mely gombok, milyen sorokban jelennek meg a
// helyi menü fölött (`layouts`). A gombokat az azonosítójuk nevezi meg: a forrásukban a `tool(azonosító, gomb)` jelöli
// meg őket (`data-tool`), a választócsoportok gombjai az optionPicker `set` paraméteréből kapnak nevet (pl. shape-ellipse).
const quickLayout = globalThis.ThinkNodesQuickTools
  ?? await fetch("/quick-tools.json", {cache: "no-cache"}).then(response => response.json()).catch(() => ({}));
function tool(id, vnode) {
  if (vnode && typeof vnode === "object") (vnode.props ??= {})["data-tool"] = id;
  return vnode;
}
// Felugró lista (lenyíló csoport, színválasztó) helye a kiváltó gombjához képest. A gyors eszközök terjeszkedési
// irányát követi (`prefer`: {x: "right" | "left", y: "down" | "up"}, alapból jobbra és lefelé); ha arra nem fér el,
// a másik irányba nyílik (ha ott sem, amerre több a hely). Rögzített helyzetű réteg: a gombot és a többi gombot nem
// mozdítja el, és semmilyen része nem kerül az ablakon kívülre. A választott irányt a `data-x` / `data-y` jelzi (a
// lista sorrendje balra, illetve felfelé nyílva tükröződik, app.css).
function placePopup(el, anchor, prefer = {}) {
  if (!el?.getBoundingClientRect || !anchor?.getBoundingClientRect || typeof innerWidth !== "number") return;
  const a = anchor.getBoundingClientRect(), b = el.getBoundingClientRect(), margin = 8, gap = 4;
  const fitsRight = a.left + b.width <= innerWidth - margin, fitsLeft = a.right - b.width >= margin;
  const fitsDown = a.bottom + gap + b.height <= innerHeight - margin, fitsUp = a.top - gap - b.height >= margin;
  const wider = innerWidth - a.left >= a.right, taller = innerHeight - a.bottom >= a.top;
  const right = prefer.x === "left" ? !fitsLeft && (fitsRight || wider) : fitsRight || (!fitsLeft && wider);
  const down = prefer.y === "up" ? !fitsUp && (fitsDown || taller) : fitsDown || (!fitsUp && taller);
  if (el.dataset) { el.dataset.x = right ? "right" : "left"; el.dataset.y = down ? "down" : "up"; }
  const left = right ? a.left : a.right - b.width, top = down ? a.bottom + gap : a.top - gap - b.height;
  el.style.left = Math.max(margin, Math.min(left, innerWidth - b.width - margin)) + "px";
  el.style.top = Math.max(margin, Math.min(top, innerHeight - b.height - margin)) + "px";
}
// A gyors eszközök terjeszkedési iránya (a keret `data-x` / `data-y` jelzője) a benne lévő elemhez.
const quickDirection = el => el?.closest?.(".quick-tools-opposite, .quick-tools")?.dataset ?? {};

// `set`: a gombok azonosítójának előtagja a gyors eszközökhöz (pl. "shape" → shape-ellipse).
function optionPicker(label, choices, current, change, preview, set) {
  return h("div", {class: "property-options", role: "group", "aria-label": label},
    Object.entries(choices).map(([value, title]) => {
      const choice = iconToggle(title, current === value, () => change(value), preview(value));
      return set ? tool(set + "-" + value, choice) : choice;
    }));
}

function optionSymbol(tag, attributes, viewBox = "0 0 24 24") {
  return h("svg", {class: "ui-icon", viewBox, "aria-hidden": "true"}, [
    h(tag, {fill: "none", stroke: "currentColor", "stroke-width": 1.65, "stroke-linejoin": "round", ...attributes}),
  ]);
}

function shapeSymbol(value) {
  const [tag, geometry] = shapeGeometry(value, 18, 16);
  if (value === "rounded" && tag === "rect") geometry.rx = 4;
  return optionSymbol(tag, geometry, "-12 -12 24 24");
}

function lineTypeSymbol(type) {
  if (type === "zigzag") return optionSymbol("path", {d: "M3 12H10L14 8L10 16L14 12H21", "stroke-linecap": "round"});
  if (type === "lightning") return optionSymbol("path", {d: "M2 12L5 8L8 16L11 8L14 16L17 8L20 16L23 12"});
  if (type === "wavy") return optionSymbol("path", {d: "M2 12Q4.5 6 7 12T12 12T17 12T22 12", "stroke-linecap": "round"});
  // Circuit: nyomtatott áramköri vezeték – két forrasztási pont, köztük 60°-os ferde szakasz, éles sarkokkal.
  if (type === "circuit") return h("svg", {class: "ui-icon", viewBox: "0 0 24 24", "aria-hidden": "true"}, [
    h("path", {d: "M5.6 6H8.5L15.4 18H18.4", fill: "none", stroke: "currentColor", "stroke-width": 1.65, "stroke-linejoin": "miter"}),
    h("circle", {cx: 4, cy: 6, r: 1.6, fill: "none", stroke: "currentColor", "stroke-width": 1.4}),
    h("circle", {cx: 20, cy: 18, r: 1.6, fill: "none", stroke: "currentColor", "stroke-width": 1.4}),
  ]);
  const target = {point: {x: 21, y: type === "sCurve" ? 18 : 12}};
  const sourcePoint = {x: 3, y: type === "sCurve" ? 6 : 12};
  const {d} = edgeGeometry({type, sourcePoint, target}, () => undefined);
  return optionSymbol("path", {d, "stroke-linecap": "round"});
}

const lineSizes = {1: "Vékony", 2: "Közepes", 3: "Vastag"};
function lineSizeSymbol(size) {
  return optionSymbol("path", {d: "M3 12H21", "stroke-width": [1.4, 3.2, 6][size - 1], "stroke-linecap": "round"});
}

function lineAppearanceSymbol(appearance) {
  const paint = edgePaint({appearance, width: 1.5});
  return optionSymbol("path", {d: "M3 12H21", "stroke-width": paint.lineWidth,
    "stroke-linecap": paint.linecap, "stroke-dasharray": appearance === "dotted" ? "0 4.5" : paint.dash});
}

function field(label, control) {
  return h("label", [h("span", label), control]);
}

function input(value, change, props = {}) {
  return h("input", {value, onInput: event => change(event.target.value), ...props});
}

function numeric(value, change, min, max, {clampValue = false, ...props} = {}) {
  return h("input", {
    value,
    onInput: ({target}) => {
      if (target.value === "") return;
      const parsed = Number(target.value);
      // A legkisebb érték alatti szám gépelés közben nem íródik át (a „12” első jegye, az „1” még nem 10): a
      // mező elhagyásakor vagy Enterre áll a legkisebbre (onChange).
      if (clampValue && parsed < min && min > 1) return;
      const bounded = clampValue ? limit(parsed, min, max) : parsed;
      if (!(bounded >= min && bounded <= max)) return;
      if (bounded !== parsed) target.value = String(bounded);
      change(bounded);
    },
    type: "number", min, max, step: "any",
    onChange: ({target}) => {
      const parsed = Number(target.value);
      if (!clampValue || target.value === "" || !(parsed < min)) return;
      target.value = String(min);
      change(min);
    },
    onBlur: event => { event.target.value = value; },
    ...props,
  });
}

// Betűméret mező minden doboznál és objektumnál (döntés: 2026-12-08): legalább 10, a léptető a 10-es rácsra lép (13 → 20),
// beírni bármilyen egész méret lehet (pl. 12).
function fontSizeInput(value, change, props = {}) {
  return numeric(value, v => change(Math.round(v)), minFontSize, 10000, {...controlName("Betűméret"), step: fontSizeStep, clampValue: true, ...props});
}

function propertyTools(...controls) {
  return h("div", {class: "property-options property-tools"}, controls);
}


// A betűméret legkisebb értéke (doboz és fájldoboz; a gyors eszközök Betűméret mezője).
const minFontSize = 10;
// Új doboz betűmérete; a Betűméret mező léptetője ennyivel lép (a 10-es rácsra), beírni bármilyen egész méret lehet.
const defaultFontSize = 20, fontSizeStep = 10;

// Nagy szövegfájl határa (karakter): e fölött a tartalom külön ablakban szerkeszthető (Model.swift largeTextLimit).
const largeTextLimit = 256 * 1024;

// Egyszerű CSV/TSV feldolgozás a táblázatnézethez (Rendering.swift parseCSV).
// A nézet kihagyja az üres sorokat; minden megmaradó sor `index` mezője a fájlbeli sorszáma (0-tól), mert a
// cellakijelölés és a szerkesztő a fájl sorai szerint számol.
// A CSV olvasó nézetének korlátja: legfeljebb 5000 sor × 100 oszlop (Rendering.swift csvPreviewRows / csvPreviewColumns).
const csvPreviewRows = 5000, csvPreviewColumns = 100;
// A fájl vásznon megjelenő eleje (karakter; Rendering.swift filePreviewLimit).
const filePreviewLimit = 1000000;
function parseCSV(source, separator = ",") {
  const rows = [];
  let row = [], field = "", quoted = false;
  const keep = cells => { const kept = cells.slice(0, csvPreviewColumns); kept.index = rows.length; rows.push(kept); };
  for (let i = 0; i < source.length && rows.length < csvPreviewRows; i++) {
    const c = source[i];
    if (quoted) {
      if (c === '"') { if (source[i + 1] === '"') { field += '"'; i++; } else quoted = false; }
      else field += c;
    } else if (c === '"' && !field) quoted = true;
    else if (c === separator) { row.push(field); field = ""; }
    else if (c === "\n" || c === "\r") {
      if (c === "\r" && source[i + 1] === "\n") i++;
      row.push(field); field = ""; keep(row); row = [];
    } else field += c;
  }
  if (field || row.length) { row.push(field); keep(row); }
  return rows.filter(r => !(r.length === 1 && r[0] === ""));
}

// GitHub-nézet (Rendering.swift githubMarkdownHTML, app.css .md-github): a szerver adja a HTML-t. `breaks`: a sima sortörés
// új sor (a lap leírása, a doboz szövegének buboréksúgója); nélküle a GitHub fájlnézetének szabálya (.md fájldoboz).
// A HTML később érkezik, mint a befoglaló elem kirajzolása: a `rendered` esemény jelzi (a fájldoboz ekkor állítja vissza
// a mentett görgetési helyzetet és méri újra a tartalmat).
const FormattedText = {
  props: {source: String, justified: Boolean, breaks: Boolean},
  emits: ["rendered"],
  setup(props, {emit}) {
    const html = ref(""), error = ref("");
    watch(() => props.source, (source, _, cleanup) => {
      const controller = new AbortController();
      error.value = "";
      if (!source) { html.value = ""; return; }
      const timer = setTimeout(async () => {
        try {
          const response = await checked(await fetch("/api/text", {method: "POST", signal: controller.signal,
            headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({text: source, breaks: props.breaks})}));
          const rendered = await response.text();
          if (!controller.signal.aborted) html.value = rendered;
        } catch (failure) { if (!controller.signal.aborted) error.value = failure.message; }
      }, 80);
      cleanup(() => { clearTimeout(timer); controller.abort(); });
    }, {immediate: true});
    return () => error.value ? h("p", {class: "error"}, error.value) : h("div", {class: ["formatted-text md-github", {"justified-text": props.justified}], innerHTML: html.value,
      onVnodeMounted: () => { if (html.value) emit("rendered"); }, onVnodeUpdated: () => emit("rendered")});
  },
};

// Markdown mező a tulajdonságpanelen (a lap leírása): úgy viselkedik, mint a doboz szövege. Nyugalomban formázott
// (GitHub-nézet), a „Markdown forrásnézetben” beállításnál színezett nyers szöveg; kattintásra a helyén szerkeszthető
// forrásnézet (Public/source-editor.js, egy rétegben), kilépéskor (jóváhagyás: fókuszvesztés vagy Esc) újra formázott.
// A szerkesztő gyorsbillentyűi és beillesztése a mezőn belül nem futnak (az események itt megállnak).
const MarkdownField = {
  props: {value: String, label: String, placeholder: String, source: Boolean, justified: Boolean},
  emits: ["change"],
  setup(props, {emit}) {
    const editing = ref(false);
    const stop = event => event.stopPropagation();
    const begin = () => { editing.value = true; };
    return () => editing.value
      ? h("div", {key: "edit", class: "markdown-field is-editing", onKeydown: stop, onPaste: stop, onCut: stop, onCopy: stop, onDrop: stop,
          onVnodeMounted: ({el}) => {
            const editor = sourceEditor({value: props.value ?? "", label: props.label, rows: 4, maxLength: 100000});
            editor.addEventListener("input", () => emit("change", editor.value));
            editor.addEventListener("focusout", () => { editing.value = false; });
            editor.addEventListener("keydown", event => { if (event.key === "Escape") { event.preventDefault(); editor.blur(); } });
            el.append(editor);
            editor.focus();
            editor.setSelectionRange(editor.value.length);
          }})
      : h("div", {key: "view", class: ["markdown-field", {"is-empty": !props.value}], tabindex: 0, role: "button",
          "aria-label": props.label + " szerkesztése", title: "Kattints a szerkesztéshez", onClick: begin,
          onKeydown: event => { if (event.key === "Enter") { event.preventDefault(); event.stopPropagation(); begin(); } }},
          !props.value ? h("span", {class: "muted"}, props.placeholder)
            : props.source ? h("pre", {class: "md-source markdown-field-source", innerHTML: highlightHTML(props.value, "md")})
            : h(FormattedText, {source: props.value, justified: props.justified, breaks: true}));
  },
};

const boxAnimations = {
  none: "Nincs animáció", pulse: "Pulzálás", blink: "Villogás", rock: "Ringatózás", hop: "Ugrálás",
};

const boxMotion = {
  pulse: {dur: "2.8s", times: "0;.5;1", scale: "1;1.09;1"},
  blink: {dur: "2.4s", times: "0;.5;1", opacity: "1;.28;1"},
  rock: {dur: "4.8s", times: "0;.08;.19;.3;.4;.49;1", rotate: "0;8;-6;3;-1;0;0"},
  hop: {dur: "5.8s", times: "0;.06;.15;.24;.32;.4;1",
    translate: "0 0;0 1;0 -17;0 0;0 -4;0 0;0 0", scale: "1 1;1.03 .95;1.035 1.06;1.045 .96;.99 1.02;1 1;1 1"},
};

// Egységes vászon-osztálynév: `node is-<típus>` (+ `has-children` konténernél). A Rendering.swift `nodeClasses` ugyanezt adja.
function nodeClasses(node, hasChildren = false) {
  const root = rootType(node.type);
  let classes = "node is-" + node.type;
  if (root !== node.type) classes += " is-" + root;
  if (node.link) classes += " has-link";
  if (node.uppercase) classes += " is-uppercase";
  if (hasChildren) classes += " has-children";
  return classes;
}
const isJunction = node => node?.type === "junction";
// A vonal feliratának hossza (Model.swift Connection; többsoros, a `\n` sortörés).
const wireLabelLimit = 300;
// A csomópont választható átmérői (helyi menü) és az új csomópont mérete (a téma `junctionSize`-a nem számít, 2026-12-10).
const junctionSizes = {5: "Kicsi", 10: "Közepes", 20: "Nagy"};
const junctionSize = 5;
function junctionSizeSymbol(size) {
  return optionSymbol("circle", {cx: 12, cy: 12, r: {5: 2.5, 10: 5, 20: 9}[size], fill: "currentColor", stroke: "none"});
}
// Doboz: a sima doboz és az előnézetes link-doboz (`preview`, Model.swift normalizePreview).
const isBox = node => node?.type === "box" || node?.type === "preview";
// Linkes doboz mindig `preview` (téglalap, 5 px lekerekítés, animáció nélkül); link nélkül sima `box`.
function normalizePreview(node) {
  if (node.type === "box" && node.link) node.type = "preview";
  if (node.type === "preview" && !node.link) node.type = "box";
  if (node.type === "preview") { node.shape = "rectangle"; delete node.animation; }
  return node;
}
// A doboz alakja: a külső vizuális tartalmat mutató doboz (előnézet: weboldal, munkalap; kép) és a táblázat / CSV
// mindig 5 px-es lekerekítésű téglalap.
function boxShapeGeometry(node, width = node.width, height = node.height) {
  return node.type === "preview" || isImage(node) || isGridType(node.type) ? ["rect", {x: -width/2, y: -height/2, width, height, rx: 5}] : shapeGeometry(node.shape, width, height);
}
const isImage = node => rootType(node?.type) === "image";
const isTextFile = node => rootType(node?.type) === "text";
// A doboz saját szövege a dobozon szerkeszthető (előnézettel kitöltött linkes doboznál nem: ott a szöveg nem látszik).
const editsOnBox = node => node?.type === "box" && !(node.link && (node.link.kind === "web" || !node.staticPreview));
// A doboz szövegének helye (címketerület) a doboz közepéhez mérve (geometry.js labelLayout / editLabelLayout).
function boxEditArea(node) {
  const area = labelArea(node), width = area.width, height = Math.max(0, area.height);
  return {x: -width / 2, y: -height / 2, width, height};
}

// Doboz animációja CSS-ből (app.css „Tartalom-animációk”, 20 lépés/mp); a letölthető SVG ugyanezt SMIL-lel rajzolja
// (Rendering.swift animatedBox). A téma sebességét (motionSpeed) a szerkesztő nem alkalmazza: a 0,9-es szorzó 55,6 ms-os
// lépést adott, ami a vonalak 50 ms-os ütemével együtt majdnem kétszer annyi képkockát kért (az időzítés nem prioritás).
function animateBox(mode, contents) {
  if (!Object.hasOwn(boxMotion, mode)) return contents;
  queueMotionAlign();
  return [h("g", {class: "node-motion", "data-box-animation": mode}, contents)];
}
// A CSS-animációk lépései (50 ms) a közös idővonal nullpontjához igazítva: így minden animáció ugyanazokban a
// pillanatokban lép, és másodpercenként legfeljebb 20 képkocka kell, akárhány animáció fut (PERF.md „Üresjárat”).
let motionAlignQueued = false;
function queueMotionAlign() {
  if (motionAlignQueued || typeof requestAnimationFrame !== "function") return;
  motionAlignQueued = true;
  requestAnimationFrame(() => {
    motionAlignQueued = false;
    for (const animation of document.getAnimations?.() ?? [])
      if (animation.animationName?.startsWith("tn-") && animation.startTime !== 0) animation.startTime = 0;
  });
}

// Háttérmód: kitöltött ("solid") vagy Keret nélkül ("free": se háttér, se keret, a szöveg szabadon a vásznon). A
// megszűnt módok (üres, áttetsző, elmosott, vászonszín) kitöltöttként jelennek meg (Rendering.swift BoxBackgroundMode).
function backgroundMode(node) {
  return node.backgroundMode === "free" ? "free" : "solid";
}
// Vászonszínű felület: a paletta 0. színe (a téma vászonszíne) kitöltésként, kitöltött háttérmóddal. A felület a munkalap háttere, a rács nem látszik át.
// Textúrás / effektes vásznon (texturedCanvas) a felület átlátszó: a vászon textúrája látszik, a rács és a doboz saját
// árnyéka nem (gridHoles, shadowMask). Szerveroldali pár: Theme.swift painted, Rendering.swift renderWorksheetCanvas.
function canvasSurface(node) {
  return node.fill === 0 && backgroundMode(node) === "solid";
}
const texturedCanvas = () => graphics.value.effects === "liquid" || !!graphics.value.sketch;
const seeThrough = node => !isJunction(node) && canvasSurface(node) && texturedCanvas() && !paperKind(node);
// A doboz felületének színe: vászonszínű felületnél a munkalap háttere, egyébként a doboz saját színe.
function surfaceColor(node) {
  return canvasSurface(node) ? paint(currentBoard.value?.background, 0) : paint(node.fill, 2);
}
// Átlátszó vászonszínű doboz: a saját árnyéka a dobozon belül nem látszik (maszk: a doboz alakja kivágva).
function shadowMask(node, shadow) {
  if (!shadow || !seeThrough(node)) return shadow;
  const id = "see-through-" + node.id, reach = 200, w = node.width, hgt = node.height;
  const hole = sketchedBox(node) ? ["path", {d: boxSketch(node).fill}] : boxShapeGeometry(node);
  return h("g", {class: "see-through-shadow", "pointer-events": "none", "aria-hidden": "true"}, [
    h("mask", {id, maskUnits: "userSpaceOnUse", x: -w / 2 - reach, y: -hgt / 2 - reach, width: w + 2 * reach, height: hgt + 2 * reach}, [
      h("rect", {x: -w / 2 - reach, y: -hgt / 2 - reach, width: w + 2 * reach, height: hgt + 2 * reach, fill: "#fff"}),
      h(hole[0], {...hole[1], fill: "#000"}),
    ]),
    // A Liquid Glass árnyékának CSS-transzformja (rámutatáskor nő) mellett Safari a szülő maszkját nem alkalmazza:
    // itt az árnyék álló (osztály nélkül, az app.css átlátszatlanságával).
    h("g", {mask: "url(#" + id + ")"}, [shadow.props?.class === "fx-shadow" ? h(shadow.type, {...shadow.props, class: "fx-shadow-still", opacity: .85}) : shadow]),
  ]);
}

// Látványcsomag (graphics.effects = "liquid"): áttetsző dobozfelület fénylő peremmel és csillogással, a doboz alatt puha
// árnyék; a rámutatás-, kattintás- és kijelöléseffektek az app.css `[data-effects="liquid"]` szabályai. Más témában
// egyetlen plusz elem sem keletkezik. A szerveroldali pár: Rendering.swift boxSurface / liquidDefinitions.
const liquid = () => graphics.value.effects === "liquid";
function liquidShadow(node) {
  // Kép alatt csak a Kiemelés vet árnyékot; doboznál minden kitöltött felület.
  if (isJunction(node) || (isImage(node) ? !node.elevated : backgroundMode(node) !== "solid")) return null;
  const lift = node.elevated ? 2 : 1;
  return h("rect", {class: "fx-shadow", x: -node.width/2 - 14*lift, y: -node.height/2 - 2, width: node.width + 28*lift,
    height: node.height + 4 + 26*lift, fill: "url(#fx-shadow)", "fill-opacity": node.elevated ? undefined : .6,
    "pointer-events": "none", "aria-hidden": "true"});
}
// Szöveges képernyő (graphics.effects = "terminal", NCurses téma): DOS / ncurses ablakok. A Kiemelés alatt kemény,
// elmosás nélküli árnyék (a doboz alakja eltolva, egyetlen elem, szűrő nélkül); a sima doboz belső kerete a formája
// szerint (terminalFrame). A panelek és menük megjelenése az app.css `[data-terminal]` szabályai.
// Szerveroldali pár: Rendering.swift elevationShadow / terminalFrame / boxSurface.
const terminal = () => graphics.value.effects === "terminal";
// A saját kijelölés is kis kemény árnyékot kap (mint az eszköztár; `selected`, csak a szerkesztőben); a Kiemelés
// nagyobb árnyéka ilyenkor is marad.
function terminalShadow(node, selected = false) {
  if (!(node.elevated || selected) || isJunction(node) || (!isImage(node) && backgroundMode(node) !== "solid")) return null;
  // A Kiemelés nagy árnyéka tömör (kijelölve kicsit távolabb: 18); a kijelölésé kicsi és 75%-os, mint a paneleké.
  const [tag, geometry] = boxShapeGeometry(node), offset = node.elevated ? selected ? 18 : 14 : 8;
  return h(tag, {...geometry, class: "tui-shadow", transform: `translate(${offset} ${offset})`, fill: "#000", "fill-opacity": node.elevated ? 1 : .75,
    "pointer-events": "none", "aria-hidden": "true", "data-editor-only": selected ? "" : undefined});
}
// Más felhasználó kijelölte vonal: a vonal irányába forgatott téglalap a vonal (és a hajlításai) körül, szaggatott,
// körbefutó kerettel (app.css .wire-peer-frame). A görbe pontjai a vezérlőpontokból számolva (Q / C), így a keret szoros.
function wireFrame(geometry, width) {
  const {from, to, boundsPoints: vertices, command} = geometry;
  const points = command === "Q" || command === "C" ? Array.from({length: 17}, (_, i) => {
    const t = i / 16, u = 1 - t, weights = command === "Q" ? [u * u, 2 * u * t, t * t] : [u ** 3, 3 * u * u * t, 3 * u * t * t, t ** 3];
    return {x: vertices.reduce((v, p, j) => v + p.x * weights[j], 0), y: vertices.reduce((v, p, j) => v + p.y * weights[j], 0)};
  }) : vertices;
  const length = Math.hypot(to.x - from.x, to.y - from.y), ux = length ? (to.x - from.x) / length : 1, uy = length ? (to.y - from.y) / length : 0;
  const along = points.map(p => p.x * ux + p.y * uy), across = points.map(p => p.y * ux - p.x * uy), pad = width / 2 + 9;
  const s0 = Math.min(...along) - pad, s1 = Math.max(...along) + pad, t0 = Math.min(...across) - pad, t1 = Math.max(...across) + pad;
  const corner = (a, b) => `${Math.round((a * ux - b * uy) * 100) / 100} ${Math.round((a * uy + b * ux) * 100) / 100}`;
  return `M${corner(s0, t0)}L${corner(s1, t0)}L${corner(s1, t1)}L${corner(s0, t1)}Z`;
}
// A belső keret egyetlen path, karakterek nélkül, a doboz szélétől beljebb (kis dobozon arányosan közelebb):
// lekerekített doboz: egy vonal kerek sarkokkal (╭─╮ ╰─╯), a doboz maga szögletes marad; téglalap: dupla vonal (╔═╗);
// ellipszis és sokszög: dupla vonal a forma beljebb tolt másával (a sokszög oldalai párhuzamosan, egyforma távolságra).
function insetPolygon(points, distance) {
  const lines = points.map((p, i) => {
    const q = points[(i + 1) % points.length], ex = q[0] - p[0], ey = q[1] - p[1], length = Math.hypot(ex, ey) || 1;
    // Befelé mutató normális: a középpont (0, 0) felé.
    const flip = (ey * (p[0] + q[0]) - ex * (p[1] + q[1])) > 0 ? 1 : -1;
    return [p[0] - flip * ey / length * distance, p[1] + flip * ex / length * distance, ex, ey];
  });
  return lines.map((b, i) => {
    const a = lines[(i + lines.length - 1) % lines.length], cross = a[2] * b[3] - a[3] * b[2];
    if (Math.abs(cross) < 1e-9) return [b[0], b[1]];
    const t = ((b[0] - a[0]) * b[3] - (b[1] - a[1]) * b[2]) / cross;
    return [a[0] + a[2] * t, a[1] + a[3] * t];
  });
}
function terminalFrame(node) {
  const x = node.width / 2, y = node.height / 2, outer = Math.min(5, x / 4, y / 4), inner = outer + Math.min(4, x / 6, y / 6);
  const n = value => Math.round(value * 100) / 100, shape = displayShape(node.shape);
  if (shape === "rounded") {
    const i = (outer + inner) / 2, r = n(Math.min(9, (x - i) / 2, (y - i) / 2)), a = n(-x + i), b = n(x - i), c = n(-y + i), d = n(y - i);
    const arc = `A${r} ${r} 0 0 1 `;
    return `M${n(a + r)} ${c}H${n(b - r)}${arc}${b} ${n(c + r)}V${n(d - r)}${arc}${n(b - r)} ${d}H${n(a + r)}${arc}${a} ${n(d - r)}V${n(c + r)}${arc}${n(a + r)} ${c}Z`;
  }
  if (shape === "ellipse") {
    const loop = i => { const rx = n(x - i), ry = n(y - i); return `M${-rx} 0A${rx} ${ry} 0 1 0 ${rx} 0A${rx} ${ry} 0 1 0 ${-rx} 0Z`; };
    return loop(outer) + loop(inner);
  }
  if (shape === "capsule") {
    const loop = i => { const w = x - i, t = y - i, r = n(Math.min(w, t)), a = n(w - r), b = n(t - r);
      return w >= t ? `M${-a} ${-r}H${a}A${r} ${r} 0 0 1 ${a} ${r}H${-a}A${r} ${r} 0 0 1 ${-a} ${-r}Z`
        : `M${r} ${-b}V${b}A${r} ${r} 0 0 1 ${-r} ${b}V${-b}A${r} ${r} 0 0 1 ${r} ${-b}Z`; };
    return loop(outer) + loop(inner);
  }
  const vertices = polygonVertices(node.shape, x, y);
  if (vertices) return [outer, inner].map(i => "M" + insetPolygon(vertices, i).map(([px, py]) => n(px) + " " + n(py)).join("L") + "Z").join("");
  const loop = i => `M${n(-x + i)} ${n(-y + i)}H${n(x - i)}V${n(y - i)}H${n(-x + i)}Z`;
  return loop(outer) + loop(inner);
}
function liquidDefinitions(dark) {
  const stops = list => list.map(([offset, color, opacity]) => h("stop", {offset: offset + "%", "stop-color": color, "stop-opacity": opacity}));
  return [
    h("linearGradient", {id: "fx-rim", x2: "60%", y2: "100%"}, stops(dark
      ? [[0, "#fff", .62], [32, "#fff", .14], [68, "#fff", .06], [100, "#fff", .36]]
      : [[0, "#fff", .98], [32, "#fff", .5], [68, "#8791b4", .26], [100, "#fff", .82]])),
    h("radialGradient", {id: "fx-sheen", cx: "22%", cy: "-12%", r: "105%"}, stops(dark
      ? [[0, "#fff", .24], [42, "#fff", .07], [72, "#fff", 0]] : [[0, "#fff", .62], [42, "#fff", .2], [72, "#fff", 0]])),
    h("radialGradient", {id: "fx-shadow"}, stops(dark
      ? [[52, "#000", .5], [78, "#000", .2], [100, "#000", 0]] : [[52, "#1a2452", .3], [78, "#1a2452", .11], [100, "#1a2452", 0]])),
    // A ping és a kattintás glow-ja (CSS-ből hivatkozva; a Safari SVG elemen csak hivatkozott szűrőt rajzol ki).
    h("filter", {id: "fx-glow", x: "-50%", y: "-50%", width: "200%", height: "200%", "color-interpolation-filters": "sRGB"}, [
      h("feGaussianBlur", {stdDeviation: 5, result: "blur"}),
      h("feMerge", [h("feMergeNode", {in: "blur"}), h("feMergeNode", {in: "blur"}), h("feMergeNode", {in: "SourceGraphic"})]),
    ]),
  ];
}

// Szabadkézi rajz (graphics.sketch) és papírfelületek (graphics.paper), sketch.js; szerveroldali pár: Rendering.swift
// SketchPen / paperSurface. Más témában egyik sem fut.
const sketching = () => graphics.value.sketch;
function darkBoard() {
  const value = parseInt(paint(currentBoard.value?.background, 0).slice(1), 16);
  return .2126 * (value >> 16 & 255) + .7152 * (value >> 8 & 255) + .0722 * (value & 255) < 128;
}
// Papírfajta: táblázat és CSV → cetli, szövegfájl (.md, .txt) → füzetlap (graphics.paper.grid / .text). A kódfájl nem
// papír: a téma szokásos (szabadkézi) dobozán áll, sorvonalak nélkül (Sketch.swift paperKind).
function paperKind(node) {
  const paper = graphics.value.paper;
  if (!paper || !node.file || backgroundMode(node) === "free") return null;
  if (isGridType(node.type)) return paper.grid === "sticky" ? "sticky" : null;
  return node.type === "text" && paper.text === "notebook" ? "notebook" : null;
}
// A papír színe: füzetlap a téma lapszíne; cetli a doboz színe fehérrel keverve (alapszínnél a paletta sárgája).
// A papír mindkét módban világos, ezért a paletta színeinek nappali változata számít (sötét módban is).
function paperColor(node, kind) {
  if (kind === "notebook") return graphics.value.paper?.sheet ?? "#fbf9f1";
  return stickyColor(node.fill == null || node.fill === 2 || node.fill === "@2" ? paint(6, 6, "light") : paint(node.fill, 2, "light"));
}
// A papíron a szöveg a téma tintája, vagy a beállított szövegszín nappali változata.
function paperInk(node) {
  return node.textColor == null || node.textColor === 1 || node.textColor === "@1" ? graphics.value.paper?.ink ?? "#25314d" : paint(node.textColor, 1, "light");
}
const sketchedBox = node => !!sketching() && !isJunction(node) && !isImage(node) && node.type !== "preview" && !paperKind(node);

// Ismétlődő textúrák (graphics.textures; Theme.swift Textures, Rendering.swift textureDefinitions). A képek a téma
// JSON-ja mellett álló fájlok (`/themes/<fájl>`), a böngésző gyorsítótárazza őket.
// Rétegek: a vászon háttere (canvas; drawTexture, szintenként áttűnő csempével) és a papírfelületek (paper; a lap saját
// koordinátáiban, a lappal együtt nagyul, mint egy valódi papír). A szabadkézi doboz nem kap külön textúrát: a felülete
// halvány tónus, a vászon textúrája átlátszik rajta. Mód: a vászon háttere sötét-e (darkBoard; Rendering.swift
// darkBackground). A „Díszítő háttér kikapcsolása” kapcsoló elrejti őket (app.css [data-plain] .tn-texture, drawTexture).
function textureURL(name) {
  const file = graphics.value.textures?.images?.[name];
  return file ? "/themes/" + encodeURIComponent(file) : null;
}
function textureLayer(kind) {
  const textures = graphics.value.textures;
  const layer = kind === "paper" ? textures?.paper : textures?.[kind]?.[darkBoard() ? "dark" : "light"];
  return layer && textures.images?.[layer.image] ? layer : null;
}
// A papír mintája (a vászoné a rajzolt rácsvásznon: drawTexture). A minta a hivatkozó elem saját koordinátarendszerében
// ismétlődik, `size` vászonegységes csempével: a lappal együtt mozog és nagyul, nagyítás után sem ugrik.
function textureDefinitions() {
  const size = graphics.value.textures?.size ?? 256, layer = textureLayer("paper");
  return layer ? [h("pattern", {id: "tn-texture-paper", patternUnits: "userSpaceOnUse", width: size, height: size},
    [h("image", {href: textureURL(layer.image), width: size, height: size, preserveAspectRatio: "none"})])] : [];
}
function textureFill(kind, attrs) {
  const layer = textureLayer(kind);
  return layer ? h(attrs.d ? "path" : "rect", {...attrs, class: "tn-texture", fill: "url(#tn-texture-" + kind + ")",
    "fill-opacity": layer.opacity ?? 1, "pointer-events": "none", "aria-hidden": "true"}) : null;
}

// Olvasható szöveg a doboz felületén (Rendering.swift labelInk, minimumTextContrast): ha a beállított szövegszín
// kontrasztja (WCAG-arány) a felülettel 3 alatt van, a téma tintájának nappali vagy esti változata közül a jobban
// olvasható. A felület a kitöltés az alatta lévő felület (a konténer látott színe, különben a vászon) fölött, a téma
// átlátszatlanságával (boxFillOpacity). Csak a dobozon álló szövegre (sima doboz előnézeti kép nélkül, kitöltött háttérrel).
const minimumTextContrast = 3;
function colorLuminance(color) {
  if (!/^#[0-9a-f]{6}$/i.test(color ?? "")) return null;
  const value = parseInt(color.slice(1), 16);
  return [value >> 16 & 255, value >> 8 & 255, value & 255].reduce((sum, channel, index) => {
    const srgb = channel / 255;
    return sum + (srgb <= .04045 ? srgb / 12.92 : ((srgb + .055) / 1.055) ** 2.4) * [.2126, .7152, .0722][index];
  }, 0);
}
function contrastRatio(first, second) {
  const a = colorLuminance(first), b = colorLuminance(second);
  return a == null || b == null ? null : (Math.max(a, b) + .05) / (Math.min(a, b) + .05);
}
function blendedColor(top, bottom, alpha) {
  if (colorLuminance(top) == null || colorLuminance(bottom) == null) return null;
  const a = parseInt(top.slice(1), 16), b = parseInt(bottom.slice(1), 16);
  return "#" + [16, 8, 0].map(shift => Math.round((a >> shift & 255) * alpha + (b >> shift & 255) * (1 - alpha)).toString(16).padStart(2, "0")).join("");
}
// A doboz kitöltésének átlátszatlansága a téma szerint (shape, sketchSurface; Rendering.swift boxFillOpacity).
function boxFillOpacity(node) {
  const themed = graphics.value.frame ?? {};
  if (canvasSurface(node)) return 1;
  if (sketchedBox(node)) return themed.fillOpacity ?? .18;
  if (themed.fillOpacity != null) return themed.fillOpacity;
  if (liquid()) return .64;
  if (graphics.value.glass) return .66;
  return 1;
}
// A vászon előtt álló szöveg színe (a doboz neve, a megjegyzés, a link felirata, a Keret nélküli doboz szövege): a
// vászon színéhez jól olvasható – világos vásznon sötét, sötéten világos (a téma tintájának nappali / esti változata).
// `preferred`: a beállított szín, ha elég olvasható, marad (Rendering.swift canvasInk).
// Olvasható szövegszín a `back` háttéren: a kért szín, ha elég kontrasztos; különben a téma tintájának világos vagy
// sötét változata, amelyik jobban elüt (világoson sötét, sötéten világos).
function readableInk(preferred, back) {
  if (preferred && (contrastRatio(preferred, back) ?? 0) >= minimumTextContrast) return preferred;
  const best = [paint(1, 1, "light"), paint(1, 1, "dark")].map(color => [color, contrastRatio(color, back) ?? 0]).sort((a, b) => b[1] - a[1])[0];
  return best[1] > 0 ? best[0] : preferred ?? paint(1, 1);
}
function canvasInk(preferred) {
  return readableInk(preferred, paint(currentBoard.value?.background, 0));
}
// A lap dobozai azonosító szerint (a konténer kereséséhez; a dobozlista cseréjekor újraépül).
let boardIndex = {nodes: null, map: null};
function boardNode(id) {
  const nodes = currentBoard.value?.nodes;
  if (!nodes || id == null) return null;
  if (boardIndex.nodes !== nodes || boardIndex.map.size !== nodes.length) boardIndex = {nodes, map: new Map(nodes.map(node => [node.id, node]))};
  return boardIndex.map.get(id) ?? null;
}
// Ami a doboz alatt látszik: a konténere látott színe (konténerbe tett doboznál), különben a vászon (Rendering.swift
// Worksheet.painted, `under`).
function surfaceUnder(node, depth = 0) {
  const parent = depth < 32 && node.parent && node.parent !== node.id ? boardNode(node.parent) : null;
  return parent ? visibleSurface(parent, depth + 1) : paint(currentBoard.value?.background, 0);
}
// A doboz látott színe: a kitöltés az alatta lévő felület (konténer vagy vászon) fölött a téma átlátszatlanságával;
// Keret nélkül (nincs háttér) az alatta lévő felület, vászonszínű felületnél a vászon.
function visibleSurface(node, depth = 0) {
  if (canvasSurface(node)) return paint(currentBoard.value?.background, 0);
  const back = surfaceUnder(node, depth);
  if (backgroundMode(node) === "free") return back;
  return blendedColor(paint(node.fill, 2), back, boxFillOpacity(node)) ?? paint(node.fill, 2);
}
// A doboz fölött vagy alatt álló szöveg (név, fájlnév, megjegyzés, link felirata) egy sorának színe. A sor nem a dobozon
// áll, hanem azon, ami mögötte van: a legbelső konténeren, amelybe a sor közepe (`y`, lapkoordináta; vízszintesen a doboz
// közepe) beleesik – konténerből kilógó doboznál a következő konténeren, végül a vásznon. Soronként hívandó: alul / felül
// kilógó doboznál így minden sor a saját hátteréhez olvasható. Konténer nélküli doboznál nincs keresés (a vászon tintája);
// a hívó csak akkor hívja, ha van kirajzolandó szöveg (Theme.swift Worksheet.painted, `inkHosts`).
let inkMemo = new Map();
function inkOn(back) {
  const light = paint(1, 1, "light"), dark = paint(1, 1, "dark"), key = back + light + dark;
  let ink = inkMemo.get(key);
  if (ink === undefined) {
    if (inkMemo.size > 64) inkMemo = new Map();
    ink = (contrastRatio(dark, back) ?? 0) > (contrastRatio(light, back) ?? 0) ? dark : light;
    inkMemo.set(key, ink);
  }
  return ink;
}
function outsideInk(node, y) {
  let back = null;
  if (node.parent && node.parent !== node.id) {
    const x = node.position.x;
    let host = boardNode(node.parent);
    for (let depth = 0; host && depth < 32; depth++) {
      if (Math.abs(x - host.position.x) <= host.width / 2 && Math.abs(y - host.position.y) <= host.height / 2) { back = visibleSurface(host); break; }
      host = host.parent && host.parent !== host.id ? boardNode(host.parent) : null;
    }
  }
  return inkOn(back ?? paint(currentBoard.value?.background, 0));
}
// Buboréksúgó (tooltip.js) színei minden objektumon: a háttér a doboz látott színe, a szöveg ahhoz olvasható.
function tooltipColors(node) {
  const background = visibleSurface(node);
  return {background, color: readableInk(paint(node.textColor, 1), background)};
}
function boxInk(node) {
  const ink = paint(node.textColor, 1);
  if (!activePalette.value || !editsOnBox(node)) return ink;
  // Keret nélkül: a szöveg közvetlenül az alatta lévő felületen (konténer vagy vászon) áll – ahhoz olvasható.
  if (backgroundMode(node) === "free") return readableInk(ink, surfaceUnder(node));
  const surface = visibleSurface(node);
  const current = contrastRatio(ink, surface);
  if (current == null || current >= minimumTextContrast) return ink;
  const best = [paint(1, 1, "light"), paint(1, 1, "dark")].map(color => [color, contrastRatio(color, surface) ?? 0]).sort((a, b) => b[1] - a[1])[0];
  return best[1] > current ? best[0] : ink;
}
function boxSketch(node) {
  const sketch = graphics.value.sketch;
  const outline = sketchOutline(displayShape(node.shape), node.width, node.height, polygonVertices(node.shape, node.width / 2, node.height / 2)
    ?? (displayShape(node.shape) === "capsule" ? capsuleVertices(node.width / 2, node.height / 2, 5) : undefined));
  return sketchPaths(sketchSeed(node.id), outline, sketch.roughness ?? 1.2, sketch.passes ?? 2);
}

function paperSurface(node, kind) {
  const x = node.width / 2, y = node.height / 2, color = paperColor(node, kind), quiet = {"pointer-events": "none", "aria-hidden": "true"};
  if (kind === "sticky") {
    const c = Math.min(26, .14 * Math.min(node.width, node.height)), tape = Math.min(96, node.width * .36);
    const tilt = (sketchSeed(node.id) % 9) - 4;
    const shade = "#" + [16, 8, 0].map(shift => Math.round((parseInt(color.slice(1), 16) >> shift & 255) * .84).toString(16).padStart(2, "0")).join("");
    return [
      h("path", {class: "paper-shadow", d: `M${-x + 5} ${-y + 8}L${x + 4} ${-y + 10}L${x + 3} ${y - c + 6}L${x - c + 5} ${y + 7}Q0 ${y + 12} ${-x + 3} ${y + 5}Z`,
        fill: "#000", "fill-opacity": .2, ...quiet}),
      h("path", {class: "node-surface paper-sheet", d: `M${-x} ${-y}H${x}V${y - c}L${x - c} ${y}H${-x}Z`, fill: color, stroke: "#000", "stroke-opacity": .08, "stroke-width": 1}),
      textureFill("paper", {d: `M${-x} ${-y}H${x}V${y - c}L${x - c} ${y}H${-x}Z`}),
      h("path", {class: "paper-curl", d: `M${x} ${y - c}L${x - c} ${y}Q${x - c * .78} ${y - c * .55} ${x - c * .9} ${y - c * .9}Q${x - c * .55} ${y - c * .78} ${x} ${y - c}Z`, fill: shade, ...quiet}),
      h("rect", {class: "paper-tape", x: -tape / 2, y: -y - 11, width: tape, height: 22, transform: `rotate(${tilt} 0 ${-y})`,
        fill: "#fffdf2", "fill-opacity": .6, stroke: "#000", "stroke-opacity": .07, ...quiet}),
    ];
  }
  const count = Math.max(2, Math.min(8, Math.round(node.height / 110)));
  return [
    h("rect", {class: "paper-shadow", x: -x + 3, y: -y + 5, width: node.width, height: node.height, rx: 3, fill: "#000", "fill-opacity": .18, ...quiet}),
    h("rect", {class: "node-surface paper-sheet", x: -x, y: -y, width: node.width, height: node.height, rx: 3, fill: color, stroke: "#000", "stroke-opacity": .1, "stroke-width": 1}),
    textureFill("paper", {x: -x, y: -y, width: node.width, height: node.height, rx: 3}),
    h("path", {class: "paper-margin", d: `M${-x + 34} ${-y}V${y}`, stroke: graphics.value.paper?.margin ?? "#e2747c", "stroke-width": 1.4, ...quiet}),
    ...Array.from({length: count}, (_, i) => h("circle", {class: "paper-hole", cx: -x + 15, cy: -y + node.height * (i + .5) / count, r: 5,
      fill: "#000", "fill-opacity": .24, ...quiet})),
  ];
}

function sketchSurface(node, tag, geometry, {fill, frame, locked, frameWidth, canvas, clear}) {
  const paths = boxSketch(node), quiet = {"pointer-events": "none", "aria-hidden": "true"};
  const width = locked ? frameWidth + 3 : frameWidth, tint = graphics.value.frame?.fillOpacity ?? .18;
  const strokes = frame === "none" ? [] : paths.strokes.map((d, pass) => h("path", {class: "sketch-stroke", d, fill: "none", stroke: frame,
    "stroke-width": pass ? width * .8 : width, "stroke-opacity": pass ? .72 : 1, "stroke-linecap": "round", "stroke-linejoin": "round", ...quiet}));
  return [
    // A kattintható felület a szabályos alak (láthatatlan); a rajz fölötte, egéresemények nélkül.
    h(tag, {...geometry, class: "node-surface", fill, "fill-opacity": 0, stroke: "none", "data-locked-outline": locked ? "" : undefined}),
    // Kiemelt doboz: tábla színű alap a tónus alatt, hogy az árnyéka ne látsszon át.
    node.elevated && !clear ? h("path", {class: "sketch-base", d: paths.fill, fill: paint(currentBoard.value?.background, 0), ...quiet}) : null,
    clear ? null : h("path", {class: "sketch-fill", d: paths.fill, fill, "fill-opacity": canvas ? 1 : tint, ...quiet}),
    ...strokes,
  ];
}

function elevationShadow(node) {
  return shadowMask(node, castShadow(node));
}
function castShadow(node) {
  if (liquid()) return liquidShadow(node);
  if (terminal()) return terminalShadow(node);
  if (node.elevated && sketchedBox(node) && backgroundMode(node) !== "free") {
    return h("g", {class: "node-shadow", "pointer-events": "none", "aria-hidden": "true"},
      [h("path", {d: boxSketch(node).fill, transform: "translate(10 16)", fill: "#11172b", "fill-opacity": .28})]);
  }
  // Képnél a láthatósági mód nem számít: a Kiemelés árnyéka mindig a teljes kép alatt van. Keret nélkül a Kiemelés
  // nem vet árnyékot (sem a szöveg, sem a nem létező keret): csak a rétegsorrendben kerül felülre.
  if (!node.elevated || (!isImage(node) && backgroundMode(node) === "free")) return null;
  const [tag, geometry] = shapeGeometry(node.shape, node.width, node.height);
  // A kitöltött doboz árnyéka a doboz alatt marad (nincs clipPath: gyorsabb mozgatás).
  return h("g", {class: "node-shadow", "pointer-events": "none", "aria-hidden": "true"},
    [h(tag, {...geometry, transform: "translate(12 28)", fill: "#11172b", "fill-opacity": graphics.value.shadowOpacity ?? .44})]);
}

// Kép és előnézetes doboz (weboldal, munkalap) kerete: ki/be kapcsolható (kép: alapból ki, előnézet: alapból be),
// a vastagsága állítható, a színe a doboz színe (Rendering.swift frameOutline). Minden doboz kerete sima, alapból 1,6 vastag.
const boxFrameWidth = 1.6;
const framedType = node => isImage(node) || node.type === "preview";
const hasFrame = node => isImage(node) ? node.frame === true : node.type === "preview" && node.frame !== false;
// A téma kitöltött dobozokon nem rajzol keretet (graphics.frame.kind "none", pl. Minimalist).
const themeFrameless = () => graphics.value.frame?.kind === "none";
// A dobozok HTML-tartalma (fájl, táblázat, grafikon, kép módú .web, GitHub-nézet, szerkesztőmezők) a doboz saját
// HTML-rétegében áll (editor.js NodeHtml, docs/foreignobject-kivaltasa-plan.md, 2026-12-07), nem `foreignObject`-ben.
// Egy rész kerete: a doboz közepéhez képest `x`, `y` helyen, `width` × `height` méretben, abszolút pozicionálva (a régi
// foreignObject koordinátáival). `pointer-events`: "none" – nem fog egeret, "all" – mindenhol fog.
// `zoom`: a réteg a böngésző legkisebb betűméretére érzéketlen (font-zoom.js): `zoom: F` és `scale(1 / F)`; a bal / felső
// helyzetet a zoom is nagyítja, ezért az F-fel osztva áll.
function htmlFrame({x, y, width, height, class: kind, key, "pointer-events": events, zoom = false, ...rest}, children) {
  const z = zoom ? fontZoom : 1;
  return h("div", {key, class: ["html-part", kind], "data-font-zoom": z > 1 ? "" : undefined, style: {left: x / z + "px", top: y / z + "px", width: width + "px", height: height + "px",
    pointerEvents: events === "none" ? "none" : events === "all" ? "auto" : undefined,
    ...(z > 1 ? {zoom: String(z), transform: "scale(" + 1 / z + ")", transformOrigin: "0 0"} : null)}, ...rest}, children);
}

function frameOutline(node) {
  if (!hasFrame(node)) return null;
  return h("rect", {x: -node.width/2, y: -node.height/2, width: node.width, height: node.height, rx: 5, fill: "none",
    stroke: paint(node.fill, 2), "stroke-width": node.frameWidth ?? boxFrameWidth, class: "node-frame-outline", "pointer-events": "none"});
}

// A kitöltött sima doboz keretének színe (shape: frame) – a .web doboz kijelölt kerete ugyanezt kapja (webSelection).
function solidFrameStroke(node) {
  const fill = surfaceColor(node), canvasTint = canvasSurface(node), solid = backgroundMode(node) === "solid";
  const glazed = liquid() && !canvasTint && solid;
  const glass = !glazed && graphics.value.glass && solid && !canvasTint;
  return graphics.value.frame?.color === "fill" ? fill : glass ? "url(#glass-rim)" : glazed ? "url(#fx-rim)" : automaticBorder(fill);
}

function shape(node, linked, dropTarget = false) {
  if (isJunction(node)) {
    const [tag, attrs] = shapeGeometry(graphics.value.junction ?? "ellipse", node.width, node.height);
    return h(tag, {...attrs, class: "junction-surface", fill: paint(node.fill, 2)});
  }
  const [tag, geometry] = boxShapeGeometry(node);
  const image = isImage(node) ? node.file : null;
  const mode = backgroundMode(node);
  // Vászonszín (a paletta 0. színe): a doboz háttere a munkalap háttérszíne (a rács nem látszik át); textúrás vásznon
  // átlátszó (`clear`): a textúra látszik, a rács ki van vágva alatta (gridHoles). Bármelyik dobozon választható.
  const canvasTint = canvasSurface(node), clear = seeThrough(node);
  const free = mode === "free" || (!!image && !canvasTint);  // a kép egyébként háttér nélkül, a saját átlátszóságával jelenik meg
  if (dropTarget) return h(tag, {...geometry, class: "drop-target", "data-container-candidate": "",
    fill: free ? "none" : paint(node.fill, 2), "pointer-events": "fill",
    stroke: "#08796c", "stroke-width": 3, "stroke-dasharray": "10 7",
    "vector-effect": "non-scaling-stroke"});
  // Keret nélkül: semmi nem rajzolódik, csak a kattintható terület (festés nélkül, a szerkesztőben).
  if (free) return h(tag, {...geometry, "data-editor-only": "", fill: "none", stroke: "none", "pointer-events": "fill"});
  if (canvasTint && image) return clear ? h(tag, {...geometry, "data-editor-only": "", fill: "none", stroke: "none", "pointer-events": "fill"})
    : h(tag, {...geometry, class: "node-surface", fill: surfaceColor(node), stroke: "none"});
  const locked = isBox(node) && node.locked;
  const glazed = liquid() && !canvasTint;
  const glass = !glazed && graphics.value.glass && !image && !canvasTint;
  const fill = surfaceColor(node);
  // A téma kerete (graphics.frame; Rendering.swift boxSurface): vastagság, a doboz saját színe, felület-átlátszatlanság, fényudvar.
  const themed = graphics.value.frame ?? {};
  // A téma kerete elhagyható (graphics.frame.kind "none"; Rendering.swift boxSurface): a zárolt konténer kerete marad.
  const frame = node.type === "preview" || (themeFrameless() && !locked) ? "none" : image ? "none" : themed.color === "fill" ? fill : glass ? "url(#glass-rim)" : glazed ? "url(#fx-rim)" : automaticBorder(fill);
  const frameWidth = themed.width ?? boxFrameWidth;
  const opacity = themed.fillOpacity == null || canvasTint ? undefined : themed.fillOpacity;
  // Fényudvar: a keret alatt háromszoros vastagságú, áttetsző körvonal (szűrő nélkül).
  const halo = themed.halo > 0 && frame !== "none" ? h(tag, {...geometry, class: "node-halo", fill: "none", stroke: frame,
    "stroke-width": frameWidth * 3, "stroke-opacity": themed.halo, "stroke-linejoin": "round", "pointer-events": "none", "aria-hidden": "true"}) : null;
  const paperType = paperKind(node);
  if (paperType) return paperSurface(node, paperType);
  if (sketchedBox(node)) return sketchSurface(node, tag, geometry, {fill, frame, locked, frameWidth, canvas: canvasTint, clear});
  const style = {fill: clear ? "none" : fill, stroke: frame, "fill-opacity": opacity,
    "pointer-events": clear ? "fill" : undefined, class: "node-surface",
    // Számított érték (Swift-forrás, `computed`): szaggatott keret (Rendering.swift boxSurface).
    "stroke-dasharray": node.computed ? "7 5" : undefined,
    "stroke-width": locked ? Math.max(6.4, frameWidth + 3) : frameWidth,
    "data-locked-outline": locked ? "" : undefined};
  // Szöveges képernyő: a sima doboz belső kerete (terminalFrame) a szöveg színében, a
  // felületnek nincs körvonala (a zárolt konténer jelzése marad). Kijelöléskor a keret a kijelölés színét kapja (app.css).
  if (terminal() && node.type === "box" && !node.file && frame !== "none") {
    const color = boxInk(node);
    return [
      h(tag, {...style, ...geometry, stroke: locked ? color : "none"}),
      h("path", {class: "tui-frame", d: terminalFrame(node), fill: "none", stroke: color, "stroke-width": frameWidth,
        "stroke-dasharray": style["stroke-dasharray"], "pointer-events": "none", "aria-hidden": "true"}),
    ];
  }
  if (glazed) return [
    halo,
    h(tag, {...style, ...geometry, "fill-opacity": opacity ?? .64}),
    h(tag, {...geometry, class: "fx-sheen", fill: "url(#fx-sheen)", "pointer-events": "none", "aria-hidden": "true"}),
  ];
  if (glass) return [
    halo,
    h(tag, {...style, ...geometry, "fill-opacity": opacity ?? .66}),
    h(tag, {...geometry, fill: "url(#glass-sheen)", "pointer-events": "none", "aria-hidden": "true"}),
  ];
  return halo ? [halo, h(tag, {...style, ...geometry})] : h(tag, {...style, ...geometry});
}

// The stored endpoints are the tips. Stop the shaft at each triangle's base.
function resolveWireColor(edge) { return paint(edge.color, 3); }

// `plug`: adatvonal (táblázat ↔ grafikon) – nyíl nélkül rajzolódik, a végjeleit a renderEdge teszi rá.
// `cut`: közös törzs nem-gazda vonala – a közös végén ("s": forrás, "t": cél) nincs nyílhegy (a gazda rajzolja).
function wireDrawing(edge, geometry, plug = false, cut = "") {
  const {from, to, sourceToward, targetToward, bent, path} = geometry;
  const paint = edgePaint({...edge, color: resolveWireColor(edge), ...(plug ? {startArrow: false, endArrow: false} : {}),
    ...(cut === "s" ? {startArrow: false} : cut === "t" ? {endArrow: false} : {})});
  const taper = taperedArc(geometry, paint);
  if (taper) {
    return {ends: taper.ends, stroke: {d: taper.outline(), fill: paint.color, stroke: "none"}, paint, taper};
  }
  const ends = wireHeads(geometry, paint);
  const stroke = {d: path(ends.source.base, ends.target.base), fill: "none", stroke: paint.color,
    "stroke-width": paint.lineWidth, "stroke-linecap": paint.linecap, "stroke-dasharray": paint.dash};
  return {ends, stroke, paint};
}

// A vonal animációja: szaggatott / pontozott vonal mintája halad, sima vonalon egy kis pötty fut
// végig örök ismétléssel, a nyíl irányában (csak kezdőnyílnál visszafelé, két nyílnál oda-vissza). `route`: a vonal
// teljes útja (Rendering.swift wireAnimation párja).
function animatedWire(edge, paint, from, to, taper, shaftPath, route) {
  if (!edge.animated) return {};
  // CSS-animáció (app.css „Tartalom-animációk”); a letölthető SVG ugyanezt SMIL-lel rajzolja (Rendering.swift wireAnimation).
  queueMotionAlign();
  const reverse = paint.startArrow && !paint.endArrow;
  const roundTrip = paint.startArrow && paint.endArrow;
  if (paint.dash) {
    const shift = paint.width * (edge.appearance === "dotted" ? 8 : 6) * (reverse ? 1 : -1);
    return {shaft: {class: ["wire-motion-dash", {"is-round-trip": roundTrip}], style: {"--tn-shift": shift + "px"}}};
  }
  const dx = to.x - from.x, dy = to.y - from.y;
  if ((dx === 0 && dy === 0) || !route) return {};
  // Egy irány ideje 50 ms-ra kerekítve (20 lépés/mp); két nyílnál oda-vissza (alternate).
  const seconds = Math.round(Math.min(12, Math.max(1.5, Math.hypot(dx, dy) / 140)) * 20) / 20;
  // A futó pötty a vonal útjára fektetett, nulla hosszú, kerek végű szaggatás, amelyet a szaggatás eltolása visz végig
  // (app.css tn-dot; az út hossza 1-re normálva: pathLength). Körként, `offset-path`-szal mozgatva a Chrome-ban minden
  // lépése a teljes lap újrarétegezését váltotta ki (PaintArtifactCompositor::Update: p300-on 11 pötty ~290 ms / mp,
  // PERF.md); a szaggatás eltolása csak a vonalat festi újra.
  return {dot: h("path", {key: "dot:" + route, class: "wire-dot", d: route, pathLength: 1, fill: "none", stroke: paint.color,
    "stroke-width": 2 * Math.max(3, paint.lineWidth * 1.3), "stroke-linecap": "round", "stroke-dasharray": "0 2", "pointer-events": "none",
    style: {animation: "tn-dot " + seconds + "s steps(" + Math.round(seconds * 20) + ") infinite" + (roundTrip ? " alternate" : reverse ? " reverse" : "")}})};
}

function setEndpoint(edge, end, endpoint) {
  if (end === "source") {
    edge.source = endpoint.node;
    edge.sourcePoint = endpoint.point;
    // Horgony (élő .web doboz eleme, docs/web-elo-ablak-plan.md 5.5) és/vagy szabad hely (`at`, CTRL): csak dobozra
    // kötött végen. Horgony mellett az `at` az elem téglalapján belüli arány (nagy elemre kötött vég).
    if (endpoint.node && endpoint.anchor) edge.sourceAnchor = endpoint.anchor; else delete edge.sourceAnchor;
    if (endpoint.node && endpoint.at) edge.sourceAt = [...endpoint.at]; else delete edge.sourceAt;
  } else {
    edge.target = endpoint.node ? {node: endpoint.node, ...(endpoint.anchor ? {anchor: endpoint.anchor} : {}), ...(endpoint.at ? {at: [...endpoint.at]} : {})}
      : {point: endpoint.point};
  }
}

function otherEnd(end) {
  return end === "source" ? "target" : "source";
}

async function checked(response) {
  if (response.ok) return response;
  const detail = await response.json().catch(() => ({}));
  throw Object.assign(new Error(detail.reason || "A kérés nem sikerült (" + response.status + ")."), {status: response.status});
}

createApp({
  setup() {
    const board = currentBoard;
    const insertion = ref(null);
    const shift = ref(false);
    const insertionEdges = computed(() => {
      const draft = insertion.value;
      if (!draft) return [];
      // Példánymásolat (Shift + Alt + húzás): a vonalak sajátok, csak a másolatok közötti vonalak jönnek.
      if (draft.sources && shift.value) return draft.edges.filter(edge => draft.sources.has(edge.source) && draft.sources.has(edge.target.node));
      return draft.edges;
    });
    // Más szerkesztő éppen kettéválasztott vonala (Ctrl + húzás a vonalon): a vonal helyett a két fele és a húzott
    // csomópont, mint a húzónál (peerSplitDrafts; a tagság csak a húzás elején / végén változik).
    const peerSplits = shallowRef(new Map());
    const sceneNodes = computed(() => {
      let nodes = board.value?.nodes ?? [];
      if (insertion.value) nodes = nodes.concat(insertion.value.nodes);
      if (peerSplits.value.size) nodes = nodes.concat([...peerSplits.value.values()].map(draft => draft.joint));
      return nodes;
    });
    const sceneEdges = computed(() => {
      let edges = board.value?.edges ?? [];
      const draft = insertion.value;
      if (draft) edges = edges.filter(e => e.id !== draft.original?.id).concat(insertionEdges.value);
      if (peerSplits.value.size) {
        const drafts = [...peerSplits.value.values()].filter(split => edges.some(e => e.id === split.original));
        if (drafts.length) edges = edges.filter(e => !drafts.some(split => split.original === e.id)).concat(drafts.flatMap(split => [split.head, split.tail]));
      }
      return edges;
    });
    // A számított halmazok és listák változatlan tartalomnál az előző objektumot adják vissza: így a tőlük függő sorrend,
    // vonalrétegek és a jelenet nem számolódik és nem rajzolódik újra (konténerből kihúzott doboz elengedésekor a teljes
    // jelenet és mind az 1436 vonal újra összevetődött, p1000, 2026-12-07).
    const sameSet = (a, b) => a.size === b.size && [...a].every(item => b.has(item));
    const sameList = (a, b) => !!a && !!b && a.length === b.length && a.every((item, i) => item === b[i]);
    let lastElevated = new Set(), lastContainers = new Set();
    const elevatedNodes = computed(() => {
      const elevated = new Set(sceneNodes.value.filter(node => node.elevated === true).map(node => node.id));
      if (!elevated.size) return lastElevated.size ? (lastElevated = elevated) : lastElevated;
      const children = new Map();
      for (const {id, parent} of sceneNodes.value) {
        if (!parent) continue;
        if (!children.has(parent)) children.set(parent, []);
        children.get(parent).push(id);
      }
      for (const id of elevated) for (const child of children.get(id) ?? []) elevated.add(child);
      return sameSet(elevated, lastElevated) ? lastElevated : (lastElevated = elevated);
    });
    // Konténer: az a doboz, amiben éppen van másik objektum (van, aminek ő a szülője). Egyetlen fogalom mindenhol:
    // rétegsorrend, csomópont ejtése, befogás, nyíl rárugrása, szövegkörbefuttatás, panel. A kiürült konténer újra sima
    // doboz. A tárolt `container` jelző ezt követi (syncContainerFlags), a kód nem belőle dolgozik.
    const containerIDs = computed(() => {
      const parents = new Set();
      for (const node of sceneNodes.value) if (node.parent) parents.add(node.parent);
      return sameSet(parents, lastContainers) ? lastContainers : (lastContainers = parents);
    });
    // Az éppen húzott dobozok (a tartalmukkal együtt): húzás közben a többi doboz fölé kerülnek (containers.js layerOrder).
    const noLift = new Set();
    const liftedNodes = computed(() => {
      const drag = gesture.value;
      if (!drag?.moved || drag.locked) return noLift;
      if (drag.type === "move") return new Set(drag.group.map(member => member.id));
      if (drag.type === "batch") return drag.members;
      return noLift;
    });
    // Összecsukott konténer (`collapsed`, struktúra-konténer) tartalma: nem rajzolódik, a rá mutató vonalak a legközelebbi
    // látható ősre (az összecsukott konténerre) futnak (Rendering.swift collapsedView). A modellben a dobozok megmaradnak.
    const noHidden = new Set();
    let lastHidden = noHidden;
    const hiddenNodes = computed(() => {
      const nodes = sceneNodes.value;
      if (!nodes.some(node => node.collapsed)) return lastHidden = noHidden;
      const byParent = new Map();
      for (const node of nodes) if (node.parent) (byParent.get(node.parent) ?? byParent.set(node.parent, []).get(node.parent)).push(node.id);
      const hidden = new Set(), stack = nodes.filter(node => node.collapsed).map(node => node.id);
      while (stack.length) for (const id of byParent.get(stack.pop()) ?? []) if (!hidden.has(id)) { hidden.add(id); stack.push(id); }
      if (hidden.size === lastHidden.size && [...hidden].every(id => lastHidden.has(id))) return lastHidden;
      return lastHidden = hidden;
    });
    // A rejtett dobozt helyettesítő látható ős.
    function visibleNode(id) {
      const hidden = hiddenNodes.value;
      let current = id;
      while (current && hidden.has(current)) current = nodeMap.value.get(current)?.parent;
      return current;
    }
    // A dobozon szerkesztett szöveg doboza a rétegsorrendben a szerkesztés kezdetekori méretével szerepel (layerOrder
    // `frozen`): az első sor írásakor növő doboz különben más dobozok területét elhagyva a DOM-ban áthelyeződne, és az
    // áthelyezett szerkesztő elvesztené a fókuszt (a további betűk nem a dobozba mentek, a kurzor a sor elejére ugrott).
    let frozenEdit = null;
    function frozenEditArea() {
      const id = textEdit.value;
      if (!id) { frozenEdit = null; return null; }
      if (frozenEdit?.id !== id) {
        const node = toRaw(nodeMap.value.get(id));
        frozenEdit = {id, areas: new Map([[id, node ? node.width * node.height : 0]])};
      }
      return frozenEdit.areas;
    }
    let lastOrder = [];
    const orderedNodes = computed(() => {
      // Új rajzoló: a húzott doboz a sorrendben a helyén marad, és `z-index` emeli a többi fölé (steadyLift, app.css
      // `[data-lifted]`). A sorrend cseréje a húzás indulásakor és végén a teljes sorrendet újraszámolta, a jelenetet
      // újrarajzolta és a doboz elemét a DOM-ban áthelyezte (p1000: ~30 ms az első mozduló képkocka előtt). Futó élő
      // weboldal mellett a jelenet `z-index`-e a sorrendből jön (withLiveFrames): ott marad a sorrend cseréje.
      const zLift = !!perfOptions.lift && !liveAwake.value.size;
      // A rendezés a nyers dobozokon fut: a reaktív burkon át összehasonlításonként több olvasás ~11 ms volt (p1000).
      // A követést ez az előzetes olvasás adja (a sorrend a szülőtől és a mérettől függ), az eredmény a burkokat tartalmazza.
      const raw = [], wrapped = new Map();
      for (const node of sceneNodes.value) { node.parent; node.width; node.height; const item = toRaw(node); raw.push(item); wrapped.set(item, node); }
      const ordered = layerOrder(raw, elevatedNodes.value, containerIDs.value, zLift ? noLift : liftedNodes.value, frozenEditArea()).map(item => wrapped.get(item));
      const hidden = hiddenNodes.value, result = hidden.size ? ordered.filter(node => !hidden.has(node.id)) : ordered;
      return sameList(result, lastOrder) ? lastOrder : (lastOrder = result);
    });
    // Vonalak rétege (2026-12-12) – alapszabály: a vonal a dobozok alatt fut, nem halad át dobozon, és nem takarja ki a
    // doboz szövegét, nevét, megjegyzését. Csak azok fölött a dobozok fölött van, amelyekben a vége áll: a végei dobozainak
    // ősei (konténerei) fölött, és ha a vége a dobozon belüli szabad helyre van kötve, annak a doboznak a fölött is. A
    // horgonyos vonal (a .web doboz eleméhez kötött) változatlanul minden nem kiemelt doboz fölött fut. A konténer tartalmát összekötő vonal így a konténer fölött, a tartalma alatt fut;
    // a réteg a legmagasabb ilyen doboz utáni (a rétegsorrendben a konténer és a tartalma egy tömb: layerOrder). Ős nélküli
    // vonal a legalsó rétegben. Kivételek: a data-connection (táblázatot és grafikont összekötő adatvonal) és a szabad végű
    // vonal (legalább az egyik vége a vásznon áll, nem dobozon) mindig a legalsó rétegben; a kigörgetett horgonyú vonal
    // (sunkEdges) a .web doboza alatt. Húzás közben a mozgó vonal a mozgó rétegbe kerül (a legalsó rétegbeli a dobozok
    // alá, a többi fölé: DomScene), a kijelölt vonal a kijelöltek rétegébe (minden doboz és vonal fölé); elengedés, illetve
    // a kijelölés vége után áll vissza a helyére. Rendering.swift a párja.
    // A rejtett dobozhoz kötött vonal rajzolt változata: a végpontja a látható ősé (az objektum ugyanaz marad, amíg a
    // végpontok nem változnak – a geometria-gyorsítótár objektum szerint működik). Ha mindkét vége ugyanoda kerül, nem rajzolódik.
    const displayEdges = new WeakMap();
    function displayEdge(edge) {
      if (!hiddenNodes.value.size) return edge;
      const source = edge.source && visibleNode(edge.source), target = edge.target?.node && visibleNode(edge.target.node);
      if (source === edge.source && target === edge.target?.node) return edge;
      if (source && target && source === target) return null;
      const known = displayEdges.get(edge);
      if (known?.source === source && known?.target === target && known.from === edge) return known.edge;
      const copy = {...edge, source, target: target ? {node: target} : edge.target};
      displayEdges.set(edge, {source, target, from: edge, edge: copy});
      return copy;
    }
    // Szabad végű vonal – kivéve, ha a másik vége egy doboz belső elemére (horgonyra) van kötve: az a doboz tartalmára
    // mutat, a doboz nem takarhatja ki (passzív .web dobozon a kép mögé került volna; 2026-12-09).
    const freeEnded = edge => (!edge.source || !edge.target?.node) && !edge.sourceAnchor && !edge.target?.anchor;
    // Kigörgetett horgony: ha a vonal .web dobozbeli eleme (horgonya) teljesen a doboz látható részén kívül van, a vonal a
    // doboz mögé kerül – nem fut át a weboldalon, a dobozon kívül ugyanúgy látszik. Eredmény: vonal → a .web doboz
    // azonosítója; a tartalma szerint azonos halmaz ugyanaz az objektum marad (a görgetés minden lépése ide fut, a rétegek
    // csak akkor rendeződnek újra, ha egy horgony ki- vagy bekerül).
    let knownSunk = new Map();
    const sunkEdges = computed(() => {
      const next = new Map();
      const outside = (id, anchor) => {
        const node = id && anchor ? nodeMap.value.get(id) : null, rect = node ? anchorRect(node, anchor) : null;
        if (!rect) return false;
        const left = node.position.x - node.width / 2, top = node.position.y - node.height / 2;
        return rect.x + rect.width <= left || rect.x >= left + node.width || rect.y + rect.height <= top || rect.y >= top + node.height;
      };
      for (const edge of sceneEdges.value) {
        if (!edge.sourceAnchor && !edge.target?.anchor) continue;
        if (outside(edge.target?.node, edge.target?.anchor)) next.set(edge.id, edge.target.node);
        else if (outside(edge.source, edge.sourceAnchor)) next.set(edge.id, edge.source);
      }
      if (next.size === knownSunk.size && [...next].every(([edge, node]) => knownSunk.get(edge) === node)) return knownSunk;
      return knownSunk = next;
    });
    let lastLayers = [];
    const wireLayers = computed(() => {
      const nodes = orderedNodes.value, lookup = nodeMap.value;
      const layers = Array.from({length: nodes.length + 1}, () => []), sunk = sunkEdges.value;
      const order = new Map(nodes.map((node, index) => [node.id, index]));
      // A doboz őseinek legmagasabb sorszáma a rétegsorrendben (önmaga nélkül; -1: nincs őse), dobozonként egyszer.
      const reach = new Map();
      const above = id => {
        if (!id) return -1;
        let best = reach.get(id);
        if (best !== undefined) return best;
        best = -1;
        for (let at = lookup.get(id), steps = 0; at?.parent && steps < 64; steps++) {
          at = lookup.get(at.parent);
          if (!at) break;
          best = Math.max(best, order.get(at.id) ?? -1);
        }
        reach.set(id, best);
        return best;
      };
      // A Kiemelt dobozok előtti réteg: a horgonyos vonalaké (változatlanul, mint 2026-12-12 előtt minden vonalé).
      const firstElevated = nodes.findIndex(node => elevatedNodes.value.has(node.id));
      const top = firstElevated >= 0 ? firstElevated : nodes.length;
      // A dobozon belüli szabad helyre kötött vég: a vonal a doboz fölött is.
      const within = (id, at) => id && at ? order.get(id) ?? -1 : -1;
      for (const original of sceneEdges.value) {
        const edge = displayEdge(original);
        if (!edge) continue;
        if (dataLink(edge) || freeEnded(edge)) { layers[0].push(edge); continue; }
        const source = edge.source, target = edge.target?.node;
        // Horgonyos vonal (.web doboz eleme): a régi szabály szerint minden nem kiemelt doboz fölött; a kigörgetett
        // horgonyú a .web doboza alatt (sunkEdges).
        let layer = edge.sourceAnchor || edge.target?.anchor ? top
          : 1 + Math.max(above(source), above(target), within(source, edge.sourceAt), within(target, edge.target?.at));
        const under = sunk.size && sunk.has(original.id) ? order.get(sunk.get(original.id)) ?? -1 : -1;
        if (under >= 0) layer = Math.min(layer, under);
        layers[layer].push(edge);
      }
      // A változatlan réteg az előző tömb marad: a vonalszeletek (WireChunk) a rétegük tömbjét kapják, így csak a
      // valóban változott réteg szeletei rajzolódnak újra.
      let unchanged = layers.length === lastLayers.length;
      for (let i = 0; i < layers.length; i++) if (sameList(layers[i], lastLayers[i])) layers[i] = lastLayers[i]; else unchanged = false;
      return unchanged ? lastLayers : (lastLayers = layers);
    });
    const nodeMap = computed(() => new Map(sceneNodes.value.map(node => [node.id, node])));
    // Rátakarás jelzése: csak az élő adatkapcsolatú struktúra-konténeren (be van kötve a forrásfájlhoz; sima dobozon és
    // konténeren nincs). Ha a konténer más (nem a saját tartalmába, nem az őseibe tartozó, látható) dobozra lóg, a sarkában
    // figyelmeztető jel áll a rálógó dobozok nevével. Húzás közben az előző eredmény marad; változatlan eredménynél
    // ugyanaz az objektum (a konténer nem rajzolódik újra).
    const noOverlaps = new Map();
    let lastOverlaps = noOverlaps, lastOverlapKey = "";
    const structureOverlaps = computed(() => {
      const nodes = sceneNodes.value, containers = nodes.filter(node => node.structure && structureSource(node));
      if (!containers.length) { lastOverlapKey = ""; return lastOverlaps = noOverlaps; }
      if (gesture.value?.moved) return lastOverlaps;
      const hidden = hiddenNodes.value, byParent = new Map();
      for (const node of nodes) if (node.parent) (byParent.get(node.parent) ?? byParent.set(node.parent, []).get(node.parent)).push(node.id);
      const box = node => ({left: node.position.x - node.width / 2, top: node.position.y - node.height / 2, right: node.position.x + node.width / 2, bottom: node.position.y + node.height / 2});
      // Rácsindex (CODEX teljesítmény 2): a jelöltek csak a konténer cellái közül jönnek, nem a lap összes dobozából
      // konténerenként (50 konténer × 1000 doboz = 50 000 vizsgálat helyett a közeliek). A nagyon nagy dobozok (sok
      // cella) külön listában, minden konténernél vizsgálva. A találatok sorrendje a lap sorrendje marad.
      const cellSize = 512, grid = new Map(), large = [], boxes = new Map();
      const cells = (area, visit) => {
        for (let x = Math.floor(area.left / cellSize); x <= Math.floor(area.right / cellSize); x++)
          for (let y = Math.floor(area.top / cellSize); y <= Math.floor(area.bottom / cellSize); y++) visit(x + "," + y);
      };
      nodes.forEach((node, index) => {
        if (hidden.has(node.id) || isJunction(node)) return;
        const area = box(node);
        boxes.set(index, area);
        const span = (Math.floor(area.right / cellSize) - Math.floor(area.left / cellSize) + 1) * (Math.floor(area.bottom / cellSize) - Math.floor(area.top / cellSize) + 1);
        if (span > 64) { large.push(index); return; }
        cells(area, key => (grid.get(key) ?? grid.set(key, []).get(key)).push(index));
      });
      const result = new Map();
      for (const container of containers) {
        const inside = new Set([container.id]), stack = [container.id];
        while (stack.length) for (const id of byParent.get(stack.pop()) ?? []) if (!inside.has(id)) { inside.add(id); stack.push(id); }
        for (const parent of ancestors(container, nodeMap.value)) inside.add(parent.id);
        const area = box(container);
        const near = new Set(large);
        const containerSpan = (Math.floor(area.right / cellSize) - Math.floor(area.left / cellSize) + 1) * (Math.floor(area.bottom / cellSize) - Math.floor(area.top / cellSize) + 1);
        if (containerSpan > 4096) for (const index of boxes.keys()) near.add(index);
        else cells(area, key => { for (const index of grid.get(key) ?? []) near.add(index); });
        const hits = [...near].sort((a, b) => a - b).filter(index => {
          if (inside.has(nodes[index].id)) return false;
          const other = boxes.get(index);
          return other.left < area.right - 1 && area.left < other.right - 1 && other.top < area.bottom - 1 && area.top < other.bottom - 1;
        }).map(index => nodes[index]);
        if (hits.length) result.set(container.id, hits.map(node => nodeName(node) || "névtelen doboz"));
      }
      const key = [...result].map(([id, names]) => id + ":" + names.join(",")).join(";");
      if (key === lastOverlapKey) return lastOverlaps;
      lastOverlapKey = key;
      return lastOverlaps = result.size ? result : noOverlaps;
    });
    const edgeMap = computed(() => new Map(board.value?.edges.map(edge => [edge.id, edge])));
    // Példányba doboz nem ejthető (nem lehet konténer).
    const containerReceivers = computed(() => (board.value?.nodes ?? [])
      .filter(node => isBox(node) && !node.instance)
      .sort((a, b) => a.width * a.height - b.width * b.height));
    // Ugyanez nyers objektumokkal (dropReceiver: képkockánként dobozonként végigjárva).
    const rawReceivers = computed(() => containerReceivers.value.map(node => toRaw(node)));
    const ctrl = ref(false);
    const alt = ref(false);
    const canvasText = shallowRef(new Map());
    const textSources = computed(() => [...new Set(
      board.value?.nodes.filter(node => isBox(node) && node.text).map(node => node.text)
    )]);
    const motions = shallowRef(new Map());
    // A mozgás nem a lapsorszámhoz kötött (5. fázis): a fogott dobozt csak a fogója mozgatja, más közbeni mentése nem
    // szakítja meg a látványt. A mozgás a doboz mentésének megérkezésekor (a különbség érinti), a foglalás megszűnésekor
    // vagy a záró keretnél ér véget (pruneMotions). A húzott csoport közös eltolása `"@" + résztvevő` kulccsal él; a
    // tagjait a résztvevő csoportzára adja (grabHolders).
    function receiveMotion(frame) {
      if (!frame) {
        motions.value = new Map();
        for (const id of [...peerRects.keys()]) endRect(id, true);
        for (const entry of [...peerTexts.values()]) endText(entry, true);
        return;
      }
      if (typeof frame.grab === "string") frame = {node: "@" + frame.grab, revision: frame.revision, delta: frame.delta};
      else if (frame.ping && frame.revision !== board.value?.revision) return;
      if (frame.ping) {
        if (frame.point) flashPoint(canvas.value?.querySelector("[data-scene]"), frame.point, 24, 24, "node-ping", frame.color || undefined);
        else flashNode(canvas.value, frame.node, frame.color || undefined);
        playPingSound();
        flashParticipant(frame.peer);
        // A vásznon kívül eső ping felé nyíl mutat a vászon szélén; rákattintva a nézet odaugrik.
        pingOffscreen(() => pingRect(frame), pingBounds(), frame, (rect, bounds) => {
          const current = view.value;
          setView(d3.zoomIdentity.translate(current.x + bounds.left + bounds.width / 2 - (rect.left + rect.right) / 2,
            current.y + bounds.top + bounds.height / 2 - (rect.top + rect.bottom) / 2).scale(current.k));
        });
        return;
      }
      if (frame.rect) { receiveRect(frame); return; }
      if (!frame.delta) endRect(frame.node, true);
      const next = new Map(motions.value);
      if (frame.delta) next.set(frame.node, frame);
      else next.delete(frame.node);
      motions.value = next;
      glideMotion(frame);
    }
    // Élő átméretezés (docs/szinkron-modositasok-plan.md, 6. fázis): más éppen átméretezett doboza a `rect` keretekből
    // (közép és méret, a `--rate` ütemében, simítva) látszik. Az ideiglenes méret a helyi lapra, a nyugtázott lapra és a
    // visszavonás alapjára egyszerre kerül – így nem helyi módosítás (nem mentődik, nem kerül a visszavonásba), és a
    // doboz ugyanazon az úton rajzolódik, mint a saját átméretezésnél. A doboz mentésének megérkezése (vagy a lap
    // letöltése) a végleges állapotot hozza; megszakított átméretezésnél, elengedésnél és kapcsolatbontásnál az
    // eredeti méret áll vissza.
    const peerRects = new Map();   // doboz → {original, shown: [x, y, szélesség, magasság], from, to, start, duration, last}
    let rectFrame = null;
    function applyRect(id, rect, original) {
      for (const target of [nodeMap.value.get(id), baseline?.nodes.find(node => node.id === id), historyBase?.nodes?.find(node => node.id === id)]) {
        if (!target) continue;
        forgetPrint(target);   // helyben módosul: a szinkronellenőrzés kódja újraszámolódik (az ideiglenes méret alatt nincs ellenőrzés)
        target.position = original ? {...original.position} : {x: rect[0], y: rect[1]};
        for (const [key, value] of [["width", original ? original.width : rect[2]], ["height", original ? original.height : rect[3]]]) {
          if (value === undefined) delete target[key];
          else target[key] = value;
        }
      }
    }
    function receiveRect(frame) {
      const id = frame.node, node = nodeMap.value.get(id), rect = frame.rect;
      if (!node || !occupied(id) || !Array.isArray(rect) || rect.length !== 4 || !rect.every(Number.isFinite) || rect[2] <= 0 || rect[3] <= 0) return;
      const now = performance.now();
      let entry = peerRects.get(id);
      if (!entry) {
        const drawn = drawnNode(id) ?? node;
        peerRects.set(id, entry = {original: {position: {...node.position}, width: node.width, height: node.height},
          shown: [node.position.x, node.position.y, node.width ?? drawn.width ?? rect[2], node.height ?? drawn.height ?? rect[3]], last: -Infinity});
      }
      if (perfOptions.motionLerp === false || document.hidden || typeof requestAnimationFrame !== "function") {
        entry.to = null; entry.shown = rect.slice(); entry.last = now;
        applyRect(id, rect);
        return;
      }
      const gap = now - entry.last;
      Object.assign(entry, {from: entry.shown.slice(), to: rect.slice(), start: now, last: now,
        duration: gap > 3 * motionPace ? motionPace : Math.min(2 * motionPace, Math.max(16, gap))});
      if (rectFrame == null) rectFrame = requestAnimationFrame(stepRects);
    }
    function stepRects(now) {
      rectFrame = null;
      let running = false;
      for (const [id, entry] of peerRects) {
        if (!entry.to) continue;
        const t = Math.min(1, Math.max(0, (now - entry.start) / entry.duration));
        entry.shown = t >= 1 ? entry.to : entry.from.map((value, index) => value + (entry.to[index] - value) * t);
        if (t >= 1) entry.to = null; else running = true;
        applyRect(id, entry.shown);
      }
      mouse?.refresh();
      if (running) rectFrame = requestAnimationFrame(stepRects);
    }
    // Az ideiglenes méret vége. `restore`: az eredeti áll vissza (nem jött mentés) – csak ha a doboz még az általunk
    // megjelenített ideiglenes állapotban van.
    function endRect(id, restore) {
      const entry = peerRects.get(id);
      if (!entry) return;
      peerRects.delete(id);
      const node = nodeMap.value.get(id);
      if (!restore || !node || node.position.x !== entry.shown[0] || node.position.y !== entry.shown[1]
          || node.width !== entry.shown[2] || node.height !== entry.shown[3]) return;
      applyRect(id, null, entry.original);
    }
    // Más éppen gépelt szövege (2026-12-13): gépelés közben nincs mentés, a szerkesztő a szövegmező eltérését küldi a
    // MENTETT szövegtől (`typing` keret: hely, kivágott hossz, beszúrt szöveg; a mentett szöveg hossza és kódja). Az
    // ideiglenes szöveg – mint az élő átméretezésnél – a helyi lapra, a nyugtázott lapra és a visszavonás alapjára
    // egyszerre kerül: nem helyi módosítás, és a doboz a szokásos úton rajzolódik. A szövegszerkesztés végén érkező
    // mentés véglegesít; ha a fogó mentés nélkül engedi el (vagy megszakad a kapcsolat), a mentett szöveg áll vissza.
    const typingKeys = {node: ["text", "comment", "name", "nameNote", "hint"], edge: ["label"]};
    const peerTexts = new Map();   // "node|edge:azonosító:mező" → {kind, id, key, original, shown}
    function textTargets(kind, id) {
      const list = kind === "edge" ? "edges" : "nodes";
      return [(kind === "edge" ? edgeMap : nodeMap).value.get(id), baseline?.[list]?.find(item => item.id === id),
        historyBase?.[list]?.find(item => item.id === id)].filter(Boolean);
    }
    function applyText(entry, value) {
      for (const target of textTargets(entry.kind, entry.id)) {
        forgetPrint(target);   // helyben módosul: a szinkronellenőrzés kódja újraszámolódik (az ideiglenes szöveg alatt nincs ellenőrzés)
        if (value === undefined) delete target[entry.key];
        else target[entry.key] = value;
      }
    }
    const textHolder = (kind, id) => kind === "edge" ? peers.value.find(peer => !peer.mine && !peer.viewing && peer.edge === id) ?? edgeHolder(id) : occupied(id);
    function receiveTyping(frame) {
      const kind = typeof frame.edge === "string" ? "edge" : "node", id = kind === "edge" ? frame.edge : frame.node, key = frame.key;
      const item = (kind === "edge" ? edgeMap : nodeMap).value.get(id);
      if (!item || !typingKeys[kind].includes(key) || !textHolder(kind, id) || typeof frame.add !== "string"
          || !Number.isInteger(frame.at) || !Number.isInteger(frame.cut) || frame.at < 0 || frame.cut < 0) return;
      const name = kind + ":" + id + ":" + key;
      let entry = peerTexts.get(name);
      // Az alap a mentett szöveg: az első keretnél a doboz mostani szövege (a fogott dobozt más nem módosítja).
      const original = entry ? entry.original : item[key];
      const base = original ?? "";
      if (typeof base !== "string" || base.length !== frame.size || printHash(base) !== frame.sum || frame.at + frame.cut > base.length) return;
      const value = base.slice(0, frame.at) + frame.add + base.slice(frame.at + frame.cut);
      if (value === base) { if (entry) endText(entry, true); return; }
      if (!entry) peerTexts.set(name, entry = {kind, id, key, original});
      entry.shown = value;
      applyText(entry, value);
    }
    // Az ideiglenes szöveg vége. `restore`: a mentett szöveg áll vissza (nem jött mentés) – csak ha a mező még az
    // általunk megjelenített ideiglenes szöveget mutatja.
    function endText(entry, restore) {
      const name = entry.kind + ":" + entry.id + ":" + entry.key;
      if (peerTexts.get(name) !== entry) return;
      peerTexts.delete(name);
      const item = (entry.kind === "edge" ? edgeMap : nodeMap).value.get(entry.id);
      if (restore && item && item[entry.key] === entry.shown) applyText(entry, entry.original);
    }
    // A dobozra (vagy valamelyik konténerére) érvényes távoli mozgás: a sajátja, vagy a fogójának közös csoporteltolása.
    function motionFor(node, index, moving = motions.value) {
      const grabs = grabHolders.value;
      for (const item of node.parent ? [node, ...ancestors(node, index)] : [node]) {
        const own = moving.get(item.id);
        if (own) return own;
        const holder = grabs.size ? grabs.get(item.id) : null, shared = holder && moving.get("@" + holder.id);
        if (shared) return shared;
      }
      return null;
    }
    // A megszűnt mozgások kiszórása: a fogó már nem fogja, vagy a mentése megérkezett (`touched`: a különbség dobozai).
    function pruneMotions(touched, floor) {
      for (const id of [...peerRects.keys()]) if (!occupied(id)) endRect(id, true);
      for (const entry of [...peerTexts.values()]) if (!textHolder(entry.kind, entry.id)) endText(entry, true);
      if (!motions.value.size) return;
      motions.value = new Map([...motions.value].filter(([id, frame]) => {
        if (floor != null && frame.revision < floor) return false;
        if (id[0] !== "@") return !touched?.has(id) && !!occupied(id);
        const holder = peers.value.find(peer => !peer.mine && peer.id === id.slice(1));
        return !!(holder?.grab?.length || holder?.wires?.length) && !(touched && (holder.grab ?? []).some(member => touched.has(member)));
      }));
    }
    // Más felhasználó dobozmozgatásának simítása (lineáris interpoláció). A mozgás `rate` ms-onként érkezik (alapból 100):
    // lépésenként kirakva a doboz ugrálna. A megjelenített eltolás (`motionShown`) ezért az előző megjelenített helyről
    // az új célig egyenletesen halad, annyi idő alatt, amennyi a két utolsó üzenet között eltelt (a küldés ütemében; így a
    // mozgás folyamatos, a késés egy ütemnyi). Szünet utáni első üzenetnél egy ütem. A képkocka-ciklus csak úton lévő
    // mozgás alatt fut (PERF.md 1. szabály); a `motions` (a cél és a tagság) üzenetenként változik, a megjelenített
    // eltolást a `motionTick` jelzi a vonalaknak. Rejtett lapon (nincs képkocka) és `tnPerf.motionLerp: false` mellett a
    // cél azonnal érvényes. A mozgás vége (üzenet eltolás nélkül, új lapváltozat) azonnal lezár: nincs utánfutás.
    const motionShown = new Map();                  // doboz → {x, y}: a most megjelenített eltolás
    const motionGlides = new Map();                 // doboz → {fromX, fromY, toX, toY, start, duration, last}
    const motionTick = ref(0);
    const motionPace = Math.min(1000, Math.max(16, Number(perfOptions.rate) || Number(motionRate) || 100));
    let motionFrame = null;
    function glideMotion(frame) {
      const id = frame.node, now = performance.now();
      if (!frame.delta) { motionGlides.delete(id); motionShown.delete(id); return; }
      const target = frame.delta, known = motionGlides.get(id), shown = motionShown.get(id) ?? {x: 0, y: 0};
      if (perfOptions.motionLerp === false || document.hidden || typeof requestAnimationFrame !== "function") {
        motionGlides.delete(id); motionShown.set(id, {x: target.x, y: target.y}); motionTick.value++;
        return;
      }
      // Az ütem a két utolsó üzenet távolsága; hosszú szünet után (vagy az első üzenetnél) a beállított ütem.
      const gap = known ? now - known.last : Infinity;
      const duration = gap > 3 * motionPace ? motionPace : Math.min(2 * motionPace, Math.max(16, gap));
      motionShown.set(id, shown);
      motionGlides.set(id, {fromX: shown.x, fromY: shown.y, toX: target.x, toY: target.y, start: now, duration, last: now});
      if (motionFrame == null) motionFrame = requestAnimationFrame(stepMotions);
    }
    function stepMotions(now) {
      motionFrame = null;
      let running = false;
      for (const [id, glide] of motionGlides) {
        if (!motions.value.has(id)) { motionGlides.delete(id); motionShown.delete(id); continue; }
        const t = Math.min(1, Math.max(0, (now - glide.start) / glide.duration));
        motionShown.set(id, {x: glide.fromX + (glide.toX - glide.fromX) * t, y: glide.fromY + (glide.toY - glide.fromY) * t});
        if (t < 1) running = true;
      }
      motionTick.value++;
      if (running) motionFrame = requestAnimationFrame(stepMotions);
    }
    // A megjelenített eltolás: a simított érték, ennek híján (még nem indult, simítás nélkül) maga a cél.
    const shownDelta = motion => motionTick.value >= 0 && motionShown.get(motion.node) || motion.delta;
    // A `motions` kiürült vagy szűkült (kapcsolat vége, új lapváltozat): a megszűnt mozgások simítása is megszűnik.
    watch(motions, current => {
      for (const id of [...motionShown.keys()]) if (!current.has(id)) { motionShown.delete(id); motionGlides.delete(id); }
    }, {flush: "sync"});
    // Más résztvevők cellakijelölése a fogott táblázat- / CSV-dobozokban, dobozonként (a doboz rajzolása csak a saját
    // kulcsára iratkozik fel). Érték: [{peer, color, range}]. Csak a kijelölés jön át, a gépelt szöveg nem.
    const peerCells = reactive(new Map());
    function receiveCells(frame) {
      if (!frame) { peerCells.clear(); return; }
      for (const [id, marks] of [...peerCells]) {
        const rest = marks.filter(mark => mark.peer !== frame.cells);
        if (rest.length === marks.length) continue;
        if (rest.length) peerCells.set(id, markRaw(rest)); else peerCells.delete(id);
      }
      if (frame.range) peerCells.set(frame.node, markRaw([...(toRaw(peerCells).get(frame.node) ?? []), {peer: frame.cells, color: frame.color, range: frame.range}]));
    }
    // Közös görgetési helyzet (szövegfájl, CSV, táblázat): aki a dobozt kijelölve görget, annak a helyzetét a többiek
    // élőben követik (receiveScroll), a görgetés végén pedig a dobozhoz mentődik (`scroll`), így a megtekintő és a később
    // érkezők is azt látják. Általános szabály minden görgethető fájltartalomra.
    // A beérkező helyzet simítva (lineáris interpoláció, mint a dobozmozgásnál – glideMotion): a látott helyről a célig
    // annyi idő alatt, amennyi a két utolsó üzenet között eltelt (a küldés ütemében, `motionPace`; a késés egy ütemnyi).
    // Képkocka-ciklus csak úton lévő görgetés alatt (PERF.md 1.); képkockánként csak natív görgetés (nem rétegez újra).
    // Azonnal: rejtett lap, `tnPerf.scrollLerp: false`, két képernyőnyinél nagyobb ugrás.
    // Más szerkesztő éppen húzott vonala (új vonal vagy áthelyezett vonalvég): kurzorazonosító → {edgeID, from, to, …}.
    // Új vonalnál ugyanaz a kék előnézet látszik, mint a húzónál; áthelyezett végnél maga a vonal mozog (displayedEdge),
    // nem egy másolata. A szabad (pontra mutató) vég a beérkező helyek között simítva halad (lineáris interpoláció, a
    // küldés ütemében, mint a dobozmozgás); dobozra kötéskor ugrik. Horgonyos vég (élő .web elem) a fogadónál is mérve
    // (anchorSelectors). Elengedés után (`commit`) a vonal a mentett változás megérkezéséig marad (settleWires), elmaradt
    // húzásnál, a kapcsolat bontásakor vagy hosszú csend után eltűnik.
    const peerWires = shallowRef(new Map());
    const peerWireTimers = new Map();
    let wireStep = null;
    function dropPeerWire(id) {
      clearTimeout(peerWireTimers.get(id));
      peerWireTimers.delete(id);
      if (!peerWires.value.has(id)) return;
      const next = new Map(peerWires.value);
      next.delete(id);
      peerWires.value = next;
    }
    function receiveWire(frame) {
      if (!frame) {
        for (const timer of peerWireTimers.values()) clearTimeout(timer);
        peerWireTimers.clear();
        if (peerWires.value.size) peerWires.value = new Map();
        return;
      }
      const id = frame.wire, known = peerWires.value.get(id);
      clearTimeout(peerWireTimers.get(id));
      if (frame.end || !frame.from || !frame.to) {
        if (!frame.commit || !known) { dropPeerWire(id); return; }
        peerWires.value = new Map(peerWires.value).set(id, {...known, ending: true});
        peerWireTimers.set(id, setTimeout(() => dropPeerWire(id), 5000));
        return;
      }
      const end = sent => sent.node ? {node: sent.node, ...(sent.anchor ? {anchor: sent.anchor} : {}), ...(sent.at ? {at: sent.at} : {})}
        : {point: {x: sent.point[0], y: sent.point[1]}};
      const from = end(frame.from), to = end(frame.to), now = performance.now();
      const gap = known ? now - known.last : Infinity;
      const duration = gap > 3 * motionPace ? motionPace : Math.min(2 * motionPace, Math.max(16, gap));
      // A szabad vég a most látott helyéről indul (ha az előző is szabad pont volt).
      const glide = (shown, next) => shown?.point && next.point && perfOptions.wireLerp !== false && !document.hidden ? shown.point : null;
      const split = Array.isArray(frame.split) && frame.edge && edgeMap.value.has(frame.edge) ? {point: {x: frame.split[0], y: frame.split[1]}} : null;
      peerWires.value = new Map(peerWires.value).set(id, split
        ? {edgeID: null, splitID: frame.edge, from: split, to: split, shownFrom: known?.shownFrom ?? split, shownTo: known?.shownTo ?? split,
          startFrom: known?.splitID === frame.edge ? glide(known.shownFrom, split) : null, startTo: known?.splitID === frame.edge ? glide(known.shownTo, split) : null,
          start: now, duration, last: now}
        : {edgeID: frame.edge && edgeMap.value.has(frame.edge) ? frame.edge : null,
          from, to, shownFrom: from, shownTo: to, startFrom: glide(known?.shownFrom, from), startTo: glide(known?.shownTo, to),
          start: now, duration, last: now});
      peerWireTimers.set(id, setTimeout(() => dropPeerWire(id), 20000));
      if (wireStep == null) wireStep = requestAnimationFrame(stepWires);
    }
    function stepWires(now) {
      wireStep = null;
      let running = false, changed = false;
      const next = new Map(peerWires.value);
      for (const [id, wire] of next) {
        if (!wire.startFrom && !wire.startTo) continue;
        const t = Math.min(1, Math.max(0, (now - wire.start) / wire.duration));
        const along = (start, goal) => start ? {point: {x: start.x + (goal.point.x - start.x) * t, y: start.y + (goal.point.y - start.y) * t}} : goal;
        const shown = {...wire, shownFrom: along(wire.startFrom, wire.from), shownTo: along(wire.startTo, wire.to)};
        if (t >= 1) { shown.startFrom = null; shown.startTo = null; shown.shownFrom = wire.from; shown.shownTo = wire.to; } else running = true;
        next.set(id, shown);
        changed = true;
      }
      if (changed) peerWires.value = next;
      if (running) wireStep = requestAnimationFrame(stepWires);
    }
    // Kettéválasztás a többieknél: a vonal két fele és a csomópont egyszer készül (a húzás elején), a csomópont helye
    // képkockánként csak a helyét változtatja (mint a húzónál, moveInsertion).
    watch(peerWires, wires => {
      const current = peerSplits.value;
      let next = null;
      for (const [id, wire] of wires) {
        if (!wire.splitID) continue;
        let draft = current.get(id);
        if (!draft || draft.original !== wire.splitID) {
          const original = edgeMap.value.get(wire.splitID);
          if (!original) continue;
          const joint = reactive({...makeNode(wire.shownTo.point, "junction"), shape: "ellipse",
            width: junctionSize, height: junctionSize, fill: original.color ?? 3});
          draft = {original: original.id, joint, head: {...copy(original), target: {node: joint.id}, endArrow: false},
            tail: {...copy(original), id: "peer-split-" + joint.id, source: joint.id, sourcePoint: undefined, sourceAnchor: undefined, sourceAt: undefined, startArrow: false, label: ""}};
          (next ??= new Map(current)).set(id, draft);
        }
        const point = wire.shownTo.point;
        if (draft.joint.position.x !== point.x || draft.joint.position.y !== point.y) draft.joint.position = {x: point.x, y: point.y};
      }
      for (const id of current.keys()) if (!wires.get(id)?.splitID) (next ??= new Map(current)).delete(id);
      if (next) peerSplits.value = next;
    });
    // A mentett változás megérkezett: a befejezett húzások ideiglenes vonala helyett a valódi vonal látszik.
    function settleWires() {
      for (const [id, wire] of peerWires.value) if (wire.ending) dropPeerWire(id);
    }
    // Más szerkesztő által húzott meglévő vonalak (a halmaz csak tagváltozáskor új: a jelzők ritkán számolódnak újra).
    let knownPeerDragged = new Set();
    const peerDraggedEdges = computed(() => {
      const ids = new Set([...peerWires.value.values()].map(wire => wire.edgeID).filter(Boolean));
      if (ids.size === knownPeerDragged.size && [...ids].every(id => knownPeerDragged.has(id))) return knownPeerDragged;
      return knownPeerDragged = ids;
    });
    function peerDraggedEdge(original) {
      for (const wire of peerWires.value.values()) if (wire.edgeID === original.id) {
        const edge = {...original};
        setEndpoint(edge, "source", wire.shownFrom);
        setEndpoint(edge, "target", wire.shownTo);
        return edge;
      }
      return null;
    }

    // A görgethető elem függőleges helyzete a közös egységben (CSV: a táblázatnézet sorai, csv-scroll.js; szövegfájl,
    // kód: a forrássorok, text-scroll.js – böngészőnként eltérő sormagasság mellett is ugyanarra a sorra), és vissza.
    const sharedY = (note, y) => csvFromReader(note, textFromReader(note, y));
    const readerY = (note, y) => textToReader(note, csvToReader(note, y));
    const scrollGlides = new Map();                 // doboz → {fromX, fromY, toX, toY, start, duration, last, done}
    let scrollStep = null;
    function receiveScroll(frame) {
      const id = frame.node, note = fileNote(id);
      if (!note || held.value === id) return;
      const toX = frame.x, toY = readerY(note, frame.y), now = performance.now(), known = scrollGlides.get(id);
      if (perfOptions.scrollLerp === false || document.hidden || typeof requestAnimationFrame !== "function"
        || Math.abs(toY - note.scrollTop) > 2 * note.clientHeight || Math.abs(toX - note.scrollLeft) > 2 * note.clientWidth) {
        scrollGlides.delete(id);
        note.scrollLeft = toX;
        note.scrollTop = toY;
        return;
      }
      const gap = known ? now - known.last : Infinity;
      const duration = gap > 3 * motionPace ? motionPace : Math.min(2 * motionPace, Math.max(16, gap));
      scrollGlides.set(id, {fromX: note.scrollLeft, fromY: note.scrollTop, toX, toY, start: now, duration, last: now, done: false});
      if (scrollStep == null) scrollStep = requestAnimationFrame(stepScrolls);
    }
    function stepScrolls(now) {
      scrollStep = null;
      let running = false;
      for (const [id, glide] of scrollGlides) {
        if (glide.done) { if (now - glide.last > 3 * motionPace) scrollGlides.delete(id); continue; }
        const note = fileNote(id);
        if (!note || held.value === id) { scrollGlides.delete(id); continue; }
        const t = Math.min(1, Math.max(0, (now - glide.start) / glide.duration));
        note.scrollLeft = glide.fromX + (glide.toX - glide.fromX) * t;
        note.scrollTop = glide.fromY + (glide.toY - glide.fromY) * t;
        if (t < 1) running = true; else glide.done = true;
      }
      if (running) scrollStep = requestAnimationFrame(stepScrolls);
    }
    // A görgetési helyzet mentése a dobozba (`scroll`) a görgetés vége után 400 ms-mal; ha közben a doboz elengedődik
    // (kijelölés megszűnik, másik doboz), a függő mentés azonnal lefut, így a gyors elengedés sem veszíti el.
    const scrollSaves = new Map();                  // doboz → {timer, save}
    function shareScroll(node, element) {
      if (held.value !== node.id || selected.value?.id !== node.id) return;
      const x = Math.round(element.scrollLeft), y = Math.round(sharedY(element, element.scrollTop));
      live.scroll(node.id, x, y);
      clearTimeout(scrollSaves.get(node.id)?.timer);
      const save = () => {
        scrollSaves.delete(node.id);
        const current = nodeMap.value.get(node.id);
        if (!current) return;
        const next = x || y ? {x, y} : undefined;
        if ((current.scroll?.x ?? 0) === x && (current.scroll?.y ?? 0) === y) return;
        current.scroll = next;
        // A görgetés nem visszavonható lépés: a visszavonás alapállapota is megkapja.
        const base = historyBase?.nodes.find(item => item.id === node.id);
        if (base) { if (next) base.scroll = {...next}; else delete base.scroll; }
        markDirty();
      };
      scrollSaves.set(node.id, {timer: setTimeout(save, 400), save});
    }
    function flushScroll(id) {
      const pending = scrollSaves.get(id);
      if (pending) { clearTimeout(pending.timer); pending.save(); }
    }
    function dropScrollSaves() {
      for (const pending of scrollSaves.values()) clearTimeout(pending.timer);
      scrollSaves.clear();
    }
    // A mentett helyzet érvényesítése a doboz görgethető elemén. A dobozt fogó résztvevőnél csak betöltéskor (ő a
    // forrás); a többieknél minden változáskor. Ha a tartalom még nem töltődött be, a következő rajzoláskor újrapróbálja.
    function applyScroll(node, element, mounted = false) {
      const x = node.scroll?.x ?? 0, y = node.scroll?.y ?? 0, key = x + ":" + y;
      if (element.__scrollKey === key) return;
      if (!mounted && held.value === node.id) { if (!element.__scrollPending) element.__scrollKey = key; return; }
      if (element.querySelector("[data-table-editor]")) return;
      const place = () => {
        const top = readerY(element, y);
        element.scrollLeft = x;
        element.scrollTop = top;
        if (Math.abs(element.scrollLeft - x) <= 1 && Math.abs(element.scrollTop - top) <= 1) {
          element.__scrollKey = key;
          // A helyén áll: a fölötte tartott nyugalmi kép a következő képkockában eltűnhet.
          if (restHandover.has(node.id)) requestAnimationFrame(() => endHandover(node.id));
        }
      };
      place();
      // Csatoláskor (a nyugalmi kép helyére kijelöléskor felépülő élő tartalom) a tartalom még nincs elrendezve: a
      // görgetés 0-ra vágódna, és a saját (fogott) doboz későbbi frissítései szándékosan nem görgetnek – a mentett hely
      // elveszne, a doboz a kép után a tetejére ugrana. Néhány képkockán át újra, amíg el nem éri (2026-12-07).
      if (mounted && element.__scrollKey !== key) {
        let tries = 0;
        element.__scrollPending = true;
        const retry = () => {
          if (!element.isConnected || element.__scrollKey === key) { element.__scrollPending = false; return; }
          place();
          if (element.__scrollKey !== key && ++tries < 60) requestAnimationFrame(retry);
          else { element.__scrollPending = false; endHandover(node.id); }
        };
        requestAnimationFrame(retry);
      }
    }
    // Szövegkörbefuttatás: a konténer szövege kikerüli a közvetlen gyermekdobozait; alapból be van kapcsolva, a
    // konténeren kikapcsolható (`textFlow: false`). Konténerenként a
    // gyermekek helye a konténer közepéhez mérve; csak akkor számol, ha van ilyen konténer a lapon.
    // Húzás közben ritkább újratördelés: az éppen húzott gyermek helye 12 képpontos lépésekre kerekítve számít, így a
    // szöveg csak akkor tördelődik újra, ha a doboz egy lépésnyit elmozdult (a legfeljebb 6 képpontos eltérés a doboz
    // körüli térközön belül marad); a mozdulat végén a pontos hellyel. Csak a húzott dobozra vonatkozik (és csak ha a
    // konténere nem mozog vele): a többi konténer szövege egy idegen doboz húzásától nem változhat. A változatlan akadálylista ugyanaz az objektum marad,
    // így a konténer szövege nem számolódik és nem rajzolódik újra (a konténer húzásakor sem, amikor a gyermekek vele mozognak).
    const noObstacles = new Map();
    const flowStep = 12;
    let knownObstacles = new Map();
    const flowObstacles = computed(() => {
      const moving = liftedNodes.value;
      const place = (value, coarse) => coarse ? Math.round(value / flowStep) * flowStep : value;
      const nodes = board.value?.nodes ?? [];
      const flowing = new Map(nodes.filter(node => node.textFlow !== false && containerIDs.value.has(node.id)).map(node => [node.id, node]));
      if (!flowing.size) return noObstacles;
      const found = new Map();
      const hidden = hiddenNodes.value;
      for (const child of nodes) {
        const parent = flowing.get(child.parent);
        if (!parent || isJunction(child) || hidden.has(child.id)) continue;
        if (!found.has(parent.id)) found.set(parent.id, []);
        const coarse = moving.has(child.id) && !moving.has(parent.id);
        // Közös eltolás (liftShift): a gyereké és a szülőé is számít. A húzási rétegnél (drága témák) és a "dom" rajzolónál a
        // konténer maga is a közösen eltolt csoport tagja (a modellbeli helye a mozdulat végéig nem változik); ha csak a
        // gyerek kapná meg az eltolást, az akadályok a teljes elmozdulással elcsúsznának a konténerhez képest, és a szöveg
        // húzás közben folyamatosan újratördelődne. Két tizedesre kerekítve: a lebegőpontos zaj ne adjon új akadálylistát.
        const shift = id => liftShift.members?.has(id) && liftTick.value >= 0 ? liftShift : null;
        const own = shift(child.id), outer = shift(parent.id), exact = value => Math.round(value * 100) / 100;
        found.get(parent.id).push({x: place(exact(child.position.x + (own?.dx ?? 0) - parent.position.x - (outer?.dx ?? 0)), coarse),
          y: place(exact(child.position.y + (own?.dy ?? 0) - parent.position.y - (outer?.dy ?? 0)), coarse), width: child.width, height: child.height});
      }
      for (const [id, list] of found) {
        const known = knownObstacles.get(id);
        if (known?.length === list.length && known.every((o, i) => o.x === list[i].x && o.y === list[i].y && o.width === list[i].width && o.height === list[i].height)) found.set(id, known);
      }
      knownObstacles = found;
      return found;
    });
    // Markdown forrásnézet: a doboz szövege és a .md fájl színezett, egyenközű nyers
    // szövegként jelenik meg; fiókhoz kötött beállítás (UserPreferences.markdownView), a munkalapot nem érinti.
    const markdownSource = ref(JSON.parse(mount.dataset.preferences || "{}").markdownView === "source");
    const nodeLayouts = new WeakMap();
    const emptyBlocks = [];
    // Gépelés közben az új szöveg feldolgozásáig az objektum utolsó ismert szövege marad látható
    // (azonosító szerint, így akkor sem villan üresre, ha a csomópont objektuma kicserélődik).
    const lastBlocksById = new Map();
    function nodeLayout(node) {
      let layout = nodeLayouts.get(node);
      if (!layout) {
        const text = computed(() => {
          if (!node.text) { lastBlocksById.delete(node.id); return emptyBlocks; }
          const blocks = canvasText.value.get(node.text) ?? lastBlocksById.get(node.id) ?? emptyBlocks;
          lastBlocksById.set(node.id, blocks);
          return blocks;
        });
        const obstacles = computed(() => node.textFlow !== false ? flowObstacles.value.get(node.id) : undefined);
        // Forrásnézetben a nyers szöveg sorai a markdown-színezés szakaszaival (sourceLabelLayout); nem szöveges dobozon a rendes.
        const tokens = computed(() => markdownSource.value && node.text ? highlightTokens(node.text, "md") ?? [] : []);
        layout = computed(() => (markdownSource.value && sourceLabelLayout(node, node.text ?? "", obstacles.value ?? [], tokens.value))
          || labelLayout(node, text.value, obstacles.value));
        nodeLayouts.set(node, layout);
      }
      return layout.value;
    }
    // Célzott állapot dobozonként és vonalanként. A dobozok és vonalak rajzolása korábban közvetlenül
    // olvasta a közös állapotot (kijelölés, jelenlévők, mozdulat, keresés …), ezért bármelyik változására a teljes vászon
    // újrarajzolódott. Most egy összesítő (syncUi) számolja ki elemenként a rájuk vonatkozó jelzőket, és csak annak a
    // kulcsnak szól, amelyiknek a jelzői tényleg megváltoztak; a rajzolás a saját kulcsára iratkozik fel.
    const nodeUi = reactive(new Map()), edgeUi = reactive(new Map());
    const idleNodeUi = markRaw({claimed: false, peerColor: null, own: false, occupied: false, snap: false, candidate: false, editing: false, texting: false,
      container: false, drop: false, resize: false, single: false, textDrag: false, resizing: false, shifted: false});
    const idleEdgeUi = markRaw({mine: false, local: false, peerColor: null, candidate: false, editing: false, dragged: false, moving: false});
    // `untrackedUi`: a hívó nem iratkozik fel a doboz jelzőire (contentBox: a lap határa nem függ a kijelöléstől).
    let untrackedUi = false;
    const rawNodeUi = toRaw(nodeUi);
    const nodeUiOf = id => (untrackedUi ? rawNodeUi : nodeUi).get(id) ?? idleNodeUi;
    const edgeUiOf = id => edgeUi.get(id) ?? idleEdgeUi;
    // A doboz eltolásjelzője (shifted) külön is: a vonalak geometriája (drawnNode) csak ezt olvassa a végdobozaitól, így a
    // doboz kijelölése nem rajzolja újra a hozzá kötött vonalakat és fogantyúikat.
    const nodeShift = reactive(new Map()), rawNodeShift = toRaw(nodeShift);
    const shiftedNode = id => (untrackedUi ? rawNodeShift : nodeShift).has(id);
    // A vonal mozgásjelzői (moving, dragged) külön is: a szelet, a fogantyú és a mozgó réteg csak ezeket olvassa, így a
    // vonal többi jelzőjének változása (kijelölés, kijelölő téglalap) nem rajzolja újra őket (p1000, téglalap: a
    // szeletek 617-szer, a fogantyúk 3240-szer rajzolódtak egy húzás alatt, 2026-12-07).
    // `raised`: a felső rétegben (RaisedWires), minden doboz (a Kiemeltek is) és vonal fölött rajzolódik: a saját (egyetlen)
    // kijelölt vonal, és a saját kijelölt doboz(ok)hoz kötött vonalak (ezek nem jelölődnek ki, csak fölül futnak).
    const edgeMotion = reactive(new Map()), noMotion = markRaw({moving: false, dragged: false, raised: false});
    const edgeMotionOf = id => edgeMotion.get(id) ?? noMotion;
    // A dobozok kikeresése rajzolás közben: nem reaktív tükör (a nodeMap minden mentés után új objektum, és azzal minden
    // vonal újrarajzolódna); a doboz cseréjét a nodeUi kulcsa jelzi. Az összesítő frissíti, a rajzolás előtt.
    let nodeIndex = new Map();
    // Rajzolás közben a nem reaktív tükör, egyébként a mindig friss nodeMap.
    const nodeLookup = () => getCurrentInstance() ? nodeIndex : nodeMap.value;
    // Konténer húzása (PERF.md „Konténer húzása”): sok tartalmú konténernél képkockánként csak a konténer helye
    // változik a modellben; a tartalma (a leszármazottai) a DOM-ban kap közös eltolást (a `transform` attribútum
    // közvetlen átírásával, Vue-újrarajzolás nélkül). A modellbe a mozdulat végén íródik (commitLift).
    // `liftShift`: {members: Set, dx, dy, elements: Map, base: Map}; `liftTick`: képkockánként nő (a vonalak ebből
    // tudják, hogy újra kell számolniuk).
    let liftShift = {};
    const liftTick = ref(0);
    // "dom" rajzoló: a kijelölt csoport húzásakor (batch) a dobozok a saját elemükön kapnak eltolást (batchShift), a doboz
    // rajza a helyén marad – a rajzolás ezért nem a húzás eltolásával számol (a vonalak a drawnNode-dal igen).
    // Más felhasználó mozgatása (motions) ugyanígy: a doboz eleme kap eltolást (motionShift), a rajz a helyén marad. A doboz
    // eleme a modellbeli helyén áll és a dobozon túl levág (NodeBox): ha csak a rajz tolódna el, kicsúszna belőle – a
    // másik kliens húzása alatt a doboz félig vagy egyáltalán nem látszott (2026-12-03).
    // A rajz így a közös `gesture`-t és a `motions`-t sem olvassa: a doboz nem rajzolódik újra minden mozdulatnál
    // (p1000: 2 × 35 ms a kijelölés késésében; PERF.md 7. szabály).
    function renderPosition(node) {
      return node.position;
    }
    function displayPosition(node) {
      if (!shiftedNode(node.id)) return node.position;
      const drag = gesture.value;
      if (drag?.type === "batch" && drag.members.has(node.id)) return shifted(node.position, drag.delta);
      if (motions.value.size) {
        const motion = motionFor(node, nodeLookup());
        if (motion) { const delta = shownDelta(motion); return {x: node.position.x + delta.x, y: node.position.y + delta.y}; }
      }
      return node.position;
    }
    // A közösen eltolt dobozok eltolt alakja képkockánként (liftTick) egyszer készül: a vonalak, a ledobás és a konténerek
    // tagonként sokszor kérik, és a reaktív doboz minden mezőjének másolása (követéssel) drága volt (150 dobozos
    // konténer húzásakor a JS-idő harmada, 2026-12-07). A hívók a liftTick-től függenek, így képkockánként újraszámolnak.
    const liftedCopies = new Map();
    let liftedCopiesTick = -1;
    // A csoporton belüli vonal (mindkét vége a közösen eltolt csoportban, `liftShift.interior`) rajzolásakor a dobozok a
    // modellbeli helyükön számítanak: a vonal rajza nem változik, az eleme kap ugyanolyan eltolást, mint a dobozok
    // (moveGroupLive) – így a mozdulat alatt nem számolódik és nem rajzolódik újra (2026-12-07).
    let liftBypass = 0;
    const batchCopies = new Map();
    let batchCopiesKey = null;
    function drawnNode(id) {
      // Rajzolás közben a nem reaktív tükörből (lásd fent), egyébként a mindig friss nodeMap-ből.
      const node = nodeLookup().get(id);
      // Konténer húzása: a tartalma közös eltolással mozog (liftShift); a vonalak és a ledobás ezzel a hellyel számolnak.
      if (node && !liftBypass && liftShift.members?.has(id) && liftTick.value >= 0) {
        if (liftedCopiesTick !== liftTick.value) { liftedCopies.clear(); liftedCopiesTick = liftTick.value; }
        const known = liftedCopies.get(id);
        if (known?.node === node) return known.copy;
        const copy = {...toRaw(node), position: {x: node.position.x + liftShift.dx, y: node.position.y + liftShift.dy}};
        liftedCopies.set(id, {node, copy});
        return copy;
      }
      if (!node || liftBypass || !shiftedNode(id)) return node;
      // Kijelölt csoport húzása: a tag eltolt alakja képkockánként (a húzás `delta`-ja szerint) egyszer készül.
      const drag = gesture.value;
      if (drag?.type === "batch" && drag.members.has(id) && drag.delta) {
        if (batchCopiesKey !== drag.delta) { batchCopies.clear(); batchCopiesKey = drag.delta; }
        const known = batchCopies.get(id);
        if (known?.node === node) return known.copy;
        const copy = {...toRaw(node), position: shifted(node.position, drag.delta)};
        batchCopies.set(id, {node, copy});
        return copy;
      }
      return {...node, position: displayPosition(node)};
    }
    const edgeGeometries = new WeakMap();
    const wireDrawings = new WeakMap();
    function nestingDirection(source, target) {
      // Szülő nélküli végpontoknál nincs mit keresni – és így a vonal nem függ a teljes dobozlistától
      // (különben minden mentés után minden vonal újrarajzolódna).
      if (!source || !target || (!source.parent && !target.parent)) return 0;
      const index = nodeLookup();
      if (ancestors(target, index).some(node => node.id === source.id)) return 1;
      return ancestors(source, index).some(node => node.id === target.id) ? -1 : 0;
    }

    // A lap útvonalai (vastagsággal) az oda-vissza kötések felismeréséhez (geometry.js reverseWidth). Csak vonal
    // felvételekor, törlésekor, átkötésekor vagy a vastagság változásakor számolódik újra; a tartalma szerint azonos halmaz ugyanaz az objektum marad, így a vonalak nem
    // rajzolódnak újra fölöslegesen.
    let knownRoutes = new Map();
    const routes = computed(() => {
      const next = wireRoutes(sceneEdges.value);
      if (next.size === knownRoutes.size && [...next].every(([route, width]) => knownRoutes.get(route) === width)) return knownRoutes;
      knownRoutes = next;
      return next;
    });
    // Az ellenirányú pár vastagsága útvonalanként külön számított értékként: a vonal csak a saját párjának változására
    // rajzolódik újra. A teljes `routes` olvasásával egy új vonal felvétele vagy törlése mind az 1437 vonalat és a lap
    // határoló dobozát újraszámolta (p1000: az elengedés kezelője 200–500 ms, 2026-12-07).
    const reverseCells = new Map();
    const pairedWidth = edge => {
      if (!edge.source || !edge.target?.node || edge.source === edge.target.node) return 0;
      const route = edge.target.node + ">" + edge.source;
      let cell = reverseCells.get(route);
      if (!cell) reverseCells.set(route, cell = computed(() => routes.value.get(route) ?? 0));
      return cell.value;
    };
    // `trunk`: közös törzs nem-gazda vonalának ága (bundleShape); horgonyos végű vonalnál nem érvényesül.
    const trunkGeometries = new WeakMap();
    function wireGeometry(edge, trunk = null, split = null) {
      let source = drawnNode(edge.source), target = drawnNode(edge.target.node);
      // Horgonyos vég (élő .web doboz eleme): a doboz helyett a horgony téglalapja (geometry.js anchorBox); ismeretlen
      // helyű horgonynál a doboz maga. Az oda-vissza pár eltolása horgonyos vonalnál nem kell.
      // Szabad helyre (CTRL) kötött vég: pontnyi ál-doboz a dobozon belül (geometry.js placedBox); horgony mellett (nagy
      // elem) a horgony téglalapján belül, és csak ha annak helye ismert.
      const anchored = !!(((edge.sourceAnchor || edge.sourceAt) && source) || ((edge.target.anchor || edge.target.at) && target));
      const nested = nestingDirection(source, target);
      // Dobozon kívüli szöveg (név, megjegyzés): a vonal a külső szélénél áll meg – csak mindkét végén bekötött, nem
      // egymásba ágyazott dobozok között; szöveg nélküli doboznál nincs számolás (geometry.js outsideTextBoxes).
      let texts = null;
      if (source && target && !nested) {
        const from = outsideTextBoxes(source), to = outsideTextBoxes(target);
        if (from || to) texts = {source: from && {boxes: from, centre: source.position}, target: to && {boxes: to, centre: target.position}};
      }
      const place = (node, anchor, at) => {
        if (!node) return node;
        if (anchor) {
          const rect = anchorRect(node, anchor);
          return rect ? anchoredBox(node, rect, at) : node;
        }
        return at ? placedBox(node, at) : node;
      };
      source = place(source, edge.sourceAnchor, edge.sourceAt);
      target = place(target, edge.target.anchor, edge.target.at);
      const start = source?.position ?? edge.sourcePoint, end = target?.position ?? edge.target.point;
      const paired = anchored ? 0 : pairedWidth(edge);
      // LowPerformance módban a hidak (kereszteződések ívei) nem rajzolódnak.
      const plain = lowPerformance.value;
      if (anchored) { trunk = null; split = null; }
      const inputs = [trunk, split, graphics.value, edge.type, edge.via, edge.viaAt, edge.hops, plain, nested, paired, paired && edgePaint(edge).lineWidth,
        start.x, start.y, source?.width, source?.height, source?.shape, source?.type,
        end.x, end.y, target?.width, target?.height, target?.shape, target?.type,
        texts?.source?.boxes, texts?.source?.centre.x, texts?.source?.centre.y, texts?.target?.boxes, texts?.target?.centre.x, texts?.target?.centre.y];
      const cache = trunk ? trunkGeometries : edgeGeometries;
      const cached = cache.get(edge);
      if (cached && inputs.every((value, i) => value === cached.inputs[i])) return cached.geometry;
      const geometry = edgeGeometry(edge, id => id === edge.source ? source : target, nested, paired, texts, plain, trunk, split);
      cache.set(edge, {inputs, geometry});
      return geometry;
    }

    // Rajzolás közben a nem reaktív tükörből (nodeLookup): a `nodeMap.value` olvasása minden vonalat a dobozlista minden
    // változására feliratott (egy doboz mozgatása után mind az 1435 vonal újrarajzolódott, 2026-12-07).
    const dataLink = edge => { const lookup = nodeLookup(); return isDataLink(edge, id => lookup.get(id)); };
    function cachedWireDrawing(edge, geometry, cut = "") {
      const plug = dataLink(edge);
      const inputs = [cut, edge.appearance, resolveWireColor(edge), edge.width, edge.size, edge.type, graphics.value.lineScale, edge.startArrow, edge.endArrow, plug];
      const cached = wireDrawings.get(edge);
      if (cached?.geometry === geometry && inputs.every((value, i) => value === cached.inputs[i])) return cached.drawing;
      const drawing = wireDrawing(edge, geometry, plug, cut);
      wireDrawings.set(edge, {geometry, inputs, drawing});
      return drawing;
    }

    // A kompozíció tényleges határoló doboza (dobozok a szövegkilógással, vonalak), ráhagyás nélkül; üres lapon az
    // alapméret az origó körül. A nézet korlátai (pásztázás, legkisebb nagyítás) és a kezdő nézet ebből számolnak.
    const edgeBounds = new WeakMap();
    const endKey = node => node ? [node, node.position.x, node.position.y, node.width, node.height, node.shape, node.type, node.parent] : [null];
    // Két lépésben: a dobozok kiterjedése (nodeExtent) külön számított érték, így egy vonal felvétele, törlése vagy
    // módosítása nem járja be újra az összes dobozt (p1000: új vonal elengedésekor ~15 ms, 2026-12-07). A dobozok
    // változása mindkettőt újraszámolja (a vonalak pontjai a végdobozoktól függnek).
    const nodeExtent = computed(() => {
      let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
      const grow = (x, y, rx, ry) => {
        minX = Math.min(minX, x - rx); maxX = Math.max(maxX, x + rx);
        minY = Math.min(minY, y - ry); maxY = Math.max(maxY, y + ry);
      };
      const byId = new Map();
      for (const node of board.value?.nodes ?? []) {
        // A vonalak megjegyzett pontjainak kulcsa (endKey) a nyers dobozból olvas; a követést ez a két olvasás adja
        // (a fészkelés és az alak a vonal geometriáját változtatja), a hely és a méret a lenti kiterjedésből.
        node.parent; node.shape;
        byId.set(node.id, toRaw(node));
        const {extentX, extentY} = nodeLayout(node);
        // Fájldoboznál nincs szövegelrendezés (a kiterjedés hiányzik vagy NaN): a doboz saját mérete számít.
        grow(node.position.x, node.position.y, Number.isFinite(extentX) ? Math.max(extentX, node.width / 2) : node.width / 2,
          Number.isFinite(extentY) ? Math.max(extentY, node.height / 2) : node.height / 2);
      }
      return {minX, minY, maxX, maxY, byId};
    });
    const contentBox = computed(() => {
      const nodes = nodeExtent.value, byId = nodes.byId;
      let {minX, minY, maxX, maxY} = nodes;
      const grow = (x, y) => {
        minX = Math.min(minX, x); maxX = Math.max(maxX, x);
        minY = Math.min(minY, y); maxY = Math.max(maxY, y);
      };
      // A vonalak geometriája a dobozok jelzőit is olvassa (drawnNode: eltolás húzás közben). A lap határa ettől ne függjön:
      // különben minden kijelölés (a doboz jelzőinek változása) az összes vonal geometriáját újra bejárná (p1000: 15–18 ms
      // a lenyomás kezelőjében). A dobozok helyének változását a fenti ciklus követi (node.position).
      // Vonalanként megjegyzett pontok: a geometria csak annak a vonalnak számolódik újra, amelynek a végdoboza elmozdult
      // vagy megváltozott. A wireGeometry gyorstárának ellenőrzése is vonalanként ~10 µs reaktív olvasás (drawnNode,
      // fészkelés, párok): p1000-en minden doboz elengedésekor ~15 ms volt a kezelőben (2026-12-07). Horgonyos vonal
      // (élő .web doboz eleme, görgetéssel változik) mindig újraszámolódik.
      const look = graphics.value, paths = routes.value;
      untrackedUi = true;
      try {
        for (const edge of board.value?.edges ?? []) {
          const source = byId.get(edge.source), target = byId.get(edge.target?.node);
          const key = edge.sourceAnchor || edge.target?.anchor ? null : [look, edge.type, edge.width, edge.size, edge.appearance, edge.sourceAt, edge.target?.at,
            edge.sourcePoint?.x, edge.sourcePoint?.y, edge.target?.point?.x, edge.target?.point?.y, ...endKey(source), ...endKey(target)];
          const known = key && edgeBounds.get(toRaw(edge));
          let points;
          // Az oda-vissza pár vastagsága (eltolás) csak akkor kerül összevetésre, ha az útvonalak halmaza változott (vonal
          // felvétele, törlése, átkötése): a vonalanként számolt érték p1000-en ~3 ms lenne minden elengedésnél.
          const sameKey = known && key.length === known.key.length && key.every((value, i) => value === known.key[i]);
          const paired = sameKey && known.paths !== paths ? reverseWidth(toRaw(edge), paths) : known?.paired;
          if (sameKey && paired === known.paired) { points = known.points; known.paths = paths; }
          else {
            points = wireGeometry(edge).boundsPoints ?? [];
            if (key) edgeBounds.set(toRaw(edge), {key, points, paths, paired: reverseWidth(toRaw(edge), paths)});
          }
          for (const {x, y} of points) grow(x, y);
        }
      }
      finally { untrackedUi = false; }
      return minX > maxX ? {minX: -360, minY: -240, maxX: 360, maxY: 240} : {minX, minY, maxX, maxY};
    });
    const preferences = JSON.parse(mount.dataset.preferences || "{}");
    const gridVisible = ref(preferences.showGrid ?? true);
    // Teljes képernyő: az eszköztár gombja bekapcsoltként jelzi.
    const fullscreen = ref(!!document.fullscreenElement);
    document.addEventListener?.("fullscreenchange", () => { fullscreen.value = !!document.fullscreenElement; });
    const snapToGrid = ref(preferences.snap ?? false);
    let preferenceWrite = Promise.resolve();
    function savePreferences() {
      if (!user) return;
      const body = JSON.stringify({theme: preferences.theme, showGrid: gridVisible.value, snap: snapToGrid.value,
        markdownView: markdownSource.value ? "source" : undefined, cursorShare: cursorSharing() ? undefined : false});
      preferenceWrite = preferenceWrite.then(async () => checked(await fetch("/api/preferences", {
        method: "POST", keepalive: true, headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body
      }))).catch(error => { problem.value = error.message; });
    }
    function toggleGrid() { gridVisible.value = !gridVisible.value; savePreferences(); }
    function toggleMarkdownSource() { markdownSource.value = !markdownSource.value; savePreferences(); }
    // „Animációk ki” és „Háttér ki” (vezérlősáv): böngészőnként tárolt megjelenítési beállítás, a munkalapot nem érinti
    // (app.css data-still / data-plain). Gyengébb gépen vagy akkumulátorról minimális terhelés.
    const storedFlag = key => { try { return localStorage.getItem(key) === "1"; } catch { return false; } };
    const storeFlag = (key, on) => { try { if (on) localStorage.setItem(key, "1"); else localStorage.removeItem(key); } catch {} };
    // LowPerformance mód (L, „Rács és megjelenítés” csoport): az animációk leállítása és a díszítő háttér kikapcsolása
    // együtt. A korábban külön tárolt két beállítás (tnMotionOff, tnPlainBackground) egyszer átvándorol; a mérőeszközök
    // (bench-idle.js, ?bench=…) a két részt továbbra is külön kapcsolhatják.
    const benchMode = /[?&]bench=/.test(location.search ?? "");
    if (!benchMode && (storedFlag("tnMotionOff") || storedFlag("tnPlainBackground")) && !storedFlag("tnLowPerformance")) {
      storeFlag("tnLowPerformance", true);
      storeFlag("tnMotionOff", false);
      storeFlag("tnPlainBackground", false);
    }
    const lowPerformance = ref(storedFlag("tnLowPerformance"));
    const benchMotionOff = benchMode && storedFlag("tnMotionOff"), benchPlain = benchMode && storedFlag("tnPlainBackground");
    const motionOff = computed(() => lowPerformance.value || benchMotionOff);
    const plainBackground = computed(() => lowPerformance.value || benchPlain);
    function toggleLowPerformance() { lowPerformance.value = !lowPerformance.value; storeFlag("tnLowPerformance", lowPerformance.value); }
    function toggleSnap() { snapToGrid.value = !snapToGrid.value; savePreferences(); }
    // Billentyűs kapcsolás (S, G, L) rövid visszajelzése az üzenetsávban – a „Rács és megjelenítés” csoport zárva van,
    // a gomb állapota nem látszik. 1,5 mp, ha közben más üzenet nem jött.
    function announceToggle(key) {
      const state = {s: ["Rácsra igazítás", snapToGrid], g: ["Saját rács", gridVisible], l: ["LowPerformance mód", lowPerformance]}[key];
      if (!state) return;
      const message = state[0] + ": " + (state[1].value ? "be" : "ki") + " (" + key.toUpperCase() + ")";
      notice.value = message;
      setTimeout(() => { if (notice.value === message) notice.value = ""; }, 1500);
    }
    const gridSpacing = computed(() => board.value?.gridSpacing ?? defaultGridSpacing);
    const gridColor = computed(() => automaticGridColor(paint(board.value?.background, 0)));

    const selected = ref(null);
    const batch = ref(null);
    const searchQuery = ref(null);
    const searchInput = ref(null);
    const searchHistoryKey = "thinknodes/search-history/" + user;
    const searchHistoryLimit = 10;
    let searchHistory = [];
    const searchHistoryIndex = ref(-1);
    try {
      const saved = JSON.parse(window.localStorage?.getItem(searchHistoryKey) ?? "[]");
      if (Array.isArray(saved)) searchHistory = saved.filter(term => typeof term === "string" && term.trim()).slice(0, searchHistoryLimit);
    } catch { /* History is still available in this tab. */ }
    const editingObject = ref(null);
    // A jobb oldali tulajdonságpanel megszűnt (2026-11-27): a mezői a gyors eszközökben vannak (FieldButton); a nevek a
    // vásznon szerkeszthetők. Az állapot mindig „zárt”, így minden szerkesztés a helyben szerkesztés útját járja.
    const objectPanelOpen = ref(false);
    const canvasPanelOpen = ref(false);
    // A projekt Log-számlálója (log-badge.js, a fejléc gombjával közös WebSocket): új bejegyzések · ebből neki szól.
    const logCount = shallowRef(null);
    window.addEventListener("thinknodes-log-counts", event => {
      const count = event.detail?.get?.(decodeURIComponent(path.split("/")[0]));
      if (count?.unseen !== logCount.value?.unseen || count?.direct !== logCount.value?.direct) logCount.value = count ? {...count} : null;
    });
    const logBadge = () => logCount.value?.unseen ? h("span", {class: "log-badge" + (logCount.value.direct ? " is-direct" : ""),
      title: logCount.value.unseen + " új bejegyzés" + (logCount.value.direct ? ", ebből " + logCount.value.direct + " neked szól" : "")},
      logCount.value.direct ? logCount.value.unseen + " · " + logCount.value.direct : String(logCount.value.unseen)) : null;
    // A munkalap megjelenése (téma, paletta, háttér, rácsköz, előnézeti kép): a vászonpanel gombjára a vászon közepén
    // felugró panelben (renderAppearancePopup).
    const appearanceOpen = ref(false);
    const reconnect = ref(null);
    const menu = ref(null);
    const inspector = ref(null);
    const attachmentInput = ref(null);
    let uploadAnchor;
    const uploading = ref(false);
    const canvas = ref(null);
    const canvasPointer = ref(null);
    const view = shallowRef(d3.zoomIdentity);
    const zoomScale = computed(() => view.value.k);
    // A nagyítás 25%-os lépcsőkre kerekítve: a fogantyúk mérete és a vonalak találati szélessége csak lépcsőváltáskor
    // változik, így a legtöbb nagyítási lépés nem rajzol újra vonalat és fogantyút.
    const zoomStep = computed(() => Math.pow(1.25, Math.round(Math.log(view.value.k) / Math.log(1.25))));
    const panning = ref(false);
    const size = ref({width: 0, height: 0});
    const gesture = ref(null);
    // "dom" rajzoló: a kijelölt csoport húzásakor a tagok a saját elemükön kapnak eltolást (lásd renderPosition).
    const batchShift = new Map();
    // A csoporton belüli vonalak (mindkét végük a húzott dobozokhoz kötött): az elemük ugyanazt az eltolást kapja, a rajzuk
    // nem számolódik újra (EdgeView, liftBypass; 2026-12-07). Nem reaktív: a vonal rajza nem függ a húzás állásától.
    const batchInterior = new Set(), batchWires = new Map();
    watch(() => { const drag = gesture.value; return drag?.type === "batch" && drag.moved !== false ? drag.delta : null; }, delta => {
      const drag = gesture.value;
      if (!delta || !drag) {
        for (const elements of batchShift.values()) elements.forEach(steadyRelease); batchShift.clear();
        for (const wire of batchWires.values()) steadyRelease(wire); batchWires.clear(); batchInterior.clear();
        return;
      }
      if (!batchInterior.size) {
        const members = toRaw(drag.members);
        for (const edge of sceneEdges.value) if (members.has(edge.source) && members.has(edge.target?.node)) batchInterior.add(edge.id);
      }
      const shift = "translate(" + delta.x + "px, " + delta.y + "px)";
      for (const id of batchInterior) {
        let wire = batchWires.get(id);
        if (!wire?.isConnected) {
          wire = canvas.value?.querySelector?.('g.wire[data-edge="' + CSS.escape(id) + '"]');
          if (!wire) continue;
          batchWires.set(id, wire);
        }
        steadyTransform(wire, shift);
      }
      for (const id of drag.members) {
        // A doboz SVG-je és (ha van) az élő weboldal csomagolója együtt mozog (nodeElements).
        let elements = batchShift.get(id);
        if (!elements?.every(element => element.isConnected)) {
          elements = nodeElements(id);
          if (!elements.length) continue;
          elements.forEach(steadyLift);
          batchShift.set(id, elements);
        }
        for (const element of elements) steadyTransform(element, "translate(" + delta.x + "px, " + delta.y + "px)");
      }
    }, {flush: "sync"});
    const preview = ref(null);
    const problem = ref("");
    // Semleges állapotüzenet az üzenetsávban (pl. mappa feltöltésének haladása); a hiba (`problem`) elsőbbséget kap.
    const notice = ref("");
    // Figyelmeztetés (sárga) az üzenetsávban: nem hiba, de a felhasználónak tudnia kell (pl. csak olvasható lapon
    // szerkesztési kísérlet, tartalék útra váltás). Magától eltűnik.
    const caution = ref("");
    // Hosszú szerveres számolás (vonalvezetés, dobozrendezés) jelzése: ha a kérés 300 ms-nál tovább tart, az üzenetsávban
    // megjelenik, Megszakítás gombbal (gyors kérésnél semmi nem villan). `abort`: a kérés megszakítása.
    const working = shallowRef(null);
    // A futó számolás haladása („120 / 400”): a jelzés szövege után áll.
    const workCount = ref("");
    function startWork(text, abort) {
      const job = {text, abort};
      job.timer = setTimeout(() => { working.value = job; }, 300);
      return job;
    }
    function workProgress(job, done, total) {
      job.count = total > 1 ? done + " / " + total : "";
      if (working.value === job) workCount.value = job.count;
    }
    function endWork(job) {
      clearTimeout(job.timer);
      if (working.value === job) { working.value = null; workCount.value = ""; }
    }
    watch(working, job => { workCount.value = job?.count ?? ""; });
    // Hosszú számolás a háttérszálon (layout-worker.js; docs/kliens-vezetes-circuit-plan.md 2.): a szál az első kérésnél
    // indul. `cancel`: a szál leállítása (azonnali; a következő kérés újat indít), a várakozó kérések AbortError-ral
    // zárulnak. Háttérszál nélküli környezetben (tesztek) a feladat helyben fut.
    let layoutWorker = null, layoutSeq = 0;
    const layoutJobs = new Map();
    const aborted = () => Object.assign(new Error("megszakítva"), {name: "AbortError"});
    function stopLayoutWorker() {
      layoutWorker?.terminate();
      layoutWorker = null;
      for (const job of layoutJobs.values()) job.reject(aborted());
      layoutJobs.clear();
    }
    function layoutJob(kind, request, onProgress, text = JSON.stringify(request)) {
      if (typeof Worker === "undefined") {
        return {cancel() {}, promise: import("./layout-task.js?v=7").then(module => module.layoutTask(kind, JSON.parse(text), {progress: onProgress}))};
      }
      if (!layoutWorker) {
        layoutWorker = new Worker(new URL("./layout-worker.js?v=7", import.meta.url), {type: "module"});
        layoutWorker.onmessage = ({data}) => {
          const job = layoutJobs.get(data.id);
          if (!job) return;
          if (data.progress) { job.onProgress?.(...data.progress); return; }
          layoutJobs.delete(data.id);
          if (data.error !== undefined) job.reject(new Error(data.error)); else job.resolve(data.result);
        };
        layoutWorker.onerror = event => {
          const failed = [...layoutJobs.values()];
          layoutJobs.clear();
          layoutWorker?.terminate();
          layoutWorker = null;
          for (const job of failed) job.reject(new Error(event.message || "a háttérszál nem indult el"));
        };
      }
      const id = ++layoutSeq;
      const promise = new Promise((resolve, reject) => layoutJobs.set(id, {resolve, reject, onProgress}));
      layoutWorker.postMessage({id, kind, request: text});
      return {promise, cancel: stopLayoutWorker};
    }
    function warnNotice(message, ms = 6000) {
      caution.value = message;
      setTimeout(() => { if (caution.value === message) caution.value = ""; }, ms);
    }
    // Csak olvasható lapon (nincs bejelentkezve, vagy nincs joga) a doboz húzása / dupla kattintása figyelmeztet.
    const readOnlyWarning = mount.dataset.user ? readOnlyReason + " A dobozok nem mozgathatók és nem szerkeszthetők."
      : "Nem vagy bejelentkezve: a lap csak megtekinthető, a dobozok nem mozgathatók és nem szerkeszthetők.";
    let readOnlyPress = null;
    function readOnlyAttempt(event) {
      if (!readOnly) return;
      const onItem = () => !!event.target?.closest?.("[data-node], [data-edge], .node, .node-html, .wire-hit, .wire-line, .web-live");
      if (event.type === "pointerdown") readOnlyPress = event.button === 0 && onItem() ? [event.clientX, event.clientY] : null;
      else if (event.type === "pointermove") {
        if (readOnlyPress && Math.hypot(event.clientX - readOnlyPress[0], event.clientY - readOnlyPress[1]) > 5) { readOnlyPress = null; warnNotice(readOnlyWarning); }
      } else if (event.type === "dblclick") { if (onItem()) warnNotice(readOnlyWarning); }
      else readOnlyPress = null;
    }
    const saving = ref(false);
    const generation = ref(0);
    const savedGeneration = ref(0);
    const dirty = computed(() => generation.value !== savedGeneration.value);
    let zoom;
    let resizeObserver;
    let lastClick;
    let canDeselectOnClick = false;
    // Jobb egérgomb: nyomva tartva és mozgatva pásztáz (d3-zoom, initializeZoom), mozgás nélküli felengedésre a helyi
    // menü nyílik (context). A rightClickSlop képpontnál nagyobb elmozdulás már pásztázás, nem kattintás.
    const rightClickSlop = 5;
    let rightPress = null;

    const peers = ref([]);
    // A projekt bejelentkezett jelenlévői (a szerver `projectPeople` listája: oldaltérkép, más lapok, Chat oldal): aki nincs
    // ezen a lapon, az is látszik a jelenlévők között, szürkén (a felugró ablak mondja meg, hol van).
    const projectPeople = ref([]);
    // Foglalások a WebSocketen (docs/szinkron-modositasok-plan.md, 3b fázis): más kijelölése / elengedése kis keretként
    // érkezik (`hold`, sorszámmal), nem a jelenlét teljes állapotaként. Az úton lévő, régebbi állapot (kisebb `holds`
    // sorszám) foglalásai nem írják felül a már megkapott újabb kereteket.
    let holdSeq = 0;
    const takeParticipants = state => {
      // Szűkített válasz (kijelölés): csak a saját sor jött, a többiek sora és a foglalások sorszáma marad.
      if (state.partial) {
        const own = state.participants.find(peer => peer.mine);
        if (own && peers.value.some(peer => peer.mine)) peers.value = peers.value.map(peer => peer.mine ? own : peer);
        return;
      }
      let list = state.participants;
      if (state.holds < holdSeq) {
        const known = new Map(peers.value.map(peer => [peer.id, peer]));
        list = list.map(peer => peer.mine || !known.has(peer.id) ? peer
          : {...peer, node: known.get(peer.id).node, edge: known.get(peer.id).edge, viewing: known.get(peer.id).viewing, idle: known.get(peer.id).idle,
            grab: known.get(peer.id).grab, wires: known.get(peer.id).wires, group: known.get(peer.id).group, groupEdges: known.get(peer.id).groupEdges});
      } else if (state.holds != null) holdSeq = state.holds;
      peers.value = list;
      if (Array.isArray(state.projectPeople)) projectPeople.value = state.projectPeople;
    };
    const elsewherePeople = computed(() => {
      const here = new Set(peers.value.map(p => p.name));
      return projectPeople.value.filter(p => p.name !== user && !here.has(p.name));
    });
    // Egy jelenlévő avatarja (vnode): a Google-profilkép (kerek, a színével keretezve), vagy a színezett ikon; vendégnél
    // a vendégikon. A fotó csak bejelentkezett nézőnek (photoAddress).
    function peerAvatar(p, className = "peer-avatar") {
      const photo = p.guest ? null : photoAddress(p.photo);
      if (photo) return h("img", {class: className + " avatar-photo", src: photo, alt: "", decoding: "async", "aria-hidden": "true",
        style: p.color ? {"--avatar-ring": p.color} : undefined});
      const avatar = p.guest ? "guest" : p.avatar;
      return avatar ? h("svg", {class: className, viewBox: "0 0 24 24", fill: p.color || "currentColor", "aria-hidden": "true"},
        [h("use", {href: avatarIcon(avatar) + "#a"})]) : null;
    }
    const peerLabel = p => p.guest ? guestName(p.guest) : p.display || p.name;
    const held = ref(null);
    // Elengedéskor a doboz függő görgetés-mentése rögtön megy (shareScroll).
    watch(held, (now, before) => { if (before != null && before !== now) flushScroll(before); }, {flush: "sync"});
    let heldEdge = null;
    const online = ref(false);
    let baseline;
    function discardDrafts(latest) {
      dropScrollSaves();
      insertion.value = null;
      batch.value = null;
      generation.value = savedGeneration.value;
      gesture.value = null;
      reconnect.value = null;
      preview.value = null;
      motions.value = new Map();
      selected.value = null;
      held.value = null;
      heldEdge = null;
      selectionRequest++;
      inspectNothing();
      editingField = fieldChanged = false;
      forfeited.clear();
      undo.value = [];
      redo.value = [];
      historyBase = copy(latest);
      board.value = copy(latest);
      setBaseline(latest);
    }
    // A nyugtázott lap cseréje a `latest` mély másolatára; a szinkronellenőrzés kész objektumkódjai a változatlan
    // objektumokról a másolatukra kerülnek (a tartalmuk azonos), így mentés után csak a megváltozottak számolódnak újra.
    function setBaseline(latest) {
      baseline = copy(latest);
      carryPrints(latest, baseline);
    }
    let queued = Promise.resolve();
    let saveTimer;
    let selectionRequest = 0;
    const params = new URLSearchParams(window.location?.search);
    let initialNode = params.get("node"), initialEdge = params.get("edge");
    // A Log munkalap-hivatkozása (@/lap@x,y,nagyítás): a nézet közepe ez a vászonpont lesz.
    let initialPoint = ["x", "y"].every(key => Number.isFinite(Number(params.get(key))) && params.get(key) !== null)
      ? {x: Number(params.get("x")), y: Number(params.get("y")), k: Number(params.get("k")) || null} : null;
    // A nyers objektumról (toRaw): a reaktív burkon át minden mező olvasása a Vue követésén ment át (p1000-en a
    // visszavonás egy másolata kb. 20 ms volt, ennek nagy része a burok `get`-je, 2026-12-07).
    const copy = value => JSON.parse(JSON.stringify(toRaw(value)));
    // Ugyanaz-e `a` (élő objektum) JSON-alakja, mint `b` (JSON-másolat): a nem definiált mezők és a függvények nem
    // számítanak (a JSON elhagyja őket), a tömb nem definiált eleme null.
    function sameAsCopy(a, b) {
      if (a === b) return true;
      if (typeof a !== "object" || a === null || typeof b !== "object" || b === null) return false;
      if (Array.isArray(a)) {
        if (!Array.isArray(b) || a.length !== b.length) return false;
        for (let i = 0; i < a.length; i++) if (!sameAsCopy(a[i] === undefined || typeof a[i] === "function" ? null : a[i], b[i])) return false;
        return true;
      }
      if (Array.isArray(b)) return false;
      let count = 0;
      for (const key in a) {
        const value = a[key];
        if (value === undefined || typeof value === "function") continue;
        count++;
        if (!(key in b) || !sameAsCopy(value, b[key])) return false;
      }
      return count === Object.keys(b).length;
    }
    // Új lapállapot átvétele (mentés válasza, távoli frissítés, visszavonás) a lap, a dobozok és a vonalak objektumának
    // cseréje nélkül (editor-history.js mergeWorksheet). Korábban a lap cseréje minden rajzolót újrafuttatott, amely a
    // lap bármely mezőjét olvassa (háttér, téma), a megváltozott doboz új objektuma pedig a dobozlista cseréjével minden
    // konténerben ülő dobozt: elengedés és visszavonás után mind az 1000 doboz újrarajzolódott (2026-12-07).
    function adoptBoard(next) {
      if (board.value) mergeWorksheet(board.value, next, toRaw);
      else board.value = next;
    }
    // Szűkített átvétel (collaboration.js scopedChange): a `base` → `latest` változás csak a megadott, meglévő dobozok és
    // vonalak mezőit érinti – a helyi lap és a visszavonás alapja objektumonként fésülődik össze, a lap többi részéhez
    // nem nyúl (nincs teljes lapmásolat és ezer dobozos összevetés; a nem érintett dobozok nem rajzolódnak újra).
    // Hamis, ha nem alkalmazható: ekkor a hívó a teljes összefésülést futtatja. Nem alkalmazható lemondott doboznál
    // (alignForfeited) és élő adatkapcsolatú struktúra-konténer mellett sem (structureTexts), `tnPerf.scopedRebase:
    // false` pedig kikapcsolja. A `latest` érintett objektumai a hívónál maradnak (a nyugtázott lap részei): a helyi
    // lapba másolatuk kerül.
    function adoptScoped(base, latest, nodes, edges, trusted) {
      if (perfOptions.scopedRebase === false || forfeited.size || !board.value) return false;
      const raw = toRaw(board.value);
      if (raw.nodes.some(node => node.structure)) return false;
      const scope = scopedChange(base, latest, nodes, edges, trusted);
      if (!scope) return false;
      const history = {nodes: null, edges: null};
      for (const {list, before, after} of scope) {
        const index = raw[list].findIndex(item => item.id === before.id);
        // A helyben törölt objektum törölt marad.
        if (index >= 0) patchEntity(board.value[list][index], rebaseEntity(list, before, toRaw(raw[list][index]), copy(after)), toRaw);
        const past = historyBase[list].findIndex(item => item.id === before.id);
        if (past >= 0) {
          history[list] ??= historyBase[list].slice();
          history[list][past] = rebaseEntity(list, before, history[list][past], copy(after));
        }
      }
      historyBase = {...historyBase, revision: latest.revision, nodes: history.nodes ?? historyBase.nodes, edges: history.edges ?? historyBase.edges};
      if (raw.revision !== latest.revision) board.value.revision = latest.revision;
      return true;
    }
    // Átvett (lemondott) dobozok: a saját AI ügynök vagy tétlenség után más vette át őket. A még el nem mentett helyi
    // módosításuk elvész, nem írja felül az átvevőét: a következő összefésülésig (frissítés, mentés) minden összefésülés
    // előtt a közös állapotukat kapják (forfeitNodes), utána a halmaz kiürül.
    const forfeited = new Set();
    function alignForfeited(base) {
      if (!forfeited.size || !base || !board.value) return;
      board.value.nodes = forfeitNodes(board.value.nodes, base, forfeited);
      if (historyBase?.nodes) historyBase.nodes = forfeitNodes(historyBase.nodes, base, forfeited);
    }
    function forfeitNode(id) {
      forfeited.add(id);
      // A szövegszerkesztés mentés nélkül zárul (a `held` figyelője így nem rögzíti a gépelést).
      if (textEdit.value === id) { textEdit.value = null; editingField = fieldChanged = false; }
      if (nameEdit.value === id) nameEdit.value = null;
      // A szövegfájl függő mentése elmarad, a fájl a mentett változatára áll vissza.
      if (pendingFileSaves.has(id)) {
        clearTimeout(pendingFileSaves.get(id));
        pendingFileSaves.delete(id);
        const node = nodeMap.value.get(id);
        if (node?.file) {
          const key = fileTextKey(node), next = new Map(fileTexts.value);
          next.delete(key);
          unsavedTexts.delete(key);
          fileTexts.value = next;
          const state = new Map(fileSaveState.value);
          state.delete(id);
          fileSaveState.value = state;
          loadFileText(key);
        }
      }
      if (gesture.value?.nodeID === id || gesture.value?.group?.some(n => n.id === id)) {
        gesture.value = null;
        insertion.value = null;
        preview.value = null;
      }
      alignForfeited(baseline);
    }
    // Foglalt doboz: más fogja. A tétlen foglalás (1 perce fogja, és azóta nem csinált semmit) nem akadály: kijelöléskor
    // átvehető (Collaboration.swift select).
    // Csoportzár: más éppen húzott többes kijelölésének dobozai (doboz → résztvevő); a húzás idejére foglaltak.
    const grabHolders = computed(() => {
      const holders = new Map();
      for (const peer of peers.value) if (!peer.mine && peer.grab) for (const id of peer.grab) holders.set(id, peer);
      return holders;
    });
    // Más (nem tétlen) többes kijelölése: a dobozai és vonalai foglaltak, mint az egy kijelölt doboz / vonal; a fogott vonalak
    // közé más egy kijelölt vonala és a húzott csoportjának vonalai is beletartoznak (Collaboration.swift `group`, `select`).
    const selectionHolders = computed(() => {
      const nodes = new Map(), edges = new Map();
      for (const peer of peers.value) {
        if (peer.mine || peer.viewing) continue;
        for (const id of peer.wires ?? []) edges.set(id, peer);
        if (peer.idle) continue;
        if (peer.edge) edges.set(peer.edge, peer);
        for (const id of peer.group ?? []) nodes.set(id, peer);
        for (const id of peer.groupEdges ?? []) edges.set(id, peer);
      }
      return {nodes, edges};
    });
    const occupied = id => peers.value.find(p => !p.mine && !p.viewing && !p.idle && p.node === id) ?? grabHolders.value.get(id) ?? selectionHolders.value.nodes.get(id);
    const edgeHolder = id => selectionHolders.value.edges.get(id);
    const edgeTaken = id => {
      const holder = edgeHolder(id);
      if (holder) takenNotice(holder.name + " már kijelölte ezt a vonalat.");
      return !!holder;
    };
    // Más húzott csoportjának szabad végű vonalai (vonal → a résztvevő közös eltolásának kulcsa): a csoporttal mozognak.
    const grabWires = computed(() => {
      const wires = new Map();
      // Csak vonalakból álló kijelölés húzásánál dobozok nélkül (`grab` üres), csak vonalakkal.
      for (const peer of peers.value) if (!peer.mine && peer.wires) for (const id of peer.wires) wires.set(id, "@" + peer.id);
      return wires;
    });
    const groupBlocked = node => moveGroup(node).some(member => occupied(member.id));
    function enqueue(task) {
      const next = queued.then(task);
      queued = next.catch(() => {});
      return next;
    }

    // A szerver lapjának (`latest`) átvétele: a helyi, még nem mentett módosítások ráépülnek (rebaseWorksheet).
    // `force`: azonos sorszámú lap is átvehető (szinkroneltérés javítása: a letöltött lap az érvényes).
    // `rewound`: a szerver lapja RÉGEBBI sorszámú, mint amit ez a szerkesztő már nyugtázva látott – a lapfájlt a
    // szerveren kicserélték (kézi másolás, visszaállítás mentésből). Ilyenkor a szerver lapja érvényes: a szerkesztő
    // átáll rá (a mentetlen helyi változtatások ráépülnek), különben minden mentése 412-t kapna (2026-12-13).
    function adoptLatest(latest, touched = null, force = false, touchedEdges = null, rewound = false) {
      if (!rewound && (latest.revision < baseline.revision || (latest.revision === baseline.revision && !force))) return;
      if (rewound) { syncOk = null; rewinds = 0; }
      // Más éppen gépelt (ideiglenes) szövege: az objektum mentése megérkezett, vagy a teljes lap jött.
      for (const entry of [...peerTexts.values()]) {
        if (!touched || (entry.kind === "edge" ? touchedEdges?.has(entry.id) : touched.has(entry.id))) endText(entry, false);
      }
      // Más élő átméretezésének ideiglenes mérete (peerRects): a doboz mentése megérkezett (`touched`), illetve a teljes
      // lap jött – innen a szerver állapota érvényes, az eredeti méret már nem áll vissza.
      for (const id of touched ?? [...peerRects.keys()]) endRect(id, false);
      if (latest.resetRevision > baseline.revision) { discardDrafts(latest); return; }
      // Különbség (ismert érintett objektumokkal): ha csak meglévő objektumok mezői változtak, elég őket összefésülni.
      if (touched && !rewound && adoptScoped(baseline, latest, touched, touchedEdges, false)) baseline = latest;
      else {
        alignForfeited(baseline);
        forfeited.clear();
        historyBase = rebaseWorksheet(baseline, historyBase, latest);
        // A más által mentett forrásváltozat nem indít itt szinkront: azt a változtató kliense végzi (structureTexts). Itt,
        // a lap cseréjével egy lépésben, mert a figyelő a következő mikrofeladatban már lefut.
        const structureBefore = structureTexts();
        adoptBoard(rebaseWorksheet(baseline, copy(board.value), latest));
        for (const key of structureTexts()) if (!structureBefore.has(key)) remoteStructureTexts.add(key);
        setBaseline(latest);
      }
      if ((gesture.value?.nodeID && !nodeMap.value.has(gesture.value.nodeID)) ||
          (gesture.value?.edgeID && !edgeMap.value.has(gesture.value.edgeID))) {
        gesture.value = null;
        insertion.value = null;
        preview.value = null;
      }
      if (reconnect.value && !edgeMap.value.has(reconnect.value.edgeID)) {
        reconnect.value = null;
        preview.value = null;
      }
      if (selected.value && !(selected.value.kind === "node" ? nodeMap : edgeMap).value.has(selected.value.id)) clearSelection();
    }
    // A teljes lap letöltése (megnyitás utáni újraszinkron, visszaállítás, és ha a különbségek nem érhetők el).
    // A teljes lap letöltése. A letöltés a `known` sorszám ismerete UTÁN indul, a szerver sorszáma pedig egy lapon belül
    // csak nő: ha a letöltött lap ennél régebbi, a lapot a szerveren kicserélték (`rewound`).
    let rewinds = 0;   // egymás utáni jelenléti válaszok, amelyekben a szerver sorszáma kisebb a nyugtázottnál
    async function refresh() {
      const known = baseline.revision;
      const latest = decodeWorksheet(await (await checked(await fetch(endpoint, {cache: "no-store"}))).json());
      const rewound = latest.revision < known && latest.revision < baseline.revision;
      adoptLatest(latest, null, false, null, rewound);
      if (rewound) {
        const message = "A munkalapot a szerveren kicserélték; a lap újratöltődött.";
        notice.value = message;
        setTimeout(() => { if (notice.value === message) notice.value = ""; }, 4000);
      }
    }
    // --- Szinkronellenőrzés (docs/szinkron-modositasok-plan.md, 8. fázis) ---
    // A hosszú lekérdezés viszi a nyugtázott lap sorszámát és tartalomkódját (sheet-patch.js sheetPrint; a szerveren
    // SheetFingerprint.swift). A szerver az azonos sorszámú lap kódjával veti össze: egyezésnél `synced`, eltérésnél
    // `drift` jön vissza. Eltérésnél a lap csendben újratöltődik (a mentetlen helyi módosítások megmaradnak), és a
    // következő kérés jelenti, mi tért el (az Admin „Rendszer” listájába kerül). Ha a letöltött lap kódja ugyanaz, mint
    // az eltérőnek jelzetté, a két kódoló nem egyezik: az ellenőrzés a munkamenetre kikapcsol (nincs ismétlődő letöltés).
    // A kódok objektumonként készülnek és megmaradnak; a hiányzók rövid szakaszokban, a háttérben számolódnak ki.
    // `tnPerf.syncCheck: false` kikapcsolja; `tnPerf.syncProbe: true`: mérőfelület a próbáknak (`window.__syncProbe`).
    let syncOff = perfOptions.syncCheck === false;
    let syncOk = null;         // {revision, code}, amit a szerver egyezőnek talált: amíg a lap kódja ez, nem megy újra
    let syncHealed = null;     // a következő kéréssel jelentendő javítás
    let syncStrikes = 0;       // egymás utáni javítások egyezés nélkül: háromnál az ellenőrzés kikapcsol (nincs letöltési hurok)
    let syncWarming = null;
    const syncStats = {sent: 0, healed: 0};
    function warmSync() {
      syncWarming = null;
      if (syncOff || !baseline || warmPrints(baseline, 2)) return;
      syncWarming = setTimeout(warmSync, 40);
    }
    function syncFields() {
      const fields = {};
      if (syncHealed) { fields.healed = syncHealed; syncHealed = null; }
      // Más élő átméretezése alatt a nyugtázott lap ideiglenesen eltér (peerRects): addig nincs ellenőrzés.
      if (syncOff || !baseline || peerRects.size || peerTexts.size) return fields;
      if (!warmPrints(baseline, 1)) { syncWarming ??= setTimeout(warmSync, 40); return fields; }
      const code = sheetPrint(baseline).code;
      if (syncOk?.revision === baseline.revision && syncOk.code === code) return fields;
      fields.check = {revision: baseline.revision, code};
      syncStats.sent++;
      return fields;
    }
    function healDrift(revision) {
      return enqueue(async () => {
        // Közben továbblépett a lap: a következő ellenőrzés dönt (az eltérés az új sorszámnál is látszik).
        if (syncOff || baseline.revision !== revision) return;
        const before = sheetPrint(baseline);
        const latest = decodeWorksheet(await (await checked(await fetch(endpoint, {cache: "no-store"}))).json());
        if (latest.revision < baseline.revision) return;
        const fresh = sheetPrint(latest);
        adoptLatest(latest, null, true);
        settleWires();
        syncStats.healed++;
        if (latest.revision !== revision) syncHealed = {revision, kind: "moved"};
        else if (fresh.code === before.code) { syncOff = true; syncHealed = {revision, kind: "codec"}; }
        else {
          const {nodes, edges, sheet, order} = printDifference(before, fresh);
          syncHealed = {revision, kind: "drift", nodes: nodes.slice(0, 20), edges: edges.slice(0, 20), sheet: sheet || undefined, order: order || undefined};
        }
        if (++syncStrikes >= 3 && !syncOff) { syncOff = true; syncHealed = {revision, kind: "repeat"}; }
        console.warn("Szinkroneltérés a " + revision + ". sorszámnál: a lap újratöltve.", syncHealed);
      }).catch(() => {});   // hálózati hiba: a következő ellenőrzés újra jelez
    }
    if (perfOptions.syncProbe) window.__syncProbe = {
      state: () => ({revision: baseline?.revision, verified: syncOk?.revision ?? null, off: syncOff, ...syncStats, code: baseline ? sheetPrint(baseline).code : null,
        current: !!baseline && syncOk?.revision === baseline.revision && syncOk.code === sheetPrint(baseline).code}),
      // Mesterséges eltérés: a doboz a nyugtázott lapon, a helyi lapon és a visszavonás alapján is elmozdul (mintha egy
      // különbség hibásan lett volna alkalmazva) – nem helyi módosítás, a mentés nem viszi.
      corrupt(id, dx = 48) {
        for (const target of [nodeMap.value.get(id), baseline?.nodes.find(node => node.id === id), historyBase?.nodes?.find(node => node.id === id)]) {
          if (!target) continue;
          forgetPrint(target);
          target.position = {x: target.position.x + dx, y: target.position.y};
        }
        return !!nodeMap.value.get(id);
      },
    };
    // Módosításalapú szinkron (docs/szinkron-modositasok-plan.md, 2. fázis): más mentése különbségként érkezik a
    // WebSocketen (`from` → `rev`), és hálózati letöltés nélkül épül a nyugtázott lapra. Csak a soron következő
    // alkalmazható; kimaradt különbségnél pótlás a szobanaplóból (catchUp). A régi út (minden változásnál a teljes lap
    // letöltése, mentéskor a teljes lap feltöltése) 2026-12-13-án megszűnt (9. fázis).
    function adoptPatch(patch) {
      if (patch.from !== baseline.revision) return false;
      const latest = applyPatch(baseline, decodePatch(patch));
      latest.revision = patch.rev;
      adoptLatest(latest, new Set([...(patch.nodes ?? []).map(node => node.id), ...(patch.removedNodes ?? [])]), false,
        new Set([...(patch.edges ?? []).map(edge => edge.id), ...(patch.removedEdges ?? [])]));
      return true;
    }
    // Pótlás: a lemaradt lap a szobanaplóból (csak a különbségek); ha a napló nem ér vissza addig (410), a teljes lap.
    async function catchUp() {
      const response = await fetch("/api/worksheet-changes/" + path + "?since=" + baseline.revision, {cache: "no-store"});
      if (response.ok) {
        const {revision, patches} = await response.json();
        for (const patch of patches) adoptPatch(patch);
        if (baseline.revision >= revision) return;
      }
      await refresh();
    }
    function receiveHold(frame) {
      if (frame.seq < holdSeq) return;
      holdSeq = frame.seq;
      const index = peers.value.findIndex(peer => peer.id === frame.hold && !peer.mine);
      if (index < 0) return;   // még ismeretlen résztvevő: a jelenlét következő állapota hozza
      const peer = peers.value[index], node = frame.node ?? null, edge = frame.edge ?? null, viewing = !!frame.viewing;
      const grab = frame.grab?.length ? frame.grab : undefined, wires = frame.wires?.length ? frame.wires : undefined;
      const group = frame.group?.length ? frame.group : undefined, groupEdges = frame.groupEdges?.length ? frame.groupEdges : undefined;
      const same = (a, b) => (a ?? []).join("\n") === (b ?? []).join("\n");
      if ((peer.node ?? null) === node && (peer.edge ?? null) === edge && !!peer.viewing === viewing && !peer.idle
          && same(peer.grab, grab) && same(peer.wires, wires) && same(peer.group, group) && same(peer.groupEdges, groupEdges)) return;
      const next = peers.value.slice();
      next[index] = {...peer, node, edge, viewing, idle: false, grab, wires, group, groupEdges};
      peers.value = next;
      pruneMotions();
    }
    function receivePatch(patch) {
      enqueue(async () => {
        // A különbség már megérkezhetett más úton (a saját mentés válaszában vagy pótlással): a mozgás ekkor is véget ért
        // (különben a doboz az új helyén az élő eltolással együtt, kétszeresen eltolva maradna).
        if (patch.rev > baseline.revision) {
          if (!adoptPatch(patch)) await catchUp();
          settleWires();
        }
        pruneMotions(new Set((patch.nodes ?? []).map(node => node.id)));
      }).catch(() => {});   // hálózati hiba: a hosszú lekérdezés következő állapota újra pótol
    }

    // A kurzormegosztás bejelentkezve a fiókhoz kötődik (UserPreferences.cursorShare), minden böngészőben ugyanaz.
    if (user && pageRole !== "guest") useAccountCursorSharing(preferences.cursorShare, () => savePreferences());
    // Más húzás közbeni mutatója (mouse.js `anchor`): a simítva megjelenített húzott dobozhoz (csoporthoz), vonalvéghez
    // vagy átméretezett sarokhoz kötve, így vele pontosan együtt mozog. `null`: (még) nem ismert – a mutató marad.
    function cursorFollow(cursorId, point, anchor) {
      const grip = anchor.grip ?? [0, 0];
      const holder = () => peers.value.find(peer => peer.id === cursorId && !peer.mine);
      if (anchor.follow === "box") {
        const grab = motions.value.get("@" + cursorId), node = grab ? null : holder()?.node;
        const motion = grab ?? (node ? motions.value.get(node) : null);
        const delta = motion?.delta ? shownDelta(motion) : null;
        return delta ? {x: point.x + delta.x, y: point.y + delta.y} : null;
      }
      if (anchor.follow === "source" || anchor.follow === "target") {
        const wire = peerWires.value.get(cursorId), end = wire && (anchor.follow === "source" ? wire.shownFrom : wire.shownTo);
        return end?.point ? {x: end.point.x + grip[0], y: end.point.y + grip[1]} : null;
      }
      if (anchor.follow === "corner") {
        const node = holder()?.node, rect = node ? peerRects.get(node)?.shown : null, [sx, sy] = anchor.corner ?? [1, 1];
        return rect ? {x: rect[0] + sx * rect[2] / 2 + grip[0], y: rect[1] + sy * rect[3] / 2 + grip[1]} : null;
      }
      return null;
    }
    // A tömör mutatókeret megjelenítési adatai a jelenlét sorából, ha a teljes keret (még) nem jött meg.
    const cursorLook = id => peers.value.find(peer => !peer.mine && peer.id === id);
    const mouse = sharedMouse((point, anchor, marquee) => live.cursor(point, anchor, marquee), {pace: motionPace, follow: cursorFollow, who: cursorLook});
    watch([motionTick, motions, peerWires], () => mouse.refresh());
    // Saját húzás közben a mutató nem megy külön: a többiek a húzott objektummal együtt rajzolják. Csak amíg a húzás
    // valóban megy a többieknek (a doboz foglalása megjött, a csoport lefoglalva – 2000 tag fölött nincs élő
    // csoportmozgás –, az átméretezés élő, a vonalvég szabad pont, nem dobozra kötött): különben a mutató a lenyomás
    // helyén ragadna, ezért ilyenkor a szokásos módon megy.
    const roundGrip = (pointer, end) => [Math.round((pointer.x - end.x) * 10) / 10, Math.round((pointer.y - end.y) * 10) / 10];
    const cursorAnchor = computed(() => {
      const drag = gesture.value;
      if (!drag?.moved || readOnly) return null;
      if ((drag.type === "move" && drag.sharing) || (drag.type === "batch" && drag.grab)) return {follow: "box"};
      if (drag.type === "resize" && drag.shared && drag.original) {
        const corner = {x: drag.original.position.x + drag.sx * drag.width / 2, y: drag.original.position.y + drag.sy * drag.height / 2};
        return {follow: "corner", corner: [drag.sx, drag.sy], grip: roundGrip(drag.initial, corner)};
      }
      if (drag.type === "endpoint" && drag.endPosition && drag.position && !preview.value?.attachment?.node) {
        return {follow: drag.end, grip: roundGrip(drag.initial, drag.position)};
      }
      if (drag.type === "wire" && drag.delta) {
        const start = edgeEndpoint(edgeMap.value.get(drag.edgeID) ?? {}, "source")?.point;
        return start ? {follow: "source", grip: roundGrip(drag.initial, start)} : null;
      }
      if (drag.type === "cable" && preview.value?.edge?.target?.point) return {follow: "target"};
      if (drag.type === "split" && insertion.value?.original && insertion.value.points?.[0]) {
        const origin = insertion.value.points[0];
        return {follow: "source", grip: roundGrip(drag.initial, {x: origin.x, y: origin.y})};
      }
      return null;
    });
    watch(() => JSON.stringify(cursorAnchor.value), key => {
      if (key && key !== "null") mouse.anchor(gesture.value?.initial, JSON.parse(key));
      else mouse.release();
    });
    // A kijelölő téglalap a többieknél is látszik (a mutatómegosztással együtt): a kezdőpontja a mutatókerettel megy, a
    // másik sarka maga a mutató. Csak a kezdetén, a végén és az érintő mód váltásakor változik.
    watch(() => {
      const drag = gesture.value;
      return drag?.type === "rectangle" && !readOnly ? [drag.initial.x, drag.initial.y, drag.touching ? 1 : 0].join() : "";
    }, key => {
      const [x, y, touching] = key ? key.split(",").map(Number) : [];
      mouse.mark(key ? {x, y} : null, touching === 1);
    });
    const laser = sharedLaser(frame => live.laser(frame), () => peers.value.find(p => p.mine)?.color);
    // Ideiglenes rajz a vászon fölötti canvason (perfOptions.overlay = "canvas", alap; "svg": a vászon-SVG-ben, régi):
    // a többiek egérmutatói és a kijelölő téglalap. A vászon-SVG-ben minden változásuk a vászon festését váltotta ki.
    const overlayCanvas = perfOptions.overlay !== "svg";
    if (overlayCanvas) mouse.paintOn(laser);
    // Aki kilépett a munkalapról, annak a rajza (lézer, filc) a többieknél eltűnik.
    watch(peers, list => { laser.retain(list.map(p => p.id)); mouse.preload(list); });
    // Csevegés: csak bejelentkezett felhasználónak (chat.js).
    const chat = user ? sharedChat({path, csrf, me: () => user, account: user, admin: () => pageRole === "admin"}) : null;
    // A nézet vagy a vászon mérete változott: a többiek mutatója újrarajzolódik, a sajátom munkalappontja újra megy (az
    // álló egér alatt is más pont van).
    watch([view, size], () => { mouse?.rescale(); mouse?.retrack(); });
    // A ténylegesen látható vászonterület: a vászon puffere miatt nagyobb az ablaknál, ezért a vászonterület (.canvas-area)
    // számít, az ablakra vágva, a fölötte lévő, nyitott tulajdonságpanelek nélkül (az üres panel-oszlop nem takar).
    function pingBounds() {
      return visibleBounds(canvas.value?.closest?.(".canvas-area") ?? canvas.value, [...document.querySelectorAll(".inspector-column > *")]);
    }
    // --- Előadás (prezentáció mód) ---
    // Az előadó kerete a képernyőjéhez kötött: alapból a teljes látható vászonterülete (annak aránya), amelyet menet
    // közben a sarkoknál átméretezhet és a fogónál mozgathat; pásztázáskor / nagyításkor vele mozog. A keret munkalap-
    // koordinátában megy a követőknek, akiknél pontosan kitölti a látható területet (azonos felbontásnál azonos kép); ha
    // más a képarány, a kereten kívüli részt halványító maszk jelzi.
    // Mód (az előadó választja): „invite” – aki maga mozgatja a vásznat, leválik, és visszatérhet; „forced” – a követő
    // nem mozgathatja a nézetet.
    const presentation = shallowRef(null);   // {presenter, name, color, avatar, mode, rect} a szerverről
    const presentRect = shallowRef(null);    // az előadó legutóbbi kerete: [x, y, szélesség, magasság]
    const following = ref(true);
    const presentChooser = ref(false);
    const presentBox = ref({left: 0, top: 0, right: 1, bottom: 1});   // az előadó kerete a látható terület arányában
    const drawingFrame = ref(false);                                   // az előadó éppen új keretet rajzol
    const presenting = computed(() => !!presentation.value && presentation.value.presenter === peers.value.find(p => p.mine)?.id);
    const forcedFollow = () => !!presentation.value && !presenting.value && presentation.value.mode === "forced";
    function receivePresentation(next) {
      const previous = presentation.value;
      if (JSON.stringify(previous ?? null) === JSON.stringify(next ?? null)) return;
      presentation.value = next ?? null;
      if (!next) { presentRect.value = null; return; }
      if (previous?.presenter !== next.presenter || previous?.mode !== next.mode) following.value = true;
      if (presenting.value) sendPresentRect();
      else if (next.rect && JSON.stringify(next.rect) !== JSON.stringify(presentRect.value)) {
        presentRect.value = next.rect;
        applyFollow();
      }
    }
    function receivePresentFrame(frame) {
      if (!frame || frame.present !== presentation.value?.presenter || presenting.value) return;
      if (frame.goto) { if (following.value || forcedFollow()) followPresenter(frame.goto); return; }
      presentRect.value = frame.rect;
      applyFollow();
    }
    // Előadás közben lapváltás: az előadó laplinkre kattint vagy a fejlécben lapot léptet – a csatlakozott (követő) résztvevők
    // vele mennek. Az előadó a címet a WebSocketen küldi, és az új lapon ugyanabban a módban magától folytatja az előadást
    // (sessionStorage, fél percig érvényes); a követők a cím megnyitása előtt mentenek, mint a saját navigációjuknál.
    const presentResumeKey = "thinknodes:present-resume";
    const ownAddress = href => { try { const url = new URL(href, location.href); return url.origin === location.origin ? url.pathname + url.search : null; } catch { return null; } };
    // A jelzés HTTP-kérés (nem a WebSocket): a lap elhagyásakor a socketre írt üzenet elveszhetne. A navigáció a nyugtát
    // legfeljebb 1,5 mp-ig várja; hiba esetén is továbblép (a követők ilyenkor maradnak).
    async function presentLeaving(href) {
      const target = presenting.value && ownAddress(href);
      if (!target) return;
      try { sessionStorage.setItem(presentResumeKey, JSON.stringify({mode: presentation.value.mode, at: Date.now()})); } catch {}
      await Promise.race([live.presentGoto(target).catch(() => {}), new Promise(resolve => setTimeout(resolve, 1500))]);
    }
    async function followPresenter(href) {
      const target = ownAddress(href);
      if (!target || target === location.pathname + location.search) return;
      if (dirty.value) await save();
      if (!dirty.value) location.assign(target);
    }
    // Az új lapon: ha az előadó innen lépett át (fél percen belül) és más nem ad elő, az előadás ugyanabban a módban folytatódik.
    let presentResumeChecked = false;
    function resumePresentation(state) {
      if (presentResumeChecked) return;
      presentResumeChecked = true;
      let resume = null;
      try { resume = JSON.parse(sessionStorage.getItem(presentResumeKey) ?? "null"); sessionStorage.removeItem(presentResumeKey); } catch {}
      if (!resume || !["invite", "forced"].includes(resume.mode) || Date.now() - resume.at > 30000 || readOnly || !user) return;
      if (state.presentation && state.presentation.presenter !== state.participants?.find(p => p.mine)?.id) return;
      startPresentation(resume.mode);
    }
    // Képernyőpont ↔ munkalap-pont a nézet transzformációjából (a d3 koordinátái a vászonterülethez képest értendők).
    function viewWorld(screenX, screenY, transform = view.value) {
      const area = zoomHost()?.getBoundingClientRect(), [cx, cy] = center();
      if (!area) return null;
      return {x: (screenX - area.left - transform.x) / transform.k - cx, y: (screenY - area.top - transform.y) / transform.k - cy};
    }
    function presenterRect(transform = view.value) {
      const b = pingBounds(), f = presentBox.value;
      if (!b || !b.width || !b.height) return null;
      const p0 = viewWorld(b.left + f.left * b.width, b.top + f.top * b.height, transform);
      const p1 = viewWorld(b.left + f.right * b.width, b.top + f.bottom * b.height, transform);
      if (!p0 || !p1) return null;
      return [p0.x, p0.y, p1.x - p0.x, p1.y - p0.y].map(value => Math.round(value * 10) / 10);
    }
    let presentTimer = null, presentLatest = null;
    function sendPresentRect(transform) {
      if (!presenting.value) return;
      presentLatest = transform ?? view.value;
      if (presentTimer) return;
      presentTimer = setTimeout(() => {
        presentTimer = null;
        const rect = presenterRect(presentLatest);
        if (rect) live.present(rect);
      }, 80);
    }
    // A követő nézete: a keret kitölti a látható területet. A nézetváltás a görgős nagyításhoz hasonlóan megy (mozdulat
    // közben csak a CSS-réteg mozog, nyugalomban rajzol újra), így a folyamatos követés nem rajzolja újra a lapot minden lépésnél.
    function applyFollow() {
      const rect = presentRect.value;
      if (!rect || presenting.value || !following.value) return;
      fitRect(rect, true);
    }
    // A nézet úgy, hogy a munkalap `rect` téglalapja (x, y, szélesség, magasság) kitöltse a látható területet.
    function fitRect(rect, presentation = false) {
      if (!Array.isArray(rect) || rect.length !== 4 || !zoom) return;
      const bounds = pingBounds(), area = zoomHost()?.getBoundingClientRect();
      if (!bounds || !area || !bounds.width || !bounds.height) return;
      const [x, y, w, h] = rect, [cx, cy] = center();
      if (!(w > 0 && h > 0)) return;
      const k = limit(Math.min(bounds.width / w, bounds.height / h), 0.0005, maxScale);
      const tx = bounds.left + bounds.width / 2 - area.left, ty = bounds.top + bounds.height / 2 - area.top;
      d3.select(zoomHost()).call(zoom.transform, d3.zoomIdentity.translate(tx - k * (x + w / 2 + cx), ty - k * (y + h / 2 + cy)).scale(k),
        null, {type: "wheel", presentation});
    }
    async function startPresentation(mode) {
      presentChooser.value = false;
      presentBox.value = {left: 0, top: 0, right: 1, bottom: 1};
      try { receivePresentation((await live.presentStart(mode)).presentation); }
      catch (error) { problem.value = error.message; }
    }
    async function stopPresentation() {
      try { receivePresentation((await live.presentStop()).presentation); }
      catch (error) { problem.value = error.message; }
    }
    function returnToPresentation() { following.value = true; applyFollow(); }
    // A keret a vásznon (munkalap-koordinátában): csak a levált követőnek, hogy lássa, hol tart az előadás.
    function presentationFrame() {
      if (!presentation.value || presenting.value || following.value) return null;
      const rect = presentRect.value;
      if (!rect) return null;
      const [x, y, width, height] = rect;
      return h("rect", {class: "presentation-frame", x, y, width, height, fill: "none", stroke: presentation.value.color || "#3e63dd",
        "stroke-width": 2, "stroke-dasharray": "10 7", "vector-effect": "non-scaling-stroke", "pointer-events": "none", "data-editor-only": ""});
    }
    // A keret a képernyőn (a vászonterülethez képest): az előadónál a saját kerete, a követőnél a kitöltött terület.
    // Közvetlenül a keretből számolva, így a követés mozdulata közben sem késik.
    function overlayBox() {
      const area = zoomHost()?.getBoundingClientRect(), b = pingBounds();
      if (!area || !b || !b.width || !b.height) return null;
      if (presenting.value) {
        const f = presentBox.value;
        return {left: b.left - area.left + f.left * b.width, top: b.top - area.top + f.top * b.height,
          width: (f.right - f.left) * b.width, height: (f.bottom - f.top) * b.height};
      }
      const rect = presentRect.value;
      if (!rect || !following.value) return null;
      const k = Math.min(b.width / rect[2], b.height / rect[3]), width = rect[2] * k, height = rect[3] * k;
      return {left: b.left - area.left + (b.width - width) / 2, top: b.top - area.top + (b.height - height) / 2, width, height};
    }
    // Az előadó a keretet a sarkoknál méretezi, a felső fogónál mozgatja (a látható terület arányában, azon belül).
    function dragPresentBox(event, mode) {
      event.preventDefault();
      event.stopPropagation();
      const b = pingBounds();
      if (!b || !b.width || !b.height) return;
      const target = event.currentTarget, start = {x: event.clientX, y: event.clientY, box: {...presentBox.value}};
      target.setPointerCapture?.(event.pointerId);
      const move = e => {
        const dx = (e.clientX - start.x) / b.width, dy = (e.clientY - start.y) / b.height, s = start.box, next = {...s};
        if (mode === "move") {
          const w = s.right - s.left, hgt = s.bottom - s.top;
          next.left = limit(s.left + dx, 0, 1 - w); next.top = limit(s.top + dy, 0, 1 - hgt);
          next.right = next.left + w; next.bottom = next.top + hgt;
        } else {
          if (mode.includes("w")) next.left = limit(s.left + dx, 0, s.right - .05);
          if (mode.includes("e")) next.right = limit(s.right + dx, s.left + .05, 1);
          if (mode.includes("n")) next.top = limit(s.top + dy, 0, s.bottom - .05);
          if (mode.includes("s")) next.bottom = limit(s.bottom + dy, s.top + .05, 1);
        }
        presentBox.value = next;
        sendPresentRect();
      };
      const up = () => { for (const [type, fn] of [["pointermove", move], ["pointerup", up], ["pointercancel", up]]) target.removeEventListener(type, fn); };
      target.addEventListener("pointermove", move);
      target.addEventListener("pointerup", up);
      target.addEventListener("pointercancel", up);
    }
    // Új keret rajzolása: húzás a látható vásznon (a keret a húzott téglalap lesz); Esc megszakítja.
    function drawPresentBox(event) {
      event.preventDefault();
      event.stopPropagation();
      const b = pingBounds();
      if (!b || !b.width || !b.height) return;
      const target = event.currentTarget;
      target.setPointerCapture?.(event.pointerId);
      const fx = x => limit((x - b.left) / b.width, 0, 1), fy = y => limit((y - b.top) / b.height, 0, 1);
      const x0 = fx(event.clientX), y0 = fy(event.clientY);
      const move = e => {
        const x1 = fx(e.clientX), y1 = fy(e.clientY);
        presentBox.value = {left: Math.min(x0, x1), top: Math.min(y0, y1), right: Math.max(x0, x1), bottom: Math.max(y0, y1)};
      };
      const up = e => {
        move(e);
        const f = presentBox.value;
        if (f.right - f.left < .05 || f.bottom - f.top < .05) presentBox.value = {left: 0, top: 0, right: 1, bottom: 1};
        drawingFrame.value = false;
        sendPresentRect();
        for (const [type, fn] of [["pointermove", move], ["pointerup", up], ["pointercancel", up]]) target.removeEventListener(type, fn);
      };
      target.addEventListener("pointermove", move);
      target.addEventListener("pointerup", up);
      target.addEventListener("pointercancel", up);
    }
    // A maszk és a keretvonal a vezérlők alatt van (azokat nem halványítja), a fogók és a rajzoló réteg fölöttük.
    function presentationOverlay() {
      if (!presentation.value) return null;
      void size.value;   // ablakméret-változáskor újraszámol
      const box = overlayBox();
      if (!box) return null;
      const color = presentation.value.color || "#3e63dd";
      const style = {left: box.left + "px", top: box.top + "px", width: box.width + "px", height: box.height + "px", "--presentation-color": color};
      const f = presentBox.value, partial = f.left > 0 || f.top > 0 || f.right < 1 || f.bottom < 1;
      return [
        h("div", {class: "presentation-overlay", style, "aria-hidden": "true"}),
        presenting.value && partial && !drawingFrame.value ? h("div", {class: "presentation-controls", style}, [
          ...["nw", "ne", "sw", "se"].map(corner => h("span", {class: "presentation-handle", "data-corner": corner,
            title: "Keret méretezése", onPointerdown: event => dragPresentBox(event, corner)})),
          h("span", {class: "presentation-move", title: "Keret mozgatása", onPointerdown: event => dragPresentBox(event, "move")}),
        ]) : null,
        presenting.value && drawingFrame.value ? h("div", {class: "presentation-draw", style: {"--presentation-color": color},
          title: "Húzd ki az előadás keretét", onPointerdown: drawPresentBox}) : null,
      ];
    }
    // Sáv a vászon tetején: az előadónál a mód és a befejezés, a követőnél ki ad elő, és a leválás / visszatérés.
    function presentationBar() {
      const chooser = presentChooser.value && !presenting.value ? h("div", {class: "presentation-chooser panel", role: "dialog",
        "aria-label": "Előadás indítása", onPointerdown: event => event.stopPropagation()}, [
        h("strong", null, "Előadás indítása"),
        h("p", {class: "muted"}, "A többiek a te látható vásznadat követik. A keretet a sarkoknál méretezheted, a felső fogónál mozgathatod."),
        button("Felkérés – a többiek leválhatnak", () => startPresentation("invite"), {symbol: "present"}),
        button("Kötelező követés", () => startPresentation("forced"), {symbol: "lock"}),
        button("Mégse", () => { presentChooser.value = false; }, {symbol: "close"}),
      ]) : null;
      const p = presentation.value;
      if (!p) return chooser;
      if (chooser) return chooser;
      const presenterPeer = peers.value.find(peer => peer.id === p.presenter);
      const mode = p.mode === "forced" ? "kötelező követés" : "felkérés";
      const box = presentBox.value, partial = box.left > 0 || box.top > 0 || box.right < 1 || box.bottom < 1;
      const parts = presenting.value ? [
        h("span", {class: "presentation-label"}, "Előadás · " + mode),
        button(drawingFrame.value ? "Húzd ki a keretet…" : "Keret rajzolása", () => { drawingFrame.value = !drawingFrame.value; },
          {symbol: "aspect", title: "Az előadás keretének kijelölése húzással (Esc: mégse)", "aria-pressed": drawingFrame.value}),
        partial ? button("Teljes nézet", () => { presentBox.value = {left: 0, top: 0, right: 1, bottom: 1}; sendPresentRect(); },
          {symbol: "fit", title: "A keret a teljes látható vászon"}) : null,
        button("Befejezés", stopPresentation, {symbol: "close"}),
      ] : [
        peerAvatar(p),
        h("span", {class: "presentation-label", style: p.color ? {color: p.color} : undefined}, p.name),
        h("span", null, " előad · " + mode + (presenterPeer?.away ? " · nem aktív" : "")),
        p.mode === "forced" ? null : following.value
          ? button("Leválás", () => { following.value = false; }, {symbol: "unlink"})
          : button("Vissza az előadáshoz", returnToPresentation, {symbol: "present"}),
        pageRole === "admin" ? button("Befejezés", stopPresentation, {symbol: "close", title: "Az előadás befejezése (admin)"}) : null,
      ];
      return h("div", {class: "presentation-bar", "data-following": !presenting.value && following.value ? "" : undefined,
        onPointerdown: event => event.stopPropagation()}, parts);
    }
    watch(size, () => { if (presenting.value) sendPresentRect(); else applyFollow(); });
    // A pingelő neve felvillan a jelenlévők között: a számláló a gomb kulcsában van, így minden ping újraindítja az animációt.
    const pingFlashes = shallowRef(new Map());
    function flashParticipant(id) {
      if (!id) return;
      pingFlashes.value = new Map(pingFlashes.value).set(id, (pingFlashes.value.get(id) ?? 0) + 1);
    }
    // A ping helye a képernyőn: pontnál a pont körüli kis négyzet, doboznál a doboz.
    function pingRect(target) {
      if (target.point) {
        const matrix = worldScreenMatrix();
        if (!matrix) return null;
        const {x, y} = new DOMPoint(target.point.x, target.point.y).matrixTransform(matrix);
        return new DOMRect(x - 12, y - 12, 24, 24);
      }
      // A doboz felülete (a csoport doboza a "dom" rajzolónál a rögzítő pontok miatt a doboz elemének teljes területe lenne).
      const group = canvas.value?.querySelector('[data-node="' + CSS.escape(target.node) + '"]');
      return (group?.querySelector(".node-surface, .junction-surface, .node-file, :scope > [data-editor-only]:not(.node-pins)") || group)?.getBoundingClientRect() ?? null;
    }
    // Kijelölés elkérése (MCP request_selection): egy AI ügynök kéri a fogott dobozt és a többes kijelölést. Átadáskor a
    // függő módosítás előbb mentődik, a kijelölés megszűnik, és csak utána megy a válasz (a szerver is elengedi).
    const handover = ref(null);
    const handoverBusy = ref(false);
    async function answerHandover(answer) {
      const request = handover.value;
      if (!request || handoverBusy.value) return;
      handoverBusy.value = true;
      try {
        if (answer) {
          await enqueue(async () => { if (dirty.value) await commit(); });
          batch.value = null;
          clearSelection();
          await enqueue(async () => {});
        }
        await live.answerHandover(request.id, answer);
        if (handover.value?.id === request.id) handover.value = null;
      } catch (error) {
        problem.value = error.message;
        if (handover.value?.id === request.id) handover.value = null;
      } finally {
        handoverBusy.value = false;
      }
    }
    // --- Meghívás a munkalapra (docs/google-avatar-plan.md, 9. pont) ---
    // A jobb alsó sarokban a máshol lévő (szürke) jelenlévő gombja menüt nyit: „Meghívás a munkalapra” vagy „Üzenet”.
    // A címzett felül sávot kap („Odamegyek” / „Most nem”); elfogadáskor a lap a meghívó nézetével nyílik meg.
    const projectKey = path.split("/")[0];
    const invites = ref([]);      // nekem szóló, élő meghívók (a szerverről: LiveState.invites és WebSocket)
    const peerMenu = ref(null);   // {person, right, bottom}
    const inviteViewKey = "thinknodes:invite-view";
    let inviteTimer = null;
    function takeInvites(list) {
      const now = Date.now(), seen = new Set();
      invites.value = list.filter(invite => invite?.id && invite.expires > now && !seen.has(invite.id) && seen.add(invite.id))
        .sort((a, b) => a.expires - b.expires);
      clearTimeout(inviteTimer);
      if (invites.value.length) inviteTimer = setTimeout(() => takeInvites(invites.value), Math.max(1000, invites.value[0].expires - now + 50));
    }
    function receiveInvite(frame) {
      if (frame.invite) takeInvites([...invites.value, frame.invite]);
      else if (frame.inviteClosed) takeInvites(invites.value.filter(invite => invite.id !== frame.inviteClosed));
      else if (frame.inviteAnswer) {
        const answer = frame.inviteAnswer, who = answer.display || answer.to;
        tell(answer.accept ? who + " elfogadta a meghívást." : who + " most nem tud jönni.", 5000);
      }
    }
    async function postJSON(url, body) {
      const response = await fetch(url, {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify(body)});
      if (!response.ok) {
        let reason = "";
        try { reason = (await response.json()).reason ?? ""; } catch {}
        throw new Error(reason || "A kérés nem sikerült (" + response.status + ").");
      }
      return response;
    }
    // A teljes látható vászonterület munkalap-koordinátában (x, y, szélesség, magasság): a meghívó nézete.
    function visibleRect(transform = view.value) {
      const b = pingBounds();
      if (!b || !b.width || !b.height) return null;
      const p0 = viewWorld(b.left, b.top, transform), p1 = viewWorld(b.left + b.width, b.top + b.height, transform);
      if (!p0 || !p1) return null;
      return [p0.x, p0.y, p1.x - p0.x, p1.y - p0.y].map(value => Math.round(value * 10) / 10);
    }
    async function inviteTo(person) {
      peerMenu.value = null;
      const who = person.display || person.name;
      try {
        await postJSON("/api/invite/" + projectKey, {to: person.name, sheet: path, view: visibleRect()});
        tell("Meghívó elküldve: " + who + ".");
      } catch (error) { warnNotice(error.message, 5000); }
    }
    async function answerInvite(invite, accept) {
      takeInvites(invites.value.filter(item => item.id !== invite.id));
      try { await postJSON("/api/invite-answer/" + projectKey, {id: invite.id, accept}); } catch {}
      if (!accept) return;
      const target = ownAddress(invite.sheet);
      if (!target) return;
      if (invite.path === path) { fitRect(invite.view); return; }
      try { sessionStorage.setItem(inviteViewKey, JSON.stringify({sheet: invite.sheet, view: invite.view, at: Date.now()})); } catch {}
      await followPresenter(target);
    }
    // Érkezés a meghívó lapjára: a nézet a meghívó nézete (egyszer, fél percen belül).
    let inviteViewChecked = false;
    function resumeInviteView() {
      if (inviteViewChecked) return;
      inviteViewChecked = true;
      let saved = null;
      try { saved = JSON.parse(sessionStorage.getItem(inviteViewKey) ?? "null"); sessionStorage.removeItem(inviteViewKey); } catch {}
      if (!Array.isArray(saved?.view) || Date.now() - saved.at > 30000) return;
      setTimeout(() => fitRect(saved.view), 150);
    }
    function openPeerMenu(person, anchor) {
      if (!user) { chat?.open(person.name); return; }
      const rect = anchor.getBoundingClientRect();
      peerMenu.value = peerMenu.value?.person.name === person.name ? null
        : {person, right: Math.max(8, innerWidth - rect.right), bottom: Math.max(8, innerHeight - rect.top + 6)};
    }
    // A menü bezárása: kattintás mellé, Esc.
    watch(peerMenu, (menu, before, onCleanup) => {
      if (!menu) return;
      const close = event => { if (event.type === "keydown" ? event.key === "Escape" : !event.target.closest?.(".peer-menu")) peerMenu.value = null; };
      setTimeout(() => { document.addEventListener("pointerdown", close, true); document.addEventListener("keydown", close, true); });
      onCleanup(() => { document.removeEventListener("pointerdown", close, true); document.removeEventListener("keydown", close, true); });
    });
    function peerMenuView() {
      const menu = peerMenu.value;
      if (!menu) return null;
      return h("div", {class: "peer-menu panel", role: "menu", "aria-label": menu.person.display || menu.person.name,
        style: {right: menu.right + "px", bottom: menu.bottom + "px"}, onPointerdown: event => event.stopPropagation()}, [
        button("Meghívás a munkalapra", () => inviteTo(menu.person), {symbol: "send", role: "menuitem"}),
        chat ? button("Üzenet", () => { peerMenu.value = null; chat.open(menu.person.name); }, {symbol: "comment", role: "menuitem"}) : null,
      ]);
    }
    function inviteBar() {
      const invite = invites.value[0];
      if (!invite) return null;
      const who = invite.display || invite.from;
      return h("div", {class: "presentation-bar handover-bar invite-bar", role: "alertdialog", "aria-label": "Meghívás a munkalapra",
        onPointerdown: event => event.stopPropagation()}, [
        peerAvatar({avatar: invite.avatar, color: invite.color, photo: invite.photo}),
        h("span", null, who + " meghív" + (invite.agent ? " (MI-ügynökön keresztül)" : "") + " a(z) „" + invite.title + "” lapra."),
        button("Odamegyek", () => answerInvite(invite, true), {symbol: "check"}),
        button("Most nem", () => answerInvite(invite, false), {symbol: "close"}),
      ]);
    }

    function handoverBar() {
      const request = handover.value;
      if (!request || readOnly) return null;
      const who = request.display || request.by;
      return h("div", {class: "presentation-bar handover-bar", role: "alertdialog", "aria-label": "Kijelölés elkérése",
        onPointerdown: event => event.stopPropagation()}, [
        h("span", null, who + " AI ügynöke elkéri a kijelölésedet" + (request.boxes > 1 ? " (" + request.boxes + " doboz)" : "") + "."),
        button("Átadom", () => answerHandover(true), {symbol: "check", disabled: handoverBusy.value}),
        button("Nem", () => answerHandover(false), {symbol: "close", disabled: handoverBusy.value}),
      ]);
    }
    // A többes kijelölés dobozai és vonalai a szervernek (változáskor, kis késleltetéssel): foglalnak, a többiek látják, és
    // az AI ügynök is ebből tudja, mit jelöltem ki. Ami más kijelölésében van, kimarad (helyben azonnal, a szerver
    // válaszából az egyszerre kijelölt elemek: az nyer, aki előbb jelölte ki).
    let groupTimer = null, groupSent = "";
    const groupKey = () => batch.value ? [...batch.value.nodes].join("\n") + "\t" + [...batch.value.edges].join("\n") : "";
    function dropTaken(nodes, edges) {
      const group = batch.value;
      if (!group) return;
      let dropped = 0;
      for (const id of [...group.nodes]) if (nodes(id)) { group.nodes.delete(id); dropped++; }
      for (const id of [...group.edges]) if (edges(id)) { group.edges.delete(id); dropped++; }
      if (!dropped) return;
      if (!group.nodes.size && !group.edges.size) batch.value = null;
      takenNotice(dropped === 1 ? "Egy elemet más már kijelölt, kimaradt a kijelölésből." : dropped + " elemet más már kijelölt, kimaradtak a kijelölésből.");
    }
    function sendGroup() {
      clearTimeout(groupTimer);
      groupTimer = null;
      if (readOnly || !online.value) return;
      const key = groupKey();
      if (key === groupSent) return;
      const nodes = batch.value ? [...batch.value.nodes].slice(0, 2000) : [], edges = batch.value ? [...batch.value.edges].slice(0, 2000) : [];
      live.group(nodes, edges).then(state => {
        groupSent = key;
        const mine = state?.participants?.find(peer => peer.mine);
        // A saját sor mindig hozza a többes kijelölést (üresen is); ha nincs benne, nincs mit összevetni.
        if (!mine || state.partial || !Array.isArray(mine.group)) return;
        takeParticipants(state);
        if (groupKey() !== key) return;
        const keptNodes = new Set(mine.group ?? []), keptEdges = new Set(mine.groupEdges ?? []);
        const sentNodes = new Set(nodes), sentEdges = new Set(edges);
        dropTaken(id => sentNodes.has(id) && !keptNodes.has(id), id => sentEdges.has(id) && !keptEdges.has(id));
        groupSent = groupKey();
      }).catch(() => {});
    }
    watch(() => [groupKey(), online.value], () => {
      if (readOnly || !online.value) return;
      dropTaken(id => !!occupied(id), id => !!edgeHolder(id));
      clearTimeout(groupTimer);
      groupTimer = setTimeout(sendGroup, 300);
    });

    // A tétlen foglalás ideje (a szerver `idleHold` értéke, másodperc): ennyi tétlenség után vehető át más kijelölése.
    let idleHoldSeconds = 60;
    const idleSpan = () => idleHoldSeconds % 60 === 0 ? idleHoldSeconds / 60 + " perc" : idleHoldSeconds + " másodperc";
    // A foglalással kapcsolatos üzenetek (más fogja / kijelölte, elvették tőlem) rövid ideig, 3 mp-ig látszanak.
    let holdNoticeTimer = null;
    function holdNotice(message) {
      problem.value = message;
      clearTimeout(holdNoticeTimer);
      holdNoticeTimer = setTimeout(() => { if (problem.value === message) problem.value = ""; }, 3000);
    }
    // Más foglalása: ki fogja, és mennyi tétlenség után vehető át tőle magától.
    const takenNotice = text => holdNotice(text.replace(/\.?$/, ".") + " " + idleSpan() + " tétlenség után automatikusan átveheted.");
    // Az átvett kijelölés üzenete: a saját AI ügynök bármikor, más (ember vagy AI ügynöke) tétlenség után veheti át.
    function lostHoldMessage(lost) {
      if (lost.own) return "Az AI ügynök MCP kapcsolattal átvette a szerkesztést, a kijelölést emiatt elvesztetted.";
      return (lost.agent ? lost.by + " felhasználó AI ügynöke" : lost.by) + " átvette a dobozt, mert " + idleSpan() + "ig nem csináltál semmit.";
    }
    // A kapcsolat megszakadásának egyetlen szövege (az üzenetsáv piros szintje is ebből ismeri fel).
    const connectionLost = "A kapcsolat megszakadt, újrakapcsolódás…";
    const networkFailure = /Failed to fetch|Load failed|NetworkError|network connection was lost|kapcsolat megszakadt/i;
    const live = liveConnection(path, csrf, async state => {
      if (!online.value) {
        problem.value = "";
        const mine = state.participants.find(p => p.mine);
        held.value = mine?.node ?? null;
        heldEdge = mine?.edge ?? null;
      }
      online.value = true;
      if (Number.isFinite(state.idleHold) && state.idleHold > 0) idleHoldSeconds = state.idleHold;
      // A dobozomat más vette át (tétlen voltam, vagy a saját AI ügynököm MCP-n át): a fogás és a szerkesztés megszűnik,
      // értesítés az üzenetsávban.
      const mine = state.participants.find(p => p.mine);
      const lost = mine?.lost;
      if (lost && held.value === lost.node) {
        // A félbehagyott helyi módosítás (gépelés is) elvész: az átvevő módosítása érvényesül.
        forfeitNode(lost.node);
        held.value = null;
        heldEdge = null;
        if (selected.value?.id === lost.node) clearSelection();
        holdNotice(lostHoldMessage(lost));
      }
      // Egy AI ügynök elkéri a kijelölésemet (MCP request_selection): „Átadom” / „Nem” sáv, amíg a kérés él.
      handover.value = mine?.handover ?? null;
      // Más felhasználó AI ügynöke el akarta venni a kijelölt dobozomat (nem kapta meg): üzenet 10 mp-ig.
      if (mine?.wanted) {
        const message = mine.wanted.by + " felhasználó AI ügynöke MCP kapcsolattal el akarta venni a kijelölésedet; a doboz nálad maradt.";
        holdNotice(message);
      }
      takeParticipants(state);
      receivePresentation(state.presentation);
      resumePresentation(state);
      resumeInviteView();
      if (Array.isArray(state.invites)) takeInvites([...invites.value, ...state.invites]);
      // Szinkronellenőrzés: egyezés (`synced`) vagy eltérés (`drift`: csendes újratöltés) a küldött sorszámnál.
      if (state.drift != null) await healDrift(state.drift);
      else if (state.synced) { syncOk = state.synced; syncStrikes = 0; }
      let caughtUp = false;
      if (state.revision > baseline.revision) await enqueue(async () => {
        if (state.revision > baseline.revision) { await catchUp(); settleWires(); caughtUp = true; }
      });
      // A szerver sorszáma kisebb a nyugtázottnál: egyszer előfordulhat (a válasz a saját mentés előtt készült), de ha
      // a következő válaszban is így van, a lapot a szerveren kicserélték – a teljes lap letöltése dönti el (refresh).
      if (state.revision < baseline.revision) {
        if (++rewinds >= 2) await enqueue(async () => {
          if (state.revision < baseline.revision) { await refresh(); settleWires(); caughtUp = true; }
        });
      } else rewinds = 0;
      // Pótlás után (nem tudni, mely dobozokat érintette) a régebbi lapváltozathoz küldött mozgások megszűnnek.
      pruneMotions(null, caughtUp ? board.value.revision : null);
      if (initialNode) {
        const id = initialNode;
        initialNode = null;
        if (nodeMap.value.has(id)) {
          openProperties("node", id);
          centerSearchSelection({nodes: new Set([id]), edges: new Set()});
        }
      } else if (initialPoint) {
        const point = initialPoint;
        initialPoint = null;
        const [cx, cy] = center(), k = point.k > 0 && point.k <= 64 ? point.k : view.value.k;
        d3.select(zoomHost()).call(zoom.transform, d3.zoomIdentity.translate(cx-(cx+point.x)*k, cy-(cy+point.y)*k).scale(k));
      } else if (initialEdge) {
        const id = initialEdge;
        initialEdge = null;
        if (edgeMap.value.has(id)) openProperties("edge", id);
      }
      if (dirty.value && !saveTimer && !saving.value && !problem.value) scheduleSave();
    }, error => {
      online.value = false;
      held.value = null;
      if (gesture.value) finishPointer({pointerId: gesture.value.pointer}, true);
      if (inspector.value?.kind === "node") inspectNothing();
      // A hálózati hiba (böngészőnként más nyers szöveg) egy közös üzenet; az ismétlődő újrapróbálás ugyanazt írja.
      problem.value = networkFailure.test(error.message ?? "") ? connectionLost : error.message;
    }, {editing: !readOnly, onCursor: mouse?.receive, onLaser: laser.receive, onPresent: receivePresentFrame, onChat: chat?.receive, onPeople: list => { projectPeople.value = list; }, onInvite: receiveInvite, onMotion: receiveMotion, onTyping: receiveTyping, onCells: receiveCells, onScroll: receiveScroll, onWire: receiveWire, onWeb: receiveWeb, onRestart: flushBeforeRestart, onMoved: sheetMoved, onPatch: receivePatch, onHold: receiveHold, pollFields: syncFields, rate: Number(perfOptions.rate) || Number(motionRate) || 100});

    // Az éppen húzott vonal a többieknek (új vonal, vonalvég áthelyezése; bármely dobozok között): a két vég – doboz, a
    // dobozon belüli horgony (élő .web elem) és hely, vagy szabad pont –, a küldés ütemében (`rate`). Változatlan végeknél
    // nincs üzenet; a húzás végén (elengedés, megszakítás) `wire: false`. Az üzenet a szerver 512 bájtos korlátja alatt
    // marad: túl hosszú horgonyválasztónál a horgony nélkül (a dobozra kötve) megy.
    if (!readOnly) {
      const sentEnd = end => end?.node ? {node: end.node, ...(end.anchor ? {anchor: end.anchor} : {}),
        ...(end.at ? {at: end.at.map(value => Math.round(value * 1000) / 1000)} : {})}
        : end?.point ? {point: [Math.round(end.point.x * 10) / 10, Math.round(end.point.y * 10) / 10]} : null;
      const sharedWire = computed(() => {
        const drag = gesture.value;
        let edge = preview.value?.edge, edgeID = reconnect.value?.edgeID;
        if (drag?.type === "endpoint" && drag.moved && drag.endPosition) {
          const original = edgeMap.value.get(drag.edgeID);
          if (!original) return "";
          edge = {...original};
          setEndpoint(edge, drag.end, preview.value?.attachment ?? {point: drag.endPosition});
          edgeID = original.id;
        }
        // Szabad vonal áthelyezése (pressWire): a két vége együtt.
        if (drag?.type === "wire" && drag.moved && drag.delta) {
          const original = edgeMap.value.get(drag.edgeID);
          if (!original) return "";
          edge = moveBatchEdge(original, drag);
          edgeID = original.id;
        }
        // Kettéválasztás (Ctrl + húzás a vonalon): a vonal és a húzott csomópont helye.
        if (drag?.type === "split" && insertion.value?.original) {
          const original = insertion.value.original, joint = insertion.value.nodes[0]?.position;
          const ends = joint && [sentEnd(edgeEndpoint(original, "source")), sentEnd(edgeEndpoint(original, "target"))];
          if (!ends?.[0] || !ends[1]) return "";
          let frame = {from: ends[0], to: ends[1], edge: original.id, split: [Math.round(joint.x * 10) / 10, Math.round(joint.y * 10) / 10]};
          if (JSON.stringify(frame).length > 460) { for (const end of ends) { delete end.anchor; delete end.at; } }
          return JSON.stringify(frame);
        }
        if (!edge) return "";
        const from = sentEnd(edgeEndpoint(edge, "source")), to = sentEnd(edgeEndpoint(edge, "target"));
        if (!from || !to) return "";
        let frame = {from, to, ...(edgeID ? {edge: edgeID} : {})};
        if (JSON.stringify(frame).length > 460) {
          for (const end of [from, to]) { delete end.anchor; delete end.at; }
          frame = {from, to, ...(edgeID ? {edge: edgeID} : {})};
        }
        return JSON.stringify(frame);
      });
      // A húzás végén: ha közben a lap változott (vonal lett vagy áthelyeződött), `commit` – a többiek a mentésig mutatják.
      let wireGeneration = null;
      watch(sharedWire, text => {
        if (text) { if (wireGeneration == null) wireGeneration = generation.value; live.wire(JSON.parse(text)); return; }
        const commit = wireGeneration != null && generation.value !== wireGeneration;
        wireGeneration = null;
        live.wire(null, commit);
      });
    }

    // A lapot más áthelyezte vagy átnevezte (oldaltérkép, áthúzás): a szerkesztő jelzi, és az új címre vált (a régi címre
    // menteni már nem lehet; a lap tartalma az áthelyezéskor a lemezen volt).
    function sheetMoved(address) {
      if (typeof address !== "string" || !address.startsWith("/")) return;
      notice.value = "A lapot áthelyezték – átváltás az új helyére…";
      setTimeout(() => location.replace(address), 1200);
    }
    // A szerver frissítés miatt leáll: a mentetlen változás (és a gépelt szövegfájl) a szokásos késleltetés nélkül, azonnal
    // megy; a kapcsolat ezután jelzi a szervernek, hogy végzett, és az újraindulásig nem szerkeszt (offline).
    async function flushBeforeRestart() {
      if (readOnly) return;
      if (saveTimer) { clearTimeout(saveTimer); saveTimer = null; saveDue = null; }
      const files = [...pendingFileSaves.keys()].map(id => saveFileText(id).catch(() => {}));
      if (dirty.value) await save();
      await Promise.all(files);
    }
    // Frissítés után új szerverváltozat fut (page-updates.js): a régi JS ne fusson tovább. Az oldal akkor töltődik újra, ha
    // minden mentve van, és éppen nem szerkeszt (húzás, szöveg- vagy névszerkesztés, mezőbe gépelés).
    onNewBuild(function reloadWhenSaved() {
      const busy = dirty.value || saving.value || gesture.value || textEdit.value || nameEdit.value || editingField
        || unsavedTexts.size || pendingFileSaves.size;
      if (!busy) { location.reload(); return; }
      if (dirty.value && online.value && !saveTimer && !saving.value) scheduleSave();
      setTimeout(reloadWhenSaved, 1000);
    });

    // Mentés ütemezése. Mezőszerkesztés (gépelés) közben a mentés az első leütés után legfeljebb fél másodperccel megy
    // (docs/szinkron-modositasok-plan.md, 7. fázis: a mentés csak a szerkesztett dobozt viszi, a többiek így fél
    // másodpercen belül látják a gépelt szöveget; korábban, amíg a teljes lap ment, 2 mp volt a korlát). Folyamatos
    // gépelésnél ez fél másodpercenként egy mentés. `tnPerf.typingSave`: a korlát ms-ban (próbához). Egyébként (húzás,
    // gomb) 70 ms után ment.
    //
    // Gépelés közben nincs mentés (2026-12-13, a felhasználó döntése): ha a függő módosítás csak a szerkesztett doboz
    // vagy vonal szövege, a gépelés ütemében (`typingSave`) csak egy kis élő keret megy a többieknek (`typing`: az eltérés
    // a mentett szövegtől; a szerver nem tárolja), a mentés a szövegszerkesztés végén jön (a mező elhagyása: finishField).
    // Biztonsági mentés: ha a gépelés `typingIdle` ideig (5 mp) szünetel, vagy a lap a háttérbe kerül. Minden más
    // mezőnél (szám, szín, választó, link, példány) marad a gépelés ütemű mentés. `tnPerf.typingLive: false`: a régi
    // működés (fél másodpercenkénti mentés); `tnPerf.typingIdle`: a szünet ms-ban (0: nincs szünetbeli mentés).
    const typingSave = Math.min(5000, Math.max(100, Number(perfOptions.typingSave) || 500));
    const typingIdle = perfOptions.typingIdle === 0 ? 0 : Math.min(60000, Math.max(500, Number(perfOptions.typingIdle) || 5000));
    let saveDue = null;
    let typingOpen = false;      // gépelés közben élő keret ment mentés helyett: a szöveg befejezésekor mentés kell
    let typingSent = null;       // {kind, id, keys}: amiről élő keret ment a legutóbbi mentés óta
    let typingIdleTimer = null;
    function fireSave() {
      saveTimer = null; saveDue = null; typingOpen = false;
      clearTimeout(typingIdleTimer); typingIdleTimer = null;
      save();
    }
    function scheduleSave() {
      if (readOnly) return;
      clearTimeout(typingIdleTimer); typingIdleTimer = null;
      if (!editingField) {
        if (saveTimer && saveDue === null) return;
        clearTimeout(saveTimer);
        saveDue = null;
        saveTimer = setTimeout(fireSave, 70);
        return;
      }
      const now = performance.now();
      saveDue ??= now + typingSave;
      clearTimeout(saveTimer);
      saveTimer = setTimeout(typingTick, Math.max(0, Math.min(500, saveDue - now)));
    }
    // A gépelés üteme: élő keret megy, ha lehet; különben mentés (a régi út).
    function typingTick() {
      saveTimer = null;
      // Folyamatban lévő mentés után a friss mentett szöveghez képest megy a keret.
      if (saving.value) { saveTimer = setTimeout(typingTick, 150); return; }
      if (!editingField || !sendTyping()) { fireSave(); return; }
      saveDue = null;
      typingOpen = true;
      clearTimeout(typingIdleTimer);
      typingIdleTimer = typingIdle ? setTimeout(() => { typingIdleTimer = null; if (typingOpen && dirty.value && !saveTimer) fireSave(); }, typingIdle) : null;
    }
    // A két szöveg eltérése: az `at` helytől `cut` hosszú rész helyére `add` (UTF-16 egységek; helyettesítő pár nem szakad ketté).
    function textSplice(before, after) {
      const max = Math.min(before.length, after.length);
      let start = 0, end = 0;
      while (start < max && before.charCodeAt(start) === after.charCodeAt(start)) start++;
      while (end < max - start && before.charCodeAt(before.length - 1 - end) === after.charCodeAt(after.length - 1 - end)) end++;
      const code = start > 0 ? before.charCodeAt(start - 1) : 0, next = end > 0 ? before.charCodeAt(before.length - end) : 0;
      if (code >= 0xD800 && code <= 0xDBFF) start--;
      if (next >= 0xDC00 && next <= 0xDFFF) end--;
      return {at: start, cut: before.length - start - end, add: after.slice(start, after.length - end)};
    }
    // A függő (még nem mentett) módosítás élő keretként a többieknek. true: a módosítás csak a szerkesztett objektum
    // szövege volt, a keret elment (vagy nincs kinek) – mentés most nem kell. false: más is változott, vagy nem küldhető.
    function sendTyping() {
      if (perfOptions.typingLive === false || !baseline || pendingPatch) return false;
      const patch = diffSheet(baseline, toRaw(board.value));
      // A gépelt szöveg visszaállt a mentettre: a többieknél is.
      if (emptyPatch(patch)) return typingReset();
      const nodes = patch.nodes ?? [], edges = patch.edges ?? [];
      if (patch.sheet || patch.removedNodes || patch.removedEdges || patch.nodeOrder || patch.edgeOrder || nodes.length + edges.length !== 1) return false;
      const kind = nodes.length ? "node" : "edge", item = toRaw(nodes[0] ?? edges[0]);
      const stored = (kind === "edge" ? baseline.edges : baseline.nodes)?.find(other => other.id === item.id);
      if (!stored) return false;
      const frames = [];
      for (const key of new Set([...Object.keys(stored), ...Object.keys(item)])) {
        if (sameContent(stored[key] ?? null, item[key] ?? null)) continue;
        const before = stored[key] ?? "", after = item[key] ?? "";
        if (!typingKeys[kind].includes(key) || typeof before !== "string" || typeof after !== "string") return false;
        frames.push({[kind]: item.id, key, ...textSplice(before, after), size: before.length, sum: printHash(before)});
      }
      if (!frames.length || frames.some(frame => frame.add.length > 2000)) return false;
      // A korábban küldött, közben a mentettre visszaállt mezők is (a többieknél az ideiglenes szöveg megszűnik).
      const sentKeys = new Set(frames.map(frame => frame.key));
      if (typingSent && (typingSent.kind !== kind || typingSent.id !== item.id)) typingReset();
      else for (const key of typingSent?.keys ?? []) {
        if (sentKeys.has(key)) continue;
        const value = stored[key] ?? "";
        frames.push({[kind]: item.id, key, at: 0, cut: 0, add: "", size: value.length, sum: printHash(value)});
      }
      for (const frame of frames) if (!live.typing(frame)) return false;
      typingSent = {kind, id: item.id, keys: new Set([...(typingSent?.keys ?? []), ...sentKeys])};
      return true;
    }
    // A többieknél az ideiglenes (gépelt) szöveg vissza a mentettre.
    function typingReset() {
      const sent = typingSent;
      typingSent = null;
      const stored = sent && (sent.kind === "edge" ? baseline?.edges : baseline?.nodes)?.find(other => other.id === sent.id);
      if (!stored) return true;
      for (const key of sent.keys) {
        const value = stored[key] ?? "";
        live.typing({[sent.kind]: sent.id, key, at: 0, cut: 0, add: "", size: value.length, sum: printHash(value)});
      }
      return true;
    }
    // A háttérbe kerülő lapon (lapfülváltás, ablak elrejtése) a gépelt, még nem mentett szöveg mentődik.
    function saveWhenHidden() { if (document.hidden && typingOpen && dirty.value) { clearTimeout(saveTimer); fireSave(); } }

    async function selectNode(id, edge = null) {
      batch.value = null;
      // Olvasóként a kijelölés csak helyi (a szerver a foglalást úgyis elutasítaná).
      if (readOnly) { selected.value = id ? {kind: "node", id} : null; return !!id; }
      const ticket = ++selectionRequest;
      if (!online.value) return false;
      if (id && occupied(id)) {
        takenNotice(occupied(id).name + " már kijelölte ezt a dobozt.");
        return false;
      }
      if (edge && edgeTaken(edge)) return false;
      try {
        return await enqueue(async () => {
          if (ticket !== selectionRequest) return false;
          if (held.value !== id || heldEdge !== edge) {
            // A doboz elengedése előtt a függő fájlmentés lefut: a `file.rev` csak a fogott dobozon léptethető,
            // és a többi résztvevő ebből tudja, hogy a fájl megváltozott.
            if (held.value && pendingFileSaves.has(held.value)) {
              try { await saveFileText(held.value); } catch (error) { problem.value = error.message; }
            }
            if (dirty.value) await commit();
            const state = await live.select(id, edge);
            heldEdge = edge;
            held.value = id;
            takeParticipants(state);
            if (state.revision > baseline.revision) await catchUp();
          }
          if (ticket !== selectionRequest) return false;
          if (id) selected.value = {kind: "node", id};
          return true;
        });
      } catch (error) {
        if (error.status === 423) takenNotice(error.message);
        else problem.value = error.message;
        return false;
      }
    }

    watch(selected, item => {
      if (item) inspector.value = {kind: item.kind === "node" ? "node" : "edge", id: item.id};
    });
    function clearSelection() {
      finishField();
      selected.value = null;
      inspectNothing();
      selectNode(null);
    }

    async function loadCanvasText(sources, signal) {
      const missing = sources.filter(source => !canvasText.value.has(source));
      let blocks = [];
      if (missing.length) {
        const result = await checked(await fetch("/api/text/canvas", {
          method: "POST", signal,
          headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf},
          body: JSON.stringify({sources: missing}),
        }));
        ({blocks} = await result.json());
      }
      if (signal?.aborted) return;
      const current = new Set(textSources.value);
      const updated = new Map([...canvasText.value].filter(([source]) => current.has(source)));
      missing.forEach((source, index) => {
        if (current.has(source)) updated.set(source, blocks[index]);
      });
      canvasText.value = updated;
    }

    // A dobozok szövegének blokkjait a szerver adja (CanvasMarkdown.swift canvasMarkdown, a GitHub motorja, cmark-gfm),
    // kötegben; a böngészőben nincs külön markdown-elemző. Amíg az új blokkok nem érkeznek meg, a doboz az utolsó ismert
    // szövegét mutatja (lastBlocksById). Egyszerre egy kérés fut: ami közben változik, a válasz után egy kötegben megy
    // (2026-12-13). Korábban minden változás megszakította a futó kérést és újat indított: sok gépelőnél (résztvevőnként
    // fél másodpercenként egy élő szöveg) lassú kapcsolaton egyik válasz sem ért célba, a kérések pedig a gépelők
    // számával szaporodtak.
    let textTimer = null, textLoading = false, textStale = false;
    function refreshCanvasText() {
      if (textLoading) { textStale = true; return; }
      textTimer ??= setTimeout(async () => {
        textTimer = null;
        textLoading = true;
        textStale = false;
        const limit = new AbortController(), watchdog = setTimeout(() => limit.abort(), 10000);
        try { await loadCanvasText(textSources.value, limit.signal); }
        catch (error) { problem.value = limit.signal.aborted ? "A szöveg formázása nem érkezett meg." : error.message; }
        finally {
          clearTimeout(watchdog);
          textLoading = false;
          if (textStale) refreshCanvasText();
        }
      }, 20);
    }
    watch(textSources, refreshCanvasText);

    const undo = shallowRef([]), redo = shallowRef([]);
    let historyBase;
    let editingField = false;
    let structureTimer = null;  // struktúra-konténer szinkronjának időzítője (scheduleStructureSync)
    let fieldChanged = false;

    // A visszavonás alapja: a lap JSON-másolata. A változatlan dobozok és vonalak az előző másolat objektumai maradnak
    // (azokat soha senki nem módosítja), csak a változottak másolódnak: p1000-en a teljes JSON-oda-vissza és a teljes
    // összevetés helyett egy összevetés elemenként (az eltérő elem azonnal kiesik), a különbség pedig azonossággal dől el.
    function snapshotBoard() {
      const raw = toRaw(board.value), base = historyBase;
      if (!raw || !base?.nodes || !base.edges) return copy(raw);
      const out = {};
      for (const [key, value] of Object.entries(raw)) {
        if (value === undefined || typeof value === "function") continue;
        if ((key === "nodes" || key === "edges") && Array.isArray(value)) {
          const old = new Map(base[key].map(item => [item.id, item]));
          out[key] = value.map(item => { const before = old.get(item.id); return before && sameAsCopy(item, before) ? before : copy(item); });
        } else out[key] = sameAsCopy(value, base[key]) ? base[key] : copy(value);
      }
      return out;
    }
    function recordChanges() {
      const current = snapshotBoard();
      const entry = worksheetChanges(historyBase, current);
      historyBase = current;
      if (!entry.length) return;
      undo.value = [...undo.value.slice(-99), entry];
      redo.value = [];
    }

    function finishField() {
      editingField = false;
      if (fieldChanged) recordChanges();
      fieldChanged = false;
      // A mező elhagyásakor (a szöveg befejezése) a gépelés miatt elhalasztott mentés azonnal (70 ms) indul.
      if ((saveDue !== null || typingOpen) && dirty.value) scheduleSave();
    }

    function replay(forward) {
      if (readOnly || gesture.value || !online.value) return;
      finishField();
      const source = forward ? redo : undo, destination = forward ? undo : redo;
      const entry = source.value.at(-1);
      if (!entry) return;
      const next = replayChanges(copy(board.value), entry, forward, occupied);
      if (!next) {
        problem.value = "A művelet ütközik a munkalap jelenlegi állapotával vagy egy másik szerkesztő foglalásával.";
        return;
      }
      adoptBoard(next);
      historyBase = copy(next);
      // A visszaállított lap töréspontjai a naplóból jönnek: nincs újravezetés, a következő módosítás tiszta lappal indul.
      routeBase = null;
      destination.value = [...destination.value, entry];
      source.value = source.value.slice(0, -1);
      markDirty();
      const item = selected.value;
      if (item && !(item.kind === "node" ? nodeMap : edgeMap).value.has(item.id)) clearSelection();
    }

    // Egy grafikonba egy táblázat köthető: ha újabb táblázatot kötnek be, a korábbi adatvonal megszűnik, és az
    // oszlopkiosztás visszaáll automatikusra (az új táblázat oszlopai mások). `chartLinks`: grafikon → {vonal, táblázat}.
    const chartLinks = new Map();
    function tidyChartLinks() {
      const sheet = board.value;
      if (!sheet) return;
      const nodes = new Map(sheet.nodes.map(node => [node.id, node])), found = new Map();
      for (const edge of sheet.edges) {
        const a = nodes.get(edge.source), b = nodes.get(edge.target?.node);
        // Struktúra-konténerbe is egy forrás (.json fájl) köthető (structure-boxes.js).
        const chart = a?.type === "chart" && isGridType(b?.type) ? a : b?.type === "chart" && isGridType(a?.type) ? b
          : a?.structure && isStructureFileNode(b) ? a : b?.structure && isStructureFileNode(a) ? b : null;
        if (!chart) continue;
        if (!found.has(chart.id)) found.set(chart.id, []);
        found.get(chart.id).push({edge: edge.id, table: (chart === a ? b : a).id});
      }
      const dropped = new Set();
      for (const [id, links] of found) {
        const before = chartLinks.get(id);
        const fresh = links.filter(link => link.edge !== before?.edge);
        const keep = links.length > 1 && fresh.length ? fresh.at(-1) : links.at(-1);
        for (const link of links) if (link !== keep) dropped.add(link.edge);
        if (before && before.table !== keep.table) {
          const chart = nodes.get(id);
          if (chart.chart) { delete chart.chart.labels; delete chart.chart.values; }
        }
        chartLinks.set(id, keep);
      }
      for (const id of [...chartLinks.keys()]) if (!found.has(id)) chartLinks.delete(id);
      if (dropped.size) sheet.edges = sheet.edges.filter(edge => !dropped.has(edge.id));
    }

    // A tárolt `container` jelző kövesse a tényleges állapotot (van-e gyermeke a doboznak): a fájl, a megtekintő és a
    // régebbi kliensek ebből olvasnak. A módosítással egy visszavonási lépésben íródik.
    function syncContainerFlags() {
      const nodes = board.value?.nodes;
      if (!nodes) return;
      const parents = new Set();
      for (const node of nodes) if (node.parent) parents.add(node.parent);
      for (const node of nodes) {
        const flag = parents.has(node.id) ? true : undefined;
        if ((node.container || undefined) !== flag) node.container = flag;
      }
    }

    // --- Példányok (docs/instance-plan.md) ---
    // A csoport tagjai: csak akkor számolódik, ha egy példányról kérdezik (a példány nélküli lapon nincs munka).
    const instanceGroups = computed(() => {
      const groups = new Map();
      for (const node of board.value?.nodes ?? []) if (node.instance) (groups.get(node.instance) ?? groups.set(node.instance, []).get(node.instance)).push(node);
      return groups;
    });
    const instanceSiblings = node => node.instance ? (instanceGroups.value.get(node.instance) ?? []).filter(other => other.id !== node.id) : [];
    const nextInstanceNo = group => Math.max(0, ...(instanceGroups.value.get(group) ?? []).map(node => node.no ?? 0)) + 1;
    // A név utáni sorszám: a doboz helye a csoportjában a létrehozás sorrendjében (a tárolt `no` csak a sorrendet adja,
    // törléskor nem íródik át), így mindig 1..N. Egyedül maradt példányon nincs jel.
    const instanceRanks = computed(() => {
      const ranks = new Map();
      for (const members of instanceGroups.value.values()) {
        if (members.length < 2) continue;
        [...members].sort((a, b) => (a.no ?? 0) - (b.no ?? 0)).forEach((node, index) => ranks.set(node.id, index + 1));
      }
      return ranks;
    });
    const instanceOwn = new Set(instanceOwnKeys);
    // A forrás közös mezői a cél dobozra: csak az eltérő mezők íródnak át (csak az érintett dobozok rajzolódnak újra).
    function adoptShared(target, source) {
      const part = sharedPart(toRaw(source)), base = toRaw(target);
      let changed = false;
      for (const key of Object.keys(base)) if (!instanceOwn.has(key) && !(key in part) && base[key] !== undefined) { delete target[key]; changed = true; }
      for (const [key, value] of Object.entries(part)) if (!sameValue(base[key], value)) { target[key] = typeof value === "object" && value ? copy(value) : value; changed = true; }
      return changed;
    }
    // A megadott (éppen módosított) példányok közös mezői a csoportjuk többi tagjára. Ha a csoport egy tagját más tartja
    // kijelölve, a közös mezők nem módosíthatók: a forrás visszaáll a foglalt tag állapotára.
    function syncInstances(sources) {
      for (const source of sources) {
        if (!source?.instance) continue;
        const siblings = instanceSiblings(source);
        const taken = siblings.find(other => occupied(other.id));
        if (taken) {
          // Figyelmeztetés (nem hiba): a sikeres mentés nem törli, néhány másodpercig látszik.
          if (adoptShared(source, taken)) warnNotice("A példány egy másik másolatát más szerkeszti; a közös tulajdonságai most nem módosíthatók.", 5000);
          continue;
        }
        for (const other of siblings) adoptShared(other, source);
      }
    }
    // A módosítás forrása: a kijelölt doboz, csoportos kijelölésnél a kijelölt dobozok.
    function editedInstances() {
      if (batch.value) return [...batch.value.nodes].map(id => nodeMap.value.get(id)).filter(node => node?.instance);
      const node = selected.value?.kind === "node" ? nodeMap.value.get(selected.value.id) : null;
      return node?.instance ? [node] : [];
    }
    // A `twin` doboz a `node` példánya lesz: a forrás – ha még nem az – csoportot kap; a megjegyzés és a címke saját.
    function joinInstance(twin, node) {
      if (!node.instance) { node.instance = id(); node.no = 1; }
      twin.instance = node.instance;
      twin.no = Math.max(nextInstanceNo(node.instance), (node.no ?? 0) + 1, ...board.value.nodes.filter(other => other.instance === node.instance).map(other => (other.no ?? 0) + 1));
      delete twin.comment; delete twin.tags;
    }
    // Új példány a dobozból (helyi menü): az új doboz a doboz mellé kerül, a közös mezőkkel, megjegyzés, címke és vonal nélkül.
    function canInstance(node) {
      return node?.type === "box" && !node.link && !node.structure && node.list == null && !containerIDs.value.has(node.id);
    }
    async function makeInstance(node) {
      menu.value = null;
      if (readOnly || !online.value || !canInstance(node) || occupied(node.id)) return;
      if (board.value.nodes.length >= 2000) { problem.value = "A művelettel a munkalap túllépné a dobozok számának korlátját."; return; }
      // Az új doboz a forrás jobb oldalán az első szabad helyre kerül (nem takar el másik dobozt).
      const step = node.width + 32, spot = {x: node.position.x + step, y: node.position.y};
      const covers = other => !isJunction(other) && Math.abs(other.position.x - spot.x) < (other.width + node.width) / 2 + 8
        && Math.abs(other.position.y - spot.y) < (other.height + node.height) / 2 + 8;
      for (let tries = 0; tries < 40 && board.value.nodes.some(covers); tries++) spot.x += step;
      // Konténerben álló forrás példánya a konténeren kívülre kerülhet: akkor nincs szülője.
      const twin = {...copy(sharedPart(toRaw(node))), id: id(), position: clampPoint(spot), parent: undefined};
      joinInstance(twin, node);
      board.value.nodes.push(twin);
      modified();
      await selectNode(twin.id);
      if (held.value === twin.id) { selected.value = {kind: "node", id: twin.id}; inspector.value = {kind: "node", id: twin.id}; }
    }
    // Leválasztás: a doboz önálló lesz a mostani tartalmával.
    function detachInstance(node) {
      menu.value = null;
      if (readOnly || !node?.instance) return;
      delete node.instance;
      delete node.no;
      modified();
    }

    function modified() {
      syncInstances(editedInstances());
      syncContainerFlags();
      tidyChartLinks();
      if (editingField) fieldChanged = true;
      else recordChanges();
      markDirty();
      scheduleStructureSync();
      scheduleRouting();
    }

    function markDirty() {
      generation.value += 1;
      scheduleSave();
      problem.value = "";
    }

    // Circuit vonalak automatikus vezetése (docs/vonalvezetes-plan.md 5.). Minden helyi módosítás után (elengedéskor,
    // nem mozdulat közben) a szerkesztő összeveti a dobozok helyét a legutóbbi vezetéskorival, és ha van változás, a
    // háttérszáltól kéri az érintett vonalak új útját (layout-worker.js; az útkereső a böngészőben fut: route-core.js). A válasz a kiváltó
    // művelet visszavonási lépésébe olvad. Circuit vonal nélküli lapon nincs semmi teendő (egy szűrés a vonalakon).
    // `routeBase`: a legutóbbi sikeres vezetés pillanatképe (null: nincs – a szerver ilyenkor csak az érvénytelen
    // vonalakat számolja újra). `routeWanted`: a parancsra kért vonalak, amíg a válaszuk meg nem jön.
    let routeBase = null, routeBusy = false, routeAgain = false, routeTimer = null;
    // Az újravezetés egyszer kihagyja ezeket (vonal és doboz azonosítók): a töréspontos vonal kettévágásakor a két fél
    // az eddigi úton fut tovább, a csomópontja nem számít változásnak (splitWire).
    const routeKeep = new Set();
    // `refresh`: vezetés akkor is, ha semmi nem változott (megnyitáskor: Circuit vonal váz vagy levágás nélkül).
    const routeWanted = {only: new Set(), release: new Set(), all: false, command: false, refresh: false};
    function routeEnd(edge, end, nodes) {
      const point = edgeEndpoint(edge, end);
      if (!point.node) return point.point ? {x: point.point.x, y: point.point.y, pinned: true} : null;
      const node = nodes.get(point.node);
      if (!node) return null;
      const centre = {node: node.id, x: node.position.x, y: node.position.y};
      if (isJunction(node)) return {...centre, pinned: true};
      // Horgonyos vagy szabad helyre kötött vég: a rajzoló ál-dobozának közepe (wireGeometry `place`), rögzített pontként.
      const rect = point.anchor ? anchorRect(node, point.anchor) : null;
      const placed = rect ? anchoredBox(node, rect, point.at) : !point.anchor && point.at ? placedBox(node, point.at) : null;
      return placed ? {node: node.id, x: placed.position.x, y: placed.position.y, pinned: true} : centre;
    }
    // `moved` ({id, dx, dy}): a húzott doboz a modellbeli helyétől eltolva számít (élő vezetés húzás közben).
    function routeSnapshot(moved = null) {
      const raw = toRaw(board.value);
      if (!raw?.edges.some(edge => isRoutedType(edge.type))) return null;
      const list = moved ? raw.nodes.map(node => node.id === moved.id ? {...node, position: {x: node.position.x + moved.dx, y: node.position.y + moved.dy}} : node) : raw.nodes;
      const nodes = new Map(list.map(node => [node.id, node])), boxes = new Map(), lines = new Map();
      const bundles = lineBundles.value;
      let key = "";
      for (const node of list) {
        const box = {id: node.id, x: node.position.x, y: node.position.y, w: node.width, h: node.height};
        if (node.parent) box.parent = node.parent;
        if (isJunction(node)) box.dot = true;
        boxes.set(node.id, box);
        key += node.id + "," + box.x + "," + box.y + "," + box.w + "," + box.h + "," + (node.parent ?? "") + ";";
        // A doboz neve és megjegyzése (a dobozon kívül) akadály: a többi vonal kikerüli (a doboz sajátjai nem).
        if (box.dot) continue;
        const texts = outsideTextBoxes(node);
        if (texts) texts.forEach((area, number) => {
          const text = {id: node.id + "#" + number, x: node.position.x + (area.x0 + area.x1) / 2, y: node.position.y + (area.y0 + area.y1) / 2,
            w: area.x1 - area.x0, h: area.y1 - area.y0, owner: node.id};
          if (node.parent) text.parent = node.parent;
          boxes.set(text.id, text);
          key += text.id + "," + text.x + "," + text.y + "," + text.w + "," + text.h + ";";
        });
      }
      for (const edge of raw.edges) {
        if (!isRoutedType(edge.type)) continue;
        const s = routeEnd(edge, "source", nodes), t = routeEnd(edge, "target", nodes);
        if (!s || !t) continue;
        const line = {id: edge.id, s, t, width: edgePaint(edge).lineWidth, circuit: true,
          heads: [edge.startArrow ?? false, edge.endArrow ?? true], look: bundleLook(edge)};
        // A nyílhegyek hossza (route-core.js: a nyilas vég kilépési pontja legalább ennyire a doboztól).
        const head = Math.round(arrowLength(edgePaint(edge).width) * 10) / 10;
        line.arrows = line.heads.map(on => on ? head : 0);
        // A felirat helyigénye (route-core.js: szélesebb sáv, az elágazás a közös doboz felé; circuit-core.js: egyenes szár).
        const extent = wireLabelExtent(edge);
        if (extent) line.label = [Math.round(extent.w), Math.round(extent.h), extent.mode === "flat" ? 2 : extent.mode === "inline" ? 1 : 0];
        if (edge.via?.length) { line.via = edge.via; if (edge.viaAt) line.at = edge.viaAt; }
        if (edge.route === "manual") line.manual = true;
        const bundle = bundles.get(edge.id);
        // A rövid közös törzs (Circuit, becsatlakozó vég) nem köteg az útkeresőnek: csak a jele megy (route-core.js `tail`).
        if (bundle?.tail) line.tail = bundle.key; else if (bundle) line.bundle = bundle.key;
        // A vég azonossága a dobozához mérve: a doboz mozgatása nem változtat rajta, az átkötés igen.
        const place = (end) => [end.node ?? "", end.pinned ? 1 : 0, end.node ? end.x - nodes.get(end.node).position.x : end.x, end.node ? end.y - nodes.get(end.node).position.y : end.y];
        const mark = JSON.stringify([place(s), place(t), line.manual ? 1 : 0, line.bundle ?? ""]);
        lines.set(edge.id, {line, mark});
        key += edge.id + mark + ";";
      }
      return {boxes, lines, key};
    }
    function scheduleRouting() {
      if (readOnly) return;
      clearTimeout(routeTimer);
      routeTimer = setTimeout(routeWires, 0);
    }
    watch(gesture, value => {
      if (value) return;
      // Élő vezetés után a routeWires mindenképp lefut: ez alkalmazza vagy dobja el a húzás közbeni rajzot.
      if (routeAgain || liveRoutes.size || liveRoute.text) { routeAgain = false; scheduleRouting(); }
    });
    // A kérés a legutóbbi vezetéshez (`routeBase`) képest: a megmozdult dobozok, a név szerint kért vonalak. Null: nincs
    // teendő. `keep`: az egyszer kihagyandók (routeKeep).
    function routeRequest(now, keep) {
      const changed = [], only = new Set(routeWanted.only);
      if (routeBase) {
        for (const [id, box] of now.boxes) {
          const old = routeBase.boxes.get(id);
          if (keep.has(id)) continue;
          if (!old) changed.push({id});
          else if (old.x !== box.x || old.y !== box.y || old.w !== box.w || old.h !== box.h || old.parent !== box.parent) changed.push({id, x: old.x, y: old.y, w: old.w, h: old.h});
        }
        for (const [id, old] of routeBase.boxes) if (!now.boxes.has(id)) changed.push({id, x: old.x, y: old.y, w: old.w, h: old.h});
        // Átkötött, új vagy automatikusra visszaállított vonal: név szerint.
        for (const [id, {line, mark}] of now.lines) if (!line.manual && !keep.has(id) && routeBase.lines.get(id)?.mark !== mark) only.add(id);
        // Eltűnt Circuit vonal (törlés, típusváltás): a rajta átlépő hidakat az útkereső újraszámolja.
        let gone = false;
        for (const id of routeBase.lines.keys()) if (!now.lines.has(id)) { gone = true; break; }
        if (!changed.length && !only.size && !routeWanted.all && !routeWanted.refresh && !gone) return null;
      }
      return {boxes: [...now.boxes.values()], lines: [...now.lines.values()].map(item => item.line), only: [...only], changed,
        all: routeWanted.all || undefined};
    }
    async function routeWires() {
      if (routeBusy || gesture.value) { routeAgain = true; return; }
      const now = routeSnapshot();
      if (!now) { routeBase = null; routeWanted.only.clear(); routeWanted.release.clear(); routeWanted.all = routeWanted.command = routeWanted.refresh = false; dropLiveRoutes(); return; }
      const keep = new Set(routeKeep);
      routeKeep.clear();
      const request = routeRequest(now, keep);
      if (!request) { routeBase = now; dropLiveRoutes(); return; }
      routeBusy = true;
      const wanted = {release: new Set(routeWanted.release), command: routeWanted.command}, entry = undo.value.at(-1);
      const text = JSON.stringify(request);
      let work = null;
      try {
        // Az élő vezetés (húzás közben) ugyanerre a kérésre már kiszámolta, vagy éppen számolja: nem kell újra.
        let result = liveRoute.text === text ? liveRoute.result : null;
        if (!result && liveRoute.pending?.text === text) result = await liveRoute.pending.promise.catch(() => null);
        if (!result) {
          // A számolás a háttérszálon fut (layout-worker.js); megszakítás: a szál leállítása.
          const run = layoutJob("route", request, (done, total) => workProgress(work, done, total), text);
          work = startWork("Vonalak vezetése…", run.cancel);
          result = await run.promise;
        }
        // A válasz csak a küldött geometriára érvényes: ha közben változott, eldobva, és újra kérjük.
        if (routeSnapshot()?.key === now.key && !gesture.value) {
          routeWanted.only.clear(); routeWanted.release.clear(); routeWanted.all = routeWanted.command = routeWanted.refresh = false;
          applyRouting(result, wanted, entry);
          dropLiveRoutes();
          routeBase = routeSnapshot();
          // Időkorlát (ha van): ami nem került sorra, a régi útján maradt; magától nem kérjük újra.
          if (result.unfinished?.length) warnNotice(result.unfinished.length + " vonal vezetése nem fért bele az időbe; a régi útjukon maradtak.", 9000);
        } else routeAgain = true;
      } catch (error) {
        dropLiveRoutes();
        if (error?.name === "AbortError") {
          // Megszakítva: a vonalak a mostani alakjukban maradnak, és ezt a munkát magától nem kéri újra (a következő
          // módosítás érintett vonalait igen).
          routeWanted.only.clear(); routeWanted.release.clear(); routeWanted.all = routeWanted.command = routeWanted.refresh = false;
          routeBase = now;
        } else {
          // Kapcsolat nélkül (vagy hibánál) a vonal a rajzoló ideiglenes alakjában marad; a következő módosítás újra kéri.
          if (wanted.command) problem.value = "A vonalak újravezetése most nem sikerült.";
          routeWanted.command = false;
        }
      } finally {
        if (work) endWork(work);
        routeBusy = false;
        if (routeAgain && !gesture.value) { routeAgain = false; scheduleRouting(); }
      }
    }
    // Élő vezetés (2026-12-12, server/docs/elo-vezetes-plan.md; perfOptions.liveRoute): egyetlen doboz húzása közben, amikor a mutató megáll
    // (`liveRouteRest` ms-ig nem mozdul), a háttérszál a doboz pillanatnyi helyével vezeti újra a lapot, pontosan azzal a
    // kéréssel, amelyet elengedéskor a routeWires küldene. A válaszból húzás közben csak a doboz saját vonalainak útja
    // látszik (a társak és az útban lévő vonalak elengedéskor igazodnak), kapuk nélkül: a kapuk elengedéskor kerülnek a
    // helyükre. Egyszerre egy kérés fut. A válasz nem kerül a modellbe: a rajz vonalanként felülírja vele a vonal útját
    // (`liveRoutes`, displayedEdge), elengedéskor pedig, ha a hely azonos, a routeWires ezt a választ alkalmazza
    // számolás nélkül. A húzás indulását nem késlelteti: kérés csak mozdulat utáni nyugalomban, időzítőből megy.
    // Önmérés: ha a lapon a kérés összeállítása vagy a háttérszál válasza lassú (`liveRouteSlow`), az élő vezetés erre a
    // lapra kikapcsol (a vonalak a régi módon, elengedéskor vezetődnek újra).
    const liveRouteRest = 120, liveRouteSlow = {snapshot: 12, answer: 250, strikes: 2};
    const liveRoutes = shallowReactive(new Map());
    const liveRoute = {timer: null, busy: false, again: false, text: null, result: null, pending: null, off: false, strikes: 0};
    function dropLiveRoutes() {
      liveRoute.text = liveRoute.result = null;
      if (liveRoutes.size) liveRoutes.clear();
    }
    function liveRouteTarget() {
      const drag = gesture.value;
      if (readOnly || !perfOptions.liveRoute || liveRoute.off || !drag || drag.type !== "move" || !drag.moved || drag.locked || drag.waiting) return null;
      if (drag.group.length !== 1 || toRaw(liftShift.group) !== toRaw(drag.group) || occupied(drag.nodeID)) return null;
      const id = drag.group[0].id;
      if (!toRaw(board.value).edges.some(edge => isRoutedType(edge.type) && (edge.source === id || edge.target?.node === id))) return null;
      return {drag, moved: {id, dx: liftShift.dx, dy: liftShift.dy}};
    }
    // Minden mozdulat újraindítja a nyugalmi időzítőt; ha közben kérés fut, a válasza után indul újra.
    function kickLiveRoute() {
      if (!perfOptions.liveRoute || liveRoute.off) return;
      clearTimeout(liveRoute.timer);
      liveRoute.timer = setTimeout(runLiveRoute, liveRouteRest);
    }
    function liveRouteMeasure(snapshot, answer) {
      if (snapshot <= liveRouteSlow.snapshot && answer <= liveRouteSlow.answer) { liveRoute.strikes = 0; return; }
      if (++liveRoute.strikes < liveRouteSlow.strikes && snapshot <= liveRouteSlow.snapshot * 3) return;
      liveRoute.off = true;
      dropLiveRoutes();
      warnNotice("Nagy lap: a vonalak húzás közben nem vezetődnek újra, csak elengedéskor.", 6000);
    }
    async function runLiveRoute() {
      liveRoute.timer = null;
      if (liveRoute.busy) { liveRoute.again = true; return; }
      const target = liveRouteTarget();
      if (!target) return;
      const started = performance.now();
      const now = routeSnapshot(target.moved), request = now && routeRequest(now, new Set(routeKeep));
      if (!request) { dropLiveRoutes(); return; }
      const text = JSON.stringify(request), built = performance.now();
      if (text === liveRoute.text) { showLiveRoutes(liveRoute.result, target.moved.id); return; }
      liveRoute.busy = true;
      const promise = layoutJob("route", request, null, text).promise;
      liveRoute.pending = {text, promise};
      try {
        const result = await promise;
        liveRoute.text = text; liveRoute.result = result;
        liveRouteMeasure(built - started, performance.now() - built);
        if (gesture.value === target.drag && !liveRoute.off) showLiveRoutes(result, target.moved.id);
      } catch { /* a háttérszál leállt: elengedéskor a routeWires úgyis számol */ } finally {
        if (liveRoute.pending?.promise === promise) liveRoute.pending = null;
        liveRoute.busy = false;
        if (liveRoute.again) { liveRoute.again = false; kickLiveRoute(); }
      }
    }
    // A válaszból a húzott doboz (`id`) vonalai, kapuk nélkül (az applyRouting szabályai szerint; csak ahol változott).
    function showLiveRoutes(result, id) {
      const cleared = new Set(result.cleared ?? []);
      for (const edge of toRaw(board.value).edges) {
        if (!isRoutedType(edge.type) || (edge.source !== id && edge.target?.node !== id)) continue;
        const next = {via: edge.via, viaAt: edge.viaAt, cuts: edge.cuts, hops: undefined}, via = result.via?.[edge.id];
        if (via?.length) { next.via = via; next.viaAt = result.at?.[edge.id]; }
        else if (via || cleared.has(edge.id)) next.via = next.viaAt = undefined;
        const cuts = edge.type === "circuit" ? result.cuts?.[edge.id] : undefined;
        if (cuts) next.cuts = cuts.length ? cuts : undefined;
        const shown = liveRoutes.get(edge.id);
        if (!shown || !sameValue(shown, next)) liveRoutes.set(edge.id, markRaw(next));
      }
    }
    // A válasz alkalmazása: a töréspontok a vonalakra, a változás a kiváltó művelet visszavonási lépésébe (`entry`)
    // olvasztva; parancsnál (és ha nincs kiváltó lépés) önálló lépésként.
    function applyRouting(result, wanted, entry) {
      const cleared = new Set(result.cleared ?? []);
      let touched = false;
      for (const edge of board.value.edges) {
        if (!isRoutedType(edge.type)) continue;
        const raw = toRaw(edge), via = result.via?.[edge.id];
        if (via?.length) {
          const at = result.at?.[edge.id];
          if (!sameValue(raw.via, via) || !sameValue(raw.viaAt, at)) { edge.via = via; if (at) edge.viaAt = at; else delete edge.viaAt; touched = true; }
        } else if ((via || cleared.has(edge.id)) && (raw.via || raw.viaAt)) { delete edge.via; delete edge.viaAt; touched = true; }
        if (wanted.release.has(edge.id) && raw.route) { delete edge.route; touched = true; }
        // Circuit vonal: a sarkok levágása (circuit-core.js); üres lista: nincs sarka.
        const cuts = edge.type === "circuit" ? result.cuts?.[edge.id] : undefined;
        if (cuts) {
          if (cuts.length) { if (!sameValue(raw.cuts, cuts)) { edge.cuts = cuts; touched = true; } }
          else if (raw.cuts) { delete edge.cuts; touched = true; }
        }
        // Hidak: a válasz az egész lapra szól; amelyik vonal nincs benne, annak nincs hídja.
        if (result.hops) {
          const hops = result.hops[edge.id];
          if (hops?.length) { if (!sameValue(raw.hops, hops)) { edge.hops = hops; touched = true; } }
          else if (raw.hops) { delete edge.hops; touched = true; }
        }
      }
      if (wanted.command && result.blocked?.length) warnNotice(result.blocked.length + " vonalnak nincs szabad útja a dobozok között; egyenesen maradt.");
      if (!touched) return;
      const keys = ["via", "viaAt", "route", "hops", "cuts"];
      const extra = worksheetChanges(historyBase, snapshotBoard()).filter(change => change.group === "edges" && keys.includes(change.key));
      if (!extra.length) return;
      // A napló alapja csak ezekkel a mezőkkel lép előre (a szerkesztés alatt álló mező változása a saját lépésében marad).
      const patch = new Map();
      for (const change of extra) (patch.get(change.id) ?? patch.set(change.id, []).get(change.id)).push(change);
      historyBase = {...historyBase, edges: historyBase.edges.map(item => {
        const changes = patch.get(item.id);
        if (!changes) return item;
        const next = {...item};
        for (const change of changes) { if (change.after === undefined) delete next[change.key]; else next[change.key] = copy(change.after); }
        return next;
      })};
      const target = !wanted.command && entry && undo.value.includes(entry) ? entry : null;
      if (target) {
        for (const change of extra) {
          // Az ugyanebben a lépésben létrejött vonal: a töréspont a létrehozás rekordjába kerül (külön mezőváltozásként
          // a visszavonás nem találná a már törölt vonalat).
          const created = target.find(item => item.group === "edges" && item.id === change.id && !item.key && item.after);
          const same = target.find(item => item.group === "edges" && item.id === change.id && item.key === change.key);
          if (created) {
            const after = {...created.after};
            if (change.after === undefined) delete after[change.key]; else after[change.key] = copy(change.after);
            created.after = after;
          } else if (same) same.after = change.after;
          else target.push(change);
        }
      } else {
        undo.value = [...undo.value.slice(-99), extra];
        if (wanted.command) redo.value = [];
      }
      markDirty();
    }
    // Parancs (helyi menü): a megadott vonalak – híján minden automatikus Circuit vonal – újravezetése. A név szerint
    // kért kézi vonalak jele feloldódik.
    function rerouteWires(ids) {
      menu.value = null;
      if (readOnly) return;
      if (ids) for (const id of ids) { routeWanted.only.add(id); routeWanted.release.add(id); }
      else routeWanted.all = true;
      routeWanted.command = true;
      scheduleRouting();
    }
    // Dobozok rendezése (docs/vonalvezetes-plan.md 7.): mindig külön parancs, soha nem automatikus. A számolás a
    // böngészőben, háttérszálon fut (layout-worker.js, arrange-core.js; a lap pillanatnyi állapotából); a szerkesztő a kapott helyeket és
    // méreteket írja a dobozokra. `scope.only`: csak a kijelölt dobozok, `scope.inside`: egy konténer tartalma; híján
    // az egész lap. A Circuit vonalak utána maguktól újravezetődnek, ugyanabba a visszavonási lépésbe olvasztva.
    const layoutChoices = [["down", "Fa lefelé"], ["right", "Fa jobbra"], ["grid", "Rács"], ["radial", "Sugaras"], ["playful", "Laza"], ["layered", "Rétegzett (folyamat)"]];
    let arranging = false;
    async function arrangeLayout(layout, scope = {}) {
      menu.value = null;
      if (arranging || readOnly || !board.value) return;
      arranging = true;
      const sheet = board.value;
      // A vonalak felirata (arrange-core.js): a két doboz között a felirat is elférjen. Kulcs: "forrás>cél".
      const labels = {};
      for (const edge of sheet.edges) {
        const extent = edge.source && edge.target?.node ? wireLabelExtent(edge) : null;
        if (extent) labels[edge.source + ">" + edge.target.node] = [Math.round(extent.w), Math.round(extent.h), extent.mode === "flat" ? 2 : extent.mode === "inline" ? 1 : 0];
      }
      const run = layoutJob("arrange", {sheet: encodeWorksheet(toRaw(sheet)), layout, only: scope.only, inside: scope.inside, labels},
        (done, total) => workProgress(work, done, total));
      const work = startWork("Dobozok rendezése…", run.cancel);
      try {
        const result = await run.promise;
        if (board.value !== sheet || gesture.value) return;
        // Más által éppen szerkesztett doboz nem mozdul.
        let touched = false;
        for (const node of sheet.nodes) {
          const box = result.boxes?.[node.id];
          if (!box || occupied(node.id)) continue;
          node.position = {x: box[0], y: box[1]};
          if (node.width !== box[2]) node.width = box[2];
          if (node.height !== box[3]) node.height = box[3];
          touched = true;
        }
        for (const edge of sheet.edges) {
          const ends = result.ends?.[edge.id];
          if (ends?.source && edge.sourcePoint) { edge.sourcePoint = {x: ends.source[0], y: ends.source[1]}; touched = true; }
          if (ends?.target && edge.target?.point) { edge.target.point = {x: ends.target[0], y: ends.target[1]}; touched = true; }
        }
        if (touched) modified();
      } catch (error) {
        if (error?.name !== "AbortError") problem.value = "A dobozok rendezése most nem sikerült.";
      } finally {
        endWork(work);
        arranging = false;
      }
    }
    // Közös törzs (docs/vonalvezetes-plan.md 8., docs/nagy-lap-vonalvezetes-plan.md 3.): a köteg egyforma megjelenésű
    // Circuit vonalai az elágazásig együtt futnak, és a törzs csak egyszer rajzolódik.
    // A lap kötegei (geometry.js lineBundles; kézi: az összefogott doboz vonalai, automatikus: nagy lapon az egy dobozból
    // induló / oda érkező egyforma vonalak): vonal → {key, hub, atSource}.
    const lineBundles = computed(() => bundlesOf(board.value?.edges ?? [], nodeMap.value));
    // Rajzoláskor vonalanként és kötegenként külön számított érték (PERF.md 7. szabály): a vonal csak a saját kötegének
    // jelét olvassa (szöveg: változatlan értéknél nem rajzolódik újra), a köteg alakját pedig csak a tagjai.
    const bundleKeyCells = new Map(), bundleShapeCells = new Map();
    const bundleKeyOf = id => {
      let cell = bundleKeyCells.get(id);
      if (!cell) bundleKeyCells.set(id, cell = computed(() => lineBundles.value.get(id)?.key ?? ""));
      return cell.value;
    };
    const bundleGroups = computed(() => {
      const groups = new Map(), bundles = lineBundles.value;
      if (!bundles.size) return groups;
      for (const edge of board.value?.edges ?? []) {
        const bundle = bundles.get(edge.id);
        if (bundle) (groups.get(bundle.key) ?? groups.set(bundle.key, []).get(bundle.key)).push({edge, atSource: bundle.atSource});
      }
      return groups;
    });
    // Egy köteg alakja: tagonként az elágazási pontok (`forks`) és a nem-gazda tagok ága (`trunks`: a törzs egyszer
    // rajzolódik, a többi vonal az elágazástól – geometry.js bundleShape; a szerver párja: Rendering.swift `forks` /
    // `trunks`). Változatlan utaknál ugyanaz az objektum (a tagok nem rajzolódnak újra). A mozgó vonal (húzott doboz
    // vonala) kimarad: a teljes útját rajzolja, és a társai húzás közben nem számolódnak újra képkockánként.
    function bundleShapeOf(key) {
      let cell = bundleShapeCells.get(key);
      if (!cell) {
        let last = null;
        bundleShapeCells.set(key, cell = computed(() => {
          const members = bundleGroups.value.get(key)?.filter(member => !edgeMotionOf(member.edge.id).moving);
          if (!members || members.length < 2) return last = null;
          const shape = bundleShape(members, nodeMap.value);
          return last = shape.mark === last?.mark ? last : markRaw(shape);
        }));
      }
      return cell.value;
    }
    function toggleBundle(node) {
      menu.value = null;
      if (node.bundle) delete node.bundle; else node.bundle = true;
      modified();
    }
    const hasCircuitLines = () => !!toRaw(board.value)?.edges.some(edge => isRoutedType(edge.type));
    // Megnyitáskor (docs/kliens-vezetes-circuit-plan.md 4.): a váz vagy levágás nélküli Circuit vonal (pl. MCP-ből, vagy
    // a beolvasáskor Circuit vonallá vált régi derékszögű vonal: worksheet-json.js) a vezetést kéri.
    function openCircuits() {
      if (readOnly || !board.value) return;
      const edges = board.value.edges;
      // Vezetetlen Circuit vonal: nincs útja, vagy van sarka, de nincs levágása (a sarok nélküli, egyenes vonalnak nincs
      // tárolt `cuts` mezője – az üres listát a mentés elhagyja –, ezért az nem számít vezetetlennek).
      const byID = new Map(board.value.nodes.map(node => [node.id, node]));
      const unrouted = edge => {
        if (edge.type !== "circuit") return false;
        if (!edge.via?.length) return true;
        if (edge.cuts) return false;
        const s = byID.get(edge.source), t = byID.get(edge.target?.node);
        if (!s || !t) return true;
        return orthoRoute(orthoBox(s, s.position), orthoBox(t, t.position), edge.via, edge.viaAt).points.length > 0;
      };
      // Ferde végű Circuit vonal (a „soha nem csatlakozik ferdén” szabály előtt vezetve: a doboz előtt legalább 6 egyenes
      // kell, route-core.js `endStraight`): név szerint újravezetődik. A szabad helyre, horgonyra kötött, kézi és
      // csomóponti vég kivétel.
      const slanted = edge => {
        if (edge.type !== "circuit" || !edge.via?.length || !edge.cuts?.length || edge.route === "manual") return false;
        const s = byID.get(edge.source), t = byID.get(edge.target?.node);
        if (!s || !t || s === t) return false;
        const r = circuitRoute(orthoRoute(orthoBox(s, s.position), orthoBox(t, t.position), edge.via, edge.viaAt), edge.cuts);
        const p = [r.from, ...r.points, r.to];
        const square = (a, b) => (Math.abs(a.x - b.x) < .5 || Math.abs(a.y - b.y) < .5) && Math.hypot(a.x - b.x, a.y - b.y) >= 5.5;
        const free = end => end === "source" ? edge.sourceAt || edge.sourceAnchor || s.type === "junction" : edge.target.at || edge.target.anchor || t.type === "junction";
        return (!free("source") && !square(p[0], p[1])) || (!free("target") && !square(p.at(-1), p.at(-2)));
      };
      const redo = edges.filter(slanted);
      for (const edge of redo) routeWanted.only.add(edge.id);
      if (edges.some(unrouted)) routeWanted.refresh = true;
      if (redo.length || routeWanted.refresh) scheduleRouting();
    }

    const center = () => [size.value.width / 2, size.value.height / 2];
    const worldAtCenter = () => {
      const [centerX, centerY] = center();
      const [x, y] = view.value.invert([centerX, centerY]);
      return {x: x - centerX, y: y - centerY};
    };

    // "dom" rajzoló: a mozdulat közbeni réteg (csak eltolás és a rögzítetthez mért nagyítás) és benne a világkonténer
    // (a rögzített nagyítás és a középpont eltolása). A stílusukat nem a Vue, hanem a placeWorld állítja.
    const shiftElement = ref(null), worldElement = ref(null);

    function world(event) {
      // "dom": a nem mozgó vászonterülethez mérve, az élő (mozdulat közbeni) nézettel – DOM-mátrix lekérdezése nélkül.
      const [px, py] = d3.pointer(event, zoomHost() ?? canvas.value);
      const [x, y] = (pendingView ?? view.value).invert([px, py]);
      const [centerX, centerY] = center();
      return {x: x - centerX, y: y - centerY};
    }

    const resizeTarget = computed(() => {
      if (!alt.value || ctrl.value) return;
      if (gesture.value?.type === "resize") return gesture.value.nodeID;
      if (!canvasPointer.value || !canvas.value) return;
      const point = world(canvasPointer.value);
      const padding = 16 / view.value.k;
      return orderedNodes.value.findLast(node => {
        if (isJunction(node)) return false;
        const drawn = drawnNode(node.id);
        return Math.abs(point.x - drawn.position.x) <= drawn.width / 2 + padding
          && Math.abs(point.y - drawn.position.y) <= drawn.height / 2 + padding;
      })?.id;
    });

    function rememberCanvasPointer({clientX, clientY}) {
      canvasPointer.value = {clientX, clientY};
    }

    function pastePosition() {
      if (canvasPointer.value) {
        const hit = document.elementFromPoint?.(canvasPointer.value.clientX, canvasPointer.value.clientY);
        if (!document.elementFromPoint || hit && canvas.value?.contains(hit)) return world(canvasPointer.value);
      }
      return worldAtCenter();
    }

    function clampPoint(point) {
      return {x: limit(point.x, -100000, 100000), y: limit(point.y, -100000, 100000)};
    }

    function measure() {
      // A látható terület a vászon szülője.
      const area = zoomHost() ?? canvas.value;
      if (area) size.value = {width: area.clientWidth, height: area.clientHeight};
    }

    // Nézetkorlátok. Legnagyobb nagyítás 800%. A legkisebb nagyításnál a teljes kompozíció oldalanként a képernyő
    // negyedét tölti ki; a 25% mindig elérhető (kis lapon is). Pásztázni bármelyik irányba addig lehet, amíg a legszélső
    // objektum éppen eltűnik a képernyő szélén.
    const maxScale = 8;
    function minScale() {
      const box = contentBox.value, {width, height} = size.value;
      if (!width || !height) return 0.0005;
      const fitScale = Math.min(width / Math.max(1, box.maxX - box.minX), height / Math.max(1, box.maxY - box.minY));
      return limit(fitScale / 4, 0.0005, 0.25);
    }
    function constrainView(transform) {
      const box = contentBox.value, {width, height} = size.value;
      if (!width || !height) return transform;
      const [centerX, centerY] = center(), k = transform.k;
      const x = limit(transform.x, -k * (box.maxX + centerX), width - k * (box.minX + centerX));
      const y = limit(transform.y, -k * (box.maxY + centerY), height - k * (box.minY + centerY));
      return x === transform.x && y === transform.y ? transform : d3.zoomIdentity.translate(x, y).scale(k);
    }
    function setView(transform) { d3.select(zoomHost()).call(zoom.transform, constrainView(transform)); }

    const pinchTolerance = 6; // CSS pixels between the two touch points
    // Csípési küszöb: két ujjal pásztázva az ujjak távolsága természetesen ingadozik; a nagyítás csak akkor indul, ha a
    // távolság a kezdetihez képest ennyinél jobban változik (a kezdeti távolság 15%-a, legalább 30 képpont). Onnan ugrás
    // nélkül folytatódik, és a mozdulat végéig követi az ujjakat.
    const pinchStart = distance => Math.max(30, distance * .15);
    let touchView;
    // Az ujjak helye a vászon nem mozgó tárolójához (.canvas-area) mérve – ugyanez a koordinátarendszer, amelyben a nézet
    // transzformja értelmezett. A mozgó réteghez mérve a csípés előnézete alatt (a réteg CSS-transzformja
    // mozog) visszacsatolás lett: kettős kép, megforduló irány, végül „elszaladó” nézet.
    function touchPair(event) {
      const frame = zoomHost() ?? canvas.value;
      const points = [...event.touches].sort((a, b) => a.identifier - b.identifier)
        .slice(0, 2).map(touch => d3.pointer(touch, frame));
      const [[ax, ay], [bx, by]] = points;
      return {x: (ax + bx) / 2, y: (ay + by) / 2, distance: Math.max(1, Math.hypot(ax - bx, ay - by))};
    }
    function startTouchView(event) {
      if (event.touches.length < 2) return;
      event.preventDefault();
      dropTouch();
      const drag = gesture.value;
      if (drag) {
        if (drag.waiting) gesture.value = null;
        else finishPointer({pointerId: drag.pointer}, true);
      }
      const pair = touchPair(event);
      clearTimeout(commitTimer);
      touchView = {...pair, zoomDistance: pair.distance, transform: pendingView ?? view.value};
      canDeselectOnClick = false;
    }
    // Csípés (két ujj): mozdulat közben, mint a görgetés és az egérrel pásztázás, csak a réteg CSS-transzformja változik
    // (previewView); a nézet a mozdulat végén, rövid nyugalom után rögzül (panCommitDelay). Korábban minden érintésmozdulat
    // rögzítette a nézetet (teljes újrarajzolás és újraraszterizálás): a tableten ettől villogtak az objektumok
    // (40 mozdulatra 42 újrarajzolás, 41 fps). A d3-zoom állapota (__zoom) is követi, hogy a következő mozdulat innen induljon.
    function moveTouchView(event) {
      if (!touchView || event.touches.length < 2) return;
      event.preventDefault();
      if (forcedFollow()) return;
      const pair = touchPair(event);
      const start = touchView.transform;
      const spread = pair.distance - touchView.distance, threshold = pinchStart(touchView.distance);
      if (!touchView.zooming && Math.abs(spread) > threshold) { touchView.zooming = true; touchView.offset = Math.sign(spread) * threshold; }
      const effective = touchView.zooming ? pair.distance - touchView.offset : touchView.distance;
      touchView.zoomDistance = limit(touchView.zoomDistance, effective - pinchTolerance, effective + pinchTolerance);
      const k = limit(start.k * touchView.zoomDistance / touchView.distance, Math.min(minScale(), start.k), maxScale);
      const [x, y] = start.invert([touchView.x, touchView.y]);
      const transform = constrainView(d3.zoomIdentity.translate(pair.x - x*k, pair.y - y*k).scale(k));
      const host = zoomHost();
      if (host) host.__zoom = transform;
      if (!touchView.moving) {
        touchView.moving = true;
        menu.value = null;
        lastClick = null;
        if (presentation.value && !presenting.value) following.value = false;
        markMoving("zoom", true);
      }
      if (presenting.value) sendPresentRect(transform);
      showZoomLevel(transform.k);
      previewView(transform);
    }
    function settleTouchView() {
      if (!touchView?.moving) return;
      markMoving("zoom", false);
      if (pendingView) commitTimer = setTimeout(() => commitView(pendingView), panCommitDelay);
    }
    function endTouchView(event) {
      if (!touchView) return;
      if (event.touches.length >= 2) { settleTouchView(); startTouchView(event); }
      else if (!event.touches.length) { settleTouchView(); touchView = null; }
    }
    // Görgő a vásznon: csak kijelölt doboz fölött görget, máshol nagyít (Ctrl + görgő, csípés: mindig nagyít). A kijelölt doboz
    // (egyedül vagy csoportban) mutató alatti, a görgő irányában görgethető része görget – a natív görgetés (a d3 nem fogja
    // el). A tartalom végén sem vált nagyításra. Élő webdoboz csak interaktívan görget (kijelölve és aktívan; akkor a görgő
    // az oldalé); kijelölve, de nem aktívan a görgő a vásznat nagyítja (a saját görgetősáv húzható).
    const scrollableStyles = new Set(["auto", "scroll"]);
    function wheelScrollsSelected(event) {
      if (event.ctrlKey || event.metaKey) return false;
      const target = event.target;
      const live = target?.closest?.("[data-live], [data-live-bars]");
      const owner = target?.closest?.("[data-node], [data-node-part]");
      const id = live ? live.dataset.live ?? live.dataset.liveBars : owner?.dataset.node ?? owner?.dataset.nodePart;
      if (id && selectedLive(id) && liveWebNode(nodeMap.value.get(id)) && liveStates.get(id) === "ready") return liveActive.value === id;
      if (id && selectedLive(id)) {
        const root = owner;
        const horizontal = Math.abs(event.deltaX) > Math.abs(event.deltaY) || (event.shiftKey && !event.deltaX);
        for (let el = target; el && el !== root?.parentElement; el = el.parentElement) {
          if (el.matches?.(".inline-edit textarea") && el.scrollHeight > el.clientHeight) return true;
          const style = getComputedStyle(el);
          if (horizontal ? scrollableStyles.has(style.overflowX) && el.scrollWidth > el.clientWidth + 1
            : scrollableStyles.has(style.overflowY) && el.scrollHeight > el.clientHeight + 1) return true;
        }
      }
      // Kijelölt passzív .web doboz fölött a görgő soha nem nagyítja a vásznat (2026-12-09) – akkor sem, ha a görgő
      // oldalirányú összetevője a nagyobb (érintős egér), vagy az esemény célja nem a görgető (fölötte futó vonal,
      // felirat, a nagyítás alatt rejtett szeletrács, éppen cserélődő szeletek): ilyenkor a doboz képe innen görget.
      for (const el of canvas.value?.querySelectorAll?.(".web-plain") ?? []) {
        const part = el.closest("[data-node], [data-node-part]"), other = part?.dataset.node ?? part?.dataset.nodePart;
        if (!other || !selectedLive(other)) continue;
        const box = el.getBoundingClientRect();
        if (event.clientX < box.left || event.clientX > box.right || event.clientY < box.top || event.clientY > box.bottom) continue;
        if (!el.contains(target)) {
          const unit = event.deltaMode === 1 ? 16 : event.deltaMode ? el.clientHeight : 1, k = box.width / (el.offsetWidth || 1) || 1;
          el.scrollBy(event.deltaX * unit / k, event.deltaY * unit / k);
          event.preventDefault();
        }
        return true;
      }
      return false;
    }
    // Görgős nagyítás. Egérgörgő: kattanásonként ±10 százalékpont, kerek értékekre (… 80 → 90 → 100 → 110 % …; 10 % alatt
    // 1, 1 % alatt 0,1 százalékpont). Érintőpad (csippentés, kétujjas görgetés) folyamatos marad (a d3 alapképlete).
    function wheelZoomDelta(event) {
      const smooth = -event.deltaY * (event.deltaMode === 1 ? .05 : event.deltaMode ? 1 : .002) * (event.ctrlKey ? 10 : 1);
      const legacy = event.wheelDeltaY ?? event.wheelDelta;
      const notch = event.deltaMode !== 0 || (legacy && legacy % 120 === 0) || (Number.isInteger(event.deltaY) && Math.abs(event.deltaY) >= 100);
      if (event.ctrlKey || !notch || !event.deltaY) return smooth;
      // A d3 a nézet állapotát az elemen tartja (`__zoom`; a szűkített csomagban nincs zoomTransform).
      const k = (this?.__zoom ?? view.value).k;
      return Math.log2(wheelZoomStep(k, event.deltaY < 0 ? 1 : -1) / k);
    }
    // Egy kattanás: 10 százalékpont, majd kerekítés a legközelebbi kerek értékre – nem kerek értékről így a lépés
    // irányában a távolabbi kerek értékre visz (82 % → + 90 %, − 70 %).
    function wheelZoomStep(k, direction) {
      let unit = 0.1;
      while (unit > 1e-4 && (direction < 0 ? k <= unit * 1.0001 : k < unit * 0.9999)) unit /= 10;
      return Math.max(unit, Math.round(k / unit + direction) * unit);
    }
    function initializeZoom() {
      if (!canvas.value || zoom) return;
      measure();
      zoom = d3.zoom().scaleExtent([0.0005, maxScale])
        .constrain(constrainView)
        .wheelDelta(wheelZoomDelta)
        .filter(event => {
          // A legkisebb nagyítás a kompozíció méretétől függ; a jelenleginél nagyobbra nem ugrik (pl. törlés után).
          zoom.scaleExtent([Math.min(minScale(), (pendingView ?? view.value).k), maxScale]);
          // A vezérlők és jelenlévők (a vászon szülőjének többi gyereke) fölötti események nem nagyítanak/pásztáznak. A
          // rajzeszközök canvasa (rajzmódban ez fogja el az egeret, laser.js) a vászon része.
          if (canvas.value?.contains && event.target && !canvas.value.contains(event.target) && !onDrawingOverlay(event)) return false;
          // Kötelező követésnél (előadás) a nézetet csak az előadó mozgatja.
          if (forcedFollow()) return false;
          if (event.type === "wheel") return !gesture.value && !wheelScrollsSelected(event);
          if (event.type === "touchstart") return false;
          // Egérrel csak a jobb gomb pásztáz, objektum fölött is; a bal gomb nem mozgatja a vásznat. Ctrl+jobb gomb a
          // vonalhúzásé (pressCanvas, pressNode). Mozgás nélküli felengedésre a helyi menü nyílik (rightPress, context).
          return event.button === 2 && !event.ctrlKey && !gesture.value;
        })
        .on("start", event => {
          mousePan = event.sourceEvent?.type === "mousedown";
          menu.value = null;
          if (event.sourceEvent) lastClick = null;
          // Előadás követése közben a saját mozdulat leválaszt (kötelező követésnél ide sem jut el).
          if (event.sourceEvent && !event.sourceEvent.presentation && presentation.value && !presenting.value) following.value = false;
          markMoving("zoom", true);
        })
        .on("zoom", event => {
          if (presenting.value) sendPresentRect(event.transform);
          showZoomLevel(event.transform.k);
          const type = event.sourceEvent?.type;
          if (type === "mousemove" || type === "pointermove" || type === "touchmove") panning.value = true;
          // Felhasználói mozdulat (görgetés, egérrel pásztázás) közben csak a vászon CSS-rétege mozog;
          // a programozott nézetváltás (Mind, keresés, érintés) azonnal érvényes.
          if (event.sourceEvent) previewView(event.transform);
          else commitView(event.transform);
        })
        .on("end", event => {
          mousePan = false;
          panning.value = false;
          // Görgős nagyítás: a nézet rögzítése (a teljes újrarajzolás, kis nagyításnál 30–130 ms-os képkocka) nem a
          // görgetés minden szünetében történik, hanem csak rövid nyugalom után. Egérgörgőnél így a kattanások egy
          // folyamatos mozdulattá olvadnak össze, nem akad meg minden kattanás után.
          // Egérrel pásztázásnál ugyanígy (perfOptions.panCommit, alapból 400 ms): a felengedés pillanatában nincs teljes
          // újrarajzolás (Safariban 55–70 ms-os képkocka volt minden pásztázás végén), az egymás utáni húzások között pedig
          // egyáltalán nincs. Kattintás előtt a flushView azonnal rögzít; a pontkoordináták (world) közben is helyesek.
          const source = event?.sourceEvent?.type;
          if (source === "wheel" && pendingView) commitTimer = setTimeout(() => commitView(pendingView), wheelCommitDelay);
          else if (pendingView && (source === "mouseup" || source === "pointerup")) commitTimer = setTimeout(() => commitView(pendingView), panCommitDelay);
          else commitView(event?.transform ?? pendingView);
          markMoving("zoom", false);
        });
      // A zoom a nem transzformált szülőn figyel, így a mozdulat közbeni CSS-transzform nem zavarja a koordinátáit.
      d3.select(zoomHost()).call(zoom).on("dblclick.zoom", null);
      resizeObserver = new ResizeObserver(measure);
      resizeObserver.observe(zoomHost() ?? canvas.value);
      fit();
    }

    // Nagyítás és pásztázás a grafikus kártyán: mozdulat közben a teljes vászon-SVG egy CSS-transzformmal
    // skálázódik és tolódik, újrarajzolás és SVG-újraelrendezés nélkül; a valódi nézet a mozdulat végén egyszer frissül.
    // A pontkoordináták (world) közben is helyesek, mert a getScreenCTM a CSS-transzformot is tartalmazza.
    function zoomHost() { return canvas.value?.closest?.(".canvas-area") ?? canvas.value?.parentElement; }
    // A réteg, amelyen a mozdulat közbeni CSS-transzform van.
    function layerElement() { return shiftElement.value; }
    // "dom" rajzoló – a nézet elhelyezése: világ = scale(k₀) translate(közép), ahol k₀ a rögzített nagyítás; réteg =
    // translate(x, y) scale(k / k₀). Pásztázáskor csak a réteg eltolása változik (a grafikus kártya tolja, a már kirajzolt
    // csempékkel; nincs újrafestés és nincs rögzítési lépés); nagyítás közben a réteg a kész képet skálázza, a világ
    // nagyítása a mozdulat végén (`commit`) áll át – ez az egyetlen újrafestés.
    let worldScale = null, worldCenter = "";
    function placeWorld(transform, commit = false) {
      const shift = shiftElement.value, worldBox = worldElement.value;
      if (!shift?.style || !worldBox?.style) return;
      const [centerX, centerY] = center(), key = centerX + "," + centerY;
      if (worldScale == null || worldCenter !== key || (commit && worldScale !== transform.k)) {
        if (worldScale == null || commit) worldScale = transform.k;
        worldCenter = key;
        worldBox.style.transform = "scale(" + worldScale + ") translate(" + centerX + "px, " + centerY + "px)";
        // A nagyítástól független vastagságok (találati sávok, fogantyúk, keretek) ebből számolnak (app.css „dom rajzoló”):
        // a `non-scaling-stroke` a világ CSS-nagyítását nem ellensúlyozza. Csak a nagyítás rögzítésekor változik.
        if (worldBox.style.getPropertyValue("--world-k") !== String(worldScale)) worldBox.style.setProperty("--world-k", String(worldScale));
        // 50% alatt a dobozhoz kötött vonalvégek nem foghatók meg, a kattintás a dobozé (app.css `[data-far]`).
        worldBox.toggleAttribute?.("data-far", worldScale < 0.5);
      }
      const scale = transform.k / worldScale;
      steadyTransform(shift, "matrix(" + scale + ",0,0," + scale + "," + transform.x + "," + transform.y + ")");
    }
    // "dom" rajzoló – távoli dobozok kihagyása. A látható terület körül oldalanként egy képernyőnyi (3 × 3) rész dobozai
    // rajzolódnak; a többi `content-visibility: hidden` (a böngésző nem festi, nem rétegezi, a bennük futó animáció áll).
    // Így a festés és az újrarétegezés a látható környezettel arányos (p1000: újrarétegezésenként 39 helyett 6 ms).
    // A halmaz csak akkor számolódik újra, ha a látható terület a megtartott rész széléhez ér (vagy annál jóval kisebb lett):
    // pásztázás közben jellemzően egyszer sem, a nézet rögzítésekor igen. A böngészőre bízott `content-visibility: auto`
    // pásztázás közben folyamatosan kapcsolgatta a dobozokat (p1000: 59 helyett 50 fps).
    let keepArea = null;
    function cullNodes(transform, force = false) {
      const root = canvas.value, {width, height} = size.value;
      if (!root?.querySelectorAll || !width || !height || perfOptions.cull === false) return;
      const [centerX, centerY] = center(), [left, top] = transform.invert([0, 0]), [right, bottom] = transform.invert([width, height]);
      const x0 = left - centerX, y0 = top - centerY, x1 = right - centerX, y1 = bottom - centerY, w = x1 - x0, h = y1 - y0;
      if (!force && keepArea) {
        const [kx0, ky0, kx1, ky1] = keepArea, edge = .2;
        const inside = x0 - edge * w >= kx0 && y0 - edge * h >= ky0 && x1 + edge * w <= kx1 && y1 + edge * h <= ky1;
        if (inside && kx1 - kx0 <= 6 * w) return;
      }
      keepArea = [x0 - w, y0 - h, x1 + w, y1 + h];
      const [kx0, ky0, kx1, ky1] = keepArea;
      for (const element of root.querySelectorAll("svg.node-layer")) {
        const box = element.viewBox.baseVal;
        const value = box.x > kx1 || box.x + box.width < kx0 || box.y > ky1 || box.y + box.height < ky0 ? "hidden" : "";
        if (element.style.contentVisibility !== value) element.style.contentVisibility = value;
      }
      // Az élő weboldalak csomagolói (a 10 mp-es elalvásig még a DOM-ban vannak) és a dobozok HTML-rétegei ugyanígy.
      for (const element of root.querySelectorAll(".web-live, .node-html")) {
        const x = parseFloat(element.style.left), y = parseFloat(element.style.top);
        const value = x > kx1 || x + parseFloat(element.style.width) < kx0 || y > ky1 || y + parseFloat(element.style.height) < ky0 ? "hidden" : "";
        if (element.style.contentVisibility !== value) element.style.contentVisibility = value;
      }
    }
    // Csak a látható dobozok és vonalak animációja fut (döntés: 2026-12-06): a kirajzolt (cullNodes), de a képernyőn kívül eső
    // dobozok rétege és animált vonalak csoportja `data-offscreen` jelzőt kap (app.css: az animációjuk szünetel). Csak a nézet rögzítésekor számol
    // (pásztázás közben nem); újra láthatóvá válva az animáció a közös ütemre igazodik (queueMotionAlign).
    const dotMinimum = 3;
    // 15% nagyítás alatt (és ott) egyik vonalanimáció sem fut (szaggatás, lüktetés, pötty, nyílhegy; döntés: 2026-12-08):
    // ilyen kicsiben nem látszik, de minden lépése a látható lapot festi újra. Kapcsoló: tnPerf.wireStill (nagyítás).
    const wireStillZoom = Number(perfOptions.wireStill ?? .15);
    function wireExtent(id) {
      const edge = id == null ? null : edgeMap.value.get(id);
      const points = edge && edgeBounds.get(toRaw(edge))?.points;
      if (!points?.length) return null;
      let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
      for (const {x, y} of points) { if (x < minX) minX = x; if (x > maxX) maxX = x; if (y < minY) minY = y; if (y > maxY) maxY = y; }
      const pad = 40;
      return {x: minX - pad, y: minY - pad, width: maxX - minX + 2 * pad, height: maxY - minY + 2 * pad};
    }
    function pauseOffscreen(transform) {
      const root = canvas.value, {width, height} = size.value;
      if (!root?.querySelectorAll || !width || !height || perfOptions.cull === false) return;
      const [centerX, centerY] = center(), [left, top] = transform.invert([0, 0]), [right, bottom] = transform.invert([width, height]);
      const x0 = left - centerX, y0 = top - centerY, x1 = right - centerX, y1 = bottom - centerY;
      let resumed = false, shown = 0;
      for (const element of root.querySelectorAll("svg.node-layer")) {
        if (element.style.contentVisibility === "hidden") continue;
        const box = element.viewBox.baseVal;
        const away = box.x > x1 || box.x + box.width < x0 || box.y > y1 || box.y + box.height < y0;
        if (!away) shown++;
        if (away === element.hasAttribute("data-offscreen")) continue;
        element.toggleAttribute("data-offscreen", away);
        if (!away && element.querySelector(".node-motion")) resumed = true;
      }
      // Az animált vonalak ugyanígy (csak az álló rétegekben; a mozgó réteg vonalai húzás közben amúgy is állnak): a
      // vonal kiterjedése a rajzából (getBBox, csak az animált vonalakon, a nézet rögzítésekor).
      // A futó pötty kis nagyításon (a képernyőn `dotMinimum` képpontnál kisebb) a helyén áll (`data-tiny`, app.css): minden
      // lépése a látható lapot újrafestette – Safariban p1000 teljes nézetében 38 pötty miatt üresjáratban is ~67 ms-os
      // képkockák (15 fps; döntés: 2026-12-08, PERF.md „Safari: a doboz elengedése”).
      for (const element of root.querySelectorAll("svg.wire-layer:not(.moving) g.wire")) {
        if (!element.querySelector(".wire-dot, [class*='wire-motion']")) {
          if (element.hasAttribute("data-offscreen")) element.removeAttribute("data-offscreen");
          continue;
        }
        const still = transform.k <= wireStillZoom;
        if (still !== element.hasAttribute("data-still")) { element.toggleAttribute("data-still", still); if (!still) resumed = true; }
        const dot = element.querySelector(".wire-dot");
        if (dot) {
          const tiny = (Number(dot.getAttribute("stroke-width")) || 6) * transform.k < dotMinimum;
          if (tiny !== dot.hasAttribute("data-tiny")) { dot.toggleAttribute("data-tiny", tiny); if (!tiny) resumed = true; }
        }
        // A vonal kiterjedése a lap határának számolásakor vonalanként eltárolt pontjaiból (edgeBounds, contentBox); a
        // getBBox minden hívása kényszerített stílus- és elrendezés-számolás volt: p1000-en a nézet rögzítésekor ~115 ms
        // (2026-12-08). A pontok a vonal útja; a címke és a nyílhegy miatt egy kis ráhagyással. Csak ha nincs adat: getBBox.
        const bounds = wireExtent(element.getAttribute("data-edge"));
        let box = bounds;
        if (!box) { try { box = element.getBBox(); } catch { continue; } }
        const away = box.x > x1 || box.x + box.width < x0 || box.y > y1 || box.y + box.height < y0;
        if (away === element.hasAttribute("data-offscreen")) continue;
        element.toggleAttribute("data-offscreen", away);
        if (!away) resumed = true;
      }
      visibleNodes = shown;
      if (resumed) queueMotionAlign();
    }
    // Munkalap → képernyő mátrix az élő nézetből (a lézer / egérmutatók canvasának és a ping helyének): a "dom" rajzolónál
    // nincs SVG-gyökér, amelytől lekérdezhető lenne, és így Safari-eltérés sincs (screen-matrix.js).
    function worldScreenMatrix() {
      const area = zoomHost()?.getBoundingClientRect?.();
      if (!area) return null;
      const t = pendingView ?? view.value, [centerX, centerY] = center();
      return new DOMMatrix([t.k, 0, 0, t.k, area.left + t.x + t.k * centerX, area.top + t.y + t.k * centerY]);
    }
    let pendingView = null;
    // A görgős nagyítás halasztott rögzítése (lásd a zoom "end" kezelőjét); kattintás előtt azonnal lefut (flushView).
    const wheelCommitDelay = Number(perfOptions.wheelCommit ?? 300), panCommitDelay = Number(perfOptions.panCommit ?? 400);
    let commitTimer = null;
    function flushView() { if (commitTimer != null && pendingView) commitView(pendingView); }
    // Safari: ha a mozdulat a rögzített lépték felénél kisebbre kicsinyít, a világréteget a mozdulat közben is új léptékre rögzíti.
    // Különben a réteg (a régi léptékkel raszterezve) minden további kicsinyítési lépésnél 110–250 ms-os képkockát adott
    // (p1000 teljes nézet: lassú 37 → 53, gyors 38 → 60 fps, 2026-12-08); a rögzítés egyetlen újrafestés. Chrome-ban nem kell
    // (a kompozitor a meglévő raszteren skáláz). Kapcsoló: tnPerf.recommit (arány, 0 = ki).
    const recommitRatio = Number(perfOptions.recommit ?? (chromeEngine ? 0 : .5));
    function previewView(transform) {
      clearTimeout(commitTimer);
      commitTimer = null;
      pendingView = transform;
      mouse?.retrack();
      if (!layerElement()?.style) return;
      placeWorld(transform, worldScale != null && transform.k / worldScale < recommitRatio); cullNodes(transform);
      // A rajzeszközök (filc) canvasa a vászon fölött van: a nézettel együtt újrarajzolódik (csak ha van mit).
      laser.invalidate();
      // A rács nem skálázódik a réteggel: a mintája közvetlenül az élő nézetet követi.
      const [centerX, centerY] = center();
      if (perfOptions.grid === "css" || perfOptions.grid === "draw") applyGrid(transform, false);
    }
    // Háttérrács CSS-háttérként, saját rétegben (perfOptions.grid = "css", alap). Az SVG-minta festése Safariban drága:
    // külön SVG-rétegként ("separate") minden képkockában újrafestődött, a vászon rétegében ("canvas") pedig a nézet minden
    // rögzítését lassította. A csempézett CSS-háttér olcsó, és közvetlenül követi az élő nézetet.
    const gridElement = ref(null);
    const wrap = (value, size) => ((value % size) + size) % size;
    function gridBackground(transform) {
      const [centerX, centerY] = center();
      const k = transform.k, spacing = gridSpacing.value, {grid, glass} = graphics.value;
      const originX = transform.x + k * centerX, originY = transform.y + k * centerY;
      const layers = [];
      const lines = (alpha, step) => {
        const width = Math.max(k, .5), color = "rgba(120,155,176," + alpha + ")";
        for (const side of ["right", "bottom"])
          layers.push(["linear-gradient(to " + side + ", " + color + " " + width + "px, transparent " + width + "px)", step * k, width / 2]);
      };
      if (grid === "drafting" || grid === "lines") {
        lines(.22, grid === "drafting" ? spacing * 5 : spacing);
        if (grid === "drafting") lines(.08, spacing);
      } else {
        const radius = (glass ? 1 : 1.1) * k, hex = glass ? "#a397bf" : gridColor.value;
        const rgb = [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16)).join(",");
        const color = "rgba(" + rgb + "," + (glass ? .24 : .28) + ")";
        layers.push(["radial-gradient(circle, " + color + " " + radius + "px, transparent " + (radius + .6) + "px)", spacing * k, spacing * k / 2]);
      }
      return {
        backgroundImage: layers.map(layer => layer[0]).join(","),
        backgroundSize: layers.map(layer => layer[1] + "px " + layer[1] + "px").join(","),
        backgroundPosition: layers.map(layer => wrap(originX - layer[2], layer[1]) + "px " + wrap(originY - layer[2], layer[1]) + "px").join(","),
      };
    }
    // Háttérrács vászonelemre (<canvas>) rajzolva (perfOptions.grid = "draw", alap). A csempézett CSS-háttérnél a böngésző
    // a csempe méretét egész képpontra kerekíti; a tört rácsköznél (szinte minden nagyításnál) ez csempénként összeadódik,
    // ezért Safariban nagyítás közben a rács ugrált – kis nagyításnál (sok csempe) jobban, nagynál kevésbé. Itt minden pont
    // és vonal a saját, pontos helyére kerül. Sok pontnál (kis nagyítás) egy mintával töltünk, amelynek a léptéke tört is lehet.
    let gridTile = null;
    function drawGrid(element, transform, width, height) {
      const context = element.getContext?.("2d");
      if (!context) return;
      const ratio = window.devicePixelRatio || 1;
      const w = Math.round(width * ratio), h = Math.round(height * ratio);
      if (element.width !== w || element.height !== h) { element.width = w; element.height = h; }
      context.setTransform(1, 0, 0, 1, 0, 0);
      context.clearRect(0, 0, w, h);
      if (!gridVisible.value || !w || !h) return;
      const [centerX, centerY] = center();
      const k = transform.k, spacing = gridSpacing.value, {grid, glass} = graphics.value;
      // A vászon origója eszközképpontban; a rács pontjai és vonalai ettől a rácsköz egész számú többszöröseire esnek.
      const originX = (transform.x + k * centerX) * ratio, originY = (transform.y + k * centerY) * ratio;
      const first = (origin, period) => wrap(origin, period) - period;
      const lines = (alpha, step) => {
        const period = step * k * ratio, thickness = Math.max(1, Math.round(Math.max(k, .5) * ratio));
        if (period < 3) return;
        context.fillStyle = "rgba(120,155,176," + alpha + ")";
        for (let x = first(originX, period); x < w + period; x += period) context.fillRect(Math.round(x - thickness / 2), 0, thickness, h);
        for (let y = first(originY, period); y < h + period; y += period) context.fillRect(0, Math.round(y - thickness / 2), w, thickness);
      };
      if (grid === "drafting" || grid === "lines") {
        if (grid === "drafting") lines(.08, spacing);
        lines(.22, grid === "drafting" ? spacing * 5 : spacing);
        return;
      }
      const period = spacing * k * ratio, radius = (glass ? 1 : 1.1) * k * ratio;
      if (period < 2) return;
      const hex = glass ? "#a397bf" : gridColor.value, alpha = glass ? .24 : .28;
      const rgb = [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16)).join(",");
      // Képpontnál kisebb pont: egy képpontnyi négyzet, a területével arányosan halványítva (különben eltűnne vagy vibrálna).
      // A pontok egyetlen útba kerülnek, és egy kitöltés rajzolja ki őket: pontonként külön kitöltéssel (akár 2500 képkockánként)
      // Safariban – ahol a canvas parancsait külön folyamat hajtja végre – a kép a mozdulat mögött lemaradt (kicsinyítve jobban).
      const dot = (target, x, y) => {
        if (radius >= .75) { target.moveTo(x + radius, y); target.arc(x, y, radius, 0, 2 * Math.PI); }
        else target.rect(x - .5, y - .5, 1, 1);
      };
      const color = "rgba(" + rgb + "," + (radius >= .75 ? alpha : alpha * Math.min(1, Math.max(.2, Math.PI * radius * radius))) + ")";
      if ((w / period) * (h / period) <= 2500) {
        context.fillStyle = color;
        context.beginPath();
        for (let x = first(originX, period); x < w + period; x += period)
          for (let y = first(originY, period); y < h + period; y += period) dot(context, x, y);
        context.fill();
        return;
      }
      // Sok pont: egyetlen kitöltés mintával. A csempe egész képpontos, a minta transzformja adja a pontos (tört) rácsközt.
      // A csempe legalább 64 képpontos, pontonként `tileSize` képponttal: a Safari 2D-vászna a mintát csempénként rakja ki,
      // az egypontos 2–5 képpontos csempével p1000 teljes nézetében egy újrarajzolás 40–320 ms volt (több millió csempe;
      // nagyítás közben minden negyedik lépésnél, 2026-12-08). A kép ugyanaz: a pontok a csempén belül is `tileSize` távolra.
      const tileSize = Math.max(2, Math.round(period)), repeat = Math.max(1, Math.ceil(64 / tileSize));
      const key = tileSize + "/" + radius.toFixed(2) + "/" + color;
      if (gridTile?.key !== key) {
        const tile = document.createElement("canvas");
        tile.width = tile.height = tileSize * repeat;
        const tileContext = tile.getContext("2d");
        tileContext.fillStyle = color;
        tileContext.beginPath();
        for (let i = 0; i < repeat; i++) for (let j = 0; j < repeat; j++) dot(tileContext, (i + .5) * tileSize, (j + .5) * tileSize);
        tileContext.fill();
        gridTile = {key, tile};
      }
      const pattern = context.createPattern(gridTile.tile, "repeat");
      const scale = period / tileSize;
      pattern.setTransform?.(new DOMMatrix([scale, 0, 0, scale, originX - period / 2, originY - period / 2]));
      context.fillStyle = pattern;
      context.fillRect(0, 0, w, h);
    }
    // Átlátszó vászonszínű dobozok (seeThrough) alatt a rács ki van vágva: a doboz alakja (vászonegységben, a doboz
    // közepéhez képest) SVG-útvonalként; a húzott csoport a húzás eltolásával.
    const noHoles = [];
    const gridHoles = computed(() => {
      const nodes = board.value && texturedCanvas() ? orderedNodes.value.map((node, index) => [node, index]).filter(([node]) => seeThrough(node)) : [];
      if (!nodes.length) return noHoles;
      const drag = gesture.value, delta = drag?.type === "batch" && drag.delta ? drag.delta : null;
      return nodes.map(([node, index]) => {
        const [tag, a] = sketchedBox(node) ? ["path", {d: boxSketch(node).fill}] : boxShapeGeometry(node);
        const d = tag === "path" ? a.d : tag === "polygon" ? "M" + a.points + "Z"
          : tag === "ellipse" ? `M${-a.rx} 0A${a.rx} ${a.ry} 0 1 0 ${a.rx} 0A${a.rx} ${a.ry} 0 1 0 ${-a.rx} 0Z`
          : roundedRectPath(a.x, a.y, a.width, a.height, Math.min(a.rx ?? 0, a.width / 2, a.height / 2));
        const shift = delta && drag.members?.has(node.id) ? delta
          : liftShift.members?.has(node.id) && liftTick.value >= 0 ? {x: liftShift.dx, y: liftShift.dy} : {x: 0, y: 0};
        return {id: node.id, index, x: node.position.x + shift.x, y: node.position.y + shift.y, width: node.width, height: node.height, d};
      });
    });
    // Ami egy átlátszó vászonszínű doboz alatt van (a rajzolási sorrendben előtte), és átfedi, az a doboz alakjában ki
    // van takarva (maszk): a dobozon át a vászon valódi (mozgó) textúrája látszik, az alatta álló doboz, vonal, árnyék
    // nem. A doboz tartalma (a gyermekei) fölötte van, az látszik. Eredmény: elem kulcsa → a takaró dobozok azonosítói;
    // ha a halmaz nem változik, ugyanaz az objektum (a jelenet így mozgatáskor nem rajzolódik újra, csak a maszkok).
    const noMasks = new Map();
    let lastMasks = noMasks, lastMaskKey = "";
    const underMasks = computed(() => {
      const holes = gridHoles.value;
      if (!holes.length) { lastMasks = noMasks; lastMaskKey = ""; return noMasks; }
      const result = new Map(), drag = gesture.value, delta = drag?.type === "batch" && drag.delta ? drag.delta : null;
      const area = (hole, pad) => ({x: hole.x - hole.width / 2 - pad, y: hole.y - hole.height / 2 - pad, width: hole.width + 2 * pad, height: hole.height + 2 * pad});
      const overlaps = (a, b) => a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height;
      orderedNodes.value.forEach((node, index) => {
        const above = holes.filter(hole => hole.index > index);
        if (!above.length) return;
        const shift = delta && drag.members?.has(node.id) ? delta
          : liftShift.members?.has(node.id) && liftTick.value >= 0 ? {x: liftShift.dx, y: liftShift.dy} : {x: 0, y: 0};
        // Az árnyék a doboz alatt-mellett túlnyúlik: bő ráhagyás.
        const own = area({x: node.position.x + shift.x, y: node.position.y + shift.y, width: node.width, height: node.height}, 48);
        const ids = above.filter(hole => overlaps(own, area(hole, 0))).map(hole => hole.id);
        if (ids.length) result.set(node.id, ids);
      });
      wireLayers.value.forEach((edges, layer) => {
        const above = holes.filter(hole => hole.index >= layer);
        if (above.length) for (const edge of edges) {
          const geometry = wireGeometry(edge);
          const ids = above.filter(hole => edgeInRectangle(geometry, area(hole, 8), true)).map(hole => hole.id);
          if (ids.length) result.set("edge/" + edge.id, ids);
        }
      });
      const key = [...result].map(([item, ids]) => item + ":" + ids.join(",")).join(";");
      if (key === lastMaskKey) return lastMasks;
      lastMaskKey = key;
      return lastMasks = result;
    });
    const underMaskID = key => "under-" + key.replace(/[^\w-]/g, "-");
    // A takaró maszkok (vászonkoordinátában; a helyük mozgatáskor csak itt frissül).
    const UnderMasks = {
      setup: () => () => {
        const masks = underMasks.value;
        if (!masks.size) return null;
        const holes = new Map(gridHoles.value.map(hole => [hole.id, hole])), reach = 200000;
        // "dom" rajzoló: a maszk területe a rétegek doboza (a ±200 000 egység ott óriási kompozitor-réteget adna).
        const [left, top, width, height] = layerBox.value.split(" ").map(Number);
        const region = {x: left, y: top, width, height};
        return h("defs", {"data-editor-only": ""}, [...masks].map(([key, ids]) => h("mask", {key, id: underMaskID(key), maskUnits: "userSpaceOnUse", ...region}, [
          h("rect", {...region, fill: "#fff"}),
          ...ids.map(id => holes.get(id)).filter(Boolean).map(hole => h("path", {key: hole.id, d: hole.d, fill: "#000", transform: "translate(" + hole.x + " " + hole.y + ")"})),
        ])));
      },
    };
    const roundedRectPath = (x, y, w, h, r) => r > 0
      ? `M${x + r} ${y}H${x + w - r}A${r} ${r} 0 0 1 ${x + w} ${y + r}V${y + h - r}A${r} ${r} 0 0 1 ${x + w - r} ${y + h}H${x + r}A${r} ${r} 0 0 1 ${x} ${y + h - r}V${y + r}A${r} ${r} 0 0 1 ${x + r} ${y}Z`
      : `M${x} ${y}H${x + w}V${y + h}H${x}Z`;
    const holePaths = new Map();
    function cutGridHoles(context, transform) {
      const holes = gridHoles.value;
      if (!holes.length) return;
      const [centerX, centerY] = center(), ratio = window.devicePixelRatio || 1, k = transform.k;
      context.save();
      context.globalCompositeOperation = "destination-out";
      context.fillStyle = "#000";
      for (const hole of holes) {
        let path = holePaths.get(hole.d);
        if (!path) {
          if (holePaths.size > 500) holePaths.clear();
          holePaths.set(hole.d, path = new Path2D(hole.d));
        }
        context.setTransform(k * ratio, 0, 0, k * ratio, (transform.x + k * (centerX + hole.x)) * ratio, (transform.y + k * (centerY + hole.y)) * ratio);
        context.fill(path);
      }
      context.restore();
    }
    // A vászon textúrája a rajzolt rács mögé (graphics.textures.canvas): a
    // rács és a kivágott lyukak után "destination-over"-rel, így a vászonszínű dobozok helyén is látszik. Vászonegységben
    // áll, a tartalommal együtt mozog és nagyul (nincs ugrás a nagyítás rögzítésekor). Részletességi szintek (LOD, mint a
    // Blender rácsa vagy a „zoomable texturing”): a csempe vászonbeli mérete `size` · 2^n, és mindig két szomszédos
    // szint látszik egymásba úsztatva, így a szemcse a képernyőn `size` és 2·`size` képpont között marad, és szintváltáskor
    // sem ugrik. A mozdulat minden képkockájában két mintás kitöltés. „Díszítő háttér kikapcsolása”: nincs textúra.
    const textureImages = new Map();
    function textureImage(url) {
      let image = textureImages.get(url);
      if (!image) {
        image = new Image();
        image.onload = () => applyGrid(pendingView ?? view.value);
        image.src = url;
        textureImages.set(url, image);
      }
      return image.complete && image.naturalWidth ? image : null;
    }
    function drawTexture(element, transform) {
      if (plainBackground.value) return;
      const layer = textureLayer("canvas"), context = element.getContext?.("2d");
      const image = layer && context ? textureImage(textureURL(layer.image)) : null;
      if (!image || !element.width || !element.height) return;
      const ratio = window.devicePixelRatio || 1, [centerX, centerY] = center(), k = transform.k;
      const size = graphics.value.textures?.size ?? 256, opacity = layer.opacity ?? 1;
      // level: hányszor kell a csempét duplázni, hogy a képernyőn `size` legyen; t: a két szomszédos szint aránya.
      const level = Math.log2(1 / k), n = Math.floor(level), t = level - n;
      const originX = (transform.x + k * centerX) * ratio, originY = (transform.y + k * centerY) * ratio;
      const fill = (world, alpha) => {
        if (alpha <= 0.002) return;
        const scale = world * k * ratio / image.naturalWidth, pattern = context.createPattern(image, "repeat");
        pattern.setTransform?.(new DOMMatrix([scale, 0, 0, scale, originX, originY]));
        context.globalAlpha = alpha;
        context.fillStyle = pattern;
        context.fillRect(0, 0, element.width, element.height);
      };
      context.save();
      context.setTransform(1, 0, 0, 1, 0, 0);
      context.globalCompositeOperation = "destination-over";
      // Elöl a finomabb szint (képernyőn size/2…size), mögötte a durvább (size…2·size); az átlátszatlanságok úgy, hogy a
      // kettő együtt `opacity` legyen, a szintek súlya pedig 1 − t és t (folytonos áttűnés).
      const front = opacity * (1 - t);
      fill(size * 2 ** n, front);
      fill(size * 2 ** (n + 1), front < 1 ? opacity * t / (1 - front) : 0);
      context.restore();
    }
    // A rajzolt rács (canvas) mozdulat közben nem rajzolódik újra: a vászonelem a látható területnél oldalanként `gridPad`
    // képponttal nagyobb, és a nézetet a CSS-transzformja követi (a grafikus kártya tolja / skálázza, mint a világot). Újra
    // csak akkor rajzolódik, ha a látható terület kilógna belőle, ha a nagyítás érdemben eltér a kirajzolttól, a nézet
    // rögzítésekor (ha közben nagyítás volt), és ha a tartalma változik (`redraw`). Képkockánkénti újrarajzolással a teljes
    // vászon minden egérmozdulatra újratöltődött: Safariban a kép a mozdulat mögött lemaradt, rács nélkül nem (2026-12-01).
    const gridPad = Number(perfOptions.gridPad ?? 200);
    let gridDrawn = null;
    function gridShift(transform) {
      const {width, height} = size.value, r = transform.k / gridDrawn.k;
      const tx = gridPad - r * (gridPad + gridDrawn.x) + transform.x, ty = gridPad - r * (gridPad + gridDrawn.y) + transform.y;
      const covered = r > .8 && r < 1.5 && tx - gridPad <= 0 && ty - gridPad <= 0
        && tx - gridPad + r * (width + 2 * gridPad) >= width && ty - gridPad + r * (height + 2 * gridPad) >= height;
      return covered ? "matrix(" + r + ",0,0," + r + "," + tx + "," + ty + ")" : null;
    }
    function applyGrid(transform, redraw = true) {
      const element = gridElement.value;
      if (element?.getContext) {
        // Kikapcsolt rács, textúra és kivágás nélkül: a vászonelemnek nincs háttértára, nem jelenik meg, és nem rajzol.
        if (!redraw && gridDrawn?.empty) return;
        if (!gridVisible.value && (plainBackground.value || !textureLayer("canvas"))) {
          if (element.width || element.height) element.width = element.height = 0;
          if (element.style) element.style.display = "none";
          gridDrawn = {empty: true};
          return;
        }
        if (gridDrawn?.empty && element.style) element.style.display = "";
        const {width, height} = size.value;
        const moved = !redraw && gridDrawn && gridDrawn.width === width && gridDrawn.height === height ? gridShift(transform) : null;
        if (moved) { steadyTransform(element, moved); return; }
        const w = width + 2 * gridPad, h = height + 2 * gridPad;
        if (element.style && (gridDrawn?.width !== width || gridDrawn?.height !== height))
          Object.assign(element.style, {left: -gridPad + "px", top: -gridPad + "px", right: "auto", bottom: "auto", width: w + "px", height: h + "px", transformOrigin: "0 0"});
        const shifted = {k: transform.k, x: transform.x + gridPad, y: transform.y + gridPad};
        drawGrid(element, shifted, w, h); cutGridHoles(element.getContext("2d"), shifted); drawTexture(element, shifted);
        gridDrawn = {k: transform.k, x: transform.x, y: transform.y, width, height};
        if (element.style) steadyTransform(element, "matrix(1,0,0,1,0,0)");
        return;
      }
      const style = gridElement.value?.style;
      if (!style) return;
      if (!gridVisible.value) { style.backgroundImage = "none"; return; }
      Object.assign(style, gridBackground(transform));
    }
    function commitView(transform) {
      clearTimeout(commitTimer);
      commitTimer = null;
      pendingView = null;
      if (transform && (transform.k !== view.value.k || transform.x !== view.value.x || transform.y !== view.value.y)) view.value = transform;
      placeWorld(view.value, true); nextTick(() => { cullNodes(view.value); pauseOffscreen(view.value); });
      // A rács a rögzítéskor csak akkor rajzolódik újra, ha a kirajzolt nagyítása eltér (skálázva életlen lenne).
      if (perfOptions.grid === "draw" && gridDrawn) applyGrid(view.value, gridDrawn.k !== view.value.k);
      // A rögzített nézet a következő képkockában érvényes (Vue): a rajzeszközök canvasa utána rajzol újra.
      nextTick(() => laser.invalidate());
    }

    function fit() {
      if (!zoom || !board.value) return;
      // A kompozíció (az összes objektum határoló doboza) közepe kerül a képernyő közepére, mint a megtekintőben.
      const box = contentBox.value;
      const [x, y] = center();
      const padding = 40;
      const scale = limit(Math.min(x * 2 / (box.maxX - box.minX + 2 * padding), y * 2 / (box.maxY - box.minY + 2 * padding), 1), 0.0005, 1);
      const middleX = (box.minX + box.maxX) / 2, middleY = (box.minY + box.maxY) / 2;
      d3.select(zoomHost()).call(zoom.transform, d3.zoomIdentity.translate(x - scale * (middleX + x), y - scale * (middleY + y)).scale(scale));
    }

    function centerOrigin() {
      if (!zoom) return;
      setView(d3.zoomIdentity);
    }

    function id() {
      // randomUUID is unavailable on plain HTTP at a LAN address.
      return Array.from(crypto.getRandomValues(new Uint8Array(16)), byte => byte.toString(16).padStart(2, "0")).join("");
    }

    function makeNode(position, type = "box") {
      return {id: id(), type, text: "", position: clampPoint(position), width: 176, height: 80,
        shape: "rounded", fill: 2, textColor: 1, fontSize: defaultFontSize, alignment: "center"};
    }

    // Az új sima doboz színe (kitöltés és szövegszín) az utoljára létrehozott dobozé – a mostani színével, ha azóta
    // átszínezték; újratöltés után a lap utolsó sima dobozáé. Más típus (fájl, grafikon, csomópont) a saját alapját kapja.
    let lastCreatedBox = null;
    function lastBoxColors() {
      const nodes = board.value?.nodes ?? [];
      const last = (lastCreatedBox && nodeMap.value.get(lastCreatedBox)) ?? nodes.findLast(node => node.type === "box" && !node.file && !node.preview && !node.link);
      return last && last.type === "box" ? {fill: last.fill ?? 2, textColor: last.textColor ?? 1} : {};
    }
    function addNode(position = worldAtCenter(), properties = {}, write = true) {
      if (readOnly) return null;
      if (!board.value || !online.value) return null;
      finishField();
      const plain = (properties.type ?? "box") === "box" && !properties.file && !properties.preview && !properties.link;
      const node = normalizePreview({...makeNode(position, properties.type), ...(plain ? lastBoxColors() : {}), ...properties});
      if (plain) lastCreatedBox = node.id;
      board.value.nodes.push(node);
      modified();
      if (write) openForWriting(node);
      return node;
    }

    // Új doboz: azonnal írható, rárétegzett, kitöltött mező nélkül – sima doboznál a szöveg a dobozon (startTextEdit,
    // renderBoxEditor), fájl-, előnézetes és grafikondoboznál a megjegyzés a doboz alatt, a helyén (renderComment),
    // csomópontnál a felirat a kör mellett, háttér nélküli mezőben (editOverlay).
    function openForWriting(node) {
      if (editsOnBox(node)) startTextEdit(node, {grow: node.type === "box" && !node.text});
      else openProperties("node", node.id, hasComment(node) || isJunction(node) ? "text" : false);
    }

    function selectedBox() {
      return selected.value?.kind === "node" ? nodeMap.value.get(selected.value.id) : null;
    }

    function transfer(action) {
      Promise.resolve().then(action).catch(error => { problem.value = error.message; });
    }

    // http(s) cím a vágólapon vagy behúzva: linkes doboz (docs/node-types.md, link képesség).
    function externalURL(text) {
      const value = text.trim();
      if (!/^https?:\/\/\S+$/i.test(value)) return null;
      try { const url = new URL(value); return url.hostname && !url.username && !url.password ? url.href : null; }
      catch { return null; }
    }

    function addLinkBox(href, position) {
      // YouTube-videó: 16:9-es doboz, a bélyegkép kitölti (youtube.js).
      const size = youtubeID(href) ? {width: 320, height: 180} : {width: 220, height: 90};
      addNode(position, {link: {kind: "url", target: href}, ...size});
    }

    async function pasteText(text, position) {
      if (!text || !online.value) return;
      const source = text.startsWith(location.origin + "/") ? new URL(text) : null;
      if (source && /^#object-[a-z0-9-]+$/.test(source.hash)) {
        // A doboz címe: `/open?path=<lap útvonala>#object-<doboz>` (canvas-files.js objectURL).
        const sourcePath = source.pathname === "/open"
          ? (source.searchParams.get("path") ?? "").split("/").map(encodeURIComponent).join("/") : source.pathname.slice(1);
        // A forráslap mappája (egy mappában több lap lehet): a szerver a lap mellé küldi.
        let sourceFolder = folder;
        let sheet = board.value;
        if (sourcePath !== path) {
          const response = await checked(await fetch("/api/worksheet/" + sourcePath));
          sourceFolder = response.headers.get("X-ThinkNodes-Folder") ?? sourcePath;
          sheet = decodeWorksheet(await response.json());
        }
        const item = sheet.nodes.find(n => n.id === source.hash.slice(8));
        if (item?.file) {
          const copied = {type: item.type, text: item.text, link: item.link, width: item.width, height: item.height,
            alignment: item.alignment};
          // Ugyanannak a projektnek másik lapjáról (vagy a közös könyvtárból): közös hivatkozás, nem új példány.
          // A fájl a tulajdonos lap mappájában marad; a forrás a projekten belüli lapútvonal ("" = a projekt gyökere).
          const sameProject = sourcePath.split("/")[0] === path.split("/")[0];
          if (sourcePath !== path && (sameProject || isCommonFile(item.file))) {
            const own = folder.split("/").slice(1).map(decodeURIComponent).join("/");
            const source = item.file.source ?? sourceFolder.split("/").slice(1).map(decodeURIComponent).join("/");
            // Ha a fájl éppen ennek a lapnak a mappájában van, a megszokott saját hivatkozás lesz belőle.
            addNode(position, {...copied, file: {...item.file, source: source === own ? undefined : source}});
            return;
          }
          if (sourcePath !== path) {
            const url =["image", "audio"].includes(rootType(item.type)) ? fileURL(sourcePath, item.file) : "/api/box-file/" + sourcePath + "?id=" + encodeURIComponent(item.id);
            const blob = await (await checked(await fetch(url))).blob();
            const imported = await importFile(new File([blob], fileName(item.file, isImage(item)), {type: blob.type}), path, csrf, {htmlAsWeb: false, source: ownSource});
            if (!imported) return;
            addNode(position, {...imported, ...copied, type: imported.type});
            return;
          }
          addNode(position, {...copied, file: {...item.file}});
          return;
        }
      }
      const href = externalURL(text);
      if (href) { addLinkBox(href, position); return; }
      checkText(text);
      const box = selectedBox();
      if (isBox(box) && held.value === box.id && !occupied(box.id)) updateItem(box, "text", checkText([box.text,text].filter(Boolean).join("\n")));
      // Táblázatból másolt tartomány (legalább 2×2, tabulátorral): táblázat doboz (docs/EXCEL.md 7. fejezet).
      else if (looksTabular(text)) addNode(position, tableBoxProperties(await createTableFromTSV(path, csrf, text)));
      else addNode(position, {text, width: 260, height: 140});
    }

    async function importFiles(files, position, belowButton = false) {
      if (!online.value) throw Error("A beillesztéshez aktív szerkesztői kapcsolat szükséges.");
      const failures = [];
      let bottom = position.y;
      for (const blob of files) {
        try {
          // Behúzott ThinkNodes-csomag (ZIP): importálás allapként, ha a felhasználó kéri; különben weboldal vagy melléklet.
          if (canManage && /\.zip$/i.test(blob.name ?? "") && await isPackageZip(blob) &&
              confirm("„" + blob.name + "” ThinkNodes-csomag. Importálod allapként?\n(Mégse: sima fájlként kerül a lapra.)")) {
            await importPackageFile(blob, {x: position.x, y: bottom});
            continue;
          }
          // A .csv önálló szöveges dokumentum: táblázat csak kifejezett kérésre készül belőle (docs/EXCEL.md 7. fejezet).
          const properties = await importFile(blob, path, csrf, {source: ownSource});
          if (!properties) continue;
          if (!online.value) throw Error(connectionLost);
          const y = bottom + (belowButton || bottom !== position.y ? properties.height / 2 : 0);
          addNode({x: position.x, y}, properties);
          bottom = y + properties.height / 2 + 46;
        } catch (error) { failures.push((blob.name || "Vágólap") + " · " + error.message); }
      }
      if (failures.length) throw Error(failures.join("\n"));
    }

    // Teljes mappa (ráejtve vagy a „Mappa feltöltése” gombbal; folder-upload.js): weboldalt tartalmazó mappánál a
    // felhasználó választ. Weboldalként a .web a lap mappájába kerül, és webdoboz lesz belőle a ráejtés helyén;
    // fájlokként a lap mappájában új almappa készül (dobozok nélkül), az üzenetsáv jelzi, hova került.
    async function importFolders(sources, position) {
      if (!online.value) throw Error("A feltöltéshez aktív szerkesztői kapcsolat szükséges.");
      if (uploading.value) return;
      uploading.value = true;
      const failures = [], placed = [];
      let next = {...position};
      try {
        for (const source of sources) {
          try {
            notice.value = "Mappa beolvasása: " + source.name;
            const folderData = source.isDirectory ? await readFolder(source) : source;
            const result = await uploadFolder(folderData, {folder, sheet: path, csrf,
              progress: (done, total, name) => { notice.value = "Feltöltés: " + folderData.name + " – " + done + " / " + total + (name ? " – " + name : ""); }});
            if (!result) continue;
            if (result.mode === "web") {
              if (!online.value) throw Error(connectionLost);
              addNode(next, {text: result.web.title, link: {kind: "web", target: result.web.reference}, webView: "live", width: 320, height: 200});
              next = {x: next.x, y: next.y + 246};
            } else {
              placed.push("„" + folderData.name + "” (" + result.uploaded + " fájl)");
              failures.push(...result.failed.map(line => folderData.name + "/" + line));
            }
          } catch (error) { failures.push(source.name + ": " + error.message); }
        }
      } finally {
        uploading.value = false;
        notice.value = "";
      }
      if (placed.length) {
        const message = "Feltöltve a lap mappájába (Fájlok, új almappa): " + placed.join(", ");
        notice.value = message;
        setTimeout(() => { if (notice.value === message) notice.value = ""; }, 8000);
      }
      if (failures.length) throw Error("Nem sikerült feltölteni: " + failures.slice(0, 12).join("; ") + (failures.length > 12 ? " … és még " + (failures.length - 12) : ""));
    }
    function uploadFolderFromPicker(event) {
      const bounds = event.currentTarget.getBoundingClientRect();
      const anchor = {clientX: bounds.left + bounds.width / 2, clientY: bounds.bottom + 12};
      transfer(async () => {
        const picked = await pickFolder();
        if (picked) await importFolders([picked], world(anchor));
      });
    }

    // Tallózó: a projekt bármely lapjának fájlja vagy .web oldala beilleszthető (feltöltés nélkül, közös hivatkozással).
    function insertFromBrowser() {
      transfer(async () => {
        const choice = await openFileBrowser(path, csrf);
        if (!choice || !online.value) return;
        // Saját mappa: belső azonosítóval a megszokott hivatkozás; azonosító nélküli kép/hang közösként, valódi névvel.
        const source = choice.source === ownSource && (choice.asset || !/\.(png|jpe?g|webp|gif|svg|mp3|wav|ogg|flac|m4a|aac)$/i.test(choice.name))
          ? undefined : choice.source;
        const position = worldAtCenter();
        if (choice.kind === "web") {
          const target = (choice.source ? choice.source + "/" : "") + choice.name;
          addNode(position, {text: choice.name.replace(/\.web$/, ""), link: {kind: "web", target}, webView: "live", width: 320, height: 200});
          return;
        }
        const sheet = choice.common ? "" : [choice.project, ...(choice.source ? choice.source.split("/").map(encodeURIComponent) : [])].join("/");
        addNode(position, await sharedFileBox(choice.name, sheet, source, choice.asset ?? choice.name));
      });
    }

    async function uploadAttachments(event) {
      const files = Array.from(event.target.files);
      event.target.value = "";
      if (!files.length || uploading.value) return;
      uploading.value = true;
      try {
        const position = uploadAnchor ? world(uploadAnchor) : worldAtCenter();
        await importFiles(files, position, !!uploadAnchor);
      } catch (error) {
        problem.value = error.message;
      } finally { uploading.value = false; }
    }

    const editingText = target => target?.isContentEditable || target?.closest?.("input, textarea, select");
    // Rögzített tartalmú konténer (Tartalom rögzítése) dobozát próbálja mozgatni vagy méretezni: üzenet 8 mp-ig.
    function lockedNotice() {
      const message = "A konténer tartalma rögzített: a benne lévő doboz nem mozgatható és nem méretezhető. A konténer Tartalom rögzítése gombjával oldható fel.";
      problem.value = message;
      setTimeout(() => { if (problem.value === message) problem.value = ""; }, 8000);
    }
    // Jogosulatlan feltöltés (csak olvasható szerkesztő): az üzenetsávban az ok, 8 mp-ig (ha közben más üzenet nem jött).
    function refuseUpload() {
      const message = "Nem tölthetsz fel fájlt erre a lapra. " + readOnlyReason;
      problem.value = message;
      setTimeout(() => { if (problem.value === message) problem.value = ""; }, 8000);
    }
    function onPaste(event) {
      if (readOnly) {
        if (event.clipboardData?.files?.length) refuseUpload();
        return;
      }
      if (editingText(event.target) || !online.value) return;
      const files = Array.from(event.clipboardData.files);
      const text = event.clipboardData.getData("text/plain") || event.clipboardData.getData("text/markdown");
      if (!files.length && !text) return;
      event.preventDefault();
      const position = pastePosition();
      transfer(() => files.length ? importFiles(files, position) : pasteText(text, position));
    }
    function copyBox(node) {
      if (!node) return;
      if (isImage(node) && navigator.clipboard?.write && window.ClipboardItem) {
        return navigator.clipboard.write([new ClipboardItem({"image/png": pngForClipboard(fileURL(path, node.file))})]);
      }
      return writeText(node.file ? objectURL(path,node.id) : node.text);
    }
    function onCopy(event) {
      const node = selectedBox();
      if (!node || editingText(event.target) || window.getSelection()?.toString()) return;
      event.preventDefault();
      event.clipboardData.setData("text/plain", node.file ? objectURL(path,node.id) : node.text);
      if (isImage(node)) transfer(() => copyBox(node));
    }

    // Új munkalap a lap mappájába (`Lapnev.thnode`), vagy új almappa (`kind: "folder"`, a főlapjával; eddig csak az
    // oldaltérképről lehetett).
    async function addSubworksheet(kind = "sheet", given = "") {
      menu.value = null;
      const heading = kind === "folder" ? "Új mappa" : "Új munkalap";
      // A név bármi lehet (szóközzel is): a lap címe lesz; a fájlnevet a szerver képzi belőle (Server.swift createNamed).
      // Böngészőben a névadó ablak (élő névellenőrzéssel); ahol nincs <dialog> (szerkesztő-tesztek), egyszerű kérdés.
      const name = given.trim() || (typeof HTMLDialogElement === "function"
        ? await askName({heading, label: "Név", kind, parent: folder, confirm: "Létrehozás"})
        : window.prompt(heading + " neve")?.trim());
      if (!name) return;
      try {
        await enqueue(commit);
        const result = await (await checked(await fetch("/api/create/" + folder, {
          method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({kind, name}),
        }))).json();
        location.assign(result.address);
      } catch (error) { problem.value = error.message; }
    }
    // A lap mappájának azon fájljai, amelyek a lapon még nincsenek dobozon, új dobozként a vászonra (Server.swift
    // `place-files`; eddig csak az oldaltérkép kártyamenüjéből). Az új dobozok a lap frissítésével érkeznek.
    async function placeFolderFiles() {
      menu.value = null;
      try {
        await enqueue(commit);
        const result = await (await checked(await fetch("/api/place-files/" + path, {method: "POST", headers: {"X-CSRF-Token": csrf}}))).json();
        const message = result.added ? result.added + " fájl került a vászonra." : "A mappa minden fájlja a vásznon van már.";
        notice.value = message;
        setTimeout(() => { if (notice.value === message) notice.value = ""; }, 4000);
      } catch (error) { problem.value = error.message; }
    }

    const editKey = ref("text");
    const inlineDraft = ref("");
    // A vásznon álló mezőbe (doboz szövege, vonal felirata) gépelt szöveg menet közben is a lapba kerül, a gépelés
    // közbeni mentés ütemében (`typingSave`, fél másodperc): a többiek így szerkesztés közben látják
    // (docs/szinkron-modositasok-plan.md, 7. fázis). A leütés maga nem nyúl a laphoz (nincs leütésenkénti újraszámolás
    // és szerverkérés a szöveg formázásához): a piszkozat az ütem végén kerül be, és azonnal mentődik. A gépelés
    // egyetlen visszavonási lépés, a mező elhagyásakor rögzítve (finishField).
    let inlineTyped = false;     // gépeltek-e a mezőbe a megnyitása óta
    let inlinePending = null;    // {id, key, value}: a lapba még be nem írt piszkozat
    let inlineTimer = null;
    function commitInline() {
      clearTimeout(inlineTimer);
      inlineTimer = null;
      const pending = inlinePending;
      inlinePending = null;
      if (!pending) return false;
      const target = pending.key === "label" ? edgeMap.value.get(pending.id) : nodeMap.value.get(pending.id);
      // A megjegyzés és a név üresen megszűnik (mint a mező elhagyásakor); a név szóközei összevonva.
      const value = pending.key === "name" ? pending.value.replace(/\s+/g, " ").trim().slice(0, nameLimit) || undefined
        : pending.key === "comment" ? (pending.value.trim() ? pending.value : undefined) : pending.value;
      if (!target || (pending.key !== "label" && held.value !== pending.id) || (target[pending.key] ?? "") === (value ?? "")) return false;
      editingField = true;
      updateItem(target, pending.key, value);
      return true;
    }
    // A megjegyzés és a doboznév helyben szerkesztője (renderComment, renderBoxNameEdit) is a gépelés ütemében írja a
    // piszkozatot a lapba (a többiek élő keretből látják); Escape-nél az eredeti érték áll vissza (cancelInline).
    let inlineOriginal = null;   // {id, key, value}: a mező értéke az első leütés előtt
    function cancelInline(id, key) {
      clearTimeout(inlineTimer);
      inlineTimer = inlinePending = null;
      const original = inlineOriginal;
      inlineOriginal = null;
      if (!original || original.id !== id || original.key !== key) return;
      const target = key === "label" ? edgeMap.value.get(id) : nodeMap.value.get(id);
      if (!target || (target[key] ?? "") === (original.value ?? "")) return;
      editingField = true;
      updateItem(target, key, original.value);
    }
    function draftInline(id, key, value) {
      if (!inlineTyped || inlineOriginal?.id !== id || inlineOriginal.key !== key) {
        inlineOriginal = {id, key, value: (key === "label" ? edgeMap.value.get(id) : nodeMap.value.get(id))?.[key]};
      }
      inlineTyped = true;
      inlinePending = {id, key, value};
      inlineTimer ??= setTimeout(() => {
        inlineTimer = null;
        // A beírt piszkozat rögtön megy (nem vár még egy gépelési ütemet a mentésre).
        if (commitInline() && dirty.value && !readOnly) { clearTimeout(saveTimer); typingTick(); }
      }, typingSave);
    }
    // Szerkesztés a vásznon nyitott tulajdonságpanel mellett is (gyors eszközök: név / megjegyzés gomb): az objektum
    // azonosítója, amíg a vásznon álló mezője szerkeszthető.
    const forcedInline = ref(null);
    async function editInline(kind, id) {
      menu.value = null;
      const item = kind === "edge" ? edgeMap.value.get(id) : nodeMap.value.get(id);
      if (!item) return;
      // Sima doboz: a helyben szerkesztett mező a doboz alatti megjegyzés (`comment`); a szövege a dobozon írható.
      editKey.value = kind === "edge" ? "label" : item.type === "box" ? "comment" : "text";
      inlineDraft.value = item[editKey.value] ?? "";
      inlineTyped = false;
      forcedInline.value = id;
      editingObject.value = id;
      await nextTick();
      const input = mount.querySelector?.(".inline-edit input, .inline-edit textarea");
      input?.focus?.();
      input?.select?.();
    }
    // Fájlnév szerkesztése helyben: a doboz fölötti felirat maga szerkeszthető (renderFileBox), nincs külön mező.
    const nameEdit = ref(null);
    async function editObject(kind, id, focus = true) {
      if (readOnly) return;
      if (objectPanelOpen.value) return openProperties(kind, id, focus);
      await openProperties(kind, id);
      if (selected.value?.id !== id) return;
      editKey.value = kind === "edge" ? "label" : "text";
      const item = kind === "edge" ? edgeMap.value.get(id) : nodeMap.value.get(id);
      inlineDraft.value = item?.[editKey.value] ?? "";
      inlineTyped = false;
      editingObject.value = id;
      await nextTick();
      const input = mount.querySelector?.(".inline-edit input, .inline-edit textarea");
      input?.focus?.();
      input?.select?.();
    }

    // A helyben szerkesztett mező (editOverlay), amely a megjelenésekor kapja a fókuszt: a HTML-réteg a `nextTick` után
    // rajzolódhat ki, és akkor a mező még nincs a lapon (új vonal után a fókusz a dobozon maradt, a Ctrl+Z-t a
    // gépelésvédő elnyelte, a vonal nem volt visszavonható, 2026-12-07).
    let focusOnMount = null;
    async function openProperties(kind, itemID, focusLabel = false, showCanvasInput = true) {
      if (readOnly) return;
      if (kind === "node" && !(await selectNode(itemID))) return;
      if (kind !== "node") selectNode(null, kind === "edge" ? itemID : null);
      selected.value = {kind, id: itemID};
      inspector.value = {kind, id: itemID};
      menu.value = null;
      // A tulajdonságpanel megszűnt (a mezők a gyors eszközökben vannak): a név a vásznon, helyben szerkeszthető.
      if (focusLabel && showCanvasInput && selected.value?.id === itemID) {
        editKey.value = kind === "edge" ? "label" : "text";
        const item = kind === "edge" ? edgeMap.value.get(itemID) : nodeMap.value.get(itemID);
        inlineDraft.value = item?.[editKey.value] ?? "";
        inlineTyped = false;
        editingObject.value = itemID;
        focusOnMount = itemID;
        await nextTick();
        const input = mount.querySelector?.(".inline-edit input, .inline-edit textarea");
        if (input) focusOnMount = null;
        input?.focus?.();
        input?.select?.();
      }
    }

    function joinAtJunction(id, connected) {
      if (connected.length !== 2) return;
      const [keep, shorter] = connected.sort((a,b) => wireGeometry(b).length - wireGeometry(a).length);
      const end = keep.source === id ? "source" : "target";
      const far = shorter.source === id ? "target" : "source";
      const destination = edgeEndpoint(shorter, far);
      const candidate = {...keep};
      setEndpoint(candidate, end, destination);
      if (candidate.source && candidate.target.node && (candidate.source === candidate.target.node ||
          board.value.edges.some(e => e.id !== keep.id && e.source === candidate.source && e.target.node === candidate.target.node))) return;
      setEndpoint(keep, end, destination);
      keep[end === "source" ? "startArrow" : "endArrow"] = far === "source" ? !!shorter.startArrow : shorter.endArrow !== false;
      board.value.edges = board.value.edges.filter(e => e.id !== shorter.id);
    }

    // Fájl- és .web-doboz törlése (közös elemek): alapból csak a doboz törlődik, a fájl a mappában marad
    // – választható a lomtárba tétel is (ha más lap is használja: a többi doboz törlésével
    // vagy üres dobozzá alakításával).
    function deleteObjects(ids, preserve, edges = new Set()) {
      const shared = [...ids].map(id => nodeMap.value.get(id)).filter(node => (node?.file && !isCommonFile(node.file)) || node?.link?.kind === "web");
      if (!shared.length) { removeObjects(ids, preserve, edges); return; }
      const key = node => node.link?.kind === "web" ? "web:" + node.link.target : JSON.stringify([node.file.source ?? null, node.file.asset]);
      for (const node of board.value.nodes) if (((node.file && !isCommonFile(node.file)) || node.link?.kind === "web")
        && shared.some(item => key(item) === key(node))) ids.add(node.id);
      if (batchBlocked(ids)) return;
      transfer(() => enqueue(async () => {
        await commit();
        const targets = [...new Map(shared.map(node => [key(node), node])).values()];
        const others = [];
        for (const node of targets) {
          const usage = await (await checked(await fetch("/api/usage/" + path + "?id=" + encodeURIComponent(node.id), {cache: "no-store"}))).json();
          for (const entry of usage) if (entry.sheet !== path) others.push({node, title: entry.title || entry.sheet, count: entry.nodes.length});
        }
        const names = targets.map(nodeName);
        const local = [...ids].filter(id => { const item = nodeMap.value.get(id); return item && targets.some(target => key(target) === key(item)); }).length;
        const webs = targets.filter(node => node.link?.kind === "web").length;
        const choice = await chooseRemoval(names, others, local, webs === targets.length ? "web" : webs ? "mixed" : "file");
        if (!choice) return;
        if (choice !== "keep") {
          const failed = [];
          for (const node of targets) {
            const result = await (await checked(await fetch("/api/release/" + path, {method: "POST",
              headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({id: node.id, mode: choice})}))).json();
            failed.push(...result.failed);
          }
          if (failed.length) problem.value = "Ezeken a lapokon nem sikerült módosítani (valaki szerkeszti a dobozt): " + failed.join(", ");
        }
        const before = copy(board.value);
        removeObjects(ids, preserve, edges, false);
        const after = copy(board.value);
        try { await commit(); recordChanges(); }
        catch (error) {
          adoptBoard(rebaseWorksheet(after, copy(board.value), before));
          if (!worksheetChanges(baseline, copy(board.value)).length) savedGeneration.value = generation.value;
          throw error;
        }
      }));
    }

    function removeObjects(ids, preserve, selectedEdges = new Set(), record = true) {
      const boxes = new Set([...ids].filter(id => !isJunction(nodeMap.value.get(id))));
      board.value.edges = board.value.edges.filter(edge => {
        if (preserve && (ids.has(edge.source) || ids.has(edge.target.node))) return true;
        if (selectedEdges.has(edge.id)) return false;
        return preserve || !(boxes.has(edge.source) || boxes.has(edge.target.node));
      });
      if (!preserve) {
        for (const id of ids) {
          if (!boxes.has(id)) joinAtJunction(id, board.value.edges.filter(e => e.source === id || e.target.node === id));
        }
      }
      for (const edge of board.value.edges) {
        if (!ids.has(edge.source) && !ids.has(edge.target.node)) continue;
        const {from, to} = wireGeometry(edge);
        if (ids.has(edge.source)) setEndpoint(edge, "source", {point: clampPoint(from)});
        if (ids.has(edge.target.node)) setEndpoint(edge, "target", {point: clampPoint(to)});
      }
      for (const node of board.value.nodes) {
        while (node.parent && ids.has(node.parent)) node.parent = nodeMap.value.get(node.parent)?.parent;
      }
      board.value.nodes = board.value.nodes.filter(node => !ids.has(node.id));
      pruneJunctions();
      if (record) modified(); else markDirty();
      clearSelection();
    }

    async function deleteNode(node, preserve = false, includeChildren = false) {
      if (!(await selectNode(node.id)) || groupBlocked(node)) return;
      const ids = new Set(includeChildren && containerIDs.value.has(node.id) ? moveGroup(node).map(n => n.id) : [node.id]);
      deleteObjects(ids, preserve);
    }

    function removeEdge(edge) {
      board.value.edges = board.value.edges.filter(item => item.id !== edge.id);
      pruneJunctions();
      clearSelection();
      modified();
    }

    // Leválasztáskor a vonalvég a kötési ponttól egy kicsit eltávolodik, hogy ne maradjon rajta a csomópont szélén.
    function detach(edge, end) {
      const attachedNode = edgeEndpoint(edge, end).node;
      if (!attachedNode) return;
      const {from, to} = wireGeometry(edge);
      const at = end === "source" ? from : to;
      const center = nodeMap.value.get(attachedNode);
      let dx = center ? at.x - center.position.x : 0, dy = center ? at.y - center.position.y : 0;
      const length = Math.hypot(dx, dy);
      if (length < 1) { dx = 0; dy = 1; } else { dx /= length; dy /= length; }
      const away = {x: at.x + dx * 32, y: at.y + dy * 32};
      setEndpoint(edge, end, {point: gridPoint(away)});
      pruneJunctions();
      modified();
    }

    function inspectNothing() {
      editingObject.value = null;
      finishField();
      inspector.value = null;
      menu.value = null;
    }

    function moveGroup(node) {
      return [node, ...board.value.nodes.filter(n => ancestors(n, nodeMap.value).some(p => p.id === node.id))]
        .map(n => ({id: n.id, x: n.position.x, y: n.position.y}));
    }

    // Húzás közben: kis csoport a modellben mozog (mint eddig); nagyobb (konténer a tartalmával) közös eltolással.
    function moveGroupLive(operation, dx, dy) {
      const group = operation.group;
      // "dom" rajzoló: minden húzott doboz (egy doboz is, a csoport gyökere is) a saját elemén kap eltolást, amelyet a
      // grafikus kártya mozgat (steadyTransform: nincs újrafestés és újrarétegezés); a modellbe a mozdulat végén kerül
      // (commitLift). A vonalak és a ledobás a `drawnNode` eltolt helyével számolnak (liftTick).
      if (perfOptions.lift) {
        for (const {x, y} of group) {
          dx = limit(dx, -100000-x, 100000-x);
          dy = limit(dy, -100000-y, 100000-y);
        }
        if (liftShift.group !== group) {
          if (liftShift.members) commitLift(false);
          const members = new Set(group.map(member => member.id));
          // A csoporton belüli vonalak (mindkét végük dobozhoz kötött, a csoportban): az elemük eltolással mozog.
          const interior = new Set(sceneEdges.value.filter(edge => members.has(edge.source) && members.has(edge.target?.node)).map(edge => edge.id));
          liftShift = {operation, group, members, interior, wires: new Map(), elements: new Map(), base: new Map(group.map(member => [member.id, member]))};
          for (const member of group) {
            nodeElements(member.id).forEach((element, index) => { steadyLift(element); liftShift.elements.set(index ? "live/" + index + "/" + member.id : member.id, element); });
          }
        }
        liftShift.dx = dx; liftShift.dy = dy;
        const shift = "translate(" + dx + "px, " + dy + "px)";
        for (const element of liftShift.elements.values()) steadyTransform(element, shift);
        // A vonal eleme a mozgó vonalak rétegébe kerülve újra létrejöhet: ilyenkor újra megkeressük.
        for (const id of liftShift.interior) {
          let wire = liftShift.wires.get(id);
          if (!wire?.isConnected) {
            wire = canvas.value?.querySelector?.('g.wire[data-edge="' + CSS.escape(id) + '"]');
            if (!wire) continue;
            liftShift.wires.set(id, wire);
          }
          steadyTransform(wire, shift);
        }
        liftTick.value++;
        kickLiveRoute();
        return;
      }
      translateGroup(group, dx, dy);
    }
    // A közös eltolás vége: `apply` – a tartalom a modellben is a helyére kerül; egyébként (megszakítás) visszaáll.
    function commitLift(apply) {
      const shift = liftShift;
      if (!shift.members) return;
      liftShift = {};
      if (apply) translateGroup(shift.group, shift.dx, shift.dy);
      // A dobozok a modellben a helyükre kerültek (a Vue ugyanebben a képkockában írja át a helyüket); az eltolás lekerül.
      for (const element of shift.elements.values()) steadyRelease(element);
      for (const wire of shift.wires?.values() ?? []) steadyRelease(wire);
      liftTick.value++;
    }
    watch(gesture, value => { if (!value && liftShift.members) commitLift(false); });

    function translateGroup(group, dx, dy) {
      for (const {x, y} of group) {
        dx = limit(dx, -100000-x, 100000-x);
        dy = limit(dy, -100000-y, 100000-y);
      }
      for (const {id, x, y} of group) nodeMap.value.get(id).position = {x: x+dx, y: y+dy};
    }

    function fitsInside(child, container) {
      return container.width >= child.width && container.height >= child.height &&
        (container.width > child.width || container.height > child.height) &&
        overlapFraction(child, container) > 0.5;
    }

    // A befogadó konténer (a legkisebb, amelybe a doboz belefér). Előbb az olcsó vizsgálatok nyers adatokon (azonosító,
    // kizárás, méret: a befogadó legalább akkora), csak utána a hely és az átfedés: csoport húzásakor dobozonként a lap
    // minden dobozát végigpróbálta reaktív olvasásokkal (120 × 150 képkockánként, 2026-12-07).
    function dropReceiver(node, excluded) {
      if (node.elevated === true) return;
      const dragged = drawnNode(node.id), skip = excluded && toRaw(excluded), junction = isJunction(node);
      const width = dragged.width, height = dragged.height;
      const list = rawReceivers.value;
      for (let i = 0; i < list.length; i++) {
        const raw = list[i];
        if (raw.id === node.id || skip?.has(raw.id) || raw.width < width || raw.height < height
          || (raw.width === width && raw.height === height)) continue;
        if (junction && !containerIDs.value.has(raw.id)) continue;
        if (fitsInside(dragged, drawnNode(raw.id)) && !occupied(raw.id) && !ancestors(raw, nodeMap.value).some(parent => parent.id === node.id)) return containerReceivers.value[i];
      }
    }

    function dropParent(node, excluded) {
      const target = dropReceiver(node, excluded);
      if (target) target.container = true;
      // Csak valódi változásnál: a szülő nélküli dobozra írt `parent: undefined` a Vue-nak új mező, és a dobozok sorrendjét,
      // a vonalrétegeket és a teljes jelenetet újraszámoltatta minden elengedéskor (p1000: ~4 ms, 2026-12-07).
      if (node.parent !== target?.id) node.parent = target?.id;
    }

    function capturableChildren(container, excluded) {
      if (!containerIDs.value.has(container.id)) return [];
      const drawn = drawnNode(container.id);
      const parents = new Set(ancestors(container, nodeMap.value).map(parent => parent.id));
      const candidates = new Map();
      // A csomópontot is befogja (döntés: 2026-12-06), mint a dobozt: utána a konténerrel együtt mozog.
      // Előbb az olcsó vizsgálatok (a konténer saját tartalma kiesik), csak utána az átfedés sokszögekkel: a 150 dobozos
      // konténer húzásakor képkockánként minden gyerekére lefutott, hogy aztán kiessen (2026-12-07).
      for (const child of board.value.nodes) {
        if (child.id === container.id || child.elevated === true || excluded?.has(child.id) || parents.has(child.id)) continue;
        const lineage = ancestors(child, nodeMap.value);
        if (lineage.some(parent => parent.id === container.id || parent.locked)) continue;
        if (!occupied(child.id) && fitsInside(drawnNode(child.id), drawn)) candidates.set(child.id, {child, lineage});
      }
      // A captured container brings its descendants with it.
      return [...candidates.values()].filter(({lineage}) => !lineage.some(parent => candidates.has(parent.id)))
        .map(({child}) => child);
    }

    function dropBox(node, excluded) {
      dropParent(node, excluded);
      for (const child of capturableChildren(node, excluded)) child.parent = node.id;
    }

    let lastDropTargets = new Set();
    const containerDropTargets = computed(() => {
      const drag = gesture.value;
      const targets = new Set();
      if (!drag?.moved || drag.waiting || drag.locked) return lastDropTargets.size ? (lastDropTargets = targets) : lastDropTargets;
      function mark(node, excluded, capture = true) {
        // Csomópont: a konténer akkor cél, ha a csomópont nem egy (belső) dobozban oldódna fel.
        const target = node && !(isJunction(node) && junctionDropTarget(node, excluded)) && dropReceiver(node, excluded);
        if (target && target.id !== node.parent) targets.add(target.id);
        if (capture && node && capturableChildren(node, excluded).length) targets.add(node.id);
      }
      if (drag.type === "move" && !drag.group.some(member => occupied(member.id))) {
        mark(nodeMap.value.get(drag.nodeID));
      } else if (drag.type === "clone") {
        mark(insertion.value?.nodes[0], undefined, false);
      } else if (drag.type === "batch" && batch.value &&
          [...drag.members].every(id => {
            const node = nodeMap.value.get(id);
            return node && !occupied(id) && !ancestors(node, nodeMap.value)
              .some(parent => parent.locked && !drag.members.has(parent.id));
          })) {
        for (const id of batch.value.nodes) {
          const node = nodeMap.value.get(id);
          if (node && !drag.members.has(node.parent)) mark(node, drag.members);
        }
      }
      // Ha a célpontok nem változtak, ugyanaz a halmaz megy vissza: húzás közben képkockánként újraszámolódik, de a rá
      // épülő jelzők (syncUi: minden doboz és vonal bejárása) csak tényleges változáskor futnak újra.
      if (targets.size === lastDropTargets.size && [...targets].every(id => lastDropTargets.has(id))) return lastDropTargets;
      lastDropTargets = targets;
      return targets;
    });

    // A dobozra ejtett csomópont feloldódik a dobozban (a vonalai a dobozhoz kötődnek). Konténerre ejtve nem: ott a
    // konténer tartalma lesz (dropParent), és a konténeren belül szabadon mozgatható. Konténeren belüli dobozra ejtve
    // abban a dobozban oldódik fel (a legfelső doboz számít).
    function junctionDropTarget(node, excluded) {
      if (!isJunction(node)) return;
      const point = drawnNode(node.id).position;
      const box = orderedNodes.value.findLast(box => !isJunction(box) && !excluded?.has(box.id) &&
        shapeDistance(drawnNode(box.id), point) <= 1);
      return box && containerIDs.value.has(box.id) ? undefined : box;
    }

    const junctionTarget = computed(() => {
      const drag = gesture.value;
      if (!drag?.moved || drag.waiting || drag.locked) return;
      if (drag.type === "split") return junctionDropTarget(insertion.value?.nodes[0])?.id;
      if (drag.type === "move" && !occupied(drag.nodeID)) return junctionDropTarget(nodeMap.value.get(drag.nodeID))?.id;
    });

    function junctionAttachments(boxes, edges) {
      const changes = new Map();
      const routes = new Set();
      for (const edge of edges) {
        const source = boxes.get(edge.source), target = boxes.get(edge.target.node);
        const from = source ?? edge.source, to = target ?? edge.target.node;
        if (from && to) {
          const route = from + "/" + to;
          if (from === to || routes.has(route)) return null;
          routes.add(route);
        }
        if (!source && !target) continue;
        const attached = {...edge};
        if (source) setEndpoint(attached, "source", {node: source});
        if (target) setEndpoint(attached, "target", {node: target});
        changes.set(edge.id, attached);
      }
      return changes;
    }

    function dissolveJunctions(boxes, attachments) {
      board.value.edges = board.value.edges.map(edge => attachments.get(edge.id) ?? edge);
      board.value.nodes = board.value.nodes.filter(node => !boxes.has(node.id));
    }

    const junctionConflict = "A csomópont nem oldható fel ezen a dobozon, mert önmagába vezető vagy ismétlődő vonal keletkezne.";

    function pruneJunctions() {
      const counts = new Map();
      for (const edge of board.value.edges) {
        for (const id of new Set([edge.source, edge.target.node])) {
          if (id) counts.set(id, (counts.get(id) ?? 0) + 1);
        }
      }
      const removed = new Map(board.value.nodes.filter(n => isJunction(n) && (counts.get(n.id) ?? 0) < 2)
        .map(n => [n.id, n.position]));
      if (!removed.size) return;
      for (const edge of board.value.edges) {
        for (const end of ["source", "target"]) {
          const point = removed.get(edgeEndpoint(edge, end).node);
          if (point) setEndpoint(edge, end, {point: {...point}});
        }
      }
      board.value.nodes = board.value.nodes.filter(n => !removed.has(n.id));
      if (selected.value?.kind === "node" && !nodeMap.value.has(selected.value.id)) selected.value = null;
      if (inspector.value?.kind === "node" && !nodeMap.value.has(inspector.value.id)) inspectNothing();
    }

    // Vonalvég kötése: Ctrl-lal (a húzás végéig nyomva) a dobozon belül (arányos hely, élő weboldalon az oldal eleme),
    // nélküle a doboz széle. Húzás közben a Ctrl váltása azonnal újraszámolja a véget (`modifiers`).
    const insideBinding = () => ctrl.value;
    function snap(point, exclude, releaseFrom, inside) {
      const padding = 8 / zoomScale.value, band = 18 / zoomScale.value;
      const node = orderedNodes.value.findLast(node => {
        if (node.id === exclude || (inside && !ancestors(node, nodeMap.value).some(parent => parent.id === exclude))) return false;
        // A formák a dobozukon belül állnak (geometry.js polygonVertices): a dobozon (+ ráhagyás) kívüli pont biztosan nem
        // találat, így a legtöbb doboz egy összevetéssel kiesik. Nyers olvasás: p1000-en mozdulatonként ~1200 doboz.
        const drawn = toRaw(drawnNode(node.id)), pad = node.id === releaseFrom ? 0 : padding;
        if (Math.abs(point.x - drawn.position.x) > drawn.width / 2 + pad || Math.abs(point.y - drawn.position.y) > drawn.height / 2 + pad) return false;
        if (shapeDistance(drawn, point, pad) > 1) return false;
        // Konténer, amiben van doboz: csak a széle körüli sávban cél. A belsejében a nyíl a benne lévő dobozokra ugrik
        // (vagy szabadon áll), így a belső dobozból kifelé és a kívülről befelé húzott nyíl sem ragad a konténerre.
        // Kötés a dobozon belül (Ctrl-lal: szabad hely vagy az élő oldal eleme): a konténer belseje is cél; Ctrl nélkül a
        // belsejében a nyíl szabadon áll.
        if (!containerIDs.value.has(node.id) || node.id === releaseFrom || insideBinding()) return true;
        return shapeDistance(drawn, point, -Math.min(band, drawn.width / 4, drawn.height / 4)) > 1;
      });
      if (node) return {node: node.id};
    }

    // Rácsra illesztés: a doboz bal felső sarka kerül rácspontra (csomópontnál a közepe). `center`: a doboz kívánt közepe.
    function cornerOffset(node) {
      if (!node || isJunction(node)) return {x: 0, y: 0};
      const drawn = drawnNode(node.id);
      return {x: -drawn.width / 2, y: -drawn.height / 2};
    }
    const nodeCorner = node => shifted(node.position, cornerOffset(node));
    function snapNodePosition(node, center) {
      if (!snapToGrid.value) return clampPoint(center);
      const offset = cornerOffset(node), corner = gridPoint(shifted(center, offset));
      return clampPoint({x: corner.x - offset.x, y: corner.y - offset.y});
    }
    function gridPoint(point) {
      if (!snapToGrid.value) return clampPoint(point);
      const spacing = gridSpacing.value;
      const minIndex = Math.ceil(-100000 / spacing), maxIndex = Math.floor(100000 / spacing);
      const snapAxis = value => limit(Math.round(value / spacing), minIndex, maxIndex) * spacing;
      return {x: snapAxis(point.x), y: snapAxis(point.y)};
    }

    function cablePreview(source, point) {
      // Új vonal: a felirata alapból a vonalban áll (Felirat a vonalban).
      const edge = {target: {point}, type: "straight", appearance: "plain", endArrow: true, labelInLine: true};
      setEndpoint(edge, "source", source);
      return edge;
    }

    function nearbyEnd(point, edge) {
      // Nyers vonalakon (edgeEndpoint pontja: `sourcePoint`, `target.point`): p1000-en mozdulatonként ~1400 vonal; a
      // találat a reaktív vonalat adja (a csomópont-kötés azon módosít).
      let best, distance = 10 / view.value.k;
      for (const candidate of toRaw(board.value.edges)) {
        if (candidate.id === edge.id) continue;
        for (const end of ["source", "target"]) {
          const free = end === "source" ? candidate.sourcePoint : candidate.target?.point;
          if (!free) continue;
          const delta = Math.hypot(free.x - point.x, free.y - point.y);
          if (delta <= distance) {
            best = {edge: candidate, end, point: {...free}};
            distance = delta;
          }
        }
      }
      return best && {...best, edge: edgeMap.value.get(best.edge.id) ?? best.edge};
    }

    function cloneBox(source) {
      const originals = moveGroup(source).map(member => nodeMap.value.get(member.id));
      const ids = new Map(originals.map(n => [n.id,id()]));
      // A klón sima másolat (példányé is: önálló doboz); Shift-tel elengedve példány lesz (commitInsertion).
      const nodes = originals.map(n => {
        const clone = {...copy(n), id: ids.get(n.id), parent: ids.get(n.parent) ?? n.parent};
        delete clone.instance; delete clone.no;
        return clone;
      });
      const edges = board.value.edges.filter(e => ids.has(e.source) || ids.has(e.target.node)).map(e => {
        const clone = {...copy(e), id: id()};
        if (ids.has(e.source)) clone.source = ids.get(e.source);
        if (ids.has(e.target.node)) clone.target.node = ids.get(e.target.node);
        return clone;
      });
      return {nodes, edges, sources: new Map(originals.map(n => [ids.get(n.id), n.id]))};
    }

    function stageInsertion(draft) {
      const points = draft.nodes.map(n => n.position);
      if (!draft.original) {
        for (const edge of draft.edges) {
          if (edge.sourcePoint) points.push(edge.sourcePoint);
          if (edge.target.point) points.push(edge.target.point);
        }
      }
      insertion.value = {...draft, points: points.map(point => ({point, x:point.x, y:point.y}))};
    }

    function moveInsertion(operation, point) {
      const draft = insertion.value;
      let dx = point.x-operation.initial.x, dy = point.y-operation.initial.y;
      for (const origin of draft.points) {
        dx = limit(dx,-100000-origin.x,100000-origin.x);
        dy = limit(dy,-100000-origin.y,100000-origin.y);
      }
      for (const origin of draft.points) {
        origin.point.x = origin.x+dx;
        origin.point.y = origin.y+dy;
      }
    }

    function commitInsertion() {
      const draft = insertion.value;
      const root = draft.nodes[0];
      let edges = insertionEdges.value, nodes = draft.nodes;
      const target = junctionDropTarget(root);
      const attachments = target && junctionAttachments(new Map([[root.id, target.id]]), sceneEdges.value);
      insertion.value = null;
      if (!online.value || draft.original && JSON.stringify(edgeMap.value.get(draft.original.id)) !== JSON.stringify(draft.original)) return;
      if (target && !attachments) { problem.value = junctionConflict; return; }
      if (attachments) {
        nodes = nodes.filter(node => node.id !== root.id);
        edges = edges.map(edge => attachments.get(edge.id) ?? edge);
      }
      if (board.value.nodes.length + nodes.length > 2000 ||
          board.value.edges.length + edges.length - (draft.original ? 1 : 0) > 4000) {
        problem.value = "A művelettel a munkalap túllépné a dobozok vagy vonalak számának korlátját.";
        return;
      }
      const ids = new Set([...nodeMap.value.keys(), ...nodes.map(n => n.id)]);
      if (edges.some(e => e.source && !ids.has(e.source) || e.target.node && !ids.has(e.target.node))) return;
      // Shift + Alt + húzás: a másolat az eredeti példánya (amelyik doboz lehet példány; a többi sima másolat).
      const joined = new Set();
      if (draft.sources && shift.value) for (const node of nodes) {
        const source = nodeMap.value.get(draft.sources.get(node.id));
        if (!canInstance(source) || nodes.some(other => other.parent === node.id)) continue;
        joinInstance(node, source); board.value.nodes.push(node); joined.add(node.id);
      }
      board.value.nodes.push(...nodes.filter(node => !joined.has(node.id)));
      if (draft.original) board.value.edges.splice(board.value.edges.findIndex(e => e.id === draft.original.id),1,...edges);
      else board.value.edges.push(...edges);
      if (!attachments) dropParent(root);
      modified();
      // Új csomópont (vonalból húzva) felirata és másolt doboz szövege / megjegyzése rögtön írható (openForWriting).
      if (!attachments) openForWriting(root);
    }

    // A fókusz a doboz csoportjáé (billentyűk), akkor is, ha a lenyomás a HTML-rétegén történt.
    const focusNode = (event, node) => (event.currentTarget?.matches?.("[data-node]") ? event.currentTarget
      : canvas.value?.querySelector?.('g[data-node="' + CSS.escape(node.id) + '"]'))?.focus({preventScroll: true});
    function pressNode(event, node) {
      // Görgetősáv fölött a doboz nem fogható meg, bárhonnan érkezik is az esemény (Safariban a sávra kattintás
      // célpontja nem mindig a görgethető elem); a preventDefault ott a görgetősáv húzását is letiltaná.
      if (isTextFile(node) && onScrollbar(event, node, fileNote(node.id))) return;
      finishField();
      if (readOnly) {
        // Olvasóként: kijelölés (és dupla kattintás), mozgatás nélkül – a zárolt dobozéval azonos, mozdulatlan mozdulat.
        if (event.button !== 0 || event.altKey || event.ctrlKey || event.shiftKey) return;
        event.preventDefault();
        event.stopPropagation();
        menu.value = null;
        focusNode(event, node);
        gesture.value = {group: [], locked: true, type: "move", pointer: event.pointerId, nodeID: node.id,
          position: {...node.position}, initial: world(event), screen: [event.clientX, event.clientY], moved: false};
        capturePointer(event.currentTarget, event.pointerId);
        selected.value = {kind: "node", id: node.id};
        return;
      }
      if (event.altKey && !event.ctrlKey && event.button === 0 && !isJunction(node)) {
        if (!online.value || reconnect.value) return;
        beginDrag(event,"clone",{nodeID: node.id});
        return;
      }
      // Nyugalmi képet mutató doboz görgetősávja: a kép helyén csak a kijelölés után jön létre az élő tartalom, ezért a
      // sáv húzását itt kezeljük, ugyanabban a mozdulatban (restBarDrag).
      const restAxis = !event.ctrlKey && !event.shiftKey && event.button === 0 && restShown.has(node.id) ? restBarAxis(event, node) : null;
      if (restAxis) { restBarDrag(event, node, restAxis); return; }
      const controlClick = event.ctrlKey && !event.altKey && (event.button === 0 || event.button === 2);
      if ((event.button !== 0 && !controlClick) || reconnect.value) return;
      event.preventDefault();
      event.stopPropagation();
      menu.value = null;
      focusNode(event, node);
      const initial = world(event);
      const cabling = controlClick;
      const locked = ancestors(node, nodeMap.value).some(parent => parent.locked);
      gesture.value = {group: cabling || locked ? [] : moveGroup(node), locked, fixed: locked && !cabling, type: cabling ? "cable" : "move", pointer: event.pointerId, nodeID: node.id,
        position: {...node.position}, initial, screen: [event.clientX, event.clientY], moved: false};
      if (cabling) {
        gesture.value.source = {node: node.id};
        preview.value = {edge: cablePreview(gesture.value.source, initial)};
      }
      capturePointer((cabling ? canvas.value : event.currentTarget), event.pointerId);
      if (!cabling && !occupied(node.id)) claimGesture(node);
      else if (!cabling) gesture.value.locked = true;
    }

    // Nyugalmi kép görgetősávja (2026-12-07): a doboz jobb, illetve alsó belső 16 px-es sávja, a fájldoboz 10 px-es
    // margóján belül (app.css .node-file), mint az élő tartalomnál (onScrollbar). A kép nem mondja meg, van-e mit
    // görgetni: ezt a kijelölés után létrejövő élő tartalom dönti el.
    const restInset = 10, restBand = 16;
    function restBarAxis(event, node) {
      if (!isTextFile(node) && !isGridType(node.type)) return null;
      const point = world(event), x = point.x - node.position.x, y = point.y - node.position.y;
      const right = node.width / 2 - restInset, bottom = node.height / 2 - restInset;
      if (x >= right - restBand && x <= right && Math.abs(y) <= bottom) return "y";
      if (y >= bottom - restBand && y <= bottom && Math.abs(x) <= right) return "x";
      return null;
    }
    // A doboz kijelölődik (selectOnBar); amint az élő tartalom megvan, a mutató helye a sávon adja a görgetés helyét
    // (a sín hossza a doboz belső mérete). Ha nincs mit görgetni, a lenyomás csak kijelölt.
    function restBarDrag(event, node, axis) {
      event.preventDefault();
      event.stopPropagation();
      menu.value = null;
      const vertical = axis === "y", pointer = event.pointerId;
      selectOnBar(node, null);
      const scroller = () => {
        const groups = nodeRoots(node.id);
        if (!groups.length || groups.some(group => group.querySelector(".node-rest"))) return null;
        let best = null, room = 0;
        for (const el of groups.flatMap(group => [...group.querySelectorAll("*")])) {
          const extra = vertical ? el.scrollHeight - el.clientHeight : el.scrollWidth - el.clientWidth;
          if (extra > room + 4) { best = el; room = extra; }
        }
        return best;
      };
      const place = e => {
        const current = nodeMap.value.get(node.id) ?? node, el = scroller();
        if (!el) return;
        const point = world(e);
        const start = vertical ? current.position.y - current.height / 2 + restInset : current.position.x - current.width / 2 + restInset;
        const length = (vertical ? current.height : current.width) - 2 * restInset;
        const fraction = Math.min(1, Math.max(0, ((vertical ? point.y : point.x) - start) / Math.max(1, length)));
        if (vertical) el.scrollTop = fraction * (el.scrollHeight - el.clientHeight);
        else el.scrollLeft = fraction * (el.scrollWidth - el.clientWidth);
      };
      const move = e => { if (e.pointerId !== pointer) return; e.preventDefault(); place(e); };
      const end = e => {
        if (e.pointerId !== pointer) return;
        removeEventListener("pointermove", move, true);
        removeEventListener("pointerup", end, true);
        removeEventListener("pointercancel", end, true);
      };
      addEventListener("pointermove", move, true);
      addEventListener("pointerup", end, true);
      addEventListener("pointercancel", end, true);
      // A lenyomás helye is számít: a kijelölés után (élő tartalom) egyszer odagörget.
      const at = {clientX: event.clientX, clientY: event.clientY, pointerId: pointer};
      requestAnimationFrame(() => requestAnimationFrame(() => place(at)));
    }

    // A doboz megfogásakor a foglalás a szervertől jön (selectNode: egy hálózati körút, előtte a függő mentés). Amíg a
    // válasz úton van, a mozdulat „várakozik” – de a doboz ettől még azonnal mozdul és kijelöltnek látszik (optimista
    // indulás): az új rajzolón a húzás a mozdulat végéig csak látvány (liftShift), a modellbe és a többiekhez csak a
    // foglalás után kerül. Ha a szerver megtagadja (más közben megfogta), a doboz visszaugrik. Enélkül a húzás indulása
    // és a kijelölés megjelenése a hálózati késés teljes idejét kivárta (helyben 60–80 ms, távoli szerveren a többszöröse).
    const pendingClaim = ref(null);
    function claimGesture(node) {
      const operation = gesture.value;
      operation.waiting = true;
      operation.optimistic = !!perfOptions.lift && perfOptions.optimistic !== false && operation.type === "move";
      if (perfOptions.optimistic !== false) pendingClaim.value = node.id;
      if (inspector.value?.kind === "node" && inspector.value.id !== node.id) inspectNothing();
      selectNode(node.id).then(granted => {
        if (pendingClaim.value === node.id) pendingClaim.value = null;
        if (gesture.value !== operation) return;
        operation.waiting = false;
        operation.locked ||= !granted || groupBlocked(node);
        // Megtagadott foglalás: az optimistán elindított húzás látványa visszaáll.
        if (operation.locked && operation.optimistic && liftShift.operation === operation) commitLift(false);
        if (operation.type === "resize" && granted) {
          const current = nodeMap.value.get(node.id);
          operation.original = copy(current);
          operation.width = drawnNode(node.id).width;
          operation.height = drawnNode(node.id).height;
        }
        if (operation.type === "move" && granted) {
          const current = nodeMap.value.get(node.id), group = moveGroup(current), before = operation.group;
          // Ha a foglalás alatt semmi nem változott, a már mozgó csoport marad (a csere a dobozok rétegét újra létrehozná).
          const same = operation.optimistic && group.length === before.length && group.every((member, index) =>
            member.id === before[index].id && member.x === before[index].x && member.y === before[index].y);
          if (!same) { operation.group = group; operation.position = {...current.position}; }
        }
        if (operation.done) finishPointer(operation.done.event, operation.done.cancel);
        else if (operation.latest) updatePointer(operation.latest);
      });
    }

    function pressEndpoint(event, edge, end, fromShaft = false) {
      if (readOnly) return;
      finishField();
      if ((event.button !== 0 && !(event.ctrlKey && event.button === 2)) || reconnect.value || !online.value) return;
      // Más fogja a vonalat (kijelölte, többes kijelölésében vagy húzott csoportjában van): a vége nem mozdítható.
      if (!batch.value?.edges.has(edge.id) && edgeTaken(edge.id)) { event.preventDefault(); event.stopPropagation(); return; }
      const original = edgeEndpoint(edge, end);
      const geometry = wireGeometry(edge);
      const initial = world(event);
      const position = fromShaft ? initial : end === "source" ? geometry.from : geometry.to;
      event.preventDefault();
      event.stopPropagation();
      menu.value = null;
      // Ctrl + bal egér egy szabad (sem dobozhoz, sem csomóponthoz nem kötött) vonalvégen: új vonal indul onnan, és a vég
      // az elengedéskor csomóponttá válik – a két vonal ebben találkozik (finishPointer, "cable"). Kötött végnél a Ctrl-os
      // húzás marad a leválasztás. Csak kattintásra (húzás nélkül) nem változik semmi.
      if (event.ctrlKey && !event.altKey && event.button === 0 && !fromShaft && !original.node) {
        const source = {point: {...position}};
        gesture.value = {type: "cable", source, branch: {edgeID: edge.id, end, point: {...position}},
          pointer: event.pointerId, initial, screen: [event.clientX, event.clientY], moved: false};
        preview.value = {edge: cablePreview(source, initial)};
        capturePointer(canvas.value, event.pointerId);
        return;
      }
      event.currentTarget.focus({preventScroll: true});
      selectNode(null, edge.id);
      selected.value = {kind: "endpoint", id: edge.id, end};
      gesture.value = {type: "endpoint", original: {...original}, pointer: event.pointerId, edgeID: edge.id, end,
        position: {...position}, initial, screen: [event.clientX, event.clientY], moved: false};
      capturePointer(canvas.value, event.pointerId);
    }

    // Szabad (egyik végén sem kötött) vonal áthelyezése a középső harmadánál fogva: a két vége együtt mozdul (a többes
    // kijelölés húzásával azonos eltolás, moveBatchEdge). A többiek élőben látják (sharedWire), mint a vonalvég húzását.
    function pressWire(event, edge) {
      finishField();
      selectNode(null, edge.id);
      selected.value = {kind: "edge", id: edge.id};
      beginDrag(event, "wire", {edgeID: edge.id});
    }

    // A mutató képernyőhelye (updatePointer): a vonalak találati sávját a böngésző tesztje adja (elementsFromPoint).
    let pointerScreen = null;
    // A mutató alatti legfelső vonal (a találati sávja), ha nincs fölötte doboz vagy élő ablak; `exclude`: kihagyott vonalak.
    function wireUnder(exclude) {
      if (!pointerScreen || typeof document.elementsFromPoint !== "function") return null;
      for (const element of document.elementsFromPoint(pointerScreen.x, pointerScreen.y)) {
        if (element.classList?.contains("wire-hit")) {
          const id = element.closest("[data-edge]")?.dataset.edge;
          if (id && !exclude.has(id) && edgeMap.value.has(id)) return {id, path: element};
          continue;
        }
        if (element.closest?.("[data-node], .web-live, .web-live-bars")) return null;
      }
      return null;
    }
    // A vonal (út) `point`-hoz legközelebbi pontja: 16 mintából indulva felezéssel finomítva.
    function nearestOnPath(path, point) {
      const total = path.getTotalLength();
      const distance = t => { const p = path.getPointAtLength(t); return Math.hypot(p.x - point.x, p.y - point.y); };
      let length = 0, best = distance(0);
      const probe = t => { const candidate = distance(t); if (candidate < best) { length = t; best = candidate; } };
      for (let i = 1; i <= 16; i++) probe(total * i / 16);
      for (let step = total / 32; step > .1 / zoomScale.value; step /= 2) { const at = length; probe(Math.max(0, at - step)); probe(Math.min(total, at + step)); }
      const p = path.getPointAtLength(length);
      return {point: {x: p.x, y: p.y}, length, total};
    }
    // A vonal kettéválik a ponton: csomópont, az eleje a csomópontba fut (nyíl nélkül), a vége onnan indul (mint a
    // Ctrl + kattintás a vonalon). Eredmény: a csomópont azonosítója.
    function splitWire(edgeID, point) {
      const edge = edgeMap.value.get(edgeID), index = board.value.edges.findIndex(candidate => candidate.id === edgeID);
      if (!edge || index < 0) return null;
      const joint = {...makeNode(clampPoint(point), "junction"), shape: "ellipse",
        width: junctionSize, height: junctionSize, fill: edge.color ?? 3};
      const head = {...copy(edge), target: {node: joint.id}, endArrow: false};
      const tail = {...copy(edge), id: id(), source: joint.id, startArrow: false, label: ""};
      delete tail.sourcePoint; delete tail.sourceAnchor; delete tail.sourceAt;
      // Circuit vonal: a két fél új vonal (a kézi jel a régi vonalé volt). Töréspontos vonalnál a csomópont az útra
      // kerül, és a két fél az eddigi úton fut tovább (a töréspontok és a hidak szétosztva); az újravezetés ezeket a
      // feleket egyszer kihagyja (`routeKeep`). Töréspont nélkül az útjukat az újravezetés adja.
      for (const half of [head, tail]) { delete half.via; delete half.viaAt; delete half.route; delete half.hops; delete half.cuts; }
      if (isRoutedType(edge.type) && edge.via?.length) {
        const nodes = nodeMap.value, s = nodes.get(edge.source), t = nodes.get(edge.target?.node);
        const a = s?.position ?? edge.sourcePoint, b = t?.position ?? edge.target?.point;
        if (a && b) {
          const split = splitOrthoPath(orthoRoute(orthoBox(s, a), orthoBox(t, b), edge.via, edge.viaAt), joint.position, edge.hops ?? []);
          joint.position = {x: split.at.x, y: split.at.y};
          const point = p => [Math.round(p.x * 100) / 100, Math.round(p.y * 100) / 100];
          // A töréspont nélküli fél egyenes (a csomópont a doboz előtti utolsó szakaszon áll): az is marad.
          if (split.head.length) { head.via = split.head.map(point); head.viaAt = [a.x, a.y, joint.position.x, joint.position.y]; }
          if (split.tail.length) { tail.via = split.tail.map(point); tail.viaAt = [joint.position.x, joint.position.y, b.x, b.y]; }
          if (split.headHops.length) head.hops = split.headHops;
          if (split.tailHops.length) tail.hops = split.tailHops;
          for (const kept of [head.id, tail.id, joint.id]) routeKeep.add(kept);
        }
      }
      board.value.nodes.push(joint);
      dropParent(joint);
      board.value.edges.splice(index, 1, head, tail);
      return joint.id;
    }
    function endpointAt(point, edge, end, commit = false, releaseFrom) {
      const opposite = edgeEndpoint(edge, otherEnd(end)).node;
      const origin = opposite && drawnNode(opposite);
      const inside = origin && shapeDistance(origin, point) <= 1;
      const free = !inside && nearbyEnd(point, edge);
      if (free) {
        if (opposite && end === free.end && edgeEndpoint(free.edge, otherEnd(free.end)).node === opposite) {
          return {point, blocked: "Ezen az útvonalon már van kábel."};
        }
        if (!commit) return {point: free.point, junction: free.point};
        const node = {...makeNode(free.point, "junction"),
          shape: "ellipse", fill: free.edge.color ?? 3, width: junctionSize, height: junctionSize};
        board.value.nodes.push(node);
        dropParent(node);
        setEndpoint(free.edge, free.end, {node: node.id});
        return {node: node.id, createdJunction: true};
      }
      // Ctrl nyomva (a vonalhúzás végéig): egy másik vonal fölött a vég arra a vonalra kerül – elengedéskor a vonalon
      // csomópont lesz (a vonal kettéválik), és az új vég abba kötődik. A vonal a doboz előtt számít, ha fölötte áll.
      if (ctrl.value) {
        const wire = wireUnder(new Set([edge.id, gesture.value?.edgeID].filter(Boolean)));
        // A túlsó végből induló (oda érkező) vonal kettévágva ugyanazt az útvonalat adná (kettős kábel): az nem cél.
        const hit = wire && edgeMap.value.get(wire.id), same = hit && opposite && (end === "target" ? hit.source === opposite : hit.target.node === opposite);
        const at = wire && !same && nearestOnPath(wire.path, point);
        if (at && Math.min(at.length, at.total - at.length) >= 8 / view.value.k) {
          if (!commit) return {point: at.point, junction: at.point};
          const joint = splitWire(wire.id, at.point);
          if (joint) return {node: joint, createdJunction: true};
        }
      }
      const target = snap(point, opposite, releaseFrom, inside);
      if (inside && !target) return {point, blocked: "A dobozon belül egy belső dobozt válassz."};
      // Kötés a dobozon belül (Ctrl-lal; elengedéskor a Ctrl állapota számít, húzás közben váltva azonnal látszik): élő
      // (futó) .web doboz fölött a vég az oldal alatta lévő eleméhez kötődik – nagy elemen (kártya, kép, blokk: legalább
      // 80×40 képpont) a mutató helyén, az elemen belüli arányos helyen (`anchor` + `at`), kisebben (gomb, link, mező) az
      // elem közepén; más dobozon, statikus képes webdobozon, vagy ha nincs elem a mutató alatt, a mutató helyén rögzül a
      // dobozon belül (`at`). Ctrl nélkül a hagyományos kötés: a doboz széle. Csomóponton nincs belső hely.
      const binding = insideBinding() && !isJunction(nodeMap.value.get(target?.node));
      const anchor = pickAnchor(binding ? target?.node : null, point);
      if (target?.node && anchor) {
        target.anchor = anchor;
        const at = placeWithinPicked(target.node, anchor, point);
        if (at) target.at = at;
      } else if (target?.node && binding) {
        if (scrollsContent(nodeMap.value.get(target.node))) target.anchor = contentAnchorAt(target.node, point);
        else target.at = placeWithin(target.node, point);
      }
      const other = edgeEndpoint(edge, otherEnd(end)), place = endpoint => (endpoint.anchor ?? "") + "|" + (endpoint.at ? endpoint.at.join() : "");
      if (target && opposite && board.value.edges.some(candidate => candidate.id !== edge.id &&
          edgeEndpoint(candidate, end).node === target.node && edgeEndpoint(candidate, otherEnd(end)).node === opposite &&
          place(edgeEndpoint(candidate, end)) === place(target) && place(edgeEndpoint(candidate, otherEnd(end))) === place(other))) {
        return {point, blocked: "Ezen az útvonalon már van kábel."};
      }
      return target ?? {point: gridPoint(point)};
    }

    // `direct`: az egyedül kijelölt doboz jobb alsó fogója (Alt nélkül).
    function pressCorner(event, node, sx, sy, direct = false) {
      if (readOnly) return;
      finishField();
      if ((!direct && !event.altKey) || event.button !== 0 || occupied(node.id)) return;
      if (ancestors(node, nodeMap.value).some(n => n.locked)) { lockedNotice(); return; }
      event.preventDefault();
      event.stopPropagation();
      lastClick = null;
      menu.value = null;
      const drawn = drawnNode(node.id);
      gesture.value = {type: "resize", pointer: event.pointerId, nodeID: node.id, sx, sy,
        original: JSON.parse(JSON.stringify(node)), width: drawn.width, height: drawn.height,
        initial: world(event), screen: [event.clientX, event.clientY], moved: false};
      capturePointer(canvas.value, event.pointerId);
      claimGesture(node);
    }

    // Kép eredeti pixelmérete: feltöltött kép (a betöltött <img>), illetve külső cím megosztási képe.
    const naturalSizes = new Map();
    // Képbetöltés-számláló: a tulajdonságpanel „Eredeti arány/méret” gombjai a betöltés után frissülnek.
    const imageLoads = ref(0);
    function naturalSize(node) {
      // Táblázat és CSV (döntés: 2026-12-08): a doboz legfeljebb a táblázat mérete; kisebbre véve levág és görgethető.
      // „Tartalom a dobozhoz” illesztésnél a doboz mérete a nagyítást adja, ott nincs korlát.
      if (isGrid(node)) return fittedTable(node) ? null : gridContentSize(node);
      if (isImage(node)) {
        const image = nodePart(node.id, "img");
        return image?.naturalWidth ? {width: Math.max(64, image.naturalWidth), height: Math.max(40, image.naturalHeight)} : null;
      }
      if (node.type !== "preview" || node.link?.kind !== "url" || node.staticPreview) return null;
      const source = linkDestination(node.link)?.preview;
      if (!source) return null;
      if (!naturalSizes.has(source)) {
        naturalSizes.set(source, null);
        fetch(source).then(async response => {
          // A kártya (SVG, ha nincs megosztási kép) nem korlátoz.
          if (!response.ok || response.headers.get("Content-Type")?.includes("svg")) return;
          const bitmap = await createImageBitmap(await response.blob());
          naturalSizes.set(source, {width: Math.max(64, bitmap.width), height: Math.max(40, bitmap.height)});
          bitmap.close();
        }).catch(() => {});
      }
      return naturalSizes.get(source);
    }

    function resizeCorner(operation, point) {
      const {original, width, height, sx, sy} = operation;
      const node = nodeMap.value.get(operation.nodeID);
      // Felső korlát 4096 × 4096 (.web dobozon a hosszabb oldal 16 000, a terület 4096², web-live.js fitBoxSize); kép és külső
      // megosztási kép legfeljebb az eredeti pixelmérete (1 egység = 1 CSS-pixel a 0-s szinten).
      // A mozdulat alatt egyszer mérve (táblázatnál a kirajzolt tábla mérete: képkockánként kényszerített elrendezés lenne).
      const natural = operation.natural ??= naturalSize(node);
      // Rácsra illesztésnél a húzott sarok rácspontra kerül (a szemközti sarok helyben marad).
      let dx = point.x - operation.initial.x, dy = point.y - operation.initial.y;
      if (snapToGrid.value) {
        const corner = {x: original.position.x + sx * width / 2, y: original.position.y + sy * height / 2};
        const snapped = gridPoint({x: corner.x + dx, y: corner.y + dy});
        dx = snapped.x - corner.x;
        dy = snapped.y - corner.y;
      }
      // A területkorlátnál az az oldal rövidül, amelyik arányaiban jobban nőne.
      const wanted = {width: width + sx * dx, height: height + sy * dy};
      // „Tartalom a dobozhoz” táblázat (döntés: 2026-12-08): arányzár – a doboz a táblázat arányát tartja, így a táblázat
      // mindig teljesen kitölti, a szöveg nem torzul. A sarok a mutatóhoz legközelebbi, arányos pontra kerül (vetítés).
      if (operation.aspect === undefined) operation.aspect = fittedTable(node) ? fitTableSize(node) : null;
      const aspect = operation.aspect;
      const {width: w, height: h} = aspect
        ? lockedSize(aspect, (wanted.width * aspect.width + wanted.height * aspect.height) / (aspect.width ** 2 + aspect.height ** 2))
        : fitBoxSize(wanted.width, wanted.height, {web: node.link?.kind === "web",
          reduce: wanted.width / width > wanted.height / height ? "width" : "height", maxWidth: natural?.width, maxHeight: natural?.height});
      node.width = w;
      node.height = h;
      const drawn = drawnNode(node.id);
      node.position = clampPoint({x: original.position.x + sx*(drawn.width-width)/2,
        y: original.position.y + sy*(drawn.height-height)/2});
    }

    function updatePointer(event) {
      if (!board.value) return;
      modifiers(event);
      pointerScreen = {x: event.clientX, y: event.clientY, pointerId: event.pointerId};
      const operation = gesture.value;
      if (!operation && !reconnect.value) return;
      if (operation && operation.pointer !== event.pointerId) return;
      if (operation?.waiting) {
        operation.latest = event;
        operation.moved ||= Math.hypot(event.clientX-operation.screen[0], event.clientY-operation.screen[1]) > 3;
        // Optimista indulás (claimGesture): a doboz a foglalás megérkezése előtt is mozog; minden más várakozik.
        if (!operation.optimistic || !operation.moved || operation.locked) return;
      }
      const point = world(event);
      if (operation) {
        operation.moved ||= Math.hypot(event.clientX - operation.screen[0], event.clientY - operation.screen[1]) > 3;
        // Rögzített tartalmú konténer doboza: húzásonként egyszer üzenet (a doboz nem mozdul).
        if (operation.fixed && operation.moved && !operation.told) { operation.told = true; lockedNotice(); }
        if (operation.type === "clone" || operation.type === "split") {
          if (operation.moved) {
            if (!insertion.value) stageInsertion(cloneBox(nodeMap.value.get(operation.nodeID)));
            moveInsertion(operation,point);
          }
          return;
        }
        if (["rectangle","batch","text","wire"].includes(operation.type)) {
          operation.point = point;
          const delta = {x: point.x-operation.initial.x, y: point.y-operation.initial.y};
          if (operation.type === "batch") {
            if (snapToGrid.value) {
              const anchor = operation.snapAnchor;
              if (anchor) {
                const snapped = gridPoint(shifted(anchor, delta));
                delta.x = snapped.x - anchor.x;
                delta.y = snapped.y - anchor.y;
              }
            }
            const points = [...operation.members].map(id => nodeMap.value.get(id)?.position).filter(Boolean);
            for (const edge of board.value.edges) if (batch.value?.edges.has(edge.id)) {
              if (edge.sourcePoint && !edge.source) points.push(edge.sourcePoint);
              if (edge.target.point) points.push(edge.target.point);
            }
            for (const p of points) for (const k of ["x","y"]) delta[k] = limit(delta[k],-100000-p[k],100000-p[k]);
          }
          if (operation.type === "wire") {
            const edge = edgeMap.value.get(operation.edgeID);
            const points = edge ? [edgeEndpoint(edge, "source").point, edgeEndpoint(edge, "target").point].filter(Boolean) : [];
            if (snapToGrid.value && points[0]) {
              const snapped = gridPoint(shifted(points[0], delta));
              delta.x = snapped.x - points[0].x;
              delta.y = snapped.y - points[0].y;
            }
            for (const p of points) for (const k of ["x","y"]) delta[k] = limit(delta[k],-100000-p[k],100000-p[k]);
          }
          if (operation.type === "text") {
            const n = drawnNode(operation.nodeID);
            const bounds = operation.bounds;
            delta.x = bounds ? limit(delta.x, Math.min(0,-n.width/2-bounds.left), Math.max(0,n.width/2-bounds.right)) : limit(delta.x,-n.width,n.width);
            delta.y = bounds ? limit(delta.y, Math.min(0,-n.height/2-bounds.top), Math.max(0,n.height/2-bounds.bottom)) : limit(delta.y,-n.height,n.height);
          }
          operation.delta = delta;
          if (operation.type === "batch" && operation.moved) shareBatch(operation);
          return;
        }
        if (operation.type === "resize") {
          if (operation.moved && !operation.locked) {
            resizeCorner(operation, point);
            // Élő átméretezés: a fogott doboz mostani közepe és mérete megy a többieknek (a `--rate` ütemében).
            const node = nodeMap.value.get(operation.nodeID);
            if (node && held.value === node.id && node.width > 0 && node.height > 0) {
              operation.shared = true;
              live.motion({node: node.id, revision: baseline.revision, rect: [node.position.x, node.position.y, node.width, node.height]});
            }
          }
          return;
        }
        if (operation.type === "move" || operation.type === "endpoint") {
          if (!operation.moved) return;
          const position = clampPoint({x: operation.position.x + point.x - operation.initial.x,
            y: operation.position.y + point.y - operation.initial.y});
          if (operation.type === "move") {
            if (!operation.locked && !operation.group.some(member => occupied(member.id))) {
              const snapped = snapNodePosition(nodeMap.value.get(operation.nodeID), position);
              moveGroupLive(operation, snapped.x-operation.position.x, snapped.y-operation.position.y);
              const current = drawnNode(operation.nodeID).position;
              // A többiek a mozgást csak a foglalás után látják (a szerver addig úgysem továbbítaná).
              if (!operation.waiting) {
                live.motion({node: operation.nodeID, revision: baseline.revision,
                  delta: {x: current.x-operation.position.x, y: current.y-operation.position.y}});
                operation.sharing = true;
              }
            }
          } else {
            const edge = edgeMap.value.get(operation.edgeID);
            operation.endPosition = position;
            const endpoint = endpointAt(position, edge, operation.end, false, operation.original.node);
            preview.value = {target: endpoint.node, attachment: endpoint, junction: endpoint.junction};
          }
          return;
        }
        const edge = cablePreview(operation.source, point);
        edge.target = endpointAt(point, edge, "target");
        preview.value = {edge, target: edge.target.node, junction: edge.target.junction};
      } else {
        const {edgeID, end} = reconnect.value;
        const edge = {...edgeMap.value.get(edgeID)};
        const endpoint = endpointAt(point, edge, end);
        setEndpoint(edge, end, endpoint);
        preview.value = {edge, target: endpoint.node, junction: endpoint.junction};
      }
    }

    // Húzás közben képkockánként legfeljebb egy egérmozdulatot dolgozunk fel (a legutolsót): a Safari egy képkockán belül
    // több mozdulatot is kézbesít, és mindegyik külön számolás + újrarajzolás volt. Az elengedés előtt a várakozó mozdulat lefut.
    let queuedMove = null, moveFrame = 0;
    function flushMove() {
      if (moveFrame) cancelAnimationFrame(moveFrame);
      moveFrame = 0;
      const event = queuedMove;
      queuedMove = null;
      if (event) updatePointer(event);
    }
    function queuePointer(event) {
      if (!perfOptions.coalesce || !gesture.value || typeof requestAnimationFrame !== "function") { updatePointer(event); return; }
      queuedMove = event;
      if (!moveFrame) moveFrame = requestAnimationFrame(() => { moveFrame = 0; flushMove(); });
    }
    function finishPointer(event, cancel = false) {
      // Új vonal elengedésekor a várakozó mozdulat és a felengedés helyének előnézete fölösleges: a vég az elengedés helyén
      // úgyis kiszámolódik (endpointAt, commit). A célkeresés (dobozok, vonalvégek, elementsFromPoint) p1000-en ~20 ms.
      const current = gesture.value;
      const skipPreview = !cancel && current?.type === "cable" && current.moved && !current.waiting && !!preview.value?.edge
        && current.pointer === event.pointerId;
      if (skipPreview) {
        if (moveFrame) cancelAnimationFrame(moveFrame);
        moveFrame = 0;
        queuedMove = null;
      } else flushMove();
      const operation = gesture.value;
      if (!operation || operation.pointer !== event.pointerId) return;
      // Handle quick clicks even while the selection request is pending.
      if (operation.waiting && operation.type === "move" && !operation.moved && !cancel &&
          Math.hypot(event.clientX-operation.screen[0], event.clientY-operation.screen[1]) <= 3) operation.waiting = false;
      if (operation.waiting) {
        // Pointer capture can end before the server acknowledges the selection.
        operation.done ??= {event, cancel};
        return;
      }
      if (skipPreview) {
        modifiers(event);
        pointerScreen = {x: event.clientX, y: event.clientY, pointerId: event.pointerId};
      } else if (!cancel) updatePointer(event);
      if (operation.type === "batch" && cancel) releaseBatch(operation, false);
      if (insertion.value) {
        if (cancel) insertion.value = null;
        else commitInsertion();
      } else if (operation.type === "rectangle" && operation.moved && !cancel) selectRectangle(operation);
      else if (operation.type === "batch" && operation.moved && !cancel) { finishBatch(operation); releaseBatch(operation, true); }
      else if (operation.type === "wire" && operation.moved && !cancel && operation.delta) {
        const edge = edgeMap.value.get(operation.edgeID);
        if (edge && !edgeHolder(edge.id) && !edgeEndpoint(edge, "source").node && !edgeEndpoint(edge, "target").node) {
          Object.assign(edge, moveBatchEdge(edge, operation));
          modified();
        }
      }
      else if (operation.type === "text" && operation.moved && !cancel && !operation.locked) {
        const node = nodeMap.value.get(operation.nodeID);
        const drawn = drawnNode(node.id);
        const point = operation.point;
        const slot = (v, size) => v < -size/6 ? 0 : v > size/6 ? 2 : 1;
        const alignment = ["left","center","right"][slot(point.x-node.position.x,drawn.width)];
        const verticalAlignment = ["top","middle","bottom"][slot(point.y-node.position.y,drawn.height)];
        Object.assign(node, {alignment, verticalAlignment, justified: undefined});
        modified();
      } else if (operation.type === "resize" && operation.moved && !operation.locked) {
        if (cancel) {
          const index = board.value.nodes.findIndex(n => n.id === operation.nodeID);
          board.value.nodes[index] = operation.original;
          if (operation.shared) live.endMotion(operation.nodeID, baseline.revision);
        } else {
          if (operation.shared) live.flushMotion();
          modified(); structureResized(operation.nodeID);
        }
      } else if (operation.type === "move" && operation.moved) {
        lastClick = null;
        // A közös eltolással mozgatott tartalom a modellbe (megszakításnál a translateGroup(…, 0, 0) állítja vissza).
        commitLift(!cancel);
        const node = nodeMap.value.get(operation.nodeID);
        if (!operation.locked) {
          const target = !cancel && junctionDropTarget(node);
          const boxes = target && new Map([[node.id, target.id]]);
          const attachments = boxes && junctionAttachments(boxes, board.value.edges);
          if (cancel || target && !attachments) {
            live.endMotion(node.id, baseline.revision);
            translateGroup(operation.group, 0, 0);
            if (target) problem.value = junctionConflict;
          } else if (!operation.group.some(member => occupied(member.id))) {
            live.flushMotion();
            if (attachments) dissolveJunctions(boxes, attachments);
            else dropBox(node);
            modified();
            if (attachments) clearSelection();
          }
        }
      } else if (!operation.moved && !cancel && (operation.nodeID || operation.edgeID || operation.hitID)) {
        const kind = operation.hitKind ?? (operation.nodeID ? "node" : "edge");
        const id = operation.hitID ?? operation.nodeID ?? operation.edgeID;
        const time = performance.now();
        const [x,y] = operation.screen;
        // Élő weboldal: egy kattintás (mozdulat és módosító nélkül) a kijelölt dobozon az oldalt interaktívvá teszi; az első
        // kattintás nem jut az oldalra. A húzás a dobozt mozgatja (a „move” mozdulat), dupla kattintás nem kell.
        if (kind === "node" && operation.type === "move" && !event.altKey && !event.shiftKey && !event.ctrlKey && !event.metaKey &&
            selected.value?.kind === "node" && selected.value.id === id && liveWebNode(nodeMap.value.get(id))) {
          lastClick = null;
          enterLive(id);
        } else if (lastClick?.id === id && lastClick.kind === kind && time-lastClick.time < 450 &&
            Math.hypot(x-lastClick.x,y-lastClick.y) < 10) {
          lastClick = null;
          // Táblázat és CSV: a dupla kattintás a cellaszerkesztést nyitja (a doboz dblclick-kezelője); itt nem nyúlunk a
          // panelhez, különben a fájlnév mezője elvenné a fókuszt a megnyitott cellától.
          // Doboz: a dupla kattintás a dobozon szerkesztést nyitja (szintén a dblclick-kezelő).
          if (kind === "node" && !event.altKey && (isGrid(nodeMap.value.get(id)) || editsOnBox(nodeMap.value.get(id)))) { /* a dblclick kezeli */ }
          else editObject(kind,id,event.altKey && kind === "node" ? "text" : true);
        } else {
          lastClick = {id,kind,time,x,y};
        }
      } else if (operation.type === "cable" && operation.moved && !cancel) {
        const edge = {id: id(), ...preview.value.edge};
        const endpoint = endpointAt(world(event), edge, "target", true);
        if (endpoint.blocked) problem.value = endpoint.blocked;
        else {
          // Szabad vonalvégről indított új vonal: a vég csomóponttá válik, a két vonal ebben találkozik.
          const branch = operation.branch && edgeMap.value.get(operation.branch.edgeID);
          if (branch && !edgeEndpoint(branch, operation.branch.end).node) {
            const junction = {...makeNode(operation.branch.point, "junction"),
              shape: "ellipse", fill: branch.color ?? 3, width: junctionSize, height: junctionSize};
            board.value.nodes.push(junction);
            dropParent(junction);
            setEndpoint(branch, operation.branch.end, {node: junction.id});
            setEndpoint(edge, "source", {node: junction.id});
          }
          setEndpoint(edge, "target", endpoint);
          board.value.edges.push(edge);
          modified();
          // Az új vonal címkéje rögtön írható, háttér nélküli mezőben a címke helyén.
          openProperties("edge", edge.id, true);
        }
      } else if (operation.type === "endpoint" && operation.moved) {
        const edge = edgeMap.value.get(operation.edgeID);
        const endpoint = cancel ? operation.original
          : endpointAt(operation.endPosition, edge, operation.end, true, operation.original.node);
        if (endpoint.blocked) problem.value = endpoint.blocked;
        else setEndpoint(edge, operation.end, endpoint);
        if (!cancel && !endpoint.blocked) {
          pruneJunctions();
          if (endpoint.node && !endpoint.createdJunction) selected.value = {kind: "edge", id: edge.id};
          modified();
          if (endpoint.createdJunction) openForWriting(nodeMap.value.get(endpoint.node) ?? {id: endpoint.node});
        }
      }
      gesture.value = null;
      preview.value = null;
      if (dirty.value && !saveTimer) scheduleSave();
    }

    function retarget(edge, end) {
      menu.value = null;
      reconnect.value = {edgeID: edge.id, end};
      preview.value = null;
    }

    function shifted(point, delta) {
      return {x: point.x + delta.x, y: point.y + delta.y};
    }

    function rectangle(a, b) {
      return {x: Math.min(a.x,b.x), y: Math.min(a.y,b.y), width: Math.abs(a.x-b.x), height: Math.abs(a.y-b.y)};
    }

    function selectionMembers() {
      const nodes = new Set(batch.value?.nodes), edges = new Set(batch.value?.edges);
      const item = selected.value;
      if (item) (item.kind === "node" ? nodes : edges).add(item.id);
      return {nodes, edges};
    }

    function selectMembers(group) {
      clearSelection();
      if (group.nodes.size || group.edges.size) {
        batch.value = group;
      }
    }

    // A téglalap által érintett (vagy teljesen tartalmazott) objektumok; a húzás közbeni kiemelés is ezt használja.
    // Balról jobbra / fentről lefelé húzva csak a teljesen bent lévő objektumok, jobbról balra vagy
    // alulról felfelé húzva minden, ami a téglalapot akár csak érinti (Ctrl-lal is kérhető).
    function rectangleTouches(drag) {
      return !!drag.touching || drag.point.x < drag.initial.x || drag.point.y < drag.initial.y;
    }
    // `scene`: a húzás elején egyszer felvett pillanatkép (marqueeScene); nélküle (elengedéskor) a friss lapból.
    function rectangleMembers(drag, scene = null) {
      if (scene) return sceneMembers(drag, scene);
      drag = {...drag, touching: rectangleTouches(drag)};
      const box = rectangle(drag.initial, drag.point);
      const right = box.x + box.width, bottom = box.y + box.height;
      const inside = p => p.x >= box.x && p.x <= right && p.y >= box.y && p.y <= bottom;
      const hits = {nodes: new Set(), edges: new Set()};
      for (const node of sceneNodes.value) {
        const closest = {x: limit(node.position.x, box.x, right), y: limit(node.position.y, box.y, bottom)};
        let touches = shapeDistance(node, closest) <= 1;
        if (drag.touching && !touches) {
          const vertices = polygonVertices(node.shape, node.width/2, node.height/2);
          if (vertices) {
            const points = vertices.map(([x,y]) => ({x: node.position.x+x, y: node.position.y+y}));
            touches = edgeInRectangle({boundsPoints: [...points, points[0]], command: "L"}, box, true);
          }
        }
        if (touches && node.shape === "rounded" && !graphics.value.boxChamfer) {
          const dx = Math.max(0, Math.abs(closest.x-node.position.x)-node.width/2+12);
          const dy = Math.max(0, Math.abs(closest.y-node.position.y)-node.height/2+12);
          touches = Math.hypot(dx,dy) <= 12;
        }
        if (drag.touching ? touches : [-1,1].every(k => inside({x: node.position.x+k*node.width/2, y: node.position.y+k*node.height/2}))) hits.nodes.add(node.id);
      }
      for (const edge of board.value.edges) {
        if (edgeInRectangle(wireGeometry(edge), box, drag.touching)) hits.edges.add(edge.id);
      }
      return hits;
    }

    // Húzás közben a téglalapba eső objektumok már kiemelve látszanak. A jelenet a húzás alatt a gesztus elején felvett
    // pillanatképből (nyers dobozok, vonalanként a geometria és a befoglaló doboza) számol: képkockánként a teljes lap
    // reaktív bejárása (1434 wireGeometry) p1000-en ~40 ms volt, a téglalap 11–12 fps (2026-12-07). Elengedéskor a
    // kijelölés a friss lapból számolódik (selectRectangle). Változatlan tagságnál az előző eredmény marad: a syncUi
    // csak akkor fut, ha valami be- vagy kikerült.
    const marqueeScenes = new WeakMap();
    function marqueeScene(drag) {
      const key = toRaw(drag);
      let scene = marqueeScenes.get(key);
      if (scene) return scene;
      const nodes = sceneNodes.value.map(node => toRaw(node));
      const edges = board.value.edges.map(edge => {
        const geometry = wireGeometry(edge);
        let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
        for (const p of [...(geometry.boundsPoints ?? []), ...(geometry.corners ?? []).flat()]) {
          minX = Math.min(minX, p.x); maxX = Math.max(maxX, p.x); minY = Math.min(minY, p.y); maxY = Math.max(maxY, p.y);
        }
        return {id: edge.id, geometry, minX, minY, maxX, maxY};
      });
      scene = {nodes, edges, chamfer: graphics.value.boxChamfer};
      marqueeScenes.set(key, scene);
      return scene;
    }
    function sceneMembers(drag, scene) {
      const touching = rectangleTouches(drag), box = rectangle(drag.initial, drag.point);
      const right = box.x + box.width, bottom = box.y + box.height, epsilon = 1e-8;
      const inside = p => p.x >= box.x && p.x <= right && p.y >= box.y && p.y <= bottom;
      const hits = {nodes: new Set(), edges: new Set()};
      for (const node of scene.nodes) {
        const closest = {x: limit(node.position.x, box.x, right), y: limit(node.position.y, box.y, bottom)};
        let touches = shapeDistance(node, closest) <= 1;
        if (touching && !touches) {
          const vertices = polygonVertices(node.shape, node.width/2, node.height/2);
          if (vertices) {
            const points = vertices.map(([x,y]) => ({x: node.position.x+x, y: node.position.y+y}));
            touches = edgeInRectangle({boundsPoints: [...points, points[0]], command: "L"}, box, true);
          }
        }
        if (touches && node.shape === "rounded" && !scene.chamfer) {
          const dx = Math.max(0, Math.abs(closest.x-node.position.x)-node.width/2+12);
          const dy = Math.max(0, Math.abs(closest.y-node.position.y)-node.height/2+12);
          touches = Math.hypot(dx,dy) <= 12;
        }
        if (touching ? touches : [-1,1].every(k => inside({x: node.position.x+k*node.width/2, y: node.position.y+k*node.height/2}))) hits.nodes.add(node.id);
      }
      for (const edge of scene.edges) {
        // A befoglaló doboz (a pontok és a görbék vezérlőpontjai) a téglalapon kívül: nem találat; teljesen belül, egyenes
        // szakaszoknál: találat. A többinél a pontos vizsgálat (edgeInRectangle).
        if (edge.maxX < box.x - epsilon || edge.minX > right + epsilon || edge.maxY < box.y - epsilon || edge.minY > bottom + epsilon) continue;
        const within = edge.minX >= box.x && edge.maxX <= right && edge.minY >= box.y && edge.maxY <= bottom;
        if (within && edge.geometry.command === "L" && !edge.geometry.corners?.length) hits.edges.add(edge.id);
        else if (edgeInRectangle(edge.geometry, box, touching)) hits.edges.add(edge.id);
      }
      return hits;
    }
    let lastMarquee = null;
    const marqueeHits = computed(() => {
      const drag = gesture.value;
      if (drag?.type !== "rectangle") return lastMarquee = null;
      const hits = rectangleMembers(drag, marqueeScene(drag));
      if (lastMarquee && sameSet(hits.nodes, lastMarquee.nodes) && sameSet(hits.edges, lastMarquee.edges)) return lastMarquee;
      return lastMarquee = hits;
    });
    // A kijelölő téglalap a vászon fölötti canvasra rajzolódik (a munkalap koordinátáiban; a keret a képernyőn 1 képpont,
    // érintéses kijelölésnél szaggatott), így húzás közben a jelenet nem változik. A téglalapba eső dobozok és vonalak
    // kiemelése is ide kerül (a saját kijelölés színével: a doboz körvonala, a vonal útja), a dobozok csak elengedéskor
    // kapják meg a kijelölést (selectRectangle). Korábban a kiemelés a dobozok kijelölt képe volt: teljes nézetben minden
    // tagságváltás újrarétegezést és festést hozott (p1000, Chrome ~19 fps; döntés: 2026-12-08, PERF.md).
    if (overlayCanvas) {
      let marquee = null, marked = null;
      // A körvonalak gesztusonként (a pillanatképhez kötve) készülnek: a doboz objektuma mozgatáskor ugyanaz marad, csak
      // a helye változik – gesztusokon átívelő tárolással a régi helyén rajzolódott (2026-12-08).
      let outlines = new Map(), outlinesScene = null;
      const nodeOutline = node => {
        let path = outlines.get(node);
        if (path) return path;
        path = new Path2D();
        const {x, y} = node.position, w = node.width / 2, h = node.height / 2;
        const vertices = polygonVertices(node.shape, w, h);
        if (vertices) { vertices.forEach(([vx, vy], i) => i ? path.lineTo(x + vx, y + vy) : path.moveTo(x + vx, y + vy)); path.closePath(); }
        else if (node.shape === "ellipse") path.ellipse(x, y, w, h, 0, 0, Math.PI * 2);
        else if (path.roundRect) path.roundRect(x - w, y - h, w * 2, h * 2, node.shape === "capsule" ? Math.min(w, h) : node.shape === "rounded" ? Math.min(12, w, h) : 0);
        else path.rect(x - w, y - h, w * 2, h * 2);
        outlines.set(node, path);
        return path;
      };
      const wireOutline = edge => {
        let path = outlines.get(edge);
        if (path) return path;
        const {path: route, from, to} = edge.geometry;
        try { path = new Path2D(route(from, to)); } catch { path = new Path2D(); }
        outlines.set(edge, path);
        return path;
      };
      laser.addPainter({active: () => !!marquee, paint(context, {scale}) {
        if (marked?.hits && (marked.hits.nodes.size || marked.hits.edges.size)) {
          context.save();
          context.strokeStyle = selectionTint();
          context.lineJoin = "round"; context.lineCap = "round";
          context.lineWidth = 3 / scale;
          context.globalAlpha = .55;
          for (const edge of marked.scene.edges) if (marked.hits.edges.has(edge.id)) context.stroke(wireOutline(edge));
          context.globalAlpha = 1;
          context.lineWidth = 2 / scale;
          for (const node of marked.scene.nodes) if (marked.hits.nodes.has(node.id)) context.stroke(nodeOutline(node));
          context.restore();
        }
        context.fillStyle = "#4168e922";
        context.fillRect(marquee.x, marquee.y, marquee.width, marquee.height);
        context.strokeStyle = "#4168e9";
        context.lineWidth = 1 / scale;
        context.setLineDash(marquee.touching ? [6 / scale, 4 / scale] : []);
        context.strokeRect(marquee.x, marquee.y, marquee.width, marquee.height);
        return false;
      }});
      watch(() => {
        const drag = gesture.value;
        return drag?.type === "rectangle" ? {...rectangle(drag.initial, drag.point), touching: rectangleTouches(drag)} : null;
      }, value => { marquee = value; laser.invalidate(); });
      watch(marqueeHits, hits => {
        const drag = gesture.value;
        marked = hits && drag?.type === "rectangle" ? {hits, scene: marqueeScene(drag)} : null;
        if (marked?.scene !== outlinesScene) { outlines = new Map(); outlinesScene = marked?.scene ?? null; }
        laser.invalidate();
      });
    }

    // A saját kijelölés színe: a felhasználó színe (ha a munkamenetben van), különben a témabeli kijelölési szín.
    // Számított érték: a jelenlévők listájának frissülése (ugyanazzal a színnel) nem rajzol újra semmit.
    const ownTint = computed(() => peers.value.find(p => p.mine)?.color ?? paint(graphics.value.selection ?? 4, 4));
    function selectionTint() { return ownTint.value; }

    // Kijelölés glow-ja SVG-szűrővel (Public/glow.js; a Safari a CSS drop-shadow()-t SVG elemen nem rajzolja ki).
    // Színenként egy szűrő; az első használat után kerül a vászon defs-ébe (renderelés közben nem írunk reaktív állapotot).
    const glowFilters = new Map();
    const glowDefinitions = shallowRef([]);
    // `box`: a szűrt elem mérete ({width, height}) – nagy elemen szűkebb szűrőterület (glow.js glowMargin; Safari).
    function glow(kind, color, box) {
      const size = graphics.value.glow ?? 3;
      // 0: a téma nem kér fényudvart (pl. Minimalist) – szűrő sem készül.
      if (size <= 0) return undefined;
      const margin = box ? glowMargin(kind, size, box.width, box.height) : 1;
      const id = glowId(kind, color, size, margin);
      if (!glowFilters.has(id)) {
        glowFilters.set(id, glowFilter(kind, color, size, margin));
        queueMicrotask(() => { glowDefinitions.value = [...glowFilters.values()]; });
      }
      return "url(#" + id + ")";
    }

    function selectRectangle(drag) {
      const group = drag.additive ? selectionMembers() : {nodes: new Set(), edges: new Set()};
      const hits = rectangleMembers(drag);
      for (const id of hits.nodes) group.nodes.add(id);
      for (const id of hits.edges) group.edges.add(id);
      selectMembers(group);
    }

    // A lap helyben frissül (adoptBoard): a dobozok és vonalak listájának cseréjére kell figyelni.
    watch(() => [board.value?.nodes, board.value?.edges], () => {
      const group = batch.value;
      if (!group) return;
      for (const id of group.nodes) if (!nodeMap.value.has(id)) group.nodes.delete(id);
      for (const id of group.edges) if (!edgeMap.value.has(id)) group.edges.delete(id);
      if (!group.nodes.size && !group.edges.size) batch.value = null;
    });

    function batchBlocked(ids) {
      const blocked = !online.value || [...ids].some(id => occupied(id) || !nodeMap.value.has(id) ||
        ancestors(nodeMap.value.get(id), nodeMap.value).some(n => n.locked && !ids.has(n.id)));
      if (blocked) problem.value = "A kijelölés módosításához aktív kapcsolat és szabadon szerkeszthető objektumok szükségesek.";
      return blocked;
    }

    function moveBatchEdge(edge, drag) {
      const result = {...edge};
      for (const end of ["source","target"]) {
        const endpoint = edgeEndpoint(edge,end);
        if (!endpoint.node) setEndpoint(result,end,{point: shifted(endpoint.point,drag.delta)});
      }
      return result;
    }

    // Csoportzár és élő csoportos húzás (docs/szinkron-modositasok-plan.md, 5. fázis): a többes kijelölés húzásának
    // indulásakor a tagok lefoglalása (`grab`; a húzás nem vár a válaszra), közben egyetlen közös eltolás megy a
    // többieknek a `--rate` ütemében. Elutasításnál (más előbb fogta meg valamelyiket) a húzás megszakad. Elengedés:
    // a mozdulat mentése után (save), mentés nélkül azonnal; a szerveren kapcsolatbontáskor és tétlenségnél is.
    // 2000 doboz fölött nincs foglalás és élő látvány (az ütközést a mentés „első nyer” szabálya rendezi).
    let grabRelease = false;
    function shareBatch(operation) {
      if (readOnly || !online.value || operation.members.size > 2000) return;
      if (operation.grab === undefined) {
        operation.grab = "pending";
        // A kijelölés (dobozok, vonalak) foglalása a húzás foglalása előtt menjen ki, ha még várakozik.
        if (groupTimer) sendGroup();
        // A csoport szabad végű vonalai is mennek (legfeljebb 500): a többieknél a csoport eltolásával mozognak.
        const wires = [];
        for (const id of batch.value?.edges ?? []) {
          const edge = edgeMap.value.get(id);
          if (edge && wires.length < 500 && (!edgeEndpoint(edge, "source").node || !edgeEndpoint(edge, "target").node)) wires.push(id);
        }
        live.grab([...operation.members], wires).then(() => { if (operation.grab) operation.grab = "held"; }, error => {
          operation.grab = null;
          if (error.status !== 423) return;
          live.endGroupMotion(baseline.revision);
          if (gesture.value === operation) { gesture.value = null; takenNotice(error.message); }
        });
      }
      if (operation.grab && operation.delta) live.motion({grab: true, revision: baseline.revision, delta: operation.delta});
    }
    function releaseBatch(operation, moved) {
      if (!operation.grab) return;
      operation.grab = null;
      // Mentett mozdulatnál az utolsó eltolás a mentés megérkezéséig a helyén tartja a csoportot a többieknél.
      if (moved && dirty.value) { live.flushMotion(); grabRelease = true; }
      else { live.endGroupMotion(baseline.revision); dropGrab(); }
    }
    function dropGrab() {
      grabRelease = false;
      enqueue(() => live.grab([])).catch(() => {});
    }
    function finishBatch(drag) {
      if (!batch.value || batchBlocked(drag.members)) return;
      const boxes = new Map();
      for (const id of batch.value.nodes) {
        const target = junctionDropTarget(nodeMap.value.get(id), drag.members);
        if (target) boxes.set(id, target.id);
      }
      const attachments = boxes.size ? junctionAttachments(boxes, board.value.edges) : null;
      if (boxes.size && !attachments) { problem.value = junctionConflict; return; }
      gesture.value = null;
      for (const id of drag.members) {
        const node = nodeMap.value.get(id);
        node.position = shifted(node.position,drag.delta);
      }
      if (attachments) {
        dissolveJunctions(boxes, attachments);
        for (const id of boxes.keys()) batch.value.nodes.delete(id);
      }
      for (const edge of board.value.edges) {
        if (batch.value.edges.has(edge.id)) Object.assign(edge,moveBatchEdge(edge,drag));
      }
      for (const id of batch.value.nodes) {
        const node = nodeMap.value.get(id);
        if (!drag.members.has(node.parent)) dropBox(node, drag.members);
      }
      if (!batch.value.nodes.size && !batch.value.edges.size) batch.value = null;
      modified();
    }

    // Csoportos kijelölés igazítása (gyors eszközök, „Dobozok igazítása”): a dobozok bal / jobb széle, illetve függőleges
    // közepe egy vonalba (oszlop), vagy a felső / alsó szélük, illetve vízszintes közepük egy vonalba (sor). A mérce a
    // kijelölés befoglaló téglalapja. A dobozok a tartalmukkal együtt mozdulnak; a kijelölt konténer belsejében kijelölt
    // doboz a konténerrel mozog, külön nem igazodik. A konténerbe tartozás nem változik.
    function arrangedBoxes() {
      const ids = new Set(batch.value?.nodes ?? []);
      if (ids.size < 2 || batchBlocked(ids)) return null;
      const nodes = [...ids].map(id => nodeMap.value.get(id)).filter(node => node && !ancestors(node, nodeMap.value).some(parent => ids.has(parent.id)));
      return nodes.length < 2 ? null : nodes.map(node => {
        const drawn = drawnNode(node.id);
        return {node, left: node.position.x - drawn.width / 2, right: node.position.x + drawn.width / 2,
          top: node.position.y - drawn.height / 2, bottom: node.position.y + drawn.height / 2, width: drawn.width, height: drawn.height};
      });
    }
    function placeArranged(boxes, place) {
      const moved = new Set();
      for (const box of boxes) {
        const target = place(box);
        if (!target) continue;
        const dx = target.x - box.node.position.x, dy = target.y - box.node.position.y;
        if (Math.abs(dx) < 1e-6 && Math.abs(dy) < 1e-6) continue;
        const group = moveGroup(box.node);
        translateGroup(group, dx, dy);
        for (const member of group) moved.add(member.id);
      }
      // A konténerbe tartozás nem változik (húzással ellentétben): az egymásra igazított dobozok nem ágyazódnak egymásba.
      if (moved.size) modified();
    }
    function arrangeBoxes(how) {
      const boxes = arrangedBoxes();
      if (!boxes) return;
      const min = key => Math.min(...boxes.map(box => box[key])), max = key => Math.max(...boxes.map(box => box[key]));
      const left = min("left"), right = max("right"), top = min("top"), bottom = max("bottom");
      placeArranged(boxes, box => {
        const {x, y} = box.node.position;
        switch (how) {
          case "left": return {x: left + box.width / 2, y};
          case "center": return {x: (left + right) / 2, y};
          case "right": return {x: right - box.width / 2, y};
          case "top": return {x, y: top + box.height / 2};
          case "middle": return {x, y: (top + bottom) / 2};
          case "bottom": return {x, y: bottom - box.height / 2};
        }
      });
    }
    // Egyenlő elosztás: a két legszélső doboz helyben marad, a többi közéjük kerül egyenlő hézagokkal (a dobozok
    // közepének sorrendjében). `axis`: "x" vízszintesen, "y" függőlegesen.
    function distributeBoxes(axis) {
      const boxes = arrangedBoxes();
      if (!boxes || boxes.length < 3) return;
      const [start, end, size] = axis === "x" ? ["left", "right", "width"] : ["top", "bottom", "height"];
      const sorted = [...boxes].sort((a, b) => (a[start] + a[end]) - (b[start] + b[end]));
      const first = sorted[0], last = sorted.at(-1);
      const gap = (last[end] - first[start] - sorted.reduce((sum, box) => sum + box[size], 0)) / (sorted.length - 1);
      const places = new Map();
      let cursor = first[end] + gap;
      for (const box of sorted.slice(1, -1)) {
        places.set(box, cursor + box[size] / 2);
        cursor += box[size] + gap;
      }
      placeArranged(boxes, box => places.has(box)
        ? axis === "x" ? {x: places.get(box), y: box.node.position.y} : {x: box.node.position.x, y: places.get(box)} : null);
    }

    // A kijelölés törlése (Delete / Backspace; az interaktív élő weboldalról a híd is ezt kéri). Ctrl: a tartalom megmarad.
    function deleteSelection(ctrl = false) {
      if (readOnly || gesture.value || !(selected.value || batch.value)) return;
      if (batch.value) { deleteBatch(ctrl); return; }
      const {kind, id} = selected.value;
      if (kind === "node" && nodeMap.value.has(id)) deleteNode(nodeMap.value.get(id), ctrl, ctrl);
      else if (edgeMap.value.has(id)) removeEdge(edgeMap.value.get(id));
    }

    function deleteBatch(preserve = false) {
      const group = batch.value;
      if (!group || batchBlocked(group.nodes)) return;
      deleteObjects(new Set(group.nodes), preserve, group.edges);
    }

    // Mozgás közben (pásztázás, nagyítás, húzás) a drága szűrők (elmosás, glow, üvegpanelek) ki vannak kapcsolva;
    // a jelzés DOM-attribútum (data-moving), nem Vue-állapot, így nem rajzol újra semmit.
    const movingSources = new Set();
    // Nagyítás értéke a vászon alján középen, amíg a nagyítás tart (utána rövid idővel eltűnik): csak a százalék.
    const zoomDisplay = ref(null);
    let zoomDisplayTimer, lastZoomScale;
    function showZoomLevel(k) {
      zoomScaled(k);
      if (perfOptions.debugNoZoomLabel) return;
      if (lastZoomScale !== undefined && Math.abs(k - lastZoomScale) < 1e-9) return;
      lastZoomScale = k;
      zoomDisplay.value = k;
      clearTimeout(zoomDisplayTimer);
      zoomDisplayTimer = setTimeout(() => { zoomDisplay.value = null; }, 1200);
    }
    function zoomLabel(k) {
      return (k >= 0.1 ? Math.round(k * 100) : Number((k * 100).toFixed(k >= 0.01 ? 1 : 2))) + "%";
    }

    // Külön komponens: a kijelzés változása nem rajzolja újra a szerkesztő gyökerét. A vászon alján, középen áll.
    const ZoomLabel = {
      setup: () => () => zoomDisplay.value != null
        ? h("span", {class: "zoom-level", role: "status", "aria-live": "polite"}, zoomLabel(zoomDisplay.value)) : null,
    };

    // A „mozgás” jelző (data-moving) kikapcsolja a szűrőket és az animációkat mozgás közben. Az attribútum váltása maga is
    // megakadás (stílusszámítás + a szűrős elemek újrafestése), ezért pásztázásnál és nagyításnál – ahol mozdulat közben a
    // réteg úgysem festődik újra – alapból nem kapcsol be, csak üveghatású témában (ott a panelek elmosása a drága).
    // A vonalak animációi (SMIL) mozgás közben állnak: futó animáció mellett a vászonréteg minden képkockában újrafestődne,
    // pásztázás és nagyítás közben is. A szüneteltetés nem változtat stílust, így maga nem okoz megakadást.
    const animationPausers = new Set();
    function pauseAnimations(source, active) {
      if (!perfOptions.pause) return;
      if (active) animationPausers.add(source); else animationPausers.delete(source);
      const svg = canvas.value;
      if (!svg?.pauseAnimations) return;
      if (animationPausers.size) svg.pauseAnimations(); else svg.unpauseAnimations();
    }
    // Új rajzoló, dobozmozdulat (húzás, átméretezés): a jelző a mozgó dobozok elemén van (steadyLift, markedNodes), a
    // gyökéren csak a panelek jelzője (`data-moving-panels`: üveghatású témában a panelek elmosása kapcsol ki) – ez a lap
    // dobozait és vonalait nem érinti, így a váltása nem jár a teljes lap stílusszámításával.
    const markedNodes = new Set();
    // A vászon görgetése (pásztázás, nagyítás) tart-e – a kijelölt élő ablak addig áll (syncLiveRun).
    const liveViewMoving = ref(false);
    let zoomStartK = null, zoomPictured = false;
    function zoomScaled(k) {
      if (zoomStartK === null || zoomPictured || Math.abs(k / zoomStartK - 1) < .002) return;
      zoomPictured = true;
      if (webZoomPicture) zoomLivePictures(true);
      preparePlainZoom(true);
      plainZoomPictures(true);
    }
    function markMoving(source, active) {
      pauseAnimations(source, active);
      // A vászon görgetése (pásztázás, nagyítás) alatt a kijelölt élő ablak is áll (syncLiveRun).
      if (source === "zoom" && webLiveEnabled) liveViewMoving.value = active;
      // A .web dobozok képre váltása (élő: zoomLivePictures, passzív: plainZoomPictures) csak tényleges léptékváltáskor
      // indul (zoomScaled): a pásztázás és a jobb gomb puszta lenyomása (helyi menü) nem cserél képet – az villanásnak /
      // „ráközelítésnek” látszott (2026-12-09).
      if (source === "zoom") {
        if (active) { zoomStartK = pendingView?.k ?? view.value.k; zoomPictured = false; }
        else { if (zoomPictured) { if (webZoomPicture) zoomLivePictures(false); plainZoomPictures(false); } zoomStartK = null; zoomPictured = false; refreshPlainLevels(); }
      }
      if (perfOptions.moving === "none") return;
      if (source === "zoom" && perfOptions.moving !== "all" && !graphics.value.glass) return;
      if (active) movingSources.add(source); else movingSources.delete(source);
      const workspace = canvas.value?.closest?.(".editor-workspace");
      if (!workspace?.toggleAttribute) return;
      if (perfOptions.moving !== "all") {
        workspace.toggleAttribute("data-moving-panels", movingSources.size > 0);
        workspace.toggleAttribute("data-moving", movingSources.has("zoom"));
        // Nem húzott, de a mozdulat alatt képkockánként újrarajzolt doboz (átméretezés, szöveg húzása): az eleme kap jelzőt.
        const drag = gesture.value, id = active && source === "gesture" && drag?.type !== "batch" ? drag?.nodeID : null;
        for (const element of markedNodes) element.removeAttribute("data-moving");
        markedNodes.clear();
        if (id) for (const element of nodeElements(id)) { element.setAttribute("data-moving", ""); markedNodes.add(element); }
        return;
      }
      workspace.toggleAttribute("data-moving", movingSources.size > 0);
    }
    watch(() => !!gesture.value?.moved, moving => markMoving("gesture", moving));
    // A mozdulat végén a sorkizárt sorok pontos mérése (közben a becsült hosszal álltak).
    watch(() => !!gesture.value?.moved, moving => { if (!moving) nextTick(() => justifyRows(canvas.value)); }, {flush: "post"});

    function beginDrag(event, type, extra = {}) {
      // Olvasóként csak a téglalapos kijelölés indulhat.
      if (readOnly && type !== "rectangle") return;
      event.preventDefault();
      event.stopPropagation();
      menu.value = null;
      const point = world(event);
      gesture.value = {type, initial: point, point, delta: {x:0,y:0}, screen: [event.clientX,event.clientY],
        pointer: event.pointerId, moved: false, ...extra};
      capturePointer((type === "clone" ? event.currentTarget : canvas.value), event.pointerId);
    }

    // Érintés: az első ujj lenyomását rövid ideig visszatartjuk (touchHoldDelay). Ha közben leér a második ujj, a
    // lenyomás elvész – csak pásztázás / nagyítás lesz (startTouchView), kijelölés nem. Korábban az első ujj azonnal
    // kijelölte, ami alatta volt: minden kétujjas mozdulatnál megnyílt / átváltott a tulajdonságpanel, felengedéskor újra –
    // a tableten ez villogott, „szétesett” a kép. Ha az ujj elindul (touchHoldSlop), lejár az idő vagy felengedik
    // (koppintás), a lenyomás az eredeti elemen lefut, mintha akkor történt volna.
    const touchHoldDelay = 150, touchHoldSlop = 8;
    const replayedTouches = new WeakSet();
    let touchHold = null;
    function holdTouch(event) {
      const init = {};
      for (const key of ["pointerId", "pointerType", "isPrimary", "clientX", "clientY", "screenX", "screenY", "button", "buttons",
        "pressure", "width", "height", "tiltX", "tiltY", "ctrlKey", "altKey", "shiftKey", "metaKey"]) init[key] = event[key];
      clearTimeout(touchHold?.timer);
      touchHold = {init, target: event.target, timer: setTimeout(releaseTouch, touchHoldDelay)};
    }
    function releaseTouch() {
      const held = touchHold;
      if (!held) return;
      touchHold = null;
      clearTimeout(held.timer);
      if (!held.target.isConnected) return;
      const replay = new PointerEvent("pointerdown", {...held.init, bubbles: true, cancelable: true, composed: true});
      replayedTouches.add(replay);
      held.target.dispatchEvent(replay);
    }
    function dropTouch() { clearTimeout(touchHold?.timer); touchHold = null; }
    // A visszatartott érintés sorsa: elmozdulásnál és felengedésnél előbb lefut (a mozdulat / felengedés utána jön).
    function touchMoveCapture(event) {
      if (touchHold && event.pointerId === touchHold.init.pointerId &&
          Math.hypot(event.clientX - touchHold.init.clientX, event.clientY - touchHold.init.clientY) > touchHoldSlop) releaseTouch();
    }
    function touchUpCapture(event) { if (touchHold && event.pointerId === touchHold.init.pointerId) releaseTouch(); }

    function pressCanvas(event) {
      if (event.pointerType === "touch" && event.isPrimary && !replayedTouches.has(event) && !reconnect.value) {
        event.stopPropagation();
        holdTouch(event);
        return;
      }
      flushView();
      rightPress = null;
      // Szerkesztett táblázaton belül a táblázat kezeli a kattintást (cellakijelölés, Shift+kattintás tartomány).
      if (event.target?.closest?.("[data-table-editor]")) return;
      if (event.pointerType === "touch" && (!event.isPrimary || touchView)) {
        event.stopPropagation();
        return;
      }
      // Érintésen a vászon csak két ujjal mozog (csípés: startTouchView); az egy ujj nem pásztáz.
      finishField();
      canDeselectOnClick = false;
      if (event.target.closest?.("[data-audio-player]")) return;
      if (event.target.closest("[role=link]")?.getAttribute?.("role") === "link") return;
      const hit = event.target.closest("[data-node], [data-node-part], [data-edge]");
      if (event.button === 0 && !reconnect.value) {
        if (event.altKey && !hit) {
          if (!event.shiftKey) clearSelection();
          beginDrag(event, "rectangle", {additive: event.shiftKey, touching: event.ctrlKey});
          return;
        }
        if (event.shiftKey && !event.altKey && !event.ctrlKey && hit) {
          event.preventDefault();
          event.stopPropagation();
          const group = selectionMembers();
          const set = hit.dataset.node ? group.nodes : group.edges, id = hit.dataset.node ?? hit.dataset.edge;
          if (!set.delete(id)) set.add(id);
          selectMembers(group);
          return;
        }
        if (hit?.dataset?.endpoint) return;
        if (!event.altKey && !event.ctrlKey && batch.value && (batch.value.nodes.has(hit?.dataset?.node) || batch.value.edges.has(hit?.dataset?.edge))) {
          const members = new Set([...batch.value.nodes].flatMap(id => moveGroup(nodeMap.value.get(id)).map(n => n.id)));
          const hitEdge = edgeMap.value.get(hit.dataset.edge);
          // A rácsra a megfogott doboz bal felső sarka illeszkedik (snapNodePosition).
          const anchorNode = nodeMap.value.get(hit.dataset.node) ?? (hitEdge ? null : nodeMap.value.get(members.values().next().value));
          const snapAnchor = anchorNode ? nodeCorner(anchorNode) : hitEdge?.sourcePoint ?? hitEdge?.target.point;
          beginDrag(event, "batch", {members, snapAnchor, hitID: hit.dataset.node ?? hit.dataset.edge, hitKind: hit.dataset.node ? "node" : "edge"});
          return;
        }
      }
      if (event.button === 2 && !event.ctrlKey) {
        rightPress = {pointer: event.pointerId, screen: [event.clientX, event.clientY], moved: false, released: false, pending: null};
      }
      if (!reconnect.value && !hit) {
        if (event.ctrlKey && !event.altKey && [0, 2].includes(event.button) && online.value && !readOnly) {
          event.preventDefault();
          event.stopPropagation();
          menu.value = null;
          const initial = gridPoint(world(event));
          const source = {point: initial};
          gesture.value = {type: "cable", source, pointer: event.pointerId, initial, screen: [event.clientX, event.clientY], moved: false};
          preview.value = {edge: cablePreview(source, initial)};
          capturePointer(canvas.value, event.pointerId);
          return;
        }
        canDeselectOnClick = event.button === 0 && !event.ctrlKey;
      }
      if (event.button !== 0 || event.ctrlKey || !reconnect.value) return;
      event.preventDefault();
      event.stopPropagation();
      const {edgeID, end} = reconnect.value;
      const edge = edgeMap.value.get(edgeID);
      const endpoint = endpointAt(world(event), edge, end, true);
      if (endpoint.blocked) { problem.value = endpoint.blocked; return; }
      setEndpoint(edge, end, endpoint);
      pruneJunctions();
      reconnect.value = null;
      preview.value = null;
      modified();
      if (endpoint.createdJunction) openForWriting(nodeMap.value.get(endpoint.node) ?? {id: endpoint.node});
    }

    // A jobb gombos lenyomás követése ablakszintű, elfogó figyelőkkel (a pásztázás a vásznon kívül is végződhet).
    // A felengedéskor dől el, kattintás volt-e: ha a mutató rightClickSlop-nál messzebbre ment, pásztázás volt, menü nincs.
    // A böngésző saját helyi menüje a szerkesztő lapján sehol nem jelenik meg (döntés: 2026-12-08). A jobb gomb lenyomása
    // a vásznat pásztázza (d3-zoom, objektum és szerkesztőmező fölött is); ha közben a böngésző menüje megnyílt, az elnyelte
    // a felengedést, és a pásztázás „beragadt” (pl. a táblázatszerkesztőben jobb kattintás után az egér mozgása tolta a
    // vásznat). A saját menük (context, gyors eszközök) ettől függetlenül nyílnak: a figyelő csak a böngésző menüjét tiltja.
    const noBrowserMenu = event => event.preventDefault();
    // Védőháló: ha egy egérrel indított pásztázás felengedése mégis elveszett (pl. más ablak, rendszerpárbeszéd), az első
    // gomb nélküli egérmozdulat lezárja (a d3-zoom a window `mouseup` eseményére fejezi be).
    let mousePan = false;
    function releaseStuckPan(event) {
      if (!mousePan || event.buttons & 2) return;
      mousePan = false;
      rightPress = null;
      window.dispatchEvent(new MouseEvent("mouseup", {button: 2, buttons: event.buttons, clientX: event.clientX, clientY: event.clientY, view: window}));
    }
    function trackRightPress(event) {
      const press = rightPress;
      if (!press || press.released || event.pointerId !== press.pointer) return;
      press.moved ||= Math.hypot(event.clientX - press.screen[0], event.clientY - press.screen[1]) > rightClickSlop;
      if (event.type === "pointermove") return;
      if (event.type === "pointercancel" || press.moved) { rightPress = null; return; }
      // macOS-en (és Linuxon) a contextmenu esemény már a lenyomáskor megjött: a menü most, a felengedéskor nyílik.
      if (press.pending) { rightPress = null; openContext(...press.pending); return; }
      // Windowson a contextmenu a felengedés után érkezik, és azonnal nyit (context).
      press.released = true;
    }

    // A böngésző helyi menüje sosem jelenik meg a vásznon; a sajátunk csak mozgás nélküli jobb kattintásra nyílik.
    // Rajzmódban (lézer / filc) az egér a rajz canvasán van, a vászon elemei nem kapják meg: a jobb gomb (pásztázás,
    // helyi menü) innen jut a vászonhoz – a dobozok ilyenkor nem aktívak, a menü a vászoné. A bal gombot a laser.js rajzolja.
    const onDrawingOverlay = event => !!event.target?.classList?.contains?.("laser-overlay");
    function overlayPress(event) { if (onDrawingOverlay(event) && event.button === 2 && !event.ctrlKey) pressCanvas(event); }
    function overlayContext(event) { if (onDrawingOverlay(event)) context(event); }

    function context(event, kind = "canvas", itemID) {
      event.preventDefault();
      event.stopPropagation();
      const press = rightPress;
      if (!press || press.pending || event.ctrlKey || event.button !== 2 || gesture.value?.type === "cable") return;
      if (!press.released) { press.pending = [event, kind, itemID]; return; }
      rightPress = null;
      openContext(event, kind, itemID);
    }

    function openContext(event, kind, itemID) {
      if (readOnly || gesture.value?.type === "cable") return;
      lastClick = null;
      // Objektum fölött a helyi menü mellett a tulajdonságpanel gombjai is megjelennek (quickTools, renderQuickTools).
      if (quickTools && kind !== "canvas") { openQuickTools(event, kind, itemID); return; }
      menu.value = {
        kind, id: itemID, x: Math.max(8, Math.min(event.clientX, innerWidth - 244)),
        y: Math.max(8, Math.min(event.clientY, innerHeight - 195)), position: world(event),
      };
    }

    // Gyors eszközök (próba, a tulajdonságpanel alternatívája): jobb kattintásra az objektum kijelölődik, és a helyi
    // menü fölött és mellett megjelennek a panel gombjai. Csoportos kijelölés tagjára kattintva a kijelölés megmarad.
    // Ha az objektum nem jelölhető ki (más fogja), csak a helyi menü jelenik meg.
    const quickTools = true;
    // A hagyományos (szöveges) helyi menü ki van-e kapcsolva az objektumon: a leíró `noMenu` mezője `true` (minden
    // objektumon; a vászon üres részén a menü megmarad) vagy típusnevek listája (vonalnál "edge").
    function menuDisabled(kind, itemID) {
      const off = quickLayout.noMenu;
      if (off === true) return true;
      const type = kind === "edge" ? "edge" : nodeMap.value.get(itemID)?.type;
      return Array.isArray(off) && off.includes(type);
    }
    async function openQuickTools(event, kind, itemID) {
      const open = {kind, id: itemID, x: event.clientX, y: event.clientY, position: world(event)};
      const grouped = kind === "edge" ? batch.value?.edges.has(itemID) : batch.value?.nodes.has(itemID);
      if (!grouped) await openProperties(kind, itemID);
      const tools = grouped || selected.value?.id === itemID;
      // Ha az objektum nem jelölhető ki (más fogja), és a menü ki van kapcsolva, semmi sem jelenik meg.
      menu.value = tools || !menuDisabled(kind, itemID) ? {...open, tools} : null;
    }

    function updateItem(item, key, value) {
      if (item[key] === value) return;
      item[key] = value;
      if (key === "link") {
        normalizePreview(item);
        // A .web doboz nagyobb lehet (web-live.js boxLimits): más linkkel (vagy link nélkül) a szokásos korlátra rövidül.
        if (item.width != null && !isJunction(item) && item.link?.kind !== "web") Object.assign(item, fitBoxSize(item.width, item.height));
      }
      modified();
    }

    function elevationButton(node, inMenu = false) {
      const blocked = item => !online.value || occupied(item.id) || ancestors(item, nodeMap.value).some(parent => parent.locked);
      return button("", async () => {
        if (inMenu) {
          menu.value = null;
          if (!await selectNode(node.id)) return;
        }
        const current = nodeMap.value.get(node.id);
        if (!current || blocked(current)) return;
        const elevated = current.elevated !== true;
        if (elevated) current.parent = undefined;
        updateItem(current, "elevated", elevated ? true : undefined);
      }, {symbol: "box-elevated", ...controlName("Kiemelés"), "aria-pressed": node.elevated === true, disabled: !!blocked(node),
        class: inMenu ? "button" : "button option-icon"});
    }

    function renameFile(node, stem) {
      const {extension} = fileNameParts(node.file, isImage(node));
      const filename = isImage(node) || !extension ? stem : stem + "." + extension;
      if (!validImageStem(filename)) { problem.value = "Érvénytelen fájlnév."; return false; }
      const previous = node.file;
      node.file = {...previous, filename};
      markDirty();
      transfer(() => enqueue(async () => {
        try {
          await commit();
          recordChanges();
          touchFileUsers(node.file ?? previous);
        } catch (error) {
          const current = nodeMap.value.get(node.id);
          if (current?.file?.filename === filename) current.file = {...current.file, filename: previous.filename};
          if (!worksheetChanges(baseline, copy(board.value)).length) savedGeneration.value = generation.value;
          throw error;
        }
      }));
      return true;
    }

    // Feltöltés különbségként (docs/szinkron-modositasok-plan.md, 3. fázis): a mentés a nyugtázott laphoz képesti
    // módosításokat küldi (`POST /api/worksheet-patch`), a szerver objektumonként dönt (az első nyer), és a válaszban a
    // `base` óta történt különbségeket adja vissza. A kérés időkorlátos; ha a válasz nem érkezik meg, ugyanaz a
    // különbség megy újra ugyanazzal az azonosítóval (`pendingPatch`), a szerver nem alkalmazza kétszer.
    const patchEndpoint = "/api/worksheet-patch/" + path;
    const patchTimeout = 20000;
    let pendingPatch = null;
    const patchID = () => Array.from(crypto.getRandomValues(new Uint8Array(12)), byte => byte.toString(16).padStart(2, "0")).join("");
    // A válasz átvétele: a többiek különbségei a szokott úton (adoptPatch), a saját mentés különbsége a `saved` lapba
    // (a hívó a mentett alakra építi a közben történt helyi változásokat). A visszaadott lap a szerver mostani lapja.
    async function adoptOutcome(outcome) {
      if (outcome.sheet) adoptLatest(decodeWorksheet(outcome.sheet));
      const chain = (outcome.patches ?? []).filter(patch => patch.rev > baseline.revision);
      const own = outcome.saved ? chain.pop() : null;
      for (const patch of chain) if (!adoptPatch(patch)) break;
      // Mások közben érkezett mentései: az érintett dobozok élő mozgása véget ért (a WebSocket-keretük később jön).
      if (chain.length) pruneMotions(new Set(chain.flatMap(patch => (patch.nodes ?? []).map(node => node.id))));
      // `touched`: a saját mentés különbségének objektumai (a szűkített átvételhez); null, ha a mentett lap nem a saját
      // különbségből állt elő (teljes lap jött, vagy pótolni kellett).
      let saved = baseline, touched = null;
      if (own?.from === baseline.revision) {
        const change = decodePatch(own);
        saved = applyPatch(baseline, change);
        saved.revision = own.rev;
        if (!outcome.sheet) touched = {nodes: patchNodes(change), edges: patchEdges(change)};
      }
      if (saved.revision < outcome.revision) { await refresh(); saved = baseline; touched = null; }
      return {sheet: saved, touched};
    }
    function reportRejected(rejected) {
      const count = (rejected.nodes?.length ?? 0) + (rejected.edges?.length ?? 0) + (rejected.sheet ? 1 : 0)
        + (rejected.nodeOrder ? 1 : 0) + (rejected.edgeOrder ? 1 : 0);
      if (!count) return;
      const message = "Más közben módosította: " + count + " változtatásod nem került mentésre.";
      problem.value = message;
      setTimeout(() => { if (problem.value === message) problem.value = ""; }, 8000);
    }

    async function commit() {
      if (readOnly || !dirty.value) return;
      saving.value = true;
      try {
        for (let attempt = 0; attempt < 4; attempt++) {
          if (!dirty.value || (gesture.value?.moved && ["move", "resize"].includes(gesture.value.type))) return;
          const version = generation.value;
          pruneJunctions();
          // Példányok: ami a kijelölésen kívül változott (pl. visszavonás), az is egyezzen a csoportjával mentés előtt.
          if (instanceGroups.value.size) {
            const stored = new Map(baseline.nodes.filter(node => node.instance).map(node => [node.id, node]));
            syncInstances(board.value.nodes.filter(node => node.instance && stored.has(node.id)
              && !sameValue(sharedPart(toRaw(node)), sharedPart(stored.get(node.id)))));
          }
          alignForfeited(baseline);
          let sent = pendingPatch;
          if (!sent) {
            const draft = copy(board.value);
            const patch = diffSheet(baseline, draft);
            if (emptyPatch(patch)) { typingReset(); savedGeneration.value = version; problem.value = ""; return; }
            sent = pendingPatch = {submitted: draft, version,
              body: JSON.stringify(encodePatch({...patch, id: patchID(), base: baseline.revision}))};
          }
          const submitted = sent.submitted;
          const result = await fetch(patchEndpoint, {method: "POST", headers: {"Content-Type": "application/json",
            "X-CSRF-Token": csrf, "X-Worksheet-Client": live.client}, body: sent.body, signal: AbortSignal.timeout(patchTimeout)});
          // Válasz érkezett: a szerver vagy feldolgozta, vagy (hiba) nem fogja; a következő mentés új különbség.
          pendingPatch = null;
          if (result.status === 412) { await catchUp(); continue; }
          if (result.status === 409 || result.status === 423) {
            const state = await live.snapshot();
            takeParticipants(state);
            held.value = state.participants.find(p => p.mine)?.node ?? null;
            await refresh();
            if (result.status === 409) continue;
            // A lease may have changed owners while this tab was disconnected.
            const foreign = new Set(peers.value.filter(p => !p.mine && !p.viewing && p.node).map(p => p.node));
            const local = new Map(board.value.nodes.map(n => [n.id, n]));
            for (const node of baseline.nodes) if (foreign.has(node.id)) local.set(node.id, copy(node));
            board.value.nodes = [...local.values()];
            historyBase.nodes = historyBase.nodes.map(n => foreign.has(n.id) ? copy(local.get(n.id) || n) : n);
            if (gesture.value?.group?.some(n => foreign.has(n.id))) gesture.value = null;
            scheduleSave();
            throw new Error("A közben lefoglalt doboz visszaállt a közös munkalapon látható állapotára.");
          }
          const answer = await (await checked(result)).json();
          const saved = await adoptOutcome(answer);
          // Mentés közben átvett doboz: a mentett (elküldött) állapotán marad, a helyi eltérés nem él tovább.
          // A saját mentés válasza: az elküldött és a mentett lap csak a mentés különbségének objektumaiban térhet el
          // (a szerver igazítása, elutasítás) – ha ezek meglévő objektumok, elég őket összefésülni.
          if (saved.touched && adoptScoped(submitted, saved.sheet, saved.touched.nodes, saved.touched.edges, true)) baseline = saved.sheet;
          else {
            alignForfeited(submitted);
            forfeited.clear();
            historyBase = rebaseWorksheet(submitted, historyBase, saved.sheet);
            adoptBoard(rebaseWorksheet(submitted, copy(board.value), saved.sheet));
            if (saved.sheet !== baseline) setBaseline(saved.sheet);
          }
          typingSent = null;   // a mentés a többieknél az ideiglenes (gépelt) szöveget véglegesítette
          savedGeneration.value = sent.version;
          problem.value = "";
          if (answer.rejected) reportRejected(answer.rejected);
          if (dirty.value) scheduleSave();
          return;
        }
        scheduleSave();
        throw new Error("Párhuzamos mentés, újrapróbálkozás…");
      } finally { saving.value = false; }
    }

    async function save() {
      if (readOnly) return;
      if (!online.value || gesture.value?.type === "endpoint") return;
      try {
        await enqueue(commit);
        if (grabRelease && !dirty.value) dropGrab();
      } catch (error) {
        if (grabRelease) { live.endGroupMotion(baseline.revision); dropGrab(); }
        if (held.value) live.endMotion(held.value, baseline.revision);
        problem.value = error.name === "TimeoutError" ? "A mentés nem ért célba, újrapróbálkozás…" : error.message;
        if (!error.status || error.status >= 500) setTimeout(() => { if (dirty.value) save(); }, 1200);
      }
    }

    // Mentett állapotok: a lap `.version` mappájában sorszámozott, időbélyeges .thnode másolatok.
    const versionList = ref(null);
    const versionBusy = ref(false);
    const versionEndpoint = "/api/versions/" + path;
    async function fetchVersions() {
      return (await checked(await fetch(versionEndpoint, {headers: {Accept: "application/json"}}))).json();
    }
    async function versionTask(task) {
      if (readOnly) return;
      if (!online.value || versionBusy.value || gesture.value) return;
      versionBusy.value = true;
      problem.value = "";
      try { await enqueue(async () => { await commit(); await task(); }); }
      catch (error) {
        problem.value = error.message;
        if (error.status === 412) await enqueue(refresh).catch(() => {});
      } finally { versionBusy.value = false; }
    }
    function saveVersion() {
      if (!confirm("Elmented a lap jelenlegi állapotát új verzióként?")) return;
      return versionTask(async () => {
        await checked(await fetch(versionEndpoint, {method: "POST",
          headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({action: "save"})}));
        if (versionList.value) versionList.value = await fetchVersions();
      });
    }
    async function toggleVersions() {
      if (versionList.value) { versionList.value = null; return; }
      try { versionList.value = await fetchVersions(); } catch (error) { problem.value = error.message; }
    }
    function restoreVersion(entry) {
      return versionTask(async () => {
        const state = await fetchVersions();
        const latest = state.versions[0];
        const warning = state.changed
          ? (latest ? "A lap jelenlegi állapota eltér az utolsó mentett állapottól (#" + latest.number + "), a nem mentett változások elvesznek. " : "A lap jelenlegi állapota nincs elmentve. ")
          : "";
        if (state.changed && !confirm(warning + "Visszaállítod a(z) #" + entry.number + " mentett állapotot? Ez minden résztvevő vásznára érvényes.")) return;
        await checked(await fetch(versionEndpoint, {method: "POST",
          headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf},
          body: JSON.stringify({action: "restore", number: entry.number, revision: baseline.revision})}));
        await refresh();
        versionList.value = await fetchVersions();
      });
    }
    const versionTime = value => new Date(value).toLocaleString("hu-HU", {dateStyle: "short", timeStyle: "medium"});
    function versionGroup() {
      const disabled = versionBusy.value || !online.value;
      const list = versionList.value;
      return group("Mentett állapotok", [
        h("div", {class: "property-inline file-actions"}, [
          button("Mentés", saveVersion, {symbol: "save", disabled, title: "A lap jelenlegi állapotának mentése új verzióként (Ctrl+S)"}),
          button("Visszaállítás", toggleVersions, {symbol: "restore", disabled: !online.value, "aria-expanded": !!list,
            title: "Korábbi mentett állapot visszahívása"}),
        ]),
        list ? (list.versions.length
          ? h("ul", {class: "version-list"}, list.versions.map(entry => h("li", [
              h("button", {type: "button", class: "button version-item", disabled,
                title: "Visszaállítás erre az állapotra", onClick: () => restoreVersion(entry)}, [
                h("strong", "#" + entry.number), " " + versionTime(entry.created) + (entry.user ? " · " + entry.user : ""),
              ]),
            ])))
          : h("p", {class: "muted"}, "Még nincs mentett állapot.")) : null,
      ]);
    }

    // Projektcsomag: a lap letöltése ZIP-ben, illetve csomag importálása allapként, laplinkes dobozzal.
    const canManage = mount.dataset.manage === "true";
    // Csomag importálása allapként; a kész allapra laplinkes doboz mutat a megadott helyen.
    async function importPackageFile(file, position = worldAtCenter()) {
      if (dirty.value) await save();
      const created = await importPackage(file, {target: path, csrf});
      if (!created || !online.value) return;
      const name = decodeURIComponent(created.split("/").pop());
      addNode(position, {text: name, link: {kind: "sheet", target: name}, width: 220, height: 90});
    }
    function importSubsheet() {
      transfer(async () => {
        const file = await chooseZip();
        if (file) await importPackageFile(file);
      });
    }
    function packageGroup() {
      return group("Projektcsomag", [
        h("div", {class: "property-inline file-actions"}, [
          button("Letöltés (.zip)", () => exportPackage({path, csrf, protected: mount.dataset.protected === "true"}),
            {symbol: "download", title: "A lap (és allapjai) letöltése ZIP-csomagként"}),
          button("Importálás", importSubsheet, {symbol: "plus", disabled: !online.value,
            title: "ThinkNodes ZIP-csomag importálása ennek a lapnak az allapjaként"}),
        ]),
      ]);
    }

    async function followBoxLink(destination) {
      if (destination.kind === "web") { openPresentation(destination.href); return; }
      if (destination.kind === "website") { openExternalLink(destination.href); return; }
      if (dirty.value) await save();
      // A laplink címe a `/open?path=…` (a szerver a mappa vagy a lap címére irányít), a saját oldal teljes címe marad.
      // Előadás közben a követők is erre a lapra lépnek.
      if (!dirty.value) { await presentLeaving(destination.href); location.assign(destination.href); }
    }

    function modifiers(event) {
      // A Ctrl váltása húzás közben (vonal, vonalvég): a vég azonnal a doboz szélére ugrik, vagy vissza a mutatóhoz.
      const toggled = event.type?.startsWith?.("key") && ctrl.value !== event.ctrlKey && pointerScreen &&
        (["cable", "endpoint"].includes(gesture.value?.type) || (!gesture.value && reconnect.value));
      ctrl.value = event.ctrlKey;
      alt.value = event.altKey;
      shift.value = event.shiftKey;
      if (toggled) updatePointer({clientX: pointerScreen.x, clientY: pointerScreen.y, pointerId: pointerScreen.pointerId, ctrlKey: ctrl.value, altKey: alt.value, shiftKey: shift.value});
    }
    function clearModifiers() { ctrl.value = false; alt.value = false; shift.value = false; panning.value = false; }
    // A Ctrl / Alt kurzora a dobozon, vonalon és szövegsoron: csak a mutató alatti elem kap inline kurzort (célkereszt,
    // másolás, szöveg). Korábban a vászon osztályához kötött CSS-szabályok a lap minden dobozát és vonalát érintették, és a
    // Ctrl lenyomása p1000-en ~70 ms stílusszámolás volt (a Ctrl+Z és a Ctrl+húzás előtt, 2026-12-07; app.css).
    // Alt alatt a vonal végpontfogantyúja nem fog egeret (alatta a doboz Alt+húzással másolható): csak az a fogantyú kapja
    // meg, amely fölé a mutató ér, és az Alt felengedéséig úgy marad. A vászon osztályához kötött CSS-szabály mind a
    // ~2900 fogantyú stílusát újraszámolta (p1000: ~10 ms az Alt lenyomásakor, 2026-12-07).
    let hoverTarget = null, cursorElement = null;
    const passedHandles = new Set();
    function modifierCursor() {
      const target = hoverTarget, host = canvas.value;
      if (alt.value && !gesture.value && target?.classList?.contains("wire-handle") && host?.contains?.(target)) {
        target.style.pointerEvents = "none";
        passedHandles.add(target);
      } else if (!alt.value && passedHandles.size) {
        for (const handle of passedHandles) handle.style.removeProperty("pointer-events");
        passedHandles.clear();
      }
      let element = null, cursor = null;
      if ((ctrl.value || alt.value) && !gesture.value && target?.isConnected && host?.contains?.(target) && !host.hasAttribute?.("data-drag-cursor")) {
        const row = ctrl.value && alt.value ? target.closest("[data-body-row]") : null;
        if (row) { element = row; cursor = "text"; }
        else if (ctrl.value) { element = target.closest(".node, .node-html, .wire-hit, .wire-line"); cursor = "crosshair"; }
        else {
          element = target.closest(".node, .node-html");
          if (element?.classList.contains("occupied")) element = null;
          cursor = "copy";
        }
      }
      if (cursorElement && cursorElement !== element) cursorElement.style.removeProperty("cursor");
      cursorElement = element;
      if (element && element.style.cursor !== cursor) element.style.cursor = cursor;
    }
    // A rajzolás után: a Vue stílusfrissítése (pl. a húzás `cursor: move`-ja) ne írja felül.
    watch([ctrl, alt, gesture], modifierCursor, {flush: "post"});
    function trackHover(event) {
      hoverTarget = event.type === "pointerleave" ? null : event.target;
      if (ctrl.value || alt.value || cursorElement || passedHandles.size) modifierCursor();
    }

    // Írás közben (doboz szövege, megjegyzés, név, felirat) a globális gyorsbillentyűk (S, G, L, H, Enter → kereső,
    // Ctrl+Z / Y a vászonra, D és a többi egyszeri eszköz stb.) nem élnek. A szerkesztő saját billentyűkezelője a
    // buborékoltatást megállítja; ha a fókusz közben kikerült belőle (pl. a létrehozó kattintás után), ez a figyelő
    // (ablak, elfogó fázis) minden más elől elveszi a billentyűt és visszaviszi a szerkesztőbe: a betű oda íródik, az
    // Enter befejezi, az Esc zárja, a Ctrl+S a változatot menti.
    const typingIn = target => target?.isContentEditable || !!target?.closest?.("input, textarea, select");
    function activeTextEditor() {
      if (textEdit.value && codeEdit.el?.isConnected) return codeEdit.el;
      if (nameEdit.value) return document.querySelector(".node-name-edit");
      if (editingObject.value != null) return document.querySelector(".comment-edit, .inline-edit :is(input, textarea)");
      return null;
    }
    function writingGuard(event) {
      const editor = activeTextEditor();
      if (!editor || editor.contains(event.target) || searchQuery.value !== null) return;
      modifiers(event);
      event.stopPropagation();
      if (event.isComposing || ["Shift", "Meta", "Control", "Alt", "CapsLock"].includes(event.key)) return;
      if (event.ctrlKey || event.metaKey || event.altKey) {
        if (event.key.toLowerCase() !== "s" || event.altKey) return;
        event.preventDefault();
        if (!event.repeat && !readOnly) saveVersion();
        return;
      }
      // A fókusz visszaadásakor a böngésző a szöveg elejére tenné a kurzort: a legutóbbi helyére kerül vissza.
      editor.focus({preventScroll: true});
      if (editor === codeEdit.el) {
        const [anchor, focus] = (codeEdit.caret ?? [codeEdit.text.length, codeEdit.text.length]).map(at => Math.min(at, codeEdit.text.length));
        setCodeSelection(anchor, focus, false);
      }
      // Enter és Esc: a szerkesztő saját kezelője dönt (befejezés / elvetés), mintha benne nyomták volna le.
      if (event.key === "Escape" || (event.key === "Enter" && !event.shiftKey)) {
        event.preventDefault();
        editor.dispatchEvent(new KeyboardEvent("keydown", {key: event.key, code: event.code, shiftKey: event.shiftKey, bubbles: true, cancelable: true}));
      }
    }
    function keyboard(event) {
      modifiers(event);
      // Előadás: Esc megszakítja a keret rajzolását.
      if (event.key === "Escape" && drawingFrame.value) { drawingFrame.value = false; event.preventDefault(); return; }
      if (event.key === "Escape" && appearanceOpen.value) { appearanceOpen.value = false; event.preventDefault?.(); return; }
      if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === "s") {
        event.preventDefault();
        if (!event.repeat && !readOnly) saveVersion();
      }
      if (searchQuery.value !== null && commandLine.value) {
        if (commandKey(event)) return;
      }
      if (searchQuery.value !== null) {
        if (event.key === "Escape" || event.key === "Enter") {
          event.preventDefault?.();
          if (event.key === "Escape") closeSearch();
          else if (!event.repeat && !event.isComposing) {
            if (searchHistoryIndex.value >= 0) useSearchHistory(searchHistory[searchHistoryIndex.value]);
            else if (event.shiftKey) addSearchResult();
            else acceptSearch();
          }
        } else if (["ArrowUp", "ArrowDown"].includes(event.key)) {
          const up = event.key === "ArrowUp";
          if (!searchQuery.value.trim()) {
            event.preventDefault?.();
            if (!searchHistory.length) return;
            const index = searchHistoryIndex.value;
            const count = searchHistory.length;
            searchHistoryIndex.value = index < 0 ? (up ? count - 1 : 0) :
              (index + (up ? -1 : 1) + count) % count;
            scrollToSearchRow();
            return;
          }
          if (!searchHits.value.length) return;
          event.preventDefault?.();
          const hits = searchHits.value;
          const index = hits.indexOf(activeHit.value);
          const next = hits[(index + (up ? -1 : 1) + hits.length) % hits.length];
          if (event.shiftKey && candidates.value.has(hits[index].key)) {
            pinnedHits.value.set(hits[index].key, hits[index]);
          }
          activateHit(next);
          if (event.shiftKey) {
            pinnedHits.value.set(next.key, next);
            omittedKey.value = null;
          }
          scrollToSearchRow();
        }
        return;
      }
      if ((event.ctrlKey || event.metaKey) && !event.altKey && ["z", "y"].includes(event.key.toLowerCase())) {
        event.preventDefault?.();
        event.target?.closest?.("input, textarea, select")?.blur();
        replay(event.key.toLowerCase() === "y" || event.shiftKey);
        return;
      }
      if (event.key !== "Escape" && typingIn(event.target)) return;
      // Eszköztár-csoportok billentyűi. „Rács és megjelenítés”: S rácsra igazítás, G rács, L LowPerformance mód.
      // „Mind”: H a teljes vászon, Ctrl+H 100%, Ctrl+F teljes képernyő (Macen a keresés a ⌘F; Windowson a Ctrl+F a
      // böngésző keresőjét, a Ctrl+H az előzményeket írja felül).
      if (!event.metaKey && !event.altKey && !event.repeat) {
        const key = event.key?.toLowerCase?.();
        if (event.ctrlKey && !event.shiftKey && (key === "f" || key === "h")) {
          event.preventDefault?.();
          if (key === "f") toggleFullscreen(); else zoomActual();
          return;
        }
        const toggle = event.ctrlKey || event.shiftKey ? null
          : {s: toggleSnap, g: toggleGrid, l: toggleLowPerformance, h: fit}[key];
        if (toggle) { event.preventDefault?.(); toggle(); announceToggle(key); return; }
      }
      // Enter az egyedül kijelölt élő dobozon: az oldal interaktív lesz (a kereső helyett).
      if (event.key === "Enter" && !event.shiftKey && !event.repeat && selected.value?.kind === "node" && !liveActive.value &&
          liveWebNode(nodeMap.value.get(selected.value.id)) && (canvasPointer.value || !event.target?.closest?.("button, a")) && enterLive(selected.value.id)) {
        event.preventDefault?.();
        return;
      }
      if (event.key === "Enter" && !event.shiftKey && (canvasPointer.value || !event.target?.closest?.("button, a"))) {
        event.preventDefault?.();
        if (!event.repeat) {
          searchQuery.value = "";
          nextTick(() => searchInput.value?.focus());
        }
        return;
      }
      if (!readOnly && ["Delete", "Backspace"].includes(event.key) && (selected.value || batch.value) && !gesture.value) {
        event.preventDefault?.();
        if (event.repeat) return;
        deleteSelection(event.ctrlKey);
        return;
      }
      if (event.key === "Escape") {
        leaveLive();
        const active = gesture.value;
        if (active) {
          finishPointer({pointerId: active.pointer}, true);
          if (canvas.value.hasPointerCapture?.(active.pointer)) canvas.value.releasePointerCapture(active.pointer);
        }
        if (active?.waiting) gesture.value = null;
        document.activeElement?.closest?.("[data-node], [data-edge]")?.blur();
        lastClick = null;
        clearSelection();
        reconnect.value = null;
        preview.value = null;
      }
    }

    // macOS can release pointer capture when Ctrl+click dispatches contextmenu.
    function outsideMove(event) {
      if (gesture.value && !canvas.value?.contains(event.target)) updatePointer(event);
    }
    function outsideUp(event) {
      if (gesture.value && !canvas.value?.contains(event.target)) finishPointer(event);
    }
    function cancelGesture() {
      touchView = null;
      if (gesture.value) finishPointer({pointerId: gesture.value.pointer}, true);
      rightPress = null;
      canvasPointer.value = null;
      clearModifiers();
    }

    // A szerkesztő bezárása: mentetlen változásnál előbb ment, utána nyitja a megtekintőt.
    async function switchToViewer(event) {
      if (!dirty.value || event.button || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      const target = event.currentTarget.href;
      await save();
      if (!dirty.value) location.assign(target);
    }
    // A fejléc navigációja (Pages.swift siteHeader): „Vissza” – az előző oldal a böngésző előzményeiből (ha nincs: az
    // oldaltérkép); „Fel” és az útvonal gombjai – sima linkek. Mindegyik előtt mentés, ha van mentetlen változás.
    async function headerNavigation(event) {
      const back = event.target.closest?.("[data-nav-back]"), link = back ? null : event.target.closest?.("a[data-nav-up], a.crumb, a[data-sheet-nav]");
      if ((!back && !link) || event.button || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
      // A fejléc lapléptetője előadás közben a követőket is viszi (a többi fejléclink – oldaltérkép, Fel – nem).
      const leading = presenting.value && !!link?.matches("[data-sheet-nav]");
      if (!back && !dirty.value && !leading) return;
      event.preventDefault();
      if (dirty.value) await save();
      if (dirty.value) return;
      if (leading) await presentLeaving(link.href);
      if (link) location.assign(link.href);
      else if (history.length > 1) history.back();
      else location.assign(sitemapAddress);
    }
    onMounted(() => document.querySelector?.(".worksheet-nav")?.addEventListener?.("click", headerNavigation));
    onUnmounted(() => document.querySelector?.(".worksheet-nav")?.removeEventListener?.("click", headerNavigation));

    function beforeUnload(event) {
      if (!dirty.value) return;
      event.preventDefault();
      event.returnValue = "";
    }

    let audioControls;
    onMounted(async () => {
      window.addEventListener("copy", onCopy);
      window.addEventListener("paste", onPaste);
      window.addEventListener("keydown", writingGuard, true);
      window.addEventListener("keydown", keyboard);
      window.addEventListener("keyup", modifiers);
      window.addEventListener("blur", cancelGesture);
      window.addEventListener("pointermove", outsideMove);
      window.addEventListener("pointerup", outsideUp);
      for (const type of ["pointermove", "pointerup", "pointercancel"]) window.addEventListener(type, trackRightPress, true);
      window.addEventListener("contextmenu", noBrowserMenu, true);
      if (readOnly) for (const type of ["pointerdown", "pointermove", "pointerup", "pointercancel", "dblclick"]) window.addEventListener(type, readOnlyAttempt, true);
      window.addEventListener("mousemove", releaseStuckPan, true);
      window.addEventListener("beforeunload", beforeUnload);
      window.addEventListener("pagehide", leaveLiveViews);
      window.addEventListener("pagehide", live.stop);
      document.addEventListener("visibilitychange", saveWhenHidden);
      window.addEventListener("pageshow", restore);
      try {
        const response = await checked(await fetch(endpoint));
        baseline = decodeWorksheet(await response.json());
        board.value = copy(baseline);
        historyBase = copy(baseline);
        live.start();
        openCircuits();
        watchPageUpdates(async (signal, incoming) => {
          const {response, page} = incoming ?? await fetchPage(signal);
          if (signal.aborted) return;
          if (response.status >= 500) throw Error("A munkalap nem érhető el.");
          const editor = page.querySelector("#editor");
          // Új token, de ugyanaz a felhasználó és jogosultság (a szerver újraindult, a memóriában tartott munkamenet
          // elveszett): a lap átveszi az új tokent, és nem tölt újra – a teljes újratöltés villanással újraépítette a lapot.
          const sameAccess = editor && editor.dataset.user === mount.dataset.user && editor.dataset.role === mount.dataset.role
            && editor.dataset.manage === mount.dataset.manage;
          if (editor && editor.dataset.csrf !== csrf && sameAccess) {
            csrf = editor.dataset.csrf;
            mount.dataset.csrf = csrf;
            live.setToken(csrf);
            chat?.setToken(csrf);
          }
          if (editor && editor.dataset.csrf === csrf) {
            updateSection(document, page, ".worksheet-nav .header-actions");
            live.start();
          } else if (!dirty.value) {
            location.reload();
          } else {
            live.start();
          }
        });
        await nextTick();
        initializeZoom();
        if (canvas.value.addEventListener) audioControls = bindAudioPlayers(canvas.value);
        if (canvas.value.querySelector) {
          const controls = mount.querySelector(".canvas-controls");
          const matrix = worldScreenMatrix;
          mouse.bind(canvas.value, canvas.value.querySelector("[data-mouse-layer]"), controls, controls?.querySelector("[data-canvas-fullscreen]"), matrix);
          // Belépés nélkül nincs rajzeszköz (gomb, D): a szerver a név nélküli résztvevő rajzát nem küldi tovább, csak nála
          // látszana (2026-12-07, a felhasználó döntése). A többiek rajza nála is látszik.
          const drawingControls = mount.dataset.user ? controls : null;
          laser.bind(canvas.value, canvas.value.querySelector("[data-mouse-layer]"), canvas.value.closest(".canvas-area") ?? mount,
            drawingControls, drawingControls?.querySelector("[data-canvas-fullscreen]"), matrix);
          placeWorld(view.value, true); nextTick(() => cullNodes(view.value));
          // A csevegés gombja a jobb alsó sarokban, a jelenlévők után (rájuk kattintva is a csevegés nyílik, a nevükkel).
          const people = mount.querySelector(".canvas-people .chat-slot");
          chat?.bind(canvas.value.closest(".canvas-area") ?? mount, people ?? controls, people ? null : controls?.querySelector("[data-canvas-fullscreen]"));
          // A jelenlévők sora görgetősáv nélkül: ha nem fér ki, csak az avatarok látszanak (fitPeople); méretváltozáskor és
          // a névsor változásakor újramérve (eseményre, időzítő nélkül).
          const peopleBar = mount.querySelector(".canvas-people");
          if (peopleBar && window.ResizeObserver) new ResizeObserver(fitPeople).observe(peopleBar);
          // Az üzenetsáv alja a gombsorok fölött annyival, amennyire a gombok a vászon aljától vannak (mérve: a téma, a
          // gombméret és a sorok száma is számít). Csak a gombsorok méretváltozásakor fut, a mozdulatokat nem érinti.
          if (window.ResizeObserver) {
            const workspace = mount.querySelector(".editor-workspace");
            const placeStatus = () => {
              const buttons = [...mount.querySelectorAll(".canvas-controls .button, .canvas-people .button")].map(button => button.getBoundingClientRect()).filter(rect => rect.height > 0);
              if (!workspace || !buttons.length) return;
              const bottom = workspace.getBoundingClientRect().bottom;
              const gap = Math.max(0, Math.min(...buttons.map(rect => bottom - rect.bottom)));
              const top = Math.max(...buttons.map(rect => bottom - rect.top));
              workspace.style.setProperty("--status-bottom", Math.round(top + gap) + "px");
            };
            const bars = new ResizeObserver(placeStatus);
            for (const bar of mount.querySelectorAll(".canvas-controls, .canvas-people")) bars.observe(bar);
          }
          watch([peers, elsewherePeople, online], () => nextTick(fitPeople));
          // `?chat`: nyitott csevegővel (a Fiókom oldal említéseiből).
          if (new URLSearchParams(location.search).get("tab") === "chat") chat?.open();
          zoomHost()?.addEventListener("pointerdown", overlayPress, true);
          zoomHost()?.addEventListener("pointerover", trackHover, true);
          zoomHost()?.addEventListener("pointerleave", trackHover);
          zoomHost()?.addEventListener("contextmenu", overlayContext);
        }
      } catch (error) {
        problem.value = error.message;
      }
    });

    function restore(event) { if (event.persisted) { held.value = null; clearSelection(); live.start(); } }

    onUnmounted(() => {
      audioControls?.abort();
      mouse?.stop();
      laser.stop();
      chat?.stop();
      live.stop();
      window.removeEventListener("pagehide", leaveLiveViews);
      window.removeEventListener("pagehide", live.stop);
      document.removeEventListener("visibilitychange", saveWhenHidden);
      window.removeEventListener("pageshow", restore);
      resizeObserver?.disconnect();
      window.removeEventListener("copy", onCopy);
      window.removeEventListener("paste", onPaste);
      window.removeEventListener("keydown", writingGuard, true);
      window.removeEventListener("keydown", keyboard);
      window.removeEventListener("keyup", modifiers);
      window.removeEventListener("blur", cancelGesture);
      window.removeEventListener("pointermove", outsideMove);
      window.removeEventListener("pointerup", outsideUp);
      for (const type of ["pointermove", "pointerup", "pointercancel"]) window.removeEventListener(type, trackRightPress, true);
      window.removeEventListener("contextmenu", noBrowserMenu, true);
      for (const type of ["pointerdown", "pointermove", "pointerup", "pointercancel", "dblclick"]) window.removeEventListener(type, readOnlyAttempt, true);
      window.removeEventListener("mousemove", releaseStuckPan, true);
      zoomHost()?.removeEventListener("pointerdown", overlayPress, true);
      zoomHost()?.removeEventListener("pointerover", trackHover, true);
      zoomHost()?.removeEventListener("pointerleave", trackHover);
      zoomHost()?.removeEventListener("contextmenu", overlayContext);
      window.removeEventListener("beforeunload", beforeUnload);
    });

    // Szövegfájl-objektumok tartalma (docs/node-types.md, text típus): a szöveg csak a fájlban van.
    // Kulcs: asset + változásszámláló; mentés után a `file.rev` nő, a többi kliens ebből tölti újra.
    const fileTexts = shallowRef(new Map());
    const fileSaveState = ref(new Map());
    const fileTextKey = (node, rev = node.file.rev ?? 0) => JSON.stringify([node.file.source ?? null, node.file.asset]) + "#" + rev;
    const pendingFileSaves = new Map();
    // Egy lapon több doboz is mutathat ugyanarra a fájlra (klón, a táblázat grafikonja). A számláló dobozonként tárolódik,
    // ezért a mentés a fájl dobozai közül a legnagyobb fölé lép, és a csak megjelenítő doboz (grafikon) a legfrissebb
    // változatot olvassa: így a táblázat szerkesztését a grafikon gépelés közben és a többi résztvevőnél is követi.
    const sameFile = (a, b) => a.asset === b.asset && (a.source ?? null) === (b.source ?? null);
    const latestRev = file => Math.max(file.rev ?? 0, ...(board.value?.nodes ?? []).filter(node => node.file && sameFile(node.file, file)).map(node => node.file.rev ?? 0));
    // Egy szövegfájl-változat betöltése (egyszer kulcsonként). A kirajzolás is hívja: ha a `file.rev` a figyelőn
    // kívül változik meg (pl. betöltéskor a munkalap frissítésekor), a hiányzó változat így is betöltődik (BUGS.md).
    async function loadFileText(key) {
      if (fileTexts.value.has(key)) return;
      const [source, asset] = JSON.parse(key.slice(0, key.lastIndexOf("#")));
      fileTexts.value = new Map(fileTexts.value).set(key, null);
      try {
        const text = await (await checked(await fetch(fileURL(path, {source: source ?? undefined, asset})))).text();
        fileTexts.value = new Map(fileTexts.value).set(key, text);
      } catch (error) {
        const next = new Map(fileTexts.value);
        next.delete(key);
        fileTexts.value = next;
        problem.value = error.message;
      }
    }
    watch(() => (board.value?.nodes ?? []).filter(isTextFile).map(fileTextKey), keys => {
      for (const key of new Set(keys)) loadFileText(key);
    }, {immediate: true});

    // `delay`: a mentés késleltetése. Gépelésnél (szövegfájl) 1,5 mp; cellaszerkesztésnél rövid, mert ott a változás
    // már elfogadott érték, és a többi résztvevő csak a mentés után látja.
    function editFileText(node, text, delay = 1500) {
      const key = fileTextKey(node);
      fileTexts.value = new Map(fileTexts.value).set(key, text);
      unsavedTexts.add(key);
      fileSaveState.value = new Map(fileSaveState.value).set(node.id, "Mentés…");
      clearTimeout(pendingFileSaves.get(node.id));
      pendingFileSaves.set(node.id, setTimeout(() => transfer(() => saveFileText(node.id)), delay));
    }
    // A doboz fájljának mentése most (a késleltetett mentés helyett is: szerkesztés vége, a doboz elengedése).
    async function saveFileText(id) {
      clearTimeout(pendingFileSaves.get(id));
      pendingFileSaves.delete(id);
      const current = nodeMap.value.get(id);
      if (!current?.file) return;
      const key = fileTextKey(current);
      const latest = fileTexts.value.get(key);
      if (latest == null) return;
      await checked(await fetch(attachmentURL(fileSheet(path, current.file), current.file.asset) + "&from=" + encodeURIComponent(path), {method: "PUT",
        headers: {"X-CSRF-Token": csrf, "Content-Type": "text/plain; charset=utf-8"}, body: latest}));
      // Ha a mentés alatt tovább gépeltek, a következő mentés zárja le; addig a szöveg mentetlennek számít.
      if (fileTexts.value.get(key) === latest && !pendingFileSaves.has(id)) unsavedTexts.delete(key);
      dropHighlights(key);
      const rev = latestRev(current.file) + 1;
      fileTexts.value = new Map(fileTexts.value).set(fileTextKey(current, rev), latest);
      if (held.value === current.id) updateItem(current, "file", {...current.file, rev});
      fileSaveState.value = new Map(fileSaveState.value).set(id, "Mentve");
    }

    // Kódszínezés (docs/node-types.md, code): a szerver színez (Sources/ThinkHighlight), a doboz a kész HTML-t
    // mutatja. Kulcs: fájlváltozat + kiterjesztés; érték: HTML, "" = nincs színezés, null = töltődik.
    // A helyben módosított, még nem mentett szöveg színezetlen: a szerver a mentett fájlt látja.
    const fileHighlights = shallowRef(new Map());
    const unsavedTexts = new Set();
    function dropHighlights(key) {
      const next = new Map([...fileHighlights.value].filter(([name]) => !name.startsWith(key + "/")));
      if (next.size !== fileHighlights.value.size) fileHighlights.value = next;
    }
    async function loadHighlight(key, ext) {
      const name = key + "/" + ext;
      if (fileHighlights.value.has(name)) return;
      const [source, asset] = JSON.parse(key.slice(0, key.lastIndexOf("#")));
      fileHighlights.value = new Map(fileHighlights.value).set(name, null);
      let html = "";
      try {
        const result = await fetch(fileURL(path, {source: source ?? undefined, asset}) + "&highlight=" + encodeURIComponent(ext));
        if (result.status === 200) html = await result.text();
      } catch { /* színezés nélkül is olvasható */ }
      if (fileHighlights.value.has(name)) fileHighlights.value = new Map(fileHighlights.value).set(name, html);
    }
    // A közös könyvtár (`@common`) kódfájlja statikus címről töltődik, a szerver nem színezi: a böngésző színezi
    // (Public/highlight, ugyanaz a színező, mint a szerveré), a szöveggel együtt tárolva.
    const commonHighlights = new Map();
    function codeHighlight(node, ext, text = "") {
      const key = fileTextKey(node);
      if (!ext || unsavedTexts.has(key)) return "";
      if (isCommonFile(node.file)) {
        const cached = commonHighlights.get(key);
        if (cached?.text === text && cached.ext === ext) return cached.html;
        const html = text && supportsHighlight(ext) ? highlightHTML(text, ext) ?? "" : "";
        commonHighlights.set(key, {text, ext, html});
        return html;
      }
      const known = fileHighlights.value.get(key + "/" + ext);
      if (known === undefined) queueMicrotask(() => loadHighlight(key, ext));
      return known || "";
    }

    // Dobozon szerkesztés: a szövegfájl (txt, md, kód) a vásznon, a doboz helyén szerkeszthető; a tulajdonságpanelen
    // nincs külön szövegmező. Dupla kattintás nyitja, Esc vagy a doboz elengedése zárja. Közben sima szöveg látszik,
    // a formázott / színezett nézet a bezáráskor (mentés után) tér vissza.
    const textEdit = ref(null);     // a szerkesztett doboz azonosítója
    // `grow`: új doboz – amíg az első sort írja, a doboz szélessége a szöveget követi (growToLine).
    let growNext = null;
    // `at`: a megnyitó dupla kattintás eseménye – a kurzor oda kerül (renderTextEditor onVnodeMounted).
    let entryPoint = null;
    async function startTextEdit(node, {grow = false, at = null} = {}) {
      if (readOnly) return;
      growNext = grow ? node.id : null;
      entryPoint = at ? {id: node.id, clientX: at.clientX, clientY: at.clientY} : null;
      if (occupied(node.id) || !online.value) return;
      hideTooltip();
      if (!(await selectNode(node.id))) return;
      const current = nodeMap.value.get(node.id);
      if (editsOnBox(current)) { editingObject.value = null; textEdit.value = node.id; return; }
      if (!current?.file) return;
      if (isCommonFile(current.file)) { problem.value = "A közös könyvtár fájlja csak olvasható."; return; }
      const text = fileTexts.value.get(fileTextKey(current));
      if (text == null) { problem.value = "A fájl még nem töltődött be."; return; }
      if (text.length > largeTextLimit) {
        problem.value = "Nagy fájl: külön ablakban szerkeszthető (tulajdonságpanel, Text).";
        openProperties("node", node.id, true);
        return;
      }
      textEdit.value = node.id;
    }
    // Új doboz első sora: ha a sor nem fér el, a doboz szélessége a szövegé (nem törik új sorba; a kezdeti szélesség
    // alá nem megy, setGrowWidth), a bal széle helyben marad, így jobbra nő; írás közben a szerkesztő egyenközű betűjéhez, a végén a
    // megjelenített szöveghez mérve. Az első sortörés után a szélesség marad.
    function lineWidthFor(node, text, monospace) {
      const [ratio] = shapeLabelRatios(node.shape), size = Math.round(node.fontSize ?? 16);
      const shown = node.uppercase && !monospace ? text.toLocaleUpperCase("hu") : text;
      const need = textWidth(shown, size, {monospace: monospace || isMonospaceFont(fontFamily(node.font))});
      // Keret nélkül a margó oldalanként 1 egység (labelArea), egyébként 8 és egy kis ráhagyás, a forma arányában.
      const outer = node.backgroundMode === "free" ? need + 2 * freeLabelPadding : (need + 24) / (ratio || 1);
      return Math.min(boxLimits.side, Math.max(boxLimits.width, Math.ceil(outer)));
    }
    // Az új doboz kezdeti szélessége alá nem megy (a doboz aránya nem ugrik át): csak akkor nő, ha a sor nem fér el.
    function setGrowWidth(node, width) {
      width = Math.max(width, codeEdit.growWidth ?? 0);
      if (width === node.width) return false;
      node.position = {...node.position, x: codeEdit.growLeft + width / 2};
      node.width = width;
      return true;
    }
    function growToLine(node, text) {
      if (text.includes("\n")) { codeEdit.grow = false; return; }
      setGrowWidth(node, lineWidthFor(node, text, markdownSource.value));
    }
    function stopTextEdit() {
      const id = textEdit.value;
      if (!id) return;
      if (codeEdit.box && codeEdit.grow && codeEdit.id === id) {
        const node = nodeMap.value.get(id), text = codeEdit.text;
        // A végső szélesség akkor is, ha a szerkesztés másik elem kijelölésével ért véget.
        if (node && !text.includes("\n") && setGrowWidth(node, lineWidthFor(node, text, false))) modified();
        codeEdit.grow = false;
      }
      textEdit.value = null;
      // Doboz szövege: a gépelés egyetlen visszavonási lépés, a szerkesztés végén rögzítve.
      if (codeEdit.box && codeEdit.id === id) finishField();
      if (pendingFileSaves.has(id)) transfer(() => saveFileText(id));
    }
    watch(held, id => { if (textEdit.value && textEdit.value !== id) stopTextEdit(); });
    // Doboz szövege ugyanígy szerkeszthető (`codeEdit.box`): a sorok a megjelenítéssel azonos tördelésben, betűvel és
    // helyen állnak (geometry.js editLabelLayout), a markdown jelölés nyersen látszik; a szöveg a dobozba íródik (nem fájlba).
    // Szövegfájl (kód, .txt, .md) szerkesztése a dobozon: egyetlen réteg – maga a megjelenített szöveg szerkeszthető
    // (`contenteditable`), ugyanabban az elemben és ugyanazzal a tördeléssel, mint megjelenítéskor; nincs fölötte
    // szövegmező. Színezhető kódfájlnál a szöveget a böngésző színezi (Public/highlight – a szerveroldali ThinkHighlight
    // mása); a szerver színezése szerkesztés alatt nem látszik, kilépéskor (mentés után) az váltja fel. A .md fájl
    // szerkesztéskor nyers szövegként látszik.
    // A szöveg egy helyen él (`codeEdit.text`): a böngésző a DOM-ot nem módosítja, minden bevitelt a `beforeinput`
    // fog el, a szöveget mi írjuk át, újrarajzoljuk, és a kurzort karakterpozíció szerint visszatesszük. Kivétel az
    // összetett bevitel (holt billentyű, IME): az a DOM-ba ír, a végén onnan olvassuk vissza. A visszavonás saját
    // (a tartalom cseréje a böngésző visszavonási listáját törli).
    // `code`: kódfájl (`<code>` elemben, Tab és behúzás); `coloured`: van hozzá színező nyelv.
    // `goalX`: egymást követő fel / le nyilaknál a megjegyzett vízszintes hely (moveCodeLine).
    const codeEdit = {el: null, id: null, ext: "", code: false, coloured: false, box: false, text: "", nodes: null, lines: null, undo: [], redo: [], kind: null, stamp: 0, composing: false, goalX: null};
    const plainHTML = text => text.replace(/[&<>]/g, character => character === "&" ? "&amp;" : character === "<" ? "&lt;" : "&gt;");
    function codeOffset(container, offset) {
      const at = codeLineOffset(container, offset);
      if (at != null) return Math.min(at, codeEdit.text.length);
      const range = document.createRange();
      range.selectNodeContents(codeEdit.el);
      try { range.setEnd(container, offset); } catch { return codeEdit.text.length; }
      // A szöveg végén álló jelző sortörés (renderCodeEdit) mögé nem kerülhet kurzor.
      return Math.min(range.toString().length, codeEdit.text.length);
    }
    function codeSelection() {
      const selection = window.getSelection(), end = codeEdit.text.length;
      if (!selection.rangeCount || !codeEdit.el.contains(selection.anchorNode)) return [end, end];
      const range = selection.getRangeAt(0);
      return [codeOffset(range.startContainer, range.startOffset), codeOffset(range.endContainer, range.endOffset)];
    }
    // A szöveg csomópontjai a kezdő karakterpozíciójukkal (a tartalom minden cseréje után újraépül).
    function codeNodes() {
      if (codeEdit.nodes) return codeEdit.nodes;
      const walker = document.createTreeWalker(codeEdit.el, NodeFilter.SHOW_TEXT), nodes = [];
      let node, total = 0;
      while ((node = walker.nextNode())) { nodes.push([node, total]); total += node.length; }
      return codeEdit.nodes = nodes;
    }
    // Fájl szerkesztésekor (soronkénti elemek, renderCodeLines) a pozíció a sor kezdetéből és a soron belüli részből:
    // nem kell a teljes tartalmat végigjárni. `null`: a hely nem a sorokban van (a régi, teljes számolás dönt).
    function codeLineOffset(container, offset) {
      const lines = codeEdit.lines;
      if (!lines || !lines.parent.isConnected) return null;
      const {parent, els, starts} = lines;
      if (container === parent) return parent.childNodes.length === els.length ? (offset < els.length ? starts[offset] : codeEdit.text.length) : null;
      let line = container;
      while (line && line.parentNode !== parent) line = line.parentNode;
      const index = line ? els.indexOf(line) : -1;
      if (index < 0) return null;
      const range = document.createRange();
      range.setStart(line, 0);
      try { range.setEnd(container, offset); } catch { return null; }
      return starts[index] + range.toString().length;
    }
    function codeLocate(offset) {
      const lines = codeEdit.lines;
      if (lines?.parent.isConnected && lines.els.length) {
        const index = codeLineAt(lines.starts, offset), line = lines.els[index], within = offset - lines.starts[index];
        const walker = document.createTreeWalker(line, NodeFilter.SHOW_TEXT);
        let node, total = 0, found = null;
        while ((node = walker.nextNode())) { if (total > within) break; found = [node, total]; total += node.length; }
        if (found) return [found[0], Math.min(within - found[1], found[0].length)];
      }
      const nodes = codeNodes();
      if (!nodes.length) return [codeEdit.el, 0];
      let low = 0, high = nodes.length - 1;
      while (low < high) { const middle = (low + high + 1) >> 1; if (nodes[middle][1] <= offset) low = middle; else high = middle - 1; }
      return [nodes[low][0], Math.min(offset - nodes[low][1], nodes[low][0].length)];
    }
    // `anchor` → `focus`: a kijelölés iránya megmarad (visszafelé húzott kijelölésnél a kurzor az elején áll).
    function setCodeSelection(anchor, focus = anchor, reveal = true) {
      codeEdit.caret = [anchor, focus];
      const selection = window.getSelection();
      selection.setBaseAndExtent(...codeLocate(anchor), ...codeLocate(focus));
      if (reveal) revealCodeCaret(focus);
    }
    // Egy karakterpozíció kurzorának helye a szerkesztő saját képpontjaiban (bal, felső, alsó). A böngésző téglalapjai
    // Safariban a foreignObject-en belül nem követik a vászon nagyítását és eltolását, de egymáshoz képest pontosak
    // (görgetve és nagyítva is mérve): a szerkesztő téglalapjához viszonyítunk, és a mért / valódi magasság aránya vált át.
    function codeCaretRect(offset) {
      const el = codeEdit.el, box = el.getBoundingClientRect(), scale = box.height / el.offsetHeight || 1;
      const range = document.createRange(), [node, index] = codeLocate(offset);
      range.setStart(node, index);
      range.collapse(true);
      let rect = range.getClientRects()[0];
      if (!rect || !rect.height) {
        // Ahol az összecsukott tartomány nem ad téglalapot: a következő karakter bal széle.
        const [next, nextIndex] = codeLocate(Math.min(offset + 1, codeEdit.text.length + 1));
        range.setEnd(next, nextIndex);
        rect = range.getClientRects()[0] ?? range.getBoundingClientRect();
      }
      if (!rect || (!rect.height && !rect.top)) return null;
      return {x: (rect.left - box.left) / scale, top: (rect.top - box.top) / scale, bottom: (rect.bottom - box.top) / scale};
    }
    // A szerkesztő görgethető kerete: fájlnál a `.node-note`, doboz szövegénél a `.box-edit-scroll`.
    const codeScroller = () => codeEdit.el?.closest(".node-note, .box-edit-scroll");
    // A keret görgetése úgy, hogy a kurzor sora látsszon.
    function revealCodeCaret(offset) {
      const note = codeScroller(), caret = codeCaretRect(offset);
      if (!note || !caret) return;
      const inset = parseFloat(getComputedStyle(note).paddingTop) || 0;
      const top = inset + caret.top, bottom = inset + caret.bottom;
      if (top < note.scrollTop + 4) note.scrollTop = Math.max(0, top - 8);
      else if (bottom > note.scrollTop + note.clientHeight - 4) note.scrollTop = bottom - note.clientHeight + 8;
    }
    // A mutató helye a szerkesztő saját képpontjaiban: a doboz vászonbeli helyéből számolva (mint a táblázat cellájánál,
    // clickedCell), nem találatvizsgálatból – az Safariban a foreignObject-en belül, görgetett dobozban téves.
    function codePoint(event) {
      const node = nodeMap.value.get(codeEdit.id), note = codeScroller();
      if (!node || !note) return null;
      const beyond = point => point.y < node.position.y - node.height / 2 ? -1 : point.y > node.position.y + node.height / 2 ? 1 : 0;
      if (codeEdit.box) {
        // Doboz szövege: a szerkesztő a címketerület bal felső sarkában kezdődik.
        const area = boxEditArea(node), point = world(event);
        return {x: point.x - node.position.x - area.x + note.scrollLeft, y: point.y - node.position.y - area.y + note.scrollTop, beyond: beyond(point)};
      }
      const pixels = (element, key) => parseFloat(getComputedStyle(element)[key]) || 0;
      const frame = note.closest(".node-file"), point = world(event);
      return {
        x: point.x - (node.position.x - node.width / 2) - pixels(frame, "paddingLeft") - pixels(note, "paddingLeft") + note.scrollLeft,
        y: point.y - (node.position.y - node.height / 2) - pixels(frame, "paddingTop") - pixels(note, "paddingTop") + note.scrollTop,
        // A mutató a látható rész fölött (< 0) vagy alatt (> 0) van-e: húzás közben ennyit görget a doboz.
        beyond: point.y < node.position.y - node.height / 2 ? -1 : point.y > node.position.y + node.height / 2 ? 1 : 0,
      };
    }
    // A (x, y) ponthoz legközelebbi karakterpozíció: a sor felezéssel a kurzor felső széle, azon belül a vízszintes
    // hely szerint (a pozíciók a szövegben előre haladva lefelé, soron belül jobbra haladnak).
    function codeOffsetAt({x, y}) {
      const length = codeEdit.text.length, rect = offset => codeCaretRect(offset) ?? {x: 0, top: 0, bottom: 0};
      // Az utolsó pozíció, amelynek sora a pont fölött kezdődik.
      let low = 0, high = length;
      while (low < high) { const middle = (low + high + 1) >> 1; if (rect(middle).top <= y) low = middle; else high = middle - 1; }
      const line = rect(low).top;
      // A sor első pozíciója.
      let first = 0, last = low;
      while (first < last) { const middle = (first + last) >> 1; if (rect(middle).top >= line - 1) last = middle; else first = middle + 1; }
      // A soron belül az utolsó pozíció, amely a ponttól balra van; ha a következő közelebb esik, az.
      let left = first, right = low;
      while (left < right) { const middle = (left + right + 1) >> 1; if (rect(middle).x <= x) left = middle; else right = middle - 1; }
      if (left < low && Math.abs(rect(left + 1).x - x) < Math.abs(rect(left).x - x)) left++;
      return left;
    }
    // Egérkijelölés: kattintás (kurzor), Shift+kattintás és húzás (kijelölés), dupla kattintás (szó), tripla (sor).
    // A böngésző saját kijelölése le van tiltva: Safariban húzáskor a szöveg végére ugrott, és a dobozt az aljára görgette.
    const codeDrag = {pointer: null, anchor: 0, last: 0, at: 0, x: 0, y: 0, clicks: 0, timer: null, event: null};
    function codeWordRange(offset) {
      const text = codeEdit.text, word = /[\p{L}\p{N}_$]/u;
      let start = offset, end = offset;
      if (offset < text.length && word.test(text[offset])) end++;
      else if (offset > 0 && word.test(text[offset - 1])) start--;
      else return [offset, Math.min(text.length, offset + (text[offset] === "\n" ? 0 : 1))];
      while (start > 0 && word.test(text[start - 1])) start--;
      while (end < text.length && word.test(text[end])) end++;
      return [start, end];
    }
    function codePointerDown(event) {
      event.stopPropagation();
      if (event.button !== 0 || !codeEdit.el) return;
      event.preventDefault();
      const point = codePoint(event);
      if (!point) return;
      codeEdit.el.focus({preventScroll: true});
      const offset = codeOffsetAt(point), now = performance.now();
      codeEdit.goalX = null;
      const repeated = now - codeDrag.at < 450 && Math.hypot(event.clientX - codeDrag.x, event.clientY - codeDrag.y) < 5;
      Object.assign(codeDrag, {pointer: event.pointerId, at: now, x: event.clientX, y: event.clientY, clicks: repeated ? codeDrag.clicks + 1 : 1});
      if (codeDrag.clicks === 2) {
        const [start, end] = codeWordRange(offset);
        setCodeSelection(start, end, false);
        codeDrag.pointer = null;
        return;
      }
      if (codeDrag.clicks >= 3 && codeEdit.box) {
        // Doboz szövege: tripla kattintás a teljes szöveget jelöli ki (a megnyitó dupla kattintás után is).
        setCodeSelection(0, codeEdit.text.length, false);
        codeDrag.pointer = null;
        return;
      }
      if (codeDrag.clicks >= 3) {
        const text = codeEdit.text, start = text.lastIndexOf("\n", offset - 1) + 1, end = text.indexOf("\n", offset);
        setCodeSelection(start, end < 0 ? text.length : end + 1, false);
        codeDrag.pointer = null;
        return;
      }
      codeDrag.anchor = event.shiftKey ? codeSelectionEnds()[0] : offset;
      codeDrag.last = offset;
      setCodeSelection(codeDrag.anchor, offset, false);
      codeEdit.kind = null;
      try { event.currentTarget.setPointerCapture(event.pointerId); } catch { /* a húzás a dobozon belül így is követhető */ }
    }
    function codePointerMove(event) {
      if (codeDrag.pointer !== event.pointerId || !codeEdit.el) return;
      event.stopPropagation();
      const point = codePoint(event);
      if (!point) return;
      const offset = codeOffsetAt(point);
      if (offset !== codeDrag.last) { codeDrag.last = offset; setCodeSelection(codeDrag.anchor, offset, false); }
      // A doboz szélén túl húzva a tartalom görög, amíg a mutató kint van.
      codeDrag.event = point.beyond ? {clientX: event.clientX, clientY: event.clientY} : null;
      if (point.beyond && !codeDrag.timer) codeDrag.timer = setInterval(() => {
        const note = codeScroller(), held = codeDrag.event && codePoint(codeDrag.event);
        if (!note || !held?.beyond || codeDrag.pointer == null) { clearInterval(codeDrag.timer); codeDrag.timer = null; return; }
        note.scrollTop += held.beyond * 24;
        const next = codeOffsetAt(codePoint(codeDrag.event));
        if (next !== codeDrag.last) { codeDrag.last = next; setCodeSelection(codeDrag.anchor, next, false); }
      }, 50);
    }
    function codePointerUp(event) {
      if (codeDrag.pointer !== event.pointerId) return;
      event.stopPropagation();
      codeDrag.pointer = null;
      codeDrag.event = null;
      if (codeEdit.el) codeEdit.caret = codeSelectionEnds();
      clearInterval(codeDrag.timer);
      codeDrag.timer = null;
    }
    // A kijelölés két vége a húzás iránya szerint: [horgony, kurzor].
    function codeSelectionEnds() {
      const selection = window.getSelection(), end = codeEdit.text.length;
      if (!selection.rangeCount || !codeEdit.el.contains(selection.anchorNode)) return [end, end];
      return [codeOffset(selection.anchorNode, selection.anchorOffset), codeOffset(selection.focusNode, selection.focusOffset)];
    }
    // A záró sortörés után a böngésző csak akkor mutat üres sort (és tesz oda kurzort), ha még egy sortörés követi.
    // A szöveg ugyanúgy `<code>` elemben áll, mint megjelenítéskor (renderFileText): a betű és a sormagasság így a
    // szerkesztésbe lépve nem változik.
    const baselineRatios = new Map();   // betűtípus → a HTML-alapvonal eltérése a megjelenítésétől, a betűméret arányában
    const renderCodeEdit = () => {
      if (codeEdit.box) {
        // Doboz szövege: soronként egy blokk, a megjelenítéssel azonos tördelésben és helyen (editLabelLayout). A sorok
        // szövege összefűzve a teljes szöveg, így a karakterpozíciók a fájlszerkesztővel azonos módon számolhatók.
        // A betű a megjelenítésé (a doboz betűtípusa és mérete, a címsor sora nagyobb és félkövér, a kódblokk egyenközű),
        // így szerkesztésbe lépve a sima szöveg nem mozdul; a markdown-jelek nyersen, színezve látszanak. A „Markdown
        // forrásnézetben” beállításnál egyenközű, egyforma betű, mint a forrásnézetes megjelenítésben.
        const node = nodeMap.value.get(codeEdit.id), text = codeEdit.text, el = codeEdit.el;
        if (!node) return;
        if (codeEdit.grow) growToLine(node, text);
        const source = markdownSource.value;
        const made = editLabelLayout(node, text, node.textFlow !== false ? flowObstacles.value.get(node.id) ?? [] : [], {source});
        const tokens = highlightTokens(text, "md") ?? [];
        el.classList?.toggle("md-source", source);
        // Keret nélküli illesztett szöveg: a betűk mind kiférnek, de a sorköz (1,25 em) a dobozon túlnyúlik – a keret ne
        // legyen görgethető, különben a kurzor felfedése (revealCodeCaret, a böngészőé) feljebb tolná és levágná a szöveget.
        el.parentElement?.classList?.toggle("box-edit-fixed", !!made.fixed);
        el.style.fontFamily = source ? "" : fontFamily(node.font);
        el.style.textTransform = !source && node.uppercase ? "uppercase" : "";
        el.style.fontSize = made.size + "px";
        // A felső sor a címketerület fölé is kezdődhet (Keret nélküli illesztett szöveg, editLabelLayout): a negatív rész
        // az első sor felső margójába kerül.
        el.style.paddingTop = Math.max(0, made.top) + "px";
        // Igazítás: ugyanaz a szabály, mint a kész szövegben (geometry.js labelLayout): a doboz beállítása (balra /
        // középre / jobbra), a behúzott (beágyazott listás) sor balra; sorkizárt doboznál a szöveg balra zárt, a tördelt
        // (nem bekezdés-záró) sor a doboz mindkét széléig ér – a címsor és a kódblokk sora nem sorkizárt.
        const align = node.alignment === "left" || node.alignment === "right" ? node.alignment : "center";
        const sourceLine = row => text.slice(text.lastIndexOf("\n", row.from - 1) + 1, row.to);
        const rowAlign = row => {
          const line = sourceLine(row);
          if (node.justified && !row.code && !/^ {0,3}#{1,6}(\s|$)/.test(line)) {
            const wrapped = row.to < text.length && text[row.to - 1] !== "\n" && /\S\s+\S/.test(text.slice(row.from, row.to));
            // A Safari megőrzött szóközök mellett (pre-wrap) nem zár sorkizártan: a tördelt sor szóközei itt
            // összevonhatók (a sor egyben marad, a tördelést az editLabelLayout adja).
            return wrapped ? "justify;text-align-last:justify;white-space:normal" : "left";
          }
          return /^\s{2,}([-*+]|\d+[.)])\s/.test(line) ? "left" : align;
        };
        const rowFont = row => source || (row.size === made.size && row.weight === 400 && !row.code) ? ""
          : "font-size:" + row.size + "px;font-weight:" + row.weight + (row.code ? ";font-family:ui-monospace,SFMono-Regular,Menlo,monospace" : "") + ";";
        // A sor stílusa szkriptből (CSSOM) kerül rá: a lapok CSP-je (style-src 'self') az innerHTML-be írt style
        // attribútumot eldobja – így a sor igazítása, betűje és helye elveszne (Safariban és Chrome-ban is).
        // A sor végi szóközök (a tördelés helyén, illetve a bekezdés végén) nulla szélességű elembe kerülnek: a
        // megjelenítés nem rajzolja őket, így az igazításba (közép, jobb, sorkizárt) sem számíthatnak bele – különben a
        // sor szerkesztésbe lépve fél / egész szóköznyit elcsúszna. A szöveg és a karakterpozíciók nem változnak.
        const rowHTML = row => {
          const end = row.to > row.from && text[row.to - 1] === "\n" ? row.to - 1 : row.to;
          let tail = end;
          while (tail > row.from && (text[tail - 1] === " " || text[tail - 1] === "\t")) tail--;
          if (tail === row.from || tail === end) return tokensHTML(text, tokens, row.from, row.to);
          return tokensHTML(text, tokens, row.from, tail) + '<span class="box-edit-tail">' + tokensHTML(text, tokens, tail, end) + "</span>"
            + tokensHTML(text, tokens, end, row.to);
        };
        el.innerHTML = made.rows.map((row, index) => '<span class="box-edit-row">'
          + rowHTML(row) + (index === made.rows.length - 1 ? "\n" : "") + "</span>").join("");
        const spans = made.rows.map((row, index) => {
          const span = el.children?.[index];
          if (span?.style) span.style.cssText = rowFont(row) + "margin:" + row.gap + "px 0 0 " + row.x + "px;width:" + row.width + "px;text-align:" + rowAlign(row);
          return span;
        });
        // Alapvonal: a megjelenítés a sor tetejétől a betűméret 0,955-szörösére teszi (labelLayout: 1,25 / 2 + 0,33), a
        // HTML-sor a betűtípus saját felső kiterjedése szerint – betűtípusonként (és böngészőnként) más. Betűtípusonként
        // egyszer megmérjük (egy 0 magas elem a sor alapvonalán), és a sort a felső margóval toljuk el (a következő sor a
        // margójában visszakapja). Pozicionálás (position: relative) nem lehet: a Safari a foreignObjectben a pozicionált
        // elemet nem a helyén rajzolja (a szöveg eltűnik).
        let previous = Math.min(0, made.top);
        made.rows.forEach((row, index) => {
          const span = spans[index];
          if (!span?.style) return;
          const key = (row.code ? "mono" : source ? "source" : el.style.fontFamily) + (row.weight >= 700 ? "|b" : "");
          let ratio = baselineRatios.get(key);
          if (ratio == null && typeof document !== "undefined" && el.isConnected && span.offsetWidth) {
            const probe = document.createElement("i");
            probe.style.cssText = "display:inline-block;width:0;height:0;vertical-align:baseline";
            span.insertBefore(probe, span.firstChild);
            const box = span.getBoundingClientRect(), scale = box.width / span.offsetWidth;
            const measured = ((probe.getBoundingClientRect().bottom - box.top) / scale - row.size * (1.25 / 2 + 0.33)) / row.size;
            probe.remove();
            if (Number.isFinite(measured) && Math.abs(measured) < 0.5) baselineRatios.set(key, ratio = measured);
          }
          const shift = (ratio ?? 0) * row.size;
          if (shift || previous) span.style.marginTop = (row.gap - shift + previous).toFixed(2) + "px";
          previous = shift;
        });
        codeEdit.nodes = null;
        return;
      }
      renderCodeLines();
      codeEdit.nodes = null;
    };
    // Fájl szerkesztése: soronként egy blokkelem (app.css .code-line), a sor szövegével és a záró sortöréssel – az utolsó
    // sor sortörése a szöveg végi jelző. A szöveg és a tördelés így azonos a megjelenítésével (renderFileText).
    // Leütéskor csak az érintett sorok rajzolódnak újra (nagy fájlban a teljes tartalom cseréje leütésenként ~175 ms
    // volt): a régi és az új szöveg közös eleje és vége, valamint a színező szakaszainak összevetése adja, mely sorok
    // változtak (egy nyitott megjegyzés a következő sorokat is átszínezi). A soronkénti felépítés a karakterpozíciók
    // keresését is soron belülire szűkíti (codeOffset, codeLocate).
    // `codeEdit.lines`: {mode, text, tokens, html (formázott markdownnál a sorok HTML-je), starts (a sorok kezdete), parent, els}.
    const codeLineStarts = text => {
      const starts = [0];
      for (let index = text.indexOf("\n"); index >= 0; index = text.indexOf("\n", index + 1)) starts.push(index + 1);
      return starts;
    };
    // Az utolsó sor, amely a pozíciónál vagy előtte kezdődik.
    const codeLineAt = (starts, offset) => {
      let low = 0, high = starts.length - 1;
      while (low < high) { const middle = (low + high + 1) >> 1; if (starts[middle] <= offset) low = middle; else high = middle - 1; }
      return low;
    };
    // Markdown-fájl szerkesztése a formázott nézet betűjével: a színezett forrás, a címsorok (1–6 `#` és szóköz, kódblokkon
    // kívül) sora a szintjének megfelelő méretű elemben (app.css .md-styled .md-h1 … .md-h6), a kódblokk egyenközű.
    // A sortörés az elemeken kívül marad, így a szöveg és a karakterpozíciók változatlanok. Eredmény: a sorok HTML-je.
    function styledMarkdownLines(text, starts) {
      const tokens = highlightTokens(text, "md") ?? [];
      let fence = false;
      return starts.map((from, index) => {
        const to = index + 1 < starts.length ? starts[index + 1] - 1 : text.length, line = text.slice(from, to);
        const fenceLine = /^ {0,3}(```|~~~)/.test(line);
        if (fenceLine) fence = !fence;
        const level = fence || fenceLine ? 0 : line.match(/^ {0,3}(#{1,6})(?=[ \t]|$)/)?.[1].length ?? 0;
        const inner = tokensHTML(text, tokens, from, to);
        return level ? '<span class="md-h md-h' + level + '">' + inner + "</span>" : fence || fenceLine ? '<span class="md-code">' + inner + "</span>" : inner;
      });
    }
    function renderCodeLines() {
      const el = codeEdit.el, text = codeEdit.text, starts = codeLineStarts(text);
      const mode = el.classList?.contains("md-styled") ? "styled" : codeEdit.coloured ? "coloured" : "plain";
      const tokens = mode === "coloured" ? highlightTokens(text, codeEdit.ext) ?? [] : [];
      const html = mode === "styled" ? styledMarkdownLines(text, starts) : null;
      const lineEnd = index => index + 1 < starts.length ? starts[index + 1] - 1 : text.length;
      // Kódfájlnál soronként egy `<code>` elem: a sor dobozát (sormagasság, alapvonal) így ugyanaz a `<pre>` és `<code>`
      // páros adja, mint a megjelenítésben, ahol a teljes szöveg egy `<code>` elemben áll (a `<code>` betűje kisebb lehet).
      const lineHTML = index => {
        const inner = (html ? html[index] : tokensHTML(text, tokens, starts[index], lineEnd(index))) + "\n";
        return codeEdit.code ? "<code>" + inner + "</code>" : inner;
      };
      const shown = codeEdit.lines;
      if (!shown || shown.mode !== mode || !shown.parent.isConnected || !el.contains(shown.parent)) {
        // Első rajzolás (vagy a nézet módja változott, vagy a böngésző írt a tartalomba): a teljes tartalom.
        const body = starts.map((_, index) => '<span class="code-line">' + lineHTML(index) + "</span>").join("");
        el.innerHTML = body;
        codeEdit.lines = {mode, text, tokens, html, starts, parent: el, els: [...el.children]};
        return;
      }
      const old = shown.text, delta = text.length - old.length;
      // A változatlan közös eleje és vége.
      let prefix = 0;
      const shorter = Math.min(old.length, text.length);
      while (prefix < shorter && old.charCodeAt(prefix) === text.charCodeAt(prefix)) prefix++;
      let suffix = 0;
      while (suffix < shorter - prefix && old.charCodeAt(old.length - 1 - suffix) === text.charCodeAt(text.length - 1 - suffix)) suffix++;
      // Az új szöveg érintett része [from, to): a cserélt rész, és ahol a színező szakaszai eltérnek.
      let from = prefix, to = text.length - suffix, limit = null;
      if (mode === "coloured") {
        const before = shown.tokens, same = (a, b, shift) => a.kind === b.kind && a.start + shift === b.start && a.end + shift === b.end;
        let front = 0;
        while (front < before.length && front < tokens.length && before[front].end <= prefix && same(before[front], tokens[front], 0)) front++;
        if (front < before.length) from = Math.min(from, before[front].start);
        if (front < tokens.length) from = Math.min(from, tokens[front].start);
        let oldBack = before.length - 1, newBack = tokens.length - 1;
        while (oldBack >= front && newBack >= front && before[oldBack].start >= old.length - suffix && same(before[oldBack], tokens[newBack], delta)) { oldBack--; newBack--; }
        if (oldBack >= front) to = Math.max(to, before[oldBack].end + delta);
        if (newBack >= front) to = Math.max(to, tokens[newBack].end);
        // A színezés határán (colouredLimit) átlépő szakaszok színe megváltozik: ezek sorai külön (a szerkesztés helyétől
        // a határig tartó szakasz nem változott).
        if (delta) {
          const low = Math.min(colouredLimit, colouredLimit + delta), high = Math.max(colouredLimit, colouredLimit + delta);
          for (const token of tokens) {
            if (token.start >= high) break;
            if (token.start >= low) limit = limit ? [Math.min(limit[0], token.start), Math.max(limit[1], token.end)] : [token.start, token.end];
          }
        }
      }
      from = Math.max(0, Math.min(from, text.length));
      to = Math.max(from, Math.min(to, text.length));
      const first = codeLineAt(starts, from);
      let last = codeLineAt(starts, to), oldLast = codeLineAt(shown.starts, Math.max(0, to - delta));
      if (html) {
        // Formázott markdown: egy kódblokk nyitása a következő sorokat is átformázza – a sorok HTML-jét is összevetjük.
        const count = starts.length - shown.starts.length;
        while (last + 1 < starts.length && html[last + 1] !== shown.html[last + 1 - count]) { last++; oldLast++; }
      }
      // Az új szöveg [first, last] sorai a régi [first, oldLast] sorai helyére.
      const replaceLines = (first, last, oldLast) => {
        const fresh = document.createElement("template");
        let markup = "";
        for (let index = first; index <= last; index++) markup += '<span class="code-line">' + lineHTML(index) + "</span>";
        fresh.innerHTML = markup;
        const els = [...fresh.content.children], next = shown.els[oldLast + 1] ?? null;
        for (let index = first; index <= oldLast; index++) shown.els[index].remove();
        shown.parent.insertBefore(fresh.content, next);
        shown.els.splice(first, oldLast - first + 1, ...els);
      };
      replaceLines(first, last, oldLast);
      if (limit) {
        // A határ sorai a változatlan részben vannak: a sorok száma ott nem változik, egy az egyben cserélhetők
        // (a már újrarajzolt sorok kimaradnak).
        let low = codeLineAt(starts, Math.min(limit[0], text.length)), high = codeLineAt(starts, Math.min(limit[1], text.length));
        if (low >= first && low <= last) low = last + 1;
        if (high >= first && high <= last) high = first - 1;
        if (low <= high) replaceLines(low, high, high);
      }
      Object.assign(shown, {text, tokens, html, starts});
    }
    function commitCodeEdit() {
      const current = nodeMap.value.get(codeEdit.id);
      if (codeEdit.box) {
        if (!current || held.value !== codeEdit.id || (current.text ?? "") === codeEdit.text) return;
        editingField = true;
        current.text = codeEdit.text;
        modified();
        return;
      }
      if (current?.file && held.value === codeEdit.id) editFileText(current, codeEdit.text);
    }
    // A [start, end) rész cseréje; `kind`: az egymást követő azonos fajtájú (0,7 mp-en belüli) módosítások egy
    // visszavonási lépést adnak.
    // `selection`: az új kijelölés [eleje, vége] (alapból a beszúrt szöveg után áll a kurzor).
    function replaceCode(start, end, insert, kind, selection) {
      const now = performance.now();
      if (kind !== codeEdit.kind || now - codeEdit.stamp > 700 || !codeEdit.undo.length) {
        codeEdit.undo.push({text: codeEdit.text, start, end});
        if (codeEdit.undo.length > 300) codeEdit.undo.shift();
      }
      codeEdit.kind = kind;
      codeEdit.stamp = now;
      codeEdit.redo.length = 0;
      codeEdit.text = codeEdit.text.slice(0, start) + insert + codeEdit.text.slice(end);
      renderCodeEdit();
      if (selection) setCodeSelection(selection[0], selection[1]);
      else setCodeSelection(start + insert.length);
      commitCodeEdit();
    }
    function stepCodeHistory(forward) {
      const from = forward ? codeEdit.redo : codeEdit.undo, to = forward ? codeEdit.undo : codeEdit.redo;
      const entry = from.pop();
      if (!entry) return;
      const [start, end] = codeSelection();
      to.push({text: codeEdit.text, start, end});
      codeEdit.text = entry.text;
      codeEdit.kind = null;
      renderCodeEdit();
      setCodeSelection(Math.min(entry.start, codeEdit.text.length), Math.min(entry.end, codeEdit.text.length));
      commitCodeEdit();
    }
    // A DOM-ból visszaolvasott szöveg (összetett bevitel vége, vagy el nem fogható bevitel után).
    function resyncCodeEdit() {
      codeEdit.nodes = null;
      codeEdit.lines = null;   // a böngésző írt a tartalomba: a következő rajzolás teljes
      const raw = codeEdit.el.textContent.replace(/\r\n?/g, "\n"), text = raw.endsWith("\n") ? raw.slice(0, -1) : raw;
      const selection = window.getSelection();
      let caret = text.length;
      if (selection.rangeCount && codeEdit.el.contains(selection.anchorNode)) {
        const range = document.createRange();
        range.selectNodeContents(codeEdit.el);
        range.setEnd(selection.focusNode, selection.focusOffset);
        caret = Math.min(range.toString().length, text.length);
      }
      if (text !== codeEdit.text) {
        codeEdit.undo.push({text: codeEdit.text, start: caret, end: caret});
        codeEdit.redo.length = 0;
        codeEdit.kind = null;
        codeEdit.text = text;
        commitCodeEdit();
      }
      renderCodeEdit();
      setCodeSelection(caret);
    }
    const plainClip = text => text.replace(/\r\n?/g, "\n");
    function codeBeforeInput(event) {
      const type = event.inputType ?? "";
      // Összetett bevitel: nem fogható el; a végén a DOM-ból olvassuk vissza (compositionend).
      if (codeEdit.composing || event.isComposing || type.includes("Composition")) return;
      event.preventDefault();
      if (type.startsWith("format")) return;
      if (type === "historyUndo" || type === "historyRedo") { stepCodeHistory(type === "historyRedo"); return; }
      let [start, end] = codeSelection();
      const target = event.getTargetRanges?.()[0];
      if (target) {
        start = codeOffset(target.startContainer, target.startOffset);
        end = codeOffset(target.endContainer, target.endOffset);
      }
      const text = codeEdit.text;
      if (type.startsWith("delete")) {
        if (start === end) {
          // Nincs megadott tartomány: egy karakter (helyettesítő párnál kettő kódegység).
          const pair = index => index >= 0 && index + 1 < text.length && /[\uD800-\uDBFF]/.test(text[index]) && /[\uDC00-\uDFFF]/.test(text[index + 1]);
          if (type.includes("Forward")) end = Math.min(text.length, end + (pair(end) ? 2 : 1));
          else start = Math.max(0, start - (pair(start - 2) ? 2 : 1));
        }
        if (start !== end) replaceCode(start, end, "", "delete");
        return;
      }
      if (type === "insertParagraph" || type === "insertLineBreak") {
        // Kódfájlban az új sor az előző sor behúzásával kezdődik.
        const indent = codeEdit.code ? /^[ \t]*/.exec(text.slice(0, start).split("\n").pop())[0] : "";
        replaceCode(start, end, "\n" + indent, "break");
        return;
      }
      const data = event.data ?? event.dataTransfer?.getData("text/plain") ?? "";
      if (data || start !== end) replaceCode(start, end, plainClip(data), type === "insertText" ? "type" : "insert");
    }
    // Fel / le nyíl: a kurzor a fölötte / alatta álló (megjelenített) sorba kerül, a sor elején megjegyzett vízszintes
    // helyhez legközelebb. A böngésző saját függőleges léptetése a foreignObject-ben (Safari) a sor helyét tévesen
    // méri, a kurzor ugrált; itt a karakterpozíciók saját mérése (codeCaretRect) dönt, mint az egérkattintásnál.
    function moveCodeLine(up, extend) {
      const [anchor, focus] = codeSelectionEnds(), [start, end] = codeSelection();
      const from = extend ? focus : up ? start : end, length = codeEdit.text.length;
      const rect = offset => codeCaretRect(offset) ?? {x: 0, top: 0, bottom: 0};
      const caret = rect(from), x = codeEdit.goalX ?? caret.x;
      let target;
      if (up) {
        // A kurzor sorának első pozíciója; előtte az előző sor utolsó pozíciója áll.
        let low = 0, high = from;
        while (low < high) { const middle = (low + high) >> 1; if (rect(middle).top >= caret.top - 1) high = middle; else low = middle + 1; }
        target = low === 0 ? 0 : codeOffsetAt({x, y: rect(low - 1).top + 1});
      } else {
        // A következő sor első pozíciója.
        let low = from + 1, high = length + 1;
        while (low < high) { const middle = (low + high) >> 1; if (rect(middle).top > caret.top + 1) high = middle; else low = middle + 1; }
        target = low > length ? length : codeOffsetAt({x, y: rect(low).top + 1});
      }
      setCodeSelection(extend ? anchor : target, target);
      codeEdit.goalX = x;
      codeEdit.kind = null;
    }
    function codeEditKey(event) {
      event.stopPropagation();
      if (event.key === "Escape") { event.preventDefault(); stopTextEdit(); return; }
      if (event.isComposing) return;
      // Doboz szövege: az Enter befejezi és elfogadja az írást, a Shift + Enter új sort kezd (mint a megjegyzésnél és a
      // feliratoknál); fájl szerkesztésekor az Enter új sor.
      if (codeEdit.box && event.key === "Enter" && !event.shiftKey && !event.altKey && !event.metaKey && !event.ctrlKey) { event.preventDefault(); stopTextEdit(); return; }
      const command = event.metaKey || event.ctrlKey, key = event.key.toLowerCase();
      if ((event.key === "ArrowUp" || event.key === "ArrowDown") && !command && !event.altKey) {
        event.preventDefault();
        moveCodeLine(event.key === "ArrowUp", event.shiftKey);
        return;
      }
      if (!["Shift", "Meta", "Control", "Alt"].includes(event.key)) codeEdit.goalX = null;
      if (command && !event.altKey && (key === "z" || key === "y")) {
        event.preventDefault();
        stepCodeHistory(key === "y" || event.shiftKey);
      } else if (event.key === "Tab" && codeEdit.code && !command && !event.altKey) {
        // Tab: behúzás (több soros kijelölésnél minden sor), Shift + Tab: a sorok behúzásának csökkentése (text-indent.js).
        event.preventDefault();
        const [start, end] = codeSelection();
        const change = indentLines(codeEdit.text, start, end, event.shiftKey);
        if (change) replaceCode(change.from, change.to, change.insert, "indent", change.selection);
      }
    }
    // .md fájl külön ablakban (`?md=<doboz>`, md-window.js; docs/md-kulso-szerkeszto-plan.md): a menüből mindig, 1000 sor
    // fölött ajánlva. A cím megosztható: aki a lapot olvashatja, a GitHub-nézetet látja tartalomjegyzékkel.
    const markdownFile = node => /\.(md|markdown)$/i.test(node.file?.filename ?? node.file?.asset ?? "");
    const markdownWindowLines = 1000;
    function openFileWindow(node, kind) {
      transfer(async () => {
        if (dirty.value && !readOnly) await save();
        // Ugyanebben a lapon (2026-12-07): új lapon a „Vissza a lapra” egy második szerkesztő-klienst nyitott ugyanazzal a
        // felhasználóval, és az első lap kijelölése (másik kliensé) zárolta a dobozt.
        location.assign(pageAddress + (pageAddress.includes("?") ? "&" : "?") + kind + "=" + encodeURIComponent(node.id));
      });
    }
    function markdownWindowButton(node, text) {
      const lines = text ? text.split("\n").length : 0;
      return h("div", {class: "stack"}, [
        lines > markdownWindowLines ? h("p", {class: "muted"}, "Hosszú fájl (" + lines.toLocaleString("hu-HU") + " sor): kényelmesebb teljes oldalon, tartalomjegyzékkel.") : null,
        button("Megnyitás teljes oldalon", () => openFileWindow(node, "md"),
          {symbol: "file", title: "GitHub-nézet tartalomjegyzékkel" + (readOnly || isCommonFile(node.file) ? "" : ", mellette a forrás szerkesztése") + "; a cím megosztható"}),
      ]);
    }
    // `box`: a doboz saját szövege (nem fájl).
    function renderTextEditor(node, text, box = false) {
      const stop = e => e.stopPropagation();
      const ext = box ? "md" : (node.file.filename ?? "").split(".").pop().toLowerCase();
      // A doboz szövege és a .md fájl forrásnézetben szerkeszthető: egyenközű
      // betű, egyforma méret, a markdown-jelek és a kiemelt részek színezve (Public/highlight/markdown.js), balra zárva.
      const markdown = box || ext === "md" || ext === "markdown";
      const code = !box && node.type === "code", coloured = (code && supportsHighlight(ext)) || markdown;
      // Kódfájl és sima szöveg: ugyanazok az osztályok, mint megjelenítéskor (renderFileText), a betű és a tördelés nem változik.
      // Doboz szövege: a betűt a renderCodeEdit állítja (a megjelenítésé). Markdown-fájl: a formázott nézet betűjével és
      // méretével, a címsorok sora nagyobb (app.css .md-styled), a „Markdown forrásnézetben” beállításnál egyenközű.
      const look = box ? "node-box-input" : code ? "node-code" : markdown ? (markdownSource.value ? "node-plain md-source" : "node-plain md-styled")
        : ["node-plain", {"justified-text": node.justified}];
      // Doboz szövege: a megjelenítés színe; a forrásnézet betűje egyenközű, a szöveg balra zárt, nagybetűsítés nélkül.
      const style = box ? {color: boxInk(node), textAlign: "left"} : undefined;
      // A tartalmat nem a Vue rajzolja (nincs gyermek és innerHTML tulajdonság): újrarajzoláskor a kurzor a helyén marad.
      return h("pre", {key: "edit-text", class: [look, "node-code-input"], style, contenteditable: "plaintext-only", role: "textbox", "aria-multiline": "true",
        "aria-label": box ? "Doboz szövege" : "Fájl tartalma", spellcheck: !code, autocapitalize: "off", autocorrect: "off",
        onBeforeinput: codeBeforeInput,
        onInput: () => { if (!codeEdit.composing) resyncCodeEdit(); },
        onCompositionstart: () => { codeEdit.composing = true; },
        onCompositionend: () => { codeEdit.composing = false; resyncCodeEdit(); },
        onKeydown: codeEditKey,
        onPaste: event => {
          event.stopPropagation(); event.preventDefault();
          const [start, end] = codeSelection(), data = plainClip(event.clipboardData?.getData("text/plain") ?? "");
          if (data || start !== end) replaceCode(start, end, data, "insert");
        },
        onCut: event => {
          event.stopPropagation(); event.preventDefault();
          const [start, end] = codeSelection();
          if (start === end) return;
          event.clipboardData?.setData("text/plain", codeEdit.text.slice(start, end));
          replaceCode(start, end, "", "insert");
        },
        onCopy: event => {
          event.stopPropagation(); event.preventDefault();
          const [start, end] = codeSelection();
          event.clipboardData?.setData("text/plain", codeEdit.text.slice(start, end));
        },
        onDrop: event => { event.stopPropagation(); event.preventDefault(); },
        onPointerdown: codePointerDown, onPointermove: codePointerMove, onPointerup: codePointerUp, onPointercancel: codePointerUp,
        onMousedown: stop, onTouchstart: stop, onClick: stop, onDblclick: stop, onContextmenu: stop,
        // A billentyűzettel mozgatott kurzor után a doboz görgetését is mi igazítjuk (a böngészőé itt nem megbízható).
        onKeyup: event => {
          if (!codeEdit.el) return;
          codeEdit.caret = codeSelectionEnds();
          if (/^(Arrow|Page|Home|End)/.test(event.key)) revealCodeCaret(codeEdit.caret[1]);
        },
        onVnodeMounted: ({el}) => {
          Object.assign(codeEdit, {el, id: node.id, ext, code, coloured, box, text, nodes: null, lines: null, undo: [], redo: [], kind: null, stamp: 0, composing: false, goalX: null,
            grow: box && growNext === node.id, growLeft: node.position.x - node.width / 2, growWidth: node.width});
          growNext = null;
          renderCodeEdit();
          el.focus({preventScroll: true});
          // Dupla kattintással nyitva: a kurzor a kattintás helyére kerül, és egy gyors harmadik kattintás a teljes szöveget
          // jelöli ki (codePointerDown). Más úton (új doboz, menü): doboz szövegénél a teljes szöveg kijelölve (a gépelés
          // felülírja), fájlnál a kurzor az elején.
          const entry = entryPoint?.id === node.id ? entryPoint : null;
          entryPoint = null;
          const point = entry && codePoint(entry);
          let offset = null;
          try { offset = point ? codeOffsetAt(point) : null; } catch { offset = null; }   // mérhetetlen (pl. nem böngésző)
          if (offset != null) {
            setCodeSelection(offset, undefined, false);
            Object.assign(codeDrag, {pointer: null, at: performance.now(), x: entry.clientX, y: entry.clientY, clicks: 2});
          } else setCodeSelection(0, box ? text.length : 0, false);
        },
        onVnodeBeforeUnmount: () => { codeEdit.el = null; codeEdit.id = null; },
      });
    }
    // A doboz szövegének szerkesztője a szöveg helyén (a megjelenített `<text>` helyett, nem fölötte).
    function renderBoxEditor(node) {
      const area = boxEditArea(node);
      return htmlFrame({key: "box-edit", class: "box-edit", x: area.x, y: area.y, width: area.width, height: Math.max(area.height, 20)},
        [h("div", {class: "box-edit-scroll"}, [renderTextEditor(node, node.text ?? "", true)])]);
    }
    // Táblázat doboz (docs/EXCEL.md): olvasó nézet a fájl szövegéből, szerkesztési mód a TableEditor vezérlővel.
    // A mentés a szövegfájlokéval azonos (editFileText); a tárolt értéket a szerver számolja újra.
    const tableEdit = shallowRef(null);      // {id, editor}
    const tableTick = ref(0);
    const tableFocus = ref(false);
    const parsedTables = new Map();
    let revealedCell = null;

    // Önálló táblázat (.tntable). Fájlból (CSV, később xls) csak import készül, a fájllal nincs kapcsolat (docs/EXCEL.md).
    function tableDocument(text) {
      if (text == null) return null;
      if (parsedTables.has(text)) return parsedTables.get(text);
      let doc;
      try { doc = decodeTable(text); } catch { doc = null; }
      if (parsedTables.size > 50) parsedTables.clear();
      parsedTables.set(text, doc);
      return doc;
    }

    const tableOf = node => tableEdit.value?.id === node.id ? tableEdit.value.editor.doc : tableDocument(fileTexts.value.get(fileTextKey(node)));
    const isGrid = node => node?.type === "table" || node?.type === "csv";

    // Önálló CSV a vásznon: a cellái közvetlenül szerkeszthetők (kijelölés, törlés, átírás), formázás és képletek nélkül.
    // A szerkesztő egy ideiglenes táblázatdokumentumon dolgozik; mentéskor a fájl CSV-szövege áll elő belőle, az eredeti
    // elválasztóval, sorvégekkel és soronkénti mezőszámmal (az érintetlen sorok alakja nem változik).
    function csvDocument(text, node) {
      const separator = detectSeparator(text, (node.file.filename ?? "").split(".").pop().toLowerCase());
      const parsed = parseCSVRows(text, separator);
      const cols = Math.max(1, ...parsed.rows.map(row => row.length));
      if (parsed.rows.length > tableLimits.maxRows || cols > tableLimits.maxCols) return null;
      const doc = {size: {rows: Math.max(1, parsed.rows.length), cols}, grid: true, styles: [{}], cells: {}, cols: {}, header: {rows: 1, cols: 0}};
      const widths = Array(cols).fill(0);
      parsed.rows.forEach((row, r) => row.forEach((value, c) => {
        if (value !== "") doc.cells[cellName(r, c)] = {v: value};
        if (r < 300) widths[c] = Math.max(widths[c], textWidth(value, 13));
      }));
      widths.forEach((width, c) => { doc.cols[columnName(c)] = {w: Math.round(limit(width + 20, 48, 420))}; });
      return {doc, separator, newline: parsed.newline, trailing: parsed.trailing, lengths: parsed.rows.map(row => row.length)};
    }
    function csvText(doc, source) {
      const rows = [];
      for (let r = 0; r < doc.size.rows; r++) {
        const row = [];
        let used = source.lengths[r] ?? 0;
        for (let c = 0; c < doc.size.cols; c++) {
          const value = doc.cells[cellName(r, c)]?.v;
          row.push(value == null ? "" : String(value));
          if (value != null && value !== "") used = Math.max(used, c + 1);
        }
        rows.push(row.slice(0, used));
      }
      while (rows.length > source.lengths.length && !rows.at(-1).length) rows.pop();
      return writeCSVRows(rows, source.separator, source);
    }

    // A doboz egy eleme a doboz csoportjában vagy a HTML-rétegében (NodeHtml).
    function nodePart(id, selector) {
      const escaped = CSS.escape(id), root = canvas.value;
      return root?.querySelector?.('[data-node="' + escaped + '"] ' + selector) ?? root?.querySelector?.('[data-node-part="' + escaped + '"] ' + selector) ?? null;
    }
    // A doboz elemei: a csoportja és (HTML-tartalmú doboznál) a HTML-rétege és felső rétege.
    const nodeRoots = id => [...(canvas.value?.querySelectorAll?.('[data-node="' + CSS.escape(id) + '"], [data-node-part="' + CSS.escape(id) + '"]') ?? [])];
    const fileNote = id => nodePart(id, ".node-note");
    // Az olvasó nézetben (duplán) kattintott cella: sor, oszlop és a cella helye a táblázaton belül – találatvizsgálattal,
    // a pont alatti cella ennek a doboznak az olvasó nézetében (a fölötte álló, egeret nem fogó elemek, pl. az átadás
    // képe alatt is: elementsFromPoint). A mutatót a doboz fogja el, ezért nem az esemény célpontja számít.
    function clickedCell(event, node) {
      const cell = document.elementsFromPoint(event.clientX, event.clientY).map(el => el.closest?.("td, th"))
        .find(cell => cell && cell.closest("[data-node-part]")?.dataset.nodePart === node.id && !cell.closest("[data-table-editor]"));
      return cell ? cellOf(cell) : null;
    }
    function cellOf(cell) {
      const row = cell.parentElement;
      // CSV: a nézet kihagyja az üres sorokat, a sor fájlbeli száma a data-row attribútumban van.
      const index = row?.dataset.row === undefined ? row?.rowIndex : Number(row.dataset.row);
      // A nagy CSV (renderVirtualCSV) cellái a valódi oszlopszámukat viszik (data-col): elöl kitöltő oszlop állhat.
      const column = cell?.dataset.col !== undefined ? Number(cell.dataset.col) : cell?.classList.contains("csv-pad") ? null : cell?.cellIndex;
      return cell && column != null ? {r: index, c: column, top: cell.offsetTop, left: cell.offsetLeft} : null;
    }

    // `at`: a kattintott cella (clickedCell) – ez nyílik meg szerkesztésre, és a képernyőn a helyén marad.
    // Cella nélkül (panel, menü) a szerkesztő az olvasó nézet görgetési helyzetét veszi át.
    async function startTableEdit(node, at = null) {
      if (readOnly) return;
      if (occupied(node.id) || !online.value) return;
      hideTooltip();
      if (!(await selectNode(node.id))) return;
      const current = nodeMap.value.get(node.id);
      if (current?.file && isCommonFile(current.file)) { problem.value = "A közös könyvtár fájlja csak olvasható."; return; }
      const text = current && fileTexts.value.get(fileTextKey(current));
      let doc, encode = encodeTable;
      const plain = current?.type === "csv";
      if (plain) {
        if (text == null) { problem.value = "A fájl még nem töltődött be."; return; }
        const source = csvDocument(text, current);
        if (!source) { problem.value = "A CSV túl nagy a közvetlen szerkesztéshez (legfeljebb " + tableLimits.maxRows + " sor × " + tableLimits.maxCols + " oszlop)."; return; }
        doc = source.doc;
        encode = next => csvText(next, source);
      } else {
        const stored = current && tableDocument(text);
        if (!stored) { problem.value = "A táblázat még nem töltődött be, vagy hibás."; return; }
        doc = structuredClone(stored);
      }
      const editor = new TableEditor(doc, {plain, onChange: next => {
        const target = nodeMap.value.get(node.id);
        if (target?.file && held.value === node.id) editFileText(target, encode(next), 250);
      }});
      editor.touch = () => { editor.version++; tableTick.value++; };
      const note = fileNote(node.id);
      const scroll = {top: note?.scrollTop ?? 0, left: note?.scrollLeft ?? 0};
      if (at && at.r >= 0 && at.c >= 0) {
        const r = Math.min(at.r, doc.size.rows - 1), c = Math.min(at.c, doc.size.cols - 1);
        editor.active = {r, c};
        editor.anchor = {r, c};
        editor.startDraft();
      }
      // A szerkesztő rácsa pontosan az olvasó nézet helyén áll (ugyanaz a belső térköz, betű és görgetés; a fejlécsávok
      // és a képletsor a dobozon kívül, app.css „Táblázat szerkesztése”): a görgetés változatlanul átvehető, semmi sem ugrik.
      // „Tartalom a dobozhoz”: a teljes táblázat befér, nincs görgetés.
      const fitted = fittedTable(current);
      editor.scrollTop = fitted ? 0 : scroll.top;
      editor.scrollLeft = fitted ? 0 : scroll.left;
      revealedCell = null;
      tableFocus.value = true;
      tableEdit.value = {id: node.id, editor};
    }

    function stopTableEdit() {
      const active = tableEdit.value;
      if (!active) return;
      active.editor.commitDraft();
      // Az olvasó nézet ott folytatódik, ahol a szerkesztő állt.
      const scroller = fileNote(active.id)?.querySelector(".tn-table-scroll");
      const position = scroller && {top: scroller.scrollTop, left: scroller.scrollLeft};
      tableEdit.value = null;
      tableFocus.value = false;
      if (position) nextTick(() => {
        const note = fileNote(active.id);
        if (note) { note.scrollTop = position.top; note.scrollLeft = position.left; }
      });
    }

    watch(held, id => { if (tableEdit.value && tableEdit.value.id !== id) stopTableEdit(); });
    // A saját cellakijelölés a többi résztvevőnek: tartomány, aktív cella, és hogy éppen szerkesztés alatt áll-e.
    let sentCells = null;
    function shareCells() {
      const active = tableEdit.value;
      const editor = active?.editor;
      const mark = editor ? {...editor.sel, r: editor.active.r, c: editor.active.c, editing: editor.draft != null} : null;
      const key = mark ? active.id + JSON.stringify(mark) : null;
      if (key === sentCells) return;
      const node = active?.id ?? sentCells?.slice(0, sentCells.indexOf("{"));
      sentCells = key;
      if (node) live.cells(node, mark);
    }
    watch([tableTick, tableEdit], shareCells);
    // Akinek a dobozát már senki nem fogja, annak a kijelölése sem látszik tovább.
    watch(peers, () => { for (const id of [...peerCells.keys()]) if (!occupied(id)) peerCells.delete(id); });
    watch(tableTick, () => nextTick(() => {
      tableFocus.value = false;
      const editor = tableEdit.value?.editor;
      if (!editor) return;
      const key = editor.active.r + ":" + editor.active.c;
      if (key !== revealedCell) { revealedCell = key; revealActive(mount, editor); }
    }));

    // Panelről végzett módosítás (név, fejlécsor, rács).
    function modifyTable(node, update) {
      if (tableEdit.value?.id === node.id) {
        const editor = tableEdit.value.editor;
        editor.record();
        update(editor.doc);
        editor.changed([]);
        return;
      }
      const doc = tableDocument(fileTexts.value.get(fileTextKey(node)));
      if (!doc || held.value !== node.id) return;
      const next = structuredClone(doc);
      update(next);
      editFileText(node, encodeTable(next));
    }

    // Fájl választása a projektből: saját lapon a melléklet tartalmából, máshonnan letöltve készül a független táblázat.
    // `target`: újraimportálás meglévő táblázatba ({into, mode}). Visszaadja a szerver válaszát, vagy null-t (Mégse).
    async function tableFromProject(target) {
      const choice = await openFileBrowser(path, csrf);
      if (!choice || choice.kind !== "file") return null;
      if (!importableExtensions.has(extensionOf(choice.name))) throw Error("Ebből a fájltípusból még nem készíthető táblázat (első körben: CSV, TSV).");
      const own = folder.split("/").slice(1).map(decodeURIComponent).join("/");
      if (!choice.common && choice.source === own) return tableFromSource(path, csrf, choice.asset ?? choice.name, target);
      const sheet = choice.common ? "" : [choice.project, ...(choice.source ? choice.source.split("/").map(encodeURIComponent) : [])].join("/");
      const url = choice.common ? fileURL("", {source: choice.source, asset: choice.asset ?? choice.name}) : assetURL(sheet, choice.asset ?? choice.name);
      const blob = await (await checked(await fetch(url))).blob();
      return tableFromUpload(path, csrf, blob, choice.name, target);
    }

    // Tartalom cseréje fájlból (docs/EXCEL.md 7. fejezet): részleges (adatcsere, a formázás marad) vagy teljes csere.
    // A táblázat doboza, helye és azonosítója marad; a fájllal utána sincs kapcsolat.
    async function reimportTable(node) {
      const choice = await askReimport();
      if (!choice || !online.value) return;
      if (!(await selectNode(node.id))) return;
      stopTableEdit();
      const target = {into: node.file.asset, mode: choice.mode};
      let result;
      if (choice.source === "upload") {
        if (!importableExtensions.has(extensionOf(choice.file.name))) throw Error("Most CSV és TSV fájlból lehet importálni.");
        result = await tableFromUpload(path, csrf, choice.file, choice.file.name, target);
      } else result = await tableFromProject(target);
      if (!result) return;
      const current = nodeMap.value.get(node.id);
      if (current && held.value === current.id) updateItem(current, "file", {...current.file, rev: latestRev(current.file) + 1});
      if (result.truncated) problem.value = "A fájl túl nagy volt; a korlát (1000 sor × 100 oszlop) fölötti rész kimaradt.";
    }

    // Új táblázat doboz: üres, vagy egy fájl (CSV, TSV) tartalmából – utána a fájl és a táblázat független.
    async function newTable(position) {
      const choice = await askNewTable();
      if (!choice || !online.value) return;
      let result;
      if (choice.mode === "empty") result = await createEmptyTable(path, csrf);
      else if (choice.mode === "upload") {
        if (!importableExtensions.has(extensionOf(choice.file.name))) throw Error("Ebből a fájltípusból még nem készíthető táblázat (első körben: CSV, TSV).");
        result = await tableFromUpload(path, csrf, choice.file, choice.file.name);
      } else {
        result = await tableFromProject();
        if (!result) return;
      }
      addNode(position, tableBoxProperties(result));
      if (result.truncated) problem.value = "A táblázat túl nagy volt; a korlát (1000 sor × 100 oszlop) fölötti rész kimaradt.";
    }

    // A doboz átméretezése a tartalom tényleges méretére. Táblázat, CSV: a kirajzolt táblázat mérete. Szöveg- és
    // kódfájl: a leghosszabb sor tördelés nélküli szélessége és a teljes magasság; ha a szélesség a legnagyobb
    // dobozméretbe ütközik, a magasság az ott tördelt szövegé. Formázott (.md) szövegnél a szélesség marad, csak a
    // magasság igazodik. Szerkesztés közben előbb kilép a szerkesztésből (az olvasó nézet méretét mérjük).
    // A táblázat / CSV teljes kirajzolt mérete (margó nélkül; a doboz legnagyobb mérete és az automatikus méret).
    // Táblázat: az oszlopszélességek és sormagasságok összege + 1 px keret (az olvasó nézet az első `previewRows` sort
    // mutatja, alatta a „… további N sor” felirat); CSV: az olvasó nézet kirajzolt táblája.
    function gridContentSize(node) {
      const editing = tableEdit.value?.id === node.id;
      // CSV: a kis fájl olvasó nézete is a táblázatdokumentum (renderFileText), minden sorral.
      const csvDoc = !editing && node.type === "csv" && (csvParsed.get(node.id)?.rows.length ?? Infinity) <= csvVirtualFrom ? fitDocument(node) : null;
      const doc = editing ? tableEdit.value.editor.doc : node.type === "table" ? tableOf(node) : csvDoc;
      if (doc) {
        // Olvasó nézetben a kirajzolt tábla mérete (nagy betűnél a sor a szöveghez nő, a becslés néhány képponttal eltérhet).
        const drawn = editing ? null : fileNote(node.id)?.querySelector("table.tn-table");
        let height = drawn?.offsetHeight || tableHeight(doc, editing || csvDoc ? Infinity : previewRows, node.fontSize ?? 13) + 1;
        if (!editing && !csvDoc && doc.size.rows > previewRows) {
          const more = fileNote(node.id)?.querySelector(".tn-table-more");
          height += more ? more.offsetHeight + (parseFloat(getComputedStyle(more).marginTop) || 0) : 20;
        }
        return {width: drawn?.offsetWidth || tableWidth(doc) + 1, height};
      }
      const table = fileNote(node.id)?.querySelector("table.node-csv");
      return table?.offsetWidth ? {width: table.offsetWidth, height: table.offsetHeight} : null;
    }
    async function fitBoxToContent(node) {
      if (!(await selectNode(node.id))) return;
      if (tableEdit.value?.id === node.id) { stopTableEdit(); await nextTick(); }
      if (textEdit.value === node.id) { stopTextEdit(); await nextTick(); }
      const note = fileNote(node.id);
      const table = note?.querySelector("table"), content = table ?? note?.firstElementChild;
      const current = nodeMap.value.get(node.id);
      if (!content || !current || held.value !== node.id) return;
      const pixels = (element, ...keys) => { const style = getComputedStyle(element); return keys.reduce((sum, key) => sum + (parseFloat(style[key]) || 0), 0); };
      const frame = note.closest(".node-file");
      const insetX = pixels(note, "paddingLeft", "paddingRight") + pixels(frame, "paddingLeft", "paddingRight") + 2;
      const insetY = pixels(note, "paddingTop", "paddingBottom") + pixels(frame, "paddingTop", "paddingBottom") + 2;
      let width, height;
      const grid = !isGrid(current) ? null : fittedTable(current) ? fitTableSize(current) : gridContentSize(current);
      if (grid) {
        // Táblázat, CSV: a doboz pontosan a táblázat mérete (margó nélkül; igazított táblázatnál 1-es nagyításon); a legnagyobb
        // dobozméreten túl görgethető.
        ({width, height} = grid);
      } else if (table) {
        const more = note.querySelector(".tn-table-more");
        width = table.offsetWidth + insetX;
        height = table.offsetHeight + (more ? more.offsetHeight + pixels(more, "marginTop", "marginBottom") : 0) + insetY;
        // Ha az egyik irányban a tartalom nem fér bele a legnagyobb dobozméretbe, ott görgetősáv marad: a másik irányban
        // a sáv helyét rá kell hagyni, különben az is görgetős lenne.
        const scrollbar = 16;
        if (height > 4096) width += scrollbar;
        if (width > 4096 + scrollbar) height += scrollbar;
      } else {
        // Mérés a tartalom rejtett másolatán (a doboz elrendezését nem mozdítja; a méretek a doboz saját képpontjai).
        const copy = content.cloneNode(true);
        Object.assign(copy.style, {position: "absolute", visibility: "hidden", pointerEvents: "none", left: "0", top: "0", height: "auto", minHeight: "0", maxWidth: "none"});
        // Sortöréssel végződő szöveg: szerkesztéskor a záró üres sor is látszik (oda áll a kurzor); a doboz ennek is
        // helyet hagy, hogy szerkesztésbe lépve ne jelenjen meg görgetősáv.
        if (content.matches("pre") && content.textContent.endsWith("\n")) (copy.querySelector("code") ?? copy).append("\n");
        note.append(copy);
        try {
          // A doboz mérete és a tartalom helye közti különbség a ténylegesen kirajzolt dobozból (keret, belső térközök).
          const padX = pixels(note, "paddingLeft", "paddingRight"), padY = pixels(note, "paddingTop", "paddingBottom");
          const chromeX = current.width - (note.clientWidth - padX), chromeY = current.height - (note.clientHeight - padY);
          if (content.matches("pre")) {
            Object.assign(copy.style, {whiteSpace: "pre", overflowWrap: "normal", width: "max-content"});
            width = Math.min(Math.ceil(copy.offsetWidth) + 1, 4096 - chromeX);
          } else {
            width = note.clientWidth - padX;
          }
          Object.assign(copy.style, {whiteSpace: "", overflowWrap: "", width: width + "px"});
          height = Math.ceil(copy.offsetHeight) + chromeY + 1;
          width += chromeX;
        } finally { copy.remove(); }
      }
      const next = {width: Math.round(limit(width, 64, 4096)), height: Math.round(limit(height, 40, 4096))};
      if (next.width === current.width && next.height === current.height) return;
      // A bal felső sarok a helyén marad.
      current.position = clampPoint({x: current.position.x + (next.width - current.width) / 2, y: current.position.y + (next.height - current.height) / 2});
      current.width = next.width;
      current.height = next.height;
      modified();
    }
    function fitContentButton(node) {
      return tool("fit-content", h("button", {type: "button", class: "button option-icon", ...controlName("Doboz igazítása a tartalom tényleges méretéhez"),
        disabled: !online.value || !!occupied(node.id), onClick: () => transfer(() => fitBoxToContent(node))}, [icon("fit-content")]));
    }

    // Grafikon létrehozása táblázatból: új grafikon a táblázat mellett, adatvonallal bekötve.
    function addChartBox(table, kind = "bar") {
      if (!board.value || !online.value) return;
      finishField();
      const width = 380, height = 260;
      const node = {...makeNode({x: table.position.x + table.width / 2 + width / 2 + 80, y: table.position.y}, "chart"),
        width, height, fontSize: 13, chart: {kind}};
      board.value.nodes.push(node);
      board.value.edges.push({id: id(), source: table.id, target: {node: node.id}, type: "straight", appearance: "plain", labelInLine: true});
      modified();
      openForWriting(node);
    }

    // Megjegyzés szerkesztése a helyén (fájl-, előnézetes és grafikondoboz): maga a doboz alatti megjegyzés írható, egy
    // rétegben – nincs fölé tett, kitöltött hátterű mező. Enter vagy a mező elhagyása ment, Shift + Enter új sor, Esc elveti.
    const editsCommentInPlace = node => (hasComment(node) ? editKey.value === "text" : node.type === "box" && editKey.value === "comment")
      && (!objectPanelOpen.value || forcedInline.value === node.id);
    // A megjegyzés mindig középre zárt (a doboz igazítása csak a doboz saját szövegére vonatkozik).
    function renderComment(node, editing) {
      const alignment = "align-center";
      // Soronként egy blokk (a tördelés a geometry.js commentRows szerint); a sor nem törik tovább, ami nem fér ki, „…”-tal vágva.
      if (!editing) return commentText(node).trim() ? h("footer", {class: "node-comment plain-comment " + alignment},
        visibleComment(node).map(row => h("div", {class: "comment-row"}, row || "\u00a0"))) : null;
      const stop = event => event.stopPropagation();
      let cancelled = false;
      return h("footer", {key: "comment-edit", class: "node-comment comment-edit " + alignment, contenteditable: "plaintext-only", role: "textbox",
        "aria-label": "Megjegyzés", spellcheck: false,
        onPointerdown: stop, onMousedown: stop, onTouchstart: stop, onClick: stop, onDblclick: stop, onContextmenu: stop,
        onKeydown: event => {
          event.stopPropagation();
          if (event.isComposing) return;
          if (event.key === "Enter" && !event.shiftKey) { event.preventDefault(); event.target.blur(); }
          else if (event.key === "Escape") { event.preventDefault(); cancelled = true; event.target.blur(); }
        },
        // Gépelés közben a piszkozat a gépelés ütemében a lapba kerül: a többiek élőben látják (draftInline).
        onInput: event => draftInline(node.id, hasComment(node) ? "text" : "comment", (event.target.innerText ?? "").replace(/\r/g, "").replace(/\n$/, "")),
        onBlur: event => {
          const value = (event.target.innerText ?? "").replace(/\r/g, "").replace(/\n$/, "");
          if (editingObject.value === node.id) { editingObject.value = null; forcedInline.value = null; }
          const target = nodeMap.value.get(node.id);
          const key = target && hasComment(target) ? "text" : "comment";
          if (cancelled) cancelInline(node.id, key);
          else { clearTimeout(inlineTimer); inlineTimer = inlinePending = null; }
          // Sima dobozon a megjegyzés külön mező (`comment`); üresen a mező törlődik.
          if (!cancelled && target && held.value === node.id) {
            if (hasComment(target)) updateItem(target, "text", value);
            else updateItem(target, "comment", value.trim() ? value : undefined);
          }
          if (inlineTyped) { inlineTyped = false; finishField(); }
        },
        onVnodeMounted: ({el}) => {
          el.textContent = inlineDraft.value ?? "";
          el.focus?.({preventScroll: true});
          const selection = window.getSelection?.(), range = document.createRange?.();
          if (selection && range) { range.selectNodeContents(el); selection.removeAllRanges(); selection.addRange(range); }
        },
      });
    }

    // `plain`: háttér nélküli mező a megadott színnel és betűvel (vonal címkéje); a csomópont felirata szintén háttér nélkül.
    function editOverlay(item, x, y, width, height, plain = null) {
      if (editingObject.value !== item.id) return null;
      const key = editKey.value, inline = !objectPanelOpen.value || forcedInline.value === item.id;
      if (!inline && key === "text") return null;
      if (key === "comment" || (key === "text" && hasComment(item))) return null;
      // Többsoros: a doboz szövege és a vonal felirata (Shift+Enter új sor); egysoros: a csomópont címkéje és a nevek.
      const single = !((key === "text" && !isJunction(item)) || key === "label");
      const background = automaticGridColor(paint(item.fill, 2));
      const light = parseInt(background.slice(1,3),16)*.299 + parseInt(background.slice(3,5),16)*.587 + parseInt(background.slice(5),16)*.114 > 150;
      // Csomópont felirata: a mező háttér nélkül, a felirat betűjével és színével, a helyén (balra, a kör mellett).
      const style = plain ? {background: "transparent", padding: "0 2px", ...plain}
        : isJunction(item) ? {background: "transparent", color: paint(item.textColor, 1), textAlign: "left", fontSize: "14px", padding: "0 2px"}
        : {background, color: light ? "#101010" : "white"};
      return htmlFrame({class: "inline-edit", x, y, width, height, "pointer-events": inline ? "all" : "none",
        onPointerdown: e => e.stopPropagation(), onClick: e => e.stopPropagation(), onDblclick: e => e.stopPropagation()}, [
        // Egysoros mező is textarea (sortörés nélkül): Safariban a vásznon álló szerkeszthető <input> fókuszálása a lap
        // méretével nő (p1000: ~50 ms, a textarea-é ~1 ms; az automatikus kitöltés bejárja a környezetét, 2026-12-07).
        h("textarea", {value: inline ? inlineDraft.value : item[key] || "", readonly: !inline, tabindex: inline ? 0 : -1,
          ...(single ? {rows: 1, wrap: "off", class: "single-line"} : {}),
          onInput: e => {
            if (single && /[\r\n]/.test(e.target.value)) {
              const at = e.target.selectionStart;
              e.target.value = e.target.value.replace(/\r?\n|\r/g, " ");
              e.target.setSelectionRange?.(at, at);
            }
            if (!inline) return;
            inlineDraft.value = e.target.value;
            // A doboz szövege, megjegyzése és a vonal felirata gépelés közben is a lapba kerül (draftInline).
            if (key === "text" || key === "label" || key === "comment") draftInline(item.id, key, e.target.value);
          },
          maxlength: single ? 120 : key === "label" ? wireLabelLimit : 100000, style,
          onChange: e => {
            if (!inline) return;
            clearTimeout(inlineTimer);
            inlineTimer = inlinePending = null;
            const target = key === "label" ? edgeMap.value.get(item.id) : nodeMap.value.get(item.id);
            if (!target || (key !== "label" && held.value !== item.id)) return;
            const value = e.target.value;
            updateItem(target, key, value);
          },
          onBlur: () => { if (inline) { editingObject.value = null; forcedInline.value = null; if (inlineTyped) finishField(); } },
          // A mező fókuszvesztés nélkül is megszűnhet (a szerkesztést más zárja le): a gépelés ekkor is lezárul.
          onVnodeBeforeUnmount: () => { if (!inline) return; commitInline(); if (inlineTyped && editingField) finishField(); },
          onVnodeMounted: ({el}) => {
            if (!inline || focusOnMount !== item.id) return;
            focusOnMount = null;
            el.focus?.({preventScroll: true});
            el.select?.();
          },
          onKeydown: e => {
            e.stopPropagation();
            if (e.key === "Enter" && !e.isComposing && (!e.shiftKey || single)) { e.preventDefault(); e.target.blur(); return; }
            // Változatlan mezőben a Ctrl/Cmd+Z (Shift-tel: újra) a lapé: új vonal után a felirat mezője kap fókuszt, és a
            // visszavonás eddig a mezőben maradt, a vonal megmaradt (2026-12-07).
            if ((e.ctrlKey || e.metaKey) && !e.altKey && e.key.toLowerCase() === "z" && !inlineTyped && e.target.value === (item[key] || "")) {
              e.preventDefault(); e.target.blur(); replay(e.shiftKey);
            }
          }})
      ]);
    }
    // A link célja a szerkesztőben: külső / belső cím a worksheetLink szerint, .web mappa prezentációként.
    function linkDestination(link) {
      if (!link) return null;
      if (link.kind === "web") {
        const href = webPresentationURL(path, link.target);
        return href ? {kind: "web", href, preview: href + "_tn-preview"} : null;
      }
      const destination = worksheetLink(link.target, folder);
      if (!destination) return null;
      if (link.kind === "sheet") return {...destination, preview: "/api/thumbnail" + (destination.path ? "/" + destination.path : "")};
      return {...destination, preview: "/api/link-preview?url=" + encodeURIComponent(link.target)};
    }

    // A fájlnév helyben szerkeszthető felirata (a kiterjesztés nélkül): Enter vagy a mező elhagyása átnevez, Esc elveti.
    function renderFileNameEdit(node) {
      const {stem} = fileNameParts(node.file, isImage(node));
      const stop = event => event.stopPropagation();
      let cancelled = false;
      return h("span", {key: "name-edit", class: "node-download node-name-edit", contenteditable: "plaintext-only", role: "textbox",
        "aria-label": "Fájlnév", spellcheck: false,
        onPointerdown: stop, onMousedown: stop, onClick: stop, onDblclick: stop, onContextmenu: stop,
        onKeydown: event => {
          event.stopPropagation();
          if (event.isComposing) return;
          if (event.key === "Enter") { event.preventDefault(); event.target.blur(); }
          else if (event.key === "Escape") { event.preventDefault(); cancelled = true; event.target.blur(); }
        },
        onBlur: event => {
          const name = (event.target.textContent ?? "").replace(/\s+/g, " ").trim();
          nameEdit.value = null;
          const current = nodeMap.value.get(node.id);
          if (!cancelled && current && name && name !== stem) renameFile(current, name);
        },
        onVnodeMounted: ({el}) => {
          el.textContent = stem;
          el.focus?.({preventScroll: true});
          const selection = window.getSelection?.(), range = document.createRange?.();
          if (selection && range) { range.selectNodeContents(el); selection.removeAllRanges(); selection.addRange(range); }
        },
      });
    }
    // Rátakarás jelzése a struktúra-konténer jobb felső sarkában (csak a szerkesztőben); a súgó a rálógó dobozok neve.
    function renderOverlapMark(node, drawn) {
      const names = structureOverlaps.value.get(node.id);
      if (!names) return null;
      const shown = names.slice(0, 6).join(", ") + (names.length > 6 ? " és még " + (names.length - 6) : "");
      return h("g", {key: "overlap", class: "structure-overlap", "data-editor-only": "", transform: "translate(" + (drawn.width / 2 - 14) + " " + (-drawn.height / 2 + 14) + ")"}, [
        h("title", "A konténer más dobozokra lóg rá: " + shown + ". Húzd arrébb, vagy méretezd át / csukd össze."),
        h("circle", {r: 10, fill: "#f5a524", stroke: "#ffffff", "stroke-width": 1.5}),
        h("text", {"text-anchor": "middle", "dominant-baseline": "central", "font-size": 14, "font-weight": 700, fill: "#1b1b1b", "font-family": "system-ui, sans-serif", "pointer-events": "none"}, "!"),
      ]);
    }
    // A doboz neve (docs/node-types.md „Név”): SVG-szöveg a doboz fölött, mindig középre zárva (mint a fájlnév);
    // struktúra-konténernél utána halvány [] / {} jel (Rendering.swift nameSVG).
    function renderBoxName(node, drawn) {
      const layout = nameLayout(drawn, instanceRanks.value.get(node.id) ?? 0);
      if (!layout) return null;
      const [x, anchor] = [0, "middle"];
      const count = layout.lines.length;
      return h("text", {key: "box-name", class: "node-name", "text-anchor": anchor, "font-family": "system-ui, sans-serif",
        "font-size": nameStyle.size, "font-weight": 600, "xml:space": "preserve"}, layout.lines.map((line, index) => {
        const y = -drawn.height / 2 - nameStyle.gap - (count - 1 - index) * nameStyle.line - 4 - layout.lift;
        // Halvány részek: elöl a jel (nameNote), a végén a [] / {} jel (Rendering.swift nameSVG).
        const faint = text => h("tspan", {class: "node-name-marker", opacity: .5, "font-weight": 400}, text);
        const parts = [];
        let rest = line;
        if (index === 0 && layout.note && (rest === layout.note || rest.startsWith(layout.note + " "))) { parts.push(faint(layout.note)); rest = rest.slice(layout.note.length); }
        const marked = index === count - 1 && layout.marker && rest.endsWith(layout.marker) && rest.length >= layout.marker.length;
        parts.push(marked ? rest.slice(0, -layout.marker.length) : rest);
        if (marked) parts.push(faint(layout.marker));
        // Soronkénti szín: ami a sor közepe mögött van (konténer vagy vászon).
        return h("tspan", {x, y, fill: outsideInk(node, node.position.y + y - nameStyle.size * .35)}, parts.length === 1 && typeof parts[0] === "string" ? parts[0] : parts);
      }));
    }
    // A név szerkesztése helyben: a felirat helyén szerkeszthető, tördelődő mező (egy réteg: az SVG-felirat ilyenkor nem
    // látszik). Enter vagy a mező elhagyása menti, Esc elveti; legfeljebb 255 karakter, sortörés nélkül.
    const nameLimit = 255;
    async function startNameEdit(node) {
      if (readOnly) return;
      if (occupied(node.id) || !online.value || !isBox(node)) return;
      hideTooltip();
      finishField();
      if (!(await selectNode(node.id))) return;
      menu.value = null;
      nameEdit.value = node.id;
    }
    function renderBoxNameEdit(node, drawn) {
      const stop = event => event.stopPropagation();
      let cancelled = false;
      const area = 160;
      const lift = drawn.type === "preview" ? previewNameLift : 0;
      return htmlFrame({key: "box-name-edit", class: "box-name-frame", x: -drawn.width / 2, y: -drawn.height / 2 - area - lift, width: drawn.width, height: area}, [
        h("div", {class: "box-name-edit-wrap align-center"}, [
          h("span", {class: "node-name-edit box-name-edit", contenteditable: "plaintext-only", role: "textbox", "aria-label": "Név", spellcheck: false,
            style: {color: outsideInk(node, node.position.y - drawn.height / 2 - nameStyle.gap - 4 - nameStyle.size * .35)},
            onPointerdown: stop, onMousedown: stop, onClick: stop, onDblclick: stop, onContextmenu: stop,
            onKeydown: event => {
              event.stopPropagation();
              if (event.isComposing) return;
              if (event.key === "Enter") { event.preventDefault(); event.target.blur(); }
              else if (event.key === "Escape") { event.preventDefault(); cancelled = true; event.target.blur(); }
            },
            onInput: event => {
              const el = event.target, text = el.textContent ?? "";
              if (text.length > nameLimit || /[\r\n]/.test(text)) {
                el.textContent = text.replace(/[\r\n]+/g, " ").slice(0, nameLimit);
                const selection = window.getSelection?.(), range = document.createRange?.();
                if (selection && range) { range.selectNodeContents(el); range.collapse(false); selection.removeAllRanges(); selection.addRange(range); }
              }
              // A név gépelés közben is a lapba kerül (a többiek élőben látják) – kivéve a fájldobozt (ott a név a fájl
              // neve: félig begépelve nem nevezhető át a fájl a gépelés szünetbeli mentésénél) és az élő adatkapcsolatú
              // struktúrát (ott a név a forrásfájl kulcsa).
              if (!node.file && !toRaw(board.value).nodes.some(item => item.structure)) draftInline(node.id, "name", el.textContent ?? "");
            },
            onBlur: event => {
              const name = (event.target.textContent ?? "").replace(/\s+/g, " ").trim().slice(0, nameLimit);
              if (nameEdit.value === node.id) nameEdit.value = null;
              if (cancelled) cancelInline(node.id, "name");
              else { clearTimeout(inlineTimer); inlineTimer = inlinePending = null; }
              const typed = inlineTyped;
              inlineTyped = false;
              const current = nodeMap.value.get(node.id);
              if (!cancelled && current && name !== (current.name ?? "") && !occupied(current.id)) {
                if (name) current.name = name; else delete current.name;
                modified();
              }
              if (typed) finishField();
            },
            onVnodeMounted: ({el}) => {
              inlineTyped = false;
              el.textContent = node.name ?? "";
              el.focus?.({preventScroll: true});
              const selection = window.getSelection?.(), range = document.createRange?.();
              if (selection && range) { range.selectNodeContents(el); selection.removeAllRanges(); selection.addRange(range); }
            },
          }),
        ]),
      ]);
    }
    function renderFileDownload(node, label = null, classes = "node-download") {
      const filename = nodeName(node);
      const href = isCommonFile(node.file) ? fileURL(path, node.file) : "/api/box-file/" + path + "?id=" + encodeURIComponent(node.id);
      const download = () => transfer(async () => { await enqueue(commit); location.assign(href); });
      return h("button", {type: "button", class: classes, title: filename,
        "aria-label": "Letöltés · " + filename,
        onPointerdown: event => event.stopPropagation(),
        onClick: event => { event.stopPropagation(); if (event.detail === 0 || classes !== "node-download") download(); },
        onDblclick: event => { event.stopPropagation(); download(); },
      }, [icon("package"), label ?? h("span", filename)]);
    }

    // Görgethető tartalom (szövegfájl, CSV, táblázat) egérgörgővel csak a kijelölt dobozban görög; egyébként a görgő a
    // vásznat nagyítja. Ctrl+görgő (csippentés) mindig a vászoné.
    const stopScroll = (e, node) => {
      const el = e.currentTarget;
      if (e.ctrlKey || !(el.scrollHeight > el.clientHeight || el.scrollWidth > el.clientWidth)) return;
      if (selected.value?.kind === "node" && selected.value.id === node.id) e.stopPropagation();
      else e.preventDefault();
    };
    // A görgethető tartalom (pl. CSV) bárhol megfogva mozgatható; csak a görgetősávokon (a tartalom jobb és alsó
    // ~16px-es sávjában, ha van mit görgetni) marad a görgetés. A sáv helye a doboz vászonbeli helyéből jön. A HTML-
    // rétegben (NodeHtml) a böngésző saját sávja Safariban is húzható (2026-12-07): saját sáv nem kell.
    function onScrollbar(e, node, el) {
      if (!el) return false;
      const point = world(e.touches?.[0] ?? e), band = 16;
      // A fájldoboz belső margója; a passzív webdoboz képének nincs `.node-file` kerete (a sáv a doboz szélén áll).
      const frame = el.closest(".node-file"), inset = frame ? parseFloat(getComputedStyle(frame).paddingRight) || 0 : 0;
      const x = point.x - node.position.x, y = point.y - node.position.y;
      const right = node.width / 2 - inset, bottom = node.height / 2 - inset;
      const vertical = el.scrollHeight > el.clientHeight && x >= right - band && x <= right && Math.abs(y) <= bottom;
      const horizontal = el.scrollWidth > el.clientWidth && y >= bottom - band && y <= bottom && Math.abs(x) <= right;
      return vertical || horizontal;
    }
    const scrollbarPress = (e, node) => { if (onScrollbar(e, node, e.currentTarget)) { e.stopPropagation(); if (!e.button) selectOnBar(node, e.currentTarget); } };
    // Bármely görgethető doboz (szöveg- és kódfájl, Markdown, CSV, táblázat, passzív .web) görgetősávjának megfogása a
    // dobozt is kijelöli (a kijelölt doboz kijelölve marad), már a lenyomáskor: a görgetés csak kijelölt dobozon osztódik
    // meg a többiekkel (shareScroll), így a húzás közben is ugyanazt látják. Az élő .web ablak sávja a dragLiveScroll-ban
    // jelöl ki.
    // A kijelölés után a húzásig elért hely is átmegy.
    // (A lenyomás pointerdown és mousedown eseményként is jön: egy kérés megy.)
    let barSelecting = null;
    function selectOnBar(node, el) {
      if (barSelecting === node.id || selected.value?.kind === "node" && selected.value.id === node.id || batch.value?.nodes?.has(node.id) || occupied(node.id)) return;
      barSelecting = node.id;
      selectNode(node.id).then(ok => { const current = nodeMap.value.get(node.id); if (ok && current && el?.isConnected) shareScroll(current, el); })
        .finally(() => { if (barSelecting === node.id) barSelecting = null; });
    }

    // A fájl utolsó ismert tartalma dobozonként: amíg egy új változat (más résztvevő mentése után) töltődik, a régi
    // tartalom marad látható, így a doboz nem villan üresre, és a görgetési helyzete is megmarad.
    const lastFileTexts = new Map();
    // A táblázat / CSV olvasó nézetének kirajzolt fája dobozonként megmarad, amíg a tartalom és a többiek cellakijelölése
    // nem változik. A doboz húzásakor (képkockánként új rajzolás a helyzet miatt) így nem épül újra és nem hasonlítódik
    // össze a több ezer cella: ugyanazt a fát a Vue egy lépésben átugorja.
    const gridViews = new Map();
    // „Tartalom a dobozhoz” (node.contentFit): a táblázat egyenletes nagyítása, hogy a doboz belsejébe (margó nélkül, a
    // bal felső sarokból; 2026-12-08) pontosan beférjen, torzítás nélkül.
    // Olvasó és szerkesztő nézet ugyanezt a nagyítást kapja (renderTableFit); a szerveroldali pár: Rendering.swift fileBox.
    // CSV-nél a szerkesztő táblázatdokumentuma (csvDocument) rajzolódik, egyszerre a szerkesztéssel is ugyanaz (a szerveroldali
    // pár: Rendering.swift csvGridDocument); a táblázat korlátainál nagyobb CSV marad a sima olvasó nézetben.
    const fittedTable = node => node?.contentFit === true && (node.type === "table" || (node.type === "csv" && !!fitDocument(node)));
    // A „Tartalom a dobozhoz” táblázat saját mérete (1-es nagyításon, minden sorral): az arányzár és az automatikus méret alapja
    // (ugyanaz, mint tableFitZoom-ban).
    // A kirajzolt tábla mérete (`fitMeasured`, illetve bekapcsoláskor az olvasó tábla): a cellakeretek és a nagy betű a sort
    // megnövelhetik, ezt a becslés nem látja. Szerkesztés közben a mért érték marad, amíg a becslés nem változik (így a
    // szerkesztésbe lépéskor a nagyítás nem ugrik); új sor / oszlop után, illetve első kirajzolás előtt a becslés számít.
    const fitMeasured = reactive(new Map());       // doboz → {width, height, estimate}
    function fitTableSize(node) {
      const editing = tableEdit.value?.id === node.id, doc = editing ? tableEdit.value.editor.doc : fitDocument(node);
      if (!doc) return null;
      const width = tableWidth(doc) + 1, height = tableHeight(doc, Infinity, node.fontSize ?? 13) + 1, estimate = width + "x" + height;
      const known = fitMeasured.get(node.id);
      if (known && (!editing || known.estimate === estimate)) return known;
      const reader = !editing && doc.size.rows <= previewRows ? fileNote(node.id)?.querySelector("table.tn-table") : null;
      if (reader?.offsetWidth) return {width: reader.offsetWidth, height: reader.offsetHeight};
      return {width, height};
    }
    // A táblázat magától zsugorodik (döntés: 2026-12-08): ha a kirajzolt tábla mérete megváltozik (sor / oszlop törlése,
    // keskenyebb oszlop, kisebb betű), a nagyobb doboz a táblához igazodik (a bal felső sarok helyben marad); nagyobb
    // táblánál a doboz marad, görgethető. Igazított („Tartalom a dobozhoz”) táblázatnál a doboz szélessége marad, a
    // magassága a tábla új arányát veszi fel. Csak a dobozt fogó szerkesztő módosít (a többiek a mentést kapják).
    const gridSeen = new Map();                    // doboz → a legutóbb mért tábla "szélesség×magasság"
    function followGrid(id, size, fitted = false) {
      const key = size.width + "x" + size.height, before = gridSeen.get(id);
      gridSeen.set(id, key);
      if (before === undefined || before === key || readOnly || held.value !== id || occupied(id)) return;
      queueMicrotask(() => {
        const current = nodeMap.value.get(id);
        if (!current || held.value !== id) return;
        let next;
        if (fitted) next = lockedSize(size, current.width / size.width);
        else next = {width: Math.max(boxLimits.width, Math.min(current.width, size.width)), height: Math.max(boxLimits.height, Math.min(current.height, size.height))};
        if (Math.abs(next.width - current.width) < .5 && Math.abs(next.height - current.height) < .5) return;
        current.position = clampPoint({x: current.position.x + (next.width - current.width) / 2, y: current.position.y + (next.height - current.height) / 2});
        current.width = next.width;
        current.height = next.height;
        modified();
      });
    }
    function measureFit(node, element) {
      const doc = tableEdit.value?.id === node.id ? null : fitDocument(node), table = doc && element.querySelector("table.tn-table");
      if (!table?.offsetWidth) return;
      const estimate = (tableWidth(doc) + 1) + "x" + (tableHeight(doc, Infinity, node.fontSize ?? 13) + 1);
      const next = {width: table.offsetWidth, height: table.offsetHeight, estimate}, known = fitMeasured.get(node.id);
      if (!known || known.width !== next.width || known.height !== next.height || known.estimate !== estimate) fitMeasured.set(node.id, next);
      followGrid(node.id, next, true);
    }
    // A táblázat arányú doboz `scale` nagyításon, a dobozkorlátok (64 × 40 – 4096) és a nagyítás korlátai (0,05–8) között.
    function lockedSize(size, scale) {
      const most = Math.min(8, boxLimits.side / size.width, boxLimits.side / size.height);
      const least = Math.min(most, Math.max(.05, boxLimits.width / size.width, boxLimits.height / size.height));
      const s = Math.min(most, Math.max(least, scale));
      return {width: Math.round(size.width * s * 10) / 10, height: Math.round(size.height * s * 10) / 10};
    }
    // A kapcsoló bekapcsolásakor a doboz a táblázat arányát veszi fel (a területe és a bal felső sarka marad);
    // kikapcsoláskor a doboz a táblázat saját mérete lesz (döntés: 2026-12-08; a legnagyobb dobozméreten túl görgethető).
    function toggleContentFit(node) {
      const current = nodeMap.value.get(node.id);
      if (!current || occupied(current.id)) return;
      const natural = fittedTable(current) ? fitTableSize(current) : null;
      current.contentFit = current.contentFit ? undefined : true;
      const size = fittedTable(current) ? fitTableSize(current) : null;
      if (!current.contentFit && natural) {
        const next = {width: limit(natural.width, boxLimits.width, boxLimits.side), height: limit(natural.height, boxLimits.height, boxLimits.side)};
        current.position = clampPoint({x: current.position.x + (next.width - current.width) / 2, y: current.position.y + (next.height - current.height) / 2});
        current.width = next.width;
        current.height = next.height;
      } else if (size) {
        const next = lockedSize(size, Math.sqrt(current.width * current.height / (size.width * size.height)));
        current.position = clampPoint({x: current.position.x + (next.width - current.width) / 2, y: current.position.y + (next.height - current.height) / 2});
        current.width = next.width;
        current.height = next.height;
      }
      modified();
    }
    const fitCSV = new Map();
    function fitDocument(node) {
      if (node.type !== "csv") return tableOf(node);
      if (tableEdit.value?.id === node.id) return tableEdit.value.editor.doc;
      const text = fileTexts.value.get(fileTextKey(node));
      if (text == null) return null;
      const cached = fitCSV.get(node.id);
      if (cached?.text === text) return cached.doc;
      const doc = csvDocument(text, node)?.doc ?? null;
      fitCSV.set(node.id, {text, doc});
      return doc;
    }
    function tableFitZoom(node, doc) {
      if (!node.contentFit || !doc) return 1;
      // Illesztésnél minden sor látszik (kicsinyítve), nem csak az olvasó nézet első `previewRows` sora.
      const {width, height} = fitTableSize(node);
      return Math.max(.05, Math.min(8, node.width / width, node.height / height));
    }
    // Nagy CSV olvasó nézete (2026-12-07, docs/csv-lathato-sorok-plan.md): `csvVirtualFrom` adatsor fölött csak a
    // görgető környékének sorai és oszlopai kerülnek a DOM-ba (a nézet tetejétől / bal szélétől ráhagyással, blokkos
    // lépésekben – a görgetés csak blokkhatáron rajzol újra); a többit kitöltő sor és kitöltő oszlop tartja, így a
    // görgetősávok mérete és helye valódi. A sorok egyforma magasak (egysoros cellák, a túllógó szöveg levágva), az
    // oszlopok rögzített szélességűek (a leghosszabb cellaszöveg szerint, 3–40 karakter); a sorok távolságát a kirajzolt
    // sorokból méri (`csvPitch`), a közös görgetés (csv-scroll.js) ebből számol. A kis CSV változatlan.
    const csvVirtualFrom = 300, csvBuffer = 40, csvBlock = 20, csvColumnBuffer = 3, csvColumnBlock = 4;
    const csvParsed = new Map();                   // doboz → {text, head, rows, lines, chars}
    const csvViews = new Map();                    // doboz → a kirajzolt tábla és a kulcsai
    const csvWindows = reactive(new Map());        // doboz → {row, col}: a nézet tetején / bal szélén álló sor és oszlop (blokkra kerekítve)
    const csvPitch = reactive(new Map());          // doboz → a sorok mért távolsága
    function csvReaderRows(id, text, ext) {
      const cached = csvParsed.get(id);
      if (cached?.text === text) return cached;
      const [head = [], ...rows] = parseCSV(text, detectSeparator(text, ext));
      // Oszlopszélesség (karakterben) a leghosszabb cellaszöveg szerint, 3–40 között; csak a nagy CSV-hez kell.
      const chars = [];
      if (rows.length > csvVirtualFrom) {
        for (const row of [head, ...rows]) row.forEach((cell, c) => { chars[c] = Math.max(chars[c] ?? 3, Math.min(40, String(cell).length)); });
      }
      const parsed = {text, head, rows, lines: [head.index ?? 0, ...rows.map(row => row.index)], chars};
      csvParsed.set(id, parsed);
      return parsed;
    }
    const csvEstimate = node => Math.ceil((node.fontSize ?? 13) * .9 * 1.3 + 5);
    // Az oszlopok szélessége (px) és bal széle a betűmérethez.
    function csvColumns(node, parsed) {
      const size = node.fontSize ?? 13;
      if (parsed.columns?.size === size) return parsed.columns;
      const widths = parsed.chars.map(chars => Math.round(chars * size * .9 * .6 + 13)), lefts = [0];
      for (const width of widths) lefts.push(lefts.at(-1) + width);
      parsed.columns = {size, widths, lefts};
      return parsed.columns;
    }
    const lowerIndex = (count, below) => { let low = 0, high = count; while (low < high) { const mid = (low + high) >> 1; if (below(mid)) low = mid + 1; else high = mid; } return low; };
    function csvWindow(node, parsed, pitch, columns) {
      let at = csvWindows.get(node.id);
      if (!at) {
        // Első rajzoláskor a mentett (közös egységű) görgetésből: táblázatnézet-sorok (24 px, térköz nélkül), vízszintesen px.
        const line = Math.max(0, (node.scroll?.y ?? 0) / 24);
        const row = lowerIndex(parsed.rows.length, mid => parsed.rows[mid].index < line);
        const col = Math.max(0, lowerIndex(columns.widths.length, mid => columns.lefts[mid + 1] <= (node.scroll?.x ?? 0)));
        at = {row: Math.floor(row / csvBlock) * csvBlock, col: Math.floor(col / csvColumnBlock) * csvColumnBlock};
      }
      const visible = Math.ceil(node.height / pitch) + 1;
      const first = Math.max(0, at.row - csvBuffer), last = Math.min(parsed.rows.length, at.row + csvBlock + visible + csvBuffer);
      // Oszlopok: a bal széltől a doboz szélességéig, és egy blokknyi + ráhagyás.
      const count = columns.widths.length;
      let end = at.col;
      while (end < count && columns.lefts[end] < columns.lefts[at.col] + node.width) end++;
      const firstCol = Math.max(0, at.col - csvColumnBuffer), lastCol = Math.min(count, end + csvColumnBlock + csvColumnBuffer);
      return {first, last, firstCol, lastCol};
    }
    // Görgetéskor: ha a nézet teteje vagy bal széle másik blokkba ért, új tartomány.
    function csvScrolled(node, element) {
      const parsed = csvParsed.get(node.id);
      if (!parsed?.columns) return;
      const row = csvTopRow(element);
      if (row == null) return;
      const top = Math.floor(Math.max(0, row - 1) / csvBlock) * csvBlock;
      const {widths, lefts} = parsed.columns;
      const col = Math.floor(Math.max(0, lowerIndex(widths.length, mid => lefts[mid + 1] <= element.scrollLeft)) / csvColumnBlock) * csvColumnBlock;
      const known = csvWindows.get(node.id);
      if (known?.row !== top || known?.col !== col) csvWindows.set(node.id, {row: top, col});
    }
    function measureCSV(id, table) {
      const rows = table.tBodies[0]?.rows, first = rows?.[1], last = rows?.[rows.length - 2];
      if (!first || !last || first === last || first.classList.contains("csv-spacer")) return;
      const count = last.sectionRowIndex - first.sectionRowIndex;
      const scale = table.getBoundingClientRect().height / (table.offsetHeight || 1) || 1;
      const pitch = (last.getBoundingClientRect().top - first.getBoundingClientRect().top) / scale / count;
      if (!(pitch > 4)) return;
      table.__csvPitch = pitch;
      if (Math.abs((csvPitch.get(id) ?? 0) - pitch) > .01) csvPitch.set(id, pitch);
    }
    function renderVirtualCSV(node, parsed) {
      const marks = peerCells.get(node.id), pitch = csvPitch.get(node.id) ?? csvEstimate(node), columns = csvColumns(node, parsed);
      const {first, last, firstCol, lastCol} = csvWindow(node, parsed, pitch, columns);
      const cached = csvViews.get(node.id);
      if (cached && cached.parsed === parsed && cached.marks === marks && cached.columns === columns && cached.pitch === pitch
        && cached.first === first && cached.last === last && cached.firstCol === firstCol && cached.lastCol === lastCol) return cached.view;
      const marked = (r, c) => { const mark = peerMark(marks, r, c); return mark ? {class: mark.class, style: {"--tn-peer": mark.color}} : null; };
      const {widths, lefts} = columns, count = widths.length;
      const leftPad = lefts[firstCol], rightPad = lefts[count] - lefts[lastCol];
      // A kitöltő oszlopok (bal / jobb) minden sorban egy-egy üres cella; a sorokban a cellák a valódi oszlopindexszel.
      const cells = (row, tag, r) => {
        const out = leftPad ? [h(tag, {key: "l", class: "csv-pad"})] : [];
        for (let c = firstCol; c < lastCol; c++) out.push(h(tag, {key: c, "data-col": c, ...marked(r, c)}, row[c] ?? ""));
        if (rightPad) out.push(h(tag, {key: "r", class: "csv-pad"}));
        return out;
      };
      const remember = ({el}) => { el.__csvLines = parsed.lines; el.__csvPitch ??= pitch; measureCSV(node.id, el); };
      const cols = [leftPad ? h("col", {key: "l", style: {width: leftPad + "px"}}) : null,
        ...widths.slice(firstCol, lastCol).map((width, i) => h("col", {key: firstCol + i, style: {width: width + "px"}})),
        rightPad ? h("col", {key: "r", style: {width: rightPad + "px"}}) : null];
      const view = h("table", {class: "node-csv virtual", "data-virtual": "", style: {width: lefts[count] + "px"}, onVnodeMounted: remember, onVnodeUpdated: remember}, [
        h("colgroup", cols),
        h("thead", [h("tr", {"data-row": parsed.head.index ?? 0}, cells(parsed.head, "th", parsed.head.index ?? 0))]),
        h("tbody", [
          h("tr", {key: "top", class: "csv-spacer", style: {height: first * pitch + "px"}}),
          ...parsed.rows.slice(first, last).map(row => h("tr", {key: row.index, "data-row": row.index}, cells(row, "td", row.index))),
          h("tr", {key: "bottom", class: "csv-spacer", style: {height: (parsed.rows.length - last) * pitch + "px"}}),
        ]),
      ]);
      csvViews.set(node.id, {parsed, marks, columns, pitch, first, last, firstCol, lastCol, view});
      return view;
    }
    function cachedGrid(id, content, marks, build) {
      const cached = gridViews.get(id);
      if (cached && cached.content === content && cached.marks === marks) return cached.view;
      const view = build(marks);
      gridViews.set(id, {content, marks, view});
      return view;
    }
    // Grafikon (chart.js, docs/node-types.md): önálló objektum (`chart` típus), az adatát a vonallal bekötött táblázat adja.
    // A rajzoló modul és a d3 rajzoló része csak akkor töltődik le, ha a lapon van grafikon. A megtekintő ugyanezzel rajzol.
    const chartModule = shallowRef(null);
    let chartLoading = null;
    function loadChartModule() {
      chartLoading ??= import("./chart.js").then(module => { chartModule.value = markRaw(module); })
        .catch(() => { chartLoading = null; problem.value = "A grafikon modulja nem tölthető be."; });
    }
    // A grafikon forrása: a vonallal bekötött táblázat vagy CSV (több közül az utolsó vonalé; a szerkesztő egyet tart meg).
    function chartSource(node) {
      let source = null;
      for (const edge of board.value?.edges ?? []) {
        const other = edge.source === node.id ? edge.target?.node : edge.target?.node === node.id ? edge.source : null;
        const candidate = other && nodeMap.value.get(other);
        if (candidate?.file && isGrid(candidate)) source = candidate;
      }
      return source;
    }
    // A fájl legfrissebb ismert tartalma (lásd latestRev); szerkesztés közben a táblázat még el nem mentett állapota.
    function chartText(source) {
      const key = fileTextKey(source, latestRev(source.file));
      const text = fileTexts.value.get(key);
      if (text != null) { lastFileTexts.set(source.id, text); return text; }
      if (!fileTexts.value.has(key)) queueMicrotask(() => loadFileText(key));
      return lastFileTexts.get(source.id) ?? null;
    }
    // A grafikon nyugalmi képének kulcsa: a forrás doboza (a helye nélkül) és a fájl változásszáma – így a kép csak a
    // forrás változásakor töltődik le újra (korábban a lap revíziója volt benne: minden mentés után új kép).
    function chartRestKey(node) {
      const source = chartSource(node);
      return source ? JSON.stringify({...source, position: undefined}) + "|" + latestRev(source.file) : "-";
    }
    const chartRowCache = new Map();
    // undefined: még töltődik; null: a fájl nem olvasható.
    function chartRows(source) {
      const text = chartText(source), module = chartModule.value;
      if (text == null || !module) return undefined;
      const cached = chartRowCache.get(source.id);
      if (cached?.text === text) return cached.rows;
      const rows = module.fileRows(source.type, text, source.file.filename ?? source.file.asset);
      chartRowCache.set(source.id, {text, rows});
      return rows;
    }
    const chartViews = new Map();
    function renderChart(node) {
      const source = chartSource(node);
      if (!source) return h("div", {class: "node-chart"}, [h("p", {class: "muted"}, "Köss be egy táblázatot.")]);
      const module = chartModule.value;
      if (!module) loadChartModule();
      const rows = chartRows(source);
      let html = '<p class="muted">…</p>';
      if (rows !== undefined) {
        // A rajz mérete a doboz tartalomterülete (.node-file: 8 px belső margó); a megtekintő a kirajzolt elemet méri.
        const surface = backgroundMode(node) === "free" ? undefined : surfaceColor(node);
        const options = {width: node.width - 16, height: node.height - 16, surface, dark: module.darkSurface(surface, paint(node.textColor, 1))};
        const key = JSON.stringify([node.chart, options]);
        const cached = chartViews.get(node.id);
        if (cached?.rows === rows && cached.key === key) html = cached.html;
        else {
          // A pontok súgója a közös buboréksúgó (tooltip.js): a `<title>` helyett `data-tip` (a böngésző saját súgója
          // kicsi, késve jelenik meg, és nem a doboz színében). A szöveg már kódolt (chart.js escapeXML), attribútumként is jó.
          html = module.chartSVG(rows, node.chart ?? {kind: "bar"}, options)
            .replace(/(<(?:path|circle|rect)\b[^>]*?)>\s*<title>([^<]*)<\/title>/g, '$1 data-tip="$2">');
          chartViews.set(node.id, {rows, key, html});
        }
      }
      return h("div", {class: "node-chart", innerHTML: html, onPointerover: event => chartTip(event, node), onPointerout: chartTipLeave});
    }
    // A grafikon pontja / oszlopa / cikke fölött a közös buboréksúgó, a doboz színeivel; mozdulat közben nem.
    function chartTip(event, node) {
      const target = event.target?.closest?.("[data-tip]");
      if (!target || gesture.value || event.pointerType === "touch") return;
      const text = target.getAttribute("data-tip");
      showTooltip({currentTarget: target, clientX: event.clientX, clientY: event.clientY, type: "pointerover"},
        async () => "<p>" + escapeHTML(text) + "</p>", false, tooltipColors(node), "left");
    }
    function chartTipLeave(event) {
      const from = event.target?.closest?.("[data-tip]");
      if (from && !from.contains(event.relatedTarget)) hideTooltip({type: "pointerleave", relatedTarget: event.relatedTarget});
    }
    // A grafikon doboza: középen a rajz, alatta a megjegyzés (Rendering.swift chartBox).
    // Megjegyzése van: fájl-, előnézetes és grafikondoboz (Rendering.swift Idea.hasComment).
    const hasComment = node => !!node.file || node.type === "preview" || node.type === "chart";
    function renderChartBox(node, editing = false) {
      const comment = renderComment(node, editing);
      return htmlFrame({key: "chart", class: "node-file-frame", x: -node.width / 2, y: -node.height / 2, width: node.width,
        height: node.height + (comment ? belowSpace : 0)}, [
        h("div", {class: "node-file-stack", style: {color: paint(node.textColor, 1)}}, [
          h("div", {class: "node-file node-chart-box", style: {height: node.height + "px", color: paint(node.textColor, 1)}},
            [h("div", {class: "node-body"}, [restingBox(node) ? restImage(node, chartRestKey(node)) : renderChart(node)])]),
          comment ? h("div", {class: "node-below"}, [comment]) : null,
        ]),
      ]);
    }

    // Struktúra-konténer (structure-boxes.js, docs/node-types.md „Struktúra-konténer”): a vonallal bekötött forrásfájl
    // (.json) és a konténer dobozai kétirányúan összekötve; a doboz neve a kulcs, a szövege az érték. A szinkron csak
    // jóváhagyáskor fut: a forrás felől a kódszerkesztő elhagyásakor (vagy ha más mentette), a dobozok felől a szöveg- /
    // névszerkesztés, illetve a húzás végén. A meglévő dobozok helyben frissülnek (azonosító, vonalak, kézi szín marad).
    const structureModule = shallowRef(null);
    let structureLoading = null;
    let structureTypeColors = null;
    function loadStructureModule() {
      structureLoading ??= Promise.all([
        import("./structure-boxes.js?v=20"),
        fetch("/structure-types.json", {cache: "no-cache"}).then(response => response.json()).catch(() => ({})),
      ]).then(([module, types]) => {
        structureTypeColors = {...module.defaultTypeColors, ...(types?.types ?? {})};
        structureModule.value = markRaw(module);
      }).catch(() => { structureLoading = null; problem.value = "A struktúra-konténer modulja nem tölthető be."; });
      return structureLoading;
    }
    // Érvényesítés élő adaton (schema-validate.js): az adat-konténer forrásának gyökerében álló `"$schema": "fájlnév"` a
    // lap egy sémafájljára mutat – ami a sémának nem felel meg, azt a doboz jelzi (szaggatott piros keret, az ok a
    // buboréksúgóban). Csak nézet: a lapba nem kerül be. A szinkron ütemezésével számolódik (húzás, gépelés közben nem).
    const structureProblems = shallowRef(new Map());
    const structureProblemCounts = new Map();
    function schemaFileFor(container) {
      if (!container?.structure || container.structure.kind) return null;
      const source = structureSource(container);
      if (!source || !/\.json$/i.test(source.file?.filename ?? source.file?.asset ?? "")) return null;
      const name = /^\s*\{[^{}\[\]]*?"\$schema"\s*:\s*"([^"\\]+)"/.exec(String(chartText(source) ?? "").slice(0, 4000))?.[1];
      const wanted = name?.split(/[\/#?]/).filter(Boolean).pop();
      if (!wanted) return null;
      return (board.value?.nodes ?? []).find(node => node !== source && isStructureFileNode(node) && (node.file.filename ?? node.file.asset) === wanted) ?? null;
    }
    function checkStructureData() {
      const sheet = board.value, module = structureModule.value;
      if (!sheet || !module?.dataProblems) return;
      const next = new Map();
      structureProblemCounts.clear();
      for (const container of sheet.nodes) {
        const schema = schemaFileFor(container);
        if (!schema) continue;
        const text = chartText(structureSource(container)), rules = chartText(schema);
        if (text == null || rules == null) continue;
        const found = module.dataProblems(text, rules, sheet.nodes, container.id);
        if (!found) continue;
        structureProblemCounts.set(container.id, found.count);
        for (const [id, messages] of found.boxes) next.set(id, "Nem felel meg a sémának (" + (schema.file.filename ?? "") + "): " + messages.slice(0, 6).join("; ") + (messages.length > 6 ? " …" : ""));
      }
      const before = structureProblems.value;
      if (next.size !== before.size || [...next].some(([id, text]) => before.get(id) !== text)) structureProblems.value = next;
    }
    // Konténerenként az utolsó szinkron eredménye: {error} vagy {count, truncated}.
    const structureStatus = shallowRef(new Map());
    function setStructureStatus(id, status) {
      const next = new Map(structureStatus.value);
      if (status) next.set(id, status); else next.delete(id);
      structureStatus.value = next;
    }
    function structureSource(node) {
      let source = null;
      for (const edge of board.value?.edges ?? []) {
        const other = edge.source === node.id ? edge.target?.node : edge.target?.node === node.id ? edge.source : null;
        const candidate = other && nodeMap.value.get(other);
        if (isStructureFileNode(candidate)) source = candidate;
      }
      return source;
    }
    // A konténer összes leszármazottja a lap sorrendjében.
    function structureDescendants(sheet, containerID) {
      const byParent = new Map();
      for (const node of sheet.nodes) if (node.parent) (byParent.get(node.parent) ?? byParent.set(node.parent, []).get(node.parent)).push(node);
      const found = new Set(), stack = [containerID];
      while (stack.length) for (const child of byParent.get(stack.pop()) ?? []) if (!found.has(child.id)) { found.add(child.id); stack.push(child.id); }
      return sheet.nodes.filter(node => found.has(node.id));
    }
    const sameJSON = (a, b) => a === b || (a && b && typeof a === "object" && typeof b === "object" && JSON.stringify(a) === JSON.stringify(b));
    // A generálás eredményének alkalmazása helyben: csak a ténylegesen változott mezők íródnak (a többi doboz nem
    // rajzolódik újra), a sorrend csak akkor változik, ha a forrásé más.
    function applyStructure(sheet, container, result, module) {
      const byId = new Map(sheet.nodes.map(node => [node.id, node]));
      const removed = new Set(result.removed);
      let changed = false;
      const ordered = result.nodes.map(({id, parent, fields}) => {
        let node = byId.get(id);
        if (!node) { node = {id, type: "box", text: "", shape: "rounded", fill: 2, textColor: 1, fontSize: 14, alignment: "center"}; changed = true; }
        if (node.parent !== parent) { node.parent = parent; changed = true; }
        for (const [key, value] of Object.entries(fields)) {
          if (value === undefined) { if (key in node) { delete node[key]; changed = true; } }
          else if (!sameJSON(node[key], value)) { node[key] = key === "position" ? clampPoint(value) : value; changed = true; }
        }
        return node;
      });
      const managed = new Set([...ordered.map(node => node.id), ...removed]);
      const rest = sheet.nodes.filter(node => !managed.has(node.id));
      const at = rest.indexOf(container) + 1;
      const next = [...rest.slice(0, at), ...ordered, ...rest.slice(at)];
      if (next.length !== sheet.nodes.length || next.some((node, i) => node !== sheet.nodes[i])) { sheet.nodes = next; changed = true; }
      for (const [key, value] of Object.entries(result.patch)) {
        if (value === undefined) { if (key in container) { delete container[key]; changed = true; } }
        else if (!sameJSON(container[key], value)) { container[key] = key === "position" ? clampPoint(value) : value; changed = true; }
      }
      // A megszűnt dobozba tett más objektum a konténerbe kerül; a megszűnt dobozok vonalai törlődnek.
      if (removed.size) {
        for (const node of sheet.nodes) if (removed.has(node.parent)) node.parent = container.id;
        sheet.edges = sheet.edges.filter(edge => !removed.has(edge.source) && !removed.has(edge.target?.node));
      }
      // Kezelt vonalak (Swift: számított változó → használt tulajdonságok, struct típus → a struct konténere): halvány,
      // pontozott nyilak; ami már nem következik a forrásból, törlődik (az azonosítójuk a végpontokból képzett hash).
      const wanted = new Map((result.edges ?? []).map(edge => [edge.id, edge]));
      const before = sheet.edges.length;
      sheet.edges = sheet.edges.filter(edge => wanted.has(edge.id) || !edge.target?.node || edge.id !== module.structureEdgeId(container.id, edge.source, edge.target.node));
      if (sheet.edges.length !== before) changed = true;
      const present = new Set(sheet.edges.map(edge => edge.id));
      for (const edge of wanted.values()) if (!present.has(edge.id)) {
        // Feliratos nyíl (séma: tulajdonságok közti szabály, pl. „requires”): szaggatott, a felirat a vonalon.
        sheet.edges.push({id: edge.id, source: edge.source, target: {node: edge.target}, type: "straight", appearance: edge.label ? "dashed" : "dotted", color: 3, endArrow: true,
          ...(edge.label ? {label: edge.label} : {})});
        changed = true;
      }
      // A meglévő kezelt nyíl felirata a forrást követi.
      for (const edge of sheet.edges) {
        const next = wanted.get(edge.id);
        if (!next || (edge.label ?? "") === (next.label ?? "")) continue;
        if (next.label) edge.label = next.label; else delete edge.label;
        changed = true;
      }
      return changed;
    }
    const structureRect = node => ({left: node.position.x - (node.width ?? 0) / 2, right: node.position.x + (node.width ?? 0) / 2,
      top: node.position.y - (node.height ?? 0) / 2, bottom: node.position.y + (node.height ?? 0) / 2});
    // Újragenerálás után megnőtt konténer: ha a vele egy szinten lévő dobozok valamelyikére rálógna, a tőle jobbra (a
    // magasságában) lévő dobozok annyival jobbra, az alatta (a szélességében) lévők annyival lejjebb kerülnek, amennyivel
    // a konténer abba az irányba nőtt – a tartalmukkal együtt, a köztük lévő távolság marad. Más által fogott doboz nem mozdul.
    function pushStructureNeighbours(sheet, container, before) {
      const after = structureRect(container);
      const dx = Math.max(0, Math.round(after.right - before.right)), dy = Math.max(0, Math.round(after.bottom - before.bottom));
      if (!dx && !dy) return;
      const inside = new Set(structureDescendants(sheet, container.id).map(node => node.id));
      const siblings = sheet.nodes.filter(node => node !== container && !inside.has(node.id) && (node.parent ?? null) === (container.parent ?? null)
        && node.position && !occupied(node.id));
      const overlaps = (r, o) => r.left < o.right && r.right > o.left && r.top < o.bottom && r.bottom > o.top;
      const right = [], below = [];
      for (const node of siblings) {
        const r = structureRect(node);
        if (dx && r.left >= before.right - 1 && r.top < after.bottom && r.bottom > after.top) right.push([node, r]);
        else if (dy && r.top >= before.bottom - 1 && r.left < after.right && r.right > after.left) below.push([node, r]);
      }
      const shift = (list, mx, my) => {
        if (!list.some(([, r]) => overlaps(r, after))) return;
        for (const [node] of list) for (const member of moveGroup(node)) {
          if (inside.has(member.id)) continue;
          nodeMap.value.get(member.id).position = clampPoint({x: member.x + mx, y: member.y + my});
        }
      };
      shift(right, dx, 0);
      shift(below, 0, dy);
    }
    // A konténer dobozainak látható tartalma (szöveg, név, jel) egy szövegben: a séma-nézetben ebből látszik, hogy egy
    // doboz úgy változott, hogy a forrás nem (pl. csak a szabálysora lett átírva, vagy kiürült) – ilyenkor a dobozok a
    // forrásból helyreállnak (writeStructure). `structureLooks`: az utolsó generálás utáni állapot, konténerenként.
    const structureLooks = new Map();
    const structureLook = (sheet, id) => structureDescendants(sheet, id)
      .map(node => node.id + "\u0001" + (node.text ?? "") + "\u0001" + (node.name ?? "") + "\u0001" + (node.nameNote ?? "")).join("\u0002");
    // A forrás felől: a dobozok újraépítése (`force`: akkor is, ha a forrás nem változott – Újragenerálás gomb).
    function regenerateStructure(id, force = false) {
      const sheet = board.value, module = structureModule.value;
      const container = sheet?.nodes.find(node => node.id === id);
      if (!container?.structure || !module || !online.value) return false;
      const source = structureSource(container);
      if (!source || textEdit.value === source.id) return false;
      const format = module.structureFormat(source.file.filename ?? source.file.asset, container.structure.kind);
      const text = format ? chartText(source) : null;
      if (text == null) return false;
      const digest = module.textDigest(text, format);
      if (!force && container.structure.digest === digest) return false;
      const previous = structureDescendants(sheet, container.id);
      if ([container, ...previous].some(node => occupied(node.id))) return false;
      let result;
      try { result = module.generateBoxes(text, container, {format, previous, typeColors: structureTypeColors, monospace: isMonospaceFont(fontFamily(1))}); } catch (error) {
        if (!(error instanceof module.StructureError)) throw error;
        // Hibás forrás: a meglévő dobozok maradnak, a hiba a konténer gyors eszközeinél látszik.
        setStructureStatus(container.id, {error: error.message});
        return false;
      }
      setStructureStatus(container.id, {count: result.nodes.length, truncated: result.truncated});
      const before = structureRect(container);
      applyStructure(sheet, container, result, module);
      pushStructureNeighbours(sheet, container, before);
      // Csak olvasható forrásnál (Swift) nincs visszaírás, így a dobozok ujjlenyomata sem kell.
      // (Ha a frissen generált dobozokból a forrás nem írható vissza, nincs ujjlenyomat: a következő változás újra próbálja.)
      let boxes;
      if (module.writable(format)) {
        try { boxes = module.textDigest(module.boxesSource(sheet.nodes, container.id, {format, previous: text}), format); } catch (error) {
          if (!(error instanceof module.StructureError)) throw error;
        }
      }
      container.structure = {...container.structure, digest, boxes};
      structureLooks.set(id, structureLook(sheet, id));
      modified();
      return true;
    }
    // A dobozok felől: ha a dobozokból írt JSON eltér az utolsó szinkronétól, a forrás felülíródik, majd az elrendezés
    // frissül. Csonkolt (túl nagy) forrásnál nincs visszaírás (adatvesztés lenne).
    async function writeStructure(id) {
      const sheet = board.value, module = structureModule.value;
      const container = sheet?.nodes.find(node => node.id === id);
      if (!container?.structure || !module || !online.value || structureStatus.value.get(id)?.truncated) return;
      const source = structureSource(container);
      if (!source || textEdit.value === source.id || isCommonFile(source.file)) return;
      const format = module.structureFormat(source.file.filename ?? source.file.asset, container.structure.kind);
      const current = format && module.writable(format) ? chartText(source) : null;
      if (current == null) return;
      let text;
      try { text = module.boxesSource(sheet.nodes, container.id, {format, previous: current}); } catch (error) {
        if (!(error instanceof module.StructureError)) throw error;
        setStructureStatus(container.id, {error: error.message});
        return;
      }
      // Sikeres összevetés: a korábbi visszaírási hiba (pl. hibás típus a dobozban) jelzése törlődik.
      const status = structureStatus.value.get(id);
      if (status?.error) setStructureStatus(id, {count: status.count, truncated: status.truncated});
      const boxes = module.textDigest(text, format);
      // Célzott visszaírásnál (séma) a forrást nem érintő dobozváltozás (átírt / kiürített szabálysor) nem maradhat a
      // dobozban: a dobozok a forrásból helyreállnak, írás nélkül. Az első futáskor csak az alapállapot rögzül.
      if (text === current && module.formats[format]?.source) {
        const look = structureLook(sheet, id), known = structureLooks.get(id);
        if (known == null) structureLooks.set(id, look);
        else if (known !== look && container.structure.digest === module.textDigest(current, format)) { regenerateStructure(id, true); return; }
      }
      if (container.structure.boxes === boxes) return;
      // Ha közben a forrás is változott (más mentette), a forrás nyer: újragenerálás.
      if (container.structure.digest !== module.textDigest(current, format)) { regenerateStructure(id); return; }
      if (occupied(source.id)) { setStructureStatus(container.id, {error: "A forrásfájlt más szerkeszti; a változás nem íródott vissza."}); return; }
      container.structure = {...container.structure, digest: module.textDigest(text, format), boxes};
      const rev = latestRev(source.file) + 1;
      fileTexts.value = new Map(fileTexts.value).set(fileTextKey(source, rev), text);
      await checked(await fetch(attachmentURL(fileSheet(path, source.file), source.file.asset) + "&from=" + encodeURIComponent(path), {method: "PUT",
        headers: {"X-CSRF-Token": csrf, "Content-Type": "text/plain; charset=utf-8"}, body: text}));
      dropHighlights(fileTextKey(source, rev));
      const fresh = nodeMap.value.get(source.id);
      if (fresh?.file) fresh.file = {...fresh.file, rev};
      // Az elrendezés a visszaírt forrásból (a szöveg normalizálva, a méretek a tartalomhoz igazodnak).
      regenerateStructure(id, true) || modified();
    }
    // Ütemezés: a lap minden módosítása után (modified) és a szerkesztés / húzás végén; amíg szerkesztés vagy húzás
    // tart, vár. Gépelés közben így nincs szinkron. (`structureTimer` a modified() mellett van deklarálva.)
    function scheduleStructureSync() {
      if (!board.value?.nodes.some(node => node.structure)) return;
      clearTimeout(structureTimer);
      structureTimer = setTimeout(runStructureSync, 60);
    }
    function runStructureSync() {
      structureTimer = null;
      if (!structureModule.value) { loadStructureModule()?.then(scheduleStructureSync); return; }
      if (!online.value || gesture.value || nameEdit.value || editingField) return;
      transfer(async () => {
        for (const node of (board.value?.nodes ?? []).filter(item => item.structure)) {
          const source = structureSource(node);
          if (!source || textEdit.value === source.id) continue;
          // Doboz szerkesztése a konténeren belül: a végén szinkronizál.
          if (textEdit.value && structureDescendants(board.value, node.id).some(item => item.id === textEdit.value)) continue;
          if (!regenerateStructure(node.id)) await writeStructure(node.id);
        }
        checkStructureData();
      });
    }
    // A forrás szövege (a kódszerkesztő elhagyása, a betöltés), a bekötés, a szerkesztés és a húzás vége indítja. Csak a
    // helyi változás: a más kliens mentette forrásváltozatot (a távoli frissítéssel érkezett, `remoteStructureTexts`) az a
    // kliens szinkronizálja, és a dobozok a mentett munkalappal érkeznek – így egy változást egy kliens ment, nem mindenki.
    const remoteStructureTexts = new Set();
    function structureTexts() {
      const keys = new Set();
      for (const node of board.value?.nodes ?? []) {
        const source = node.structure ? structureSource(node) : null;
        if (source) keys.add(fileTextKey(source, latestRev(source.file)));
      }
      return keys;
    }
    watch(() => {
      const containers = (board.value?.nodes ?? []).filter(node => node.structure);
      if (!containers.length || !online.value) return "";
      return [textEdit.value, nameEdit.value, !!gesture.value, ...containers.map(node => {
        const source = structureSource(node);
        // A séma, amely szerint az adat ellenőrizve van (checkStructureData): a változása is szinkront indít.
        const rules = source ? schemaFileFor(node) : null;
        return node.id + "\t" + (source ? fileTextKey(source, latestRev(source.file)) + "\t" + (chartText(source) != null) : "")
          + (rules ? "\t" + fileTextKey(rules, latestRev(rules.file)) + "\t" + (chartText(rules) != null) : "");
      })].join("\n");
    }, (key, old) => {
      if (!key) return;
      const now = key.split("\n"), before = (old ?? "").split("\n");
      // Helyi állapot (szerkesztés, húzás) változott, vagy olyan konténer / forrásváltozat, amely nem távolról jött.
      const local = now.slice(0, 3).join() !== before.slice(0, 3).join() || now.slice(3).some(part => {
        if (before.includes(part)) return false;
        const [, text] = part.split("\t");
        return !text || !remoteStructureTexts.has(text);
      });
      if (local) scheduleStructureSync();
      // Távolról jött forrásváltozat, amelyet nem a lap egy szerkesztője mentett (fájlböngésző, külön ablak, másik lap:
      // a szerver csak a fájl változatszámát léptette): ha rövid várakozás után a konténer még a régi forrásé, a lap
      // jelenlévő szerkesztői közül egy – a legkisebb azonosítójú – generál újra (structureLeader), nem mindenki.
      else if (now.slice(3).some(part => !before.includes(part))) {
        clearTimeout(structureRemoteTimer);
        structureRemoteTimer = setTimeout(() => { if (structureLeader()) scheduleStructureSync(); }, 1500);
      }
    });
    let structureRemoteTimer = null;
    function structureLeader() {
      const editors = peers.value.filter(peer => peer.mine || (peer.editing && !peer.viewing));
      const me = peers.value.find(peer => peer.mine);
      if (!me) return true;
      return editors.every(peer => peer === me || peer.id > me.id);
    }
    // Struktúra-konténer létrehozása forrásfájlból: új konténer a fájl mellett, adatvonallal bekötve. A végső méretet
    // előre kiszámolja, és a fájltól jobbra lefelé haladva az első olyan helyre teszi, ahol nem takar más dobozt.
    // JSON Schema (schema-boxes.js): `*.schema.json`, vagy `$schema` kulcs a gyökérben – a menü séma-konténert is kínál.
    function isSchemaFile(node) {
      const name = node?.file?.filename ?? node?.file?.asset ?? "";
      if (!/\.json$/i.test(name)) return false;
      if (/\.schema\.json$/i.test(name)) return true;
      const head = String(chartText(node) ?? "").slice(0, 4000);
      return /^\s*\{/.test(head) && /"\$schema"\s*:/.test(head);
    }
    // `kind`: "schema" – a .json séma-nézete (részben kétirányú, docs/json-schema-plan.md).
    async function addStructureBox(source, kind = null) {
      if (!board.value || !online.value) return;
      finishField();
      await loadStructureModule();
      const module = structureModule.value, sheet = board.value;
      if (!sheet || !online.value || !module) return;
      let width = 240, height = 120;
      const text = chartText(source), format = module.structureFormat(source.file.filename ?? source.file.asset, kind);
      const draft = {id: "elozetes", type: "box", position: {x: 0, y: 0}, width, height, text: "", fontSize: 16};
      if (text != null && format) {
        try { ({width, height} = module.generateBoxes(text, draft, {format, typeColors: structureTypeColors, monospace: isMonospaceFont(fontFamily(1))}).patch); } catch {}
      }
      const node = {...makeNode(freeSpot(source, width, height), "box"), width, height, name: nodeName(source), fill: 0,
        alignment: "left", verticalAlignment: "top", structure: kind ? {kind} : {}};
      sheet.nodes.push(node);
      sheet.edges.push({id: id(), source: source.id, target: {node: node.id}, type: "straight", appearance: "plain", labelInLine: true});
      modified();
    }
    // Szabad hely a `near` doboztól jobbra (lefelé haladva): ahol a `width` × `height` méretű doboz nem takar mást.
    function freeSpot(near, width, height) {
      const x = near.position.x + near.width / 2 + 80 + width / 2, gap = 40;
      const others = board.value.nodes.filter(node => !node.parent);
      const free = top => others.every(node => Math.abs(node.position.x - x) * 2 >= node.width + width + gap
        || Math.abs(node.position.y - (top + height / 2)) * 2 >= node.height + height + gap);
      let top = near.position.y - near.height / 2;
      for (let i = 0; i < 400 && !free(top); i++) top += gap;
      return {x, y: top + height / 2};
    }
    // Mentés .json fájlba: bármely konténerből (dobozból) új .json fájl a projektben, a konténer mellé, kétirányúan bekötve.
    // A konténerek fajtája (objektum / tömb) a nevekből adódik és rögzül (`list`).
    async function saveStructureAs(container) {
      if (!board.value || !online.value || container.structure) return;
      finishField();
      await loadStructureModule();
      const module = structureModule.value, sheet = board.value;
      if (!module || !sheet) return;
      for (const node of [container, ...structureDescendants(sheet, container.id)]) {
        if (node.type !== "box") continue;
        const children = sheet.nodes.filter(child => child.parent === node.id && child.type === "box");
        if (node.list == null && (children.length || node === container)) node.list = module.inferList(children);
      }
      const text = module.boxesSource(sheet.nodes, container.id);
      const base = (container.name?.trim() || plainFirstLine(container.text ?? "") || "struktura").replace(/\.json$/i, "").replace(/[\\/:*?"<>|]+/g, "-").slice(0, 80);
      const properties = await importFile(new File([text], base + ".json", {type: "application/json"}), path, csrf);
      if (!properties || !online.value) return;
      const width = properties.width ?? 320, height = properties.height ?? 240;
      const left = {position: {x: container.position.x - container.width / 2 - 80 - width - 80, y: container.position.y}, width: 0, height: container.height};
      const source = {...makeNode(freeSpot(left, width, height), properties.type), ...properties, width, height};
      sheet.nodes.push(source);
      sheet.edges.push({id: id(), source: source.id, target: {node: container.id}, type: "straight", appearance: "plain", labelInLine: true});
      const digest = module.textDigest(text);
      container.structure = {digest, boxes: digest};
      fileTexts.value = new Map(fileTexts.value).set(fileTextKey(source), text);
      modified();
    }
    // Átméretezés a struktúrán belül (a konténer maga vagy egy doboza): a méret megmarad (`layoutWidth`, `layoutHeight`), és az
    // elrendezés azonnal újraépül hozzá (a konténer oszlopszáma, illetve a doboz szövegének tördelése).
    function structureResized(id) {
      const node = board.value?.nodes.find(item => item.id === id);
      if (!node || node.type !== "box") return;
      const root = [node, ...ancestors(node, nodeMap.value)].find(item => item.structure);
      if (!root || !structureSource(root)) return;
      node.layoutWidth = Math.round(node.width);
      node.layoutHeight = Math.round(node.height);
      // Belső doboz: csak a saját tartalma rendeződik újra, a konténer többi doboza helyben marad.
      transfer(async () => { await loadStructureModule(); if (!(node === root ? regenerateStructure(root.id, true) : relayoutInner(root, node))) modified(); });
    }
    // Belső doboz átméretezése (localLayout): a doboz és a leszármazottai a generálás szerint, az ősök legfeljebb nőnek.
    // Ha a forrás közben változott, teljes újragenerálás.
    function relayoutInner(root, node) {
      const sheet = board.value, module = structureModule.value;
      const source = structureSource(root);
      if (!sheet || !module || !source || !online.value || textEdit.value === source.id) return false;
      const format = module.structureFormat(source.file.filename ?? source.file.asset, root.structure.kind);
      const text = format ? chartText(source) : null;
      if (text == null) return false;
      if (root.structure.digest !== module.textDigest(text, format)) return regenerateStructure(root.id, true);
      const previous = structureDescendants(sheet, root.id);
      if ([root, ...previous].some(item => occupied(item.id))) return false;
      let local;
      try {
        const result = module.generateBoxes(text, root, {format, previous, typeColors: structureTypeColors, monospace: isMonospaceFont(fontFamily(1))});
        local = module.localLayout(result, node.id, new Map([root, ...previous].map(item => [item.id, item])));
      } catch (error) {
        if (!(error instanceof module.StructureError)) throw error;
        setStructureStatus(root.id, {error: error.message});
        return false;
      }
      if (!local) return regenerateStructure(root.id, true);
      const before = structureRect(root);
      const byId = new Map(sheet.nodes.map(item => [item.id, item]));
      for (const {id, fields} of local.nodes) {
        const target = byId.get(id);
        if (!target) continue;
        for (const [key, value] of Object.entries(fields)) {
          if (value === undefined) delete target[key];
          else if (!sameJSON(target[key], value)) target[key] = key === "position" ? clampPoint(value) : value;
        }
      }
      for (const {id, width, height, position} of local.grown) Object.assign(byId.get(id), {width, height, position: clampPoint(position)});
      pushStructureNeighbours(sheet, root, before);
      modified();
      return true;
    }
    // A doboz struktúra-konténere (önmaga vagy egy őse), ha van.
    const structureRootOf = node => node && [node, ...ancestors(node, nodeMap.value)].find(item => item.structure);
    // Összecsukás / kibontás (struktúrán belüli konténer vagy maga a struktúra): az elrendezés azonnal újraépül.
    function toggleCollapse(node) {
      const root = structureRootOf(node);
      if (!root || !online.value || occupied(node.id)) return;
      // Kibontáskor `false` marad: a felhasználó döntése, a 4096-os korlát miatti automatikus összecsukás nem írja felül.
      node.collapsed = !node.collapsed;
      transfer(async () => { await loadStructureModule(); if (!regenerateStructure(root.id, true)) modified(); });
    }
    // Automatikus elrendezés: a kézi szélességek törlése a konténerben és a dobozain, majd újraépítés.
    function resetStructureLayout(container) {
      const sheet = board.value;
      if (!sheet || !online.value || !container.structure) return;
      for (const node of [container, ...structureDescendants(sheet, container.id)]) { delete node.layoutWidth; delete node.layoutHeight; }
      transfer(async () => { await loadStructureModule(); if (!regenerateStructure(container.id, true)) modified(); });
    }
    // Leválasztás: a konténer és a dobozai megmaradnak, a forrással többé nem szinkronizál.
    // A konténer nézete (`kind`: "schema" vagy nincs): a dobozok a választott nézet szerint újraépülnek.
    function setStructureKind(node, kind) {
      const target = board.value?.nodes.find(item => item.id === node.id);
      if (!target?.structure || occupied(target.id)) return;
      const next = {...target.structure, digest: undefined, boxes: undefined};
      if (kind) next.kind = kind; else delete next.kind;
      target.structure = next;
      regenerateStructure(target.id, true);
      modified();
    }
    function detachStructure(container) {
      if (!board.value || !online.value || !container.structure) return;
      delete container.structure;
      setStructureStatus(container.id, null);
      modified();
    }

    function renderFileText(node) {
      let text = fileTexts.value.get(fileTextKey(node));
      if (text == null) {
        if (!fileTexts.value.has(fileTextKey(node))) queueMicrotask(() => loadFileText(fileTextKey(node)));
        text = lastFileTexts.get(node.id);
        if (text == null) return h("p", {class: "muted"}, "…");
      } else lastFileTexts.set(node.id, text);
      if (textEdit.value === node.id) return renderTextEditor(node, text);
      if (isGrid(node)) {
        tableTick.value;
        // „Tartalom a dobozhoz”: a táblázat (és a szerkesztője) külön, skálázott rétegben áll (renderTableFit).
        if (fittedTable(node)) return null;
        if (tableEdit.value?.id === node.id) return renderTableEditor(h, tableEdit.value.editor, {onExit: stopTableEdit, focusGrid: tableFocus.value, onScroll: element => { trackScroll(node, element); shareScroll(node, element); }});
      }
      if (node.type === "table") {
        const doc = tableDocument(text);
        return doc ? cachedGrid(node.id, doc, peerCells.get(node.id), marks => renderTable(h, doc, {marks})) : h("p", {class: "muted"}, "A táblázat nem olvasható.");
      }
      const preview = text.slice(0, filePreviewLimit);
      const ext = (node.file.filename ?? "").split(".").pop().toLowerCase();
      if (node.type === "csv") {
        const parsed = csvReaderRows(node.id, preview, ext);
        if (parsed.rows.length > csvVirtualFrom) return renderVirtualCSV(node, parsed);
        // A kis CSV olvasó nézete a szerkesztőével azonos rács (csvDocument: oszlopszélesség, 24 px-es sorok; 2026-12-08):
        // szerkesztésbe lépve semmi nem mozdul. A szerver nyugalmi képe ugyanígy (StaticBoxes.swift csvGridDocument).
        const doc = fitDocument(node);
        if (doc) return cachedGrid(node.id, doc, peerCells.get(node.id), marks => renderTable(h, doc, {marks, maxRows: doc.size.rows}));
        return cachedGrid(node.id, text, peerCells.get(node.id), marks => {
          const {head, rows} = parsed;
          const marked = (r, c) => { const mark = peerMark(marks, r, c); return mark ? {class: mark.class, style: {"--tn-peer": mark.color}} : null; };
          // A sorok a fájlbeli sorszámukat viszik (data-row): az üres sorok kimaradnak a nézetből, de a társak
          // kijelölése és a dupla kattintással megnyitott cella a fájl sorai szerint számol.
          return h("table", {class: "node-csv"}, [
            h("thead", [h("tr", {"data-row": head.index ?? 0}, head.map((cell, c) => h("th", marked(head.index ?? 0, c), cell)))]),
            h("tbody", rows.map(row => h("tr", {"data-row": row.index}, row.map((cell, c) => h("td", marked(row.index, c), cell))))),
          ]);
        });
      }
      if (node.type === "code") {
        const html = codeHighlight(node, ext, preview);
        return h("pre", {class: "node-code"}, [html ? h("code", {key: "colour", innerHTML: html}) : h("code", {key: "plain"}, preview)]);
      }
      if ((ext === "md" || ext === "markdown") && markdownSource.value) return h("pre", {key: "md-source", class: "node-plain md-source", innerHTML: highlightHTML(preview, "md")});
      if (ext === "md" || ext === "markdown") return h(FormattedText, {source: preview, justified: node.justified, onRendered: () => {
        const el = fileNote(node.id), current = nodeMap.value.get(node.id);
        if (el && current) { applyScroll(current, el); measureNote(current, el); }
      }});
      return h("pre", {class: ["node-plain", {"justified-text": node.justified}]}, preview);
    }

    // Fájlt tároló objektum (Rendering.swift fileBox): felül fájlnév, középen tartalom, alul megjegyzés.
    const fileNameSpace = 30, belowSpace = 400;
    // Tartalmas doboz nyugalmi képe a szervertől (perfOptions.contentRest = "img", alap 2026-12-07 óta; a régi:
    // "html"): a szöveg-, kód-, CSV-, táblázatfájl és a grafikon tartalma nyugalomban egyetlen kép (`/api/box-svg`, a
    // szerver ugyanazzal rajzolja, mint az exportot), élő HTML csak akkor, ha a dobozt valaki kijelölte vagy szerkeszti.
    // A kép címe a doboz tartalmi kulcsát viszi (a helye nélkül): változatlan doboznál a böngésző a tárolt képet mutatja.
    const restImages = perfOptions.contentRest === "img";
    // A megfogott (lenyomott, húzott) doboz a mozdulat végéig a képét mutatja, ha a lenyomáskor képet mutatott: a
    // kijelölés ne cserélje élő HTML-re ugyanabban a képkockában, amelyben a húzás indul (a csere a kód / táblázat
    // felépítése, ~80 ms). A már élő (kijelölt) doboz élő marad (dupla kattintás, görgetősáv). `restShown`: a legutóbbi
    // rajzoláskor képet mutató dobozok (nem reaktív). Számított érték: csak a megfogott doboz változásakor jelez.
    const restShown = new Set();
    const pressedBox = computed(() => {
      const id = gesture.value?.type === "move" ? gesture.value.nodeID ?? null : null;
      return id && restShown.has(id) ? id : null;
    });
    // Átadás (2026-12-07): a képről élőre váltó doboz élő tartalma az első képkockákban még nincs elrendezve és a mentett
    // görgetési helyére állítva (applyScroll) – addig a kép marad fölötte (`restHandover`), így nem villan a tartalom
    // teteje. Nem reaktív (a rajzolás közben bővül); a vége a `handoverTick` léptetésével rajzol újra.
    const restHandover = new Set(), handoverTick = ref(0);
    function endHandover(id) {
      if (restHandover.delete(id)) handoverTick.value++;
    }
    function restingBox(node) {
      const rest = restingNow(node);
      if (rest) restShown.add(node.id);
      else if (restShown.delete(node.id) && node.scroll && (node.scroll.x || node.scroll.y)) {
        restHandover.add(node.id);
        setTimeout(() => endHandover(node.id), 1200);
      }
      return rest;
    }
    function restingNow(node) {
      if (!restImages) return false;
      const ui = nodeUiOf(node.id);
      if (pressedBox.value === node.id && !(ui.editing || ui.texting || ui.resizing)) return true;
      return !(ui.own || ui.single || ui.claimed || ui.editing || ui.texting || ui.resizing
        || tableEdit.value?.id === node.id || textEdit.value === node.id || nameEdit.value === node.id);
    }
    function restImage(node, extra = "") {
      const text = JSON.stringify({...node, position: undefined}) + "|" + JSON.stringify(board.value.appearance ?? null) + "|" + extra;
      let key = 5381;
      for (let i = 0; i < text.length; i++) key = (key * 33 ^ text.charCodeAt(i)) >>> 0;
      return h("img", {key: "rest", class: "node-rest", alt: "", draggable: false,
        src: "/api/box-svg/" + path + "?id=" + encodeURIComponent(node.id) + "&mode=" + mode.value + "&v=" + key.toString(36)});
    }
    function renderFileBox(node, destination, editing = false) {
      const file = node.file, root = rootType(node.type);
      let content;
      if (root === "image") {
        content = h("img", {src: fileURL(path, file), alt: nodeName(node), draggable: false, onLoad: () => { imageLoads.value++; },
          class: file.asset.toLowerCase().endsWith(".svg") ? "is-svg" : undefined});
      } else if (root === "audio") {
        content = h("div", {"data-audio-player": "", class: "node-audio",
          onPointerdown: e => e.stopPropagation(), onDblclick: e => e.stopPropagation()}, [
          h("audio", {src: fileURL(path, file), preload: "metadata", hidden: true}),
          button("", null, {symbol: "play", "data-audio-toggle": "", "aria-label": "Lejátszás", title: "Lejátszás"}),
          h("input", {type: "range", min: 0, max: 0, step: "any", disabled: true, "data-audio-seek": "", "aria-label": "Lejátszási pozíció"}),
          h("small", {"data-audio-time": ""}, "0:00"),
          h("small", {"data-audio-status": "", role: "status"}),
        ]);
      } else if (root === "text" && !fittedTable(node) && restingBox(node)) {
        content = restImage(node);
      } else if (root === "text") {
        handoverTick.value;
        // Ugyanaz a képelem (`key: "rest"`) marad: a Vue áthelyezi, nem kell újra betölteni és dekódolni.
        const handover = restHandover.has(node.id) ? h("img", {key: "rest", class: "node-rest-handover", alt: "", draggable: false,
          src: restImage(node).props.src}) : null;
        content = h("div", {key: "note", class: "node-note", style: {fontSize: (node.fontSize ?? 13) + "px"},
          onPointerdown: e => scrollbarPress(e, node), onMousedown: e => scrollbarPress(e, node), onTouchstart: e => scrollbarPress(e, node), onWheel: e => stopScroll(e, node),
          onScroll: e => { trackScroll(node, e.currentTarget); shareScroll(node, e.currentTarget); csvScrolled(node, e.currentTarget); },
          onVnodeMounted: ({el}) => { applyScroll(node, el, true); trackScroll(node, el); measureNote(node, el); }, onVnodeUpdated: ({el}) => { applyScroll(node, el); measureNote(node, el); }},
          [renderFileText(node)]);
        if (handover) content = [content, handover];
      } else {
        const ext = (file.filename ?? file.asset).split(".").pop().toUpperCase();
        content = h("div", {class: "node-document"}, [
          h("span", {class: "node-document-icon"}, [icon("package"), h("b", ext)]),
          renderFileDownload(node, "Letöltés", "node-download button small"),
        ]);
      }
      // A megjegyzés a legegyszerűbb formában: egy sor, formázás nélkül; a CSS rövidíti „…”-tal (Rendering.swift plainComment).
      // Megjegyzés a doboz alatt: sima szöveg, a sortörések megmaradnak (összecsukva első sor + „…”).
      const comment = renderComment(node, editing);
      const marker = node.link ? h("p", {class: "node-link-caption", "data-link-kind": node.link.kind,
        onPointerdown: e => { if (!e.altKey && !e.ctrlKey) e.stopPropagation(); },
        onClick: e => { e.stopPropagation(); if (destination) followBoxLink(destination); }},
        [icon(node.link.kind === "url" ? "website" : "link"), h("span", linkCaption(node.link))]) : null;
      // A doboz belsejében csak a tartalom van; a fájlnév a doboz felett, a link és a megjegyzés alatta áll.
      const below = marker || comment;
      // Táblázat szerkesztése: a sorszámok sávja a doboztól balra, az oszlopbetűk és a képletsor fölötte állnak – a keret
      // nem vág le (app.css .node-file-frame), a szerkesztő negatív margóval nyúlik ki (app.css .tn-table-editor).
      const tableOutside = tableEdit.value?.id === node.id && !fittedTable(node);
      return [htmlFrame({key: "file", class: "node-file-frame", zoom: root === "text", x: -node.width / 2, y: -node.height / 2 - fileNameSpace, width: node.width,
        height: fileNameSpace + node.height + (below ? belowSpace : 0)}, [
        // A doboz fölötti fájlnév és az alatta álló link-felirat és megjegyzés a vászon előtt áll: a vászon színéhez
        // olvasható, automatikus szín (canvasInk); a tartalom (node-file) a dobozé.
        h("div", {class: "node-file-stack", style: {color: outsideInk(node, node.position.y - node.height / 2 - fileNameSpace / 2)}}, [
          h("div", {class: "node-above", style: {height: fileNameSpace + "px"}},
            nameEdit.value === node.id ? [h("header", {class: "node-file-name"}, [renderFileNameEdit(node)])]
              : [h("header", {class: "node-file-name"}, [renderFileDownload(node)])]),
          // A tartalom szövegszíne a dobozé (data-file-ink); --tn-paper: a táblázatszerkesztő háttere.
          h("div", {class: ["node-file", "node-" + root, isGrid(node) && "node-grid", paperKind(node) && "paper-" + paperKind(node), tableOutside && "table-editing"], style: {height: node.height + "px",
            color: paperKind(node) ? paperInk(node) : paint(node.textColor, 1), "--tn-paper": paperKind(node) ? paperColor(node, paperKind(node)) : surfaceColor(node),
            "--paper-rule": graphics.value.paper?.rule}},
            [h("div", {class: "node-body"}, Array.isArray(content) ? content : [content])]),
          below ? h("div", {class: "node-below", style: {color: outsideInk(node, node.position.y + node.height / 2 + 15)}}, [marker, comment]) : null,
        ]),
      ]), fittedTable(node) ? renderTableFit(node) : null];
    }

    // „Tartalom a dobozhoz”: a táblázat skálázatlanul rendeződik, és CSS-transzformmal kicsinyedik a doboz méretére
    // (a legkisebb betűméret így nem növeli vissza a betűt); kattintható marad.
    // Szerkesztéskor a sorszámok és az oszlopbetűk közvetlenül a táblázat mellett, a képletsor fölötte áll (szintén skálázva).
    function renderTableFit(node) {
      const editing = tableEdit.value?.id === node.id, doc = editing ? tableEdit.value.editor.doc : fitDocument(node);
      if (!doc) return null;
      const scale = tableFitZoom(node, doc), {width, height} = fitTableSize(node);
      // Szerkesztéskor a fejlécsávok és a képletsor nem kicsinyednek (app.css `--tn-inv`): a helyük is visszanagyítva.
      const inv = editing ? 1 / scale : 1;
      const out = editing ? {left: 40 * inv, top: 56 * inv} : {left: 0, top: 0}, slack = 16;
      const paper = paperKind(node);
      // A legkisebb betűméret ellen (font-zoom.js) a skálázó réteg nagyít: `zoom: F`, és a skála F-fel kisebb.
      const z = fontZoom;
      return h("div", {key: "table-fit", class: "html-part table-fit", "data-font-zoom": z > 1 ? "" : undefined,
        style: {left: -node.width / 2 / z + "px", top: -node.height / 2 / z + "px", transform: "scale(" + scale / z + ")", zoom: z > 1 ? String(z) : undefined}}, [
        htmlFrame({class: "node-file-frame", x: -out.left, y: -out.top, width: width + out.left + slack, height: height + out.top + slack}, [
          h("div", {class: ["table-fit-body", {"table-editing": editing}], style: {paddingLeft: out.left + "px", paddingTop: out.top + "px",
            fontSize: (node.fontSize ?? 13) + "px", color: paper ? paperInk(node) : paint(node.textColor, 1), "--tn-paper": paper ? paperColor(node, paper) : surfaceColor(node),
            "--tn-inv": editing ? inv : undefined}}, [
            h("div", {class: "table-fit-note", style: {width: width + "px", height: height + "px"},
              onVnodeMounted: ({el}) => measureFit(node, el), onVnodeUpdated: ({el}) => measureFit(node, el)}, [editing
              ? renderTableEditor(h, tableEdit.value.editor, {onExit: stopTableEdit, focusGrid: tableFocus.value})
              : cachedGrid(node.id + "/fit", doc, peerCells.get(node.id), marks => renderTable(h, doc, {marks, maxRows: doc.size.rows}))]),
          ]),
        ]),
      ]);
    }

    function renderLinkMarker(node, destination, above = false) {
      const [, , inset] = shapeLabelRatios(node.shape);
      const caption = linkCaption(node.link);
      // A link felirata a doboz alatt, a dobozon kívül áll.
      const available = Math.max(12, node.width - 22);
      // Egysoros felirat: ha nem fér el, „…”-tal rövidül (nincs tördelés, nincs összenyomás).
      const shownCaption = fitCaption(caption, 13, available);
      const shown = textWidth(shownCaption, 13);
      // Előnézetes doboznál a felirat a doboz felett áll (mint a fájlnév), egyébként alatta.
      // .web: JavaScript az oldalon – ikon a link ikonja előtt (balra); jóváhagyásra várva figyelmeztető színű.
      const scripts = node.link.kind === "web" ? node.webScripts : undefined;
      // .web: a megjelenés módja a név előtt – aktív (élő weboldal): lejátszás ikon, passzív (kép): festmény ikon.
      const mode = node.link.kind !== "web" ? null : node.webView === "live" ? "play" : "painting";
      const js = (scripts ? 18 : 0) + (mode ? 18 : 0);
      const left = -(shown + 18 + js) / 2, bottom = above ? -node.height / 2 - 6 : node.height / 2 + 20;
      const color = paint(node.textColor, 1);
      const iconPath = node.link.kind === "web" ? linkIcons.web : linkIcons[destination?.kind ?? "worksheet"];
      const open = e => { e.preventDefault(); e.stopPropagation(); if (destination) followBoxLink(destination); };
      return h("g", {class: "node-link", "data-link-kind": node.link.kind, role: "link", tabindex: 0, cursor: "pointer",
        "aria-label": "Hivatkozás megnyitása · " + caption,
        onPointerdown: e => { if (!e.altKey && !e.ctrlKey) e.stopPropagation(); },
        onClick: open, onKeydown: e => { if (e.key === "Enter") open(e); }}, [
        h("rect", {x: left - 4, y: bottom - 17, width: shown + 26 + js, height: 20, fill: "transparent", stroke: "none"}),
        scripts ? h("svg", {class: "web-scripts-mark", "data-state": scripts, x: left, y: bottom - 14, width: 14, height: 14, viewBox: "0 0 24 24",
          color: scripts === "pending" ? webScriptsPending : color}, [h("title", null, webScriptsTitle(scripts)), h("use", {href: "/icons.svg#code"})]) : null,
        mode ? h("svg", {class: "web-mode-mark", "data-mode": mode, x: left + (scripts ? 18 : 0), y: bottom - 14, width: 14, height: 14, viewBox: "0 0 24 24", color},
          [h("title", null, mode === "play" ? (lowPerformance.value ? "Aktív: LowPerformance módban csak kijelölve fut" : "Aktív: élő weboldal") : "Passzív: az oldal görgethető képe"), h("use", {href: "/icons.svg#" + mode})]) : null,
        h("svg", {x: left + js, y: bottom - 14, width: 14, height: 14, viewBox: "0 0 24 24", fill: "none", stroke: color,
          "stroke-width": 1.8, "stroke-linecap": "round", "stroke-linejoin": "round"}, [h("path", {d: iconPath})]),
        h("text", {x: left + js + 18, y: bottom - 2, "font-size": 13, fill: color, stroke: "none"}, shownCaption),
      ]);
    }

    // .web jóváhagyása – JavaScript és külső elérés – (csak adminisztrátor, szerver: WebScripts). Utána a doboz(ok) élő
    // oldala újratöltődik, hogy az új (szkriptet és külső forrást engedő) CSP-vel fusson.
    function approveScripts(node) {
      const reference = node.link.target;
      transfer(async () => {
        await approveWebScripts(path, csrf, reference);
        for (const item of board.value.nodes) if (item.link?.kind === "web" && item.link.target === reference && !occupied(item.id)) {
          item.webScripts = "approved";
          if (liveStates.has(item.id)) webFrames.reload(item.id);
        }
        modified();
      });
    }

    // Weboldal frissítése (docs/web-frissites-plan.md 1.): ZIP / mappa teljes csere, fájlok összefésülése. Utána a .web
    // dobozai frissülnek (webContentChanged); a többi szerkesztő a szerver `webUpdated` jelzéséből ugyanezt teszi.
    const webUpdating = ref(false);
    function refreshWeb(node) {
      if (webUpdating.value) return;
      const reference = node.link.target, title = node.text?.trim() || reference.replace(/\.web$/, "");
      webUpdating.value = true;
      transfer(async () => {
        try {
          let outcome;
          try { outcome = await updateWeb({path, csrf, reference, title, progress: text => { notice.value = text; }}); }
          finally { notice.value = ""; }
          if (!outcome) return;
          if (outcome.result) webContentChanged(outcome.result.url, outcome.result.scripts, true);
          if (outcome.failed.length) problem.value = "Nem sikerült feltölteni: " + outcome.failed.slice(0, 5).join("; ");
          else if (outcome.result) {
            const message = outcome.result.file ? "A weboldal frissült (" + outcome.result.file + ")." : "A weboldal tartalma lecserélődött; a régi változat a lomtárban van.";
            notice.value = message;
            setTimeout(() => { if (notice.value === message) notice.value = ""; }, 6000);
          }
        } finally { webUpdating.value = false; }
      });
    }
    // Egy .web tartalma megváltozott: a rá mutató dobozok JavaScript-állapota frissül, az élő ablakok újratöltődnek, a
    // látott állapot képe elavult. `own`: ez a kliens frissített
    // (a saját jelzés visszhangja néhány mp-ig nem tölt újra még egyszer).
    const webChangedAt = new Map();
    function webContentChanged(href, scripts, own = false) {
      if (typeof href !== "string" || !href.startsWith("/") || !href.endsWith(".web/")) return;
      const now = performance.now();
      if (!own && now - (webChangedAt.get(href) ?? -1e9) < 5000) return;
      webChangedAt.set(href, now);
      for (const item of board.value?.nodes ?? []) {
        if (item.link?.kind !== "web" || linkDestination(item.link)?.href !== href) continue;
        if (scripts === "approved" || scripts === "pending") item.webScripts = scripts; else delete item.webScripts;
        dropLocalView(item.id);
        if (liveStates.has(item.id)) webFrames.reload(item.id);
      }
    }

    // Publikus jog a .web mappán (szerver), a doboz `webPublic` mezője a pillangó ikonhoz tükrözi.
    function toggleWebPublic(node) {
      const reference = node.link.target, next = !node.webPublic;
      transfer(async () => {
        await setWebPublic(path, csrf, reference, next);
        for (const item of board.value.nodes) if (item.link?.kind === "web" && item.link.target === reference && !occupied(item.id)) {
          item.webPublic = next || undefined;
        }
        modified();
      });
    }

    // Publikus jog a fájlon (a tulajdonos lap mappájában); a `webPublic` mező a pillangó ikonhoz tükrözi.
    function toggleFilePublic(node) {
      const {asset, source} = node.file, next = !node.webPublic;
      transfer(async () => {
        await checked(await fetch("/api/file-public/" + fileSheet(path, node.file), {method: "PATCH",
          headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({name: asset, publicAccess: next})}));
        for (const item of board.value.nodes) if (item.file?.asset === asset && item.file?.source === source && !occupied(item.id)) {
          item.webPublic = next || undefined;
        }
        modified();
        touchFileUsers(node.file);
      });
    }
    // A fájl neve / publikus joga változott: a fájlt használó többi lap nyitott szerkesztői azonnal frissüljenek
    // (Server.swift /api/file-touch). Hiba esetén a többi lap a következő betöltéskor látja – nem jelzünk.
    function touchFileUsers(file) {
      if (!file || isCommonFile(file)) return;
      fetch("/api/file-touch/" + fileSheet(path, file) + "?name=" + encodeURIComponent(file.asset) + "&from=" + encodeURIComponent(path),
        {method: "POST", headers: {"X-CSRF-Token": csrf}}).catch(() => {});
    }

    const previewRatios = new Map();
    // A lejátszott YouTube-videó dobozának azonosítója: egyszerre csak egy videó szól (egy új indítása a régit leállítja,
    // a hangdobozokat szünetelteti).
    const playingVideo = ref(null);
    // Safari (WebKit): a máshonnan indított lejátszó némítva indul (`videoMuted`), különben a böngésző nem indítja el
    // (felhasználói mozdulat nélkül hangos videó nem indulhat). A „Hang” gomb kapcsolja be.
    const webkitBrowser = "GestureEvent" in window;
    const videoMuted = ref(false), videoSound = ref(false);
    function playVideo(id, remote = false) {
      for (const audio of document.querySelectorAll("[data-audio-player] audio")) audio.pause();
      videoMuted.value = remote && webkitBrowser;
      videoSound.value = false;
      playingVideo.value = id;
    }
    // Közös lejátszás: a saját lejátszó indítása, megállítása és tekerése a többieknél is ugyanaz (`{video, state, time}`,
    // Collaboration.swift); a máshonnan kapott parancs nálunk is megnyitja a lejátszót. A kapott parancs végrehajtása
    // utáni saját események (`quiet`) nem mennek vissza. Tekerésnél (a csúszka húzása közben) csak a megállás után megy
    // egy üzenet (`seekTimer`). A lejátszó eseményei az IFrame Player API üzenetei (youtube.js).
    const video = {frame: null, id: null, ready: false, state: "pause", time: 0, at: 0, quiet: 0, pending: null, seekTimer: null};
    const videoPlaying = () => video.state === "play";
    const videoNow = () => video.time + (videoPlaying() ? (performance.now() - video.at) / 1000 : 0);
    function sendVideo(state, time) {
      if (readOnly || !video.id || performance.now() < video.quiet) return;
      live.web({video: video.id, state, time: Math.max(0, Math.round(time * 10) / 10)});
    }
    function applyVideo({state, time}) {
      if (!video.ready) { video.pending = {state, time}; return; }
      video.quiet = performance.now() + 1500;
      if (Math.abs(videoNow() - time) > 1) youtubeCommand(video.frame, "seekTo", [time, true]);
      youtubeCommand(video.frame, state === "play" ? "playVideo" : "pauseVideo");
      Object.assign(video, {state, time, at: performance.now()});
    }
    function videoLoaded(id, frame) {
      clearTimeout(video.seekTimer);
      Object.assign(video, {frame, id, ready: false, state: "pause", time: 0, at: performance.now(), seekTimer: null});
      // A lejátszó a betöltés után még nem figyel: a feliratkozás néhányszor ismétlődik, amíg az első esemény meg nem jön.
      let tries = 0;
      const listen = () => { if (video.frame !== frame || video.ready || tries++ > 20) return; youtubeListen(frame, id); setTimeout(listen, 250); };
      listen();
    }
    // Bezárás: a többieknél megáll (a lejátszójuk nyitva marad).
    function closeVideo() {
      if (videoPlaying()) sendVideo("pause", videoNow());
      clearTimeout(video.seekTimer);
      Object.assign(video, {frame: null, id: null, ready: false, pending: null, state: "pause"});
      playingVideo.value = null;
    }
    function receiveVideo(frame) {
      if (!nodeMap.value.has(frame.video)) return;
      if (playingVideo.value !== frame.video) {
        if (frame.state !== "play") return;
        playVideo(frame.video, true);
        video.pending = {state: frame.state, time: frame.time};
        video.quiet = performance.now() + 4000;
        return;
      }
      applyVideo(frame);
    }
    window.addEventListener("message", event => {
      if (event.origin !== youtubeOrigin || !video.frame || event.source !== video.frame.contentWindow) return;
      let data;
      try { data = typeof event.data === "string" ? JSON.parse(event.data) : event.data; } catch { return; }
      if (!data || typeof data !== "object") return;
      if (!video.ready && (data.event === "onReady" || data.event === "initialDelivery" || data.event === "infoDelivery")) {
        video.ready = true;
        if (video.pending) { const pending = video.pending; video.pending = null; applyVideo(pending); }
      }
      const info = data.info && typeof data.info === "object" ? data.info : null;
      const state = data.event === "onStateChange" ? data.info : info?.playerState;
      const time = typeof info?.currentTime === "number" ? info.currentTime : null;
      // Tekerés: a jelentett hely eltér a vártól (lejátszás közben az eltelt idővel számolva).
      if (time != null) {
        const jumped = Math.abs(time - videoNow()) > 1.5;
        video.time = time; video.at = performance.now();
        if (jumped) {
          clearTimeout(video.seekTimer);
          video.seekTimer = setTimeout(() => sendVideo(video.state, videoNow()), 400);
        }
      }
      // Lejátszás (1) és megállás (2, a vége: 0); a pufferelés (3) nem változtat.
      if (state === 1 || state === 2 || state === 0) {
        const next = state === 1 ? "play" : "pause";
        if (next !== video.state) {
          video.time = videoNow(); video.at = performance.now();
          video.state = next;
          clearTimeout(video.seekTimer);
          sendVideo(next, video.time);
        }
      }
    });
    // YouTube-doboz (youtube.js): a bélyegképen lejátszás gomb; lejátszáskor a dobozban a beágyazott lejátszó, a doboz jobb
    // felső sarka fölött bezáró gomb. Rendering.swift videoPlayMark a gomb párja (a letöltött SVG-ben).
    function renderVideoControl(node, drawn, id) {
      const stop = event => event.stopPropagation();
      if (playingVideo.value === node.id) {
        const radius = 11, x = drawn.width / 2 - radius, y = -drawn.height / 2 - radius - 6;
        // A lejátszó maga a HTML-rétegben áll (videoLayer): a Safari a foreignObject-beli iframe-et a vászon
        // eltolásakor / nagyításakor rossz helyre rajzolta (a videó kikerült a dobozból, 2026-12-07). Itt csak a bezáró gomb.
        return h("g", {key: "video-" + node.id, class: "video-player"}, [
          h("g", {class: "video-close", role: "button", tabindex: 0, cursor: "pointer", "aria-label": "Videó bezárása",
            transform: "translate(" + x + " " + y + ")", onPointerdown: stop, onDblclick: stop,
            onClick: event => { stop(event); closeVideo(); },
            onKeydown: event => { if (event.key === "Enter") { stop(event); closeVideo(); } }}, [
            h("title", "Videó bezárása"),
            h("circle", {r: radius, fill: "#000", "fill-opacity": .7}),
            h("path", {d: "M-4 -4L4 4M4 -4L-4 4", stroke: "#fff", "stroke-width": 2, "stroke-linecap": "round"})]),
        ]);
      }
      const radius = Math.min(34, Math.max(14, Math.min(drawn.width, drawn.height) * 0.16)), a = radius * 0.42;
      return h("g", {key: "video-" + node.id, class: "video-play", role: "button", tabindex: 0, cursor: "pointer", "aria-label": "Lejátszás",
        onPointerdown: stop, onDblclick: stop,
        onClick: event => { stop(event); playVideo(node.id); },
        onKeydown: event => { if (event.key === "Enter") { stop(event); playVideo(node.id); } }}, [
        h("title", "Lejátszás"),
        h("circle", {r: radius, fill: "#000", "fill-opacity": .6}),
        h("path", {d: "M" + (-a * 0.7) + " " + (-a) + "L" + (a * 1.05) + " 0L" + (-a * 0.7) + " " + a + "Z", fill: "#fff"})]);
    }
    // A .web doboz képe (docs/web-kep-ujragondolas-plan.md): a saját kliensen az élő ablak látszik; kép csak a betöltésig,
    // a memóriakeretből kiszorult ablak helyén és a többieknek kell (más felhasználó első pillantása, export,
    // oldaltérkép). Egy megosztott kép van dobozonként (a .web mappa `_kepek` almappájában, `webSnapshot`); ha nincs, az
    // első betöltés után magától elkészül (`autoSnapshot`). A böngészőben tartott saját előnézet (2026-12-04-ig) megszűnt.
    forgetStoredPreviews();
    // A kép készítése (sorosítás, képpé alakítás) a főszálon fut, és fél másodpercig is eltarthat: csak tétlen
    // szerkesztőnél indul – nincs mozdulat, és 2,5 mp-e nem volt egér-, görgő- vagy billentyűesemény.
    let lastActivity = 0;
    if (typeof window.addEventListener === "function") for (const type of ["pointerdown", "pointermove", "wheel", "keydown"]) window.addEventListener(type, () => { lastActivity = performance.now(); }, {capture: true, passive: true});
    const idle = async (calm, step = Math.min(400, calm)) => { do await new Promise(resolve => setTimeout(resolve, step)); while (gesture.value || document.hidden || performance.now() - lastActivity < calm); };
    const quiet = () => idle(2500);
    // Automatikus első kép: a betöltött élő ablakról, ha a doboznak nincs képe (vagy a képét törölték az oldaltérképen).
    // Dobozonként legfeljebb háromszor próbálkozik (hiányos kép, hiba); a visszavonás előzményébe nem kerül.
    const autoShots = new Map(), autoPending = new Set();
    async function autoSnapshot(id) {
      const wanted = () => { const node = nodeMap.value.get(id);
        return !readOnly && online.value && liveWebNode(node) && (!node.webSnapshot || snapshotLost.has(id) || snapshotStale(node)) && liveStates.get(id) === "ready" ? node : null; };
      // A próbálkozások dobozméretenként számolódnak (átméretezés után újra készülhet kép).
      const shotKey = () => { const node = nodeMap.value.get(id); return id + ":" + Math.round(node?.width ?? 0) + "x" + Math.round(node?.height ?? 0); };
      if (autoPending.has(id) || !wanted() || (autoShots.get(shotKey()) ?? 0) >= 3) return;
      autoPending.add(id);
      let done = false;
      try {
        // Rövid, véletlen várakozás: az oldal saját indulása, és két egyszerre megnyitó kliens ne készítsen egyszerre.
        await new Promise(resolve => setTimeout(resolve, 1200 + Math.random() * 1500));
        await quiet();
        while (snapshotBusy.value) await new Promise(resolve => setTimeout(resolve, 300));
        const node = wanted();
        if (!node) { done = true; return; }
        if (occupied(id)) return;
        autoShots.set(shotKey(), (autoShots.get(shotKey()) ?? 0) + 1);
        done = await takeSnapshot(node, true, (autoShots.get(shotKey()) ?? 0) >= 3);
      } finally {
        autoPending.delete(id);
        if (!done && nodeMap.value.has(id)) setTimeout(() => autoSnapshot(id), 30000);
      }
    }
    function receiveWeb(frame) {
      if (frame?.webUpdated) webContentChanged(frame.webUpdated, frame.scripts);
      else if (frame?.webNav) receiveWebNav(frame);
      else if (frame?.webAct) receiveWebAct(frame);
      else if (frame?.webRendering) receiveRendering(frame);
      else if (frame?.video) receiveVideo(frame);
    }
    // Más szerkesztő képkészítése (élőből passzívba vált): nálunk is elhalványul az élő ablak, „Rendering…” felirattal. A
    // vége után a jelzés még legfeljebb 5 mp-ig marad, amíg a doboz új állapota (passzív) meg nem jön – addig nem villan
    // vissza az élő oldal; elakadt jelzés 2 perc után magától eltűnik.
    const peerRendering = reactive(new Map());      // doboz → időzítő
    function receiveRendering(frame) {
      const id = frame.webRendering;
      if (!nodeMap.value.has(id)) return;
      clearTimeout(peerRendering.get(id));
      peerRendering.set(id, setTimeout(() => peerRendering.delete(id), frame.on ? 120000 : 5000));
    }
    // A doboz már nem élő (megjött a passzív állapot): a jelzésnek vége.
    watch(() => [...peerRendering.keys()].filter(id => !liveWebNode(nodeMap.value.get(id))), gone => {
      for (const id of gone) { clearTimeout(peerRendering.get(id)); peerRendering.delete(id); }
    });
    // Előadás-szinkron (5.9): a vezető élő ablakainak aloldala és görgetése a követőknél is beáll. A követőnél a vezető
    // legutóbb használt doboza (`webLed`) aktív ablakot kap, mintha ki lenne jelölve – passzív (kép) dobozon nem látszana
    // a vezető görgetése. Az útvonal csak a .web-en belüli lehet.
    const webNavs = new Map();                      // doboz → a vezető legutóbbi állapota (ébredéskor alkalmazva)
    const webLed = ref(null);
    const ledLive = computed(() => !presenting.value && presentation.value && (following.value || forcedFollow()) ? webLed.value : null);
    // Élő görgetés szinkron előadás nélkül: aki a .web dobozt fogja (kijelölte), annak élő ablaka küldi az aloldalt és a
    // görgetést (onNav); a többieknél a doboz betöltött, látható ablakot kap, és oda áll – felfüggesztve marad (az oldal
    // animációi, időzítői nem futnak: a görgetéshez nem kell, és a másik gépet nem terheli).
    // Elengedés után a jelzés megszűnik, az ablak a szokásos módon alhat el (ébredéskor a fogó utolsó helyére áll).
    const peerLed = reactive(new Set());
    const ledHere = id => ledLive.value === id || peerLed.has(id);
    watch(() => [...peerLed].filter(id => !occupied(id)), gone => { for (const id of gone) peerLed.delete(id); });
    // `glide`: a görgetés simításának ideje (ms; csak élőben érkező jelzésnél – ébredéskor azonnal áll a helyére).
    function applyWebNav(id, glide = 0) {
      const state = webNavs.get(id), node = nodeMap.value.get(id), base = node && linkDestination(node.link)?.href;
      if (!state || !base || liveStates.get(id) !== "ready") return;
      const here = webFrames.frames.get(id)?.path;
      if (typeof state.path === "string" && state.path.startsWith(base) && !state.path.includes("..") && here !== state.path) { webFrames.send(id, "goto", {path: state.path}); return; }
      // `at`: a vezető nézetablakának tetején álló elem – eltérő tördelésnél is ugyanaz a rész látszik (web-bridge.js).
      webFrames.send(id, "goto", {scroll: state.scroll, at: state.at, glide: glide || undefined});
    }
    // A vezető / fogó jelzéseinek érkezése dobozonként: a simítás ideje a két utolsó jelzés távolsága (mint receiveScroll).
    const navArrivals = new Map();
    function navGlide(id) {
      if (perfOptions.scrollLerp === false || document.hidden) return 0;
      const now = performance.now(), gap = now - (navArrivals.get(id) ?? -Infinity);
      navArrivals.set(id, now);
      return gap > 3 * motionPace ? motionPace : Math.min(2 * motionPace, Math.max(16, gap));
    }
    const validAt = at => !!at && validSelector(at.selector) && Number.isFinite(at.offset) && Math.abs(at.offset) <= 100000;
    function receiveWebNav(frame) {
      if (presenting.value) return;
      if (typeof frame.webNav !== "string" || !Array.isArray(frame.scroll) || frame.scroll.length !== 2 || !frame.scroll.every(value => Number.isFinite(value) && value >= 0 && value <= 100000)) return;
      const id = frame.webNav, follows = !!presentation.value && (following.value || forcedFollow());
      // Előadás követése nélkül csak a dobozt fogó másik szerkesztő jelzése számít; a saját fogott doboz a miénk.
      if (held.value === id || !follows && (frame.resync === true || !occupied(id))) return;
      webNavs.set(id, {path: frame.path, scroll: frame.scroll, at: validAt(frame.at) ? {selector: frame.at.selector, offset: frame.at.offset} : undefined});
      // Újraszinkronizálás: a követő ablaka újratöltődik (kezdőlap), betöltés után a vezető helyére áll (onState → applyWebNav).
      if (frame.resync === true) { if (webFrames.frames.has(id)) webFrames.reload(id, true); return; }
      if (follows) webLed.value = id; else peerLed.add(id);
      applyWebNav(id, navGlide(id));
    }
    // A saját fogott élő doboz: a többieknek a pillanatnyi helye megy (utána minden görgetés, onNav), és az oldal a tetején
    // álló elemet is jelzi (anchor: eltérő tördelésnél is ugyanaz a rész látszik). A korábbi idegen helye már nem érvényes.
    let navHeld = null;
    function sendHeldNav(id) {
      const entry = webFrames.frames.get(id);
      if (!entry?.path || liveStates.get(id) !== "ready") return;
      const scroll = (liveScroll.get(id)?.scroll ?? [0, 0]).map(value => Math.min(100000, Math.max(0, Math.round(value))));
      live.web({webNav: id, path: entry.path, scroll});
    }
    watch(() => held.value && selected.value?.id === held.value && liveWebNode(nodeMap.value.get(held.value)) && liveStates.get(held.value) === "ready" ? held.value : null, id => {
      if (navHeld && navHeld !== id) { saveLiveView(navHeld); webFrames.send(navHeld, "anchor", {on: false}); }
      navHeld = id;
      if (!id) return;
      webNavs.delete(id); peerLed.delete(id);
      webFrames.send(id, "anchor", {on: true, pace: motionPace});
      if (!presenting.value) sendHeldNav(id);
    });
    // A vezető művelete az oldalon (kattintás, mező értéke, billentyű): a követő ablakában ugyanazon az elemen lejátszva.
    function receiveWebAct(frame) {
      if (presenting.value || !presentation.value || !following.value && !forcedFollow()) return;
      if (typeof frame.webAct !== "string" || !validAct(frame) || liveStates.get(frame.webAct) !== "ready") return;
      webLed.value = frame.webAct;
      webFrames.send(frame.webAct, "replay", {kind: frame.kind, selector: frame.selector ?? undefined, point: frame.point, value: frame.value, checked: frame.checked, key: frame.key, code: frame.code, mods: frame.mods});
    }
    // Az előadó oldalai jelzik a műveleteket (`lead`); előadás nélkül és a követőnél nem.
    const lastNavs = new Map();                     // doboz → az előadó utolsó elküldött állapota (újraszinkronizáláshoz)
    watch(presenting, on => { for (const id of liveStates.keys()) webFrames.send(id, "lead", {on, pace: motionPace}); if (!on) lastNavs.clear(); });
    // Újraszinkronizálás (előadó): minden követő újratölti az élő oldalait, és az előadó helyére áll.
    function resyncWeb() {
      if (!presenting.value) return;
      for (const node of liveNodes.value) {
        const entry = webFrames.frames.get(node.id);
        if (!entry?.path || liveStates.get(node.id) !== "ready") continue;
        const known = lastNavs.get(node.id), scroll = (liveScroll.get(node.id)?.scroll ?? [0, 0]).map(value => Math.min(100000, Math.max(0, Math.round(value))));
        live.web({webNav: node.id, path: entry.path, scroll, at: known?.path === entry.path && known.scroll.join() === scroll.join() ? known.at : undefined, resync: true});
      }
    }
    // Pillanatkép (5.7): az élő ablak látott állapota (aloldal, görgetés) lesz a doboz saját előnézete és az export képe.
    // A kép a lap mappájába kerül; a dobozon a `webSnapshot` mező a változat (ettől töltik újra a többiek).
    const snapshotURL = (node, extra = "") => "/api/web-snapshot/" + path + "?id=" + encodeURIComponent(node.id) + (node.webSnapshot ? "&v=" + node.webSnapshot : "") + extra;
    const snapshotBusy = ref(false);
    const snapshotLost = reactive(new Set());      // dobozok, amelyek képe a szerveren már nincs meg (törölték)
    // A kép változata a dobozon. `silent` (automatikus kép): nem kerül a visszavonás előzményébe.
    function setPicture(id, field, version, silent = false) {
      const current = nodeMap.value.get(id);
      if (!current) return;
      current[field] = version;
      if (!silent) { modified(); return; }
      const base = historyBase?.nodes?.find(node => node.id === id);
      if (base) base[field] = version;
      markDirty();
    }
    // `auto`: az automatikus első kép – hiba esetén nem szól (később újrapróbálja). Eredmény: elkészült-e.
    // --- Szerveres kép (docs/szerver-raszter-plan.md, ServerRaster.swift): ha a projektben az Admin engedélyezte
    // (`data-server-raster`), a pillanatképet és a passzív képet a szerveren futó fej nélküli Chrome készíti ugyanabból az
    // állapotból (aloldal, görgetés, doboz- és oldalméret) – a böngésző nem raszterez és nem tölt fel. Ha a szerver nem
    // tudja elkészíteni, a böngészős módszer fut, és az üzenetsáv kiírja, miért. Kikapcsolt funkciónál, engedély vagy
    // renderelő hiányában a munkamenet végéig nem próbálkozik újra.
    const serverRasterOn = mount.dataset.serverRaster === "true";
    let serverRasterOff = false;
    // A „Rendering…” felirat kiegészítése, amíg a kép a szerveren sorban vár (a képkérés a kész képig vár, közben a
    // projekt sorát külön, ritkán kérdezzük le): "" – nincs mit mutatni.
    const rasterWait = shallowRef("");
    let rasterPending = 0, rasterWaitTimer = null;
    async function pollRasterWait() {
      rasterWaitTimer = null;
      if (!rasterPending) { rasterWait.value = ""; return; }
      try {
        const response = await fetch("/api/web-render-queue/" + path, {cache: "no-store"});
        const state = response.ok ? await response.json() : null;
        rasterWait.value = !rasterPending || !state ? "" : state.waiting ? "sorban vár" : state.queued > 0 ? "még " + state.queued + " kép vár" : "";
      } catch { rasterWait.value = ""; }
      if (rasterPending) rasterWaitTimer = setTimeout(pollRasterWait, 2000);
    }
    function rasterStarted() { if (++rasterPending === 1 && !rasterWaitTimer) rasterWaitTimer = setTimeout(pollRasterWait, 1500); }
    function rasterFinished() {
      if (--rasterPending > 0) return;
      rasterPending = 0;
      clearTimeout(rasterWaitTimer); rasterWaitTimer = null;
      rasterWait.value = "";
    }
    async function serverRender(node, kind, anchors) {
      if (!serverRasterOn || serverRasterOff || !online.value) return null;
      const scale = webScaleOf(node), entry = webFrames.frames.get(node.id), base = linkDestination(node.link)?.href;
      const page = base && entry?.path?.startsWith(base) ? entry.path.slice(base.length) : (node.webPage ?? "");
      const scroll = liveScroll.get(node.id)?.scroll ?? (node.webScroll ? [node.webScroll.x, node.webScroll.y] : [0, 0]);
      rasterStarted();
      try {
        const response = await fetch("/api/web-render/" + path, {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf},
          body: JSON.stringify({id: node.id, kind, page, scroll: kind === "shot" ? scroll.map(Math.round) : [0, 0],
            width: node.width / scale, height: node.height / scale, boxWidth: node.width, boxHeight: node.height, anchors})});
        if (response.ok) return await response.json();
        const failure = response.status === 503 ? await response.json().catch(() => null) : null;
        if (["off", "project", "missing"].includes(failure?.code)) serverRasterOff = true;
        // Külső forrásos (jóváhagyott) weboldal: a szerver renderelője nem éri el a külső címeket – nem átmeneti hiba,
        // a böngésző készíti a képet, figyelmeztetés nélkül.
        if (failure?.code === "network") return {failed: failure.reason, quiet: true};
        return {failed: failure?.reason ?? "a szerver hibát adott (" + response.status + ")"};
      } catch { return {failed: "a szerver nem válaszolt"}; }
      finally { rasterFinished(); }
    }
    function rasterFallback(reason) {
      warnNotice("A szerver nem tudta elkészíteni a képet: " + reason + ". A böngésző készíti.", 8000);
    }
    // `lastTry`: az automatikus kép utolsó próbálkozása – csak ekkor vált a böngészős tartalékra (lásd lent).
    async function takeSnapshot(node, auto = false, lastTry = true) {
      if (snapshotBusy.value || liveStates.get(node.id) !== "ready") return false;
      snapshotBusy.value = true;
      const failed = message => { if (!auto) problem.value = message; return false; };
      try {
        const anchors = sceneEdges.value.flatMap(edge => [[edge.source, edge.sourceAnchor], [edge.target.node, edge.target.anchor]]).filter(([other, anchor]) => other === node.id && anchor && !contentAnchor(anchor)).map(([, anchor]) => anchor);
        const made = await serverRender(node, "shot", [...new Set(anchors)].slice(0, 64));
        if (made && !made.failed) {
          snapshotLost.delete(node.id);
          snapshotAnchors.set(node.id, markRaw({version: made.version, anchors: made.anchors ?? {}, width: made.width, height: made.height, server: true}));
          setPicture(node.id, "webSnapshot", made.version, auto);
          return true;
        }
        // Automatikus képnél az átmeneti szerverhiba (foglalt, lassan induló renderelő) után nem a böngészős tartalék
        // készül (Safariban gyengébb: csúnya árnyékok, hiányzó képek), hanem később újrapróbálja; csak az utolsó
        // próbálkozás vált a böngészőre.
        if (made?.failed && !made.quiet && auto && !lastTry && !serverRasterOff) return false;
        if (made?.failed && !made.quiet) rasterFallback(made.failed);
        const image = await captureFrame(webFrames, node.id, {anchors: [...new Set(anchors)].slice(0, 64)});
        if (image.error) return failed("A pillanatkép nem készült el: " + image.error);
        if (image.missing) return failed("A pillanatkép nem készült el: " + image.missing + " kép vagy stílusfájl nem töltődött be. Próbáld újra.");
        const result = await (await checked(await fetch(snapshotURL({id: node.id}), {method: "PUT",
          headers: {"Content-Type": image.type, "X-CSRF-Token": csrf, "X-ThinkNodes-Anchors": encodeURIComponent(JSON.stringify(image.anchors))}, body: image.blob}))).json();
        snapshotLost.delete(node.id);
        snapshotAnchors.set(node.id, markRaw({version: result.version, anchors: image.anchors, width: image.width, height: image.height}));
        setPicture(node.id, "webSnapshot", result.version, auto);
        return true;
      } catch (error) { return failed(error?.message || "A pillanatkép mentése nem sikerült."); }
      finally { snapshotBusy.value = false; }
    }
    // Tartalékkép (`webManual`, feltöltése az oldaltérképre kerül – TODO.md): akkor látszik, ha az oldal nem töltődött be, vagy nincs készített kép.
    const manualURL = node => node.webManual ? "/api/web-snapshot/" + path + "?id=" + encodeURIComponent(node.id) + "&kind=manual&v=" + node.webManual : null;
    async function dropSnapshot(node) {
      try { await checked(await fetch(snapshotURL({id: node.id}), {method: "DELETE", headers: {"X-CSRF-Token": csrf}})); } catch { /* a mező törlése a lényeg; a fájlt a mentés is takarítja */ }
      const current = nodeMap.value.get(node.id);
      if (current) { delete current.webSnapshot; snapshotAnchors.delete(node.id); modified(); }
    }
    // --- Kép mód (`webView: "plain"`, kísérlet a `webplain` ágon): a doboz a teljes oldal egyetlen, görgethető képét
    // mutatja (nincs iframe, híd, megállítás, memóriakeret – mindenki ugyanazt látja). A kép a betöltött élő ablakról
    // készül (web-bridge.js capture `full`), a .web mappa `_kepek` almappájába kerül (`~teljes`), mellette az oldal
    // köthető elemeinek helye (arányok a teljes képhez): a vonalak a képen is elemre köthetők, és görgetéskor követik.
    const plainWebNode = node => node?.type === "preview" && node.link?.kind === "web" && node.webView !== "live" && !!node.webPlain;
    const plainURL = (node, extra = "") => "/api/web-snapshot/" + path + "?id=" + encodeURIComponent(node.id) + "&kind=plain&v=" + node.webPlain + extra;
    const plainInfo = reactive(new Map());         // doboz → {version, width, height, anchors}
    // Kicsinyített nézetben a passzív kép szeletei fél felbontásban töltődnek (`&half=1`, a szerver készíti): a teljes
    // (a doboz kétszeresét adó) szeleteket Safari minden új léptéknél újramintázza – lassú zoomnál 100–230 ms-os
    // megakadások (2026-12-09, G9). A váltás a nagyítás végén történik, az új szeletek előtöltése után (nincs villanás).
    const plainHalf = reactive(new Set()), plainLevelBusy = new Set(), plainLevelSeen = new Set();
    const plainHalfWanted = (node, info) => node.width * (info.span ?? 1) * view.value.k * (window.devicePixelRatio || 1) <= info.width / 2 * 1.1;
    // A váltás nyugalomban történik (a nagyítás vége után fél másodperccel, ha közben nem jött újabb bemenet), és csak
    // a dobozban éppen látható szeleteket tölti elő: a többi görgetéskor töltődik (mint eddig).
    // Nagyítás közbeni kép (a felhasználó javaslata, 2026-12-09): Safari a nagy szeleteket minden új léptéknél
    // újramintázza, ezért a vászon nagyítása alatt a szeletrács rejtve van, és helyette a doboz látható részének
    // képernyőméretű képe skálázódik (`canvas.web-plain-zoom`). A kép nyugalomban készül (görgetés, nagyítás, betöltés
    // után); ha nem a látott állapotot mutatja (más görgetés, méret, szeletek), a szeletek maradnak.
    const plainZoomKey = (host, el) => [el.scrollLeft, el.scrollTop, el.clientWidth, el.clientHeight,
      ...[...el.querySelectorAll(".web-plain-grid img")].map(image => image.currentSrc || image.src)].join("|");
    // `urgent`: a nagyítás indulásakor hívva – ha nincs érvényes kép (friss görgetés, új szeletek), azonnal elkészül, és
    // betöltődve még a mozdulat alatt a szeletek helyére lép; ilyenkor a más léptékben készült, azonos tartalmú kép is
    // megfelel, és a még be nem töltött látható szelet helye fehér marad (a szeletekkel a nagyítás sokszor lassabb).
    function preparePlainZoom(urgent = false) {
      for (const host of canvas.value?.querySelectorAll?.(".web-plain-host") ?? []) {
        const el = host.querySelector(".web-plain"), target = host.querySelector(".web-plain-zoom");
        if (!el || !target || !el.offsetWidth || !el.offsetHeight) continue;
        const shown = host.getBoundingClientRect().width / (host.offsetWidth || 1) * (window.devicePixelRatio || 1);
        const scale = Math.min(shown, 2048 / el.offsetWidth, 2048 / el.offsetHeight);
        const base = plainZoomKey(host, el);
        if (urgent && (target.__key?.startsWith(base + "|") || target.__pending?.startsWith(base + "|"))) continue;
        let key = base + "|" + scale.toFixed(3);
        if (target.__key === key || target.__pending === key) continue;
        const images = [...el.querySelectorAll(".web-plain-grid img")];
        const frame = el.getBoundingClientRect(), unit = frame.width / el.offsetWidth || 1;
        let visible = images.map(image => ({image, box: image.getBoundingClientRect()})).filter(({box}) => box.bottom > frame.top && box.top < frame.bottom && box.right > frame.left && box.left < frame.right);
        if (urgent) { const loaded = visible.filter(({image}) => image.complete && image.naturalWidth); if (loaded.length && loaded.length < visible.length) { visible = loaded; key += "|hiányos"; } }
        // Be nem töltött látható szelet: nincs kép (a nagyítás a szeletekkel megy), később újra.
        if (!visible.length || visible.some(({image}) => !image.complete || !image.naturalWidth)) { target.__key = null; continue; }
        // A kép külön vásznon készül, és képként (blob) kerül a dobozba: a foreignObject-be tett vásznat Safari minden
        // képkockán újraolvassa (a nagyítás 20 fps-re esett vele).
        const sheet = document.createElement("canvas");
        sheet.width = Math.max(1, Math.round(el.offsetWidth * scale)); sheet.height = Math.max(1, Math.round(el.offsetHeight * scale));
        const context = sheet.getContext("2d");
        context.fillStyle = "#fff"; context.fillRect(0, 0, sheet.width, sheet.height);
        try {
          for (const {image, box} of visible) {
            // A szelet látható része (forrás: a szelet saját képpontjai; cél: a doboz vászna).
            const left = Math.max(box.left, frame.left), top = Math.max(box.top, frame.top), right = Math.min(box.right, frame.right), bottom = Math.min(box.bottom, frame.bottom);
            const sx = image.naturalWidth / box.width, sy = image.naturalHeight / box.height;
            context.drawImage(image, (left - box.left) * sx, (top - box.top) * sy, (right - left) * sx, (bottom - top) * sy,
              (left - frame.left) / unit * scale, (top - frame.top) / unit * scale, (right - left) / unit * scale, (bottom - top) / unit * scale);
          }
          target.__key = null; target.__pending = key;
          sheet.toBlob(blob => {
            if (!blob || target.__pending !== key) return;
            const url = URL.createObjectURL(blob), old = target.__url;
            target.onload = () => { if (target.__pending === key) { target.__key = key; target.__pending = null; if (zoomPictured) plainZoomPictures(true); } if (old) URL.revokeObjectURL(old); };
            target.__url = url; target.src = url;
          }, "image/jpeg", .9);
        } catch { target.__key = null; }
      }
    }
    const plainZooming = new Set();
    function plainZoomPictures(on) {
      for (const host of plainZooming) host.removeAttribute("data-zooming");
      plainZooming.clear();
      if (!on) return;
      for (const host of canvas.value?.querySelectorAll?.(".web-plain-host") ?? []) {
        const el = host.querySelector(".web-plain"), target = host.querySelector(".web-plain-zoom");
        if (!el || !target?.__key || !target.__key.startsWith(plainZoomKey(host, el) + "|")) continue;
        host.setAttribute("data-zooming", "");
        plainZooming.add(host);
      }
    }
    let plainLevelTimer = 0;
    function refreshPlainLevels() {
      clearTimeout(plainLevelTimer);
      plainLevelTimer = setTimeout(() => {
        if (liveViewMoving.value || gesture.value || performance.now() - lastActivity < 450) { refreshPlainLevels(); return; }
        preparePlainZoom();
        for (const node of orderedNodes.value) {
          if (node.type !== "preview" || node.link?.kind !== "web" || node.webView === "live" || !node.webPlain) continue;
          const info = plainInfo.get(node.id);
          if (!info || info.version !== node.webPlain || !(info.width > 0)) continue;
          const half = plainHalfWanted(node, info);
          if (!plainLevelSeen.has(node.id) || half === plainHalf.has(node.id) || plainLevelBusy.has(node.id)) continue;
          const id = node.id, version = node.webPlain;
          const host = canvas.value?.querySelector?.('[data-node="' + CSS.escape(id) + '"] .web-plain');
          const top = host?.scrollTop ?? 0, bottom = top + (host?.clientHeight ?? 0);
          const seen = host ? [...host.querySelectorAll(".web-plain-grid img")].map((image, part) => image.offsetTop < bottom && image.offsetTop + image.offsetHeight > top ? part : -1).filter(part => part >= 0) : [0];
          plainLevelBusy.add(id);
          Promise.all(seen.slice(0, 4).map(part => { const image = new Image();
            image.src = plainURL(node, (part ? "&part=" + part : "") + (half ? "&half=1" : "")); return image.decode().catch(() => {}); }))
            .then(() => { plainLevelBusy.delete(id); if (nodeMap.value.get(id)?.webPlain !== version) return; if (half) plainHalf.add(id); else plainHalf.delete(id); });
        }
      }, 500);
    }
    const plainScroll = reactive(new Map());       // doboz → a kép görgetése (a doboz egységében)
    // Görgethető tartalmú doboz (szövegfájl, kód, Markdown, CSV, táblázat, passzív .web): a belülre (Ctrl) kötött vég a
    // tartalom helyéhez kötődik – horgonya `@x,y`: a hely a görgethető elem tartalmában (a bal felső sarkától, a
    // görgetéssel együtt); a függőleges a közös egységben (sharedY: szövegnél a forrássorok, CSV-nél a sorok szerint),
    // így más böngészőben, más sormagasság mellett is ugyanarra a sorra mutat. Követi a görgetést; a görgető látható
    // részéből kifutó helyű vonal a doboz mögé kerül (sunkEdges). Rendering.swift contentAnchorRatios a párja (a mentett
    // görgetéssel, a görgető elem eltolása nélkül – közelítés).
    const contentAnchor = anchor => typeof anchor === "string" && anchor.startsWith("@");
    const scrollsContent = node => !!node && (plainWebNode(node) || (isTextFile(node) && !!node.file && !fittedTable(node)));
    const boxScroll = reactive(new Map());         // doboz → {x, y}: a görgethető elem itt látott görgetése
    function trackScroll(node, element) {
      const x = element.scrollLeft, y = element.scrollTop, known = boxScroll.get(node.id);
      if (!known || known.x !== x || known.y !== y) boxScroll.set(node.id, {x, y});
    }
    function contentScroll(node) {
      if (plainWebNode(node)) return {x: plainLeft.get(node.id) ?? node.scroll?.x ?? 0, y: plainScroll.get(node.id) ?? node.scroll?.y ?? 0};
      return boxScroll.get(node.id) ?? {x: node.scroll?.x ?? 0, y: node.scroll?.y ?? 0};
    }
    // A görgethető elem helye a dobozon belül (a doboz egységében) és látható mérete: a szövegdoboz elemének
    // megjelenésekor / frissülésekor mérve (a fájlnév, keret és témák miatt böngészőnként eltérhet).
    const noteMetrics = reactive(new Map());       // doboz → {dx, dy, width, height}
    function measureNote(node, element) {
      const box = drawnNode(node.id);
      if (!box || !element.isConnected) return;
      const rect = clientRect(element), scale = rect.height / (element.offsetHeight || rect.height) || 1;
      const origin = world({clientX: rect.left + element.clientLeft * scale, clientY: rect.top + element.clientTop * scale});
      const round = value => Math.round(value * 10) / 10;
      const next = {dx: round(origin.x - (box.position.x - box.width / 2)), dy: round(origin.y - (box.position.y - box.height / 2)),
        width: element.clientWidth, height: element.clientHeight};
      if (![next.dx, next.dy].every(Number.isFinite)) return;
      const known = noteMetrics.get(node.id);
      if (!known || Object.keys(next).some(key => known[key] !== next[key])) noteMetrics.set(node.id, next);
      // Táblázat, CSV: ha a doboz befogadja a teljes táblát, a tartalom nem görgethető (app.css [data-fits]). Safari a két
      // egymást feltartó görgetősávot a doboz visszanagyítása után sem veszi le (a sávok helye miatt a tábla „nem fér el”).
      if (isGrid(node) && !fittedTable(node)) {
        const table = element.querySelector(":scope > table, :scope > * > table"), more = element.querySelector(".tn-table-more");
        const width = table?.offsetWidth ?? Infinity, height = (table?.offsetHeight ?? Infinity) + (more ? more.offsetHeight + (parseFloat(getComputedStyle(more).marginTop) || 0) : 0);
        element.toggleAttribute("data-fits", width <= element.offsetWidth && height <= element.offsetHeight);
        if (Number.isFinite(width) && Number.isFinite(height)) followGrid(node.id, {width, height});
      }
    }
    function contentRect(node, anchor) {
      const [x, y] = anchor.slice(1).split(",").map(Number);
      if (!Number.isFinite(x) || !Number.isFinite(y)) return null;
      const scroll = contentScroll(node), metrics = plainWebNode(node) ? null : noteMetrics.get(node.id), note = metrics && fileNote(node.id);
      const boxLeft = node.position.x - node.width / 2, boxTop = node.position.y - node.height / 2;
      const left = boxLeft + (metrics?.dx ?? 0), top = boxTop + (metrics?.dy ?? 0);
      let px = left + x - scroll.x, py = top + (note ? readerY(note, y) : y) - scroll.y;
      // A görgető látható részén kívül eső hely: a dobozon kívülre kerül (a vonal a doboz mögé, sunkEdges).
      if (metrics) {
        if (py < top) py = boxTop - 1; else if (py > top + metrics.height) py = boxTop + node.height + 1;
        if (px < left) px = boxLeft - 1; else if (px > left + metrics.width) px = boxLeft + node.width + 1;
      }
      return {x: px, y: py, width: 0, height: 0};
    }
    function contentAnchorAt(nodeID, point) {
      const node = drawnNode(nodeID), scroll = contentScroll(node), round = value => Math.round(value * 10) / 10;
      const metrics = plainWebNode(node) ? null : noteMetrics.get(nodeID), note = metrics && fileNote(nodeID);
      const x = point.x - (node.position.x - node.width / 2) - (metrics?.dx ?? 0) + scroll.x;
      const y = point.y - (node.position.y - node.height / 2) - (metrics?.dy ?? 0) + scroll.y;
      return "@" + round(x) + "," + round(note ? sharedY(note, y) : y);
    }
    const plainLeft = reactive(new Map());         // doboz → a kép vízszintes görgetése (széles oldal)
    const plainWide = reactive(new Map());         // doboz → a kép megjelenített szélessége (a görgetősáv nélkül)
    function trackPlain(node) {
      if (plainInfo.get(node.id)?.version === node.webPlain) return;
      const version = node.webPlain;
      plainInfo.set(node.id, markRaw({version, width: 0, height: 0, anchors: plainInfo.get(node.id)?.anchors ?? {}}));
      fetch(plainURL(node, "&anchors=1")).then(response => response.ok ? response.json() : null).then(info => {
        if (info && nodeMap.value.get(node.id)?.webPlain === version) plainInfo.set(node.id, markRaw({version, width: info.width, height: info.height, tiles: Array.isArray(info.tiles) && info.tiles.length > 1 ? info.tiles : null, columns: Array.isArray(info.columns) && info.columns.length > 1 ? info.columns : null,
          span: info.span > 1 ? info.span : 1, anchors: info.anchors ?? {}}));
      }).catch(() => {});
    }
    // Egy elem helye a dobozon belül (a doboz egységében, a görgetéssel): [x, y, szélesség, magasság] vagy null.
    function plainRect(node, selector) {
      const info = plainInfo.get(node.id), stored = info?.anchors?.[selector];
      if (!Array.isArray(stored) || !info.width) return null;
      // A kép a görgetősáv melletti helyet tölti ki: a szélessége a görgethető elem belső szélessége (Chrome-ban a sáv elvesz belőle).
      // Széles (vízszintesen is görgethető) oldalnál a kép a doboz szélességének `span`-szorosa.
      const wide = (plainWide.get(node.id) || node.width) * (info.span ?? 1), shown = wide * info.height / info.width;
      return [stored[0] * wide - (plainLeft.get(node.id) ?? node.scroll?.x ?? 0), stored[1] * shown - (plainScroll.get(node.id) ?? node.scroll?.y ?? 0), stored[2] * wide, stored[3] * shown];
    }
    const plainBusy = ref(false);
    // Képkészítés alatt álló doboz (élőből passzívba váltás): az élő ablak elhalványul, középen „Rendering…” felirat,
    // amíg minden szelet el nem készül, fel nem ment, és a kezdő (látható) szeletek be nem töltődtek.
    const plainRendering = reactive(new Set());
    // A passzív kép kezdetben látható szeleteinek előtöltése (a böngésző gyorsítótárába): a váltáskor nem villan üresre.
    function preloadPlain(node, version, info) {
      const rows = info.tiles ?? [info.height], columns = info.columns ?? [info.width];
      const unit = node.width * (info.span ?? 1) / info.width;   // képpont → doboz egység
      const wanted = [];
      for (let row = 0, top = 0; row < rows.length && top * unit < node.height; top += rows[row++])
        for (let column = 0, left = 0; column < columns.length && left * unit < node.width; left += columns[column++]) wanted.push(row * columns.length + column);
      const url = part => "/api/web-snapshot/" + path + "?id=" + encodeURIComponent(node.id) + "&kind=plain&v=" + version + (part ? "&part=" + part : "");
      return Promise.race([new Promise(resolve => setTimeout(resolve, 8000)),
        Promise.all(wanted.map(part => { const image = new Image(); image.src = url(part); return image.decode().catch(() => {}); }))]);
    }
    // Váltás kép módba (vagy a kép újrakészítése): a betöltött élő ablakról teljes oldalas kép készül.
    // `auto`: a passzív doboz első képe a háttérben – hiba esetén nem szól, a visszavonás előzményébe nem kerül. Eredmény: elkészült-e.
    async function makePlain(node, auto = false) {
      if (plainBusy.value) return false;
      const failed = text => { if (!auto) problem.value = text; return false; };
      if (liveStates.get(node.id) !== "ready") return failed("A képhez az oldalnak betöltve kell lennie.");
      plainBusy.value = true;
      plainRendering.add(node.id);
      live.web({webRendering: node.id, on: true});
      try {
        const wanted = [...new Set(sceneEdges.value.flatMap(edge => [[edge.source, edge.sourceAnchor], [edge.target.node, edge.target.anchor]]).filter(([other, anchor]) => other === node.id && anchor && !contentAnchor(anchor)).map(([, anchor]) => anchor))].slice(0, 64);
        // Szerveres kép: a szeletek már a szerveren vannak; a doboz ugyanúgy vált, mint a feltöltés után.
        const made = await serverRender(node, "plain", wanted);
        if (made?.failed && !made.quiet) rasterFallback(made.failed);
        const {version, info, missing} = made && !made.failed
          ? {version: made.version, missing: 0, info: {version: made.version, width: made.width, height: made.height, tiles: made.rows?.length > 1 ? made.rows : null,
              columns: made.columns?.length > 1 ? made.columns : null, span: made.span > 1.001 ? Math.round(made.span * 1e4) / 1e4 : 1, anchors: made.anchors ?? {}}}
          : await clientPlain(node, wanted);
        if (!version) return failed(missing);
        await preloadPlain(node, version, info);
        const current = nodeMap.value.get(node.id);
        if (!current) return false;
        plainInfo.set(node.id, markRaw(info));
        current.webPlain = version;
        current.webView = "plain";
        delete current.scroll;
        plainScroll.delete(node.id); plainLeft.delete(node.id);
        if (auto) {
          const base = historyBase?.nodes?.find(other => other.id === node.id);
          if (base) { base.webPlain = version; base.webView = "plain"; delete base.scroll; }
          markDirty();
        } else modified();
        if (missing && !auto) problem.value = "A kép elkészült, de " + missing + " kép vagy stílusfájl hiányzik róla.";
        return true;
      } catch (error) { return failed(error?.message || "Az oldal képének mentése nem sikerült."); }
      finally {
        plainBusy.value = false;
        plainRendering.delete(node.id);
        live.web({webRendering: node.id, on: false});
        // A képkészítés az oldal animációit nyugalmi állapotba tette: ha a doboz mégis élő maradt (hiba), újratöltődik.
        if (liveWebNode(nodeMap.value.get(node.id))) webFrames.reload(node.id);
      }
    }
    // A passzív kép a böngészőben: a betöltött élő ablak teljes oldalas másolata, raszterezve, szeletenként feltöltve.
    // Eredmény: {version, info, missing}, hibánál {missing: hibaüzenet} verzió nélkül.
    async function clientPlain(node, wanted) {
      const image = await captureFrame(webFrames, node.id, {anchors: wanted, full: true});
      if (image.error) return {missing: "Az oldal képe nem készült el: " + image.error};
      // A fejléc méretkorlátja miatt legfeljebb annyi elemhely megy, amennyi ~40 KB-ba fér (a vonalak horgonyai elöl).
      const targets = {};
      for (const [selector, rect] of [...wanted.map(selector => [selector, image.targets?.[selector]]), ...Object.entries(image.targets ?? {})]) {
        if (!rect || selector in targets) continue;
        targets[selector] = rect;
        if (encodeURIComponent(JSON.stringify(targets)).length > 40000) { delete targets[selector]; break; }
      }
      // Szeletek (legfeljebb 4096 × 4096 képpont): az első a fő kép (ez törli a régi szeleteket, és viszi a kísérő adatokat),
      // utána a többi; a doboz csak akkor vált az új változatra, ha mind felment.
      const address = "/api/web-snapshot/" + path + "?id=" + encodeURIComponent(node.id) + "&kind=plain";
      const result = await (await checked(await fetch(address, {method: "PUT",
        headers: {"Content-Type": image.type, "X-CSRF-Token": csrf, "X-ThinkNodes-Anchors": encodeURIComponent(JSON.stringify(targets)),
          "X-ThinkNodes-Tiles": image.rows.join(","), "X-ThinkNodes-Columns": image.columns.join(","), "X-ThinkNodes-Span": String(Math.round(image.span * 1e4) / 1e4)},
        body: image.blob}))).json();
      for (let part = 1; part < image.tiles.length; part++) {
        await checked(await fetch(address + "&part=" + part, {method: "PUT", headers: {"Content-Type": image.type, "X-CSRF-Token": csrf}, body: image.tiles[part].blob}));
      }
      // A kép mérete és elemhelyei már ismertek: a passzív nézet rögtön a végleges elrendezéssel rajzolódik (nem kéri le).
      const info = {version: result.version, width: image.width, height: image.height, tiles: image.rows.length > 1 ? image.rows : null,
        columns: image.columns.length > 1 ? image.columns : null, span: image.span > 1.001 ? Math.round(image.span * 1e4) / 1e4 : 1, anchors: targets};
      return {version: result.version, info, missing: image.missing};
    }
    // A pillanatkép horgony-helyei (a kép kísérője): változatonként egyszer kérjük le.
    const snapshotAnchors = reactive(new Map());   // doboz → {version, anchors, width, height}
    // A pillanatkép más oldalarányú, mint a doboz (a dobozt a kép készülte óta átméretezték): a kép a dobozban vágva /
    // nagyítva látszana, ezért nem helyettesíti az élő ablakot (livePictured), és új kép készül (autoSnapshot).
    function snapshotStale(node) {
      const side = node?.webSnapshot ? snapshotAnchors.get(node.id) : null;
      if (!side || side.version !== node.webSnapshot || !(side.width > 0) || !(side.height > 0) || !(node.width > 0) || !(node.height > 0)) return false;
      // Böngészőben készült (gyengébb: Safariban csúnya árnyékok, hiányzó képek) pillanatkép bekapcsolt szerveres
      // raszterezésnél: a szerver újrakészíti.
      if (serverRasterOn && !serverRasterOff && side.server === false) return true;
      return Math.abs(side.width / side.height / (node.width / node.height) - 1) > .02;
    }
    function trackSnapshot(node) {
      const known = snapshotAnchors.get(node.id);
      if (known?.version === node.webSnapshot) return;
      snapshotAnchors.set(node.id, markRaw({version: node.webSnapshot, anchors: known?.anchors ?? {}}));
      fetch(snapshotURL(node, "&anchors=1&size=1")).then(response => {
        // A kép már nincs meg (az oldaltérképen törölték): a doboz a tartalékot mutatja, és új kép készül.
        if (response.status === 404 && nodeMap.value.get(node.id)?.webSnapshot === node.webSnapshot) { snapshotLost.add(node.id); autoSnapshot(node.id); }
        return response.ok ? response.json() : null;
      }).then(side => {
        if (side && nodeMap.value.get(node.id)?.webSnapshot === node.webSnapshot)
          snapshotAnchors.set(node.id, markRaw({version: node.webSnapshot, anchors: side.anchors ?? {}, width: side.width, height: side.height, server: side.server === true}));
      }).catch(() => {});
    }
    // Kép mód: a teljes oldal képe görgethető elemben (ugyanaz a görgetés, megosztás és mentés, mint a szövegfájl dobozán:
    // shareScroll / applyScroll / receiveScroll – a görgő csak a kijelölt dobozon görget).
    function renderPlain(node) {
      queueMicrotask(() => trackPlain(node));
      const info = plainInfo.get(node.id), known = info?.version === node.webPlain && info.width ? info : null;
      const rows = known?.tiles ?? [null], columns = known?.columns ?? [null], span = known?.span ?? 1;
      const columnWidth = column => columns[column] ?? known?.width ?? 1;
      // Az első rajzoláskor a nézethez illő felbontás (fél / teljes) azonnal eldől; később a nagyítás végén vált.
      let half = plainHalf.has(node.id);
      if (known && !plainLevelSeen.has(node.id)) {
        plainLevelSeen.add(node.id);
        half = plainHalfWanted(node, known);
        if (half) queueMicrotask(() => plainHalf.add(node.id));
      }
      const follow = el => {
        const y = el.scrollTop, x = el.scrollLeft, wide = el.clientWidth;
        if ((plainScroll.get(node.id) ?? 0) !== y) plainScroll.set(node.id, y);
        if ((plainLeft.get(node.id) ?? 0) !== x) plainLeft.set(node.id, x);
        if (wide && plainWide.get(node.id) !== wide) plainWide.set(node.id, wide);
      };
      return htmlFrame({key: "plain", class: "web-plain-frame", x: -node.width / 2, y: -node.height / 2, width: Math.max(1, node.width), height: Math.max(1, node.height)}, [h("div", {class: "web-plain-host"}, [
        h("div", {class: "node-note web-plain",
          onPointerdown: e => scrollbarPress(e, node), onMousedown: e => scrollbarPress(e, node), onTouchstart: e => scrollbarPress(e, node), onWheel: e => stopScroll(e, node),
          onScroll: e => { follow(e.currentTarget); shareScroll(node, e.currentTarget); refreshPlainLevels(); },
          onVnodeMounted: ({el}) => { applyScroll(node, el, true); follow(el); refreshPlainLevels(); },
          // Kijelöléskor a doboz elemei közé új réteg kerül, és a Vue a képet áthelyezi a DOM-ban: a kivett és visszatett
          // elem görgetési helye elveszne (esemény nélkül 0-ra áll) – a frissítés előtti hely visszaáll.
          onVnodeBeforeUpdate: ({el}) => { el.__kept = [el.scrollLeft, el.scrollTop]; },
          onVnodeUpdated: ({el}) => {
            const kept = el.__kept; el.__kept = null;
            if (kept && (el.scrollLeft !== kept[0] || el.scrollTop !== kept[1])) { el.scrollLeft = kept[0]; el.scrollTop = kept[1]; }
            applyScroll(node, el);
          }}, [
          // Szeletrács (sorfolytonos): a szeletek mérete a kísérő adatokból ismert (`aspect-ratio`), így a betöltés előtt is
          // megvan a helyük (a görgetés és a kötések nem ugranak), és a böngésző csak a látható szeleteket tölti be. A
          // doboznál nem szélesebb oldal egy oszlop a doboz szélességében; a szélesebb vízszintesen is görgethető.
          h("div", {class: "web-plain-grid", style: {width: span > 1 ? span * 100 + "%" : undefined,
            gridTemplateColumns: columns.length > 1 ? columns.map(wide => wide + "fr").join(" ") : undefined}},
            rows.flatMap((tall, row) => columns.map((_, column) => { const part = row * columns.length + column;
              return h("img", {key: part, src: plainURL(node, (part ? "&part=" + part : "") + (half ? "&half=1" : "")), alt: "", draggable: false,
                loading: part ? "lazy" : undefined, decoding: "async", style: tall ? {aspectRatio: columnWidth(column) + " / " + tall} : undefined,
                onLoad: e => { const el = e.currentTarget.closest(".web-plain"); if (el) { applyScroll(node, el, true); follow(el); } refreshPlainLevels(); }}); }))),
        ]),
        // Nagyítás közben a szeletrács helyett ez látszik: a doboz látható részének képernyőméretű képe (plainZoomPictures).
        h("img", {key: "zoom", class: "web-plain-zoom", alt: "", draggable: false}),
      ])]);
    }
    // GitHub-nézetű doboz (`node.github`): a szöveg a .md fájldoboz nézetével (FormattedText, sima sortöréssel), a
    // címketerület bal felső sarkától, a dobozra vágva (Rendering.swift gitHubLabelArea párja). Szerkesztéskor a doboz
    // szokott szerkesztője áll a helyén.
    function renderGitHubLabel(node, drawn, color) {
      const area = labelArea(drawn), width = Math.max(10, area.width), height = Math.max(0, area.height);
      return htmlFrame({key: "github", class: "node-github", x: -width / 2, y: -height / 2, width, height, "pointer-events": "none"}, [
        h("div", {style: {width: width + "px", height: height + "px", overflow: "hidden", color, fontSize: node.fontSize + "px"}},
          [h(FormattedText, {source: node.text, breaks: true, justified: !!node.justified})])]);
    }
    // Sorkizárt sor attribútumai: kulcs a pontos hossz megjegyzéséhez és az eltolások listája.
    function justified(line, node) {
      if (line.justifyWidth === undefined) return undefined;
      const family = fontFamily(node.font);
      const runs = line.runs.map(run => ({text: run.text, weight: run.format?.bold ? 700 : line.weight,
        italic: !!run.format?.italic, family: run.format?.code ? "monospace" : family}));
      const key = family + "|" + line.size + "|" + runs.map(run => (run.italic ? "i" : "") + run.weight + (run.family === family ? "" : "m") + ":" + run.text).join("|");
      return {"data-justify-key": key, dx: justifyShifts(runs, line.size, line.justifyWidth, key)};
    }
    // `reachX`, `reachY` ("dom" rajzoló): a doboz elemének fél mérete – a doboz festési egységének határát két szinte
    // láthatatlan pont rögzíti az elem sarkaiban. A Chrome minden olyan újrafestésnél a teljes lapot újrarétegezi, ahol
    // egy festési egység határa megváltozik (vastagabb keret, megjelenő fogó vagy jelölés); rögzített határral a
    // kijelölés csak újrafestés. Ugyanezért a menet közben megjelenő kitöltött téglalapok lekerekítettek (`softRect`):
    // a sima kitöltött téglalap megjelenése / eltűnése is újrarétegezés (PERF.md 10. szabály).
    // HTML-tartalmú-e a doboz most (docs/foreignobject-kivaltasa-plan.md 3–4.): fájl, grafikon, kép módú .web, GitHub-nézet,
    // előnézetes doboz megjegyzése, szerkesztés a dobozon (szöveg, név, felirat). Ilyenkor a doboz három testvérelem a
    // világban: a doboz SVG-je (NodeBox), fölötte a HTML-rétege (NodeHtml), legfelül a kerete és a fogói (NodeTop).
    function hasHtml(node, ui = nodeUiOf(node.id)) {
      return !!(node.file || node.type === "chart" || plainWebNode(node) || ui.editing || (ui.texting && editsOnBox(node))
        || (isBox(node) && nameEdit.value === node.id) || (node.type === "box" && node.github && node.text?.trim())
        || previewComment(node, false));
    }
    // Előnézetes doboz megjegyzése a doboz alatt (kikapcsolt előnézetnél a szöveg a dobozban van, Rendering.swift noteBelow).
    const previewComment = (node, editing) => node.type === "preview" && (node.link?.kind === "web" || !node.staticPreview) && !!(editing || node.text?.trim());
    // Sima doboz megjegyzése a doboz alatt (`comment`): nyugalomban SVG-szöveg a doboz rajzában (nem kell hozzá HTML-réteg;
    // a sorok, a betű és a hely a fájldoboz megjegyzésével és a szerver rajzával egyezik: StaticBoxes.swift staticBelow),
    // szerkesztéskor ugyanaz a helyben írható mező, mint a fájldobozé (renderComment) – egyszerre csak az egyik látszik.
    const commentStep = 13 * 1.35;
    function renderBoxComment(node) {
      if (node.type !== "box" || !node.comment?.trim()) return null;
      const top = node.height / 2 + 6;
      return h("text", {key: "box-comment", class: "node-comment node-comment-text", "text-anchor": "middle", "font-family": "system-ui, sans-serif",
        "font-size": 13, "xml:space": "preserve", "pointer-events": "none"},
        visibleComment(node).map((row, index) => h("tspan", {x: 0, y: top + index * commentStep + commentStep / 2 + 13 * .35,
          fill: outsideInk(node, node.position.y + top + index * commentStep + commentStep / 2)},
          fitCaption(row, 13, Math.max(10, node.width)))));
    }
    function renderPreviewComment(node, editing) {
      if (node.type === "box") {
        if (!editing) return null;
        return htmlFrame({key: "comment", x: -node.width/2, y: node.height/2, width: node.width, height: 4000,
          "pointer-events": "none"}, [h("div", {class: "node-below", style: {color: outsideInk(node, node.position.y + node.height / 2 + 15)}}, [renderComment(node, true)])]);
      }
      if (!previewComment(node, editing)) return null;
      return htmlFrame({key: "comment", x: -node.width/2, y: node.height/2, width: node.width, height: 4000,
        "pointer-events": "none"}, [h("div", {class: "node-below", style: {color: outsideInk(node, node.position.y + node.height / 2 + 15)}}, [renderComment(node, editing)])]);
    }
    // Felirat / szöveg mezője a vásznon (editOverlay) a doboz szövegének helyén; csomóponton a kör jobb oldalán.
    function nodeOverlay(node, layout = nodeLayout(node)) {
      const junction = isJunction(node);
      return editOverlay(node, junction ? node.width/2 + 2 : -node.width/2,
        junction ? -14 : (layout.lines[0]?.y ?? (node.file ? node.height/2 - 20 : 0)) - 18,
        junction ? 180 : node.width, editKey.value === "text" && !junction ? Math.max(34, node.height/2) : 28);
    }
    // A más kijelölésének izzása csak kis, nem konténer dobozon pulzál. A pulzálás (átlátszóság) minden képkockában
    // újrafesti az izzás teljes területét a benne lévő tartalommal együtt: egy kódot tartalmazó konténeren (509 × 707,
    // test/programozas „Projekt”) a többiek szerkesztője a kijelölés végéig akadozott (egér, pásztázás; 2026-12-14).
    const calmGlowArea = 240 * 240;
    const calmGlow = node => node.container || node.type === "web" || node.width * node.height > calmGlowArea ? "" : undefined;
    // Más felhasználó kijelölése (és az illesztés célja): a doboz körvonala az ő színével, glow-val.
    function peerFrameOf(node, ui) {
      if (!ui.peerColor && !ui.snap) return null;
      const [outline, dimensions] = selectionOutline(isJunction(node) ? graphics.value.junction ?? "ellipse" : node.shape, node.width, node.height);
      const color = ui.peerColor ?? selectionTint();
      return h(outline, {"data-editor-only": "", ...dimensions, class: "selection-glow", "data-calm": calmGlow(node), color, filter: glow("peer", color, node), fill: "none",
        stroke: color, "stroke-width": 3, "pointer-events": "none"});
    }
    // Átméretezés közben a képet tartalmazó dobozon (kép, előnézet) középen a méret, a kép 50%-kal sötétebb.
    function sizeBadgeOf(node, ui) {
      if (!(ui.resizing && (isImage(node) || node.type === "preview"))) return null;
      return h("g", {class: "resize-size", "pointer-events": "none"}, [
        h(...(() => { const [tag, attrs] = boxShapeGeometry(node); return [tag, {...attrs, fill: "#000", "fill-opacity": .5, stroke: "none"}]; })()),
        h("text", {x: 0, y: 0, "text-anchor": "middle", "dominant-baseline": "central", fill: "#fff",
          "font-size": 14 / view.value.k, "font-weight": 600}, Math.round(node.width) + " × " + Math.round(node.height)),
      ]);
    }
    // A doboz HTML-részei a renderNode sorrendjében (a doboz közepéhez képest elhelyezve, htmlFrame).
    function nodeHtmlParts(node, ui) {
      const destination = linkDestination(node.link), commentEditing = ui.editing && editsCommentInPlace(node);
      const github = node.type === "box" && node.github && !!node.text?.trim();
      return [
        node.file ? renderFileBox(node, destination, commentEditing) : node.type === "chart" ? renderChartBox(node, commentEditing) : null,
        plainWebNode(node) ? renderPlain(node) : null,
        ui.texting && editsOnBox(node) ? renderBoxEditor(node) : github ? renderGitHubLabel(node, node, boxInk(node)) : null,
        isBox(node) && nameEdit.value === node.id ? renderBoxNameEdit(node, node) : null,
        ui.editing ? nodeOverlay(node) : null,
        renderPreviewComment(node, commentEditing),
      ];
    }

    function renderNode(node, reachX, reachY) {
      const drawn = node;
      const layout = nodeLayout(node);
      const position = renderPosition(node);
      // A dobozra vonatkozó jelzők (syncUi): kijelölés, foglaltság, mozdulat. Két eset: a saját kijelölés (világosabb
      // doboz, vastagabb keret, glow nélkül) és a többi felhasználó kijelölése (az ő színükkel pulzáló glow).
      const ui = nodeUiOf(node.id);
      // HTML-tartalmú doboz: a tartalom a doboz HTML-rétegében (NodeHtml), a keret és a fogók a felső rétegben (NodeTop).
      const layered = hasHtml(node, ui);
      // A megjegyzés a helyén írható (renderComment); a többi doboznál a vásznon megjelenő mező (editOverlay).
      const commentEditing = ui.editing && editsCommentInPlace(node);
      const owner = ui.claimed, peerOwner = ui.peerColor ? {color: ui.peerColor} : null, ownSelected = ui.own;
      const destination = linkDestination(node.link);
      const junction = isJunction(node);

      const textDrag = ui.textDrag ? gesture.value : null;
      const [, , inset] = shapeLabelRatios(node.shape);
      const [outline, dimensions] = selectionOutline(junction ? graphics.value.junction ?? "ellipse" : drawn.shape, drawn.width, drawn.height);
      // Más felhasználó kijelölése (és az illesztés célja). Szöveges képernyőn szaggatott, körbefutó keret (app.css), a doboz
      // rajza fölött, hogy a Kiemelés árnyéka ne takarja ki; más témában a doboz alatt, glow-val.
      const peerFrame = peerFrameOf(drawn, ui);
      // .web doboz: a kijelölés a tartalom fölött (webSelection); betöltött élő ablaknál az ablak fölötti rétegben.
      const webBox = node.link?.kind === "web", liveShown = webBox && liveWebNode(node) && liveStates.get(node.id) === "ready";
      const strong = false;  // a Félkövér/Dőlt/Aláhúzott gombok megszűntek; a markdown formázás marad
      // A szöveg kulcsa a sorok tartalma: ha a tördelés megváltozik (gépelés, körbefuttatás a mozgó doboz körül), a teljes
      // <text> egy lépésben cserélődik. Soronkénti átírásnál a Safari minden beszúrt / törölt tspan után újraépítette a
      // teljes szöveg elrendezését (egy képkockában 200–290 módosítás, 200–300 ms). Ha csak a sorok helye változik, a
      // kulcs ugyanaz marad, és csak az x / y attribútumok frissülnek.
      // A szöveg színe: a beállított szín, vagy ha a felületen nem olvasható, a téma tintájának jobb változata (boxInk).
      const labelFill = boxInk(node);
      const github = node.type === "box" && node.github && !!node.text?.trim();
      const labels = ui.texting && editsOnBox(node) ? (layered ? null : renderBoxEditor(node)) : github ? (layered ? null : renderGitHubLabel(node, drawn, labelFill)) : layout.lines.length ? h("text", {key: layout.lines.map(line => line.text).join("\n"),
          class: layout.source ? "node-text md-source" : "node-text", "font-family": fontFamily(node.font), "pointer-events": "none",
          // A szavak közti több szóköz is látszik (wrapRuns megtartja; a sorok szélein nincs szóköz).
          "xml:space": "preserve"},
          layout.lines.map(line => h("tspan", {
            "data-body-row": "",
            "pointer-events": "visiblePainted",
            onPointerdown: e => {
              if (readOnly || !e.ctrlKey || !e.altKey || ![0,2].includes(e.button) || occupied(node.id) || ancestors(node,nodeMap.value).some(n => n.locked)) return;
              const rows = Array.from(e.currentTarget.parentNode?.querySelectorAll?.("[data-body-row]") ?? [], row => row.getBBox());
              const bounds = rows.length ? {
                left: Math.min(...rows.map(r => r.x)), right: Math.max(...rows.map(r => r.x+r.width)),
                top: Math.min(...rows.map(r => r.y)), bottom: Math.max(...rows.map(r => r.y+r.height)),
              } : undefined;
              beginDrag(e,"text",{nodeID: node.id, bounds});
              claimGesture(node);
            },
            x: line.x + (textDrag ? textDrag.delta.x : 0),
            y: line.y + (textDrag ? textDrag.delta.y : 0), "text-anchor": line.anchor,
            "data-justify": line.justifyWidth, fill: labelFill, color: layout.source ? labelFill : undefined, "font-size": line.size, "font-weight": line.weight,
            // Sorkizárás: a szóközök tágítása `dx` listával, a rajzolás előtt kiszámolva (Public/justify.js justifyShifts).
            ...justified(line, node),
          }, line.runs.map(run => {
            // Forrásnézet: a szakasz a színezés osztályával (app.css .md-source).
            if (run.kind) return h("tspan", {class: "hl-" + run.kind}, run.text);
            const format = run.format || {};
            if (!format.bold && !format.italic && !format.code && !format.link && !format.strike) return run.text;
            return h("tspan", {"font-weight": format.bold ? (strong ? 900 : 700) : undefined,
              "font-size": format.bold && strong ? line.size * 1.1 : undefined,
              "font-style": format.italic ? "italic" : undefined, "font-family": format.code ? "monospace" : undefined,
              "xml:space": format.code ? "preserve" : undefined,
              "text-decoration": [format.link && "underline", format.strike && "line-through"].filter(Boolean).join(" ") || undefined}, run.text);
          })))) : null;
      // A doboz neve a doboz fölött (geometry.js nameLayout); szerkesztéskor helyette a szerkeszthető felirat.
      const boxName = isBox(node) ? (nameEdit.value === node.id ? (layered ? null : renderBoxNameEdit(node, drawn)) : renderBoxName(node, drawn)) : null;
      const problemText = structureProblems.value.size ? structureProblems.value.get(node.id) : undefined;
      const overlapMark = node.structure ? renderOverlapMark(node, drawn) : null;
      const webClip = "web-clip-" + node.id;
      // .web előnézet a doboz méretében (8-as lépés, WebScreenshot.boxSize); húzás közben a korábbi kép marad,
      // elengedéskor új renderelés.
      const step = value => Math.round(Math.min(Math.max(value, 64), boxLimits.webSide) / 8) * 8;
      const previewSize = "?w=" + step(drawn.width) + "&h=" + step(drawn.height);
      if (destination?.preview && (!gesture.value || !previewRatios.has(node.id))) previewRatios.set(node.id, previewSize);
      function snapshotHref(node) {
        if (!node.webSnapshot) return null;
        queueMicrotask(() => trackSnapshot(node));
        return snapshotLost.has(node.id) ? null : snapshotURL(node);
      }
      // A .web doboz képe (az élő ablak alatt; betöltésig, hibánál és kiszorult ablaknál látszik): a látott állapot helyi
      // képe, a doboz képe (pillanatkép), a kézzel feltöltött tartalék, végül a .web mappa saját képe vagy a helyettesítő
      // kártya. Ha az oldal nem töltődött be, a kézzel feltöltött kép az első.
      function webImageHref(node, destination) {
        const snapshot = snapshotHref(node), manual = manualURL(node);
        const pictured = manual && liveStates.get(node.id) === "failed" ? manual : snapshot ?? manual;
        return localViewOf(node)?.url ?? pictured ?? destination.preview + previewRatios.get(node.id);
      }
      // YouTube-videóra mutató külső link: a lap mappájában tárolt bélyegkép (a doboz méretéhez illő felbontásban).
      const video = node.link?.kind === "url" ? youtubeID(node.link.target) : null;
      const linkPreview = isBox(node) && destination?.preview && layout.webPreview ? h("g", {"pointer-events": "none"}, [
        h("clipPath", {id: webClip}, [h(...boxShapeGeometry(drawn))]),
        h("image", {class: "node-link-preview node-site-preview", href: video ? youtubeThumbURL(path, video, node.width, node.height)
          : node.link.kind !== "web" ? destination.preview : webImageHref(node, destination),
          x: -drawn.width/2, y: -drawn.height/2, width: Math.max(1, drawn.width), height: Math.max(1, drawn.height),
          preserveAspectRatio: node.link.kind === "web" ? "xMidYMin slice" : "xMidYMid slice", "clip-path": "url(#" + webClip + ")"})])
      : isBox(node) && destination?.preview && layout.previewSpace ? h("image", {class: "node-link-preview",
        href: destination.preview, x: -drawn.width/2*inset + 6, y: -drawn.height/2*inset + 6,
        width: Math.max(1, drawn.width*inset - 12), height: Math.max(1, layout.previewSpace - 6),
        preserveAspectRatio: "xMidYMid meet", "pointer-events": "none"}) : null;
      // Publikus .web: pillangó ikon a doboz felett középen.
      // Átméretezés közben a képet tartalmazó dobozon (kép, előnézet) középen a méret, a kép 50%-kal sötétebb.
      const sizeBadge = layered ? null : sizeBadgeOf(drawn, ui);
      const publicMark = (node.link?.kind === "web" || node.file) && node.webPublic ? h("svg", {class: "ui-icon web-public-mark", "pointer-events": "none",
        x: -10, y: -drawn.height/2 - (node.file ? 54 : node.type === "preview" ? 44 : 26), width: 20, height: 20, viewBox: "0 0 24 24", color: paint(node.textColor, 1)},
        [h("use", {href: "/icons.svg#butterfly"})]) : null;
      // Felirat írása közben a mező áll a helyén (editOverlay), a rajzolt felirat nem látszik alatta (egy réteg).
      // Csomópont címkéje: kézi szögnél ±90°-on túl megfordítva, automatikus módban vízszintesen a szabadabb oldalon
      // (geometry.js junctionLabelPlacement). A csomópont minden vonal és doboz fölött áll (DomScene), így a címke is.
      const place = junction && node.text && !ui.editing ? junctionLabelPlacement(drawn, node.labelAuto ? junctionDirections(drawn) : []) : null;
      const junctionLabel = place ? h("g", {class: "node-label-turn", transform: "rotate(" + place.angle + ")"}, [
        h("text", {class: "node-label", x: place.x, y: place.y, "text-anchor": place.anchor === "start" ? undefined : place.anchor,
          fill: paint(node.textColor, 1), "font-size": 14}, node.text)]) : null;
      return h("g", {key: node.id, "data-node": node.id, "data-type": node.type, "data-width": drawn.width, "data-height": drawn.height, tabindex: 0,
        role: rootType(node.type) === "audio" ? "group" : "button",
        "aria-label": nodeName(node), "data-link": destination ? "" : undefined,
        class: [nodeClasses(node, ui.container), {"editing-object": ui.editing, occupied: ui.occupied, claimed: owner, "own-selected": ownSelected, "schema-invalid": !!problemText}],
        transform: "translate(" + position.x + " " + position.y + ")",
        ...nodeEvents(node, destination, layout),
      }, [
        reachX ? h("path", {key: "pins", class: "node-pins", "data-editor-only": "", d: "M" + (1 - reachX) + " " + (1 - reachY) + "h1M" + (reachX - 2) + " " + (reachY - 2) + "h1",
          stroke: "#000", "stroke-opacity": .004, "stroke-width": 1, fill: "none", "pointer-events": "none"}) : null,
        terminal() || webBox ? null : peerFrame,
        // Saját kijelölés látható felület nélküli objektumon (Free doboz, átlátszó kép, csomópont): vékony, nyugodt körvonal.
        // Keret nélküli témában (themeFrameless) a kitöltött dobozon sincs vastagodó keret, ezért ott is ez jelzi a kijelölést.
        ownSelected && !peerOwner && (junction || backgroundMode(node) === "free" || isImage(node) || themeFrameless())
          ? h(outline, {"data-editor-only": "", ...dimensions, class: "selection-own", filter: glow("ownFrame", selectionTint(), node), fill: "none", stroke: selectionTint(), "stroke-width": 2.5, "pointer-events": "none"}) : null,
        ui.candidate ? h(outline, {"data-editor-only": "", ...dimensions, class: "search-candidate", "stroke-width": 3}) : null,
        ...animateBox(isBox(node) ? node.animation : undefined, [
          terminal() && ownSelected && node.elevated ? null : elevationShadow(drawn),
          // Szöveges képernyő: a kijelölt objektum kis kemény árnyéka (terminalShadow).
          terminal() && ownSelected ? terminalShadow(drawn, true) : null,
          shape(drawn, !!destination, ui.drop),
          // Saját kijelölés: világosabb felület, szűrő nélkül (app.css .selection-own-tint).
          // .web dobozon nincs (a tartalom takarja; a beszúrt elem miatt a Vue a képet áthelyezte, és a görgetése, sávhúzása megszakadt).
          ownSelected && isBox(node) && node.link?.kind !== "web" && !ui.drop && backgroundMode(node) !== "free" && !sketchedBox(node)
            ? h(boxShapeGeometry(drawn)[0], {...softRect(...boxShapeGeometry(drawn)), "data-editor-only": "", class: "selection-own-tint", "aria-hidden": "true"}) : null,
          layered ? null : node.file ? renderFileBox(node, destination, commentEditing) : node.type === "chart" ? renderChartBox(node, commentEditing) : null,
          junctionLabel,
          plainWebNode(node) ? (layered ? null : renderPlain(node)) : linkPreview,
          // .web doboz: a kijelölés (mint a sima dobozé) a tartalom fölött – a felület kerete és a többiek glow-ja a kép alatt
          // nem látszana. A betöltött élő ablakon az ablak fölötti rétegben (LiveFrame), itt nem.
          ...(webBox && !liveShown && !layered ? webSelection(drawn, ownSelected && !peerOwner, peerOwner?.color) : []),
          video && linkPreview ? renderVideoControl(node, drawn, video) : null,
          layered ? null : frameOutline(drawn),
          sizeBadge,
          publicMark,
          // A szöveg közvetlenül a doboz csoportjában van (nincs dobozonkénti vágás): az elrendezés eleve a dobozon belül tartja.
          labels,
          boxName,
          // Buboréksúgó (`hint`: pl. a JSON Schema leírása): a böngésző saját súgója, a vásznon nem foglal helyet.
          node.hint || problemText ? h("title", {key: "hint"}, [problemText, node.hint].filter(Boolean).join("\n\n")) : null,
          overlapMark,
          // Csomópont: a mező a felirat helyén (a kör jobb oldalán), a felirat hosszához elég széles – a csomópont maga
          // csak 12 egység, abban a begépelt szöveg nem látszott (csak az Enter után, a mentett feliratban).
          ui.editing && !layered ? nodeOverlay(node, layout) : null,
          isBox(node) && node.link ? renderLinkMarker(drawn, destination, node.type === "preview") : null,
          // Kikapcsolt előnézetnél (staticPreview) a szöveg a dobozban van, alatta nem ismétlődik (Rendering.swift noteBelow).
          layered ? null : renderPreviewComment(node, commentEditing),
          // Sima doboz megjegyzése: írás közben a mező áll a helyén (egy réteg).
          commentEditing ? null : renderBoxComment(node),
        ]),
        terminal() && !webBox && !layered ? peerFrame : null,
        ...(layered ? [] : nodeHandles(drawn, ui)),
      ]);
    }
    // A doboz átméretező fogói: Alt lenyomva a négy sarokban; egyedül kijelölt dobozon a jobb alsó sarokban.
    function nodeHandles(drawn, ui) {
      const node = drawn, junction = isJunction(node);
      return [
        ...(ui.resize && gesture.value?.type !== "rectangle" && !ui.occupied && !ancestors(node, nodeMap.value).some(n => n.locked)
          ? [[-1,-1], [1,-1], [1,1], [-1,1]].map(([sx, sy]) => resizeHandle(sx*drawn.width/2, sy*drawn.height/2, {
              cursor: sx === sy ? "nwse-resize" : "nesw-resize", onPointerdown: e => pressCorner(e, node, sx, sy)})) : []),
        // Egyedül kijelölt doboz: a jobb alsó sarka billentyű nélkül is fogható (átméretezés, mint Alt+húzással); a fogó
        // látszik, a fogható terület a jelnél nagyobb.
        // Alt lenyomva az Alt+húzásos fogók látszanak (a mutató alatti dobozon), ez a fogó nem.
        ...(ui.single && !ui.resize && !alt.value && !junction && !ui.occupied && !ui.texting && !ui.editing && gesture.value?.type !== "rectangle"
          && !(gesture.value?.type === "move" && gesture.value.moved) && !ancestors(node, nodeMap.value).some(n => n.locked) ? (() => {
            // A fogó csak akkor látszik, ha a mutató a sarok közelében van (app.css .node-grip-hit:hover + .node-grip).
            const k = zoomScale.value, reach = 14 / k, x = drawn.width / 2, y = drawn.height / 2;
            return [
              h("rect", {key: "grip-hit", "data-editor-only": "", class: "node-grip-hit", x: x - reach, y: y - reach, width: 2 * reach, height: 2 * reach,
                // "dom" rajzoló: a fogható terület nem festődik (kitöltés nélkül, `pointer-events: all`), így kicsinyítve sem
                // növeli a doboz festési egységének határát (lásd renderNode: rögzítő pontok).
                fill: "none", "pointer-events": "all", cursor: "nwse-resize", onPointerdown: e => pressCorner(e, node, 1, 1, true)}),
              resizeHandle(x, y, {key: "grip", class: "node-grip", "pointer-events": "none"}),
            ];
          })() : []),
      ];
    }

    // A doboz eseménykezelői: a doboz csoportján (renderNode) és a HTML-rétegén (NodeHtml) ugyanezek – a réteg a doboz
    // része (kijelölés, húzás, dupla kattintás, helyi menü).
    function nodeEvents(node, destination = linkDestination(node.link), layout = nodeLayout(node)) {
      return {
        onPointerenter: event => {
          // Buboréksúgó: csak a doboz saját szövegéhez, ha a dobozban nem fér el (a megjegyzés mindig teljesen látszik).
          const tooltip = !hasComment(node) && isBox(node) && layout.overflow;
          if (!gesture.value && tooltip && node.text && tableEdit.value?.id !== node.id) showTooltip(event, async signal => {
            // A doboz szövege formázott markdown.
            const result = await checked(await fetch("/api/text", {method: "POST", signal,
              headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf}, body: JSON.stringify({text: node.text, breaks: true})}));
            const html = '<div class="md-github">' + await result.text() + "</div>";
            return node.uppercase ? '<div class="is-uppercase">' + html + "</div>" : html;
          }, node.justified, tooltipColors(node), node.alignment ?? "center");
        },
        onPointerleave: hideTooltip,
        onPointerdown: event => { hideTooltip(); pressNode(event, node); },
        onDblclick: event => {
          event.stopPropagation();
          // Shift + dupla kattintás: a doboz nevének szerkesztése (a két Shift-kattintás a csoportos kijelölést
          // kétszer váltja, így az változatlan marad).
          if (event.shiftKey && !event.altKey && isBox(node)) { startNameEdit(node); return; }
          // Előnézetes (linkes) doboz: dupla kattintás megnyitja a linket; Alt-tal a szerkesztés marad.
          // Élő weboldal: már az első kattintás interaktívvá teszi (finishPointer); a megnyitás a hivatkozásikonnal marad.
          if (liveWebNode(node) && !event.altKey) { enterLive(node.id); return; }
          if (node.type === "preview" && destination && !event.altKey) { followBoxLink(destination); return; }
          // Táblázat és CSV: dupla kattintás a cellák szerkesztése (docs/EXCEL.md 6. fejezet); Alt-tal a tulajdonságpanel.
          if (isGrid(node) && !event.altKey) { startTableEdit(node, clickedCell(event, node)); return; }
          if (isGrid(node) || node.type === "chart") { editObject("node", node.id, true); return; }
          // Szövegfájl: dupla kattintás a dobozon szerkesztés; Alt-tal a tulajdonságpanel.
          if (isTextFile(node) && !event.altKey) { startTextEdit(node, {at: event}); return; }
          // Doboz: a saját szövege is a dobozon szerkeszthető; Alt-tal a tulajdonságpanel szövegmezője.
          if (editsOnBox(node) && !event.altKey) { startTextEdit(node, {at: event}); return; }
          editObject("node", node.id, event.altKey ? "text" : true);
        },
        onContextmenu: event => context(event, "node", node.id),
        onKeydown: event => {
          if (event.key === "Enter" && event.shiftKey) openProperties("node", node.id);
        },
      };
    }

    // Átméretező fogó a téma szerint (graphics.handle, ennek híján: Liquid Glass – kör, szabadkézi – telt pötty,
    // tervrajz – rombusz, üveg – lekerekített négyzet, alap – négyzet). Nagyítástól független méretű; a színét az app.css adja.
    function resizeHandle(x, y, attributes) {
      const k = zoomScale.value, r = 5 / k, {glass, grid} = graphics.value;
      const kind = graphics.value.handle ?? (liquid() ? "circle" : sketching() ? "dot" : grid === "drafting" ? "diamond" : glass ? "rounded" : "square");
      const common = {"data-editor-only": "", ...attributes, class: ["node-handle", "handle-" + kind, attributes.class], "stroke-width": 1.4 / k};
      if (kind === "circle" || kind === "dot") return h("circle", {...common, cx: x, cy: y, r: r * 1.1});
      if (kind === "diamond") return h("path", {...common, d: `M${x} ${y - r * 1.3}L${x + r * 1.3} ${y}L${x} ${y + r * 1.3}L${x - r * 1.3} ${y}Z`});
      return h("rect", {...common, x: x - r, y: y - r, width: 2 * r, height: 2 * r, rx: kind === "rounded" ? 2.5 / k : .01});
    }
    // "dom" rajzoló: a menet közben megjelenő kitöltött téglalap alig észrevehetően lekerekített (lásd renderNode).
    function softRect(tag, attributes) { return tag === "rect" && !attributes.rx ? {...attributes, rx: .01} : attributes; }

    // A csomópont vonalainak iránya a középpontjából (a másik vég doboza vagy szabad pontja felé): az automatikus címkéhez.
    function junctionDirections(node) {
      const directions = [];
      for (const edge of board.value?.edges ?? []) {
        const other = edge.source === node.id ? (edge.target.node ? drawnNode(edge.target.node)?.position : edge.target.point)
          : edge.target.node === node.id ? (edge.source ? drawnNode(edge.source)?.position : edge.sourcePoint) : null;
        if (other) directions.push({x: other.x - node.position.x, y: other.y - node.position.y});
      }
      return directions;
    }
    function renderJunctionHandles() {
      // Transparent centers keep junctions reachable under the wires' wider hit areas.
      const handles = orderedNodes.value.filter(isJunction).map(node => {
        const drawn = drawnNode(node.id);
        // Bő fogható terület: a kör körül nagyítástól független, 13 képpontos átlátszó sáv (a vonalvég fogantyúja fölött),
        // így a csomópont könnyen kijelölhető; a vonalat távolabb, a hosszában is meg lehet fogni.
        return h("circle", {key: node.id, "data-node": node.id,
          cx: drawn.position.x, cy: drawn.position.y, r: drawn.width/2, fill: "transparent", stroke: "transparent",
          "stroke-width": 26, "vector-effect": "non-scaling-stroke", "pointer-events": "all",
          class: "junction-handle", onPointerdown: event => pressNode(event,node),
          onContextmenu: event => context(event,"node",node.id),
          onDblclick: event => { event.stopPropagation(); editObject("node",node.id,true); }});
      });
      return h("g", {"data-editor-only": ""}, handles);
    }

    function renderArrow(head, color) {
      if (!head.visible) return null;
      return h("path", {class: "wire-arrow", stroke: "none", fill: color, "pointer-events": "none", d: arrowPath(head.transform)});
    }
    // "dom" rajzoló: a nyílhegy háromszöge a munkalap koordinátáiban (a `translate(x y) rotate(szög) scale(hossz)` helyett
    // kiszámítva). SVG-elem `transform` attribútumának változása a Chrome-ban a teljes lap újrarétegezését váltja ki
    // (PERF.md); így a húzott dobozhoz kötött vonal nyila képkockánként csak az útját (`d`) cseréli. A régi rajzolónál
    // marad a transzform: ott a transzform nélküli elemek egy nagy festési egységbe olvadnának, amelynek minden változása
    // az egész egység összevetését kéri (konténerhúzás: 24 helyett 72 ms újrarétegezésenként).
    function arrowPath(transform) {
      const m = /translate\(([-\d.e]+)[ ,]+([-\d.e]+)\) rotate\(([-\d.e]+)\) scale\(([-\d.e]+)\)/.exec(transform);
      if (!m) return "M0 0";
      const [x, y, angle, length] = m.slice(1).map(Number), cos = Math.cos(angle * Math.PI / 180) * length, sin = Math.sin(angle * Math.PI / 180) * length;
      const point = (px, py) => (x + px * cos - py * sin).toFixed(2) + " " + (y + px * sin + py * cos).toFixed(2);
      return "M" + point(0, 0) + "L" + point(-1, -.5) + "L" + point(-1, .5) + "Z";
    }

    function endpointHandle(edge, end, point) {
      // Nagyítástól független, 20 képpont átmérőjű fogantyú: nulla hosszú, kerek végű, nem skálázódó körvonalú vonal.
      // Így nagyításkor sem a fogantyút, sem a stílusát nem kell frissíteni; Alt alatt a mutató alatti fogantyút a
      // modifierCursor kapcsolja ki.
      return h("path", {key: end + "/" + edge.id, d: "M" + point.x + " " + point.y + "h.01",
        fill: "none", stroke: "transparent", "stroke-width": 20, "stroke-linecap": "round", "vector-effect": "non-scaling-stroke",
        tabindex: -1, "pointer-events": "stroke",
        "data-edge": edge.id, "data-endpoint": end, class: edgeEndpoint(edge, end).node ? "wire-handle is-attached" : "wire-handle",
        onPointerdown: event => pressEndpoint(event, edge, end),
        onContextmenu: event => context(event, "edge", edge.id),
        onClick: event => event.stopPropagation(),
        onDblclick: event => { event.stopPropagation(); editObject("edge", edge.id, true); },
      });
    }

    // A vonal húzás közbeni (csoportos mozgatás, végpont húzása) megjelenített változata.
    function displayedEdge(original) {
      let edge = original;
      // Élő vezetés húzás közben: a háttérszál által adott út (a modellbe elengedéskor kerül).
      const live = liveRoutes.get(original.id);
      if (live) edge = {...original, ...live};
      if (!edgeMotionOf(original.id).dragged || liftBypass) return edge;
      if (peerDraggedEdges.value.has(original.id)) return peerDraggedEdge(original) ?? edge;
      // Más húzott csoportjának szabad végű vonala: a szabad végei a csoport (simított) eltolásával mozognak.
      const shared = grabWires.value.size ? motions.value.get(grabWires.value.get(original.id)) : null;
      if (shared) return moveBatchEdge(edge, {delta: shownDelta(shared)});
      const drag = gesture.value;
      if (drag?.type === "batch" && batch.value?.edges.has(edge.id)) edge = moveBatchEdge(edge,drag);
      if (drag?.type === "wire" && drag.edgeID === edge.id && drag.delta) edge = moveBatchEdge(edge, drag);
      if (drag?.edgeID === edge.id && drag.endPosition) {
        edge = {...edge};
        setEndpoint(edge, drag.end, preview.value?.attachment ?? {point: drag.endPosition});
      }
      return edge;
    }

    function selectedEdge(edge) {
      return selected.value?.id === edge.id && ["edge","endpoint"].includes(selected.value.kind);
    }

    // A mozgó vonal találati sávjának megtartott útja (a mozgás kezdetén érvényes), vonalanként.
    const heldPaths = new Map();
    function heldPath(id, d) { if (!heldPaths.has(id)) heldPaths.set(id, d); return heldPaths.get(id); }
    function releasePath(id, d) { heldPaths.delete(id); return d; }
    // A vonal eseménykezelői: a vonal csoportján és a külön rajzolt feliratán (wire-text) is ugyanezek.
    function wireEvents(edge) {
      return {
        onPointerdown: event => {
          if (event.button !== 0 || readOnly) return;
          event.preventDefault();
          if (event.shiftKey || reconnect.value || !online.value) return;
          if (!batch.value?.edges.has(edge.id) && edgeTaken(edge.id)) { event.stopPropagation(); return; }
          const pathElement = wireHitOf(event.currentTarget, edge.id);
          if (!pathElement) return;
          (pathElement.closest?.("g.wire") ?? event.currentTarget).focus?.({preventScroll: true});
          const length = pathElement.getTotalLength();
          const point = world(event);
          const distance = t => {
            const p = pathElement.getPointAtLength(t);
            return Math.hypot(p.x-point.x, p.y-point.y);
          };
          let nearest = 0, best = distance(0);
          function probe(t) {
            const candidate = distance(t);
            if (candidate < best) {
              nearest = t;
              best = candidate;
            }
          }
          for (let i = 1; i <= 16; i++) probe(length * i / 16);
          for (let step = length/32; step > .1/zoomScale.value; step /= 2) {
            const left = Math.max(0, nearest-step), right = Math.min(length, nearest+step);
            probe(left);
            probe(right);
          }
          if (!event.ctrlKey) {
            if (nearest <= length/3 || nearest >= 2*length/3) pressEndpoint(event,edge,nearest <= length/3 ? "source" : "target", true);
            else if (!batch.value?.edges.has(edge.id) && !edgeEndpoint(edge, "source").node && !edgeEndpoint(edge, "target").node) pressWire(event, edge);
            return;
          }
          if (Math.min(nearest, length-nearest) < 8/view.value.k) return;
          const p = pathElement.getPointAtLength(nearest);
          const joint = {...makeNode(clampPoint(p), "junction"), shape: "ellipse",
            width: junctionSize, height: junctionSize, fill: edge.color ?? 3};
          const tail = {...edge, id: id(), source: joint.id, sourcePoint: undefined, startArrow: false, label: ""};
          const head = {...copy(edge), target: {node: joint.id}, endArrow: false};
          beginDrag(event,"split",{edgeID: edge.id});
          stageInsertion({nodes: [joint], edges: [head,tail], original: copy(edge)});
        },
        onClick: event => { if (event?.ctrlKey || event?.shiftKey || batch.value?.edges.has(edge.id)) return; selectNode(null, edge.id); inspectNothing(); selected.value = {kind: "edge", id: edge.id}; },
        onDblclick: event => {
          event.stopPropagation();
          editObject("edge", edge.id, true);
        },
        onContextmenu: event => context(event, "edge", edge.id),
      };
    }
    // A vonal találati sávja: a csoportjában, vagy (a feliratáról) a vonal csoportjában.
    function wireHitOf(element, id) {
      return element.querySelector?.(".wire-hit") ?? canvas.value?.querySelector?.('g.wire[data-edge="' + (globalThis.CSS?.escape?.(id) ?? id) + '"]')?.querySelector?.(".wire-hit") ?? null;
    }
    // A felirat (a vonal irányába forgatva: transzform). Többsoros felirat: soronként egy tspan (sima szöveg, középre
    // igazítva; geometry.js wireLabelLayout).
    function wireLabelText(label, paint) {
      return h("text", {transform: label.transform,
        "font-family": "system-ui, sans-serif", "font-size": label.fontSize, "font-weight": label.fontWeight, "text-anchor": "middle",
        stroke: "none", fill: paint.color, class: "wire-label"}, label.rows.map(row => h("tspan", {x: 0, y: row.y}, row.text)));
    }
    // `part`: "all" (vonal és felirat), "line" (csak a vonal) vagy "label" (csak a felirat). A vonalrétegekben a feliratok
    // a réteg összes vonala után, külön menetben rajzolódnak (WireLabels): más vonal nem takarja ki őket.
    function renderEdge(original, part = "all") {
      const edge = displayedEdge(original);
      const ui = edgeUiOf(original.id);
      // Közös törzs: a köteg nem-gazda vonala csak a saját ágát rajzolja, az elágazástól (a közös végén nyílhegy nélkül).
      // A mozgó és a kijelölt vonal a teljes útját mutatja. A találati sáv is csak az ág: a törzsre kattintva a gazda
      // jelölődik ki. (Húzás közben a találati sáv alakját a heldPath tartja: PERF.md 10. szabály.)
      const bundle = isRoutedType(edge.type) ? bundleKeyOf(original.id) : "";
      const shape = bundle && !ui.moving ? bundleShapeOf(bundle) : null;
      const trunk = shape && !ui.mine && !ui.local ? shape.trunks.get(original.id) ?? null : null;
      // A köteg tagjának felirata az elágazás utáni részen áll (a közös törzsön nem tudni, melyik vonalé).
      const geometry = wireGeometry(edge, trunk, shape?.splits.get(original.id) ?? null);
      const {d, from, to} = geometry;
      const {stroke, ends, paint, taper} = cachedWireDrawing(edge, geometry, trunk ? (trunk.atSource ? "s" : "t") : "");
      const label = edge.label?.trim() ? wireLabelLayout(geometry, edge.label, paint, edge.labelInLine, edge.labelFlat) : null;
      const clipId = "editor-wire-gap-" + edge.id;
      // A címke helyén a vonal ki van vágva (clipPath). Amíg a vonal mozog (húzott dobozhoz kötött), a kivágás elmarad:
      // a képkockánként változó vágóút a Chrome-ban minden képkockán a teljes lap újrarétegezését váltja ki (PERF.md).
      // (Csak a "dom" rajzolónál; a régi a mozgó vonalat is teljes rajzzal mutatja.)
      const lean = ui.moving && perfOptions.gap !== "keep";
      if (part === "label") {
        const text = label && !lean && !ui.editing ? wireLabelText(label, paint) : null;
        return text && h("g", {key: "label/" + edge.id, class: "wire-text", "data-edge": edge.id, ...wireEvents(edge)}, [text]);
      }
      const gap = label?.clip && !lean;
      const clipPath = gap ? "url(#" + clipId + ")" : undefined;
      const mine = ui.mine;
      // Húzás közben a mozgó vonal (húzott dobozhoz kötött, vagy a végét húzzák) animációja szünetel: a futó animáció
      // (pötty, lüktető nyíl) Safariban a régi helyén maradt és megállt. A többi animált vonal fut tovább: korábban a közös
      // `gesture` olvasása miatt az első mozdulatnál a lap minden animált vonala újrarajzolódott, a pöttyük kikerült a
      // DOM-ból, és ez a Chrome-ban a teljes lap újrarétegezése volt (p1000: 38 pötty; PERF.md 7. és 10. szabály).
      const still = !!edge.animated && ui.moving;
      // Saját kijelölés: világosabb és vastagabb vonal; más felhasználó kijelölése: az ő színű glow.
      const local = mine || ui.local;
      const selectionColor = ui.peerColor;
      // Kijelöléskor a vonal és a nyilak megőrzik az eredeti színüket; a felhasználó színű glow az eredeti alakot követi.
      const color = paint.color;
      // A pötty a látható szár útján fut (a nyílhegyek tövétől); a csúcstól csúcsig tartó `d` S-vonalon más görbe.
      const animation = still ? {} : animatedWire(edge, {...paint, color}, from, to, taper, stroke.d, taper ? d : stroke.d);
      const shaftColor = color;
      return h("g", {key: "edge/" + edge.id, class: "wire", "data-edge": edge.id, fill: "none", "stroke-linecap": "round",
        tabindex: 0, role: "button", "aria-label": edge.label || "Vonal", ...wireEvents(edge)}, [
        gap ? h("defs", [h("clipPath", {id: clipId}, [
          h("path", {d: label.clip, transform: label.transform, "clip-rule": "evenodd"}),
        ])]) : null,
        ui.candidate ? h("path", {"data-editor-only": "", d: taper ? d : stroke.d, class: "search-candidate", "clip-path": clipPath,
          "stroke-width": paint.lineWidth + 9 / zoomScale.value}) : null,
        // Találati sáv: 14 képpont széles, 50% nagyítás fölött nagyítástól független, alatta a tartalommal kicsinyedik (a
        // vastagságot az app.css adja a `--world-k`-ból), így nagyításkor semmit sem kell újrarajzolni. Erős nagyításnál a
        // vonal maga szélesebb ennél: ott a látható vonal fogja a kattintást.
        // Mozgó vonalnál (húzott dobozhoz kötött) a találati sáv a mozdulat elején érvényes útján marad: a láthatatlan
        // alakzat képkockánkénti változása újrarétegezés (PERF.md); a mozdulat végén a helyére kerül.
        // Egyenes (butt) végű: a csoport kerek végét örökölve a sáv vége félszélességnyit a dobozba nyúlt, és kizoomolva (50%
        // alatt 28 világegység széles) a doboz széle elől elvitte a kattintást.
        h("path", {"data-editor-only": "", d: lean ? heldPath(original.id, d) : releasePath(original.id, d), stroke: "transparent", "stroke-width": 14, "vector-effect": "non-scaling-stroke",
          "stroke-linecap": "butt", "pointer-events": "stroke", class: "wire-hit"}),
        // Más felhasználó kijelölése: a meglévő vonal, nyilak és animáció kap árnyék alapú glow-t (SVG-szűrő).
        // Saját kijelölés: szűrő nélkül, a vonal alá rajzolt szélesebb, áttetsző sávval (wire-own-halo). A vonalankénti
        // szűrő a vonal teljes befoglaló téglalapjára számol: sok kijelölt (hosszú, átlós) vonalnál a kijelölés és a
        // csoport húzása másodperces megakadás volt, és a Safari a túl nagy szűrős vonalakat időnként nem rajzolta ki.
        terminal() && selectionColor ? h("path", {"data-editor-only": "", class: "wire-peer-frame", d: wireFrame(geometry, paint.lineWidth),
          fill: "none", stroke: selectionColor, "stroke-width": 2, "pointer-events": "none", "aria-hidden": "true"}) : null,
        h("g", {class: {"wire-own": local, "wire-glow": !!selectionColor},
          filter: selectionColor ? glow("peer", selectionColor) : undefined}, [
          // A szűrőterület a csoport befoglaló téglalapjához mér; vízszintes/függőleges vonalnál ez nulla vastag lenne,
          // ezért a két végpontra láthatatlan helytartó kerül, a glow kiterjedésével.
          ...(selectionColor ? [from, to].map(point => {
            const reach = glowReach("peer", graphics.value.glow ?? 3) + paint.lineWidth;
            return h("rect", {x: point.x - reach, y: point.y - reach, width: 2 * reach, height: 2 * reach,
              fill: "none", stroke: "none", "pointer-events": "none", "aria-hidden": "true"});
          }) : []),
          // Kijelölés-sáv: egyenletes körvonal a szár és a nyílhegyek körül (kerek illesztés); ami a csatlakozó dobozokba
          // esne, azt a maszk levágja (a sáv nem lóg a dobozba). Egy csoport, közös átlátszósággal: az átfedések nem sötétebbek.
          // Húzás közben (a vonal a csoporttal mozog, vagy a végét húzzák) a sáv nem rajzolódik: a maszkja képkockánként
          // változna, ami a Chrome-ban minden képkockán a teljes lap újrarétegezése (PERF.md). A maszk területe a vonal
          // befoglaló doboza ráhagyással – a korábbi ±200 000 egység 800 000 képpontos kompozitor-réteget adott.
          local && !selectionColor && !ui.dragged ? (() => {
            const maskID = "wire-halo-" + edge.id;
            const points = [from, to, ...(geometry.boundsPoints ?? [])], pad = paint.lineWidth + 64;
            const area = {x: Math.min(...points.map(p => p.x)) - pad, y: Math.min(...points.map(p => p.y)) - pad};
            area.width = Math.max(...points.map(p => p.x)) + pad - area.x; area.height = Math.max(...points.map(p => p.y)) + pad - area.y;
            const holes = [edgeEndpoint(edge, "source").node, edgeEndpoint(edge, "target").node].map(id => id && drawnNode(id))
              .filter(box => box && !isJunction(box)).map(box => {
                const [tag, attrs] = boxShapeGeometry(box);
                return h(tag, {...attrs, fill: "#000", transform: "translate(" + box.position.x + " " + box.position.y + ")"});
              });
            return h("g", {"data-editor-only": "", class: "wire-own-halo", opacity: .4, "pointer-events": "none", "clip-path": clipPath}, [
              holes.length ? h("mask", {id: maskID, maskUnits: "userSpaceOnUse", ...area}, [
                h("rect", {...area, fill: "#fff"}), ...holes]) : null,
              h("g", {mask: holes.length ? "url(#" + maskID + ")" : undefined, fill: "none", stroke: paint.color, "stroke-linejoin": "round", "stroke-linecap": "round"}, [
                h("path", {d: taper ? d : stroke.d, "stroke-width": paint.lineWidth + 8}),
                ...[ends.source, ends.target].map(head => {
                  return !head.visible ? null : h("path", {class: "wire-arrow-halo", d: arrowPath(head.transform), fill: paint.color, "stroke-width": 8});
                }),
              ]),
            ]);
          })() : null,
          h("path", {...stroke, ...(taper ? {fill: shaftColor} : {stroke: shaftColor}), "pointer-events": "visiblePainted", "clip-path": clipPath,
            ...animation.shaft, class: ["wire-line", animation.shaft?.class]}),
          // Szabadkézi téma: a vonal második, kissé elcsúsztatott, halványabb húzása (sketch.js sketchShift).
          sketching() ? h("path", {class: "wire-sketch", ...stroke, ...(taper ? {fill: shaftColor, "fill-opacity": .4} : {stroke: shaftColor, "stroke-opacity": .5}),
            transform: "translate(" + sketchShift(sketchSeed(edge.id), sketching().roughness ?? 1.2).join(" ") + ")",
            "pointer-events": "none", "aria-hidden": "true", "clip-path": clipPath}) : null,
          renderArrow(ends.source, color),
          renderArrow(ends.target, color),
          // Közös törzs elágazási pontja (mozgó vonalon nem: a mozdulat végén, az újravezetés után tér vissza).
          animation.dot ?? null,
          ...(dataLink(edge) ? [[edge.source, from], [edge.target.node, to]].map(([nodeID, tip]) => {
            const box = drawnNode(nodeID);
            return box ? h("path", {class: "wire-arrow wire-plug", transform: plugTransform(box, tip, paint.width), stroke: "none", fill: color,
              "pointer-events": "none", d: plugPath}) : null;
          }) : []),
        ]),
        // A felirat (a vonal irányába forgatva: transzform) a mozgó vonalon nem rajzolódik – a mozdulat végén visszatér.
        // Címke írása közben a mező áll a helyén (EdgeLabelEdit, háttér nélkül), a rajzolt címke nem látszik alatta (egy réteg).
        // Többsoros felirat: soronként egy tspan (sima szöveg, középre igazítva; geometry.js wireLabelLayout).
        part === "all" && label && !lean && !ui.editing ? wireLabelText(label, paint) : null,
      ]);
    }

    // Dobozonként külön komponens: a doboz csak akkor rajzolódik újra, ha a saját adatai vagy az általa olvasott
    // állapot változik (gépelés, húzás egy dobozon nem építi újra a többi doboz virtuális DOM-ját).
    const NodeView = {
      props: {node: Object, reachX: Number, reachY: Number},
      setup(props) {
        const instance = getCurrentInstance();
        // Sorkizárás pontosítása a böngésző mérésével (Public/justify.js); mozdulat közben nem fut, a végén a teljes vászonra.
        const justify = () => { if (!gesture.value?.moved) justifyRows(instance.proxy.$el); };
        onMounted(justify);
        onUpdated(justify);
        return () => { tally("node"); return timed("nodeRender", () => renderNode(props.node, props.reachX, props.reachY)); };
      },
    };

    // Vonalanként külön komponens: húzáskor csak a mozgatott dobozhoz kötött vonalak rajzolódnak újra.
    // `part`: lásd renderEdge (a vonalrétegek szeleteiben "line" és "label", a mozgó és a kijelölt vonal rétegében "all").
    const EdgeView = {
      props: {edge: Object, part: {type: String, default: "all"}},
      setup: props => () => {
        tally(props.part === "label" ? "edgeLabel" : "edge");
        const inner = !!liftShift.interior?.has(props.edge.id) || batchInterior.has(props.edge.id);
        if (inner) liftBypass++;
        try { return timed("edgeRender", () => renderEdge(props.edge, props.part)); } finally { if (inner) liftBypass--; }
      },
    };

    // A végpontok és csomópontok fogantyúi a vonalak és dobozok fölött, külön komponensben:
    // a nagyításfüggő méretük miatt nagyításkor csak ez a réteg rajzolódik újra.
    // Egy vonal két végpont-fogantyúja; csak a saját vonala geometriájától és a nagyítástól függ.
    const EdgeHandles = {
      props: {edge: Object},
      setup: props => () => {
        tally("edgeHandles");
        // Mozgó vonalnál (húzott dobozhoz kötött) a fogantyúk nem rajzolódnak: a láthatatlan találati alakzat
        // képkockánkénti változása a Chrome-ban a teljes lap újrarétegezése (PERF.md); a vonal ilyenkor nem fogható.
        if (edgeMotionOf(props.edge.id).moving && !edgeMotionOf(props.edge.id).dragged) return null;
        const {from, to} = wireGeometry(displayedEdge(props.edge));
        return [endpointHandle(props.edge, "source", from), endpointHandle(props.edge, "target", to)];
      },
    };
    const JunctionHandles = {setup: () => () => renderJunctionHandles()};
    const HandleChunk = {props: {list: Array}, setup: props => () => props.list.map(edge => h(EdgeHandles, {key: edge.id, edge}))};
    const HandleLayer = {
      setup: () => {
        let slices = [];
        return () => {
          tally("handleLayer");
          const edges = wireLayers.value.flat();
          // A kijelölt vonal fogantyúi kerülnek legfelülre.
          // A kijelölt vonal fogantyúi külön csoportban: 50% nagyítás alatt csak ezek a dobozhoz kötött végek foghatók meg
          // (app.css `[data-far]`).
          const chosen = edges.filter(selectedEdge);
          slices = stableSlices(chosen.length ? edges.filter(edge => !selectedEdge(edge)) : edges, slices);
          // Keep the clickable endpoints above the boxes without changing the wire's paint order.
          return [h("g", {"data-editor-only": "", "data-endpoint-handles": ""}, [
            ...slices.map((list, i) => h(HandleChunk, {key: "handles/" + i, list})),
            h("g", {key: "selected-handles", class: "selected-handles"}, chosen.map(edge => h(EdgeHandles, {key: edge.id, edge}))),
          ]), h(JunctionHandles)];
        };
      },
    };

    // --- "dom" rajzoló ---
    // A világkonténer gyerekei a rétegsorrend szerint: minden doboz saját SVG-ben (NodeBox), a vonalak két SVG-rétegben
    // (adatvonalak a dobozok alatt, a többi a Kiemelt dobozok alatt), fölöttük a fogantyúk. Az elemek külön festési
    // egységek: egy doboz vagy vonal változása nem festeti újra a többit, a húzott doboz saját réteget kaphat, és a
    // böngésző csak a látható csempéket rajzolja ki. A doboz rajza (renderNode) és a vonalé (renderEdge) ugyanaz.
    // Minden SVG a tartalma helyén és méretében áll (left / top / width / height), a `viewBox` pedig a munkalap
    // koordinátáit adja vissza benne – így a rajz változatlanul a munkalap koordinátáiban készül. Az origóba tett, 1 × 1
    // képpontos, túllógó SVG-kkel a Chrome a mozgatott réteg alatt minden dobozt külön kompozitor-rétegbe tett (p300:
    // 1017 réteg a 43 helyett, újrarétegezésenként 200 ms; PERF.md).
    const boxProps = (left, top, width, height) => ({viewBox: left + " " + top + " " + width + " " + height, preserveAspectRatio: "none",
      style: {left: left + "px", top: top + "px", width: width + "px", height: height + "px"}});
    // A rétegek (vonalak, fogantyúk, ideiglenes rajz) doboza a tartalom befoglaló doboza egy ráhagyással, 512-es lépcsőkre
    // kerekítve, hogy ritkán változzon (a változása újrarétegezés). A ráhagyás legalább másfél képernyőnyi a mostani
    // nagyításon: húzás közben (vonalvég, új vonal) a rajz nem érheti el a doboz szélét. A rétegek is levágnak a dobozukon
    // túl: a kijelölt vonalak hatásai (áttetsző sáv) különben 800 000 képpontos kompozitor-réteget adtak.
    // Mozdulat közben a doboz nem számolódik újra (a tartalom doboza minden vonal geometriájától függ: p1000-en
    // képkockánként ~17 ms lenne); a ráhagyás miatt a mozdulat végéig érvényes.
    let lastLayerBox = "";
    // A mozdulat vége után a réteg mérete még egy rövid ideig a húzás közbeni marad: a lap határainak újraszámolása
    // (contentBox: minden vonal reaktív bejárása, p1000-en kb. 15–18 ms) így nem az elengedés képkockájában fut, hanem
    // utána, nyugalomban (a réteg legalább 1024 egységgel nagyobb a lapnál, a húzott doboz ennyin belül marad).
    const layerHold = ref(false);
    let layerTimer = 0;
    watch(() => !!gesture.value?.moved, (moving, was) => {
      if (moving || !was || !lastLayerBox) return;
      layerHold.value = true;
      clearTimeout(layerTimer);
      layerTimer = setTimeout(() => { layerHold.value = false; }, 150);
    }, {flush: "sync"});
    const layerBox = computed(() => {
      if ((gesture.value?.moved || layerHold.value) && lastLayerBox) return lastLayerBox;
      const {minX, minY, maxX, maxY} = contentBox.value, step = 512;
      const margin = Math.ceil(Math.max(1024, 1.5 * Math.max(size.value.width, size.value.height) / zoomScale.value) / step) * step;
      const left = Math.floor(minX / step) * step - margin, top = Math.floor(minY / step) * step - margin;
      return lastLayerBox = [left, top, Math.ceil(maxX / step) * step + margin - left, Math.ceil(maxY / step) * step + margin - top].join(" ");
    });
    // `upper`: a réteg a Kiemelt dobozok szintjén vagy fölötte áll (app.css `.world > .upper`: a húzott doboz alá nem kerül).
    const worldSvg = (key, kind, children, upper = false) => h("svg", {key, class: "world-svg " + kind + (upper ? " upper" : ""), "data-layer": kind, ...boxProps(...layerBox.value.split(" ").map(Number))}, children);
    // Egy doboz eleme: a saját helyén, a doboz (és a szövege) kiterjedésénél `nodePad` képponttal nagyobb területen, amelyen
    // túl a rajz le van vágva (árnyék, név a doboz fölött, fájlnév, jelölők, a kijelölés kerete és fogói, más felhasználó
    // jelölése beleférnek). A levágás kell: a túllógó dobozokat a Chrome a mozgatott réteg alatt nem vonja össze – egyetlen
    // túllógó doboz után is minden későbbi doboz külön kompozitor-rétegbe kerül (p300: 235–351 réteg a 46–70 helyett).
    // A csomópont felirata a szöveg hosszával növeli a ráhagyást.
    // Csak akkor rajzolódik újra, ha a doboz helye, mérete vagy az állapota változik (a tartalma – NodeView – a sajátja szerint).
    // A ráhagyás a kijelöléstől nem függ: a doboz elemének mérete, `viewBox`-a és a festési egység határa (renderNode:
    // rögzítő pontok a doboz elemének sarkaiban) így kijelöléskor nem változik – a Chrome különben minden kijelölésnél a
    // teljes lapot újrarétegezné (PERF.md 10. szabály). Csak szerkesztés és átméretezés közben nagyobb (a dobozon
    // túlnyúló szerkesztőmező, méretjelzés). Nagyobb állandó ráhagyással a szomszédos dobozok elemei jobban átfednek, és a
    // Chrome több kompozitor-rétegre bontja őket (p300: 80-nál 54, 240-nél 145 réteg; a rögzítő pontok nélkül 51 volt).
    // Nagyon kicsinyítve (kb. 17% alatt) a nagyítástól független méretű sarokfogó fogható területe a ráhagyásnál levágódik.
    const nodePad = 80;
    // A doboz HTML-rétege (docs/foreignobject-kivaltasa-plan.md 3–4.): a doboz SVG-je fölött álló testvérelem a világban,
    // a doboz helyén és méretében; a részei a doboz közepéhez képest állnak (mint a régi foreignObject-ek). Normál HTML:
    // a böngésző (Safari is) helyesen méri, rajzolja és találja el – a foreignObject-es kerülőutak itt nem kellenek. A
    // lenyomás, a dupla kattintás és a helyi menü a dobozé (nodeEvents); a doboz animációja a rétegen is fut.
    const NodeHtml = {
      props: {node: Object},
      setup: props => () => {
        tally("html");
        const node = props.node, ui = nodeUiOf(node.id), position = renderPosition(node);
        const motion = isBox(node) && Object.hasOwn(boxMotion, node.animation) ? node.animation : null;
        if (motion) queueMotionAlign();
        return h("div", {class: ["node-html", {occupied: ui.occupied, "own-selected": ui.own}], "data-node-part": node.id,
          style: {left: position.x - node.width / 2 + "px", top: position.y - node.height / 2 + "px", width: node.width + "px", height: node.height + "px"},
          ...nodeEvents(node)}, [
          h("div", {class: ["node-html-origin", {"node-motion": motion}], "data-box-animation": motion ?? undefined,
            style: {left: node.width / 2 + "px", top: node.height / 2 + "px"}}, nodeHtmlParts(node, ui)),
        ]);
      },
    };
    // A HTML-tartalmú doboz felső rétege: ami a renderNode-ban a tartalom után (fölötte) állt – a keret, a .web doboz
    // kijelölése, a méretjelzés, a fogók –, a HTML-réteg fölött, a doboz SVG-jével azonos dobozban.
    const NodeTop = {
      props: {node: Object, box: Array},
      setup: props => () => {
        const node = props.node, ui = nodeUiOf(node.id), position = renderPosition(node), webBox = node.link?.kind === "web";
        const liveShown = webBox && liveWebNode(node) && liveStates.get(node.id) === "ready";
        return h("svg", {class: "world-svg node-layer node-top", "data-node-part": node.id, ...boxProps(...props.box)}, [
          h("g", {class: "node-top-group", transform: "translate(" + position.x + " " + position.y + ")", onContextmenu: event => context(event, "node", node.id)}, [
            ...animateBox(isBox(node) ? node.animation : undefined, [
              ...(webBox && !liveShown ? webSelection(node, ui.own && !ui.peerColor, ui.peerColor) : []),
              frameOutline(node),
              sizeBadgeOf(node, ui),
            ]),
            terminal() && !webBox ? peerFrameOf(node, ui) : null,
            ...nodeHandles(node, ui),
          ]),
        ]);
      },
    };
    const NodeBox = {
      // A `style` (z-index, withLiveFrames) mindhárom elemre kerül (doboz, HTML-réteg, felső réteg).
      inheritAttrs: false,
      props: {node: Object, upper: Boolean},
      setup: (props, {attrs}) => () => {
        const node = props.node, ui = nodeUiOf(node.id), {extentX, extentY} = nodeLayout(node);
        // A név szerkesztőmezője (a doboz fölött) és a táblázat cellaszerkesztője a doboznál szélesebb lehet.
        const wide = !!(ui.resizing || ui.editing || ui.texting || ui.textDrag || nameEdit.value === node.id || tableEdit.value?.id === node.id);
        const pad = (wide ? 3 * nodePad : nodePad) + (isJunction(node) && node.text ? 24 + 10 * node.text.length : 0);
        const halfWidth = Math.max(Number.isFinite(extentX) ? extentX : 0, (node.width || 1) / 2) + pad;
        const halfHeight = Math.max(Number.isFinite(extentY) ? extentY : 0, (node.height || 1) / 2) + pad;
        // Átlátszó vászonszínű doboz alatt álló doboz: maszkos csoportban (underMasks), mint a régi rajzolónál.
        const view = h(NodeView, {key: node.id, node, reachX: halfWidth, reachY: halfHeight});
        const box = [node.position.x - halfWidth, node.position.y - halfHeight, 2 * halfWidth, 2 * halfHeight];
        const svg = h("svg", mergeProps({key: "svg", class: props.upper ? "world-svg node-layer upper" : "world-svg node-layer", "data-layer": "node-layer",
          ...boxProps(...box)}, attrs),
          [underMasks.value.has(node.id) ? h("g", {key: "masked", mask: "url(#" + underMaskID(node.id) + ")"}, [view]) : view]);
        if (!hasHtml(node, ui)) return svg;
        const layer = props.upper ? "upper" : undefined;
        return [svg, h(NodeHtml, mergeProps({key: "html", node, class: layer}, attrs)), h(NodeTop, mergeProps({key: "top", node, box, class: layer}, attrs))];
      },
    };
    // Élő weboldalak (docs/web-elo-ablak-plan.md 5.1, 5.3). Az élő módú .web doboz iframe-je egy csomagolóban ül, a
    // világkonténer közvetlen gyermekeként. A rétegsorrend `z-index`-szel áll elő, nem DOM-sorrenddel: az iframe a DOM-ban
    // való áthelyezéskor újratöltődne, a Vue pedig átrendezéskor `insertBefore`-ral mozgatja az elemeket. Amíg van futó
    // élő ablak, a jelenet minden gyermeke a sorszáma kétszeresét kapja; az élő csomagolók a jelenet végén, azonosító
    // szerint rendezve állnak (átrendezéskor nem mozdulnak), a `z-index`-ük a dobozuké + 1.
    const liveActive = ref(null);
    const liveStates = reactive(new Map());        // futó ablak → "loading" | "ready" | "failed"
    const liveAwake = shallowRef(new Set());       // a futó (helyet kapott) ablakok
    const liveAnchors = reactive(new Map());       // doboz → {viewport, rects} (a híd `rects` üzenete)
    const liveScroll = reactive(new Map());        // doboz → {scroll, size, viewport} (a híd `metrics` üzenete: a saját görgetősávhoz)
    const liveSizes = reactive(new Map());         // doboz → {size, viewport}: az utolsó ismert oldalméret (alvó doboz sávjához)
    const livePicked = shallowRef(null);           // vonalhúzás közben a mutató alatti elem: {node, selector, label, rect}
    // Elalvás előtti állapot (2026-12-03): a görgetett / aloldalra lépett doboz elalváskor helyi képet kap a látott
    // állapotról (horgonyhelyekkel); alvás közben ezt mutatja, ébredéskor oda áll vissza (aloldal, görgetés).
    const localViews = reactive(new Map());        // doboz → {url, anchors, path, scroll, width, height, scale}
    const liveParting = new Set();                 // elalvás előtt képet készítő (addig még futó) ablakok
    const lastRects = new Map();                   // doboz → az utolsó élő horgonyhelyek (ha a kép mellett nincs tárolva)
    const localViewOf = node => { const view = node && localViews.get(node.id);
      return view && view.width === node.width && view.height === node.height && view.scale === webScaleOf(node) ? view : null; };
    function dropLocalView(id) { const view = localViews.get(id); if (view) { URL.revokeObjectURL(view.url); localViews.delete(id); } }
    // Két mód van: aktív (`webView: "live"`, élő weboldal) és passzív (minden más: a teljes oldal görgethető képe). A
    // passzív doboz, amelynek még nincs képe (új doboz, régi „előnézet” mód), a háttérben egyszer élőként betöltődik
    // (`plainWarm`), a képe elkészül, és az élő ablak megszűnik; ha nem sikerül (`plainFailed`), a tartalékkép látszik.
    const plainWarm = reactive(new Set()), plainFailed = new Set();
    const passiveWithoutPicture = node => webLiveEnabled && !readOnly && node?.type === "preview" && node.link?.kind === "web" && node.webView !== "live" &&
      !node.webPlain && !!linkDestination(node.link);
    // Csak olvasó néző nem készíthet (és nem menthet) képet: a kép nélküli passzív doboz nála élőként fut, a tartalékkép
    // helyett az oldal látszik (2026-12-07).
    const liveWebNode = node => webLiveEnabled && node?.type === "preview" && node.link?.kind === "web" &&
      (node.webView === "live" || plainWarm.has(node.id) || (readOnly && !node.webPlain)) && !!linkDestination(node.link);
    watchEffect(() => {
      for (const node of orderedNodes.value) {
        if (passiveWithoutPicture(node)) { if (!plainFailed.has(node.id) && !plainWarm.has(node.id)) plainWarm.add(node.id); }
        else if (plainWarm.has(node.id)) plainWarm.delete(node.id);
      }
    });
    // A betöltött, képre váró passzív doboz képe: rövid várakozás (az oldal saját indulása) után, egyszerre egy.
    async function autoPlain(id) {
      await new Promise(resolve => setTimeout(resolve, 800));
      while (plainBusy.value) await new Promise(resolve => setTimeout(resolve, 300));
      const node = nodeMap.value.get(id);
      if (!plainWarm.has(id) || !passiveWithoutPicture(node) || liveStates.get(id) !== "ready") return;
      const made = await makePlain(node, true);
      if (!made) { plainFailed.add(id); plainWarm.delete(id); }
    }
    const webScaleOf = node => { const scale = Number(node.webScale); return scale >= .25 && scale <= 2 ? scale : 1; };
    const liveNodes = computed(() => orderedNodes.value.filter(liveWebNode));
    const liveTouched = new Set();   // interaktív ablakok, amelyeket a felhasználó azóta megérintett (web-bridge.js `touched`)
    const webFrames = liveFrames({
      onTouched: id => liveTouched.add(id),
      onState: (id, state) => {
        if (state === "sleep") {
          if (navHeld === id) saveLiveView(id);
          wokenWindows.delete(id); wakeTargets.delete(id);
          if (liveAnchors.has(id)) lastRects.set(id, liveAnchors.get(id));
          liveStates.delete(id); liveAnchors.delete(id); liveScroll.delete(id); return;
        }
        liveStates.set(id, state);
        if (state === "failed") allocateLive();
        if (state === "ready") {
          // Minden betöltéskor (aloldalon is) új a híd, és fut: a nyugvó ablak újra megáll (syncLiveRun).
          liveFrozenNow.delete(id);
          syncLiveRun();
          allocateLive();
          applyWebNav(id);
          restoreOnWake(id);
          if (plainWarm.has(id)) autoPlain(id); else autoSnapshot(id);
          if (presenting.value) webFrames.send(id, "lead", {on: true, pace: motionPace});
          if (navHeld === id) webFrames.send(id, "anchor", {on: true, pace: motionPace});
          // Az interaktív ablak most töltődött be (kijelölő kattintás): a fókusz a betöltött oldalé legyen.
          if (liveActive.value === id) { focusLive(id); webFrames.send(id, "interactive", {on: true}); }
        }
      },
      // Görgő a nem interaktív oldal fölött (a híd elnyeli és továbbküldi, lásd web-bridge.js lockWheel): a vászon kapja
      // a mutató helyén, mintha az oldal ott sem lenne – nagyít (Ctrl-lal is), kijelölt görgethető doboz fölött görget.
      onWheel: (id, message) => {
        const frame = webFrames.frames.get(id)?.frame;
        if (!frame || liveActive.value === id) return;
        const box = frame.getBoundingClientRect(), scale = frame.offsetWidth ? box.width / frame.offsetWidth : 1;
        const clientX = box.left + message.point[0] * scale, clientY = box.top + message.point[1] * scale;
        const target = document.elementFromPoint(clientX, clientY) ?? zoomHost();
        target?.dispatchEvent(new WheelEvent("wheel", {bubbles: true, cancelable: true, view: window, clientX, clientY,
          deltaX: message.delta[0], deltaY: message.delta[1], deltaMode: message.mode, ctrlKey: message.ctrl, metaKey: message.meta, shiftKey: message.shift}));
      },
      onMetrics: (id, message) => {
        refreshLocalView(id);
        liveScroll.set(id, markRaw({scroll: message.scroll, size: message.size, viewport: message.viewport}));
        if (Number.isFinite(message.elements)) liveElements.set(id, message.elements);
        const known = liveSizes.get(id);
        if (!known || known.size.some((value, axis) => value !== message.size[axis]) || known.viewport.some((value, axis) => value !== message.viewport[axis]))
          liveSizes.set(id, markRaw({size: message.size, viewport: message.viewport}));
      },
      // Előadáskor a vezető élő ablakainak aloldala és görgetése megy a követőknek.
      // Előadás nélkül a fogott (kijelölt) élő doboz aloldala és görgetése megy a többieknek (receiveWebNav).
      onNav: (id, message) => {
        const frame = {webNav: id, path: message.path, scroll: message.scroll.map(value => Math.min(100000, Math.max(0, Math.round(value)))), at: message.at};
        if (presenting.value) { lastNavs.set(id, frame); live.web(frame); }
        else if (navHeld === id) live.web(frame);
      },
      onAct: (id, message) => {
        if (presenting.value) live.web({webAct: id, kind: message.kind, selector: message.selector ?? undefined, point: message.point, value: message.value, checked: message.checked, key: message.key, code: message.code, mods: message.mods});
      },
      // Esc bármelyik élő ablakból (a fókusz egy felfüggesztett ablakban is maradhatott) kilép az interaktív állapotból, és –
      // mint a vásznon – a kijelölést is feloldja: utána a görgő a vásznat nagyítja, a jobb klikk a szerkesztő menüjét nyitja.
      onEscape: () => { leaveLive(); releaseLiveFocus(); lastClick = null; clearSelection(); },
      // Jobb klikk az interaktív oldalon (a híd a böngésző menüjét letiltja): az oldal elengedi az egeret, és a doboz helyi
      // menüje nyílik a kattintás helyén – mint a vásznon. A hely az oldal nézetablakában jön (CSS-képpont): a nagyítással
      // átszámolva a képernyőre.
      // Nem kijelölt / nem aktív dobozon is: Safariban a nem interaktív ablak a `pointer-events: none` ellenére is megkaphatja
      // a jobb klikket (mint a görgőt), és a híd a böngésző menüjét letiltja – eldobva semmilyen menü nem nyílna, a doboz
      // „aktívnak” tűnne. A menü megnyitása a dobozt kijelöli (openQuickTools).
      // Az egér az oldal fölött (a vászon ilyenkor nem kap egéreseményt): a közös kurzor innen mozog tovább.
      onPointer: (id, point) => {
        const frame = webFrames.frames.get(id)?.frame;
        if (!frame) return;
        const box = frame.getBoundingClientRect(), scale = frame.offsetWidth ? box.width / frame.offsetWidth : 1;
        mouse?.track(box.left + point[0] * scale, box.top + point[1] * scale);
      },
      onContext: (id, point) => {
        if (!nodeMap.value.has(id)) return;
        const frame = webFrames.frames.get(id)?.frame;
        if (!frame) return;
        const box = frame.getBoundingClientRect(), scale = frame.offsetWidth ? box.width / frame.offsetWidth : 1;
        leaveLive();
        releaseLiveFocus();
        openContext({clientX: box.left + point[0] * scale, clientY: box.top + point[1] * scale}, "node", id);
      },
      // Delete / Backspace az interaktív oldalon (szerkeszthető elemen kívül): a fókusz az oldalé, a szerkesztő billentyű-
      // kezelője nem kapja meg – a híd szól, és a kijelölt doboz törlődik, mint a vásznon.
      onDelete: (id, ctrl) => {
        if (liveActive.value !== id) return;
        leaveLive();
        if (selectedLive(id)) deleteSelection(ctrl);
      },
      onRects: (id, message) => liveAnchors.set(id, markRaw({viewport: message.viewport, rects: message.rects})),
      onPicked: (id, target) => {
        const current = livePicked.value;
        if (!(target && current?.node === id && current.selector === target.selector && current.rect?.join() === target.rect?.join())) {
          livePicked.value = target ? {node: id, ...target} : null;
          // A válasz az utolsó egérmozdulat után is jöhet (lassú oldal, Safari): a húzott vonal előnézete az álló mutatóval
          // is a most jelzett elemre (és benne a helyre) frissül, nem csak a következő mozdulatnál.
          if (pointerScreen && (["cable", "endpoint"].includes(gesture.value?.type) || (!gesture.value && reconnect.value)) && pickingNode === id)
            updatePointer({clientX: pointerScreen.x, clientY: pointerScreen.y, pointerId: pointerScreen.pointerId, ctrlKey: ctrl.value, altKey: alt.value, shiftKey: shift.value});
        }
        // Egyszerre egy kérés megy az oldalnak (pickAnchor): a válasz után a közben gyűlt legutolsó hely következik.
        const pending = pickPending.get(id);
        pickPending.delete(id);
        if (pending?.next && pickingNode === id) sendPick(id, pending.next);
      },
    });
    // Interaktív állapot: az egér és a billentyűzet az oldalé. Kilépéskor a fókusz visszakerül a szerkesztőhöz.
    function enterLive(id) {
      // Kényszerített követésnél a követő nem léphet interaktív állapotba (az oldal a vezetőét mutatja).
      if (!liveWebNode(nodeMap.value.get(id)) || benchMotionOff || forcedFollow()) return false;
      liveActive.value = id;
      // A belső ablak is fókuszt kap: felfüggesztett (korábban használt) ablak mellett a billentyűk különben a régi oldalhoz mennének.
      nextTick(() => focusLive(id));
      return true;
    }
    function focusLive(id) { const frame = webFrames.frames.get(id)?.frame; frame?.focus?.(); try { frame?.contentWindow?.focus?.(); } catch {} }
    // Az oldal tudja, interaktív-e: csak akkor görgethető a görgővel (web-bridge.js lockWheel – Safariban a nem interaktív
    // iframe a `pointer-events: none` ellenére is megkapta a görgőt, és görgetett).
    watch(liveActive, (now, before) => {
      // Az érintés az interaktív szakaszé: újra interaktívvá váláskor a híd is nulláz (`touched`).
      if (now) liveTouched.delete(now);
      if (before) webFrames.send(before, "interactive", {on: false});
      if (now) webFrames.send(now, "interactive", {on: true});
    }, {flush: "sync"});
    // Interaktív csak kijelölt doboz lehet: ha a kijelölés máshová kerül (billentyű, távoli változás, menü), az oldal elengedi
    // az egeret – különben egy már nem kijelölt oldal kapná a görgőt és a jobb klikket (a böngésző saját menüjét).
    watch(() => liveActive.value && !selectedLive(liveActive.value), away => { if (away) leaveLive(); }, {flush: "sync"});
    function leaveLive() {
      if (!liveActive.value) return;
      liveActive.value = null;
      releaseLiveFocus();
    }
    // A billentyűzet visszakerül a szerkesztőhöz, ha egy élő oldalnál maradt. Safariban az iframe `blur()`-ja az oldal
    // dokumentumából nem veszi ki a fókuszt, és a vászonra (nem fókuszálható elemre) kattintás sem: a billentyűk (Delete,
    // Ctrl+Z, Esc) a régi oldalhoz mentek. A szülő ablak `focus()`-a visszaveszi.
    // Nem `blur()`: Safariban az iframe elengedése az egész ablakról leveszi a fókuszt (a következő kattintások is
    // elvesznek) – helyette a vászon eleme kapja (programból fókuszálható, `tabindex=-1`; app.css: keret nélkül).
    function releaseLiveFocus() {
      const focused = document.activeElement;
      if (!focused?.closest?.(".web-live")) return;
      const host = mount.querySelector(".editor-canvas");
      if (!host) return;
      if (!host.hasAttribute("tabindex")) host.tabIndex = -1;
      // Safari: a jobb klikk a hídon át érkezik, a dokumentum fókusza ilyenkor az oldalnál marad (`document.hasFocus()`
      // hamis) – a szülő ablak `focus()`-a veszi vissza, utána kapja az elem (2026-12-07).
      if (!document.hasFocus()) window.focus();
      host.focus({preventScroll: true});
    }
    // Nyugalmi megállítás: fut az interaktív és a kijelölt élő ablak, a többi áll. A kijelölt csak a vászon görgetése
    // (pásztázás, nagyítás: `liveViewMoving`) és az objektumok mozgatása alatt áll: a dobozra nyomástól felengedésig
    // (`liveObjectPress` – a húzás indulása ne várjon az oldal képkockáira, PERF.md 11. szabály), és amíg egy húzás,
    // átméretezés tart. Kattintás az üres vásznon, vonalhúzás, kijelölő téglalap, a görgetősáv húzása nem állítja meg.
    // Csak változáskor küld (`liveFrozenNow`: az ablaknak utoljára küldött állapot).
    const liveFrozenNow = new Map();
    const liveObjectPress = ref(false);
    const objectGestures = new Set(["move", "batch", "clone", "resize"]);
    function syncLiveRun() {
      if (!webLiveEnabled) return;
      const motion = gesture.value, moving = !!motion?.moved && objectGestures.has(motion.type);
      const active = liveActive.value, pressing = liveObjectPress.value || liveViewMoving.value || moving;
      for (const id of liveAwake.value) {
        if (liveStates.get(id) !== "ready") continue;
        const frozen = id !== active && (pressing || !selectedLive(id) && ledLive.value !== id);
        if (liveFrozenNow.get(id) === frozen) continue;
        liveFrozenNow.set(id, frozen);
        webFrames.send(id, "freeze", {on: frozen});
      }
      for (const id of [...liveFrozenNow.keys()]) if (!liveAwake.value.has(id)) liveFrozenNow.delete(id);
    }
    if (webLiveEnabled && typeof window.addEventListener === "function") {
      watchEffect(syncLiveRun);
      window.addEventListener("pointerdown", event => {
        const target = event.target;
        if (event.button === 0 && !event.ctrlKey && target?.closest?.("[data-node]") && !target.closest(".web-live-bars, .web-live.active")) liveObjectPress.value = true;
        // Kattintás az interaktív oldalon kívül: a fókusz sem maradhat egy élő oldalban (Safari, releaseLiveFocus).
        if (!target?.closest?.(".web-live.active")) releaseLiveFocus();
      }, {capture: true, passive: true});
      for (const type of ["pointerup", "pointercancel", "blur"]) window.addEventListener(type, () => { liveObjectPress.value = false; }, {capture: true, passive: true});
    }
    // A helyek kiosztása (web-live.js liveSlots): a nézet rögzítésekor, a kijelölés és az élő dobozok változásakor –
    // mozdulat közben nem. Nincs időzítő.
    const liveUsed = new Map();                     // doboz → mikor volt utoljára kijelölve / interaktív (a felfüggesztés sorrendje)
    const liveElements = new Map();                 // doboz → az oldal elemszáma (a híd `metrics` üzenetéből): a memóriabecsléshez
    const liveHidden = reactive(new Set());         // felfüggesztett ablakok, amelyek állapotáról kép készült: nem rajzolódnak
    const liveAway = ref(false);                    // (a háttérben töltött idő utáni kiürítés megszűnt: a betöltött ablak marad)
    const localCaptured = new Map();                // doboz → az utoljára képre vett állapot kulcsa
    function localViewKey(id) {
      const node = nodeMap.value.get(id), scroll = liveScroll.get(id)?.scroll ?? [0, 0];
      return [webFrames.frames.get(id)?.path, ...scroll.map(Math.round), node?.width, node?.height, webScaleOf(node ?? {})].join("|");
    }
    function wantsLocalView(id) {
      const node = nodeMap.value.get(id), entry = webFrames.frames.get(id), metrics = liveScroll.get(id);
      if (!node || liveStates.get(id) !== "ready" || !entry) return false;
      // Felfüggesztés mellett (webSuspended) a kiszoruló ablakról mindig kép készül: a passzív doboz azt mutatja, amit a
      // felfüggesztett mutatott (animáció állása, űrlap, görgetés) – nincs látható váltás. Felfüggesztés nélkül csak akkor,
      // ha az állapot eltér a saját előnézettől (görgetés, aloldal).
      if (webSuspended > 0) return true;
      const home = linkDestination(node.link)?.href;
      return (!!entry.path && !!home && entry.path !== home) || !!metrics?.scroll.some(value => Math.abs(value) > 1);
    }
    // Safari az élő oldal saját rétegeit (backdrop-filter, filter, will-change) minden léptékváltáskor újrarajzolja (a
    // szerkesztővel közös szálon): egy ilyen oldal kicsinyítéskor 12–20 fps, 1–2 mp-es képkockákkal (2026-12-09, G9).
    // Ezért nagyítás / kicsinyítés közben az ablak rejtve van, és alatta a doboz képe látszik – de csak ha a kép a látott
    // állapotot mutatja: a látott állapot helyi képe (localViews), vagy a kezdőoldal tetején a doboz pillanatképe. Az
    // interaktív ablak látszik. A jelző a csomagolón (`data-zooming`, app.css), Vue-újrarajzolás nélkül.
    const zoomHidden = new Set();
    function livePictured(id) {
      const node = nodeMap.value.get(id), entry = webFrames.frames.get(id), metrics = liveScroll.get(id);
      if (!node || !entry || liveStates.get(id) !== "ready" || (liveActive.value === id && (!webZoomActive || liveTouched.has(id)))) return false;
      const scroll = (metrics?.scroll ?? [0, 0]).map(Math.round), local = localViewOf(node);
      if (local) return local.path === entry.path && local.scroll.map(Math.round).every((value, axis) => value === scroll[axis]);
      const home = linkDestination(node.link)?.href;
      return !!node.webSnapshot && !snapshotLost.has(id) && !snapshotStale(node) && entry.path === home && scroll.every(value => Math.abs(value) <= 1);
    }
    function zoomLivePictures(on) {
      // A rejtett (visibility) ablak elveszti a fókuszt: az interaktív ablak a zoom végén visszakapja.
      let refocus = null;
      for (const element of zoomHidden) { element.removeAttribute("data-zooming"); if (element.dataset.live === liveActive.value) refocus = liveActive.value; }
      zoomHidden.clear();
      if (refocus) focusLive(refocus);
      if (!on) return;
      for (const element of canvas.value?.querySelectorAll?.(".web-live[data-live]") ?? []) {
        if (!livePictured(element.dataset.live)) continue;
        element.setAttribute("data-zooming", "");
        zoomHidden.add(element);
      }
    }
    // A görgetett / aloldalon álló (nem interaktív) ablak látott állapotáról tétlen pillanatban helyi kép készül (egyszer
    // állapotonként): a következő nagyításkor is a kép látszik helyette (zoomLivePictures). Csak ahol ez a mód él (Safari).
    const localPending = new Set();
    function refreshLocalView(id) {
      if (!webZoomPicture || localPending.has(id)) return;
      localPending.add(id);
      idle(2500).then(() => {
        localPending.delete(id);
        const node = nodeMap.value.get(id), entry = webFrames.frames.get(id);
        if (!node || !entry || liveActive.value === id || liveStates.get(id) !== "ready" || liveParting.has(id) || livePictured(id)) return;
        const home = linkDestination(node.link)?.href, metrics = liveScroll.get(id);
        if (entry.path === home && !metrics?.scroll.some(value => Math.abs(value) > 1)) return;
        const key = localViewKey(id);
        if (localCaptured.get(id) === key) return;
        localCaptured.set(id, key);
        captureLocalView(id);
      });
    }
    function captureLocalView(id, parked = false) {
      const node = nodeMap.value.get(id), entry = webFrames.frames.get(id), metrics = liveScroll.get(id);
      liveParting.add(id);
      const anchors = [...new Set(sceneEdges.value.flatMap(edge => [[edge.source, edge.sourceAnchor], [edge.target.node, edge.target.anchor]])
        .filter(([other, anchor]) => other === id && anchor && !contentAnchor(anchor)).map(([, anchor]) => anchor))].slice(0, 64);
      const view = {path: entry.path, scroll: [...(metrics?.scroll ?? [0, 0])], width: node.width, height: node.height, scale: webScaleOf(node), saved: savedViewKey(node)};
      // A képkészítés a főszálon fut (száz ms-ok): tétlen pillanatban indul (nincs mozdulat, 0,6 mp-e nincs bemenet) –
      // a kiszoruló ablak addig a memóriában marad (liveParting).
      idle(600).then(() => nodeMap.value.has(id) && webFrames.frames.has(id) ? captureFrame(webFrames, id, {anchors}) : {error: "nincs ablak"}).then(image => {
        // Hiányos kép (átmenetileg le nem tölthető erőforrás) nem lesz a látott állapot képe: a doboz a saját előnézetét
        // mutatja, a felfüggesztett ablak futva marad.
        if (image.error || image.missing || !nodeMap.value.has(id)) { dropLocalView(id); return; }
        dropLocalView(id);
        localViews.set(id, markRaw({...view, url: URL.createObjectURL(image.blob), anchors: image.anchors ?? {}}));
        // Felfüggesztett ablak: a kép elkészült, az ablak kikerül a rajzolásból (ha közben nem változott az állapota).
        if (parked && localCaptured.get(id) === localViewKey(id)) liveHidden.add(id);
      }, () => dropLocalView(id)).finally(() => { liveParting.delete(id); allocateLive(); });
    }
    // Ébredéskor (az ébredés utáni első betöltéskor; a felhasználó saját aloldal-váltása után nem) az ablak a közös,
    // mentett állapotra áll (`webPage`, `webScroll`: 2026-12-07, mindenki ugyanazt nyitja meg), vagy – ha a közös állapot
    // az elalvása óta nem változott – a saját, elalvás előtti aloldalára és görgetésére. Előadás követésénél a vezetőé az
    // elsőbb (applyWebNav). Aloldalra lépéskor a görgetés a következő betöltéskor jön (`wakeTargets`).
    const wokenWindows = new Set();                 // ébredés óta már visszaállított ablakok
    const wakeTargets = new Map();                  // doboz → az ébredéskor megnyitott aloldal (a görgetés a betöltése után)
    const savedViewKey = node => (node?.webPage ?? "") + "|" + (node?.webScroll?.x ?? 0) + "," + (node?.webScroll?.y ?? 0);
    function restoreOnWake(id) {
      if (webNavs.has(id)) return;
      const pending = wakeTargets.get(id);
      if (wokenWindows.has(id) && !pending) return;
      wokenWindows.add(id);
      wakeTargets.delete(id);
      const node = nodeMap.value.get(id), entry = webFrames.frames.get(id), base = node && linkDestination(node.link)?.href;
      if (!node || !entry || !base) return;
      const local = localViews.get(id);
      const target = local && local.saved === savedViewKey(node) ? {path: local.path, scroll: local.scroll}
        : {path: node.webPage ? base + node.webPage : null, scroll: node.webScroll ? [node.webScroll.x, node.webScroll.y] : [0, 0]};
      if (target.path && entry.path !== target.path && !pending) { wakeTargets.set(id, target.path); webFrames.send(id, "goto", {path: target.path}); return; }
      if (target.scroll.some(value => Math.abs(value) > 1)) webFrames.send(id, "goto", {scroll: target.scroll});
    }
    // A közös állapot mentése (a doboz `webPage` / `webScroll` mezője): az élő doboz elengedésekor és elalvása előtt a
    // szokásos lapmentéssel; a lap elhagyásakor (`leaving`) egy kis, keepalive kéréssel (/api/web-view), mert a teljes lap
    // mentése bezáráskor nem biztos. Nem visszavonható lépés (a visszavonás alapállapota is megkapja).
    function saveLiveView(id, leaving = false) {
      if (readOnly) return;
      const node = nodeMap.value.get(id), entry = webFrames.frames.get(id), base = node && linkDestination(node.link)?.href;
      if (!node || !base || !entry?.path?.startsWith(base) || liveStates.get(id) !== "ready") return;
      const page = entry.path.slice(base.length);
      if (page && (page.length > 2048 || page.startsWith("/") || page.includes("..") || page.includes("://") || page.includes("\\"))) return;
      const [x, y] = (liveScroll.get(id)?.scroll ?? [0, 0]).map(value => Math.min(100000, Math.max(0, Math.round(value))));
      if ((node.webPage ?? "") === page && (node.webScroll?.x ?? 0) === x && (node.webScroll?.y ?? 0) === y) return;
      const apply = target => {
        if (!target) return;
        if (page) target.webPage = page; else delete target.webPage;
        if (x || y) target.webScroll = {x, y}; else delete target.webScroll;
      };
      apply(node);
      apply(historyBase?.nodes.find(item => item.id === id));
      if (leaving) {
        fetch("/api/web-view/" + path, {method: "POST", keepalive: true, headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf},
          body: JSON.stringify({id, page: page || null, scroll: [x, y]})}).catch(() => {});
        return;
      }
      markDirty();
    }
    // Átméretezett élő doboz: a régi arányú pillanatkép helyett új készül (tétlen pillanatban, autoSnapshot).
    watchEffect(() => {
      for (const node of liveNodes.value) if (liveStates.get(node.id) === "ready" && snapshotStale(node)) autoSnapshot(node.id);
    });
    watch(() => [...plainInfo.entries()].map(([id, info]) => id + ":" + info.version).join("|") + "|" + orderedNodes.value.filter(node => node.webPlain).map(node => node.id + ":" + Math.round(node.width)).join("|"),
      () => { if (!liveViewMoving.value) refreshPlainLevels(); });
    function leaveLiveViews() { if (navHeld) saveLiveView(navHeld, true); }
    function allocateLive() {
      // Dobozmozgatás (lenyomástól elengedésig) alatt nincs ébresztés és altatás: a lenyomás kijelöl, de az élő ablak csak
      // elengedéskor indul – a húzás indulása nem vár az oldal betöltésére (PERF.md 11. szabály), és a húzott doboz elemei
      // (a görgetősáv is) a mozdulat elején összegyűjtöttek maradnak (nodeElements).
      if (gesture.value && objectGestures.has(gesture.value.type)) return;
      // LowPerformance módban csak a kijelölt (vagy interaktív) élő doboz ablaka fut, a többi a képét mutatja (2026-12-09).
      const wanted = id => id === liveActive.value || (selected.value?.kind === "node" ? selected.value.id === id : !!batch.value?.nodes?.includes(id));
      const nodes = benchMotionOff ? [] : lowPerformance.value ? liveNodes.value.filter(node => wanted(node.id)) : liveNodes.value, {width, height} = size.value;
      let awake = [];
      if (nodes.length && width && height) {
        const t = view.value, [centerX, centerY] = center(), now = performance.now();
        const chosen = selected.value?.kind === "node" ? new Set([selected.value.id]) : new Set(batch.value?.nodes ?? []);
        if (ledLive.value) chosen.add(ledLive.value);
        for (const id of peerLed) if (nodeMap.value.has(id)) chosen.add(id);
        for (const id of chosen) if (liveAwake.value.has(id)) liveUsed.set(id, now);
        if (liveActive.value) liveUsed.set(liveActive.value, now);
        for (const id of [...liveUsed.keys()]) if (!nodeMap.value.has(id)) liveUsed.delete(id);
        const result = liveSlots(nodes.map(node => {
          const x = t.x + t.k * (centerX + node.position.x), y = t.y + t.k * (centerY + node.position.y);
          return {id: node.id, distance: Math.hypot(x - width / 2, y - height / 2)};
        }), {active: liveActive.value, selected: chosen, running: liveAwake.value, limit: 1, suspend: webSuspended, usedAt: liveUsed,
          budget: webBudget, cost: id => pageCost(liveElements.get(id)), loadAll: true});
        // Egy aktív (futó) ablak van; a többi betöltött ablak felfüggesztve, de **láthatóan** áll a dobozán (megállítva,
        // egér nélkül): nincs képcsere, így visszaváltáskor semmi nem villan (docs/web-kep-ujragondolas-plan.md 1.).
        // Megnyitáskor minden élő doboz betöltődik (2.), egyszerre legfeljebb kettő tölt: a többi a sorára vár (a
        // betöltés végén – onState – újra fut a kiosztás). A kijelölt és az interaktív nem vár.
        let loading = [...liveAwake.value].filter(id => !["ready", "failed"].includes(liveStates.get(id))).length;
        awake = result.awake.filter(id => liveAwake.value.has(id) || chosen.has(id) || id === liveActive.value || loading++ < 2);
      }
      // Elalvó ablak: ha görgetve van vagy aloldalon áll, előbb kép készül a látott állapotról (addig még fut).
      for (const id of liveAwake.value) {
        if (awake.includes(id) || liveParting.has(id)) continue;
        if (!wantsLocalView(id)) { dropLocalView(id); localCaptured.delete(id); continue; }
        // Ugyanarról az állapotról csak egyszer (sikertelen kép után sem próbálja újra ugyanígy).
        const key = localViewKey(id);
        if (localCaptured.get(id) !== key) { localCaptured.set(id, key); captureLocalView(id); }
      }
      for (const id of liveParting) if (!awake.includes(id) && nodeMap.value.has(id)) awake.push(id);
      const current = liveAwake.value;
      if (awake.length !== current.size || awake.some(id => !current.has(id))) liveAwake.value = new Set(awake);
      if (liveActive.value && !awake.includes(liveActive.value)) leaveLive();
    }
    {
      watch(() => [liveNodes.value.map(node => node.id + ":" + node.position.x + ":" + node.position.y + ":" + node.width + ":" + node.height).join("|"),
        view.value, size.value.width, size.value.height, selected.value, batch.value, liveActive.value, motionOff.value, gesture.value?.type ?? null, ledLive.value, [...peerLed].join(), liveAway.value], allocateLive, {immediate: true});
      // A figyelt horgonyok dobozonként: a rá kötött vonalvégek választói (a híd csak ezek helyét küldi).
      const anchorSelectors = computed(() => {
        const by = new Map();
        const add = (node, anchor) => { if (node && anchor && !contentAnchor(anchor)) (by.get(node) ?? by.set(node, new Set()).get(node)).add(anchor); };
        for (const edge of sceneEdges.value) { add(edge.source, edge.sourceAnchor); add(edge.target.node, edge.target.anchor); }
        for (const wire of peerWires.value.values()) { add(wire.to.node, wire.to.anchor); add(wire.from.node, wire.from.anchor); }
        return by;
      });
      watchEffect(() => {
        for (const id of liveStates.keys()) webFrames.watch(id, [...(anchorSelectors.value.get(id) ?? [])].sort().slice(0, 64));
      });
      // Interaktív állapotból kilépés: lenyomás az élő ablakon kívül (az iframe-en belüli lenyomás nem jut ide).
      window.addEventListener("pointerdown", event => {
        if (liveActive.value && !event.target?.closest?.(".web-live.active")) leaveLive();
      }, true);
    }
    // A horgony téglalapja a munkalap koordinátáiban (`node`: a rajzolt doboz); null, ha nincs ismert helye – ilyenkor a
    // vonal a doboz széléhez csatlakozik. Élő dobozon a híd `rects` üzenetéből (a nézetablak CSS-képpontjai × oldalnagyítás).
    function anchorRect(node, selector) {
      if (contentAnchor(selector)) return contentRect(node, selector);
      // Kép mód: az elem helye a kép mellé tárolt arányokból, a görgetéssel. A teljes elem (a dobozra vágást a vonal
      // ál-doboza végzi: geometry.js anchoredBox) – így az elemen belüli hely (`at`) ugyanott van, ahol a mutató volt.
      if (plainWebNode(node)) {
        const rect = plainRect(node, selector);
        if (!rect) return null;
        return {x: node.position.x - node.width / 2 + rect[0], y: node.position.y - node.height / 2 + rect[1], width: rect[2], height: rect[3]};
      }
      // Vonalhúzás közben a most jelzett elem helye (még nem figyelt választó) a híd `picked` üzenetéből. Csak ilyenkor
      // olvasva: a többi horgonyos vonal így nem függ a jelzéstől (nem rajzolódik újra minden egérmozdulatnál).
      const known = liveAnchors.get(node.id)?.rects[selector];
      const picked = known ? null : livePicked.value;
      const rect = known ?? (picked?.node === node.id && picked.selector === selector ? picked.rect : undefined);
      if (!rect) {
        // Alvó dobozon a kép kísérőjéből (arányok a doboz méretéhez).
        // Elsőbbség: az elalvás előtti helyi kép, majd a doboz pillanatképe; ha egyikben sincs
        // (a kép a vonal behúzása előtt készült, az új még nincs kész), az utolsó élő hely – a vonal sosem esik a doboz szélére.
        if (liveAnchors.has(node.id)) return null;
        const local = localViewOf(node);
        const stored = local && selector in local.anchors ? local.anchors[selector]
          : node.webSnapshot ? snapshotAnchors.get(node.id)?.anchors[selector] : undefined;
        if (Array.isArray(stored) && stored.length === 4) return {x: node.position.x - node.width / 2 + stored[0] * node.width, y: node.position.y - node.height / 2 + stored[1] * node.height,
          width: stored[2] * node.width, height: stored[3] * node.height};
        const last = lastRects.get(node.id)?.rects[selector];
        if (!last) return null;
        const lastScale = webScaleOf(node);
        return {x: node.position.x - node.width / 2 + last[0] * lastScale, y: node.position.y - node.height / 2 + last[1] * lastScale, width: last[2] * lastScale, height: last[3] * lastScale};
      }
      const scale = webScaleOf(node);
      return {x: node.position.x - node.width / 2 + rect[0] * scale, y: node.position.y - node.height / 2 + rect[1] * scale, width: rect[2] * scale, height: rect[3] * scale};
    }
    // Elemválasztás vonalhúzás közben (5.5): ha SHIFT mellett a mutató futó, passzív élő doboz fölött áll, a híd
    // megkeresi és kiemeli az alatta lévő elemet (`pick` → `picked`); a hívó SHIFT nélkül `null`-t ad (a kiemelés
    // lekerül). Eredmény: a legutóbb jelzett elem választója ezen a dobozon, vagy undefined.
    let pickingNode = null;
    function pickAnchor(nodeID, point) {
      // Kép mód: a mutató alatti elem a kép mellé tárolt elemhelyekből (a legkisebb, amelyik tartalmazza a pontot).
      const still = nodeID ? drawnNode(nodeID) : null;
      if (still && plainWebNode(still)) {
        if (pickingNode && pickingNode !== nodeID) { webFrames.send(pickingNode, "pick", {point: null}); pickPending.delete(pickingNode); }
        pickingNode = nodeID;
        const scale = webScaleOf(still), x = point.x - still.position.x + still.width / 2, y = point.y - still.position.y + still.height / 2;
        let best = null;
        for (const selector of Object.keys(plainInfo.get(nodeID)?.anchors ?? {})) {
          const rect = plainRect(still, selector);
          if (rect && x >= rect[0] && y >= rect[1] && x <= rect[0] + rect[2] && y <= rect[1] + rect[3] && (!best || rect[2] * rect[3] < best.rect[2] * best.rect[3])) best = {selector, rect};
        }
        const known = livePicked.value, rect = best?.rect.map(value => value / scale);
        if (!best) { if (known?.node === nodeID) livePicked.value = null; return undefined; }
        if (known?.node !== nodeID || known.selector !== best.selector || known.rect.join() !== rect.join()) livePicked.value = {node: nodeID, selector: best.selector, label: "", rect};
        return best.selector;
      }
      const node = nodeID && liveStates.get(nodeID) === "ready" && liveActive.value !== nodeID ? drawnNode(nodeID) : null;
      if (pickingNode && pickingNode !== node?.id) {
        webFrames.send(pickingNode, "pick", {point: null});
        pickPending.delete(pickingNode);
        if (livePicked.value?.node === pickingNode) livePicked.value = null;
      }
      pickingNode = node?.id ?? null;
      if (!node) return undefined;
      const scale = webScaleOf(node);
      const at = {x: (point.x - node.position.x + node.width / 2) / scale, y: (point.y - node.position.y + node.height / 2) / scale};
      // Egyszerre legfeljebb egy kérés: lassú (nagy) oldalon a kérések nem torlódnak fel – a válaszig csak a legutolsó hely
      // várakozik (onPicked küldi). 300 ms válasz nélkül újra küld (az oldal közben újratöltődhetett).
      const pending = pickPending.get(node.id);
      if (pending && performance.now() - pending.at < 300) pending.next = at;
      else sendPick(node.id, at);
      // A legutóbbi válasz eleme csak addig érvényes, amíg a mutató rajta van: a válaszig (lassú oldal, Safari) a vég nem
      // ragad a már elhagyott elemre, hanem a dobozon belül a mutatót követi.
      const picked = livePicked.value, rect = picked?.node === node.id ? picked.rect : null;
      if (!Array.isArray(rect) || at.x < rect[0] - 2 || at.y < rect[1] - 2 || at.x > rect[0] + rect[2] + 2 || at.y > rect[1] + rect[3] + 2) return undefined;
      return picked.selector;
    }
    // A mutató alatti oldalelem kiemelése vonalhúzás közben, a szerkesztő rétegében (DomViewLayer). Nem az oldalban: ott a
    // kiemelő elem írása az oldal stílusszámolását és újrafestését kérte – Safariban a szerkesztő szálán, mozdulatonként.
    function pickHighlight() {
      const picked = livePicked.value, rect = picked?.rect;
      if (!Array.isArray(rect) || picked.node !== pickingNode) return null;
      const node = drawnNode(picked.node);
      if (!node) return null;
      const scale = webScaleOf(node), left = node.position.x - node.width / 2, top = node.position.y - node.height / 2;
      const x0 = Math.max(left, left + rect[0] * scale), y0 = Math.max(top, top + rect[1] * scale);
      const x1 = Math.min(left + node.width, left + (rect[0] + rect[2]) * scale), y1 = Math.min(top + node.height, top + (rect[1] + rect[3]) * scale);
      if (x1 <= x0 || y1 <= y0) return null;
      const pad = 2 / zoomScale.value;
      return h("rect", {"data-editor-only": "", "pointer-events": "none", x: x0 - pad, y: y0 - pad, width: x1 - x0 + 2 * pad, height: y1 - y0 + 2 * pad,
        rx: 4 / zoomScale.value, fill: "#4168e926", stroke: "#4168e9", "stroke-width": 2, "vector-effect": "non-scaling-stroke"});
    }
    const pickPending = new Map();
    function sendPick(id, point) {
      pickPending.set(id, {at: performance.now(), next: null});
      webFrames.send(id, "pick", {point});
    }
    // Szabad hely a dobozon belül (SHIFT): a pont aránya a rajzolt doboz méretéhez, 0–1 közé szorítva, négy tizedesre.
    function placeWithin(nodeID, point) {
      const node = drawnNode(nodeID);
      const ratio = (value, start, size) => size > 0 ? Math.round(Math.min(1, Math.max(0, (value - start) / size)) * 10000) / 10000 : .5;
      return [ratio(point.x, node.position.x - node.width / 2, node.width), ratio(point.y, node.position.y - node.height / 2, node.height)];
    }
    // Weboldal-elemre kötött vég: nagy elemen (legalább 80×40 képpont) a pont aránya az elem téglalapjához (a híd `picked`
    // üzenete, az oldal képpontjaiban); kisebb elemen (gomb, link, mező) mindig az elem közepe.
    const PLACE_MIN = [80, 40];
    function placeWithinPicked(nodeID, selector, point) {
      const picked = livePicked.value, rect = picked?.node === nodeID && picked.selector === selector ? picked.rect : null;
      if (!Array.isArray(rect)) return null;
      if (rect[2] < PLACE_MIN[0] || rect[3] < PLACE_MIN[1]) return [.5, .5];
      const node = drawnNode(nodeID), scale = webScaleOf(node);
      const ratio = (value, start, size) => Math.round(Math.min(1, Math.max(0, (value - start) / size)) * 10000) / 10000;
      return [ratio((point.x - node.position.x + node.width / 2) / scale, rect[0], rect[2]), ratio((point.y - node.position.y + node.height / 2) / scale, rect[1], rect[3])];
    }
    // A mozdulat végén a kiemelés lekerül az oldalról.
    watch(gesture, current => { if (!current && pickingNode) pickAnchor(null); });
    // Élő nézet be / ki a dobozon (közös a lap minden szerkesztőjének; a modellben tárolódik).
    const liveMounted = id => ({el}) => webFrames.attach(id, el);
    const liveUnmounted = id => ({el}) => webFrames.detach(id, el);
    // Egy élő ablak: csak a saját doboza állapotát olvassa (PERF.md 7. szabály). A húzott doboz csomagolója a doboz
    // elemével együtt kap eltolást (nodeElements: batchShift, liftShift, más felhasználó mozgatásakor motionShift).
    // A .web doboz kijelölése a sima dobozéval egyezően, a tartalom fölött (a doboz közepéhez mért helyen): saját
    // kijelölésnél a keret (.node-frame: a téma kijelölt kerete), a világosító réteg körvonala (téma szerinti fényudvar;
    // kitöltés nélkül, a tartalom nem fakul) és keret nélküli témában a körülötte futó kijelölés; más felhasználóé az ő
    // színével pulzáló glow. A sima dobozon ugyanezek a felület alatt vannak.
    function webSelection(node, own, peerColor) {
      const [tag, geometry] = boxShapeGeometry(node);
      if (own) {
        const [outline, dimensions] = selectionOutline(node.shape, node.width, node.height);
        const themed = graphics.value.frame ?? {}, stroke = solidFrameStroke(node), width = themed.width ?? boxFrameWidth;
        return [
          h(tag, {...softRect(tag, geometry), key: "sel-tint", "data-editor-only": "", class: "selection-own-tint", style: {fill: "none"}, "aria-hidden": "true"}),
          themeFrameless() || !(themed.halo > 0) ? null : h(tag, {...geometry, key: "sel-halo", "data-editor-only": "", class: "node-halo", fill: "none", stroke,
            "stroke-width": width * 3, "stroke-opacity": themed.halo, "stroke-linejoin": "round", "pointer-events": "none", "aria-hidden": "true"}),
          themeFrameless() ? null : h(tag, {...geometry, key: "sel-edge", "data-editor-only": "", class: "node-frame web-select-edge", fill: "none", stroke,
            "stroke-width": width, "pointer-events": "none"}),
          themeFrameless() ? h(outline, {...dimensions, key: "sel-own", "data-editor-only": "", class: "selection-own", filter: glow("ownFrame", selectionTint(), node), fill: "none",
            stroke: selectionTint(), "stroke-width": 2.5, "pointer-events": "none"}) : null,
        ];
      }
      if (!peerColor) return [];
      const [outline, dimensions] = selectionOutline(node.shape, node.width, node.height);
      return [h(outline, {...dimensions, key: "sel-peer", "data-editor-only": "", class: "selection-glow", "data-calm": "", color: peerColor, filter: glow("peer", peerColor, node), fill: "none",
        stroke: peerColor, "stroke-width": 3, "pointer-events": "none"})];
    }
    const LiveFrame = {
      props: {node: Object, layer: Number},
      setup: props => () => {
        const node = props.node, position = renderPosition(node), destination = linkDestination(node.link), scale = webScaleOf(node);
        const active = liveActive.value === node.id, state = liveStates.get(node.id);
        // A görgetősáv minden futó (vagy álló) ablakon látszik, ha az oldal túlnyúlik rajta; a keret csak kijelölve.
        const bars = state === "ready" ? liveScrollbars(node) : [];
        // Felfüggesztett, képre vett ablak: rejtve (a doboz képe látszik alatta), amíg a kép a doboz méretéhez illik.
        // Képkészítés (élőből passzívba, vagy a kép nélküli passzív doboz első képe; más szerkesztőnél is): halvány ablak,
        // „Rendering…” felirat – közben a felfüggesztett ablak is látszik.
        const rendering = plainRendering.has(node.id) || plainWarm.has(node.id) || peerRendering.has(node.id);
        const parked = !active && !rendering && liveHidden.has(node.id) && !selectedLive(node.id) && !ledHere(node.id) && !!localViewOf(node);
        const frame = h("div", {key: "frame", class: ["web-live", {active, parked, rendering, ready: state === "ready"}], "data-live": node.id,
          style: {left: position.x - node.width / 2 + "px", top: position.y - node.height / 2 + "px", width: node.width + "px", height: node.height + "px",
            // Interaktívan az oldal minden fölött áll: a rajta átfutó vonalak és a fölötte álló dobozok nem fogják el az egeret.
            zIndex: active ? 2147483000 : props.layer}}, [
          h("iframe", {...frameAttributes, src: destination.href, title: nodeName(node), tabindex: active ? 0 : -1,
            onVnodeMounted: liveMounted(node.id), onVnodeBeforeUnmount: liveUnmounted(node.id),
            style: {width: node.width / scale + "px", height: node.height / scale + "px", transform: scale === 1 ? "none" : "scale(" + scale + ")"}}),
          // Interaktívan az oldal minden fölött áll: a dobozba kötött vonalak (oldalelemre, belső pontra) egy egérrel nem
          // fogható másolata az oldal fölött is látszik – ezek a vonalak sosem tűnhetnek el (2026-12-03).
          active ? liveWires(node, position) : null,
          state === "ready" && (active || selectedLive(node.id)) ? liveEdges(node) : null,
          rendering ? h("div", {key: "rendering", class: "web-rendering", role: "status"}, [h("span", null, "Rendering…" + (rasterWait.value && !peerRendering.has(node.id) ? " (" + rasterWait.value + ")" : ""))]) : null,
        ]);
        // A görgetősáv külön rétegben, minden fölött (a dobozon átfutó vonalak és a fölötte álló dobozok sem takarják). A
        // szerkezet mindig ugyanaz (csomagoló + sávréteg vagy üres hely): különben a Vue újra létrehozná az iframe-et, és az
        // oldal újratöltődne.
        // A kijelölés (webSelection) az ablak fölötti rétegben, körben `pad` hellyel a fényudvarnak és a külső körvonalnak.
        const own = selectedLive(node.id), peerColor = own ? null : nodeUiOf(node.id).peerColor, pad = 40;
        // A más felhasználó glow-jának pulzálása a rétegen (HTML-elem átlátszósága: a kompozitor végzi, a szűrős körvonal
        // nem rajzolódik újra képkockánként – nagy dobozon ez lassította a lapot).
        const marked = state === "ready" && (own || peerColor) ? h("div", {key: "select", class: ["web-live-select", {peer: !own}], "data-live-select": node.id, "aria-hidden": "true",
          style: {left: position.x - node.width / 2 - pad + "px", top: position.y - node.height / 2 - pad + "px", width: node.width + 2 * pad + "px", height: node.height + 2 * pad + "px",
            zIndex: active ? 2147483050 : own ? 2147481900 : props.layer}},
          [h("svg", {width: node.width + 2 * pad, height: node.height + 2 * pad, viewBox: [-node.width / 2 - pad, -node.height / 2 - pad, node.width + 2 * pad, node.height + 2 * pad].join(" ")},
            [h("g", {class: own ? "own-selected" : undefined}, webSelection(node, own, peerColor))])]) : null;
        return [frame, bars.length ? h("div", {key: "bars", class: "web-live-bars", "data-live-bars": node.id,
          style: {left: position.x - node.width / 2 + "px", top: position.y - node.height / 2 + "px", width: node.width + "px", height: node.height + "px",
            // Kijelölve minden fölött; kijelöletlenül a doboz rétegében (a fölötte álló doboz takarja).
            zIndex: active ? 2147483100 : selectedLive(node.id) ? 2147482000 : props.layer}}, bars) : null, marked];
      },
    };
    function liveWires(node, position) {
      // A kigörgetett horgonyú vonal nem kerül az oldal fölé (sunkEdges: a doboz mögött fut).
      const sunk = sunkEdges.value;
      const inner = sceneEdges.value.filter(edge => !sunk.has(edge.id) && ((edge.source === node.id && (edge.sourceAnchor || edge.sourceAt)) ||
        (edge.target.node === node.id && (edge.target.anchor || edge.target.at))));
      if (!inner.length) return null;
      const left = position.x - node.width / 2, top = position.y - node.height / 2;
      return h("svg", {key: "wires", class: "web-live-wires", "aria-hidden": "true", width: node.width, height: node.height,
        viewBox: left + " " + top + " " + node.width + " " + node.height}, inner.map(original => {
        const edge = displayedEdge(original), geometry = wireGeometry(edge), {stroke, ends, paint, taper} = cachedWireDrawing(edge, geometry);
        return h("g", {key: edge.id, fill: "none", "stroke-linecap": "round"}, [
          h("path", {...stroke, ...(taper ? {fill: paint.color} : {stroke: paint.color})}),
          renderArrow(ends.source, paint.color), renderArrow(ends.target, paint.color)]);
      }));
    }
    // Az élő doboz kerete (app.css .web-live-edge): interaktív állapotban is a vászoné – a széléről a doboz húzható (az oldal
    // kilép az interaktív állapotból, a doboz kijelölve marad), a sarkairól méretezhető, Ctrl-lal vonal indul. Kijelölt
    // dobozon is megvan (a lenyomás a dobozé, mint eddig), így a kilépéskor nem tűnik el a fogott elem (a mutató rajta marad).
    const liveEdgeSides = ["top", "right", "bottom", "left"], liveEdgeCorners = [[-1, -1], [1, -1], [1, 1], [-1, 1]];
    function liveEdges(node) {
      const press = event => {
        if (liveActive.value === node.id) leaveLive();
        if (event.button === 0 && !event.ctrlKey && !event.altKey) liveObjectPress.value = true;
        pressNode(event, node);
      };
      const corner = (sx, sy) => event => {
        if (event.ctrlKey || event.altKey || readOnly) return press(event);
        if (liveActive.value === node.id) leaveLive();
        pressCorner(event, node, sx, sy, true);
      };
      return h("div", {class: "web-live-edges", onContextmenu: event => context(event, "node", node.id)}, [
        ...liveEdgeSides.map(side => h("div", {key: side, class: "web-live-edge web-live-edge-" + side, onPointerdown: press})),
        ...liveEdgeCorners.map(([sx, sy]) => h("div", {key: sx + ":" + sy, class: "web-live-corner",
          style: {[sy < 0 ? "top" : "bottom"]: 0, [sx < 0 ? "left" : "right"]: 0, cursor: sx === sy ? "nwse-resize" : "nesw-resize"},
          onPointerdown: corner(sx, sy)})),
      ]);
    }
    // A kijelölt (egyetlen vagy csoportos kijelölésben álló) élő doboz.
    function selectedLive(id) { return selected.value?.kind === "node" ? selected.value.id === id : !!batch.value?.nodes?.has(id); }
    // Saját görgetősáv az élő ablak jobb szélén és alján (a híd `metrics` üzenetéből; web-bridge.js): a vastagsága a
    // nagyítástól független, kijelölt vagy interaktív dobozon látszik és fogható. A húzás (és a sávra kattintás) a hídon át
    // görgeti az oldalt; a doboz húzása, kijelölése nem indul el. Csak ha az oldal túlnyúlik a nézetablakon.
    function liveScrollbars(node, {size = null, still = false} = {}) {
      const metrics = size ? {scroll: localViewOf(node)?.scroll ?? [0, 0], size: size.size, viewport: size.viewport} : liveScroll.get(node.id);
      if (!metrics) return [];
      const bars = [], needed = axis => metrics.viewport[axis] > 0 && metrics.size[axis] - metrics.viewport[axis] > 1;
      for (const vertical of [true, false]) {
        const axis = vertical ? 1 : 0, view = metrics.viewport[axis], full = metrics.size[axis], range = full - view;
        if (!needed(axis)) continue;
        const share = Math.min(1, view / full), position = Math.min(1, Math.max(0, metrics.scroll[axis] / range));
        bars.push(h("div", {key: vertical ? "sb-y" : "sb-x", class: ["web-live-sb", vertical ? "web-live-sb-y" : "web-live-sb-x"],
          onPointerdown: still ? undefined : event => dragLiveScroll(event, node.id, vertical),
          // A sáv a saját eseményeit elnyeli: a vászon nem veszi kattintásnak.
          // Jobb klikkre a doboz helyi menüje (a böngészőé nem: az a felengedést is elnyelte, és a vászon pásztázó állapotban maradt).
          onPointerup: stopEvent, onMousedown: stopEvent, onClick: stopEvent, onDblclick: stopEvent, onContextmenu: event => context(event, "node", node.id)}, [
          h("div", {class: "web-live-sb-thumb", style: {[vertical ? "height" : "width"]: share * 100 + "%",
            [vertical ? "top" : "left"]: position * (1 - share) * 100 + "%"}}),
        ]));
      }
      return bars;
    }
    const stopEvent = event => event.stopPropagation();
    function dragLiveScroll(event, id, vertical) {
      if (event.button !== 0) return;
      event.preventDefault();
      event.stopPropagation();
      const track = event.currentTarget, thumb = track.firstElementChild, axis = vertical ? 1 : 0;
      const metrics = liveScroll.get(id);
      if (!metrics || !thumb) return;
      // Kijelöletlen dobozon a sáv rögtön húzható, és a doboz kijelölődik (az interaktív állapot nem indul).
      if (!selectedLive(id)) { menu.value = null; if (liveActive.value) leaveLive(); selectNode(id); }
      const trackBox = track.getBoundingClientRect(), thumbBox = thumb.getBoundingClientRect();
      const length = vertical ? trackBox.height : trackBox.width, size = vertical ? thumbBox.height : thumbBox.width;
      const range = metrics.size[axis] - metrics.viewport[axis], travel = Math.max(1, length - size);
      const at = event => vertical ? event.clientY : event.clientX;
      const thumbStart = vertical ? thumbBox.top : thumbBox.left;
      // A sávra (a hüvelyk mellé) kattintva a hüvelyk közepe oda ugrik, onnan húzható tovább.
      let origin = metrics.scroll[axis];
      if (at(event) < thumbStart || at(event) > thumbStart + size) {
        origin = Math.min(range, Math.max(0, (at(event) - (vertical ? trackBox.top : trackBox.left) - size / 2) / travel * range));
        scrollLive(id, axis, origin, metrics);
      }
      const startAt = at(event);
      track.setPointerCapture?.(event.pointerId);
      track.classList.add("dragging");
      const move = moved => scrollLive(id, axis, Math.min(range, Math.max(0, origin + (at(moved) - startAt) / travel * range)), metrics);
      const end = () => {
        track.removeEventListener("pointermove", move);
        track.classList.remove("dragging");
      };
      track.addEventListener("pointermove", move);
      track.addEventListener("pointerup", end, {once: true});
      track.addEventListener("pointercancel", end, {once: true});
    }
    function scrollLive(id, axis, value, metrics) {
      const to = [...metrics.scroll];
      to[axis] = Math.round(value);
      webFrames.send(id, "scroll", {to});
    }
    function withLiveFrames(children) {
      const awake = liveAwake.value;
      // Alvó élő doboz (előnézeti kép): sáv az utolsó ismert oldalméretből, az oldal tetején – felébredéskor az oldal is
      // ott kezdődik. Csak jelzés: a lenyomás a dobozé (kijelöli, és felébred).
      const sleeping = liveNodes.value.filter(node => !awake.has(node.id) && liveSizes.has(node.id));
      const playing = playingVideo.value ? nodeMap.value.get(playingVideo.value) : null;
      if (!awake.size && !sleeping.length && !playing) return children;
      const order = new Map();
      const placed = children.map((child, index) => {
        if (typeof child.key === "string" && child.key.startsWith("node/")) order.set(child.key.slice(5), 2 * index);
        return cloneVNode(child, {style: {zIndex: 2 * index}});
      });
      const frames = liveNodes.value.filter(node => awake.has(node.id)).sort((a, b) => a.id < b.id ? -1 : 1)
        .map(node => h(LiveFrame, {key: "live/" + node.id, node, layer: (order.get(node.id) ?? 0) + 1}));
      const rests = sleeping.sort((a, b) => a.id < b.id ? -1 : 1).map(node => {
        const bars = liveScrollbars(node, {size: liveSizes.get(node.id), still: true}), position = renderPosition(node);
        return bars.length ? h("div", {key: "rest-bars/" + node.id, class: "web-live-bars web-live-bars-rest", "data-live-rest": node.id,
          style: {left: position.x - node.width / 2 + "px", top: position.y - node.height / 2 + "px", width: node.width + "px", height: node.height + "px",
            zIndex: (order.get(node.id) ?? 0) + 1}}, bars) : null;
      }).filter(Boolean);
      return [...placed, ...frames, ...rests, ...(playing ? [videoLayer(playing, (order.get(playing.id) ?? 0) + 1)] : [])];
    }
    // A lejátszott YouTube-videó a HTML-rétegben, a doboz helyén és rétegében (mint az élő .web ablak).
    function videoLayer(node, layer) {
      const position = renderPosition(node), id = youtubeID(node.link?.target), stop = event => event.stopPropagation();
      return h("div", {key: "video/" + node.id, class: "video-frame", "data-video": node.id,
        style: {left: position.x - node.width / 2 + "px", top: position.y - node.height / 2 + "px", width: node.width + "px", height: node.height + "px", zIndex: layer},
        onPointerdown: stop, onDblclick: stop, onWheel: stop}, [
        h("iframe", {key: id + (videoMuted.value ? "/m" : ""), src: youtubeEmbedURL(id, location.origin, node.link?.target, {mute: videoMuted.value}), title: "YouTube-videó",
          allow: "autoplay; encrypted-media; picture-in-picture; fullscreen", onLoad: event => videoLoaded(node.id, event.target),
          allowfullscreen: true, referrerpolicy: "strict-origin-when-cross-origin"}),
        videoMuted.value && !videoSound.value ? h("button", {type: "button", class: "button video-unmute", onClick: event => {
          stop(event); youtubeCommand(video.frame, "unMute"); videoSound.value = true;
        }}, "Hang bekapcsolása") : null,
      ]);
    }
    // A doboz elemei a világkonténerben: a doboz SVG-je és (ha fut) az élő csomagolója – húzáskor együtt kapnak eltolást.
    function nodeElements(id) {
      const escaped = CSS.escape(id);
      return [canvas.value?.querySelector?.('g[data-node="' + escaped + '"]')?.closest(".world-svg"),
        liveAwake.value.has(id) ? canvas.value?.querySelector?.('.web-live[data-live="' + escaped + '"]') : null,
        liveAwake.value.has(id) ? canvas.value?.querySelector?.('.web-live-bars[data-live-bars="' + escaped + '"]')
          : canvas.value?.querySelector?.('.web-live-bars-rest[data-live-rest="' + escaped + '"]'),
        // Az élő doboz kijelölési rétege (LiveFrame `marked`: keret, fényudvar) – nélküle a keret a régi helyén maradt.
        liveAwake.value.has(id) ? canvas.value?.querySelector?.('.web-live-select[data-live-select="' + escaped + '"]') : null,
        playingVideo.value === id ? canvas.value?.querySelector?.('.video-frame[data-video="' + escaped + '"]') : null,
        // A HTML-tartalmú doboz HTML-rétege és felső rétege (NodeHtml, NodeTop).
        ...(canvas.value?.querySelectorAll?.('[data-node-part="' + escaped + '"]') ?? [])].filter(Boolean);
    }
    // Más felhasználó dobozmozgatása: a mozgó doboz és a tartalma (a leszármazottai) a saját elemükön kapnak eltolást,
    // mint a saját csoportos húzásnál (batchShift, steadyTransform: újrarétegezés nélkül); a vonalak a drawnNode-dal
    // követik. Az eltolás akkor kerül le, amikor a mozdulat véget ér, vagy megjön a lap új változata (a doboz új helyén).
    const motionShift = new Map();
    watch(() => {
      const moving = motions.value, current = board.value;
      if (!moving.size || !current) return null;
      const shifts = new Map(), index = nodeMap.value;
      for (const node of current.nodes) {
        if (nodeUiOf(node.id).batch) continue;
        const motion = motionFor(node, index, moving);
        if (motion) shifts.set(node.id, shownDelta(motion));
      }
      return shifts;
    }, shifts => {
      for (const [id, elements] of [...motionShift]) if (!shifts?.has(id)) { elements.forEach(steadyRelease); motionShift.delete(id); }
      if (!shifts) return;
      for (const [id, delta] of shifts) {
        let elements = motionShift.get(id);
        if (!elements?.every(element => element.isConnected)) {
          elements?.forEach(steadyRelease);
          elements = nodeElements(id);
          if (!elements.length) { motionShift.delete(id); continue; }
          elements.forEach(steadyLift);
          motionShift.set(id, elements);
        }
        for (const element of elements) steadyTransform(element, "translate(" + delta.x + "px, " + delta.y + "px)");
      }
    }, {flush: "sync"});
    // Mérőfelület a próbaszkripteknek (Tests/Perf/web-live-probe.mjs): állapotok, pillanatkép az élő iframe-ből.
    if (webProbe) {
      window.__webProbe = {
        states: () => Object.fromEntries([...webFrames.frames].map(([id, entry]) => [id, {state: entry.state, path: entry.path, loads: entry.loads}])),
        active: () => liveActive.value,
        awake: () => [...liveAwake.value].sort(),
        hidden: () => [...liveHidden].sort(),
        budget: () => ({budget: webBudget, used: [...liveAwake.value].reduce((sum, id) => sum + pageCost(liveElements.get(id)), 0)}),
        anchors: id => liveAnchors.get(id) ?? null,
        localView: id => { const view = localViews.get(id); return view ? {path: view.path, scroll: view.scroll, anchors: view.anchors} : null; },
        scroll: id => liveScroll.get(id) ?? null,
        // Az oldal görgetése a hídon át (mint a saját görgetősáv húzása): a próbák így állítanak be görgetett állapotot.
        scrollTo: (id, y) => webFrames.send(id, "scroll", {to: [0, Math.max(0, Math.round(y))]}),
        selected: () => selected.value?.kind === "node" ? selected.value.id : null,
        picked: () => livePicked.value,
        // Más szerkesztők éppen húzott vonalai (a próbákhoz).
        peerWires: () => [...peerWires.value].map(([id, wire]) => ({id, edgeID: wire.edgeID, splitID: wire.splitID ?? null, from: wire.shownFrom, to: wire.shownTo, ending: !!wire.ending})),
        // Szövegdoboz görgetőjének mérései (a próbákhoz): elhelyezés, görgetés, közös egység.
        anchorAt: (id, anchor) => { const node = drawnNode(id), rect = node && anchorRect(node, anchor); return rect ? {rect: {...rect}, box: {x: node.position.x - node.width / 2, y: node.position.y - node.height / 2, w: node.width, h: node.height}} : null; },
        noteInfo: (id, y) => { const note = fileNote(id); return {metrics: noteMetrics.get(id) ?? null, scroll: boxScroll.get(id) ?? null, held: held.value,
          top: note?.scrollTop ?? null, shared: note ? sharedY(note, note.scrollTop) : null, reader: note && y != null ? readerY(note, y) : null}; },
        edgeUi: id => { const {edge, ...flags} = edgeUiOf(id); return {...flags, peerDragged: peerDraggedEdges.value.has(id)}; },
        cable: () => preview.value?.edge ? {target: {...preview.value.edge.target}, alt: alt.value, active: liveActive.value, picking: pickingNode} : null,
        edges: () => sceneEdges.value.map(edge => ({id: edge.id, source: edge.source, sourceAnchor: edge.sourceAnchor, target: {...edge.target}, d: wireGeometry(edge).d})),
        // Pillanatkép és előnézet a próbákhoz: a panel gombjainak megfelelői, és a dobozok képeinek címe.
        takeSnapshot: id => takeSnapshot(nodeMap.value.get(id)).then(() => nodeMap.value.get(id)?.webSnapshot ?? null),
        dropSnapshot: id => dropSnapshot(nodeMap.value.get(id)).then(() => nodeMap.value.get(id)?.webSnapshot ?? null),
        makePlain: id => makePlain(nodeMap.value.get(id)).then(() => ({view: nodeMap.value.get(id)?.webView, version: nodeMap.value.get(id)?.webPlain ?? null, problem: problem.value})),
        plain: id => ({info: plainInfo.get(id) ? {...plainInfo.get(id), anchors: Object.keys(plainInfo.get(id).anchors).length} : null, scroll: plainScroll.get(id) ?? null}),
        auto: () => ({pending: [...autoPending], tries: Object.fromEntries(autoShots), lost: [...snapshotLost]}),
        // Szerveres kép (ServerRaster.swift): az üzenetsáv szövege (tartalék oka) és a „Rendering…” állapot.
        notice: () => caution.value || notice.value,
        problem: () => problem.value,
        rendering: id => plainRendering.has(id),
        serverRaster: () => ({on: serverRasterOn, off: serverRasterOff}),
        // Takarítás a próbák után: a próbában létrehozott vonal törlése.
        removeEdge(id) { const edge = edgeMap.value.get(id); if (edge) removeEdge(edge); return !!edge; },
        async snapshot(id) {
          const began = performance.now();
          const captured = await webFrames.request(id, "capture", "captured");
          if (!captured || captured.error) return {error: captured?.error ?? "nincs válasz"};
          const serialized = performance.now();
          const drawing = await selfContained(captured);
          const embedded = performance.now();
          const image = await rasterize(drawing, 2, window.__webProbe.delay ?? 0);
          const result = {bridgeMs: captured.ms, elements: captured.elements, pruned: captured.pruned, markupKB: Math.round(captured.markup.length / 1024),
            svgKB: Math.round(drawing.svg.length / 1024), resources: drawing.resources, missing: drawing.missing, serializeMs: Math.round(serialized - began),
            embedMs: Math.round(embedded - serialized), rasterMs: Math.round(performance.now() - embedded),
            tainted: !!image.tainted, times: image.times, width: image.width, height: image.height, type: image.type, imageKB: image.blob ? Math.round(image.blob.size / 1024) : 0};
          // A próba megnézhesse a képet: a lap sarkába kerül (blob: cím, a szerkesztő CSP-je engedi).
          if (image.blob) {
            const shown = document.createElement("img");
            shown.className = "web-probe-shot";
            shown.src = URL.createObjectURL(image.blob);
            document.querySelector(".web-probe-shot")?.remove();
            document.body.appendChild(shown);
          }
          return result;
        },
      };
    }
    // Egy vonalréteg (a DomScene `layers[index]` listája) a mozgó vonalai nélkül, `WIRE_CHUNK` vonalas szeletekben. A vonalak
    // `moving` jelzőjét csak a szeletek és a mozgó réteg olvassák: a doboz lenyomása és elengedése nem rajzolja újra a teljes
    // jelenetet (p1000-en ~4,4 ms frissítésenként, 1200 gyermek) és a teljes vonalréteget (1436 vonal, ~2,9 ms), csak a
    // mozgó vonalat tartalmazó szeletet (2026-12-07).
    const WIRE_CHUNK = 64;
    // A lista szeletei 64-esével; a tartalmában változatlan szelet az előző tömb marad, így a szelet komponense (a
    // tulajdonsága azonos) nem rajzolódik újra. Új vonalnál csak az a szelet változik, amelyikbe a vonal került
    // (p1000: 23 → 1 szelet, a fogantyúrétegben 1434 → 64 vonal, 2026-12-07).
    const stableSlices = (list, before) => {
      const slices = [];
      for (let start = 0; start < list.length; start += WIRE_CHUNK) {
        const slice = list.slice(start, start + WIRE_CHUNK), old = before[slices.length];
        slices.push(sameList(slice, old) ? old : slice);
      }
      return slices;
    };
    // Egy szelet vonalai (`labels`: csak a feliratuk). A mozgó és a kijelölt vonal a saját rétegében rajzolódik.
    const WireChunk = {
      props: {list: Array, labels: Boolean},
      setup: props => () => {
        tally(props.labels ? "wireLabels" : "wireChunk");
        const masks = underMasks.value, out = [], kind = props.labels ? "label/" : "edge/";
        for (const edge of props.list) {
          if (props.labels && !edge.label?.trim()) continue;
          const motion = edgeMotionOf(edge.id);
          if (motion.moving || motion.raised) continue;
          const view = h(EdgeView, {key: kind + edge.id, edge, part: props.labels ? "label" : "line"});
          out.push(masks.has("edge/" + edge.id) ? h("g", {key: "masked/" + kind + edge.id, mask: "url(#" + underMaskID("edge/" + edge.id) + ")"}, [view]) : view);
        }
        return out;
      },
    };
    // Egy vonalréteg: előbb a vonalak, utánuk (külön menetben) a feliratuk – a réteg egyik vonala sem takarja ki egy másik
    // vonal feliratát.
    const WireLayer = {
      props: {index: Number, layerKey: String, flag: Boolean},
      setup: props => {
        let slices = [];
        return () => {
          tally("wireLayer");
          slices = stableSlices(wireLayers.value[props.index] ?? [], slices);
          return worldSvg(props.layerKey, "wire-layer", [...slices.map((list, i) => h(WireChunk, {key: i, list})),
            ...slices.map((list, i) => h(WireChunk, {key: "labels/" + i, list, labels: true}))], props.flag);
        };
      },
    };
    // A mozgó vonalak (húzott dobozhoz kötöttek, vagy a végüket húzzák) a mozdulat idejére külön rétegbe kerülnek, a
    // többi vonal fölé. Ebben a rétegben nincs vágás, maszk, transzform (a mozgó vonal rajza egyszerűsített), a két
    // sarkában egy-egy szinte láthatatlan pont rögzíti a festési egység határát: így a vonalak képkockánkénti
    // változása csak újrafestés, nem újrarétegezés (a Chrome a festési egység határának változására újrarétegez).
    // Két mozgó réteg van: a legalsó vonalrétegből (a dobozok alatt futó) mozgó vonalak a dobozok alatt (`low`), a többi
    // (konténer fölött futó) a dobozok fölött – így a húzott dobozhoz kötött vonal húzás közben sem fut át a dobozokon.
    const layerPins = () => {
      const [left, top, width, height] = layerBox.value.split(" ").map(Number);
      return h("path", {key: "pins", d: "M" + left + " " + top + "h1M" + (left + width - 1) + " " + (top + height - 1) + "h1", stroke: "#000", "stroke-opacity": .004, "stroke-width": 1, "pointer-events": "none"});
    };
    const MovingWires = {
      props: {low: Boolean},
      setup: props => () => {
        tally("movingWires");
        const moving = [];
        // A felső rétegbe emelt vonal mozgás közben is ott marad (RaisedWires): az első mozdulatnál nem költözik.
        wireLayers.value.forEach((layer, index) => { if (!index === props.low) for (const edge of layer) { const motion = edgeMotionOf(edge.id); if (motion.moving && !motion.raised) moving.push(edge); } });
        // Az alsó mozgó réteg mindig megvan (Chrome-ban is): a jelenet elejére, minden doboz elé kerülő réteg keletkezése a
        // húzás indulásakor ~6 ms-mal lassította az első mozduló képkockát (test/perf/doboz-1000: 68 → 74 ms; állandóan:
        // 64 ms, 2026-12-12). Üresen csak a két rögzítő pont van benne, nyugalomban nem fest.
        if (!moving.length && !movingLayerAlways && !(props.low && lowLayerAlways)) return null;
        return worldSvg(props.low ? "wires/moving-low" : "wires/moving", "wire-layer moving", [layerPins(), ...moving.map(edge => h(EdgeView, {key: "edge/" + edge.id, edge}))], !props.low);
      },
    };
    // Felső réteg: a saját kijelölt vonal (és a felirata), valamint a saját kijelölt dobozokhoz kötött vonalak, minden doboz
    // (a Kiemeltek is) és vonal fölött, a csomópontok és a fogantyúk alatt. A doboz lenyomásakor (kijelölés) kerülnek ide, és
    // húzás közben is itt maradnak (a mozgó vonal egyszerűsített rajzával): az első mozdulat nem helyezi át őket. A réteg
    // alapból állandó (raisedLayerAlways), a sarkaiban rögzítő pontokkal: a képkockánkénti változás csak újrafestés.
    const RaisedWires = {
      setup: () => () => {
        tally("raisedWires");
        const raised = [];
        for (const layer of wireLayers.value) for (const edge of layer) if (edgeMotionOf(edge.id).raised) raised.push(edge);
        if (!raised.length && !movingLayerAlways && !raisedLayerAlways) return null;
        return worldSvg("wires/raised", "wire-layer raised", [layerPins(), ...raised.map(edge => h(EdgeView, {key: "edge/" + edge.id, edge}))], true);
      },
    };
    // A vonal címkéjének mezője (editOverlay) HTML-elemként a világban, a címke helyén, minden réteg fölött. Az SVG-ben
    // (foreignObject nélkül) a böngésző nem rajzolta ki és nem fókuszálta: új vonal után a címke nem volt írható, a fókusz
    // a dobozon maradt, és a Ctrl+Z-t a gépelésvédő elnyelte – a vonal nem volt visszavonható (2026-12-07).
    const EdgeLabelEdit = {
      setup: () => () => {
        const id = editingObject.value, original = id == null ? null : edgeMap.value.get(id);
        if (!original) return null;
        const edge = displayedEdge(original), geometry = wireGeometry(edge), {paint} = cachedWireDrawing(edge, geometry);
        // A mező a felirat sorainak számával nő (Shift+Enter új sor).
        const rows = Math.max(1, String(inlineDraft.value ?? original.label ?? "").split("\n").length);
        const height = Math.max(28, rows * (paint.labelSize ?? 14) * 1.25 + 10);
        const field = editOverlay(original, geometry.labelPosition.x - 110, geometry.labelPosition.y - height + 2, 220, height,
          {color: paint.color, fontSize: (paint.labelSize ?? 14) + "px", fontWeight: paint.labelWeight ?? 400, textAlign: "center"});
        return field && h("div", {class: "node-html edge-html upper", "data-edge-part": original.id},
          [h("div", {class: "node-html-origin"}, [field])]);
      },
    };
    const DomScene = {
      setup: () => () => {
        tally("scene");
        const layers = wireLayers.value, children = [];
        const wires = index => {
          if (!layers[index].length) return;
          // Köztes rétegek (wireLayers): a konténer fölött futó vonalak (a konténer után, a tartalma alatt) és a kigörgetett
          // horgonyú vonalak a .web dobozuk alatt (sunkEdges). A réteg kulcsa a közvetlenül fölötte álló doboz.
          const key = !index ? "wires/data" : index >= orderedNodes.value.length ? "wires/top" : "wires/under/" + orderedNodes.value[index].id;
          children.push(h(WireLayer, {key: "layer/" + key, index, layerKey: key, flag: index > 0 && index >= top}));
        };
        // A Kiemelt dobozok és ami fölöttük áll (a Kiemelt doboz fölötti vonalak, mozgó és kijelölt vonalak, fogantyúk): `upper`.
        const firstElevated = orderedNodes.value.findIndex(node => elevatedNodes.value.has(node.id));
        const top = firstElevated >= 0 ? firstElevated : orderedNodes.value.length;
        // A csomópontok (pötty és címke) minden vonal és doboz fölött: a beléjük futó vonalak végét a pötty takarja, a
        // címkét semmi.
        const junctions = [];
        orderedNodes.value.forEach((node, index) => {
          wires(index);
          if (!index) children.push(h(MovingWires, {key: "wires/moving-low", low: true}));
          // A csomópont a felső réteg jelzőjét is kapja: a vonalak felső rétege `z-index: 2` (app.css `.world > .upper`),
          // jelző nélkül a DOM-sorrend hiába, a vonal fölé kerülne (Safariban így látszott).
          if (isJunction(node)) junctions.push(h(NodeBox, {key: "node/" + node.id, node, upper: true}));
          else children.push(h(NodeBox, {key: "node/" + node.id, node, upper: index >= top}));
        });
        if (layers.length > 1 || !orderedNodes.value.length) wires(layers.length - 1);
        if (!orderedNodes.value.length) children.push(h(MovingWires, {key: "wires/moving-low", low: true}));
        children.push(h(MovingWires, {key: "wires/moving"}));
        children.push(h(RaisedWires, {key: "wires/raised"}));
        children.push(...junctions);
        // A fogantyúk egy csoportban: a réteg SVG-je maga nem fog egeret (app.css .world-svg), a közvetlen csoportjai igen.
        children.push(worldSvg("handles", "handle-layer", [h("g", [h(HandleLayer, {key: "handles"})])], true));
        children.push(h(EdgeLabelEdit, {key: "edge-label-edit"}));
        return withLiveFrames(children);
      },
    };
    const DomViewLayer = {
      setup: () => () => {
        tally("view");
        const cable = preview.value?.edge;
        const shown = cable ? wireDrawing({...cable, color: "#4168e9"}, wireGeometry(cable)) : null;
        // Más szerkesztők éppen húzott vonalai a színükkel (csak ha a végük dobozai itt is megvannak).
        const known = id => !id || nodeMap.value.has(id);
        const peers = [...peerWires.value].filter(([, wire]) => !wire.edgeID && !wire.splitID && known(wire.shownFrom.node) && known(wire.shownTo.node))
          .map(([id, wire]) => {
            const edge = cablePreview(wire.shownFrom, wire.shownTo.point ?? {x: 0, y: 0});
            setEndpoint(edge, "target", wire.shownTo);
            return [id, wireDrawing({...edge, color: "#4168e9"}, wireGeometry(edge))];
          });
        const cableDrawing = (key, drawn) => h("g", {key, "pointer-events": "none", fill: "none"}, [
          h("path", {...drawn.stroke, stroke: "#ffffff", "stroke-opacity": .85, "stroke-dasharray": undefined,
            "stroke-width": (Number(drawn.stroke["stroke-width"]) || 2) + 3, "vector-effect": "non-scaling-stroke"}),
          h("path", drawn.stroke),
          renderArrow(drawn.ends.source, drawn.paint.color), renderArrow(drawn.ends.target, drawn.paint.color)]);
        return [
          worldSvg("origin", "mark-layer", [h("path", {"data-editor-only": "", "pointer-events": "none", stroke: "#aab9cf", "stroke-width": 1,
            fill: "none", d: "M -8 0 H 8 M 0 -8 V 8"})]),
          h(DomScene, {key: "scene"}),
          // Ideiglenes rajz a jelenet fölött: csomópont- és vonalelőnézet, előadás kerete, ping (data-scene), egérréteg.
          worldSvg("overlay", "overlay-layer", [
            pickHighlight(),
            preview.value?.junction ? h("circle", {"data-editor-only": "", cx: preview.value.junction.x, cy: preview.value.junction.y,
              r: 9 / zoomScale.value, stroke: "#078469", fill: "#b9f3e1", "stroke-width": 2 / zoomScale.value, "pointer-events": "none"}) : null,
            ...peers.map(([id, drawn]) => cableDrawing("peer-wire/" + id, drawn)),
            shown ? cableDrawing("cable", shown) : null,
            !overlayCanvas && gesture.value?.type === "rectangle" ? h("rect", {class: "marquee", ...rectangle(gesture.value.initial,gesture.value.point),
              "stroke-dasharray": rectangleTouches(gesture.value) ? "6 4" : undefined,
              fill: "#4168e922", stroke: "#4168e9", "vector-effect": "non-scaling-stroke", "pointer-events": "none"}) : null,
            presentationFrame(),
            h("g", {"data-scene": "", "pointer-events": "none"}),
            mouse ? h("g", {class: "peer-cursors", "data-mouse-layer": ""}) : null,
          ], true),
        ];
      },
    };
    // A vászon rétege: a gyökér (események, osztályok), a közös <defs> és a jelenet – rajzolónként.
    // A vászon rétegei (munkaterület, vászonterület, rajzoló) nem görgethetők (overflow: hidden), de a böngésző mégis
    // elgörgetheti őket, amikor egy bennük álló elemet a képbe hoz: Safariban a táblázatszerkesztő megnyitása (a
    // foreignObject-beli fókusz) a vászonterületet, a doboz szövegének gépelése (a kurzor felfedése, ha a sora a képen kívül
    // ér) a rajzolót (`.dom-canvas`) görgette el – a nézet elugrott, és a dobozok a rácshoz képest újratöltésig elcsúsztak.
    // A görgetés eseménye a festés előtt jön, így a visszaállítás nem látszik.
    const keepUnscrolled = event => { const area = event.currentTarget; if (area.scrollLeft || area.scrollTop) { area.scrollLeft = 0; area.scrollTop = 0; } };
    function canvasLayer(props, defs) {
      return h("div", {class: "canvas-layer dom-layer"}, [h("div", {...props, class: [props.class, "dom-canvas"], onScroll: keepUnscrolled}, [
        h("svg", {class: "canvas-defs", "aria-hidden": "true", "data-editor-only": ""}, [defs, h(UnderMasks, {key: "under-masks"})]),
        h("div", {class: "world-shift", ref: shiftElement}, [h("div", {class: "world", ref: worldElement}, [h(DomViewLayer)])]),
      ])]);
    }

    // Húzás közbeni kurzor. A vászon gyökerén váltott attribútum (régi megoldás) Safariban a teljes vászon stílusát
    // újraszámoltatja (30–60 ms megakadás a húzás elején és végén), ezért a kurzort egy átlátszó pajzs adja a vászon fölött
    // (és maga a mutatót elfogó elem, ahol a böngésző annak a kurzorát használja). Egyszerű kattintásnál nincs pajzs,
    // így a kattintás és a dupla kattintás a dobozhoz jut.
    // A mutatót elfogó elem: ahol a böngésző elfogás közben ennek a kurzorát mutatja, ott ezen állítjuk be a húzás kurzorát.
    let capturing = null;
    function capturePointer(element, pointer) {
      // Koppintásnál a visszatartott érintés a felengedéskor fut le; ott az ujj már nem fogható meg (nem hiba).
      try { element.setPointerCapture(pointer); } catch {}
      capturing = element;
    }
    const DragShield = {
      setup: () => () => {
        const cursor = dragCursor();
        return h("div", {class: "drag-shield", "aria-hidden": "true", "data-editor-only": "",
          // Nyugalomban láthatatlan (nem fest; a teljes képernyős átlátszó réteg mobil GPU-n minden képkockában munka), de a
          // helyén marad: a megjelenítése / eltávolítása minden húzás elején újrarétegezést okozna.
          style: {cursor: cursor ?? "auto", pointerEvents: cursor ? "auto" : "none", visibility: cursor ? "visible" : "hidden"}});
      },
    };
    function dragCursor() {
      if (perfOptions.debugNoCursor) return undefined;
      const active = gesture.value;
      if (active?.type === "resize") return active.sx === active.sy ? "nwse-resize" : "nesw-resize";
      if (active?.type === "rectangle") return "crosshair";
      if (active?.type === "move") return active.locked || (perfOptions.shield && !active.moved) ? undefined : "move";
      if (active?.moved && !active.locked && !active.waiting) {
        return ["move", "batch", "clone", "text", "split"].includes(active.type) ? "move" : "grabbing";
      }
      return panning.value ? "grabbing" : undefined;
    }

    function renderCanvas() {
      tally("root");
      const {grid, glass} = graphics.value;
      const lined = grid === "drafting" || grid === "lines";
      // A háttér a munkalap színe (a rács alatt); a vászonréteg átlátszó.
      return h("div", {class: "canvas-area", onScroll: keepUnscrolled, style: {background: paint(board.value.background, 0)}}, [
        // Látványcsomag: álló fényfoltok a vászon alatt (app.css .canvas-aurora); háttéranimáció egyik témában sincs (2026-12-07).
        liquid() ? h("div", {class: "canvas-aurora", "aria-hidden": "true", "data-editor-only": "",
          style: {"--fx-a": paint(4, 4), "--fx-b": paint(5, 5), "--fx-c": paint(7, 7)}}, [h("i"), h("i"), h("i")]) : null,
        perfOptions.grid === "css" ? h("div", {class: "canvas-grid-css", ref: gridElement, "aria-hidden": "true", "data-editor-only": ""}) : null,
        perfOptions.grid === "draw" ? h("canvas", {class: "canvas-grid-css canvas-grid-draw", ref: gridElement, "aria-hidden": "true", "data-editor-only": ""}) : null,
        // A mozdulat közbeni CSS-transzform a vásznat körülvevő rétegen van ("wrapper", alap), nem magán az SVG-n: a
        // transzformált SVG-gyökérben Safari minden HTML-változásra (táblázat, szövegfájl) a teljes réteget újrafestette.
        canvasLayer({ref: canvas, class: ["canvas", "editor-canvas", {"ctrl-held": ctrl.value, "alt-held": alt.value}],
          "data-drag-cursor": perfOptions.shield ? undefined : dragCursor(), "aria-label": "Ötletvászon",
          onContextmenu: event => context(event),
          onClick: event => {
            // D3 suppresses the click after a pan.
            // Az élő doboz kerete (liveEdges) és görgetősávja a dobozé, nem üres vászon.
            if (canDeselectOnClick && !event.target.closest("[data-node], [data-node-part], [data-edge], .web-live, .web-live-bars")) clearSelection();
            canDeselectOnClick = false;
          },
          onDblclick: event => {
            // Az élő ablak a dupla kattintás második felengedésére interaktív lesz és a doboz fölé kerül: az utána érkező
            // dblclick már az ablakon (vagy a görgetősávján) van – ez nem üres vászon, nem készül új doboz.
            if (readOnly || event.button !== 0 || event.altKey || event.ctrlKey || event.metaKey || event.shiftKey ||
                gesture.value || reconnect.value || event.target.closest("[data-node], [data-node-part], [data-edge], .web-live, .web-live-bars")) return;
            addNode(world(event));
          },
          onDragover: event => {
            const types = event.dataTransfer.types;
            // Olvasóként is el kell fogadni a ráhúzást (különben a böngésző magát a fájlt nyitná meg): az ejtéskor üzenet jön.
            if (readOnly) { if (types.includes("Files")) event.preventDefault(); return; }
            if (types.includes("Files") || types.includes("text/uri-list") || types.includes("text/plain")) event.preventDefault();
          },
          onDrop: event => {
            event.preventDefault();
            if (readOnly) { if (event.dataTransfer.files.length) refuseUpload(); return; }
            // A ráejtett mappákat szinkron kell kiolvasni (folder-upload.js); a mellettük ejtett fájlok a megszokott módon.
            const {folders, files} = droppedItems(event.dataTransfer), point = world(event);
            if (folders.length || files.length) {
              transfer(async () => {
                if (folders.length) await importFolders(folders, point);
                if (files.length) await importFiles(files, point);
              });
              return;
            }
            const dropped = (event.dataTransfer.getData("text/uri-list") || event.dataTransfer.getData("text/plain"))
              .split(/\r?\n/).find(line => line && !line.startsWith("#")) ?? "";
            const href = externalURL(dropped);
            if (href && online.value) addLinkBox(href, point);
          },
          onTouchstartCapture: startTouchView,
          onTouchmoveCapture: moveTouchView,
          onTouchendCapture: endTouchView,
          onTouchcancelCapture: endTouchView,
          onPointerdownCapture: pressCanvas,
          onPointermoveCapture: touchMoveCapture,
          onPointerupCapture: touchUpCapture,
          onPointerenter: rememberCanvasPointer,
          onPointermove: event => { rememberCanvasPointer(event); queuePointer(event); },
          onPointerleave: () => { canvasPointer.value = null; },
          onPointerup: event => finishPointer(event),
          onPointercancel: event => { dropTouch(); finishPointer(event, true); },
        }, h("defs", [
            ...glowDefinitions.value.map(spec => glowVNode(h, spec)),
            ...textureDefinitions(),
            ...(liquid() ? liquidDefinitions(mode.value === "dark") : glass ? [
              h("linearGradient", {id: "glass-rim", x2: "25%", y2: "100%"}, [
                h("stop", {offset: "0%", "stop-color": "#f4eeff", "stop-opacity": .93}),
                h("stop", {offset: "40%", "stop-color": "#b39bd8", "stop-opacity": .72}),
                h("stop", {offset: "76%", "stop-color": "#6e5a98", "stop-opacity": .62}),
                h("stop", {offset: "100%", "stop-color": "#ab91df", "stop-opacity": .78}),
              ]),
              h("linearGradient", {id: "glass-sheen", x2: "0%", y2: "100%"}, [
                h("stop", {offset: "0%", "stop-color": "#fff", "stop-opacity": .30}),
                h("stop", {offset: "34%", "stop-color": "#fff", "stop-opacity": .08}),
                h("stop", {offset: "58%", "stop-color": "#fff", "stop-opacity": 0}),
                h("stop", {offset: "100%", "stop-color": "#a58ade", "stop-opacity": .17}),
              ]),
            ] : []),
          ])),
        // A pajzs mindig a DOM-ban van (beszúrása és eltávolítása is megakadást okozna a nagy vászonréteg fölött);
        // nyugalomban nem kap egéreseményt, húzáskor csak a saját stílusa változik.
        perfOptions.shield ? h(DragShield) : null,
        // A létrehozó neve nem jelenik meg a vásznon (a megtekintő cím sorában látszik); itt csak a jelenlévők.
        ...(presentationOverlay() ?? []),
        presentationBar(),
        handoverBar(),
        inviteBar(),
        peerMenuView(),
        h("div", {class: "canvas-people"}, [
          // A jelenlévők és a csevegés gombja egy csoportban (a keretes témáknál egy keretben); a csevegés gombját a
          // chat.js teszi a `chat-slot` helyre.
          h("div", {class: "participants", "aria-label": "Jelenlévők"}, [
            // A kapcsolat megszakadása csak a központi üzenetsávban látszik (egy esemény, egy üzenet).
            ...(!online.value && problem.value ? [] : [...peers.value.filter(p => !p.mine).map((p, index) =>
              // A jelenlévők gombok (a saját gomb nem látszik). A név és az avatar a felhasználó színével látszik; aki nem
              // nézi a lapot, annak a gombja szürke. Az egér fölötte: felugró ablak a helyével és a szürkeség okával (peer-popup.js).
              h("button", {key: (p.id ?? index) + ":" + (pingFlashes.value.get(p.id) ?? 0), type: "button",
                class: ["button tool-button participant", pingFlashes.value.has(p.id) && "pinging"], "aria-label": (p.guest ? guestName(p.guest) : p.display ? p.display + " (" + p.name + ")" : p.name) + (p.away ? " · nem aktív" : ""),
                "data-peer-info": peerInfo(p),
                style: p.color ? {"--peer-color": p.color} : undefined,
                "data-away": p.away ? "" : undefined, onPointerdown: event => event.stopPropagation(),
                // Kattintás: a csevegés megnyílik (másik résztvevőnél a nevét megemlítve).
                onClick: () => chat?.open(p.mine || p.guest ? undefined : p.name)},
                [peerAvatar(p), h("span", {class: "participant-name"}, peerLabel(p))])),
              // A projekt többi jelenlévője (nincs ezen a lapon): mindig szürke; kattintásra a csevegés nyílik a nevével.
              ...(online.value ? elsewherePeople.value : []).map(p => h("button", {key: "elsewhere:" + p.name, type: "button",
                class: "button tool-button participant elsewhere", "aria-label": p.name + " · nincs ezen a lapon",
                "data-peer-info": JSON.stringify({places: p.places, away: "Szürke: nincs ezen a lapon" + (p.places.some(place => place.startsWith("Oldaltérkép")) ? " – az oldaltérképen van." : ".") +
                  (p.away ? " A fókusz sincs nála (másik ablak vagy böngészőfül van előtérben)." : "")}),
                // Kattintás: menü – meghívás erre a lapra, vagy üzenet a csevegésben.
                style: {"--peer-color": p.color}, "data-away": "", "aria-haspopup": "menu", onPointerdown: event => event.stopPropagation(),
                onClick: event => openPeerMenu(p, event.currentTarget)},
                [peerAvatar({...p, avatar: p.avatar || 1}), h("span", {class: "participant-name"}, p.display || p.name)]))]),
            chat ? h("span", {key: "chat-slot", class: "chat-slot"}) : null,
          ]),
        ]),
        h("div", {class: "canvas-controls"}, [
          renderViewGroup(lined),
          renderFitGroup(),
          // Előadni csak bejelentkezve lehet (a vendég követi az előadást).
          !user ? null : button("", () => { if (presenting.value) stopPresentation(); else presentChooser.value = !presentChooser.value; }, {
            class: "button present-tool", symbol: "present", disabled: !online.value || (!!presentation.value && !presenting.value && pageRole !== "admin"),
            title: presenting.value ? "Előadás befejezése" : "Előadás indítása (a többiek a te nézetedet követik)",
            "aria-label": "Előadás", "aria-pressed": presenting.value}),
          // Előadó, ha van élő weboldal a lapon: a követők oldalai újratöltődnek, és az előadó helyére állnak.
          presenting.value && liveNodes.value.length ? button("", resyncWeb, {class: "button present-tool", symbol: "restore", disabled: !online.value,
            title: "Weboldalak újraszinkronizálása (a követők újratöltik az oldalt, és a te helyedre állnak)", "aria-label": "Weboldalak újraszinkronizálása"}) : null,
        ]),
        h(ZoomLabel),
        board.value && !board.value.nodes.length ? h("p", {class: "canvas-empty"}, readOnly ? "A lap üres." : "Új dobozhoz kattints duplán az üres vászonra.") : null,
      ]);
    }

    function fitPeople() {
      const row = mount.querySelector(".canvas-people > .participants");
      if (!row) return;
      delete row.dataset.compact;
      if (row.scrollWidth > row.clientWidth + 1) row.dataset.compact = "";
    }

    // Egy jelenlévő felugró adatai (peer-popup.js): ezen a lapon van (szerkeszti vagy nézi), mit fog, és miért szürke.
    const sheetLabel = path.split("/").slice(1).map(part => { try { return decodeURIComponent(part); } catch { return part; } }).join("/");
    function peerInfo(p) {
      const places = ["Lap: " + (board.value?.title || sheetLabel || "ez a lap") + (p.editing ? " – szerkeszti" : " – nézi")];
      const held = p.node && nodeMap.value.get(p.node);
      if (held) places.push("Kijelölve: " + (nodeName(held) || typeLabel(held.type)));
      if (p.idle) places.push("Tétlen: a kijelölt doboza átvehető.");
      return JSON.stringify({places, user: p.display ? p.name : undefined,
        away: p.away ? "Szürke: nincs a fókusz ezen a lapon – másik ablak vagy böngészőfül van előtérben." : null});
    }

    function ping(target) {
      menu.value = null;
      const mine = peers.value.find(p => p.mine);
      const color = mine?.color || undefined;
      playPingSound();
      flashParticipant(mine?.id);
      if (target.point) flashPoint(canvas.value?.querySelector("[data-scene]"), target.point, 24, 24, "node-ping", color);
      else flashNode(canvas.value, target.node, color);
      live.ping(target).catch(error => { problem.value = error.message; });
    }

    // .web link ZIP-feltöltéssel jön létre (canvas-files.js importFile).
    const linkKinds = [["sheet", "Másik munkalap", "file"], ["url", "Külső cím", "link"]];

    // Link hozzáadása (docs/node-types.md, link képesség): a fajtát rögtön meg kell adni.
    // Link hozzáadása a közös tallózó ablakkal: munkalap, .web oldal vagy külső webcím.
    async function addLink(node) {
      const choice = await openFileBrowser(path, csrf, {link: true});
      if (!choice || !await selectNode(node.id)) return;
      const current = nodeMap.value.get(node.id);
      if (!current || held.value !== node.id || !online.value) return;
      if (choice.kind === "url") {
        const target = externalURL(choice.target);
        if (!target) { problem.value = "Érvénytelen webcím."; return; }
        updateItem(current, "link", {kind: "url", target});
      } else if (choice.kind === "sheet") {
        if (worksheetLink(choice.target, folder)?.kind !== "worksheet") { problem.value = "Érvénytelen hivatkozás."; return; }
        updateItem(current, "link", {kind: "sheet", target: choice.target});
      } else {
        // Beemelt weboldal rögtön élő (nem kell külön elindítani).
        current.webView = "live";
        updateItem(current, "link", {kind: "web", target: choice.target});
      }
    }

    async function removeLink(node) {
      if (!confirm("Törlöd a linket?\n" + linkCaption(node.link))) return;
      if (!await selectNode(node.id)) return;
      const current = nodeMap.value.get(node.id);
      if (current) updateItem(current, "link", undefined);
    }

    // Doboz címkéi: `#` nélkül, kisbetűvel tárolódnak (Model.swift Idea.tags); a vásznon nem látszanak. Saját párbeszédablak
    // (tag-dialog.js): a címkék chipként, javaslatként a lap többi dobozának címkéi.
    async function editTags(node) {
      const known = [...new Set((board.value?.nodes ?? []).flatMap(item => item.tags ?? []))].sort((a, b) => a.localeCompare(b, "hu"));
      const tags = await askTags({tags: node.tags ?? [], known});
      if (tags == null) return;
      const current = nodeMap.value.get(node.id);
      if (current) updateItem(current, "tags", tags.length ? tags : undefined);
    }

    // A doboz hivatkozása a Logba: @/lap/allap#doboz (a projekt neve nélkül; a nevek százalékkódolva).
    function logReference(id) {
      const encode = part => encodeURIComponent(decodeURIComponent(part)).replace(/[!'()*]/g, c => "%" + c.charCodeAt(0).toString(16).toUpperCase());
      return "@/" + path.split("/").slice(1).map(encode).join("/") + "#" + id;
    }

    function chooseLink(node) {
      menu.value = null;
      transfer(() => addLink(node));
    }

    function renderMenu() {
      const open = menu.value;
      if (!open) return null;
      const node = nodeMap.value.get(open.id);
      const edge = board.value?.edges.find(item => item.id === open.id);
      const type = open.kind;
      const entries = type === "node" && node ? [
        node.file ? button("Link másolása", () => { menu.value = null; transfer(() => writeText(objectURL(path,node.id))); }, {symbol: "link"}) : null,
        button("Ping", () => ping({node: node.id}), {symbol: "center", disabled: !online.value}),
        // Link csak hozzáadható innen; eltávolítása a tulajdonságpanel ✕ gombjával (.web dobozon a doboz törlésével).
        hasTrait(node, "link") && !node.link ? button("Link hozzáadása", () => {
          chooseLink(node);
        }, {symbol: "link", disabled: !!occupied(node.id)}) : null,
        isGrid(node) ? button("Cellák szerkesztése", () => { menu.value = null; startTableEdit(node); }, {symbol: "table-grid", disabled: !!occupied(node.id)}) : null,
        isGrid(node) ? button("Grafikon létrehozása", () => { menu.value = null; addChartBox(node); }, {symbol: "chart", disabled: !online.value}) : null,
        isBox(node) ? button("Név szerkesztése", () => { menu.value = null; startNameEdit(node); }, {symbol: "title-outside", disabled: !!occupied(node.id)}) : null,
        isStructureFileNode(node) ? button("Doboz-konténer létrehozása", () => { menu.value = null; transfer(() => addStructureBox(node)); }, {symbol: "structure", disabled: !online.value}) : null,
        isStructureFileNode(node) && isSchemaFile(node) ? button("Séma-konténer létrehozása", () => { menu.value = null; transfer(() => addStructureBox(node, "schema")); }, {symbol: "structure", disabled: !online.value}) : null,
        button("Szerkesztés", () => openProperties("node", node.id), {symbol: "edit", disabled: !!occupied(node.id)}),
        // Egyetlen törlés: fájl- és linkes doboznál a közös kérdőablak jön fel (deleteObjects).
        button("Törlés", () => { menu.value = null; deleteNode(node); }, {class: "button danger", symbol: "trash", disabled: !!occupied(node.id)}),
      ] : type === "edge" && edge ? [
        button("Szerkesztés", () => openProperties("edge", edge.id), {symbol: "edit"}),
        isRoutedType(edge.type) ? button("Újravezetés", () => rerouteWires([edge.id]), {symbol: "route", disabled: readOnly}) : null,
        ...endpointActions(edge),
        button("Kapcsolat törlése", () => removeEdge(edge), {class: "button danger", symbol: "trash"}),
      ] : type === "arrange" ? layoutChoices.map(([layout, label]) =>
        button(label, () => arrangeLayout(layout), {symbol: "layout-" + layout, disabled: readOnly})
      ) : [
        // A vászon menüje: csak ikonok, a felirat súgóként (title) és akadálymentes névként marad.
        iconButton("Ping", () => ping({point: clampPoint(open.position)}), {symbol: "center", disabled: !online.value}),
        iconButton("Objektum létrehozása", () => {
          menu.value = null;
          addNode(open.position);
        }, {disabled: !board.value, symbol: "plus"}),
        iconButton("Táblázat létrehozása", () => { menu.value = null; transfer(() => newTable(open.position)); }, {disabled: !board.value || !online.value, symbol: "table-grid"}),
        iconButton("Új munkalap", () => addSubworksheet("sheet"), {symbol: "file", disabled: !online.value}),
        iconButton("Új mappa", () => addSubworksheet("folder"), {symbol: "folder", disabled: !online.value}),
        iconButton("A mappa fájljai a vászonra", placeFolderFiles, {symbol: "paste", disabled: !online.value || readOnly}),
        iconButton("Középre állítás", () => { menu.value = null; centerOrigin(); }, {symbol: "fit-content"}),
        iconButton("Dobozok rendezése (az egész lap)", () => { menu.value = {...open, kind: "arrange"}; },
          {symbol: "layout-down", disabled: readOnly || !online.value || !board.value?.nodes.length}),
        hasCircuitLines() ? iconButton("Circuit vonalak újravezetése", () => rerouteWires(), {symbol: "route", disabled: readOnly}) : null,
      ];
      const iconMenu = type !== "node" && type !== "edge" && type !== "arrange";
      // A menü mindig a böngészőablakon belül marad (jobbra/lent kilógás helyett eltolódik).
      const fit = ({el}) => {
        if (!el?.getBoundingClientRect || typeof innerWidth !== "number") return;
        const box = el.getBoundingClientRect(), margin = 8;
        el.style.left = Math.max(margin, Math.min(open.x, innerWidth - box.width - margin)) + "px";
        el.style.top = Math.max(margin, Math.min(open.y, innerHeight - box.height - margin)) + "px";
      };
      // Objektumon a menü a gyors eszközök keretében áll (a keret pozicionál), egyébként önállóan.
      // A leíró `noMenu` típusain (pl. doboz) a hagyományos menü ki van kapcsolva: csak a gombok jelennek meg.
      if (open.tools) return renderQuickTools(open, menuDisabled(type, open.id)
        ? null : h("div", {class: "context-menu panel", "data-effects": graphics.value.effects, "aria-label": "Műveletek"}, entries));
      return h("div", {class: ["context-menu panel", {"icon-menu": iconMenu}], "data-effects": graphics.value.effects, "aria-label": "Műveletek",
        role: iconMenu ? "toolbar" : undefined, style: {left: open.x + "px", top: open.y + "px"}, onVnodeMounted: fit, onVnodeUpdated: fit}, entries);
    }

    // A tulajdonságpanel csoportjaiból csak a gombok (és a színválasztók), a panel sorai szerint: a szövegmezők,
    // számmezők, listák és feliratok kimaradnak (azok a panelen érhetők el). Eredmény: a sorok listája (egy sor = a
    // panel egy gombsora); ami nem gombsorban áll (pl. az igazítás gombjai), a csoportja végére kerül.
    // Mezőgomb (a gyors eszközökben, a tulajdonságpanel helyett): ikon vagy érték a gombon, kattintásra lebegő réteg nyílik
    // a mezővel (számmező, lista, szövegmező, jelölőnégyzetek). A szerkesztés lezárása ugyanúgy történik, mint a panelen
    // volt: a mező elhagyásakor, választásnál azonnal (finishField). Kívülre kattintásra és Esc-re bezárul.
    const FieldButton = {
      props: {label: String, symbol: String, value: [String, Number], disabled: Boolean},
      setup(props, {slots}) {
        const open = ref(false), root = ref(null);
        const outside = event => { if (!root.value?.contains(event.target)) open.value = false; };
        watch(open, now => { if (now) addEventListener("pointerdown", outside, true); else removeEventListener("pointerdown", outside, true); });
        onUnmounted(() => removeEventListener("pointerdown", outside, true));
        return () => h("div", {class: "field-button", ref: root}, [
          h("button", {type: "button", class: "button option-icon", ...controlName(props.label), disabled: props.disabled,
            "aria-haspopup": "dialog", "aria-expanded": open.value, onClick: () => { open.value = !open.value; }},
            [props.symbol ? icon(props.symbol) : null, props.value != null ? h("span", {class: "field-value"}, String(props.value)) : null]),
          open.value ? h("div", {class: "color-tools floating field-popup stack", role: "dialog", "aria-label": props.label,
            onVnodeMounted: ({el}) => { placePopup(el, el.parentNode?.querySelector?.("button"), quickDirection(el)); el.querySelector("input, select, textarea")?.focus(); },
            onFocusin: event => { editingField = event.target.matches("textarea,input,select"); },
            onFocusout: () => { editingObject.value = null; finishField(); },
            onChange: event => { if (event.target.matches("select,input[type=checkbox],input[type=radio]")) finishField(); },
            onInputCapture: () => { editingField = true; },
            onKeydown: event => {
              if (event.key === "Escape") { event.stopPropagation(); open.value = false; }
              else if (event.key === "Enter" && !event.isComposing && event.target.matches("input")) { event.preventDefault(); event.target.blur(); }
            }}, [h("span", {class: "field-popup-title"}, props.label), slots.default?.()]) : null,
        ]);
      },
    };
    const fieldButton = (label, options, content) => h(FieldButton, {label, ...options}, {default: () => content});

    function toolRows(panels) {
      const skipped = new Set(["input", "textarea", "select", "legend", "p", "small", "label"]);
      const named = (vnode, name) => [vnode.props?.class].flat().some(value => typeof value === "string" && value.split(" ").includes(name));
      return panels.flatMap(panel => {
        const rows = [];
        const collect = (vnode, row) => {
          if (Array.isArray(vnode)) { for (const child of vnode) collect(child, row); return; }
          if (!vnode || typeof vnode !== "object") return;
          if (vnode.type === ColorPicker || vnode.type === FieldButton || vnode.type === "button") { row.push(vnode); return; }
          if (typeof vnode.type !== "string" || skipped.has(vnode.type)) return;
          const own = named(vnode, "property-options") || named(vnode, "link-row") ? [] : row;
          if (own !== row) rows.push(own);
          collect(vnode.children, own);
        };
        const loose = [];
        collect(panel, loose);
        return [...rows, loose].filter(row => row.length);
      });
    }
    // A gyors eszközök sorai a leíró (quick-tools.json) szerint: {main, opposite}. A típus elrendezése (`layouts`,
    // ennek híján a "*" bejegyzés): `rows` – a megadott gombok soronként (ha nincs megadva, a panel csoportjai, soronként
    // egy csoport, a máshol név szerint elhelyezett gombok nélkül); `before` / `after` – ezek előtt, illetve után álló
    // további sorok; `opposite` – a kattintás túloldalán megjelenő sorok. Az
    // elrendezés lehet egyszerű sorlista is (= `rows`). A leíró csoportjaiba tartozó gombok egy lenyíló gombbá állnak
    // össze. `actions`: a panelen nem szereplő műveletek gombjai (Törlés, Ping …). Egy sor eleme: gomb vagy
    // {group, buttons}; ami az objektumon éppen nem érvényes, kimarad.
    function quickRows(panels, type, actions) {
      const groups = quickLayout.groups ?? {};
      const entry = quickLayout.layouts?.[type] ?? quickLayout.layouts?.["*"] ?? {};
      const spec = Array.isArray(entry) ? {rows: entry} : entry;
      const rows = toolRows(panels), id = vnode => vnode.props?.["data-tool"];
      const tools = new Map([...rows.flat(), ...actions].filter(id).map(vnode => [id(vnode), vnode]));
      const members = name => (groups[name].items ?? []).map(item => tools.get(item)).filter(Boolean);
      const resolve = list => (list ?? []).map(row => row.flatMap(name => {
        if (!groups[name]) return tools.get(name) ?? [];
        const buttons = members(name);
        return buttons.length > 1 ? [{group: name, buttons}] : buttons;
      })).filter(row => row.length);
      const automatic = () => {
        const owner = new Map(Object.entries(groups).flatMap(([name, group]) => (group.items ?? []).map(item => [item, name])));
        const placed = new Set();
        // Amit a leíró név szerint máshová tett (before / after / opposite), az a panel soraiból kimarad.
        const elsewhere = new Set([spec.before, spec.after, spec.opposite].flatMap(list => (list ?? []).flat()));
        // Panelcsoportonként egy sor (a csoport gombsorai egymás mellé kerülnek).
        return panels.map(panel => toolRows([panel]).flat().flatMap(vnode => {
          if (elsewhere.has(id(vnode))) return [];
          const name = owner.get(id(vnode));
          if (!name || members(name).length < 2) return vnode;
          if (placed.has(name)) return [];
          placed.add(name);
          return {group: name, buttons: members(name)};
        })).filter(row => row.length);
      };
      const main = [...resolve(spec.before), ...(Array.isArray(spec.rows) ? resolve(spec.rows) : automatic()), ...resolve(spec.after)];
      // `more`: a leíróban meg nem nevezett gombok (amit a panel még kínál) a „Továbbiak” lenyíló csoportba kerülnek, az
      // utolsó előtti sor végére – így egy gomb sem tűnik el (docs/gyors-eszkozok-plan.md, 2026-12-07).
      if (spec.more && Array.isArray(spec.rows)) {
        const named = new Set([spec.rows, spec.before, spec.after, spec.opposite].flatMap(list => (list ?? []).flat())
          .flatMap(name => groups[name] ? [name, ...(groups[name].items ?? [])] : [name]));
        const owner = new Map(Object.entries(groups).flatMap(([name, group]) => (group.items ?? []).map(item => [item, name])));
        const left = [], placed = new Set();
        for (const [name, vnode] of tools) {
          if (named.has(name) || named.has(owner.get(name))) continue;
          const group = owner.get(name);
          if (group && members(group).length > 1) { if (!placed.has(group)) { placed.add(group); left.push({group, buttons: members(group)}); } }
          else left.push(vnode);
        }
        const buttons = left.flatMap(item => item.group ? item.buttons : [item]);
        if (buttons.length) {
          const row = Math.max(0, main.length - 2);
          main[row] = [...(main[row] ?? []), {group: "more", buttons}];
        }
      }
      return {main, opposite: resolve(spec.opposite)};
    }
    // A gyors eszközökben minden gomb egyforma (a panel saját elrendezéséből kiemelt gombok, pl. az igazítás, is), a
    // színválasztó listája pedig rögzített rétegként nyílik.
    // Csak ikon: a feliratos gombokról a szöveg lekerül (súgóként megmarad), ha van mellette ikon.
    function quickButton(vnode) {
      if (vnode.type === ColorPicker) return cloneVNode(vnode, {floating: true});
      if (vnode.type === FieldButton) return vnode;
      const children = [vnode.children].flat(), words = children.filter(child => typeof child === "string" && child.trim().length > 2);
      if (words.length && children.some(child => child && typeof child === "object")) {
        const name = words.join(" ").trim();
        return h("button", {...vnode.props, class: [vnode.props?.class, "button option-icon"], title: vnode.props?.title ?? name,
          "aria-label": vnode.props?.["aria-label"] ?? name}, children.filter(child => child && typeof child === "object"));
      }
      const named = [vnode.props?.class].flat().some(value => typeof value === "string" && value.split(" ").includes("button"));
      return named ? vnode : cloneVNode(vnode, {class: "button option-icon"});
    }
    // Lenyíló csoport: egy gomb az aktuális érték ikonjával (vagy a leíróban megadott ikonnal); kattintásra kinyílik a
    // lista sorban, oszlopban vagy rácsban (`open`, `columns`), rögzített rétegként (placePopup): sem a megnyomott gombot,
    // sem a többit nem mozdítja el. Választás után, a listán kívüli kattintásra és Esc-re bezárul (az Esc ilyenkor csak
    // a listát zárja, a gyors eszközöket nem). Egyszerre egy lehet nyitva.
    const openFlyout = ref(null);
    watch(menu, () => { openFlyout.value = null; });
    const flyoutOutside = event => { if (!event.target?.closest?.(".quick-flyout, .toolbar-group-list")) openFlyout.value = null; };
    const flyoutEscape = event => {
      if (event.key !== "Escape") return;
      openFlyout.value = null;
      event.preventDefault(); event.stopImmediatePropagation();
    };
    watch(openFlyout, (open, before) => {
      if (!open === !before) return;
      const listen = open ? "addEventListener" : "removeEventListener";
      window[listen]("pointerdown", flyoutOutside, true);
      window[listen]("keydown", flyoutEscape, true);
    });
    onUnmounted(() => { window.removeEventListener("pointerdown", flyoutOutside, true); window.removeEventListener("keydown", flyoutEscape, true); });
    function renderFlyout({group: name, buttons}) {
      const group = quickLayout.groups[name], label = group.label ?? name, open = openFlyout.value === name;
      const current = buttons.find(item => item.props?.["aria-pressed"] === true);
      // Az arc a kiválasztott gomb ikonjának mély másolata: a felületes másolat (cloneVNode) a gyermek-vnode-okat közösen
      // használta a lista gombjával, így választáskor a régi ikon eleme ottmaradt, és az újjal összeolvadt.
      const copy = child => child && typeof child === "object"
        ? h(child.type, {...child.props}, Array.isArray(child.children) ? child.children.map(copy) : child.children) : child;
      const face = group.icon ? [icon(group.icon)] : [(current ?? buttons[0]).children].flat().map(copy);
      const title = label + (current ? ": " + (current.props.title ?? "") : "");
      const mode = ["row", "column", "grid"].includes(group.open) ? group.open : "row";
      const place = ({el}) => placePopup(el, el.parentNode?.querySelector?.(".quick-flyout-trigger"), quickDirection(el));
      return h("div", {class: "quick-flyout", key: "flyout-" + name}, [
        h("button", {type: "button", class: ["button option-icon quick-flyout-trigger", {idle: !current && !group.icon}], title, "aria-label": title,
          ...groupTrigger(name)},
          [...face, h("span", {class: "quick-flyout-mark", "aria-hidden": "true"})]),
        open ? h("div", {class: ["quick-flyout-list", "open-" + mode], role: "group", "aria-label": label,
          style: mode === "grid" ? {gridTemplateColumns: "repeat(" + Math.max(1, group.columns ?? 3) + ", 32px)"} : undefined,
          onVnodeMounted: place, onVnodeUpdated: place, onClick: () => { openFlyout.value = null; }}, buttons.map(quickButton)) : null,
      ]);
    }
    // Csoportgomb (minden lenyíló csoport közös viselkedése, a lézer és az egérmutató választójával egyezően): jobb
    // kattintásra mindig kinyílik; a bal kattintás a csoport fő művelete (`primary`), ha van – ilyenkor hosszú nyomásra
    // (0,45 mp, érintéshez) is kinyílik –, különben nyit / zár. Az állapot csoportonként a renderelések között megmarad.
    const groupPresses = new Map();
    function groupTrigger(name, primary) {
      const open = openFlyout.value === name;
      const state = groupPresses.get(name) ?? groupPresses.set(name, {timer: null, opened: false}).get(name);
      const cancel = () => clearTimeout(state.timer);
      return {"aria-haspopup": "true", "aria-expanded": open,
        onPointerdown: event => {
          if (event.button !== 0 || !primary) return;
          state.opened = false;
          cancel();
          state.timer = setTimeout(() => { state.opened = true; openFlyout.value = name; }, 450);
        },
        onPointerup: cancel, onPointerleave: cancel, onPointercancel: cancel,
        onClick: () => {
          if (state.opened) { state.opened = false; return; }
          if (primary) { openFlyout.value = null; primary(); } else openFlyout.value = open ? null : name;
        },
        onContextmenu: event => { event.preventDefault(); event.stopPropagation(); openFlyout.value = name; }};
    }
    // Eszköztár-csoport: a gomb és a felfelé nyíló lista. A lista a vászon területére kerül (Teleport), nem az
    // eszköztárba: annak görgethető sávja levágná / elcsúsztatná. A kapcsolók állapota a listában látszik, kapcsoláskor
    // a lista nyitva marad; kívülre kattintásra vagy Esc-re bezárul (openFlyout).
    function renderToolbarGroup({name, label, title, symbol, primary, options}) {
      const open = openFlyout.value === name;
      const place = ({el}) => placePopup(el, document.querySelector?.('.toolbar-group[data-group="' + name + '"] > .quick-flyout-trigger'), {y: "up"});
      return h("div", {class: "quick-flyout toolbar-group", "data-group": name, key: name}, [
        h("button", {type: "button", class: "button quick-flyout-trigger", title, "aria-label": label, ...groupTrigger(name, primary)},
          [icon(symbol), h("span", {class: "quick-flyout-mark", "aria-hidden": "true"})]),
        open ? h(window.Vue.Teleport, {to: zoomHost() ?? "body", disabled: !zoomHost()?.isConnected}, [h("div", {class: "quick-flyout-list open-column toolbar-group-list",
          role: "group", "aria-label": label, onVnodeMounted: place, onVnodeUpdated: place},
          options.map(([title, pressed, onClick, symbol, extra]) =>
            button("", onClick, {class: "button option-icon", title, "aria-label": title, "aria-pressed": pressed, symbol, ...extra})))]) : null,
      ]);
    }
    // „Rács és megjelenítés”: rácsra igazítás (S), saját (pont)rács (G), LowPerformance mód (L).
    const renderViewGroup = lined => renderToolbarGroup({name: "toolbar-view", label: "Rács és megjelenítés", symbol: "grid",
      title: "Rács és megjelenítés (rácsra igazítás: S, rács: G, LowPerformance: L; kattintásra nyílik)",
      options: [
        ["Rácsra igazítás (S)", snapToGrid.value, toggleSnap, "snap"],
        [(lined ? "Saját rács megjelenítése" : "Saját pontrács megjelenítése") + " (G)", gridVisible.value, toggleGrid, "grid"],
        ["LowPerformance mód (L): animációk és díszítő háttér ki, minimális terhelés", lowPerformance.value, toggleLowPerformance, "pause"],
        ["Markdown forrásnézetben: a szövegek színezett, egyenközű nyers szövegként, csak a saját szerkesztődben (a fiókodhoz mentve)", markdownSource.value, toggleMarkdownSource, "code"],
      ]});
    // „Teljes vászon”: a gomb a teljes vásznat mutatja (H); a listában még a 100%-os nagyítás (Ctrl+H) és a teljes
    // képernyő (Ctrl+F).
    const renderFitGroup = () => renderToolbarGroup({name: "toolbar-fit", label: "Mind", symbol: "fit-objects", primary: fit,
      title: "A teljes vászon megjelenítése (H); jobb kattintásra vagy nyomva tartva: 100% (Ctrl+H), teljes képernyő (Ctrl+F)",
      options: [
        ["A teljes vászon megjelenítése (H)", undefined, fit, "fit-objects"],
        ["Nagyítás 100%-ra (Ctrl+H)", undefined, zoomActual, "zoom-actual"],
        ["Teljes képernyő (Ctrl+F)", fullscreen.value, toggleFullscreen, "fit", {"data-canvas-fullscreen": ""}],
      ]});
    // 100%-os nagyítás (a nagyítási szint 0): a látható terület közepe helyben marad.
    function zoomActual() { if (zoom) d3.select(zoomHost()).call(zoom.scaleTo, 1); }
    function toggleFullscreen() {
      transfer(async () => {
        if (document.fullscreenElement) await document.exitFullscreen();
        else await document.documentElement.requestFullscreen();
      });
    }

    // `list`: a helyi menü (vagy null, ha ki van kapcsolva). Elrendezés: a kattintás pontja az origó, onnan terjeszkedik
    // a blokk egy síknegyedbe: alapból jobbra és lefelé; ha jobbra nem fér el, balra, ha lefelé nem, felfelé (a
    // tengelyek külön döntenek). Az első sor első gombja mindig 5 képpontra áll a kattintástól: balra terjeszkedve a
    // sorok tükröződnek (jobbról balra), felfelé terjeszkedve a sorok alulról fölfelé következnek. A sorok nem törnek
    // (egyoszlopos elrendezés nincs). A `opposite` sorai a kattintás túloldalán állnak (vízszintesen átellenben; ha ott
    // nem férnek el, függőlegesen átellenben). A lenyíló listák a blokkjuk irányát követik (placePopup). Semmi nem
    // kerül az ablakon kívülre.
    function renderQuickTools(open, list) {
      let panels = [], type = null;
      const actions = [];
      const action = (id, title, symbol, onClick, extra = {}) => actions.push(tool(id, h("button", {type: "button",
        class: ["button option-icon", extra.class], ...controlName(title), disabled: extra.disabled, onClick}, [icon(symbol)])));
      if (batch.value) {
        const nodes = board.value.nodes.filter(n => batch.value.nodes.has(n.id) && !occupied(n.id));
        const edges = board.value.edges.filter(e => batch.value.edges.has(e.id));
        panels = [...(nodes.length ? nodePanels(nodes) : []), ...(edges.length ? edgePanels(edges) : [])];
        type = "batch";
        // Több kijelölt doboz: igazítás (sor / oszlop) és egyenlő elosztás (quick-tools.json „arrange”, „distribute”).
        if (batch.value.nodes.size > 1) {
          const blocked = !online.value || nodes.length < batch.value.nodes.size;
          for (const [how, title] of [["left", "Bal szélük egy vonalba"], ["center", "Függőleges közepük egy vonalba"], ["right", "Jobb szélük egy vonalba"],
            ["top", "Felső szélük egy vonalba"], ["middle", "Vízszintes közepük egy vonalba"], ["bottom", "Alsó szélük egy vonalba"]])
            action("arrange-" + how, title, "box-align-" + how, () => arrangeBoxes(how), {disabled: blocked});
          // A kijelölt dobozok rendezése (a lap többi része a helyén marad).
          for (const [layout, label] of layoutChoices)
            action("layout-" + layout, "Rendezés: " + label, "layout-" + layout, () => arrangeLayout(layout, {only: [...batch.value.nodes]}), {disabled: blocked || readOnly});
          if (batch.value.nodes.size > 2) {
            action("distribute-x", "Egyenlő elosztás vízszintesen", "distribute-x", () => distributeBoxes("x"), {disabled: blocked});
            action("distribute-y", "Egyenlő elosztás függőlegesen", "distribute-y", () => distributeBoxes("y"), {disabled: blocked});
          }
        }
      } else if (inspector.value?.kind === "edge") {
        const edge = board.value.edges.find(item => item.id === inspector.value.id);
        if (edge) {
          panels = edgePanels([edge]); type = "edge";
          action("delete", "Kapcsolat törlése", "trash", () => { menu.value = null; removeEdge(edge); }, {class: "danger"});
          action("ping", "Ping", "center", () => ping({point: clampPoint(open.position)}), {disabled: !online.value});
          action("edit-name", "Címke szerkesztése", "edit", () => editInline("edge", edge.id));
        }
      } else if (inspector.value) {
        const node = nodeMap.value.get(inspector.value.id);
        if (node && held.value === node.id && !occupied(node.id)) {
          // A .web doboznak saját elrendezése van a gyors eszközökben (quick-tools.json „web”).
          panels = nodePanels([node]); type = node.link?.kind === "web" ? "web" : node.type;
          // A hagyományos menü műveletei gombként (a menü kikapcsolása miatt itt érhetők el).
          action("delete", "Törlés", "trash", () => { menu.value = null; deleteNode(node); }, {class: "danger"});
          action("ping", "Ping", "center", () => ping({node: node.id}), {disabled: !online.value});
          // Név / megjegyzés szerkesztése a vásznon, a meglévő módon: doboz szövege a dobozon, fájlnév a doboz fölötti
          // feliratban, címke és megjegyzés a vásznon megjelenő mezőben.
          if (node.file) {
            action("edit-name", "Fájlnév szerkesztése", "title-outside", () => { menu.value = null; nameEdit.value = node.id; });
            action("edit-comment", "Megjegyzés szerkesztése", "comment", () => editInline("node", node.id));
          } else if (editsOnBox(node)) {
            action("edit-name", "Szöveg szerkesztése", "edit", () => { menu.value = null; startTextEdit(node); });
            // Sima doboz megjegyzése a doboz alatt: ugyanaz a gomb és helyben szerkesztés, mint a fájldobozon.
            action("edit-comment", "Megjegyzés szerkesztése", "comment", () => editInline("node", node.id));
            // Példány: új másolat ugyanabból a dobozból (bármelyiket módosítva mind változik); leválasztás.
            if (canInstance(node)) action("instance-add", "Példánymásolat a doboz mellé (vele együtt változik; Shift + Alt + húzás)", "copy",
              () => makeInstance(node), {disabled: !online.value});
            if (instanceRanks.value.has(node.id)) action("instance-detach", "Leválasztás a példányokról (önálló doboz lesz)", "unlink", () => detachInstance(node));
          }
          // Konténer: a tartalma rendezhető (a konténer a tartalmához méreteződik).
          if (containerIDs.value.has(node.id) && !node.structure && !node.locked && board.value.nodes.some(item => item.parent === node.id))
            for (const [layout, label] of layoutChoices)
              action("layout-" + layout, "Tartalom rendezése: " + label, "layout-" + layout, () => arrangeLayout(layout, {inside: node.id}), {disabled: readOnly});
          // Közös törzs: a doboz egyforma Circuit vonalai együtt indulnak, és később ágaznak szét.
          if (!isJunction(node) && board.value.edges.filter(item => isRoutedType(item.type) && (item.source === node.id || item.target.node === node.id)).length > 1)
            action("bundle", node.bundle ? "Vonalak szétválasztása (külön indulnak)" : "Vonalak összefogása (közös törzs, később ágaznak szét)", "bundle",
              () => toggleBundle(node), {disabled: !online.value || readOnly, class: node.bundle ? "soft" : undefined});
          if (isBox(node)) action("box-name", "Név szerkesztése (Shift + dupla kattintás)", "title-outside", () => { menu.value = null; startNameEdit(node); });
          else if (isJunction(node)) action("edit-name", "Címke szerkesztése", "edit", () => editInline("node", node.id));
          else action("edit-comment", "Megjegyzés szerkesztése", "comment", () => editInline("node", node.id));
          if (node.file) action("copy-link", "Link másolása", "link", () => { menu.value = null; transfer(() => writeText(objectURL(path, node.id))); });
          action("tags", "Címkék (#címke): a Logban a címkére kattintva a doboz is megjelenik", "tag", () => { menu.value = null; editTags(node); });
          action("log-link", "Log-hivatkozás másolása (@/lap#doboz)", "list", () => { menu.value = null; transfer(() => writeText(logReference(node.id))); });
          if (isGrid(node)) action("edit-cells", "Cellák szerkesztése", "table-grid", () => { menu.value = null; startTableEdit(node); });
          if (isGrid(node)) action("new-chart", "Grafikon létrehozása", "chart", () => { menu.value = null; addChartBox(node); }, {disabled: !online.value});
          if (isStructureFileNode(node)) action("new-structure", "Doboz-konténer létrehozása", "structure", () => { menu.value = null; transfer(() => addStructureBox(node)); }, {disabled: !online.value});
          if (isStructureFileNode(node) && isSchemaFile(node)) action("new-schema", "Séma-konténer létrehozása", "structure", () => { menu.value = null; transfer(() => addStructureBox(node, "schema")); }, {disabled: !online.value});
        }
      }
      const {main, opposite} = quickRows(panels, type, actions);
      if (!main.length && !opposite.length && !list) return null;
      const fit = ({el}) => {
        if (!el?.getBoundingClientRect || typeof innerWidth !== "number") return;
        const margin = 8, reach = 5, clampX = (x, w) => Math.max(margin, Math.min(x, innerWidth - w - margin)),
          clampY = (y, h) => Math.max(margin, Math.min(y, innerHeight - h - margin));
        const box = el.getBoundingClientRect(), need = {x: box.width + reach + margin, y: box.height + reach + margin};
        const right = innerWidth - open.x >= need.x || (open.x < need.x && innerWidth - open.x >= open.x);
        const down = innerHeight - open.y >= need.y || (open.y < need.y && innerHeight - open.y >= open.y);
        if (el.dataset) { el.dataset.x = right ? "right" : "left"; el.dataset.y = down ? "down" : "up"; }
        el.style.left = clampX(right ? open.x + reach : open.x - reach - box.width, box.width) + "px";
        el.style.top = clampY(down ? open.y + reach : open.y - reach - box.height, box.height) + "px";
        // A túloldali blokk: vízszintesen átellenben, az első sor magasságában; ha ott nem fér el, függőlegesen átellenben.
        const other = el.querySelector?.(".quick-tools-opposite");
        if (!other) return;
        const size = other.getBoundingClientRect();
        const across = right ? open.x - reach - size.width >= margin : open.x + reach + size.width <= innerWidth - margin;
        const toRight = across ? !right : right, toDown = across ? down : !down;
        if (other.dataset) { other.dataset.x = toRight ? "right" : "left"; other.dataset.y = toDown ? "down" : "up"; }
        other.style.left = clampX(toRight ? open.x + reach : open.x - reach - size.width, size.width) + "px";
        other.style.top = clampY(toDown ? open.y + reach : open.y - reach - size.height, size.height) + "px";
      };
      const stop = event => event.stopPropagation();
      const block = rows => rows.map(row => h("div", {class: "property-options property-tools quick-tools-row"},
        row.map(item => item.group ? renderFlyout(item) : quickButton(item))));
      return h("div", {class: "quick-tools", "data-effects": graphics.value.effects, role: "toolbar", "aria-label": "Gyors eszközök",
        style: {left: open.x + "px", top: open.y + "px"}, onVnodeMounted: fit, onVnodeUpdated: fit,
        onPointerdown: stop, onDblclick: stop, onContextmenu: event => { event.preventDefault(); event.stopPropagation(); }}, [
        main.length ? h("div", {class: "quick-tools-above"}, block(main)) : null,
        list,
        opposite.length ? h("div", {class: "quick-tools-opposite"}, block(opposite)) : null,
      ]);
    }

    // NAGYBETŰS kapcsoló minden Text-csoportban (doboz szövege, doboz alatti Text, szövegfájl).
    function uppercaseToggle(nodes, change) {
      const upper = nodes.every(n => n.uppercase);
      return tool("uppercase", iconToggle(upper ? "NAGYBETŰS: be" : "NAGYBETŰS: ki", upper, () => change("uppercase", upper ? undefined : true), icon("uppercase")));
    }

    function sidebar(label, contents, canvasSettings = false) {
      return h("aside", {class: ["inspector", canvasSettings ? "canvas-inspector" : "object-inspector"], "aria-label": label,
        onFocusin: event => {
          // A panel szövegmezőjébe lépve a doboz szövegének dobozon szerkesztése véget ér (egy helyen szerkeszthető).
          if (codeEdit.box && textEdit.value && event.target.matches("[data-object-label]")) stopTextEdit();
          editingField = event.target.matches("textarea,input,select");
        },
        onFocusout: () => { editingObject.value = null; finishField(); },
        onKeydown: e => {
          if (editingObject.value && e.key === "Enter" && !e.isComposing && !e.shiftKey) {
            e.preventDefault(); e.stopPropagation(); e.target.blur();
          }
        },
        onChange: event => { if (event.target.matches("select,input[type=checkbox],input[type=range],input[type=color]")) finishField(); },
        onInputCapture: () => { editingField = true; }}, [
        h("div", {class: "inspector-content stack"}, contents),
      ]);
    }

    function endpointActions(edge, compact = false) {
      return [["source", "Kezdőpont"], ["target", "Végpont"]].map(([end, label]) => {
        const attached = !!edgeEndpoint(edge, end).node;
        const name = label + (attached ? " leválasztása" : " lekötése");
        const action = attached ? () => { detach(edge, end); menu.value = null; } : () => retarget(edge, end);
        const symbol = compact ? "endpoint-" + end : attached ? "unlink" : "right";
        return compact ? tool("endpoint-" + end, iconToggle(name, attached, action, icon(symbol))) : button(name, action, {symbol});
      });
    }

    function group(label, children) {
      return h("fieldset", {class: "property-group stack"}, [h("legend", label), ...children]);
    }

    const searchHits = computed(() => {
      const term = searchQuery.value?.trim().toLocaleLowerCase("hu");
      if (!term || term.startsWith("/") || !board.value) return [];
      const titles = [], bodies = [];
      const matches = text => text?.toLocaleLowerCase("hu").includes(term);
      for (const n of board.value.nodes) {
        const name = nodeName(n);
        const nameMatch = matches(name);
        if (nameMatch || matches(n.text)) {
          (nameMatch ? titles : bodies).push({key: "node/" + n.id, kind: "node", id: n.id, title: name || typeLabel(n.type),
            source: nameMatch ? "Cím" : "Text"});
        }
      }
      for (const e of board.value.edges) {
        if (matches(e.label)) titles.push({key: "edge/" + e.id, kind: "edge", id: e.id, title: e.label, source: "Cím"});
      }
      return titles.concat(bodies);
    });
    const cursorKey = ref(null);
    const pinnedHits = ref(new Map());
    const omittedKey = ref(null);
    const activeHit = computed(() => searchHits.value.find(hit => hit.key === cursorKey.value) ?? searchHits.value[0]);
    const candidates = computed(() => {
      if (searchHistoryIndex.value >= 0) return new Map();
      const items = new Map(pinnedHits.value);
      const active = activeHit.value;
      if (active && active.key !== omittedKey.value) items.set(active.key, active);
      return items;
    });

    function activateHit(hit) {
      if (hit.key !== activeHit.value?.key) omittedKey.value = null;
      cursorKey.value = hit.key;
    }

    function toggleCandidate(hit) {
      activateHit(hit);
      if (pinnedHits.value.delete(hit.key)) omittedKey.value = hit.key;
      else {
        pinnedHits.value.set(hit.key, hit);
        omittedKey.value = null;
      }
    }

    function closeSearch() {
      searchHistoryIndex.value = -1;
      searchQuery.value = null;
      cursorKey.value = omittedKey.value = null;
      pinnedHits.value.clear();
    }

    function setSearchQuery(query) {
      searchHistoryIndex.value = -1;
      searchQuery.value = query;
      cursorKey.value = omittedKey.value = null;
      commandIndex.value = 0;
    }

    // Parancsmód (commands.js): a kereső `/`-rel kezdve parancsot vár. A lista első sora mindig kijelölt (a nyilak
    // léptetik), az Enter a kijelölt sort futtatja; a kijelölt sor hiányzó vége szürkén látszik (→ a sor végén
    // elfogadja). A Tab a következő elágazásig egészít ki (a parancsszavak fájában), egyetlen lehetőségnél a teljes szóig.
    const commandContext = computed(() => ({colors: activePalette.value?.colors ?? [], people: user ? elsewherePeople.value : []}));
    const commandLine = computed(() => searchQuery.value?.startsWith("/") ? parseCommand(searchQuery.value, commandContext.value) : null);
    const commandIndex = ref(0);
    const commandRows = computed(() => listCommandRows(commandLine.value, commandContext.value));
    const activeCommandRow = computed(() => commandRows.value[Math.min(commandIndex.value, commandRows.value.length - 1)] ?? null);
    const commandGhostText = computed(() => commandLine.value ? commandGhost(searchQuery.value, activeCommandRow.value) : "");
    // A parancsmód billentyűi; true: kezelve.
    function commandKey(event) {
      if (event.isComposing) return false;
      const rows = commandRows.value, row = activeCommandRow.value;
      if (event.key === "Enter" && !event.shiftKey) {
        event.preventDefault?.();
        if (!event.repeat) chooseCommandRow(row);
        return true;
      }
      const input = event.target;
      const atEnd = input?.selectionStart === input?.value?.length && input?.selectionEnd === input?.value?.length;
      if (event.key === "Tab" && !event.shiftKey) {
        event.preventDefault?.();
        // Nyilakkal választott sornál a sor szövege, egyébként a következő elágazásig.
        const next = commandIndex.value > 0 && row && !row.error ? row.title + (row.complete ? " " : "") : completeCommand(searchQuery.value, commandContext.value);
        if (next !== searchQuery.value) setSearchQuery(next);
        return true;
      }
      if (event.key === "ArrowRight" && atEnd && commandGhostText.value) {
        event.preventDefault?.();
        setSearchQuery(searchQuery.value + commandGhostText.value);
        return true;
      }
      if (["ArrowUp", "ArrowDown"].includes(event.key) && rows.length) {
        event.preventDefault?.();
        const index = Math.min(commandIndex.value, rows.length - 1), up = event.key === "ArrowUp";
        commandIndex.value = (index + (up ? -1 : 1) + rows.length) % rows.length;
        scrollToSearchRow();
        return true;
      }
      return false;
    }
    // A sor választása (Enter, kattintás): szót váró parancsnál kiegészítés, hibás értéknél jelzés, egyébként futtatás.
    function chooseCommandRow(row) {
      if (!row) { warnNotice("Ismeretlen parancs: " + searchQuery.value + ". A / után a lista mutatja a lehetőségeket.", 4000); return; }
      if (row.error) { warnNotice(row.error, 4000); return; }
      if (row.complete) { setSearchQuery(row.title + " "); nextTick(() => searchInput.value?.focus()); return; }
      runCommand(row.command, row.value, row.arg);
    }

    function tell(message, ms = 3500) {
      notice.value = message;
      setTimeout(() => { if (notice.value === message) notice.value = ""; }, ms);
    }

    // A parancsok célpontjai a kijelölésből.
    function commandTargets() {
      const group = selectionMembers();
      const nodes = [...group.nodes].map(key => nodeMap.value.get(key)).filter(Boolean);
      const edges = [...group.edges].map(key => edgeMap.value.get(key)).filter(Boolean);
      return {nodes, boxes: nodes.filter(node => node.type !== "junction"), edges};
    }
    // Mező beállítása a kijelölt (nem foglalt) objektumokon; egy visszavonási lépés. Eredmény: hány objektum változott.
    function setOnSelected(items, apply) {
      const free = items.filter(item => !occupied(item.id));
      for (const item of free) apply(item);
      if (free.length) modified();
      if (free.length < items.length) problem.value = "Néhány objektum most más szerkesztésében van: azok nem változtak.";
      return free.length;
    }
    const hasAnyTrait = (node, ...names) => names.some(name => traits(node.type).has(name));
    // A kijelölt vonalak; ha nincs kijelölt vonal, a kijelölt dobozok vonalai.
    function commandEdges(targets) {
      if (targets.edges.length) return targets.edges;
      const sheet = board.value;
      return targets.boxes.length ? linesOf(toRaw(sheet.nodes), toRaw(sheet.edges), targets.boxes.map(node => node.id)).map(edge => edgeMap.value.get(edge.id)).filter(Boolean) : [];
    }
    // A lap állapot nélküli vizsgálata a szerveren (/api/inspect: ellenőrzés, vázlat), a lap pillanatnyi állapotából.
    async function inspectSheet(kind) {
      const response = await fetch("/api/inspect", {method: "POST", headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf},
        body: JSON.stringify({sheet: encodeWorksheet(toRaw(board.value)), kind})});
      if (!response.ok) throw new Error("A vizsgálat nem sikerült (" + response.status + ").");
      return response.json();
    }
    const problemNames = {overlap: "átfedés", too_close: "túl közeli doboz", text_overflow: "kilógó szöveg", line_through_box: "vonal dobozon át",
      line_through_text: "vonal szövegen át", label_overlap: "egymásra csúszó felirat", label_on_box: "felirat dobozon", crossing: "vonalkeresztezés",
      isolated: "vonal nélküli doboz", outside_container: "konténerből kilógó doboz", missing_sheet: "hiányzó lap", element_not_found: "hiányzó weboldal-elem",
      junction_label_overlap: "csomópont címkéje takarva"};

    // Egy parancs végrehajtása a kijelölésen (vagy az egész lapon). `value`: a választott szó értéke vagy a beírt érték.
    // A módosító parancs egy visszavonási lépés.
    async function runCommand(command, value, arg = null) {
      rememberSearch();
      const sheet = board.value;
      if (!sheet) return;
      const targets = commandTargets(), boxes = targets.boxes.map(node => node.id);
      const name = command.name, need = text => { warnNotice(text + " (/" + name + ").", 4000); };
      if (command.edits && (readOnly || !online.value)) { warnNotice(readOnly ? readOnlyWarning : "A parancshoz aktív kapcsolat kell.", 5000); return; }
      if (command.boxes === "some" && !boxes.length) { need("Előbb jelölj ki legalább egy dobozt"); return; }
      if (command.boxes === 2 && boxes.length !== 2) { need("Pontosan két dobozt jelölj ki"); return; }
      const nodes = toRaw(sheet.nodes), edges = toRaw(sheet.edges);
      const single = targets.nodes.length === 1 && !targets.edges.length ? targets.nodes[0] : null;
      const singleEdge = targets.edges.length === 1 && !targets.nodes.length ? targets.edges[0] : null;
      const select = (nodeIDs, edgeIDs = []) => selectMembers({nodes: new Set(nodeIDs), edges: new Set(edgeIDs)});
      const plural = (count, noun) => count + " " + noun;
      // A vágólapra írás a billentyűleütés pillanatában indul (Safari csak így engedi); a tartalom később érkezik.
      if (name === "vázlat") {
        closeSearch();
        const text = inspectSheet("outline").then(result => result.text);
        try {
          if (globalThis.ClipboardItem && navigator.clipboard?.write) {
            await navigator.clipboard.write([new ClipboardItem({"text/plain": text.then(value => new Blob([value], {type: "text/plain"}))})]);
          } else await writeText(await text);
          tell("A lap vázlata a vágólapon.");
        } catch (error) { problem.value = error.message || "A másolás nem sikerült."; }
        return;
      }
      closeSearch();
      switch (name) {
      case "vonalak": {
        const found = linesOf(nodes, edges, boxes, {direction: value === "out" || value === "in" ? value : "both", between: value === "between"});
        if (!found.length) {
          tell({out: "A kijelölt dobozoknak nincs kimenő vonala.", in: "A kijelölt dobozoknak nincs bejövő vonala.", between: "A kijelölt dobozok között nincs vonal."}[value]
            ?? "A kijelölt dobozoknak nincs vonala.");
          return;
        }
        select([], found.map(edge => edge.id));
        tell(plural(found.length, "vonal") + " kijelölve.");
        return;
      }
      case "út": {
        const [first, second] = boxes, directed = value !== "undirected";
        let paths = shortestPaths(nodes, edges, first, second, {directed});
        if (!paths.length && directed) paths = shortestPaths(nodes, edges, second, first, {directed});
        if (!paths.length) {
          const loose = directed && shortestPaths(nodes, edges, first, second, {directed: false, limit: 1}).length;
          tell(loose ? "A vonalak irányában nincs út a két doboz között; irány nélkül van: /út iránytalan." : "A két dobozt nem köti össze vonallánc.", 5000);
          return;
        }
        select(paths.flatMap(item => item.boxes), paths.flatMap(item => item.lines));
        tell((paths[0].boxes.length - 1) + " lépés" + (paths.length > 1 ? ", " + paths.length + " egyforma hosszú út" : "") + ".");
        return;
      }
      case "összeskijelölése": {
        // A lap adott fajtájú objektumai (commands.js objectsOfKind); az összecsukott konténer rejtett tartalma kimarad.
        const kind = objectKinds.find(item => item.value === value);
        const hidden = hiddenNodes.value, found = objectsOfKind(nodes, edges, value);
        const nodeIDs = found.nodes.filter(key => !hidden.has(key));
        if (!kind || !nodeIDs.length && !found.edges.length) { tell("Nincs " + (kind?.word ?? "ilyen") + " a lapon."); return; }
        select(nodeIDs, found.edges);
        tell(plural(nodeIDs.length + found.edges.length, kind.word) + " kijelölve.");
        return;
      }
      case "magányos": {
        const lonely = isolatedBoxes(nodes, edges);
        if (!lonely.length) { tell("Minden dobozhoz fut vonal."); return; }
        select(lonely);
        tell(plural(lonely.length, "vonal nélküli doboz") + " kijelölve.");
        return;
      }
      case "ismétlődők": {
        const groups = duplicateGroups(nodes, value ?? "");
        if (!groups.length) { tell(value ? "Nincs ismétlődő doboz ezzel a szöveggel: " + value + "." : "Nincs ismétlődő doboz."); return; }
        select(groups.flat());
        tell(plural(groups.length, "csoport") + ", " + plural(groups.flat().length, "doboz") + " kijelölve.");
        return;
      }
      case "ellenőrzés": {
        try {
          const report = await inspectSheet("check");
          if (report.ok) { tell("A lapon nem találtam hibát."); return; }
          const nodeIDs = new Set(), edgeIDs = new Set(), counts = new Map();
          for (const issue of report.issues) {
            counts.set(issue.problem, (counts.get(issue.problem) ?? 0) + 1);
            for (const key of [issue.box, ...(issue.boxes ?? []), issue.junction].filter(Boolean)) if (nodeMap.value.has(key)) nodeIDs.add(key);
            for (const key of [issue.line, ...(issue.lines ?? [])].filter(Boolean)) if (edgeMap.value.has(key)) edgeIDs.add(key);
          }
          if (nodeIDs.size || edgeIDs.size) select([...nodeIDs], [...edgeIDs]);
          const total = report.issues.length + (report.more_issues ?? 0);
          tell(plural(total, "eltérés") + ": " + [...counts].map(([key, count]) => count + " " + (problemNames[key] ?? key)).join(", ") + ".", 8000);
        } catch (error) { problem.value = error.message; }
        return;
      }
      case "összeköt": {
        const [source, target] = boxes;
        const existing = edges.find(edge => (edge.source === source && edge.target?.node === target) || (edge.source === target && edge.target?.node === source));
        let lineID = existing?.id;
        if (existing) tell("A két doboz már össze van kötve: a meglévő vonal kijelölve.");
        else {
          if (occupied(source) || occupied(target)) { problem.value = "A doboz most más szerkesztésében van."; return; }
          lineID = id();
          sheet.edges.push({id: lineID, source, target: {node: target}, type: value ?? "circuit", appearance: "plain", endArrow: true, labelInLine: true});
          modified();
        }
        if (await selectNode(null, lineID)) selected.value = {kind: "edge", id: lineID};
        return;
      }
      case "középre": {
        const shift = centeringShift(nodes, edges);
        if (shift) {
          if (sheet.nodes.some(node => occupied(node.id))) { problem.value = "Valaki éppen szerkeszt egy dobozt: a lap most nem tolható el."; return; }
          shiftSheet(sheet.nodes, sheet.edges, shift);
          modified();
          // Minden együtt mozdult (a töréspontok is): a vonalakat nem kell újravezetni.
          if (routeBase) routeBase = routeSnapshot();
        }
        const [cx, cy] = center(), k = view.value.k;
        d3.select(zoomHost()).call(zoom.transform, d3.zoomIdentity.translate(cx - cx * k, cy - cy * k).scale(k));
        tell(shift ? "A kompozíció a vászon közepére került." : "A kompozíció már a vászon közepén van.");
        return;
      }
      case "doboz": {
        const node = addNode(worldAtCenter(), value ? {text: value} : {}, !value);
        if (node && value) await selectNode(node.id);
        return;
      }
      case "név": {
        if (single && isBox(single)) {
          if (value === undefined) { startNameEdit(single); return; }
          if (setOnSelected([single], node => { node.text = value; })) tell("A doboz szövege megváltozott.");
        } else if (singleEdge) {
          if (value === undefined) { openProperties("edge", singleEdge.id, true); return; }
          setOnSelected([singleEdge], edge => { edge.label = value; });
          tell("A vonal címkéje megváltozott.");
        } else need("Egy dobozt vagy egy vonalat jelölj ki");
        return;
      }
      case "törlés":
        if (!targets.nodes.length && !targets.edges.length) { need("Előbb jelölj ki valamit"); return; }
        deleteSelection();
        return;
      case "rendezés":
        arrangeLayout(value, boxes.length > 1 ? {only: boxes} : single && containerIDs.value.has(single.id) ? {inside: single.id} : {});
        return;
      case "törzs": {
        // Vonalcsoport: a kijelölt (Circuit) vonalak saját kapcsolója; doboz: az egyforma vonalai mind.
        const lines = targets.edges.filter(edge => isRoutedType(edge.type));
        if (targets.edges.length) {
          if (!lines.length) { tell("Közös törzs csak Circuit vonalon van."); return; }
          const on = value === undefined ? !lines.every(edge => edge.bundle === true) : value;
          setOnSelected(lines, edge => { edge.bundle = on === "default" ? undefined : on; });
          tell(plural(lines.length, "vonal") + ": " + (on === "default" ? "a doboz szerint" : on ? "közös törzsön" : "külön, kötegelés nélkül") + ".");
          return;
        }
        const list = targets.boxes.filter(node => !isJunction(node));
        if (!list.length) { need("Jelölj ki dobozt vagy Circuit vonalakat"); return; }
        const on = value === undefined ? !list.every(node => node.bundle === true) : value === true;
        setOnSelected(list, node => { node.bundle = on ? true : undefined; });
        tell("Közös törzs: " + (on ? "be" : "ki") + " (" + plural(list.length, "doboz") + ").");
        return;
      }
      case "igazítás":
        if (boxes.length < 2 || !batch.value) { need("Legalább két dobozt jelölj ki"); return; }
        arrangeBoxes(value);
        return;
      case "elosztás":
        if (boxes.length < 3 || !batch.value) { need("Legalább három dobozt jelölj ki"); return; }
        distributeBoxes(value);
        return;
      case "újravezetés": {
        const chosen = commandEdges(targets).filter(edge => isRoutedType(edge.type));
        if (!hasCircuitLines()) { tell("A lapon nincs Circuit vonal."); return; }
        if ((targets.edges.length || targets.boxes.length) && !chosen.length) { tell("A kijelöltek között nincs Circuit vonal."); return; }
        rerouteWires(chosen.length ? chosen.map(edge => edge.id) : undefined);
        tell(chosen.length ? plural(chosen.length, "vonal") + " újravezetése." : "A lap Circuit vonalainak újravezetése.");
        return;
      }
      case "leválasztás":
        if (!singleEdge) { need("Egy vonalat jelölj ki"); return; }
        if (!edgeEndpoint(singleEdge, value).node) { tell("Ez a vég nincs dobozhoz kötve."); return; }
        detach(singleEdge, value);
        return;
      case "forma": case "animáció": {
        const list = targets.nodes.filter(node => hasAnyTrait(node, "shape"));
        if (!list.length) { need("Jelölj ki dobozt"); return; }
        const key = name === "forma" ? "shape" : "animation";
        setOnSelected(list, node => { node[key] = value === "none" ? undefined : value; });
        tell((name === "forma" ? "Forma: " : "Animáció: ") + arg.word + " (" + plural(list.length, "doboz") + ").");
        return;
      }
      case "szín": case "szövegszín": {
        if (typeof value === "number" && !(commandContext.value.colors.some(color => color.id === value))) { warnNotice("Nincs ilyen palettaszín: " + value + ".", 4000); return; }
        const text = name === "szövegszín";
        const list = targets.nodes.filter(node => text ? hasAnyTrait(node, "text", "fileText") : hasAnyTrait(node, "surface"));
        const lines = text ? [] : targets.edges;
        if (!list.length && !lines.length) { need(text ? "Jelölj ki szöveges dobozt" : "Jelölj ki dobozt vagy vonalat"); return; }
        setOnSelected([...list, ...lines], item => {
          if (lines.includes(item)) item.color = value;
          else if (text) item.textColor = value;
          else { if (!isImage(item)) item.backgroundMode = undefined; item.fill = value; }
        });
        tell((text ? "Szövegszín" : "Szín") + " beállítva (" + plural(list.length + lines.length, "objektum") + ").");
        return;
      }
      case "betűméret": {
        const list = targets.nodes.filter(node => hasAnyTrait(node, "text", "fileText"));
        if (!list.length) { need("Jelölj ki szöveges dobozt"); return; }
        setOnSelected(list, node => {
          if (value === "auto") node.fitText = true;
          else { node.fitText = undefined; node.fontSize = Math.round(value); }
        });
        tell((value === "auto" ? "AutoSize" : "Betűméret: " + Math.round(value)) + " (" + plural(list.length, "doboz") + ").");
        return;
      }
      case "nagybetűs": case "kiemelés": {
        const key = name === "nagybetűs" ? "uppercase" : "elevated";
        const list = targets.nodes.filter(node => name === "nagybetűs" ? hasAnyTrait(node, "text", "fileText") : hasAnyTrait(node, "elevation"));
        if (!list.length) { need("Jelölj ki dobozt"); return; }
        const on = value ?? !list.every(node => node[key] === true);
        setOnSelected(list, node => { if (key === "elevated" && on) node.parent = undefined; node[key] = on ? true : undefined; });
        tell((name === "nagybetűs" ? "NAGYBETŰS: " : "Kiemelés: ") + (on ? "be" : "ki") + ".");
        return;
      }
      case "vonaltípus": case "vonalméret": case "vonalstílus": case "nyíl": {
        let list = commandEdges(targets);
        if (name === "nyíl") list = list.filter(edge => !dataLink(edge));
        if (!list.length) { need("Jelölj ki vonalat, vagy dobozt a vonalaival"); return; }
        setOnSelected(list, edge => {
          if (name === "vonaltípus") {
            // Töréspont és kézi jel csak vezetett vonalon van: más típusra váltva törlődnek (mint a panelen).
            if (!isRoutedType(value)) { delete edge.via; delete edge.viaAt; delete edge.route; delete edge.hops; }
            if (value !== "circuit") delete edge.cuts;
            edge.type = value;
          } else if (name === "vonalméret") { edge.width = undefined; edge.size = Number(value) === 1 ? undefined : Number(value); }
          else if (name === "vonalstílus") edge.appearance = value;
          else { edge.startArrow = value === "start" || value === "both"; edge.endArrow = value === "end" || value === "both"; }
        });
        tell(plural(list.length, "vonal") + " módosítva.");
        return;
      }
      case "nagyítás":
        if (value === "fit") fit();
        else if (zoom) d3.select(zoomHost()).call(zoom.scaleTo, value / 100);
        return;
      case "origó":
        centerOrigin();
        return;
      case "ping":
        if (!online.value) { warnNotice("A pinghez aktív kapcsolat kell.", 4000); return; }
        if (targets.nodes.length) ping({node: targets.nodes[0].id});
        else ping({point: clampPoint(worldAtCenter())});
        return;
      case "szerkesztés":
        if (single) openProperties("node", single.id);
        else if (singleEdge) openProperties("edge", singleEdge.id);
        else need("Egy objektumot jelölj ki");
        return;
      case "munkalap": case "mappa":
        addSubworksheet(name === "mappa" ? "folder" : "sheet", value ?? "");
        return;
      case "táblázat":
        transfer(() => newTable(worldAtCenter()));
        return;
      case "cellák": case "grafikon":
        if (!single || !isGrid(single)) { need("Egy táblázatot jelölj ki"); return; }
        if (name === "cellák") startTableEdit(single); else addChartBox(single, value ?? "bar");
        return;
      case "konténer":
        if (!single || !isStructureFileNode(single)) { need("Egy .json vagy .yaml fájldobozt jelölj ki"); return; }
        if (value === "schema" && !isSchemaFile(single)) { tell("A fájl nem JSON Schema."); return; }
        transfer(() => addStructureBox(single, value ?? null));
        return;
      case "link":
        if (!single) { need("Egy dobozt jelölj ki"); return; }
        if (value === "copy") {
          if (!single.file) { tell("Csak fájldoboz linkje másolható."); return; }
          transfer(() => writeText(objectURL(path, single.id)).then(() => tell("A link a vágólapon.")));
        } else {
          if (!hasTrait(single, "link") || single.link) { tell(single.link ? "A dobozon már van link." : "Erre a dobozra nem tehető link."); return; }
          chooseLink(single);
        }
        return;
      case "fájlok":
        placeFolderFiles();
        return;
      case "meghívás": {
        const person = elsewherePeople.value.find(item => item.name === value);
        if (!person) { tell(value ? value + " most nincs a projektben." : "Nincs kit meghívni: a projektben most senki sincs máshol."); return; }
        inviteTo(person);
        return;
      }
      case "letöltés":
        exportPackage({path, csrf, protected: mount.dataset.protected === "true"});
        return;
      }
    }

    function scrollToSearchRow() {
      nextTick(() => searchInput.value?.parentElement?.querySelector('[data-active="true"]')?.scrollIntoView({block: "nearest"}));
    }

    function useSearchHistory(term) {
      setSearchQuery(term);
      nextTick(() => searchInput.value?.focus());
    }

    function rememberSearch() {
      const term = searchQuery.value.trim();
      if (term) {
        const normalized = term.toLocaleLowerCase("hu");
        searchHistory = [term, ...searchHistory.filter(query => query.toLocaleLowerCase("hu") !== normalized)]
          .slice(0, searchHistoryLimit);
        try { window.localStorage?.setItem(searchHistoryKey, JSON.stringify(searchHistory)); }
        catch { /* Keep the history in this tab. */ }
      }
    }

    function centerSearchSelection(group) {
      const points = [
        ...[...group.nodes].map(id => nodeMap.value.get(id)?.position),
        ...[...group.edges].map(id => {
          const edge = edgeMap.value.get(id);
          return edge && wireGeometry(edge).labelPosition;
        }),
      ].filter(Boolean);
      if (!points.length) return;
      let x = 0, y = 0;
      for (const point of points) {
        x += point.x;
        y += point.y;
      }
      const [cx, cy] = center(), k = view.value.k;
      d3.select(zoomHost()).call(zoom.transform,
        d3.zoomIdentity.translate(cx-(cx+x/points.length)*k, cy-(cy+y/points.length)*k).scale(k));
    }

    function addSearchResult() {
      const hit = activeHit.value;
      if (!hit) return;
      const group = selectionMembers();
      const members = hit.kind === "node" ? group.nodes : group.edges;
      rememberSearch();
      if (members.has(hit.id)) return;
      members.add(hit.id);
      selectMembers(group);
      centerSearchSelection(group);
    }

    async function acceptSearch() {
      rememberSearch();
      const hits = [...candidates.value.values()].filter(hit =>
        (hit.kind === "node" ? nodeMap.value : edgeMap.value).has(hit.id));
      const focus = hits.find(hit => hit.key === activeHit.value?.key) ?? hits[0];
      closeSearch();
      if (!focus) return;
      const group = {nodes: new Set(), edges: new Set()};
      for (const hit of hits) {
        (hit.kind === "node" ? group.nodes : group.edges).add(hit.id);
      }
      centerSearchSelection(group);
      if (hits.length > 1) {
        selectMembers(group);
      } else if (focus.kind === "node") await selectNode(focus.id);
      else if (await selectNode(null, focus.id)) selected.value = {kind: "edge", id: focus.id};
    }

    function renderSearch() {
      if (searchQuery.value === null) return null;
      return h("div", {class: "quick-search panel stack", role: "dialog", "aria-label": "Gyorskereső"}, [
        h("div", {class: "search-field"}, [
          h("input", {ref: searchInput, type: "search", value: searchQuery.value, placeholder: "Keresés a munkalapon (/ parancs)",
            "aria-label": "Keresés a munkalapon", title: "Keresés; / jellel kezdve parancs (Tab: kiegészítés)", spellcheck: "false", autocomplete: "off", onInput: e => setSearchQuery(e.target.value)}),
          commandGhostText.value ? h("div", {class: "command-ghost", "aria-hidden": "true"},
            [h("span", {class: "command-typed"}, searchQuery.value), commandGhostText.value]) : null,
        ]),
        commandLine.value ? commandRows.value.map((row, index) => h("div", {key: row.key, class: "search-row command-row",
          "data-active": row === activeCommandRow.value, "data-error": row.error ? "true" : undefined, onMouseenter: () => { commandIndex.value = index; }}, [
          button(h("span", {class: "search-title"}, [h("span", [h("strong", row.title), row.hint ? h("span", {class: "command-hint"}, " " + row.hint) : null]),
            row.summary ? h("span", {class: "command-summary"}, row.summary) : null]), () => chooseCommandRow(row), {
            symbol: row.command.symbol, title: row.title + " – " + row.summary, onFocus: () => { commandIndex.value = index; },
          }),
        ])) : searchHistoryIndex.value >= 0 ? h("ul", {class: "search-history", "aria-label": "Keresési előzmények"},
          searchHistory.map((term, index) => h("li", {key: term, "data-active": index === searchHistoryIndex.value}, [
            button(h("span", {class: "search-title"}, term), () => useSearchHistory(term), {
              symbol: "search", title: term, onFocus: () => { searchHistoryIndex.value = index; },
            }),
          ]))) : searchHits.value.map(hit => h("div", {key: hit.key, class: "search-row",
          "data-candidate": candidates.value.has(hit.key),
          "data-active": hit.key === activeHit.value?.key, onMouseenter: () => activateHit(hit)}, [
          button(h("span", {class: "search-title"}, hit.title), () => activateHit(hit), {
            symbol: hit.source === "Cím" ? "file" : "comment", title: hit.source + " · " + hit.title,
            "aria-label": hit.title + " (" + hit.source + ")", onFocus: () => activateHit(hit),
          }),
          h("button", {type: "button", class: "button", title: "Candidate rögzítése",
            "aria-label": "Candidate rögzítése · " + hit.title, "aria-pressed": pinnedHits.value.has(hit.key),
            onClick: () => toggleCandidate(hit)}, "☞"),
        ])),
        commandLine.value && !commandRows.value.length ? h("p", "Nincs ilyen parancs.") :
          !commandLine.value && searchQuery.value.trim() && !searchHits.value.length ? h("p", "Nincs találat.") : null,
      ]);
    }

    function themeSettings(sheet, extra = []) {
      const current = appearance.value;
      const theme = activeTheme.value;
      if (!theme) return null;
      function select(label, value, entries, change) {
        return field(label, h("select", {value, "aria-label": label, disabled: !online.value,
          onChange: event => updateItem(sheet, "appearance", change(event.target.value))},
          entries.map(([id, name]) => h("option", {value: id}, name))));
      }
      return group("Megjelenés", [
        select("Téma", theme.id, themes.map(t => [t.id,t.name]), value => {
          const next = themes.find(t => t.id === Number(value));
          return {theme: next.id, palette: next.palettes[0].id};
        }),
        select("Paletta", activePalette.value.id, theme.palettes.map(p => [p.id,p.name]),
          value => ({...current, palette: Number(value)})),
        ...extra,
      ]);
    }

    function renderCanvasInspector() {
      if (!canvasPanelOpen.value) return null;
      const sheet = board.value;
      return sidebar("Munkalap", [
        h("input", {ref: attachmentInput, type: "file", multiple: true, hidden: true,
          onChange: uploadAttachments}),
        group("Cím", [input(sheet.title, value => updateItem(sheet, "title", value), {"aria-label": "Cím", maxlength: 120})]),
        // A lap leírása (a megtekintőben a vászon alatt, GitHub-nézetben): formázva látszik, kattintásra a helyén szerkeszthető.
        group("Leírás", [h(MarkdownField, {value: sheet.text ?? "", label: "Leírás", placeholder: "Leírás hozzáadása…", source: markdownSource.value,
          justified: sheet.textJustified === true, onChange: value => updateItem(sheet, "text", value)})]),
        h("div", {class: "property-inline file-actions"}, [
          button("Megjelenés", () => { appearanceOpen.value = !appearanceOpen.value; },
            {symbol: "settings", "aria-pressed": appearanceOpen.value, title: "Téma, paletta, háttérszín, rácsköz"}),
          h("a", {class: "button log-link", href: "/" + path.split("/")[0] + "/?log&from=" + encodeURIComponent(location.pathname + location.search), title: "A projekt Logja"},
            [icon("list"), "Log", logBadge()]),
        ]),
        versionGroup(),
        canManage ? packageGroup() : null,
        h("div", {class: "property-inline file-actions"}, [button("Beillesztés – Tallózás", insertFromBrowser,
          {symbol: "folder", disabled: !online.value, title: "Már feltöltött fájl vagy weboldal beillesztése a projektből"})]),
        h("div", {class: "property-inline file-actions"}, [button(uploading.value ? "Feltöltés…" : "Fájl feltöltése", event => {
          const bounds = event.currentTarget.getBoundingClientRect();
          uploadAnchor = {clientX: bounds.left + bounds.width / 2, clientY: bounds.bottom + 12};
          attachmentInput.value?.click();
        }, {symbol: "plus", disabled: uploading.value || !online.value, title: "Fájl feltöltése"}),
          button("Mappa feltöltése", uploadFolderFromPicker, {symbol: "folder", disabled: uploading.value || !online.value,
            title: "Teljes mappa feltöltése: weboldalként (webdoboz) vagy fájlokként (új almappa a lap mappájában)"})]),
      ], true);
    }

    function renderAppearancePopup() {
      const sheet = board.value;
      if (!appearanceOpen.value || !sheet) return null;
      return h("div", {class: "inspector-column appearance-popup-column", role: "dialog", "aria-label": "Megjelenés"}, [sidebar("Megjelenés", [
        themeSettings(sheet, [
          colorPicker("Munkalap háttérszíne", sheet.background ?? 0,
            value => updateItem(sheet, "background", value), "worksheet/background", false, false, 0),
          field("Rácsköz", numeric(sheet.gridSpacing ?? 32, value => updateItem(sheet, "gridSpacing", Math.round(value)), 6, 160,
            {...controlName("Rácsköz"), step: 1, clampValue: true})),
        ]),
        h("div", {class: "property-inline file-actions"}, [button("Bezárás", () => { appearanceOpen.value = false; }, {symbol: "close", title: "Bezárás (Esc)"})]),
      ], true)]);
    }

    // Markdown szerkesztő: formázógombok nélkül, a szöveg közvetlenül szerkeszthető.
    function markdownEditor(value, change, rows = 6, label = "Text", primary = false, fit = null) {
      // `fit`: {empty, max} – üresen `empty` sor, egyébként a tartalomhoz igazodó magasság legfeljebb `max` sorig.
      // Kézi átméretezés után (inline magasság) nem igazít.
      const adjust = el => {
        if (!fit || el.style.height) return;
        if (!el.value) { el.rows = fit.empty; return; }
        el.rows = 1;
        const style = getComputedStyle(el);
        const line = parseFloat(style.lineHeight) || parseFloat(style.fontSize) * 1.4;
        const padding = parseFloat(style.paddingTop) + parseFloat(style.paddingBottom);
        el.rows = Math.max(1, Math.min(fit.max, Math.round((el.scrollHeight - padding) / line)));
      };
      return h("div", {class: "markdown-editor stack"}, [
        h("textarea", {"aria-label": label, value, maxlength: 100000, rows: fit ? (value ? fit.max : fit.empty) : rows,
          "data-object-label": primary ? "" : undefined,
          onVnodeMounted: fit ? vnode => adjust(vnode.el) : undefined,
          onInput: event => { change(event.target.value); adjust(event.target); }}),
      ]);
    }

    const alignmentPositions = [
      ["top","left","Bal felső","↖"], ["top","center","Felső közép","↑"], ["top","right","Jobb felső","↗"],
      ["middle","left","Bal oldal","←"], ["middle","center","Közép","•"], ["middle","right","Jobb oldal","→"],
      ["bottom","left","Bal alsó","↙"], ["bottom","center","Alsó közép","↓"], ["bottom","right","Jobb alsó","↘"],
    ];

    // A tulajdonságpanel a típusok képességeiből áll össze (docs/node-types.md); több kijelölt objektumnál
    // a közös képességek látszanak, és a módosítás mindegyikre érvényes.
    function nodePanels(nodes) {
      const single = nodes.length === 1 ? nodes[0] : null;
      const first = nodes[0];
      const common = nodes.map(node => traits(node.type)).reduce((a, b) => new Set([...a].filter(trait => b.has(trait))));
      const same = key => nodes.every(node => node[key] === first[key]);
      const value = (key, fallback) => same(key) ? first[key] ?? fallback : fallback;
      const change = (key, next) => {
        for (const node of nodes) {
          const current = nodeMap.value.get(node.id);
          if (current && !occupied(current.id)) current[key] = typeof next === "function" ? next(current) : next;
        }
        modified();
      };
      const color = (label, key, role, compact = true) => colorPicker(label, value(key, role), v => change(key, v),
        nodes.map(n => n.id).join(",") + "/" + key, false, compact, role);
      const mode = nodes.length && nodes.every(node => backgroundMode(node) === "free") ? "free" : "solid";
      const setBackground = (next, fill) => {
        for (const node of nodes) {
          const current = nodeMap.value.get(node.id);
          if (!current || occupied(current.id)) continue;
          current.backgroundMode = next === "solid" ? undefined : next;
          if (fill !== undefined) current.fill = fill;
        }
        modified();
      };
      const backgroundTools = () => [
        nodes.some(isImage) ? null : tool("fill", colorPicker("Háttér", value("fill", 2),
          v => setBackground("solid", v), nodes.map(n => n.id).join(",") + "/fill", false, true, 2,
          {transparent: mode === "free"})),
        // Egyetlen háttérkapcsoló: Keret nélkül (se háttér, se keret; a szöveg szabadon a vásznon). Képnél értelmetlen.
        nodes.some(isImage) ? null : tool("background-free", iconToggle("Keret nélkül", mode === "free", () => setBackground(mode === "free" ? "solid" : "free"), icon("box-free"))),
      ];
      // A vászonszín nem külön háttérmód: a paletta 0. színe (canvasSurface). A régi "canvas" mód színválasztáskor megszűnik.
      const elevation = () => tool("elevation", single ? elevationButton(single) : iconToggle("Kiemelés", nodes.every(n => n.elevated === true), () => {
        const raise = !nodes.every(n => n.elevated === true);
        change("elevated", node => { if (raise) node.parent = undefined; return raise ? true : undefined; });
      }, icon("box-elevated")));
      // Példányon nincs link (a linkes doboz előnézetes doboz, az nem lehet példány).
      const linkButton = () => single && common.has("link") && !single.link && !single.instance
        ? tool("link-add", h("button", {type: "button", class: "button option-icon link-add", ...controlName("Link hozzáadása"),
            disabled: !online.value, onClick: () => chooseLink(single)}, [icon("link")])) : null;
      const panels = [];

      if (common.has("label")) panels.push(group("Címke", [
        single ? input(single.text ?? "", v => change("text", v), {"aria-label": "Címke", "data-object-label": "", maxlength: 120}) : null,
        propertyTools(
          // Automatikus címkehely: vízszintesen, a legkevesebb vonalat tartalmazó oldalon; kézi: a megadott szögben.
          tool("label-auto", iconToggle(value("labelAuto", false) ? "Címke helye: automatikus" : "Címke helye: kézi (elforgatással)", !!value("labelAuto", false),
            () => change("labelAuto", value("labelAuto", false) ? undefined : true), icon("label-auto"))),
          tool("rotation", fieldButton("Elforgatás (fok)", {symbol: "rotate", value: value("angle", 0) + "°", disabled: !!value("labelAuto", false)}, [
            numeric(value("angle", 0), v => change("angle", v ? Math.round(v) : undefined), -360, 360, {...controlName("Elforgatás (fok)"), step: 1})]))),
      ]));

      if (common.has("file") && single) {
        const {stem, extension} = fileNameParts(single.file, isImage(single));
        panels.push(group("Fájlnév", [h("div", {class: "property-inline file-name-field"}, [
          h("input", {type: "text", "aria-label": "Fájlnév", value: stem, maxlength: 200, "data-object-label": "",
            onChange: event => {
              const name = event.target.value.trim();
              if (name === stem || !renameFile(single, name)) event.target.value = stem;
            },
            onKeydown: event => {
              if (event.key !== "Enter" || event.isComposing) return;
              event.preventDefault(); event.stopPropagation(); event.target.blur();
            }}),
          extension ? h("span", {class: "muted"}, "." + extension) : null,
        ])]));
      }

      if (common.has("text")) {
        const fontSize = fontSizeInput(value("fontSize", defaultFontSize), v => change("fontSize", v), {disabled: nodes.every(n => n.fitText)});
        const fontButton = (index, label) => tool("font-" + index, iconToggle(label, nodes.every(n => (n.font ?? 1) === index),
          () => change("font", index === 1 ? undefined : index),
          h("span", {class: "font-sample", style: {fontFamily: fontFamily(index)}}, "Aa")));
        const justified = nodes.every(n => n.justified === true);
        panels.push(group("Text", [
          single ? markdownEditor(single.text ?? "", v => change("text", v), 6, "Text", true) : null,
          // Külön ablakban: a forrás és mellette az élő GitHub-nézet tartalomjegyzékkel (`?md=`, md-window.js).
          single?.type === "box" && !single.file && !readOnly ? propertyTools(button("Szerkesztés teljes oldalon", () => openFileWindow(single, "md"),
            {symbol: "edit", disabled: !online.value, title: "Forrás és élő előnézet egymás mellett, tartalomjegyzékkel"})) : null,
          h("div", {class: "typography-tools"}, [
            h("div", {class: "typography-rows"}, [propertyTools(
              tool("autosize", iconToggle("AutoSize", nodes.every(n => n.fitText), () => change("fitText", !nodes.every(n => n.fitText) || undefined),
                optionSymbol("path", {d: "M8 3H3v5m13-5h5v5M3 16v5h5m13-5v5h-5M8 16l4-8 4 8m-6.5-3h5"}))),
              tool("font-size", fieldButton("Betűméret", {value: nodes.every(n => n.fitText) ? "A" : value("fontSize", defaultFontSize),
                disabled: nodes.every(n => n.fitText)}, [fontSize])),
              fontButton(1, "Alap betűtípus"), fontButton(2, "Második betűtípus"), fontButton(3, "Harmadik betűtípus"),
            ), propertyTools(
              tool("text-color", color("Szövegszín", "textColor", 1)),
              tool("justify", iconToggle("Sorkizárás", justified, () => change("justified", justified ? undefined : true), icon(justified ? "justify" : "text-" + value("alignment", "center")))),
              uppercaseToggle(nodes, change),
              // GitHub-nézet: a doboz szövege a .md fájldoboz nézetével (renderGitHubLabel; a szerver képén githubMarkdownSVG).
              nodes.every(n => n.type === "box") ? tool("github", iconToggle("GitHub-nézet (táblázat, kódblokk, lista a GitHub szabályai szerint)", nodes.every(n => n.github),
                () => change("github", nodes.every(n => n.github) ? undefined : true), icon("code"))) : null,
            )]),
            h("div", {class: "alignment-picker", role: "group", "aria-label": "Igazítás"},
              alignmentPositions.map(([vertical, horizontal, label, symbol]) => tool("align-" + vertical + "-" + horizontal, h("button", {
                type: "button", ...controlName(label),
                "aria-pressed": vertical === value("verticalAlignment", "middle") && horizontal === value("alignment", "center"),
                onClick: () => { change("verticalAlignment", vertical); change("alignment", horizontal); },
              }, symbol)))),
          ]),
        ]));
      }

      if (common.has("fileText") && single) {
        // (NAGYBETŰS kapcsoló: lásd uppercaseToggle)
        const key = fileTextKey(single);
        const loaded = fileTexts.value.get(key);
        const justified = single.justified === true;
        // A tartalom a vásznon, a dobozon szerkeszthető (dupla kattintás), itt nincs szövegszerkesztő.
        const editingText = textEdit.value === single.id;
        panels.push(group(single.type === "csv" ? "Megjelenítés" : "Text", [
          single.type === "csv" ? null : loaded == null ? h("p", {class: "muted"}, "Betöltés…") :
            // Nagy fájl: az oldalsávon nem szerkeszthető (minden leütés a teljes fájlt mentené és a dobozt újrarajzolná);
            // a vásznon az eleje látszik, a szerkesztés külön ablakban történik (text-editor.js).
            loaded.length > largeTextLimit && !isCommonFile(single.file) ? h("div", {class: "stack"}, [
              h("p", {class: "muted"}, "Nagy fájl (" + Math.round(loaded.length / 1024).toLocaleString("hu-HU") + " KB): a vásznon az eleje látszik."),
              button("Szerkesztés teljes oldalon", () => openFileWindow(single, markdownFile(single) ? "md" : "txt"),
                {symbol: "edit", disabled: !online.value, title: "A teljes fájl szerkesztése külön ablakban"}),
            ]) :
            isCommonFile(single.file) ? h("div", {class: "stack"}, [
              h("p", {class: "muted"}, "A közös könyvtár fájlja csak olvasható."),
              markdownFile(single) ? markdownWindowButton(single, loaded) : null,
            ]) : h("div", {class: "stack"}, [
              propertyTools(tool("edit-text", button(editingText ? "Szerkesztés vége" : "Szerkesztés a dobozon", () => editingText ? stopTextEdit() : startTextEdit(single),
                {symbol: "edit", disabled: !online.value}))),
              h("p", {class: "muted"}, "Szerkesztés: dupla kattintás a dobozon, befejezés: Esc."),
              markdownFile(single) ? markdownWindowButton(single, loaded) : null,
            ]),
          propertyTools(
            tool("font-size", fieldButton("Betűméret", {value: single.fontSize ?? 13},
              [fontSizeInput(single.fontSize ?? 13, v => change("fontSize", v))])),
            tool("text-color", color("Szövegszín", "textColor", 1)),
            single.type === "code" ? null : uppercaseToggle(nodes, change),
            single.type === "csv" ? null : fitContentButton(single),
            single.type === "text" ? tool("file-justify", iconToggle("Sorkizárás", justified, () => change("justified", justified ? undefined : true), icon("justify"))) : null,
            h("small", {class: "muted", role: "status"}, fileSaveState.value.get(single.id) ?? ""),
          ),
        ]));
      }

      if (single?.type === "csv") {
        const editing = tableEdit.value?.id === single.id;
        panels.push(group("Táblázat", [
          propertyTools(
            button(editing ? "Szerkesztés vége" : "Cellák szerkesztése", () => editing ? stopTableEdit() : startTableEdit(single), {symbol: "table-grid", disabled: !online.value}),
            fitContentButton(single),
            tool("content-fit", iconToggle("Tartalom a dobozhoz (arányos nagyítás, torzítás nélkül)", single.contentFit === true,
              () => toggleContentFit(single), icon("aspect"))),
          ),
          h("p", {class: "muted"}, "Cellák szerkesztése: dupla kattintás a táblázaton. A CSV formázás nélküli szöveges dokumentum."),
          propertyTools(button("Grafikon létrehozása", () => addChartBox(single), {symbol: "chart", disabled: !online.value})),
        ]));
      }

      if (common.has("table") && single) {
        tableTick.value;
        const doc = tableOf(single);
        const editing = tableEdit.value?.id === single.id;
        panels.push(group("Táblázat", [
          doc ? propertyTools(tool("table-name", fieldButton("Táblázat neve", {symbol: "edit"}, [
              h("input", {class: "input", "aria-label": "Táblázat neve", placeholder: "Táblázat neve", value: doc.name ?? "",
                onChange: e => modifyTable(single, next => { next.name = e.target.value.trim() || undefined; })})]))) : h("p", {class: "muted"}, "Betöltés…"),
          propertyTools(
            button(editing ? "Szerkesztés vége" : "Cellák szerkesztése", () => editing ? stopTableEdit() : startTableEdit(single), {symbol: "table-grid", disabled: !doc}),
            iconToggle("Fejlécsor rögzítése", (doc?.header?.rows ?? 0) > 0,
              () => modifyTable(single, next => { next.header = (next.header?.rows ?? 0) > 0 ? undefined : {rows: 1, cols: 0}; }), icon("heading")),
            iconToggle("Alaprács", doc?.grid !== false, () => modifyTable(single, next => { next.grid = next.grid === false; }), icon("table-grid")),
            tool("font-size", fieldButton("Betűméret", {value: single.fontSize ?? 13},
              [fontSizeInput(single.fontSize ?? 13, v => change("fontSize", v))])),
            fitContentButton(single),
            tool("content-fit", iconToggle("Tartalom a dobozhoz (arányos nagyítás, torzítás nélkül)", single.contentFit === true,
              () => toggleContentFit(single), icon("aspect"))),
          ),
          editing ? tableToolbar(h, tableEdit.value.editor, {icon}) : h("p", {class: "muted"}, "Cellák szerkesztése: dupla kattintás a táblázaton."),
          propertyTools(button("Grafikon létrehozása", () => addChartBox(single), {symbol: "chart", disabled: !online.value})),
          propertyTools(
            button("Tartalom cseréje fájlból…", () => transfer(() => reimportTable(single)), {symbol: "restore", disabled: !online.value || !!occupied(single.id)}),
            tool("table-csv", button("", () => {
              const link = document.createElement("a");
              link.href = exportURL(fileSheet(path, single.file), single.file.asset, "csv"); link.download = "";
              document.body.append(link); link.click(); link.remove();
            }, {class: "button option-icon", symbol: "download", ...controlName("Letöltés CSV-ként")})),
            h("small", {class: "muted", role: "status"}, fileSaveState.value.get(single.id) ?? ""),
          ),
        ]));
      }

      if (single?.structure) {
        const status = structureStatus.value.get(single.id), source = structureSource(single);
        const schema = single.structure.kind === "schema";
        const readOnly = source && /\.swift$/i.test(source.file?.filename ?? "");
        const invalid = structureProblemCounts.get(single.id);
        const note = !source ? "Köss be egy .json vagy .swift fájlt." : status?.error
          ?? (invalid ? invalid + " helyen nem felel meg a sémának (a jelölt dobozok fölé állva látszik az ok)." : null)
          ?? (readOnly ? "A .swift forrás csak olvasható: a dobozok szerkesztése nem íródik vissza (a forrás következő változásakor felülíródik)." : null)
          ?? (status?.truncated ? "A forrás túl nagy, csak az első " + status.count + " elem látszik; a dobozok változása nem íródik vissza." : "");
        panels.push(group("Doboz-konténer", [
          propertyTools(
            tool("structure-regenerate", button("Újragenerálás a forrásból" + (note ? " · " + note : ""), () => transfer(() => regenerateStructure(single.id, true)),
              {symbol: "restore", title: note || undefined, disabled: !online.value || !source, class: ["button", note ? "danger" : null]})),
            tool("structure-detach", button("Leválasztás a forrásról (a dobozok maradnak)", () => detachStructure(single),
              {symbol: "unlink", disabled: !online.value})),
            tool("structure-auto", button("Automatikus elrendezés (a kézi szélességek törlése)", () => resetStructureLayout(single),
              {symbol: "fit-objects", disabled: !online.value || !source})),
            // JSON Schema: a forrás séma-nézete (típusok, szabálysor, kötelező / elhagyható) vagy a nyers JSON.
            schema || (source && isSchemaFile(source)) ? tool("structure-schema", iconToggle("Séma-nézet (típusok és szabályok; a név, a típus, a ? és az enum-értékek visszaíródnak)", schema,
              () => transfer(() => setStructureKind(single, schema ? null : "schema")), optionSymbol("path", {d: "M7 4H5v16h2M17 4h2v16h-2M9 9h6M9 12h6M9 15h4"}))) : null,
          ),
          note ? h("p", {class: "muted", role: "status"}, note) : null,
        ]));
      }
      // Összecsukás: struktúrán belüli konténer (vagy a struktúra maga); csak a neve és az összegzés látszik.
      if (single?.type === "box" && (containerIDs.value.has(single.id) || single.collapsed) && structureRootOf(single)) {
        panels.push(group("Struktúra", [propertyTools(tool("structure-collapse", iconToggle(single.collapsed ? "Kibontás" : "Összecsukás (csak a név és az összegzés látszik)",
          !!single.collapsed, () => toggleCollapse(single), icon(single.collapsed ? "plus" : "minus"), !online.value)))]));
      }
      // Struktúrán belüli konténer: tömb ([]) vagy objektum ({}); jelző nélküli konténerből .json fájl menthető.
      if (single?.type === "box" && single.list != null) {
        panels.push(group("Struktúra", [propertyTools(tool("structure-list", iconToggle(single.list ? "Tömb ([]) – váltás objektumra ({})" : "Objektum ({}) – váltás tömbre ([])",
          single.list, () => change("list", !single.list), icon("list"), !online.value)))]));
      }
      if (single?.type === "box" && !single.structure && containerIDs.value.has(single.id)) {
        panels.push(group("Struktúra", [propertyTools(tool("structure-save", button("Mentés .json fájlba (kétirányú kapcsolattal)",
          () => transfer(() => saveStructureAs(single)), {symbol: "structure", disabled: !online.value})))]));
      }

      if (single?.type === "chart") {
        const chart = single.chart ?? {kind: "bar"}, module = chartModule.value;
        if (!module) loadChartModule();
        const source = chartSource(single);
        const rows = source ? chartRows(source) : undefined;
        const data = rows && module ? module.chartData(rows, chart) : null;
        const update = patch => {
          const next = {...chart, ...patch};
          for (const key of Object.keys(next)) if (next[key] === undefined) delete next[key];
          change("chart", next);
        };
        const kinds = module?.chartKinds ?? {bar: "Oszlop", line: "Vonal", pie: "Kör", scatter: "Pont"};
        const picker = (label, value, entries, pick) => field(label, h("select", {value, "aria-label": label, disabled: !online.value,
          onChange: event => pick(event.target.value)}, entries.map(([id, name]) => h("option", {value: id}, name))));
        const scatter = chart.kind === "scatter", pie = chart.kind === "pie";
        const numericColumns = data?.columns.filter(column => column.numeric && column.index !== data.labelColumn) ?? [];
        const limitReached = data && data.valueColumns.length >= (pie ? 1 : scatter ? 3 : module.maximumSeries);
        const sourceNote = source ? h("p", {class: "muted"}, "Forrás: " + nodeName(source))
          : h("p", {class: "muted"}, "Nincs bekötött táblázat. Húzz vonalat egy táblázatból vagy CSV-ből a grafikonra (Ctrl+húzás).");
        const labelName = scatter ? "X tengely" : pie ? "Szeletek neve" : "Kategóriák";
        panels.push(group("Grafikon", [propertyTools(
          // A sorozatok kiosztása típusonként más (kör: egy, pont: szám az x tengelyen), ezért váltáskor újra automatikus.
          tool("chart-type", fieldButton("Grafikon típusa", {symbol: "chart", value: kinds[chart.kind] ?? chart.kind}, [
            picker("Típus", chart.kind, Object.entries(kinds).map(([id, name]) => [id, name + "diagram"]),
              kind => change("chart", {kind, ...(chart.header === false ? {header: false} : {})})),
            sourceNote,
            source && !data ? h("p", {class: "muted"}, rows === null ? "A táblázat nem olvasható." : "Betöltés…") : null])),
          data ? tool("chart-labels", fieldButton(labelName, {symbol: "list"}, [picker(labelName, chart.labels == null ? "auto" : String(chart.labels), [
            ["auto", "Automatikus" + (data.labelColumn != null && chart.labels == null ? " (" + data.columns[data.labelColumn].name + ")" : "")],
            ...(scatter ? [] : [["-1", "Sorszám"]]),
            ...data.columns.filter(column => column.used && (!scatter || column.numeric)).map(column => [String(column.index), column.name]),
          ], value => update({labels: value === "auto" ? undefined : Number(value), values: undefined})), sourceNote])) : null,
          data ? tool("chart-values", fieldButton(pie ? "Értékek" : "Értékoszlopok", {symbol: "table-grid"}, [h("div", {class: "chart-columns", role: "group", "aria-label": "Értékoszlopok"}, [
            h("span", pie ? "Értékek" : "Értékoszlopok"),
            numericColumns.length ? numericColumns.map(column => {
              const on = data.valueColumns.includes(column.index);
              return h("label", {class: "check"}, [
                h("input", {type: pie ? "radio" : "checkbox", checked: on, disabled: !online.value || (!on && limitReached && !pie),
                  onChange: () => {
                    const next = pie ? [column.index]
                      : on ? data.valueColumns.filter(index => index !== column.index) : [...data.valueColumns, column.index].sort((a, b) => a - b);
                    update({values: next.length ? next : undefined});
                  }}),
                h("span", column.name),
              ]);
            }) : h("small", {class: "muted"}, "Nincs számoszlop."),
          ]), data?.truncated ? h("p", {class: "muted"}, "A grafikon a táblázat elejét mutatja (" + data.labels.length + " sor).") : null])) : null,
          source ? tool("chart-header", iconToggle("Az első sor fejléc", chart.header !== false,
            () => update({header: chart.header !== false ? false : undefined}), icon("heading"), !online.value)) : null,
        )]));
      }

      // Megjegyzés: mindig látszik (első 3 sora), középre zárva – nincs elrejtés, igazítás és NAGYBETŰS kapcsoló.
      if (common.has("comment") && single) panels.push(group("Text", [markdownEditor(single.text ?? "", v => change("text", v), 3, "Text")]));


      // Kép: „Eredeti arány” (a levágott/torzított kép visszaáll a kép arányára, a nagyobbik oldal marad) és
      // „Eredeti méret” (a doboz a kép pixelmérete, 1 egység = 1 CSS-pixel a 0-s szinten, legfeljebb 4096 × 4096).
      const imageSizeButtons = () => {
        if (!single || !isImage(single)) return [];
        imageLoads.value;
        const natural = naturalSize(single);
        const fit = (w, h) => {
          const scale = Math.min(1, 4096 / w, 4096 / h, natural.width / w, natural.height / h);
          w *= scale; h *= scale;
          const grow = Math.max(1, 64 / w, 40 / h);
          return {width: Math.round(Math.min(4096, w * grow)), height: Math.round(Math.min(4096, h * grow))};
        };

        const original = natural ? fit(natural.width, natural.height) : null;
        // Az arány a doboz nagyobbik oldalát tartja meg, a másik oldal igazodik.
        const ratio = !natural ? null : single.width >= single.height
          ? fit(single.width, single.width * natural.height / natural.width)
          : fit(single.height * natural.width / natural.height, single.height);
        const matches = size => Math.abs(single.width - size.width) <= 1 && Math.abs(single.height - size.height) <= 1;
        const apply = size => change("width", node => { node.height = size.height; return size.width; });
        const sizeButton = (label, symbol, size, disabled) => h("button", {type: "button", class: "button option-icon", ...controlName(label),
          disabled: !size || disabled, onClick: () => apply(size)}, [icon(symbol)]);
        return [
          tool("image-ratio", sizeButton("Eredeti arány", "aspect", ratio, ratio && (matches(ratio) || Math.abs(single.width / single.height - natural.width / natural.height) < .01))),
          tool("image-size", sizeButton("Eredeti méret", "fit", original, original && matches(original))),
        ];
      };
      if (common.has("shape")) panels.push(group("Doboz", [
        optionPicker("Forma", shapes, value("shape", null), v => change("shape", v), shapeSymbol, "shape"),
        optionPicker("Animáció", boxAnimations, value("animation", "none") ?? "none", v => change("animation", v === "none" ? undefined : v), v => icon("box-" + v), "animation"),
        h("div", {class: "property-options property-tools box-effect-options"}, [
          ...backgroundTools(), elevation(),
          single && containerIDs.value.has(single.id) ? tool("lock", iconToggle("Tartalom rögzítése", !!single.locked,
            () => change("locked", single.locked ? undefined : true), icon(single.locked ? "lock" : "unlock"))) : null,
          single && containerIDs.value.has(single.id) ? tool("text-flow", iconToggle("Szöveg körbefuttatása a tartalom körül", single.textFlow !== false,
            () => change("textFlow", single.textFlow !== false ? false : undefined), icon("grid"))) : null,
          linkButton(),
        ]),
      ]));
      else if (common.has("surface")) {
        // Kép és előnézetes doboz: keret ki/be és vastagsága; a szín a keret és a buboréksúgó színe.
        // Szövegfájl és táblázat: nincs keretkapcsoló (keret nélkül: a Keret nélkül gomb).
        const framed = nodes.every(framedType), textFiles = nodes.every(isTextFile);
        const framing = nodes.every(hasFrame);
        const frameTools = textFiles ? [
          // A táblázatnak nincs Text panelje, a szövegszíne itt állítható.
          common.has("fileText") ? null : tool("text-color", color("Szövegszín", "textColor", 1)),
        ] : framed ? [
          tool("frame", iconToggle(framing ? "Keret: be" : "Keret: ki", framing,
            () => change("frame", node => isImage(node) ? (framing ? undefined : true) : (framing ? false : undefined)), icon("box-empty"))),
          tool("frame-width", fieldButton("Keret vastagsága", {value: value("frameWidth", boxFrameWidth), disabled: !framing}, [
            numeric(value("frameWidth", boxFrameWidth), v => change("frameWidth", v === boxFrameWidth ? undefined : v), .5, 32,
              {...controlName("Keret vastagsága"), step: .5, clampValue: true, disabled: !framing})])),
        ] : [];
        panels.push(group("Megjelenés", [
          h("div", {class: "property-options property-tools box-effect-options"}, [
            ...(nodes.some(isImage) ? [tool("fill", colorPicker("Szín (keret, súgó; a 0. szín: vászonszínű háttér)", value("fill", 2),
              v => setBackground(mode, v), nodes.map(n => n.id).join(",") + "/fill", false, true, 2))] : backgroundTools()),
            ...frameTools, elevation(), ...imageSizeButtons(), linkButton()]),
        ]));
      }

      if (common.has("diameter")) panels.push(group("Megjelenés", [
        optionPicker("Méret", junctionSizes, value("width", null) == null ? null : String(value("width", null)),
          v => change("width", node => { node.height = Number(v); return Number(v); }), junctionSizeSymbol, "junctionSize"),
        propertyTools(color("Szín", "fill", 2)),
      ]));

      if (single?.file && !isCommonFile(single.file)) panels.push(h("fieldset", {class: "property-group stack link-group"}, [
        h("legend", [h("span", "Hozzáférés")]),
        h("div", {class: "link-row link-actions"}, [
          tool("file-public", iconToggle(single.webPublic ? "Publikus: bárki letöltheti" : "Publikus: ki", !!single.webPublic,
            () => toggleFilePublic(single), icon("butterfly"), !online.value)),
        ]),
      ]));

      if (single?.link) {
        const destination = linkDestination(single.link);
        const kindLabel = single.link.kind === "web" ? "Weboldal" : linkKinds.find(([kind]) => kind === single.link.kind)?.[1] ?? "Link";
        // A Link csoport mindig legfelül áll.
        panels.unshift(h("fieldset", {class: "property-group stack link-group"}, [
          h("legend", [h("span", "Link · " + kindLabel)]),
          h("div", {class: "link-row"}, [
            single.link.kind === "web" ? tool("web-name", fieldButton("Weboldal neve (a mappa is átnevezve)", {symbol: "edit"}, [h("input", {"aria-label": "Weboldal neve (a mappa is átnevezve)", value: linkCaption(single.link), maxlength: 80,
                onChange: event => {
                  const field = event.target, name = field.value.trim(), previous = linkCaption(single.link);
                  if (name === previous) return;
                  transfer(async () => {
                    try {
                      const response = await fetch("/api/web-rename/" + path, {method: "POST",
                        headers: {"Content-Type": "application/json", "X-CSRF-Token": csrf},
                        body: JSON.stringify({reference: single.link.target, name})});
                      const result = await response.json().catch(() => ({}));
                      if (!response.ok) throw Error(result.reason || "Az átnevezés sikertelen.");
                      // Minden doboz ezen a lapon, amely erre a mappára mutat, az új nevet kapja.
                      const old = single.link.target;
                      for (const item of board.value.nodes) if (item.link?.kind === "web" && item.link.target === old && !occupied(item.id)) {
                        item.link = {kind: "web", target: result.reference};
                      }
                      modified();
                      // A többi lapon a más által kijelölt doboz kimaradt (a régi néven maradt): mint lomtárba tételnél.
                      if (result.failed?.length) problem.value = "Ezeken a lapokon nem sikerült módosítani (valaki szerkeszti a dobozt): " + result.failed.join(", ");
                    } catch (error) { field.value = previous; throw error; }
                  });
                }})])) : tool("link-target", fieldButton("Link célja", {symbol: "link"}, [h("input", {"aria-label": "Link célja", value: single.link.target, maxlength: 2048,
                onChange: event => {
                  const raw = event.target.value.trim();
                  const target = single.link.kind === "url" ? externalURL(raw) : worksheetLink(raw, folder)?.kind === "worksheet" ? raw : null;
                  if (!target) { problem.value = "Érvénytelen hivatkozás."; event.target.value = single.link.target; return; }
                  change("link", {kind: single.link.kind, target});
                }})])),
            destination ? tool("link-open", button("", () => followBoxLink(destination), {symbol: single.link.kind === "url" ? "website" : "jump", class: "button option-icon", ...controlName("Megnyitás")})) : null,
          ]),
          // Második sor: a többi gomb.
          h("div", {class: "link-row link-actions"}, [
            // Munkalap- és külső link: előnézet megjelenítése be/ki (kikapcsolva a szöveg látszik). A .web doboz képét
            // mindig a böngésző készíti (vagy a pillanatkép adja), ott nincs kapcsoló.
            single.link.kind !== "web" ? tool("link-preview", iconToggle(single.staticPreview ? "Előnézet: ki (a szöveg látszik)" : "Előnézet: be",
              !single.staticPreview, () => change("staticPreview", single.staticPreview ? undefined : true), icon("camera"))) : null,
            // Publikus jog: a gyors eszközökben a Törlés mellett áll (quick-tools.json).
            single.link.kind === "web" ? tool("link-public", iconToggle(single.webPublic ? "Publikus: bárki megnézheti" : "Publikus: ki",
              !!single.webPublic, () => toggleWebPublic(single), icon("butterfly"), !online.value)) : null,
            // .web JavaScriptje és külső elérése (CDN, betű, kép): jóváhagyva (működik) / jóváhagyásra vár; jóváhagyni csak
            // adminisztrátor tud.
            single.link.kind === "web" && single.webScripts ? tool("web-scripts", iconToggle(single.webScripts === "approved"
              ? "JavaScript és külső elérés: jóváhagyva" : mount.dataset.role === "admin" ? "JavaScript és külső elérés: jóváhagyásra vár – jóváhagyás"
              : "JavaScript és külső elérés: adminisztrátori jóváhagyásra vár, addig nem működik",
              single.webScripts === "approved", () => approveScripts(single), icon("code"),
              single.webScripts === "approved" || mount.dataset.role !== "admin" || !online.value)) : null,
            // .web tartalmának frissítése (ZIP / mappa: teljes csere, fájlok: összefésülés); csak kezelési joggal.
            single.link.kind === "web" ? tool("web-update", button("", () => refreshWeb(single), {symbol: "upload", class: "button option-icon",
              ...controlName("Weboldal frissítése (ZIP, mappa vagy fájlok)"), disabled: !canManage || !online.value || webUpdating.value})) : null,
            // .web: oldalnagyítás, élő módban újratöltés, módváltás.
            // Oldalnagyítás (25–200%): az oldal a doboz méreténél ennyiszer kisebb / nagyobb nézetablakot kap.
            single.link.kind === "web" ? tool("web-scale", fieldButton("Oldalnagyítás (%)", {value: Math.round(webScaleOf(single) * 100)}, [
              numeric(Math.round(webScaleOf(single) * 100), v => change("webScale", v === 100 ? undefined : v / 100), 25, 200,
                {...controlName("Oldalnagyítás (%)"), step: 5, clampValue: true})])) : null,
            // Újratöltés (a böngészők ikonjával): az oldal a kezdőlapjáról újra betöltődik (az iframe címe újra beállítva).
            liveWebNode(single) ? tool("web-reload", button("", () => webFrames.reload(single.id, true), {symbol: "reload", class: "button option-icon", ...controlName("Újratöltés"), disabled: !liveStates.has(single.id)})) : null,
            // Mód váltása: a gomb a cél módot mutatja. Aktív (élő) dobozon kép ikon – a betöltött oldalról kép készül, és a
            // doboz passzív lesz; passzív dobozon lejátszás ikon – vissza élő weboldalra. A kép nélküli passzív doboz képe magától készül.
            single.link.kind !== "web" ? null : single.webView === "live"
              ? tool("web-snapshot", button("", () => { menu.value = null; makePlain(single); }, {symbol: "painting", class: "button option-icon", ...controlName("Passive (kép) módra váltás"),
                disabled: liveStates.get(single.id) !== "ready" || plainBusy.value || !online.value}))
              : tool("web-snapshot", button("", () => { menu.value = null; change("webView", "live"); }, {symbol: "play", class: "button option-icon", ...controlName("Live módra váltás")})),
            // .web dobozon nincs külön linktörlés: a doboz törlése kérdezi meg, hogy a weboldal mappája is menjen-e.
            single.link.kind !== "web" ? tool("link-remove", h("button", {type: "button", class: "button option-icon link-remove", ...controlName("Link törlése"),
              onClick: () => removeLink(single)}, [icon("close")])) : null,
          ]),
        ]));
      }
      return panels;
    }

    function edgePanels(edges) {
      const single = edges.length === 1 ? edges[0] : null;
      const first = edges[0];
      const same = key => edges.every(edge => edge[key] === first[key]);
      const value = (key, fallback) => same(key) ? first[key] ?? fallback : fallback;
      const change = (key, next) => { for (const edge of edges) edge[key] = typeof next === "function" ? next(edge) : next; modified(); };
      const paint = edgePaint(first);
      const all = (key, fallback) => edges.every(edge => (edge[key] ?? fallback) === true);
      return [
        group("Vonal", [
          single ? input(single.label || "", v => change("label", v), {...controlName("Címke"), "data-object-label": "", maxlength: 120}) : null,
          // Horgony (a vég az élő weboldal egy eleméhez kötött) vagy szabad hely a dobozon belül: a gomb leválasztja,
          // a vég a doboz széléhez kötődik.
          ...(single ? [["source", "kezdet", edgeEndpoint(single, "source")], ["target", "vég", single.target]].filter(([, , point]) => point.anchor || point.at).map(([end, label, point]) =>
            tool("anchor-" + end, iconToggle(contentAnchor(point.anchor) ? "Hely a görgethető tartalomban (" + label + ") – leválasztás"
              : point.anchor
              ? "Horgony (" + label + "): " + (point.anchor.length > 40 ? "…" + point.anchor.slice(-39) : point.anchor)
                + (point.at ? ", " + point.at.map(value => Math.round(value * 100) + "%").join(" · ") : "") + " – leválasztás"
              : "Rögzített pont (" + label + "): " + point.at.map(value => Math.round(value * 100) + "%").join(" · ") + " – leválasztás", true,
              () => { setEndpoint(single, end, {node: edgeEndpoint(single, end).node}); modified(); }, icon("unlink")))) : []),
          propertyTools(
            tool("line-color", colorPicker("Vonal színe", value("color", 3), v => change("color", v), edges.map(e => e.id).join(",") + "/line", false, true, 3)),
            // Vonalméret: három méret, a vastagságukat a téma szorzói adják (geometry.js edgePaint). A régi egyedi
            // vastagság a választáskor törlődik.
            optionPicker("Vonalméret", lineSizes, edges.every(edge => lineSize(edge) === lineSize(first)) ? String(lineSize(first)) : null,
              v => { change("width", undefined); change("size", Number(v) === 1 ? undefined : Number(v)); }, lineSizeSymbol, "lineSize"),
          ),
        ]),
        group("Vonaltípus", [optionPicker("Vonaltípus", lineTypes, value("type", "straight"), v => {
          // Töréspont és kézi jel csak vezetett vonalon van: más típusra váltva törlődnek.
          if (!isRoutedType(v)) for (const edge of edges) { delete edge.via; delete edge.viaAt; delete edge.route; delete edge.hops; }
          if (v !== "circuit") for (const edge of edges) delete edge.cuts;
          change("type", v);
        }, lineTypeSymbol, "lineType"),
        ]),
        group("Megjelenés", [h("div", {class: "property-options line-appearance-options"}, [
          optionPicker("Megjelenés", lineAppearances, value("appearance", "plain"), v => change("appearance", v), lineAppearanceSymbol, "lineAppearance"),
          // A felirat alapból a vonalban áll (a vonal a helyén megszakad); a kapcsoló a vonal fölé teszi.
          tool("label-above", iconToggle("Felirat a vonal fölött", edges.every(edge => !edge.labelInLine),
            () => change("labelInLine", edges.every(edge => !edge.labelInLine) ? true : undefined), icon("wire-label-above"))),
          // Vízszintes felirat a vonal közepén, a vonal a felirat helyén megszakad (nem követi a vonal irányát; csak a
          // Shift+Enter tör sort).
          tool("label-flat", iconToggle("Felirat vízszintesen a vonal közepén", all("labelFlat", false), () => change("labelFlat", all("labelFlat", false) ? undefined : true), icon("wire-label-flat"))),
          tool("line-animation", iconToggle("Animáció bekapcsolása", all("animated", false), () => change("animated", !all("animated", false)), icon("play"))),
        ])]),
        group("Végpontok", [h("div", {class: "property-options property-tools endpoint-tools"}, [
          // Adatvonal (táblázat ↔ grafikon): a végein félkorong áll, nyíl nem választható.
          ...(edges.every(dataLink) ? [h("small", {class: "muted"}, "Adatvonal")] : [
            tool("arrow-start", iconToggle("Nyíl a vonal elején", all("startArrow", false), () => change("startArrow", !all("startArrow", false)), icon("left"))),
            tool("arrow-end", iconToggle("Nyíl a vonal végén", all("endArrow", true), () => change("endArrow", !all("endArrow", true)), icon("right"))),
          ]),
          single ? h("span", {class: "endpoint-actions"}, endpointActions(single, true)) : null,
        ])]),
      ];
    }

    const topRow = mount.closest?.(".editor-root")?.querySelector(".worksheet-nav");
    function renderHeader() {
      // Olvasóként nincs visszavonás / újra, helyette a „Csak olvasható” jelzés.
      if (readOnly) return h("span", {class: "worksheet-readonly", role: "status", title: "Ezt a lapot csak olvashatod: nem módosíthatod."}, [icon("lock"), "Csak olvasható"]);
      const historyButton = (label, symbol, forward, available) =>
        headerButton(() => replay(forward), {title: label, "aria-label": label,
          symbol, disabled: !available || !online.value || !!gesture.value,
          class: {"gesture-disabled": available && online.value && !!gesture.value},
        });
      const controls = [
          historyButton("Visszavonás", "undo", false, undo.value.length || fieldChanged),
          historyButton("Újra", "redo", true, redo.value.length),
      ];
      return h("div", {class: "worksheet-history"}, controls);
    }

    // Az elemenkénti jelzők összesítője (lásd nodeUi). A közös állapot bármely változására lefut, de olcsó (elemenként
    // néhány összehasonlítás, virtuális DOM nélkül), és csak a megváltozott kulcsokat írja, így csak azok rajzolódnak újra.
    const noPeers = [];
    function applyUi(store, next) {
      const current = toRaw(store);
      for (const id of [...current.keys()]) if (!next.has(id)) store.delete(id);
      for (const [id, record] of next) {
        const old = current.get(id);
        let same = !!old;
        if (same) for (const key in record) if (record[key] !== old[key]) { same = false; break; }
        if (!same) store.set(id, markRaw(record));
      }
    }
    function syncUi() {
      const drag = gesture.value, item = selected.value, group = batch.value;
      const byNode = new Map(), byEdge = new Map();
      for (const peer of peers.value) {
        if (peer.node) byNode.set(peer.node, [...(byNode.get(peer.node) ?? noPeers), peer]);
        if (peer.edge) byEdge.set(peer.edge, [...(byEdge.get(peer.edge) ?? noPeers), peer]);
      }
      const snap = preview.value?.target ?? junctionTarget.value;
      const found = candidates.value, editing = editingObject.value, containers = containerIDs.value;
      // Cellaszerkesztés közben a doboz nem kapja meg a saját kijelölés (lekerekített, vastag) keretét.
      const gridEditing = tableEdit.value?.id, texting = textEdit.value;
      const drops = containerDropTargets.value, resize = resizeTarget.value, moving = motions.value;
      const peerDragged = peerDraggedEdges.value, sharedWires = grabWires.value, grabbed = grabHolders.value;
      // Más többes kijelölése (dobozok, vonalak) és fogott vonala: a kijelölő színével jelölve.
      const {nodes: groupNodes, edges: heldEdges} = selectionHolders.value;
      // Más húzott csoportjának tagjai a fogó színével jelölve (300 tagig: nagyobb csoportnál a jelölés rajza drága).
      const marked = grabbed.size > 0 && grabbed.size <= 300;
      const members = drag?.type === "batch" ? drag.members : null;
      // A megfogott doboz a foglalás megérkezéséig is kijelöltnek látszik (claimGesture).
      const claiming = pendingClaim.value;
      // A mozdulattal éppen mozgó dobozok (kijelölt csoport, illetve egy doboz / konténer a tartalmával).
      const movingNodes = !drag?.moved ? null : members ?? (drag.group ? new Set(drag.group.map(member => member.id)) : null);
      const index = nodeIndex = nodeMap.value;
      const peerShifted = id => sharedWires.size > 0 && sharedWires.has(id) && moving.has(sharedWires.get(id));
      const nodes = new Map(), edges = new Map();
      for (const node of sceneNodes.value) {
        const id = node.id, present = byNode.get(id) ?? noPeers;
        const selectors = present.length ? present.filter(p => !p.mine || (item?.kind === "node" && item.id === id)) : noPeers;
        const owner = selectors.find(p => !p.viewing) ?? selectors[0];
        const grouper = groupNodes.size ? groupNodes.get(id) : undefined;
        const peer = selectors.find(p => !p.mine && !p.viewing) ?? selectors.find(p => !p.mine) ?? (marked ? grabbed.get(id) : undefined) ?? grouper;
        nodes.set(id, {
          node: toRaw(node), claimed: !!owner || (marked && grabbed.has(id)) || !!grouper, peerColor: peer?.color ?? null,
          // Olvasóként a kijelölés csak helyi (nincs foglalás), ezért a saját kijelölés a `selected`-ből jön.
          own: id !== gridEditing && (claiming === id || selectors.some(p => p.mine) || (readOnly && item?.kind === "node" && item.id === id) || !!group?.nodes.has(id)),
          occupied: present.some(p => !p.mine && !p.viewing && !p.idle) || (marked && grabbed.has(id)) || !!grouper,
          snap: snap === id, candidate: found.has("node/" + id), editing: editing === id, texting: texting === id,
          container: containers.has(id), drop: drops.has(id), resize: resize === id,
          single: !group && item?.kind === "node" && item.id === id && held.value === id,
          textDrag: drag?.type === "text" && drag.nodeID === id, resizing: drag?.type === "resize" && drag.nodeID === id,
          batch: !!members?.has(id),
          shifted: !!members?.has(id) || (moving.size > 0 && !!motionFor(node, index, moving)),
        });
      }
      for (const edge of sceneEdges.value) {
        const id = edge.id;
        edges.set(id, {
          edge: toRaw(edge), mine: item?.id === id && (item.kind === "edge" || item.kind === "endpoint"),
          local: !!group?.edges.has(id),
          peerColor: byEdge.get(id)?.find(p => !p.mine)?.color ?? (heldEdges.size ? heldEdges.get(id)?.color : null) ?? null,
          candidate: found.has("edge/" + id), editing: editing === id,
          dragged: drag?.edgeID === id || (!!members && !!group?.edges.has(id)) || peerDragged.has(id) || peerShifted(id),
          // A vonal egy éppen húzott dobozhoz kötött (vagy maga mozog): a rajza egyszerűsödik (lásd renderEdge).
          // A csoporton belüli vonal (mindkét vége a mozgó dobozok között) nem „mozgó”: az eleme a dobozokkal közös
          // eltolást kap (moveGroupLive, batchShift), a rajza nem változik. Mozgóként a mozdulat elején a mozgó vonalak
          // rétegébe költözött volna (új komponens vonalanként), és a fogantyúi is újrarajzolódtak volna: 150 dobozos
          // konténernél 141 vonal, Safariban az indulás képkockájában ~50 ms JS (2026-12-08). Csak Safariban (más motorban):
          // Chrome-ban a nagy vonalrétegben eltolt elemek után az elengedés lassabb lett (p1000 konténer: 86 → 110–135 ms),
          // ott a mozgó réteg marad. Kapcsoló: tnPerf.interiorStill (true / false).
          moving: perfOptions.movingWires !== false && (drag?.edgeID === id || (!!members && !!group?.edges.has(id)) || peerDragged.has(id) || peerShifted(id)) || (!!movingNodes && (movingNodes.has(edge.source) || movingNodes.has(edge.target?.node))
            && !(interiorStill && movingNodes.has(edge.source) && movingNodes.has(edge.target?.node) && !edge.sourceAnchor && !edge.target?.anchor)),
        });
      }
      applyUi(nodeUi, nodes);
      applyUi(edgeUi, edges);
      const motion = new Map(), shifts = new Map();
      // A saját kijelölt dobozokhoz kötött vonalak a felső rétegbe (a horgonyos, .web elemhez kötött vonal kivételével).
      const owned = new Set();
      for (const [id, {own}] of nodes) if (own) owned.add(id);
      let lifted = 0;
      for (const [id, entry] of edges) {
        const edge = entry.edge;
        const attached = owned.size > 0 && lifted < raisedLimit && (owned.has(edge.source) || owned.has(edge.target?.node)) && !edge.sourceAnchor && !edge.target?.anchor;
        if (attached) lifted++;
        const {moving, dragged, mine} = entry, raised = mine || attached;
        if (moving || dragged || raised) motion.set(id, {moving, dragged, raised});
      }
      for (const [id, {shifted}] of nodes) if (shifted) shifts.set(id, {shifted});
      applyUi(edgeMotion, motion);
      applyUi(nodeShift, shifts);
    }
    watchEffect(() => timed("syncUi", syncUi));
    watch(() => perfOptions.shield ? dragCursor() : undefined, cursor => {
      if (capturing?.style && capturing !== canvas.value) capturing.style.cursor = cursor ?? "";
      if (!cursor) capturing = null;
    });
    // A nagyítási lépcső CSS-változóban: a fogantyúk és a vonalak találati szélessége ebből számol (app.css),
    // így lépcsőváltáskor egyetlen stílusérték változik, nem rajzolódik újra minden vonal.
    // A CSS-rács a rögzített nézetet, a rácsbeállításokat és a méretet követi (mozdulat közben a previewView frissíti).
    watchEffect(() => { size.value; gridSpacing.value; gridColor.value; graphics.value; gridVisible.value; gridHoles.value; plainBackground.value; darkBoard(); applyGrid(pendingView ?? view.value); }, {flush: "post"});
    // Szöveges képernyő (NCurses téma): az egész oldal (fejléc, panelek, menük, mezők) DOS / ncurses megjelenése az app.css
    // `:root[data-terminal]` szabályaiból. A színek a palettából: 0 asztal (mezők), 2 ablak (panelek, fejléc), 5 kurzorsáv
    // (rámutatás, bekapcsolt gomb), 4 kiemelés; a betű a téma első betűtípusa. Témaváltáskor csak ez a néhány változó íródik.
    watchEffect(() => {
      const root = document.documentElement, names = ["--tui-desk", "--tui-desk-ink", "--tui-face", "--tui-face-ink", "--tui-bar", "--tui-bar-ink", "--tui-hi", "--tui-font"];
      if (!terminal() || !activePalette.value) {
        if (root.hasAttribute("data-terminal")) { root.removeAttribute("data-terminal"); for (const name of names) root.style.removeProperty(name); }
        return;
      }
      const inks = [paint(1, 1, "dark"), paint(1, 1, "light")];
      const readable = back => inks.map(color => [color, contrastRatio(color, back) ?? 0]).sort((a, b) => b[1] - a[1])[0][0];
      const desk = paint(0, 0), face = paint(2, 2), bar = paint(5, 5);
      const values = [desk, readable(desk), face, readable(face), bar, readable(bar), paint(4, 4), graphics.value.fonts?.[0] ?? "monospace"];
      names.forEach((name, i) => root.style.setProperty(name, values[i]));
      root.setAttribute("data-terminal", "");
    });
    onUnmounted(() => document.documentElement.removeAttribute("data-terminal"));

    return () => timed("rootRender", () => {
      // Betöltés közben az üzenet a közös üzenetsávban (`canvas-status`), ahol a szerkesztő többi üzenete is megjelenik.
      if (!board.value) return h("p", {class: ["canvas-status", "editor-loading", {error: problem.value}], role: "status"}, problem.value || "Szerkesztő betöltése…");
      // Üzenetsáv (alul középen, a gombsor fölött): hiba (piros) – nincs kapcsolat / a szerver nem érhető el; figyelmeztetés
      // (sárga) – sikertelen művelet, tiltott próbálkozás, tartalék út; sima üzenet – módváltás, kapcsolók, haladás.
      const currentStatus = problem.value || caution.value || (reconnect.value ? "Kattints az új célra vagy a vászonra. Esc a megszakításhoz." : notice.value);
      // Piros: kapcsolat- vagy szerverhiba – a szerver 5xx válasza („A kérés nem sikerült (503).”), a Safari hálózati
      // üzenete és a modul betöltésének hibája (hálózat) is; minden más (ütközés, korlát, hibás bemenet) sárga.
      const serverTrouble = /kapcsolat megszakadt|nem érhető el|szerver (nem válaszol|leáll|hibát)|nem sikerült \(5\d\d\)|modulja nem tölthető be|Failed to fetch|Load failed|NetworkError|network connection was lost/i;
      const statusLevel = problem.value ? (!online.value || serverTrouble.test(problem.value) ? "error" : "warning") : caution.value ? "warning" : "info";
      return [
        h("div", {class: "editor-workspace", onScroll: keepUnscrolled, "data-glass": graphics.value.glass ? mode.value : undefined,
          "data-effects": graphics.value.effects, "data-sketch": sketching() ? "" : undefined,
          "data-still": motionOff.value ? "" : undefined, "data-plain": plainBackground.value ? "" : undefined, style: {
          ...(sketching() ? {"--sketch-select": selectionTint()} : {}),
          // A látványcsomag kijelölés- és kiemelésszíne (saját szín, illetve a paletta jelzőszíne).
          ...(liquid() ? {"--fx-select": selectionTint(), "--fx-accent": paint(4, 4)} : {}),
          // Szöveges képernyő: a kijelölt doboz dupla kerete ezt a színt kapja (app.css .tui-frame).
          ...(terminal() ? {"--tui-select": selectionTint()} : {}),
          // Témából vastagított keretnél a saját kijelölés kerete ahhoz mérten vastagabb (app.css .own-selected).
          ...(graphics.value.frame?.width ? {"--frame-selected": graphics.value.frame.width + 2.4 + "px"} : {}),
          "--sheet-glow": (graphics.value.glow ?? 3) + "px",
          // A keresési találat glow-ja CSS-ből hivatkozik a szűrőre (app.css).
          "--glow-search": glow("search", "#cf8200"),
        }}, [
          renderCanvas(),
          currentStatus ? h("p", {class: ["canvas-status", statusLevel], role: statusLevel === "info" ? "status" : "alert", "data-level": statusLevel}, currentStatus)
            : working.value ? h("p", {class: ["canvas-status", "info", "working"], role: "status", "data-level": "info"}, [
              h("span", working.value.text + (workCount.value ? " " + workCount.value : "")),
              h("button", {type: "button", class: "status-cancel", onClick: () => working.value?.abort()}, "Megszakítás")]) : null,
          canvasPanelOpen.value ? h("div", {class: "inspector-column canvas-inspector-column"}, [renderCanvasInspector()]) : null,
          renderAppearancePopup(),
          renderSearch(),
          h(topRow ? window.Vue.Teleport : "div", topRow ? {to: topRow} : {}, [
          renderHeader(),
          // Bezárás: a mappa oldaltérképe, ezzel a lappal a megtekintőben.
          h("a", {class: [headerButtonClass, "worksheet-close"], href: sitemapAddress, title: "Szerkesztő bezárása: vissza az oldaltérképre", "aria-label": "Bezárás", onClick: switchToViewer}, [icon("close")]),
          readOnly ? null : headerButton(() => { finishField(); canvasPanelOpen.value = !canvasPanelOpen.value; }, {
            class: "sidebar-open sidebar-open-canvas",
            "aria-expanded": canvasPanelOpen.value,
            "aria-label": canvasPanelOpen.value ? "Vászonbeállítások bezárása" : "Vászonbeállítások megnyitása",
            symbol: "canvas-menu",
          }),
          ]),
        ]),
        renderMenu(),
      ];
    });
  },
}).mount(mount);
