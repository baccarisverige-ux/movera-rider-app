import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Layout of the Set Home / Work / place address sheet (`_showAddressPicker`).
///
/// MoveraSheet pads the sheet by the keyboard, so the content may only use
/// what is left between the keyboard and the status bar, plus a gap: the
/// title must never run up under the clock / back label.
class AddressPickerLayout {
  const AddressPickerLayout._();

  /// Gap kept between the status bar and the top of the sheet.
  static const double topGap = 12;

  /// Share of the screen the sheet uses when there is room.
  static const double heightFactor = 0.78;

  static double maxHeight(MediaQueryData media) {
    final room =
        media.size.height -
        media.viewInsets.bottom -
        media.padding.top -
        topGap;
    return math.max(0, math.min(media.size.height * heightFactor, room));
  }
}
