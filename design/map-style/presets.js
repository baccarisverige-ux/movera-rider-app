// Movera map style: preset E ("navigation"), from the owner's reference screenshots
// (Södertälje, Sala, Hallsberg, Järna, Nyköping, Copenhagen). Our own colours and layers;
// no icons, mascots, hazard symbols or branding from any other app.
// A preset is: core colours (palette), global settings (g), per-layer edits (L, the Simple
// tab's) and exact properties / extra layers (X, the Pro tab's). All of it can be edited.
"use strict";

(function () {
  const ref = ["get", "ref"];
  const net = ["downcase", ["coalesce", ["get", "route_1_network"], ""]];
  const isE = ["==", ["slice", ref, 0, 2], "E "];
  const isDK = ["==", ["slice", net, 0, 3], "dk:"];
  const isSE = ["match", net, ["se:rv", "se:national", "se:primary"], true, false];
  const firstRef = ["case", [">=", ["index-of", ";", ref], 0], ["slice", ref, 0, ["index-of", ";", ref]], ref];
  // A national road whose way has no route relation still has its number ("57").
  const isNumMain = ["all", [">", ["to-number", firstRef, 0], 0], ["match", ["get", "class"], ["primary", "trunk"], true, false]];
  const eText = ["concat", "E", ["case", [">=", ["index-of", ";", ref], 0], ["slice", ref, 2, ["index-of", ";", ref]], ["slice", ref, 2]]];
  const line = (id, title, filter, paint, extra = {}) => ({
    id, type: "line", source: "openmaptiles", "source-layer": "transportation", filter,
    layout: { "line-join": "round", ...(extra.layout || {}) }, paint, ...(extra.minzoom ? { minzoom: extra.minzoom } : {}),
    metadata: { "movera:added": true, "movera:title": title, "movera:before": extra.before || "road_oneway" },
  });
  const notTunnel = ["!=", ["get", "brunnel"], "tunnel"];
  const lines = ["match", ["geometry-type"], ["LineString", "MultiLineString"], true, false];

  // Street widths by zoom (×): unchanged far out (thin lines), wide flat bands in the streets.
  const widen = (k14, k15, k16, k18) => ({ k: [[12, 1], [14, k14], [15, k15], [16, k16], [18, k18]], m: "s" });
  // Far out (zoom 10 and below) every road is a thin grey line; from 11 its own fill.
  const far = (fill) => ({ k: [[10, "#B9BEC4"], [11, fill]], m: "t" });
  const noEdge = { v: false };   // roads have no casing / edge in E

  const E = {
    palette: {
      bg: "#F8F9F8", water: "#9FE3FB", waterway: "#9FE3FB", waterLabel: "#1E4E8C",
      park: "#BDF2C8", forest: "#BDF2C8", grass: "#BDF2C8", cemetery: "#BDF2C8", parkLabel: "#3C8A4F",
      farmland: "#F3F6F2", wetland: "#D7F0E3", sand: "#EFE7CC",
      landuse: "#F8F9F8", residential: "#F8F9F8",
      industrial: "#E3E5E8", hospital: "#E3E5E8", school: "#E3E5E8", sport: "#E3E5E8",
      ice: "#FFFFFF", building: "#E3E5E8", buildingLine: "#E3E5E8",
      motorway: "#8E929A", motorwayCasing: "#8E929A", trunk: "#B3B7BC", trunkCasing: "#B3B7BC",
      primary: "#B3B7BC", secondary: "#C4C7CC", tertiary: "#C4C7CC", minor: "#CDD0D4", service: "#D5D8DB",
      roadOutline: "#CDD0D4", path: "#D5D8DB", rail: "#B9BCC0",
      boundary: "#A9AEB4", label: "#4A4F55", labelSoft: "#6B7178", halo: "#FFFFFF",
      roadLabel: "#4A4F55", accent: "#1F73D8",
      labelCity: "#5C7A99", labelTown: "#5C7A99", labelSuburb: "#5C7A99", labelVillage: "#4A4F55",
      labelCountry: "#6B7178", labelPoi: "#8A9097", labelStreet: "#4A4F55",
      shield: "#1E8F45", shieldText: "#FFFFFF", oneway: "#6F737A",
      tunnel: "#E1E3E6", cycleway: "#D5D8DB",
      sky: "#EEF5FA", horizon: "#FFFFFF", fog: "#FFFFFF",
    },
    // density -3: only the biggest places get a name (rank 2 or better).
    g: { f: "inter", rw: 1.15, ls: 1, pz: false, pitch: 0, oneway: true, density: -3 },
    L: {
      // Woods: bright mint in the streets, faint patches far out.
      // Far out (zoom 10 and below) the land is almost white: woods and parks only faint patches.
      landcover_forest: { c: { k: [[10, "#EEF7EF"], [11, "#BDF2C8"]], m: "t" } },
      landcover_grass: { c: { k: [[10, "#EEF7EF"], [11, "#BDF2C8"]], m: "t" } },
      park: { c: { k: [[10, "#EEF7EF"], [11, "#BDF2C8"]], m: "t" } },
      waterway: { s: 1.6 },
      road_minor: { c: far("#CDD0D4"), s: widen(2.3, 2.6, 2.2, 2) },
      road_service: { c: far("#D5D8DB") },
      road_tertiary: { c: far("#C4C7CC"), s: widen(1.75, 1.75, 1.75, 1.6) },
      road_secondary: { c: far("#C4C7CC"), s: widen(1.5, 1.5, 1.5, 1.4) },
      road_primary: { c: far("#B3B7BC"), s: widen(1.45, 1.45, 1.45, 1.35) },
      road_trunk: { c: far("#B3B7BC"), s: widen(1.3, 1.3, 1.3, 1.25) },
      road_motorway: { s: widen(1.4, 1.55, 1.7, 1.6) },
      // No edges, except the motorway far out (a slightly darker double line).
      road_minor_casing: noEdge, road_service_casing: noEdge, road_tertiary_casing: noEdge,
      road_secondary_casing: noEdge, road_primary_casing: noEdge, road_trunk_casing: noEdge,
      road_motorway_casing: { c: { k: [[10, "#9DA2A8"], [11, "#8E929A"]], m: "t" } },
      // Small labels: streets about 12 px at zoom 16, places about 14 px, place names 10 px.
      road_label_minor: { w: "bold", s: 1.1 }, road_label_major: { w: "bold", s: 0.95 },
      water_label: { w: "regular", s: 0.9 }, waterway_label: { w: "regular", s: 0.9 },
      place_town: { w: "bold", s: 1 }, place_city: { w: "bold", s: 0.85 }, place_suburb: { w: "bold", s: 0.95 },
      place_village: { s: 0.95 },
      ...Object.fromEntries(["poi_food", "poi_shops", "poi_transport", "poi_health", "poi_education", "poi_tourism"].map((id) => [id, { s: 0.9 }])),
    },
    X: {
      props: {
        // Far out the motorway is a double thin line (light fill, darker edge); ramps lighter.
        road_motorway: { "paint:line-color": ["step", ["zoom"], "#F8F9F8", 11, ["case", ["==", ["get", "ramp"], 1], "#A9ADB3", "#8E929A"]] },
        // Shields per country: E-roads green with a white edge, Swedish national roads blue, Danish yellow.
        road_shield: {
          "layout:text-field": ["case", isE, eText, firstRef],
          "paint:icon-color": ["case", isE, "#1E8F45", isDK, "#F5D03B", "#1F73D8"],
          "paint:text-color": ["case", isDK, "#111111", "#FFFFFF"],
          "paint:icon-halo-color": ["case", isDK, "#3A3A3A", "#FFFFFF"],
          "paint:icon-halo-width": 1,
        },
        // Place names: small, grey, no icons.
        ...Object.fromEntries(["poi_food", "poi_shops", "poi_transport", "poi_health", "poi_education", "poi_tourism"].map((id) =>
          [id, { "paint:icon-opacity": 0, "layout:text-anchor": "center", "layout:text-offset": [0, 0] }])),
        // Street names along the road, on it, with a thin halo.
        road_label_minor: { "paint:text-halo-width": 1 }, road_label_major: { "paint:text-halo-width": 1 },
        road_oneway: { "paint:icon-color": "#6F737A" },
      },
      filters: {
        // Town centres stay white: only industrial areas are grey (not retail / commercial).
        landuse_industrial: ["match", ["get", "class"], ["industrial"], true, false],
        road_shield: ["all", ["has", "ref"], ["==", ["index-of", ".", ref], -1],
          ["match", ["get", "class"], ["motorway", "trunk", "primary", "secondary"], true, false], ["any", isE, isSE, isDK, isNumMain]],
      },
      added: [
        // Direction arrows along every motorway carriageway.
        {
          id: "e_motorway_arrows", type: "symbol", source: "openmaptiles", "source-layer": "transportation", minzoom: 14,
          filter: ["all", lines, notTunnel, ["==", ["get", "class"], "motorway"]],
          layout: { "symbol-placement": "line", "symbol-spacing": 110, "icon-image": "movera-chevron", "icon-size": 1.1,
            "icon-rotation-alignment": "map", "icon-allow-overlap": true, "icon-ignore-placement": true },
          paint: { "icon-color": "#6F737A" },
          metadata: { "movera:added": true, "movera:title": "Motorway direction arrows", "movera:before": "road_shield" },
        },
        line("e_rail_ties", "Rail cross ties",
          ["all", lines, notTunnel, ["==", ["get", "class"], "rail"]],
          { "line-color": "#B9BCC0", "line-width": ["interpolate", ["linear"], ["zoom"], 15, 4, 18, 7], "line-dasharray": [0.15, 1.2] },
          { minzoom: 15, before: "transit" }),
        line("e_tracks", "Tracks (unpaved)",
          ["all", lines, notTunnel, ["==", ["get", "class"], "track"]],
          { "line-color": "#E2D7B0", "line-width": ["interpolate", ["linear"], ["zoom"], 12, 1, 14, 3, 16, 7, 18, 12] }, { minzoom: 12, before: "road_path" }),
        line("e_parking_lines", "Parking row lines (white)",
          ["all", lines, ["==", ["get", "service"], "parking_aisle"]],
          { "line-color": "#FFFFFF", "line-width": 1 }, { minzoom: 16, before: "road_oneway" }),
        {
          id: "e_county_refs", type: "symbol", source: "openmaptiles", "source-layer": "transportation_name", minzoom: 11,
          filter: ["all", ["has", "ref"], ["in", " ", ref], ["!", ["has", "route_1_network"]], ["!", isE],
            ["match", ["get", "class"], ["primary", "secondary", "tertiary", "trunk"], true, false]],
          layout: { "text-field": firstRef, "text-font": ["Inter Regular"], "text-size": 11, "symbol-placement": "line",
            "symbol-spacing": 350, "text-rotation-alignment": "map" },
          paint: { "text-color": "#6B7178", "text-halo-color": "#FFFFFF", "text-halo-width": 1 },
          metadata: { "movera:added": true, "movera:title": "County road numbers (plain text)", "movera:before": "road_shield" },
        },
        {
          // "(141) Trafikplats Vasa": the junction's number and, where the data has it, its name.
          id: "e_junction_refs", type: "symbol", source: "openmaptiles", "source-layer": "transportation_name", minzoom: 12,
          filter: ["all", ["has", "ref"], ["==", ["get", "class"], "motorway"], ["!", ["has", "route_1_network"]], ["!", isE]],
          layout: { "text-field": ["case", ["has", "name"], ["concat", "(", ref, ") ", ["get", "name"]], ["concat", "(", ref, ")"]],
            "text-font": ["Inter Regular"], "text-size": 11, "symbol-placement": "line-center", "text-rotation-alignment": "viewport",
            "text-max-width": 12 },
          paint: { "text-color": "#6B7178", "text-halo-color": "#FFFFFF", "text-halo-width": 1 },
          metadata: { "movera:added": true, "movera:title": "Junction numbers and names", "movera:before": "road_shield" },
        },
      ],
    },
  };
  window.MoveraPresets = { E };
})();
