# Rider translations, one file per area

Rule (owner 2026-11-05, rule 25 "Split everything first"): **new texts go in
their area file**, `lib/l10n/parts/<area>.<lang>.arb`, in all three languages
(en, fr, sv), with the English `@key` description next to the English text.
Never edit `lib/l10n/app_<lang>.arb`: Flutter gen-l10n needs one ARB per
language, so `tool/l10n_parts.py` writes it from the area files.

After a change run `python3 tool/gen_l10n_messages.py` (it combines the area
files first, then writes `test/l10n/all_messages.g.dart`) and commit the
result. CI (`python3 tool/l10n_parts.py --check`) and
`test/l10n/l10n_parts_test.dart` fail when an ARB differs from its parts.

Areas: app, account, cancel, general, legal, payments, reservations, ride,
blocked_pairs (fix job 10), long_ride (plan job 21), wallet_history (BQ-V41), live_location (v0.18.144), searching_screen (2026-11-23), games (2026-11-23), drive_games (2026-12-03), biometric (v0.18.189), ride_check, safety, saved_places, search, status_words (written by
`tool/gen_status_words.py`), support, guest_booking (v0.18.205), movera_credit (v0.18.209), business_receipts (payment screens D-5), payment_screen (payment screens D-2), card_debt (v0.18.228), card_debt_pay (wave 2 Pay now), wallet_tab (wave 2 Wallet tab), trip_details (v0.18.226), ride_details (c4 + method switch, 2026-12-18), platform_pay (W2 wallet sheet), promo_info (promotion details, 2026-12-22), top_rated (top-rated drivers, job 22), pickup_spot (the new Set pickup, 2026-12-23), driver_here (the driver sheet, 2026-12-25), notification_page (its four sections, 2026-12-25), home_new (Home in the new rider design, 2027-01-02). Pick the area of the screen the text is
on; `general` is for texts shared by many screens. A new area is a new
`<area>.en.arb`, `<area>.fr.arb` and `<area>.sv.arb` with the same keys.
