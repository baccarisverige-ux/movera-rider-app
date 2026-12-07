part of 'select_ride.dart';

// RIDER-CHOOSE-RIDE-V38 step 2: the v38 mockup's colours and sizes
// (Rules/plan/RIDER-CHOOSE-RIDE-V38-PLAN.md section 1). Sizes in pt.

/// The chosen card's 2 px outline.
const Color _v38Green = Color(0xFF3B8F5F);

/// The grey of the meta line, the sub-line and the old price (about 5.1:1
/// on white).
const Color _v38Grey = Color(0xFF6C6C70);

/// The 1 px line between the other rows, from the text column.
const Color _v38Divider = Color(0xFFECECEC);

/// The "•" between the minutes and the seats.
const Color _v38Dot = Color(0xFF8E8E93);

/// The person before the seats.
const Color _v38Blue = Color(0xFF1A4FD6);

/// The seats number.
const Color _v38Number = Color(0xFF1C1C1E);

/// The tag pill (Recommended, Extra room).
const Color _v38PillFill = Color(0xFFF3F4F5);
const Color _v38PillInk = Color(0xFF12201C);

/// The cards' inset from the screen edge and their corner.
const double _v38Inset = 16;
const double _v38Radius = 12;
const double _v38Border = 2;

/// Card padding: the chosen card 16/10, the other rows 12/10.
const EdgeInsets _v38ChosenPadding = EdgeInsets.symmetric(
  vertical: 16 - _v38Border,
  horizontal: 10 - _v38Border,
);
const EdgeInsets _v38RowPadding = EdgeInsets.symmetric(
  vertical: 12 - _v38Border,
  horizontal: 10 - _v38Border,
);

/// The gap between the picture and the text column.
const double _v38PictureGap = 10;

/// Where the text column starts inside a row (the divider starts there).
const double _v38TextLeft = 10 + RidePicture.width + _v38PictureGap;
