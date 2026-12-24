import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Home sheet v3e (owner-approved 2026-12-04, step 2): the sheet's top
/// corners are rounded (22 pt) and it sits on the map with a soft upward
/// shadow at the low, middle and high stops. Between the high stop and full
/// the corners square off and the shadow fades, so at full it is a plain
/// page of its own ground. This replaces the round 4 square edge.
///
/// A plain [BoxDecoration]: no clip and no save layer over the content.
abstract final class HomeSheetEdge {
  /// A wide soft shadow cast upward plus a tight one at the edge.
  static const List<BoxShadow> shadows = [
    BoxShadow(color: Color(0x26000000), blurRadius: 36, offset: Offset(0, -14)),
    BoxShadow(color: Color(0x12000000), blurRadius: 6, offset: Offset(0, -2)),
  ];

  /// The top corner radius below the high stop.
  static const double radius = 22;

  /// Owner 2026-12-24 (APPROVED-home-sheet): the blue at the sheet's top,
  /// white from here down. At full it stands behind the status bar, up to
  /// the very edge.
  static const RiderSky sky = RiderSky(418 / 3);

  /// The grab line on that blue.
  static const Color handle = RiderLook.handle;

  /// The surface at [toFull]: 0 at the high stop (and below), 1 at full.
  static BoxDecoration decorationFor(double toFull) {
    final f = toFull.clamp(0.0, 1.0);
    if (f >= 1) return const BoxDecoration(color: Colors.white, gradient: sky);
    return BoxDecoration(
      color: Colors.white,
      gradient: sky,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(radius * (1 - f)),
      ),
      boxShadow: f == 0
          ? shadows
          : [
              for (final s in shadows)
                BoxShadow(
                  color: s.color.withValues(alpha: s.color.a * (1 - f)),
                  blurRadius: s.blurRadius * (1 - f),
                  offset: s.offset * (1 - f),
                ),
            ],
    );
  }
}
