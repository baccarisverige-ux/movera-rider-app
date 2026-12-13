#!/usr/bin/env python3
"""Writes design/map-style/movera-style.json (preset B colours).

usage: python3 design/map-style/make_style.py design/map-style/movera-style.json

Every layer carries metadata the page's editor reads:
  movera:group    Land & nature | Water | Buildings | Roads | Rail & transit |
                  Borders | Labels | Shields & icons
  movera:title    the name shown in the editor
  movera:paint    {paint property: palette key}
  movera:main     the property the layer's "colour" control edits
  movera:outline  the property its "outline / halo" control edits (optional)
  movera:opacity  its opacity property
  movera:size     its width or text-size property (scaled by the editor)
  movera:road     road class (Roads section), movera:kind label type,
  movera:poi      POI category, movera:font regular|bold|italic,
  movera:label    a text layer, movera:keepText its text is not a name.
"""
import json
import sys

SRC = "openmaptiles"

# Preset B: Movera light, brand blue #007AFF accents. The page derives the
# other presets' missing keys from their core colours.
B = {
    "bg": "#F4F5F7", "landuse": "#EEF0F2",
    "forest": "#D5E8D7", "grass": "#E2EFE3", "farmland": "#EEF1E6", "sand": "#F1E9CF",
    "wetland": "#DCEBE6", "glacier": "#FFFFFF", "rock": "#E8E9EB", "park": "#DCEEDD",
    "residential": "#EEF0F2", "industrial": "#ECE9F0", "cemetery": "#DDE9DE",
    "hospital": "#F6E4E6", "school": "#F3EEDD", "sport": "#DDEFE0",
    "water": "#CFE3FA", "waterway": "#B9D6F7",
    "building": "#E6E8EC", "buildingLine": "#D9DCE2",
    "motorway": "#9CC7FF", "motorwayCasing": "#6FA8F0",
    "trunk": "#B5D4FF", "trunkCasing": "#86B6F2",
    "primary": "#FFFFFF", "primaryCasing": "#CDD2DA",
    "secondary": "#FFFFFF", "secondaryCasing": "#D3D7DE",
    "tertiary": "#FFFFFF", "tertiaryCasing": "#D8DCE2",
    "minor": "#FFFFFF", "minorCasing": "#E1E4E9",
    "service": "#FFFFFF", "serviceCasing": "#E4E7EB",
    "path": "#C9CED6", "cycleway": "#6FA8F0",
    "tunnel": "#D9DDE3", "bridgeOutline": "#AEB5C0", "oneway": "#8A919C",
    "rail": "#C2C7CF", "transit": "#A9B9D6", "ferry": "#7FA9DE",
    "boundary": "#A9AFB9", "boundaryRegion": "#C6CAD1",
    "labelCountry": "#6B717C", "labelCity": "#2B2F36", "labelTown": "#2B2F36",
    "labelVillage": "#3C414A", "labelSuburb": "#6B717C", "labelStreet": "#4A505A",
    "labelWater": "#3C7BC4", "labelPark": "#3E8E57", "labelPoi": "#4A505A",
    "halo": "#FFFFFF",
    "poiFood": "#E8772E", "poiShop": "#8E5BD0", "poiTransport": "#007AFF",
    "poiHealth": "#E0444E", "poiEducation": "#B7862B", "poiTourism": "#2E9E6B",
    "shield": "#007AFF", "shieldText": "#FFFFFF",
    "waterOutline": "#9DC3F0", "waterGlow": "#BFDDFB",
    "landmark": "#7FA9DE", "b3dLow": "#E6E8EC", "b3dHigh": "#9CB8E0",
    "hsShadow": "#5A6472", "hsHighlight": "#FFFFFF", "hsAccent": "#7A8494",
    "light": "#FFFFFF", "sky": "#BFD9F5", "horizon": "#EAF2FB", "fog": "#F4F5F7",
}


def cls(*names):
    return ["match", ["get", "class"], list(names), True, False]


def sub(*names):
    return ["match", ["get", "subclass"], list(names), True, False]


LINES = ["match", ["geometry-type"], ["LineString", "MultiLineString"], True, False]
POINTS = ["match", ["geometry-type"], ["Point", "MultiPoint"], True, False]


def zw(*stops):
    return ["interpolate", ["exponential", 1.4], ["zoom"], *stops]


def zl(*stops):
    return ["interpolate", ["linear"], ["zoom"], *stops]


