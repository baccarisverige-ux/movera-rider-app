part of 'select_ride.dart';

// RIDER-CHOOSE-RIDE-V38 step 2: the v38 mockup's colours and sizes
// (Rules/plan/RIDER-CHOOSE-RIDE-V38-PLAN.md section 1). Sizes in pt.

/// The chosen card's old 2 px green outline (kept, Rule 21; the discount
/// tag still uses it).
const Color _v38Green = Color(0xFF3B8F5F);

/// The chosen card's line (APPROVED-choose-a-ride-sheet, owner 2026-12-24;
/// it was pure black).
const Color _v38Frame = RiderLook.blue;

/// The grey of the meta line, the sub-line and the old price (about 5.1:1
/// on white).
const Color _v38Grey = RiderLook.muted;

/// The 1 px line between the other rows, from the text column.
const Color _v38Divider = RiderLook.line;

/// The "•" between the minutes and the seats.
// Kept (Rule 21): CHOOSE-RIDE-REDESIGN 2 moved the seats to line 1.
// ignore: unused_element
const Color _v38Dot = Color(0xFF8E8E93);

/// The person before the seats.
const Color _v38Blue = Color(0xFF1A4FD6);

/// The seats number (CHOOSE-RIDE-REDESIGN 2: black).
const Color _v38Number = RiderLook.ink;

/// CHOOSE-RIDE-REDESIGN 2: the price, pure black.
const Color _v38Price = RiderLook.ink;

/// The tag pill (Recommended, Extra room).
const Color _v38PillFill = Color(0xFFF3F4F5);
const Color _v38PillInk = Color(0xFF12201C);

/// The cards' inset from the screen edge and their corner (exact-v2
/// mockup, choose-ride-sheet-exact-v2-black-badge.png: frame x 17..385,
/// radius 13).
const double _v38Inset = 17;
const double _v38Radius = 13;

/// CHOOSE-RIDE-REDESIGN 4b: the frame is 3 pt (was 2); the paddings
/// subtract it, so the content does not move.
// Exact-v2 mockup: 2.6 pt. Rider look (owner 2026-12-24): 2 pt.
const double _v38Border = 2;

/// CHOOSE-RIDE-REDESIGN 2: rows are today x 1.12 (78 -> 87.4, rounded to
/// [_SelectRideState._rowHeight] 87); the extra 9 pt goes to the vertical
/// paddings (4.5 each) so the content stays centred and heights stay whole.
// Kept (Rule 21): the exact-v2 rows set their padding directly.
// ignore: unused_element
const double _v38RowExtra = (_SelectRideState._rowHeight - 78) / 2;

/// CHOOSE-RIDE-REDESIGN 3: the car is drawn 12 pt (about 2 mm) further left
/// (paint only; the text column keeps its place).
/// Exact-v2: the picture box places the car at x 30..89 by itself.
const double _v38CarShiftLeft = 0;

/// CHOOSE-RIDE-REDESIGN 8: the frame glides to the new row.
const Duration _v38FrameGlide = Duration(milliseconds: 340);
const Curve _v38FrameCurve = Curves.easeOut;

/// Card padding: the chosen card 16/10, the other rows 12/10, the vertical
/// part grown so the row is x 1.12 (CHOOSE-RIDE-REDESIGN 2).
/// Exact-v2 mockup: every row 17 above and below its texts (26 + 26 pt
/// lines: a row with no description 86, with one 103; the frame lies
/// inside), 10 on the left, 16 on the right (the price's right edge at
/// x 369).
const double _v38ChosenVertical = 17;
const double _v38RowVertical = 17;
const EdgeInsets _v38ChosenPadding = EdgeInsets.fromLTRB(
  10 - _v38Border,
  _v38ChosenVertical - _v38Border,
  16 - _v38Border,
  _v38ChosenVertical - _v38Border,
);
const EdgeInsets _v38RowPadding = EdgeInsets.fromLTRB(
  10 - _v38Border,
  _v38RowVertical - 2 - _v38Border,
  16 - _v38Border,
  _v38RowVertical - _v38Border,
);

/// The gap between the picture and the text column (CHOOSE-RIDE-REDESIGN 2:
/// about 1 mm smaller, 10 -> 7).
/// Exact-v2: 12, so the text column starts at x 104.
const double _v38PictureGap = 12;

