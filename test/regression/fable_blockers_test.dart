// Fable rounds 1-5 (route-eta-2026-12-01): every rider BLOCKER has a named
// regression test. This index fails if one is renamed or deleted, so a
// blocker never loses its guard silently; the behaviour is asserted in the
// named test itself (each failed before its fix).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _stream = 'test/active_ride/leg_route_stream_171_test.dart';
const _draw = 'test/active_ride/leg_route_draw_171_test.dart';

const _blockers = <(String, String, String)>[
  (
    'R1-1 Set pickup showed a constant ETA',
    'test/route_eta/pickup_eta_quote_test.dart',
    'no driver online (null): no pickup minutes, never a constant',
  ),
  (
    'R1-2 on-trip arrive-by used a client estimate',
    'test/active_ride/g26_planned_arrival_test.dart',
    'in trip without a live ETA: the planned arrival time (server)',
  ),
  (
    'R1-3 scheduled drop-off = pickup + a constant',
    'test/ride/scheduled_select_ride_times_test.dart',
    'no server pickup time: no minutes ETA at all',
  ),
  (
    'R2 2-point stored lines must never be a leg',
    _stream,
    'a legRoute with fewer than 2 points or a bad string is ignored',
  ),
  (
    'R2 legVersion only counts after a read brought it',
    _stream,
    'a newer eta.legVersion re-reads the trip once and takes its leg',
  ),
  (
    'R3 a 404 on a leg re-read ended the ride',
    _stream,
    '404s on the leg re-reads never end the ride',
  ),
  (
    'R4 leg key absent on a READ drops the old leg',
    _stream,
    'a re-read with the leg key absent drops the old leg',
  ),
  (
    'R4 failed re-reads flashed the banner',
    _stream,
    'failed leg re-reads never flash the connection banner',
  ),
  (
    'R4 stale ETA minutes on map pins',
    _draw,
    'a stale ETA: no time pin on the pickup',
  ),
  (
    'R5 the line vanished after any trip event',
    _stream,
    'a trip_projection event without leg keeps the road line',
  ),
  (
    'R5 slow retry ran forever (newer version)',
    _stream,
    'a read with a newer leg version stops the retries',
  ),
  (
    'R5 slow retry ran forever (searching)',
    _stream,
    'searching clears the wanted leg version (no endless retry)',
  ),
  (
    'R6 a retry ran on at the pickup',
    _stream,
    'arrived clears the wanted leg version (no retry at the pickup)',
  ),
  (
    'E2E whole trip scenario',
    _stream,
    'e2e trip scenario: the road line stays drawn after every event',
  ),
];

void main() {
  for (final (blocker, file, title) in _blockers) {
    test(blocker, () {
      final src = File(file).readAsStringSync();
      // The title as a test name (in quotes), not a comment that mentions it.
      final at = src.indexOf("'$title") + 1;
      expect(at, greaterThan(0), reason: '$file must keep: $title');
      // Fable round 6: the named test runs (no skip) and asserts something.
      final start = src.lastIndexOf(RegExp(r'\b(test|testWidgets)\('), at);
      expect(start, greaterThan(-1), reason: '$title: a test(...)');
      final opener = src.substring(start, at);
      expect(
        opener,
        matches(RegExp(r"^(test|testWidgets)\(\s*'?$")),
        reason: '$title: plain test, not a skip/todo',
      );
      final rest = src.substring(at);
      final next = rest.indexOf(RegExp(r'\n\s*(test|testWidgets|group)\('));
      final body = next == -1 ? rest : rest.substring(0, next);
      expect(body.contains('skip:'), isFalse, reason: '$title: not skipped');
      expect(
        RegExp(r'\bexpect\(').hasMatch(body),
        isTrue,
        reason: '$title: at least 1 expect',
      );
    });
  }
}
