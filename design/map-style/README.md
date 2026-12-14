# Movera map style (MAP-STYLE step 1, design only)

A live design page where the owner can choose and shape the map style.
Nothing here is used by the app, and no app code changes.

## View the page

Serve this folder over http (the style file is fetched, so `file://` does not work):

```sh
python3 -m http.server -d design/map-style 8000
# open http://localhost:8000/
```

- **Presets** (top bar):
  - A: light and clean (Uber-like greys).
  - B: Movera light, with brand blue `#007AFF` accents.
  - C: dark.
  - **D: friendly, the default.** It follows the owner's reference screenshots in our own colours; it is not a copy, and has no Waze icons or branding.
    - Near-white land; clear sky-blue water with bold blue water names; mint parks with green names.
    - Light grey roads with a darker outline; dark grey motorways and trunk roads.
    - Green E-road shields ("E4", "E20").
    - Big bold street labels in Nunito, a rounded open font.
    - Choosing D also sets Nunito, labels ×1.3 and roads ×1.2 as its starting point.
  - **E: navigation.** Built from the owner's top-down reference screenshots (Nykvarn, Södertälje, Mälardalen, Järna, Sala, Hallsberg, Copenhagen), as close as the map data allows. Our own colours and layers; no icons, mascots, hazard symbols or branding from any other app.
    - Flat camera at every zoom. Land `#F8F9F8`.
    - Woods, parks, golf and cemeteries the same bright mint `#BDF2C8`, no outline; at zoom 10 and below the land stays almost white, with woods and parks as faint `#EEF7EF` patches.
    - Water and rivers bright cyan `#9FE3FB`, no outline, rivers as filled bands; water names small dark blue `#1E4E8C`.
    - Town centres stay white: grey `#E3E5E8` only for buildings (malls and other blocks), industrial, school, hospital and sports areas; retail and commercial areas are not drawn.
    - Roads without an edge, flat fill, round caps: residential `#CDD0D4` (about 5 / 9 / 14 px at zoom 14 / 15 / 16), tertiary and secondary `#C4C7CC` wider, primary and trunk `#B3B7BC` wider still, service roads thin `#D5D8DB`. At zoom 10 and below every road is a thin grey line `#B9BEC4`.
    - Motorways `#8E929A`, each carriageway its own band (about 26 px at zoom 16), bold dark chevrons `#6F737A` (about 17 px) along them every 110 px; ramps `#A9ADB3`; far out a slightly darker double line. One-way streets have the same dark arrows.
    - Shields: E-roads green `#1E8F45` with a white edge, Swedish national roads blue `#1F73D8` (also where a road section has no route tag), Danish roads yellow `#F5D03B` with black text. County roads ("AB 525") as plain grey text; junctions as "(141) Trafikplats Vasa" where the data has the name.
    - Tracks tan bands `#E2D7B0`; rail a thin grey line `#B9BCC0` with cross ties; white lines in parking rows.
    - Small labels in Inter: street names about 12 px at zoom 16, dark grey `#4A4F55` SemiBold, along the road on it, thin white halo; towns blue-grey `#5C7A99` about 14 px; place names grey `#8A9097` about 10 px, without icons, and only the biggest ones (label density "biggest only": rank 2 or better).
    - The extra layers (direction arrows, rail ties, tracks, parking lines, county and junction numbers) and the exact shield and motorway expressions are Pro edits of this preset, so each can be changed or removed in Pro. "Tilt follows zoom" is off in E (switch in 3D → Camera).
    - Not in the map data: parking areas as areas (only the parking rows are), a road "grain" texture (roads are flat). Danish shields only show where the zoom is not capped (see below).
  - **★1 / ★2:** your own saved designs (see "Save as ★1"). Links made before E existed open their saved E / F as ★1 / ★2.
- **Labels**: EN / SV / FR.
  - A name in that language is shown where the map data has one; otherwise the local name.
