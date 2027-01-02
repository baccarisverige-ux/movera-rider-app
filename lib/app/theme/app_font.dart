import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Owner 2026-12-21 (decisions/session-2026-12-21-payment-font.md): the
/// whole rider app uses Inter, with tight bold titles. Sizes, weights and
/// colours stay exactly as each screen sets them; only the family changes,
/// and bold (w700+) text without its own spacing gets a tight letter spacing.
/// Inter, bundled in pubspec.yaml (assets/fonts/inter): no download, works
/// offline and on the web.
const String moveraFontFamily = 'Inter';

/// Inter's display cut, narrower for larger words (owner 2027-01-02, "New
/// rider design", Saved Places). In weights 400 and 600 only; a letter it
/// does not have comes from Inter.
TextStyle moveraDisplayFont({
  required double fontSize,
  required double line,
  required Color color,
  FontWeight fontWeight = FontWeight.w400,
  double letterSpacing = 0,
}) => TextStyle(
  fontFamily: 'Inter Display',
  fontFamilyFallback: const [moveraFontFamily],
  fontSize: fontSize,
  height: line / fontSize,
  leadingDistribution: TextLeadingDistribution.even,
  fontWeight: fontWeight,
  letterSpacing: letterSpacing,
  color: color,
);

TextStyle moveraFont({
  TextStyle? textStyle,
  Color? color,
  Color? backgroundColor,
  double? fontSize,
  FontWeight? fontWeight,
  FontStyle? fontStyle,
  double? letterSpacing,
  double? wordSpacing,
  TextBaseline? textBaseline,
  double? height,
  Locale? locale,
  Paint? foreground,
  Paint? background,
  List<ui.Shadow>? shadows,
  List<ui.FontFeature>? fontFeatures,
  TextDecoration? decoration,
  Color? decorationColor,
  TextDecorationStyle? decorationStyle,
  double? decorationThickness,
}) {
  final weight = fontWeight ?? textStyle?.fontWeight;
  final size = fontSize ?? textStyle?.fontSize;
  return (textStyle ?? const TextStyle()).copyWith(
    fontFamily: moveraFontFamily,
    color: color,
    backgroundColor: backgroundColor,
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    letterSpacing:
        letterSpacing ??
        textStyle?.letterSpacing ??
        moveraTightSpacing(size, weight),
    wordSpacing: wordSpacing,
    textBaseline: textBaseline,
    height: height,
    locale: locale,
    foreground: foreground,
    background: background,
    shadows: shadows,
    fontFeatures: fontFeatures,
    decoration: decoration,
    decorationColor: decorationColor,
    decorationStyle: decorationStyle,
    decorationThickness: decorationThickness,
  );
}

/// Tight spacing for bold titles: about -0.03 em for big titles (28 pt ->
/// -0.8), -0.025 em for section titles (18-20 pt -> -0.5) and -0.02 em for
/// smaller bold text (15-17 pt -> -0.3). Body text (below w700, or below
/// 15 pt) keeps normal spacing (null).
double? moveraTightSpacing(double? size, FontWeight? weight) {
  if (size == null || weight == null) return null;
  if (weight.value < FontWeight.w700.value) return null;
  if (size >= 24) return -(size * 0.0286);
  if (size >= 18) return -(size * 0.026);
  if (size >= 15) return -(size * 0.019);
  return null;
}
