// MAP-STYLE step 1: the live map and its style editor (design only).
//
// The style (movera-style.json) names, per layer, its group, title, palette
// keys and which properties are its colour, outline, opacity and size
// (metadata movera:*). Everything the editor changes is a "settings"
// object that lives in the link (#z=..., deflate + base64url), never in the
// browser's storage:
//   p      preset (A-D, or E/F when saved)
//   g      global settings (fonts, sizes, night mode, 3D, ...)
//   P      palette edits {paletteKey: colour}  (the section shortcuts)
//   L      per-layer edits {layerId: {v, c, o, op, s, mn, mx, w}} (All layers;
//          wins over the palette)
//   saved  {E, F}: designs saved as presets, carried in the same link
/* global maplibregl */
(() => {
'use strict';

// ---------- Presets ----------
// Core colours per preset; derive() fills every other palette key. B is the
// style file's own palette.
const PRESETS = {
  // A: light and clean (Uber-like): greys, white roads, quiet water.
  A: { bg: "#F6F6F6", water: "#D4DADF", waterLabel: "#6E7A85", park: "#E6EBE4",
       landuse: "#F0F0F0", ice: "#FFFFFF", building: "#E9E9E9", buildingLine: "#DEDEDE",
       motorway: "#FFFFFF", motorwayCasing: "#C9C9C9", primary: "#FFFFFF", secondary: "#FFFFFF",
       minor: "#FFFFFF", roadOutline: "#D9D9D9", path: "#DADADA", rail: "#CFCFCF",
       boundary: "#B5B5B5", label: "#2E2E2E", labelSoft: "#757575", halo: "#FFFFFF",
       roadLabel: "#555555", accent: "#3C3C3C", parkLabel: "#5E7D63",
       shield: "#6B6B6B", shieldText: "#FFFFFF" },
  B: null,
  // C: dark.
  C: { bg: "#16181C", water: "#0E2236", waterLabel: "#6FA3D9", park: "#1B2620",
       landuse: "#1B1D22", ice: "#2A2D33", building: "#23262C", buildingLine: "#2C3037",
       motorway: "#2F5D99", motorwayCasing: "#1E3F6B", primary: "#3A3F48", secondary: "#33373F",
       minor: "#2E3239", roadOutline: "#202328", path: "#3A3F48", rail: "#3A3F48",
       boundary: "#5A616C", label: "#E6E8EB", labelSoft: "#9BA2AD", halo: "#16181C",
       roadLabel: "#B9BEC6", accent: "#4DA3FF", parkLabel: "#7FBF8E",
       shield: "#2F5D99", shieldText: "#FFFFFF", dark: true },
  // D: friendly (owner's reference screenshots; our own colours).
  D: { bg: "#F6F7F7", water: "#9ADCF8", waterLabel: "#1E6FD0", park: "#BFEBC8",
       landuse: "#F1F3F3", ice: "#FFFFFF", building: "#E4E6E8", buildingLine: "#E4E6E8",
       motorway: "#8E949B", motorwayCasing: "#787E86", primary: "#D5D8DC", secondary: "#D5D8DC",
       minor: "#DADDE0", roadOutline: "#BCC1C7", path: "#CDD1D6", rail: "#C3C7CC",
       boundary: "#9AA0A8", label: "#3E4349", labelSoft: "#5E646B", halo: "#FFFFFF",
       roadLabel: "#4A4F55", accent: "#1E6FD0", parkLabel: "#2E9E4F",
       shield: "#2E9E4F", shieldText: "#FFFFFF" },
};
// E (presets.js): the "navigation" look, with its own per-layer edits and extra layers.
const PE = (window.MoveraPresets || {}).E;
if (PE) PRESETS.E = PE.palette;
// What a preset starts with besides its colours.
const PRESET_G = { D: { rw: 1.2, ls: 1.3, f: "nunito" }, ...(PE ? { E: PE.g } : {}) };
const PRESET_L = PE ? { E: PE.L } : {};
const PRESET_X = PE ? { E: PE.X } : {};
// The two places to save your own design (★1, ★2). Before preset E existed they were "E" and "F".
const SLOTS = ["S1", "S2"];
const isSlot = (p) => SLOTS.includes(p);

// Every font is served from fonts/ next to the page (one glyphs URL), so
// each label class can have its own.
const FONTS = {
  noto: { name: "Noto Sans", regular: "Noto Sans Regular", bold: "Noto Sans Bold", italic: "Noto Sans Italic" },
  inter: { name: "Inter", regular: "Inter Regular", bold: "Inter SemiBold", italic: "Inter Regular" },
  opensans: { name: "Open Sans", regular: "Open Sans Regular", bold: "Open Sans Bold", italic: "Open Sans Regular" },
  nunito: { name: "Nunito (rounded)", regular: "Nunito Bold", bold: "Nunito ExtraBold", italic: "Nunito ExtraBold" },
};
const GLYPHS = new URL("fonts/", location.href).href + "{fontstack}/{range}.pbf";
const DASHES = { solid: [1, 0], dash: [3, 2], dot: [0.6, 1.6], long: [6, 2], dashdot: [4, 1.5, 0.6, 1.5] };

const G_DEFAULTS = {
  pz: false,
  // direction arrows (one-way streets, motorways): shape ("" = as designed), size ×, opacity, spacing, from zoom, own image
  ash: "", asz: 1, aop: 1, asp: null, amz: null, acustom: null,
  rw: 1, ls: 1, f: "noto", sat: 1, bri: 1, night: false, lsp: 0, upper: false, density: 0,
  oneway: true, tunnelDash: true, b3d: false, bh: 1, bhc: false, pitch: 0, bearing: 0,
  // 3D buildings
  bmin: 0, boff: 0, bhmax: 120, bvg: true, lm: false, lmh: 60,
  // light
  la: 210, lp: 30, li: 0.5, lanchor: "viewport",
  // relief
  terrain: false, tex: 1.3, hs: false, hsi: 0.35, hsdir: 335,
  // sky and fog
  sky: true, shb: 0.6, hfb: 0.5, fgb: 0.4, atm: 0.6,
  // camera
  fov: 36.87,
};

// ---------- Colours ----------
const hex2 = (n) => Math.round(Math.max(0, Math.min(255, n))).toString(16).padStart(2, "0");
function rgb(hex) {
  const h = hex.replace("#", "");
  return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));
}
const toHex = ([r, g, b]) => `#${hex2(r)}${hex2(g)}${hex2(b)}`.toUpperCase();
function mix(a, b, t) {
  const x = rgb(a), y = rgb(b);
  return toHex(x.map((v, i) => v + (y[i] - v) * t));
}
function hsl([r, g, b]) {
  r /= 255; g /= 255; b /= 255;
  const max = Math.max(r, g, b), min = Math.min(r, g, b), l = (max + min) / 2;
  if (max === min) return [0, 0, l];
  const d = max - min, s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
  const h = max === r ? (g - b) / d + (g < b ? 6 : 0) : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
  return [h / 6, s, l];
}
function fromHsl([h, s, l]) {
  const f = (n) => {
    const k = (n + h * 12) % 12, a = s * Math.min(l, 1 - l);
    return 255 * (l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1)));
  };
  return [f(0), f(8), f(4)];
}
const clamp01 = (v) => Math.max(0, Math.min(1, v));

function derive(core) {
  const p = { ...core };
  const dark = !!core.dark;
  const d = (k, v) => { if (!p[k]) p[k] = v; };
  d("landuse", mix(p.bg, dark ? "#FFFFFF" : "#000000", 0.03));
  d("forest", mix(p.park, dark ? "#000000" : "#2E7D32", 0.12));
  d("grass", p.park);
  d("farmland", mix(p.bg, p.park, 0.45));
  d("sand", dark ? mix(p.bg, "#C2A35A", 0.18) : mix(p.bg, "#E8D59A", 0.45));
  d("wetland", mix(p.park, p.water, 0.35));
  d("glacier", p.ice || "#FFFFFF");
  d("rock", mix(p.bg, dark ? "#FFFFFF" : "#000000", 0.06));
  d("residential", p.landuse);
  d("industrial", mix(p.landuse, "#8E5BD0", 0.06));
  d("cemetery", mix(p.bg, p.park, 0.7));
  d("hospital", mix(p.bg, "#E0444E", dark ? 0.12 : 0.1));
  d("school", mix(p.bg, "#D9A520", dark ? 0.1 : 0.12));
  d("sport", mix(p.bg, p.park, 0.8));
  d("waterway", p.water);
  d("trunk", p.motorway); d("trunkCasing", p.motorwayCasing);
  d("tertiary", p.secondary); d("service", p.minor);
  for (const k of ["primary", "secondary", "tertiary", "minor", "service"]) d(`${k}Casing`, p.roadOutline);
  d("cycleway", p.accent);
  d("tunnel", mix(p.minor, p.bg, 0.4));
  d("bridgeOutline", mix(p.roadOutline, dark ? "#FFFFFF" : "#000000", 0.15));
  d("oneway", p.roadLabel);
  d("transit", mix(p.rail, p.accent, 0.35));
  d("ferry", mix(p.water, p.accent, 0.5));
  d("boundaryRegion", mix(p.boundary, p.bg, 0.4));
  d("labelCountry", p.labelSoft); d("labelCity", p.label); d("labelTown", p.label);
  d("labelVillage", p.label); d("labelSuburb", p.labelSoft); d("labelStreet", p.roadLabel);
  d("labelWater", p.waterLabel); d("labelPark", p.parkLabel); d("labelPoi", p.roadLabel);
  const lift = (c) => (dark ? mix(c, "#FFFFFF", 0.2) : c);
  d("poiFood", lift("#E8772E")); d("poiShop", lift("#8E5BD0")); d("poiTransport", p.accent);
  d("poiHealth", lift("#E0444E")); d("poiEducation", lift("#B7862B")); d("poiTourism", lift("#2E9E6B"));
  // Water edges, 3D, relief, light and sky.
  d("waterOutline", mix(p.water, dark ? "#FFFFFF" : "#000000", 0.15));
  d("waterGlow", mix(p.water, dark ? "#000000" : "#FFFFFF", 0.35));
  d("landmark", mix(p.building, p.accent, 0.55));
  d("b3dLow", p.building);
  d("b3dHigh", mix(p.building, p.accent, 0.4));
  d("hsShadow", dark ? "#000000" : "#5A6472");
  d("hsHighlight", dark ? "#3A3F48" : "#FFFFFF");
  d("hsAccent", dark ? "#1C1F24" : "#7A8494");
  d("light", "#FFFFFF");
  d("sky", dark ? "#0B1220" : mix(p.water, "#FFFFFF", 0.35));
  d("horizon", dark ? "#1C2433" : mix(p.bg, "#FFFFFF", 0.5));
  d("fog", p.bg);
  return p;
}