def layer(id, type, src_layer, group, title, paint_keys, paint=None, layout=None,
          filter=None, minzoom=None, maxzoom=None, main=None, outline=None,
          opacity=None, size=None, **meta):
    l = {"id": id, "type": type}
    if src_layer:
        l["source"] = SRC
        l["source-layer"] = src_layer
    if minzoom is not None:
        l["minzoom"] = minzoom
    if maxzoom is not None:
        l["maxzoom"] = maxzoom
    if filter is not None:
        l["filter"] = filter
    if layout:
        l["layout"] = layout
    l["paint"] = dict(paint or {})
    for prop, key in paint_keys.items():
        l["paint"][prop] = B[key]
    m = {"movera:group": group, "movera:title": title, "movera:paint": paint_keys}
    for k, v in (("main", main), ("outline", outline), ("opacity", opacity), ("size", size)):
        if v:
            m[f"movera:{k}"] = v
    for k, v in meta.items():
        m[f"movera:{k}"] = v
    l["metadata"] = m
    return l


def fill(id, src_layer, group, title, key, filter=None, minzoom=None, opacity=1, outline_key=None):
    keys = {"fill-color": key}
    if outline_key:
        keys["fill-outline-color"] = outline_key
    return layer(id, "fill", src_layer, group, title, keys, {"fill-opacity": opacity},
                 filter=filter, minzoom=minzoom, main="fill-color",
                 outline="fill-outline-color" if outline_key else None,
                 opacity="fill-opacity")


NATURE, WATER, BUILDINGS, ROADS, RAIL, BORDERS, LABELS, ICONS, RELIEF = (
    "Land & nature", "Water", "Buildings", "Roads", "Rail & transit", "Borders",
    "Labels", "Shields & icons", "Relief")
TERRAIN_TILES = ["https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"]
TERRAIN_CREDIT = ("Terrain: <a href=\"https://registry.opendata.aws/terrain-tiles/\" "
                  "target=\"_blank\">Mapzen Terrarium</a> (AWS Open Data)")

layers = [
    layer("background", "background", None, NATURE, "Background (land)",
          {"background-color": "bg"}, {"background-opacity": 1},
          main="background-color", opacity="background-opacity"),
    fill("landcover_farmland", "landcover", NATURE, "Farmland", "farmland", cls("farmland")),
    fill("landcover_grass", "landcover", NATURE, "Grass and meadow", "grass", cls("grass")),
    fill("landcover_forest", "landcover", NATURE, "Forest", "forest", cls("wood")),
    fill("landcover_wetland", "landcover", NATURE, "Wetland", "wetland", cls("wetland")),
    fill("landcover_sand", "landcover", NATURE, "Sand and beach", "sand", cls("sand")),
    fill("landcover_rock", "landcover", NATURE, "Bare rock", "rock", cls("rock")),
    fill("landcover_glacier", "landcover", NATURE, "Glacier and ice", "glacier", cls("ice")),
    fill("park", "park", NATURE, "Parks and nature reserves", "park"),
    fill("landuse_residential", "landuse", NATURE, "Residential", "residential",
         cls("residential"), minzoom=8, opacity=0.8),
    fill("landuse_industrial", "landuse", NATURE, "Industrial and commercial", "industrial",
         cls("industrial", "commercial", "retail", "construction", "railway", "military"), minzoom=10),
    fill("landuse_cemetery", "landuse", NATURE, "Cemetery", "cemetery", cls("cemetery"), minzoom=10),
    fill("landuse_hospital", "landuse", NATURE, "Hospital", "hospital", cls("hospital"), minzoom=10),
    fill("landuse_school", "landuse", NATURE, "School and university", "school",
         cls("school", "college", "university", "kindergarten", "education", "library"), minzoom=10),
    fill("landuse_sport", "landuse", NATURE, "Sport and play", "sport",
         cls("pitch", "stadium", "playground", "track", "theme_park", "zoo"), minzoom=11),
    # Relief shading under the water (off by default; the editor turns it on).
    layer("hillshade", "hillshade", None, RELIEF, "Hillshade (relief)",
          {"hillshade-shadow-color": "hsShadow", "hillshade-highlight-color": "hsHighlight",
           "hillshade-accent-color": "hsAccent"},
          {"hillshade-exaggeration": 0.35, "hillshade-illumination-direction": 335},
          {"visibility": "none"}, main="hillshade-shadow-color",
          outline="hillshade-highlight-color"),
    # Coastline glow: a soft wide line on the water's edge, under the water.
    layer("water_glow", "line", "water", WATER, "Coastline glow", {"line-color": "waterGlow"},
          {"line-width": zl(4, 3, 14, 14), "line-blur": zl(4, 3, 14, 12), "line-opacity": 0.7},
          {"visibility": "none"}, ["!=", ["get", "brunnel"], "tunnel"],
          main="line-color", opacity="line-opacity", size="line-width"),
    fill("water", "water", WATER, "Water (lakes, sea)", "water",
         ["!=", ["get", "brunnel"], "tunnel"]),
    layer("water_outline", "line", "water", WATER, "Water outline", {"line-color": "waterOutline"},
          {"line-width": zl(8, 0.5, 16, 1.5), "line-opacity": 1},
          {"visibility": "none"}, ["!=", ["get", "brunnel"], "tunnel"],
          main="line-color", opacity="line-opacity", size="line-width"),
    layer("waterway", "line", "waterway", WATER, "Rivers and streams", {"line-color": "waterway"},
          {"line-width": zw(8, 0.5, 14, 2, 18, 6), "line-opacity": 1},
          {"line-cap": "round"}, ["!=", ["get", "brunnel"], "tunnel"], minzoom=8,
          main="line-color", opacity="line-opacity", size="line-width"),
    fill("building", "building", BUILDINGS, "Buildings (flat)", "building",
         minzoom=14, outline_key="buildingLine"),
]