- **Start views**: Stockholm, Paris, World.
- **(i)**: the map data credits (OpenStreetMap contributors, OpenFreeMap, OpenMapTiles).
- **Street-level detail only in Sweden and France.**
  - When the view centre is outside them, the zoom is capped at 6; inside, it goes up to 19.
  - Tile data stops at zoom 14; above that it is enlarged.
  - The outlines are rough, enough to tell where the centre is.
- **No API key, no Google.**
  - Map tiles: OpenFreeMap (`tiles.openfreemap.org`, OpenMapTiles schema).
  - Elevation: Mapzen Terrarium (AWS Open Data).
  - Fonts: served from `fonts/`.

## Design it yourself: the Edit panel

**Edit** opens the editor. On a phone it is a bottom sheet, on a computer a side panel. It starts from the chosen preset (A–E, or ★1 / ★2 once saved). Every group folds open and shut, and the **search box** finds any setting, e.g. "water", "motorway" or "size".

- **Global:** background, saturation, brightness, night mode, road width and label size for everything, font, map tilt (pitch) and rotation (bearing).
- **Land cover:** a colour each for forest, grass and meadow, farmland, sand and beach, wetland, glacier and ice, bare rock, parks, residential, industrial and commercial, cemetery, hospital, school and university, sport and play.
  - Parking: the map data has no parking areas, so parking is a place icon (Places → Transport).
- **Water:** water, rivers and streams, water names, water outline (on/off, colour, width), coastline glow (on/off, colour, width, softness).
- **Roads:**
  - colour, outline and width for motorway, trunk, primary, secondary, tertiary, residential and service roads;
  - outline width per class, separate from the road width;
  - colour and width for paths/footways and cycleways;
  - tunnels: colour, opacity, dashed on/off;
  - bridges: outline on/off and its colour;
  - one-way arrows: on/off and colour;
  - **Marks on one-way streets** and **Marks on motorways**, two separate sets (owner: replace the one-way arrows with something else). Each is one of: arrows as designed, arrows of a chosen shape (chevron, thin chevron, double chevron, triangle, solid arrow, line arrow, rounded arrow, dot), dashes, a dotted line, small dots, short ticks, a double line, a thin centre line, your own icon (PNG / SVG, pointing right, kept in the link), or nothing. Each has its own colour, size, line width and opacity (all per zoom with Z), spacing, dash length and gap, and "from zoom". Line marks skip tunnels. In tap to inspect, a one-way street opens its marks section first. Preset E's motorway chevrons are this setting. A property set exactly in Pro for these layers wins.
- **Labels:**
  - size, colour, weight, font, case (as written, UPPERCASE, lowercase) and max width for countries, cities, towns, villages, suburbs/neighbourhoods, streets, water, parks and places;
  - placement (along the line, or flat) for street and water names;
  - halo colour, letter spacing, uppercase for suburbs and areas, label density (fewest to most).
- **Places (POI):**
  - show/hide, icon colour and icon size for food and drink, shops, transport, health, education, tourism and culture;
  - the E-road shields' colour and text colour.
- **Buildings (flat):** colour, outline, opacity.
- **3D, light and relief:**
  - **3D buildings:** on/off (tilts to 45°), height scale, lowest building to raise (lower ones stay flat), base offset, show 3D from zoom X, colour, opacity, shaded walls on/off, colour from height (low and high colour, full colour at X m).
    - Roofs and walls share one colour in MapLibre; "shaded walls" (its vertical gradient) darkens the walls towards the ground.
  - **Landmarks:** buildings taller than X m in their own colour.
  - **Light** (it shades the 3D buildings): direction (azimuth), height (polar angle), intensity, colour, follows the screen or the map.
  - **Terrain and hillshade:**
    - 3D terrain on/off with exaggeration;
    - hillshade on/off with intensity, light direction, and shadow, highlight and accent colours;
    - elevation from the free Mapzen Terrarium tiles on AWS Open Data (`s3.amazonaws.com/elevation-tiles-prod`), no key.
  - **Sky, horizon and fog:** on/off, sky, horizon and fog colours, sky↔horizon and horizon↔fog blend, fog on the ground, atmosphere. They show when the map is tilted.
  - **3D everything** (its own section): industrial and commercial, school, hospital, sports areas and parks as real 3D blocks (MapLibre fill-extrusion), each with on / off, height, colour, shaded walls, opacity (height, colour and opacity per zoom with Z) and "from zoom". Water stays flat (MapLibre cannot build below the ground); the map data has no parking areas, only parking rows.
    - **Raised roads:** roads are lines, and MapLibre cannot make lines 3D, so they get a raised look: a blurred shadow cast away from the light (Light → direction), a thin lighter edge on both sides, a longer shadow under bridges, height look, shadow colour / opacity / blur / offset, edge colour / opacity, and on / off per road class.
    - Not built: roads as real 3D blocks made in the browser from the road lines (cutting every road into polygons on every tile is slow on a phone and would only be approximate).
  - **Camera:** tilt up to 85°, rotation, field of view, and a **fly-through demo** over Stockholm (tap again to stop).