// Night mode, saturation and brightness on every colour, so the exported
// style is what is shown.
function finalColour(hex, g) {
  if (!hex || hex[0] !== "#") return hex;
  let [h, s, l] = hsl(rgb(hex));
  if (g.night) l = 0.07 + (1 - l) * 0.83;
  s = clamp01(s * g.sat);
  l = clamp01(l * g.bri);
  return toHex(fromHsl([h, s, l]));
}

// ---------- Street-level area (Sweden, France) ----------
const DETAIL = [
  [[11.0,58.9],[11.8,59.9],[12.5,60.6],[12.9,61.4],[12.1,61.7],[12.0,63.0],[12.6,64.1],[14.0,64.5],
   [14.6,66.1],[16.6,67.6],[18.0,68.5],[20.3,69.1],[23.4,67.9],[23.6,66.4],[24.2,65.8],[22.0,65.0],
   [19.0,63.2],[17.4,62.3],[17.5,60.6],[18.8,60.1],[19.3,59.7],[19.5,58.2],[19.0,56.9],[16.7,56.4],
   [16.4,56.0],[14.4,55.3],[12.8,55.2],[12.4,56.1],[11.9,57.6],[11.0,58.3]],
  [[-1.8,43.4],[-4.8,47.9],[-4.9,48.6],[-1.4,48.7],[-1.9,49.7],[1.6,50.95],[2.5,51.1],[4.2,49.95],
   [5.8,49.5],[8.2,48.97],[7.6,47.6],[6.9,47.4],[5.95,46.1],[7.0,45.9],[6.6,45.1],[7.0,44.2],
   [7.55,43.75],[6.2,43.0],[3.2,43.1],[3.1,42.4],[1.7,42.5],[-0.3,42.8],[-1.8,43.3]],
  [[8.5,41.3],[9.6,41.4],[9.6,43.0],[8.5,42.4]],
];
const CAP_OUTSIDE = 6, MAX_INSIDE = 19;
function inside([x, y], poly) {
  let hit = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [xi, yi] = poly[i], [xj, yj] = poly[j];
    if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) hit = !hit;
  }
  return hit;
}
const detailed = (c) => DETAIL.some((p) => inside([c.lng, c.lat], p));
const VIEWS = {
  stockholm: { center: [18.0686, 59.3293], zoom: 14 },
  paris: { center: [2.3522, 48.8566], zoom: 14 },
  world: { center: [10, 30], zoom: 2 },
  sodertalje: { center: [17.6253, 59.1955], zoom: 12 }, // shots only
  chamonix: { center: [6.87, 45.9], zoom: 12.3 }, // shots only (terrain)
};
const NOTE = {
  en: (d) => d ? "Sweden / France: street level (zoom up to 19)" : "Outside Sweden / France: zoom capped at 6",
  sv: (d) => d ? "Sverige / Frankrike: gatunivå (zoom upp till 19)" : "Utanför Sverige / Frankrike: zoom högst 6",
  fr: (d) => d ? "Suède / France : niveau rue (zoom jusqu'à 19)" : "Hors Suède / France : zoom limité à 6",
};

// ---------- Settings and the link ----------
const clone = (o) => JSON.parse(JSON.stringify(o));
function presetStart(p, saved) {
  if (isSlot(p) && saved && saved[p]) return { ...clone(saved[p]), p, saved };
  if (isSlot(p)) p = "D";
  return { p, g: { ...G_DEFAULTS, ...(PRESET_G[p] || {}) }, P: {}, L: clone(PRESET_L[p] || {}), X: clone(PRESET_X[p] || {}), saved: saved || {} };
}
const b64url = (buf) => btoa(String.fromCharCode(...new Uint8Array(buf)))
  .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const unb64url = (s) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
async function pack(obj) {
  const stream = new Blob([JSON.stringify(obj)]).stream().pipeThrough(new CompressionStream("deflate-raw"));
  return b64url(await new Response(stream).arrayBuffer());
}
async function unpack(text) {
  const stream = new Blob([unb64url(text)]).stream().pipeThrough(new DecompressionStream("deflate-raw"));
  return JSON.parse(await new Response(stream).text());
}
// Links made before the full editor (#s={p,c,rw,ls,bo,b3d,f}).
function fromOldLink(s) {
  const n = presetStart(s.p || "D");
  Object.assign(n.g, { rw: s.rw ?? n.g.rw, ls: s.ls ?? n.g.ls, f: s.f || n.g.f, b3d: !!s.b3d });
  n.P = { ...(s.c || {}) };
  if (s.c && s.c.roadOutline) delete n.P.roadOutline;
  if (s.bo != null && s.bo !== 1) n.L.building = { op: s.bo };
  return n;
}

const params = new URLSearchParams(location.search);
let lang = params.get("lang") || "en";
let settings = presetStart(params.get("variant") || "D");
let startView = VIEWS[params.get("view")] || VIEWS.stockholm;
let startCamera = {};
if (params.get("shot") === "1") document.body.classList.add("shot");

async function readLink() {
  const hash = new URLSearchParams(location.hash.slice(1));
  try {
    if (hash.get("z")) {
      const un = await unpack(hash.get("z"));
      // Links from before preset E: the saved designs E / F are now ★1 / ★2.
      if (un.saved && (un.saved.E || un.saved.F)) {
        if (un.saved.E) { un.saved.S1 = un.saved.E; delete un.saved.E; }
        if (un.saved.F) { un.saved.S2 = un.saved.F; delete un.saved.F; }
        if (un.p === "E") un.p = "S1"; else if (un.p === "F") un.p = "S2";
      } else if (un.p === "F") un.p = "D";
      const start = presetStart(un.p || "D");
      settings = { ...start, ...un, g: { ...start.g, ...(un.g || {}) } };
    }
    else if (hash.get("s")) settings = fromOldLink(JSON.parse(hash.get("s")));
  } catch (e) { console.warn("link not readable; starting from the preset", e); }
  settings.g = { ...G_DEFAULTS, ...settings.g };
  settings.P = settings.P || {}; settings.L = settings.L || {}; settings.X = settings.X || {}; settings.saved = settings.saved || {};
  if (hash.get("lang")) lang = hash.get("lang");
  if (hash.get("m")) {
    const [lng, lat, zoom, pitch, bearing] = hash.get("m").split(",").map(Number);
    if ([lng, lat, zoom].every(Number.isFinite)) startView = { center: [lng, lat], zoom };
    if (Number.isFinite(pitch)) startCamera.pitch = pitch;
    if (Number.isFinite(bearing)) startCamera.bearing = bearing;
  }
  if (settings.g.pitch && startCamera.pitch == null) startCamera.pitch = settings.g.pitch;
  if (settings.g.bearing && startCamera.bearing == null) startCamera.bearing = settings.g.bearing;
}

// ---------- Applying settings to a map ----------
let fileStyle = null; // the style as loaded: base values per layer
const base = {};
function palette(s) {
  const preset = isSlot(s.p) ? (s.saved[s.p] || {}).p || "D" : s.p;
  const core = PRESETS[preset];
  const full = core ? derive(core) : { ...fileStyle.metadata["movera:palette"] };
  return { ...full, ...s.P };
}
function scaled(value, k) {
  if (k === 1 || value == null) return value;
  if (typeof value === "number") return +(value * k).toFixed(3);
  if (Array.isArray(value) && value[0] === "interpolate") {
    return value.map((v, i) => (i >= 4 && i % 2 === 0 && typeof v === "number") ? +(v * k).toFixed(3) : v);
  }
  return value;
}
const RANK_LIMIT = { "-3": 2, "-2": 4, "-1": 10, "0": 30, "1": 70, "2": 999 };

// ---------- Per-zoom values (keyframes) ----------
// A setting is either a plain value or {k: [[zoom, value], ...], m: "s"|"t"}
// (smooth or steps). The map gets a MapLibre zoom expression built from it;
// the export keeps those expressions.
const isKf = (v) => v && typeof v === "object" && Array.isArray(v.k);
function at(v, z) {
  if (!isKf(v)) return v;
  const k = v.k;
  if (!k.length) return undefined;
  if (z == null) z = k[0][0];
  if (z <= k[0][0]) return k[0][1];
  if (z >= k[k.length - 1][0]) return k[k.length - 1][1];
  if (v.m === "t") {
    // Steps: the last keyframe at or below this zoom (as MapLibre's "step").
    let out = k[0][1];
    for (const [kz, kv] of k) if (z >= kz) out = kv;
    return out;
  }
  for (let i = 0; i < k.length - 1; i++) {
    const [z0, a0] = k[i], [z1, a1] = k[i + 1];
    if (z >= z0 && z <= z1) {
      const t = (z - z0) / (z1 - z0);
      return typeof a0 === "number" ? a0 + (a1 - a0) * t : mix(a0, a1, t);
    }
  }
  return k[k.length - 1][1];
}
function withKey(v, z, value) {
  z = Math.round(z * 10) / 10;
  const k = (isKf(v) ? v.k : []).filter(([kz]) => Math.abs(kz - z) > 0.05);
  k.push([z, value]); k.sort((p, q) => p[0] - q[0]);
  return { k, m: isKf(v) ? v.m : "s" };
}
const kfZooms = (...vs) => [...new Set(vs.filter(isKf).flatMap((v) => v.k.map(([z]) => z)))].sort((p, q) => p - q);
const anyStep = (...vs) => vs.some((v) => isKf(v) && v.m === "t");
const anyKf = (...vs) => vs.some(isKf);
// The value of a (base) style size at zoom z: number, or a zoom interpolate.
function evalBase(e, z) {
  if (typeof e === "number") return e;
  if (!Array.isArray(e) || e[0] !== "interpolate") return e;
  const [kind, exp] = e[1], stops = [];
  for (let i = 3; i < e.length; i += 2) stops.push([e[i], e[i + 1]]);
  if (z <= stops[0][0]) return stops[0][1];
  if (z >= stops[stops.length - 1][0]) return stops[stops.length - 1][1];
  for (let i = 0; i < stops.length - 1; i++) {
    const [z0, v0] = stops[i], [z1, v1] = stops[i + 1];
    if (z >= z0 && z <= z1) {
      const t = kind === "exponential" && exp !== 1
        ? (Math.pow(exp, z - z0) - 1) / (Math.pow(exp, z1 - z0) - 1) : (z - z0) / (z1 - z0);
      return v0 + (v1 - v0) * t;
    }
  }
  return stops[stops.length - 1][1];
}
const baseStops = (e) => Array.isArray(e) && e[0] === "interpolate" ? e.filter((_, i) => i >= 3 && i % 2 === 1) : [];
// A zoom expression for fn(z), over the keyframes of `vs` (plus `extra`
// zooms, e.g. a base curve's stops); a plain value when none is per zoom.
function zoomExpr(vs, fn, extra = [], round = 3) {
  const fix = (x) => (typeof x === "number" ? +x.toFixed(round) : x);
  if (!anyKf(...vs)) return fix(fn(null));
  const keys = kfZooms(...vs);
  if (anyStep(...vs)) {
    const e = ["step", ["zoom"], fix(fn(keys[0]))];
    for (const z of keys.slice(1)) e.push(z, fix(fn(z)));
    return e;
  }
  const zs = [...new Set([...keys, ...extra, ...Array.from({ length: 23 }, (_, i) => i)])]
    .filter((z) => z >= 0 && z <= 22).sort((p, q) => p - q);
  const e = ["interpolate", ["linear"], ["zoom"]];
  for (const z of zs) e.push(z, fix(fn(z)));
  return e;
}

