import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/history/data/ride_history_repositories.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 3B (ANSWERS 21:59, item 4): a slow and a broken connection under Ride
/// history, through the real ApiClient: 3 s, 20 s (past the 15 s limit), an
/// answer cut in the middle, a 500, then a good answer. Nothing hangs, the
/// page says what is wrong with its own words, and Try again brings it back.
enum _Shape { slow3, slow20, cut, error500, good }

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('en');
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final trip = {
    'tripId': 'trip_1',
    'status': 'completed',
    'fare': {'amountMinor': 12500, 'currency': 'SEK'},
    'pickup': {'address': 'Sergels torg 1', 'lat': 59.33, 'lng': 18.06},
    'destination': {'address': 'Odenplan 2', 'lat': 59.34, 'lng': 18.05},
    'endedAt': '2026-12-20T10:00:00Z',
  };
  final good = jsonEncode({
    'items': [trip],
    'nextCursor': null,
  });

  for (final first in [_Shape.slow20, _Shape.cut, _Shape.error500]) {
    testWidgets('${first.name}, then good: says so, Try again brings it back', (
      tester,
    ) async {
      var shape = first;
      var reads = 0;
      final api = ApiClient(
        client: MockClient((request) async {
          reads++;
          switch (shape) {
            case _Shape.slow20:
              await Future<void>.delayed(const Duration(seconds: 20));
              return http.Response(good, 200);
            case _Shape.cut:
              return http.Response(good.substring(0, good.length ~/ 2), 200);
            case _Shape.error500:
              return http.Response('{"code":"internal"}', 500);
            case _Shape.slow3:
              await Future<void>.delayed(const Duration(seconds: 3));
              return http.Response(good, 200);
            case _Shape.good:
              return http.Response(good, 200);
          }
        }),
      );
      final repo = ApiRideHistoryRepository(api: api);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: RideHistory(
            initialTab: 1,
            reservations: ReservationController(
              store: LocalReservationRepository(
                storage: MemoryReservationStorage(),
              ),
            ),
            onDemandPageReader: (cursor) =>
                repo.loadOnDemandPage(cursor: cursor),
          ),
        ),
      );
      // Up to 70 s of the page's clock: the 15 s limit twice (a GET is
      // asked once more on a timeout) and more.
      for (var i = 0; i < 70; i++) {
        await tester.pump(const Duration(seconds: 1));
        if (find.text(L10n.current.historyLoadFailed).evaluate().isNotEmpty) {
          break;
        }
      }
      expect(
        find.text(L10n.current.historyLoadFailed),
        findsOneWidget,
        reason: 'the page says it could not load',
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final readsBefore = reads;
      shape = _Shape.good;
      await tester.tap(find.text(L10n.current.retry).last);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.textContaining('Odenplan'), findsWidgets);
      expect(reads, readsBefore + 1, reason: 'one read for one tap');
      // The fake server's late answers (20 s) run out before the test ends.
      await tester.pump(const Duration(seconds: 25));
    });
  }

  testWidgets('slow (3 s): waits, then shows the ride; one read', (
    tester,
  ) async {
    var reads = 0;
    final api = ApiClient(
      client: MockClient((request) async {
        reads++;
        await Future<void>.delayed(const Duration(seconds: 3));
        return http.Response(good, 200);
      }),
    );
    final repo = ApiRideHistoryRepository(api: api);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: RideHistory(
          initialTab: 1,
          reservations: ReservationController(
            store: LocalReservationRepository(
              storage: MemoryReservationStorage(),
            ),
          ),
          onDemandPageReader: (cursor) => repo.loadOnDemandPage(cursor: cursor),
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.textContaining('Odenplan'), findsWidgets);
    expect(reads, 1);
  });
}
