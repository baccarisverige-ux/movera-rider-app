// The driver's car on the rider's map: how old its place is after an app
// restart, a line that died while the phone was locked, and a new driver.
// The real ApiClient, ApiRideRealtime and DriverTrackingController against a
// small stand-in server, in test time.
import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/driver_arriving/application/driver_tracking_controller.dart';
import 'package:movera_rider/features/finding_driver/domain/driver_eta.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An RFC 9110 date, as every answer of the server carries it.
String httpDate(DateTime at) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  String two(int v) => '$v'.padLeft(2, '0');
  final t = at.toUtc();
  return '${days[t.weekday - 1]}, ${two(t.day)} ${months[t.month - 1]} '
      '${t.year} ${two(t.hour)}:${two(t.minute)}:${two(t.second)} GMT';
}

class CarServer {
  CarServer(this.async, {this.phoneAhead = Duration.zero, this.date = true}) {
    rt = ApiRideRealtime(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient.streaming(_answer),
      ),
      clock: () => phone,
    );
  }

  final FakeAsync async;

  /// How far the phone's clock runs ahead of the server's.
  final Duration phoneAhead;

  /// Whether the answers carry the Date header (a web build cannot read it).
  final bool date;

  /// Time that passed while the phone had frozen the app: its clock went on,
  /// its timers did not.
  Duration frozen = Duration.zero;

  final DateTime _start = DateTime.now().toUtc();
  DateTime get phone => _start.add(async.elapsed + frozen);
  DateTime get now => phone.subtract(phoneAhead);

  late final ApiRideRealtime rt;
  late Map<String, Object?> trip;
  final streams = <Duration>[];
  final events = <RideRealtimeEvent>[];
  StreamController<List<int>>? line;

  Future<http.StreamedResponse> _answer(
    http.BaseRequest r,
    http.ByteStream _,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final headers = {if (date) 'date': httpDate(now)};
    if (r.url.path.endsWith('/events')) {
      streams.add(async.elapsed);
      final c = line = StreamController<List<int>>();
      return http.StreamedResponse(c.stream, 200, headers: headers);
    }
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(trip))),
      200,
      headers: headers,
    );
  }

  void beat() => line!.add(utf8.encode(': heartbeat\n\n'));

  void send(int sequence, int version, Map<String, Object?> rest) => line!.add(
    utf8.encode(
      'id: $sequence\ndata: ${jsonEncode({'eventId': 'ev-$sequence', 'tripId': 'trp_1', 'sequence': sequence, 'version': version, 'occurredAt': now.toIso8601String(), 'serverTime': now.toIso8601String(), ...rest})}\n\n',
    ),
  );

  void close() {
    rt.dispose();
    async.flushMicrotasks();
  }
}

Map<String, Object?> driver(String id, String name) => {
  'driverId': id,
  'name': name,
  'rating': 4.9,
  'vehicle': {
    'make': 'Volvo',
    'model': 'V90',
    'plate': 'ABC123',
    'color': 'Black',
  },
};

Map<String, Object?> fix(double lat, DateTime at) => {
  'lat': lat,
  'lng': 18.05,
  'accuracy': 5,
  'measuredAt': at.toUtc().toIso8601String(),
};

Map<String, Object?> tripOf({
  required DateTime updatedAt,
  Map<String, Object?>? place,
}) => {
  'tripId': 'trp_1',
  'status': 'driver_to_pickup',
  'version': 2,
  'sequence': 2,
  'updatedAt': updatedAt.toIso8601String(),
  'driver': driver('drv_a', 'Ali'),
  'driverLocation': ?place,
};

