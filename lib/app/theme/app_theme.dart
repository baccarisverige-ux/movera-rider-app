import 'package:movera_rider/shared/rider_look/rider_look_colors.dart';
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
      seedColor: RiderLook.blueText,
      primary: RiderLook.blueText,
      surface: AppColor.bg,
      onSurface: RiderLook.ink,
    ),
    // The rider look (approved 2026-12-24) for what a screen leaves to the
    // app: the wheel, a box with a question, a menu, a main button, a notice.
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: RiderLook.blue,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: moveraFont(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: RiderLook.ink,
      ),
      contentTextStyle: moveraFont(
        fontSize: 14,
        height: 1.4,
        color: RiderLook.sheetSubtitle,
      ),
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: RiderLook.ink,
        foregroundColor: Colors.white,
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: RiderLook.ink,
      actionTextColor: RiderLook.blue,
    ),
  );
}