- **All layers:** every layer of the style (60), grouped:
  - groups: Land & nature, Water, Buildings, Roads, Rail & transit, Borders, Labels, Shields & icons;
  - each layer has show/hide, colour, outline or halo, opacity, width or size, and "visible from zoom X to Y";
  - lines also have a pattern (solid, dashed, dotted, long dash, dash-dot) and blur; road outlines have their own width;
  - labels also have a font, weight, case, max width and placement; icons have a size;
  - blend modes: MapLibre draws every layer with normal blending, so there is no per-layer blend (use opacity).
  - a change here wins over the sections above.

### Per zoom

Any colour or number setting can change with the zoom. Exceptions:
- map tilt and rotation, label density and the on/off switches;
- the 3D building thresholds (lowest building to raise, base offset, show from zoom, colour from height).

Terrain exaggeration and field of view are not zoom expressions in MapLibre, so the page applies them for the current zoom as you zoom; the export keeps their value at the export zoom.

0. **Zoom, Copy this zoom, Paste to this zoom** (always at the top of the editor, phone and computer): the zoom shown now in big, "Copy this zoom" keeps the value of every per-zoom setting (Simple and Pro) at this zoom; zoom to another level and "Paste to this zoom" makes them keyframes there ("Pasted zoom 14 → 16 (12 settings)"). Undo works. The older "Copy zoom X to zoom Y" below the bar still works.
1. **The zoom bar.** At the top of the editor, it shows the map's zoom (0–19) and moves the map; the zoom is also shown large on the map.
2. **Z button.** Each colour or slider row has one. Tap it to make that setting **per zoom**: it gets a keyframe at the current zoom.
3. **Keyframes.** Zoom the map (or drag the zoom bar) and change the setting: that sets a keyframe at this zoom.
   - The setting's keyframes show as orange dots on the zoom bar; tap a dot to go to that zoom.
   - "Delete keyframe at zoom X" appears when the map is at one.
4. **smooth / steps** (next to Z): blend between keyframes, or jump at each keyframe.
5. **Copy zoom X to zoom Y:** every per-zoom setting gets a keyframe at zoom Y with its value at the current zoom.
6. **Z again:** turns per zoom off and keeps the value at the current zoom.

7. **Save at this zoom (per-zoom mode).** The big switch at the top of the editor. When it is ON, an orange banner says "Editing zoom 14.0 only" and **every** edit becomes a keyframe at the zoom you see now, in Simple and Pro alike, with no need to tap Z.
   - A setting that had one value keeps it one zoom below and above, so the edit shows at this zoom only. Zoom elsewhere and edit again to shape it further.
   - In Pro, a property that already changes with zoom in the style keeps its curve; only this zoom changes.
   - Settings that cannot change per zoom (switches, lists, text and JSON properties) change at every zoom, and the editor says so.
   - Undo works as usual. OFF: edits apply at every zoom, as before.

On the map, each per-zoom setting becomes a MapLibre zoom expression (`interpolate` for smooth, `step` for steps). Widths and sizes keep the shape of their own zoom curve. **Export style JSON** keeps these expressions, and the link carries the keyframes.

### Colour tools

