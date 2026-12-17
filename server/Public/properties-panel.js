// A Tulajdonságok panel építőelemei (editor.js renderProperties): egy objektum adatai címke–érték sorokban, egy kis
// lebegő panelen. A sorok tartalmát a szerkesztő adja; itt a másolható érték, a címkemező és a panel kerete van.
const {h, onMounted, onUnmounted, ref} = window.Vue;

// Doboz címkéi: szabály mint a szerveren (DrawingModel.swift Idea.normalizedTags) – betűvel kezdődik, betű, szám, `_`,
// `-`; legfeljebb 64 karakter, dobozonként legfeljebb 32; kisbetűsen, `#` nélkül tárolódik.
const tagLimit = 32;
const validTag = tag => /^\p{L}[\p{L}\p{N}_-]{0,63}$/u.test(tag);
const normalizeTag = raw => raw.trim().replace(/^#+/, "").toLowerCase();

// Egy sor: halvány címke balra, az érték jobbra.
export const propertyRow = (label, content, title) =>
  h("div", {class: "property-row", key: label, title}, [h("dt", label), h("dd", Array.isArray(content) ? content : [content])]);

// Kattintásra másolódó érték (`label` nélkül az érték maga a felirat); a másolást rövid „Másolva” jelzi.
export const CopyValue = {
  props: {value: String, label: String, title: String, copy: Function},
  setup(props) {
    const done = ref(false);
    let timer = null;
    onUnmounted(() => clearTimeout(timer));
    const copy = async () => {
      if (await props.copy(props.value) === false) return;
      done.value = true;
      clearTimeout(timer);
      timer = setTimeout(() => { done.value = false; }, 1200);
    };
    return () => h("button", {type: "button", class: ["property-link", {"is-value": !props.label}], title: props.title, "aria-live": "polite", onClick: copy},
      done.value ? "Másolva" : props.label ?? props.value);
  },
};

// Átírható érték: a mező elhagyásakor vagy Enterre mentődik; `accept` hamis értékénél a régi érték áll vissza. Gépelés
// közben a piszkozat látszik, így a lap közbeni újrarajzolása nem írja felül.
export const ValueField = {
  props: {value: String, label: String, disabled: Boolean, accept: Function},
  setup(props) {
    const draft = ref(null);
    return () => h("input", {type: "text", class: "property-input", value: draft.value ?? props.value, title: props.label, "aria-label": props.label,
      disabled: props.disabled, maxlength: 9, autocomplete: "off", spellcheck: false,
      onInput: event => { draft.value = event.target.value; },
      onBlur: event => {
        const typed = draft.value;
        draft.value = null;
        if (typed == null || typed === props.value) return;
        props.accept(typed);
        event.target.value = props.value;
      },
      onKeydown: event => { if (event.key === "Enter" && !event.isComposing) { event.preventDefault(); event.target.blur(); } }});
  },
};

// Címkék: chipek, a végükön mező az újhoz (Enter, szóköz vagy a mező elhagyása adja hozzá); a javaslatok a lap többi
// dobozának címkéi. Minden változás azonnal mentődik (`change`).
export const TagField = {
  props: {tags: Array, known: Array, disabled: Boolean, change: Function},
  setup(props) {
    const typed = ref(""), problem = ref("");
    const add = raw => {
      const added = raw.split(/[\s,]+/).map(normalizeTag).filter(Boolean), wrong = added.find(tag => !validTag(tag));
      if (wrong) { problem.value = "Betűvel kezdődjön; betű, szám, _ és - lehet benne."; return; }
      const next = [...new Set([...props.tags, ...added])];
      if (next.length > tagLimit) { problem.value = "Legfeljebb " + tagLimit + " címke lehet."; return; }
      typed.value = ""; problem.value = "";
      if (next.length !== props.tags.length) props.change(next);
    };
    const remove = tag => props.change(props.tags.filter(item => item !== tag));
    return () => {
      const start = normalizeTag(typed.value);
      const offered = start ? props.known.filter(tag => tag.startsWith(start) && tag !== start && !props.tags.includes(tag)).slice(0, 6) : [];
      return h("div", {class: "property-tags"}, [
        ...props.tags.map(tag => h("button", {type: "button", class: "property-tag", key: tag, disabled: props.disabled,
          title: "#" + tag + " eltávolítása", "aria-label": "#" + tag + " eltávolítása", onClick: () => remove(tag)},
          ["#" + tag, h("span", {"aria-hidden": "true"}, "×")])),
        props.disabled ? null : h("input", {key: "new", type: "text", class: "property-tag-input", value: typed.value, placeholder: "+ címke", maxlength: 65,
          "aria-label": "Új címke", autocomplete: "off", spellcheck: false,
          onInput: event => { typed.value = event.target.value; problem.value = ""; if (/[\s,]$/.test(typed.value)) add(typed.value); },
          onBlur: () => { if (typed.value.trim()) add(typed.value); },
          onKeydown: event => {
            if (event.key === "Enter" && !event.isComposing) { event.preventDefault(); add(typed.value); }
            else if (event.key === "Backspace" && !typed.value && props.tags.length) remove(props.tags.at(-1));
          }}),
        // A lenyomás nem veszi el a mező fókuszát (különben a félig beírt szó is címke lenne).
        ...offered.map(tag => h("button", {type: "button", class: "property-link", key: "known-" + tag, "aria-label": "#" + tag + " hozzáadása",
          onPointerdown: event => event.preventDefault(), onMousedown: event => event.preventDefault(), onClick: () => add(tag)}, "#" + tag)),
        problem.value ? h("small", {class: "property-problem", role: "alert"}, problem.value) : null,
      ]);
    };
  },
};

// A panel kerete: a kattintás helyén nyílik, az ablakon belül marad; a ✕, az Esc és a kívülre kattintás zárja.
export const PropertiesPanel = {
  props: {x: Number, y: Number, heading: String, effects: String, close: Function},
  setup(props, {slots}) {
    const root = ref(null);
    // Kívülre kattintva a félig beírt címke még hozzáadódik (a mező elhagyása), utána zárul a panel.
    const outside = event => {
      if (root.value?.contains(event.target)) return;
      if (root.value?.contains(document.activeElement)) document.activeElement.blur();
      props.close();
    };
    const escape = event => {
      if (event.key !== "Escape" || event.isComposing) return;
      event.preventDefault(); event.stopImmediatePropagation();
      props.close();
    };
    const fit = () => {
      const el = root.value;
      if (!el?.getBoundingClientRect) return;
      const box = el.getBoundingClientRect(), margin = 8;
      el.style.left = Math.max(margin, Math.min(props.x, innerWidth - box.width - margin)) + "px";
      el.style.top = Math.max(margin, Math.min(props.y, innerHeight - box.height - margin)) + "px";
    };
    onMounted(() => {
      addEventListener("pointerdown", outside, true);
      addEventListener("keydown", escape, true);
      fit();
      root.value?.focus?.({preventScroll: true});
    });
    onUnmounted(() => { removeEventListener("pointerdown", outside, true); removeEventListener("keydown", escape, true); });
    const stop = event => event.stopPropagation();
    return () => h("section", {ref: root, class: "context-menu panel properties-panel", "data-effects": props.effects, role: "dialog", tabindex: -1,
      "aria-label": "Tulajdonságok", style: {left: props.x + "px", top: props.y + "px"}, onVnodeUpdated: fit,
      onPointerdown: stop, onDblclick: stop, onContextmenu: event => { event.preventDefault(); event.stopPropagation(); }}, [
      h("header", [h("h3", props.heading),
        h("button", {type: "button", class: "property-link property-close", title: "Bezárás (Esc)", "aria-label": "Bezárás", onClick: () => props.close()}, "×")]),
      slots.default?.(),
    ]);
  },
};
