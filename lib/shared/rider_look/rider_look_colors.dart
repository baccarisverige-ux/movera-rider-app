import 'package:flutter/material.dart';

/// The colours of the rider look the owner approved on 2026-12-24
/// (Rules repo, plan/pictures/rider-account/APPROVED.md). Measures in the
/// kit are the pictures' pixels divided by 3.
abstract final class RiderLook {
  /// The blue at the very top of a page or sheet; it fades to white.
  static const sky = Color(0xFFEAF3FE);

  /// What the blue of a fixed top (the page slides under it) fades to.
  static const fixedSkyEnd = Color(0xFFFAFCFF);

  /// The menu page's own blue, and what it fades to at 70 %.
  static const menuSky = Color(0xFFE6F1FE);
  static const menuSkyEnd = Color(0xFFF6FAFF);

  static const ink = Color(0xFF1B1C20);

  /// Grey text on a grey card and under a page title.
  static const muted = Color(0xFF676C77);
  static const pageSubtitle = Color(0xFF4F5866);

  /// Grey text on the blue of a sheet.
  static const sheetSubtitle = Color(0xFF5B616D);

  /// A heading over a group of rows, and an unchosen segment.
  static const heading = Color(0xFF5B5F68);

  static const card = Color(0xFFF1F2F7);
  static const cardLine = Color(0xFFDFE2E9);
  static const line = Color(0xFFE1E3E8);

  /// The chosen card's line, and the blue of the drawings.
  static const blue = Color(0xFF5AB2FF);

  /// Blue text, and the light blue behind it.
  static const blueText = Color(0xFF1F6FD6);
  static const blueFill = Color(0xFFE3F0FE);

  /// The big card's blue button.
  static const blueButton = Color(0xFF058CFF);

  static const handle = Color(0xFFA9C3E0);
  static const slate = Color(0xFF465F78);

  static const cardRadius = 12.0;
  static const chosenRadius = 13.0;
  static const sheetRadius = 21.0;

  /// The space left and right of the cards.
  static const side = 16.0;
}
