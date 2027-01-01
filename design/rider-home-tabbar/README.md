# Rider home: tab bar with straight edges (mockup only)

Owner, 2027-01-01: "make the down tab, like, the border straight, and
could you, like, clean the tab". Proposal only: no `lib/` change, nothing
built, nothing merged.

## CHOSEN (owner, 2027-01-01) — the full set, still mockup only

Nothing is built. Wait for a build order. Every item below is what the owner picked;
the rest of the home screen stays as today.

1. **Sheet**: top corners straight (the rest of the sheet as today).
2. **Tab bar**: as today (white capsule, grey bubble on the picked tab; Apple's
   native Liquid Glass bar on iOS 26 stays).
3. **Tab icons, not picked**: one same-size set, larger side 19 of 24, line 1.5, #1B1C20
   (`icons/eq/`): Hem = today's outline (`eq_home.svg`), Betalning = card in the
   line_user family (`eq_card.svg`), Aktivitet = the plain clock without the arrow
   (`eq_time.svg`), Konto = the app's Personal icon line_user
   (`assets/images/rider_look/line_user.svg` shape, `eq_person.svg`).
4. **Tab icons, picked**: as today (nothing new for the picked state).
5. **Search box "Vart vill du åka?"**: white fill, very light 3D edge (hairline 4.5 %,
   shadow 2 px down / blur 5 px / 5 % at 3x); the white "Senare" chip with the same
   very light frame; size like the owner's reference (168 px = 56 pt tall, text cap
   38 px, Senare 201 x 95 px = 67 x 31.7 pt, glass 18 pt in, text at 64.7 pt);
   width = the cards' width (20 pt from each side, 20-382 pt).
6. **Bottom of the sheet**: very, very light grey fade behind the tab bar (white to
   243/255 between y 763 and 840 pt, same curve as the reference, a fifth as deep).
7. **Sheet pulled up, cards** (saved places, Planera i förväg, Senaste adresser): option 1,
   white cards with the same very light 3D edge as the search box, no grey fill.
   Texts, icons, picture, sizes and positions as today.

Pictures of the full chosen set: `mockup/chosen_down_up.png` (DOWN | UP, 402x874 each),
singles `mockup/chosen_down_1206x2622.png` and `mockup/chosen_up_1206x2622.png`.
Tools: `tool/chosen.py` (uses `tool/live_edit.py`; UP comes from `tool/live_up.py clean`).

`mockup/home_tabbar_before_a_b.png`: today, A and B side by side (each also
alone at 402 x 874 pt, 3x: `mockup/home_today|a|b_402x874@3x.png`).

