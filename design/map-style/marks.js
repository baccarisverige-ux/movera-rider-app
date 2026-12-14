// Movera map style editor: the marks drawn along roads (owner 2026-12-13).
// Two separate sets: "Marks on one-way streets" (om) and "Marks on motorways" (mm).
// Each is one of: the design's own arrows, an arrow of any shape, dashes, a dotted line,
// small dots, short ticks, a double line, a thin centre line, your own icon, or nothing;
// with its own colour, size / width, opacity, spacing, dash length and gap, and "from zoom".
// Colour, size, width and opacity can change per zoom (Z), like any other setting.
"use strict";

(function () {
  const TYPES = [
    ["default", "Arrows as designed"], ["arrow", "Arrows (pick a shape)"], ["dashes", "Dashes"], ["dotted", "Dotted line"],
    ["dots", "Small dots"], ["ticks", "Short ticks"], ["double", "Double line"], ["centre", "Thin centre line"],
    ["custom", "My own icon (upload)"], ["none", "Nothing"],
  ];
  const SYMBOL = new Set(["default", "arrow", "dots", "ticks", "custom"]);
  const LINE = new Set(["dashes", "dotted", "double", "centre"]);
  const DEFAULTS = {
    om: { t: "default", sh: "chevron", sz: 1, c: null, op: 1, sp: 120, mz: 15, dl: 2, dg: 2, w: 1.2 },
    mm: { t: "none", sh: "chevron", sz: 1, c: null, op: 1, sp: 110, mz: 14, dl: 3, dg: 3, w: 1.2 },
  };
  const KIND = {
    om: { symbol: "road_oneway", line: "marks_oneway_line", title: "Marks on one-way streets" },
    mm: { symbol: "marks_motorway", line: "marks_motorway_line", title: "Marks on motorways" },
  };
  const LAYER_IDS = ["road_oneway", "marks_oneway_line", "marks_motorway", "marks_motorway_line"];

  // Every g has its own om / mm objects (never the shared defaults).
  function ensure(g) {
    for (const k of ["om", "mm"]) g[k] = { ...DEFAULTS[k], ...(g[k] || {}) };
    return g;
  }

  // The marks layers that are not in the style file, added once per map.
  function addLayers(map, fileStyle) {
    const one = fileStyle.layers.find((l) => l.id === "road_oneway");
    const lines = ["match", ["geometry-type"], ["LineString", "MultiLineString"], true, false];
    const motorway = ["all", lines, ["!=", ["get", "brunnel"], "tunnel"], ["==", ["get", "class"], "motorway"], ["!=", ["get", "ramp"], 1]];
    const meta = (title) => ({ "movera:title": title, "movera:group": "Roads", "movera:marks": true });
    const before = map.getLayer("road_shield") ? "road_shield" : undefined;
    const defs = [
      // Not in tunnels (they run under the blocks).
      { id: "marks_oneway_line", type: "line", source: "openmaptiles", "source-layer": "transportation", filter: ["all", one.filter, ["!=", ["get", "brunnel"], "tunnel"]],
        layout: { visibility: "none", "line-cap": "round" }, paint: {}, metadata: meta("One-way streets: line marks") },
      { id: "marks_motorway", type: "symbol", source: "openmaptiles", "source-layer": "transportation", filter: motorway,
        layout: { visibility: "none", "symbol-placement": "line", "icon-image": "movera-arrow-chevron", "icon-rotation-alignment": "map",
          "icon-allow-overlap": true, "icon-ignore-placement": true }, paint: {}, metadata: meta("Motorways: marks") },
      { id: "marks_motorway_line", type: "line", source: "openmaptiles", "source-layer": "transportation", filter: motorway,
        layout: { visibility: "none", "line-cap": "round" }, paint: {}, metadata: meta("Motorways: line marks") },
    ];
    for (const d of defs) if (!map.getLayer(d.id)) map.addLayer(d, before);
  }

  let customShown = null, customLoading = null;
  // ctx: { zoomExpr, at, colourExpr, sdfImage, fileStyle, palette, say }
  function apply(map, s, ctx) {
    if (!ctx.fileStyle || !map.getLayer("road_oneway")) return;
    addLayers(map, ctx.fileStyle);
    const g = s.g, pro = (id) => ((s.X || {}).props || {})[id] || {};
    const num = (v) => ctx.zoomExpr([v], (z) => ctx.at(v, z));
    const scaled = (v, k) => ctx.zoomExpr([v], (z) => +(ctx.at(v, z) * k).toFixed(3));
    const zNow = map.getZoom();
    const custom = g.mcustom;
    if (custom && custom !== customShown && custom !== customLoading && window.MoveraArrows) {
      customLoading = custom;
      window.MoveraArrows.maskDraw(custom).then((draw) => {
        if (map.hasImage("movera-arrow-custom")) map.updateImage("movera-arrow-custom", ctx.sdfImage(32, 32, draw));
        customShown = custom; customLoading = null; map.triggerRepaint();
      }).catch(() => { customLoading = null; ctx.say("That icon could not be read."); });
    }
    for (const k of ["om", "mm"]) {
      const m = g[k], K = KIND[k];
      const off = m.t === "none" || (k === "om" && (g.oneway === false || (s.L.road_oneway || {}).v === false));
      // One-way: the layer's own edits in "All layers" (colour, opacity, icon size) still count.
      const L = k === "om" ? (s.L.road_oneway || {}) : {};
      const ownOne = k === "om" ? (ctx.fileStyle.layers.find((l) => l.id === "road_oneway") || {}) : {};
      const baseOp = typeof ((ownOne.paint || {})["icon-opacity"]) === "number" ? ownOne.paint["icon-opacity"] : 1;
      const colour = ctx.colourExpr(m.c || L.c || ctx.palette.oneway);
      const times = (a, b, base = 1) => (b == null ? scaled(a, base) : ctx.zoomExpr([a, b], (z) => +(base * ctx.at(a, z) * ctx.at(b, z)).toFixed(3)));
      // Symbol marks.
      {
        const id = K.symbol, p = pro(id);
        const set = (kind, prop, v) => { if (`${kind}:${prop}` in p) return; kind === "paint" ? map.setPaintProperty(id, prop, v) : map.setLayoutProperty(id, prop, v); };
        const on = !off && SYMBOL.has(m.t);
        map.setLayoutProperty(id, "visibility", on ? "visible" : "none");
        // Written even while hidden, so a change shows as soon as the marks are switched on.
        {
          const own = (ctx.fileStyle.layers.find((l) => l.id === id) || {}).layout || {};
          const image = m.t === "default" ? (own["icon-image"] || "movera-oneway")
            : m.t === "arrow" ? `movera-arrow-${m.sh}` : m.t === "dots" ? "movera-arrow-dot" : m.t === "ticks" ? "movera-mark-tick" : "movera-arrow-custom";
          const base = m.t === "default" && typeof own["icon-size"] === "number" ? own["icon-size"] : 0.8;
          set("layout", "icon-image", image);
          set("layout", "icon-size", times(m.sz, L.is ?? L.s, base));
          set("layout", "symbol-spacing", Math.max(10, +ctx.at(m.sp, zNow) || 100));
          set("paint", "icon-color", colour);
          set("paint", "icon-opacity", times(m.op, L.op ?? baseOp));
          if (k === "om" && !(`layout:icon-rotate` in p)) map.setLayoutProperty(id, "icon-rotate", ["match", ["get", "oneway"], -1, 180, 0]);
          // From the later of the marks' own "from zoom" and the layer's "visible from zoom".
          map.setLayerZoomRange(id, Math.max(+ctx.at(m.mz, zNow) || 0, L.mn ?? 0), L.mx ?? 24);
        }
      }
      // Line marks.
      {
        const id = K.line, p = pro(id);
        const set = (kind, prop, v) => { if (`${kind}:${prop}` in p) return; kind === "paint" ? map.setPaintProperty(id, prop, v) : map.setLayoutProperty(id, prop, v); };
        const on = !off && LINE.has(m.t);
        map.setLayoutProperty(id, "visibility", on ? "visible" : "none");
        {
          const dl = Math.max(0.1, +ctx.at(m.dl, zNow) || 2), dg = Math.max(0.1, +ctx.at(m.dg, zNow) || 2);
          set("paint", "line-color", colour);
          set("paint", "line-opacity", num(m.op));
          set("paint", "line-width", m.t === "double" ? scaled(m.w, 0.6) : m.t === "dotted" ? scaled(m.w, 1.6) : num(m.w));
          set("paint", "line-gap-width", m.t === "double" ? scaled(m.w, 2.5) : 0);
          set("paint", "line-dasharray", m.t === "dashes" ? [dl, dg] : m.t === "dotted" ? [0.01, dg] : [1, 0]);
          map.setLayerZoomRange(id, +ctx.at(m.mz, zNow) || 0, 24);
        }
      }
    }
  }

  // Simple-tab rows for one set (om or mm). ui: { choose, range, colour, row, note, say, changed, syncAll, settings }
  function rows(k, ui) {
    const G = (key) => () => ui.settings().g[k][key];
    const S = (key) => (v) => { ui.settings().g[k][key] = v; };
    const shapes = Object.entries((window.MoveraArrows || { SHAPES: {} }).SHAPES).map(([v, s]) => [v, s.name]);
    const t = KIND[k].title;
    const upload = document.createElement("input"); upload.type = "file"; upload.accept = "image/png,image/svg+xml,image/webp";
    upload.addEventListener("change", async () => {
      const f = upload.files && upload.files[0]; if (!f || !window.MoveraArrows) return;
      try {
        const url = await window.MoveraArrows.fromFile(f);
        const g = ui.settings().g;
        if (url.length > window.MoveraArrows.LINK_LIMIT) { ui.say("That icon is too detailed to keep in the link; use a simpler one."); return; }
        g.mcustom = url; g[k].t = "custom"; customShown = null;
        ui.changed(); ui.syncAll(); ui.say("Your icon is used, and kept in the link.");
      } catch (e) { ui.say("That file is not an image (use PNG or SVG)."); }
      upload.value = "";
    });
    return [
      ui.choose(`${t}: kind`, TYPES, G("t"), S("t")),
      ui.choose(`${t}: arrow shape`, shapes, G("sh"), S("sh")),
      ui.row(`${t}: upload my own icon (PNG or SVG, pointing right)`, upload),
      ui.colour(`${t}: colour`, () => ui.settings().g[k].c || ui.palette().oneway, S("c")),
      ui.range(`${t}: size (arrows, dots, ticks)`, 0.3, 3, 0.05, G("sz"), S("sz")),
      ui.range(`${t}: line width (dashes, dotted, double, centre)`, 0.3, 6, 0.1, G("w"), S("w"), (v) => `${(+v).toFixed(1)} px`),
      ui.range(`${t}: opacity`, 0, 1, 0.05, G("op"), S("op"), (v) => `${Math.round(v * 100)}%`),
      ui.range(`${t}: spacing (arrows, dots, ticks)`, 20, 400, 5, G("sp"), S("sp"), (v) => `${Math.round(v)} px`, { zoom: false }),
      ui.range(`${t}: dash length`, 0.2, 10, 0.1, G("dl"), S("dl"), (v) => `×${(+v).toFixed(1)}`, { zoom: false }),
      ui.range(`${t}: gap`, 0.2, 10, 0.1, G("dg"), S("dg"), (v) => `×${(+v).toFixed(1)}`, { zoom: false }),
      ui.range(`${t}: from zoom`, 8, 19, 0.5, G("mz"), S("mz"), (v) => `z${(+v).toFixed(1)}`, { zoom: false }),
    ];
  }
  const kindOfLayer = (id) => (id === "road_oneway" || id === "marks_oneway_line" ? "om" : id === "marks_motorway" || id === "marks_motorway_line" ? "mm" : null);
  // A short tick across the line (for "Short ticks").
  const tick = (g) => g.fillRect(13, 5, 6, 22);
  window.MoveraMarks = { TYPES, DEFAULTS, KIND, LAYER_IDS, ensure, apply, rows, kindOfLayer, tick };
})();
