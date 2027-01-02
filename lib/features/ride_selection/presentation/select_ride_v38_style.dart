part of 'select_ride.dart';

// RIDER-CHOOSE-RIDE-V38 step 2: the v38 mockup's colours and sizes
// (Rules/plan/RIDER-CHOOSE-RIDE-V38-PLAN.md section 1). Sizes in pt.

/// The chosen card's old 2 px green outline (kept, Rule 21; the discount
/// tag still uses it).
const Color _v38Green = Color(0xFF3B8F5F);

/// The chosen card's line: pure black (new rider design, owner 2027-01-02).
const Color _v38Frame = Color(0xFF000000);

/// The grey of the meta line, the sub-line and the old price (about 5.1:1
/// on white).
const Color _v38Grey = RiderLook.muted;

/// The 1 pt line between the other rows, from the text column to the cards'
/// edge; none over or under the chosen car (new rider design).
const Color _v38Divider = Color(0xFFEAEBED);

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

/// The cards' inset from the screen edge and their corner (new rider
/// design, 07-category.png: 378 wide on 402, radius 16.5).
const double _v38Inset = 12;
const double _v38Radius = 16.5;

/// The frame is 3 pt (new rider design); the paddings subtract it, so the
/// content does not move.
const double _v38Border = 3;

/// CHOOSE-RIDE-REDESIGN 2: rows are today x 1.12 (78 -> 87.4, rounded to
/// [_SelectRideState._rowHeight] 87); the extra 9 pt goes to the vertical
/// paddings (4.5 each) so the content stays centred and heights stay whole.
// Kept (Rule 21): the exact-v2 rows set their padding directly.
// ignore: unused_element
const double _v38RowExtra = (_SelectRideState._rowHeight - 78) / 2;

/// The car stands in the middle of its row, not of its words (they have less
/// over them than under them); drawn from x 31 to 95.
const Offset _v38CarShift = Offset(1.9, (_v38RowFoot - _v38RowTop) / 2);

/// CHOOSE-RIDE-REDESIGN 8: the frame glides to the new row.
const Duration _v38FrameGlide = Duration(milliseconds: 340);
const Curve _v38FrameCurve = Curves.easeOut;

/// Card padding: the chosen card 16/10, the other rows 12/10, the vertical
/// part grown so the row is x 1.12 (CHOOSE-RIDE-REDESIGN 2).
/// New rider design (07, 08, 08b): 12.8 over the name's line and 23.2 under
/// the last one: a row is 82 without its description and 102 with it; the
/// chosen card is 102, with a badge 124. The price ends at x 373.
const double _v38RowTop = 12.8;
const double _v38RowFoot = 23.2;
const EdgeInsets _v38RowPadding = EdgeInsets.fromLTRB(
  18 - _v38Border,
  _v38RowTop - _v38Border,
  17 - _v38Border,
  _v38RowFoot - _v38Border,
);

/// The gap between the picture and the text column (CHOOSE-RIDE-REDESIGN 2:
/// about 1 mm smaller, 10 -> 7).
/// New rider design: 17, so the text column starts at x 112.
const double _v38PictureGap = 17;

/// Where the text column starts inside a row (the divider starts there).
const double _v38TextLeft = 18 + RidePicture.width + _v38PictureGap;

/// CHOOSE-RIDE-REDESIGN 1: the top bar address, SemiBold, +13 % over
/// today's 16 pt; it shrinks down to 16 before it ends in "…".
// Owner-approved final-set-v2.png (measured at 3 px/pt, the text's
// width): the address Inter 14.8 SemiBold (shrinks to 12), the small line
// Inter 11.6 (exact-v2 had 12 / 10).
// New rider design (07-category.png): 14.6 and 12.3.
const double _v38TopBarAddressSize = 14.6;
const double _v38TopBarAddressMinSize = 12;
const double _v38TopBarLineSize = 12.3;

/// The green of "Pickup · arrive in 2 min" over the address.
const Color _v38TopBarGreen = Color(0xFF147B51);

/// The plus of the top box: 16 x 16, 2 pt, round ends.
const Color _v38TopBarPlus = Color(0xFF191F1C);

/// How dark the map and the top box are behind the sheet at full.
const double _v38MapShade = 0.31;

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
// New rider design: the card starts 24 under the sheet's top.
const double _v38ListTop = 9;

/// The footer's room above the pay row. The chosen car's frame stands on the
/// footer's top at the low stop (new rider design).
const double _v38FooterTopGap = 6;

/// How high the soft shadow over the footer is (the list goes under it).
const double _v38PayLineShadow = 17;

/// One row's height with its description, and the description's own part: at
/// the middle stop the rows are that much lower (102 and 82).
const double _v38RowPitch = 102;
const double _v38NoteRoom = 20;

/// The chosen card's badge line, and the space under such a card.
const double _v38BadgeRoom = 22;
const double _v38BadgeApart = 2;

/// CHOOSE-RIDE-REDESIGN 6: the Schedule button, a light grey square with
/// the solar calendar at 29 pt.
// Exact-v2 mockup: #F2F2F2.
const Color _v38ScheduleFill = Color(0xFFF2F2F2);

/// Rider look: the time line under a ride's name.
const Color _v38Time = Color(0xFF3C404A);

/// The ride's description (08b-category-full.png).
const Color _v38Note = Color(0xFF5B6068);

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
// New rider design (08b-category-full.png): 18, a little tighter.
const double _v38NameSize = 18;
const double _v38NameSpacing = -0.5;
const double _v38PriceSpacing = -0.5;

/// The time line and the description.
const double _v38TimeSize = 14.1;
const double _v38NoteSize = 14.3;

/// Their line's box.
const double _v38SmallLine = 20;

/// Owner 2026-12-10 (competitor image 2): the sheet's light grey handle.
// New rider design: 48 wide, 10 under the sheet's top.
const Color _v38Grabber = Color(0xFFE8E9EB);
