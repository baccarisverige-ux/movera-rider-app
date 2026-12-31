# Rider menu page: calm look (STEP 1, mockup only)

Owner, 2026-12-31: "Want image same quality as top image and want clean calm
colors of screen like that". This folder is the proposal only. Nothing in
`lib/` or `assets/` is changed, nothing is merged, no TestFlight. Building
waits for the owner's OK.

## What to look at

- `mockup/menu_before_after.png`: today (left) and the proposal (right).
- `mockup/menu_before_402x874@3x.png`, `mockup/menu_after_402x874@3x.png`:
  each phone page alone, 402 x 874 pt at 3x (iPhone 16 Pro size).
- `assets/`: the pictures, ready for the app (PNG and WebP, @2x and @3x).
- `masters/`: the same pictures large (512 px; header 1206 x 720).

## The pictures

| File | Card | Size in the app |
| --- | --- | --- |
| `menu_banner_calm.jpg` / `.webp` | Header "Planera din kväll" (car) | 1206 x 720 px, same size and text place as today |
| `menu_wallet_3d@3x` | Plånbok | 56 pt |
| `menu_history_3d@3x` | Resehistorik (clock) | 38 pt |
| `menu_bell_3d@3x` | Aviseringar (bell) | 38 pt |
| `menu_saved_pin_3d@3x` | Sparade platser (pin) | 38 pt |
| `menu_support_robot_3d@3x` | Support (robot) | 56 pt |
| `menu_safety_shield_3d@3x` | Säkerhetskoll (shield) | 50 pt |
| `menu_greener_leaf_3d@3x` | Grönare resor (leaf) | 50 pt |

The header keeps today's size (1206 x 720) and leaves the left side free for
the real text and button, so the banner code does not need to move.

## How they were made (ours to use commercially)

Every picture is drawn by our own code in `tool/`: a small 3D renderer
(`clay.py`, Python + numpy, signed-distance ray marching) and the scenes
(`scenes.py`) built from plain shapes: spheres, rounded boxes, tori,
extruded outlines. Matte clay light: one soft key light from the top left,
cool sky fill, warm bounce, ambient occlusion, soft shadows.

- No stock picture, 3D model, icon set, font in the pictures, or AI image
  tool was used. Nothing from the other app was copied: it was only looked at
  for the general style (soft 3D, pastel, white space).
- So the pictures are Movera's own work: free to use commercially, no
  licence, no attribution needed.
- Mockup pages: HTML drawn by Chromium (Playwright). The font is Inter, which
  the app already ships (SIL Open Font License, `assets/fonts/inter/OFL.txt`).
  Today's pictures in the "before" side are the app's current files.

Run again: `python3 tool/run.py masters wallet clock bell pin robot shield leaf banner`,
then `python3 tool/export.py`, then `python3 tool/mockup.py` (needs node + Playwright).

## Colours (proposal)

Movera's own colours, softened; one accent.

| Use | Today | Proposal |
| --- | --- | --- |
| Accent (pictures) | indigo #5056E8 | soft indigo #9CA3F3 (deeper #8189EC, light #D5D9FC) |
| Second colour | sky #5AB2FF | soft sky #B4DAFF |
| Header button | strong #5056E8, white text | light indigo #E7E9FD, indigo text #3F45B5 (contrast 6.6:1) |
| "Starta chatt" | #1B65C5 | #5A60D2 |
| Page under the cards | white | very light grey #F7F8FC |
| Cards | grey #F8F8FB, no shadow | white, radius 16, very light shadow |
| Where to? bar | grey #EFEEF1 | white, light shadow |
| Row icons | #35383F | #6A7080 |
| Small warm parts | | cream #F5D896, mint #A3DEC0, leaf #94D3AA |

## Not changed

Every word, every card, the order, the tiles, the rows and all features stay
as they are. Only pictures, colours, corners and shadows change.
