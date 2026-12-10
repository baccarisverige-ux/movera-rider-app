// Owner (TestFlight check after 92): the map's route-end cards, white with
// a small grey label over the time, or the label alone (no time). Written
// as real-font PNGs to real_font/ for the owner.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart';

import '../ride_selection/real_fonts.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  for (final (name, pickup, title, time) in const [
    ('pickup_6min', true, 'Pickup', '6 min'),
    ('dropoff_1233', false, 'Drop-off', '12:33'),
    ('pickup_label_only', true, 'Pickup', null),
    ('dropoff_label_only', false, 'Drop-off', null),
  ]) {
    testWidgets('map card $name: drawn, label over time', (tester) async {
      final bytes = await tester.runAsync(
        () => RouteTimeCard.pngBytes(pickup: pickup, title: title, time: time),
      );
      expect(bytes, isNotNull);
      expect(bytes!.length, greaterThan(500));
      if (Platform.environment['WRITE_MAP_CARDS'] == '1') {
        File(
          'test/screenshots/real_font/map_card_$name.png',
        ).writeAsBytesSync(bytes);
      }
    });
  }
}