# Roads: tunnels under everything, then every casing, the bridge outline,
# then every fill, so crossings join cleanly.
ROAD_CLASSES = [
    # (id, title, classes, fill key, casing key, fill width, casing width, minzoom)
    ("service", "Service roads", ["service", "track"], "service", "serviceCasing",
     zw(14, 0.5, 16, 2.5, 18, 8), zw(14, 1, 16, 3.5, 18, 10), 14),
    ("minor", "Residential streets", ["minor"], "minor", "minorCasing",
     zw(12, 0.5, 15, 3, 18, 14), zw(12, 0.8, 15, 4.5, 18, 17), 12),
    ("tertiary", "Tertiary roads", ["tertiary"], "tertiary", "tertiaryCasing",
     zw(10, 0.5, 13, 2, 15, 5, 18, 18), zw(10, 0.8, 13, 3, 15, 7, 18, 21), 10),
    ("secondary", "Secondary roads", ["secondary"], "secondary", "secondaryCasing",
     zw(8, 0.5, 12, 2, 15, 6, 18, 22), zw(8, 0.8, 12, 3, 15, 8, 18, 26), 8),
    ("primary", "Primary roads", ["primary"], "primary", "primaryCasing",
     zw(5, 0.4, 10, 2, 15, 8, 18, 26), zw(5, 0.7, 10, 3, 15, 10, 18, 30), 5),
    ("trunk", "Trunk roads", ["trunk"], "trunk", "trunkCasing",
     zw(5, 0.5, 10, 2.5, 15, 9, 18, 28), zw(5, 0.8, 10, 3.5, 15, 11, 18, 32), 5),
    ("motorway", "Motorways", ["motorway"], "motorway", "motorwayCasing",
     zw(4, 0.5, 10, 2.5, 15, 9, 18, 28), zw(4, 0.8, 10, 3.5, 15, 11, 18, 32), 4),
]
NOT_TUNNEL = ["!=", ["get", "brunnel"], "tunnel"]
ROUND = {"line-cap": "round", "line-join": "round"}
all_road_classes = [c for r in ROAD_CLASSES for c in r[2]]

layers.append(layer(
    "road_tunnel", "line", "transportation", ROADS, "Tunnels", {"line-color": "tunnel"},
    {"line-width": zw(12, 1, 15, 4, 18, 14), "line-opacity": 0.6, "line-dasharray": [2, 1.5]},
    {"line-join": "round"},
    ["all", LINES, ["==", ["get", "brunnel"], "tunnel"], cls(*all_road_classes)],
    minzoom=12, main="line-color", opacity="line-opacity", size="line-width", road="tunnel"))
for rid, title, classes, key, casing, w, cw, mz in ROAD_CLASSES:
    layers.append(layer(
        f"road_{rid}_casing", "line", "transportation", ROADS, f"{title}: outline",
        {"line-color": casing}, {"line-width": cw, "line-opacity": 1}, ROUND,
        ["all", LINES, NOT_TUNNEL, cls(*classes)], mz,
        main="line-color", opacity="line-opacity", size="line-width", road=rid, part="casing"))
