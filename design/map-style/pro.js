// MAP-STYLE step 1: the "Pro" tab. Every paint and layout property of every
// layer, generated from the MapLibre style specification
// (spec/maplibre-style-spec-24.8.1.json, @maplibre/maplibre-gl-style-spec
// 24.8.1, the version MapLibre GL JS 5.24.0 uses), plus layer order,
// duplicate / add / delete layers, a filter editor and a JSON view.
//
// Pro edits live in settings.X (in the link like everything else):
//   props   {layerId: {"paint:<prop>" | "layout:<prop>": value | keyframes}}
//   filters {layerId: filter}
//   added   [layer definitions]  (duplicates and new layers)
//   order   [layer ids, bottom to top]
// They are applied after the Simple tab's settings, so they win.
(() => {
'use strict';
const M = () => window.__movera;
let spec = null;
let selected = null;           // the layer the Pro panel shows
const applied = {};            // {layerId: Set of keys Pro last set} (to undo removed edits)
const written = {};
const autoFont = new Set();
const preEdit = {};             // {layerId: {key: value before Pro's first edit}} for layers not in the style file     // layers that got a font only because Pro gave them a text            // {layerId: {key: JSON of the value Pro last wrote}}
let appliedOrder = null;
const appliedFilters = new Set();

const X = () => {
  const s = M().settings;
  s.X = s.X || {};
  s.X.props = s.X.props || {}; s.X.filters = s.X.filters || {};
  s.X.added = s.X.added || []; s.X.order = s.X.order || [];
  return s.X;
};
const clone = (o) => JSON.parse(JSON.stringify(o));
const esc = (t) => String(t).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
const firstSentence = (doc) => (doc || "").replace(/`/g, "").split(/(?<=\.)\s/)[0];
const fileLayer = (id) => (M().fileStyle.layers.find((l) => l.id === id)) || (X().added.find((l) => l.id === id));
const props = (id) => (X().props[id] = X().props[id] || {});

// ---------- Applying ----------
function resolve(v) {
  const m = M();
  return m.isKf(v) ? m.zoomExpr([v], (z) => m.at(v, z)) : v;
}
function apply(map, settings) {
  const x = settings.X || {};
  const added = x.added || [];
  // Added layers: present exactly when in settings.X.added.
  // An added layer may name the layer it goes under ("movera:before", e.g. lane lines under the labels).
  for (const def of added) if (!map.getLayer(def.id)) {
    const before = def.metadata && def.metadata["movera:before"];
    try { map.addLayer(clone(def), before && map.getLayer(before) ? before : undefined); } catch (e) { console.warn(e); }
  }
  for (const l of map.getStyle().layers) {
    if (l.metadata && l.metadata["movera:added"] && !added.some((d) => d.id === l.id)) map.removeLayer(l.id);
  }
  // Properties.
  const all = x.props || {};
  for (const id of new Set([...Object.keys(all), ...Object.keys(applied)])) {
    if (!map.getLayer(id)) continue;
    const now = all[id] || {};
    const before = applied[id] || new Set();
    const w = (written[id] = written[id] || {});
    const get = (kind, prop) => { try { return kind === "paint" ? map.getPaintProperty(id, prop) : map.getLayoutProperty(id, prop); } catch (e) { return undefined; } };
    for (const key of before) {
      if (key in now) { continue; }
      const [kind, prop] = key.split(":");
      // An edit was removed (reset / undo). If the Simple tab has just written this property,
      // its value stands; otherwise back to the file's value.
      if (JSON.stringify(get(kind, prop)) === w[key]) {
        const f = fileLayer(id);
        // A layer the editor adds itself (marks, 3D): back to its value before Pro's edit.
        const own = preEdit[id] && key in preEdit[id];
        const v = own ? preEdit[id][key] : f && f[kind] ? f[kind][prop] : undefined;
        try { kind === "paint" ? map.setPaintProperty(id, prop, v) : map.setLayoutProperty(id, prop, v); } catch (e) { /* ignore */ }
      }
      delete w[key];
    }
    for (const [key, v] of Object.entries(now)) {
      const [kind, prop] = key.split(":");
      if (!(key in w) && !fileLayer(id)) { preEdit[id] = preEdit[id] || {}; if (!(key in preEdit[id])) preEdit[id][key] = get(kind, prop); }
      try { kind === "paint" ? map.setPaintProperty(id, prop, resolve(v)) : map.setLayoutProperty(id, prop, resolve(v)); w[key] = JSON.stringify(get(kind, prop)); }
      catch (e) { console.warn("pro", id, prop, e.message); }
    }
    applied[id] = new Set(Object.keys(now));
    // A text on a layer without a font would ask for MapLibre's default font, which is not served here;
    // the font added for it goes again with the text (undo / ↺).
    if (now["layout:text-field"] !== undefined && map.getLayer(id).type === "symbol" && !map.getLayoutProperty(id, "text-font")) {
      const f = M().FONTS[(settings.g || {}).f] || M().FONTS.noto;
      map.setLayoutProperty(id, "text-font", [f.regular]); autoFont.add(id);
    } else if (autoFont.has(id) && now["layout:text-field"] === undefined) {
      if (!("layout:text-font" in now)) { const fl = fileLayer(id); map.setLayoutProperty(id, "text-font", fl && fl.layout ? fl.layout["text-font"] : undefined); }
      autoFont.delete(id);
    }
  }
  // Filters.
  const filters = x.filters || {};
  for (const id of appliedFilters) {
    if (!(id in filters) && map.getLayer(id)) { const f = fileLayer(id); map.setFilter(id, f ? f.filter || null : null); }
  }
  appliedFilters.clear();
  for (const [id, f] of Object.entries(filters)) {
    if (!map.getLayer(id)) continue;
    try { map.setFilter(id, f); appliedFilters.add(id); } catch (e) { console.warn("filter", id, e.message); }
  }
  // Order (only when it changed).
  const order = (x.order || []).filter((id) => map.getLayer(id));
  const key = JSON.stringify(order);
  if (order.length && key !== appliedOrder) { for (const id of order) map.moveLayer(id); appliedOrder = key; }
  if (!order.length) appliedOrder = null;
}

// ---------- Controls ----------
// The spec's "requires": e.g. icon-color needs icon-image. Returns the unmet requirements as text.
function unmet(id, def) {
  const map = M().map;
  const val = (p) => {
    const own = Object.entries(X().props[id] || {}).find(([k]) => k.endsWith(`:${p}`));
    if (own) return own[1];
    try { return map.getLayoutProperty(id, p) ?? map.getPaintProperty(id, p); } catch (e) { return undefined; }
  };
  const specOf = (p) => { for (const [k, v] of Object.entries(spec)) if (/^(layout|paint)_/.test(k) && v[p]) return v[p]; return {}; };
  const out = [];
  for (const r of def.requires || []) {
    if (typeof r === "string") { if (val(r) === undefined) out.push(`needs ${r}`); continue; }
    if (r.source) {
      const src = map.getStyle().sources[(map.getLayer(id) || {}).source] || {};
      if (src.type !== r.source || (r.has && Object.keys(r.has).some((k) => !src[k])))
        out.push(`needs a ${r.source} source${r.has ? " with " + Object.keys(r.has).join(", ") : ""} (this map's data has none)`);
      continue;
    }
    for (const [p, want] of Object.entries(r)) {
      if (p === "!") { if (val(want) !== undefined) out.push(`only without ${want}`); continue; }
      const v = val(p) ?? specOf(p).default;
      const ok = Array.isArray(want) ? want.includes(v) : v === want;
      if (!ok && !Array.isArray(v)) out.push(`needs ${p} ${Array.isArray(want) ? want.join(" / ") : want}`);
    }
  }
  return out;
}
// The value of a zoom curve (["interpolate", linear | exponential, ["zoom"], …]) at zoom z.
function curveAt(v, z) {
  const st = []; for (let i = 3; i < v.length; i += 2) st.push([v[i], v[i + 1]]);
  if (z <= st[0][0]) return st[0][1];
  for (let i = 0; i < st.length - 1; i++) {
    const [z0, a] = st[i], [z1, b] = st[i + 1];
    if (z > z1) continue;
    if (typeof a !== "number" || typeof b !== "number") return z - z0 < z1 - z ? a : b;
    const B = v[1][0] === "exponential" ? v[1][1] : 1;
    const t = B === 1 ? (z - z0) / (z1 - z0) : (Math.pow(B, z - z0) - 1) / (Math.pow(B, z1 - z0) - 1);
    return +(a + (b - a) * t).toFixed(4);
  }
  return st[st.length - 1][1];
}
// Any CSS colour → "#RRGGBB" (keyframes are blended in hex; "rgba(0, 0, 0, 0)" becomes black).
function hexOf(c) {
  if (typeof c !== "string") return c;
  if (/^#[0-9a-f]{6}$/i.test(c)) return c.toUpperCase();
  if (/^#[0-9a-f]{3}$/i.test(c)) return ("#" + c.slice(1).split("").map((x) => x + x).join("")).toUpperCase();
  const t = document.createElement("canvas").getContext("2d"); t.fillStyle = "#000000"; t.fillStyle = c;
  if (/^#/.test(t.fillStyle)) return t.fillStyle.toUpperCase();
  const m = t.fillStyle.match(/rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)(?:,\s*([\d.]+))?/);
  if (!m) return "#000000";
  const a = m[4] === undefined ? 1 : +m[4];   // transparency kept as #RRGGBBAA
  return ("#" + [m[1], m[2], m[3]].map((n) => Math.round(+n).toString(16).padStart(2, "0")).join("")
    + (a < 1 ? Math.round(a * 255).toString(16).padStart(2, "0") : "")).toUpperCase();
}
// A value that depends on the data (["match", ["get", …]], ["+", …]): per zoom would replace it with one number.
const isDataExpr = (v) => Array.isArray(v) && typeof v[0] === "string" && !isCurve(v) && v[0] !== "literal";
const isCurve = (v) => Array.isArray(v) && v[0] === "interpolate" && JSON.stringify(v[2]) === '["zoom"]';
// Keyframes that follow a style's zoom curve, so turning on per zoom keeps its shape:
// numbers sampled at every whole zoom (and the stops), colours at the stops.
function curveKeys(v) {
  const stops = []; for (let i = 3; i < v.length; i += 2) stops.push(v[i]);
  const numeric = typeof v[4] === "number";
  const zs = new Set(numeric ? [...stops, ...Array.from({ length: 23 }, (_, i) => i)] : stops);
  return [...zs].filter((z) => z >= 0 && z <= 22).sort((a, b) => a - b).map((z) => [z, curveAt(v, z)]);
}
// Per-zoom mode on a curve: keep the curve, pin it one zoom below and above, then the edit at z.
function curveEdit(v, z, value) {
  const r1 = (x) => Math.round(x * 10) / 10;
  const lo = r1(z - 1), hi = r1(z + 1);
  const k = curveKeys(v).filter(([kz]) => kz <= lo || kz >= hi);
  for (const e of [lo, hi]) if (e >= 0 && e <= 22 && !k.some(([kz]) => kz === e)) k.push([e, curveAt(v, e)]);
  k.push([z, value]);
  return { k: k.sort((a, b) => a[0] - b[0]), m: "s" };
}
function controlFor(id, kind, prop, def) {
  const m = M();
  const key = `${kind}:${prop}`;
  const row = document.createElement("div");
  row.className = "prow";
  row.dataset.search = `${prop} ${def.doc || ""}`.toLowerCase();
  const head = document.createElement("div"); head.className = "phead";
  const name = document.createElement("code"); name.textContent = prop;
  const reset = document.createElement("button"); reset.type = "button"; reset.className = "mini"; reset.textContent = "↺";
  reset.title = "Reset to the style's value"; reset.setAttribute("aria-label", `${prop}: reset`);
  head.append(name);
  const help = document.createElement("p"); help.className = "phelp"; help.textContent = firstSentence(def.doc);
  const need = unmet(id, def);
  if (need.length) {
    // It works in MapLibre, but not on this layer as it is: say so instead of a silent control.
    row.classList.add("pinactive");
    const n = document.createElement("span"); n.className = "pneed"; n.textContent = `No effect here: ${need.join(", ")}`;
    head.append(n);
    row.dataset.search += " no effect";
  }
  const box = document.createElement("div"); box.className = "pctl";
  const map = m.map;
  const current = () => {
    const own = (X().props[id] || {})[key];
    if (own !== undefined) return own;
    try {
      const v = kind === "paint" ? map.getPaintProperty(id, prop) : map.getLayoutProperty(id, prop);
      // MapLibre draws a fill's outline in fill-color when it has none.
      if (v === undefined && prop === "fill-outline-color") return map.getPaintProperty(id, "fill-color");
      return v;
    } catch (e) { return undefined; }
  };
  const store = (v) => { props(id)[key] = v; m.changed(); };
  const zoomable = def.expression && def.expression.interpolated && (def.expression.parameters || []).includes("zoom")
    && (def.type === "number" || def.type === "color");
  const valueAt = (v) => {
    if (m.isKf(v)) return m.at(v, m.zNow());
    if (Array.isArray(v) && v[0] === "interpolate" && JSON.stringify(v[2]) === '["zoom"]') return curveAt(v, m.zNow());
    return Array.isArray(v) || (v && typeof v === "object") ? undefined : v;
  };
  // The value the control shows (for a property with no value and no default, e.g. fill-outline-color).
  let shownBefore;
  const shown = () => { const e = box.querySelector('input[type="color"], input[type="range"]'); return e ? (e.type === "range" ? +e.value : e.value.toUpperCase()) : undefined; };
  const exprNote = document.createElement("span"); exprNote.className = "pexpr";
  const setNote = () => {
    const v = current();
    const isExpr = Array.isArray(v) && typeof v[0] === "string" && !m.isKf(v);
    exprNote.textContent = isExpr ? "expression" : (m.isKf(v) ? `per zoom (${v.k.length})` : "");
    exprNote.title = isExpr ? JSON.stringify(v) : "";
  };
  let input, colourMore = null;
  const norm = (x) => (def.type === "color" ? hexOf(x) : x);
  const normKeys = (kf) => ({ ...kf, k: kf.k.map(([z, x]) => [z, norm(x)]) });
  let write = (value) => {
    const v = (X().props[id] || {})[key];
    const cur = current();
    if (zoomable && (m.isKf(v) || (m.zoomMode && !isDataExpr(cur)))) {
      // Per-zoom mode seeds the value shown now one zoom below and above (or keeps the style's curve).
      if (!m.isKf(v) && isCurve(cur)) store(normKeys(curveEdit(cur, m.zNow(), value)));
      else store(m.zoomWrite(v, value, m.isKf(v) ? undefined : norm(valueAt(cur) ?? def.default ?? shownBefore)));
      m.setActive(me);
      if (!m.isKf(v)) row.sync();
    } else { store(value); if (!zoomable || isDataExpr(cur)) m.flatNote(); }
  };
  const me = { label: `${id} · ${prop}`, get: () => (X().props[id] || {})[key], set: (v) => { props(id)[key] = v; } };
  if (def.type === "color") {
    input = document.createElement("input"); input.type = "color";
    const toHex = (c) => {
      if (typeof c !== "string") return "#000000";
      if (/^#[0-9a-f]{6}$/i.test(c)) return c;
      if (/^#[0-9a-f]{3}$/i.test(c)) return "#" + c.slice(1).split("").map((x) => x + x).join("");
      const t = document.createElement("canvas").getContext("2d"); t.fillStyle = c; return /^#/.test(t.fillStyle) ? t.fillStyle : "#000000";
    };
    input.addEventListener("input", () => write(input.value.toUpperCase()));
    colourMore = window.MoveraColours.colourButton(input, `${id} · ${prop}`, row);
    row.sync = () => { const v = valueAt(current()); input.value = toHex(v ?? def.default); setNote(); };
  } else if (def.type === "number") {
    const min = def.minimum ?? (def.units === "degrees" ? -180 : 0);
    let max = def.maximum ?? (def.units === "degrees" ? 360 : def.units === "pixels" ? 60 : def.units === "ems" ? 5 : Math.max(10, (def.default || 1) * 4));
    if (prop.endsWith("opacity") || prop.endsWith("-blend")) max = 1;
    const step = max - min <= 2 ? 0.01 : max - min <= 20 ? 0.1 : 1;
    const range = document.createElement("input"); range.type = "range"; range.min = min; range.max = max; range.step = step;
    const num = document.createElement("input"); num.type = "number"; num.step = step; num.className = "pnum";
    if (def.minimum != null) num.min = def.minimum; if (def.maximum != null) num.max = def.maximum;
    range.addEventListener("input", () => { num.value = range.value; write(+range.value); });
    num.addEventListener("change", () => { if (num.value !== "") { range.value = num.value; write(+num.value); } });
    input = document.createElement("span"); input.className = "pnums";
    input.append(window.MoveraControls.stepper(range, { label: prop }), num);
    range.setAttribute("aria-label", prop); num.setAttribute("aria-label", `${prop} (exact)`);
    row.sync = () => { const v = valueAt(current()); const x = v ?? def.default ?? 0; range.value = x; num.value = +(+x).toFixed(3); setNote(); };
  } else if (def.type === "enum") {
    input = document.createElement("select");
    for (const [v, info] of Object.entries(def.values)) { const o = document.createElement("option"); o.value = v; o.textContent = v; o.title = firstSentence(info.doc); input.append(o); }
    input.addEventListener("change", () => { store(input.value); m.flatNote(); });
    row.sync = () => { const v = current(); input.value = typeof v === "string" ? v : def.default ?? ""; setNote(); };
  } else if (def.type === "boolean") {
    input = document.createElement("input"); input.type = "checkbox";
    input.addEventListener("change", () => { store(input.checked); m.flatNote(); });
    row.sync = () => { const v = current(); input.checked = typeof v === "boolean" ? v : !!def.default; setNote(); };
  } else if (prop === "text-font") {
    input = document.createElement("select");
    for (const f of Object.values(m.FONTS)) for (const stack of new Set([f.regular, f.bold, f.italic])) {
      const o = document.createElement("option"); o.value = stack; o.textContent = stack; input.append(o);
    }
    input.addEventListener("change", () => { store([input.value]); m.flatNote(); });
    row.sync = () => { const v = current(); input.value = Array.isArray(v) && typeof v[0] === "string" && !/^[a-z-]+$/.test(v[0]) ? v[0] : ""; setNote(); };
  } else {
    // Arrays, padding, formatted text, images, …: JSON or plain text.
    input = document.createElement("input"); input.type = "text"; input.className = "pjson";
    input.placeholder = def.type === "formatted" || def.type === "resolvedImage" ? 'text or ["get","name"]' : "JSON, e.g. [2, 1]";
    input.addEventListener("change", () => {
      const t = input.value.trim();
      if (!t) return;
      try { store(/^[[{"\d-]/.test(t) ? JSON.parse(t) : t); input.classList.remove("bad"); m.flatNote(); }
      catch (e) { input.classList.add("bad"); M().say(`${prop}: not valid JSON`); }
    });
    row.sync = () => { const v = current(); input.value = v === undefined ? "" : (typeof v === "string" ? v : JSON.stringify(v)); setNote(); };
  }
  box.append(input);
  if (colourMore) box.append(colourMore);
  if (zoomable) {
    const z = document.createElement("button"); z.type = "button"; z.className = "zbtn"; z.textContent = "Z";
    z.title = "Per zoom"; z.setAttribute("aria-label", `${prop}: per zoom`);
    const mode = document.createElement("select"); mode.className = "zmode";
    for (const [v, t] of [["s", "smooth"], ["t", "steps"]]) { const o = document.createElement("option"); o.value = v; o.textContent = t; mode.append(o); }
    z.addEventListener("click", () => {
      const v = (X().props[id] || {})[key];
      if (!m.isKf(v) && isDataExpr(current())) { m.say(`${prop} depends on the data (an expression): edit its JSON to change it per zoom.`); return; }
      if (m.isKf(v)) props(id)[key] = m.at(v, m.zNow());
      else if (isCurve(current())) props(id)[key] = normKeys({ k: curveKeys(current()), m: "s" }); // keeps the style's curve
      else props(id)[key] = m.withKey(undefined, m.zNow(), norm(valueAt(current()) ?? def.default ?? shown()));
      m.changed(); refreshRow(); m.setActive(m.isKf(props(id)[key]) ? me : null);
    });
    mode.addEventListener("change", () => { const v = props(id)[key]; if (m.isKf(v)) { props(id)[key] = { ...v, m: mode.value }; m.changed(); } });
    const refreshRow = () => {
      const v = (X().props[id] || {})[key];
      z.setAttribute("aria-pressed", String(m.isKf(v))); mode.hidden = !m.isKf(v); if (m.isKf(v)) mode.value = v.m || "s";
      const dataOnly = !m.isKf(v) && isDataExpr(current());
      z.disabled = dataOnly; z.title = dataOnly ? "Depends on the data (an expression): edit its JSON instead" : "Per zoom";
    };
    const base = row.sync; row.sync = () => { base(); refreshRow(); };
    box.append(mode, z);
  }
  reset.addEventListener("click", () => { const p = X().props[id]; if (p) delete p[key]; m.changed(); row.sync(); });
  box.append(reset);
  row.append(head, help, box);
  { const s0 = row.sync; row.sync = () => { s0(); shownBefore = shown(); }; }
  row.sync();
  return row;
}

// ---------- Panel ----------
function section(title, open = false) {
  const d = document.createElement("details"); d.open = open;
  const s = document.createElement("summary"); s.textContent = title; d.append(s);
  return d;
}
function button(text, onclick, cls = "btn") {
  const b = document.createElement("button"); b.type = "button"; b.className = cls; b.textContent = text; b.onclick = onclick; return b;
}
const titleOf = (l) => (l.metadata && l.metadata["movera:title"]) || l.id;

function renderLayers() {
  const list = document.getElementById("proLayers");
  const map = M().map;
  const layers = map.getStyle().layers;
  const q = (document.getElementById("proSearch").value || "").trim().toLowerCase();
  list.innerHTML = "";
  [...layers].filter((l) => !l.id.startsWith("inspect-")).reverse().forEach((l) => {   // top of the map first
    const text = `${titleOf(l)} ${l.id} ${l.type} ${l["source-layer"] || ""}`.toLowerCase();
    if (q && !text.includes(q) && l.id !== selected) return;
    const li = document.createElement("li");
    li.className = "player" + (l.id === selected ? " on" : "");
    li.draggable = true; li.dataset.id = l.id;
    const pick = button(`${titleOf(l)}`, () => select(l.id), "pick");
    pick.title = `${l.id} · ${l.type}${l["source-layer"] ? " · " + l["source-layer"] : ""}`;
    const meta = document.createElement("small"); meta.textContent = `${l.type}${l["source-layer"] ? " · " + l["source-layer"] : ""}`;
    pick.append(document.createElement("br"), meta);
    const up = button("↑", () => move(l.id, +1), "mini"); up.setAttribute("aria-label", `${titleOf(l)}: move up (drawn later)`);
    const down = button("↓", () => move(l.id, -1), "mini"); down.setAttribute("aria-label", `${titleOf(l)}: move down`);
    li.append(pick, up, down);
    li.addEventListener("dragstart", (e) => e.dataTransfer.setData("text/plain", l.id));
    li.addEventListener("dragover", (e) => e.preventDefault());
    li.addEventListener("drop", (e) => { e.preventDefault(); dropOn(e.dataTransfer.getData("text/plain"), l.id); });
    list.append(li);
  });
}
function currentOrder() { return M().map.getStyle().layers.map((l) => l.id).filter((id) => !id.startsWith("inspect-")); }
function move(id, dir) {
  const order = currentOrder(), i = order.indexOf(id), j = i + dir;
  if (j < 0 || j >= order.length) return;
  [order[i], order[j]] = [order[j], order[i]];
  X().order = order; M().changed(); renderLayers();
}
function dropOn(dragged, target) {
  if (!dragged || dragged === target) return;
  const order = currentOrder().filter((id) => id !== dragged);
  order.splice(order.indexOf(target) + 1, 0, dragged); // above the target
  X().order = order; M().changed(); renderLayers();
}
function uniqueId(base) {
  const ids = new Set(currentOrder()); let n = 1;
  while (ids.has(`${base}_${n}`)) n++;
  return `${base}_${n}`;
}
function duplicate() {
  if (!selected) return;
  const l = clone(M().map.getStyle().layers.find((x) => x.id === selected));
  l.id = uniqueId(`${selected}_copy`);
  l.metadata = { ...(l.metadata || {}), "movera:added": true, "movera:from": (l.metadata || {})["movera:from"] || selected, "movera:title": `Copy of ${titleOf({ ...l, id: selected, metadata: fileLayer(selected) && fileLayer(selected).metadata })}` };
  delete l.metadata["movera:group"];
  X().added.push(l);
  const order = currentOrder(); order.splice(order.indexOf(selected) + 1, 0, l.id);
  X().order = order;
  M().changed(); select(l.id);
}
function removeSelected() {
  const x = X(), id = selected;
  if (!x.added.some((d) => d.id === id)) return;
  x.added = x.added.filter((d) => d.id !== id);
  delete x.props[id]; delete x.filters[id];
  x.order = x.order.filter((o) => o !== id);
  selected = null; M().changed(); render();
}
const DEFAULT_PAINT = {
  fill: { "fill-color": "#FF9500", "fill-opacity": 0.5 },
  line: { "line-color": "#FF9500", "line-width": 2 },
  circle: { "circle-color": "#FF9500", "circle-radius": 4, "circle-stroke-color": "#FFFFFF", "circle-stroke-width": 1 },
  symbol: { "text-color": "#3E4349", "text-halo-color": "#FFFFFF", "text-halo-width": 1.2 },
  "fill-extrusion": { "fill-extrusion-color": "#FF9500", "fill-extrusion-height": ["coalesce", ["get", "render_height"], 10], "fill-extrusion-opacity": 0.8 },
  heatmap: { "heatmap-radius": 20, "heatmap-opacity": 0.8 },
};
function addLayer(type, sourceLayer) {
  const id = uniqueId(`custom_${sourceLayer}_${type.replace("-", "")}`);
  const def = { id, type, source: "openmaptiles", "source-layer": sourceLayer, paint: clone(DEFAULT_PAINT[type] || {}),
    metadata: { "movera:added": true, "movera:title": `New ${type}: ${sourceLayer}` } };
  if (type === "symbol") def.layout = { "text-field": ["coalesce", ["get", "name:latin"], ["get", "name"]], "text-font": ["Noto Sans Regular"], "text-size": 12 };
  X().added.push(def);
  M().changed(); select(id);
  M().say(`Added ${id}. Use its filter to choose which features it shows.`);
}

function sourceFields(sourceLayer) {
  const src = M().map.getSource("openmaptiles");
  const vl = (src && src.vectorLayers) || [];
  const found = vl.find((v) => v.id === sourceLayer);
  return found ? Object.keys(found.fields || {}) : ["class", "subclass"];
}

function select(id) { selected = id; combo = null; render(); }

function render() {
  const pane = document.getElementById("proLayer");
  renderLayers();
  pane.innerHTML = "";
  if (combo && renderCombo(pane)) return;
  const map = M().map;
  const l = selected && map.getStyle().layers.find((x) => x.id === selected);
  if (!l) { pane.innerHTML = '<p class="hint">Choose a layer above (top of the map first).</p>'; return; }
  const h = document.createElement("div"); h.className = "phero";
  h.innerHTML = `<b>${esc(titleOf(l))}</b><br><code>${esc(l.id)}</code> · ${esc(l.type)}${l["source-layer"] ? " · source-layer <code>" + esc(l["source-layer"]) + "</code>" : ""}`;
  const isAdded = X().added.some((d) => d.id === l.id);
  const tools = document.createElement("div"); tools.className = "ptools";
  tools.append(button("Duplicate", duplicate));
  if (isAdded) tools.append(button("Delete layer", removeSelected));
  pane.append(h, tools);
  if (inspected && inspected.layer === l.id) pane.append(featureCard(l));
  const q = (document.getElementById("proSearch").value || "").trim().toLowerCase();
  // Filter
  if (l["source-layer"]) pane.append(filterEditor(l));
  // Properties from the spec
  for (const kind of ["paint", "layout"]) {
    const defs = spec[`${kind}_${l.type}`] || {};
    const sec = section(`${kind === "paint" ? "Paint" : "Layout"} (${Object.keys(defs).length})`, kind === "paint");
    for (const [prop, def] of Object.entries(defs)) {
      if (prop === "visibility") continue;
      const row = controlFor(l.id, kind, prop, def);
      if (q && !row.dataset.search.includes(q)) row.hidden = true;
      sec.append(row);
    }
    pane.append(sec);
  }
  pane.append(jsonView(l));
}

function filterEditor(l) {
  const sec = section("Filter (which features this layer shows)");
  const x = X();
  const cur = document.createElement("textarea"); cur.className = "pjsonarea"; cur.rows = 3;
  cur.value = JSON.stringify(x.filters[l.id] ?? M().map.getFilter(l.id) ?? null);
  cur.setAttribute("aria-label", "Filter as JSON");
  const apply = button("Apply filter JSON", () => {
    try { x.filters[l.id] = JSON.parse(cur.value); M().changed(); M().say("Filter applied."); }
    catch (e) { M().say("Filter: not valid JSON."); }
  });
  const reset = button("Reset filter", () => { delete x.filters[l.id]; M().changed(); render(); });
  // Builder: a field and the values seen in the map's loaded tiles.
  const field = document.createElement("select"); field.setAttribute("aria-label", "Field");
  for (const f of sourceFields(l["source-layer"])) { const o = document.createElement("option"); o.value = f; o.textContent = f; field.append(o); }
  if ([...field.options].some((o) => o.value === "class")) field.value = "class";
  const values = document.createElement("div"); values.className = "pvalues";
  const load = button("Show values on the map", () => {
    const seen = new Map();
    for (const f of M().map.querySourceFeatures("openmaptiles", { sourceLayer: l["source-layer"] })) {
      const v = f.properties[field.value];
      if (v !== undefined && v !== null) seen.set(v, (seen.get(v) || 0) + 1);
    }
    values.innerHTML = "";
    const sorted = [...seen.entries()].sort((a, b) => b[1] - a[1]).slice(0, 150);
    if (!sorted.length) values.innerHTML = '<p class="hint">No values here: move the map to where this layer has features.</p>';
    for (const [v, n] of sorted) {
      const lab = document.createElement("label"); lab.className = "pval";
      const c = document.createElement("input"); c.type = "checkbox"; c.value = JSON.stringify(v);
      lab.append(c, document.createTextNode(` ${v} (${n})`));
      values.append(lab);
    }
  });
  const keep = document.createElement("label"); keep.className = "pval";
  const keepBox = document.createElement("input"); keepBox.type = "checkbox"; keepBox.checked = true;
  keep.append(keepBox, document.createTextNode(" and keep the current filter"));
  const use = button("Show only the ticked values", () => {
    const picked = [...values.querySelectorAll("input:checked")].map((c) => JSON.parse(c.value));
    if (!picked.length) { M().say("Tick at least one value."); return; }
    const match = ["match", ["get", field.value], picked, true, false];
    const before = x.filters[l.id] ?? M().map.getFilter(l.id);
    x.filters[l.id] = keepBox.checked && before ? ["all", before, match] : match;
    M().changed(); render();
  });
  const row1 = document.createElement("div"); row1.className = "ptools"; row1.append(field, load);
  const row2 = document.createElement("div"); row2.className = "ptools"; row2.append(keep, use);
  const row3 = document.createElement("div"); row3.className = "ptools"; row3.append(apply, reset);
  sec.append(row1, values, row2, cur, row3);
  return sec;
}

function jsonView(l) {
  const sec = section("JSON of this layer");
  const area = document.createElement("textarea"); area.className = "pjsonarea"; area.rows = 12;
  const { metadata, ...shown } = M().map.getStyle().layers.find((x) => x.id === l.id);
  area.value = JSON.stringify(shown, null, 1);
  area.setAttribute("aria-label", "Layer JSON");
  const apply = button("Apply JSON (paint, layout, filter)", () => {
    try {
      const j = JSON.parse(area.value);
      const p = (X().props[l.id] = {});
      for (const [k, v] of Object.entries(j.paint || {})) p[`paint:${k}`] = v;
      for (const [k, v] of Object.entries(j.layout || {})) if (k !== "visibility") p[`layout:${k}`] = v;
      if ("filter" in j) X().filters[l.id] = j.filter;
      M().changed(); render(); M().say("Layer JSON applied.");
    } catch (e) { M().say("Layer JSON: not valid JSON."); }
  });
  sec.append(area, apply);
  return sec;
}

function buildAddForm() {
  const box = document.getElementById("proAdd");
  box.innerHTML = "";
  const type = document.createElement("select"); type.setAttribute("aria-label", "New layer type");
  for (const t of ["circle", "symbol", "line", "fill", "fill-extrusion", "heatmap"]) { const o = document.createElement("option"); o.value = t; o.textContent = t; type.append(o); }
  const src = document.createElement("select"); src.setAttribute("aria-label", "Source layer");
  const s = M().map.getSource("openmaptiles");
  for (const id of (s && s.vectorLayerIds) || ["poi"]) { const o = document.createElement("option"); o.value = id; o.textContent = id; src.append(o); }
  src.value = [...src.options].some((o) => o.value === "poi") ? "poi" : src.value;
  box.append(type, src, button("Add layer", () => addLayer(type.value, src.value)));
}

async function open() {
  if (!spec) {
    document.getElementById("proLayer").innerHTML = '<p class="hint">Loading the MapLibre style specification…</p>';
    spec = await (await fetch("spec/maplibre-style-spec-24.8.1.json")).json();
  }
  buildAddForm();
  render();
}

// ---------- Inspect: tap the map to edit what is there ----------
let inspected = null;   // {layer, props, geom, sourceLayer}
let inspecting = false;
const NAME = (p) => p["name:latin"] || p.name || p.ref || "";
function featureCard(l) {
  const f = inspected, p = f.props;
  const card = document.createElement("div"); card.className = "pcard";
  const rows = [["Name", NAME(p)], ["Class", p.class], ["Subclass", p.subclass], ["Geometry", f.geom], ["Data layer", f.sourceLayer]]
    .filter(([, v]) => v !== undefined && v !== "");
  card.innerHTML = `<b>Tapped on the map</b><dl>${rows.map(([k, v]) => `<dt>${esc(k)}</dt><dd>${esc(v)}</dd>`).join("")}</dl>`;
  const tools = document.createElement("div"); tools.className = "ptools";
  if (p.class !== undefined) tools.append(button(`Edit only class “${p.class}”`, () => onlyLike("class", p.class)));
  if (p.subclass !== undefined && p.subclass !== p.class) tools.append(button(`Edit only subclass “${p.subclass}”`, () => onlyLike("subclass", p.subclass)));
  tools.append(button("Show in Simple", () => showInSimple(l)));
  card.append(tools);
  return card;
}
// Duplicate the layer, limited to features with this class (or subclass),
// placed just above it: editing the copy changes only "things like this".
function onlyLike(field, value) {
  const l = clone(M().map.getStyle().layers.find((x) => x.id === selected));
  const base = l.id;
  l.id = uniqueId(`${base}_${String(value).replace(/[^a-z0-9]+/gi, "_")}`);
  const before = l.filter;
  const match = ["==", ["get", field], value];
  l.filter = before ? ["all", before, match] : match;
  const baseMeta = { ...((fileLayer(base) || {}).metadata || l.metadata || {}) };
  delete baseMeta["movera:group"];
  l.metadata = { ...baseMeta, "movera:added": true, "movera:from": baseMeta["movera:from"] || base,
    "movera:title": `${titleOf({ id: base, metadata: fileLayer(base) && fileLayer(base).metadata })}: only ${field} ${value}` };
  X().added.push(l);
  const order = currentOrder(); order.splice(order.indexOf(base) + 1, 0, l.id);
  X().order = order;
  inspected = inspected ? { ...inspected, layer: l.id } : null;
  M().changed(); select(l.id);
  M().say(`Added ${l.id}: it draws only ${field} “${value}” above ${base}. Edit it here.`);
}
// The Simple tab's rows for this layer (its search finds them).
function showInSimple(l) {
  // An added layer (copy / "only class …") shows the Simple rows of the layer it came from.
  const from = (l.metadata || {})["movera:from"];
  const m = (fileLayer(l.id) || {}).metadata || (from && (fileLayer(from) || {}).metadata) || l.metadata || {};
  const q = m["movera:poi"] ? (m["movera:title"] || "").replace(/^Places: /, "").split(" ")[0]
    : m["movera:kind"] === "street" ? "streets:"
    : m["movera:kind"] ? ({ country: "countries:", city: "cities:", town: "towns:", village: "villages:", suburb: "suburbs", water: "water", park: "parks:", shield: "e-road shield" })[m["movera:kind"]] || m["movera:title"]
    : m["movera:road"] ? ({ minor: "residential:", path: "path / footway", tunnel: "tunnels", bridge: "bridges" })[m["movera:road"]] || `${m["movera:road"]}:`
    : (m["movera:title"] || l.id);
  document.getElementById("tabSimple").click();
  const box = document.getElementById("search");
  box.value = String(q).toLowerCase();
  box.dispatchEvent(new Event("input"));
}
function highlight(feature) {
  const map = M().map;
  const data = { type: "FeatureCollection", features: [{ type: "Feature", properties: {}, geometry: feature.geometry }] };
  if (!map.getSource("inspect-hl")) {
    map.addSource("inspect-hl", { type: "geojson", data });
    map.addLayer({ id: "inspect-hl-fill", type: "fill", source: "inspect-hl", filter: ["==", ["geometry-type"], "Polygon"],
      paint: { "fill-color": "#FF9500", "fill-opacity": 0.25 } });
    map.addLayer({ id: "inspect-hl-line", type: "line", source: "inspect-hl",
      paint: { "line-color": "#FF9500", "line-width": 6, "line-blur": 3, "line-opacity": 0.95 } });
    map.addLayer({ id: "inspect-hl-point", type: "circle", source: "inspect-hl", filter: ["==", ["geometry-type"], "Point"],
      paint: { "circle-radius": 14, "circle-color": "rgba(255,149,0,0.25)", "circle-stroke-color": "#FF9500", "circle-stroke-width": 3 } });
  } else map.getSource("inspect-hl").setData(data);
  for (const id of ["inspect-hl-fill", "inspect-hl-line", "inspect-hl-point"]) map.moveLayer(id);
  clearTimeout(highlight.t);
  highlight.t = setTimeout(() => {
    const src = map.getSource("inspect-hl");
    if (src) src.setData({ type: "FeatureCollection", features: [] });
  }, 2500);
}
function openFeature(f) {
  inspected = { layer: f.layer.id, props: f.properties || {}, geom: f.geometry && f.geometry.type,
    sourceLayer: f.sourceLayer || f.layer["source-layer"] || "" };
  highlight(f);
  closeChooser();
  if (!document.body.classList.contains("editing")) document.getElementById("edit").click();
  if (!document.body.classList.contains("pro")) document.getElementById("tabPro").click();
  const go = () => {
    selected = f.layer.id; render();
    // Bring the tapped layer's card to the top of the editor (the layer list sits above it).
    const hero = document.querySelector("#proLayer .phero");
    if (hero) requestAnimationFrame(() => hero.scrollIntoView({ block: "start" }));
  };
  spec ? go() : open().then(go);
}
// ---------- All in one: every layer that draws what was tapped ----------
// Owner 2026-12-13: a tap opens ONE panel with every layer that draws that thing or belongs to
// it (a motorway: its line, outline, tunnel / bridge, lane lines, names, shields, arrows), not a
// choice of one layer. The old chooser stays behind this flag.
const INSPECT_ALL_IN_ONE = true;
let combo = null;              // {ids: [...], f: tapped feature, also: [other tapped features]}
// Data layers whose features belong together (a road and its name / number).
const COMPANION = { transportation: ["transportation_name"], transportation_name: ["transportation"], water: ["water_name"], water_name: ["water"] };
// The properties shown first in each section (the rest under "Show all properties").
const KEY_PROPS = {
  line: ["line-color", "line-width", "line-opacity", "line-dasharray", "line-blur", "line-gap-width"],
  fill: ["fill-color", "fill-opacity", "fill-outline-color"],
  symbol: ["text-color", "text-size", "text-font", "text-halo-color", "text-halo-width", "icon-color", "icon-size", "icon-halo-color", "text-letter-spacing", "text-transform"],
  "fill-extrusion": ["fill-extrusion-color", "fill-extrusion-opacity", "fill-extrusion-height"],
  circle: ["circle-color", "circle-radius", "circle-opacity", "circle-stroke-color", "circle-stroke-width"],
  background: ["background-color", "background-opacity"],
  hillshade: ["hillshade-shadow-color", "hillshade-highlight-color", "hillshade-accent-color", "hillshade-exaggeration"],
};
// A small filter evaluator (the expression subset styles use). Anything it does not know counts as a match.
const UNKNOWN = Symbol("unknown");
function ev(e, f) {
  if (!Array.isArray(e)) return e;
  const [op, ...a] = e, P = f.properties || {};
  const v = (x) => ev(x, f);
  switch (op) {
    case "literal": return a[0];
    case "get": return a.length === 1 ? P[v(a[0])] : UNKNOWN;
    case "has": return a.length === 1 ? v(a[0]) in P : UNKNOWN;
    case "geometry-type": return (f.geometry && f.geometry.type) || UNKNOWN;
    case "zoom": return M().map.getZoom();
    case "!": { const x = v(a[0]); return x === UNKNOWN ? UNKNOWN : !x; }
    case "all": { let u = false; for (const x of a) { const r = v(x); if (r === UNKNOWN) u = true; else if (!r) return false; } return u ? UNKNOWN : true; }
    case "any": { let u = false; for (const x of a) { const r = v(x); if (r === UNKNOWN) u = true; else if (r) return true; } return u ? UNKNOWN : false; }
    case "==": case "!=": case "<": case "<=": case ">": case ">=": {
      // Old-style filter: ["==", "class", "motorway"] compares a property.
      const legacy = a.length === 2 && typeof a[0] === "string" && !Array.isArray(a[0]);
      const x = legacy ? (a[0] === "$type" ? (f.geometry || {}).type : P[a[0]]) : v(a[0]), y = v(a[1]);
      if (x === UNKNOWN || y === UNKNOWN) return UNKNOWN;
      return { "==": x === y, "!=": x !== y, "<": x < y, "<=": x <= y, ">": x > y, ">=": x >= y }[op];
    }
    case "match": {
      const x = v(a[0]); if (x === UNKNOWN) return UNKNOWN;
      for (let i = 1; i + 1 < a.length; i += 2) { const lab = a[i]; if (Array.isArray(lab) ? lab.includes(x) : lab === x) return v(a[i + 1]); }
      return v(a[a.length - 1]);
    }
    case "case": { for (let i = 0; i + 1 < a.length; i += 2) { const c = v(a[i]); if (c === UNKNOWN) return UNKNOWN; if (c) return v(a[i + 1]); } return v(a[a.length - 1]); }
    case "coalesce": { for (const x of a) { const r = v(x); if (r !== undefined && r !== null) return r; } return null; }
    case "in": {
      if (typeof a[0] === "string" && a.length > 2) return a.slice(1).includes(P[a[0]]); // old-style
      const n = v(a[0]), h = v(a[1]); if (n === UNKNOWN || h === UNKNOWN || h == null) return UNKNOWN;
      return typeof h === "string" ? h.includes(n) : Array.isArray(h) ? h.includes(n) : UNKNOWN;
    }
    case "slice": { const x = v(a[0]); if (typeof x !== "string" && !Array.isArray(x)) return x == null ? "" : UNKNOWN; return x.slice(v(a[1]), a.length > 2 ? v(a[2]) : undefined); }
    case "index-of": { const n = v(a[0]), h = v(a[1]); return typeof h === "string" || Array.isArray(h) ? h.indexOf(n) : (h == null ? -1 : UNKNOWN); }
    case "downcase": { const x = v(a[0]); return typeof x === "string" ? x.toLowerCase() : x; }
    case "to-number": { for (const x of a) { const n = Number(v(x)); if (x !== undefined && Number.isFinite(n) && v(x) !== "" && v(x) !== null) return n; } return 0; }
    case "concat": return a.map(v).join("");
    default: return UNKNOWN;
  }
}
const passes = (filter, f) => { if (!filter) return true; try { const r = ev(filter, f); return r === UNKNOWN || !!r; } catch (e) { return true; } };
// Every layer that draws features like f: same data layer and class (and its companion data layer).
function relatedLayers(f) {
  const map = M().map;
  const S = f.sourceLayer || f.layer["source-layer"], C = (f.properties || {}).class;
  const tapped = f.layer.id;
  if (!S) return [tapped];
  const samples = (sl) => {
    const out = sl === S ? [f] : [];
    try {
      for (const x of map.querySourceFeatures(f.layer.source || "openmaptiles", { sourceLayer: sl })) {
        if (C === undefined || (x.properties || {}).class === C) out.push(x);
        if (out.length > 600) break;
      }
    } catch (e) { /* not a vector source */ }
    return out;
  };
  const ids = [];
  const layers = map.getStyle().layers.filter((l) => !l.id.startsWith("inspect-")).reverse(); // top of the map first
  for (const sl of [S, ...(COMPANION[S] || [])]) {
    const sm = samples(sl);
    for (const l of layers) if (l["source-layer"] === sl && !ids.includes(l.id) && sm.some((x) => passes(l.filter, x))) ids.push(l.id);
  }
  // The style's own layers first (the motorway before its added lane lines), then added ones.
  const added = (id) => { const l = map.getLayer(id); return !!(l && l.metadata && l.metadata["movera:added"]); };
  let all = [tapped, ...ids.filter((id) => id !== tapped)];
  // A one-way street: its marks section first (owner: "tap a one-way street → the one-way arrows").
  const ow = (f.properties || {}).oneway;
  if (ow === 1 || ow === -1) { const first = ["road_oneway", "marks_oneway_line"].filter((id) => all.includes(id)); all = [...first, ...all.filter((id) => !first.includes(id))]; }
  return [...all.filter((id) => !added(id)), ...all.filter(added)];
}
function openCombo(f, also = []) {
  inspected = { layer: f.layer.id, props: f.properties || {}, geom: f.geometry && f.geometry.type,
    sourceLayer: f.sourceLayer || f.layer["source-layer"] || "" };
  combo = { ids: relatedLayers(f), f, also };
  selected = f.layer.id;
  highlight(f);
  closeChooser();
  if (!document.body.classList.contains("editing")) document.getElementById("edit").click();
  if (!document.body.classList.contains("pro")) document.getElementById("tabPro").click();
  const go = () => { render(); const top = document.querySelector("#proLayer .pcard"); if (top) requestAnimationFrame(() => top.scrollIntoView({ block: "start" })); };
  spec ? go() : open().then(go);
}
function comboSection(id, isOpen) {
  const map = M().map;
  const l = map.getStyle().layers.find((x) => x.id === id);
  const d = document.createElement("details"); d.className = "combo"; d.open = isOpen; d.dataset.layer = id;
  const sum = document.createElement("summary");
  sum.innerHTML = `${esc(titleOf(l.metadata ? l : (fileLayer(id) || l)))} <small>${esc(l.type)} · <code>${esc(id)}</code></small>`;
  d.append(sum);
  const body = document.createElement("div"); body.className = "combobody";
  // Marks layers: the marks picker (kind, shape, colour, size, …) first.
  const markKind = window.MoveraMarks && window.MoveraMarks.kindOfLayer(id);
  if (markKind && M().marksRows) body.append(...M().marksRows(markKind));
  const kindOf = (prop) => (spec[`paint_${l.type}`] || {})[prop] ? "paint" : (spec[`layout_${l.type}`] || {})[prop] ? "layout" : null;
  const shown = new Set();
  for (const prop of KEY_PROPS[l.type] || []) {
    const kind = kindOf(prop); if (!kind) continue;
    const def = spec[`${kind}_${l.type}`][prop];
    if (unmet(id, def).length) continue;   // e.g. icon-color on a layer without icons
    body.append(controlFor(id, kind, prop, def)); shown.add(prop);
  }
  const more = document.createElement("details"); more.className = "combomore";
  const ms = document.createElement("summary"); ms.textContent = "Show all properties"; more.append(ms);
  more.addEventListener("toggle", () => {
    if (!more.open || more.dataset.built) return;
    more.dataset.built = "1";
    for (const kind of ["paint", "layout"]) for (const [prop, def] of Object.entries(spec[`${kind}_${l.type}`] || {})) {
      if (prop === "visibility" || shown.has(prop)) continue;
      more.append(controlFor(id, kind, prop, def));
    }
  });
  const tools = document.createElement("div"); tools.className = "ptools";
  tools.append(button("Only this layer", () => { combo = null; select(id); }, "linkish"));
  body.append(more, tools);
  d.append(body);
  return d;
}
function renderCombo(pane) {
  const map = M().map;
  combo.ids = combo.ids.filter((id) => map.getLayer(id));
  const first = map.getStyle().layers.find((x) => x.id === combo.ids[0]);
  if (!first) { combo = null; return false; }
  pane.append(featureCard(first));
  const h = document.createElement("p"); h.className = "hint comboHead";
  h.textContent = `${combo.ids.length} layer${combo.ids.length > 1 ? "s" : ""} draw this. Each shows its main settings; "Show all properties" for the rest.`;
  pane.append(h);
  combo.ids.forEach((id, i) => pane.append(comboSection(id, i < 3)));
  if (combo.also.length) {
    const also = document.createElement("div"); also.className = "ptools";
    const t = document.createElement("span"); t.className = "hint"; t.textContent = "Also under your finger:";
    also.append(t);
    for (const g of combo.also) also.append(button(titleOf(g.layer.metadata ? g.layer : (fileLayer(g.layer.id) || g.layer)), () => openCombo(g, combo.also.filter((x) => x !== g)), "linkish"));
    pane.append(also);
  }
  return true;
}
function closeChooser() { const c = document.getElementById("inspectPick"); if (c) c.hidden = true; }
function onTap(e) {
  if (!inspecting || (window.MoveraColours && window.MoveraColours.picking)) return;
  const map = M().map;
  const pad = 8;
  const hits = map.queryRenderedFeatures([[e.point.x - pad, e.point.y - pad], [e.point.x + pad, e.point.y + pad]])
    .filter((f) => !f.layer.id.startsWith("inspect-"));
  const seen = new Set(), unique = [];
  for (const f of hits) if (!seen.has(f.layer.id)) { seen.add(f.layer.id); unique.push(f); }
  if (!unique.length) { M().say("Nothing here to edit (only the background)."); return; }
  if (INSPECT_ALL_IN_ONE) {
    // The top thing drives the panel; other things under the finger (another data layer or class) are links.
    const key = (f) => `${f.sourceLayer || f.layer["source-layer"] || f.layer.id}|${(f.properties || {}).class}`;
    const top = unique[0], k0 = key(top), seenK = new Set([k0]), also = [];
    for (const f of unique.slice(1)) { const k = key(f); if (!seenK.has(k)) { seenK.add(k); also.push(f); } }
    openCombo(top, also.slice(0, 5));
    return;
  }
  if (unique.length === 1) { openFeature(unique[0]); return; }
  const box = document.getElementById("inspectPick");
  box.innerHTML = "";
  const head = document.createElement("div"); head.className = "ipHead"; head.textContent = "What did you tap?";
  box.append(head);
  for (const f of unique.slice(0, 8)) {
    const name = NAME(f.properties || {});
    const b = button(`${titleOf(f.layer.metadata ? f.layer : (fileLayer(f.layer.id) || f.layer))}${name ? " · " + name : ""}`, () => openFeature(f), "ipItem");
    b.onmouseenter = () => highlight(f);
    box.append(b);
  }
  box.append(button("Cancel", closeChooser, "ipItem cancel"));
  box.hidden = false;
}
function setInspect(on) {
  inspecting = on;
  document.body.classList.toggle("inspect", on);
  const b = document.getElementById("inspectBtn");
  if (b) b.setAttribute("aria-pressed", String(on));
  if (!on) closeChooser();
  // Phone: the editor sheet covers most of the map, so tuck it away to free the map for tapping.
  if (on && matchMedia("(max-width: 759px)").matches && document.body.classList.contains("editing")) document.getElementById("edit").click();
  M().say(on ? "Tap to inspect: tap anything on the map to edit it. Moving the map still works by dragging." : "");
}

window.MoveraPro = {
  apply,
  open,
  refresh() { if (spec && document.body.classList.contains("pro")) render(); },
};
document.addEventListener("DOMContentLoaded", () => {
  const s = document.getElementById("proSearch");
  if (s) s.addEventListener("input", () => { if (spec) render(); });
  const simple = document.getElementById("tabSimple"), pro = document.getElementById("tabPro");
  const show = (isPro) => {
    document.body.classList.toggle("pro", isPro);
    simple.setAttribute("aria-selected", String(!isPro)); pro.setAttribute("aria-selected", String(isPro));
    if (isPro && window.__movera) open();
  };
  simple.onclick = () => show(false);
  pro.onclick = () => show(true);
  const ib = document.getElementById("inspectBtn");
  if (ib) ib.onclick = () => setInspect(!inspecting);
  const wait = setInterval(() => {
    if (window.__movera && window.__movera.map) { clearInterval(wait); window.__movera.map.on("click", onTap); }
  }, 200);
});
})();