function applyTo(map, s) {
  const g = s.g, pal = palette(s);
  const colourAt = (c, z) => finalColour(at(c, z), { night: g.night, sat: at(g.sat, z), bri: at(g.bri, z) });
  const colourExpr = (c) => zoomExpr([c, g.sat, g.bri], (z) => colourAt(c, z));
  const num = (v) => zoomExpr([v], (z) => at(v, z));
  const H = (prop) => ["coalesce", ["get", prop], 0];
  for (const l of fileStyle.layers) {
    const meta = l.metadata, o = s.L[l.id] || {}, b = base[l.id];
    // Colours: layer edit > palette edit > preset; then night / saturation / brightness.
    for (const [prop, key] of Object.entries(meta["movera:paint"])) {
      let c = pal[key];
      if (prop === meta["movera:main"] && o.c) c = o.c;
      if (prop === meta["movera:outline"] && o.o) c = o.o;
      if (l.id === "building_3d" && prop === "fill-extrusion-color" && g.bhc) {
        // Colour from height: low colour at the ground, high colour from g.bhmax up.
        map.setPaintProperty(l.id, prop, ["interpolate", ["linear"], H("render_height"),
          0, colourAt(o.c || pal.b3dLow, 16), Math.max(1, g.bhmax), colourAt(pal.b3dHigh, 16)]);
      } else map.setPaintProperty(l.id, prop, colourExpr(c));
    }
    if (meta["movera:opacity"]) map.setPaintProperty(l.id, meta["movera:opacity"], num(o.op ?? b.opacity));
    // Sizes: the layer's own scale, times the global road / label scale (and
    // a road outline's own width).
    const sizeProp = meta["movera:size"];
    if (sizeProp) {
      const parts = [o.s ?? 1];
      if (meta["movera:group"] === "Roads" && l.type === "line") parts.push(g.rw);
      if (meta["movera:part"] === "casing" && o.cs != null) parts.push(o.cs);
      if (meta["movera:label"]) parts.push(g.ls);
      const k = (z) => parts.reduce((acc, v) => acc * at(v, z), 1);
      const value = anyKf(...parts)
        ? zoomExpr(parts, (z) => evalBase(b.size, z) * k(z), baseStops(b.size))
        : scaled(b.size, k(null));
      if (l.type === "symbol") map.setLayoutProperty(l.id, sizeProp, value);
      else map.setPaintProperty(l.id, sizeProp, value);
    }
    if (l.type === "line") {
      const dash = o.dash ? DASHES[o.dash] : (l.id === "road_tunnel" ? (g.tunnelDash ? [2, 1.5] : [1, 0]) : b.dash);
      if (dash) map.setPaintProperty(l.id, "line-dasharray", dash);
      else if (o.dash === undefined && b.dash === undefined) map.setPaintProperty(l.id, "line-dasharray", undefined);
      // Every optional edit also writes the file's value when it is not set, so undo / reset take it back.
      const fileBlur = l.paint && l.paint["line-blur"];
      if (o.blur == null) map.setPaintProperty(l.id, "line-blur", fileBlur ?? 0);
      else if (isKf(o.blur) && Array.isArray(fileBlur)) {
        // The style's blur changes with zoom: keyframes apply between the first and last one; the curve holds outside.
        const ks = o.blur.k.map(([kz]) => kz), lo = Math.min(...ks), hi = Math.max(...ks);
        map.setPaintProperty(l.id, "line-blur", zoomExpr([o.blur], (z) => (z === null || (z >= lo && z <= hi)) ? at(o.blur, z) : evalBase(fileBlur, z), baseStops(fileBlur)));
      } else map.setPaintProperty(l.id, "line-blur", num(o.blur));
    }
    // Visibility (some layers start hidden) and zoom range.
    let visible = o.v ?? b.visible;
    if (l.id === "building") visible = (o.v !== false) && (!g.b3d || g.bmin > 0);
    if (l.id === "building_3d") visible = (o.v !== false) && g.b3d;
    if (l.id === "building_landmark") visible = (o.v !== false) && g.b3d && g.lm;
    if (l.id === "road_oneway") visible = visible && g.oneway;
    if (l.id === "hillshade") visible = (o.v !== false) && g.hs;
    map.setLayoutProperty(l.id, "visibility", visible ? "visible" : "none");
    map.setLayerZoomRange(l.id, o.mn ?? b.minzoom, o.mx ?? b.maxzoom);
    if (meta["movera:label"]) {
      const font = FONTS[o.ff || g.f] || FONTS.noto;
      const role = o.w || meta["movera:font"];
      map.setLayoutProperty(l.id, "text-font", [font[role] || font.regular]);
      if (!meta["movera:keepText"]) map.setLayoutProperty(l.id, "text-field",
        ["coalesce", ["get", `name:${lang}`], ["get", "name:latin"], ["get", "name"]]);
      map.setLayoutProperty(l.id, "text-letter-spacing", zoomExpr([g.lsp], (z) => b.spacing + at(g.lsp, z)));
      // Case: the layer's own choice; else "uppercase for areas"; else as designed.
      map.setLayoutProperty(l.id, "text-transform",
        o.tt || (meta["movera:area"] && g.upper ? "uppercase" : b.transform));
      map.setLayoutProperty(l.id, "text-max-width", o.mw != null ? num(o.mw) : (l.layout && l.layout["text-max-width"]));
      if (o.pl && !meta["movera:keepText"]) {
        map.setLayoutProperty(l.id, "symbol-placement", o.pl);
        map.setLayoutProperty(l.id, "text-rotation-alignment", o.pl === "line" ? "map" : "viewport");
      } else {
        map.setLayoutProperty(l.id, "symbol-placement", l.layout && l.layout["symbol-placement"]);
        map.setLayoutProperty(l.id, "text-rotation-alignment", l.layout && l.layout["text-rotation-alignment"]);
      }
      const pad = g.density < 0 ? 2 + -g.density * 6 : Math.max(0, 2 - g.density);
      map.setLayoutProperty(l.id, "text-padding", pad);
      if (meta["movera:poi"]) {
        map.setFilter(l.id, ["all", b.filter, ["<=", ["coalesce", ["get", "rank"], 99], RANK_LIMIT[String(g.density)]]]);
      }
    }
    if (b.icon != null) {
      map.setLayoutProperty(l.id, "icon-size", o.is != null ? zoomExpr([o.is], (z) => +(b.icon * at(o.is, z)).toFixed(3)) : l.layout["icon-size"]);
    }
  }
  // 3D buildings: height scale, minimum height, base offset, landmarks.
  const extrude = (prop, extra = 0) => {
    const k = g.bh;
    const one = (kk) => ["+", ["*", kk, H(prop)], g.boff + extra];
    if (!isKf(k)) return one(k);
    const keys = kfZooms(k);
    if (keys.length === 1) return one(at(k, keys[0]));
    const e = k.m === "t" ? ["step", ["zoom"], one(at(k, keys[0]))] : ["interpolate", ["linear"], ["zoom"]];
    for (const z of (k.m === "t" ? keys.slice(1) : keys)) e.push(z, one(at(k, z)));
    return e;
  };
  for (const id of ["building_3d", "building_landmark"]) {
    map.setPaintProperty(id, "fill-extrusion-height", extrude("render_height"));
    map.setPaintProperty(id, "fill-extrusion-base", extrude("render_min_height"));
    map.setPaintProperty(id, "fill-extrusion-vertical-gradient", !!g.bvg);
  }
  const tall = [">=", H("render_height"), g.lmh];
  map.setFilter("building_3d", ["all", [">=", H("render_height"), g.bmin], ...(g.lm ? [["!", tall]] : [])]);
  map.setFilter("building_landmark", tall);
  map.setFilter("building", g.b3d && g.bmin > 0 ? ["<", H("render_height"), g.bmin] : null);
  // Relief shading.
  map.setPaintProperty("hillshade", "hillshade-exaggeration", num(g.hsi));
  map.setPaintProperty("hillshade", "hillshade-illumination-direction", num(g.hsdir));
  // Light (it shades the 3D buildings).
  map.setLight({
    anchor: g.lanchor,
    color: colourExpr(pal.light),
    intensity: num(g.li),
    position: anyKf(g.la, g.lp)
      ? zoomExpr([g.la, g.lp], (z) => ["literal", [1.15, at(g.la, z), at(g.lp, z)]])
      : [1.15, g.la, g.lp],
  });
  // Sky, horizon and fog (seen when the map is tilted).
  if (g.sky) {
    map.setSky({
      "sky-color": colourExpr(pal.sky), "horizon-color": colourExpr(pal.horizon), "fog-color": colourExpr(pal.fog),
      "sky-horizon-blend": num(g.shb), "horizon-fog-blend": num(g.hfb),
      "fog-ground-blend": num(g.fgb), "atmosphere-blend": num(g.atm),
    });
  } else map.setSky(undefined);
  applyLive(map, s);
}
// Settings MapLibre cannot take as zoom expressions (terrain exaggeration,
// field of view): applied for the current zoom, again on every zoom.
function applyLive(map, s) {
  const g = s.g, z = map.getZoom();
  const terrain = map.getTerrain && map.getTerrain();
  if (g.terrain) {
    const ex = +at(g.tex, z);
    if (!terrain || terrain.exaggeration !== ex) map.setTerrain({ source: "terrain-dem", exaggeration: ex });
  } else if (terrain) map.setTerrain(null);
  const fov = +at(g.fov, z);
  if (map.setVerticalFieldOfView && Math.abs(map.getVerticalFieldOfView() - fov) > 0.01) map.setVerticalFieldOfView(fov);
}

