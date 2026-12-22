// Plan job 18: over a high sheet the map box stands up, and the route fit
// counts that in. The route must rest at the same place and zoom on the
// screen as with the box that stood still (before this job).
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:movera_rider/core/maps/fit_in_rect.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';

double _y(double latitude) {
  final r = latitude * math.pi / 180;
  return (1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2;
}

void main() {
  const points = [GeoPoint(59.33, 18.05), GeoPoint(59.36, 18.10)];

  for (final h in [700.0, 844.0, 932.0]) {
    for (final part in [0.2, 0.34, 0.5, 0.602, 0.75]) {
      test('screen $h, sheet ${(part * 100).round()} %', () {
        final sheet = h * part;
        const top = 103.0;
        ({double scale, List<Offset> at}) onScreen(double lift) {
          final box = viewportBoundsFor(
            points: points,
            viewport: Size(390, h),
            covered: EdgeInsets.only(top: top + lift, bottom: sheet - lift),
            markerRoom: const EdgeInsets.fromLTRB(65, 80, 65, 6),
          );
          final north = _y(box.northeast.latitude);
          final scale = h / (_y(box.southwest.latitude) - north);
          return (
            scale: scale,
            at: [
              for (final p in points)
                Offset(
                  (p.longitude - box.southwest.longitude) / 360 * scale,
                  (_y(p.latitude) - north) * scale - lift,
                ),
            ],
          );
        }

        final before = onScreen(0);
        final now = onScreen(LogoOverSheet.lift(sheet, h));
        expect(now.scale / before.scale, closeTo(1, 1e-6), reason: 'zoom');
        for (var i = 0; i < points.length; i++) {
          expect(now.at[i].dx, closeTo(before.at[i].dx, 0.01));
          expect(now.at[i].dy, closeTo(before.at[i].dy, 0.01));
        }
      });
    }
  }
}