String secs(Duration? d) =>
    d == null ? 'never' : '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiRideRealtime.setAppInBackground(false);
    ServerClock.reset();
  });
  tearDown(ServerClock.reset);

  group('the age of the car place after an app restart', () {
    void age(
      String what, {
      required Duration tripChanged,
      required Duration measured,
      required bool old,
      Duration phoneAhead = Duration.zero,
      bool date = true,
    }) => test(what, () {
      fakeAsync((async) {
        final s = CarServer(async, phoneAhead: phoneAhead, date: date);
        s.trip = tripOf(
          updatedAt: s.now.subtract(tripChanged),
          place: fix(59.34, s.now.subtract(measured)),
        );
        final sub = s.rt.subscribe('trp_1').listen(s.events.add);
        async.elapse(const Duration(seconds: 1));
        final e = s.events.first;
        final said = s.phone.difference(e.locationAt!);
        final eta = DriverEta.fromFix(
          latitude: e.latitude!,
          longitude: e.longitude!,
          pickupLat: 59.33,
          pickupLng: 18.06,
          locationAt: e.locationAt!,
          now: s.phone,
          status: e.status,
        );
        debugPrint('MEASURED $what: the app says ${secs(said)} old');
        sub.cancel();
        s.close();
        expect(eta.stale, old);
        expect((said - measured).abs(), lessThan(const Duration(seconds: 8)));
      });
    });

    const min8 = Duration(minutes: 8);
    age(
      '8 min old, the trip changed 1 min before it',
      tripChanged: const Duration(minutes: 9),
      measured: min8,
      old: true,
    );
    age(
      '8 min old, the trip changed 10 s after it',
      tripChanged: const Duration(minutes: 7, seconds: 50),
      measured: min8,
      old: true,
    );
    for (final ahead in const [Duration(minutes: 4), Duration(minutes: -4)]) {
      final how = ahead.isNegative ? 'slow' : 'fast';
      age(
        '8 min old, the phone clock runs 4 min $how',
        tripChanged: const Duration(minutes: 9),
        measured: min8,
        old: true,
        phoneAhead: ahead,
      );
      age(
        '5 s old, the phone clock runs 4 min $how',
        tripChanged: const Duration(minutes: 9),
        measured: const Duration(seconds: 5),
        old: false,
        phoneAhead: ahead,
      );
    }
    // Nobody said the server's time: as before, never the phone's clock.
    age(
      '5 s old, the phone clock runs 4 min fast, no Date in the answer',
      tripChanged: Duration.zero,
      measured: const Duration(seconds: 5),
      old: false,
      phoneAhead: const Duration(minutes: 4),
      date: false,
    );
    age(
      '5 s old, the trip changed 9 min ago',
      tripChanged: const Duration(minutes: 9),
      measured: const Duration(seconds: 5),
      old: false,
    );
  });

  group('back from a locked phone', () {
    void back(
      String what, {
      required Duration away,
      required bool alive,
      required void Function(Duration? opened) check,
    }) => test(what, () {
      fakeAsync((async) {
        final s = CarServer(async);
        s.trip = tripOf(updatedAt: s.now, place: fix(59.34, s.now));
        final sub = s.rt.subscribe('trp_1').listen(s.events.add);
        async.elapse(const Duration(seconds: 3));
        expect(s.rt.isStreamUp('trp_1'), isTrue);
        s.beat();
        async.flushMicrotasks();
        ApiRideRealtime.setAppInBackground(true);
        if (alive) {
          for (var i = 0; i < away.inSeconds ~/ 15; i++) {
            async.elapse(const Duration(seconds: 15));
            s.beat();
            async.flushMicrotasks();
          }
        } else {
          s.frozen += away;
        }
        final at = async.elapsed;
        final had = s.streams.length;
        final states = <RealtimeState>[];
        final told = s.rt.connection.states.listen(states.add);
        var answered = 0;
        final heard = s.rt.connection.resyncs.listen((_) => answered++);
        ApiRideRealtime.setAppInBackground(false);
        s.rt.reconnectAndResync('trp_1');
        Duration? opened;
        for (var i = 0; i < 600 && opened == null; i++) {
          async.elapse(const Duration(milliseconds: 100));
          if (alive && i % 150 == 149) s.beat();
          if (s.streams.length > had) opened = s.streams.last - at;
        }
        debugPrint('MEASURED $what: stream opened again ${secs(opened)}');
        sub.cancel();
        told.cancel();
        heard.cancel();
        s.close();
        check(opened);
        // The read was answered: nothing was lost, no "reconnecting", and
        // the answer is told once.
        expect(states, isNot(contains(RealtimeState.reconnecting)));
        expect(answered, 1);
      });
    });

    back(
      'away 10 min, the line died without a word',
      away: const Duration(minutes: 10),
      alive: false,
      check: (o) {
        expect(o, isNotNull);
        expect(o, lessThanOrEqualTo(const Duration(seconds: 2)));
      },
    );
    back(
      'away 46 s, the line died without a word',
      away: const Duration(seconds: 46),
      alive: false,
      check: (o) {
        expect(o, isNotNull);
        expect(o, lessThanOrEqualTo(const Duration(seconds: 2)));
      },
    );
    back(
      'away 20 s, the line died without a word',
      away: const Duration(seconds: 20),
      alive: false,
      check: (o) => expect(o, lessThanOrEqualTo(const Duration(seconds: 51))),
    );
    back(
      'away 10 min, the line lived on',
      away: const Duration(minutes: 10),
      alive: true,
      check: (o) => expect(o, isNull),
    );
  });

  group('another driver takes the ride', () {
    void swap(
      String what, {
      Duration? place,
      String driverId = 'drv_b',
      required double? car,
    }) => test(what, () {
      fakeAsync((async) {
        final s = CarServer(async);
        s.trip = tripOf(updatedAt: s.now, place: fix(59.34, s.now));
        final tracking = DriverTrackingController(
          realtime: s.rt,
          pickupLat: 59.33,
          pickupLng: 18.06,
          persistRideSnapshot: false,
        )..start(rideId: 'trp_1');
        async.elapse(const Duration(seconds: 3));
        expect(tracking.eta?.latitude, 59.34);
        s.send(3, 2, {'kind': 'location', 'location': fix(59.3401, s.now)});
        async.elapse(const Duration(milliseconds: 100));
        final next = {
          ...s.trip,
          'status': 'accepted',
          'version': 3,
          'sequence': 4,
          'updatedAt': s.now.toIso8601String(),
          'driver': driver(driverId, 'Berit'),
        }..remove('driverLocation');
        if (place != null) {
          next['driverLocation'] = fix(59.3, s.now.add(place));
        }
        s.send(4, 3, {'kind': 'trip_projection', 'projection': next});
        async.elapse(const Duration(seconds: 1));
        final name = tracking.driver?.id;
        final shown = tracking.eta?.latitude;
        async.elapse(const Duration(seconds: 30));
        final later = tracking.eta?.latitude;
        s.send(5, 3, {'kind': 'location', 'location': fix(59.301, s.now)});
        async.elapse(const Duration(seconds: 1));
        final own = tracking.eta?.latitude;
        debugPrint(
          'MEASURED $what: car on $shown, 30 s later $later, '
          'after the next place $own (first driver 59.3401)',
        );
        tracking.dispose();
        s.close();
        expect(name, driverId);
        expect(shown, car);
        expect(later, car);
        expect(own, 59.301);
      });
    });

    swap('no place of his own yet', car: null);
    swap(
      'his place is 5 s older than the first one',
      place: const Duration(seconds: -5),
      car: 59.3,
    );
    swap('his place is newer', place: Duration.zero, car: 59.3);
    swap(
      'the same driver, no place this time',
      driverId: 'drv_a',
      car: 59.3401,
    );
  });
}