// ---------- Icons (SDF, tinted per layer by icon-color) ----------
function sdfImage(w, h, draw) {
  const c = document.createElement("canvas"); c.width = w; c.height = h;
  const g = c.getContext("2d"); g.fillStyle = "#000"; draw(g);
  const src = g.getImageData(0, 0, w, h).data;
  const inside = (x, y) => src[(y * w + x) * 4 + 3] > 127;
  const out = new ImageData(w, h), R = 6;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const me = inside(x, y);
    let best = R;
    for (let dy = -R; dy <= R; dy++) for (let dx = -R; dx <= R; dx++) {
      const X = x + dx, Y = y + dy;
      const other = X < 0 || Y < 0 || X >= w || Y >= h ? false : inside(X, Y);
      if (other !== me) best = Math.min(best, Math.hypot(dx, dy));
    }
    const dist = me ? best : -best; // > 0 inside
    const i = (y * w + x) * 4;
    out.data[i] = out.data[i + 1] = out.data[i + 2] = 0;
    out.data[i + 3] = Math.max(0, Math.min(255, 192 + dist * 255 / (2 * R)));
  }
  return out;
}
let icons = null;
function makeIcons() {
  icons = {
    "movera-poi": [sdfImage(32, 32, (g) => { g.beginPath(); g.arc(16, 16, 9, 0, Math.PI * 2); g.fill(); }),
                   { pixelRatio: 2, sdf: true }],
    "movera-oneway": [sdfImage(40, 24, (g) => {
      g.beginPath(); g.moveTo(8, 9); g.lineTo(22, 9); g.lineTo(22, 4); g.lineTo(33, 12);
      g.lineTo(22, 20); g.lineTo(22, 15); g.lineTo(8, 15); g.closePath(); g.fill();
    }), { pixelRatio: 2, sdf: true }],
    // A chevron for direction along motorways (preset E).
    "movera-chevron": [sdfImage(32, 32, (g) => {
      g.beginPath(); g.moveTo(5, 3); g.lineTo(26, 16); g.lineTo(5, 29); g.lineTo(5, 20); g.lineTo(12, 16); g.lineTo(5, 12); g.closePath(); g.fill();
    }), { pixelRatio: 2, sdf: true }],
    // Direction arrow shapes (arrows.js); "custom" is a dot until an uploaded arrow replaces it.
    ...Object.fromEntries(Object.entries((window.MoveraArrows || { SHAPES: {} }).SHAPES).map(([k, sh]) =>
      [`movera-arrow-${k}`, [sdfImage(32, 32, sh.draw), { pixelRatio: 2, sdf: true }]])),
    ...(window.MoveraArrows ? { "movera-arrow-custom": [sdfImage(32, 32, window.MoveraArrows.SHAPES.dot.draw), { pixelRatio: 2, sdf: true }] } : {}),
    "movera-shield": [sdfImage(44, 36, (g) => { g.beginPath(); g.roundRect(7, 7, 30, 22, 7); g.fill(); }),
                      { pixelRatio: 2, sdf: true, stretchX: [[16, 28]], stretchY: [[15, 21]], content: [11, 10, 33, 26] }],
  };
}
function addIcons(map) {
  if (!icons) makeIcons();
  for (const [id, [image, options]] of Object.entries(icons)) if (!map.hasImage(id)) map.addImage(id, image, options);
}

// ---------- Direction arrows ----------
// One-way arrows and (preset E) motorway arrows share a shape, size, opacity, spacing and
// "from zoom". A property set exactly in Pro for that layer wins.
const ARROW_LAYERS = ["road_oneway", "e_motorway_arrows"];
let customArrowShown = null, customArrowLoading = null, customArrowMem = null;
function arrowImage(map, g) {
  if (g.ash !== "custom") return g.ash ? `movera-arrow-${g.ash}` : null;
  const url = g.acustom || customArrowMem;
  if (!url) return null;
  if (url !== customArrowShown && url !== customArrowLoading && window.MoveraArrows) {
    customArrowLoading = url;
    window.MoveraArrows.maskDraw(url).then((draw) => {
      if (map.hasImage("movera-arrow-custom")) map.updateImage("movera-arrow-custom", sdfImage(32, 32, draw));
      customArrowShown = url; customArrowLoading = null; map.triggerRepaint();
    }).catch(() => { customArrowLoading = null; say("That arrow image could not be read."); });
  }
  return "movera-arrow-custom";
}
function applyArrows(map, s) {
  if (!fileStyle) return;
  const g = s.g, img = arrowImage(map, g);
  for (const id of ARROW_LAYERS) {
    const l = map.getLayer(id); if (!l) continue;
    const own = fileStyle.layers.find((x) => x.id === id) || ((s.X || {}).added || []).find((x) => x.id === id) || {};
    const lay = own.layout || {}, pro = ((s.X || {}).props || {})[id] || {};
    const set = (kind, prop, v) => { if (`${kind}:${prop}` in pro) return; kind === "paint" ? map.setPaintProperty(id, prop, v) : map.setLayoutProperty(id, prop, v); };
    set("layout", "icon-image", img || lay["icon-image"]);
    const size = typeof lay["icon-size"] === "number" ? lay["icon-size"] : 1, is = (s.L[id] || {}).is;
    set("layout", "icon-size", is != null ? zoomExpr([is], (z) => +(size * at(is, z) * g.asz).toFixed(3)) : +(size * g.asz).toFixed(3));
    set("paint", "icon-opacity", g.aop);
    set("layout", "symbol-spacing", g.asp ?? lay["symbol-spacing"] ?? 250);
    if (id !== "road_oneway") set("paint", "icon-color", map.getPaintProperty("road_oneway", "icon-color"));
    if (g.amz != null) map.setLayerZoomRange(id, g.amz, own.maxzoom ?? 24);
    else if (id !== "road_oneway") map.setLayerZoomRange(id, own.minzoom ?? 0, own.maxzoom ?? 24);
  }
}
// The shape list, for the Simple tab and the tap-to-inspect panel.
const ARROW_OPTIONS = () => [["", "As designed"], ...Object.entries((window.MoveraArrows || { SHAPES: {} }).SHAPES).map(([k, s]) => [k, s.name]), ["custom", "My own (upload)"]];
function arrowShapeRow() {
  const sel = document.createElement("select");
  for (const [v, t] of ARROW_OPTIONS()) { const o = document.createElement("option"); o.value = v; o.textContent = t; sel.append(o); }
  sel.value = settings.g.ash || "";
  sel.addEventListener("change", () => { settings.g.ash = sel.value; flatNote(); changed(); syncAll(); });
  return row("Arrow shape (one-way and motorway arrows)", sel);
}
function arrowUploadRow() {
  const i = document.createElement("input"); i.type = "file"; i.accept = "image/png,image/svg+xml,image/webp";
  i.addEventListener("change", async () => {
    const f = i.files && i.files[0]; if (!f || !window.MoveraArrows) return;
    try {
      const url = await window.MoveraArrows.fromFile(f);
      if (url.length <= window.MoveraArrows.LINK_LIMIT) { settings.g.acustom = url; customArrowMem = null; say("Your arrow is used, and kept in the link."); }
      else { settings.g.acustom = null; customArrowMem = url; say("Your arrow is used until you reload: it is too detailed to keep in the link."); }
      settings.g.ash = "custom"; customArrowShown = null; changed(); syncAll();
    } catch (e) { say("That file is not an image (use PNG or SVG)."); }
    i.value = "";
  });
  return row("Upload my own arrow (PNG or SVG; it points right, along the road)", i);
}

// ---------- Maps ----------
let map = null, compare = null, styleJson = null;
function newMap(container, interactive = true) {
  const m = new maplibregl.Map({
    container, style: clone(styleJson), center: startView.center, zoom: startView.zoom,
    pitch: startCamera.pitch || 0, bearing: startCamera.bearing || 0,
    minZoom: 1, maxZoom: MAX_INSIDE, attributionControl: false, interactive, maxPitch: 85,
  });
  m.on("styleimagemissing", (e) => { if (e.id.startsWith("movera-")) addIcons(m); });
  return m;
}
function capZoom() {
  const d = detailed(map.getCenter());
  map.setMaxZoom(d ? MAX_INSIDE : CAP_OUTSIDE);
  document.getElementById("zoomnote").textContent = NOTE[lang](d);
}

function applyAll() {
  if (!fileStyle) return;
  applyTo(map, settings);
  // Pro (pro.js): every property, filters, added layers and order, on top.
  if (window.MoveraPro) window.MoveraPro.apply(map, settings);
  applyArrows(map, settings);
  if (compare && compare.isStyleLoaded()) applyTo(compare, { ...presetStart(presetOf(settings), settings.saved), g: { ...presetStart(presetOf(settings)).g, f: settings.g.f } });
  document.documentElement.dataset.theme = (palette(settings).dark || settings.g.night) && !(palette(settings).dark && settings.g.night) ? "dark" : "light";
  document.documentElement.lang = lang;
  press("variants", "variant", settings.p);
  press("langs", "lang", lang);
  for (const p of SLOTS) document.querySelector(`#variants [data-variant="${p}"]`).hidden = !settings.saved[p];
  capZoom();
}
const presetOf = (s) => isSlot(s.p) ? (s.saved[s.p] || {}).p || "D" : s.p;
function press(group, attr, value) {
  for (const b of document.querySelectorAll(`#${group} button`)) b.setAttribute("aria-pressed", String(b.dataset[attr] === value));
}

// ---------- History (undo / redo) ----------
let history = [], hi = -1, pending = null;
function snapshot() { const { saved, ...rest } = settings; return JSON.stringify(rest); }
function record() {
  clearTimeout(pending);
  pending = setTimeout(() => {
    const now = snapshot();
    if (history[hi] === now) return;
    history = history.slice(0, hi + 1); history.push(now); hi = history.length - 1;
    if (history.length > 200) { history.shift(); hi--; }
    updateUndo();
  }, 350);
}
function restore(i) {
  hi = i;
  settings = { ...JSON.parse(history[hi]), saved: settings.saved };
  applyAll(); syncAll(); updateUndo();
  // Undo / redo of the tilt or turn sliders moves the camera back too.
  const g = settings.g;
  if (map && (Math.round(map.getPitch()) !== (g.pitch || 0) || Math.round(map.getBearing()) !== (g.bearing || 0)))
    map.easeTo({ pitch: g.pitch || 0, bearing: g.bearing || 0, duration: 300 });
}
function updateUndo() {
  document.getElementById("undo").disabled = hi <= 0;
  document.getElementById("redo").disabled = hi >= history.length - 1;
}
function changed() { applyAll(); record(); }

