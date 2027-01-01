# Rider home: tab bar with straight edges (mockup only)

Owner, 2027-01-01: "make the down tab, like, the border straight, and
could you, like, clean the tab". Proposal only: no `lib/` change, nothing
built, nothing merged.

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

## Straight corners everywhere (owner: "straight border", A/B rejected)

`mockup/home_square_before_after.png` (Before | After; the After page alone:
`mockup/home_square_402x874@3x.png`). Every rounded corner in the bottom part
is square (0 radius): the white sheet's top corners, its handle, the
"Vart vill du åka?" box, the "Senare" button, the tab bar and the grey
highlight behind Hem. No shadows on the sheet, the box or the bar. Colours,
icons, words, sizes, places and the map are as today. (The rounded outer
corners in the picture are the phone's own screen.)
