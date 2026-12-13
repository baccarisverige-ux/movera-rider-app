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
  // Below zoom 13 roads are thin grey lines (fill = outline colour); from 13 the light fill.
  const lowThin = (fill) => ({ c: { k: [[12, "#BFC3C8"], [13, fill]], m: "t" } });
  // Street widths by zoom (×): unchanged far out (thin lines), filled bands in the streets
  // (a residential street about 12 px wide at zoom 16).
  const widen = (k14, k16, k18) => ({ k: [[12, 1], [14, k14], [16, k16], [18, k18]], m: "s" });
  const line = (id, title, filter, paint, extra = {}) => ({
    id, type: "line", source: "openmaptiles", "source-layer": "transportation", filter,
    layout: { "line-join": "round", ...(extra.layout || {}) }, paint, ...(extra.minzoom ? { minzoom: extra.minzoom } : {}),
    metadata: { "movera:added": true, "movera:title": title, "movera:before": extra.before || "road_oneway" },
  });
  const notTunnel = ["!=", ["get", "brunnel"], "tunnel"];
  const lines = ["match", ["geometry-type"], ["LineString", "MultiLineString"], true, false];

  const E = {
    palette: {
      bg: "#F8F8F8", water: "#A8E0F8", waterLabel: "#2F6FB0", park: "#C6EFCB", parkLabel: "#3C8A4F",
      landuse: "#F6F6F7", residential: "#F6F6F7", industrial: "#E4E5E7", sport: "#E4E5E7", hospital: "#EDEEF0", school: "#EDEEF0", cemetery: "#DDF0E0",
      forest: "#F3F8F3", grass: "#EEF7EF", farmland: "#F6F8F5", wetland: "#EDF6F3",
      ice: "#FFFFFF", building: "#E9EAEC", buildingLine: "#E9EAEC",
      motorway: "#9AA0A6", motorwayCasing: "#8A9096", trunk: "#D8DADD", trunkCasing: "#C2C5C9",
      primary: "#D8DADD", secondary: "#D8DADD", tertiary: "#D8DADD", minor: "#D8DADD", service: "#DFE1E3",
      roadOutline: "#C2C5C9", path: "#D2D5D9", rail: "#B5B8BC", waterway: "#9ED9F2",
      boundary: "#A9AEB4", label: "#555B63", labelSoft: "#6B7178", halo: "#FFFFFF",
      roadLabel: "#555B63", accent: "#2F6FB0",
      labelCity: "#5A7A9A", labelTown: "#5A7A9A", labelSuburb: "#5A7A9A", labelVillage: "#6B7178",
      labelCountry: "#6B7178", labelPoi: "#8A9097", labelStreet: "#555B63",
      shield: "#2E8B4A", shieldText: "#FFFFFF", oneway: "#9AA0A6",
      tunnel: "#E6E8EA", cycleway: "#C9D7E6",
      sky: "#EEF5FA", horizon: "#FFFFFF", fog: "#FFFFFF",
    },
    g: {
      f: "opensans", rw: 1.15, ls: 1.1,
      pz: true,                       // tilt follows zoom: flat far out, 55° in the streets
      sky: true, shb: 0.5, hfb: 0.7, fgb: 0.75, atm: 0.25,
    },
    L: {
      road_minor: { ...lowThin("#D8DADD"), s: widen(2.2, 1.9, 1.6) }, road_minor_casing: { s: widen(2.2, 1.9, 1.6) },
      road_service: { ...lowThin("#DFE1E3"), s: widen(2.4, 2.4, 2) }, road_service_casing: { s: widen(2.4, 2.4, 2) },
      road_tertiary: { ...lowThin("#D8DADD"), s: widen(1.6, 1.5, 1.35) }, road_tertiary_casing: { s: widen(1.6, 1.5, 1.35) },
      road_secondary: { ...lowThin("#D8DADD"), s: widen(1.4, 1.35, 1.25) }, road_secondary_casing: { s: widen(1.4, 1.35, 1.25) },
      road_primary: { ...lowThin("#D8DADD"), s: widen(1.2, 1.15, 1.1) }, road_primary_casing: { s: widen(1.2, 1.15, 1.1) },
      road_trunk: lowThin("#D8DADD"),
      road_motorway_casing: { c: "#8A9096" },
      // Labels large and dark: streets about 17 px at zoom 16, main roads 18, towns bigger and bold.
      road_label_minor: { w: "bold", s: 1.4 }, road_label_major: { w: "bold", s: 1.25 },
      water_label: { w: "bold" }, waterway_label: { w: "bold" },
      place_town: { w: "bold", s: 1.25 }, place_city: { w: "bold", s: 1.15 }, place_suburb: { s: 1.2 }, place_village: { s: 1.1 },
    },
    X: {
      props: {
        // Far out the motorway is a double thin line (light fill, dark outline); ramps lighter.
        road_motorway: { "paint:line-color": ["step", ["zoom"], "#F8F8F8", 13, ["case", ["==", ["get", "ramp"], 1], "#B4B9BE", "#9AA0A6"]] },
        // Shields per country: E-roads green, Swedish national roads blue, Danish yellow with black text.
        road_shield: {
          "layout:text-field": ["case", isE, eText, firstRef],
          "paint:icon-color": ["case", isE, "#2E8B4A", isDK, "#F5D03B", "#2F6FD6"],
          "paint:text-color": ["case", isDK, "#111111", "#FFFFFF"],
          "paint:icon-halo-color": ["case", isDK, "#3A3A3A", "#FFFFFF"],
          "paint:icon-halo-width": 1,
        },
        // Places: names only, no icons.
        ...Object.fromEntries(["poi_food", "poi_shops", "poi_transport", "poi_health", "poi_education", "poi_tourism"].map((id) =>
          [id, { "paint:icon-opacity": 0, "layout:text-anchor": "center", "layout:text-offset": [0, 0] }])),
        place_suburb: { "layout:text-letter-spacing": 0.12 },
      },
      filters: {
        road_shield: ["all", ["has", "ref"], ["==", ["index-of", ".", ref], -1],
          ["match", ["get", "class"], ["motorway", "trunk", "primary", "secondary"], true, false], ["any", isE, isSE, isDK, isNumMain]],
      },
      added: [
        line("e_motorway_lanes", "Motorway lane lines",
          ["all", lines, notTunnel, ["==", ["get", "class"], "motorway"], ["!=", ["get", "ramp"], 1]],
          { "line-color": "#D0D3D6", "line-width": ["interpolate", ["linear"], ["zoom"], 14, 0.8, 18, 1.6], "line-dasharray": [3, 3] },
          { minzoom: 14 }),
        line("e_main_centre", "Main road centre line",
          ["all", lines, notTunnel, ["match", ["get", "class"], ["primary", "trunk"], true, false]],
          { "line-color": "#F4F5F6", "line-width": 0.8, "line-dasharray": [4, 4] }, { minzoom: 15 }),
        line("e_rail_ties", "Rail cross ties",
          ["all", lines, notTunnel, ["==", ["get", "class"], "rail"]],
          { "line-color": "#B5B8BC", "line-width": ["interpolate", ["linear"], ["zoom"], 15, 4, 18, 7], "line-dasharray": [0.15, 1.2] },
          { minzoom: 15, before: "transit" }),
        line("e_tracks", "Tracks (unpaved)",
          ["all", lines, notTunnel, ["==", ["get", "class"], "track"]],
          { "line-color": "#E2D4A8", "line-width": ["interpolate", ["linear"], ["zoom"], 12, 0.8, 16, 2.5] }, { minzoom: 12, before: "road_path" }),
        line("e_parking_rows", "Parking rows (grey)",
          ["all", lines, ["==", ["get", "service"], "parking_aisle"]],
          { "line-color": "#E6E7E9", "line-width": ["interpolate", ["linear"], ["zoom"], 15, 4, 18, 18] },
          { minzoom: 15, before: "road_service_casing", layout: { "line-cap": "butt" } }),
        line("e_parking_lines", "Parking row lines (white)",
          ["all", lines, ["==", ["get", "service"], "parking_aisle"]],
          { "line-color": "#FFFFFF", "line-width": 1 }, { minzoom: 16, before: "road_service_casing" }),
        {
          id: "e_county_refs", type: "symbol", source: "openmaptiles", "source-layer": "transportation_name", minzoom: 11,
          filter: ["all", ["has", "ref"], ["in", " ", ref], ["!", ["has", "route_1_network"]], ["!", isE],
            ["match", ["get", "class"], ["primary", "secondary", "tertiary", "trunk"], true, false]],
          layout: { "text-field": firstRef, "text-font": ["Open Sans Regular"], "text-size": 11, "symbol-placement": "line",
            "symbol-spacing": 350, "text-rotation-alignment": "map" },
          paint: { "text-color": "#6B7178", "text-halo-color": "#FFFFFF", "text-halo-width": 1.2 },
          metadata: { "movera:added": true, "movera:title": "County road numbers (plain text)", "movera:before": "road_shield" },
        },
        {
          id: "e_junction_refs", type: "symbol", source: "openmaptiles", "source-layer": "transportation_name", minzoom: 12,
          filter: ["all", ["has", "ref"], ["==", ["get", "class"], "motorway"], ["!", ["has", "route_1_network"]], ["!", isE]],
          layout: { "text-field": ["concat", "(", ref, ")"], "text-font": ["Open Sans Regular"], "text-size": 11,
            "symbol-placement": "line-center", "text-rotation-alignment": "viewport" },
          paint: { "text-color": "#6B7178", "text-halo-color": "#FFFFFF", "text-halo-width": 1.2 },
          metadata: { "movera:added": true, "movera:title": "Junction numbers", "movera:before": "road_shield" },
        },
      ],
    },
  };
  window.MoveraPresets = { E };
})();