// ---------- Editor controls ----------
const syncs = [];
const syncAll = () => { syncs.forEach((f) => f()); if (window.MoveraPro) window.MoveraPro.refresh(); };
const effective = () => palette(settings);
function row(label, input, extra) {
  const r = document.createElement("div");
  r.className = "row";
  r.dataset.search = label.toLowerCase();
  const id = `f${Math.random().toString(36).slice(2, 9)}`;
  input.id = id;
  const l = document.createElement("label"); l.htmlFor = id; l.textContent = label;
  r.append(l, input);
  if (extra) r.append(extra);
  return r;
}
// ---------- Per-zoom on a control ----------
const zNow = () => (map ? Math.round(map.getZoom() * 10) / 10 : 14);
let active = null; // the per-zoom setting the zoom bar shows
function zoomControls(label, get, set, refresh) {
  const btn = document.createElement("button");
  btn.type = "button"; btn.className = "zbtn"; btn.textContent = "Z";
  btn.title = "Per zoom: different values at different zoom levels";
  btn.setAttribute("aria-label", `${label}: per zoom`);
  const mode = document.createElement("select");
  mode.className = "zmode"; mode.setAttribute("aria-label", `${label}: blend between zooms`);
  for (const [v, t] of [["s", "smooth"], ["t", "steps"]]) { const o = document.createElement("option"); o.value = v; o.textContent = t; mode.append(o); }
  const me = { label, get, set, refresh };
  btn.addEventListener("click", () => {
    const v = get();
    if (isKf(v)) set(at(v, zNow())); // off: keep the value at this zoom
    else set(withKey(undefined, zNow(), v));
    active = isKf(get()) ? me : (active === me ? null : active);
    changed(); syncAll(); drawZoomBar();
  });
  mode.addEventListener("change", () => { const v = get(); if (isKf(v)) { set({ ...v, m: mode.value }); changed(); } });
  syncs.push(() => {
    const v = get();
    btn.setAttribute("aria-pressed", String(isKf(v)));
    mode.hidden = !isKf(v);
    if (isKf(v)) mode.value = v.m || "s";
  });
  return { btn, mode, me };
}
// Per-zoom mode ("Save at this zoom"): every edit of a per-zoom setting becomes a keyframe here.
let zoomMode = false;
// A setting that had one value keeps it one zoom below and above, so the edit shows at this zoom only.
function zoomWrite(cur, value, old) {
  const z = zNow();
  if (isKf(cur)) return withKey(cur, z, value);
  if (old === undefined || old === null || typeof old === "object") return withKey(undefined, z, value);
  const k = [];
  if (z - 1 >= 0) k.push([Math.round((z - 1) * 10) / 10, old]);
  k.push([z, value]);
  if (z + 1 <= 22) k.push([Math.round((z + 1) * 10) / 10, old]);
  return { k, m: "s" };
}
function flatNote() { if (zoomMode) say("This setting can't change per zoom, so it changed at every zoom."); }
function write(get, set, value, me) {
  const v = get();
  if (isKf(v) || (zoomMode && me)) { set(zoomWrite(v, value, v)); active = me; drawZoomBar(); if (!isKf(v)) syncAll(); }
  else { set(value); flatNote(); }
}
function setZoomMode(on) {
  zoomMode = on;
  document.body.classList.toggle("zoommode", on);
  const b = document.getElementById("zoomMode");
  if (b) { b.setAttribute("aria-pressed", String(on)); b.textContent = `Save at this zoom: ${on ? "ON" : "OFF"}`; }
  drawZoomBar();
  say(on ? "Per-zoom mode: every edit is saved at this zoom only. Zoom elsewhere to edit another zoom." : "");
}
function colour(label, get, set, opts = {}) {
  const i = document.createElement("input"); i.type = "color";
  const z = opts.zoom === false ? null : zoomControls(label, get, set);
  i.addEventListener("input", () => { write(get, set, i.value.toUpperCase(), z && z.me); changed(); });
  i.addEventListener("focus", () => { if (z && isKf(get())) { active = z.me; drawZoomBar(); } });
  syncs.push(() => { const v = at(get(), zNow()); if (v && i.value.toUpperCase() !== v.toUpperCase()) i.value = v; });
  const r = row(label, i);
  r.append(window.MoveraColours.colourButton(i, label, r));
  if (z) r.append(z.mode, z.btn);
  return r;
}
function range(label, min, max, step, get, set, fmt = (v) => `×${(+v).toFixed(2)}`, opts = {}) {
  const i = document.createElement("input"); i.type = "range"; i.min = min; i.max = max; i.step = step;
  i.setAttribute("aria-label", label);
  const out = document.createElement("output");
  const z = opts.zoom === false ? null : zoomControls(label, get, set);
  i.addEventListener("input", () => { write(get, set, +i.value, z && z.me); out.value = fmt(+i.value); changed(); });
  i.addEventListener("focus", () => { if (z && isKf(get())) { active = z.me; drawZoomBar(); } });
  const C = window.MoveraControls;
  const exact = C.exactBox(i, label);
  syncs.push(() => { const v = at(get(), zNow()); i.value = v; out.value = fmt(v); exact.sync(); exact.title = fmt(v); });
  // Two lines: label, value and Z on top; − slider + below (room for 44 px buttons on a phone).
  const r = row(label, exact, out);
  r.classList.add("rng");
  if (z) r.append(z.mode, z.btn);
  r.append(C.stepper(i, { fine: opts.fine, label }));
  return r;
}

// "Tilt follows zoom" (preset E): flat up to zoom 12, 55° from zoom 15, in between a ramp.
function tiltByZoom() {
  if (!map || !settings.g.pz || flying) return;
  const z = map.getZoom();
  const want = Math.round(z <= 12 ? 0 : z >= 15 ? 55 : ((z - 12) / 3) * 55);
  if (Math.abs(map.getPitch() - want) > 2) map.easeTo({ pitch: want, duration: 400 });
}

// ---------- Zoom bar ----------
function drawZoomBar() {
  const bar = document.getElementById("zoomrange");
  if (!bar || !map) return;
  const z = map.getZoom();
  bar.value = z.toFixed(1);
  const ze = document.getElementById("zoomExact"); if (ze && ze.sync) ze.sync();
  document.getElementById("zoomBig").textContent = `zoom ${z.toFixed(1)}`;
  document.getElementById("zoomNow").textContent = z.toFixed(1);
  const zl = document.getElementById("zoomLabel"); if (zl) zl.textContent = `Zoom ${z.toFixed(1)}`;
  const zb = document.getElementById("zoomBanner");
  if (zb) zb.textContent = `Editing zoom ${z.toFixed(1)} only`;
  const dots = document.getElementById("zoomdots");
  dots.innerHTML = "";
  const del = document.getElementById("zoomdel");
  const v = active && active.get();
  document.getElementById("zoomwhat").textContent = active && isKf(v)
    ? `Keyframes: ${active.label}` : "Tap Z on a setting to give it values per zoom.";
  del.hidden = true;
  // Only the bar until a setting is per zoom (more room on a phone).
  document.querySelector(".zoombar").classList.toggle("idle", !(active && isKf(v)));
  if (!active || !isKf(v)) return;
  for (const [kz] of v.k) {
    const d = document.createElement("button");
    d.type = "button"; d.className = "zdot";
    d.style.left = `${(kz / 19) * 100}%`;
    d.title = `Zoom ${kz}: tap to go there`;
    d.setAttribute("aria-label", `${active.label}: keyframe at zoom ${kz}, go there`);
    d.onclick = () => { map.setMaxZoom(MAX_INSIDE); map.jumpTo({ zoom: kz }); };
    dots.append(d);
    if (Math.abs(kz - z) < 0.05) {
      del.hidden = false;
      del.textContent = `Delete keyframe at zoom ${kz}`;
      del.onclick = () => {
        const cur = active.get();
        const k = cur.k.filter(([x]) => Math.abs(x - kz) > 0.05);
        active.set(k.length ? { ...cur, k } : at(cur, kz));
        changed(); syncAll(); drawZoomBar();
      };
    }
  }
}
// Every per-zoom setting gets a keyframe at zoom `to` with its value here.
function copyZoom(to) {
  const from = zNow();
  let n = 0;
  const visit = (obj) => {
    for (const [k, v] of Object.entries(obj)) {
      if (isKf(v)) { obj[k] = withKey(v, to, at(v, from)); n++; }
      else if (v && typeof v === "object" && !Array.isArray(v) && k !== "saved") visit(v);
    }
  };
  visit(settings.g); visit(settings.P); visit(settings.L); visit((settings.X || {}).props || {});
  changed(); syncAll(); drawZoomBar();
  say(n ? `Copied ${n} per-zoom setting${n > 1 ? "s" : ""} from zoom ${from} to zoom ${to}.`
        : "No per-zoom settings yet: tap Z on a setting first.");
}
// "Copy this zoom" / "Paste to this zoom": the values of every per-zoom setting (Simple and Pro)
// at the zoom shown are kept; at another zoom, Paste makes them keyframes there.
let zoomClip = null;   // { from, values: { "path": value } }
function walkKf(fn) {
  const visit = (obj, path) => {
    for (const [k, v] of Object.entries(obj)) {
      if (isKf(v)) fn(obj, k, v, `${path}.${k}`);
      else if (v && typeof v === "object" && !Array.isArray(v) && k !== "saved") visit(v, `${path}.${k}`);
    }
  };
  visit(settings.g, "g"); visit(settings.P, "P"); visit(settings.L, "L"); visit((settings.X || {}).props || {}, "X");
}
function copyThisZoom() {
  const from = zNow(), values = {};
  walkKf((obj, k, v, path) => { values[path] = at(v, from); });
  const n = Object.keys(values).length;
  if (!n) { say("No per-zoom settings yet: tap Z on a setting (or turn on Save at this zoom) first."); return; }
  zoomClip = { from, values };
  document.getElementById("zoomPasteBtn").disabled = false;
  say(`Copied zoom ${from} (${n} setting${n > 1 ? "s" : ""}). Zoom to another level and tap Paste to this zoom.`);
}
function pasteToThisZoom() {
  if (!zoomClip) { say("Copy a zoom first."); return; }
  const to = zNow();
  let n = 0;
  walkKf((obj, k, v, path) => { if (path in zoomClip.values) { obj[k] = withKey(v, to, zoomClip.values[path]); n++; } });
  changed(); syncAll(); drawZoomBar();
  say(n ? `Pasted zoom ${zoomClip.from} → ${to} (${n} setting${n > 1 ? "s" : ""}).` : "None of the copied settings is per zoom any more.");
}
function toggle(label, get, set) {
  const i = document.createElement("input"); i.type = "checkbox";
  i.addEventListener("change", () => { set(i.checked); flatNote(); changed(); });
  syncs.push(() => { i.checked = !!get(); });
  return row(label, i);
}
function choose(label, options, get, set) {
  const i = document.createElement("select");
  for (const [v, t] of options) { const o = document.createElement("option"); o.value = v; o.textContent = t; i.append(o); }
  i.addEventListener("change", () => { set(i.value); flatNote(); changed(); });
  syncs.push(() => { i.value = get(); });
  return row(label, i);
}
function zoomPair(label, get, set) {
  const wrap = document.createElement("span"); wrap.className = "pair";
  const mk = (k) => {
    const i = document.createElement("input"); i.type = "number"; i.min = 0; i.max = 24; i.step = 1;
    i.setAttribute("aria-label", `${label}: ${k === 0 ? "from" : "to"} zoom`);
    i.addEventListener("change", () => { set(k, i.value === "" ? null : Math.max(0, Math.min(24, +i.value))); flatNote(); changed(); });
    syncs.push(() => { i.value = get(k); });
    return i;
  };
  const a = mk(0), b = mk(1);
  wrap.append(a, document.createTextNode("–"), b);
  const r = document.createElement("div"); r.className = "row"; r.dataset.search = label.toLowerCase();
  const l = document.createElement("span"); l.className = "lbl"; l.textContent = label;
  r.append(l, wrap);
  return r;
}
function note(text) {
  const p = document.createElement("p"); p.className = "hint"; p.dataset.search = text.toLowerCase(); p.textContent = text; return p;
}
function section(title, open = false) {
  const d = document.createElement("details"); d.open = open;
  const s = document.createElement("summary"); s.textContent = title; d.append(s);
  d.dataset.search = title.toLowerCase();
  return d;
}
const layerEdit = (id) => (settings.L[id] = settings.L[id] || {});
// A line layer's blur in the style file, at the zoom shown (it may change with zoom).
function fileBlurNow(id) {
  const l = fileStyle.layers.find((x) => x.id === id);
  const b = l && l.paint && l.paint["line-blur"];
  return b == null ? 0 : +(+evalBase(b, zNow())).toFixed(2);
}
const layersOf = (pred) => fileStyle.layers.filter((l) => pred(l.metadata, l));

