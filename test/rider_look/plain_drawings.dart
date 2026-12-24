import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

import 'look_harness.dart';

/// [precacheDrawings] and the drawings of the plain sheets and pages.
Future<void> precachePlainDrawings(WidgetTester tester) async {
  await precacheDrawings(tester);
  await tester.runAsync(() async {
    for (final d in RiderPlainDrawing.values) {
      final loader = SvgAssetLoader(d.asset);
      await svg.cache.putIfAbsent(
        loader.cacheKey(null),
        () => loader.loadBytes(null),
      );
    }
  });
  await tester.pump();
}
