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
import 'package:movera_rider/features/active_ride/application/active_ride_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:movera_rider/core/contracts/server_clock.dart';

/// Plays a recorded wait (data/waiting_news_server.json) on the real screen.
const awayShown = 'paused';
const paidShown = 'waiting-alert-$alertPaidWaitingStarted';
const noShowShown = 'waiting-alert-$alertNoShowPossible';

final Map<String, dynamic> recordedWaits =
    jsonDecode(
          File('test/proof/data/waiting_news_server.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

/// Plays one recorded wait against the real screen, second by second.
class WaitingPlay {
  WaitingPlay(
    this.tester,
    this.plan, {
    required this.stream,
    required this.until,
    this.bare = false,
    this.phoneFast = Duration.zero,
    this.lang = 'en',
    this.closeArrived = true,
  }) {
    final t0 = DateTime.parse(data['t0'] as String);
    // The last second played is "now" on this phone.
    _shift =
        DateTime.now().toUtc().difference(t0.add(Duration(seconds: until))) -
        phoneFast;
  }

  final WidgetTester tester;
  final String plan;
  final bool stream;

  /// Constructed, not recorded: the positions and the ETA are taken out, so
  /// nothing but the wait itself differs between two events.
  final bool bare;
  bool get atStop => plan == 'stop';
  final int until;

  /// How far this phone's clock runs ahead of the server's.
  final Duration phoneFast;
  final String lang;

  /// The rider closes "Your driver is here" from 30 s on (it covers the place
  /// of the waiting messages).
  final bool closeArrived;
  late final Duration _shift;
  int second = 0;
  final _real = Stopwatch()..start();

  /// Real seconds the play itself took: the screen's clock runs on them.
  int get realSeconds => _real.elapsed.inSeconds;
  int reads = 0;
  late final ApiClient api;

  /// The ride a refused step brings (409), and a read after it; null: no
  /// step is refused.
  Map<String, dynamic>? refusal;
  final List<String> refused = [];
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

  Map<String, dynamic> get data => recordedWaits[plan] as Map<String, dynamic>;

  String _now(Object? body) => jsonEncode(body).replaceAllMapped(
    RegExp(r'"(\d{4}-\d\d-\d\dT[\d:.]+Z)"'),
    (m) => '"${DateTime.parse(m[1]!).add(_shift).toIso8601String()}"',
  );

  Future<void> open() async {
    L10n.use(lang);
    api = ApiClient(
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
          final body = stream && refusal == null
              ? data['before']
              : refusal ?? (read as Map)['body'];
          return http.StreamedResponse(
            Stream.value(utf8.encode(_now(body))),
            200,
            headers: {
              if (phoneFast != Duration.zero)
                'date': _httpDate(DateTime.now().toUtc().subtract(phoneFast)),
            },
          );
        }
        if (refusal != null) {
          refused.add('${request.method} $path');
          final answer = {
            'code': 'version_mismatch',
            'message': 'The trip changed.',
            'projection': refusal,
          };
          return http.StreamedResponse(
            Stream.value(utf8.encode(_now(answer))),
            409,
          );
        }
        return http.StreamedResponse(Stream.value(utf8.encode('{}')), 404);
      }),
    );
    final realtime = ApiRideRealtime(api: api);
    addTearDown(realtime.dispose);
    final ear = realtime.subscribe('trip-1').listen((event) {
      if (event.payload[wholeProjectionKey] != true) return;
      heard.add((
        second,
        event.waitingAwaySince != null || event.stopAway,
        event.waitingAlerts,
      ));
    });
    _ear = ear;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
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
          controller: ActiveRideController(api: api),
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
      await step();
    }
  }

  /// One second of the recording.
  Future<void> step() async {
    second += 1;
    if (stream) _send(from: second);
    // The server's heartbeat line, every 15 s.
    if (stream && second % 15 == 0) lines.add(utf8.encode(': heartbeat\n\n'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    if (closeArrived && second >= 30) await closeArrivedSheet();
    _look();
  }

  Future<void> closeArrivedSheet() async {
    final sheet = find.byType(DriverArrivedSheet);
    if (sheet.evaluate().isEmpty) return;
    Navigator.of(tester.element(sheet)).pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// One more event after the recorded ones, made from the last projection.
  void emit(Map<String, Object?> change, {int? sequence, int? version}) {
    final last =
        ((data['events'] as List).lastWhere(
                  (e) =>
                      ((e as Map)['s'] as num) <= second &&
                      (e['body'] as Map)['projection'] is Map,
                )
                as Map)['body']
            as Map;
    final at = sequence ?? 9000 + _made++;
    final body = {
      ...last,
      'sequence': at,
      'eventId': 'made-$at',
      'version': version ?? last['version'],
      'projection': {
        ...last['projection'] as Map,
        'version': version ?? last['version'],
        'sequence': at,
        ...change,
      },
    };
    lines.add(utf8.encode('id: $at\ndata: ${_now(body)}\n\n'));
  }

  int _made = 1;

  /// Seconds go by with nothing new from the server.
  Future<void> wait(int seconds) async {
    for (var i = 0; i < seconds; i++) {
      second += 1;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      _look();
    }
  }

  void _send({required int from}) {
    for (final event in data['events'] as List) {
      final at = ((event as Map)['s'] as num).toInt();
      if (at < from || at > second) continue;
      var body = event['body'] as Map;
      if (bare) {
        if (body['projection'] is! Map) continue;
        body = {
          ...body,
          'projection': {...body['projection'] as Map}
            ..remove('eta')
            ..remove('etaSeconds'),
        };
      }
      lines.add(
        utf8.encode('id: ${body['sequence']}\ndata: ${_now(body)}\n\n'),
      );
    }
  }

  void _look() {
    final isPaused = find
        .text(
          atStop
              ? L10n.current.stopWaitingPausedDriverAway
              : L10n.current.waitingPausedDriverAway,
        )
        .evaluate()
        .isNotEmpty;
    if (isPaused != (paused.isNotEmpty && paused.last.$2)) {
      paused.add((second, isPaused));
    }
    if (isPaused) shown.putIfAbsent(awayShown, () => second);
    for (final key in [paidShown, noShowShown]) {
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

String _httpDate(DateTime at) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  String two(int v) => v.toString().padLeft(2, '0');
  return '${days[at.weekday - 1]}, ${two(at.day)} ${months[at.month - 1]} '
      '${at.year} ${two(at.hour)}:${two(at.minute)}:${two(at.second)} GMT';
}

/// The waiting clock's line on the screen.
List<String> waitingClock() => [
  for (final e in find.byType(Text).evaluate())
    if ((e.widget as Text).data case final String s
        when RegExp(r'\d:\d\d').hasMatch(s))
      s,
];

/// What every test of the waiting news starts from.
void setUpWaitingPlay() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ServerClock.reset();
    RideSnapshotStore.epoch = 0;
    L10n.use('en');
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null
      ..restoreFromBackend(RideStatus.idle);
  });
}