function buildEditor() {
  const box = document.getElementById("sections");
  box.innerHTML = "";
  syncs.length = 0;
  const P = (key) => () => effective()[key];
  const setP = (key) => (v) => { settings.P[key] = v; };

  // Global
  const glob = section("Global", true);
  const G = (k) => () => settings.g[k];
  const setG = (k) => (v) => { settings.g[k] = v; };
  glob.append(
    colour("Background (land)", P("bg"), setP("bg")),
    range("Saturation", 0, 2, 0.05, G("sat"), setG("sat")),
    range("Brightness", 0.6, 1.4, 0.02, G("bri"), setG("bri")),
    toggle("Night mode", G("night"), setG("night")),
    range("Road width (all roads)", 0.5, 2, 0.05, G("rw"), setG("rw")),
    range("Label size (all labels)", 0.7, 1.6, 0.05, G("ls"), setG("ls")),
    choose("Font", Object.entries(FONTS).map(([k, f]) => [k, f.name]), G("f"), setG("f")),
  );

  // Land cover
  const land = section("Land cover");
  for (const [key, label] of [["forest", "Forest"], ["grass", "Grass and meadow"], ["farmland", "Farmland"],
    ["sand", "Sand and beach"], ["wetland", "Wetland"], ["glacier", "Glacier and ice"], ["rock", "Bare rock"],
    ["park", "Parks and nature reserves"], ["residential", "Residential"], ["industrial", "Industrial and commercial"],
    ["cemetery", "Cemetery"], ["hospital", "Hospital"], ["school", "School and university"], ["sport", "Sport and play"]]) {
    land.append(colour(label, P(key), setP(key)));
  }
  land.append(note("Parking: the map data has no parking areas; parking is a place icon (Places → Transport)."));

  // Water
  const water = section("Water");
  const L1 = (id, k, d) => () => (settings.L[id] || {})[k] ?? d;
  const setL1 = (id, k) => (v) => { layerEdit(id)[k] = v; };
  water.append(colour("Water (lakes, sea)", P("water"), setP("water")),
    colour("Rivers and streams", P("waterway"), setP("waterway")),
    colour("Water names", P("labelWater"), setP("labelWater")),
    toggle("Water outline", L1("water_outline", "v", false), setL1("water_outline", "v")),
    colour("Water outline: colour", P("waterOutline"), setP("waterOutline")),
    range("Water outline: width", 0.3, 4, 0.05, L1("water_outline", "s", 1), setL1("water_outline", "s")),
    toggle("Coastline glow", L1("water_glow", "v", false), setL1("water_glow", "v")),
    colour("Coastline glow: colour", P("waterGlow"), setP("waterGlow")),
    range("Coastline glow: width", 0.3, 4, 0.05, L1("water_glow", "s", 1), setL1("water_glow", "s")),
    range("Coastline glow: softness (blur)", 0, 30, 0.5, () => (settings.L.water_glow || {}).blur ?? fileBlurNow("water_glow"), setL1("water_glow", "blur"), (v) => (+v).toFixed(1)));

  // Roads
  const roads = section("Roads");
  const ROAD = [["motorway", "Motorway"], ["trunk", "Trunk"], ["primary", "Primary"], ["secondary", "Secondary"],
    ["tertiary", "Tertiary"], ["minor", "Residential"], ["service", "Service"], ["path", "Path / footway"],
    ["cycleway", "Cycleway"]];
  for (const [rid, label] of ROAD) {
    const layerIds = layersOf((m) => m["movera:road"] === rid).map((l) => l.id);
    roads.append(colour(`${label}: colour`, P(rid), setP(rid)));
    if (rid !== "path" && rid !== "cycleway") roads.append(colour(`${label}: outline`, P(`${rid}Casing`), setP(`${rid}Casing`)));
    roads.append(range(`${label}: width`, 0.3, 3, 0.05, () => (settings.L[layerIds[0]] || {}).s ?? 1,
      (v) => layerIds.forEach((id) => { layerEdit(id).s = v; })));
    if (rid !== "path" && rid !== "cycleway") {
      roads.append(range(`${label}: outline width`, 0.5, 3, 0.05, () => (settings.L[`road_${rid}_casing`] || {}).cs ?? 1,
        (v) => { layerEdit(`road_${rid}_casing`).cs = v; }));
    }
  }
  roads.append(
    colour("Tunnels: colour", P("tunnel"), setP("tunnel")),
    range("Tunnels: opacity", 0, 1, 0.05, () => (settings.L.road_tunnel || {}).op ?? base.road_tunnel.opacity,
      (v) => { layerEdit("road_tunnel").op = v; }, (v) => `${Math.round(v * 100)}%`),
    toggle("Tunnels: dashed", G("tunnelDash"), setG("tunnelDash")),
    toggle("Bridges: show outline", () => (settings.L.road_bridge_outline || {}).v !== false,
      (v) => { layerEdit("road_bridge_outline").v = v; }),
    colour("Bridges: outline", P("bridgeOutline"), setP("bridgeOutline")),
    toggle("One-way arrows", G("oneway"), setG("oneway")),
    colour("One-way arrows: colour", P("oneway"), setP("oneway")),
    choose("Arrow shape", ARROW_OPTIONS(), G("ash"), setG("ash")),
    arrowUploadRow(),
    range("Arrow size", 0.4, 3, 0.05, G("asz"), setG("asz"), undefined, { zoom: false }),
    range("Arrow opacity", 0, 1, 0.05, G("aop"), setG("aop"), (v) => `${Math.round(v * 100)}%`, { zoom: false }),
    range("Arrow spacing", 40, 400, 5, () => settings.g.asp ?? 120, setG("asp"), (v) => `${Math.round(v)} px`, { zoom: false }),
    range("Arrows from zoom", 10, 19, 0.5, () => settings.g.amz ?? 15, setG("amz"), (v) => `z${(+v).toFixed(1)}`, { zoom: false }),
    note("Arrows: one-way streets, and the motorway arrows of preset E. Size, opacity and spacing apply to both."),
  );

  // Labels
  const labels = section("Labels");
  const KINDS = [["country", "Countries", "labelCountry"], ["city", "Cities", "labelCity"], ["town", "Towns", "labelTown"],
    ["village", "Villages", "labelVillage"], ["suburb", "Suburbs / neighbourhoods", "labelSuburb"],
    ["street", "Streets", "labelStreet"], ["water", "Water", "labelWater"], ["park", "Parks", "labelPark"],
    ["poi", "Places (POI)", "labelPoi"]];
  for (const [kind, label, key] of KINDS) {
    const ids = layersOf((m) => m["movera:kind"] === kind).map((l) => l.id);
    labels.append(
      range(`${label}: size`, 0.5, 2, 0.05, () => (settings.L[ids[0]] || {}).s ?? 1,
        (v) => ids.forEach((id) => { layerEdit(id).s = v; })),
      colour(`${label}: colour`, P(key), setP(key)),
      choose(`${label}: weight`, [["", "As designed"], ["regular", "Regular"], ["bold", "Bold"]],
        () => (settings.L[ids[0]] || {}).w || "", (v) => ids.forEach((id) => { layerEdit(id).w = v || undefined; })),
      choose(`${label}: font`, [["", "As the map"], ...Object.entries(FONTS).map(([k, f]) => [k, f.name])],
        () => (settings.L[ids[0]] || {}).ff || "", (v) => ids.forEach((id) => { layerEdit(id).ff = v || undefined; })),
      choose(`${label}: case`, [["", "As designed"], ["none", "As written"], ["uppercase", "UPPERCASE"], ["lowercase", "lowercase"]],
        () => (settings.L[ids[0]] || {}).tt || "", (v) => ids.forEach((id) => { layerEdit(id).tt = v || undefined; })),
      range(`${label}: max width (letters per line)`, 3, 20, 0.5, () => (settings.L[ids[0]] || {}).mw ?? base[ids[0]].maxWidth,
        (v) => ids.forEach((id) => { layerEdit(id).mw = v; }), (v) => (+v).toFixed(1)),
    );
    if (kind === "street" || kind === "water") {
      labels.append(choose(`${label}: placement`, [["", "As designed"], ["line", "Along the line"], ["point", "Flat (point)"]],
        () => (settings.L[ids[0]] || {}).pl || "", (v) => ids.forEach((id) => { layerEdit(id).pl = v || undefined; })));
    }
  }
  labels.append(
    colour("Label halo", P("halo"), setP("halo")),
    range("Letter spacing", -0.05, 0.3, 0.01, G("lsp"), setG("lsp"), (v) => (+v).toFixed(2)),
    toggle("Uppercase for suburbs and areas", G("upper"), setG("upper")),
    range("Label density (fewer – more)", -3, 2, 1, G("density"), setG("density"),
      (v) => ["biggest only", "fewest", "fewer", "normal", "more", "most"][v + 3], { zoom: false }),
  );

  // POIs
  const pois = section("Places (POI)");
  for (const [cat, label, key] of [["food", "Food and drink", "poiFood"], ["shops", "Shops", "poiShop"],
    ["transport", "Transport", "poiTransport"], ["health", "Health", "poiHealth"],
    ["education", "Education", "poiEducation"], ["tourism", "Tourism and culture", "poiTourism"]]) {
    pois.append(toggle(`${label}: show`, () => (settings.L[`poi_${cat}`] || {}).v !== false,
      (v) => { layerEdit(`poi_${cat}`).v = v; }), colour(`${label}: icon colour`, P(key), setP(key)),
      range(`${label}: icon size`, 0.4, 3, 0.05, () => (settings.L[`poi_${cat}`] || {}).is ?? 1,
        (v) => { layerEdit(`poi_${cat}`).is = v; }));
  }
  pois.append(colour("E-road shields", P("shield"), setP("shield")),
    colour("E-road shield text", P("shieldText"), setP("shieldText")));

  // Buildings (flat)
  const bld = section("Buildings");
  bld.append(
    colour("Colour", P("building"), setP("building")),
    colour("Outline (flat buildings)", P("buildingLine"), setP("buildingLine")),
    range("Opacity", 0, 1, 0.05, () => (settings.L.building || {}).op ?? 1,
      (v) => { layerEdit("building").op = v; layerEdit("building_3d").op = isKf(v) ? v : Math.max(0.05, v * 0.85); },
      (v) => `${Math.round(v * 100)}%`),
  );

  // 3D, light and relief
  const d3 = section("3D, light and relief");
  const tilt = (v) => { if (v && map.getPitch() < 10) { settings.g.pitch = 45; map.easeTo({ pitch: 45 }); } };
  const sub = (title, ...rows) => { const x = section(title); x.classList.add("sub"); x.append(...rows); return x; };
  const deg = (v) => `${Math.round(v)}°`, pct = (v) => `${Math.round(v * 100)}%`, m = (v) => `${Math.round(v)} m`;
  d3.append(
    sub("3D buildings",
      toggle("3D buildings", G("b3d"), (v) => { settings.g.b3d = v; tilt(v); if (!v && !settings.g.terrain) { settings.g.pitch = 0; map.easeTo({ pitch: 0 }); } }),
      range("Height scale", 0.3, 4, 0.05, G("bh"), setG("bh")),
      range("Lowest building to raise", 0, 60, 1, G("bmin"), setG("bmin"), m, { zoom: false }),
      range("Base offset (raise everything)", 0, 30, 0.5, G("boff"), setG("boff"), m, { zoom: false }),
      range("Show 3D from zoom", 10, 18, 0.5, () => (settings.L.building_3d || {}).mn ?? base.building_3d.minzoom,
        (v) => { layerEdit("building_3d").mn = v; layerEdit("building_landmark").mn = Math.min(v, 13); }, (v) => (+v).toFixed(1), { zoom: false }),
      colour("Colour", () => (settings.L.building_3d || {}).c || effective().building, (v) => { layerEdit("building_3d").c = v; }),
      range("Opacity", 0, 1, 0.05, () => (settings.L.building_3d || {}).op ?? base.building_3d.opacity,
        (v) => { layerEdit("building_3d").op = v; }, pct),
      toggle("Shaded walls (darker at the bottom)", G("bvg"), setG("bvg")),
      toggle("Colour from height", G("bhc"), setG("bhc")),
      colour("Colour from height: low", P("b3dLow"), setP("b3dLow"), { zoom: false }),
      colour("Colour from height: high", P("b3dHigh"), setP("b3dHigh"), { zoom: false }),
      range("Colour from height: full colour at", 20, 300, 5, G("bhmax"), setG("bhmax"), m, { zoom: false }),
      note("Roofs and walls share one colour in MapLibre; \"shaded walls\" darkens the walls towards the ground."),
    ),
    sub("Landmarks (tall buildings)",
      toggle("Highlight tall buildings", G("lm"), (v) => { settings.g.lm = v; if (v && !settings.g.b3d) { settings.g.b3d = true; tilt(true); } }),
      range("Taller than", 20, 200, 5, G("lmh"), setG("lmh"), m, { zoom: false }),
      colour("Landmark colour", P("landmark"), setP("landmark")),
    ),
    sub("Light",
      range("Direction (azimuth)", 0, 360, 1, G("la"), setG("la"), deg),
      range("Height (polar angle)", 0, 90, 1, G("lp"), setG("lp"), deg),
      range("Intensity", 0, 1, 0.01, G("li"), setG("li"), pct),
      colour("Light colour", P("light"), setP("light")),
      choose("Light follows", [["viewport", "the screen"], ["map", "the map (turns with it)"]], G("lanchor"), setG("lanchor")),
    ),
    sub("Terrain and hillshade",
      toggle("3D terrain", G("terrain"), (v) => { settings.g.terrain = v; tilt(v); }),
      range("Terrain exaggeration", 0.5, 4, 0.05, G("tex"), setG("tex")),
      toggle("Hillshade (relief shading)", G("hs"), setG("hs")),
      range("Hillshade intensity", 0, 1, 0.01, G("hsi"), setG("hsi"), pct),
      range("Hillshade light direction", 0, 359, 1, G("hsdir"), setG("hsdir"), deg),
      colour("Hillshade shadow", P("hsShadow"), setP("hsShadow")),
      colour("Hillshade highlight", P("hsHighlight"), setP("hsHighlight")),
      colour("Hillshade accent", P("hsAccent"), setP("hsAccent")),
      note("Elevation: Mapzen Terrarium tiles (AWS Open Data), free, no key."),
    ),
    sub("Sky, horizon and fog",
      toggle("Sky and atmosphere", G("sky"), setG("sky")),
      colour("Sky colour", P("sky"), setP("sky")),
      colour("Horizon colour", P("horizon"), setP("horizon")),
      colour("Fog colour", P("fog"), setP("fog")),
      range("Sky ↔ horizon blend", 0, 1, 0.01, G("shb"), setG("shb"), pct),
      range("Horizon ↔ fog blend", 0, 1, 0.01, G("hfb"), setG("hfb"), pct),
      range("Fog on the ground", 0, 1, 0.01, G("fgb"), setG("fgb"), pct),
      range("Atmosphere", 0, 1, 0.01, G("atm"), setG("atm"), pct),
      note("The sky shows when the map is tilted (pitch above about 60°)."),
    ),
    sub("Camera",
      range("Tilt (pitch)", 0, 85, 1, G("pitch"), (v) => { settings.g.pitch = v; map.setPitch(v); }, deg, { zoom: false }),
      range("Rotation (bearing)", -180, 180, 1, G("bearing"), (v) => { settings.g.bearing = v; map.setBearing(v); }, deg, { zoom: false }),
      range("Field of view", 10, 90, 0.5, G("fov"), setG("fov"), deg),
      toggle("Tilt follows zoom (flat far out, 55° in the streets)", G("pz"), (v) => { settings.g.pz = v; tiltByZoom(); }),
      flyRow(),
    ),
  );

  // All layers
  const all = section("All layers");
  all.append(note("Every layer of the style, bottom to top. A change here wins over the sections above."),
    note("Blend modes (multiply, screen…): MapLibre draws every layer with normal blending, so there is no per-layer blend setting; use each layer's opacity."));
  for (const group of ["Land & nature", "Relief", "Water", "Buildings", "Roads", "Rail & transit", "Borders", "Labels", "Shields & icons"]) {
    const gsec = section(group);
    gsec.classList.add("sub");
    for (const l of layersOf((m) => m["movera:group"] === group)) {
      const m = l.metadata, id = l.id, t = m["movera:title"];
      const ls = section(t);
      ls.classList.add("layer");
      ls.dataset.search = `${t} ${id} ${group}`.toLowerCase();
      const E = () => settings.L[id] || {};
      ls.append(toggle(`${t}: show`, () => E().v !== false, (v) => { layerEdit(id).v = v; }));
      const mainKey = m["movera:paint"][m["movera:main"]];
      ls.append(colour(`${t}: colour`, () => E().c || effective()[mainKey], (v) => { layerEdit(id).c = v; }));
      if (m["movera:outline"]) {
        const oKey = m["movera:paint"][m["movera:outline"]];
        ls.append(colour(`${t}: ${l.type === "symbol" ? "halo" : "outline"}`, () => E().o || effective()[oKey], (v) => { layerEdit(id).o = v; }));
      }
      if (m["movera:opacity"]) ls.append(range(`${t}: opacity`, 0, 1, 0.05, () => E().op ?? base[id].opacity,
        (v) => { layerEdit(id).op = v; }, (v) => `${Math.round(v * 100)}%`));
      if (m["movera:size"]) ls.append(range(`${t}: ${l.type === "symbol" ? "size" : "width"}`, 0.2, 3, 0.05,
        () => E().s ?? 1, (v) => { layerEdit(id).s = v; }));
      if (m["movera:part"] === "casing") ls.append(range(`${t}: outline width`, 0.5, 3, 0.05,
        () => E().cs ?? 1, (v) => { layerEdit(id).cs = v; }));
      if (l.type === "line") {
        ls.append(choose(`${t}: line pattern`, [["", "As designed"], ["solid", "Solid"], ["dash", "Dashed"], ["dot", "Dotted"], ["long", "Long dash"], ["dashdot", "Dash-dot"]], () => E().dash || "", (v) => { layerEdit(id).dash = v || undefined; }),
          range(`${t}: blur`, 0, 20, 0.25, () => E().blur ?? fileBlurNow(id),
            (v) => { layerEdit(id).blur = v; }, (v) => (+v).toFixed(2)));
      }
      if (m["movera:label"]) {
        ls.append(choose(`${t}: font`, [["", "As the map"], ...Object.entries(FONTS).map(([k, f]) => [k, f.name])], () => E().ff || "", (v) => { layerEdit(id).ff = v || undefined; }),
          choose(`${t}: weight`, [["", "As designed"], ["regular", "Regular"], ["bold", "Bold"]], () => E().w || "", (v) => { layerEdit(id).w = v || undefined; }),
          choose(`${t}: case`, [["", "As designed"], ["none", "As written"], ["uppercase", "UPPERCASE"], ["lowercase", "lowercase"]], () => E().tt || "", (v) => { layerEdit(id).tt = v || undefined; }),
          range(`${t}: max width (letters per line)`, 3, 20, 0.5, () => E().mw ?? base[id].maxWidth, (v) => { layerEdit(id).mw = v; }, (v) => (+v).toFixed(1)));
        if (!m["movera:keepText"] && !m["movera:poi"]) ls.append(choose(`${t}: placement`,
          [["", "As designed"], ["line", "Along the line"], ["point", "Flat (point)"]], () => E().pl || "", (v) => { layerEdit(id).pl = v || undefined; }));
      }
      if (base[id].icon != null) ls.append(range(`${t}: icon size`, 0.3, 3, 0.05, () => E().is ?? 1, (v) => { layerEdit(id).is = v; }));
      ls.append(zoomPair(`${t}: visible from zoom`, (k) => (k === 0 ? E().mn ?? base[id].minzoom : E().mx ?? base[id].maxzoom),
        (k, v) => { if (k === 0) layerEdit(id).mn = v ?? undefined; else layerEdit(id).mx = v ?? undefined; }));
      gsec.append(ls);
    }
    all.append(gsec);
  }
  box.append(note("Starts from the preset (A–E, or your ★1 / ★2, above). Everything is kept in the link (Copy link), not in the browser."),
    glob, land, water, roads, labels, pois, bld, d3, all);
  syncAll();
}

