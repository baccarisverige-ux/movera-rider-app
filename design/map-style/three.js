// Movera map style editor: "3D everything" (owner 2026-12-13).
// - Areas as real 3D blocks (fill-extrusion): industrial, school, hospital, sports, parks.
//   Each: on / off, height, colour, shaded walls, opacity, from zoom (height, colour and
//   opacity per zoom with Z). Water stays flat: MapLibre cannot extrude below the ground.
//   The map data has no parking areas (only parking rows), so there is nothing to raise.
// - Roads are lines, and MapLibre cannot extrude lines. "Raised roads" gives them a raised
//   look instead: a blurred shadow cast away from the light (Light → direction), a lighter top
//   edge, per road class, and a higher shadow for bridges.
"use strict";

(function () {
  const AREAS = {
    industrial: { layer: "landuse_industrial", title: "Industrial and commercial", pal: "industrial", h: 8 },
    school: { layer: "landuse_school", title: "School and university", pal: "school", h: 6 },
    hospital: { layer: "landuse_hospital", title: "Hospital", pal: "hospital", h: 10 },
    sport: { layer: "landuse_sport", title: "Sport and play", pal: "sport", h: 1 },
    park: { layer: "park", title: "Parks (slightly raised)", pal: "park", h: 1 },
  };
  const ROADS = {
    minor: { title: "Residential and service streets", layers: ["road_minor", "road_service"] },
    mid: { title: "Tertiary and secondary roads", layers: ["road_tertiary", "road_secondary"] },
    main: { title: "Primary and trunk roads", layers: ["road_primary", "road_trunk"] },
    motorway: { title: "Motorways", layers: ["road_motorway"] },
  };
  const area = (k) => ({ on: false, h: AREAS[k].h, c: null, vg: true, op: 0.9, mz: 14 });
  const DEFAULTS = {
    x3: Object.fromEntries(Object.keys(AREAS).map((k) => [k, area(k)])),
    r3: { on: false, look: 1, sc: "#2B2F36", sop: 0.25, sb: 3, so: 3, hl: "#FFFFFF", hop: 0.6, br: 2,
      cls: { minor: true, mid: true, main: true, motorway: true } },
  };
  function ensure(g) {
    const x3 = g.x3 || {};
    g.x3 = Object.fromEntries(Object.keys(AREAS).map((k) => [k, { ...area(k), ...(x3[k] || {}) }]));
    g.r3 = { ...DEFAULTS.r3, ...(g.r3 || {}), cls: { ...DEFAULTS.r3.cls, ...((g.r3 || {}).cls || {}) } };
    return g;
  }

  const ids = { area: (k) => `x3d_${k}`, shadow: (r) => `r3_shadow_${r}`, edge: (r) => `r3_edge_${r}` };
  function addLayers(map, fileStyle) {
    const meta = (title) => ({ "movera:title": title, "movera:group": "3D everything", "movera:x3d": true });
    const firstRoad = map.getLayer("road_tunnel") ? "road_tunnel" : undefined;
    for (const [k, a] of Object.entries(AREAS)) {
      const f = fileStyle.layers.find((l) => l.id === a.layer);
      if (!f || map.getLayer(ids.area(k))) continue;
      map.addLayer({ id: ids.area(k), type: "fill-extrusion", source: f.source, "source-layer": f["source-layer"], ...(f.filter ? { filter: f.filter } : {}),
        layout: { visibility: "none" }, paint: {}, metadata: meta(`3D: ${a.title}`) }, map.getLayer("building") ? "building" : firstRoad);
    }
    for (const [r, R] of Object.entries(ROADS)) {
      for (const lid of R.layers) {
        const f = fileStyle.layers.find((l) => l.id === lid);
        if (!f) continue;
        if (!map.getLayer(ids.shadow(lid))) map.addLayer({ id: ids.shadow(lid), type: "line", source: f.source, "source-layer": f["source-layer"],
          filter: f.filter, layout: { visibility: "none", "line-join": "round", "line-cap": "round" }, paint: {}, metadata: meta(`Raised roads: shadow, ${R.title}`) }, firstRoad);
        if (!map.getLayer(ids.edge(lid))) map.addLayer({ id: ids.edge(lid), type: "line", source: f.source, "source-layer": f["source-layer"],
          filter: f.filter, layout: { visibility: "none", "line-join": "round" }, paint: {}, metadata: meta(`Raised roads: top edge, ${R.title}`) },
          map.getLayer("road_oneway") ? "road_oneway" : undefined);
      }
    }
    // Bridges: a second, longer shadow.
    const any = fileStyle.layers.find((l) => l.id === "road_minor");
    if (any && !map.getLayer("r3_shadow_bridges")) map.addLayer({ id: "r3_shadow_bridges", type: "line", source: any.source, "source-layer": "transportation",
      filter: ["all", ["match", ["geometry-type"], ["LineString", "MultiLineString"], true, false], ["==", ["get", "brunnel"], "bridge"]],
      layout: { visibility: "none", "line-join": "round", "line-cap": "round" }, paint: {}, metadata: meta("Raised roads: bridge shadow") }, firstRoad);
  }

  // A zoom curve (or number) times k, sampled at whole zooms (MapLibre wants ["zoom"] on top).
  function scaledCurve(v, k, evalBase) {
    if (typeof v === "number") return +(v * k).toFixed(3);
    if (!Array.isArray(v) || v[0] !== "interpolate") return 0;
    const e = ["interpolate", ["linear"], ["zoom"]];
    for (let z = 0; z <= 22; z++) e.push(z, +(evalBase(v, z) * k).toFixed(3));
    return e;
  }

  // ctx: { zoomExpr, at, colourExpr, evalBase, fileStyle, palette }
  function apply(map, s, ctx) {
    if (!ctx.fileStyle || !map.getLayer("road_minor")) return;
    addLayers(map, ctx.fileStyle);
    const g = s.g, zNow = map.getZoom(), num = (v) => ctx.zoomExpr([v], (z) => ctx.at(v, z));
    const pro = (id) => ((s.X || {}).props || {})[id] || {};
    const setter = (id) => (kind, prop, v) => { if (`${kind}:${prop}` in pro(id)) return; kind === "paint" ? map.setPaintProperty(id, prop, v) : map.setLayoutProperty(id, prop, v); };
    for (const [k, a] of Object.entries(AREAS)) {
      const id = ids.area(k), x = g.x3[k]; if (!map.getLayer(id)) continue;
      map.setLayoutProperty(id, "visibility", x.on ? "visible" : "none");   // properties written even while off
      const set = setter(id);
      set("paint", "fill-extrusion-color", ctx.colourExpr(x.c || ctx.palette[a.pal]));
      set("paint", "fill-extrusion-height", num(x.h));
      set("paint", "fill-extrusion-base", 0);
      set("paint", "fill-extrusion-opacity", num(x.op));
      set("paint", "fill-extrusion-vertical-gradient", !!x.vg);
      map.setLayerZoomRange(id, +ctx.at(x.mz, zNow) || 0, 24);
    }
    // Raised roads: shadow away from the light, lighter top edge.
    const r3 = g.r3, look = +ctx.at(r3.look, zNow) || 0;
    // The shadow moves away from the light; it follows a per-zoom light direction too.
    const shiftAt = (z, mult) => {
      const dir = ((+ctx.at(g.la, z) || 0) + 180) * Math.PI / 180, d = (+ctx.at(r3.so, z) || 0) * look * mult;
      return [+(Math.sin(dir) * d).toFixed(2), +(-Math.cos(dir) * d).toFixed(2)];
    };
    const translate = (mult) => {
      if (!ctx.isKf(g.la) && !ctx.isKf(r3.so)) return shiftAt(zNow, mult);
      const e = ["interpolate", ["linear"], ["zoom"]];
      for (let z = 0; z <= 22; z++) e.push(z, ["literal", shiftAt(z, mult)]);
      return e;
    };
    const anchor = g.lanchor === "map" ? "map" : "viewport";
    for (const [r, R] of Object.entries(ROADS)) for (const lid of R.layers) {
      const on = r3.on && r3.cls[r] && map.getLayoutProperty(lid, "visibility") !== "none";
      const width = map.getPaintProperty(lid, "line-width");
      for (const [id, isShadow] of [[ids.shadow(lid), true], [ids.edge(lid), false]]) {
        if (!map.getLayer(id)) continue;
        map.setLayoutProperty(id, "visibility", on ? "visible" : "none");
        const set = setter(id);
        if (isShadow) {
          set("paint", "line-color", ctx.colourExpr(r3.sc));
          set("paint", "line-opacity", num(r3.sop));
          set("paint", "line-width", width);
          set("paint", "line-blur", num(r3.sb));
          set("paint", "line-translate", translate(1));
          set("paint", "line-translate-anchor", anchor);
        } else {
          set("paint", "line-color", ctx.colourExpr(r3.hl));
          set("paint", "line-opacity", num(r3.hop));
          // A thin light line on both edges of the road (a line with a gap as wide as the road), like a bevel.
          set("paint", "line-width", Math.max(0.4, 0.8 * look));
          set("paint", "line-gap-width", scaledCurve(width, 0.85, ctx.evalBase));
        }
      }
    }
    const b = "r3_shadow_bridges";
    if (map.getLayer(b)) {
      map.setLayoutProperty(b, "visibility", r3.on ? "visible" : "none");
      {
        const set = setter(b);
        set("paint", "line-color", ctx.colourExpr(r3.sc));
        set("paint", "line-opacity", num(r3.sop));
        set("paint", "line-width", map.getPaintProperty("road_secondary", "line-width"));
        set("paint", "line-blur", num(r3.sb));
        set("paint", "line-translate", translate(+ctx.at(r3.br, zNow) || 1));
        set("paint", "line-translate-anchor", anchor);
      }
    }
  }

  // Simple-tab rows. ui: { toggle, range, colour, note, section, settings, palette }
  function rows(ui) {
    const sub = (title, ...r) => { const d = ui.section(title); d.classList.add("sub"); d.append(...r); return d; };
    const g = () => ui.settings().g;
    const out = [ui.note("Tilt the map to see 3D. Areas become 3D blocks; roads cannot be 3D in MapLibre, so \"Raised roads\" gives them a shadow and a lighter edge instead.")];
    for (const [k, a] of Object.entries(AREAS)) {
      const G = (key) => () => g().x3[k][key], S = (key) => (v) => { g().x3[k][key] = v; };
      out.push(sub(`3D: ${a.title}`,
        ui.toggle(`${a.title}: 3D`, G("on"), S("on")),
        ui.range(`${a.title}: height`, 0, 60, 0.5, G("h"), S("h"), (v) => `${(+v).toFixed(1)} m`),
        ui.colour(`${a.title}: 3D colour`, () => g().x3[k].c || ui.palette()[a.pal], S("c")),
        ui.toggle(`${a.title}: shaded walls`, G("vg"), S("vg")),
        ui.range(`${a.title}: 3D opacity`, 0, 1, 0.05, G("op"), S("op"), (v) => `${Math.round(v * 100)}%`),
        ui.range(`${a.title}: 3D from zoom`, 10, 19, 0.5, G("mz"), S("mz"), (v) => `z${(+v).toFixed(1)}`, { zoom: false })));
    }
    out.push(sub("3D: water and parking", ui.note("Water stays flat: MapLibre cannot build below the ground. Parking areas are not in the map data (only the parking rows), so there is nothing to raise.")));
    const R = (key) => () => g().r3[key], RS = (key) => (v) => { g().r3[key] = v; };
    out.push(sub("Raised roads (shadow and top edge)",
      ui.toggle("Raised roads", R("on"), RS("on")),
      ui.range("Raised roads: height look", 0, 3, 0.05, R("look"), RS("look"), (v) => `×${(+v).toFixed(2)}`, { zoom: false }),
      ui.colour("Raised roads: shadow colour", R("sc"), RS("sc")),
      ui.range("Raised roads: shadow opacity", 0, 1, 0.05, R("sop"), RS("sop"), (v) => `${Math.round(v * 100)}%`),
      ui.range("Raised roads: shadow blur", 0, 12, 0.25, R("sb"), RS("sb"), (v) => `${(+v).toFixed(1)} px`),
      ui.range("Raised roads: shadow offset", 0, 12, 0.25, R("so"), RS("so"), (v) => `${(+v).toFixed(1)} px`, { zoom: false }),
      ui.colour("Raised roads: top edge colour", R("hl"), RS("hl")),
      ui.range("Raised roads: top edge opacity", 0, 1, 0.05, R("hop"), RS("hop"), (v) => `${Math.round(v * 100)}%`),
      ui.range("Raised roads: bridges higher (shadow ×)", 1, 5, 0.25, R("br"), RS("br"), (v) => `×${(+v).toFixed(2)}`, { zoom: false }),
      ...Object.entries(ROADS).map(([r, RR]) => ui.toggle(`Raised roads: ${RR.title}`, () => g().r3.cls[r], (v) => { g().r3.cls[r] = v; })),
      ui.note("The shadow falls away from the light (3D → Light → direction), and turns with the map when the light follows the map.")));
    return out;
  }
  window.MoveraThree = { AREAS, ROADS, DEFAULTS, ensure, apply, rows, ids };
})();