layers.append(layer(
    "road_bridge_outline", "line", "transportation", ROADS, "Bridges: outline",
    {"line-color": "bridgeOutline"}, {"line-width": zw(12, 1.2, 15, 6, 18, 24), "line-opacity": 1},
    ROUND, ["all", LINES, ["==", ["get", "brunnel"], "bridge"], cls(*all_road_classes)], 12,
    main="line-color", opacity="line-opacity", size="line-width", road="bridge"))
layers.append(layer(
    "road_path", "line", "transportation", ROADS, "Paths and footways", {"line-color": "path"},
    {"line-width": zw(15, 0.75, 18, 2.5), "line-opacity": 1, "line-dasharray": [2, 1.2]},
    {"line-join": "round"},
    ["all", LINES, NOT_TUNNEL, cls("path"), ["!", sub("cycleway")]], 15,
    main="line-color", opacity="line-opacity", size="line-width", road="path"))
layers.append(layer(
    "road_cycleway", "line", "transportation", ROADS, "Cycleways", {"line-color": "cycleway"},
    {"line-width": zw(14, 0.75, 18, 2.5), "line-opacity": 0.9, "line-dasharray": [3, 1.5]},
    {"line-join": "round"}, ["all", LINES, NOT_TUNNEL, cls("path"), sub("cycleway")], 14,
    main="line-color", opacity="line-opacity", size="line-width", road="cycleway"))
for rid, title, classes, key, casing, w, cw, mz in ROAD_CLASSES:
    layers.append(layer(
        f"road_{rid}", "line", "transportation", ROADS, title,
        {"line-color": key}, {"line-width": w, "line-opacity": 1}, ROUND,
        ["all", LINES, NOT_TUNNEL, cls(*classes)], mz,
        main="line-color", opacity="line-opacity", size="line-width", road=rid, part="fill"))
layers.append(layer(
    "road_oneway", "symbol", "transportation", ICONS, "One-way arrows", {"icon-color": "oneway"},
    {"icon-opacity": 0.9},
    {"symbol-placement": "line", "symbol-spacing": 120, "icon-image": "movera-oneway",
     "icon-size": 0.6, "icon-rotate": ["match", ["get", "oneway"], -1, 180, 0],
     "icon-rotation-alignment": "map", "icon-allow-overlap": True},
    ["all", LINES, ["match", ["get", "oneway"], [1, -1], True, False],
     cls("minor", "service", "tertiary", "secondary", "primary")], 16,
    main="icon-color", opacity="icon-opacity", size="icon-size"))

layers += [
    layer("rail", "line", "transportation", RAIL, "Railways", {"line-color": "rail"},
          {"line-width": zw(10, 0.5, 16, 1.6), "line-opacity": 1},
          filter=["all", LINES, NOT_TUNNEL, cls("rail")], minzoom=10,
          main="line-color", opacity="line-opacity", size="line-width"),
    layer("transit", "line", "transportation", RAIL, "Metro and tram (above ground)",
          {"line-color": "transit"},
          {"line-width": zw(12, 0.5, 16, 1.6), "line-opacity": 0.9},
          filter=["all", LINES, NOT_TUNNEL, cls("transit")], minzoom=12,
          main="line-color", opacity="line-opacity", size="line-width"),
    layer("ferry", "line", "transportation", RAIL, "Ferry routes", {"line-color": "ferry"},
          {"line-width": zl(8, 0.6, 14, 1.5), "line-opacity": 0.8, "line-dasharray": [3, 2]},
          filter=["all", LINES, cls("ferry")], minzoom=8,
          main="line-color", opacity="line-opacity", size="line-width"),
    layer("building_3d", "fill-extrusion", "building", BUILDINGS, "Buildings (3D)",
          {"fill-extrusion-color": "building"},
          {"fill-extrusion-height": ["coalesce", ["get", "render_height"], 0],
           "fill-extrusion-base": ["coalesce", ["get", "render_min_height"], 0],
           "fill-extrusion-opacity": 0.85},
          {"visibility": "none"}, minzoom=14,
          main="fill-extrusion-color", opacity="fill-extrusion-opacity"),
    layer("building_landmark", "fill-extrusion", "building", BUILDINGS, "Landmarks (tall buildings, 3D)",
          {"fill-extrusion-color": "landmark"},
          {"fill-extrusion-height": ["coalesce", ["get", "render_height"], 0],
           "fill-extrusion-base": ["coalesce", ["get", "render_min_height"], 0],
           "fill-extrusion-opacity": 0.9},
          {"visibility": "none"}, [">=", ["coalesce", ["get", "render_height"], 0], 60],
          minzoom=13, main="fill-extrusion-color", opacity="fill-extrusion-opacity"),
    layer("boundary_region", "line", "boundary", BORDERS, "Regions and counties",
          {"line-color": "boundaryRegion"},
          {"line-width": zl(4, 0.4, 10, 1), "line-opacity": 0.8, "line-dasharray": [2, 2]},
          filter=["all", ["==", ["get", "admin_level"], 4], ["!=", ["get", "maritime"], 1]],
          minzoom=4, main="line-color", opacity="line-opacity", size="line-width"),
    layer("boundary_country", "line", "boundary", BORDERS, "Country borders",
          {"line-color": "boundary"},
          {"line-width": zl(0, 0.6, 6, 1.2, 12, 2), "line-opacity": 1, "line-dasharray": [3, 2]},
          filter=["all", ["==", ["get", "admin_level"], 2], ["!=", ["get", "maritime"], 1]],
          main="line-color", opacity="line-opacity", size="line-width"),
]