- **Today**: a floating rounded capsule (white, #DEE0E6 line, small shadow),
  a grey rounded highlight behind the chosen tab.
- **A**: one straight bar across the whole width at the bottom, square
  corners, one thin straight line on top (#DEE0E6, 0.7 pt) as its only
  border, no shadow. The grey highlight behind "Hem" stays.
- **B**: as A, without the grey highlight: the chosen tab shows only by its
  blue icon and word.

Unchanged in A and B: the icons, the words (Hem, Betalning, Aktivitet,
Konto), the colours (Hem blue #0A84FF, others black, white bar), the
search box, the sheet and the map.

Notes for a later build (not done now):
- The straight bar is 49 pt plus the phone's home-indicator room (34 pt on
  this phone), like a standard iPhone tab bar.
- On iOS 26 the app shows Apple's own glass bar, which is always a floating
  capsule. A straight bar there means using our bar instead of Apple's on
  iOS 26 too.
- The map here is a plain placeholder (no map tiles in this tool); it is the
  same in all three.

Made with `tool/mockup_tabbar.py` (HTML drawn by Chromium / Playwright;
numbers from `home_tab_bar.dart`, `lens_tab_bar.dart` and the golden
`test/rider_look/goldens/home_low_sv.png`). Not a Flutter screenshot.

## Only the sheet straight (current proposal)

Owner, starting over: "Make only the border of the sheet straight."

`mockup/home_square_before_after.png` (Before | After; the After page alone:
`mockup/home_square_402x874@3x.png`). One change: the white bottom sheet's
top corners are square (0 radius). The search box, "Senare", the handle, the
tab bar and its highlight, the shadows, colours, icons, words and the map are
exactly as today. (The rounded outer corners in the picture are the phone's
own screen.) All earlier tries in this file are replaced.

## Clean sheet (owner: "clean the sheet. It's feel like it's not clean.")

On the straight sheet (ed11b207, liked so far). `mockup/home_clean_sheet_before_a_b.png`
(Before | A | B; singles: `mockup/home_square|clean_a|clean_b_402x874@3x.png`).

- A: no shadow on the sheet and none on the "Vart vill du åka?" box.
- B: A, and no grab handle at the top of the sheet.

Colours, icons, words, sizes, places, the search box fill, "Senare", the
tab bar and the map are exactly as today.

## Aktivitet icon without the small arrow

Owner: the Aktivitet icon like the icon of the addresses, without the small
black arrow ("flèche"). `mockup/home_activity_icon_before_after.png`
(Before = clean sheet A | After; After alone: `mockup/home_clean_a_clock_402x874@3x.png`).

- After: Aktivitet not chosen = `assets/images/rider_look/tab_clock_line.svg`,
  the app's plain clock, the same drawing as `clock_line.svg` on Home's Recent
  addresses, already fitted to a tab icon's box. Same size and black as the
  other tab icons. Nothing else changes.
- For a build: when Aktivitet is chosen it shows a blue filled clock with the
  arrow (`tab_clock_arrow_filled.svg`); the app already has a plain blue one
  without the arrow (`tab_clock_selected.svg`) to use instead.

## Betalning icon in the Konto line style

Owner: make the Betalning icon look better, "Make it like personal icon. The
same style only, but not blue from inside. Blue only when someone pick it."
`mockup/home_payment_icon_before_after.png` (Before | After | After with
Betalning chosen; singles `home_card_line_402x874@3x.png`,
`home_card_line_on_402x874@3x.png`). On top of the plain Aktivitet clock.

- New icon: `icons/nav_card_line.svg`, drawn in the Konto person icon's line:
  stroke 1.35, round ends and round joins, rounder corners (3.4), the same
  near-black #1B1C20; outline only, nothing filled.
- Chosen: the same outline in the tab blue #0A84FF, still not filled inside
  (today the chosen card is filled blue, `nav_card_filled.svg`).
- In the chosen picture Hem shows today's not-chosen outline. Nothing else
  changes.

## Betalning + Konto redrawn (current proposal)

Owner: "No, it still looks bad" and "You make the conto icon… the profile icon."
Both redrawn in one SF-Symbols-like line: 1.4 stroke (the plain clock's weight),
round ends and corners, near-black #1B1C20 outline, no fill. Picked = the same
outline in blue #0A84FF, no fill (the clock turns blue the same way). Hem and
everything else unchanged.

- Icons: `icons/nav_card_v2.svg`, `icons/person_v2.svg`
- `mockup/home_card_person_before_after.png` — Före | Efter | Efter, Konto vald (402x874 each)
- `mockup/home_tab_icons_closeup.png` — the 4 icons large; Före/Efter, ej vald/vald
- Tools: `python3 tool/mockup_tabbar.py clean_a_clock icons_v2 icons_v2_konto`, `python3 tool/closeup.py`

HTML copy drawn by Chromium, not a Flutter screenshot (no Flutter SDK here).
Nothing in lib/ changed.

## Konto = the app's "Personal" icon (current proposal)

Owner: "Profile icon, like personal, like the personal on the category screen."
Konto now uses the app's own drawing, unchanged: `assets/images/rider_look/line_user.svg`
(RiderLineIcon.user, the icon of the row "Personuppgifter" on the Konto page,
account_home.dart; the same set as the Help category rows). Betalning uses the same
family's card, `line_help_card.svg` (RiderLineIcon.helpCard, Help category "payment",
support_look.dart). Only the colour changes: #1B1C20 outline, blue #0A84FF when picked,
no fill. Hem and the plain clock unchanged.

- `mockup/home_konto_personal_icon_before_after.png` — Före | Efter | Efter, Konto vald
- `mockup/home_tab_icons_closeup_personal.png` — 4 icons large, ej vald / vald
- Tools: `python3 tool/mockup_tabbar.py clean_a_clock icons_v3 icons_v3_konto`, `python3 tool/closeup.py v3`

## Best-quality icons (current proposal)

Owner: "Show best version quality of icons". One vector set, all at a 1.5 stroke
(Hem's outline is already 1.6 x .925 = 1.48), round ends and joins, sized by eye
so the 4 look the same size and weight. Konto keeps line_user's shape (the
Personal icon), Betalning and the clock are drawn in its family. #1B1C20 outline;
picked = blue #0A84FF outline, no fill (Hem keeps today's blue house). Rendered at 3x.

- Icons: `icons/q/q_card.svg`, `icons/q/q_time.svg`, `icons/q/q_person.svg` (Hem = today's file)
- `mockup/home_icons_q_402x874@3x.png` — home screen After at 3x (Konto picked: `home_icons_q_konto_402x874@3x.png`)
- `mockup/home_tab_icons_best_quality_closeup@3x.png` — the 4 icons large on white, not picked / picked
- Tools: `python3 tool/mockup_tabbar.py icons_q icons_q_konto`, `python3 tool/closeup_q.py`

## Picked = filled blue, like Hem (current proposal)

Owner: "when you click it become like the first icon… with Apple colors." Picked
Betalning, Aktivitet and Konto now look like Hem picked today: the icon filled
blue #0A84FF (same shape as its q outline: filled card with the stripe cut out,
filled clock with the hands cut out, filled person), blue label, same grey
rounded highlight. Not picked = the q outlines.

- Icons: `icons/q/q_card_filled.svg`, `q_time_filled.svg`, `q_person_filled.svg`
- `mockup/home_qf_{hem,betalning,aktivitet,konto}_402x874@3x.png` — one home screen per picked tab, 3x
- `mockup/home_picked_filled_4_tabs.png` — the 4 side by side
- `mockup/home_tab_icons_picked_filled_closeup@3x.png` — not picked row + picked row
- Tools: `python3 tool/mockup_tabbar.py qf_hem qf_betalning qf_aktivitet qf_konto`, `python3 tool/closeup_q.py filled`

Fix: the earlier `home_icons_q*` screens showed the older v2 person on Konto
(a name clash in the tool); they are re-rendered with q_person.

## All 4 icons the same size (current proposal, on dd183d33)

Owner: "Don't add nothing. You keep it like today" (picked state stays as the app
does today; the filled-picked try above is cancelled) and "I want all the icons
have the same size." The not-picked Hem outline and the q card, clock and person
are each fitted so the larger side fills 19 of the 24 box, centred, same 1.5 line
(measured by pixel scan: Hem 17.5x19, card 19x14.3, clock 19x19, person 15.2x19).

- Icons: `icons/eq/eq_home.svg`, `eq_card.svg`, `eq_time.svg`, `eq_person.svg`
- `mockup/home_eq_402x874@3x.png` — home screen at 3x (Hem picked as today)
- `mockup/home_tab_icons_same_size_closeup@3x.png` — the 4 side by side with guide boxes
- Tools: `python3 tool/mockup_tabbar.py eq`, `python3 tool/closeup_eq.py`

## Search box colours (on a7af6ef9)

Owner: "Show me different color… one with white and like a 3D edge, one with white
and normal edge, one with light green… same color but lighter." Only the
"Vart vill du åka?" box changes; everything else is a7af6ef9.

1. White, soft 3D edge (hairline + small raised shadow)
2. White, flat, thin grey border #DEE0E6
3. Light green #DDF3E2
4. Today's grey, lighter: #F6F6F8 (today #EFEEF1)

Owner: "Show it like it is": "Senare" stays exactly as today (white) in all variants, also on the white boxes 1 and 2.

- `mockup/home_search_box_colours.png` — I dag | 1 | 2 | 3 | 4 (402x874 each)
- `mockup/home_eq_s{1,2,3,4}_402x874@3x.png`
- Tool: `python3 tool/mockup_tabbar.py eq eq_s1 eq_s2 eq_s3 eq_s4`

## Made on the LIVE screenshot (from now on)

The owner's real screen: `owner/live_home_2027-01-01.jpg` (1206x2622 = 402x874 pt @3x).
Mockups are now pixel edits of it, so only the asked change differs
(`tool/live_edit.py`). Base edits on every panel: sheet top corners straight;
Betalning, Aktivitet and Konto swapped for the same-size q icons (icons/eq,
larger side 57 px = Hem's height; Hem is picked and stays as in the screenshot).
The search box is recoloured pixel by pixel (only the box grey changes; the text,
"Senare" and the edges stay exactly as in the screenshot).

- `mockup/live_search_box_colours.png` — I dag | 1 Vit, 3D-kant | 2 Vit, tunn kant | 3 Ljusgrön #DDF3E2 | 4 Ljusare grå #F6F6F8
- `mockup/live_search_{0..4}_1206x2622.png` — each screen at full size

## Owner picked 1 — "make the 3D very light" (live screenshot)

Variant 1 (white box) with the 3D edge much softer: shadow 2 px down, blur 5,
5 % (was 4 px, blur 9, 13 %), hairline 4.5 % (was 9 %). Nothing else changes.

- `mockup/live_search_box_1_very_light.png` — I dag | 1 as before | 1 very light
- `mockup/live_search_light_{0,1,2}_1206x2622.png`
- Tool: `python3 tool/live_edit.py light`

## Owner picked "1 very light" + a frame for Senare (live screenshot)

"Make a cadre for Senare, exact like the whole cadre": the white "Senare" chip
(measured 868-1108 x 2099-2210 px, radius 20 px) gets the same very light edge as
the box (hairline 4.5 %, shadow 2 px down, blur 5, 5 %). Nothing else changes.

- `mockup/live_search_box_1_senare_frame.png` — I dag | 1 very light | 1 very light + Senare frame
- `mockup/live_search_frame_{0,1,2}_1206x2622.png`
- Tool: `python3 tool/live_edit.py frame`

## Only the size of the search box, like the reference (live screenshot)

Owner: "only the size of where to, like in the picture" (`owner/size_reference_where_to.jpg`).
On panel 3 of 53ea933d (1 very light + Senare frame), only sizes change, measured
on the reference (same 1206 px width):
- box 47-1157 px wide (was 57-1147), 168 px tall (was 188); top kept under the handle
- text "Vart vill du åka?" cap height 38 px (was 37), starts at 194 px; glass 54 px in
- Senare chip 201 x 95 px (was 240 x 111), 36 px from the box's right end, contents same size
Colours, frame, 3D, radius, icons and the rest unchanged.

- `mockup/live_search_box_size_like_reference.png` — Före | Efter
- `mockup/live_search_size_{0,1}_1206x2622.png`
- Tool: `python3 tool/live_edit.py size`

## Very, very light grey at the bottom of the sheet (live screenshot)

Owner: "a very, very, very light gray shadow on the downside of the sheet, like
the picture". The reference fades white -> grey 189 from y 2290 to ~2520; here the
same smooth curve but only down to 243 (about a fifth as deep), on the sheet
behind the tab bar; the capsule stays as it is. On 2eeed68a After, nothing else changes.

- `mockup/live_sheet_bottom_fade.png` — Före | Efter
- `mockup/live_sheet_fade_{0,1}_1206x2622.png`
- Tool: `python3 tool/live_edit.py fade`

## Sheet pulled UP: today vs new

Owner: "show me when the sheet up how it looks like". The expanded layout is
traced 1:1 from the real app's golden `test/rider_look/goldens/home_full_sv.png`
(saved places card, plan-ahead card with the app's picture, "Senaste adresser"
list), drawn crisp at 3x with the app's assets and Swedish words. The golden hides
texts behind test boxes, so the two recent addresses are SAMPLES. The menu pill,
search box and tab bar are taken from the live screenshot (Today) and from the
chosen edits (New).

New = all chosen changes: white box + very light 3D + Senare frame, reference size
(box 20 px shorter, so the cards move up 20 px; the box is also a little wider than
the cards now), same-size icons, bottom fade. Straight sheet corners do not show
when the sheet is up (it fills the screen).

- `mockup/live_sheet_up_today_vs_new.png` — I dag (uppdraget) | Nytt (uppdraget)
- `mockup/live_up_{0,1}_1206x2622.png`
- Tool: `python3 tool/live_up.py`

## Sheet up: calm card colours (on 3be79ecd "Nytt")

Owner: "clean the colors also here when the sheet is up." Texts, icons, picture,
sizes and positions kept; in 1-3 the search box is as wide as the cards (20-382 pt).
1. White cards with the search box's very light 3D edge (no grey fill)
2. White flat cards with only a thin fine line #E3E4E8
3. Today's card greys made lighter (#FBFBFD fill, #F4F5F7 line, no shadow)

- `mockup/live_sheet_up_clean_cards.png` — I dag | Nytt nu | 1 | 2 | 3
- `mockup/live_up_clean_{0..4}_1206x2622.png`
- Tool: `python3 tool/live_up.py clean`
