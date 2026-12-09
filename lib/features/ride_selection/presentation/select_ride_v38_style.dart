part of 'select_ride.dart';

// RIDER-CHOOSE-RIDE-V38 step 2: the v38 mockup's colours and sizes
// (Rules/plan/RIDER-CHOOSE-RIDE-V38-PLAN.md section 1). Sizes in pt.

/// The chosen card's old 2 px green outline (kept, Rule 21; the discount
/// tag still uses it).
const Color _v38Green = Color(0xFF3B8F5F);

/// CHOOSE-RIDE-REDESIGN 4b: the chosen card's frame, pure black.
const Color _v38Frame = Color(0xFF000000);

/// The grey of the meta line, the sub-line and the old price (about 5.1:1
/// on white).
const Color _v38Grey = Color(0xFF6C6C70);

/// The 1 px line between the other rows, from the text column.
const Color _v38Divider = Color(0xFFECECEC);

/// The "•" between the minutes and the seats.
// Kept (Rule 21): CHOOSE-RIDE-REDESIGN 2 moved the seats to line 1.
// ignore: unused_element
const Color _v38Dot = Color(0xFF8E8E93);

/// The person before the seats.
const Color _v38Blue = Color(0xFF1A4FD6);

/// The seats number (CHOOSE-RIDE-REDESIGN 2: black).
const Color _v38Number = Color(0xFF000000);

/// CHOOSE-RIDE-REDESIGN 2: the price, pure black.
const Color _v38Price = Color(0xFF000000);

/// The tag pill (Recommended, Extra room).
const Color _v38PillFill = Color(0xFFF3F4F5);
const Color _v38PillInk = Color(0xFF12201C);

/// The cards' inset from the screen edge and their corner.
const double _v38Inset = 16;
const double _v38Radius = 12;

/// CHOOSE-RIDE-REDESIGN 4b: the frame is 3 pt (was 2); the paddings
/// subtract it, so the content does not move.
const double _v38Border = 3;

/// CHOOSE-RIDE-REDESIGN 2: rows are today x 1.12 (78 -> 87.4, rounded to
/// [_SelectRideState._rowHeight] 87); the extra 9 pt goes to the vertical
/// paddings (4.5 each) so the content stays centred and heights stay whole.
const double _v38RowExtra = (_SelectRideState._rowHeight - 78) / 2;

/// CHOOSE-RIDE-REDESIGN 3: the car is drawn 12 pt (about 2 mm) further left
/// (paint only; the text column keeps its place).
const double _v38CarShiftLeft = 12;

/// CHOOSE-RIDE-REDESIGN 8: the frame glides to the new row.
const Duration _v38FrameGlide = Duration(milliseconds: 340);
const Curve _v38FrameCurve = Curves.easeOut;

/// Card padding: the chosen card 16/10, the other rows 12/10, the vertical
/// part grown so the row is x 1.12 (CHOOSE-RIDE-REDESIGN 2).
const double _v38ChosenVertical = 16 + _v38RowExtra;
const double _v38RowVertical = 12 + _v38RowExtra;
const EdgeInsets _v38ChosenPadding = EdgeInsets.symmetric(
  vertical: _v38ChosenVertical - _v38Border,
  horizontal: 10 - _v38Border,
);
const EdgeInsets _v38RowPadding = EdgeInsets.symmetric(
  vertical: _v38RowVertical - _v38Border,
  horizontal: 10 - _v38Border,
);

/// The gap between the picture and the text column (CHOOSE-RIDE-REDESIGN 2:
/// about 1 mm smaller, 10 -> 7).
const double _v38PictureGap = 7;

/// Where the text column starts inside a row (the divider starts there).
const double _v38TextLeft = 10 + RidePicture.width + _v38PictureGap;

/// CHOOSE-RIDE-REDESIGN 1: the top bar address, SemiBold, +13 % over
/// today's 16 pt; it shrinks down to 16 before it ends in "…".
const double _v38TopBarAddressSize = 18;
const double _v38TopBarAddressMinSize = 16;

/// CHOOSE-RIDE-REDESIGN 7: the small "Choose a ride" title row: 15 pt x 1.2
/// + the 1 pt line. Kept at 19 so the first card still starts under the
/// handle's 44 pt touch layer (Fable B: no dead strip) and the second card
/// stays whole at MIDDLE on 320 x 568.
const double _v38SmallTitleHeight = 19;

/// CHOOSE-RIDE-REDESIGN 6: the Schedule button, a light grey square with
/// the solar calendar at 29 pt.
const Color _v38ScheduleFill = Color(0xFFF1F2F4);
const double _v38ScheduleIcon = 29;

/// CHOOSE-RIDE-REDESIGN 2: one font on the ride rows, Inter.
TextStyle _v38RowText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = _v38Price,
  double? height,
  double? letterSpacing,
}) => GoogleFonts.inter(
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
);

/// Owner 2026-12-09 (choose-ride-name-price-band-sizes.png): the ride name
/// and the price, 21 pt Bold (was 18 SemiBold).
const double _v38NameSize = 21;
