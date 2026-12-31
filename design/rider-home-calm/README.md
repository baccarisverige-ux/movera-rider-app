# Rider menu page: clean screen (STEP 1, mockup only)

Owner, 2026-12-31: "I asked only about image and clean screen" / "want clean
screen with classe nice image in top". Proposal only: nothing in `lib/` or
`assets/` changes, nothing is merged, no TestFlight. Building waits for the
owner's OK.

All icons and pictures stay exactly as today. Only two things change:

1. **The header picture**: the owner makes it himself and sends it. Today's
   picture is the placeholder in the mockup.
2. **Clean screen colours**: see the table below.

## Owner's header picture (2026-12-31, "Try this")

- `owner/header_paper_city_owner.png`: the owner's picture, 2412 x 1440
  (exactly 2 x the slot, same shape).
- `owner/header_paper_city_1206x720.jpg`: scaled to the slot, nothing cut
  (JPEG 92). It would replace `assets/images/menu/menu_banner_evening.jpg`.
- The picture is dark, so on it the title and the line under it are white
  (line 86 % white), the back arrow and the phone's bar are white, and the
  button is white with indigo #3F45B5 words. In the app that is a few
  colour values in `menu_fixed_search.dart` / `side_menu.dart` (light status
  bar style), no layout change.
- The car (about y 560-610 px) stays above the 60 px the sheet hides.

## Owner's second picture ("And try this")

- `owner/header_glass_waves_owner.png` (2412 x 1440) and
  `owner/header_glass_waves_1206x720.jpg` (scaled to the slot, nothing cut).
- Light picture: today's dark title and words, today's #5056E8 button
  (without its shadow), dark back arrow and phone bar.
- `mockup/menu_a_vs_b.png`: A (night city, white text) next to B (glass
  waves, dark text), both with the clean colours below.

## Wallet card, clean (owner: "I said cleannnn")

`mockup/menu_wallet_clean.png`. Only "Plånbok" and the amount, in today's
styles and colours (title 17 pt #1B1C20, amount 14.3 pt #676C77), 4 pt
between them (today 1 pt). No badge, no "Fyll på", no extra colour. Card
height as today; the rest of the screen unchanged.

- C1: no icon.
- C2: today's thin wallet icon, small (26 pt) and light grey #A9AEB8 (the
  menu's own version-text grey), its green line grey too.

The W1/W2/W3 options below are replaced by these.

## Earlier wallet options (owner: "Wallet looks bad")

`mockup/menu_wallet_options.png`. Only the Plånbok card changes; the rest is
the "only clean" screen with picture A. Today's colours only (RiderLook
blueFill #E3F0FE, blueText #1F6FD6, text #1B1C20 / #676C77, card #F8F8FB),
today's words only ("Plånbok" = menuWallet, "Fyll på" = addFunds, already in
the app). The filled wallet is a filled form of the app's own solar wallet
icon.

- W1: small grey "Plånbok" above a big bold amount; filled wallet in a light
  blue round badge on the right. Same card height as today.
- W2: badge on the left, the same words, and "Fyll på ›" in blue on the right.
  The whole card opens the wallet as today; "Fyll på" could open top-up
  straight away if wanted (a build question).
- W3: one slim row (58 pt): badge, "Plånbok", amount on the right, chevron.
  The cards below move up about 20 pt.

## Current proposal: picture A, only cleaner (owner: "Only clean")

Owner: "I didn't said change color or design !! Only clean".
`mockup/menu_before_after.png` (today vs this) and
`mockup/menu_after_a_clean_402x874@3x.png`.

- Top: picture A. Title, line, back arrow and phone bar are white so they read
  on the dark picture.
- Below: today's colours, fonts, icons and design exactly (page white, cards
  #F8F8FB, Where to? #EFEEF1, "Senare" white, button #5056E8 with white words,
  "Starta chatt" #1B65C5, text #1B1C20 / #676C77).
- The only change, "clean": no shadow on the Where to? bar and no shadow on
  the header button. No tints and no gradients on cards, bar or button.

The A1/A2 and grouped-list sections below were earlier tries and are
replaced by this one.

## Earlier try: owner picked A, colours matched to the picture (A1, A2)

Owner: "No I pick A but try clean screen more and make it better matching".
`mockup/menu_a1_vs_a2.png`. Colours come from picture A: night navy
#2B3352, its lavender grey and the moon's warm gold. Fewer colours than
before. White cards, no shadows, thin lines. Icons, words and layout are
as today.

| Use | A1 light sheet | A2 softly tinted sheet |
| --- | --- | --- |
| Page under the cards | #F5F5F8 | #EFEEF5; the top 140 pt fades from #E2E1EE |
| Cards, Where to? bar, rows | white, no shadow | white, no shadow |
| Thin lines | #E6E6EE | #E2E1EC |
| Sheet handle | #DCDCE6 | #CFCDE0 |
| "Senare" square | #F5F5F8, gold calendar #B8924F | #EFEEF5, gold calendar #B8924F |
| Main text | navy ink #1E2338 | same |
| Secondary text | lavender grey #6E7086 | same |
| "Starta chatt" | indigo #4A5080 | same |
| Header button (on the picture) | white, navy #2B3352 words, gold calendar | same |
| Title, line, back arrow, phone bar | white | white |

## Files

- `mockup/menu_before_after.png`: today (left), clean colours (right).
- `mockup/menu_before_402x874@3x.png`, `mockup/menu_after_a_city_402x874@3x.png`, `mockup/menu_after_b_waves_402x874@3x.png`,
  `mockup/menu_after_a1_light_402x874@3x.png`, `mockup/menu_after_a2_tinted_402x874@3x.png`:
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

## Colours (proposal, owner 2026-12-31: "Clean like this am not talking about design or icons")

Like a plain iOS grouped settings list: flat grey page, plain white content,
no shadows, no tints, thin hairlines, neutral greys. Accents, corners, icons,
words and layout are unchanged.

| Use | Today | Proposal |
| --- | --- | --- |
| Page under the cards (sheet) | white | flat light grey #F2F2F7 |
| Cards, tiles | grey #F8F8FB | pure white #FFFFFF, no shadow, radius 12 as today |
| Where to? bar | grey #EFEEF1 with a soft shadow | pure white, no shadow, radius 9 as today; "Senare" square #F2F2F7 |
| Bottom rows (Personuppgifter, Språk, ...) | on white | on one white group (radius 12) on the grey page |
| Hairlines between rows | #ECEDF1 | #E5E5EA |
| Main text | #1B1C20 | #1C1C1E |
| Secondary text | #676C77 | #8E8E93 |
| Header button | #5056E8 with a shadow | #5056E8, no shadow |
| "Starta chatt" | #1B65C5 | #1B65C5 (unchanged) |
| Header picture | today's | unchanged (the owner's picture later) |

The one layout difference: the bottom rows sit in a white group 16 pt from
the screen sides, like the other cards, so they show white on the grey page.
They can also stay full width as a white band if the owner prefers.

Mockup: HTML of the same layout (numbers from `menu_look.dart`,
`menu_fixed_search.dart`, `side_menu.dart`; Swedish words from `app_sv.arb`),
drawn by Chromium. It is not a Flutter screenshot. Font: Inter, already in the
app (OFL). Run again: `python3 tool/mockup.py` (needs node and Playwright).
