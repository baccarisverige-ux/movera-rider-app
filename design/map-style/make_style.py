#!/usr/bin/env python3
"""Writes design/map-style/movera-style.json (variant B, Movera light).

Every coloured paint property names its palette key in the layer's
metadata ("movera:paint"), so index.html can recolour the style for the
other variants without a second style file.
"""
import json, sys

SRC = "openmaptiles"
B = {  # Variant B: Movera light, brand blue #007AFF accents.
    "bg": "#F4F5F7", "water": "#CFE3FA", "waterLabel": "#3C7BC4",
    "park": "#E2EFE3", "landuse": "#EEF0F2", "ice": "#FFFFFF",
    "building": "#E6E8EC", "buildingLine": "#D9DCE2",
    "motorway": "#9CC7FF", "motorwayCasing": "#6FA8F0",
    "primary": "#FFFFFF", "secondary": "#FFFFFF", "minor": "#FFFFFF",
    "roadOutline": "#D6DAE0",
    "path": "#D5D9E0", "rail": "#C9CDD4",
    "boundary": "#A9AFB9", "label": "#2B2F36", "labelSoft": "#6B717C",
    "halo": "#FFFFFF", "roadLabel": "#4A505A", "accent": "#007AFF",
    "parkLabel": "#3E8E57", "shield": "#007AFF", "shieldText": "#FFFFFF",
}

def name(lang="en"):
    return ["coalesce", ["get", f"name:{lang}"], ["get", "name:latin"], ["get", "name"]]

def layer(id, type, src_layer, paint_keys, paint, layout=None, filter=None,
          minzoom=None, maxzoom=None):
    l = {"id": id, "type": type, "source": SRC, "source-layer": src_layer}
    if minzoom is not None: l["minzoom"] = minzoom
    if maxzoom is not None: l["maxzoom"] = maxzoom
    if filter is not None: l["filter"] = filter
    if layout: l["layout"] = layout
    l["paint"] = dict(paint)
    for k, v in paint_keys.items():
        l["paint"][k] = B[v]
    l["metadata"] = {"movera:paint": paint_keys}
    return l

def cls(*names):
    return ["match", ["get", "class"], list(names), True, False]

not_tunnel = ["!=", ["get", "brunnel"], "tunnel"]
lines = ["match", ["geometry-type"], ["LineString", "MultiLineString"], True, False]

def road(id, classes, color, width, casing=None, casing_w=None, minzoom=None):
    out = []
    f = ["all", lines, cls(*classes)]
    if casing:
        out.append(layer(id + "_casing", "line", "transportation",
                         {"line-color": casing}, {
                             "line-width": casing_w,
                         }, {"line-cap": "round", "line-join": "round"},
                         f, minzoom))
    out.append(layer(id, "line", "transportation", {"line-color": color},
                     {"line-width": width},
                     {"line-cap": "round", "line-join": "round"}, f, minzoom))
    return out

def zw(*stops):
    return ["interpolate", ["exponential", 1.4], ["zoom"], *stops]

