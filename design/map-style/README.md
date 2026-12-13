# Movera map style (MAP-STYLE step 1, design only)

A live design page for the owner's map-style choice. Nothing here is used by
the app; no app code changes.

- `index.html`: the live page, using MapLibre GL JS 4.7.1 (pinned, unpkg).
  - Buttons switch the style (A, B, C), the labels (EN, SV, FR) and the start view (Stockholm, Paris, World).
  - The (i) button shows the OpenStreetMap credits.
  - URL parameters: `?variant=A|B|C&lang=en|sv|fr&view=stockholm|paris|world&shot=1` (`shot=1` hides the buttons).
- `movera-style.json`: our own style for the whole globe, written in variant B's colours.
  - Each layer names its palette key in `metadata["movera:paint"]`, so the page recolours it for A and C.
  - Built by `make_style.py`: `python3 design/map-style/make_style.py design/map-style/movera-style.json`.
- Variants:
  - A: light and clean (Uber-like greys).
  - B: Movera light, brand blue #007AFF accents.
  - C: dark.
- Street-level detail only in Sweden and France.
  - When the view centre is outside them, the zoom is capped at 6.
  - Inside them, it goes up to 19. Data is at zoom 14; above that it is overzoomed.
  - The outlines are rough, enough to tell where the centre is.
- Tiles, fonts: OpenFreeMap (`tiles.openfreemap.org`, OpenMapTiles schema). No API key anywhere, no Google.
- `shots/`: `{A,B,C}_{stockholm_z14,paris_z14,world_z2}.png` at 402x874, deviceScaleFactor 2.
  - Made by `node design/map-style/make_shots.cjs`.
  - Stockholm is shown with Swedish labels, Paris with French, the world with English.
  - Where unpkg is not reachable, set `MAPLIBRE_DIR` to an unpacked `maplibre-gl@4.7.1` package.

To view: serve the folder (`python3 -m http.server -d design/map-style`) and open
`http://localhost:8000/`. The style file is fetched relatively, so it needs http, not `file://`.