// ---------- Fly-through (camera demo) ----------
function flyRow() {
  const b = document.createElement("button");
  b.type = "button"; b.className = "btn"; b.textContent = "Fly-through demo";
  b.onclick = () => flyThrough(b);
  const r = document.createElement("div"); r.className = "row"; r.dataset.search = "fly-through demo camera";
  const l = document.createElement("span"); l.className = "lbl"; l.textContent = "Camera demo over Stockholm (3D on)";
  r.append(l, b);
  return r;
}
let flying = false;
async function flyThrough(button) {
  if (flying) { flying = false; map.stop(); return; }
  flying = true; button.textContent = "Stop";
  if (!settings.g.b3d) { settings.g.b3d = true; applyAll(); syncAll(); }
  const stops = [
    { center: [18.0545, 59.3275], zoom: 16.2, pitch: 65, bearing: -30 },  // Stadshuset
    { center: [18.0707, 59.3251], zoom: 16.8, pitch: 70, bearing: 20 },   // Gamla stan
    { center: [18.0739, 59.3195], zoom: 16.4, pitch: 68, bearing: 80 },   // Slussen
    { center: [18.0990, 59.3270], zoom: 15.8, pitch: 62, bearing: 140 },  // Djurgården
    { center: [18.0686, 59.3293], zoom: 15.2, pitch: 55, bearing: 200 },  // back over the centre
  ];
  map.setMaxZoom(MAX_INSIDE);
  for (const stop of stops) {
    if (!flying) break;
    map.flyTo({ ...stop, duration: 5000, essential: true });
    await new Promise((ok) => map.once("moveend", ok));
  }
  flying = false; button.textContent = "Fly-through demo";
}

