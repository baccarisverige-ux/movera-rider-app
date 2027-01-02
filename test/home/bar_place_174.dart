import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Our own bar since 2026-12-26 (owner): [was] is its rect before. It grew
/// 7 % from its bottom edge and stands 13 pt lower, but never in the phone's
/// own bottom line area ([inset]).
Rect barSince174(Rect was, {required double screen, required double inset}) {
  final gap = math.max(screen - was.bottom - 13, inset);
  final width = was.width * 1.07, height = was.height * 1.07;
  return Rect.fromLTWH(
    was.center.dx - width / 2,
    screen - gap - height,
    width,
    height,
  );
}

/// Our own bar in the new rider design (2027-01-02): 296 x 62 of 402, in the
/// middle, 17 over the phone's bottom line area, 25 over a plain edge.
Rect barOfDesign(Size screen, double inset) {
  final pt = screen.width / 402;
  final bottom = screen.height - math.max(25 * pt, inset + 17 * pt);
  return Rect.fromLTRB(53 * pt, bottom - 62 * pt, 349 * pt, bottom);
}