def name(lang="en"):
    return ["coalesce", ["get", f"name:{lang}"], ["get", "name:latin"], ["get", "name"]]


def label(id, src, title, kind, key, size, filter=None, minzoom=None, maxzoom=None,
          font="regular", line=False, extra=None, group=LABELS, icon_key=None, **meta):
    fonts = {"regular": "Noto Sans Regular", "bold": "Noto Sans Bold", "italic": "Noto Sans Italic"}
    layout = {"text-field": name(), "text-font": [fonts[font]], "text-size": size,
              "text-max-width": 8, "text-padding": 2, "text-letter-spacing": 0}
    if line:
        layout.update({"symbol-placement": "line", "text-rotation-alignment": "map"})
    if extra:
        layout.update(extra)
    keys = {"text-color": key, "text-halo-color": "halo"}
    paint = {"text-halo-width": 1.4, "text-opacity": 1}
    if icon_key:
        # Icons are SDF images drawn by the page, so each preset tints them.
        keys["icon-color"] = icon_key
        keys["icon-halo-color"] = "halo"
        paint["icon-halo-width"] = 1.2
    return layer(id, "symbol", src, group, title, keys, paint,
                 layout, filter, minzoom, maxzoom, main="text-color",
                 outline="text-halo-color", opacity="text-opacity", size="text-size",
                 label=True, font=font, kind=kind, **meta)


POI = {
    "food": ("Food and drink", "poiFood", ["restaurant", "cafe", "fast_food", "bar", "pub",
                                           "ice_cream", "bakery", "beer", "biergarten"], 16),
    "shops": ("Shops", "poiShop", ["shop", "grocery", "clothing_store", "alcohol_shop",
                                   "butcher", "bicycle", "car", "hairdresser", "laundry"], 16),
    "transport": ("Transport", "poiTransport", ["railway", "bus", "ferry_terminal", "harbor",
                                                "airport", "aerialway", "parking", "fuel",
                                                "bicycle_rental", "charging_station"], 15),
    "health": ("Health", "poiHealth", ["hospital", "pharmacy", "doctors", "dentist",
                                       "veterinary"], 15),
    "education": ("Education", "poiEducation", ["school", "college", "university", "library",
                                                "kindergarten"], 16),
    "tourism": ("Tourism and culture", "poiTourism", ["attraction", "museum", "castle",
                                                      "monument", "art_gallery", "theatre",
                                                      "cinema", "zoo", "theme_park",
                                                      "information", "viewpoint"], 15),
}