// ---------- Search ----------
function search(q) {
  q = q.trim().toLowerCase();
  const box = document.getElementById("sections");
  for (const el of box.querySelectorAll(".row, .hint")) el.hidden = !!q && !el.dataset.search.includes(q);
  for (const d of [...box.querySelectorAll("details")].reverse()) {
    if (!q) { d.hidden = false; continue; }
    const hit = d.dataset.search.includes(q) || [...d.querySelectorAll(".row, .hint")].some((r) => !r.hidden);
    d.hidden = !hit;
    if (hit) d.open = true;
    if (d.dataset.search.includes(q)) for (const r of d.querySelectorAll(".row, .hint")) r.hidden = false;
  }
}

// ---------- Link, export, presets, compare ----------
function say(text) { document.getElementById("status").textContent = text; }
async function link() {
  const c = map.getCenter();
  const hash = new URLSearchParams({
    z: await pack(settings), lang,
    m: [c.lng.toFixed(5), c.lat.toFixed(5), map.getZoom().toFixed(2), map.getPitch().toFixed(0), map.getBearing().toFixed(0)].join(","),
  });
  return `${location.origin}${location.pathname}#${hash}`;
}
function exportStyle() {
  const style = map.getStyle();
  // The tap-to-inspect highlight is not part of the design.
  style.layers = style.layers.filter((l) => !l.id.startsWith("inspect-"));
  delete style.sources["inspect-hl"];
  style.name = `Movera (preset ${settings.p}, edited)`;
  style.metadata = { ...style.metadata, "movera:palette": palette(settings), "movera:settings": settings };
  delete style.center; delete style.zoom; delete style.pitch; delete style.bearing;
  const a = document.createElement("a");
  a.href = URL.createObjectURL(new Blob([JSON.stringify(style, null, 1)], { type: "application/json" }));
  a.download = `movera-style-${settings.p.toLowerCase()}-edited.json`;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  say("Style JSON downloaded.");
}
function savePreset(slot) {
  const { saved, ...design } = clone(settings);
  if (isSlot(design.p)) design.p = presetOf(settings);
  settings.saved[slot] = design;
  settings = { ...presetStart(slot, settings.saved) };
  applyAll(); syncAll(); record();
  const name = slot === "S1" ? "★1" : "★2";
  say(`Saved as ${name}. It is in the link (Copy link), and the ${name} button chooses it.`);
}
function setCompare(on) {
  const holder = document.getElementById("compare");
  document.getElementById("compareBtn").setAttribute("aria-pressed", String(on));
  document.body.classList.toggle("comparing", on);
  if (!on) { if (compare) compare.remove(); compare = null; return; }
  compare = newMap(holder, false);
  compare.on("load", () => { addIcons(compare); applyAll(); });
  const sync = () => compare && compare.jumpTo({ center: map.getCenter(), zoom: map.getZoom(), pitch: map.getPitch(), bearing: map.getBearing() });
  map.on("move", sync); sync();
  document.getElementById("compareLabel").textContent = `Preset ${presetOf(settings)} (unedited)`;
  placeSplit(50);
}
function placeSplit(pct) {
  pct = Math.max(5, Math.min(95, pct));
  document.getElementById("compare").style.clipPath = `inset(0 0 0 ${pct}%)`;
  document.getElementById("split").style.left = `${pct}%`;
}

// ---------- Wiring ----------
async function start() {
  await readLink();
  styleJson = await (await fetch("movera-style.json")).json();
  styleJson.glyphs = GLYPHS;
  map = newMap("map");
  map.addControl(new maplibregl.NavigationControl({ showCompass: true, visualizePitch: true }), "top-right");
  map.on("load", () => {
    fileStyle = clone(map.getStyle());
    for (const l of fileStyle.layers) {
      const m = l.metadata, sizeProp = m["movera:size"], opProp = m["movera:opacity"];
      base[l.id] = {
        size: sizeProp ? (l.type === "symbol" ? l.layout[sizeProp] : l.paint[sizeProp]) : null,
        opacity: opProp ? (l.paint[opProp] ?? 1) : 1,
        minzoom: l.minzoom ?? 0, maxzoom: l.maxzoom ?? 24,
        spacing: (l.layout && l.layout["text-letter-spacing"]) || 0,
        transform: (l.layout && l.layout["text-transform"]) || "none",
        visible: !(l.layout && l.layout.visibility === "none"),
        dash: l.paint && l.paint["line-dasharray"],
        icon: l.layout && l.layout["icon-size"],
        maxWidth: (l.layout && l.layout["text-max-width"]) || 10,
        placement: (l.layout && l.layout["symbol-placement"]) || "point",
        filter: l.filter,
      };
    }
    addIcons(map);
    applyAll();
    buildEditor();
    drawZoomBar();
    history = [snapshot()]; hi = 0; updateUndo();
    map.once("idle", () => { window.__moveraReady = true; });
  });
  map.on("zoom", () => { drawZoomBar(); if (fileStyle) applyLive(map, settings); });
  map.on("zoomend", () => { syncAll(); tiltByZoom(); });
  map.on("moveend", () => {
    capZoom();
    const pitch = Math.round(map.getPitch()), bearing = Math.round(map.getBearing());
    if (pitch === settings.g.pitch && bearing === settings.g.bearing) return; // set by an edit (recorded)
    // Moved by hand: not an edit, so every undo step takes the new camera (undo / redo won't jump back).
    settings.g.pitch = pitch; settings.g.bearing = bearing;
    history = history.map((e) => { const h = JSON.parse(e); h.g = { ...h.g, pitch, bearing }; return JSON.stringify(h); });
  });
  window.map = map;
  // For pro.js (the Pro tab).
  window.__movera = {
    get map() { return map; }, get settings() { return settings; }, get fileStyle() { return fileStyle; },
    changed, syncAll, at, isKf, withKey, kfZooms, zoomExpr, zNow, FONTS, MAX_INSIDE,
    setActive(me) { active = me; drawZoomBar(); }, say, zoomWrite, flatNote, arrowShapeRow,
    get zoomMode() { return zoomMode; }, setZoomMode, link,
  };

  document.getElementById("variants").onclick = (e) => {
    const v = e.target.dataset.variant; if (!v) return;
    settings = presetStart(v, settings.saved);
    applyAll(); syncAll(); record();
    if (compare) document.getElementById("compareLabel").textContent = `Preset ${presetOf(settings)} (unedited)`;
  };
  document.getElementById("langs").onclick = (e) => { const v = e.target.dataset.lang; if (!v) return; lang = v; applyAll(); };
  document.getElementById("views").onclick = (e) => {
    const v = VIEWS[e.target.dataset.view]; if (!v) return;
    map.setMaxZoom(MAX_INSIDE); map.jumpTo(v); capZoom();
  };
  const edit = document.getElementById("edit");
  const toggleEditor = (open) => { document.body.classList.toggle("editing", open); edit.setAttribute("aria-pressed", String(open)); };
  edit.onclick = () => toggleEditor(!document.body.classList.contains("editing"));
  document.getElementById("close").onclick = () => toggleEditor(false);
  document.getElementById("search").addEventListener("input", (e) => search(e.target.value));
  document.getElementById("undo").onclick = () => hi > 0 && restore(hi - 1);
  document.getElementById("redo").onclick = () => hi < history.length - 1 && restore(hi + 1);
  document.addEventListener("keydown", (e) => {
    if (!(e.ctrlKey || e.metaKey) || e.key.toLowerCase() !== "z" || e.target.matches("input[type=text], input[type=search]")) return;
    e.preventDefault();
    if (e.shiftKey) document.getElementById("redo").click(); else document.getElementById("undo").click();
  });
  document.getElementById("export").onclick = exportStyle;
  document.getElementById("copy").onclick = async () => {
    const url = await link();
    window.history.replaceState(null, "", url);
    try { await navigator.clipboard.writeText(url); say("Link copied: it holds the whole design."); }
    catch (e) { say("Copy blocked by the browser: the link is in the address bar."); }
  };
  document.getElementById("saveS1").onclick = () => savePreset("S1");
  document.getElementById("saveS2").onclick = () => savePreset("S2");
  document.getElementById("reset").onclick = () => {
    settings = presetStart(presetOf(settings), settings.saved);
    map.easeTo({ pitch: 0, bearing: 0 }); applyAll(); syncAll(); record();
    say(`Back to preset ${settings.p}.`);
  };
  document.getElementById("compareBtn").onclick = () => setCompare(!compare);
  const zr = document.getElementById("zoomrange");
  zr.addEventListener("input", () => { map.setMaxZoom(MAX_INSIDE); map.jumpTo({ zoom: +zr.value }); });
  {
    const C = window.MoveraControls;
    const [minus, plus] = C.buttons(zr, 0.5, "Map zoom");
    const exact = C.exactBox(zr, "Map zoom"); exact.id = "zoomExact";
    const track = zr.closest(".ztrack");
    track.before(minus); track.after(plus, exact);
    exact.sync();
  }
  document.getElementById("zoomMode").onclick = () => setZoomMode(!zoomMode);
  document.getElementById("zoomCopyBtn").onclick = copyThisZoom;
  document.getElementById("zoomPasteBtn").onclick = pasteToThisZoom;
  document.getElementById("zoomcopy").onclick = () => {
    const to = +document.getElementById("zoomto").value;
    if (Number.isFinite(to) && to >= 0 && to <= 22) copyZoom(Math.round(to * 10) / 10);
  };
  const split = document.getElementById("split");
  split.addEventListener("pointerdown", (e) => {
    split.setPointerCapture(e.pointerId);
    const move = (ev) => placeSplit((ev.clientX / window.innerWidth) * 100);
    split.addEventListener("pointermove", move);
    split.addEventListener("pointerup", () => split.removeEventListener("pointermove", move), { once: true });
  });
  split.addEventListener("keydown", (e) => {
    const now = parseFloat(split.style.left) || 50;
    if (e.key === "ArrowLeft") placeSplit(now - 5);
    if (e.key === "ArrowRight") placeSplit(now + 5);
  });
  const info = document.getElementById("info");
  info.querySelector("button").onclick = () => {
    const open = info.classList.toggle("open");
    info.querySelector("button").setAttribute("aria-expanded", String(open));
  };
}
start();
})();
