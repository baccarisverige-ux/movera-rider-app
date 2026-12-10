# Bundled fonts (UI-15)

Put these Poppins files here (fonts.google.com, SIL Open Font License; keep
`OFL.txt` next to them):

Poppins-Light.ttf, Poppins-Regular.ttf, Poppins-Medium.ttf,
Poppins-SemiBold.ttf, Poppins-Bold.ttf, Poppins-ExtraBold.ttf,
Poppins-Black.ttf

google_fonts loads them from the bundle. When all seven are present,
`configureBundledFonts` (lib/app/bundled_fonts.dart) turns runtime fetching
off, so the app never downloads fonts. Until then it keeps downloading them.

## Roboto (ride rows)

Owner 2026-12-10 (font options): the Choose a ride rows' name, price, time
line and seat number are Roboto 16 pt. `Roboto-Regular.ttf` and
`Roboto-Medium.ttf` are bundled here (from the Flutter SDK's material
fonts, Apache License 2.0: `Roboto-LICENSE.txt`), so google_fonts loads
them from the bundle and never downloads them, and the rows never fall
back to the phone's system font.

Owner 2026-12-10 (weight options): the name and price are Roboto SemiBold
600. `Roboto-SemiBold.ttf` is Roboto 3.015 SemiBold (latin + latin-ext
subsets from the @fontsource/roboto package, merged), SIL Open Font
License 1.1: `Roboto-SemiBold-OFL.txt`. Its x-height and cap height
(1082 / 1456 of 2048) match the bundled Regular and Medium.
