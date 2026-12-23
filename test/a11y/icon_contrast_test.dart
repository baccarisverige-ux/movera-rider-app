import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

/// 3B (ANSWERS 20:57, rider 3): an icon drawn in a fixed colour on the
/// rider's white pages needs 3:1 against white (WCAG 1.4.11). The screens
/// being released (claude/testflight-designs-3: Home, search, pickup,
/// Choose a ride, searching, the trip sheets) are not read here. Each
/// exception says why.
const _notChecked = <String, String>{
  // On a dark badge, not on white.
  'lib/features/home/presentation/widgets/premium_route_location_badge.dart':
      'Home (released screen); white icon on a dark badge',
  'lib/features/home/presentation/widgets/home_recent_places.dart':
      'Home (released screen)',
  'lib/features/finding_driver/presentation/searching/drive_games/movera_race.dart':
      'the searching game (released screen); a drawing',
  'lib/features/ride_selection/presentation/ride_picture.dart':
      'Choose a ride (released screen)',
  'lib/features/finding_driver/presentation/cancel_look.dart':
      'cancel (released screen)',
  'lib/features/finding_driver/presentation/searching/searching_sheet_parts.dart':
      'searching (released screen)',
  // Rating stars: gold is the look; the only ambers the app has that pass
  // 3:1 are brown (0xFF9A6414, 0xFFB45309). A choice for L (REPORT-B).
  'lib/features/history/presentation/trip_details_parts.dart':
      'rating stars, for L',
  'lib/features/history/presentation/trip_receipt_screen.dart':
      'rating star beside the number, for L',
  'lib/features/ride_complete/presentation/give_review.dart':
      'rating stars, for L',
  'lib/features/reservations/presentation/upcoming_reservation.dart':
      'rating star beside the number, for L',
};

double _lum(int rgb) {
  double c(int v) {
    final x = v / 255;
    return x <= 0.03928
        ? x / 12.92
        : math.pow((x + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * c((rgb >> 16) & 0xFF) +
      0.7152 * c((rgb >> 8) & 0xFF) +
      0.0722 * c(rgb & 0xFF);
}

double _onWhite(int rgb) => 1.05 / (_lum(rgb) + 0.05);

void main() {
  test('every fixed icon colour on the rider pages is 3:1 on white', () {
    final icon = RegExp(
      r'Icon\(\s*[^;]{0,160}?color:\s*(?:const\s+)?Color\(0x[fF]{2}([0-9A-Fa-f]{6})\)',
      dotAll: true,
    );
    final faults = <String>[];
    for (final dir in ['lib/features', 'lib/shared']) {
      for (final f in Directory(dir).listSync(recursive: true)) {
        final path = f.path;
        if (!path.endsWith('.dart') || _notChecked.containsKey(path)) continue;
        final src = File(path).readAsStringSync();
        for (final m in icon.allMatches(src)) {
          final rgb = int.parse(m.group(1)!, radix: 16);
          final ratio = _onWhite(rgb);
          if (ratio < 3) {
            final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
            faults.add(
              '$path:$line 0xFF${m.group(1)} ${ratio.toStringAsFixed(2)}',
            );
          }
        }
      }
    }
    expect(faults, isEmpty, reason: faults.join('\n'));
  });
}
