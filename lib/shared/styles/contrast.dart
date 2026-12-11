import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// Contract 0.18.208 `contract.json#categoryBadge`: the default badge
/// colour when the admin's is missing or not a valid `#RRGGBB`.
const kBadgeDefaultColour = Color(0xFF2563EB);

/// Dark ink is pure black (Fable round 3, fix 1), light ink is white.
const kBadgeInkDark = Color(0xFF000000);
const kBadgeInkLight = Color(0xFFFFFFFF);

final _hex = RegExp(r'^#[0-9A-Fa-f]{6}$');

/// The colour of a `#RRGGBB` string; the default blue for null or a bad
/// value.
Color badgeColourOf(String? hex) {
  final clean = hex?.trim();
  if (clean == null || !_hex.hasMatch(clean)) return kBadgeDefaultColour;
  return Color(0xFF000000 | int.parse(clean.substring(1), radix: 16));
}

double _channel(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

/// WCAG 2 relative luminance of [colour] (alpha ignored).
double relativeLuminance(Color colour) =>
    0.2126 * _channel(colour.r) +
    0.7152 * _channel(colour.g) +
    0.0722 * _channel(colour.b);

/// WCAG 2 contrast ratio of [a] and [b], 1 to 21.
double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// The badge word's colour on [badge]: white or #000000, whichever has
/// the higher contrast (always >= 4.5:1 for an opaque colour).
Color badgeInkFor(Color badge) =>
    contrastRatio(badge, kBadgeInkLight) >= contrastRatio(badge, kBadgeInkDark)
    ? kBadgeInkLight
    : kBadgeInkDark;

/// Fable round 3, fix 2: a badge whose colour has less than 3:1 against
/// the [tile] behind it gets a 1 pt outline in its ink colour.
bool badgeNeedsOutline(Color badge, {Color tile = kBadgeInkLight}) =>
    contrastRatio(badge, tile) < 3;
