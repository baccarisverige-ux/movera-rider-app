import 'package:flutter/material.dart';

/// Home's sheet on the map (owner, "New rider design"): white, straight
/// corners and a very soft shadow upward, gone at full, where it is a plain
/// page up to the very edge.
///
/// A plain [BoxDecoration]: no clip and no save layer over the content.
abstract final class HomeSheetEdge {
  static const List<BoxShadow> shadows = [
    BoxShadow(color: Color(0x0D1E2432), blurRadius: 18, offset: Offset(0, -6)),
  ];

  /// The ground at LOW: white, a little greyer toward the bar.
  static const LinearGradient ground = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0, .12, .55, 1],
    colors: [Colors.white, Colors.white, Color(0xFFFCFCFD), Color(0xFFF8F8FA)],
  );

  /// The grab line.
  static const Color handle = Color(0xFFDADDE3);

  /// The surface at [toFull]: 0 at MIDDLE (and below), 1 at full.
  static BoxDecoration decorationFor(double toFull) {
    final f = toFull.clamp(0.0, 1.0);
    if (f >= 1) return const BoxDecoration(color: Colors.white);
    return BoxDecoration(
      color: Colors.white,
      boxShadow: f == 0
          ? shadows
          : [
              for (final s in shadows)
                BoxShadow(
                  color: s.color.withValues(alpha: s.color.a * (1 - f)),
                  blurRadius: s.blurRadius,
                  offset: s.offset,
                ),
            ],
    );
  }
}
