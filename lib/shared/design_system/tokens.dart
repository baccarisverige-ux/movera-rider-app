import 'package:movera_rider/shared/rider_look/rider_look_colors.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appcolors.dart';

/// Frozen Movera tokens, the colours of the rider look. Do not invent a second palette.
abstract final class MoveraTokens {
  static const Color ink = RiderLook.ink;
  static const Color accent = RiderLook.blueText;
  static const Color cta = RiderLook.ink;
  static const Color bg = AppColor.bg;
  static const Color line = RiderLook.line;

  /// Body-text muted grey. 0xFF5C656C is ≥ 4.5:1 on white and on 0xFFF1F5F7.
  static const Color muted = Color(0xFF5C656C);

  /// UI-6: the lightest grey for text on white (≥ 4.5:1 on 0xFFFFFFFF only).
  static const Color subtle = Color(0xFF6E777F);

  /// UI-6: the lightest grey for text on the soft fills 0xFFF3F4F5 and
  /// 0xFFF6F8FA (≥ 4.5:1 on both, and on white).
  static const Color subtleOnFill = Color(0xFF687179);
  static const double radiusSheet = 28;
  static const double buttonHeight = 56;
  static const Duration motion = Duration(milliseconds: 260);
}
