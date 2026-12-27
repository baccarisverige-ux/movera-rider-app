import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Loads every drawing on the screen before a picture is taken: an SVG is
/// read outside the test's own clock.
Future<void> precacheDrawings(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final asset in [
      for (final s in RiderSticker.values) s.asset,
      for (final p in RiderPicture.values) p.asset,
    ]) {
      final loader = SvgAssetLoader(asset);
      await svg.cache.putIfAbsent(
        loader.cacheKey(null),
        () => loader.loadBytes(null),
      );
    }
  });
  await tester.pump();
}

void phone(WidgetTester tester, {double width = 402, double height = 874}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The colour painted at a point of the last frame (1 pixel per point).
Future<Color Function(double x, double y)> paintedPixels(
  WidgetTester tester,
) async {
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  late ByteData data;
  late int width;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & view.size);
    width = image.width;
    data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    image.dispose();
  });
  return (x, y) {
    final at = (y.floor() * width + x.floor()) * 4;
    return Color.fromARGB(
      data.getUint8(at + 3),
      data.getUint8(at),
      data.getUint8(at + 1),
      data.getUint8(at + 2),
    );
  };
}

/// The page's own blue at [y] on a phone with a bar of [inset] (owner
/// 2026-12-24, "THE BLUE, FINAL RULE"): full to inset - 9, white at + 56.
Color topBlueAt(double y, double inset) {
  final full = inset > 9 ? inset - 9 : 0.0;
  final t = ((y + .5 - full) / (inset + 56 - full)).clamp(0.0, 1.0);
  return Color.lerp(const Color(0xFFFCFEFF), Colors.white, t)!;
}

/// The very light blue at the top of a sheet that has it (owner 2026-12-24):
/// FCFDFF at the edge, FCFEFF at 30, white at 140 (T14, 2026-12-27).
Color sheetTopBlueAt(double y) =>
    _sheetTopAt(y, const Color(0xFFFCFDFF), const Color(0xFFFCFEFF));

/// Rider Home's own sheet, lighter (owner 2026-12-26): FAFCFF at the edge.
Color homeSheetTopBlueAt(double y) =>
    _sheetTopAt(y, const Color(0xFFFAFCFF), const Color(0xFFFCFDFF));

Color _sheetTopAt(double y, Color edge, Color at30) => y + .5 < 30
    ? Color.lerp(edge, at30, (y + .5) / 30)!
    : Color.lerp(at30, Colors.white, ((y + .5 - 30) / 110).clamp(0.0, 1.0))!;

Matcher isPaint(Color want, {double within = 1.5}) => predicate<Color>((got) {
  bool near(double a, double b) => (a - b).abs() * 255 <= within;
  return near(got.r, want.r) && near(got.g, want.g) && near(got.b, want.b);
}, 'the colour $want');