layers += [
    label("waterway_label", "waterway", "River names", "water", "labelWater", 12,
          filter=LINES, minzoom=12, font="italic", line=True),
    label("water_label", "water_name", "Lake and sea names", "water", "labelWater",
          zl(4, 10, 14, 13), minzoom=4, font="italic"),
    label("park_label", "park", "Park names", "park", "labelPark", zl(12, 10, 16, 13),
          filter=["has", "name"], minzoom=12),
    label("road_label_minor", "transportation_name", "Street names (small streets)", "street",
          "labelStreet", 11, filter=cls("minor", "service"), minzoom=15, line=True),
    label("road_label_major", "transportation_name", "Street names (main roads)", "street",
          "labelStreet", zl(12, 10, 16, 13),
          filter=cls("primary", "secondary", "tertiary", "trunk", "motorway"), minzoom=12,
          line=True),
]
for cat, (title, key, classes, mz) in POI.items():
    layers.append(label(
        f"poi_{cat}", "poi", f"Places: {title.lower()}", "poi", "labelPoi", 11,
        filter=["all", POINTS, cls(*classes)], minzoom=mz, group=ICONS, icon_key=key,
        extra={"icon-image": "movera-poi", "icon-size": 0.55, "text-anchor": "left",
               "text-offset": [0.7, 0], "text-optional": True, "text-max-width": 7},
        poi=cat))
layers += [
    label("road_shield", "transportation_name", "E-road shields", "shield", "shieldText",
          zl(8, 9, 14, 11), group=ICONS, font="bold", minzoom=7, keepText=True,
          icon_key="shield",
          # OpenMapTiles writes E-roads as ref "E 4", "E 4;E 20" (an exit is
          # "E 4.19", skipped).
          filter=["all", ["has", "ref"], ["==", ["slice", ["get", "ref"], 0, 2], "E "],
                  ["==", ["index-of", ".", ["get", "ref"]], -1],
                  cls("motorway", "trunk", "primary")],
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
    label("place_suburb", "place", "Suburbs and neighbourhoods", "suburb", "labelSuburb",
          zl(11, 10, 15, 13), filter=cls("suburb", "neighbourhood", "quarter"),
          minzoom=11, maxzoom=16, area=True),
    label("place_village", "place", "Villages", "village", "labelVillage", zl(9, 10, 14, 13),
          filter=cls("village", "hamlet", "isolated_dwelling"), minzoom=9),
    label("place_town", "place", "Towns", "town", "labelTown", zl(7, 10, 14, 15),
          filter=cls("town"), minzoom=7),
    label("place_city", "place", "Cities", "city", "labelCity", zl(4, 11, 12, 18),
          filter=cls("city"), minzoom=4, maxzoom=15, font="bold"),
    label("place_country", "place", "Countries", "country", "labelCountry", zl(1, 10, 5, 15),
          filter=cls("country"), maxzoom=7, font="bold", area=True,
          extra={"text-transform": "uppercase", "text-letter-spacing": 0.08}),
]

style = {
    "version": 8,
    "name": "Movera (preset B, light)",
    "metadata": {
        "movera:note": "Design step 1 (MAP-STYLE). Preset B colours; index.html recolours and edits each layer from its movera:* metadata. Tiles: OpenFreeMap (OpenMapTiles schema), no key.",
        "movera:palette": B,
    },
    "sources": {SRC: {"type": "vector", "url": "https://tiles.openfreemap.org/planet",
                      "attribution": "<a href=\"https://openfreemap.org\" target=\"_blank\">OpenFreeMap</a> <a href=\"https://www.openmaptiles.org/\" target=\"_blank\">&copy; OpenMapTiles</a> Data from <a href=\"https://www.openstreetmap.org/copyright\" target=\"_blank\">OpenStreetMap</a>"},
                "terrain-dem": {"type": "raster-dem", "tiles": TERRAIN_TILES, "encoding": "terrarium",
                                "tileSize": 256, "maxzoom": 15, "attribution": TERRAIN_CREDIT},
                "hillshade-dem": {"type": "raster-dem", "tiles": TERRAIN_TILES, "encoding": "terrarium",
                                  "tileSize": 256, "maxzoom": 15, "attribution": TERRAIN_CREDIT}},
    # Every font (Noto Sans, Inter, Open Sans, Nunito) is served from fonts/
    # next to the page; the page makes this URL absolute.
    "glyphs": "fonts/{fontstack}/{range}.pbf",
    "layers": layers,
}
for l in layers:
    if l["id"] == "hillshade":
        l["source"] = "hillshade-dem"
    if l["id"] == "road_shield":
        # White text on the box: a halo would blur it.
        l["paint"]["text-halo-width"] = 0
ids = [l["id"] for l in layers]
assert len(ids) == len(set(ids)), "duplicate layer ids"
json.dump(style, open(sys.argv[1], "w"), indent=1, ensure_ascii=False)
print(len(layers), "layers")
