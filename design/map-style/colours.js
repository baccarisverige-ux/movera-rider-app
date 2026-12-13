// Movera map style editor: colour tools for every colour control (Simple and Pro).
// One "⋯" button per colour row opens, under that row: an editable hex box, Copy, Paste,
// Pick from the map (eyedropper), Recent colours (last 10) and My palette (saved swatches).
// Copy / Paste use an in-page clipboard, so they work without the browser's clipboard
// permission; Copy also writes the hex to the system clipboard when the browser allows it.
"use strict";

(function () {
  let clip = null;                 // in-page clipboard: "#RRGGBB"
  const recent = [];               // last 10 colours used, newest first
  const KEY = "movera-map-palette";
  let palette = [];
  try { palette = JSON.parse(localStorage.getItem(KEY) || "[]").filter((c) => /^#[0-9A-F]{6}$/.test(c)); } catch (e) { palette = []; }
  const savePalette = () => { try { localStorage.setItem(KEY, JSON.stringify(palette)); } catch (e) { /* private mode: kept for this visit */ } };
  const say = (t) => { const s = document.getElementById("status"); if (s) s.textContent = t; };

  // Any CSS colour ("#abc", "#AABBCC", "rgb(…)", "rgba(…)", "teal") → "#RRGGBB" and its alpha, or null.
  function parse(text) {
    const t = String(text || "").trim();
    if (!t) return null;
    const probe = document.createElement("canvas").getContext("2d");
    probe.fillStyle = "#010203"; probe.fillStyle = t;
    const a = probe.fillStyle;
    if (a === "#010203" && !/^#?010203$/i.test(t)) return null;   // not a colour
    if (a.startsWith("#")) return { hex: a.toUpperCase(), alpha: 1 };
    const m = a.match(/rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)(?:,\s*([\d.]+))?\)/);
    if (!m) return null;
    const h = (n) => Math.round(+n).toString(16).padStart(2, "0");
    return { hex: `#${h(m[1])}${h(m[2])}${h(m[3])}`.toUpperCase(), alpha: m[4] === undefined ? 1 : +m[4] };
  }
  function remember(hex) {
    if (!/^#[0-9A-F]{6}$/i.test(hex)) return;
    hex = hex.toUpperCase();
    const i = recent.indexOf(hex); if (i >= 0) recent.splice(i, 1);
    recent.unshift(hex); recent.length = Math.min(recent.length, 10);
    document.querySelectorAll(".ctools").forEach((p) => p.refresh && p.refresh());
  }
  // Every colour change (a picker closing, or a value set here) counts as "used".
  document.addEventListener("change", (e) => { if (e.target && e.target.type === "color") remember(e.target.value); }, true);

  // Set a colour input the way a person would, so its own handlers (undo, per zoom, …) run.
  function setColour(input, hex) {
    input.value = hex.toLowerCase();
    input.dispatchEvent(new Event("input", { bubbles: true }));
    input.dispatchEvent(new Event("change", { bubbles: true }));
  }

  // Eyedropper: the next tap on the map gives the colour of that pixel.
  let picking = null;
  function pickFromMap(input, label) {
    const map = window.__movera && window.__movera.map;
    if (!map) return;
    if (picking) cancelPick();
    picking = { input };
    document.body.classList.add("picking");
    // Phone: fold the editor sheet so the map is free to tap; it opens again after the pick.
    picking.reopen = matchMedia("(max-width: 759px)").matches && document.body.classList.contains("editing");
    if (picking.reopen) document.getElementById("edit").click();
    say(`Pick a colour for ${label}: tap the map. (Esc to cancel)`);
    picking.onClick = (e) => {
      const { x, y } = e.point;
      // Read the pixel in the frame that has just been drawn (the canvas is not kept between frames).
      map.once("render", () => {
        const gl = map.painter.context.gl, c = map.getCanvas();
        const k = c.width / c.clientWidth;
        const px = new Uint8Array(4);
        gl.readPixels(Math.floor(x * k), c.height - 1 - Math.floor(y * k), 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
        const hex = "#" + [px[0], px[1], px[2]].map((n) => n.toString(16).padStart(2, "0")).join("").toUpperCase();
        const target = picking && picking.input, reopen = picking && picking.reopen;
        cancelPick(true);
        if (!target) return;
        setColour(target, hex);
        if (reopen && !document.body.classList.contains("editing")) document.getElementById("edit").click();
        say(`${label}: ${hex} from the map.`);
      });
      map.triggerRepaint();
    };
    map.once("click", picking.onClick);
  }
  function cancelPick(done) {
    const map = window.__movera && window.__movera.map;
    if (picking && map && !done) map.off("click", picking.onClick);
    if (picking && picking.reopen && !done && !document.body.classList.contains("editing")) document.getElementById("edit").click();
    picking = null;
    document.body.classList.remove("picking");
    if (!done) say("");
  }
  document.addEventListener("keydown", (e) => { if (e.key === "Escape" && picking) cancelPick(); });

  function swatch(hex, title, onclick) {
    const b = document.createElement("button");
    b.type = "button"; b.className = "csw"; b.style.background = hex; b.title = title;
    b.setAttribute("aria-label", title);
    b.addEventListener("click", onclick);
    return b;
  }
  function btn(text, aria, onclick) {
    const b = document.createElement("button");
    b.type = "button"; b.className = "cbtn"; b.textContent = text; b.setAttribute("aria-label", aria);
    b.addEventListener("click", onclick);
    return b;
  }

  // The panel for one colour input (built when opened, one open at a time).
  function panel(input, label) {
    const p = document.createElement("div");
    p.className = "ctools"; p.setAttribute("role", "group"); p.setAttribute("aria-label", `${label}: colour tools`);
    const hex = document.createElement("input");
    hex.type = "text"; hex.className = "chex"; hex.spellcheck = false; hex.autocomplete = "off";
    hex.setAttribute("aria-label", `${label}: colour as hex or rgba`);
    hex.placeholder = "#RRGGBB or rgba(…)";
    const showHex = () => { if (document.activeElement !== hex) hex.value = input.value.toUpperCase(); };
    hex.addEventListener("change", () => {
      if (hex.value.trim().toUpperCase() === input.value.toUpperCase()) return; // already applied (Enter, then the browser's own change)
      const c = parse(hex.value);
      if (!c) { hex.classList.add("bad"); say(`${label}: "${hex.value}" is not a colour.`); return; }
      hex.classList.remove("bad");
      setColour(input, c.hex); hex.value = c.hex;
      say(c.alpha < 1 ? `${label}: ${c.hex} (transparency is set with the opacity setting, not here).` : `${label}: ${c.hex}.`);
    });
    hex.addEventListener("keydown", (e) => { if (e.key === "Enter") hex.dispatchEvent(new Event("change")); });
    input.addEventListener("input", showHex);
    const tools = document.createElement("div"); tools.className = "crow";
    tools.append(
      hex,
      btn("Copy", `${label}: copy colour`, () => {
        clip = input.value.toUpperCase();
        try { if (navigator.clipboard && window.isSecureContext) navigator.clipboard.writeText(clip).catch(() => {}); } catch (e) { /* in-page only */ }
        say(`Copied ${clip}.`); p.refresh();
      }),
      btn("Paste", `${label}: paste colour`, async () => {
        let c = clip && parse(clip);
        if (!c) {
          try { if (navigator.clipboard && navigator.clipboard.readText) c = parse(await navigator.clipboard.readText()); } catch (e) { /* no permission */ }
        }
        if (!c) { say("Nothing to paste: copy a colour first."); return; }
        setColour(input, c.hex); showHex(); say(`${label}: pasted ${c.hex}.`);
      }),
      btn("Pick from map", `${label}: pick a colour from the map`, () => pickFromMap(input, label)),
    );
    const rec = document.createElement("div"); rec.className = "crow cswatches";
    const pal = document.createElement("div"); pal.className = "crow cswatches";
    p.refresh = () => {
      showHex();
      rec.innerHTML = ""; pal.innerHTML = "";
      const rl = document.createElement("span"); rl.className = "clbl"; rl.textContent = "Recent";
      rec.append(rl);
      if (!recent.length) { const n = document.createElement("span"); n.className = "cnone"; n.textContent = "none yet"; rec.append(n); }
      for (const c of recent) rec.append(swatch(c, `Use ${c} (recent)`, () => { setColour(input, c); showHex(); }));
      const pl = document.createElement("span"); pl.className = "clbl"; pl.textContent = "My palette";
      pal.append(pl);
      for (const c of palette) {
        const w = document.createElement("span"); w.className = "cpal";
        const x = document.createElement("button"); x.type = "button"; x.className = "cdel"; x.textContent = "×";
        x.setAttribute("aria-label", `Remove ${c} from my palette`);
        x.addEventListener("click", () => { palette = palette.filter((y) => y !== c); savePalette(); document.querySelectorAll(".ctools").forEach((q) => q.refresh()); });
        w.append(swatch(c, `Use ${c} (my palette)`, () => { setColour(input, c); showHex(); }), x);
        pal.append(w);
      }
      pal.append(btn("+ Save", `${label}: save this colour in my palette`, () => {
        const c = input.value.toUpperCase();
        if (!palette.includes(c)) { palette.push(c); if (palette.length > 24) palette.shift(); savePalette(); }
        document.querySelectorAll(".ctools").forEach((q) => q.refresh()); say(`${c} saved in my palette.`);
      }));
    };
    p.append(tools, rec, pal);
    p.refresh();
    return p;
  }

  // The "⋯" button for a colour input; `row` is where the panel opens (under it).
  function colourButton(input, label, row) {
    const b = document.createElement("button");
    b.type = "button"; b.className = "cmore"; b.textContent = "⋯";
    b.title = "Copy, paste, hex, pick from map, recent colours, my palette";
    b.setAttribute("aria-label", `${label}: colour tools`); b.setAttribute("aria-expanded", "false");
    b.addEventListener("click", () => {
      const open = row.nextElementSibling && row.nextElementSibling.classList.contains("ctools") && row.nextElementSibling.forInput === input;
      document.querySelectorAll(".ctools").forEach((x) => x.remove());
      document.querySelectorAll(".cmore[aria-expanded='true']").forEach((x) => x.setAttribute("aria-expanded", "false"));
      if (open) return;
      const p = panel(input, label); p.forInput = input;
      row.after(p); b.setAttribute("aria-expanded", "true");
    });
    return b;
  }

  window.MoveraColours = { colourButton, parse, remember, get recent() { return recent.slice(); }, get palette() { return palette.slice(); }, get picking() { return !!picking; } };
})();