layers = [
    {"id": "background", "type": "background",
     "paint": {"background-color": B["bg"]},
     "metadata": {"movera:paint": {"background-color": "bg"}}},
    layer("landuse_residential", "fill", "landuse", {"fill-color": "landuse"},
          {"fill-opacity": 0.7}, filter=cls("residential", "suburb", "neighbourhood"),
          minzoom=10),
    layer("park", "fill", "park", {"fill-color": "park"}, {}),
    layer("landcover_green", "fill", "landcover", {"fill-color": "park"},
          {"fill-opacity": ["interpolate", ["linear"], ["zoom"], 5, 0.4, 12, 0.8]},
          filter=cls("wood", "grass", "farmland", "wetland")),
    layer("landcover_ice", "fill", "landcover", {"fill-color": "ice"}, {},
          filter=cls("ice")),
    layer("water", "fill", "water", {"fill-color": "water"}, {}, filter=not_tunnel),
    layer("waterway", "line", "waterway", {"line-color": "water"},
          {"line-width": zw(8, 0.5, 14, 2, 18, 6)}, filter=not_tunnel, minzoom=8),
    layer("building", "fill", "building",
          {"fill-color": "building", "fill-outline-color": "buildingLine"}, {},
          minzoom=14),
    layer("path", "line", "transportation", {"line-color": "path"},
          {"line-width": zw(15, 0.75, 18, 2), "line-dasharray": [2, 1.5]},
          filter=["all", lines, cls("path")], minzoom=15),
    layer("rail", "line", "transportation", {"line-color": "rail"},
          {"line-width": zw(10, 0.5, 16, 1.5)},
          filter=["all", lines, cls("rail", "transit")], minzoom=10),
    *road("road_minor", ["minor", "service"], "minor", zw(13, 0.5, 15, 3, 18, 14),
          "roadOutline", zw(13, 0.8, 15, 4.5, 18, 17), minzoom=12),
    *road("road_secondary", ["secondary", "tertiary"], "secondary",
          zw(8, 0.5, 12, 2, 15, 6, 18, 22), "roadOutline",
          zw(8, 0.8, 12, 3, 15, 8, 18, 26), minzoom=8),
    *road("road_primary", ["primary"], "primary",
          zw(5, 0.4, 10, 2, 15, 8, 18, 26), "roadOutline",
          zw(5, 0.7, 10, 3, 15, 10, 18, 30), minzoom=5),
    *road("road_motorway", ["motorway", "trunk"], "motorway",
          zw(4, 0.5, 10, 2.5, 15, 9, 18, 28), "motorwayCasing",
          zw(4, 0.8, 10, 3.5, 15, 11, 18, 32), minzoom=4),
    {**layer("building_3d", "fill-extrusion", "building",
             {"fill-extrusion-color": "building"},
             {"fill-extrusion-height": ["coalesce", ["get", "render_height"], 0],
              "fill-extrusion-base": ["coalesce", ["get", "render_min_height"], 0],
              "fill-extrusion-opacity": 0.8},
             {"visibility": "none"}, minzoom=14)},
    layer("boundary_country", "line", "boundary", {"line-color": "boundary"},
          {"line-width": ["interpolate", ["linear"], ["zoom"], 0, 0.6, 6, 1.2, 12, 2],
           "line-dasharray": [3, 2]},
          filter=["all", ["==", ["get", "admin_level"], 2],
                  ["!=", ["get", "maritime"], 1]]),
]

def label(id, src, keys, size, filter=None, minzoom=None, maxzoom=None,
          bold=False, line=False, extra=None):
    layout = {
        "text-field": name(),
        "text-font": ["Noto Sans Bold" if bold else "Noto Sans Regular"],
        "text-size": size,
        "text-max-width": 8,
    }
    if line:
        layout.update({"symbol-placement": "line", "text-rotation-alignment": "map"})
    if extra: layout.update(extra)
    paint = {"text-halo-width": 1.4}
    l = layer(id, "symbol", src, keys, paint, layout, filter, minzoom, maxzoom)
    l["metadata"]["movera:label"] = True
    font = layout["text-font"][0]
    l["metadata"]["movera:font"] = ("bold" if "Bold" in font else
                                    "italic" if "Italic" in font else "regular")
    return l

