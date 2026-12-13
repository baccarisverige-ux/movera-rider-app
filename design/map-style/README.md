# Movera map style (MAP-STYLE step 1, design only)

A live design page where the owner can choose and shape the map style.
Nothing here is used by the app, and no app code changes.

## View the page

Serve this folder over http (the style file is fetched, so `file://` does not work):

```sh
python3 -m http.server -d design/map-style 8000
# open http://localhost:8000/
```

- **Presets** (top bar): A light and clean (Uber-like greys); B Movera light, with brand blue `#007AFF` accents; C dark.
- **Labels**: EN / SV / FR.
  - A name in that language is shown where the map data has one; otherwise the local name.
- **Start views**: Stockholm, Paris, World.
- **(i)**: the map data credits (OpenStreetMap contributors, OpenFreeMap, OpenMapTiles).
- **Street-level detail only in Sweden and France.**
  - When the view centre is outside them, the zoom is capped at 6; inside, it goes up to 19.
  - Tile data stops at zoom 14; above that it is enlarged.
  - The outlines are rough, enough to tell where the centre is.
- **No API key, no Google.** Tiles and Noto Sans come from OpenFreeMap (`tiles.openfreemap.org`, OpenMapTiles schema).

## Design it yourself: the Edit panel

**Edit** opens the editor. It starts from the chosen preset (A, B or C); choosing a preset again starts over from it.

- **Colours:** land, water, parks, buildings, motorway, primary roads, secondary roads, minor streets, road outline, labels, label halo, borders.
- **Sizes:**
  - road width (×0.5 to ×2);
  - label size (×0.7 to ×1.6);
  - building opacity;
  - 3D buildings on/off (tilts the map; heights from OpenStreetMap where mapped).
- **Font:** Noto Sans, Inter or Open Sans (all open fonts, SIL OFL).
  - Inter and Open Sans are served from `fonts/`, as map glyphs built from the @fontsource packages: Latin, Latin-Extended, punctuation. Licences are in `fonts/`.
- **Export style JSON:** downloads the style exactly as shown. The settings are stored in its `metadata["movera:settings"]`.
- **Copy link with settings:** the whole design (preset, colours, sizes, font, language, map position) is in the link's `#` part. Nothing is stored in the browser; open the link to get the same design back.
- **Reset to preset:** drops the edits.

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

- `index.html`: the live page, using MapLibre GL JS 4.7.1, pinned from unpkg.
  - URL parameters: `?variant=A|B|C&lang=en|sv|fr&view=stockholm|paris|world&shot=1` (`shot=1` hides the buttons and the editor).
- `movera-style.json`: our own style for the whole globe (29 layers), in preset B's colours.
  - Each layer names its palette key in `metadata["movera:paint"]`, so the page recolours the same layers for A, C and every edit.
  - Built by `make_style.py`: `python3 design/map-style/make_style.py design/map-style/movera-style.json`.
- `fonts/`: Inter (Regular, SemiBold) and Open Sans (Regular, Bold) map glyphs, with their licences.
- `shots/`:
  - `{A,B,C}_{stockholm_z14,paris_z14,world_z2}.png` at 402x874, deviceScaleFactor 2. Stockholm is in Swedish, Paris in French, the world in English.
  - `editor_desktop_1280x800.png` and `editor_phone_402x874.png` show the Edit panel (motorway recoloured, Inter, 3D on the desktop shot).
  - Made with `node design/map-style/make_shots.cjs`. Where unpkg is not reachable, set `MAPLIBRE_DIR` to an unpacked `maplibre-gl@4.7.1` package.
