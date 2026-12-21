import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/core/constants/appcolors.dart';

/// Approved Movera theme. Do not restyle screens from here.
ThemeData moveraTheme() {
  final base = ThemeData.light(useMaterial3: true);
  return base.copyWith(
    // Owner 2026-12-21: Inter for all text, also Material's own defaults.
    textTheme: base.textTheme.apply(fontFamily: moveraFontFamily),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: moveraFontFamily),
    scaffoldBackgroundColor: AppColor.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColor.primary,
      primary: AppColor.primary,
      surface: AppColor.bg,
    ),
  );
}