/// Where the text column starts inside a row (the divider starts there).
const double _v38TextLeft = 10 + RidePicture.width + _v38PictureGap;

/// CHOOSE-RIDE-REDESIGN 1: the top bar address, SemiBold, +13 % over
/// today's 16 pt; it shrinks down to 16 before it ends in "…".
// Owner-approved final-set-v2.png (measured at 3 px/pt, the text's
// width): the address Inter 14.8 SemiBold (shrinks to 12), the small line
// Inter 11.6 (exact-v2 had 12 / 10).
const double _v38TopBarAddressSize = 14.3;
const double _v38TopBarAddressMinSize = 12;
const double _v38TopBarLineSize = 11.6;

/// CHOOSE-RIDE-REDESIGN 7: the small "Choose a ride" title row: 15 pt x 1.2
/// + the 1 pt line.
// Kept (Rule 21): exact-v2 puts the title in the sheet's fixed header.
// ignore: unused_element
const double _v38SmallTitleHeight = 19;

/// Exact-v2 mockup: the sheet's fixed header is the grabber row (22) and
/// the "Choose a ride" title block (38 + the 1 pt line): the line lies 60
/// under the sheet's top; the list starts 18 under it.
// Owner 2026-12-10 (sheet-top options, picked D, Uber-like): the title
// block 26 (was 39) with no line, the list 10 under it (was 18); with the
// 16 pt handle row the fixed header is 42 (was 61).
// Owner 2026-12-10 (competitor image 2): no title block any more (the
// sheet's top is only the handle).
const double _v38TitleBlock = 0;
const double _v38ListTop = 10;

/// The push: the empty space over the heading's letters, and how much of the
/// space between two rows is left when they touch.
const double _v38HeadingTop = 21;
const double _v38PushTouch = 3;

/// Exact-v2 mockup: the footer's room above the pay row (its 1 pt line
/// drawn over 8 pt of white), gone at LOW where the chosen card sits on the
/// pay row.
const double _v38FooterTopGap = 8;

/// The payment line at LOW: how much lower it is than the old low stop's card
/// ended (the chosen car's frame stands on it), and how high its shadow is.
const double _v38PayLineGap = 8;
const double _v38PayLineShadow = 5;

/// Exact-v2: one row with a description, top to top (rows carry no
/// dividers).
const double _v38RowPitch = 101;

/// CHOOSE-RIDE-REDESIGN 6: the Schedule button, a light grey square with
/// the solar calendar at 29 pt.
// Exact-v2 mockup: #F2F2F2.
const Color _v38ScheduleFill = Color(0xFFF2F2F2);

/// Rider look: the time line under a ride's name.
const Color _v38Time = Color(0xFF3C404A);

/// Exact-v2 mockup: the pay row's light blue card.
const Color _v38PayTint = RiderLook.blueFill;

/// Owner (pay row C): Personal's card, very light grey (no blue).
// Kept (Rule 21): option A (no card) replaced it.
// ignore: unused_element
const Color _v38PayPersonal = Color(0xFFF6F6F7);
// Exact-v2: 22 pt in a 55 x 55 square.
const double _v38ScheduleIcon = 22;

/// CHOOSE-RIDE-REDESIGN 2: one font on the ride rows, Inter.
TextStyle _v38RowText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = _v38Price,
  double? height,
  double? letterSpacing,
}) => moveraFont(
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
);

/// Owner 2026-12-10 (font options, picked 3): the rows' name, price, time
/// line and seat number in Roboto, bundled in assets/google_fonts (never
/// the phone's system font, never downloaded).
TextStyle _v38RideText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = _v38Price,
  double? height,
  double? letterSpacing,
}) => moveraFont(
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
);

/// Exact-v2 mockup (owner, after TestFlight 92): the ride name 18 Medium
/// and the price 18 Regular, both black (was 21 Bold).
// Owner-approved final-set-v2.png (measured at 3 px/pt): the name's "M"
// is 14.0 pt tall and the price's digits 13.7: Inter 19 (was 18.3 from the
// earlier Uber cap-height note).
// Owner 2026-12-10 (size options 19/17/16/15, big prices and long names):
// 16 pt for the name and the price; the 26 pt line box stays.
const double _v38NameSize = 16;

/// Owner 2026-12-10 (competitor image 2): the sheet's light grey handle.
const Color _v38Grabber = RiderLook.handle;
