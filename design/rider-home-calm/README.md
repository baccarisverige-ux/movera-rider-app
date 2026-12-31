# Rider menu page: clean screen (STEP 1, mockup only)

Owner, 2026-12-31: "I asked only about image and clean screen" / "want clean
screen with classe nice image in top". Proposal only: nothing in `lib/` or
`assets/` changes, nothing is merged, no TestFlight. Building waits for the
owner's OK.

All icons and pictures stay exactly as today. Only two things change:

1. **The header picture**: the owner makes it himself and sends it. Today's
   picture is the placeholder in the mockup.
2. **Calm screen colours**: see the table below.

## Files

- `mockup/menu_before_after.png`: today (left), clean colours (right).
- `mockup/menu_before_402x874@3x.png`, `mockup/menu_after_402x874@3x.png`:
  each phone page alone, 402 x 874 pt at 3x.
- `header-slot/header_slot_guide_1206x720.png`: where things sit on the
  header picture.

## Header picture: what the owner's picture needs

Drop-in for `assets/images/menu/menu_banner_evening.jpg`, so no code changes.

- Exactly **1206 x 720 px**, landscape, no text, no button, no logo in it
  (the title "Planera din kväll", the line and the button are real text the
  app draws, in every language).
- **Left half (x 72-520, y 198-524) stays empty and light.** The dark title
  text sits there.
- **Top 96 px**: behind the phone's clock and camera. Keep it plain.
  The app stretches the very top line of pixels upward on tall phones, so the
  top edge should be one even colour.
- **Bottom 60 px** are hidden under the white sheet.
- Main subject (car) in the right part, about x 560-1190, y 120-640.
- A light background that fades to near white at the bottom, so it meets the
  sheet softly. JPEG quality about 92, sRGB.
- Commercial use: the AI tool's terms must allow commercial use, and the picture
  must not show another company's brand, logo or a real car maker's recognisable
  model badge.

## Colours (proposal)

| Use | Today | Proposal |
| --- | --- | --- |
| Page under the cards | white | very light grey #F7F8FC |
| Cards | grey #F8F8FB, no shadow, radius 12 | white, radius 16, very light shadow (0 6 18 rgba(40,48,90,.05)) |
| Where to? bar | grey #EFEEF1, radius 9 | white, radius 14, light shadow; "Senare" square #F3F4FA |
| Header button | strong #5056E8, white text | light indigo #E7E9FD, indigo text #3F45B5 (contrast 6.6:1), almost no shadow |
| "Starta chatt" | #1B65C5 | softer indigo #5A60D2 |
| Icons, words, layout | | unchanged |

Mockup: HTML of the same layout (numbers from `menu_look.dart`,
`menu_fixed_search.dart`, `side_menu.dart`; Swedish words from `app_sv.arb`),
drawn by Chromium. It is not a Flutter screenshot. Font: Inter, already in the
app (OFL). Run again: `python3 tool/mockup.py` (needs node and Playwright).
