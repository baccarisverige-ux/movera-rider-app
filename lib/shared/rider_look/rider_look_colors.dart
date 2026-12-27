import 'package:flutter/material.dart';

/// The colours of the rider look the owner approved on 2026-12-24
/// (Rules repo, plan/pictures/rider-account/APPROVED.md). Measures in the
/// kit are the pictures' pixels divided by 3.
abstract final class RiderLook {
  /// The light blue at the very top of a page, and only there (owner
  /// 2026-12-24, "THE BLUE, FINAL RULE"): every page is white below it.
  /// How far it goes stands in [RiderSky.top].
  /// Owner 2026-12-27 (T14, "All blue in app that left make it so light"):
  /// 75 % closer to white than F4F9FF.
  static const sky = Color(0xFFFCFEFF);

  /// The very light top of the Saved Places page (T15, owner,
  /// APPROVED-saved-places.png: 252 253 254 at the top edge).
  static const lightSky = Color(0xFFFCFDFE);

  /// What the blue of a fixed top (the page slides under it) fades to.
  static const fixedSkyEnd = Colors.white;

  /// The edge of a sheet with the very light blue at its top
  /// ([RiderSky.sheetTop]). T14: 75 % closer to white than F1F7FF.
  static const sheetTopSky = Color(0xFFFCFDFF);

  /// Rider Home's own, lighter sheet (owner 2026-12-26): its edge, and at 30.
  static const homeSheetTopSky = Colors.white;
  static const homeSheetSky = Colors.white;

  /// The ground of a sheet over the map: white, no blue.
  static const sheetGround = Colors.white;

  /// The menu page's own blue, and what it fades to at 70 %.
  /// T14: each 75 % closer to white than E6F1FE and F6FAFF.
  static const menuSky = Color(0xFFF9FCFF);
  static const menuSkyEnd = Color(0xFFFDFEFF);

  static const ink = Color(0xFF1B1C20);

  /// Grey text on a grey card and under a page title.
  static const muted = Color(0xFF676C77);
  static const pageSubtitle = Color(0xFF4F5866);

  /// Grey text on a sheet.
  static const sheetSubtitle = Color(0xFF5B616D);

  /// A heading over a group of rows, and an unchosen segment.
  static const heading = Color(0xFF5B5F68);

  static const card = Color(0xFFF1F2F7);

  /// The very light grey of the boxes on rider Home, Wallet & Payments, Rides
  /// and Account, and only theirs, with its thin line (owner 2026-12-27,
  /// APPROVED-home-2 and rider-same-look). "Later" and the ground of Home's
  /// pin have the grey without the line.
  ///
  /// T12 (owner, mock-payment-lighter-grey.png): 248 248 251 on every rider
  /// screen, the card fill only (it was 250 250 251).
  static const clearCard = Color(0xFFF8F8FB);

  /// The grey the cards had before T12, kept where it is not a card: the
  /// tab tracks (Wallet & Payments, Rides) and the ground of Home's pin.
  static const clearGround = Color(0xFFFAFAFB);
  static const clearBoxLine = Color(0xFFE8E9EC);
  static const clearLine = Border.fromBorderSide(
    BorderSide(color: clearBoxLine, width: .7),
  );

  /// The clean edge of a white pill on white (owner 2026-12-27): "Where to?"
  /// and the bottom bar. One thin even line, drawn inside the edge, and one
  /// small soft shadow.
  static const barLine = Color(0xFFDEE0E6);
  static const barLineWidth = .7;
  static const barShadow = [
    BoxShadow(
      color: Color(0x17323C55),
      blurRadius: 4.5,
      spreadRadius: -.5,
      offset: Offset(0, 3),
    ),
  ];

  /// The thin line round the track of a page's tabs, and round the white pill
  /// in it, with almost no shadow (owner 2026-12-27).
  static const clearTrackLine = [
    BoxShadow(color: clearBoxLine, spreadRadius: .7),
  ];
  static const clearPillLine = [
    BoxShadow(color: Color(0x0F323C55), blurRadius: 1.75, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x2B323C55), spreadRadius: .7),
  ];

  /// The line between rows inside a grey card.
  static const cardLine = Color(0xFFDFE2E9);

  /// The line between rows on white.
  static const line = Color(0xFFE6E8EC);

  /// Clean on all screens (owner 2026-12-24): thin light grey frames, never
  /// blue. Round a white card, and round a field.
  static const cardFrame = Color(0xFFE6E8EC);
  static const fieldFrame = Color(0xFFDDE1E8);

  /// The empty part of a progress bar.
  static const track = Color(0xFFE6E8EC);

  /// A round or pill button on white (share, "+ Stop", "..."); white on
  /// white would disappear.
  static const softButton = card;

  /// Neutral shadows: under a card or field, and round a sheet.
  static const cardShadow = Color(0x24282C38);
  static const sheetShadow = Color(0x24282C38);

  /// The blue of the drawings, the progress bars and the switches.
  static const blue = Color(0xFF5AB2FF);

  /// Blue text, and the light blue behind it.
  static const blueText = Color(0xFF1F6FD6);

  /// Small blue words on a light grey or light blue ground: a touch darker,
  /// so that they keep 4.5:1 (blueText has 4.37 on the grey).
  static const blueTextOnGrey = Color(0xFF1B67C9);
  static const blueFill = Color(0xFFE3F0FE);

  /// The big card's blue button.
  static const blueButton = Color(0xFF058CFF);

  /// The grabber of a sheet.
  static const handle = Color(0xFFD5D8DF);
  static const slate = Color(0xFF465F78);

  static const cardRadius = 12.0;
  static const chosenRadius = 13.0;
  static const sheetRadius = 21.0;

  /// The space left and right of the cards.
  static const side = 16.0;
}