layers += [
    label("water_label", "water_name", {"text-color": "waterLabel", "text-halo-color": "halo"},
          ["interpolate", ["linear"], ["zoom"], 4, 10, 14, 13], minzoom=4,
          extra={"text-font": ["Noto Sans Italic"]}),
    label("road_label_minor", "transportation_name",
          {"text-color": "roadLabel", "text-halo-color": "halo"}, 11,
          filter=cls("minor", "service"), minzoom=15, line=True),
    label("road_label_major", "transportation_name",
          {"text-color": "roadLabel", "text-halo-color": "halo"},
          ["interpolate", ["linear"], ["zoom"], 12, 10, 16, 13],
          filter=cls("primary", "secondary", "tertiary", "trunk", "motorway"),
          minzoom=12, line=True),
    label("park_label", "park", {"text-color": "parkLabel", "text-halo-color": "halo"},
          ["interpolate", ["linear"], ["zoom"], 12, 10, 16, 13],
          filter=["has", "name"], minzoom=12),
    {**label("road_shield", "transportation_name",
             {"text-color": "shieldText", "icon-color": "shield"},
             ["interpolate", ["linear"], ["zoom"], 8, 9, 14, 11],
             # OpenMapTiles writes E-roads as ref "E 4", "E 4;E 20" (an
             # exit is "E 4.19", skipped).
             filter=["all", ["has", "ref"],
                     ["==", ["slice", ["get", "ref"], 0, 2], "E "],
                     ["==", ["index-of", ".", ["get", "ref"]], -1],
                     cls("motorway", "trunk", "primary")],
             minzoom=7, bold=True,
             extra={"symbol-placement": "line", "symbol-spacing": 400,
                    # "E 4" -> "E4"; "E 4;E 20" -> "E4" (the first).
                    "text-field": ["concat", "E", ["case",
                        [">=", ["index-of", ";", ["get", "ref"]], 0],
                        ["slice", ["get", "ref"], 2, ["index-of", ";", ["get", "ref"]]],
                        ["slice", ["get", "ref"], 2]]],
                    "icon-image": "movera-shield", "icon-text-fit": "both",
                    "icon-text-fit-padding": [2, 5, 2, 5],
                    "text-rotation-alignment": "viewport",
                    "icon-rotation-alignment": "viewport"}),
     "metadata": {"movera:paint": {"text-color": "shieldText", "icon-color": "shield"},
                  "movera:label": True, "movera:font": "bold", "movera:keepText": True}},
    label("poi_transit", "poi", {"text-color": "accent", "text-halo-color": "halo"}, 11,
          filter=cls("railway", "airport"), minzoom=15,
          extra={"text-anchor": "top"}),
    label("place_suburb", "place", {"text-color": "labelSoft", "text-halo-color": "halo"},
          ["interpolate", ["linear"], ["zoom"], 11, 10, 15, 13],
          filter=cls("suburb", "neighbourhood", "quarter"), minzoom=11, maxzoom=16),
    label("place_village", "place", {"text-color": "label", "text-halo-color": "halo"},
          ["interpolate", ["linear"], ["zoom"], 9, 10, 14, 13],
          filter=cls("village", "hamlet"), minzoom=9),
    label("place_town", "place", {"text-color": "label", "text-halo-color": "halo"},
          ["interpolate", ["linear"], ["zoom"], 7, 10, 14, 15],
          filter=cls("town"), minzoom=7),
    label("place_city", "place", {"text-color": "label", "text-halo-color": "halo"},
          ["interpolate", ["linear"], ["zoom"], 4, 11, 12, 18],
          filter=cls("city"), minzoom=4, maxzoom=15, bold=True),
    label("place_country", "place", {"text-color": "labelSoft", "text-halo-color": "halo"},
          ["interpolate", ["linear"], ["zoom"], 1, 10, 5, 15],
          filter=cls("country"), maxzoom=7, bold=True,
          extra={"text-transform": "uppercase", "text-letter-spacing": 0.08}),
]

style = {
    "version": 8,
    "name": "Movera (variant B, light)",
    "metadata": {
        "movera:note": "Design step 1 (MAP-STYLE). Variant B palette; index.html recolours to A / C from each layer's movera:paint keys. Tiles: OpenFreeMap (OpenMapTiles schema), no key.",
        "movera:palette": B,
    },
    "sources": {SRC: {"type": "vector", "url": "https://tiles.openfreemap.org/planet",
                      "attribution": "<a href=\"https://openfreemap.org\" target=\"_blank\">OpenFreeMap</a> <a href=\"https://www.openmaptiles.org/\" target=\"_blank\">&copy; OpenMapTiles</a> Data from <a href=\"https://www.openstreetmap.org/copyright\" target=\"_blank\">OpenStreetMap</a>"}},
    "glyphs": "https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf",
    "layers": layers,
}
json.dump(style, open(sys.argv[1], "w"), indent=1, ensure_ascii=False)
print(len(layers), "layers")
