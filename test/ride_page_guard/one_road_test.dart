import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// T20 (3) (owner 27 Dec; Rules plan/reports/OLD-DESIGN-PROOF-FABLE-
/// 2026-12-27.md, job R-1): ONE road to the ride page. Only
/// lib/features/active_ride/presentation/ride_page_road.dart builds it; the
/// live road, the reopen road and the booked road all go through it. The
/// older trip panel is never built (T20 (1)).
const _road = 'lib/features/active_ride/presentation/ride_page_road.dart';
const _panel = 'lib/features/active_ride/presentation/rider_in_trip_panel.dart';
const _roads = {
  'live': 'lib/features/finding_driver/presentation/finding_drivers.dart',
  'reopen':
      'lib/features/ride_booking/application/ride_restore_coordinator.dart',
  'booked': 'lib/features/reservations/presentation/reservation_live_ride.dart',
};

/// Code only: comments and doc comments do not build anything.
String _code(String text) => text
    .split('\n')
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

/// Where [pattern] is called in [sources], as "path:line".
List<String> _calls(Map<String, String> sources, RegExp pattern) => [
  for (final MapEntry(key: path, value: text) in sources.entries)
    for (final (i, line) in _code(text).split('\n').indexed)
      if (pattern.hasMatch(line)) '$path:${i + 1}',
];

void main() {
  // The sources, read once as data (as test/l10n/english_only_text_test.dart).
  final sources = <String, String>{
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart') &&
          !file.path.contains('/generated/') &&
          !file.path.endsWith('.g.dart'))
        file.path.replaceAll(r'\', '/'): file.readAsStringSync(),
  };

  test('only ride_page_road.dart builds the ride page', () {
    expect(sources.length, greaterThan(300));
    // `const WaitingForDriver({` is the widget's own constructor.
    final built = _calls(sources, RegExp(r'\bWaitingForDriver\((?!\{)'));
    expect(built, isNotEmpty);
    expect(
      built.every((at) => at.startsWith('$_road:')),
      isTrue,
      reason: 'The ride page is built outside the one road: $built',
    );
  });

  test('the live, reopen and booked roads take the one road', () {
    for (final MapEntry(key: name, value: path) in _roads.entries) {
      expect(sources[path], isNotNull, reason: name);
      expect(
        _code(sources[path]!),
        contains('RidePageRoad.'),
        reason: '$name road ($path)',
      );
    }
  });

  test('the older trip panel is never built (T20 (1))', () {
    final built = _calls(sources, RegExp(r'\bRiderInTripPanel\((?!\{)'));
    expect(
      built.where((at) => !at.startsWith('$_panel:')),
      isEmpty,
      reason: 'RiderInTripPanel is built: $built',
    );
  });
}