Every colour (Simple and Pro) has a **⋯** button next to it. It opens, under that row:
- **Hex box:** type `#RRGGBB`, `#RGB`, `rgb(…)`, `rgba(…)` or a colour name. Transparency in `rgba` is left out; use the opacity setting.
- **Copy / Paste:** an in-page clipboard, so it works without the browser's clipboard permission. Copy also puts the hex on the system clipboard when the browser allows it; Paste falls back to the system clipboard when nothing was copied here.
- **Pick from map:** the next tap on the map takes the colour of that pixel (Esc cancels). On a phone the editor folds away for the tap and opens again.
- **Recent:** the last 10 colours used.
- **My palette:** "+ Save" keeps the current colour, × removes one. Saved in this browser (up to 24) and shown in every colour's tools.

Every change goes through the setting's own control, so undo, per zoom and the link work as usual.

### Fine steps

Every slider (Simple, Pro, the zoom bar, 3D, light and camera) has **−** and **+** on its sides and an **exact value box**.
- Each tap moves one fine step: the slider's own step (e.g. 0.05 for sizes and widths, 0.01 for opacities, 1° for angles); the zoom bar moves 0.5 zoom.
- Press and hold repeats.
- On a phone the buttons are 44 px; sliders are 36 px tall to touch, switches 26 px (their label toggles them too).

Buttons:
- **↶ / ↷ (Ctrl+Z / Ctrl+Shift+Z):** undo and redo. Undo of tilt and rotation moves the camera back; moving the map by hand is not an undo step.
- **Save as ★1 / Save as ★2:** keeps the current design in one of two slots. Its button (★1 / ★2) appears in the top bar, and it is carried in the link.
- **Compare:** a split view, your design on the left and the preset it started from (unedited) on the right. Drag the blue handle, or use the arrow keys on it.
- **Copy link:** the whole design is in the link's `#` part: preset, every edit, saved ★1 / ★2, language and map position. It is compressed, so a link stays short. Nothing is stored in the browser; open the link to get the same design back.
- **Export style JSON:** downloads the style exactly as shown. Night mode, saturation and brightness are applied to its colours; the settings are in `metadata["movera:settings"]`.
- **Reset to preset:** drops the edits.

## Pro tab: every property of every layer

**Edit → Pro (every property)** exposes everything MapLibre can do, generated automatically from the official style specification: `spec/maplibre-style-spec-24.8.1.json`, from `@maplibre/maplibre-gl-style-spec` 24.8.1 (the version MapLibre GL JS 5.24.0 uses; ISC licence in `spec/`).

- **Layers:** every layer, top of the map first. Drag one onto another (desktop) or use ↑ / ↓ (phone) to change the order.
- **A layer's properties:** all its paint and layout properties for its type (fill, line, symbol, circle, fill-extrusion, raster, hillshade, background, heatmap). Each one has:
  - the right control from the spec:
    - colour picker;
    - slider with the spec's min/max, plus an exact number box;
    - list for enums;
    - switch for booleans;
    - font list for `text-font`;
    - text or JSON for arrays, padding, text and images;
  - a one-line help from the spec;
  - **Z** per zoom for every property the spec lets change with the zoom;
  - **↺** reset to the style's value.

  A property that is an expression is marked "expression" (hover for the JSON); a new value replaces it.
- **Duplicate** a layer, or **add a layer** of any type from any data layer (e.g. a circle layer from `poi` for more place types). Added layers can be deleted.
- **Filter editor** (which features a layer shows):
  - pick a field (e.g. `class`), tap "Show values on the map", tick values, then "Show only the ticked values" (optionally together with the current filter);
  - or edit the filter as JSON.
- **JSON of this layer:** see the layer as MapLibre has it, edit it and apply (paint, layout, filter).
- Pro changes go on top of the Simple tab's, in the same link, undo/redo and export. Pro values are exact: night mode, saturation and brightness do not change them.
- The search box finds layers (by name, id, type or data layer) and the selected layer's properties (by name or help text).

## Audit: every control checked

