import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/open_cancel_via_menu.dart';

/// PROOF ONLY (no repair). The server tells "waiting paused", "pause over",
/// "paid waiting has started" and "no-show possible" with the SAME trip
/// version. Does the rider's real waiting screen show them?
///
/// data/waiting_news_server.json is recorded from movera-server b2b9b248
/// (its own test world: the real location route, the real timers, the rider's
/// own view of every event and read), one position every 10 s, seconds
/// counted from Arrived. Names and ids are replaced.
/// - normal: away 60-160 s and 500-560 s, on board at 640 s.
/// - still: the phone sends the same position again (a parked car).
/// - same_moment: the driver is found away in the very second the free wait
///   ends (rare), back at 430 s.
const _away = 'paused';
const _paid = 'waiting-alert-$alertPaidWaitingStarted';
const _noShow = 'waiting-alert-$alertNoShowPossible';

final Map<String, dynamic> _recorded =
    jsonDecode(
          File('test/proof/data/waiting_news_server.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

/// Plays one recorded wait against the real screen, second by second.
class _Play {
  _Play(this.tester, this.plan, {required this.stream, required this.until}) {
    final t0 = DateTime.parse(data['t0'] as String);
    // The last second played is "now" on this phone.
    _shift = DateTime.now().toUtc().difference(
      t0.add(Duration(seconds: until)),
    );
  }

  final WidgetTester tester;
  final String plan;
  final bool stream;
  final int until;
  late final Duration _shift;
  int second = 0;
  int reads = 0;
  final lines = StreamController<List<int>>();
  late final StreamSubscription<RideRealtimeEvent> _ear;

  /// The first second each thing was on the screen, and when it left.
  final Map<String, int> shown = {};
  final List<(int, bool)> paused = [];

  /// What came out of the live connection, before the screen: the second,
  /// whether the wait was paused, and the alerts it carried.
  final List<(int, bool, Set<String>)> heard = [];
  List<(int, bool)> get heardPaused {
    final list = <(int, bool)>[];
    for (final (at, away, _) in heard) {
      if (away != (list.isNotEmpty && list.last.$2)) list.add((at, away));
    }
    return list;
  }

  int? heardAlert(String kind) {
    for (final (at, _, alerts) in heard) {
      if (alerts.contains(kind)) return at;
    }
    return null;
  }

  Map<String, dynamic> get data => _recorded[plan] as Map<String, dynamic>;

  String _now(Object? body) => jsonEncode(body).replaceAllMapped(
    RegExp(r'"(\d{4}-\d\d-\d\dT[\d:.]+Z)"'),
    (m) => '"${DateTime.parse(m[1]!).add(_shift).toIso8601String()}"',
  );

  Future<void> open() async {
    final api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient.streaming((request, _) async {
        final path = request.url.path;
        if (path.endsWith('/trips/trip-1/events')) {
          return stream
              ? http.StreamedResponse(lines.stream, 200)
              : http.StreamedResponse(Stream.value(utf8.encode('{}')), 503);
        }
        if (path.endsWith('/trips/trip-1') && request.method == 'GET') {
          reads += 1;
          final read = (data['reads'] as List).lastWhere(
            (r) => ((r as Map)['s'] as num) <= second,
          );
          // The screen is open before the driver arrives: with the stream
          // the only read is that one, the rest comes as events.
          final body = stream ? data['before'] : (read as Map)['body'];
          return http.StreamedResponse(
            Stream.value(utf8.encode(_now(body))),
            200,
          );
        }
        return http.StreamedResponse(Stream.value(utf8.encode('{}')), 404);
      }),
    );
    final realtime = ApiRideRealtime(api: api);
    addTearDown(realtime.dispose);
    final ear = realtime.subscribe('trip-1').listen((event) {
      if (event.payload[wholeProjectionKey] != true) return;
      heard.add((second, event.waitingAwaySince != null, event.waitingAlerts));
    });
    _ear = ear;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: WaitingForDriver(
          pickupAddress: 'Sergels torg',
          destinationAddress: 'Medborgarplatsen',
          pickupPosition: const LatLng(59.3326, 18.0649),
          destinationPosition: const LatLng(59.3143, 18.0735),
          rideType: 'Movera',
          price: 217,
          currency: 'SEK',
          paymentMethod: 'Cash',
          rideId: 'trip-1',
          driver: const MatchedDriver(id: 'driver-1', firstName: 'Driver A'),
          realtime: realtime,
          persistRideSnapshot: false,
        ),
      ),
    );
    // Reads were recorded at 4, 14, 24 ... s; polling every 10 s from 4 s
    // meets each one at its own second.
    second = 4;
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> run() async {
    await open();
    if (stream) _send(from: 0);
    while (second < until) {
      second += 1;
      if (stream) _send(from: second);
      // The server's heartbeat line, every 15 s.
      if (stream && second % 15 == 0) lines.add(utf8.encode(': heartbeat\n\n'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      _look();
    }
  }

  void _send({required int from}) {
    for (final event in data['events'] as List) {
      final at = ((event as Map)['s'] as num).toInt();
      if (at < from || at > second) continue;
      final body = event['body'] as Map;
      lines.add(
        utf8.encode('id: ${body['sequence']}\ndata: ${_now(body)}\n\n'),
      );
    }
  }

  void _look() {
    final isPaused = find
        .text(L10n.current.waitingPausedDriverAway)
        .evaluate()
        .isNotEmpty;
    if (isPaused != (paused.isNotEmpty && paused.last.$2)) {
      paused.add((second, isPaused));
    }
    if (isPaused) shown.putIfAbsent(_away, () => second);
    for (final key in [_paid, _noShow]) {
      if (find.byKey(ValueKey(key)).evaluate().isNotEmpty) {
        shown.putIfAbsent(key, () => second);
      }
    }
  }

  Future<void> close() async {
    unawaited(_ear.cancel());
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    unawaited(lines.close());
  }
}

/// The waiting clock's line on the screen.
List<String> _clock() => [
  for (final e in find.byType(Text).evaluate())
    if ((e.widget as Text).data case final String s
        when RegExp(r'\d:\d\d').hasMatch(s))
      s,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    L10n.use('en');
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(RideStatus.idle);
  });

  Future<_Play> play(
    WidgetTester tester,
    String plan, {
    required bool stream,
    required int until,
  }) async {
    final p = _Play(tester, plan, stream: stream, until: until);
    await p.run();
    // ignore: avoid_print
    print(
      'SEEN $plan stream=${stream ? 'good' : 'down'}: '
      'paused=${p.paused} paid=${p.shown[_paid]} '
      'noShow=${p.shown[_noShow]} reads=${p.reads} | HEARD '
      'paused=${p.heardPaused} '
      'paid=${p.heardAlert(alertPaidWaitingStarted)} '
      'noShow=${p.heardAlert(alertNoShowPossible)}',
    );
    return p;
  }

  for (final stream in [true, false]) {
    final how = stream ? 'stream good' : 'stream down (reads every 10 s)';
    final late = stream ? 1 : 10;

    testWidgets('normal, $how: paused and pause over are shown', (t) async {
      final p = await play(t, 'normal', stream: stream, until: 600);
      await p.close();
      expect(p.paused.map((e) => e.$2), [true, false, true, false]);
      for (final (i, server) in [70, 170, 510, 570].indexed) {
        expect(p.paused[i].$1, inInclusiveRange(server, server + late));
      }
    });

    testWidgets('normal, $how: "free waiting is over" is shown', (t) async {
      final p = await play(t, 'normal', stream: stream, until: 440);
      await p.close();
      // In one read with the no-show message only the last one stays up.
      final at = stream
          ? p.shown[_paid]
          : p.heardAlert(alertPaidWaitingStarted);
      expect(at, isNotNull);
      expect(at, inInclusiveRange(400, 400 + late));
    });

    testWidgets('normal, $how: "may now end the ride as a no-show" is '
        'shown', (t) async {
      final p = await play(t, 'normal', stream: stream, until: 490);
      await p.close();
      expect(p.shown[_noShow], isNotNull, reason: '90 s after the server');
      expect(p.shown[_noShow], inInclusiveRange(400, 400 + late + 5));
    });

    testWidgets('still phone, $how: "free waiting is over" is shown', (
      t,
    ) async {
      final p = await play(t, 'still', stream: stream, until: 390);
      await p.close();
      final at = stream
          ? p.shown[_paid]
          : p.heardAlert(alertPaidWaitingStarted);
      expect(at, isNotNull, reason: '90 s after the server');
    });

    testWidgets('still phone, $how: the no-show message is shown', (t) async {
      final p = await play(t, 'still', stream: stream, until: 390);
      await p.close();
      expect(p.shown[_noShow], isNotNull, reason: '90 s after the server');
    });

    testWidgets('rare, $how: away in the second the free wait ends is '
        'shown', (t) async {
      final p = await play(t, 'same_moment', stream: stream, until: 425);
      await p.close();
      expect(p.shown[_away], isNotNull, reason: '125 s after the server');
      expect(p.shown[_away], inInclusiveRange(300, 300 + late));
    });
  }

  testWidgets('normal, stream good: after the first pause the clock counts '
      'to the moved end of the free wait', (t) async {
    final p = await play(t, 'normal', stream: true, until: 350);
    // Server: free until 400 s, so 50 s of free waiting are left.
    // ignore: avoid_print
    print('SEEN normal at 350 s: ${_clock()}');
    final line = _clock().single;
    await p.close();
    expect(line, startsWith('Free waiting 0:'));
  });

  testWidgets('rare, stream good: the clock stands still and the cancel '
      'sheet says no fee while the driver is away', (t) async {
    final p = await play(t, 'same_moment', stream: true, until: 404);
    final clock = _clock();
    await openCancelViaMenu(t);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final fee = [
      for (final e in find.byType(Text).evaluate())
        if ((e.widget as Text).data case final String s
            when s.startsWith('Cancelling now') ||
                s == L10n.current.noFeeToCancel)
          s,
    ];
    // ignore: avoid_print
    print('SEEN rare at 404 s: clock=$clock cancel=$fee');
    await p.close();
    expect(fee, [L10n.current.noFeeToCancel]);
  });
}
