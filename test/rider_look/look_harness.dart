import 'package:flutter/material.dart';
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