`AUDIT.md` (with the Pro tables in `AUDIT_PRO_1.md` and `AUDIT_PRO_2.md`) is an automated check of every control:
- every Simple control (783), with its Z, per-zoom mode and − / +;
- every property of every layer in Pro (1986), including the layers the editor adds for marks and 3D;
- link, ★1 / ★2, Compare, export, fly-through, zoom bar, per-zoom banner;
- the phone: every control reachable and tappable (11 216 checks).

For each control it records whether the style changed as expected, whether the map looks different (pixels, at a view where that layer has features), undo / redo, and errors. Result: 0 failing. 18 bugs were found and fixed along the way (listed in the report). Properties that cannot act on a layer as it is are labelled in Pro ("No effect here: needs …"), and Simple settings that only act with another one on are named. The scripts are in `audit/`.

## Tap to inspect: edit what you see

With the editor open, press **Tap to inspect** (top bar), then tap anything on the map: a street, its name, a park, water, a building, a place, a shield.

- **All in one:** the editor opens in **Pro** with one panel for everything that draws what you tapped, found from its data layer and class (and the road names and numbers that go with a road). Tap a motorway: its line, outline, bridge (and tunnel) outline, lane lines, name labels and shields, each as a section with its main settings first (colour, width, opacity, dash, …) and **Show all properties** for the rest. Every control has Z, − / + and the colour tools.
  - **Only this layer** (in each section) shows just that layer, as before.
  - **Also under your finger:** other things at the same spot (e.g. the park under a road) as links.
- The tapped thing glows orange on the map for a moment.
- A card at the top shows what you tapped: name, class, subclass, geometry and data layer (`source-layer`).
- **Edit only class "…"** (and **only subclass "…"**) copies the layer with an extra filter for that class, above the original. Change the copy, and only things like the one you tapped change (e.g. only `secondary` street names).
- **Show in Simple** jumps to the matching rows of the Simple tab (for a copy, those of the layer it came from).
- Dragging still moves the map. Press **Tap to inspect** again to turn it off.
- Phone: turning it on folds the editor away so the map is free to tap; a tap opens it again. The button stays in the top bar while inspect is on.
- The highlight is not part of the style: export and links leave it out.

## Full control: Maputnik

[Maputnik](https://maputnik.github.io/editor) is a free, open-source visual editor for this kind of style. In it, every layer, filter, zoom level and colour can be changed.

1. Open https://maputnik.github.io/editor.
2. Choose **Open** and then **Upload** (top bar). Pick either `movera-style.json` from this folder, or a style you exported from the Edit panel (it carries your colours).
   - Tiles and fonts load from OpenFreeMap, so no key is needed.
   - An export that uses Inter or Open Sans points its fonts at the page you exported from. In Maputnik, set **Style Settings → Glyphs URL** to `https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf` and pick a Noto Sans font, or serve `fonts/` somewhere public.
3. Edit layers on the left, and see each change on the map.
4. **Export** (top bar) and **Download** saves the edited style as JSON. Send that file and it can be dropped back here as `movera-style.json`.
   - Keep each layer's `metadata` (`movera:paint`, `movera:label`, `movera:font`) if the presets and the Edit panel should keep working on it.

## Files

- `index.html` (page and look), `editor.js` (map, Simple tab), `presets.js` (preset E's colours, settings and extra layers), `pro.js` (Pro tab and tap to inspect), `controls.js` (the −/+ steppers and exact value boxes), `arrows.js` (the arrow shapes and "upload my own icon"), `marks.js` (marks on one-way streets and motorways), `three.js` (3D everything) and `colours.js` (the colour tools): the live page, using MapLibre GL JS 5.24.0 (sky, terrain), pinned from unpkg.
  - URL parameters: `?variant=A|B|C|D&lang=en|sv|fr&view=stockholm|paris|world&shot=1` (`shot=1` hides the buttons and the editor).
- `movera-style.json`: our own style for the whole globe (64 layers, plus two elevation sources), in preset B's colours.
  - The E-road shield image is drawn by the page in each preset's colour (in Maputnik the road number shows without its box).
  - Each layer carries `movera:*` metadata (group, title, palette keys, colour / outline / opacity / size properties), which the editor reads.
  - Built by `make_style.py`: `python3 design/map-style/make_style.py design/map-style/movera-style.json`.
- `spec/`: the MapLibre style specification used by the Pro tab (24.8.1), with its licence.
- `fonts/`: map glyphs for Noto Sans (Regular, Bold, Italic), Inter (Regular, SemiBold), Open Sans (Regular, Bold) and Nunito (Bold, ExtraBold), with their licences.
  - All are served from here, so each label class can use its own font.
  - Latin and Latin-Extended only; names fall back to their Latin form.
- `shots/`:
  - E (Swedish, flat, 402x874 at 2x): `E_nykvarn_z12.png`, `E_nykvarn_centre_z16.png`, `E_e20_almnas_z16.png` (direction arrows, E20 shield), `E_sodertalje_z13.png`, `E_sodertalje_centre_z17.png`, `E_malardalen_z7.png` (E-road and national shields). `ONLY=E_ node design/map-style/make_shots.cjs` makes just these.
  - `{A,B,C,D}_{stockholm_z14,paris_z14,world_z2}.png` at 402x874, deviceScaleFactor 2. Stockholm is in Swedish, Paris in French, the world in English.
  - D also has:
    - `D_sodertalje_z12.png` (Swedish);
    - `D_stockholm_z16_3d.png` (3D buildings, tilted 45°);
    - `D_stockholm_z15_3d_landmarks.png` (landmarks over 40 m, colour from height, 65°);
    - `D_chamonix_terrain.png` (3D terrain, hillshade and sky over Mont Blanc).
  - The Edit panel:
    - `editor_compare_1280x860.png`: a saved design compared with D (made when the slots were called E / F).
    - `editor_phone_402x874.png`: the editor searching "light".
    - `editor_pro_1280x900.png` and `editor_pro_phone_402x874.png`: the Pro tab. The motorway is recoloured, a circle layer from `poi` is added and filtered to ferry terminals, and the phone shot searches "halo" on Cities.
    - `editor_inspect_choose_1280x860.png`, `editor_inspect_open_1280x860.png` and the `_phone_402x874` pair: tap to inspect on the name "Klaratunneln". First the "What did you tap?" list, then Pro on "Street names (main roads)" with the tapped-feature card and the street glowing orange.
    - `editor_inspect_all_1280x860.png` and `editor_inspect_all_phone_402x874.png`: tap to inspect on the E20 in preset E (its first version, with lane lines); one panel with the motorway, its bridge outline, outline, shields, names and lane lines.
    - `D_3d_everything_before_z16.png` / `D_3d_everything_after_z16.png`: Norrmalm tilted 60°, before and after turning on every 3D area and raised roads.
    - `E_arrow_shapes.png`: the eight arrow shapes on the E20 at zoom 17.3 (chevron, thin chevron, double chevron, triangle; solid arrow, line arrow, rounded arrow, dot).
    - `marks_oneway_kinds.png` (D, Stockholm, zoom 17.6) and `marks_motorway_kinds.png` (E, E20): every kind of mark, in the order of the list (as designed, arrows, dashes, dotted, dots, ticks, double, centre, own icon, nothing).
    - `editor_zoom_mode_1280x860.png`: "Save at this zoom" ON at zoom 14; "+" on the motorway width made three keyframes (13, 14, 15). Every slider has − / + and an exact box.
    - `editor_colours_1280x860.png` and `editor_colours_phone_402x874.png`: the colour tools of "Rivers and streams" (hex box, copy / paste, pick from map, recent colours, my palette).
    - `editor_per_zoom_1280x860.png`: per zoom. Water has a test keyframe (red, then blue from zoom 16), and the zoom bar shows the motorway width's keyframes.
  - Made with `node design/map-style/make_shots.cjs`. Where unpkg is not reachable, set `MAPLIBRE_DIR` to an unpacked `maplibre-gl@5.24.0` package.

## Limits

- **Terrain close up:** very close to steep terrain (e.g. zoom 12+ in a valley with a high tilt), the camera can sit inside a mountain and the view breaks up. Zoom out a little, or tilt less.
- **Text:** fonts are Latin only.
- **Not checked on a phone GPU:** the screenshots come from a software renderer.
